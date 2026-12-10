import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noemt_music/auth/sso_client.dart';
import 'package:noemt_music/l10n/app_strings.dart';
import 'package:noemt_music/models/music_models.dart';
import 'package:noemt_music/services/music_audio_handler.dart';
import 'package:noemt_music/theme.dart';
import 'package:noemt_music/ui/lyrics_view.dart';
import 'package:noemt_music/ui/playback_clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('stream latency (same model as the TV and iOS apps)', () {
    test('constants match the TV app', () {
      expect(StreamLatency.chunkSec, closeTo(0.256, 1e-9));
      expect(StreamLatency.listening, closeTo(0.35 + 14 * 0.256, 1e-9));
      expect(StreamLatency.silent, closeTo(0.35 + 20 * 0.256, 1e-9));
    });

    test('pipeline + since response + burst - played, clamped', () {
      expect(StreamLatency.measure(sinceResponseSec: 10, burstSec: 3.584, playedSec: 12), closeTo(1.934, 1e-9));
      expect(StreamLatency.measure(sinceResponseSec: 0, burstSec: 0, playedSec: 99), 0);
      expect(StreamLatency.measure(sinceResponseSec: 500, burstSec: 0, playedSec: 0), 60);
    });
  });

  group('lyric position', () {
    test('server position minus latency plus offset, never negative', () {
      expect(lyricPosition(serverPosition: 30, latency: 4, offset: 0), 26);
      expect(lyricPosition(serverPosition: 30, latency: 4, offset: 0.5), 26.5);
      expect(lyricPosition(serverPosition: 1, latency: 4, offset: 0), 0);
    });

    test('offset is clamped to ±5 s in 0.01 steps', () async {
      SharedPreferences.setMockInitialValues({});
      final o = LyricOffset.instance;
      o.set(0);
      o.nudge(0.1);
      o.nudge(0.1);
      expect(o.value, closeTo(0.2, 1e-9));
      o.set(9);
      expect(o.value, 5);
      o.set(0);
    });
  });

  group('syllables', () {
    test('pieces glue into words by whitespace, like the TV', () {
      const line = LyricLine(
        text: 'Hel-lo world',
        words: [
          LyricWord(text: 'Hel', startSec: 1, endSec: 1.2),
          LyricWord(text: 'lo ', startSec: 1.2, endSec: 1.5),
          LyricWord(text: 'world', startSec: 1.6, endSec: 2),
        ],
      );
      final words = lyricWords(line);
      expect(words.map((w) => w.map((p) => p.text).join()).toList(), ['Hello', 'world']);
    });

    test('whole words without spaces are one word each', () {
      const line = LyricLine(
        text: 'a b',
        words: [LyricWord(text: 'a', startSec: 0, endSec: 1), LyricWord(text: 'b', startSec: 1, endSec: 2)],
      );
      expect(lyricWords(line).length, 2);
    });

    test('wipe progress follows the sung time', () {
      const p = LyricPiece('la', 10, 11);
      expect(p.progress(9), 0);
      expect(p.progress(10.5), closeTo(0.5, 1e-9));
      expect(p.progress(12), 1);
      expect(const LyricPiece('x', null, null).progress(0), 1);
    });

    testWidgets('active and inactive lines have the same size (no reflow)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      const lines = [
        LyricLine(index: 0, text: 'one two', startSec: 0, endSec: 5, words: [
          LyricWord(text: 'one ', startSec: 0, endSec: 1),
          LyricWord(text: 'two', startSec: 1, endSec: 2),
        ]),
        LyricLine(index: 1, text: 'three', startSec: 5, endSec: 9),
      ];
      final clock = PlaybackClock(initial: const AppleState(positionSec: 0.5, durationSec: 100));
      addTearDown(clock.dispose);
      Size? activeSize;
      await tester.pumpWidget(
        MaterialApp(
          theme: NoemtTheme.dark(),
          home: Scaffold(
            body: LyricsView(lines: lines, clock: clock, strings: const AppStrings('en'), onSeekLine: (_) {}),
          ),
        ),
      );
      await tester.pump();
      activeSize = tester.getSize(find.byType(SyllableLine).first);
      clock.update(const AppleState(positionSec: 6, durationSec: 100));
      await tester.pump();
      expect(tester.getSize(find.byType(SyllableLine).first), activeSize);
      // Timing control is offered for synced lyrics, in English and German.
      expect(find.byTooltip('Lyrics sooner'), findsOneWidget);
    });
  });

  test('new player strings exist in both languages', () {
    for (final key in ['lyrics_sooner', 'lyrics_later', 'lyrics_sync', 'listen_here_on_toast', 'listen_here_off_toast']) {
      expect(const AppStrings('en').tr(key), isNot(key));
      expect(const AppStrings('de').tr(key), isNot(const AppStrings('en').tr(key)), reason: key);
    }
  });

  group('offline start (stay signed in like the iOS app)', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('network failure with a stored cookie keeps the last session', () async {
      final store = MemoryCookieStore();
      await store.write('abc');
      var online = true;
      final client = MockClient((req) async {
        if (!online) throw const SocketException('offline');
        return http.Response('{"authenticated":true,"email":"a@b.c","language":"de"}', 200);
      });
      final sso = SsoClient(httpClient: client, store: store);
      final first = await sso.checkSession();
      expect(first.authenticated, isTrue);
      expect(first.offline, isFalse);
      online = false;
      final again = await sso.checkSession();
      expect(again.authenticated, isTrue);
      expect(again.offline, isTrue);
      expect(again.email, 'a@b.c');
      expect(again.language, 'de');
    });

    test('server errors keep the session, a 401 ends it', () async {
      final store = MemoryCookieStore();
      await store.write('abc');
      var code = 502;
      final sso = SsoClient(httpClient: MockClient((_) async => http.Response('', code)), store: store);
      expect((await sso.checkSession()).authenticated, isTrue);
      code = 401;
      expect((await sso.checkSession()).authenticated, isFalse);
    });
  });
}
