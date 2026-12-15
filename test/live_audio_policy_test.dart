import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:noemt_music/services/live_audio_policy.dart';
import 'package:noemt_music/services/music_audio_handler.dart';

class _PausedOutput extends Fake implements AudioPlayer {
  @override
  Stream<PlayerState> get playerStateStream => const Stream.empty();
  @override
  Stream<PlaybackEvent> get playbackEventStream => const Stream.empty();
  @override
  Future<void> dispose() async {}
}

class _PreparedOutput extends _PausedOutput {
  int starts = 0;
  int loads = 0;

  @override
  Future<void> stop() async {}

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    loads++;
    return null;
  }

  @override
  Future<void> play() async {
    starts++;
  }
}

void main() {
  for (final accepted in [true, false]) {
    test('prepare silent audio, then finish once with ACK=$accepted', () async {
      final player = _PreparedOutput();
      final handler = MusicAudioHandler(player: player);
      addTearDown(handler.dispose);
      var stops = 0;
      handler.onLocalAudioStopped = () => stops++;
      await http.runWithClient(
        () => handler.startAudioStream(() => {}, prepareOnly: true),
        () => MockClient((_) async => http.Response('', 200)),
      );
      await handler.play();
      await handler.refreshAfterDiscontinuity();
      expect(player.loads, 1);
      expect(player.starts, 0);
      await handler.finishHandoff(accepted);
      await handler.finishHandoff(accepted);
      expect(player.starts, accepted ? 1 : 0);
      expect(handler.localAudioActive, accepted);
      expect(stops, 0);
      await handler.stopOnAppClose();
      expect(stops, accepted ? 1 : 0);
    });
  }

  test('only explicit media Stop dispatches the account command', () async {
    final handler = MusicAudioHandler(player: _PausedOutput());
    addTearDown(handler.dispose);
    var requests = 0;
    handler.onStopRequested = () async {
      requests++;
      await handler.stopLocal();
    };
    await handler.startAudioStream(() => {}, playing: false);
    await handler.stopLocal();
    await handler.startAudioStream(() => {}, playing: false);
    await handler.stopOnAppClose();
    expect(requests, 0);
    await handler.startAudioStream(() => {}, playing: false);
    await handler.stop();
    expect(requests, 1);
    expect(handler.localAudioActive, isFalse);
  });

  test('a paused handoff selects this device without opening or stopping a source', () async {
    final handler = MusicAudioHandler(player: _PausedOutput());
    addTearDown(handler.dispose);
    await handler.startAudioStream(() => throw StateError('unexpected network request'), playing: false);
    await handler.refreshAfterDiscontinuity();
    expect(handler.localAudioActive, isTrue);
    expect(handler.streamState.value.status, AudioStreamStatus.idle);
    await handler.stopAudioStream();
    expect(handler.localAudioActive, isFalse);
  });

  test('startup, reduced retry budget and later return at a natural boundary', () {
    final policy = LiveAudioPolicy();
    LiveAudioAction wait(int t) => policy.sample(t, waiting: true, playing: false);
    expect(policy.open(0), isFalse);
    expect(wait(0), LiveAudioAction.keep);
    expect(wait(4400), LiveAudioAction.keep);
    expect(wait(4500), LiveAudioAction.reduce);
    expect(policy.open(4600), isTrue);
    expect(wait(4600), LiveAudioAction.keep);
    expect(wait(13000), LiveAudioAction.keep);
    expect(wait(13600), LiveAudioAction.reconnect);
    expect(policy.open(180000), isTrue);
    expect(policy.open(194000), isFalse);
  });

  test('a short wait recovers, two sustained waits reduce, pauses are ignored', () {
    final p = LiveAudioPolicy()..open(0);
    LiveAudioAction tick(int ms, bool wait) => p.sample(ms, waiting: wait, playing: !wait);
    tick(0, false);
    expect(tick(1000, true), LiveAudioAction.keep);
    expect(tick(1800, false), LiveAudioAction.keep);
    expect(tick(5000, true), LiveAudioAction.keep);
    expect(tick(5750, true), LiveAudioAction.reduce);
    expect(p.sample(95000, waiting: false, playing: false), LiveAudioAction.keep);
  });

  test('a single stalled stream and ordinary playback', () {
    final p = LiveAudioPolicy()..open(0);
    for (var i = 0; i < 500; i++) {
      expect(p.sample(i * 250, waiting: false, playing: true), LiveAudioAction.keep);
    }
    p.sample(125000, waiting: true, playing: false);
    expect(p.sample(127000, waiting: true, playing: false), LiveAudioAction.reduce);
  });

  test('timing probe preserves quality and handles legacy and malformed responses', () {
    final stream = Uri.parse('https://example.test/audio?fresh=1&quality=saver&burst=14');
    final probe = LiveAudioPolicy.probeUrl(stream);
    expect(probe.queryParameters, {...stream.queryParameters, 'probe': '1'});
    expect(stream.queryParameters.containsKey('probe'), isFalse);
    expect(LiveAudioPolicy.preRoll({'x-audio-preroll-sec': '0', 'x-audio-burst-sec': '3'}), 0);
    expect(LiveAudioPolicy.preRoll({'x-audio-burst-sec': '3.576'}), 3.576);
    expect(LiveAudioPolicy.preRoll({'x-audio-preroll-sec': 'NaN'}), isNull);
    expect(LiveAudioPolicy.preRoll({'x-audio-preroll-sec': '-1'}), isNull);
  });
}
