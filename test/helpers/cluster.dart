import 'package:flutter_test/flutter_test.dart';
import 'package:stockmesh/data/db/database.dart';
import 'package:stockmesh/data/ref/ref_registry.dart';
import 'package:stockmesh/domain/access_policy.dart';
import 'package:stockmesh/domain/inventory_service.dart';
import 'package:stockmesh/domain/models/event_type.dart';
import 'package:stockmesh/domain/models/staff_role.dart';
import 'package:stockmesh/domain/ref_service.dart';
import 'package:stockmesh/security/message_auth.dart';
import 'package:stockmesh/sync/client/sync_client.dart';
import 'package:stockmesh/sync/hub/hub_server.dart';
import 'package:stockmesh/sync/hub/sequencer.dart';
import 'package:stockmesh/sync/transport/memory_transport.dart';

import 'test_db.dart';

/// One simulated phone (Hub or client) with its own database.
class TestNode {
  TestNode(this.db, {required bool hub, Sequencer? sequencer})
      : inventory = InventoryService(db),
        sequencer = sequencer {
    refs = RefService(
      db,
      isHub: () async => hub,
      sequencer: () => this.sequencer!,
    );
  }

  final AppDatabase db;
  final InventoryService inventory;
  final Sequencer? sequencer;
  late final RefService refs;

  Future<StaffData> staff(String ref) async => (await db.staffDao.getByRef(ref))!;

  /// Records one stock movement at the default store.
  Future<void> move(String productId, StockEventType type, int delta,
      {required String deviceId,
      String staffRef = TestCluster.ownerRef,
      String storeId = TestCluster.storeId}) async {
    final r = await inventory.recordLocalEvent(
      EventDraft(
          type: type,
          productId: productId,
          storeId: storeId,
          quantityDelta: delta),
      deviceId: deviceId,
      staffRef: staffRef,
    );
    expect(r.isOk, isTrue, reason: 'local write must succeed');
  }

  Future<void> dispose() => db.close();
}

Map<String, dynamic> productJson(String id, String name, {int price = 1500}) =>
    Product(
      id: id,
      name: name,
      unit: 'pcs',
      costPrice: 1000,
      sellingPrice: price,
      lowStockThreshold: 0,
      isActive: true,
      refVersion: 0,
      updatedAt: 1,
    ).toJson();

Map<String, dynamic> staffJson(String ref, String name, StaffRole role) =>
    StaffData(
      staffRef: ref,
      fullName: name,
      role: role.wire,
      pinHash: 'salt:$ref',
      permissions: StaffAccess.encodePermissions(defaultPermissionsFor(role)),
      storeIds: StaffAccess.encodeList(const [TestCluster.storeId]),
      isActive: true,
      isDeleted: false,
      refVersion: 0,
      updatedAt: 1,
    ).toJson();

/// A Hub plus any number of clients joined by in-memory pipes.
class TestCluster {
  TestCluster._(this.hub, this.server);

  final TestNode hub;
  final HubServer server;
  final clients = <TestNode>[];
  final syncClients = <SyncClient>[];
  final pairs = <MemoryTransportPair>[];
  final notices = <String>[];

  static const productId = 'product-1';
  static const product2Id = 'product-2';
  static const storeId = 'store-1';
  static const ownerRef = 'owner';
  static const cashierRef = 'cashier';

  static Future<TestCluster> create() async {
    final db = testDb();
    final sequencer = Sequencer(db);
    final hub = TestNode(db, hub: true, sequencer: sequencer);
    await sequencer.applySystemRef(
      RefEntityName.store,
      storeId,
      Store(
        id: storeId,
        name: 'Main shop',
        isSellingPoint: true,
        isActive: true,
        refVersion: 0,
        updatedAt: 1,
      ).toJson(),
    );
    for (final id in [productId, product2Id]) {
      await sequencer.applySystemRef(
          RefEntityName.product, id, productJson(id, 'Product $id'));
    }
    await sequencer.applySystemRef(RefEntityName.staff, ownerRef,
        staffJson(ownerRef, 'Ada Owner', StaffRole.owner));
    await sequencer.applySystemRef(RefEntityName.staff, cashierRef,
        staffJson(cashierRef, 'Chidi Cashier', StaffRole.cashier));
    final server = HubServer(db: db, sequencer: sequencer)..start();
    return TestCluster._(hub, server);
  }

  /// Registers a device on the Hub and builds a client whose connector dials
  /// a fresh memory pipe into the server.
  Future<(TestNode, SyncClient)> addClient(String deviceId,
      {String? secret}) async {
    final deviceSecret = secret ?? MessageAuth.randomSecretHex();
    await hub.db.devicesDao.upsertDevice(DevicesCompanion.insert(
      deviceId: deviceId,
      displayName: deviceId,
      role: DeviceRole.client.wire,
      secretHash: deviceSecret,
    ));

    final node = TestNode(testDb(), hub: false);
    final client = SyncClient(
      db: node.db,
      inventoryService: node.inventory,
      deviceId: deviceId,
      secretHex: deviceSecret,
      enablePing: false,
      onNotice: notices.add,
      backoff: (_) => const Duration(milliseconds: 10),
      connector: () async {
        final pair = MemoryTransportPair();
        pairs.add(pair);
        server.attach(pair.server);
        return pair.client;
      },
    );
    clients.add(node);
    syncClients.add(client);
    return (node, client);
  }

  Future<void> dispose() async {
    for (final c in syncClients) {
      await c.stop();
    }
    await server.shutdown();
    for (final c in clients) {
      await c.dispose();
    }
    await hub.dispose();
  }
}

/// Polls until [condition] holds (drift streams and microtask transports
/// make the work genuinely asynchronous).
Future<void> eventually(Future<bool> Function() condition,
    {Duration timeout = const Duration(seconds: 5)}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (await condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  fail('condition not reached within $timeout');
}

/// Stock levels keyed by "product@store".
Future<Map<String, int>> levels(AppDatabase db) async {
  final rows = await db.projectionDao.getAll();
  return {for (final r in rows) '${r.productId}@${r.storeId}': r.quantity};
}

Future<void> expectConverged(List<TestNode> nodes) async {
  final reference = await levels(nodes.first.db);
  for (final node in nodes.skip(1)) {
    expect(await levels(node.db), reference,
        reason: 'all nodes must hold identical projections');
  }
  for (final node in nodes) {
    final before = await levels(node.db);
    await node.inventory.rebuildProjection();
    expect(await levels(node.db), before,
        reason: 'projection must equal the sum of events on every node');
  }
}
