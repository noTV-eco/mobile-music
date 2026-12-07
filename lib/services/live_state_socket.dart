import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/music_models.dart';

/// Parses a single JSON message from `wss://media.noemt.dev/app/api/apple/live`.
class LiveSocketMessage {
  const LiveSocketMessage({
    required this.type,
    this.epoch = '',
    this.seq = 0,
    this.heartbeatMs,
    this.syncToken,
    this.state,
  });

  final String type;
  final String epoch;
  final int seq;
  final int? heartbeatMs;
  final String? syncToken;
  final AppleState? state;

  static LiveSocketMessage? tryParse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final type = (decoded['type'] ?? '').toString();
      if (type.isEmpty) return null;
      final stateRaw = decoded['state'];
      final parsedState = stateRaw is Map<String, dynamic>
          ? AppleState.fromJson(stateRaw)
          : null;
      final hb = decoded['heartbeatMs'];
      return LiveSocketMessage(
        type: type,
        epoch: (decoded['epoch'] ?? '').toString(),
        seq: decoded['seq'] is num ? (decoded['seq'] as num).toInt() : 0,
        heartbeatMs: hb is num ? hb.toInt() : null,
        syncToken: decoded['syncToken']?.toString(),
        state: parsedState,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Reconnecting WebSocket client for `/app/api/apple/live`.
///
/// Mirrors `live-socket.mjs` / `LiveStateSocket.kt`:
/// - tracks `(epoch, seq)` and passes `?since=<epoch>:<seq>` on reconnect
/// - unwraps `hello` and `state` envelopes (never passing `hb`/`pong` as state!)
/// - runs a heartbeat watchdog (`heartbeatMs * 2 + 5s`)
/// - reconnects with jittered exponential backoff; treats close code 4401 as unauthorized.
class AppleLiveSocket {
  AppleLiveSocket({
    required this.cookieProvider,
    required this.onState,
    this.onLiveChanged,
    this.onUnauthorized,
    this.connectOverride,
  });

  final String? Function() cookieProvider;
  final void Function(AppleState state, String? syncToken) onState;
  final void Function(bool live)? onLiveChanged;
  final void Function()? onUnauthorized;
  final WebSocketChannel Function(Uri uri, Map<String, dynamic> headers)?
  connectOverride;

  final Random _rand = Random();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _retryTimer;
  Timer? _watchdogTimer;
  bool _disposed = false;
  bool _live = false;
  int _generation = 0;
  int _failures = 0;
  String _epoch = '';
  int _seq = 0;

  bool get isLive => _live;

  static int retryDelayMs(int failures, [double rand01 = 0.5]) {
    if (failures <= 0) return 0;
    final shift = (failures - 1).clamp(0, 4);
    final base = failures > 30 ? 10000.0 : min(2000.0, 250.0 * (1 << shift));
    return (base * (0.6 + 0.4 * rand01)).round();
  }

  void start() {
    if (_disposed) return;
    _connect();
  }

  void poke() {
    if (_disposed || _channel != null) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    _failures = 0;
    _connect();
  }

  bool sendJson(Map<String, dynamic> payload) {
    final ch = _channel;
    if (ch == null) return false;
    try {
      ch.sink.add(jsonEncode(payload));
      return true;
    } catch (_) {
      return false;
    }
  }

  void requestSync([String? token]) {
    sendJson({
      'type': 'sync',
      'token': token ?? DateTime.now().millisecondsSinceEpoch.toString(),
    });
  }

  void _setLive(bool value) {
    if (_live == value) return;
    _live = value;
    onLiveChanged?.call(value);
  }

  void _armWatchdog(int gen, int ms) {
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer(Duration(milliseconds: ms), () {
      if (_disposed || gen != _generation) return;
      _handleDrop(gen, null);
    });
  }

  void _connect() {
    if (_disposed || _channel != null) return;
    final cookie = cookieProvider();
    if (cookie == null || cookie.isEmpty) return;

    final gen = _generation;
    final since = _epoch.isNotEmpty ? '$_epoch:$_seq' : '';
    final uri = Uri.parse('$kMediaWsOrigin/app/api/apple/live')
        .replace(queryParameters: since.isNotEmpty ? {'since': since} : null);
    final headers = <String, dynamic>{
      'Cookie': 'noemt_sso=$cookie',
      'X-SSO-Cookie': cookie,
      'Origin': kMediaOrigin,
    };

    try {
      final ch = connectOverride != null
          ? connectOverride!(uri, headers)
          : IOWebSocketChannel.connect(
              uri,
              headers: headers,
              pingInterval: const Duration(seconds: 20),
            );
      _channel = ch;
      _armWatchdog(gen, 15000);
      _sub = ch.stream.listen(
        (raw) => _handleMessage(gen, raw.toString()),
        onError: (_) => _handleDrop(gen, null),
        onDone: () => _handleDrop(gen, ch.closeCode),
        cancelOnError: true,
      );
    } catch (_) {
      _handleDrop(gen, null);
    }
  }

  void _handleMessage(int gen, String raw) {
    if (_disposed || gen != _generation) return;
    final msg = LiveSocketMessage.tryParse(raw);
    if (msg == null) return;

    final timeoutMs = msg.heartbeatMs != null
        ? msg.heartbeatMs! * 2 + 5000
        : 45000;
    _armWatchdog(gen, timeoutMs);

    if (msg.epoch.isNotEmpty) {
      if (msg.type == 'state' &&
          msg.syncToken == null &&
          msg.epoch == _epoch &&
          msg.seq <= _seq) {
        return;
      }
      if (msg.epoch != _epoch || msg.seq > _seq) {
        _epoch = msg.epoch;
        _seq = msg.seq;
      }
    }

    if (msg.type == 'hello') {
      _failures = 0;
      _setLive(true);
      if (msg.state != null) {
        onState(msg.state!, 'hello');
      } else {
        requestSync('hello');
      }
      return;
    }

    if (msg.type == 'hb' || msg.type == 'pong') {
      return;
    }

    if (msg.type == 'state' && msg.state != null) {
      onState(msg.state!, msg.syncToken);
    }
  }

  void _handleDrop(int gen, int? closeCode) {
    if (_disposed || gen != _generation) return;
    _generation++;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    _sub?.cancel();
    _sub = null;
    final ch = _channel;
    _channel = null;
    try {
      ch?.sink.close();
    } catch (_) {}
    _setLive(false);

    if (closeCode == 4401) {
      onUnauthorized?.call();
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(seconds: 60), _connect);
      return;
    }

    final delayMs = retryDelayMs(_failures++, _rand.nextDouble());
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(milliseconds: delayMs), _connect);
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _retryTimer?.cancel();
    _watchdogTimer?.cancel();
    _sub?.cancel();
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _live = false;
  }
}
