import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockmesh/data/backup_service.dart';
import 'package:stockmesh/data/db/daos/app_state_dao.dart';
import 'package:stockmesh/data/db/database.dart';
import 'package:stockmesh/data/ref/ref_registry.dart';
import 'package:stockmesh/domain/inventory_service.dart';
import 'package:stockmesh/domain/models/business_settings.dart';
import 'package:stockmesh/domain/models/event_type.dart';
import 'package:stockmesh/domain/models/staff_role.dart';

import 'helpers/cluster.dart';
import 'helpers/test_db.dart';

const _password = 'correct horse';

void main() {
  test('backup on phone A restores on phone B; projection rebuilds', () async {
    final a = testDb();
    final inventoryA = InventoryService(a);
    await refEntities[RefEntityName.product]!
        .upsert(a, productJson('p1', 'Peak Milk', price: 45000));
    await refEntities[RefEntityName.staff]!
        .upsert(a, staffJson('owner', 'Ada Owner', StaffRole.owner));
    await refEntities[RefEntityName.setting]!.upsert(a, {
      'key': SettingKeys.company,
      'value': '{"businessName":"Mama Nkechi"}',
      'refVersion': 3,
      'updatedAt': 1,
    });
    await a.appStateDao.set(StateKeys.role, 'HUB');
    await a.appStateDao.setInt(StateKeys.loginFailures, 4);
    await a.devicesDao.upsertDevice(DevicesCompanion.insert(
        deviceId: 'hub-1', displayName: 'Hub', role: 'HUB', secretHash: ''));
    await a.devicesDao.upsertDevice(DevicesCompanion.insert(
        deviceId: 'client-1',
        displayName: 'Shop phone',
        role: 'CLIENT',
        secretHash: 'secret-hex'));

    for (final (type, delta) in [
      (StockEventType.receive, 60),
      (StockEventType.sale, -12)
    ]) {
      await inventoryA.recordLocalEvent(
          EventDraft(
              type: type, productId: 'p1', storeId: 's1', quantityDelta: delta),
          deviceId: 'hub-1',
          staffRef: 'owner');
    }

    expect(() => BackupService(a).createBackup('short'), throwsArgumentError);
    final bytes = await BackupService(a).createBackup(_password);
    expect(String.fromCharCodes(bytes.take(5)), 'SMBK2');
    expect(String.fromCharCodes(bytes).contains('Peak Milk'), isFalse,
        reason: 'the file is encrypted');

    final b = testDb();
    await refEntities[RefEntityName.product]!
        .upsert(b, productJson('stale', 'Left over'));
    final bad = await BackupService(b).restoreBackup(bytes, 'wrong password');
    expect(bad.isOk, isFalse);
    expect(await b.productsDao.getById('stale'), isNotNull,
        reason: 'a failed restore changes nothing');

    final good = await BackupService(b).restoreBackup(bytes, _password);
    expect(good.requireValue, 'Mama Nkechi');
    expect(await b.productsDao.getById('stale'), isNull,
        reason: 'restore replaces, not merges');
    expect(await b.eventsDao.count(), 2);
    expect(await b.projectionDao.quantityOf('p1', 's1'), 48);
    expect(await b.staffDao.getByRef('owner'), isNotNull);
    expect(await b.appStateDao.get(StateKeys.role), 'HUB');
    expect(await b.appStateDao.getInt(StateKeys.loginFailures), isNull,
        reason: 'lockout counters are device-local');

    expect((await b.devicesDao.getById('client-1'))!.isRevoked, isTrue);
    expect((await b.devicesDao.getById('hub-1'))!.isRevoked, isFalse);

    await a.close();
    await b.close();
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('corrupted backup bytes are rejected', () async {
    final db = testDb();
    final garbage = Uint8List.fromList(List.generate(200, (i) => i % 251));
    expect((await BackupService(db).restoreBackup(garbage, _password)).isOk,
        isFalse);
    await db.close();
  });
}
