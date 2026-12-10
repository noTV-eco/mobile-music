import 'package:material_ui/material_ui.dart';
import 'package:noemt_m3e/noemt_m3e.dart';

import '../l10n/app_strings.dart';
import '../theme.dart';
import 'music_widgets.dart';

/// Account: who is signed in, listening options and sign out, as plain
/// settings rows grouped under small headings.
class AccountView extends StatelessWidget {
  const AccountView({
    super.key,
    required this.strings,
    required this.email,
    required this.localAudio,
    required this.onToggleAudio,
    required this.onHandoff,
    required this.onAux,
    required this.onSignOut,
    this.onDownloads,
  });

  final AppStrings strings;
  final String email;
  final bool localAudio;
  final VoidCallback onToggleAudio;
  final VoidCallback? onHandoff;
  final VoidCallback onAux;
  final VoidCallback onSignOut;
  final VoidCallback? onDownloads;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = strings;
    final bottom = MediaQuery.paddingOf(context).bottom;

    Widget heading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.xl,
        Space.lg,
        Space.xs,
      ),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: cs.onSurfaceVariant,
          ),
        ),
      ),
    );

    final chevron = Icon(
      Icons.chevron_right_rounded,
      color: cs.onSurfaceVariant,
    );

    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: EdgeInsets.only(bottom: Space.xl + bottom),
            children: [
              LargeTitle(title: s.tr('tab_account')),
              if (email.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                  child: Text(
                    s.tr('signed_in_as', {'email': email}),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              heading(s.tr('audio_section')),
              SwitchListTile(
                secondary: Icon(
                  localAudio
                      ? Icons.headphones_rounded
                      : Icons.headphones_outlined,
                  color: cs.onSurfaceVariant,
                ),
                title: Text(
                  s.tr(localAudio ? 'listening_here' : 'listen_here'),
                ),
                subtitle: Text(
                  s.tr(localAudio ? 'listening_here_sub' : 'listen_here_sub'),
                ),
                value: localAudio,
                onChanged: (_) => onToggleAudio(),
              ),
              if (onDownloads != null)
                ListTile(
                  leading: const Icon(Icons.download_for_offline_outlined),
                  title: Text(s.tr('dl_title')),
                  subtitle: Text(s.tr('dl_entry_sub')),
                  trailing: chevron,
                  onTap: onDownloads,
                ),
              ListTile(
                leading: const Icon(Icons.devices_rounded),
                title: Text(s.tr('device_handoff')),
                subtitle: Text(s.tr('device_handoff_short')),
                trailing: chevron,
                enabled: onHandoff != null,
                onTap: onHandoff,
              ),
              ListTile(
                leading: const Icon(Icons.groups_rounded),
                title: Text(s.tr('aux_title')),
                subtitle: Text(s.tr('aux_short')),
                trailing: chevron,
                onTap: onAux,
              ),
              heading(s.tr('account_section')),
              const AppearanceTile(),
              ListTile(
                leading: Icon(Icons.logout_rounded, color: cs.error),
                title: Text(
                  s.tr('sign_out'),
                  style: TextStyle(color: cs.error),
                ),
                onTap: onSignOut,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
