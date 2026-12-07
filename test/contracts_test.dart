import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noemt_music/api/music_api.dart';
import 'package:noemt_music/auth/sso_client.dart';
import 'package:noemt_music/l10n/app_strings.dart';
import 'package:noemt_music/models/music_models.dart';
import 'package:noemt_music/services/live_state_socket.dart';
import 'package:noemt_music/ui/now_playing_sheet.dart';

void main() {
  test('account language wins over device and all translations have both languages', () {
    expect(AppStrings.en.keys.toSet(), AppStrings.de.keys.toSet());
    expect(resolveAppLanguage('de-DE', platformLocale: const Locale('en')), 'de');
    expect(resolveAppLanguage('en', platformLocale: const Locale('de')), 'en');
    expect(resolveAppLanguage(null, platformLocale: const Locale('de')), 'de');
  });

  test('live envelopes parse nested worker song and never treat heartbeat as state', () {
    final message = LiveSocketMessage.tryParse(jsonEncode({
      'type': 'hello', 'epoch': 'restart-1', 'seq': 3, 'heartbeatMs': 10000,
      'state': {'playing': true, 'index': 1, 'song': {'id': 'library-1', 'playId': 'catalog-1', 'title': 'Track'}}
    }))!;
    expect(message.state!.bestSongId, 'catalog-1');
    expect(message.state!.title, 'Track');
    expect(message.state!.queueIndex, 1);
    expect(LiveSocketMessage.tryParse('{"type":"hb","seq":4}')!.state, isNull);
    expect(LiveSocketMessage.tryParse('bad json'), isNull);
    expect(AppleLiveSocket.retryDelayMs(100), lessThanOrEqualTo(10000));
  });

  test('queue uses playable catalog ID and authenticated requests include Origin', () async {
    late http.Request request;
    final client = MockClient((req) async {
      request = req;
      return http.Response('{"ok":true}', 200);
    });
    final store = MemoryCookieStore();
    await store.write('session');
    final sso = SsoClient(httpClient: client, store: store);
    await sso.loadCookie();
    final api = MusicApi(sso: sso, httpClient: client);
    await api.queueNext(const MusicTrack(id: 'i.library', playId: '123', title: 'Track'));
    expect(jsonDecode(request.body), {'operation': 'queueNext', 'payload': {'ids': ['123']}});
    expect(request.headers['Origin'], kMediaOrigin);
    expect(request.headers['Cookie'], 'noemt_sso=session');
  });

  test('failed worker operations and expired sessions are surfaced', () async {
    final failure = MockClient((_) async => http.Response('{"error":"Unavailable"}', 200));
    final api = MusicApi(sso: SsoClient(store: MemoryCookieStore()), httpClient: failure);
    await expectLater(api.skip(1), throwsA(isA<ApiException>()));
    final expired = MusicApi(sso: SsoClient(store: MemoryCookieStore()),
      httpClient: MockClient((_) async => http.Response('{}', 401)));
    await expectLater(expired.getAppleState(), throwsA(isA<UnauthorizedException>()));
  });

  testWidgets('phone player fits short display and follows live state while open', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = ValueNotifier(const AppleState(songId: 'one', title: 'First', durationSec: 180));
    final api = MusicApi(sso: SsoClient(store: MemoryCookieStore()),
      httpClient: MockClient((_) async => http.Response('{"lines":[]}', 200)));
    await tester.pumpWidget(MaterialApp(home: NowPlayingView(api: api,
      state: state.value, liveState: state, strings: const AppStrings('de'),
      localAudio: false, onToggleAudioStream: () {})));
    await tester.pumpAndSettle();
    expect(find.text('First'), findsOneWidget);
    state.value = const AppleState(songId: 'two', title: 'Second', durationSec: 200);
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsOneWidget);
    expect(find.text('First'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });
}
