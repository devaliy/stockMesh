import 'package:flutter_test/flutter_test.dart';
import 'package:stockmesh/core/result.dart';
import 'package:stockmesh/data/db/database.dart';
import 'package:stockmesh/domain/inventory_service.dart';
import 'package:stockmesh/domain/models/business_settings.dart';
import 'package:stockmesh/domain/models/event_type.dart';
import 'package:stockmesh/domain/receipt.dart';
import 'package:stockmesh/domain/sales_service.dart';
import 'package:stockmesh/domain/stock_service.dart';

import 'helpers/seed.dart';
import 'helpers/test_db.dart';

const _shop = 'shop';
const _warehouse = 'warehouse';
const _vat = [('vat', 'VAT', 750)];

void main() {
  late AppDatabase db;
  late InventoryService inventory;
  late SalesService sales;
  late StockService stock;
  late List<String> p;

  setUp(() async {
    db = testDb();
    inventory = InventoryService(db);
    sales = SalesService(db, inventory);
    stock = StockService(db, inventory);
    p = await seedProducts(db, 3);
    await seedParty(db, 'cust', 'CUSTOMER');
    await seedParty(db, 'supp', 'SUPPLIER');
    for (final id in p) {
      await inventory.recordLocalEvent(
          EventDraft(
              type: StockEventType.receive,
              productId: id,
              storeId: _shop,
              quantityDelta: 50),
          deviceId: 'd',
          staffRef: 's');
    }
  });

  tearDown(() async => db.close());

  ReceiptLine line(int i, int qty, int price) =>
      ReceiptLine(productId: p[i], name: 'P$i', quantity: qty, unitPrice: price);

  Future<Result<String>> sell(PaymentChoice payment,
          {String? customer, int discount = 0}) =>
      sales.recordSale(
        storeId: _shop,
        lines: [line(0, 2, 1000), line(2, 4, 1200)],
        discount: discount,
        taxRates: _vat,
        payment: payment,
        customerId: customer,
        deviceId: 'd',
        staffRef: 's',
      );

  group('receipt maths', () {
    test('percentOf rounds half up in integers', () {
      expect(ReceiptTotals.percentOf(10000, 750), 750);
      expect(ReceiptTotals.percentOf(1, 5000), 1); // 0.5 → 1
      expect(ReceiptTotals.percentOf(1, 4999), 0);
      expect(ReceiptTotals.percentOf(0, 750), 0);
    });

    test('discount comes off before tax and is clamped', () {
      final t = ReceiptTotals.compute(
          lines: [line(0, 2, 1000)], discount: 500, taxRates: _vat);
      expect(t.subtotal, 2000);
      expect(t.taxable, 1500);
      expect(t.taxTotal, 113); // 112.5 → 113
      expect(t.total, 1613);
      final over = ReceiptTotals.compute(lines: [line(0, 1, 1000)], discount: 5000);
      expect(over.discount, 1000);
      expect(over.total, 0);
    });

    test('payment choices resolve to tenders', () {
      expect(const PaymentChoice.full(PaymentType.cash).resolve(1000).requireValue
          .single.amount, 1000);
      expect(
          const PaymentChoice.split([
            Tender(PaymentType.cash, 400),
            Tender(PaymentType.card, 500)
          ]).resolve(1000).isOk,
          isFalse);
      expect(
          const PaymentChoice.part(amountNow: 1000, method: PaymentType.cash)
              .resolve(1000)
              .isOk,
          isFalse,
          reason: 'part payment must be less than the total');
      expect(const PaymentChoice.credit().resolve(1000).requireValue, isEmpty);
    });
  });

  test('a cash sale writes one header and negative lines', () async {
    final id = (await sell(const PaymentChoice.full(PaymentType.cash)))
        .requireValue;
    final events = await db.eventsDao.byReceipt(id);
    expect(events, hasLength(3));
    final header = events.singleWhere((e) => e.productId == null);
    expect(header.eventType, 'SALE_RECEIPT');
    expect(header.amount, isNull, reason: 'no customer, no balance');
    final payload = ReceiptPayload.decode(header.payload)!;
    expect(payload.totals.subtotal, 6800);
    expect(payload.totals.taxTotal, 510);
    expect(payload.balance, 0);
    expect(await db.projectionDao.quantityOf(p[0], _shop), 48);
    expect(await db.projectionDao.quantityOf(p[2], _shop), 46);
  });

  test('credit needs a customer, then shows as a debt', () async {
    expect((await sell(const PaymentChoice.credit())).isOk, isFalse);
    await sell(const PaymentChoice.credit(), customer: 'cust');
    expect(await db.eventsDao.partyBalance('cust'), 7310);
  });

  test('part payment leaves the remainder owing; receipts pay it down',
      () async {
    await sell(
        const PaymentChoice.part(amountNow: 2000, method: PaymentType.cash),
        customer: 'cust');
    expect(await db.eventsDao.partyBalance('cust'), 5310);

    final tooMuch = await sales.recordPartyPayment(
        isCustomer: true,
        partyId: 'cust',
        amount: 9999,
        method: PaymentType.cash,
        deviceId: 'd',
        staffRef: 's');
    expect(tooMuch.isOk, isFalse);

    await sales.recordPartyPayment(
        isCustomer: true,
        partyId: 'cust',
        amount: 5310,
        method: PaymentType.card,
        deviceId: 'd',
        staffRef: 's');
    expect(await db.eventsDao.partyBalance('cust'), 0);
  });

  test('reversal returns stock, cancels the debt, and only once', () async {
    final id = (await sell(const PaymentChoice.credit(), customer: 'cust'))
        .requireValue;
    final r = await sales.reverse(
        receiptId: id, reason: 'wrong items', deviceId: 'd', staffRef: 's');
    expect(r.isOk, isTrue);
    expect(await db.projectionDao.quantityOf(p[0], _shop), 50);
    expect(await db.eventsDao.partyBalance('cust'), 0);
    expect(await db.eventsDao.isReversed(id), isTrue);
    final again = await sales.reverse(
        receiptId: id, reason: 'again', deviceId: 'd', staffRef: 's');
    expect(again.isOk, isFalse);
  });

  test('a purchase on credit adds stock and a creditor balance', () async {
    final r = await sales.recordPurchase(
      storeId: _warehouse,
      lines: [line(1, 10, 800)],
      taxRates: const [],
      payment: const PaymentChoice.credit(),
      supplierId: 'supp',
      deviceId: 'd',
      staffRef: 's',
    );
    expect(r.isOk, isTrue);
    expect(await db.projectionDao.quantityOf(p[1], _warehouse), 10);
    expect(await db.eventsDao.partyBalance('supp'), 8000);
    await sales.recordPartyPayment(
        isCustomer: false,
        partyId: 'supp',
        amount: 3000,
        method: PaymentType.cash,
        deviceId: 'd',
        staffRef: 's');
    expect(await db.eventsDao.partyBalance('supp'), 5000);

    await sales.reverse(
        receiptId: r.requireValue, reason: 'returned', deviceId: 'd', staffRef: 's');
    expect(await db.projectionDao.quantityOf(p[1], _warehouse), 0);
    expect(await db.eventsDao.partyBalance('supp'), -3000,
        reason: 'the supplier now owes us what we already paid');
  });

  test('transfer moves stock and refuses more than is available', () async {
    final ok = await stock.transfer(
        fromStoreId: _shop,
        toStoreId: _warehouse,
        lines: [StockLine(p[0], 20)],
        deviceId: 'd',
        staffRef: 's');
    expect(ok.isOk, isTrue);
    expect(await db.projectionDao.quantityOf(p[0], _shop), 30);
    expect(await db.projectionDao.quantityOf(p[0], _warehouse), 20);
    expect(await db.projectionDao.totalOf(p[0]), 50);

    final tooMany = await stock.transfer(
        fromStoreId: _shop,
        toStoreId: _warehouse,
        lines: [StockLine(p[0], 31)],
        deviceId: 'd',
        staffRef: 's');
    expect(tooMany.isOk, isFalse);
    final same = await stock.transfer(
        fromStoreId: _shop,
        toStoreId: _shop,
        lines: [StockLine(p[0], 1)],
        deviceId: 'd',
        staffRef: 's');
    expect(same.isOk, isFalse);
  });

  test('a damaged write-off is recorded as DAMAGE', () async {
    final id = (await stock.adjust(
            storeId: _shop,
            productId: p[0],
            delta: -3,
            reason: AdjustReason.damaged,
            deviceId: 'd',
            staffRef: 's'))
        .requireValue;
    final e = (await db.eventsDao.getById(id))!;
    expect(e.eventType, 'DAMAGE');
    expect(await db.projectionDao.quantityOf(p[0], _shop), 47);
  });
}
