import '../../core/ids.dart';
import '../../data/db/daos/app_state_dao.dart';
import '../../data/db/database.dart';
import '../../data/ref/ref_registry.dart';
import '../protocol/codec.dart';
import '../protocol/messages.dart';
import '../transport/transport.dart';
import 'hub_server.dart';
import 'sequencer.dart';

enum SessionState { awaitHello, streaming, closed }

/// Per-client state machine on the Hub: `AWAIT_HELLO → CATCH_UP →
/// STREAMING`.
///
/// Authentication is "can you speak under your device key": the HELLO must
/// open with the registered secret of the device it names. Every later frame
/// must open under the same key and name the same device; anything else is
/// dropped silently.
class HubSession {
  HubSession({
    required this.transport,
    required this.server,
    required AppDatabase database,
    required Sequencer eventSequencer,
  })  : _db = database,
        _sequencer = eventSequencer;

  final Transport transport;
  final HubServer server;
  final AppDatabase _db;
  final Sequencer _sequencer;

  SessionState state = SessionState.awaitHello;
  final String sessionId = newId();

  String? deviceId;
  String? _key;

  static const int catchUpChunk = 500;

  Future<void> handleRaw(String raw) async {
    final frame = Codec.parse(raw);
    if (frame == null) return; // malformed → drop silently
    if (Codec.isPairingType(frame.type)) return; // pairing isn't a session

    if (state == SessionState.awaitHello) {
      if (frame.type != MsgType.hello) return;
      await _handleHello(frame);
      return;
    }

    final key = _key;
    if (key == null || frame.deviceId != deviceId) return;
    final payload = Codec.open(frame, key);
    if (payload == null) {
      server.log('Undecryptable frame from $deviceId — dropped');
      return;
    }

    switch (frame.type) {
      case MsgType.eventSubmit:
        await _handleEventSubmit(EventSubmitPayload.fromJson(payload));
      case MsgType.refSubmit:
        await _handleRefSubmit(RefSubmitPayload.fromJson(payload));
      case MsgType.ping:
        _send(MsgType.pong, const <String, dynamic>{});
      case MsgType.pong:
        break;
      default:
        break;
    }
    _touch();
  }

  Future<void> _handleHello(Frame frame) async {
    final device = await _db.devicesDao.getById(frame.deviceId);
    if (device == null || device.secretHash.isEmpty) {
      _rejectPlain(RejectReason.badAuth);
      return;
    }
    if (frame.v != kProtocolVersion) {
      _rejectPlain(RejectReason.version);
      return;
    }
    final payload = Codec.open(frame, device.secretHash);
    if (payload == null) {
      _rejectPlain(RejectReason.badAuth);
      return;
    }
    if (device.isRevoked) {
      // Sealed, so a bystander can't forge "you are revoked" and make a
      // client wipe itself.
      _key = device.secretHash;
      deviceId = device.deviceId;
      _send(MsgType.helloReject,
          const HelloRejectPayload(reason: RejectReason.revoked).toJson());
      close();
      return;
    }
    final hello = HelloPayload.fromJson(payload);
    if (hello.deviceId != device.deviceId) {
      _rejectPlain(RejectReason.badAuth);
      return;
    }

    deviceId = device.deviceId;
    _key = device.secretHash;

    _send(
      MsgType.helloAck,
      HelloAckPayload(
        hubTimeMs: DateTime.now().millisecondsSinceEpoch,
        latestSeq: await _sequencer.latestSeq(),
        sessionId: sessionId,
      ).toJson(),
    );

    // Every ref row at or below this version is already committed (the
    // version counter is written in the same transaction as the row), so
    // the first query sees it; anything newer is caught by the sweep.
    final refMark = await _db.appStateDao.getInt(StateKeys.refSeq) ?? 0;
    final cursor = await _sendCatchUp(
        fromSeq: hello.lastAckedSeq, refSince: hello.lastRefVersion);

    // Register for broadcasts, then one closing sweep: events and ref rows
    // written between the first queries and registration would otherwise
    // fall in a gap. Overlap duplicates are harmless (applies are
    // idempotent).
    state = SessionState.streaming;
    server.registerStreaming(this);
    await _sendCatchUp(
        fromSeq: cursor,
        refSince: refMark > hello.lastRefVersion ? refMark : hello.lastRefVersion);
    _touch();
  }

