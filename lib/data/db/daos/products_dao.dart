import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'products_dao.g.dart';

@DriftAccessor(tables: [Products])
class ProductsDao extends DatabaseAccessor<AppDatabase> with _$ProductsDaoMixin {
  ProductsDao(super.db);

  Stream<List<Product>> watchActive() {
    return (select(products)
          ..where((p) => p.isActive.equals(true))
          ..orderBy([(p) => OrderingTerm.asc(p.name)]))
        .watch();
  }

  /// Search by name substring, or exact SKU/barcode match. Optionally
  /// filtered to one category.
  Stream<List<Product>> watchSearch(String query, {String? categoryId}) {
    final q = query.trim();
    final like = '%${q.replaceAll('%', r'\%')}%';
    final sel = select(products)
      ..where((p) {
        Expression<bool> e = p.isActive.equals(true);
        if (q.isNotEmpty) {
          e = e & (p.name.like(like) | p.sku.equals(q) | p.barcode.equals(q));
        }
        if (categoryId != null) e = e & p.categoryId.equals(categoryId);
        return e;
      })
      ..orderBy([(p) => OrderingTerm.asc(p.name)]);
    return sel.watch();
  }

  Future<Product?> getById(String id) =>
      (select(products)..where((p) => p.id.equals(id))).getSingleOrNull();

  Stream<Product?> watchById(String id) =>
      (select(products)..where((p) => p.id.equals(id))).watchSingleOrNull();

  Future<Product?> getByBarcode(String code) => (select(products)
        ..where((p) => p.barcode.equals(code) & p.isActive.equals(true))
        ..limit(1))
      .getSingleOrNull();

  Future<List<Product>> getAll() => select(products).get();

  Future<List<Product>> getActive() =>
      (select(products)..where((p) => p.isActive.equals(true))).get();

  Future<List<Product>> byCategory(String categoryId) =>
      (select(products)..where((p) => p.categoryId.equals(categoryId))).get();

  Future<int> countActive() async {
    final c = countAll();
    final q = selectOnly(products)
      ..addColumns([c])
      ..where(products.isActive.equals(true));
    final row = await q.getSingle();
    return row.read(c) ?? 0;
  }
}
