import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockmesh/data/db/database.dart';
import 'package:stockmesh/data/ref/ref_registry.dart';
import 'package:stockmesh/domain/models/event_type.dart';

import 'helpers/cluster.dart';

/// Property test: random interleavings of stock writes, product edits and
/// disconnects across 1 Hub + 2 clients must always converge: identical
/// event logs, projections and reference rows on every node, each projection
/// equal to the sum of its events.
///
/// Pass `--dart-define=CONVERGENCE_SEEDS=100` in CI for a deeper run.
const _seedCount = int.fromEnvironment('CONVERGENCE_SEEDS', defaultValue: 12);

const _products = [TestCluster.productId, TestCluster.product2Id];
const _stores = [TestCluster.storeId, 'store-2'];

Future<void> _runSeed(int seed) async {
  final random = Random(seed);
  final cluster = await TestCluster.create();
  await cluster.hub.sequencer!.applySystemRef(
    RefEntityName.store,
    'store-2',
    const Store(
      id: 'store-2',
      name: 'Warehouse',
      isSellingPoint: false,
      isActive: true,
      refVersion: 0,
      updatedAt: 1,
    ).toJson(),
  );

  final nodes = [cluster.hub];
  final ids = ['hub'];
  for (var i = 0; i < 2; i++) {
    final (node, client) = await cluster.addClient('client-$i');
    client.start();
    nodes.add(node);
    ids.add('client-$i');
  }
  for (final c in cluster.syncClients) {
    await c.untilLive();
  }

  final opCount = 30 + random.nextInt(30);
  for (var op = 0; op < opCount; op++) {
    final roll = random.nextInt(10);
    final w = random.nextInt(nodes.length);
    final node = nodes[w];
    if (roll < 7) {
      final type =
          random.nextBool() ? StockEventType.receive : StockEventType.adjust;
      final magnitude = 1 + random.nextInt(9);
      final delta = type == StockEventType.receive
          ? magnitude
          : (random.nextBool() ? magnitude : -magnitude);
      await node.move(_products[random.nextInt(_products.length)], type, delta,
          deviceId: ids[w], storeId: _stores[random.nextInt(_stores.length)]);
    } else if (roll < 8) {
      final owner = await node.staff(TestCluster.ownerRef);
      final id = _products[random.nextInt(_products.length)];
      await node.refs.save(
        entity: RefEntityName.product,
        id: id,
        data: productJson(id, 'Name $seed-$op', price: 100 * (op + 1)),
        actor: owner,
      );
    } else if (cluster.pairs.isNotEmpty) {
      await cluster.pairs[random.nextInt(cluster.pairs.length)].cut();
    }
    if (random.nextInt(4) == 0) {
      await Future<void>.delayed(Duration(milliseconds: random.nextInt(10)));
    }
  }

  Future<String> snapshot(AppDatabase db) async {
    final products = await db.productsDao.getActive();
    products.sort((a, b) => a.id.compareTo(b.id));
    final l = await levels(db);
    l.removeWhere((_, q) => q == 0);
    return '${await db.eventsDao.count()}|'
        '${(await db.eventsDao.pending()).length}|'
        '${await db.refOutboxDao.pending().then((p) => p.length)}|'
        '${products.map((p) => '${p.id}:${p.name}:${p.sellingPrice}').join(',')}|'
        '${(l.entries.toList()..sort((a, b) => a.key.compareTo(b.key))).join(',')}';
  }

  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (true) {
    final snaps = [for (final n in nodes) await snapshot(n.db)];
    final settled = snaps.toSet().length == 1 &&
        (await cluster.hub.db.eventsDao.pending()).isEmpty &&
        snaps.first.split('|')[1] == '0' &&
        snaps.first.split('|')[2] == '0';
    if (settled) break;
    if (DateTime.now().isAfter(deadline)) {
      fail('seed $seed did not converge:\n${snaps.join('\n')}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }

  await expectConverged(nodes);
  await cluster.dispose();
}

void main() {
  for (var seed = 1; seed <= _seedCount; seed++) {
    test('random interleaving converges (seed $seed)', () => _runSeed(seed),
        timeout: const Timeout(Duration(minutes: 2)));
  }
}
