import 'package:json_annotation/json_annotation.dart';

import '../../data/db/database.dart';

part 'messages.g.dart';

/// Wire message types. String values are the envelope's `type` field.
abstract final class MsgType {
  static const hello = 'HELLO';
  static const helloAck = 'HELLO_ACK';
  static const helloReject = 'HELLO_REJECT';
  static const catchUp = 'CATCH_UP';
  static const eventSubmit = 'EVENT_SUBMIT';
  static const eventAccept = 'EVENT_ACCEPT';
  static const eventReject = 'EVENT_REJECT';
  static const eventBroadcast = 'EVENT_BROADCAST';
  static const refSubmit = 'REF_SUBMIT';
  static const refAccept = 'REF_ACCEPT';
  static const refReject = 'REF_REJECT';
  static const refUpdate = 'REF_UPDATE';
  static const ping = 'PING';
  static const pong = 'PONG';

  // Pairing. PAIR_REQUEST/PAIR_REJECT travel unencrypted; PAIR_ACCEPT seals
  // the device secret under a key only the QR holder can derive.
  static const pairRequest = 'PAIR_REQUEST';
  static const pairAccept = 'PAIR_ACCEPT';
  static const pairReject = 'PAIR_REJECT';
}

/// One event-log row on the wire. Field-for-field mirror of stock_events.
@JsonSerializable(fieldRename: FieldRename.snake)
class WireEvent {
  const WireEvent({
    required this.eventId,
    required this.eventType,
    this.productId,
    this.storeId,
    this.quantityDelta = 0,
    this.unitPrice,
    this.receiptId,
    this.partyId,
    this.amount,
    this.payload,
    required this.deviceId,
    required this.staffRef,
    this.note,
    required this.createdAt,
    this.hubSeq,
  });

  final String eventId;
  final String eventType;
  final String? productId;
  final String? storeId;
  final int quantityDelta;
  final int? unitPrice;
  final String? receiptId;
  final String? partyId;
  final int? amount;
  final String? payload;
  final String deviceId;
  final String staffRef;
  final String? note;
  final int createdAt;
  final int? hubSeq;

  factory WireEvent.fromJson(Map<String, dynamic> json) =>
      _$WireEventFromJson(json);
  Map<String, dynamic> toJson() => _$WireEventToJson(this);

  factory WireEvent.fromRow(StockEvent row) => WireEvent(
        eventId: row.eventId,
        eventType: row.eventType,
        productId: row.productId,
        storeId: row.storeId,
        quantityDelta: row.quantityDelta,
        unitPrice: row.unitPrice,
        receiptId: row.receiptId,
        partyId: row.partyId,
        amount: row.amount,
        payload: row.payload,
        deviceId: row.deviceId,
        staffRef: row.staffRef,
        note: row.note,
        createdAt: row.createdAt,
        hubSeq: row.hubSeq,
      );

  StockEvent toRow() => StockEvent(
        eventId: eventId,
        eventType: eventType,
        productId: productId,
        storeId: storeId,
        quantityDelta: quantityDelta,
        unitPrice: unitPrice,
        receiptId: receiptId,
        partyId: partyId,
        amount: amount,
        payload: payload,
        deviceId: deviceId,
        staffRef: staffRef,
        note: note,
        createdAt: createdAt,
        hubSeq: hubSeq,
      );

  WireEvent copyWith({int? hubSeq, String? deviceId}) => WireEvent(
        eventId: eventId,
        eventType: eventType,
        productId: productId,
        storeId: storeId,
        quantityDelta: quantityDelta,
        unitPrice: unitPrice,
        receiptId: receiptId,
        partyId: partyId,
        amount: amount,
        payload: payload,
        deviceId: deviceId ?? this.deviceId,
        staffRef: staffRef,
        note: note,
        createdAt: createdAt,
        hubSeq: hubSeq ?? this.hubSeq,
      );

  WireEvent withSeq(int seq) => copyWith(hubSeq: seq);
}

