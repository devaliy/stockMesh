/// Event taxonomy. The wire/DB value is [wire].
///
/// Stock events move quantity at one store and must respect [sign].
/// Header events carry no product: they describe a whole receipt, reversal
/// or payment (details in the event payload).
enum StockEventType {
  // --- stock-moving ---
  sale('SALE', DeltaSign.negative),
  purchase('PURCHASE', DeltaSign.positive),
  receive('RECEIVE', DeltaSign.positive), // legacy prototype type
  adjust('ADJUST', DeltaSign.any),
  countAdjust('COUNT_ADJUST', DeltaSign.any),
  saleReturn('RETURN', DeltaSign.positive), // reverses a SALE line
  purchaseReturn('PURCHASE_RETURN', DeltaSign.negative), // reverses PURCHASE
  transferOut('TRANSFER_OUT', DeltaSign.negative),
  transferIn('TRANSFER_IN', DeltaSign.positive),
  damage('DAMAGE', DeltaSign.negative),

  // --- headers (no product, zero delta) ---
  saleReceipt('SALE_RECEIPT', DeltaSign.none),
  purchaseReceipt('PURCHASE_RECEIPT', DeltaSign.none),
  saleReversal('SALE_REVERSAL', DeltaSign.none),
  purchaseReversal('PURCHASE_REVERSAL', DeltaSign.none),
  debtorReceipt('DEBTOR_RECEIPT', DeltaSign.none), // customer pays a debt
  creditorPayment('CREDITOR_PAYMENT', DeltaSign.none); // we pay a supplier

  const StockEventType(this.wire, this.sign);

  /// The exact string stored in stock_events.event_type and sent on the wire.
  final String wire;

  /// Sign constraint the Hub sequencer validates before accepting an event.
  final DeltaSign sign;

  bool get movesStock => sign != DeltaSign.none;

  static StockEventType? fromWire(String value) {
    for (final t in values) {
      if (t.wire == value) return t;
    }
    return null;
  }

  /// True when [delta] respects this type's sign rule. Stock events never
  /// carry zero; headers always do.
  bool allowsDelta(int delta) {
    return switch (sign) {
      DeltaSign.positive => delta > 0,
      DeltaSign.negative => delta < 0,
      DeltaSign.any => delta != 0,
      DeltaSign.none => delta == 0,
    };
  }
}

enum DeltaSign { positive, negative, any, none }

/// Device roles. A device is either the Hub (authoritative database + sync
/// server) or a Client (replica). Staff roles are separate — see [StaffRole].
enum DeviceRole {
  hub('HUB'),
  client('CLIENT');

  const DeviceRole(this.wire);
  final String wire;

  static DeviceRole? fromWire(String value) {
    for (final r in values) {
      if (r.wire == value) return r;
    }
    // Prototype pairings used the staff-ish names; they are all clients.
    if (value == 'ATTENDANT' || value == 'STOCKTAKER') return DeviceRole.client;
    return null;
  }
}
