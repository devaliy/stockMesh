import 'dart:async';

import 'package:drift/drift.dart' show Value;

import '../../data/db/daos/app_state_dao.dart';
import '../../data/db/database.dart';
import '../../data/ref/ref_registry.dart';
import '../../domain/access_policy.dart';
import '../../domain/inventory_service.dart';
import '../../domain/models/event_type.dart';
import '../protocol/messages.dart';

/// Outcome of submitting one event to the sequencer.
sealed class SeqResult {
  const SeqResult();
}

class SeqAccepted extends SeqResult {
  const SeqAccepted(this.event, this.hubSeq, {required this.isNew});

  final WireEvent event; // as stored, with hub_seq
  final int hubSeq;

  /// False when the event already existed (idempotent re-submit) — such
  /// events are ACKed but not re-broadcast.
  final bool isNew;

  String get eventId => event.eventId;
}

class SeqRejected extends SeqResult {
  const SeqRejected(this.eventId, this.reason);

  final String eventId;
  final String reason;
}

/// Outcome of applying one reference mutation.
sealed class RefResult {
  const RefResult();
}

class RefApplied extends RefResult {
  const RefApplied(this.refs);

  /// The rows written (the target plus any cascades, e.g. products that lost
  /// a deleted category). Empty for an idempotent re-submit.
  final List<WireRef> refs;
}

class RefRefused extends RefResult {
  const RefRefused(this.reason, this.current);

  final String reason;
  final WireRef? current;
}

/// Events sequenced in one batch, and the session they came from (null for
/// the Hub's own writes) so it can be skipped when broadcasting.
class SequencedBatch {
  const SequencedBatch(this.events, this.originSessionId);
  final List<WireEvent> events;
  final String? originSessionId;
}

/// The Hub's single writer.
///
/// Every change to the shared state funnels through one async queue:
/// events get a gapless, monotonic `hub_seq`; reference mutations get a
/// monotonic `refVersion`. Nothing else on the Hub assigns either number,
/// which is what makes both orders total and gap-free.
class Sequencer {
  Sequencer(this._db);

  final AppDatabase _db;

  Future<void> _queue = Future.value();
  int? _nextSeq;
  int? _refSeq;

  final _eventsOut = StreamController<SequencedBatch>.broadcast(sync: true);
  final _refsOut = StreamController<List<WireRef>>.broadcast(sync: true);

  /// Newly sequenced events — the Hub server fans these out.
  Stream<SequencedBatch> get onSequenced => _eventsOut.stream;

  /// Newly written reference rows — broadcast to every client.
  Stream<List<WireRef>> get onRefsApplied => _refsOut.stream;

