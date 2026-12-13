import 'package:drift/drift.dart';

import '../db/database.dart';

/// Entity names used on the wire and in the ref outbox.
abstract final class RefEntityName {
  static const product = 'product';
  static const category = 'category';
  static const party = 'party';
  static const tax = 'tax';
  static const store = 'store';
  static const staff = 'staff';
  static const setting = 'setting';

  static const all = [product, category, party, tax, store, staff, setting];
}

/// Generic handle on one reference table, so sync code can move rows of any
/// entity as JSON maps without knowing their columns.
///
/// Row JSON is drift's own data-class serialization (camelCase keys), which
/// round-trips exactly through [fromJson].
class RefEntity<T extends Table, D extends DataClass> {
  RefEntity({
    required this.name,
    required this.table,
    required this.idColumn,
    required this.versionColumn,
    required this.fromJson,
    required this.idOf,
  });

  final String name;
  final TableInfo<T, D> Function(AppDatabase db) table;
  final GeneratedColumn<String> Function(T t) idColumn;
  final GeneratedColumn<int> Function(T t) versionColumn;
  final D Function(Map<String, dynamic> json) fromJson;
  final String Function(D row) idOf;

  Future<Map<String, dynamic>?> get(AppDatabase db, String id) async {
    final t = table(db);
    final row = await (db.select(t)..where((r) => idColumn(r).equals(id)))
        .getSingleOrNull();
    return row?.toJson();
  }

  /// Writes [data] as the row's full new state.
  Future<void> upsert(AppDatabase db, Map<String, dynamic> data) async {
    final row = fromJson(data);
    await db.into(table(db)).insertOnConflictUpdate(row as Insertable<D>);
  }

  Future<void> deleteRow(AppDatabase db, String id) async {
    final t = table(db);
    await (db.delete(t)..where((r) => idColumn(r).equals(id))).go();
  }

  /// Rows whose refVersion is greater than [version], oldest first.
  Future<List<Map<String, dynamic>>> changedSince(
      AppDatabase db, int version) async {
    final t = table(db);
    final rows = await (db.select(t)
          ..where((r) => versionColumn(r).isBiggerThanValue(version))
          ..orderBy([(r) => OrderingTerm.asc(versionColumn(r))]))
        .get();
    return [for (final r in rows) r.toJson()];
  }

  Future<int> maxVersion(AppDatabase db) async {
    final t = table(db);
    final col = versionColumn(t.asDslTable);
    final max = col.max();
    final row = await (db.selectOnly(t)..addColumns([max])).getSingle();
    return row.read(max) ?? 0;
  }

  /// The id of a row given as JSON. Call this instead of [idOf] from code
  /// that holds the entity untyped (`RefEntity<Table, DataClass>`): reading
  /// a function field through the supertype fails its runtime type check.
  String idFromJson(Map<String, dynamic> data) => idOf(fromJson(data));

  /// Validates that [data] deserializes as this entity (shape check at the
  /// Hub before accepting a client mutation).
  bool isWellFormed(Map<String, dynamic> data, String id) {
    try {
      final row = fromJson(data);
      return idOf(row) == id;
    } catch (_) {
      return false;
    }
  }
}

/// Registry of every synced reference entity.
final Map<String, RefEntity> refEntities = {
  RefEntityName.product: RefEntity<$ProductsTable, Product>(
    name: RefEntityName.product,
    table: (db) => db.products,
    idColumn: (t) => t.id,
    versionColumn: (t) => t.refVersion,
    fromJson: Product.fromJson,
    idOf: (r) => r.id,
  ),
  RefEntityName.category: RefEntity<$CategoriesTable, Category>(
    name: RefEntityName.category,
    table: (db) => db.categories,
    idColumn: (t) => t.id,
    versionColumn: (t) => t.refVersion,
    fromJson: Category.fromJson,
    idOf: (r) => r.id,
  ),
  RefEntityName.party: RefEntity<$PartiesTable, Party>(
    name: RefEntityName.party,
    table: (db) => db.parties,
    idColumn: (t) => t.id,
    versionColumn: (t) => t.refVersion,
    fromJson: Party.fromJson,
    idOf: (r) => r.id,
  ),
  RefEntityName.tax: RefEntity<$TaxesTable, Tax>(
    name: RefEntityName.tax,
    table: (db) => db.taxes,
    idColumn: (t) => t.id,
    versionColumn: (t) => t.refVersion,
    fromJson: Tax.fromJson,
    idOf: (r) => r.id,
  ),
  RefEntityName.store: RefEntity<$StoresTable, Store>(
    name: RefEntityName.store,
    table: (db) => db.stores,
    idColumn: (t) => t.id,
    versionColumn: (t) => t.refVersion,
    fromJson: Store.fromJson,
    idOf: (r) => r.id,
  ),
  RefEntityName.staff: RefEntity<$StaffTable, StaffData>(
    name: RefEntityName.staff,
    table: (db) => db.staff,
    idColumn: (t) => t.staffRef,
    versionColumn: (t) => t.refVersion,
    fromJson: StaffData.fromJson,
    idOf: (r) => r.staffRef,
  ),
  RefEntityName.setting: RefEntity<$SettingsTable, Setting>(
    name: RefEntityName.setting,
    table: (db) => db.settings,
    idColumn: (t) => t.key,
    versionColumn: (t) => t.refVersion,
    fromJson: Setting.fromJson,
    idOf: (r) => r.key,
  ),
};

/// Highest refVersion held locally across every reference table.
Future<int> maxRefVersion(AppDatabase db) async {
  var max = 0;
  for (final e in refEntities.values) {
    final v = await e.maxVersion(db);
    if (v > max) max = v;
  }
  return max;
}
