// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'messages.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

WireEvent _$WireEventFromJson(Map<String, dynamic> json) => WireEvent(
  eventId: json['event_id'] as String,
  eventType: json['event_type'] as String,
  productId: json['product_id'] as String?,
  storeId: json['store_id'] as String?,
  quantityDelta: (json['quantity_delta'] as num?)?.toInt() ?? 0,
  unitPrice: (json['unit_price'] as num?)?.toInt(),
  receiptId: json['receipt_id'] as String?,
  partyId: json['party_id'] as String?,
  amount: (json['amount'] as num?)?.toInt(),
  payload: json['payload'] as String?,
  deviceId: json['device_id'] as String,
  staffRef: json['staff_ref'] as String,
  note: json['note'] as String?,
  createdAt: (json['created_at'] as num).toInt(),
  hubSeq: (json['hub_seq'] as num?)?.toInt(),
);

Map<String, dynamic> _$WireEventToJson(WireEvent instance) => <String, dynamic>{
  'event_id': instance.eventId,
  'event_type': instance.eventType,
  'product_id': instance.productId,
  'store_id': instance.storeId,
  'quantity_delta': instance.quantityDelta,
  'unit_price': instance.unitPrice,
  'receipt_id': instance.receiptId,
  'party_id': instance.partyId,
  'amount': instance.amount,
  'payload': instance.payload,
  'device_id': instance.deviceId,
  'staff_ref': instance.staffRef,
  'note': instance.note,
  'created_at': instance.createdAt,
  'hub_seq': instance.hubSeq,
};

WireRef _$WireRefFromJson(Map<String, dynamic> json) => WireRef(
  entity: json['entity'] as String,
  id: json['id'] as String,
  version: (json['version'] as num).toInt(),
  data: json['data'] as Map<String, dynamic>,
);

Map<String, dynamic> _$WireRefToJson(WireRef instance) => <String, dynamic>{
  'entity': instance.entity,
  'id': instance.id,
  'version': instance.version,
  'data': instance.data,
};

WireRefMutation _$WireRefMutationFromJson(Map<String, dynamic> json) =>
    WireRefMutation(
      mutationId: json['mutation_id'] as String,
      entity: json['entity'] as String,
      id: json['id'] as String,
      data: json['data'] as Map<String, dynamic>,
      staffRef: json['staff_ref'] as String,
    );

Map<String, dynamic> _$WireRefMutationToJson(WireRefMutation instance) =>
    <String, dynamic>{
      'mutation_id': instance.mutationId,
      'entity': instance.entity,
      'id': instance.id,
      'data': instance.data,
      'staff_ref': instance.staffRef,
    };

HelloPayload _$HelloPayloadFromJson(Map<String, dynamic> json) => HelloPayload(
  deviceId: json['device_id'] as String,
  lastAckedSeq: (json['last_acked_seq'] as num).toInt(),
  lastRefVersion: (json['last_ref_version'] as num).toInt(),
);

Map<String, dynamic> _$HelloPayloadToJson(HelloPayload instance) =>
    <String, dynamic>{
      'device_id': instance.deviceId,
      'last_acked_seq': instance.lastAckedSeq,
      'last_ref_version': instance.lastRefVersion,
    };

HelloAckPayload _$HelloAckPayloadFromJson(Map<String, dynamic> json) =>
    HelloAckPayload(
      hubTimeMs: (json['hub_time_ms'] as num).toInt(),
      latestSeq: (json['latest_seq'] as num).toInt(),
      sessionId: json['session_id'] as String,
    );

Map<String, dynamic> _$HelloAckPayloadToJson(HelloAckPayload instance) =>
    <String, dynamic>{
      'hub_time_ms': instance.hubTimeMs,
      'latest_seq': instance.latestSeq,
      'session_id': instance.sessionId,
    };

HelloRejectPayload _$HelloRejectPayloadFromJson(Map<String, dynamic> json) =>
    HelloRejectPayload(reason: json['reason'] as String);

Map<String, dynamic> _$HelloRejectPayloadToJson(HelloRejectPayload instance) =>
    <String, dynamic>{'reason': instance.reason};

CatchUpPayload _$CatchUpPayloadFromJson(Map<String, dynamic> json) =>
    CatchUpPayload(
      events: (json['events'] as List<dynamic>)
          .map((e) => WireEvent.fromJson(e as Map<String, dynamic>))
          .toList(),
      refs: (json['refs'] as List<dynamic>)
          .map((e) => WireRef.fromJson(e as Map<String, dynamic>))
          .toList(),
      throughSeq: (json['through_seq'] as num).toInt(),
      done: json['done'] as bool,
    );

Map<String, dynamic> _$CatchUpPayloadToJson(CatchUpPayload instance) =>
    <String, dynamic>{
      'events': instance.events.map((e) => e.toJson()).toList(),
      'refs': instance.refs.map((e) => e.toJson()).toList(),
      'through_seq': instance.throughSeq,
      'done': instance.done,
    };