/// One reference row on the wire: its entity, id, Hub version and full
/// state (drift JSON).
@JsonSerializable(fieldRename: FieldRename.snake)
class WireRef {
  const WireRef({
    required this.entity,
    required this.id,
    required this.version,
    required this.data,
  });

  final String entity;
  final String id;
  final int version;
  final Map<String, dynamic> data;

  factory WireRef.fromJson(Map<String, dynamic> json) =>
      _$WireRefFromJson(json);
  Map<String, dynamic> toJson() => _$WireRefToJson(this);
}

/// A client's proposed change to a reference row.
@JsonSerializable(fieldRename: FieldRename.snake)
class WireRefMutation {
  const WireRefMutation({
    required this.mutationId,
    required this.entity,
    required this.id,
    required this.data,
    required this.staffRef,
  });

  final String mutationId;
  final String entity;
  final String id;
  final Map<String, dynamic> data;
  final String staffRef;

  factory WireRefMutation.fromJson(Map<String, dynamic> json) =>
      _$WireRefMutationFromJson(json);
  Map<String, dynamic> toJson() => _$WireRefMutationToJson(this);
}

// ---------------------------------------------------------------------------
// Payloads
// ---------------------------------------------------------------------------

@JsonSerializable(fieldRename: FieldRename.snake)
class HelloPayload {
  const HelloPayload({
    required this.deviceId,
    required this.lastAckedSeq,
    required this.lastRefVersion,
  });

  final String deviceId;
  final int lastAckedSeq;

  /// Highest reference version the client holds — the Hub sends only newer
  /// rows in CATCH_UP.
  final int lastRefVersion;

  factory HelloPayload.fromJson(Map<String, dynamic> json) =>
      _$HelloPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$HelloPayloadToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake)
class HelloAckPayload {
  const HelloAckPayload({
    required this.hubTimeMs,
    required this.latestSeq,
    required this.sessionId,
  });

  final int hubTimeMs;
  final int latestSeq;
  final String sessionId;

  factory HelloAckPayload.fromJson(Map<String, dynamic> json) =>
      _$HelloAckPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$HelloAckPayloadToJson(this);
}

/// HELLO_REJECT reasons.
abstract final class RejectReason {
  static const badAuth = 'BAD_AUTH';
  static const revoked = 'REVOKED';
  static const version = 'VERSION';
}

@JsonSerializable(fieldRename: FieldRename.snake)
class HelloRejectPayload {
  const HelloRejectPayload({required this.reason});

  final String reason;

