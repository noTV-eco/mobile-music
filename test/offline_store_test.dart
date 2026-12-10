import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noemt_music/api/music_api.dart';
import 'package:noemt_music/auth/sso_client.dart';
import 'package:noemt_music/l10n/app_strings.dart';
import 'package:noemt_music/offline/offline_store.dart';
import 'package:noemt_music/ui/downloads_screen.dart';

const _mb = 1024 * 1024;

OfflineEntry _e(String id, int size, {bool pinned = false, int used = 0}) =>
    OfflineEntry(
      id: id,
      title: id,
      artist: '',
      mime: 'audio/mpeg',
      size: size,
      etag: '',
      pinned: pinned,
      addedAt: 0,
      lastUsed: used,
    );

/// Serves `/app/api/offline/tracks/{id}/audio` with [bytes] (Range aware).
MockClient _server(
  List<int> bytes, {
  List<http.BaseRequest>? seen,
  int status = 200,
}) {
  return MockClient.streaming((req, _) async {
    seen?.add(req);
    if (status != 200) {
      return http.StreamedResponse(Stream.value(const []), status);
    }
    final range = req.headers['Range'];
    if (range != null) {
      final start = int.parse(range.substring(6, range.length - 1));
      final part = bytes.sublist(start);
      return http.StreamedResponse(
        Stream.value(part),
        206,
        headers: {
          'content-range': 'bytes $start-${bytes.length - 1}/${bytes.length}',
          'etag': '"e1"',
        },
      );
    }
    return http.StreamedResponse(
      Stream.value(bytes),
      200,
      headers: {'etag': '"e1"'},
    );
  });
}

