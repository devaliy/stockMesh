import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/account_api.dart';
import '../account/connectivity.dart';
import '../account/http_account_api.dart';
import '../account/mock_account_api.dart';
import '../domain/access_policy.dart';
import '../domain/auth_service.dart';
import '../domain/business_setup_service.dart';
import '../domain/inventory_service.dart';
import '../domain/models/business_settings.dart';
import '../domain/models/staff_role.dart';
import '../domain/ref_service.dart';
import '../domain/reporting_service.dart';
import '../domain/sales_service.dart';
import '../domain/stock_service.dart';
import '../sync/hub/sequencer.dart';
import 'backup_service.dart';
import 'db/daos/app_state_dao.dart';
import 'db/database.dart';

/// Composition root for the data/domain layers. Overridden in tests.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Backend base URL, e.g. `--dart-define=STOCKMESH_API_URL=https://api.example.com`.
/// Empty → demo mode with [MockAccountApi].
const kApiBaseUrl = String.fromEnvironment('STOCKMESH_API_URL');

final accountApiProvider = Provider<AccountApi>((ref) =>
    kApiBaseUrl.isEmpty ? MockAccountApi() : HttpAccountApi(kApiBaseUrl));

final connectivityProvider = Provider<ConnectivityChecker>((ref) =>
    DnsConnectivityChecker(
        host: kApiBaseUrl.isEmpty
            ? 'one.one.one.one'
            : Uri.parse(kApiBaseUrl).host));

/// Device identity snapshot, invalidated when onboarding writes it.
class BootstrapState {
  const BootstrapState({
    required this.onboardingDone,
    required this.role,
    required this.deviceId,
    required this.deviceName,
  });

  final bool onboardingDone;
  final String? role; // HUB | CLIENT
  final String? deviceId;
  final String deviceName;

  bool get isHub => role == 'HUB';
}

final bootstrapProvider = FutureProvider<BootstrapState>((ref) async {
  final all = await ref.watch(databaseProvider).appStateDao.getAll();
  return BootstrapState(
    onboardingDone: all[StateKeys.onboardingDone] == '1',
    role: all[StateKeys.role],
    deviceId: all[StateKeys.ownDeviceId],
    deviceName: all[StateKeys.ownDeviceName] ?? 'This device',
  );
});

Future<bool> _isHub(Ref ref) async =>
    (await ref.read(databaseProvider).appStateDao.get(StateKeys.role)) == 'HUB';

/// The Hub's single writer. Only used on the Hub.
final sequencerProvider = Provider<Sequencer>((ref) {
  final s = Sequencer(ref.watch(databaseProvider));
  ref.onDispose(s.dispose);
  return s;
});

final refServiceProvider = Provider<RefService>((ref) => RefService(
      ref.watch(databaseProvider),
      isHub: () => _isHub(ref),
      sequencer: () => ref.read(sequencerProvider),
    ));

final inventoryServiceProvider = Provider<InventoryService>(
    (ref) => InventoryService(ref.watch(databaseProvider)));

final salesServiceProvider = Provider<SalesService>((ref) => SalesService(
    ref.watch(databaseProvider), ref.watch(inventoryServiceProvider)));

final stockServiceProvider = Provider<StockService>((ref) => StockService(
    ref.watch(databaseProvider), ref.watch(inventoryServiceProvider)));

final reportingServiceProvider = Provider<ReportingService>(
    (ref) => ReportingService(ref.watch(databaseProvider)));

final authServiceProvider = Provider<AuthService>((ref) =>
    AuthService(ref.watch(databaseProvider), ref.watch(refServiceProvider)));

final businessSetupProvider = Provider<BusinessSetupService>((ref) =>
    BusinessSetupService(ref.watch(databaseProvider), ref.watch(refServiceProvider)));

final backupServiceProvider =
    Provider<BackupService>((ref) => BackupService(ref.watch(databaseProvider)));

// ------------------------------------------------------------- settings

