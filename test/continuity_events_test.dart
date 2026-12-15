import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:noemt_music/api/music_api.dart';
import 'package:noemt_music/auth/sso_client.dart';
import 'package:noemt_music/models/music_models.dart';
import 'package:noemt_music/services/continuity_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final eventFirst in [true, false]) {
    test(
      'Pause once when the event arrives ${eventFirst ? "before" : "after"} the reply',
      () async {
        SharedPreferences.setMockInitialValues({});
        final stream = Completer<http.Response>();
        final drained = Completer<void>();
        final paused = <bool>[];
        const event =
            'event: PAUSE_HANDOFF\n'
            'data: {"handoffId":"test","keepWorker":true}\n\n';
        void deliver() {
          stream.complete(
            http.Response(
              '$event${event}event: QUEUE_UPDATED\ndata: {}\n\n',
              200,
            ),
          );
        }

        final client = MockClient((req) async {
          if (req.url.path.endsWith('/events')) return stream.future;
          expect(req.url.path, endsWith('/handoff'));
          if (eventFirst) {
            deliver();
            await drained.future.timeout(const Duration(seconds: 2));
          }
          return http.Response('{"ok":true,"handoffId":"test"}', 200);
        });
        final devices = ContinuityService(
          api: MusicApi(
            sso: SsoClient(store: MemoryCookieStore(), httpClient: client),
            httpClient: client,
          ),
          onIncomingHandoff: (_, _) async => false,
          onPauseHandoff: (_, keepWorker) async => paused.add(keepWorker),
          onSessionsChanged: drained.complete,
        );
        addTearDown(devices.dispose);
        await http.runWithClient(() => devices.init(), () => client);
        await devices.handoffToDevice(
          const ContinuitySession(deviceId: 'target', deviceName: 'Player'),
          const AppleState(songId: 'test', playing: true),
        );
        if (!eventFirst) deliver();
        await drained.future.timeout(const Duration(seconds: 2));
        expect(paused, [true]);
      },
    );
  }
}
