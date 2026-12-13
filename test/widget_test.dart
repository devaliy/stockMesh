import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stockmesh/app.dart';
import 'package:stockmesh/data/db/daos/app_state_dao.dart';
import 'package:stockmesh/data/providers.dart';
import 'package:stockmesh/domain/business_setup_service.dart';
import 'package:stockmesh/domain/models/business_settings.dart';
import 'package:stockmesh/domain/models/staff_role.dart';
import 'package:stockmesh/security/pin_hasher.dart';
import 'package:stockmesh/theme/app_theme.dart';

import 'helpers/test_db.dart';

void main() {
  test('theme is built from Stitch tokens', () {
    final theme = buildAppTheme();
    expect(theme.colorScheme.primary, StitchPalette.primary);
    expect(theme.extension<StockMeshTokens>(), isNotNull);
  });

  testWidgets('a fresh phone opens on the welcome screen', (tester) async {
    final db = widgetTestDb();
    // Drift runs real async work, which never completes under the widget
    // tester's fake clock: let it run on the real one.
    await tester.runAsync(() async {
      await tester.pumpWidget(ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const StockMeshApp(),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
    }
    expect(find.text('Sign Up'), findsOneWidget);
    expect(find.text('Join an existing business'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    // The in-memory database is dropped with the test isolate; closing it
    // under the fake clock would wait forever.
  });

  test('registration creates the Hub, owner, selling store and defaults',
      () async {
    final db = testDb();
    final container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    await container.read(businessSetupProvider).createBusiness(
          NewBusiness(
            accountId: 'acct_1',
            firstName: 'Ada',
            lastName: 'Obi',
            businessName: 'Ada Stores',
            storeName: 'Main shop',
            email: 'ada@example.com',
            phone: '+2348012345678',
            pinHash: PinHasher.hash('1234'),
          ),
          deviceId: 'dev-1',
        );
    expect(await db.appStateDao.get(StateKeys.role), 'HUB');
    expect(await db.appStateDao.get(StateKeys.onboardingDone), isNotNull);
    final owner = (await db.staffDao.owner())!;
    expect(owner.role, StaffRole.owner.wire);
    expect(owner.fullName, 'Ada Obi');
    expect((await db.referenceDao.sellingPoint())!.name, 'Main shop');
    final company = CompanyInfo.fromJson(
        await db.referenceDao.setting(SettingKeys.company));
    expect(company.businessName, 'Ada Stores');
    expect(company.email, 'ada@example.com');
    final payments = PaymentTypesConfig.fromJson(
        await db.referenceDao.setting(SettingKeys.paymentTypes));
    expect(payments.sales, {PaymentType.cash});
    final auth = container.read(authServiceProvider);
    expect(await auth.pinMatches(owner.staffRef, '1234'), isTrue);
  });
}
