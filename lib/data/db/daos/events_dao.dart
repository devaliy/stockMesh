import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'events_dao.g.dart';

/// Access to the append-only event log.
///
/// The ONLY permitted mutation of an existing row is filling in a NULL
/// `hub_seq` when the Hub confirms an event (plus deleting a pending event
/// the Hub rejected) — everything else is insert-only.
@DriftAccessor(tables: [StockEvents])
class EventsDao extends DatabaseAccessor<AppDatabase> with _$EventsDaoMixin {
  EventsDao(super.db);

  Future<StockEvent?> getById(String eventId) =>
      (select(stockEvents)..where((e) => e.eventId.equals(eventId)))
          .getSingleOrNull();

  Future<void> insertEvent(StockEventsCompanion row) =>
      into(stockEvents).insert(row);

  /// Outbox: locally-authored events the Hub has not sequenced yet, ordered
  /// by event_id (UUIDv7 ≈ authoring order on this device).
  Future<List<StockEvent>> pending() => (select(stockEvents)
        ..where((e) => e.hubSeq.isNull())
        ..orderBy([(e) => OrderingTerm.asc(e.eventId)]))
      .get();

  Stream<int> watchPendingCount() {
    final c = countAll();
    final q = selectOnly(stockEvents)
      ..addColumns([c])
      ..where(stockEvents.hubSeq.isNull());
    return q.watchSingle().map((row) => row.read(c) ?? 0);
  }

  Future<void> setHubSeq(String eventId, int seq) =>
      (update(stockEvents)..where((e) => e.eventId.equals(eventId)))
          .write(StockEventsCompanion(hubSeq: Value(seq)));

  Future<void> deleteById(String eventId) =>
      (delete(stockEvents)..where((e) => e.eventId.equals(eventId))).go();

  /// Highest hub_seq held locally (0 when none).
  Future<int> maxHubSeq() async {
    final maxSeq = stockEvents.hubSeq.max();
    final row =
        await (selectOnly(stockEvents)..addColumns([maxSeq])).getSingle();
    return row.read(maxSeq) ?? 0;
  }

  /// Sequenced events strictly after [seq], in hub_seq order.
  Future<List<StockEvent>> afterSeq(int seq, {int? limit}) {
    final q = select(stockEvents)
      ..where((e) => e.hubSeq.isNotNull() & e.hubSeq.isBiggerThanValue(seq))
      ..orderBy([(e) => OrderingTerm.asc(e.hubSeq)]);
    if (limit != null) q.limit(limit);
    return q.get();
  }

  Future<List<StockEvent>> byReceipt(String receiptId) =>
      (select(stockEvents)..where((e) => e.receiptId.equals(receiptId))).get();

  Stream<List<StockEvent>> watchByReceipt(String receiptId) =>
      (select(stockEvents)..where((e) => e.receiptId.equals(receiptId)))
          .watch();

  /// Events with created_at in [fromMs, toMs) — reporting only.
  Future<List<StockEvent>> inCreatedRange(int fromMs, int toMs) =>
      (select(stockEvents)
            ..where((e) =>
                e.createdAt.isBiggerOrEqualValue(fromMs) &
                e.createdAt.isSmallerThanValue(toMs)))
          .get();

  /// Header events of [type] (newest first) — sales / purchase history.
  Stream<List<StockEvent>> watchHeaders(String type, {int limit = 200}) =>
      (select(stockEvents)
            ..where((e) => e.eventType.equals(type))
            ..orderBy([(e) => OrderingTerm.desc(e.createdAt)])
            ..limit(limit))
          .watch();

  /// Events for one product, newest first (product history).
  Stream<List<StockEvent>> watchForProduct(String productId,
          {int limit = 50}) =>
      (select(stockEvents)
            ..where((e) => e.productId.equals(productId))
            ..orderBy([(e) => OrderingTerm.desc(e.createdAt)])
            ..limit(limit))
          .watch();

  /// Is there a reversal for this receipt already?
  Future<bool> isReversed(String receiptId) async {
    final rows = await (select(stockEvents)
          ..where((e) =>
              (e.eventType.equals('SALE_REVERSAL') |
                  e.eventType.equals('PURCHASE_REVERSAL')) &
              e.note.equals(receiptId)))
        .get();
    return rows.isNotEmpty;
  }

  Stream<Set<String>> watchReversedReceiptIds() => (select(stockEvents)
        ..where((e) =>
            e.eventType.equals('SALE_REVERSAL') |
            e.eventType.equals('PURCHASE_REVERSAL')))
      .watch()
      .map((rows) => {for (final r in rows) if (r.note != null) r.note!});

  /// Party balance = sum of `amount` over the party's events. Positive means
  /// the customer owes us / we owe the supplier.
  Stream<Map<String, int>> watchPartyBalances() {
    final total = stockEvents.amount.sum();
    final q = selectOnly(stockEvents)
      ..addColumns([stockEvents.partyId, total])
      ..where(stockEvents.partyId.isNotNull() & stockEvents.amount.isNotNull())
      ..groupBy([stockEvents.partyId]);
    return q.watch().map((rows) => {
          for (final r in rows)
            r.read(stockEvents.partyId)!: r.read(total) ?? 0,
        });
  }

  Future<int> partyBalance(String partyId) async {
    final total = stockEvents.amount.sum();
    final row = await (selectOnly(stockEvents)
          ..addColumns([total])
          ..where(stockEvents.partyId.equals(partyId)))
        .getSingle();
    return row.read(total) ?? 0;
  }

  Stream<List<StockEvent>> watchForParty(String partyId) =>
      (select(stockEvents)
            ..where((e) => e.partyId.equals(partyId))
            ..orderBy([(e) => OrderingTerm.desc(e.createdAt)]))
          .watch();

  Future<List<StockEvent>> allEvents() => select(stockEvents).get();

  Future<int> count() async {
    final c = countAll();
    final row = await (selectOnly(stockEvents)..addColumns([c])).getSingle();
    return row.read(c) ?? 0;
  }
}
