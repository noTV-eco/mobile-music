import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noemt_m3e/noemt_m3e.dart';

import 'api/music_api.dart';
import 'l10n/app_strings.dart';
import 'auth/sso_client.dart';
import 'services/music_audio_handler.dart';
import 'theme.dart';
import 'ui/brand.dart';
import 'ui/home_shell.dart';
import 'ui/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw behind the status and navigation bars; screens handle insets.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await MusicNotifications.instance.init();
  runApp(const NoemtMusicApp());
}

class NoemtMusicApp extends StatefulWidget {
  const NoemtMusicApp({super.key, this.sso});
  final SsoClient? sso;

  @override
  State<NoemtMusicApp> createState() => _NoemtMusicAppState();
}

class _NoemtMusicAppState extends State<NoemtMusicApp> {
  late final SsoClient _sso = widget.sso ?? SsoClient();
  late final MusicApi _api = MusicApi(sso: _sso);
  late final AccountThemeController _theme = AccountThemeController(
    headers: () => ssoCookieHeaders(_sso.cookie),
    fallbackSeed: kMusicAccent,
    onLanguage: _onAccountLanguage,
    onSignedOut: _check,
  );
  SessionInfo? _session;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _theme.start();
    _check();
  }

  @override
  void dispose() {
    _theme.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final s = await _sso.checkSession();
      if (mounted) {
        setState(() {
          _session = s.authenticated ? s : null;
          _checking = false;
        });
        _syncTheme();
      }
    } catch (_) {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _syncTheme() => _session == null ? _theme.disconnect() : _theme.connect();

  void _setSession(SessionInfo? s) {
    setState(() => _session = s);
    _syncTheme();
  }

  /// The account language changed on another device: follow it without a restart.
  void _onAccountLanguage(String language) {
    final s = _session;
    if (s == null || s.language == language || !mounted) return;
    setState(
      () => _session = SessionInfo(
        authenticated: s.authenticated,
        email: s.email,
        displayName: s.displayName,
        language: language,
        userKey: s.userKey,
        isAdmin: s.isAdmin,
        offline: s.offline,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AccountThemeBuilder(
      controller: _theme,
      builder: (context, light, dark, mode) => MaterialApp(
      title: 'noTV Music',
      debugShowCheckedModeBanner: false,
      locale: Locale(resolveAppLanguage(_session?.language)),
      supportedLocales: const [Locale('en'), Locale('de'), Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: light,
      darkTheme: dark,
      themeMode: mode,
      builder: M3eScale.wrap,
      home: AnimatedSwitcher(
        duration: Motion.slow,
        switchInCurve: Motion.curve,
        child: _checking
            ? BrandSplash(
                key: const ValueKey('splash'),
                title: AppStrings.forSessionLanguage(null).tr('app_name'),
                label: AppStrings.forSessionLanguage(null)
                    .tr('checking_session'),
              )
            : (_session == null
                  ? LoginScreen(
                      key: const ValueKey('login'),
                      strings: AppStrings.forSessionLanguage(null),
                      sso: _sso,
                      onSignedIn: _setSession,
                    )
                  : MusicHomeShell(
                      key: const ValueKey('home'),
                      api: _api,
                      sso: _sso,
                      session: _session!,
                      onSignedOut: () => _setSession(null),
                    )),
      ),
      ),
    );
  }
}
