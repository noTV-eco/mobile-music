import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/sso_client.dart';
import '../l10n/app_strings.dart';
import '../theme.dart';
import 'brand.dart';
import 'music_widgets.dart';
import 'state_views.dart';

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
  final _passwordFocus = FocusNode();
  final _totpFocus = FocusNode();
  bool _needs2fa = false;
  bool _showCookie = false;
  bool _obscurePassword = true;
  bool _busy = false;
  String? _error;

  AppStrings get s => widget.strings;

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
    _passwordFocus.dispose();
    _totpFocus.dispose();
    super.dispose();
  }

  void _fail(String message) {
    HapticFeedback.mediumImpact();
    setState(() => _error = message);
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_needs2fa) {
      if (_totp.text.trim().isEmpty) return _fail(s.tr('code_required'));
    } else if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      return _fail(s.tr('email_password_required'));
    }
    FocusScope.of(context).unfocus();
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
          TextInput.finishAutofillContext();
          widget.onSignedIn(session);
        case LoginNeeds2fa():
          setState(() {
            _needs2fa = true;
            _totp.clear();
          });
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _totpFocus.requestFocus(),
          );
        case LoginError():
          _fail(s.tr(_needs2fa ? 'twofa_failed' : 'login_failed'));
      }
    } catch (e) {
      if (mounted) _fail(friendlyError(s, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitCookie() async {
    if (_busy) return;
    if (_cookie.text.trim().isEmpty) return _fail(s.tr('cookie_required'));
    FocusScope.of(context).unfocus();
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
          _fail(s.tr('cookie_invalid'));
        case LoginNeeds2fa():
          break;
      }
    } catch (e) {
      if (mounted) _fail(friendlyError(s, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> _credentialFields() => [
    TextField(
      key: const ValueKey('email'),
      controller: _email,
      enabled: !_busy,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: const [AutofillHints.email, AutofillHints.username],
      decoration: InputDecoration(
        labelText: s.tr('email'),
        prefixIcon: const Icon(Icons.alternate_email_rounded),
      ),
      onSubmitted: (_) => _passwordFocus.requestFocus(),
    ),
    const SizedBox(height: Space.md),
    TextField(
      key: const ValueKey('password'),
      controller: _password,
      focusNode: _passwordFocus,
      enabled: !_busy,
      obscureText: _obscurePassword,
      textInputAction: TextInputAction.go,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: const [AutofillHints.password],
      decoration: InputDecoration(
        labelText: s.tr('password'),
        prefixIcon: const Icon(Icons.lock_outline_rounded),
        suffixIcon: IconButton(
          tooltip: s.tr(_obscurePassword ? 'show_password' : 'hide_password'),
          icon: Icon(
            _obscurePassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
        ),
      ),
      onSubmitted: (_) => _submit(),
    ),
  ];

  List<Widget> _twoFactorFields(ThemeData theme) => [
    Text(s.tr('twofa_title'), style: theme.textTheme.titleMedium),
    const SizedBox(height: Space.xs),
    Text(
      s.tr('totp_hint'),
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    ),
    const SizedBox(height: Space.lg),
    TextField(
      key: const ValueKey('totp'),
      controller: _totp,
      focusNode: _totpFocus,
      enabled: !_busy,
      keyboardType: TextInputType.visiblePassword,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: const [AutofillHints.oneTimeCode],
      style: theme.textTheme.titleLarge?.copyWith(letterSpacing: 4),
      decoration: InputDecoration(
        labelText: s.tr('totp_code'),
        prefixIcon: const Icon(Icons.pin_outlined),
      ),
      onSubmitted: (_) => _submit(),
    ),
  ];

  Widget _form(ThemeData theme) {
    final cs = theme.colorScheme;
    return AnimatedSize(
      duration: Motion.medium,
      curve: Motion.curve,
      alignment: Alignment.topCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSwitcher(
            duration: Motion.medium,
            switchInCurve: Motion.curve,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0.04, 0),
                  end: Offset.zero,
                ).animate(a),
                child: child,
              ),
            ),
            child: Column(
              key: ValueKey(_needs2fa),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _needs2fa
                  ? _twoFactorFields(theme)
                  : _credentialFields(),
            ),
          ),
          _ErrorBanner(message: _error),
          const SizedBox(height: Space.xl),
          GradientButton(
            label: s.tr(_needs2fa ? 'verify_2fa' : 'sign_in'),
            icon: _needs2fa ? Icons.verified_user_rounded : null,
            busy: _busy,
            expand: true,
            onPressed: _busy ? null : _submit,
          ),
          const SizedBox(height: Space.sm),
          if (_needs2fa)
            TextButton.icon(
              onPressed: _busy
                  ? null
                  : () {
                      widget.sso.cancel2fa();
                      setState(() {
                        _needs2fa = false;
                        _error = null;
                      });
                    },
              icon: const Icon(Icons.arrow_back_rounded),
              label: Text(s.tr('back_to_sign_in')),
            )
          else ...[
            TextButton(
              style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant),
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _showCookie = !_showCookie;
                      _error = null;
                    }),
              child: Text(
                s.tr(_showCookie ? 'hide_cookie_login' : 'use_cookie_instead'),
                textAlign: TextAlign.center,
              ),
            ),
            if (_showCookie) ...[
              const SizedBox(height: Space.sm),
              TextField(
                key: const ValueKey('cookie'),
                controller: _cookie,
                enabled: !_busy,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.go,
                decoration: InputDecoration(
                  labelText: s.tr('sso_cookie_label'),
                  prefixIcon: const Icon(Icons.key_rounded),
                ),
                onSubmitted: (_) => _submitCookie(),
              ),
              const SizedBox(height: Space.md),
              OutlinedButton(
                onPressed: _busy ? null : _submitCookie,
                child: Text(s.tr('connect')),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _intro(ThemeData theme, {required bool wide}) {
    final cs = theme.colorScheme;
    final align = wide ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final textAlign = wide ? TextAlign.start : TextAlign.center;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: align,
      children: [
        BrandLogo(size: wide ? 112 : 84),
        SizedBox(height: wide ? Space.xxl : Space.xl),
        Text(
          s.tr('login_tagline'),
          textAlign: textAlign,
          style:
              (wide
                      ? theme.textTheme.displaySmall
                      : theme.textTheme.headlineMedium)
                  ?.copyWith(height: 1.1),
        ),
        const SizedBox(height: Space.md),
        Text(
          s.tr('sign_in_subtitle'),
          textAlign: textAlign,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _card(ThemeData theme) {
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: (dark ? Ember.nightRaised : Colors.white).withValues(
          alpha: dark ? 0.82 : 0.9,
        ),
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(
          color: (dark ? Colors.white : Ember.plum).withValues(alpha: 0.08),
        ),
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : Ember.plum).withValues(
              alpha: dark ? 0.4 : 0.10,
            ),
            blurRadius: 40,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.xl,
          Space.xl,
          Space.xl,
          Space.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.tr('sign_in_title'), style: theme.textTheme.titleLarge),
            const SizedBox(height: Space.lg),
            _form(theme),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: EmberBackdrop(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 760;
              final Widget body = wide
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: Row(
                        children: [
                          Expanded(child: _intro(theme, wide: true)),
                          const SizedBox(width: Space.xxxl),
                          SizedBox(width: 420, child: _card(theme)),
                        ],
                      ),
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _intro(theme, wide: false),
                          const SizedBox(height: Space.xxl),
                          _card(theme),
                        ],
                      ),
                    );
              return Center(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.symmetric(
                    horizontal: wide ? Space.xxl : Space.lg,
                    vertical: Space.xl,
                  ),
                  child: AutofillGroup(child: FadeSlideIn(child: body)),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String? message;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AnimatedSwitcher(
      duration: Motion.medium,
      transitionBuilder: (child, a) => SizeTransition(
        sizeFactor: a,
        child: FadeTransition(opacity: a, child: child),
      ),
      child: message == null
          ? const SizedBox(width: double.infinity, key: ValueKey('none'))
          : Padding(
              key: ValueKey(message),
              padding: const EdgeInsets.only(top: Space.md),
              child: Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.md,
                    vertical: Space.sm + Space.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: cs.errorContainer,
                    borderRadius: BorderRadius.circular(Radii.sm),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 20,
                        color: cs.onErrorContainer,
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Text(
                          message!,
                          style: TextStyle(color: cs.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
