import 'package:drift/drift.dart';

/// StockMesh schema (v2). Money is INTEGER kobo, percentages INTEGER basis
/// points (7.5% = 750), timestamps INTEGER Unix ms.
///
/// Two kinds of synced data:
/// * **Reference data** (products, categories, parties, taxes, stores, staff,
///   settings): mutable rows. Every row carries `refVersion`, assigned by the
///   Hub's single writer when it accepts a change (0 = local, not yet
///   accepted). Clients catch up with "rows whose refVersion > N".
/// * **The event log** (`stock_events`): append-only. Stock movements, sale
///   and purchase headers, reversals and payments. Ordered only by the
///   Hub-assigned `hub_seq`.

class Products extends Table {
  TextColumn get id => text()(); // UUIDv7
  TextColumn get name => text()();
  TextColumn get sku => text().nullable()();
  TextColumn get barcode => text().nullable()();
  TextColumn get unit => text().withDefault(const Constant('pcs'))();
  TextColumn get categoryId => text().nullable()();
  IntColumn get costPrice => integer().withDefault(const Constant(0))();
  IntColumn get sellingPrice => integer().withDefault(const Constant(0))();
  IntColumn get lowStockThreshold => integer().withDefault(const Constant(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get refVersion => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get refVersion => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Customers and suppliers share one shape (SRS §2.4.5/§2.4.6), split by
/// [kind]: CUSTOMER | SUPPLIER.
class Parties extends Table {
  TextColumn get id => text()();
  TextColumn get kind => text()();
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get email => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get country => text().nullable()();
  TextColumn get state => text().nullable()();
  TextColumn get city => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get refVersion => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Tax')
class Taxes extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get rateBp => integer()(); // basis points: 7.5% = 750
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get refVersion => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Physical locations (SRS §2.5.1). Exactly one store — the one captured at
/// registration — is the selling point.
class Stores extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get country => text().nullable()();
  TextColumn get state => text().nullable()();
  TextColumn get city => text().nullable()();
  BoolColumn get isSellingPoint =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get refVersion => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Staff accounts (SRS §2.5.2). The salted PIN hash syncs to every paired
/// device so login works offline (SRS §2.2).
class Staff extends Table {
  TextColumn get staffRef => text()();
  TextColumn get fullName => text()();
  TextColumn get email => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get role => text()(); // OWNER|ADMIN|CASHIER|STOCK_TAKER
  TextColumn get pinHash => text()(); // "salt:hash" hex
  TextColumn get permissions =>
      text().withDefault(const Constant('[]'))(); // JSON list of keys
  TextColumn get storeIds =>
      text().withDefault(const Constant('[]'))(); // JSON list of store ids
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get refVersion => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {staffRef};
}

/// Business-wide settings that sync (company info, payment types, session
/// timeout…). [value] is JSON.
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  IntColumn get refVersion => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Reference-data edits made on a client, waiting for the Hub to accept them.
/// The edit is already applied to the local table (optimistic UI).
class RefOutbox extends Table {
  TextColumn get mutationId => text()(); // UUIDv7, idempotency key
  TextColumn get entity => text()();
  TextColumn get refId => text()();
  TextColumn get data => text()(); // JSON row
  TextColumn get staffRef => text()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {mutationId};
}

/// Append-only event log — the source of truth for stock and transactions.
/// Rows are never updated except to fill in `hubSeq` (NULL while pending →
/// assigned exactly once by the Hub sequencer).
///
/// Stock-moving events carry productId + storeId + a signed quantityDelta.
/// Header events (SALE_RECEIPT, PURCHASE_RECEIPT, reversals, payments) carry
/// no product; their details live in [payload] (JSON), with [partyId] and
/// [amount] promoted for balance queries.
class StockEvents extends Table {
  TextColumn get eventId => text()(); // UUIDv7 from originating device
  TextColumn get eventType => text()();
  TextColumn get productId => text().nullable()();
  TextColumn get storeId => text().nullable()();
  IntColumn get quantityDelta => integer().withDefault(const Constant(0))();
  IntColumn get unitPrice => integer().nullable()(); // kobo at time of event
  TextColumn get receiptId => text().nullable()(); // groups lines + header
  TextColumn get partyId => text().nullable()(); // customer / supplier
  IntColumn get amount =>
      integer().nullable()(); // signed change to the party's balance
  TextColumn get payload => text().nullable()(); // JSON details
  TextColumn get deviceId => text()();
  TextColumn get staffRef => text()();
  TextColumn get note => text().nullable()();
  IntColumn get createdAt => integer()(); // display only, NEVER for ordering
  IntColumn get hubSeq => integer().nullable().unique()();

  @override
  Set<Column> get primaryKey => {eventId};
}

/// Device registry — Hub-owned. `secretHash` holds the device's 32-byte
/// shared secret (hex): the frame encryption key.
class Devices extends Table {
  TextColumn get deviceId => text()();
  TextColumn get displayName => text()();
  TextColumn get role => text()(); // HUB|CLIENT
  TextColumn get secretHash => text()();
  BoolColumn get isRevoked => boolean().withDefault(const Constant(false))();
  IntColumn get lastSeenAt => integer().nullable()();
  IntColumn get lastAckedSeq => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {deviceId};
}

/// Projection cache — rebuildable from stock_events at any time:
/// quantity(product, store) = sum of deltas.
class StockLevels extends Table {
  TextColumn get productId => text()();
  TextColumn get storeId => text()();
  IntColumn get quantity => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {productId, storeId};
}

/// Device-local key/value store (never synced): identity, cursors, lockout
/// state, pending registration…
class AppState extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Hub-only: client mutation ids already applied, so a re-sent REF_SUBMIT
/// (after a lost REF_ACCEPT) can't re-apply a stale edit over a newer one.
class AppliedMutations extends Table {
  TextColumn get mutationId => text()();
  IntColumn get refVersion => integer()();

  @override
  Set<Column> get primaryKey => {mutationId};
}
