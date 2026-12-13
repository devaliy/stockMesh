import 'dart:convert';

import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'reference_dao.g.dart';

/// Read access to the smaller reference tables: categories, parties
/// (customers + suppliers), taxes, stores and synced settings. Writes go
/// through `RefService` so they sync.
@DriftAccessor(tables: [Categories, Parties, Taxes, Stores, Settings])
class ReferenceDao extends DatabaseAccessor<AppDatabase>
    with _$ReferenceDaoMixin {
  ReferenceDao(super.db);

  // ---- categories ----
  Stream<List<Category>> watchCategories() => (select(categories)
        ..where((c) => c.isActive.equals(true))
        ..orderBy([(c) => OrderingTerm.asc(c.name)]))
      .watch();

  Future<List<Category>> activeCategories() =>
      (select(categories)..where((c) => c.isActive.equals(true))).get();

  Future<Category?> category(String id) =>
      (select(categories)..where((c) => c.id.equals(id))).getSingleOrNull();

  // ---- parties ----
  Stream<List<Party>> watchParties(String kind) => (select(parties)
        ..where((p) => p.kind.equals(kind) & p.isActive.equals(true))
        ..orderBy([(p) => OrderingTerm.asc(p.name)]))
      .watch();

  Future<List<Party>> activeParties(String kind) => (select(parties)
        ..where((p) => p.kind.equals(kind) & p.isActive.equals(true)))
      .get();

  Future<Party?> party(String id) =>
      (select(parties)..where((p) => p.id.equals(id))).getSingleOrNull();

  Stream<Party?> watchParty(String id) =>
      (select(parties)..where((p) => p.id.equals(id))).watchSingleOrNull();

  /// All parties including inactive — history screens still show names.
  Stream<Map<String, Party>> watchAllPartiesById() =>
      select(parties).watch().map((rows) => {for (final p in rows) p.id: p});

  // ---- taxes ----
  Stream<List<Tax>> watchTaxes() => (select(taxes)
        ..where((t) => t.isActive.equals(true))
        ..orderBy([(t) => OrderingTerm.asc(t.name)]))
      .watch();

  Future<List<Tax>> activeTaxes() =>
      (select(taxes)..where((t) => t.isActive.equals(true))).get();

  Future<Tax?> tax(String id) =>
      (select(taxes)..where((t) => t.id.equals(id))).getSingleOrNull();

  // ---- stores ----
  Stream<List<Store>> watchStores() => (select(stores)
        ..where((s) => s.isActive.equals(true))
        ..orderBy([
          (s) => OrderingTerm.desc(s.isSellingPoint),
          (s) => OrderingTerm.asc(s.name),
        ]))
      .watch();

  Future<List<Store>> activeStores() =>
      (select(stores)..where((s) => s.isActive.equals(true))).get();

  Future<Store?> store(String id) =>
      (select(stores)..where((s) => s.id.equals(id))).getSingleOrNull();

  Future<Store?> sellingPoint() => (select(stores)
        ..where((s) => s.isSellingPoint.equals(true) & s.isActive.equals(true))
        ..limit(1))
      .getSingleOrNull();

  Stream<Store?> watchSellingPoint() => (select(stores)
        ..where((s) => s.isSellingPoint.equals(true) & s.isActive.equals(true))
        ..limit(1))
      .watchSingleOrNull();

  Stream<Map<String, Store>> watchAllStoresById() =>
      select(stores).watch().map((rows) => {for (final s in rows) s.id: s});

  // ---- settings ----
  Future<Map<String, dynamic>?> setting(String key) async {
    final row = await (select(settings)..where((s) => s.key.equals(key)))
        .getSingleOrNull();
    if (row == null) return null;
    return _decode(row.value);
  }

  Stream<Map<String, dynamic>?> watchSetting(String key) =>
      (select(settings)..where((s) => s.key.equals(key)))
          .watchSingleOrNull()
          .map((row) => row == null ? null : _decode(row.value));

  static Map<String, dynamic>? _decode(String raw) {
    try {
      final v = jsonDecode(raw);
      return v is Map<String, dynamic> ? v : {'value': v};
    } on FormatException {
      return null;
    }
  }
}
