import 'package:drift/drift.dart';

import '../core/ids.dart';
import '../core/result.dart';
import '../data/db/database.dart';
import 'models/event_type.dart';

/// Draft of an event to append to the log. Domain services build these;
/// [InventoryService.recordLocalEvents] validates and writes them.
class EventDraft {
  const EventDraft({
    required this.type,
    this.productId,
    this.storeId,
    this.quantityDelta = 0,
    this.unitPrice,
    this.receiptId,
    this.partyId,
    this.amount,
    this.payload,
    this.note,
    this.eventId,
  });

  final StockEventType type;
  final String? productId;
  final String? storeId;
  final int quantityDelta;
  final int? unitPrice;
  final String? receiptId;
  final String? partyId;
  final int? amount;
  final String? payload;
  final String? note;
  final String? eventId; // tests only — normally minted fresh
}

/// Owns event creation and the stock_levels projection.
///
/// Invariants enforced here:
/// * Stock is never an editable number — every change is an immutable,
///   signed-delta event; stock_levels is a rebuildable cache.
/// * event_id is the idempotency key: applying checks the log first, inside
///   the same transaction as the projection update.
/// * Pending events (hub_seq NULL) count in the projection — deltas commute,
///   so optimistic totals equal post-sequencing totals.
class InventoryService {
  InventoryService(this._db);

  final AppDatabase _db;

  /// Validates [draft] in isolation. Shared by the local writer and the Hub
  /// sequencer so both enforce identical rules.
  static String? validateShape({
    required StockEventType type,
    required String? productId,
    required String? storeId,
    required int quantityDelta,
  }) {
    if (!type.allowsDelta(quantityDelta)) return 'BAD_DELTA';
    if (type.movesStock) {
      if (productId == null || storeId == null) return 'MISSING_PRODUCT_OR_STORE';
    } else if (productId != null) {
      return 'HEADER_WITH_PRODUCT';
    }
    return null;
  }

