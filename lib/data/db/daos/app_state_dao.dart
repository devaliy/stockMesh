import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'app_state_dao.g.dart';

/// Well-known device-local app_state keys (never synced).
abstract final class StateKeys {
  static const role = 'role'; // HUB | CLIENT
  static const ownDeviceId = 'own_device_id';
  static const ownDeviceName = 'own_device_name';
  static const ownSecret = 'own_secret'; // client frame key (hex)
  static const hubLastKnownIp = 'hub_last_known_ip';
  static const lastAckedSeq = 'last_acked_seq'; // client event cursor
  static const lastRefVersion = 'last_ref_version'; // client ref cursor
  static const refSeq = 'ref_seq'; // hub: last assigned ref version
  static const onboardingDone = 'onboarding_done';
  static const lastBackupAt = 'last_backup_at';
  static const accountId = 'account_id'; // backend account (Hub)

  // Login lockout (SRS FR-LOGIN-08/09) — persisted so restarts can't bypass.
  static const loginFailures = 'login_failures';
  static const loginLockLevel = 'login_lock_level';
  static const loginLockedUntil = 'login_locked_until';

  // Change-PIN lockout (FR-ACCOUNT-06), keyed per staff.
  static String changePinFailures(String staffRef) => 'chpin_fail_$staffRef';
  static String changePinLockedUntil(String staffRef) =>
      'chpin_lock_$staffRef';

  // OTP flows: pending registration / PIN reset survive app restarts
  // (SRS "App closed or interrupted" scenarios).
  static const pendingRegistration = 'pending_registration';
  static const pendingPinReset = 'pending_pin_reset';
}

@DriftAccessor(tables: [AppState])
class AppStateDao extends DatabaseAccessor<AppDatabase> with _$AppStateDaoMixin {
  AppStateDao(super.db);

  Future<String?> get(String key) async {
    final row = await (select(appState)..where((s) => s.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Stream<String?> watch(String key) =>
      (select(appState)..where((s) => s.key.equals(key)))
          .watchSingleOrNull()
          .map((row) => row?.value);

  Future<void> set(String key, String value) =>
      into(appState).insertOnConflictUpdate(
          AppStateCompanion.insert(key: key, value: value));

  Future<void> remove(String key) =>
      (delete(appState)..where((s) => s.key.equals(key))).go();

  Future<Map<String, String>> getAll() async {
    final rows = await select(appState).get();
    return {for (final r in rows) r.key: r.value};
  }

  Future<int?> getInt(String key) async {
    final v = await get(key);
    return v == null ? null : int.tryParse(v);
  }

  Future<void> setInt(String key, int value) => set(key, value.toString());
}