  Future<T> _enqueue<T>(Future<T> Function() job) {
    final result = _queue.then((_) => job());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  // ------------------------------------------------------------------ events

  /// Sequences a batch of events in order. [authenticatedDeviceId] (the
  /// session's proven identity) overrides whatever device_id the events
  /// claim, so one client cannot author events as another device.
  Future<List<SeqResult>> submitBatch(
    List<WireEvent> events, {
    String? authenticatedDeviceId,
    String? originSessionId,
  }) {
    return _enqueue(() async {
      final results = <SeqResult>[];
      final fresh = <WireEvent>[];
      for (final raw in events) {
        final event = authenticatedDeviceId == null
            ? raw
            : raw.copyWith(deviceId: authenticatedDeviceId);
        final r = await _processEvent(event);
        results.add(r);
        if (r is SeqAccepted && r.isNew) fresh.add(r.event);
      }
      if (fresh.isNotEmpty) {
        _eventsOut.add(SequencedBatch(fresh, originSessionId));
      }
      return results;
    });
  }

  Future<SeqResult> submit(WireEvent event, {String? authenticatedDeviceId}) async =>
      (await submitBatch([event], authenticatedDeviceId: authenticatedDeviceId))
          .single;

  Future<SeqResult> _processEvent(WireEvent event) async {
    // Dedup first — a replay returns its original assignment.
    final existing = await _db.eventsDao.getById(event.eventId);
    if (existing != null) {
      if (existing.hubSeq != null) {
        return SeqAccepted(WireEvent.fromRow(existing), existing.hubSeq!,
            isNew: false);
      }
      // The Hub's own optimistic write: number it now.
      final seq = await _nextHubSeq();
      await _db.eventsDao.setHubSeq(event.eventId, seq);
      _nextSeq = seq + 1;
      return SeqAccepted(WireEvent.fromRow(existing).withSeq(seq), seq,
          isNew: true);
    }

    final type = StockEventType.fromWire(event.eventType);
    if (type == null) return SeqRejected(event.eventId, 'UNKNOWN_TYPE');
    final shape = InventoryService.validateShape(
      type: type,
      productId: event.productId,
      storeId: event.storeId,
      quantityDelta: event.quantityDelta,
    );
    if (shape != null) return SeqRejected(event.eventId, shape);
    if (event.productId != null &&
        await _db.productsDao.getById(event.productId!) == null) {
      return SeqRejected(event.eventId, 'UNKNOWN_PRODUCT');
    }
    if (event.storeId != null &&
        await _db.referenceDao.store(event.storeId!) == null) {
      return SeqRejected(event.eventId, 'UNKNOWN_STORE');
    }
    // Events are facts that already happened in the shop (stock left the
    // shelf), so the Hub only requires a known author; permissions are
    // enforced at authoring time. Rejecting here would lose real sales.
    if (await _db.staffDao.getByRef(event.staffRef) == null) {
      return SeqRejected(event.eventId, PolicyReason.unknownStaff);
    }

    final seq = await _nextHubSeq();
    final stored = event.withSeq(seq);
    await _db.transaction(() async {
      await _db.eventsDao.insertEvent(stored.toRow().toCompanion(false));
      if (type.movesStock) {
        await _db.projectionDao
            .applyDelta(event.productId!, event.storeId!, event.quantityDelta);
      }
    });
    _nextSeq = seq + 1;
    return SeqAccepted(stored, seq, isNew: true);
  }

  Future<int> _nextHubSeq() async {
    if (_nextSeq != null) return _nextSeq!;
    return await _db.eventsDao.maxHubSeq() + 1;
  }

  /// Current highest assigned hub_seq.
  Future<int> latestSeq() async {
    if (_nextSeq != null) return _nextSeq! - 1;
    return _db.eventsDao.maxHubSeq();
  }

  // -------------------------------------------------------------- reference

  /// Applies a mutation submitted by [mutation.staffRef], checking the
  /// access policy. Idempotent by mutation id.
  Future<RefResult> applyRef(WireRefMutation mutation) =>
      _enqueue(() => _applyRef(mutation, enforcePolicy: true));

  /// Applies a Hub-internal write with no policy check — registration,
  /// restore and cascades only.
  Future<RefResult> applySystemRef(String entity, String id,
          Map<String, dynamic> data) =>
      _enqueue(() => _applyRef(
            WireRefMutation(
                mutationId: '', entity: entity, id: id, data: data, staffRef: ''),
            enforcePolicy: false,
          ));

  Future<RefResult> _applyRef(WireRefMutation m,
      {required bool enforcePolicy}) async {
    final entity = refEntities[m.entity];
    if (entity == null) return const RefRefused('UNKNOWN_ENTITY', null);

    final before = await entity.get(_db, m.id);
    WireRef? current() => before == null
        ? null
        : WireRef(
            entity: m.entity,
            id: m.id,
            version: (before['refVersion'] as int?) ?? 0,
            data: before);

    if (m.mutationId.isNotEmpty) {
      final done = await (_db.select(_db.appliedMutations)
            ..where((a) => a.mutationId.equals(m.mutationId)))
          .getSingleOrNull();
      if (done != null) return const RefApplied([]);
    }
    if (!entity.isWellFormed(m.data, m.id)) {
      return RefRefused('MALFORMED', current());
    }

    if (enforcePolicy) {
      final actor = await _db.staffDao.getByRef(m.staffRef);
      if (actor == null) return RefRefused(PolicyReason.unknownStaff, current());
      final access = StaffAccess(actor);
      if (!actor.isActive || actor.isDeleted) {
        return RefRefused(PolicyReason.forbidden, current());
      }
      final reason = checkRefMutation(access, m.entity, before, m.data);
      if (reason != null) return RefRefused(reason, current());
      // A store can only be deleted once its stock is cleared (FR-STORE-09).
      if (m.entity == RefEntityName.store &&
          before?['isActive'] == true &&
          m.data['isActive'] == false &&
          await _db.projectionDao.storeHasStock(m.id)) {
        return RefRefused('STORE_HAS_STOCK', current());
      }
    }

    final written = <WireRef>[];
    await _db.transaction(() async {
      written.add(await _write(entity, m.id, m.data));
      // FR-CATEGORY-06: a deleted category is cleared from its products.
      if (m.entity == RefEntityName.category &&
          before?['isActive'] == true &&
          m.data['isActive'] == false) {
        final productEntity = refEntities[RefEntityName.product]!;
        for (final p in await _db.productsDao.byCategory(m.id)) {
          final json = p.toJson()..['categoryId'] = null;
          written.add(await _write(productEntity, p.id, json));
        }
      }
      if (m.mutationId.isNotEmpty) {
        await _db.into(_db.appliedMutations).insert(AppliedMutationsCompanion(
              mutationId: Value(m.mutationId),
              refVersion: Value(written.first.version),
            ));
      }
    });
    _refsOut.add(written);
    return RefApplied(written);
  }

  Future<WireRef> _write(
      RefEntity entity, String id, Map<String, dynamic> data) async {
    final version = await _nextRefVersion();
    final stamped = Map<String, dynamic>.from(data)
      ..['refVersion'] = version
      ..['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
    await entity.upsert(_db, stamped);
    await _db.appStateDao.setInt(StateKeys.refSeq, version);
    return WireRef(entity: entity.name, id: id, version: version, data: stamped);
  }

  Future<int> _nextRefVersion() async {
    if (_refSeq == null) {
      final stored = await _db.appStateDao.getInt(StateKeys.refSeq) ?? 0;
      final held = await maxRefVersion(_db);
      _refSeq = stored > held ? stored : held;
    }
    _refSeq = _refSeq! + 1;
    return _refSeq!;
  }

  Future<void> dispose() async {
    await _eventsOut.close();
    await _refsOut.close();
  }
}

/// Watches the Hub's own pending local events (its "outbox") and feeds them
/// through the sequencer, so a sale rung up on the Hub gets a hub_seq and a
/// broadcast exactly like a client submission would.
class HubSelfSequencer {
  HubSelfSequencer(this._db, this._sequencer);

  final AppDatabase _db;
  final Sequencer _sequencer;

  StreamSubscription<int>? _watch;
  bool _draining = false;
  bool _again = false;

  void start() {
    _watch ??= _db.eventsDao.watchPendingCount().listen((count) {
      if (count > 0) _drain();
    });
  }

  Future<void> _drain() async {
    if (_draining) {
      _again = true;
      return;
    }
    _draining = true;
    try {
      do {
        _again = false;
        final pending = await _db.eventsDao.pending();
        if (pending.isEmpty) break;
        await _sequencer.submitBatch(pending.map(WireEvent.fromRow).toList());
      } while (_again);
    } finally {
      _draining = false;
    }
  }

  Future<void> stop() async {
    await _watch?.cancel();
    _watch = null;
  }
}
