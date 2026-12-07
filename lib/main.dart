import 'package:material_ui/material_ui.dart';

import 'api/music_api.dart';
import 'l10n/app_strings.dart';
import 'auth/sso_client.dart';
import 'services/music_audio_handler.dart';
import 'theme.dart';
import 'ui/home_shell.dart';
import 'ui/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
      locale: Locale(resolveAppLanguage(_session?.language)),
      supportedLocales: const [Locale('en'), Locale('de')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: NoemtTheme.light(),
      darkTheme: NoemtTheme.dark(),
      themeMode: ThemeMode.system,
      home: _checking
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : (_session == null
                ? LoginScreen(
                    strings: AppStrings.forSessionLanguage(null),
                    sso: _sso,
                    onSignedIn: (s) => setState(() => _session = s),
                  )
                : MusicHomeShell(
                    api: _api,
                    sso: _sso,
                    session: _session!,
                    onSignedOut: () => setState(() => _session = null),
                  )),
    );
  }
}
