import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/music_models.dart';

abstract class CookieStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

class SecureCookieStore implements CookieStore {
  SecureCookieStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'noemt_sso_cookie';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class MemoryCookieStore implements CookieStore {
  String? _val;
  @override
  Future<String?> read() async => _val;
  @override
  Future<void> write(String value) async => _val = value;
  @override
  Future<void> clear() async => _val = null;
}

class SessionInfo {
  const SessionInfo({
    required this.authenticated,
    this.email,
    this.displayName,
    this.language,
    this.userKey,
    this.offline = false,
    this.isAdmin = false,
  });

  final bool authenticated;
  final String? email;
  final String? displayName;
  final String? language;
  final String? userKey;

  /// Signed in, but the server could not be reached: the last known session (offline downloads keep working).
  final bool offline;
  final bool isAdmin;
}

sealed class LoginResult {
  const LoginResult();
}

class LoginSuccess extends LoginResult {
  const LoginSuccess(this.session);
  final SessionInfo session;
}

class LoginNeeds2fa extends LoginResult {
  const LoginNeeds2fa();
}

class LoginError extends LoginResult {
  const LoginError(this.message);
  final String message;
}

class SsoClient {
  SsoClient({http.Client? httpClient, CookieStore? store})
    : _http = httpClient ?? http.Client(),
      _store = store ?? SecureCookieStore();

  final http.Client _http;
  final CookieStore _store;
  String? _cookie;
  String? _pending2faCookie;

  String? get cookie => _cookie;
  String? get pending2faCookie => _pending2faCookie;

  Future<String?> loadCookie() async {
    _cookie = await _store.read();
    return _cookie;
  }

  Map<String, String> authHeaders([Map<String, String>? extra]) {
    final h = <String, String>{'Origin': kMediaOrigin, ...?extra};
    if (_cookie != null && _cookie!.isNotEmpty) {
      h['Cookie'] = 'noemt_sso=$_cookie';
      h['X-SSO-Cookie'] = _cookie!;
    }
    return h;
  }

  static String? extractCookie(String rawSetCookie, String name) {
    final pattern = RegExp('(?:^|,\\s*)${RegExp.escape(name)}=([^;,\\s]+)');
    final matches = pattern.allMatches(rawSetCookie).toList();
    if (matches.isEmpty) return null;
    return matches.last.group(1);
  }

  void _captureCookies(http.BaseResponse resp) {
    final raw = resp.headers['set-cookie'];
    if (raw == null || raw.isEmpty) return;
    final sso = extractCookie(raw, 'noemt_sso');
    if (sso != null && sso.isNotEmpty) {
      _cookie = sso;
    }
    final pending2fa = extractCookie(raw, 'noemt_2fa_pending');
    if (pending2fa != null && pending2fa.isNotEmpty) {
      _pending2faCookie = pending2fa;
    }
  }

  Future<void> _persistCookie() async {
    if (_cookie != null && _cookie!.isNotEmpty) {
      await _store.write(_cookie!);
    }
  }

  void cancel2fa() {
    _pending2faCookie = null;
  }

  Future<SessionInfo> checkSession() async {
    await loadCookie();
    if (_cookie == null || _cookie!.isEmpty) {
      return const SessionInfo(authenticated: false);
    }
    final http.Response r;
    try {
      r = await _http
          .get(Uri.parse('$kMediaOrigin/app/api/session'), headers: authHeaders())
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      return _offlineSession();
    }
    if (r.statusCode >= 500) return _offlineSession();
    if (r.statusCode != 200) return const SessionInfo(authenticated: false);
    final d = jsonDecode(r.body) as Map<String, dynamic>;
    final session = SessionInfo(
      authenticated: d['authenticated'] == true,
      email: (d['email'] ?? d['user'])?.toString(),
      displayName: d['displayName']?.toString(),
      language: d['language']?.toString(),
      userKey: d['userKey']?.toString(),
      isAdmin: d['isAdmin'] == true,
    );
    if (session.authenticated) await _rememberSession(session);
    return session;
  }

  static const _lastSessionKey = 'noemt_last_session';

