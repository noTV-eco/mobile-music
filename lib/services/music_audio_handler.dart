import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';

import '../models/music_models.dart';
import 'live_audio_policy.dart';

enum AudioStreamStatus { idle, connecting, playing, reconnecting, error }

class AudioStreamState {
  const AudioStreamState({
    this.active = false,
    this.status = AudioStreamStatus.idle,
    this.error,
    this.latencySec = StreamLatency.listening,
  });

  final bool active;
  final AudioStreamStatus status;
  final String? error;
  final double latencySec;

  AudioStreamState copyWith({
    bool? active,
    AudioStreamStatus? status,
    String? error,
    bool clearError = false,
    double? latencySec,
  }) {
    return AudioStreamState(
      active: active ?? this.active,
      status: status ?? this.status,
      error: clearError ? null : (error ?? this.error),
      latencySec: latencySec ?? this.latencySec,
    );
  }
}

/// Stream latency model, same formula and constants as the TV app and the iOS app: the server streams
/// in real time. Each requested block represents 256 ms at either bit rate. What is
/// audible lags the server player by pipeline + time since the response + burst - audio already played.
abstract final class StreamLatency {
  static const int burstChunks = 14;
  static const double chunkSec = 8192 / 32000;
  static const double pipelineSec = 0.35;

  /// Assumed while this phone streams but nothing is measured yet.
  static const double listening = pipelineSec + burstChunks * chunkSec;

  /// What a TV at its default burst (20 chunks) lags by: used while this phone is not the output,
  /// so the phone's lyrics match the TV's.
  static const double silent = pipelineSec + 20 * chunkSec;

  /// One measurement, clamped to 0..60 s.
  static double measure({required double sinceResponseSec, required double burstSec, required double playedSec}) =>
      (pipelineSec + sinceResponseSec + burstSec - playedSec).clamp(0.0, 60.0);
}

class MusicAudioHandler extends BaseAudioHandler {
  MusicAudioHandler({AudioPlayer? player}) : _player = player ?? AudioPlayer(useProxyForRequestHeaders: false) {
    _playerStateSub = _player.playerStateStream.listen(_onPlayerState);
    _eventSub = _player.playbackEventStream.listen(
      (_) {},
      onError: (Object err, StackTrace _) {
        if (!_wantStream) return;
        _scheduleReconnect(err.toString());
      },
    );
  }

  final AudioPlayer _player;
  final ValueNotifier<AudioStreamState> streamState = ValueNotifier(
    const AudioStreamState(),
  );

  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<PlaybackEvent>? _eventSub;
  Timer? _reconnectTimer;

  bool _wantStream = false;
  bool _preparingHandoff = false;
  bool _serverPlaying = false;
  int _streamSeq = 0;
  bool _paused = false;
  final _clock = Stopwatch()..start();
  final _policy = LiveAudioPolicy();
  http.Client? _probeClient;
  int _reconnectAttempts = 0;
  Map<String, String> Function()? _headersProvider;

  // Latency measurement (see [StreamLatency]).
  DateTime? _responseAt;
  double? _burstSec;
  int _probeGen = 0;
  Timer? _latencyTimer;
  DateTime _lastLagReconnect = DateTime.fromMillisecondsSinceEpoch(0);

  /// True while this app holds the audio output for its own playback (live stream or own track). Stopping only
  /// touches the player / audio session when this phone really was the output, so a stop caused by another device,
  /// sign-out or a state reset never silences or disturbs other apps (same rule as the iOS app).
  bool _holdsOutput = false;

  /// Seconds the audio at the speakers lags the server position: measured while this phone streams,
  /// otherwise what a TV lags by.
  double audibleLatency({required bool listening}) =>
      listening && _wantStream ? streamState.value.latencySec : StreamLatency.silent;

  /// Own (saved or saveable) track playing on this phone instead of the live
  /// stream. Plays from the local file when there is one.
  bool _local = false;
  final ValueNotifier<String?> localTrackId = ValueNotifier(null);
  bool get ownTrackActive => _local;
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<Duration> get positionStream => _player.positionStream;
  Duration? get duration => _player.duration;

