import 'dart:convert';

import 'models/business_settings.dart';

/// One product line on a sale or purchase.
class ReceiptLine {
  const ReceiptLine({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.unitPrice,
  });

  final String productId;
  final String name; // snapshot for receipts
  final int quantity; // positive units
  final int unitPrice; // kobo per unit

  int get total => quantity * unitPrice;

  Map<String, dynamic> toJson() => {
        'productId': productId,
        'name': name,
        'quantity': quantity,
        'unitPrice': unitPrice,
      };

  factory ReceiptLine.fromJson(Map<String, dynamic> j) => ReceiptLine(
        productId: j['productId'] as String,
        name: (j['name'] as String?) ?? '',
        quantity: j['quantity'] as int,
        unitPrice: j['unitPrice'] as int,
      );
}

/// A tax applied to a receipt, snapshotted (rate and amount at the time),
/// so editing or deleting the tax later never changes history.
class AppliedTax {
  const AppliedTax({
    required this.taxId,
    required this.name,
    required this.rateBp,
    required this.amount,
  });

  final String taxId;
  final String name;
  final int rateBp;
  final int amount;

  Map<String, dynamic> toJson() =>
      {'taxId': taxId, 'name': name, 'rateBp': rateBp, 'amount': amount};

  factory AppliedTax.fromJson(Map<String, dynamic> j) => AppliedTax(
        taxId: j['taxId'] as String,
        name: j['name'] as String,
        rateBp: j['rateBp'] as int,
        amount: j['amount'] as int,
      );
}

/// Money actually handed over, by method.
class Tender {
  const Tender(this.method, this.amount);

  final PaymentType method; // cash | card
  final int amount;

  Map<String, dynamic> toJson() => {'method': method.wire, 'amount': amount};

  factory Tender.fromJson(Map<String, dynamic> j) => Tender(
      PaymentType.fromWire(j['method'] as String) ?? PaymentType.cash,
      j['amount'] as int);
}

/// Totals for a receipt. Pure integer arithmetic.
class ReceiptTotals {
  const ReceiptTotals({
    required this.subtotal,
    required this.discount,
    required this.taxes,
  });

  final int subtotal;
  final int discount;
  final List<AppliedTax> taxes;

  int get taxable => subtotal - discount;
  int get taxTotal => taxes.fold(0, (a, t) => a + t.amount);
  int get total => taxable + taxTotal;

  /// [taxRates]: (id, name, basis points). Discount is clamped to subtotal.
  factory ReceiptTotals.compute({
    required List<ReceiptLine> lines,
    int discount = 0,
    List<(String, String, int)> taxRates = const [],
  }) {
    final subtotal = lines.fold(0, (a, l) => a + l.total);
    final d = discount.clamp(0, subtotal);
    final taxable = subtotal - d;
    return ReceiptTotals(
      subtotal: subtotal,
      discount: d,
      taxes: [
        for (final (id, name, bp) in taxRates)
          AppliedTax(
            taxId: id,
            name: name,
            rateBp: bp,
            amount: percentOf(taxable, bp),
          ),
      ],
    );
  }

  /// amount × bp / 10000, rounded half up, in integers.
  static int percentOf(int amount, int bp) => (amount * bp + 5000) ~/ 10000;
}

/// The JSON payload of a SALE_RECEIPT / PURCHASE_RECEIPT header event.
class ReceiptPayload {
  const ReceiptPayload({
    required this.storeId,
    required this.partyId,
    required this.lines,
    required this.totals,
    required this.paymentType,
    required this.tenders,
  });

  final String storeId;
  final String? partyId;
  final List<ReceiptLine> lines;
  final ReceiptTotals totals;
  final PaymentType paymentType;
  final List<Tender> tenders;

  int get paid => tenders.fold(0, (a, t) => a + t.amount);
  int get balance => totals.total - paid;

  String encode() => jsonEncode({
        'storeId': storeId,
        'partyId': partyId,
        'lines': [for (final l in lines) l.toJson()],
        'subtotal': totals.subtotal,
        'discount': totals.discount,
        'taxes': [for (final t in totals.taxes) t.toJson()],
        'total': totals.total,
        'paymentType': paymentType.wire,
        'tenders': [for (final t in tenders) t.toJson()],
        'paid': paid,
        'balance': balance,
      });

  static ReceiptPayload? decode(String? raw) {
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return ReceiptPayload(
        storeId: j['storeId'] as String,
        partyId: j['partyId'] as String?,
        lines: [
          for (final l in (j['lines'] as List))
            ReceiptLine.fromJson(l as Map<String, dynamic>)
        ],
        totals: ReceiptTotals(
          subtotal: j['subtotal'] as int,
          discount: j['discount'] as int,
          taxes: [
            for (final t in (j['taxes'] as List))
              AppliedTax.fromJson(t as Map<String, dynamic>)
          ],
        ),
        paymentType:
            PaymentType.fromWire(j['paymentType'] as String) ?? PaymentType.cash,
        tenders: [
          for (final t in (j['tenders'] as List))
            Tender.fromJson(t as Map<String, dynamic>)
        ],
      );
    } catch (_) {
      return null;
    }
  }
}

/// Payload of DEBTOR_RECEIPT / CREDITOR_PAYMENT.
class PaymentPayload {
  const PaymentPayload({required this.method, required this.amount, this.note});

  final PaymentType method;
  final int amount;
  final String? note;

  String encode() =>
      jsonEncode({'method': method.wire, 'amount': amount, 'note': note});

  static PaymentPayload? decode(String? raw) {
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return PaymentPayload(
        method: PaymentType.fromWire(j['method'] as String) ?? PaymentType.cash,
        amount: j['amount'] as int,
        note: j['note'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}
