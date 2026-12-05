import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/bases/widgets/app_confirm_dialog.dart';
import 'package:pilah_mobile/core/router/auth_routing.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'package:pilah_mobile/services/di.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/design/widgets/app_tap_target.dart';
import '../providers/authentication_provider.dart';
import '../states/authentication_states.dart';
import 'login_page.dart';

class ActiveRoleSelectionPage extends ConsumerStatefulWidget {
  const ActiveRoleSelectionPage({super.key});

  static const route = '/select-role';

  @override
  ConsumerState<ActiveRoleSelectionPage> createState() =>
      _ActiveRoleSelectionPageState();
}

class _ActiveRoleSelectionPageState
    extends ConsumerState<ActiveRoleSelectionPage> {
  String? _selectedRole;

  Future<void> _logout() async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Keluar dari Akun?',
      message: 'Anda dapat masuk kembali dengan akun lain.',
      confirmLabel: 'Keluar',
      destructive: true,
    );
    if (confirmed && mounted) {
      await ref.read(authenticationProvider.notifier).logout();
    }
  }

  void _onAuthenticationChanged(
      AuthenticationStates? previous, AuthenticationStates state) {
    if (state is Authenticated) {
      context.go(locationForAuthStep(
        state.authEntity.nextStep,
        role: state.authEntity.role,
        hasPendingInvite: di<InviteTokenStore>().hasToken,
      ));
    } else if (state is Unauthenticated) {
      context.go(LoginPage.route);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authenticationProvider, _onAuthenticationChanged);
    final state = ref.watch(authenticationProvider);
    final busy = state is RoleSelectionRequired && state.isSubmitting;
    final roles = state is RoleSelectionRequired
        ? state.authEntity.ownedRoles.toSet()
        : <String>{};
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.recycling,
                      color: AppColors.greenDark, size: 48),
                  const SizedBox(height: AppSpacing.lg),
                  // "Masuk sebagai", not "Pilih Peran": registration also asks
                  // the user to pick a role, and the profile offers to add one.
                  // Three screens saying the same thing is what made the flow
                  // read as confusing in UAT, so each one names what it does.
                  Text('Masuk sebagai', style: AppTextStyle.headline1),
                  const SizedBox(height: AppSpacing.sm),
                  const Text('Akunmu punya lebih dari satu peran. Pilih yang '
                      'ingin kamu gunakan sekarang; kamu bisa berganti kapan '
                      'saja dari menu atau halaman Profil.'),
                  const SizedBox(height: AppSpacing.xl),
                  for (final role in roles) ...[
                    Material(
                      color: _selectedRole == role
                          ? AppColors.greenLight
                          : Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      child: AppTapTarget(
                        onTap: busy
                            ? null
                            : () => setState(() => _selectedRole = role),
                        inGroup: true,
                        selected: _selectedRole == role,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Row(children: [
                            HideInReplay(
                                child: Icon(
                                    _selectedRole == role
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_off,
                                    color: AppColors.greenDark)),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                                child: Text(_roleTitle(role),
                                    style: AppTextStyle.headline3)),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  if (state is RoleSelectionRequired &&
                      state.message != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(state.message!,
                          style: AppTextStyle.small
                              .copyWith(color: AppColors.danger)),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  AppButton(
                    label: 'Lanjutkan',
                    isLoading: busy,
                    onPressed: _selectedRole == null || busy
                        ? null
                        : () => ref
                            .read(authenticationProvider.notifier)
                            .selectRole(_selectedRole!),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextButton.icon(
                    onPressed: busy ? null : _logout,
                    icon: const Icon(Icons.logout),
                    label: const Text('Keluar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _roleTitle(String role) => switch (role) {
      'nasabah' => 'Nasabah',
      'pengelola' => 'Pengurus Bank Sampah',
      'superadmin' => 'Super Admin',
      _ => role,
    };