  Future<void> Function()? onPlayRequested;
  Future<void> Function()? onPauseRequested;
  Future<void> Function()? onStopRequested;
  Future<void> Function()? onSkipNextRequested;
  Future<void> Function()? onSkipPrevRequested;
  Future<void> Function(Duration pos)? onSeekRequested;
  void Function()? onLocalAudioStopped;

  bool get localAudioActive => _wantStream;

  void _onPlayerState(PlayerState ps) {
    if (_local) {
      if (ps.processingState == ProcessingState.completed) {
        unawaited(stopOwnTrack());
      } else {
        _emitLocalState();
      }
      return;
    }
    if (!_wantStream || _paused) return;
    if (ps.processingState == ProcessingState.ready && ps.playing) {
      _reconnectTimer?.cancel();
      _reconnectAttempts = 0;
      if (streamState.value.status != AudioStreamStatus.playing) {
        streamState.value = streamState.value.copyWith(
          active: true,
          status: AudioStreamStatus.playing,
          clearError: true,
        );
      }
    } else if (ps.processingState == ProcessingState.completed) {
      // Live MP3 stream ended unexpectedly — open a clean fresh connection.
      _scheduleReconnect('Stream ended');
    }
  }

  Future<void> startAudioStream(
    Map<String, String> Function() headersProvider, {
    bool fresh = true,
    bool playing = true,
    bool prepareOnly = false,
  }) async {
    _headersProvider = headersProvider;
    if (_local) await stopOwnTrack();
    _preparingHandoff = prepareOnly;
    _wantStream = true;
    _paused = !playing;
    _serverPlaying = playing;
    _reconnectAttempts = 0;
    _reconnectTimer?.cancel();
    streamState.value = const AudioStreamState(
      active: true,
      status: AudioStreamStatus.connecting,
    );
    if (playing) {
      await _openFreshStream(fresh: fresh);
    } else {
      await _pauseStream();
    }
  }

  Future<void> _openFreshStream({bool fresh = true}) async {
    if (!_wantStream || _paused) return;
    final headers = _headersProvider?.call() ?? const <String, String>{};
    final seq = ++_streamSeq;
    _reconnectTimer?.cancel();
    _latencyTimer?.cancel();
    _latencyTimer = null;
    if (streamState.value.status == AudioStreamStatus.idle) {
      streamState.value = streamState.value.copyWith(status: AudioStreamStatus.connecting);
    }
    final saver = _policy.open(_clock.elapsedMilliseconds);
    final uri = Uri.parse('$kMediaOrigin/app/api/audio').replace(
      queryParameters: {
        'burst': '${StreamLatency.burstChunks}',
        if (saver) 'quality': 'saver',
        'fresh': fresh ? '1' : '0',
        't': '${DateTime.now().millisecondsSinceEpoch}_$seq',
      },
    );
    try {
      await _player.stop();
      if (!_wantStream || seq != _streamSeq) return;
      _startProbe(uri, headers);
      _holdsOutput = true;
      await _player.setAudioSource(
        AudioSource.uri(uri, headers: headers),
        preload: true,
      );
      if (!_wantStream || seq != _streamSeq) return;
      if (_preparingHandoff) return;
      unawaited(_player.play().catchError((Object error) {
        if (_wantStream && seq == _streamSeq) _scheduleReconnect(error.toString());
      }));
    } catch (e) {
      if (!_wantStream || seq != _streamSeq) return;
      _scheduleReconnect(e.toString());
      rethrow;
    }
  }

  /// Preload the live source while the old output is still playing. The ACK
  /// determines whether to start the prepared player or discard it.
  Future<void> finishHandoff(bool accepted) async {
    if (!_preparingHandoff) return;
    if (!accepted) {
      await stopAudioStream();
      return;
    }
    _preparingHandoff = false;
    if (_wantStream && !_paused) {
      final seq = _streamSeq;
      unawaited(_player.play().catchError((Object error) {
        if (_wantStream && seq == _streamSeq) _scheduleReconnect(error.toString());
      }));
    }
  }