void main() {
  late Directory dir;
  setUp(
    () async => dir = await Directory.systemTemp.createTemp('offline_test'),
  );
  tearDown(() async => dir.delete(recursive: true));

  OfflineStore make(http.Client client, {NetworkKind net = NetworkKind.wifi}) =>
      OfflineStore(
        directory: dir,
        client: client,
        origin: 'https://media.example',
        headers: () => {'Cookie': 'x'},
        network: () async => net,
      );

  test(
    'eviction drops least recently played cached songs, never saved ones',
    () {
      final entries = [
        _e('a', 40, pinned: true, used: 1),
        _e('b', 30, used: 5),
        _e('c', 30, used: 2),
      ];
      expect(planEviction(entries, 100).evict, isEmpty);
      expect(planEviction(entries, 100, incoming: 20).evict, ['c']);
      expect(planEviction(entries, 100, incoming: 50).evict, ['c', 'b']);
      expect(planEviction(entries, 100, incoming: 70).fits, isFalse);
      final u = offlineUsage(entries);
      expect((u.saved, u.cached, u.total), (40, 60, 100));
    },
  );

  test('automatic caching follows switch, Wi-Fi only and connection', () {
    const on = OfflineSettings();
    expect(autoCacheAllowed(on, NetworkKind.wifi), isTrue);
    expect(autoCacheAllowed(on, NetworkKind.mobile), isFalse);
    expect(autoCacheAllowed(on, NetworkKind.unknown), isFalse);
    expect(
      autoCacheAllowed(on.copyWith(wifiOnly: false), NetworkKind.mobile),
      isTrue,
    );
    expect(
      autoCacheAllowed(on.copyWith(autoCache: false), NetworkKind.wifi),
      isFalse,
    );
    expect(
      autoCacheAllowed(on.copyWith(wifiOnly: false), NetworkKind.none),
      isFalse,
    );
    expect(OfflineSettings.sanitize({'limitBytes': 3}).limitBytes, 2048 * _mb);
    expect(formatBytes(1536 * _mb), '1.5 GB');
    expect(formatBytes(1536 * _mb, de: true), '1,5 GB');
  });

  test('only saveable tracks parse from the server list', () {
    expect(
      OfflineTrack.fromJson({'id': 'a1', 'title': 'T', 'sizeBytes': 3})?.id,
      'a1',
    );
    expect(OfflineTrack.fromJson({'id': 'apple', 'saveable': false}), isNull);
    expect(OfflineTrack.fromJson({'id': '../x'}), isNull);
  });

  test('save writes the file and index; a new store finds it again', () async {
    final bytes = List<int>.generate(1000, (i) => i % 256);
    final seen = <http.BaseRequest>[];
    final s = make(_server(bytes, seen: seen));
    await s.load();
    await s.save(
      OfflineTrack(id: 'a1', title: 'Song', sizeBytes: bytes.length),
    );
    expect(s.isPinned('a1'), isTrue);
    expect(await s.fileFor('a1')!.readAsBytes(), bytes);
    expect(seen.single.url.path, '/app/api/offline/tracks/a1/audio');
    expect(seen.single.headers['Cookie'], 'x');

    final again = make(_server(bytes));
    await again.load();
    expect(again.has('a1'), isTrue);
    expect(again.entry('a1')!.etag, '"e1"');
  });

  test('an interrupted download resumes with Range and If-Range', () async {
    final bytes = List<int>.generate(1000, (i) => i % 256);
    await dir.create(recursive: true);
    await File('${dir.path}/a1.part').writeAsBytes(bytes.sublist(0, 400));
    final seen = <http.BaseRequest>[];
    final s = make(_server(bytes, seen: seen));
    await s.load();
    await s.save(
      OfflineTrack(id: 'a1', title: 'Song', sizeBytes: 1000, etag: '"e1"'),
    );
    expect(seen.single.headers['Range'], 'bytes=400-');
    expect(seen.single.headers['If-Range'], '"e1"');
    expect(await s.fileFor('a1')!.readAsBytes(), bytes);
  });

  test('automatic cache respects network and the size limit', () async {
    final big = List<int>.filled(100, 1);
    final mobile = make(_server(big), net: NetworkKind.mobile);
    await mobile.load();
    expect(
      await mobile.save(
        const OfflineTrack(id: 'c0', title: 'c', sizeBytes: 100),
        pinned: false,
      ),
      isNull,
    );

    final s = make(_server(big));
    await s.load();
    // Limit steps are large; use the smallest and fake sizes in the index via sizeBytes.
    await s.updateSettings(
      s.settings.copyWith(limitBytes: offlineLimitSteps.first),
    );
    expect(s.settings.limitBytes, 256 * _mb);
    await s.save(
      const OfflineTrack(id: 'c1', title: 'c1', sizeBytes: 100),
      pinned: false,
    );
    expect(s.has('c1'), isTrue);
    expect(s.isPinned('c1'), isFalse);
    await s.save(const OfflineTrack(id: 'c1', title: 'c1', sizeBytes: 100));
    expect(s.isPinned('c1'), isTrue, reason: 'saving a cached song pins it');
    await s.clear();
    expect(s.has('c1'), isTrue, reason: 'clear cache keeps saved songs');
    await s.clear(onlyCached: false);
    expect(s.entries, isEmpty);
    expect(
      dir.listSync().whereType<File>().where((f) => f.path.endsWith('.audio')),
      isEmpty,
    );
  });

  test('a short or failed download is refused and not indexed', () async {
    final s = make(_server(List<int>.filled(10, 1)));
    await s.load();
    await expectLater(
      s.save(const OfflineTrack(id: 'a', title: 'a', sizeBytes: 20)),
      throwsA(
        isA<OfflineException>().having(
          (e) => e.code,
          'code',
          'download_failed',
        ),
      ),
    );
    final bad = make(_server(const [], status: 500));
    await expectLater(
      bad.save(const OfflineTrack(id: 'b', title: 'b', sizeBytes: 1)),
      throwsA(isA<OfflineException>()),
    );
    expect(s.has('a') || bad.has('b'), isFalse);
  });

  test(
    'load drops index rows without a file and files without a row',
    () async {
      final s = make(_server(List<int>.filled(5, 1)));
      await s.load();
      await s.save(const OfflineTrack(id: 'k', title: 'k', sizeBytes: 5));
      await File('${dir.path}/k.audio').delete();
      await File('${dir.path}/orphan.audio').writeAsBytes([1]);
      final again = make(_server(const []));
      await again.load();
      expect(again.has('k'), isFalse);
      expect(File('${dir.path}/orphan.audio').existsSync(), isFalse);
    },
  );

  testWidgets(
    'Downloads screen lists own songs, saves one and shows settings',
    (tester) async {
      final bytes = List<int>.filled(2048, 7);
      late OfflineStore store;
      await tester.runAsync(() async {
        store = make(_server(bytes));
        await store.load();
      });
      final net = StreamController<NetworkKind>.broadcast();
      final api = MusicApi(
        sso: SsoClient(store: MemoryCookieStore()),
        httpClient: _server(bytes),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: DownloadsScreen(
            api: api,
            strings: const AppStrings('en'),
            store: store,
            networkChanges: net.stream,
            loadLibrary: () async => const [
              OfflineTrack(
                id: 'a1',
                title: 'First song',
                artist: 'Nina',
                sizeBytes: 2048,
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Downloads'), findsOneWidget);
      expect(find.text('First song'), findsOneWidget);
      expect(find.text('Cache played songs'), findsOneWidget);
      await tester.runAsync(
        () => store.save(
          const OfflineTrack(id: 'a1', title: 'First song', sizeBytes: 2048),
        ),
      );
      await tester.pump();
      expect(find.byIcon(Icons.download_done_rounded), findsOneWidget);
      net.add(NetworkKind.none);
      await tester.pump();
      expect(find.text('Offline'), findsOneWidget);
      await net.close();
    },
  );
}
