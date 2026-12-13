import 'dart:math';

import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:stockmesh/data/db/database.dart';
import 'package:stockmesh/domain/inventory_service.dart';
import 'package:stockmesh/domain/models/event_type.dart';

import 'helpers/seed.dart';
import 'helpers/test_db.dart';

const _a = 'store-a';
const _b = 'store-b';

Future<Map<String, int>> levelsOf(AppDatabase db) async {
  final rows = await db.projectionDao.getAll();
  return {for (final r in rows) '${r.productId}@${r.storeId}': r.quantity};
}

Future<Map<String, int>> sumsFromEvents(AppDatabase db) async {
  final sums = <String, int>{};
  for (final e in await db.eventsDao.allEvents()) {
    if (e.productId == null) continue;
    final k = '${e.productId}@${e.storeId}';
    sums[k] = (sums[k] ?? 0) + e.quantityDelta;
  }
  return sums;
}

void main() {
  late AppDatabase db;
  late InventoryService inventory;

  setUp(() {
    db = testDb();
    inventory = InventoryService(db);
  });

  tearDown(() async => db.close());

  Future<bool> record(StockEventType type, String? product, int delta,
      {String? store = _a, String? eventId}) async {
    final r = await inventory.recordLocalEvent(
      EventDraft(
          type: type,
          productId: product,
          storeId: store,
          quantityDelta: delta,
          eventId: eventId),
      deviceId: 'd',
      staffRef: 's',
    );
    return r.isOk;
  }

  test('random events then rebuild give identical per-store levels', () async {
    final products = await seedProducts(db, 5);
    final random = Random(42);
    const types = [
      StockEventType.receive,
      StockEventType.sale,
      StockEventType.adjust,
      StockEventType.damage,
      StockEventType.saleReturn,
      StockEventType.transferOut,
      StockEventType.transferIn,
    ];
    for (var i = 0; i < 300; i++) {
      final type = types[random.nextInt(types.length)];
      final m = random.nextInt(20) + 1;
      final delta = switch (type.sign) {
        DeltaSign.positive => m,
        DeltaSign.negative => -m,
        DeltaSign.any => random.nextBool() ? m : -m,
        DeltaSign.none => 0,
      };
      expect(
          await record(type, products[random.nextInt(products.length)], delta,
              store: random.nextBool() ? _a : _b),
          isTrue);
    }
    final before = await levelsOf(db);
    expect(before, await sumsFromEvents(db));
    await inventory.rebuildProjection();
    expect(await levelsOf(db), before);
  });

  test('double-applying the same event_id is a no-op', () async {
    final p = (await seedProducts(db, 1)).single;
    expect(await record(StockEventType.receive, p, 10, eventId: 'fixed'), isTrue);
    expect(await record(StockEventType.receive, p, 10, eventId: 'fixed'), isTrue);
    expect(await db.eventsDao.count(), 1);
    expect(await db.projectionDao.quantityOf(p, _a), 10);

    final event = (await db.eventsDao.allEvents()).single;
    final sequenced = event.copyWith(hubSeq: const Value(7));
    await inventory.applyRemoteEvents([sequenced]);
    await inventory.applyRemoteEvents([sequenced]);
    expect(await db.eventsDao.count(), 1);
    expect(await db.projectionDao.quantityOf(p, _a), 10);
    expect((await db.eventsDao.getById('fixed'))!.hubSeq, 7);
  });

  test('event shape and sign rules are enforced', () async {
    final p = (await seedProducts(db, 1)).single;
    expect(await record(StockEventType.sale, p, 5), isFalse);
    expect(await record(StockEventType.sale, p, -5), isTrue);
    expect(await record(StockEventType.receive, p, -5), isFalse);
    expect(await record(StockEventType.adjust, p, 0), isFalse);
    expect(await record(StockEventType.damage, p, -2), isTrue);
    expect(await record(StockEventType.receive, 'missing', 1), isFalse);
    expect(await record(StockEventType.receive, p, 1, store: null), isFalse,
        reason: 'stock events need a store');
    expect(await record(StockEventType.saleReceipt, p, 0, store: null), isFalse,
        reason: 'headers carry no product');
    expect(await record(StockEventType.saleReceipt, null, 0, store: null),
        isTrue);
  });

  test('a batch is atomic: one bad line writes nothing', () async {
    final p = (await seedProducts(db, 1)).single;
    final r = await inventory.recordLocalEvents([
      EventDraft(
          type: StockEventType.receive,
          productId: p,
          storeId: _a,
          quantityDelta: 3),
      const EventDraft(
          type: StockEventType.receive,
          productId: 'missing',
          storeId: _a,
          quantityDelta: 3),
    ], deviceId: 'd', staffRef: 's');
    expect(r.isOk, isFalse);
    expect(await db.eventsDao.count(), 0);
  });

  test('stock is tracked per store', () async {
    final p = (await seedProducts(db, 1)).single;
    await record(StockEventType.receive, p, 10, store: _a);
    await record(StockEventType.receive, p, 4, store: _b);
    expect(await db.projectionDao.quantityOf(p, _a), 10);
    expect(await db.projectionDao.quantityOf(p, _b), 4);
    expect(await db.projectionDao.totalOf(p), 14);
    expect(await db.projectionDao.storeHasStock(_b), isTrue);
  });

  test('recordCount emits COUNT_ADJUST closing the variance', () async {
    final p = (await seedProducts(db, 1)).single;
    await record(StockEventType.receive, p, 60);
    final r = await inventory.recordCount(
        productId: p, storeId: _a, countedQty: 57, deviceId: 'd', staffRef: 's');
    final event = r.requireValue!;
    expect(event.eventType, 'COUNT_ADJUST');
    expect(event.quantityDelta, -3);
    expect(event.note, contains('counted=57'));
    expect(await db.projectionDao.quantityOf(p, _a), 57);

    final noop = await inventory.recordCount(
        productId: p, storeId: _a, countedQty: 57, deviceId: 'd', staffRef: 's');
    expect(noop.requireValue, isNull);
    final negative = await inventory.recordCount(
        productId: p, storeId: _a, countedQty: -1, deviceId: 'd', staffRef: 's');
    expect(negative.isOk, isFalse);
  });

  test('a rejected local event is dropped and its delta undone', () async {
    final p = (await seedProducts(db, 1)).single;
    await record(StockEventType.receive, p, 5, eventId: 'bad');
    await inventory.dropRejected('bad');
    expect(await db.eventsDao.getById('bad'), isNull);
    expect(await db.projectionDao.quantityOf(p, _a), 0);
  });
}