  factory HelloRejectPayload.fromJson(Map<String, dynamic> json) =>
      _$HelloRejectPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$HelloRejectPayloadToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class CatchUpPayload {
  const CatchUpPayload({
    required this.events,
    required this.refs,
    required this.throughSeq,
    required this.done,
  });

  final List<WireEvent> events;
  final List<WireRef> refs;
  final int throughSeq;

  /// True on the final chunk — the client may flush its outboxes now.
  final bool done;

  factory CatchUpPayload.fromJson(Map<String, dynamic> json) =>
      _$CatchUpPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$CatchUpPayloadToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class EventSubmitPayload {
  const EventSubmitPayload({required this.events});

  final List<WireEvent> events;

  factory EventSubmitPayload.fromJson(Map<String, dynamic> json) =>
      _$EventSubmitPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$EventSubmitPayloadToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake)
class SeqAssignment {
  const SeqAssignment({required this.eventId, required this.hubSeq});

  final String eventId;
  final int hubSeq;

  factory SeqAssignment.fromJson(Map<String, dynamic> json) =>
      _$SeqAssignmentFromJson(json);
  Map<String, dynamic> toJson() => _$SeqAssignmentToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class EventAcceptPayload {
  const EventAcceptPayload({required this.assignments});

  final List<SeqAssignment> assignments;

  factory EventAcceptPayload.fromJson(Map<String, dynamic> json) =>
      _$EventAcceptPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$EventAcceptPayloadToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake)
class EventRejection {
  const EventRejection({required this.eventId, required this.reason});

  final String eventId;
  final String reason;

  factory EventRejection.fromJson(Map<String, dynamic> json) =>
      _$EventRejectionFromJson(json);
  Map<String, dynamic> toJson() => _$EventRejectionToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class EventRejectPayload {
  const EventRejectPayload({required this.rejections});

  final List<EventRejection> rejections;

  factory EventRejectPayload.fromJson(Map<String, dynamic> json) =>
      _$EventRejectPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$EventRejectPayloadToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class EventBroadcastPayload {
  const EventBroadcastPayload({required this.events});

  final List<WireEvent> events;

  factory EventBroadcastPayload.fromJson(Map<String, dynamic> json) =>
      _$EventBroadcastPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$EventBroadcastPayloadToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class RefSubmitPayload {
  const RefSubmitPayload({required this.mutations});

  final List<WireRefMutation> mutations;

  factory RefSubmitPayload.fromJson(Map<String, dynamic> json) =>
      _$RefSubmitPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$RefSubmitPayloadToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake)
class RefAcceptPayload {
  const RefAcceptPayload({required this.mutationIds});

  final List<String> mutationIds;

  factory RefAcceptPayload.fromJson(Map<String, dynamic> json) =>
      _$RefAcceptPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$RefAcceptPayloadToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class RefRejection {
  const RefRejection({
    required this.mutationId,
    required this.entity,
    required this.id,
    required this.reason,
    this.current,
  });

  final String mutationId;
  final String entity;
  final String id;
  final String reason;

  /// The Hub's current row, so the client can roll back. Null when the row
  /// doesn't exist at the Hub (the client deletes its optimistic copy).
  final WireRef? current;

  factory RefRejection.fromJson(Map<String, dynamic> json) =>
      _$RefRejectionFromJson(json);
  Map<String, dynamic> toJson() => _$RefRejectionToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class RefRejectPayload {
  const RefRejectPayload({required this.rejections});

  final List<RefRejection> rejections;

  factory RefRejectPayload.fromJson(Map<String, dynamic> json) =>
      _$RefRejectPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$RefRejectPayloadToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class RefUpdatePayload {
  const RefUpdatePayload({required this.refs});

  final List<WireRef> refs;

  factory RefUpdatePayload.fromJson(Map<String, dynamic> json) =>
      _$RefUpdatePayloadFromJson(json);
  Map<String, dynamic> toJson() => _$RefUpdatePayloadToJson(this);
}

/// The client proves it scanned the QR without revealing the token:
/// `proof = HMAC(token, "pair|device_id|pair_nonce")`.
@JsonSerializable(fieldRename: FieldRename.snake)
class PairRequestPayload {
  const PairRequestPayload({
    required this.deviceId,
    required this.deviceName,
    required this.pairNonce,
    required this.proof,
  });

  final String deviceId;
  final String deviceName;
  final String pairNonce;
  final String proof;

  factory PairRequestPayload.fromJson(Map<String, dynamic> json) =>
      _$PairRequestPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$PairRequestPayloadToJson(this);
}

/// The device secret, AES-GCM sealed under a key derived from the token.
@JsonSerializable(fieldRename: FieldRename.snake)
class PairAcceptPayload {
  const PairAcceptPayload({
    required this.sealedSecret,
    required this.businessName,
  });

  final String sealedSecret;
  final String businessName;

  factory PairAcceptPayload.fromJson(Map<String, dynamic> json) =>
      _$PairAcceptPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$PairAcceptPayloadToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake)
class PairRejectPayload {
  const PairRejectPayload({required this.reason});

  final String reason;

  factory PairRejectPayload.fromJson(Map<String, dynamic> json) =>
      _$PairRejectPayloadFromJson(json);
  Map<String, dynamic> toJson() => _$PairRejectPayloadToJson(this);
}
