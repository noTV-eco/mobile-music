import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../api/music_api.dart';
import '../models/music_models.dart';
import 'offline_store.dart';

/// One [OfflineStore] per app process, in the app support directory (not
/// backed up, not visible in the files app, removed with the app).
class OfflineService {
  OfflineService._();

  static OfflineStore? _store;

  static Future<OfflineStore> store(MusicApi api) async {
    final existing = _store;
    if (existing != null) return existing;
    final base = await getApplicationSupportDirectory();
    final s = OfflineStore(
      directory: Directory('${base.path}/offline_music'),
      client: api.httpClient,
      origin: kMediaOrigin,
      headers: () => api.authHeaders,
      network: currentNetwork,
    );
    await s.load();
    return _store ??= s;
  }

  static Future<NetworkKind> currentNetwork() async {
    try {
      return networkKindOf(await Connectivity().checkConnectivity());
    } catch (_) {
      return NetworkKind.unknown;
    }
  }

  static Stream<NetworkKind> networkChanges() =>
      Connectivity().onConnectivityChanged.map(networkKindOf);
}

NetworkKind networkKindOf(List<ConnectivityResult> results) {
  if (results.isEmpty || results.every((r) => r == ConnectivityResult.none)) {
    return NetworkKind.none;
  }
  if (results.contains(ConnectivityResult.wifi) ||
      results.contains(ConnectivityResult.ethernet)) {
    return NetworkKind.wifi;
  }
  if (results.contains(ConnectivityResult.mobile)) return NetworkKind.mobile;
  return NetworkKind.other;
}