  /// Remembers who was signed in, for starting offline.
  Future<void> _rememberSession(SessionInfo s) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _lastSessionKey,
        jsonEncode({'email': s.email, 'displayName': s.displayName, 'language': s.language, 'userKey': s.userKey}),
      );
    } catch (_) {}
  }

  /// The server is unreachable but a cookie is stored: stay signed in with the last known session
  /// (like the iOS app). A real sign-out (401/403) still ends the session.
  Future<SessionInfo> _offlineSession() async {
    Map<String, dynamic> d = const {};
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_lastSessionKey);
      if (raw != null) d = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {}
    return SessionInfo(
      authenticated: true,
      offline: true,
      email: d['email']?.toString(),
      displayName: d['displayName']?.toString(),
      language: d['language']?.toString(),
      userKey: d['userKey']?.toString(),
    );
  }

  Future<LoginResult> login(String email, String password) async {
    _pending2faCookie = null;
    final r = await _http.post(
      Uri.parse('$kAccountOrigin/sso/login'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({'email': email.trim(), 'password': password}),
    );
    _captureCookies(r);
    await _persistCookie();
    Map<String, dynamic> body = {};
    try {
      body = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {}
    if (r.statusCode >= 400) {
      return LoginError(
        (body['error'] ?? 'Sign in failed (${r.statusCode})').toString(),
      );
    }
    if (body['requires2fa'] == true) {
      return const LoginNeeds2fa();
    }
    final session = await checkSession();
    return session.authenticated
        ? LoginSuccess(session)
        : LoginError(
            (body['error'] ?? 'No session cookie returned').toString(),
          );
  }

  Future<LoginResult> verify2fa(String code) async {
    final cookieParts = <String>[];
    if (_pending2faCookie != null && _pending2faCookie!.isNotEmpty) {
      cookieParts.add('noemt_2fa_pending=$_pending2faCookie');
    }
    if (_cookie != null && _cookie!.isNotEmpty) {
      cookieParts.add('noemt_sso=$_cookie');
    }
    final headers = <String, String>{
      'Content-Type': 'application/x-www-form-urlencoded',
    };
    if (cookieParts.isNotEmpty) {
      headers['Cookie'] = cookieParts.join('; ');
    }
    final req = http.Request('POST', Uri.parse('$kAccountOrigin/sso/2fa'))
      ..followRedirects = false
      ..headers.addAll(headers)
      ..bodyFields = {'code': code.trim()};
    final streamed = await _http.send(req);
    final resp = await http.Response.fromStream(streamed);
    _captureCookies(resp);
    await _persistCookie();
    final loc = resp.headers['location'] ?? '';
    if (loc.contains('error=')) {
      final rawErr = loc.split('error=').last.split('&').first;
      return LoginError(Uri.decodeQueryComponent(rawErr));
    }
    if (resp.statusCode >= 400) {
      return LoginError('2FA verification failed (${resp.statusCode})');
    }
    final session = await checkSession();
    if (session.authenticated) {
      _pending2faCookie = null;
      return LoginSuccess(session);
    }
    return const LoginError('2FA verification failed');
  }

  Future<LoginResult> loginWithCookie(String value) async {
    var trimmed = value.trim();
    if (trimmed.startsWith('noemt_sso=')) {
      trimmed = trimmed.substring('noemt_sso='.length).split(';').first.trim();
    }
    if (trimmed.isEmpty) {
      return const LoginError('Invalid or expired session cookie');
    }
    _cookie = trimmed;
    await _persistCookie();
    final session = await checkSession();
    if (session.authenticated) return LoginSuccess(session);
    await clearLocalSession();
    return const LoginError('Invalid or expired session cookie');
  }

  Future<void> clearLocalSession() async {
    _cookie = null;
    _pending2faCookie = null;
    await _store.clear();
  }

  Future<void> logout() async {
    if (_cookie != null && _cookie!.isNotEmpty) {
      try {
        await _http.post(
          Uri.parse('$kMediaOrigin/app/api/logout'),
          headers: authHeaders({'Content-Type': 'application/json'}),
          body: '{}',
        );
      } catch (_) {}
    }
    await clearLocalSession();
  }
}
