import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';

import '../core/result.dart';
import '../domain/inventory_service.dart';
import 'db/daos/app_state_dao.dart';
import 'db/database.dart';
import 'ref/ref_registry.dart';

/// Encrypted backup/restore (design.md §7).
///
/// File layout: `SMBK1` magic · 16-byte PBKDF2 salt · 12-byte AES-GCM nonce
/// · 16-byte MAC · ciphertext. The plaintext is a zip holding one JSON dump
/// of every table. The key derives from a backup password (8+ characters,
/// chosen when backing up) via PBKDF2-HMAC-SHA256, 200k rounds. A 4-digit
/// PIN is NOT used: 10,000 guesses would crack a stolen file in minutes.
/// Losing the password means losing the backup.
class BackupService {
  BackupService(this._db);

  static const _magic = [0x53, 0x4D, 0x42, 0x4B, 0x32]; // "SMBK2"
  static const minPasswordLength = 8;
  static const _iterations = 200000;

  final AppDatabase _db;

  Future<SecretKey> _deriveKey(String password, List<int> salt) {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: _iterations,
      bits: 256,
    );
    return pbkdf2.deriveKeyFromPassword(password: password, nonce: salt);
  }

  Future<Uint8List> createBackup(String password) async {
    if (password.length < minPasswordLength) {
      throw ArgumentError('Backup password must be at least $minPasswordLength characters');
    }
    final dump = await _dumpTables();
    final json = utf8.encode(jsonEncode(dump));

    final archive = Archive()
      ..addFile(ArchiveFile('stockmesh.json', json.length, json));
    final zipped = ZipEncoder().encode(archive);

    final algorithm = AesGcm.with256bits();
    final salt = algorithm.newNonce() + algorithm.newNonce(); // 24 → trim 16
    final saltBytes = salt.sublist(0, 16);
    final key = await _deriveKey(password, saltBytes);
    final box = await algorithm.encrypt(zipped, secretKey: key);

    final out = BytesBuilder()
      ..add(_magic)
      ..add(saltBytes)
      ..add(box.nonce)
      ..add(box.mac.bytes)
      ..add(box.cipherText);
    await _db.appStateDao.setInt(
        StateKeys.lastBackupAt, DateTime.now().millisecondsSinceEpoch);
    return out.toBytes();
  }

  Future<Result<String>> restoreBackup(
      Uint8List bytes, String password) async {
    if (bytes.length < 5 + 16 + 12 + 16 + 1) {
      return const Err('That file is not a StockMesh backup.');
    }
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) {
        return const Err('That file is not a StockMesh backup.');
      }
    }
    final salt = bytes.sublist(5, 21);
    final nonce = bytes.sublist(21, 33);
    final mac = bytes.sublist(33, 49);
    final cipherText = bytes.sublist(49);

    final algorithm = AesGcm.with256bits();
    final key = await _deriveKey(password, salt);
    final List<int> zipped;
    try {
      zipped = await algorithm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
      );
    } on SecretBoxAuthenticationError {
      return const Err('Wrong password for this backup.');
    }

    final Map<String, dynamic> dump;
    try {
      final archive = ZipDecoder().decodeBytes(zipped);
      final file = archive.findFile('stockmesh.json');
      if (file == null) return const Err('Backup is damaged.');
      dump = jsonDecode(utf8.decode(file.content as List<int>))
          as Map<String, dynamic>;
    } catch (_) {
      return const Err('Backup is damaged.');
    }

    try {
      await _loadTables(dump); // one transaction: a failure leaves no trace
    } on FormatException {
      return const Err('This backup was made by a newer or older StockMesh version.');
    } catch (_) {
      return const Err('Backup is damaged.');
    }
    // Rebuild the projection from the restored log (§7) — the projection in
    // the file is ignored on purpose: events are the only truth.
    await InventoryService(_db).rebuildProjection();
    final company = await _db.referenceDao.setting('company');
    return Ok((company?['businessName'] as String?) ?? '');
  }

  Future<Map<String, dynamic>> _dumpTables() async {
    return {
      'version': 2,
      'exported_at': DateTime.now().millisecondsSinceEpoch,
      for (final e in refEntities.values)
        'ref_${e.name}': await e.changedSince(_db, -1),
      'stock_events': [
        for (final e in await _db.eventsDao.allEvents()) e.toJson()
      ],
      'devices': [for (final d in await _db.devicesDao.getAll()) d.toJson()],
      'app_state': await _db.appStateDao.getAll(),
    };
  }

  Future<void> _loadTables(Map<String, dynamic> dump) async {
    if (dump['version'] != 2) {
      throw const FormatException('Unsupported backup version');
    }
    List<Map<String, dynamic>> rows(String key) => [
          for (final r in (dump[key] as List? ?? const []))
            (r as Map).cast<String, dynamic>()
        ];

    await _db.transaction(() async {
      await _db.wipeAll();
      for (final e in refEntities.values) {
        for (final row in rows('ref_${e.name}')) {
          await e.upsert(_db, row);
        }
      }
      for (final row in rows('stock_events')) {
        await _db
            .into(_db.stockEvents)
            .insert(StockEvent.fromJson(row).toCompanion(false));
      }
      // Old client pairings are invalid after restore: every device except
      // this Hub must re-pair.
      for (final row in rows('devices')) {
        final device = Device.fromJson(row);
        await _db.into(_db.devices).insert((device.role == 'HUB'
                ? device
                : device.copyWith(isRevoked: true))
            .toCompanion(false));
      }
      final state = (dump['app_state'] as Map?)?.cast<String, String>() ??
          const <String, String>{};
      const deviceLocal = {
        StateKeys.loginFailures,
        StateKeys.loginLockLevel,
        StateKeys.loginLockedUntil,
        StateKeys.pendingRegistration,
        StateKeys.pendingPinReset,
      };
      for (final entry in state.entries) {
        if (deviceLocal.contains(entry.key)) continue;
        await _db.appStateDao.set(entry.key, entry.value);
      }
      // Restore always lands on the Hub role.
      await _db.appStateDao.set(StateKeys.role, 'HUB');
      await _db.appStateDao.set(StateKeys.onboardingDone, '1');
    });
  }
}
