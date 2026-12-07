import 'package:material_ui/material_ui.dart';

import '../auth/sso_client.dart';
import '../l10n/app_strings.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.sso,
    required this.strings,
    required this.onSignedIn,
    this.initialError,
  });

  final SsoClient sso;
  final AppStrings strings;
  final void Function(SessionInfo session) onSignedIn;
  final String? initialError;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _totp = TextEditingController();
  final _cookie = TextEditingController();
  bool _needs2fa = false;
  bool _showCookie = false;
  bool _obscurePassword = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _totp.dispose();
    _cookie.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = widget.strings;
    if (_needs2fa) {
      if (_totp.text.trim().isEmpty) {
        setState(() => _error = s.tr('code_required'));
        return;
      }
    } else {
      if (_email.text.trim().isEmpty || _password.text.isEmpty) {
        setState(() => _error = s.tr('email_password_required'));
        return;
      }
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = _needs2fa
          ? await widget.sso.verify2fa(_totp.text)
          : await widget.sso.login(_email.text, _password.text);
      if (!mounted) return;
      switch (res) {
        case LoginSuccess(:final session):
          widget.onSignedIn(session);
        case LoginNeeds2fa():
          setState(() {
            _needs2fa = true;
            _totp.clear();
          });
        case LoginError():
          setState(() => _error = widget.strings.tr('error_load_failed'));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = widget.strings.tr('error_load_failed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitCookie() async {
    final s = widget.strings;
    if (_cookie.text.trim().isEmpty) {
      setState(() => _error = s.tr('cookie_required'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.sso.loginWithCookie(_cookie.text);
      if (!mounted) return;
      switch (res) {
        case LoginSuccess(:final session):
          widget.onSignedIn(session);
        case LoginError():
          setState(() => _error = widget.strings.tr('error_load_failed'));
        case LoginNeeds2fa():
          break;
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = widget.strings.tr('error_load_failed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.music_note_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.tr('app_name'),
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  s.tr('sign_in_subtitle'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (!_needs2fa) ...[
                        TextField(
                          controller: _email,
                          enabled: !_busy,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          decoration: InputDecoration(
                            labelText: s.tr('email'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _password,
                          enabled: !_busy,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          decoration: InputDecoration(
                            labelText: s.tr('password'),
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                          ),
                          onSubmitted: (_) => _submit(),
                        ),
                      ] else ...[
                        Text(
                          s.tr('totp_hint'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _totp,
                          enabled: !_busy,
                          keyboardType: TextInputType.text,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          decoration: InputDecoration(
                            labelText: s.tr('totp_code'),
                            border: const OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _submit(),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _needs2fa
                                    ? s.tr('verify_2fa')
                                    : s.tr('sign_in'),
                              ),
                      ),
                      if (_needs2fa) ...[
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () {
                                  widget.sso.cancel2fa();
                                  setState(() {
                                    _needs2fa = false;
                                    _error = null;
                                  });
                                },
                          child: Text(s.tr('back_to_sign_in')),
                        ),
                      ] else ...[
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () =>
                                    setState(() => _showCookie = !_showCookie),
                          child: Text(
                            _showCookie
                                ? s.tr('hide_cookie_login')
                                : s.tr('use_cookie_instead'),
                          ),
                        ),
                        if (_showCookie) ...[
                          const SizedBox(height: 6),
                          TextField(
                            controller: _cookie,
                            enabled: !_busy,
                            decoration: InputDecoration(
                              labelText: s.tr('sso_cookie_label'),
                              border: const OutlineInputBorder(),
                            ),
                            onSubmitted: (_) => _submitCookie(),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: _busy ? null : _submitCookie,
                            child: Text(s.tr('connect')),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
