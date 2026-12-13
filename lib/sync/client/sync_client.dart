import 'dart:async';
import 'dart:math';

import '../../data/db/daos/app_state_dao.dart';
import '../../data/db/database.dart';
import '../../data/ref/ref_registry.dart';
import '../../domain/inventory_service.dart';
import '../../domain/ref_service.dart';
import '../protocol/codec.dart';
import '../protocol/messages.dart';
import '../transport/transport.dart';
import 'outbox.dart';

/// Client connection states. SYNCING covers catch-up + outbox flush; LIVE
/// means broadcasts flow.
enum ClientState { disconnected, discovering, connecting, syncing, live }

/// The client half of the sync engine: connect / authenticate / catch up /
/// flush outboxes / stream — then reconnect forever with exponential backoff
/// (1s→2s→4s… cap 30s).
///
/// Transport-agnostic: [connector] yields a fresh [Transport] per attempt.
/// Correctness rules enforced here:
/// * Remote events go through [InventoryService.applyRemoteEvents]
///   (idempotent by event_id).
/// * `last_acked_seq` advances only through contiguous hub_seq values.
/// * Reference rows from the Hub always overwrite the local copy (the Hub is
///   the authority); local edits ride the ref outbox and come back as Hub
///   rows once accepted.
class SyncClient {
  SyncClient({
    required AppDatabase db,
    required InventoryService inventoryService,
    required this.connector,
    required this.deviceId,
    required this.secretHex,
    this.onState,
    this.onRevoked,
    this.onNotice,
    Duration Function(int attempt)? backoff,
    this.pingInterval = const Duration(seconds: 15),
    this.enablePing = true,
  })  : _db = db,
        _inventory = inventoryService,
        _outbox = Outbox(db),
        _backoff = backoff ?? _defaultBackoff;

  final AppDatabase _db;
  final InventoryService _inventory;
  final Outbox _outbox;
  final Future<Transport> Function() connector;
  final String deviceId;
  final String secretHex;
  final void Function(ClientState state)? onState;

  /// Fired when the Hub says REVOKED — wipe and re-onboard.
  final void Function()? onRevoked;

  /// User-facing notices (e.g. "your change was refused").
  final void Function(String message)? onNotice;
  final Duration Function(int attempt) _backoff;
  final Duration pingInterval;
  final bool enablePing;

  ClientState _state = ClientState.disconnected;
  ClientState get state => _state;

  Transport? _transport;
  StreamSubscription<String>? _sub;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  int _attempt = 0;
  int _missedPongs = 0;
  bool _running = false;
  bool _catchUpDone = false;
  bool _flushing = false;
  bool _flushQueued = false;
  StreamSubscription<int>? _eventWatch;
  StreamSubscription<int>? _refWatch;
  Completer<void>? _liveWait;
  Future<void> _frameChain = Future.value();

  static Duration _defaultBackoff(int attempt) =>
      Duration(seconds: min(30, 1 << min(attempt, 5)));

  void start() {
    if (_running) return;
    _running = true;
    _connect();
    void onPending(int count) {
      if (count > 0 && _state == ClientState.live) _flush();
    }

    _eventWatch ??= _outbox.watchPendingEvents().listen(onPending);
    _refWatch ??= _outbox.watchPendingRefs().listen(onPending);
  }

  Future<void> stop() async {
    _running = false;
    _reconnectTimer?.cancel();
    await _eventWatch?.cancel();
    await _refWatch?.cancel();
    _eventWatch = null;
    _refWatch = null;
    await _teardown();
    _setState(ClientState.disconnected);
  }

  /// Completes the next time the client reaches LIVE (tests).
  Future<void> untilLive() {
    if (_state == ClientState.live) return Future.value();
    _liveWait ??= Completer<void>();
    return _liveWait!.future;
  }

  void _setState(ClientState next) {
    if (_state == next) return;
    _state = next;
    onState?.call(next);
    if (next == ClientState.live) {
      _liveWait?.complete();
      _liveWait = null;
    }
  }

  Future<void> _connect() async {
    if (!_running) return;
    _setState(ClientState.discovering);
    final Transport transport;
    try {
      transport = await connector();
    } catch (_) {
      _scheduleReconnect();
      return;
    }
    if (!_running) {
      await transport.close();
      return;
    }

    _transport = transport;
    _catchUpDone = false;
    _missedPongs = 0;
    _setState(ClientState.connecting);

    // Frames are handled strictly in order (catch-up chunks before accepts).
    _sub = transport.incoming.listen(
      (raw) => _frameChain = _frameChain.then((_) => _onFrame(raw)),
      onDone: _onDisconnected,
      onError: (Object _) => _onDisconnected(),
    );

    await _sendHello();
    _setState(ClientState.syncing);
    if (enablePing) {
      _pingTimer = Timer.periodic(pingInterval, (_) => _pingTick());
    }
  }

  Future<void> _sendHello() async {
    final lastAcked = await _db.appStateDao.getInt(StateKeys.lastAckedSeq) ?? 0;
    final lastRef = await _db.appStateDao.getInt(StateKeys.lastRefVersion) ?? 0;
    _send(
      MsgType.hello,
      HelloPayload(
        deviceId: deviceId,
        lastAckedSeq: lastAcked,
        lastRefVersion: lastRef,
      ).toJson(),
    );
  }

