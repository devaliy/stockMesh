import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'projection_dao.g.dart';

/// The stock_levels projection cache: quantity per (product, store), always
/// rebuildable as the sum of event deltas.
@DriftAccessor(tables: [StockLevels])
class ProjectionDao extends DatabaseAccessor<AppDatabase>
    with _$ProjectionDaoMixin {
  ProjectionDao(super.db);

  /// Adds [delta] to a product's quantity at [storeId] (upsert). Callers
  /// must already have guaranteed idempotence via the event log.
  Future<void> applyDelta(String productId, String storeId, int delta) async {
    await into(stockLevels).insert(
      StockLevelsCompanion.insert(
          productId: productId, storeId: storeId, quantity: Value(delta)),
      onConflict: DoUpdate(
        (old) => StockLevelsCompanion.custom(
          quantity: old.quantity + Variable<int>(delta),
        ),
      ),
    );
  }

  Future<int> quantityOf(String productId, String storeId) async {
    final row = await (select(stockLevels)
          ..where((l) =>
              l.productId.equals(productId) & l.storeId.equals(storeId)))
        .getSingleOrNull();
    return row?.quantity ?? 0;
  }

  /// Total across all stores.
  Future<int> totalOf(String productId) async {
    final sum = stockLevels.quantity.sum();
    final row = await (selectOnly(stockLevels)
          ..addColumns([sum])
          ..where(stockLevels.productId.equals(productId)))
        .getSingle();
    return row.read(sum) ?? 0;
  }

  /// productId → quantity at one store (or summed over all stores when
  /// [storeId] is null).
  Stream<Map<String, int>> watchLevels({String? storeId}) {
    final q = select(stockLevels);
    if (storeId != null) q.where((l) => l.storeId.equals(storeId));
    return q.watch().map((rows) {
      final out = <String, int>{};
      for (final r in rows) {
        out[r.productId] = (out[r.productId] ?? 0) + r.quantity;
      }
      return out;
    });
  }

  /// storeId → quantity for one product.
  Stream<Map<String, int>> watchProductByStore(String productId) =>
      (select(stockLevels)..where((l) => l.productId.equals(productId)))
          .watch()
          .map((rows) => {for (final r in rows) r.storeId: r.quantity});

  /// True when any product holds a positive quantity at [storeId].
  Future<bool> storeHasStock(String storeId) async {
    final row = await (select(stockLevels)
          ..where((l) =>
              l.storeId.equals(storeId) & l.quantity.isBiggerThanValue(0))
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  Future<List<StockLevel>> getAll() => select(stockLevels).get();

  Future<void> truncate() => delete(stockLevels).go();
}
