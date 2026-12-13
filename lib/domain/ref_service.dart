import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import '../core/ids.dart';
import '../core/result.dart';
import '../data/db/database.dart';
import '../data/ref/ref_registry.dart';
import '../sync/hub/sequencer.dart';
import '../sync/protocol/messages.dart';
import 'access_policy.dart';

/// The one way reference data (products, categories, parties, taxes,
/// stores, staff, settings) gets written, so every edit syncs.
///
/// * On the **Hub** the edit goes straight through the [Sequencer] (gets a
///   version and is broadcast).
/// * On a **client** the edit is applied locally at once (optimistic UI) and
///   queued in the ref outbox; the sync client submits it when connected.
///   If the Hub refuses it, the client rolls back to the Hub's row.
///
/// The access policy runs here first, so the UI gets an immediate answer.
class RefService {
  RefService(this._db, {required this.isHub, required this.sequencer});

  final AppDatabase _db;
  final Future<bool> Function() isHub;
  final Sequencer Function() sequencer;

  Future<Map<String, dynamic>?> current(String entity, String id) =>
      refEntities[entity]!.get(_db, id);

  /// Saves [data] as the full new state of row [id] of [entity], authored by
  /// [actor].
  Future<Result<void>> save({
    required String entity,
    required String id,
    required Map<String, dynamic> data,
    required StaffData actor,
  }) async {
    final e = refEntities[entity];
    if (e == null) return Err('Unknown entity $entity');
    final before = await e.get(_db, id);
    final row = Map<String, dynamic>.from(data)
      ..['refVersion'] = before?['refVersion'] ?? 0
      ..['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
    if (!e.isWellFormed(row, id)) return const Err('Invalid data');

    final reason = checkRefMutation(StaffAccess(actor), entity, before, row);
    if (reason != null) return Err(describeReason(reason));

    if (await isHub()) {
      final r = await sequencer().applyRef(WireRefMutation(
        mutationId: newId(),
        entity: entity,
        id: id,
        data: row,
        staffRef: actor.staffRef,
      ));
      return switch (r) {
        RefApplied() => const Ok(null),
        RefRefused(:final reason) => Err(describeRefReason(reason)),
      };
    }

    await _db.transaction(() async {
      await e.upsert(_db, row);
      await _localCascades(entity, before, row);
      await _db.refOutboxDao.add(RefOutboxCompanion.insert(
        mutationId: newId(),
        entity: entity,
        refId: id,
        data: jsonEncode(row),
        staffRef: actor.staffRef,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ));
    });
    return const Ok(null);
  }

  /// Optimistic mirror of the Hub's cascades (it does them authoritatively
  /// and broadcasts the results).
  Future<void> _localCascades(String entity, Map<String, dynamic>? before,
      Map<String, dynamic> after) async {
    if (entity == RefEntityName.category &&
        before?['isActive'] == true &&
        after['isActive'] == false) {
      for (final p in await _db.productsDao.byCategory(after['id'] as String)) {
        await _db.into(_db.products).insertOnConflictUpdate(
            p.toCompanion(false).copyWith(categoryId: const Value(null)));
      }
    }
  }

  /// Hub-internal write with no policy check (registration, restore).
  Future<void> saveSystem(
      String entity, String id, Map<String, dynamic> data) async {
    final row = Map<String, dynamic>.from(data)
      ..['refVersion'] = 0
      ..['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
    await sequencer().applySystemRef(entity, id, row);
  }
}

String describeRefReason(String reason) => switch (reason) {
      'STORE_HAS_STOCK' =>
        'Transfer or clear the remaining stock in this store before deleting it.',
      'MALFORMED' => 'The change was not valid.',
      _ => describeReason(reason),
    };