  Future<void> _onFrame(String raw) async {
    final frame = Codec.parse(raw);
    if (frame == null) return;

    final payload = Codec.open(frame, secretHex);
    if (frame.type == MsgType.helloReject) {
      if (payload != null &&
          HelloRejectPayload.fromJson(payload).reason == RejectReason.revoked) {
        // Only a sealed REVOKED counts — it proves the Hub sent it.
        _running = false;
        await _teardown();
        _setState(ClientState.disconnected);
        onRevoked?.call();
        return;
      }
      // BAD_AUTH / VERSION (unsealed): retry slowly — the registry may be
      // restored or the app updated.
      _onDisconnected();
      return;
    }
    if (payload == null) return; // not from our Hub → drop

    try {
      switch (frame.type) {
        case MsgType.helloAck:
          break;
        case MsgType.catchUp:
          await _applyCatchUp(CatchUpPayload.fromJson(payload));
        case MsgType.eventAccept:
          final p = EventAcceptPayload.fromJson(payload);
          await _inventory.applyConfirmations(
              {for (final a in p.assignments) a.eventId: a.hubSeq});
          await _advanceAck();
        case MsgType.eventReject:
          final p = EventRejectPayload.fromJson(payload);
          for (final r in p.rejections) {
            await _inventory.dropRejected(r.eventId);
          }
          onNotice?.call(
              '${p.rejections.length} transaction(s) were refused by the main phone.');
        case MsgType.eventBroadcast:
          await _inventory.applyRemoteEvents(EventBroadcastPayload.fromJson(payload)
              .events
              .map((e) => e.toRow())
              .toList());
          await _advanceAck();
        case MsgType.refUpdate:
          await _applyRefs(RefUpdatePayload.fromJson(payload).refs);
        case MsgType.refAccept:
          for (final id in RefAcceptPayload.fromJson(payload).mutationIds) {
            await _db.refOutboxDao.remove(id);
          }
        case MsgType.refReject:
          await _applyRefReject(RefRejectPayload.fromJson(payload));
        case MsgType.ping:
          _send(MsgType.pong, const <String, dynamic>{});
        case MsgType.pong:
          _missedPongs = 0;
        default:
          break;
      }
    } catch (_) {
      // A malformed payload must not kill the connection loop.
    }
  }

  Future<void> _applyCatchUp(CatchUpPayload payload) async {
    await _applyRefs(payload.refs);
    await _inventory
        .applyRemoteEvents(payload.events.map((e) => e.toRow()).toList());
    await _advanceAck();
    if (payload.done && !_catchUpDone) {
      _catchUpDone = true;
      await _flush();
      _attempt = 0;
      _setState(ClientState.live);
    }
  }

  Future<void> _applyRefs(List<WireRef> refs) async {
    if (refs.isEmpty) return;
    var maxVersion = await _db.appStateDao.getInt(StateKeys.lastRefVersion) ?? 0;
    await _db.transaction(() async {
      for (final r in refs) {
        final entity = refEntities[r.entity];
        if (entity == null) continue;
        await entity.upsert(_db, r.data);
        if (r.version > maxVersion) maxVersion = r.version;
      }
      await _db.appStateDao.setInt(StateKeys.lastRefVersion, maxVersion);
    });
  }

  Future<void> _applyRefReject(RefRejectPayload payload) async {
    for (final r in payload.rejections) {
      await _db.transaction(() async {
        await _db.refOutboxDao.remove(r.mutationId);
        final entity = refEntities[r.entity];
        if (entity == null) return;
        final current = r.current;
        if (current != null) {
          await entity.upsert(_db, current.data);
        } else {
          await entity.deleteRow(_db, r.id);
        }
      });
      onNotice?.call('A change was refused: ${describeRefReason(r.reason)}');
    }
  }

  /// Advances last_acked_seq to the highest CONTIGUOUS hub_seq held — never
  /// past a hole, or the next CATCH_UP would skip it forever.
  Future<void> _advanceAck() async {
    final current = await _db.appStateDao.getInt(StateKeys.lastAckedSeq) ?? 0;
    var next = current;
    for (final row in await _db.eventsDao.afterSeq(current)) {
      if (row.hubSeq == next + 1) {
        next++;
      } else {
        break;
      }
    }
    if (next > current) {
      await _db.appStateDao.setInt(StateKeys.lastAckedSeq, next);
    }
  }

  /// Submits pending reference edits first (events may refer to a product
  /// or customer created offline), then pending events.
  Future<void> _flush() async {
    if (_flushing) {
      _flushQueued = true;
      return;
    }
    _flushing = true;
    try {
      do {
        _flushQueued = false;
        final refs = await _outbox.pendingRefs();
        if (refs.isNotEmpty) {
          _send(MsgType.refSubmit, RefSubmitPayload(mutations: refs).toJson());
        }
        final events = await _outbox.pendingEvents();
        if (events.isNotEmpty) {
          _send(MsgType.eventSubmit, EventSubmitPayload(events: events).toJson());
        }
      } while (_flushQueued);
    } finally {
      _flushing = false;
    }
  }

  void _pingTick() {
    _missedPongs++;
    if (_missedPongs > 2) {
      _onDisconnected(); // dead after 2 misses
      return;
    }
    _send(MsgType.ping, const <String, dynamic>{});
  }

  void _send(String type, Map<String, dynamic> payload) {
    _transport?.send(Codec.encode(
      type: type,
      deviceId: deviceId,
      payload: payload,
      keyHex: secretHex,
    ));
  }

  Future<void> _teardown() async {
    _pingTimer?.cancel();
    _pingTimer = null;
    await _sub?.cancel();
    _sub = null;
    await _transport?.close();
    _transport = null;
  }

  void _onDisconnected() {
    if (_transport == null && _state == ClientState.disconnected) return;
    _teardown();
    _setState(ClientState.disconnected);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_running) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(_backoff(_attempt), () {
      _attempt++;
      _connect();
    });
  }
}
