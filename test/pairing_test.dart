import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:stockmesh/data/db/daos/app_state_dao.dart';
import 'package:stockmesh/data/db/database.dart';
import 'package:stockmesh/data/ref/ref_registry.dart';
import 'package:stockmesh/domain/models/business_settings.dart';
import 'package:stockmesh/security/message_auth.dart';
import 'package:stockmesh/security/pairing.dart';
import 'package:stockmesh/security/pin_hasher.dart';
import 'package:stockmesh/sync/transport/memory_transport.dart';
import 'package:stockmesh/sync/transport/transport.dart';

import 'helpers/test_db.dart';

void main() {
  late AppDatabase hubDb;
  late AppDatabase clientDb;
  late PairingService service;
  final wire = <String>[];

  setUp(() async {
    hubDb = testDb();
    clientDb = testDb();
    wire.clear();
    await refEntities[RefEntityName.setting]!.upsert(hubDb, {
      'key': SettingKeys.company,
      'value': '{"businessName":"Test Shop"}',
      'refVersion': 1,
      'updatedAt': 1,
    });
    service = PairingService(hubDb, localIp: () async => '192.168.1.7');
  });

  tearDown(() async {
    await hubDb.close();
    await clientDb.close();
  });

  /// Dials the Hub's pairing handler over a memory pipe, recording every
  /// frame in both directions.
  Future<Transport> connect(String host, int port) async {
    final pair = MemoryTransportPair();
    pair.client.incoming.listen(wire.add);
    var first = true;
    pair.server.incoming.listen((raw) {
      wire.add(raw);
      if (first) {
        first = false;
        unawaited(service.handle(pair.server, raw));
      }
    });
    return pair.client;
  }

  Future<PairOutcome> pairWith(PairingQr qr, {String deviceId = 'device-x'}) =>
      PairingClient(clientDb).pair(
        qr: qr,
        deviceId: deviceId,
        deviceName: 'Test phone',
        connect: connect,
        timeout: const Duration(seconds: 2),
      );

  test('valid token pairs the device; both sides hold the same secret',
      () async {
    final qr = await service.issueToken();
    expect(qr.ip, '192.168.1.7');
    final outcome = await pairWith(qr);

    expect(outcome.ok, isTrue, reason: outcome.error);
    expect(outcome.businessName, 'Test Shop');
    final device = (await hubDb.devicesDao.getById('device-x'))!;
    expect(device.role, 'CLIENT');
    final secret = await clientDb.appStateDao.get(StateKeys.ownSecret);
    expect(secret, device.secretHash);
    expect(secret, hasLength(64));
    expect(await clientDb.appStateDao.get(StateKeys.role), 'CLIENT');
  });

  test('neither the token nor the secret crosses the wire in clear', () async {
    final qr = await service.issueToken();
    await pairWith(qr);
    final secret = (await hubDb.devicesDao.getById('device-x'))!.secretHash;
    expect(wire, isNotEmpty);
    for (final frame in wire) {
      expect(frame.contains(qr.token), isFalse);
      expect(frame.contains(secret), isFalse);
    }
  });

  test('a used token is burned: replay is refused', () async {
    final qr = await service.issueToken();
    expect((await pairWith(qr)).ok, isTrue);
    final again = await pairWith(qr, deviceId: 'device-y');
    expect(again.ok, isFalse);
    expect(again.error, contains('expired'));
    expect(await hubDb.devicesDao.getById('device-y'), isNull);
  });

  test('an unknown token is refused', () async {
    final outcome = await pairWith(PairingQr(
        ip: '192.168.1.7', port: 1, token: MessageAuth.randomSecretHex()));
    expect(outcome.ok, isFalse);
    expect(await hubDb.devicesDao.getAll(), isEmpty);
  });

  test('a revoked device cannot re-pair even with a fresh token', () async {
    expect((await pairWith(await service.issueToken())).ok, isTrue);
    await hubDb.devicesDao.revoke('device-x');
    final again = await pairWith(await service.issueToken());
    expect(again.ok, isFalse);
    expect(again.error, contains('removed'));
  });

  test('no local IP means no QR', () async {
    final offline = PairingService(hubDb, localIp: () async => null);
    expect(offline.issueToken(), throwsA(isA<NoLocalIpException>()));
  });

  test('QR payload round-trips', () {
    const qr = PairingQr(ip: '192.168.1.7', port: 47800, token: 'abc123');
    final decoded = PairingQr.decode(qr.encode())!;
    expect(decoded.ip, '192.168.1.7');
    expect(decoded.port, 47800);
    expect(decoded.token, 'abc123');
    expect(PairingQr.decode('random text'), isNull);
    expect(PairingQr.decode('{"ip": 5}'), isNull);
  });

  test('PIN hashing verifies correct PINs and rejects wrong ones', () {
    final stored = PinHasher.hash('4821');
    expect(PinHasher.verify('4821', stored), isTrue);
    expect(PinHasher.verify('4822', stored), isFalse);
    expect(PinHasher.verify('4821', 'malformed'), isFalse);
    expect(PinHasher.hash('4821'), isNot(stored));
  });
}
