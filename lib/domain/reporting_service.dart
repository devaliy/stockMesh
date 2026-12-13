import 'package:drift/drift.dart';

import '../data/db/database.dart';
import 'receipt.dart';

/// Aggregates for the Reports screen, read straight from the event log, so
/// they are reactive and need no bookkeeping. `created_at` is a display
/// timestamp: fine for human date ranges, never used for sync.
class ReportingService {
  ReportingService(this._db);

  final AppDatabase _db;

  static const _netLines = '''
    CASE WHEN e.event_type = 'SALE' THEN -e.quantity_delta
         WHEN e.event_type = 'RETURN' THEN -e.quantity_delta
         ELSE 0 END''';

  /// Net sales in [fromMs, toMs): receipts minus reversals, from header
  /// totals (so discounts and taxes are included).
  Stream<SalesSummary> watchSalesSummary(int fromMs, int toMs) {
    final q = _db.customSelect(
      '''
      SELECT e.event_type, e.payload, e.note FROM stock_events e
      WHERE e.event_type IN ('SALE_RECEIPT','SALE_REVERSAL')
        AND e.created_at >= ? AND e.created_at < ?
      ''',
      variables: [Variable.withInt(fromMs), Variable.withInt(toMs)],
      readsFrom: {_db.stockEvents},
    );
    return q.watch().asyncMap((rows) async {
      var gross = 0, tax = 0, discount = 0, receipts = 0, outstanding = 0;
      var reversed = 0;
      for (final r in rows) {
        if (r.read<String>('event_type') == 'SALE_RECEIPT') {
          final p = ReceiptPayload.decode(r.readNullable<String>('payload'));
          if (p == null) continue;
          gross += p.totals.total;
          tax += p.totals.taxTotal;
          discount += p.totals.discount;
          outstanding += p.balance;
          receipts++;
        } else {
          final original = r.readNullable<String>('note');
          if (original == null) continue;
          final header = (await _db.eventsDao.byReceipt(original))
              .where((e) => e.eventType == 'SALE_RECEIPT');
          final p = header.isEmpty ? null : ReceiptPayload.decode(header.first.payload);
          if (p != null) {
            reversed += p.totals.total;
            tax -= p.totals.taxTotal;
            discount -= p.totals.discount;
            outstanding -= p.balance;
          }
        }
      }
      final units = await _units(fromMs, toMs);
      return SalesSummary(
        revenueKobo: gross - reversed,
        reversedKobo: reversed,
        taxKobo: tax,
        discountKobo: discount,
        creditKobo: outstanding,
        unitsSold: units,
        receiptCount: receipts,
      );
    });
  }

  Future<int> _units(int fromMs, int toMs) async {
    final row = await _db.customSelect(
      'SELECT COALESCE(SUM($_netLines), 0) AS units FROM stock_events e '
      'WHERE e.created_at >= ? AND e.created_at < ?',
      variables: [Variable.withInt(fromMs), Variable.withInt(toMs)],
    ).getSingle();
    return row.read<int>('units');
  }

  Stream<List<ProductSales>> watchTopProducts(int fromMs, int toMs,
      {int limit = 5}) {
    final q = _db.customSelect(
      '''
      SELECT p.id, p.name,
        SUM($_netLines) AS units,
        SUM(($_netLines) * COALESCE(e.unit_price, 0)) AS revenue
      FROM stock_events e JOIN products p ON p.id = e.product_id
      WHERE e.event_type IN ('SALE','RETURN')
        AND e.created_at >= ? AND e.created_at < ?
      GROUP BY p.id, p.name
      HAVING units > 0
      ORDER BY revenue DESC
      LIMIT ?
      ''',
      variables: [
        Variable.withInt(fromMs),
        Variable.withInt(toMs),
        Variable.withInt(limit),
      ],
      readsFrom: {_db.stockEvents, _db.products},
    );
    return q.watch().map((rows) => [
          for (final r in rows)
            ProductSales(
              productId: r.read<String>('id'),
              name: r.read<String>('name'),
              unitsSold: r.read<int>('units'),
              revenueKobo: r.read<int>('revenue'),
            )
        ]);
  }

