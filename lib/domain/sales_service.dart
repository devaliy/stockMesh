import 'dart:convert';

import '../core/ids.dart';
import '../core/result.dart';
import '../data/db/database.dart';
import 'inventory_service.dart';
import 'models/business_settings.dart';
import 'models/event_type.dart';
import 'receipt.dart';

/// How the customer (or we, for a purchase) is paying.
class PaymentChoice {
  const PaymentChoice.full(PaymentType method)
      : type = method,
        tenders = const [],
        partAmount = null,
        partMethod = method;

  const PaymentChoice.split(this.tenders)
      : type = PaymentType.split,
        partAmount = null,
        partMethod = PaymentType.cash;

  const PaymentChoice.part({required int amountNow, required PaymentType method})
      : type = PaymentType.part,
        tenders = const [],
        partAmount = amountNow,
        partMethod = method;

  const PaymentChoice.credit()
      : type = PaymentType.credit,
        tenders = const [],
        partAmount = null,
        partMethod = PaymentType.cash;

  final PaymentType type;
  final List<Tender> tenders; // split only
  final int? partAmount; // part only
  final PaymentType partMethod; // method for full / part

  bool get needsParty => type == PaymentType.credit || type == PaymentType.part;

  /// Resolves the tenders actually received for a receipt of [total].
  Result<List<Tender>> resolve(int total) {
    switch (type) {
      case PaymentType.cash:
      case PaymentType.card:
        return Ok(total == 0 ? const [] : [Tender(type, total)]);
      case PaymentType.split:
        final sum = tenders.fold(0, (a, t) => a + t.amount);
        if (tenders.length < 2 || tenders.any((t) => t.amount <= 0)) {
          return const Err('Split payment needs two or more amounts.');
        }
        if (sum != total) {
          return const Err('Split amounts must add up to the total.');
        }
        return Ok(tenders);
      case PaymentType.part:
        final now = partAmount ?? 0;
        if (now <= 0 || now >= total) {
          return const Err('Part payment must be more than zero and less than the total.');
        }
        return Ok([Tender(partMethod, now)]);
      case PaymentType.credit:
        return const Ok([]);
    }
  }
}

/// Sales, purchases, reversals and debt payments. Each operation appends a
/// header event plus line events sharing one receipt_id, atomically.
class SalesService {
  SalesService(this._db, this._inventory);

  final AppDatabase _db;
  final InventoryService _inventory;

  Future<Result<String>> recordSale({
    required String storeId,
    required List<ReceiptLine> lines,
    required int discount,
    required List<(String, String, int)> taxRates,
    required PaymentChoice payment,
    required String? customerId,
    required String deviceId,
    required String staffRef,
  }) =>
      _recordReceipt(
        headerType: StockEventType.saleReceipt,
        lineType: StockEventType.sale,
        lineSign: -1,
        storeId: storeId,
        lines: lines,
        discount: discount,
        taxRates: taxRates,
        payment: payment,
        partyId: customerId,
        partyLabel: 'customer',
        deviceId: deviceId,
        staffRef: staffRef,
      );

  Future<Result<String>> recordPurchase({
    required String storeId,
    required List<ReceiptLine> lines,
    required List<(String, String, int)> taxRates,
    required PaymentChoice payment,
    required String? supplierId,
    required String deviceId,
    required String staffRef,
  }) =>
      _recordReceipt(
        headerType: StockEventType.purchaseReceipt,
        lineType: StockEventType.purchase,
        lineSign: 1,
        storeId: storeId,
        lines: lines,
        discount: 0,
        taxRates: taxRates,
        payment: payment,
        partyId: supplierId,
        partyLabel: 'supplier',
        deviceId: deviceId,
        staffRef: staffRef,
      );

