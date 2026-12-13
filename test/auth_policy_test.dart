import 'package:flutter_test/flutter_test.dart';
import 'package:stockmesh/account/account_api.dart';
import 'package:stockmesh/account/mock_account_api.dart';
import 'package:stockmesh/data/db/database.dart';
import 'package:stockmesh/data/ref/ref_registry.dart';
import 'package:stockmesh/domain/access_policy.dart';
import 'package:stockmesh/domain/auth_service.dart';
import 'package:stockmesh/domain/models/business_settings.dart';
import 'package:stockmesh/domain/models/staff_role.dart';
import 'package:stockmesh/security/pin_hasher.dart';

import 'helpers/cluster.dart';

void main() {
  group('login and PINs', () {
    late TestCluster cluster;
    late AuthService auth;
    late DateTime now;

    setUp(() async {
      cluster = await TestCluster.create();
      now = DateTime(2026, 1, 1, 9);
      auth = AuthService(cluster.hub.db, cluster.hub.refs, clock: () => now);
      // Give the seeded staff real PINs.
      for (final (ref, pin) in [
        (TestCluster.ownerRef, '1111'),
        (TestCluster.cashierRef, '2222')
      ]) {
        final row = (await cluster.hub.staff(ref)).toJson()
          ..['pinHash'] = PinHasher.hash(pin);
        await cluster.hub.sequencer!
            .applySystemRef(RefEntityName.staff, ref, row);
      }
    });

    tearDown(() async => cluster.dispose());

    test('the PIN identifies the user', () async {
      final r = await auth.login('2222');
      expect((r as LoginSuccess).staff.staffRef, TestCluster.cashierRef);
    });

    test('5 wrong PINs lock the device; the lock doubles and is capped',
        () async {
      for (var i = 4; i >= 1; i--) {
        expect((await auth.login('9999') as LoginWrongPin).attemptsLeft, i);
      }
      final locked = await auth.login('9999') as LoginLocked;
      expect(locked.until, now.add(const Duration(seconds: 60)));
      expect(await auth.login('1111'), isA<LoginLocked>(),
          reason: 'even the right PIN waits out the lock');

      now = now.add(const Duration(seconds: 61));
      for (var i = 0; i < 5; i++) {
        await auth.login('9999');
      }
      expect(await auth.lockedUntil(), now.add(const Duration(seconds: 120)));

      for (var round = 0; round < 6; round++) {
        now = now.add(const Duration(minutes: 16));
        for (var i = 0; i < 5; i++) {
          await auth.login('9999');
        }
      }
      expect(await auth.lockedUntil(), now.add(AuthService.maxLock));

      now = now.add(const Duration(minutes: 16));
      expect(await auth.login('1111'), isA<LoginSuccess>());
      expect((await auth.login('9999') as LoginWrongPin).attemptsLeft, 4,
          reason: 'a successful login resets the counter');
    });

    test('a deactivated user is told so, not counted as a guess', () async {
      final row = (await cluster.hub.staff(TestCluster.cashierRef)).toJson()
        ..['isActive'] = false;
      await cluster.hub.sequencer!
          .applySystemRef(RefEntityName.staff, TestCluster.cashierRef, row);
      expect(await auth.login('2222'), isA<LoginInactive>());
      expect((await auth.login('9999') as LoginWrongPin).attemptsLeft, 4);
    });

    test('PINs must be unique and differ from the current one', () async {
      final cashier = await cluster.hub.staff(TestCluster.cashierRef);
      expect(await auth.isPinTaken('1111'), isTrue);
      expect(
          (await auth.setPin(target: cashier, newPin: '1111', actor: cashier))
              .isOk,
          isFalse);
      expect(
          (await auth.setPin(target: cashier, newPin: '2222', actor: cashier))
              .isOk,
          isFalse);
      expect(
          (await auth.setPin(target: cashier, newPin: '3333', actor: cashier))
              .isOk,
          isTrue);
      expect(await auth.login('3333'), isA<LoginSuccess>());
    });

    test('5 wrong old PINs lock Change PIN for 15 minutes', () async {
      final cashier = await cluster.hub.staff(TestCluster.cashierRef);
      for (var i = 0; i < 4; i++) {
        expect(await auth.verifyOldPin(cashier, '0000'), contains('Incorrect'));
      }
      expect(await auth.verifyOldPin(cashier, '0000'), contains('Too many'));
      expect(await auth.verifyOldPin(cashier, '2222'), contains('Too many'));
      now = now.add(const Duration(minutes: 16));
      expect(await auth.verifyOldPin(cashier, '2222'), isNull);
    });

    test('owner PIN reset replaces the owner PIN', () async {
      expect((await auth.resetOwnerPin('4444')).isOk, isTrue);
      expect(await auth.pinMatches(TestCluster.ownerRef, '4444'), isTrue);
    });
  });

  group('access policy', () {
    StaffAccess access(StaffRole role, {String ref = 'actor'}) =>
        StaffAccess(StaffData.fromJson(staffJson(ref, 'Actor', role)));

    final owner = access(StaffRole.owner, ref: 'owner');
    final admin = access(StaffRole.admin, ref: 'admin');
    final cashier = access(StaffRole.cashier, ref: 'cashier');
    final taker = access(StaffRole.stockTaker, ref: 'taker');

    final product = productJson('p', 'Bread');
    final store = {'id': 's2', 'isSellingPoint': false, 'isActive': true};
    final selling = {'id': 's1', 'isSellingPoint': true, 'isActive': true};

    test('products follow the inventory permissions', () {
      expect(checkRefMutation(admin, RefEntityName.product, null, product),
          isNull);
      expect(checkRefMutation(cashier, RefEntityName.product, null, product),
          PolicyReason.forbidden);
    });

    test('the selling point cannot be removed or added', () {
      expect(
          checkRefMutation(owner, RefEntityName.store, selling,
              {...selling, 'isActive': false}),
          PolicyReason.sellingPointRequired);
      expect(
          checkRefMutation(owner, RefEntityName.store, store,
              {...store, 'isSellingPoint': true}),
          PolicyReason.forbidden);
      expect(checkRefMutation(admin, RefEntityName.store, null, store), isNull);
    });

    test('staff rules: owner protected, no admin creating admins', () {
      final ownerRow = staffJson('owner', 'O', StaffRole.owner);
      final newAdmin = staffJson('a2', 'A', StaffRole.admin);
      final newCashier = staffJson('c2', 'C', StaffRole.cashier);
      expect(
          checkRefMutation(admin, RefEntityName.staff, ownerRow,
              {...ownerRow, 'isActive': false}),
          PolicyReason.ownerProtected);
      expect(checkRefMutation(admin, RefEntityName.staff, null, newAdmin),
          PolicyReason.forbidden);
      expect(checkRefMutation(owner, RefEntityName.staff, null, newAdmin),
          isNull);
      expect(checkRefMutation(admin, RefEntityName.staff, null, newCashier),
          isNull);
      expect(checkRefMutation(cashier, RefEntityName.staff, null, newCashier),
          PolicyReason.forbidden);
      expect(
          checkRefMutation(owner, RefEntityName.staff, null,
              staffJson('o2', 'O2', StaffRole.owner)),
          PolicyReason.ownerProtected);
    });

    test('self-service may change only PIN and email', () {
      final me = staffJson('cashier', 'Me', StaffRole.cashier);
      expect(
          checkRefMutation(cashier, RefEntityName.staff, me,
              {...me, 'pinHash': 'new'}),
          isNull);
      expect(
          checkRefMutation(cashier, RefEntityName.staff, me,
              {...me, 'role': StaffRole.admin.wire}),
          PolicyReason.selfLockout);
      expect(
          checkRefMutation(cashier, RefEntityName.staff, me,
              {...me, 'email': 'x@y.com'}),
          PolicyReason.forbidden,
          reason: 'cashiers lack change_email by default');
    });

    test('settings: company is owner-only', () {
      final company = {'key': SettingKeys.company, 'value': '{}'};
      expect(checkRefMutation(owner, RefEntityName.setting, company, company),
          isNull);
      expect(checkRefMutation(admin, RefEntityName.setting, company, company),
          PolicyReason.forbidden);
    });

    test('stock takers cannot add customers; suppliers need purchases', () {
      final customer = {'id': 'c', 'kind': 'CUSTOMER'};
      final supplier = {'id': 's', 'kind': 'SUPPLIER'};
      expect(checkRefMutation(taker, RefEntityName.party, null, customer),
          PolicyReason.forbidden);
      expect(
          checkRefMutation(cashier, RefEntityName.party, null, customer), isNull);
      expect(checkRefMutation(cashier, RefEntityName.party, null, supplier),
          PolicyReason.forbidden);
    });
  });

  group('mock account API', () {
    late DateTime now;
    late MockAccountApi api;

    setUp(() {
      now = DateTime(2026, 1, 1, 9);
      api = MockAccountApi(clock: () => now, latency: Duration.zero);
    });

    RegistrationRequest reg(String email) => RegistrationRequest(
          firstName: 'Ada',
          lastName: 'Obi',
          businessName: 'Ada Stores',
          storeName: 'Main',
          email: email,
          phone: '+2348012345678',
          deviceId: 'dev',
        );

    Future<AccountErrorCode?> codeOf(Future<Object?> f) async {
      try {
        await f;
        return null;
      } on AccountApiException catch (e) {
        return e.code;
      }
    }

    test('registration: OTP, single use, email then taken', () async {
      final t = await api.startRegistration(reg('ada@example.com'));
      expect(t.maskedEmail, isNot(contains('ada@')));
      expect(await codeOf(api.verifyRegistration(t.requestId, '000000')),
          AccountErrorCode.invalidOtp);
      expect(await api.verifyRegistration(t.requestId, api.demoCode),
          startsWith('acct_'));
      expect(await codeOf(api.verifyRegistration(t.requestId, api.demoCode)),
          AccountErrorCode.notFound);
      expect(await codeOf(api.startRegistration(reg('ADA@example.com'))),
          AccountErrorCode.emailTaken);
    });

    test('OTP expires after 10 minutes', () async {
      final t = await api.startRegistration(reg('b@example.com'));
      now = now.add(const Duration(minutes: 11));
      expect(await codeOf(api.verifyRegistration(t.requestId, api.demoCode)),
          AccountErrorCode.otpExpired);
    });

    test('5 wrong codes lock verification', () async {
      final t = await api.startPinReset(accountId: 'a', email: 'c@example.com');
      for (var i = 0; i < 4; i++) {
        expect(await codeOf(api.verifyPinReset(t.requestId, '000000')),
            AccountErrorCode.invalidOtp);
      }
      expect(await codeOf(api.verifyPinReset(t.requestId, '000000')),
          AccountErrorCode.tooManyAttempts);
      expect(await codeOf(api.verifyPinReset(t.requestId, api.demoCode)),
          AccountErrorCode.tooManyAttempts);
    });

    test('resend has a cooldown and a window cap', () async {
      final t = await api.startRegistration(reg('d@example.com'));
      expect(await codeOf(api.resendRegistrationOtp(t.requestId)),
          AccountErrorCode.resendCooldown);
      for (var i = 0; i < MockAccountApi.maxResends; i++) {
        now = now.add(const Duration(seconds: 61));
        await api.resendRegistrationOtp(t.requestId);
      }
      now = now.add(const Duration(seconds: 61));
      expect(await codeOf(api.resendRegistrationOtp(t.requestId)),
          AccountErrorCode.tooManyResends);
    });
  });
}