  /// Staff activity: receipts and net line revenue per staff member.
  Stream<List<StaffSales>> watchStaffSales(int fromMs, int toMs) {
    final q = _db.customSelect(
      '''
      SELECT e.staff_ref, COALESCE(s.full_name, e.staff_ref) AS name,
        SUM(($_netLines) * COALESCE(e.unit_price, 0)) AS revenue,
        COUNT(DISTINCT CASE WHEN e.event_type = 'SALE' THEN e.receipt_id END)
          AS receipts,
        COUNT(*) AS actions
      FROM stock_events e LEFT JOIN staff s ON s.staff_ref = e.staff_ref
      WHERE e.created_at >= ? AND e.created_at < ?
        AND e.event_type NOT IN ('SALE_RECEIPT','PURCHASE_RECEIPT')
      GROUP BY e.staff_ref ORDER BY revenue DESC
      ''',
      variables: [Variable.withInt(fromMs), Variable.withInt(toMs)],
      readsFrom: {_db.stockEvents, _db.staff},
    );
    return q.watch().map((rows) => [
          for (final r in rows)
            StaffSales(
              staffRef: r.read<String>('staff_ref'),
              name: r.read<String>('name'),
              revenueKobo: r.read<int>('revenue'),
              receiptCount: r.read<int>('receipts'),
              actionCount: r.read<int>('actions'),
            )
        ]);
  }

  /// Active products at or below their threshold, by total stock across
  /// stores (or at [storeId]).
  Stream<List<LowStockItem>> watchLowStock({String? storeId}) {
    final storeFilter = storeId == null ? '' : 'AND l.store_id = ?';
    final q = _db.customSelect(
      '''
      SELECT p.id, p.name, p.low_stock_threshold,
        COALESCE((SELECT SUM(l.quantity) FROM stock_levels l
                  WHERE l.product_id = p.id $storeFilter), 0) AS quantity
      FROM products p
      WHERE p.is_active = 1 AND p.low_stock_threshold > 0
        AND quantity <= p.low_stock_threshold
      ORDER BY quantity ASC
      ''',
      variables: [if (storeId != null) Variable.withString(storeId)],
      readsFrom: {_db.products, _db.stockLevels},
    );
    return q.watch().map((rows) => [
          for (final r in rows)
            LowStockItem(
              productId: r.read<String>('id'),
              name: r.read<String>('name'),
              quantity: r.read<int>('quantity'),
              threshold: r.read<int>('low_stock_threshold'),
            )
        ]);
  }

  /// Current stock per product (optionally one store), with cost value.
  Stream<List<StockRow>> watchCurrentStock({String? storeId}) {
    final storeFilter = storeId == null ? '' : 'AND l.store_id = ?';
    final q = _db.customSelect(
      '''
      SELECT p.id, p.name, p.cost_price, p.selling_price,
        COALESCE((SELECT SUM(l.quantity) FROM stock_levels l
                  WHERE l.product_id = p.id $storeFilter), 0) AS quantity
      FROM products p WHERE p.is_active = 1 ORDER BY p.name
      ''',
      variables: [if (storeId != null) Variable.withString(storeId)],
      readsFrom: {_db.products, _db.stockLevels},
    );
    return q.watch().map((rows) => [
          for (final r in rows)
            StockRow(
              productId: r.read<String>('id'),
              name: r.read<String>('name'),
              quantity: r.read<int>('quantity'),
              costPrice: r.read<int>('cost_price'),
              sellingPrice: r.read<int>('selling_price'),
            )
        ]);
  }

  Stream<int> watchStockValueKobo() {
    final q = _db.customSelect(
      '''
      SELECT COALESCE(SUM(l.quantity * p.cost_price), 0) AS value
      FROM stock_levels l JOIN products p ON p.id = l.product_id
      WHERE p.is_active = 1 AND l.quantity > 0
      ''',
      readsFrom: {_db.products, _db.stockLevels},
    );
    return q.watchSingle().map((row) => row.read<int>('value'));
  }

