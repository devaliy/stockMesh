import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockmesh/data/ref/ref_registry.dart';
import 'package:stockmesh/domain/models/event_type.dart';
import 'package:stockmesh/security/message_auth.dart';
import 'package:stockmesh/sync/client/sync_client.dart';
import 'package:stockmesh/sync/protocol/codec.dart';
import 'package:stockmesh/sync/protocol/messages.dart';
import 'package:stockmesh/sync/transport/memory_transport.dart';
import 'package:stockmesh/data/db/database.dart';

import 'helpers/cluster.dart';

const _store = TestCluster.storeId;

WireEvent _receive(String id, int delta, {String device = 'client-1'}) =>
    WireEvent(
      eventId: id,
      productId: TestCluster.productId,
      storeId: _store,
      eventType: StockEventType.receive.wire,
      quantityDelta: delta,
      deviceId: device,
      staffRef: TestCluster.ownerRef,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );

void main() {
  late TestCluster cluster;

  setUp(() async {
    cluster = await TestCluster.create();
  });

  tearDown(() async => cluster.dispose());

  test('event submitted by C1 appears at C2 with a hub_seq', () async {
    final (c1, s1) = await cluster.addClient('client-1');
    final (c2, s2) = await cluster.addClient('client-2');
    s1.start();
    s2.start();
    await s1.untilLive();
    await s2.untilLive();

    await c1.move(TestCluster.productId, StockEventType.receive, 10,
        deviceId: 'client-1');
    await c1.move(TestCluster.productId, StockEventType.sale, -3,
        deviceId: 'client-1');

    await eventually(() async {
      final events = await c2.db.eventsDao.allEvents();
      return events.length == 2 && events.every((e) => e.hubSeq != null);
    });
    await eventually(() async => (await c1.db.eventsDao.pending()).isEmpty);
    await expectConverged([cluster.hub, c1, c2]);
    expect(await c2.db.projectionDao.quantityOf(TestCluster.productId, _store),
        7);
  });

  test('client offline during 50 events reconnects and converges', () async {
    final (c1, s1) = await cluster.addClient('client-1');
    final (c2, s2) = await cluster.addClient('client-2');
    s1.start();
    s2.start();
    await s1.untilLive();
    await s2.untilLive();

    await cluster.pairs.last.cut();

    for (var i = 0; i < 50; i++) {
      await cluster.hub.move(
          i.isEven ? TestCluster.productId : TestCluster.product2Id,
          StockEventType.receive,
          1 + (i % 5),
          deviceId: 'hub');
    }
    await eventually(
        () async => (await cluster.hub.db.eventsDao.pending()).isEmpty);

    await eventually(() async {
      final hubCount = await cluster.hub.db.eventsDao.count();
      return hubCount >= 50 && await c2.db.eventsDao.count() == hubCount;
    }, timeout: const Duration(seconds: 10));
    await expectConverged([cluster.hub, c1, c2]);
  });

  test('dropped ACK + resubmit: no duplicate, same hub_seq', () async {
    final (_, s1) = await cluster.addClient('client-1');
    s1.start();
    await s1.untilLive();

    final pair = cluster.pairs.last;
    final secret =
        (await cluster.hub.db.devicesDao.getById('client-1'))!.secretHash;
    String frame() => Codec.encode(
          type: MsgType.eventSubmit,
          deviceId: 'client-1',
          payload:
              EventSubmitPayload(events: [_receive('evt-dropped-ack', 7)])
                  .toJson(),
          keyHex: secret,
        );

    pair.dropToClient = true;
    pair.client.send(frame());
    await eventually(() async =>
        (await cluster.hub.db.eventsDao.getById('evt-dropped-ack')) != null);
    final firstSeq =
        (await cluster.hub.db.eventsDao.getById('evt-dropped-ack'))!.hubSeq;
    expect(firstSeq, isNotNull);

    pair.dropToClient = false;
    pair.client.send(frame());
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final events = await cluster.hub.db.eventsDao.allEvents();
    expect(events.where((e) => e.eventId == 'evt-dropped-ack'), hasLength(1));
    expect((await cluster.hub.db.eventsDao.getById('evt-dropped-ack'))!.hubSeq,
        firstSeq);
    expect(
        await cluster.hub.db.projectionDao
            .quantityOf(TestCluster.productId, _store),
        7);
  });

  test('interleaved concurrent submits: gapless hub_seq, same projections',
      () async {
    final (c1, s1) = await cluster.addClient('client-1');
    final (c2, s2) = await cluster.addClient('client-2');
    s1.start();
    s2.start();
    await s1.untilLive();
    await s2.untilLive();

    await Future.wait([
      for (var i = 0; i < 20; i++) ...[
        c1.move(TestCluster.productId, StockEventType.receive, 2,
            deviceId: 'client-1'),
        c2.move(TestCluster.product2Id, StockEventType.receive, 3,
            deviceId: 'client-2'),
      ]
    ]);

    await eventually(() async {
      return (await c1.db.eventsDao.pending()).isEmpty &&
          (await c2.db.eventsDao.pending()).isEmpty &&
          await cluster.hub.db.eventsDao.count() == 40 &&
          await c1.db.eventsDao.count() == 40 &&
          await c2.db.eventsDao.count() == 40;
    }, timeout: const Duration(seconds: 10));

    final seqs = (await cluster.hub.db.eventsDao.allEvents())
        .map((e) => e.hubSeq)
        .whereType<int>()
        .toList()
      ..sort();
    expect(seqs, List.generate(40, (i) => i + 1));
    await expectConverged([cluster.hub, c1, c2]);
    expect(
        await cluster.hub.db.projectionDao
            .quantityOf(TestCluster.productId, _store),
        40);
    expect(
        await cluster.hub.db.projectionDao
            .quantityOf(TestCluster.product2Id, _store),
        60);
  });

  test('the Hub stamps the authenticated device id, not the claimed one',
      () async {
    final (_, s1) = await cluster.addClient('client-1');
    await cluster.addClient('client-2');
    s1.start();
    await s1.untilLive();

    final secret =
        (await cluster.hub.db.devicesDao.getById('client-1'))!.secretHash;
    cluster.pairs.last.client.send(Codec.encode(
      type: MsgType.eventSubmit,
      deviceId: 'client-1',
      payload: EventSubmitPayload(
          events: [_receive('evt-spoof', 1, device: 'client-2')]).toJson(),
      keyHex: secret,
    ));
    await eventually(() async =>
        (await cluster.hub.db.eventsDao.getById('evt-spoof')) != null);
    expect((await cluster.hub.db.eventsDao.getById('evt-spoof'))!.deviceId,
        'client-1');
  });

  test('revoked device is told REVOKED and stops', () async {
    final (c1, s1) = await cluster.addClient('client-1');
    await cluster.hub.db.devicesDao.revoke('client-1');

    var revoked = false;
    final client = SyncClient(
      db: c1.db,
      inventoryService: c1.inventory,
      deviceId: s1.deviceId,
      secretHex: s1.secretHex,
      enablePing: false,
      backoff: (_) => const Duration(milliseconds: 10),
      onRevoked: () => revoked = true,
      connector: () async {
        final pair = MemoryTransportPair();
        cluster.pairs.add(pair);
        cluster.server.attach(pair.server);
        return pair.client;
      },
    );
    client.start();
    await eventually(() async => revoked);
    expect(client.state, ClientState.disconnected);
    await client.stop();
  });

  test('wrong secret gets nothing', () async {
    final (c1, _) = await cluster.addClient('client-1');
    final imposter = SyncClient(
      db: c1.db,
      inventoryService: c1.inventory,
      deviceId: 'client-1',
      secretHex: MessageAuth.randomSecretHex(),
      enablePing: false,
      backoff: (_) => const Duration(milliseconds: 50),
      connector: () async {
        final pair = MemoryTransportPair();
        cluster.pairs.add(pair);
        cluster.server.attach(pair.server);
        return pair.client;
      },
    );
    imposter.start();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(imposter.state, isNot(ClientState.live));
    expect(await c1.db.productsDao.getActive(), isEmpty,
        reason: 'no reference data may reach an unauthenticated device');
    await imposter.stop();
  });

  test('a tampered frame is dropped', () async {
    final (_, s1) = await cluster.addClient('client-1');
    s1.start();
    await s1.untilLive();

    final secret =
        (await cluster.hub.db.devicesDao.getById('client-1'))!.secretHash;
    final legit = jsonDecode(Codec.encode(
      type: MsgType.eventSubmit,
      deviceId: 'client-1',
      payload:
          EventSubmitPayload(events: [_receive('evt-tampered', 5)]).toJson(),
      keyHex: secret,
    )) as Map<String, dynamic>;
    final ct = legit['ct'] as String;
    final i = ct.length ~/ 2;
    legit['ct'] =
        ct.replaceRange(i, i + 1, ct[i] == 'A' ? 'B' : 'A');
    cluster.pairs.last.client.send(jsonEncode(legit));

    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(await cluster.hub.db.eventsDao.getById('evt-tampered'), isNull);
  });

  test('frames are encrypted: no product name crosses the wire in clear',
      () async {
    final (_, s1) = await cluster.addClient('client-1');
    s1.start();
    await s1.untilLive();
    // The catch-up carried product rows; nothing on the wire may contain
    // their names. Re-send a product update and watch the raw frames.
    final seen = <String>[];
    cluster.pairs.last.client.incoming.listen(seen.add);
    await cluster.hub.sequencer!.applySystemRef(
        RefEntityName.product,
        TestCluster.productId,
        productJson(TestCluster.productId, 'Secret Sauce'));
    await eventually(() async => seen.isNotEmpty);
    expect(seen.any((f) => f.contains('Secret Sauce')), isFalse);
  });

  group('reference data', () {
    test('catch-up delivers products, stores and staff', () async {
      final (c1, s1) = await cluster.addClient('client-1');
      s1.start();
      await s1.untilLive();
      expect(await c1.db.productsDao.getActive(), hasLength(2));
      expect(await c1.db.staffDao.getByRef(TestCluster.cashierRef), isNotNull);
      expect((await c1.db.referenceDao.sellingPoint())?.id, _store);
    });

    test('a Hub edit reaches live clients', () async {
      final (c1, s1) = await cluster.addClient('client-1');
      s1.start();
      await s1.untilLive();

      final owner = await cluster.hub.staff(TestCluster.ownerRef);
      final r = await cluster.hub.refs.save(
        entity: RefEntityName.product,
        id: TestCluster.productId,
        data: productJson(TestCluster.productId, 'Renamed', price: 9900),
        actor: owner,
      );
      expect(r.isOk, isTrue);
      await eventually(() async {
        final p = await c1.db.productsDao.getById(TestCluster.productId);
        return p?.name == 'Renamed' && p?.sellingPrice == 9900;
      });
    });

    test('a client edit is accepted, versioned and broadcast', () async {
      final (c1, s1) = await cluster.addClient('client-1');
      final (c2, s2) = await cluster.addClient('client-2');
      s1.start();
      s2.start();
      await s1.untilLive();
      await s2.untilLive();

      final owner = await c1.staff(TestCluster.ownerRef);
      final r = await c1.refs.save(
        entity: RefEntityName.product,
        id: 'product-new',
        data: productJson('product-new', 'Fresh bread'),
        actor: owner,
      );
      expect(r.isOk, isTrue);
      // Optimistic: visible locally before the Hub answers.
      expect(await c1.db.productsDao.getById('product-new'), isNotNull);

      await eventually(() async =>
          (await c2.db.productsDao.getById('product-new'))?.name ==
          'Fresh bread');
      await eventually(() async => (await c1.db.refOutboxDao.pending()).isEmpty);
      final onHub =
          (await cluster.hub.db.productsDao.getById('product-new'))!;
      expect(onHub.refVersion, greaterThan(0));
      expect(
          (await c1.db.productsDao.getById('product-new'))!.refVersion,
          onHub.refVersion);
    });

    test('a client edit refused by the Hub is rolled back', () async {
      final (c1, s1) = await cluster.addClient('client-1');
      s1.start();
      await s1.untilLive();

      // The cashier's phone believes it may rename a product (stale local
      // permissions): it writes optimistically and queues the change.
      final row = productJson(TestCluster.productId, 'Hacked name')
        ..['refVersion'] = 1;
      await refEntities[RefEntityName.product]!.upsert(c1.db, row);
      await c1.db.refOutboxDao.add(RefOutboxCompanion.insert(
        mutationId: 'mut-forbidden',
        entity: RefEntityName.product,
        refId: TestCluster.productId,
        data: jsonEncode(row),
        staffRef: TestCluster.cashierRef,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ));

      await eventually(() async =>
          (await c1.db.productsDao.getById(TestCluster.productId))?.name ==
          'Product ${TestCluster.productId}');
      expect(
          (await cluster.hub.db.productsDao.getById(TestCluster.productId))!
              .name,
          'Product ${TestCluster.productId}');
      await eventually(() async => (await c1.db.refOutboxDao.pending()).isEmpty);
      expect(cluster.notices, isNotEmpty);
    });

    test('client-side policy refuses a cashier edit immediately', () async {
      final (c1, s1) = await cluster.addClient('client-1');
      s1.start();
      await s1.untilLive();
      final cashier = await c1.staff(TestCluster.cashierRef);
      final r = await c1.refs.save(
        entity: RefEntityName.product,
        id: TestCluster.productId,
        data: productJson(TestCluster.productId, 'Nope'),
        actor: cashier,
      );
      expect(r.isOk, isFalse);
      expect(await c1.db.refOutboxDao.pending(), isEmpty);
    });

    test('edits made offline sync after reconnecting', () async {
      final (c1, s1) = await cluster.addClient('client-1');
      s1.start();
      await s1.untilLive();
      await cluster.pairs.last.cut();

      final owner = await c1.staff(TestCluster.ownerRef);
      await c1.refs.save(
        entity: RefEntityName.product,
        id: 'product-offline',
        data: productJson('product-offline', 'Made offline'),
        actor: owner,
      );
      await c1.move('product-offline', StockEventType.receive, 4,
          deviceId: 'client-1');

      await eventually(() async =>
          await cluster.hub.db.projectionDao
              .quantityOf('product-offline', _store) ==
          4, timeout: const Duration(seconds: 10));
      expect(await cluster.hub.db.productsDao.getById('product-offline'),
          isNotNull);
      await expectConverged([cluster.hub, c1]);
    });
  });
}