  /// Streams events after [fromSeq] in ≤[catchUpChunk] pieces; reference
  /// rows newer than [refSince] ride the first chunk. Returns the last
  /// hub_seq sent.
  Future<int> _sendCatchUp({required int fromSeq, required int? refSince}) async {
    final refs = <WireRef>[];
    if (refSince != null) {
      for (final entity in refEntities.values) {
        for (final row in await entity.changedSince(_db, refSince)) {
          refs.add(WireRef(
            entity: entity.name,
            id: entity.idFromJson(row),
            version: row['refVersion'] as int,
            data: row,
          ));
        }
      }
    }

    var cursor = fromSeq;
    var first = true;
    while (true) {
      final events = await _db.eventsDao.afterSeq(cursor, limit: catchUpChunk);
      final last = events.isEmpty ? cursor : events.last.hubSeq!;
      final done = events.length < catchUpChunk;
      _send(
        MsgType.catchUp,
        CatchUpPayload(
          events: events.map(WireEvent.fromRow).toList(),
          refs: first ? refs : const [],
          throughSeq: last,
          done: done,
        ).toJson(),
      );
      first = false;
      cursor = last;
      if (done) break;
    }
    if (deviceId != null) {
      await _db.devicesDao.setLastAckedSeq(deviceId!, cursor);
    }
    return cursor;
  }

  Future<void> _handleEventSubmit(EventSubmitPayload payload) async {
    final results = await _sequencer.submitBatch(
      payload.events,
      authenticatedDeviceId: deviceId,
      originSessionId: sessionId,
    );
    final assignments = <SeqAssignment>[];
    final rejections = <EventRejection>[];
    for (final r in results) {
      switch (r) {
        case SeqAccepted(:final eventId, :final hubSeq):
          assignments.add(SeqAssignment(eventId: eventId, hubSeq: hubSeq));
        case SeqRejected(:final eventId, :final reason):
          rejections.add(EventRejection(eventId: eventId, reason: reason));
      }
    }
    if (assignments.isNotEmpty) {
      _send(MsgType.eventAccept,
          EventAcceptPayload(assignments: assignments).toJson());
    }
    if (rejections.isNotEmpty) {
      server.log('Rejected ${rejections.length} event(s) from $deviceId');
      _send(MsgType.eventReject,
          EventRejectPayload(rejections: rejections).toJson());
    }
  }

  Future<void> _handleRefSubmit(RefSubmitPayload payload) async {
    final accepted = <String>[];
    final rejected = <RefRejection>[];
    for (final m in payload.mutations) {
      final r = await _sequencer.applyRef(m);
      switch (r) {
        case RefApplied():
          accepted.add(m.mutationId);
        case RefRefused(:final reason, :final current):
          rejected.add(RefRejection(
            mutationId: m.mutationId,
            entity: m.entity,
            id: m.id,
            reason: reason,
            current: current,
          ));
      }
    }
    // REF_UPDATE for applied rows reaches this session through the server's
    // broadcast (sequencer stream); the accept just clears the outbox.
    if (accepted.isNotEmpty) {
      _send(MsgType.refAccept, RefAcceptPayload(mutationIds: accepted).toJson());
    }
    if (rejected.isNotEmpty) {
      _send(MsgType.refReject, RefRejectPayload(rejections: rejected).toJson());
    }
  }

  void _rejectPlain(String reason) {
    transport.send(Codec.encode(
      type: MsgType.helloReject,
      deviceId: HubServer.hubWireId,
      payload: HelloRejectPayload(reason: reason).toJson(),
    ));
    close();
  }

  void _send(String type, Map<String, dynamic> payload) {
    final key = _key;
    if (key == null) return;
    transport.send(Codec.encode(
      type: type,
      deviceId: HubServer.hubWireId,
      payload: payload,
      keyHex: key,
    ));
  }

  /// Server-initiated send (broadcasts, ref updates, pings).
  void sendFromServer(String type, Map<String, dynamic> payload) =>
      _send(type, payload);

  void _touch() {
    final id = deviceId;
    if (id != null) {
      _db.devicesDao.touchLastSeen(id, DateTime.now().millisecondsSinceEpoch);
    }
  }

  void onTransportClosed() {
    if (state == SessionState.closed) return;
    state = SessionState.closed;
    server.unregister(this);
  }

  void close() {
    transport.close();
    onTransportClosed();
  }
}
