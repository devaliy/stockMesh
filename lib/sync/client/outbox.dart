import 'dart:convert';

import '../../data/db/database.dart';
import '../protocol/messages.dart';

/// Client-side views of the two outboxes: pending events (hub_seq IS NULL)
/// and pending reference edits (ref_outbox rows).
class Outbox {
  Outbox(this._db);

  final AppDatabase _db;

  Future<List<WireEvent>> pendingEvents() async =>
      (await _db.eventsDao.pending()).map(WireEvent.fromRow).toList();

  Future<List<WireRefMutation>> pendingRefs() async => [
        for (final r in await _db.refOutboxDao.pending())
          WireRefMutation(
            mutationId: r.mutationId,
            entity: r.entity,
            id: r.refId,
            data: jsonDecode(r.data) as Map<String, dynamic>,
            staffRef: r.staffRef,
          ),
      ];

  Stream<int> watchPendingEvents() => _db.eventsDao.watchPendingCount();

  Stream<int> watchPendingRefs() => _db.refOutboxDao.watchCount();
}