  /// The player doesn't expose the headers. Request the timing without starting another stream.
  void _startProbe(Uri uri, Map<String, String> headers) {
    final gen = ++_probeGen;
    _responseAt = null;
    _burstSec = null;
    _latencyTimer ??= Timer.periodic(const Duration(milliseconds: 250), (_) => _sampleLatency());
    _probeClient?.close();
    final client = _probeClient = http.Client();
    final req = http.Request('GET', LiveAudioPolicy.probeUrl(uri))
      ..headers.addAll(headers);
    client
        .send(req)
        .timeout(const Duration(seconds: 10))
        .then((resp) {
          if (gen == _probeGen && resp.statusCode >= 200 && resp.statusCode < 300) {
            _responseAt = DateTime.now();
            _burstSec = LiveAudioPolicy.preRoll(resp.headers);
          }
          client.close(); // cancel the body
        })
        .catchError((Object _) => client.close());
  }

  /// Four times a second, like the TV: measure, publish only real changes, hold the last value otherwise
  /// (paused, buffering, between streams), so lyrics never jump on a blip.
  void _sampleLatency() {
    if (!_wantStream) {
      _latencyTimer?.cancel();
      _latencyTimer = null;
      return;
    }
    if (_paused || _preparingHandoff || _reconnectTimer?.isActive == true) return;
    final state = _player.processingState;
    final action = _policy.sample(
      _clock.elapsedMilliseconds,
      waiting: state == ProcessingState.loading ||
          (state == ProcessingState.buffering && _player.playing),
      playing: _player.playing && state == ProcessingState.ready,
    );
    if (action == LiveAudioAction.reduce) {
      streamState.value = streamState.value.copyWith(status: AudioStreamStatus.reconnecting);
      unawaited(refreshAfterDiscontinuity());
      return;
    }
    if (action == LiveAudioAction.reconnect) {
      _scheduleReconnect(null);
      return;
    }
    final at = _responseAt;
    if (at == null || !_player.playing || _player.processingState != ProcessingState.ready) return;
    final measured = StreamLatency.measure(
      sinceResponseSec: DateTime.now().difference(at).inMicroseconds / 1e6,
      burstSec: _burstSec ?? StreamLatency.burstChunks * StreamLatency.chunkSec,
      playedSec: _player.position.inMicroseconds / 1e6,
    );
    if ((measured - streamState.value.latencySec).abs() >= 0.03) {
      streamState.value = streamState.value.copyWith(latencySec: measured);
    }
    // Far behind live (long stall): a fresh stream is quicker than waiting.
    if (measured > StreamLatency.silent + 12 && DateTime.now().difference(_lastLagReconnect).inSeconds > 30) {
      _lastLagReconnect = DateTime.now();
      unawaited(refreshAfterDiscontinuity());
    }
  }

