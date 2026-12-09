import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:noemt_music/api/music_api.dart';
import 'package:noemt_music/auth/sso_client.dart';
import 'package:noemt_music/l10n/app_strings.dart';
import 'package:noemt_music/models/music_models.dart';
import 'package:noemt_music/theme.dart';
import 'package:noemt_music/ui/brand.dart';
import 'package:noemt_music/ui/collection_screen.dart';
import 'package:noemt_music/ui/home_shell.dart';
import 'package:noemt_music/ui/login_screen.dart';
import 'package:noemt_music/ui/music_widgets.dart';
import 'package:noemt_music/ui/now_playing_sheet.dart';
import 'package:noemt_music/ui/playback_clock.dart';
import 'package:noemt_music/ui/state_views.dart';

const en = AppStrings('en');

Map<String, dynamic> _track(int i, {String kind = 'song'}) => {
  'id': 'id$i',
  'title':
      'A very long track title number $i that should never overflow anything',
  'artist': 'Some Artist With A Long Name $i',
  'kind': kind,
};

/// Routes the music API: apple ops by `operation`, plus state and search.
MockClient _api({
  bool fail = false,
  List<Map<String, dynamic>>? charts,
  Map<String, dynamic>? state,
  Map<String, dynamic>? lyrics,
  Map<String, dynamic>? collection,
  List<String>? ops,
}) => MockClient((req) async {
  if (fail) return http.Response('{"error":"boom"}', 500);
  if (req.url.path.endsWith('/apple/state')) {
    return http.Response(jsonEncode(state ?? {'playing': false}), 200);
  }
  if (req.url.path.endsWith('/apple/search')) {
    return http.Response(jsonEncode({'songs': []}), 200);
  }
  final body = req.body.isEmpty
      ? <String, dynamic>{}
      : jsonDecode(req.body) as Map<String, dynamic>;
  final op = body['operation'];
  ops?.add('$op');
  final res = switch (op) {
    'charts' => {'songs': charts ?? []},
    'library' => {'items': [], 'hasMore': false},
    'lyrics' => lyrics ?? {'lines': []},
    'collection' => collection ?? {'tracks': []},
    _ => {'ok': true},
  };
  return http.Response(jsonEncode(res), 200);
});

Future<void> _setView(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _app(Widget home, {double textScale = 1, ThemeData? theme}) =>
    MaterialApp(
      theme: theme ?? NoemtTheme.light(),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: home,
        ),
      ),
    );

MusicApi _musicApi(MockClient client) => MusicApi(
  sso: SsoClient(store: MemoryCookieStore()),
  httpClient: client,
);