  Future<Result<String>> _recordReceipt({
    required StockEventType headerType,
    required StockEventType lineType,
    required int lineSign,
    required String storeId,
    required List<ReceiptLine> lines,
    required int discount,
    required List<(String, String, int)> taxRates,
    required PaymentChoice payment,
    required String? partyId,
    required String partyLabel,
    required String deviceId,
    required String staffRef,
  }) async {
    if (lines.isEmpty) return const Err('Add at least one item.');
    if (lines.any((l) => l.quantity <= 0)) {
      return const Err('Quantities must be positive.');
    }
    if (lines.any((l) => l.unitPrice < 0)) {
      return const Err('Prices cannot be negative.');
    }
    if (payment.needsParty && partyId == null) {
      return Err('Choose a $partyLabel for ${payment.type.label}.');
    }
    final totals =
        ReceiptTotals.compute(lines: lines, discount: discount, taxRates: taxRates);
    final tenders = payment.resolve(totals.total);
    if (tenders is Err<List<Tender>>) return Err(tenders.message);

    final payload = ReceiptPayload(
      storeId: storeId,
      partyId: partyId,
      lines: lines,
      totals: totals,
      paymentType: payment.type,
      tenders: tenders.requireValue,
    );
    final receiptId = newId();
    final result = await _inventory.recordLocalEvents(
      [
        EventDraft(
          type: headerType,
          receiptId: receiptId,
          storeId: null,
          partyId: partyId,
          amount: partyId == null ? null : payload.balance,
          payload: payload.encode(),
        ),
        for (final l in lines)
          EventDraft(
            type: lineType,
            productId: l.productId,
            storeId: storeId,
            quantityDelta: lineSign * l.quantity,
            unitPrice: l.unitPrice,
            receiptId: receiptId,
          ),
      ],
      deviceId: deviceId,
      staffRef: staffRef,
    );
    return result.when(ok: (_) => Ok(receiptId), err: (m) => Err(m));
  }

  /// Reverses a whole sale or purchase: stock goes back and any outstanding
  /// balance it created is cancelled. One reversal per receipt.
  Future<Result<String>> reverse({
    required String receiptId,
    required String reason,
    required String deviceId,
    required String staffRef,
  }) async {
    final events = await _db.eventsDao.byReceipt(receiptId);
    final header = events.where((e) =>
        e.eventType == StockEventType.saleReceipt.wire ||
        e.eventType == StockEventType.purchaseReceipt.wire);
    if (header.isEmpty) return const Err('Receipt not found.');
    if (await _db.eventsDao.isReversed(receiptId)) {
      return const Err('This receipt has already been reversed.');
    }
    final h = header.first;
    final isSale = h.eventType == StockEventType.saleReceipt.wire;
    final reversalId = newId();
    final drafts = <EventDraft>[
      EventDraft(
        type: isSale
            ? StockEventType.saleReversal
            : StockEventType.purchaseReversal,
        receiptId: reversalId,
        partyId: h.partyId,
        amount: h.amount == null ? null : -h.amount!,
        note: receiptId, // links the reversal to the original receipt
        payload: jsonEncode({'reason': reason, 'original': receiptId}),
      ),
      for (final line in events.where((e) => e.productId != null))
        EventDraft(
          type: isSale ? StockEventType.saleReturn : StockEventType.purchaseReturn,
          productId: line.productId,
          storeId: line.storeId,
          quantityDelta: -line.quantityDelta,
          unitPrice: line.unitPrice,
          receiptId: reversalId,
        ),
    ];
    final r = await _inventory.recordLocalEvents(drafts,
        deviceId: deviceId, staffRef: staffRef);
    return r.when(ok: (_) => Ok(reversalId), err: (m) => Err(m));
  }

  /// A customer pays down their balance (Debtors → Record Receipt) or we pay
  /// a supplier (Creditors → Record Payment).
  Future<Result<String>> recordPartyPayment({
    required bool isCustomer,
    required String partyId,
    required int amount,
    required PaymentType method,
    String? note,
    required String deviceId,
    required String staffRef,
  }) async {
    if (amount <= 0) return const Err('Enter an amount greater than zero.');
    final balance = await _db.eventsDao.partyBalance(partyId);
    if (amount > balance) {
      return const Err('The amount is more than the outstanding balance.');
    }
    final id = newId();
    final r = await _inventory.recordLocalEvent(
      EventDraft(
        type: isCustomer
            ? StockEventType.debtorReceipt
            : StockEventType.creditorPayment,
        receiptId: id,
        partyId: partyId,
        amount: -amount,
        payload: PaymentPayload(method: method, amount: amount, note: note).encode(),
        note: note,
      ),
      deviceId: deviceId,
      staffRef: staffRef,
    );
    return r.when(ok: (_) => Ok(id), err: (m) => Err(m));
  }
}
