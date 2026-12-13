import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'daos/app_state_dao.dart';
import 'daos/devices_dao.dart';
import 'daos/events_dao.dart';
import 'daos/products_dao.dart';
import 'daos/projection_dao.dart';
import 'daos/ref_outbox_dao.dart';
import 'daos/reference_dao.dart';
import 'daos/staff_dao.dart';
import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Products,
    Categories,
    Parties,
    Taxes,
    Stores,
    Staff,
    Settings,
    RefOutbox,
    StockEvents,
    Devices,
    StockLevels,
    AppState,
    AppliedMutations,
  ],
  daos: [
    ProductsDao,
    EventsDao,
    DevicesDao,
    StaffDao,
    ProjectionDao,
    AppStateDao,
    ReferenceDao,
    RefOutboxDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Production constructor — opens `stockmesh.sqlite` in app documents.
  AppDatabase() : super(driftDatabase(name: 'stockmesh'));

  /// Test/tooling constructor — pass `NativeDatabase.memory()`.
  AppDatabase.withExecutor(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createIndexes();
        },
      );

  Future<void> _createIndexes() async {
    const statements = [
      'CREATE INDEX IF NOT EXISTS idx_products_barcode ON products(barcode)',
      'CREATE INDEX IF NOT EXISTS idx_products_name ON products(name)',
      // Partial index makes the outbox query (hub_seq IS NULL) O(pending).
      'CREATE INDEX IF NOT EXISTS idx_events_pending ON stock_events(hub_seq) '
          'WHERE hub_seq IS NULL',
      'CREATE INDEX IF NOT EXISTS idx_events_product ON stock_events(product_id)',
      'CREATE INDEX IF NOT EXISTS idx_events_receipt ON stock_events(receipt_id)',
      'CREATE INDEX IF NOT EXISTS idx_events_party ON stock_events(party_id)',
      'CREATE INDEX IF NOT EXISTS idx_events_created ON stock_events(created_at)',
      'CREATE INDEX IF NOT EXISTS idx_parties_kind ON parties(kind)',
    ];
    for (final s in statements) {
      await customStatement(s);
    }
  }

  /// Deletes every row in every table — used when a revoked client wipes
  /// itself and by restore.
  Future<void> wipeAll() async {
    await transaction(() async {
      for (final table in allTables) {
        await delete(table).go();
      }
    });
  }
}