EventSubmitPayload _$EventSubmitPayloadFromJson(Map<String, dynamic> json) =>
    EventSubmitPayload(
      events: (json['events'] as List<dynamic>)
          .map((e) => WireEvent.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$EventSubmitPayloadToJson(EventSubmitPayload instance) =>
    <String, dynamic>{
      'events': instance.events.map((e) => e.toJson()).toList(),
    };

SeqAssignment _$SeqAssignmentFromJson(Map<String, dynamic> json) =>
    SeqAssignment(
      eventId: json['event_id'] as String,
      hubSeq: (json['hub_seq'] as num).toInt(),
    );

Map<String, dynamic> _$SeqAssignmentToJson(SeqAssignment instance) =>
    <String, dynamic>{'event_id': instance.eventId, 'hub_seq': instance.hubSeq};

EventAcceptPayload _$EventAcceptPayloadFromJson(Map<String, dynamic> json) =>
    EventAcceptPayload(
      assignments: (json['assignments'] as List<dynamic>)
          .map((e) => SeqAssignment.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$EventAcceptPayloadToJson(EventAcceptPayload instance) =>
    <String, dynamic>{
      'assignments': instance.assignments.map((e) => e.toJson()).toList(),
    };

EventRejection _$EventRejectionFromJson(Map<String, dynamic> json) =>
    EventRejection(
      eventId: json['event_id'] as String,
      reason: json['reason'] as String,
    );

Map<String, dynamic> _$EventRejectionToJson(EventRejection instance) =>
    <String, dynamic>{'event_id': instance.eventId, 'reason': instance.reason};

EventRejectPayload _$EventRejectPayloadFromJson(Map<String, dynamic> json) =>
    EventRejectPayload(
      rejections: (json['rejections'] as List<dynamic>)
          .map((e) => EventRejection.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$EventRejectPayloadToJson(EventRejectPayload instance) =>
    <String, dynamic>{
      'rejections': instance.rejections.map((e) => e.toJson()).toList(),
    };

EventBroadcastPayload _$EventBroadcastPayloadFromJson(
  Map<String, dynamic> json,
) => EventBroadcastPayload(
  events: (json['events'] as List<dynamic>)
      .map((e) => WireEvent.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$EventBroadcastPayloadToJson(
  EventBroadcastPayload instance,
) => <String, dynamic>{
  'events': instance.events.map((e) => e.toJson()).toList(),
};

RefSubmitPayload _$RefSubmitPayloadFromJson(Map<String, dynamic> json) =>
    RefSubmitPayload(
      mutations: (json['mutations'] as List<dynamic>)
          .map((e) => WireRefMutation.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$RefSubmitPayloadToJson(RefSubmitPayload instance) =>
    <String, dynamic>{
      'mutations': instance.mutations.map((e) => e.toJson()).toList(),
    };

RefAcceptPayload _$RefAcceptPayloadFromJson(Map<String, dynamic> json) =>
    RefAcceptPayload(
      mutationIds: (json['mutation_ids'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
    );

Map<String, dynamic> _$RefAcceptPayloadToJson(RefAcceptPayload instance) =>
    <String, dynamic>{'mutation_ids': instance.mutationIds};

RefRejection _$RefRejectionFromJson(Map<String, dynamic> json) => RefRejection(
  mutationId: json['mutation_id'] as String,
  entity: json['entity'] as String,
  id: json['id'] as String,
  reason: json['reason'] as String,
  current: json['current'] == null
      ? null
      : WireRef.fromJson(json['current'] as Map<String, dynamic>),
);

Map<String, dynamic> _$RefRejectionToJson(RefRejection instance) =>
    <String, dynamic>{
      'mutation_id': instance.mutationId,
      'entity': instance.entity,
      'id': instance.id,
      'reason': instance.reason,
      'current': instance.current?.toJson(),
    };

RefRejectPayload _$RefRejectPayloadFromJson(Map<String, dynamic> json) =>
    RefRejectPayload(
      rejections: (json['rejections'] as List<dynamic>)
          .map((e) => RefRejection.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$RefRejectPayloadToJson(RefRejectPayload instance) =>
    <String, dynamic>{
      'rejections': instance.rejections.map((e) => e.toJson()).toList(),
    };

RefUpdatePayload _$RefUpdatePayloadFromJson(Map<String, dynamic> json) =>
    RefUpdatePayload(
      refs: (json['refs'] as List<dynamic>)
          .map((e) => WireRef.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$RefUpdatePayloadToJson(RefUpdatePayload instance) =>
    <String, dynamic>{'refs': instance.refs.map((e) => e.toJson()).toList()};

PairRequestPayload _$PairRequestPayloadFromJson(Map<String, dynamic> json) =>
    PairRequestPayload(
      deviceId: json['device_id'] as String,
      deviceName: json['device_name'] as String,
      pairNonce: json['pair_nonce'] as String,
      proof: json['proof'] as String,
    );

Map<String, dynamic> _$PairRequestPayloadToJson(PairRequestPayload instance) =>
    <String, dynamic>{
      'device_id': instance.deviceId,
      'device_name': instance.deviceName,
      'pair_nonce': instance.pairNonce,
      'proof': instance.proof,
    };

PairAcceptPayload _$PairAcceptPayloadFromJson(Map<String, dynamic> json) =>
    PairAcceptPayload(
      sealedSecret: json['sealed_secret'] as String,
      businessName: json['business_name'] as String,
    );

Map<String, dynamic> _$PairAcceptPayloadToJson(PairAcceptPayload instance) =>
    <String, dynamic>{
      'sealed_secret': instance.sealedSecret,
      'business_name': instance.businessName,
    };

PairRejectPayload _$PairRejectPayloadFromJson(Map<String, dynamic> json) =>
    PairRejectPayload(reason: json['reason'] as String);

Map<String, dynamic> _$PairRejectPayloadToJson(PairRejectPayload instance) =>
    <String, dynamic>{'reason': instance.reason};