  /// Appends several locally-authored events atomically (a whole receipt
  /// commits or none of it does). Returns the written rows.
  Future<Result<List<StockEvent>>> recordLocalEvents(
    List<EventDraft> drafts, {
    required String deviceId,
    required String staffRef,
  }) async {
    if (drafts.isEmpty) return const Err('Nothing to record');
    for (final d in drafts) {
      final problem = validateShape(
        type: d.type,
        productId: d.productId,
        storeId: d.storeId,
        quantityDelta: d.quantityDelta,
      );
      if (problem != null) return Err('Invalid ${d.type.wire}: $problem');
      if (d.productId != null) {
        final product = await _db.productsDao.getById(d.productId!);
        if (product == null) return const Err('Unknown product');
      }
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    return _db.transaction(() async {
      final written = <StockEvent>[];
      for (final d in drafts) {
        final id = d.eventId ?? newId();
        final existing = await _db.eventsDao.getById(id);
        if (existing != null) {
          written.add(existing); // idempotent no-op
          continue;
        }
        await _db.eventsDao.insertEvent(StockEventsCompanion.insert(
          eventId: id,
          eventType: d.type.wire,
          productId: Value(d.productId),
          storeId: Value(d.storeId),
          quantityDelta: Value(d.quantityDelta),
          unitPrice: Value(d.unitPrice),
          receiptId: Value(d.receiptId),
          partyId: Value(d.partyId),
          amount: Value(d.amount),
          payload: Value(d.payload),
          deviceId: deviceId,
          staffRef: staffRef,
          note: Value(d.note),
          createdAt: now,
        ));
        if (d.type.movesStock) {
          await _db.projectionDao
              .applyDelta(d.productId!, d.storeId!, d.quantityDelta);
        }
        written.add((await _db.eventsDao.getById(id))!);
      }
      return Ok(written);
    });
  }

  /// Convenience for a single event.
  Future<Result<StockEvent>> recordLocalEvent(
    EventDraft draft, {
    required String deviceId,
    required String staffRef,
  }) async {
    final r = await recordLocalEvents([draft],
        deviceId: deviceId, staffRef: staffRef);
    return r.when(ok: (rows) => Ok(rows.first), err: (m) => Err(m));
  }

  /// Applies events that arrived from the Hub (CATCH_UP / EVENT_BROADCAST),
  /// already carrying hub_seq:
  /// * unknown event_id → insert + apply delta;
  /// * known event_id → only fill in hub_seq (own event confirmed).
  Future<void> applyRemoteEvents(List<StockEvent> events) async {
    if (events.isEmpty) return;
    await _db.transaction(() async {
      for (final e in events) {
        final existing = await _db.eventsDao.getById(e.eventId);
        if (existing != null) {
          if (existing.hubSeq == null && e.hubSeq != null) {
            await _db.eventsDao.setHubSeq(e.eventId, e.hubSeq!);
          }
          continue;
        }
        await _db.eventsDao.insertEvent(e.toCompanion(false));
        await _applyProjection(e);
      }
    });
  }

  Future<void> _applyProjection(StockEvent e) async {
    if (e.productId != null && e.storeId != null && e.quantityDelta != 0) {
      await _db.projectionDao.applyDelta(e.productId!, e.storeId!, e.quantityDelta);
    }
  }

  /// Confirms locally-authored events with their Hub-assigned numbers.
  Future<void> applyConfirmations(Map<String, int> assignments) async {
    if (assignments.isEmpty) return;
    await _db.transaction(() async {
      for (final entry in assignments.entries) {
        final existing = await _db.eventsDao.getById(entry.key);
        if (existing != null && existing.hubSeq == null) {
          await _db.eventsDao.setHubSeq(entry.key, entry.value);
        }
      }
    });
  }

  /// Removes a pending event the Hub refused and undoes its delta.
  Future<void> dropRejected(String eventId) async {
    await _db.transaction(() async {
      final e = await _db.eventsDao.getById(eventId);
      if (e == null || e.hubSeq != null) return;
      if (e.productId != null && e.storeId != null && e.quantityDelta != 0) {
        await _db.projectionDao.applyDelta(e.productId!, e.storeId!, -e.quantityDelta);
      }
      await _db.eventsDao.deleteById(eventId);
    });
  }

  /// Rebuilds stock_levels from scratch: truncate, then re-sum every event.
  Future<void> rebuildProjection() async {
    await _db.transaction(() async {
      await _db.projectionDao.truncate();
      final rows = await _db.customSelect(
        'SELECT product_id, store_id, SUM(quantity_delta) AS total '
        'FROM stock_events WHERE product_id IS NOT NULL AND store_id IS NOT NULL '
        'GROUP BY product_id, store_id',
        readsFrom: {_db.stockEvents},
      ).get();
      for (final row in rows) {
        await _db.into(_db.stockLevels).insert(StockLevelsCompanion.insert(
              productId: row.read<String>('product_id'),
              storeId: row.read<String>('store_id'),
              quantity: Value(row.read<int>('total')),
            ));
      }
    });
  }

  /// Physical count: compares [countedQty] with the projection at [storeId]
  /// and emits a COUNT_ADJUST closing the gap (raw count kept in note).
  Future<Result<StockEvent?>> recordCount({
    required String productId,
    required String storeId,
    required int countedQty,
    required String deviceId,
    required String staffRef,
  }) async {
    if (countedQty < 0) return const Err('Count cannot be negative');
    final expected = await _db.projectionDao.quantityOf(productId, storeId);
    final variance = countedQty - expected;
    if (variance == 0) return const Ok(null);
    final result = await recordLocalEvent(
      EventDraft(
        type: StockEventType.countAdjust,
        productId: productId,
        storeId: storeId,
        quantityDelta: variance,
        note: 'counted=$countedQty expected=$expected',
      ),
      deviceId: deviceId,
      staffRef: staffRef,
    );
    return result.when(ok: (e) => Ok(e), err: (m) => Err(m));
  }
}
