import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:noemt_music/api/music_api.dart';
import 'package:noemt_music/auth/sso_client.dart';
import 'package:noemt_music/models/music_models.dart';
import 'package:noemt_music/ui/home_shell.dart';

void main() {
  test(
    'AppleState, MusicTrack, and LyricLine parsing + active line timing',
    () {
      final st = AppleState.fromJson({
        'playing': true,
        'position': 42.5,
        'duration': 210.0,
        'shuffle': 1,
        'repeat': 2,
        'nowPlaying': {
          'id': 'song123',
          'title': 'Midnight City',
          'artist': 'M83',
          'artwork': 'https://example.com/{w}x{h}.jpg',
        },
      });
      expect(st.playing, isTrue);
      expect(st.sizedArtwork(500), 'https://example.com/500x500.jpg');
      expect(st.shuffle, isTrue);
      expect(st.repeat, 2);

      final lines = [
        LyricLine.fromJson({'start': 5.0, 'text': 'Line 1'}),
        LyricLine.fromJson({'start': 12.0, 'text': 'Line 2'}),
        LyricLine.fromJson({'start': 25.0, 'text': 'Line 3'}),
      ];
      expect(LyricLine.activeIndex(lines, 2.0), -1);
      expect(LyricLine.activeIndex(lines, 12.5), 1);
      expect(LyricLine.activeIndex(lines, 30.0), 2);
    },
  );

  test(
    'MusicApi sends canonical operation payloads to /app/api/apple',
    () async {
      Map<String, dynamic>? sent;
      final mockClient = MockClient((req) async {
        if (req.method == 'POST' && req.url.path == '/app/api/apple') {
          sent = jsonDecode(req.body) as Map<String, dynamic>;
        }
        return http.Response(jsonEncode({'ok': true, 'items': []}), 200);
      });
      final sso = SsoClient(
        httpClient: mockClient,
        store: MemoryCookieStore()..write('tok'),
      );
      await sso.loadCookie();
      final api = MusicApi(sso: sso, httpClient: mockClient);

      await api.skip(1);
      expect(sent?['operation'], 'skip');
      expect((sent?['payload'] as Map)['delta'], 1);

      await api.playIds(['a1', 'a2'], index: 1);
      expect(sent?['operation'], 'play');
      expect((sent?['payload'] as Map)['ids'], ['a1', 'a2']);
    },
  );

  testWidgets(
    'MusicHomeShell adapts between Phone NavigationBar and Tablet NavigationRail',
    (tester) async {
      final mockClient = MockClient(
        (req) async =>
            http.Response(jsonEncode({'items': [], 'playing': false}), 200),
      );
      final sso = SsoClient(httpClient: mockClient, store: MemoryCookieStore());
      final api = MusicApi(sso: sso, httpClient: mockClient);
      const session = SessionInfo(authenticated: true, email: 'me@noemt.dev');

      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: MusicHomeShell(
            api: api,
            sso: sso,
            session: session,
            onSignedOut: () {},
            enableLiveSocket: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);

      tester.view.physicalSize = const Size(1000, 800);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    },
  );
}