  // ------------------------------------------------------------------ CSV

  Future<String> salesCsv(int fromMs, int toMs) async {
    final events = await _db.eventsDao.inCreatedRange(fromMs, toMs);
    final staff = {for (final s in await _db.staffDao.getAll()) s.staffRef: s.fullName};
    final parties = {
      for (final p in await (_db.select(_db.parties)).get()) p.id: p.name
    };
    final b = StringBuffer(
        'date,receipt_id,type,customer,subtotal,discount,tax,total,payment_type,paid,balance,staff\r\n');
    for (final e in events) {
      if (e.eventType != 'SALE_RECEIPT') continue;
      final p = ReceiptPayload.decode(e.payload);
      if (p == null) continue;
      b.write([
        _date(e.createdAt),
        e.receiptId ?? '',
        'SALE',
        _esc(parties[p.partyId] ?? ''),
        p.totals.subtotal,
        p.totals.discount,
        p.totals.taxTotal,
        p.totals.total,
        p.paymentType.wire,
        p.paid,
        p.balance,
        _esc(staff[e.staffRef] ?? e.staffRef),
      ].join(','));
      b.write('\r\n');
    }
    for (final e in events) {
      if (e.eventType != 'SALE_REVERSAL') continue;
      b.write('${_date(e.createdAt)},${e.note ?? ''},REVERSAL,,,,,,,,,'
          '${_esc(staff[e.staffRef] ?? e.staffRef)}\r\n');
    }
    return b.toString();
  }

  Future<String> stockCsv({String? storeId}) async {
    final rows = await watchCurrentStock(storeId: storeId).first;
    final b = StringBuffer('product,quantity,cost_price,selling_price,stock_value\r\n');
    for (final r in rows) {
      b.write('${_esc(r.name)},${r.quantity},${r.costPrice},${r.sellingPrice},'
          '${r.quantity * r.costPrice}\r\n');
    }
    return b.toString();
  }

  Future<String> staffCsv(int fromMs, int toMs) async {
    final rows = await watchStaffSales(fromMs, toMs).first;
    final b = StringBuffer('staff,receipts,net_sales,actions\r\n');
    for (final r in rows) {
      b.write('${_esc(r.name)},${r.receiptCount},${r.revenueKobo},${r.actionCount}\r\n');
    }
    return b.toString();
  }

  String _date(int ms) => DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String();

  String _esc(String value) {
    if (value.contains(RegExp(r'[",\r\n]'))) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}

class SalesSummary {
  const SalesSummary({
    required this.revenueKobo,
    required this.reversedKobo,
    required this.taxKobo,
    required this.discountKobo,
    required this.creditKobo,
    required this.unitsSold,
    required this.receiptCount,
  });

  final int revenueKobo;
  final int reversedKobo;
  final int taxKobo;
  final int discountKobo;
  final int creditKobo;
  final int unitsSold;
  final int receiptCount;

  static const empty = SalesSummary(
      revenueKobo: 0,
      reversedKobo: 0,
      taxKobo: 0,
      discountKobo: 0,
      creditKobo: 0,
      unitsSold: 0,
      receiptCount: 0);
}

class ProductSales {
  const ProductSales({
    required this.productId,
    required this.name,
    required this.unitsSold,
    required this.revenueKobo,
  });

  final String productId;
  final String name;
  final int unitsSold;
  final int revenueKobo;
}

class StaffSales {
  const StaffSales({
    required this.staffRef,
    required this.name,
    required this.revenueKobo,
    required this.receiptCount,
    required this.actionCount,
  });

  final String staffRef;
  final String name;
  final int revenueKobo;
  final int receiptCount;
  final int actionCount;
}

class LowStockItem {
  const LowStockItem({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.threshold,
  });

  final String productId;
  final String name;
  final int quantity;
  final int threshold;
}

class StockRow {
  const StockRow({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.costPrice,
    required this.sellingPrice,
  });

  final String productId;
  final String name;
  final int quantity;
  final int costPrice;
  final int sellingPrice;
}
