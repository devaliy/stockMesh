import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'ref_outbox_dao.g.dart';

/// Client-side queue of reference-data edits awaiting Hub acceptance.
@DriftAccessor(tables: [RefOutbox])
class RefOutboxDao extends DatabaseAccessor<AppDatabase>
    with _$RefOutboxDaoMixin {
  RefOutboxDao(super.db);

  Future<void> add(RefOutboxCompanion row) => into(refOutbox).insert(row);

  Future<List<RefOutboxData>> pending() => (select(refOutbox)
        ..orderBy([(r) => OrderingTerm.asc(r.mutationId)]))
      .get();

  Stream<int> watchCount() {
    final c = countAll();
    return (selectOnly(refOutbox)..addColumns([c]))
        .watchSingle()
        .map((r) => r.read(c) ?? 0);
  }

  Future<void> remove(String mutationId) =>
      (delete(refOutbox)..where((r) => r.mutationId.equals(mutationId))).go();

  /// True while a local edit to this row is still unconfirmed — incoming Hub
  /// snapshots of the row must not clobber it.
  Future<bool> hasPendingFor(String entity, String refId) async {
    final row = await (select(refOutbox)
          ..where((r) => r.entity.equals(entity) & r.refId.equals(refId))
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }
}