final companyProvider = StreamProvider<CompanyInfo>((ref) => ref
    .watch(databaseProvider)
    .referenceDao
    .watchSetting(SettingKeys.company)
    .map(CompanyInfo.fromJson));

final paymentTypesProvider = StreamProvider<PaymentTypesConfig>((ref) => ref
    .watch(databaseProvider)
    .referenceDao
    .watchSetting(SettingKeys.paymentTypes)
    .map(PaymentTypesConfig.fromJson));

final preferencesProvider = StreamProvider<Preferences>((ref) => ref
    .watch(databaseProvider)
    .referenceDao
    .watchSetting(SettingKeys.preferences)
    .map(Preferences.fromJson));

/// Currency symbol for formatting.
final currencyProvider = Provider<String>(
    (ref) => ref.watch(companyProvider).valueOrNull?.currency ?? '₦');

final sellingStoreProvider = StreamProvider<Store?>(
    (ref) => ref.watch(databaseProvider).referenceDao.watchSellingPoint());

final storesProvider = StreamProvider<List<Store>>(
    (ref) => ref.watch(databaseProvider).referenceDao.watchStores());

final storesByIdProvider = StreamProvider<Map<String, Store>>(
    (ref) => ref.watch(databaseProvider).referenceDao.watchAllStoresById());

final partiesByIdProvider = StreamProvider<Map<String, Party>>(
    (ref) => ref.watch(databaseProvider).referenceDao.watchAllPartiesById());

final staffByRefProvider = StreamProvider<Map<String, StaffData>>((ref) => ref
    .watch(databaseProvider)
    .select(ref.watch(databaseProvider).staff)
    .watch()
    .map((rows) => {for (final s in rows) s.staffRef: s}));

// ------------------------------------------------------------- session

/// The signed-in staff member (null = PIN screen).
class SessionController extends StateNotifier<StaffData?> {
  SessionController() : super(null);

  DateTime _lastActivity = DateTime.now();
  DateTime get lastActivity => _lastActivity;

  void signIn(StaffData staff) {
    _lastActivity = DateTime.now();
    state = staff;
  }

  void signOut() => state = null;

  StaffData? get current => state;

  /// Any user interaction resets the inactivity clock (FR-LOGIN-12).
  void touch() => _lastActivity = DateTime.now();

  /// Keeps the session's copy fresh; ends the session if the account was
  /// deactivated or deleted (possibly from another device).
  void refresh(StaffData? latest) {
    final current = state;
    if (current == null || latest == null) return;
    if (latest.staffRef != current.staffRef) return;
    if (!latest.isActive || latest.isDeleted) {
      state = null;
    } else {
      state = latest;
    }
  }
}

final sessionProvider =
    StateNotifierProvider<SessionController, StaffData?>((ref) {
  final controller = SessionController();
  final db = ref.watch(databaseProvider);
  // Follow the signed-in staff row live.
  final sub = db.select(db.staff).watch().listen((rows) {
    final current = controller.current;
    if (current == null) return;
    final latest = rows.where((r) => r.staffRef == current.staffRef);
    controller.refresh(latest.isEmpty ? null : latest.first);
  });
  ref.onDispose(sub.cancel);
  return controller;
});

/// Permissions of the signed-in staff member.
final accessProvider = Provider<StaffAccess?>((ref) {
  final staff = ref.watch(sessionProvider);
  return staff == null ? null : StaffAccess(staff);
});

/// Shorthand: does the signed-in user hold [p]?
final canProvider = Provider.family<bool, Permission>(
    (ref, p) => ref.watch(accessProvider)?.can(p) ?? false);

/// Live count of unsynced local changes (events + reference edits) —
/// drives the OFFLINE pill badge.
final pendingCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  return db
      .customSelect(
        'SELECT (SELECT COUNT(*) FROM stock_events WHERE hub_seq IS NULL) + '
        '(SELECT COUNT(*) FROM ref_outbox) AS n',
        readsFrom: {db.stockEvents, db.refOutbox},
      )
      .watchSingle()
      .map((row) => row.read<int>('n'));
});
