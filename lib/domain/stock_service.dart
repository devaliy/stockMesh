import '../core/ids.dart';
import '../core/result.dart';
import '../data/db/database.dart';
import 'inventory_service.dart';
import 'models/event_type.dart';

/// One product and quantity in a transfer or adjustment.
class StockLine {
  const StockLine(this.productId, this.quantity);
  final String productId;
  final int quantity;
}

/// Why stock is being adjusted (stored in the event note).
enum AdjustReason {
  correction('Correction'),
  damaged('Damaged'),
  expired('Expired'),
  lost('Lost / stolen'),
  found('Found'),
  other('Other');

  const AdjustReason(this.label);
  final String label;
}

/// Transfers between stores and manual adjustments.
class StockService {
  StockService(this._db, this._inventory);

  final AppDatabase _db;
  final InventoryService _inventory;

  /// Moves stock from one store to another: a TRANSFER_OUT and TRANSFER_IN
  /// per line sharing one transfer id, committed together.
  Future<Result<String>> transfer({
    required String fromStoreId,
    required String toStoreId,
    required List<StockLine> lines,
    String? note,
    required String deviceId,
    required String staffRef,
  }) async {
    if (fromStoreId == toStoreId) {
      return const Err('Choose two different stores.');
    }
    if (lines.isEmpty || lines.any((l) => l.quantity <= 0)) {
      return const Err('Add at least one product with a positive quantity.');
    }
    for (final l in lines) {
      final available = await _db.projectionDao.quantityOf(l.productId, fromStoreId);
      if (l.quantity > available) {
        final p = await _db.productsDao.getById(l.productId);
        return Err('Only $available of ${p?.name ?? 'a product'} available to transfer.');
      }
    }
    final id = newId();
    final r = await _inventory.recordLocalEvents(
      [
        for (final l in lines) ...[
          EventDraft(
            type: StockEventType.transferOut,
            productId: l.productId,
            storeId: fromStoreId,
            quantityDelta: -l.quantity,
            receiptId: id,
            note: note,
          ),
          EventDraft(
            type: StockEventType.transferIn,
            productId: l.productId,
            storeId: toStoreId,
            quantityDelta: l.quantity,
            receiptId: id,
            note: note,
          ),
        ],
      ],
      deviceId: deviceId,
      staffRef: staffRef,
    );
    return r.when(ok: (_) => Ok(id), err: (m) => Err(m));
  }

  /// Manual adjustment: [delta] may be positive or negative.
  Future<Result<String>> adjust({
    required String storeId,
    required String productId,
    required int delta,
    required AdjustReason reason,
    String? note,
    required String deviceId,
    required String staffRef,
  }) async {
    if (delta == 0) return const Err('Enter a quantity to add or remove.');
    final type = reason == AdjustReason.damaged && delta < 0
        ? StockEventType.damage
        : StockEventType.adjust;
    final text = [reason.label, if (note != null && note.trim().isNotEmpty) note.trim()]
        .join(' — ');
    final r = await _inventory.recordLocalEvent(
      EventDraft(
        type: type,
        productId: productId,
        storeId: storeId,
        quantityDelta: delta,
        note: text,
      ),
      deviceId: deviceId,
      staffRef: staffRef,
    );
    return r.when(ok: (e) => Ok(e.eventId), err: (m) => Err(m));
  }
}