void main() {
  test('every literal tr() key used in lib exists in both languages', () {
    final used = <String>{};
    final re = RegExp(r"""\btr\(\s*'([a-z0-9_]+)'""");
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) {
        used.addAll(re.allMatches(f.readAsStringSync()).map((m) => m[1]!));
      }
    }
    expect(used, isNotEmpty);
    final missing = used.where((k) => !AppStrings.en.containsKey(k)).toList();
    expect(missing, isEmpty, reason: 'missing EN keys');
    expect(AppStrings.de.keys.toSet(), AppStrings.en.keys.toSet());
    for (final k in AppStrings.de.keys) {
      expect(AppStrings.de[k], isNotEmpty, reason: k);
    }
  });

  test('formatDuration handles minutes, hours and junk', () {
    expect(formatDuration(0), '0:00');
    expect(formatDuration(65.9), '1:05');
    expect(formatDuration(3725), '1:02:05');
    expect(formatDuration(double.nan), '0:00');
    expect(formatDuration(-3), '0:00');
  });

  test('friendlyError never leaks raw exception text', () {
    expect(
      friendlyError(en, const UnauthorizedException()),
      en.tr('signed_out_expired'),
    );
    expect(
      friendlyError(en, const SocketException('x')),
      en.tr('network_error'),
    );
    expect(friendlyError(en, TimeoutException('x')), en.tr('network_error'));
    expect(
      friendlyError(en, const ApiException(500, 'Internal stack trace')),
      en.tr('error_action_failed'),
    );
  });

  test('PlaybackClock extrapolates while playing, freezes when paused', () {
    var now = DateTime(2026);
    final clock = PlaybackClock(now: () => now);
    clock.update(
      const AppleState(playing: true, positionSec: 10, durationSec: 100),
    );
    now = now.add(const Duration(seconds: 5));
    expect(clock.compute(), closeTo(15, 0.01));
    clock.update(
      const AppleState(playing: false, positionSec: 20, durationSec: 100),
    );
    now = now.add(const Duration(seconds: 30));
    expect(clock.compute(), 20);
    expect(clock.fraction, closeTo(0.2, 0.001));
    clock.update(
      const AppleState(playing: true, positionSec: 99, durationSec: 100),
    );
    now = now.add(const Duration(seconds: 30));
    expect(clock.compute(), 100, reason: 'clamped to duration');
    clock.dispose();
  });

  testWidgets('login validates, shows friendly errors and re-enables button', (
    tester,
  ) async {
    await _setView(tester, const Size(320, 640));
    final client = MockClient(
      (_) async => http.Response('{"error":"bad creds raw"}', 401),
    );
    final sso = SsoClient(httpClient: client, store: MemoryCookieStore());
    await tester.pumpWidget(
      _app(
        LoginScreen(sso: sso, strings: en, onSignedIn: (_) {}),
        textScale: 2,
      ),
    );
    expect(find.byType(BrandLogo), findsOneWidget);
    expect(find.text(en.tr('app_name')), findsOneWidget);
    expect(tester.takeException(), isNull);

    final signIn = find.widgetWithText(PrimaryButton, en.tr('sign_in'));
    await tester.ensureVisible(signIn);
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(find.text(en.tr('email_password_required')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('email')), 'a@b.c');
    await tester.enterText(find.byKey(const ValueKey('password')), 'pw');
    await tester.ensureVisible(signIn);
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(find.text(en.tr('login_failed')), findsOneWidget);
    expect(find.textContaining('bad creds raw'), findsNothing);
    final button = tester.widget<PrimaryButton>(find.byType(PrimaryButton));
    expect(button.onPressed, isNotNull);
    expect(button.busy, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('home at 320dp with 2x text does not overflow (dark=$dark)', (
      tester,
    ) async {
      await _setView(tester, const Size(320, 640));
      final client = _api(
        charts: [for (var i = 0; i < 6; i++) _track(i)],
        state: {
          'playing': false,
          'position': 30,
          'duration': 200,
          'nowPlaying': {'id': 's1', 'title': 'Now ' * 20, 'artist': 'X'},
        },
      );
      await tester.pumpWidget(
        _app(
          MusicHomeShell(
            api: _musicApi(client),
            sso: SsoClient(httpClient: client, store: MemoryCookieStore()),
            session: const SessionInfo(authenticated: true, email: 'me@x.dev'),
            onSignedOut: () {},
            enableLiveSocket: false,
          ),
          textScale: 2,
          theme: dark ? NoemtTheme.dark() : NoemtTheme.light(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TrackRow), findsWidgets);
      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(find.byTooltip(en.tr('play')), findsOneWidget);
      expect(find.byTooltip(en.tr('next_track')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('home shows error with retry, then empty state', (tester) async {
    await _setView(tester, const Size(400, 800));
    var fail = true;
    final ok = _api();
    final bad = _api(fail: true);
    final client = MockClient((req) async {
      final copy = http.Request(req.method, req.url)
        ..headers.addAll(req.headers)
        ..body = req.body;
      return http.Response.fromStream(await (fail ? bad : ok).send(copy));
    });
    await tester.pumpWidget(
      _app(
        MusicHomeShell(
          api: _musicApi(client),
          sso: SsoClient(httpClient: client, store: MemoryCookieStore()),
          session: const SessionInfo(authenticated: true),
          onSignedOut: () {},
          enableLiveSocket: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(en.tr('error_title')), findsWidgets);
    fail = false;
    await tester.tap(find.text(en.tr('retry')).hitTestable().first);
    await tester.pumpAndSettle();
    expect(find.text(en.tr('browse_empty_title')), findsOneWidget);
  });

  testWidgets('sign out asks for confirmation', (tester) async {
    await _setView(tester, const Size(400, 800));
    var signedOut = false;
    final client = _api();
    await tester.pumpWidget(
      _app(
        MusicHomeShell(
          api: _musicApi(client),
          sso: SsoClient(httpClient: client, store: MemoryCookieStore()),
          session: const SessionInfo(authenticated: true, email: 'me@x.dev'),
          onSignedOut: () => signedOut = true,
          enableLiveSocket: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.tr('tab_account')).hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(en.tr('sign_out')));
    await tester.pumpAndSettle();
    expect(find.text(en.tr('sign_out_confirm_title')), findsOneWidget);
    await tester.tap(find.text(en.tr('cancel')));
    await tester.pumpAndSettle();
    expect(signedOut, isFalse);
  });

  testWidgets('now playing: small screen, 2x text, lyrics tap seeks', (
    tester,
  ) async {
    await _setView(tester, const Size(320, 568));
    final ops = <String>[];
    final api = _musicApi(
      _api(
        ops: ops,
        lyrics: {
          'lines': [
            {'start': 0, 'text': 'First line'},
            {'start': 5, 'text': 'Second line'},
            {'start': 9, 'text': 'Third line'},
          ],
        },
      ),
    );
    const st = AppleState(
      songId: 's',
      title: 'Song',
      artist: 'Artist',
      positionSec: 6,
      durationSec: 3700,
    );
    await tester.pumpWidget(
      _app(
        NowPlayingView(
          api: api,
          state: st,
          strings: en,
          localAudio: false,
          onToggleAudioStream: () {},
        ),
        textScale: 2,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('0:06'), findsOneWidget);
    expect(find.text('-1:01:34'), findsOneWidget);
    expect(find.byTooltip(en.tr('play')), findsOneWidget);

    await tester.tap(find.text(en.tr('tab_lyrics')));
    await tester.pumpAndSettle();
    expect(find.text('Second line'), findsOneWidget);
    await tester.tap(find.text('Third line'));
    await tester.pumpAndSettle();
    expect(ops, contains('lyricSeek'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('now playing landscape phone keeps controls visible', (
    tester,
  ) async {
    await _setView(tester, const Size(740, 360));
    await tester.pumpWidget(
      _app(
        NowPlayingView(
          api: _musicApi(_api()),
          state: const AppleState(songId: 's', title: 'Song', durationSec: 100),
          strings: en,
          localAudio: false,
          onToggleAudioStream: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byTooltip(en.tr('next_track')).hitTestable(), findsOneWidget);
  });

  testWidgets('collection screen: loading then tracks with durations', (
    tester,
  ) async {
    await _setView(tester, const Size(360, 740));
    final api = _musicApi(
      _api(
        collection: {
          'title': 'Album',
          'tracks': [
            {'id': 't1', 'title': 'One', 'durationInMillis': 61000},
            {'id': 't2', 'title': 'Two', 'durationInMillis': 120000},
          ],
        },
      ),
    );
    await tester.pumpWidget(
      _app(
        CollectionScreen(
          api: api,
          track: const MusicTrack(id: 'a1', title: 'Album', kind: 'album'),
          strings: en,
          onPlay: (_) async {},
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('One'), findsOneWidget);
    expect(find.text('1:01'), findsOneWidget);
    expect(find.text(en.tr('play_album')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('StatusView renders title, message and action', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: StatusView.error(strings: en, onRetry: () => tapped = true),
        ),
      ),
    );
    expect(find.text(en.tr('error_title')), findsOneWidget);
    await tester.tap(find.text(en.tr('retry')));
    expect(tapped, isTrue);
  });
}
