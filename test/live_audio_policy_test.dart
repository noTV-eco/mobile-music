import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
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

void main() {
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
