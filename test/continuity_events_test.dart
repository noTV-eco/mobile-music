import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:noemt_music/api/music_api.dart';
import 'package:noemt_music/auth/sso_client.dart';
import 'package:noemt_music/models/music_models.dart';
import 'package:noemt_music/services/continuity_service.dart';
import 'package:noemt_music/services/sse_client.dart';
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
        final handled = Completer<void>();
        final paused = <bool>[];
        var transferred = false;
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
          if (req.url.path.endsWith('/sessions')) {
            return http.Response(
              transferred ? '{"output":{"deviceId":"target"}}' : '{}',
              200,
            );
          }
          expect(req.url.path, endsWith('/handoff'));
          transferred = true;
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
          onPauseHandoff: (_, keepWorker) async {
            paused.add(keepWorker);
            handled.complete();
          },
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
        await handled.future.timeout(const Duration(seconds: 2));
        expect(paused, [true]);
      },
    );
  }
  Future<ContinuityService> service(
    MockClient client, {
    Future<void> Function(String, bool)? onPause,
  }) async {
    SharedPreferences.setMockInitialValues({
      'noemt_continuity_device_id': 'phone1',
    });
    final devices = ContinuityService(
      api: MusicApi(
        sso: SsoClient(store: MemoryCookieStore()),
        httpClient: client,
      ),
      onIncomingHandoff: (_, _) async => false,
      onPauseHandoff: onPause ?? (_, _) async {},
      enableSse: false,
    );
    addTearDown(devices.dispose);
    await devices.init();
    return devices;
  }

  SseEvent pause(String id) => SseEvent(
    event: 'PAUSE_HANDOFF',
    data: '{"mediaType":"music","handoffId":"$id","targetDeviceName":"TV"}',
  );

  test('a delayed pause respects the current output and music source', () async {
    final pauses = <(String, bool)>[];
    final reads = <String?>[];
    final replies = [
      '{}',
      '{"output":{"deviceId":"phone1"},"playback":{"music":null}}',
      '{"playback":{"music":{"mediaType":"music","sourceDeviceId":"phone1"}}}',
      '{"output":{"deviceId":"tv-room"},"playback":{"video":{"sourceDeviceId":"phone1"}}}',
    ];
    final devices = await service(
      MockClient((req) async {
        reads.add(req.url.queryParameters['deviceId']);
        return http.Response(replies.removeAt(0), 200);
      }),
      onPause: (name, keepWorker) async => pauses.add((name, keepWorker)),
    );
    final revision = devices.outputRevision;
    await devices.handleEvent(pause('missing'));
    await devices.handleEvent(pause('first'));
    await devices.handleEvent(pause('second'));
    expect(pauses, isEmpty);
    expect(devices.outputRevision, revision);
    await devices.handleEvent(pause('away'));
    await devices.handleEvent(pause('away'));
    expect(pauses, [('TV', true)]);
    expect(reads, ['phone1', 'phone1', 'phone1', 'phone1']);
  });

  test('a reclaim supersedes an in-flight pause check', () async {
    final requested = Completer<void>();
    final oldSessions = Completer<http.Response>();
    final claiming = Completer<void>();
    final grant = Completer<http.Response>();
    var pauses = 0;
    final devices = await service(
      MockClient((req) async {
        if (req.url.path.endsWith('/claim-output')) {
          claiming.complete();
          return grant.future;
        }
        if (!requested.isCompleted) {
          requested.complete();
          return oldSessions.future;
        }
        return http.Response('{}', 200);
      }),
      onPause: (_, _) async {
        pauses++;
      },
    );
    final checking = devices.handleEvent(pause('before-claim'));
    await requested.future.timeout(const Duration(seconds: 2));
    final reclaim = devices.claimLocalOutput();
    await claiming.future.timeout(const Duration(seconds: 2));
    await devices.handleEvent(pause('during-claim'));
    grant.complete(
      http.Response('{"granted":true,"output":{"deviceId":"phone1"}}', 200),
    );
    expect(await reclaim, isTrue);
    final revision = devices.outputRevision;
    oldSessions.complete(
      http.Response('{"output":{"deviceId":"tv-room"}}', 200),
    );
    await checking;
    expect(devices.outputRevision, revision);
    expect(pauses, 0);
  });

  test('an observer transfers only the canonical music, never the stale device song', () async {
    final requests = <Map<String, dynamic>>[];
    final devices = await service(
      MockClient((request) async {
        if (request.url.path.endsWith('/sessions')) {
          return http.Response(
            jsonEncode({
              'serverTime': 2000,
              'output': {'deviceId': 'desktop'},
              'playback': {
                'music': {
                  'mediaType': 'music',
                  'sourceDeviceId': 'desktop',
                  'itemId': 'song',
                  'title': 'Shared song',
                  'positionSec': 42,
                  'updatedAt': 1998,
                },
                'video': {'mediaType': 'video', 'sourceDeviceId': 'tv-room'},
              },
              'sessions': [
                {'deviceId': 'desktop'},
                {
                  'deviceId': 'tv-room',
                  'kind': 'tv',
                  'snapshot': {'mediaType': 'music', 'itemId': 'old'},
                },
              ],
            }),
            200,
          );
        }
        expect(request.url.path, endsWith('/handoff'));
        requests.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('{"ok":true}', 200);
      }),
    );
    final targets = await devices.fetchOtherSessions();
    expect(targets.first.snapshot!.itemId, 'song');
    expect(targets.last.snapshot, isNull);
    expect(await devices.claimLocalOutput(), isFalse);
    await devices.handoffToDevice(
      targets.last,
      const AppleState(songId: 'stale'),
    );
    await devices.claimLocalOutput(pullHere: true);
    expect(requests.map((r) => r['targetDeviceId']), ['tv-room', 'phone1']);
    for (final request in requests) {
      expect(request['snapshot']['itemId'], 'song');
      expect(request['snapshot']['positionSec'], closeTo(44, 1));
      expect(request['snapshot']['sourceDeviceId'], 'desktop');
    }
  });

  test(
    'only an affirmative, matching output grant permits local streaming',
    () async {
      final responses = [
        {
          'granted': false,
          'output': {'deviceId': 'tv-room'},
        },
        {
          'granted': true,
          'output': {'deviceId': 'tv-room'},
        },
        {
          'granted': true,
          'pending': true,
          'output': {'deviceId': 'phone1'},
        },
        {
          'granted': true,
          'output': {'deviceId': 'phone1'},
        },
      ];
      final devices = await service(
        MockClient((request) async {
          if (request.url.path.endsWith('/sessions')) {
            return http.Response('{}', 200);
          }
          expect(request.url.path, endsWith('/claim-output'));
          expect(jsonDecode(request.body)['commandId'], isNotEmpty);
          expect(jsonDecode(request.body)['explicit'], isNull);
          return http.Response(jsonEncode(responses.removeAt(0)), 200);
        }),
      );
      for (final allowed in [false, false, false, true]) {
        expect(await devices.claimLocalOutput(), allowed);
      }
    },
  );

  test(
    'only a deliberate release marks a null music snapshot stopped',
    () async {
      final beats = <Map<String, dynamic>>[];
      final devices = await service(
        MockClient((request) async {
          beats.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response('{}', 200);
        }),
      );
      await devices.sendHeartbeat(const AppleState(), localAudioActive: true);
      await devices.sendHeartbeat(
        const AppleState(songId: 'song'),
        localAudioActive: true,
      );
      await devices.sendHeartbeat(const AppleState(), localAudioActive: false);
      await devices.sendHeartbeat(
        const AppleState(),
        localAudioActive: false,
        stopped: true,
      );
      for (final fields in [
        {'buffering': true},
        {
          'transport': {'pending': true},
        },
        {'stopped': true},
      ]) {
        final state = AppleState.fromJson({'id': 'song', ...fields});
        await devices.sendHeartbeat(state, localAudioActive: true);
      }
      expect(beats.map((b) => b['mediaType']), ['music', 'music', 'music']);
      expect(beats[1]['snapshot'], isNull);
      expect(beats[1].containsKey('stopped'), isFalse);
      expect(beats.first['snapshot']['paused'], isTrue);
      expect(beats.last['snapshot'], isNull);
      expect(beats.last['stopped'], isTrue);
      expect(beats.last['sentAt'], greaterThan(beats.first['sentAt'] as int));
    },
  );

  test('pending replies keep audio, an output conflict silences it without stopping', () async {
    SharedPreferences.setMockInitialValues({});
    final pauses = <bool>[];
    final requests = <Map<String, dynamic>>[];
    final client = MockClient((req) async {
      if (req.url.path.endsWith('/sessions')) return http.Response('', 503);
      requests.add(jsonDecode(req.body) as Map<String, dynamic>);
      return http.Response(
        jsonEncode({
          'output': {'deviceId': 'other-tv', 'explicit': true},
          'granted': false,
          'pending': requests.length == 1,
        }),
        200,
      );
    });
    final devices = ContinuityService(
      api: MusicApi(
        sso: SsoClient(store: MemoryCookieStore()),
        httpClient: client,
      ),
      onIncomingHandoff: (_, _) async => false,
      onPauseHandoff: (_, keepWorker) async => pauses.add(keepWorker),
      enableSse: false,
    );
    addTearDown(devices.dispose);
    await devices.init();
    const state = AppleState(songId: 'song', playing: true);
    await devices.handleEvent(pause('offline'));
    expect(pauses, isEmpty);
    await devices.sendHeartbeat(state, localAudioActive: true);
    expect(pauses, isEmpty);
    await devices.sendHeartbeat(state, localAudioActive: true);
    expect(pauses, [true]);
    expect(requests, hasLength(2));
    expect(requests.any((request) => request.containsKey('stopped')), isFalse);
  });

  test('pause preserves the song, explicit account Stop clears it', () async {
    final operations = <String>[];
    final client = MockClient((req) async {
      operations.add(jsonDecode(req.body)['operation'] as String);
      return http.Response('{"playing":false,"song":{"id":"song"}}', 200);
    });
    final api = MusicApi(
      sso: SsoClient(store: MemoryCookieStore()),
      httpClient: client,
    );
    expect((await api.pause())?.bestSongId, 'song');
    final stopped = await api.stop();
    expect(stopped.stopped, isTrue);
    expect(stopped.hasSong, isFalse);
    expect(operations, ['pause', 'stop']);
  });

  for (final success in [true, false]) {
    test('only music prepares once, then finishes on ACK success=$success', () async {
      SharedPreferences.setMockInitialValues({});
      final finished = Completer<bool>();
      final calls = <String>[];
      const incoming =
          'event: HANDOFF\ndata: {"handoffId":"h","snapshot":{"mediaType":"music","itemId":"track"}}\n\n';
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/events')) {
          return http.Response(
            'event: PAUSE_HANDOFF\ndata: {"mediaType":"video","handoffId":"v"}\n\n'
            '$incoming$incoming',
            200,
          );
        }
        calls.add(req.url.path.split('/').last);
        return http.Response('{"ok":true}', success ? 200 : 404);
      });
      late final ContinuityService devices;
      devices = ContinuityService(
        api: MusicApi(
          sso: SsoClient(store: MemoryCookieStore()),
          httpClient: client,
        ),
        onIncomingHandoff: (_, _) async {
          calls.add('prepare');
          await devices.handleEvent(pause('during-prepare'));
          return true;
        },
        onPauseHandoff: (_, _) async => calls.add('pause'),
        onHandoffFinished: (ok) async => finished.complete(ok),
      );
      addTearDown(devices.dispose);
      await http.runWithClient(() => devices.init(), () => client);
      expect(
        await finished.future.timeout(const Duration(seconds: 2)),
        success,
      );
      expect(calls, ['prepare', 'ack']);
    });
  }
}
