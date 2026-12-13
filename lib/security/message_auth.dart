import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart'
    show Mac, SecretBox, SecretBoxAuthenticationError, SecretKeyData;
import 'package:cryptography/dart.dart';

/// Crypto building blocks for the wire protocol.
///
/// * Every frame after pairing is sealed with AES-256-GCM under the device's
///   32-byte secret. GCM authenticates as well as encrypts, so a frame that
///   fails to open is dropped: tampered, forged and eavesdropped frames are
///   all useless on the shop Wi-Fi.
/// * Pairing proves possession of the QR token with an HMAC and never sends
///   the token itself.
abstract final class MessageAuth {
  static final _random = Random.secure();

  static List<int> randomBytes(int n) =>
      List<int>.generate(n, (_) => _random.nextInt(256));

  /// 32 random bytes, hex — device secrets and pairing tokens.
  static String randomSecretHex() => hex(randomBytes(32));

  /// Random per-message nonce (16 bytes hex) — envelope id + AEAD context.
  static String nonce() => hex(randomBytes(16));

  static String hmacHex(String secretHex, String message) {
    final key = unhex(secretHex) ?? utf8.encode(secretHex);
    return Hmac(sha256, key).convert(utf8.encode(message)).toString();
  }

  /// Pairing proof: shows the client holds the token, bound to this device
  /// and request nonce.
  static String pairingProof({
    required String tokenHex,
    required String deviceId,
    required String pairNonce,
  }) =>
      hmacHex(tokenHex, 'pair|$deviceId|$pairNonce');

  /// Key that seals the device secret inside PAIR_ACCEPT. Derivable only by
  /// someone who knows the token (i.e. who scanned the QR).
  static String pairingKeyHex({
    required String tokenHex,
    required String pairNonce,
  }) =>
      hmacHex(tokenHex, 'pair-key|$pairNonce');

  /// AES-256-GCM seal. Output: base64(12-byte IV ‖ ciphertext ‖ 16-byte tag).
  static String seal(String keyHex, List<int> plaintext, String aad) {
    final key = unhex(keyHex);
    if (key == null || key.length != 32) {
      throw ArgumentError('Frame key must be 32 bytes hex');
    }
    final box = _gcm.encryptSync(
      plaintext,
      secretKeyData: SecretKeyData(key),
      nonce: randomBytes(12),
      aad: utf8.encode(aad),
    );
    return base64Encode([...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  /// Opens a [seal]ed blob; null when the key, AAD or bytes don't match.
  static List<int>? open(String keyHex, String sealedB64, String aad) {
    final key = unhex(keyHex);
    if (key == null || key.length != 32) return null;
    final Uint8List bytes;
    try {
      bytes = base64Decode(sealedB64);
    } on FormatException {
      return null;
    }
    if (bytes.length < 12 + 16) return null;
    try {
      return _gcm.decryptSync(
        SecretBox(
          bytes.sublist(12, bytes.length - 16),
          nonce: bytes.sublist(0, 12),
          mac: Mac(bytes.sublist(bytes.length - 16)),
        ),
        secretKeyData: SecretKeyData(key),
        aad: utf8.encode(aad),
      );
    } on SecretBoxAuthenticationError {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  // Pure-Dart AES-GCM from `cryptography`: same cipher and wire format as
  // before, roughly 9x faster than pointycastle's in benchmarks.
  static final _gcm = DartAesGcm.with256bits();

  /// Constant-time hex comparison.
  static bool verifyHex(String expected, String actual) {
    if (expected.length != actual.length) return false;
    var diff = 0;
    for (var i = 0; i < expected.length; i++) {
      diff |= expected.codeUnitAt(i) ^ actual.codeUnitAt(i);
    }
    return diff == 0;
  }

  static String hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static List<int>? unhex(String s) {
    if (s.isEmpty || s.length.isOdd) return null;
    final out = <int>[];
    for (var i = 0; i < s.length; i += 2) {
      final b = int.tryParse(s.substring(i, i + 2), radix: 16);
      if (b == null) return null;
      out.add(b);
    }
    return out;
  }
}
