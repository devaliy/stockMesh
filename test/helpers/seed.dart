import 'package:stockmesh/data/db/database.dart';
import 'package:stockmesh/data/ref/ref_registry.dart';

import 'cluster.dart';

/// Writes reference rows straight into a single test database.
Future<List<String>> seedProducts(AppDatabase db, int count) async {
  final ids = <String>[];
  for (var i = 0; i < count; i++) {
    final id = 'product-$i';
    ids.add(id);
    await refEntities[RefEntityName.product]!
        .upsert(db, productJson(id, 'Product $i', price: 1000 + i * 100));
  }
  return ids;
}

Future<void> seedParty(AppDatabase db, String id, String kind) =>
    refEntities[RefEntityName.party]!.upsert(
        db,
        Party(
          id: id,
          kind: kind,
          name: 'Party $id',
          isActive: true,
          refVersion: 0,
          updatedAt: 1,
        ).toJson());
