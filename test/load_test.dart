import 'package:flutter_test/flutter_test.dart';
import 'package:stockmesh/domain/models/event_type.dart';

import 'helpers/cluster.dart';

/// Load test: 8 clients catching up on a 2,000-event log must all converge
/// in under 10 seconds.
void main() {
  test('8 clients x 2,000-event catch-up converges in < 10 s', () async {
    final cluster = await TestCluster.create();
    for (var i = 0; i < 2000; i++) {
      await cluster.hub.move(
          i.isEven ? TestCluster.productId : TestCluster.product2Id,
          StockEventType.receive,
          1 + (i % 7),
          deviceId: 'hub');
    }
    await eventually(
        () async => (await cluster.hub.db.eventsDao.pending()).isEmpty,
        timeout: const Duration(seconds: 30));
    expect(await cluster.hub.db.eventsDao.maxHubSeq(), 2000);

    final stopwatch = Stopwatch()..start();
    for (var i = 0; i < 8; i++) {
      final (_, client) = await cluster.addClient('load-client-$i');
      client.start();
    }
    await Future.wait(cluster.syncClients
        .map((c) => c.untilLive().timeout(const Duration(seconds: 10))));
    stopwatch.stop();

    for (final node in cluster.clients) {
      expect(await node.db.eventsDao.count(), 2000);
      expect(await node.db.eventsDao.maxHubSeq(), 2000);
    }
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 10)),
        reason: 'catch-up took ${stopwatch.elapsed}');
    final hubLevels = await levels(cluster.hub.db);
    for (final node in cluster.clients) {
      expect(await levels(node.db), hubLevels);
    }
    await cluster.dispose();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
