import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme.dart';
import 'music_widgets.dart';

/// Account: profile hero, listening options and sign out, as grouped tiles.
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
  });

  final AppStrings strings;
  final String email;
  final bool localAudio;
  final VoidCallback onToggleAudio;
  final VoidCallback? onHandoff;
  final VoidCallback onAux;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = strings;
    final bottom = MediaQuery.paddingOf(context).bottom;

    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.xs,
        Space.xl,
        Space.xs,
        Space.sm,
      ),
      child: Semantics(
        header: true,
        child: Text(
          title.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
      ),
    );

    Widget group(List<Widget> children) => DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Divider(
                  indent: 72,
                  endIndent: Space.lg,
                  color: cs.outlineVariant,
                ),
              children[i],
            ],
          ],
        ),
      ),
    );

    Widget tileIcon(IconData icon, {Color? color}) => Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: (color ?? cs.primary).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: Icon(icon, color: color ?? cs.primary, size: 22),
    );

    final chevron = Icon(
      Icons.chevron_right_rounded,
      color: cs.onSurfaceVariant,
    );

    final profile = Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.xl),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Ember.coral.withValues(alpha: 0.22),
            Ember.magenta.withValues(alpha: 0.22),
          ],
        ),
        border: Border.all(color: cs.primary.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Monogram(text: email, size: 60),
          const SizedBox(width: Space.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.tr('app_name'), style: theme.textTheme.titleLarge),
                if (email.isNotEmpty) ...[
                  const SizedBox(height: Space.xxs),
                  Text(
                    s.tr('signed_in_as', {'email': email}),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              Space.lg,
              0,
              Space.lg,
              Space.xl + bottom,
            ),
            children: [
              LargeTitle(
                title: s.tr('tab_account'),
                padding: const EdgeInsets.fromLTRB(0, Space.lg, 0, Space.lg),
              ),
              FadeSlideIn(child: profile),
              section(s.tr('audio_section')),
              FadeSlideIn(
                index: 1,
                child: group([
                  SwitchListTile(
                    secondary: tileIcon(
                      localAudio
                          ? Icons.headphones_rounded
                          : Icons.headphones_outlined,
                    ),
                    title: Text(
                      s.tr(localAudio ? 'listening_here' : 'listen_here'),
                    ),
                    subtitle: Text(
                      s.tr(
                        localAudio ? 'listening_here_sub' : 'listen_here_sub',
                      ),
                    ),
                    value: localAudio,
                    onChanged: (_) => onToggleAudio(),
                  ),
                  ListTile(
                    leading: tileIcon(Icons.devices_rounded),
                    title: Text(s.tr('device_handoff')),
                    subtitle: Text(s.tr('device_handoff_short')),
                    trailing: chevron,
                    enabled: onHandoff != null,
                    onTap: onHandoff,
                  ),
                  ListTile(
                    leading: tileIcon(Icons.groups_rounded),
                    title: Text(s.tr('aux_title')),
                    subtitle: Text(s.tr('aux_short')),
                    trailing: chevron,
                    onTap: onAux,
                  ),
                ]),
              ),
              section(s.tr('account_section')),
              FadeSlideIn(
                index: 2,
                child: group([
                  ListTile(
                    leading: tileIcon(Icons.logout_rounded, color: cs.error),
                    title: Text(
                      s.tr('sign_out'),
                      style: TextStyle(
                        color: cs.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onTap: onSignOut,
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
