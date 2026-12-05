import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pilah_mobile/core/bases/widgets/custom_status_badge.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/design/widgets/app_icon_button.dart';
import 'package:pilah_mobile/features/authentication/application/role_gain.dart';
import 'package:pilah_mobile/features/authentication/application/role_switch_coordinator.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/role_switch_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';

/// Switching the session between the two roles an account holds.
///
/// Two shapes, one coordinator: [RoleSwitcher] in the profile account card,
/// and [RoleSwitchNavTile] in the web shell's rail and drawer.
///
/// Both read as "where you are, then where you can go", which the old
/// "Pindah Role ke Nasabah" did not: it named only its destination, so it
/// never said which role the session was in (a UAT finding on the web flow).
/// The profile takes that first half from the identity badge it already draws;
/// the navigation has no such badge, so [RoleSwitchNavTile] carries an
/// [ActiveRoleLine] of its own.
///
/// Gaining a role the account lacks is a different thing and lives in
/// `MyRolesSection`; see [roleLabel] for the wire-to-label mapping.
class ConnectedRoleSwitcher extends ConsumerWidget {
  const ConnectedRoleSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authenticationProvider);
    if (state is! Authenticated ||
        !RoleSwitcher.isAvailableFor(state.authEntity)) {
      return const SizedBox.shrink();
    }
    return RoleSwitcher(
        auth: state.authEntity, coordinator: ref.watch(roleSwitchProvider));
  }
}

class RoleSwitcher extends StatelessWidget {
  const RoleSwitcher(
      {super.key, required this.auth, required this.coordinator});
  final AuthEntity auth;
  final RoleSwitchCoordinator coordinator;

  static const _switchableRoles = {'pengelola', 'nasabah'};

  static bool isAvailableFor(AuthEntity? auth) => targetRoleFor(auth) != null;

  static String? targetRoleFor(AuthEntity? auth) {
    if (auth == null ||
        !_switchableRoles.contains(auth.role) ||
        !auth.ownedRoles.toSet().containsAll(_switchableRoles)) {
      return null;
    }
    return auth.ownedRoles.firstWhere(
        (role) => _switchableRoles.contains(role) && role != auth.role);
  }

  /// "Ganti ke Nasabah": the action, named by the role it moves to.
  static String actionLabelFor(String target) =>
      'Ganti ke ${roleLabel(target)}';

  @override
  Widget build(BuildContext context) {
    final target = targetRoleFor(auth);
    if (target == null) return const SizedBox.shrink();
    return AnimatedBuilder(
        animation: coordinator, builder: (_, __) => _content(target));
  }

  /// Just the action here: every page that mounts this one already states the
  /// active role in the identity block right above it, so an [ActiveRoleLine]
  /// would be the second badge saying the same word. The navigation has no
  /// such badge, which is why [RoleSwitchNavTile] carries one.
  Widget _content(String target) => AppButton(
        label: actionLabelFor(target),
        variant: AppButtonVariant.outlined,
        icon: Icons.swap_horiz,
        isLoading: coordinator.busy,
        onPressed: coordinator.busy ? null : () => coordinator.switchTo(target),
      );
}

/// "Peran aktif  [Pengurus]": which role the session is in, stated rather than
/// implied by the contents of the menu.
class ActiveRoleLine extends StatelessWidget {
  const ActiveRoleLine({super.key, required this.role});

  final String? role;

  @override
  Widget build(BuildContext context) {
    final name = role;
    if (name == null) return const SizedBox.shrink();
    return Row(
      children: [
        Text('Peran aktif',
            style: AppTextStyle.small.copyWith(color: AppColors.grey100)),
        const SizedBox(width: AppSpacing.sm),
        Flexible(child: CustomStatusBadge(statusText: roleLabel(name))),
      ],
    );
  }
}

/// The rail and drawer copy of the switcher (UAT: the only control that
/// changes the whole app sat two clicks deep in the profile, with no entry in
/// the navigation at all, so web users looking for an account menu never
/// found it).
///
/// Pure, like the rest of the navigation widgets: the shell reads the session
/// and the coordinator and passes the result down through
/// `RoleNavigationConfig`, so a shell that offers no switch renders nothing
/// here and a widget test needs no container.
///
/// [extended] follows the rail: a collapsed rail has room for an icon and its
/// tooltip only.
///
/// [showActiveRole] is the rail's answer to a short window. `NavigationRail`
/// does not scroll its destinations, so a card added to that column clips the
/// rail's foot on a laptop-height viewport; dropping the "Peran aktif" line
/// takes about 60 logical pixels off the card and leaves the one thing that
/// has to be there, the action. The action names its destination ("Ganti ke
/// Nasabah"), which says which role is active by implication, so the line is
/// the right thing to lose first.
class RoleSwitchNavTile extends StatelessWidget {
  const RoleSwitchNavTile({
    super.key,
    required this.activeRole,
    required this.targetRole,
    required this.onSwitch,
    this.busy = false,
    this.extended = true,
    this.showActiveRole = true,
  });

  final String? activeRole;
  final String? targetRole;
  final VoidCallback? onSwitch;
  final bool busy;
  final bool extended;

  /// Whether the card states the active role above its action.
  final bool showActiveRole;

  static const tileKey = ValueKey('nav-role-switch');
  static const buttonKey = ValueKey('nav-role-switch-button');

  @override
  Widget build(BuildContext context) {
    final target = targetRole;
    if (target == null || onSwitch == null) return const SizedBox.shrink();
    return extended ? _extended(target) : _collapsed(target);
  }

  VoidCallback? get _onPressed => busy ? null : onSwitch;

  Widget _collapsed(String target) => Padding(
        key: tileKey,
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        child: AppIconButton(
          key: buttonKey,
          icon: Icons.swap_horiz,
          tooltip: RoleSwitcher.actionLabelFor(target),
          onPressed: _onPressed,
        ),
      );

  Widget _extended(String target) => Padding(
        key: tileKey,
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.md, AppSpacing.xs, AppSpacing.md, AppSpacing.xs),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showActiveRole) ...[
                  ActiveRoleLine(role: activeRole),
                  const SizedBox(height: AppSpacing.sm),
                ],
                AppButton(
                  key: buttonKey,
                  label: RoleSwitcher.actionLabelFor(target),
                  variant: AppButtonVariant.outlined,
                  size: AppButtonSize.compact,
                  icon: Icons.swap_horiz,
                  isLoading: busy,
                  onPressed: _onPressed,
                ),
              ],
            ),
          ),
        ),
      );
}