  void _scheduleReconnect(String? reason) {
    if (!_wantStream || _paused || _preparingHandoff || _reconnectTimer?.isActive == true) return;
    _reconnectAttempts++;
    final delayMs = (1200 << (_reconnectAttempts - 1).clamp(0, 4)).clamp(
      1200,
      12000,
    );
    streamState.value = streamState.value.copyWith(
      active: true,
      status: _reconnectAttempts > 3
          ? AudioStreamStatus.error
          : AudioStreamStatus.reconnecting,
      error: reason,
    );
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(milliseconds: delayMs), () {
      if (_wantStream) {
        _openFreshStream(fresh: true).catchError((_) {});
      }
    });
  }

  Future<void> refreshAfterDiscontinuity() async {
    if (!_wantStream || _paused || _preparingHandoff) return;
    _reconnectTimer?.cancel();
    // Never resume an old HTTP byte range after seek/skip/play.
    await _openFreshStream().catchError((_) {});
  }

  Future<void> _pauseStream() async {
    _paused = true;
    streamState.value = streamState.value.copyWith(status: AudioStreamStatus.idle, clearError: true);
    _streamSeq++;
    _probeGen++;
    _probeClient?.close();
    _reconnectTimer?.cancel();
    _latencyTimer?.cancel();
    _latencyTimer = null;
    // Keep ownership of local output, but not a live download or an old buffer.
    if (_holdsOutput) await _player.stop().catchError((_) {});
  }

  Future<void> stopAudioStream() async {
    final wasOutput = _holdsOutput;
    final wasStreaming = _wantStream && !_preparingHandoff;
    _preparingHandoff = false;
    _wantStream = false;
    if (wasStreaming) onLocalAudioStopped?.call();
    _probeClient?.close();
    _streamSeq++;
    _probeGen++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _latencyTimer?.cancel();
    _latencyTimer = null;
    // This phone was not the output: leave the player and the system audio session alone.
    if (wasOutput && !_local) {
      _holdsOutput = false;
      try {
        await _player.stop();
      } catch (_) {}
    }
    streamState.value = const AudioStreamState(
      active: false,
      status: AudioStreamStatus.idle,
    );
  }

  /// Play one of the account's own tracks on this phone: from [file] when it
  /// is saved, otherwise from [url]. Stops the live stream on this phone (the
  /// server keeps its own playback; other devices are not touched).
  Future<void> playOwnTrack({
    required String id,
    required String title,
    String artist = '',
    String? filePath,
    Uri? url,
    Map<String, String> headers = const {},
  }) async {
    assert(filePath != null || url != null);
    if (_wantStream) await stopAudioStream();
    _local = true;
    _holdsOutput = true;
    localTrackId.value = id;
    mediaItem.add(MediaItem(id: 'own:$id', title: title, artist: artist));
    try {
      await _player.stop();
      await _player.setAudioSource(
        filePath != null
            ? AudioSource.file(filePath)
            : AudioSource.uri(url!, headers: headers),
      );
      if (!_local || localTrackId.value != id) return;
      unawaited(_player.play());
      _emitLocalState(playing: true);
    } catch (_) {
      await stopOwnTrack();
      rethrow;
    }
  }

  Future<void> stopOwnTrack() async {
    if (!_local) return;
    _local = false;
    _holdsOutput = false;
    localTrackId.value = null;
    try {
      await _player.stop();
    } catch (_) {}
    playbackState.add(
      playbackState.value.copyWith(
        playing: false,
        speed: 0.0,
        processingState: AudioProcessingState.idle,
      ),
    );
  }

  void _emitLocalState({bool? playing}) {
    final on = playing ?? _player.playing;
    playbackState.add(
      PlaybackState(
        controls: [on ? MediaControl.pause : MediaControl.play, MediaControl.stop],
        androidCompactActionIndices: const [0],
        systemActions: const {
          MediaAction.seek,
          MediaAction.play,
          MediaAction.pause,
          MediaAction.playPause,
          MediaAction.stop,
        },
        processingState: AudioProcessingState.ready,
        playing: on,
        speed: on ? 1.0 : 0.0,
        updatePosition: _player.position,
      ),
    );
  }

  void syncState(AppleState st) {
    if (_preparingHandoff) return;
    final resumed = !_serverPlaying && st.playing;
    final paused = _serverPlaying && !st.playing;
    _serverPlaying = st.playing;
    // An own track owns the notification while it plays.
    if (_local) return;
    if (_wantStream && resumed && (_paused || !_player.playing)) {
      _paused = false;
      unawaited(_openFreshStream().catchError((_) {}));
    } else if (_wantStream && paused) {
      unawaited(_pauseStream());
    }
    final art = st.sizedArtwork(512);
    mediaItem.add(
      MediaItem(
        id: st.bestSongId.isNotEmpty
            ? st.bestSongId
            : (st.title.isNotEmpty ? st.title : 'notv-music'),
        title: st.title.isNotEmpty ? st.title : 'noTV Music',
        artist: st.artist,
        album: st.album,
        duration: st.durationSec > 0
            ? Duration(milliseconds: (st.durationSec * 1000).round())
            : null,
        artUri: art.isNotEmpty ? Uri.tryParse(art) : null,
      ),
    );
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          st.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        androidCompactActionIndices: const [0, 1, 2],
        systemActions: const {
          MediaAction.seek,
          MediaAction.play,
          MediaAction.pause,
          MediaAction.playPause,
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
          MediaAction.stop,
        },
        processingState: st.hasSong
            ? AudioProcessingState.ready
            : AudioProcessingState.idle,
        playing: st.playing,
        speed: st.playing ? 1.0 : 0.0,
        updatePosition: Duration(milliseconds: (st.positionSec * 1000).round()),
      ),
    );
  }

  @override
  Future<void> play() async {
    if (_preparingHandoff) return;
    if (_local) {
      unawaited(_player.play());
      _emitLocalState(playing: true);
      return;
    }
    final seq = _streamSeq;
    if (!_serverPlaying) {
      await onPlayRequested?.call();
    }
    // syncState may have opened a fresh connection while the transport
    // request was in flight. Do not discard its newly buffered audio.
    if (_wantStream && _serverPlaying && seq == _streamSeq && !_player.playing) {
      _paused = false;
      await _openFreshStream(fresh: true).catchError((_) {});
    }
  }

  @override
  Future<void> pause() async {
    if (_preparingHandoff) return;
    if (_local) {
      await _player.pause();
      _emitLocalState(playing: false);
      return;
    }
    if (_serverPlaying) {
      await onPauseRequested?.call();
    }
    if (_wantStream && !_paused) await _pauseStream();
  }

  @override
  Future<void> skipToNext() async {
    if (_local) return;
    await onSkipNextRequested?.call();
  }

  @override
  Future<void> skipToPrevious() async {
    if (_local) {
      await _player.seek(Duration.zero);
      return;
    }
    await onSkipPrevRequested?.call();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_local) {
      await _player.seek(position);
      _emitLocalState();
      return;
    }
    await onSeekRequested?.call(position);
  }

  @override
  Future<void> stop() async {
    final request = onStopRequested;
    if (_wantStream && !_preparingHandoff && request != null) {
      await request();
      return;
    }
    await stopLocal();
  }

  /// Output changes and app lifecycle callbacks never stop the shared worker.
  Future<void> stopLocal() async {
    if (_local) {
      await stopOwnTrack();
      return;
    }
    final wasOutput = _wantStream || _holdsOutput;
    await stopAudioStream();
    if (!wasOutput) return; // another device plays: nothing of ours to stop
    playbackState.add(
      playbackState.value.copyWith(
        playing: false,
        speed: 0.0,
        processingState: AudioProcessingState.idle,
      ),
    );
  }

  /// Release only this device. The account may have moved to another output
  /// while the app was in the background.
  @override
  Future<void> onTaskRemoved() => stopOnAppClose();

  Future<void> stopOnAppClose() => stopLocal();

  Future<void> dispose() async {
    _latencyTimer?.cancel();
    _wantStream = false;
    _probeClient?.close();
    _probeGen++;
    _streamSeq++;
    _reconnectTimer?.cancel();
    await _playerStateSub?.cancel();
    await _eventSub?.cancel();
    await _player.dispose();
    streamState.dispose();
    localTrackId.dispose();
  }
}

class MusicNotifications {
  MusicNotifications._();
  static final MusicNotifications instance = MusicNotifications._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  MusicAudioHandler? audioHandler;
  bool _ready = false;

  MusicAudioHandler ensureAudioHandler() {
    return audioHandler ??= MusicAudioHandler();
  }

  Future<void> init() async {
    if (_ready) return;
    _ready = true;

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      await _plugin.initialize(
        const InitializationSettings(android: androidInit, iOS: iosInit),
      );
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.requestNotificationsPermission();
    } catch (_) {}

    try {
      audioHandler = await AudioService.init(
        builder: MusicAudioHandler.new,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'dev.noemt.noemt_music.audio',
          androidNotificationChannelName: 'noTV Music Playback',
          androidNotificationOngoing: true,
        ),
      );
    } catch (_) {
      audioHandler ??= MusicAudioHandler();
    }
  }

  Future<void> notifyEvent(String title, String body) async {
    try {
      await _plugin.show(
        DateTime.now().millisecondsSinceEpoch & 0x7FFFFFFF,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'noemt_music_events',
            'Music & Handoff Alerts',
            channelDescription:
                'Track updates, lyrics sync, and device handoff alerts',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (_) {}
  }
}
