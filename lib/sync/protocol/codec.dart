import 'dart:convert';

import '../../security/message_auth.dart';
import 'messages.dart';

/// Protocol version. v2 = encrypted frames + reference-data sync.
/// HELLO_REJECT{VERSION} bounces mismatched peers.
const int kProtocolVersion = 2;

/// A parsed envelope. For encrypted frames [payload] is null until
/// [Codec.open] decrypts [sealed].
class Frame {
  const Frame({
    required this.v,
    required this.type,
    required this.deviceId,
    required this.nonce,
    this.payload,
    this.sealed,
  });

  final int v;
  final String type;
  final String deviceId;
  final String nonce;
  final Map<String, dynamic>? payload;
  final String? sealed;

  /// Additional authenticated data: binds version, type, sender and nonce
  /// to the ciphertext so none can be swapped.
  String get aad => '$v|$type|$deviceId|$nonce';
}

/// JSON envelope encode/decode.
///
/// ```json
/// {"v":2,"type":"EVENT_SUBMIT","device_id":"…","nonce":"…","ct":"<base64>"}
/// ```
/// Pairing frames carry a plaintext `payload` instead of `ct`.
abstract final class Codec {
  /// Builds a frame. With [keyHex] the payload is sealed (AES-256-GCM);
  /// without it (pairing only) it travels as plaintext.
  static String encode({
    required String type,
    required String deviceId,
    required Map<String, dynamic> payload,
    String? keyHex,
    String? nonce,
  }) {
    final n = nonce ?? MessageAuth.nonce();
    final envelope = <String, dynamic>{
      'v': kProtocolVersion,
      'type': type,
      'device_id': deviceId,
      'nonce': n,
    };
    if (keyHex == null) {
      envelope['payload'] = payload;
    } else {
      final aad = '$kProtocolVersion|$type|$deviceId|$n';
      envelope['ct'] =
          MessageAuth.seal(keyHex, utf8.encode(jsonEncode(payload)), aad);
    }
    return jsonEncode(envelope);
  }

  /// Parses an envelope without decrypting. Null on malformed input.
  static Frame? parse(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    final v = decoded['v'];
    final type = decoded['type'];
    final deviceId = decoded['device_id'];
    final nonce = decoded['nonce'];
    final payload = decoded['payload'];
    final ct = decoded['ct'];
    if (v is! int || type is! String || deviceId is! String || nonce is! String) {
      return null;
    }
    if (payload != null && payload is! Map<String, dynamic>) return null;
    if (ct != null && ct is! String) return null;
    if (payload == null && ct == null) return null;
    return Frame(
      v: v,
      type: type,
      deviceId: deviceId,
      nonce: nonce,
      payload: payload as Map<String, dynamic>?,
      sealed: ct as String?,
    );
  }

  /// Decrypts [frame] under [keyHex]. Null when it isn't sealed, or the key
  /// or any authenticated field doesn't match (tampering, wrong device).
  static Map<String, dynamic>? open(Frame frame, String keyHex) {
    final sealed = frame.sealed;
    if (sealed == null) return null;
    final bytes = MessageAuth.open(keyHex, sealed, frame.aad);
    if (bytes == null) return null;
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  /// Message types allowed to travel unencrypted.
  static bool isPairingType(String type) =>
      type == MsgType.pairRequest ||
      type == MsgType.pairAccept ||
      type == MsgType.pairReject;
}
