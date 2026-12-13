import 'dart:convert';

import '../core/ids.dart';
import '../data/db/daos/app_state_dao.dart';
import '../data/db/database.dart';
import '../data/ref/ref_registry.dart';
import '../security/message_auth.dart';
import 'access_policy.dart';
import 'models/business_settings.dart';
import 'models/staff_role.dart';
import 'ref_service.dart';

/// Everything registration captured, after the email is verified.
class NewBusiness {
  const NewBusiness({
    required this.accountId,
    required this.firstName,
    required this.lastName,
    required this.businessName,
    required this.storeName,
    required this.email,
    required this.phone,
    required this.pinHash,
    this.logoBase64,
  });

  final String accountId;
  final String firstName;
  final String lastName;
  final String businessName;
  final String storeName;
  final String email;
  final String phone;
  /// Salted hash — the plaintext PIN is never stored, even while the
  /// registration is pending.
  final String pinHash;
  final String? logoBase64;
}

/// Creates a business on this device and makes it the Hub (FR-REG-13/14):
/// Owner account, the registration store as the selling point, company
/// profile, default payment types, and the Hub's own device row.
class BusinessSetupService {
  BusinessSetupService(this._db, this._refs);

  final AppDatabase _db;
  final RefService _refs;

  Future<void> createBusiness(NewBusiness b, {required String deviceId}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final storeId = newId();
    final ownerRef = newId();

    await _db.appStateDao.set(StateKeys.role, 'HUB');
    await _db.appStateDao.set(StateKeys.ownDeviceId, deviceId);
    await _db.appStateDao.set(StateKeys.ownDeviceName, 'Main phone');
    await _db.appStateDao.set(StateKeys.accountId, b.accountId);

    await _refs.saveSystem(
      RefEntityName.store,
      storeId,
      Store(
        id: storeId,
        name: b.storeName,
        isSellingPoint: true,
        isActive: true,
        refVersion: 0,
        updatedAt: now,
      ).toJson(),
    );

    await _refs.saveSystem(
      RefEntityName.staff,
      ownerRef,
      StaffData(
        staffRef: ownerRef,
        fullName: '${b.firstName} ${b.lastName}'.trim(),
        email: b.email,
        phone: b.phone,
        role: StaffRole.owner.wire,
        pinHash: b.pinHash,
        permissions: StaffAccess.encodePermissions(Permission.values),
        storeIds: StaffAccess.encodeList([storeId]),
        isActive: true,
        isDeleted: false,
        refVersion: 0,
        updatedAt: now,
      ).toJson(),
    );

    await _saveSetting(
      SettingKeys.company,
      CompanyInfo(
        businessName: b.businessName,
        email: b.email,
        phone: b.phone,
        logoBase64: b.logoBase64,
      ).toJson(),
      now,
    );
    await _saveSetting(
        SettingKeys.paymentTypes, PaymentTypesConfig.defaults.toJson(), now);
    await _saveSetting(
        SettingKeys.preferences, const Preferences().toJson(), now);
    await _saveSetting(SettingKeys.account, {'accountId': b.accountId}, now);

    await _db.devicesDao.upsertDevice(DevicesCompanion.insert(
      deviceId: deviceId,
      displayName: 'Main phone (Hub)',
      role: 'HUB',
      secretHash: MessageAuth.randomSecretHex(),
    ));

    await _db.appStateDao.set(StateKeys.onboardingDone, '1');
  }

  Future<void> _saveSetting(String key, Map<String, dynamic> value, int now) =>
      _refs.saveSystem(
        RefEntityName.setting,
        key,
        Setting(key: key, value: _json(value), refVersion: 0, updatedAt: now)
            .toJson(),
      );
}

String _json(Map<String, dynamic> v) => jsonEncode(v);
