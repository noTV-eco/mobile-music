import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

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
  SessionInfo? _session;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final s = await _sso.checkSession();
      if (mounted) {
        setState(() {
          _session = s.authenticated ? s : null;
          _checking = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'noTV Music',
      debugShowCheckedModeBanner: false,
      locale: Locale(resolveAppLanguage(_session?.language)),
      supportedLocales: const [Locale('en'), Locale('de')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: NoemtTheme.light(),
      darkTheme: NoemtTheme.dark(),
      themeMode: ThemeMode.system,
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
                      onSignedIn: (s) => setState(() => _session = s),
                    )
                  : MusicHomeShell(
                      key: const ValueKey('home'),
                      api: _api,
                      sso: _sso,
                      session: _session!,
                      onSignedOut: () => setState(() => _session = null),
                    )),
      ),
    );
  }
}
