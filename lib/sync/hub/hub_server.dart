import 'dart:async';

import '../../data/db/database.dart';
import '../protocol/messages.dart';
import '../transport/transport.dart';
import 'hub_session.dart';
import 'sequencer.dart';

/// The Hub's connection registry and fan-out point.
///
/// Transport-agnostic: a real ServerSocket or in-memory pipes in tests. It
/// listens to the [Sequencer]'s output and pushes new events and reference
/// rows to every STREAMING session.
class HubServer {
  HubServer({
    required AppDatabase db,
    required this.sequencer,
    this.onLog,
    this.onClientCountChanged,
    this.onOnlineDevicesChanged,
  }) : _db = db {
    _selfSequencer = HubSelfSequencer(db, sequencer);
  }

  /// The device_id the Hub stamps on frames it sends.
  static const hubWireId = 'hub';

  final AppDatabase _db;
  final Sequencer sequencer;
  final void Function(String message)? onLog;
  final void Function(int count)? onClientCountChanged;
  final void Function(Set<String> deviceIds)? onOnlineDevicesChanged;

  late final HubSelfSequencer _selfSequencer;

  final _sessions = <HubSession>[];
  final _streaming = <HubSession>{};
  StreamSubscription<SequencedBatch>? _eventsSub;
  StreamSubscription<List<WireRef>>? _refsSub;

  /// Hook for the pairing service — set before attach()ing transports.
  Future<bool> Function(Transport transport, String raw)? pairingHandler;

  void start() {
    _selfSequencer.start();
    _eventsSub ??= sequencer.onSequenced.listen((batch) {
      final payload = EventBroadcastPayload(events: batch.events).toJson();
      for (final s in List.of(_streaming)) {
        if (s.sessionId == batch.originSessionId) continue;
        s.sendFromServer(MsgType.eventBroadcast, payload);
      }
    });
    _refsSub ??= sequencer.onRefsApplied.listen((refs) {
      if (refs.isEmpty) return;
      final payload = RefUpdatePayload(refs: refs).toJson();
      for (final s in List.of(_streaming)) {
        s.sendFromServer(MsgType.refUpdate, payload);
      }
    });
  }

  /// Adopts an incoming connection. The first frame decides: a PAIR_REQUEST
  /// goes to the pairing handler; anything else starts a session. Frames
  /// are processed strictly in arrival order.
  void attach(Transport transport) {
    HubSession? session;
    var pairing = false;
    var chain = Future<void>.value();

    Future<void> handleFirst(String raw) async {
      final handler = pairingHandler;
      if (handler != null && raw.contains('"${MsgType.pairRequest}"')) {
        pairing = true;
        await handler(transport, raw);
        return;
      }
      session = HubSession(
        transport: transport,
        server: this,
        database: _db,
        eventSequencer: sequencer,
      );
      _sessions.add(session!);
      await session!.handleRaw(raw);
    }

    void closed() {
      chain = chain.then((_) {
        session?.onTransportClosed();
        if (session == null) transport.close();
      });
    }

    transport.incoming.listen((raw) {
      chain = chain.then((_) async {
        if (pairing) return;
        if (session == null) {
          await handleFirst(raw);
        } else {
          await session!.handleRaw(raw);
        }
      }).catchError((Object e) => log('Session error: $e'));
    }, onDone: closed, onError: (Object _) => closed());
  }

  void registerStreaming(HubSession session) {
    _streaming.add(session);
    onClientCountChanged?.call(_streaming.length);
    _notifyOnline();
  }

  void unregister(HubSession session) {
    _sessions.remove(session);
    if (_streaming.remove(session)) {
      onClientCountChanged?.call(_streaming.length);
      _notifyOnline();
    }
  }

  void _notifyOnline() {
    onOnlineDevicesChanged?.call({
      for (final s in _streaming)
        if (s.deviceId != null) s.deviceId!,
    });
  }

  int get streamingCount => _streaming.length;

  /// Disconnects a device immediately (after revocation).
  void kick(String deviceId) {
    for (final session in List.of(_sessions)) {
      if (session.deviceId == deviceId) session.close();
    }
  }

  void log(String message) => onLog?.call(message);

  Future<void> shutdown() async {
    await _selfSequencer.stop();
    await _eventsSub?.cancel();
    await _refsSub?.cancel();
    _eventsSub = null;
    _refsSub = null;
    for (final session in List.of(_sessions)) {
      session.close();
    }
    _sessions.clear();
    _streaming.clear();
    onClientCountChanged?.call(0);
  }
}
