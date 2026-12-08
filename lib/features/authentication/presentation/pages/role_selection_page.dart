import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/core/router/auth_routing.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/legal/domain/legal_document.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/login_page.dart';
import 'package:pilah_mobile/features/onboarding/presentation/providers/onboarding_provider.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_exit.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_flow_layout.dart';
import 'package:pilah_mobile/design/layout/layout_breakpoint.dart';
import 'package:pilah_mobile/services/di.dart';

class RoleSelectionPage extends ConsumerStatefulWidget {
  const RoleSelectionPage({super.key, this.inviteBankName});

  final String? inviteBankName;

  static const route = '/choose-role';

  /// The title a role is offered under here, for screens that name the role
  /// being registered; null for a role this page does not offer.
  static String? titleFor(String? role) => _roleOptions
      .where((option) => option.value.wireValue == role)
      .firstOrNull
      ?.title;

  @override
  ConsumerState<RoleSelectionPage> createState() => _RoleSelectionPageState();
}

class _RoleSelectionPageState extends ConsumerState<RoleSelectionPage> {
  GoogleRegistrationRole? _selectedRole;
  GoogleRegistrationRequired? _registration;
  bool _isChangingAccount = false;
  bool _acceptedPrivacyPolicy = false;
  bool _acceptedTermsAndConditions = false;

  /// The signed-in account picking again (PIL-451): its role was saved when it
  /// first tapped Lanjutkan, and it may still change it while the profile step
  /// is unfinished. Null when this page serves a fresh Google registration.
  AuthEntity? _account;
  bool _isChangingRole = false;

  /// A signed-in account agreed to the policies when it registered, so only
  /// a fresh registration asks again.
  bool get _canContinue =>
      _selectedRole != null &&
      (_account != null ||
          (_acceptedPrivacyPolicy && _acceptedTermsAndConditions));

  /// Lanjutkan: a fresh registration creates the account with the role; a
  /// signed-in account switches to it.
  void _continueRegistration() {
    final role = _selectedRole;
    if (!_canContinue || role == null) return;
    if (_account != null) {
      _changeRole(role);
      return;
    }
    if (ref.read(authenticationProvider) is GoogleRegistrationSubmitting) {
      return;
    }
    ref.read(authenticationProvider.notifier).registerGoogleRole(role);
  }

  @override
  void initState() {
    super.initState();
    final state = ref.read(authenticationProvider);
    _registration = _registrationFrom(state);
    if (_registration != null && widget.inviteBankName != null) {
      _selectedRole = GoogleRegistrationRole.pengelola;
    }
    if (_registration == null &&
        state is Authenticated &&
        state.authEntity.nextStep == 'complete_profile') {
      _account = state.authEntity;
      _selectedRole = GoogleRegistrationRole.values
          .where((role) => role.wireValue == state.authEntity.role)
          .firstOrNull;
    }
  }

  GoogleRegistrationRequired? _registrationFrom(AuthenticationStates state) {
    return switch (state) {
      GoogleRegistrationPending() => state.registration,
      GoogleRegistrationSubmitting() => state.registration,
      GoogleRegistrationFailure() => state.registration,
      _ => null,
    };
  }

  void _listen(BuildContext context, AuthenticationStates state) {
    final registration = _registrationFrom(state);
    if (registration != null) _registration = registration;

    if (state is Authenticated) {
      // A draft typed for the old role must not prefill the new role's form.
      // Re-picking the same role is a no-op on the server, so it keeps it.
      final account = _account;
      if (account != null && state.authEntity.role != account.role) {
        ref.read(onboardingProvider.notifier).clearProfileDraft();
      }
      context.go(locationForAuthStep(
        state.authEntity.nextStep,
        hasPendingInvite: di<InviteTokenStore>().hasToken,
        role: state.authEntity.role,
      ));
    } else if (state is GoogleRegistrationFailure) {
      AppNotification.showError(
        context,
        title: 'Pendaftaran Gagal',
        message: state.message,
      );
    } else if (state is GoogleRegistrationExpired) {
      context.go(LoginPage.route);
      AppNotification.afterNavigation(
        (context) => AppNotification.showError(
          context,
          title: 'Sesi Berakhir',
          message: state.message,
        ),
      );
    }
  }

  /// Lanjutkan for a signed-in account. Success arrives as a new
  /// [Authenticated] session, which [_listen] routes on; a refusal keeps the
  /// account where it was and says why.
  Future<void> _changeRole(GoogleRegistrationRole role) async {
    setState(() => _isChangingRole = true);
    final error =
        await ref.read(authenticationProvider.notifier).changeRole(role);
    if (!mounted || error == null) return;
    setState(() => _isChangingRole = false);
    AppNotification.showError(
      context,
      title: 'Ganti Peran Gagal',
      message: error,
    );
  }

  Future<void> _changeAccount() async {
    if (_isChangingAccount) return;
    setState(() => _isChangingAccount = true);

    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      if (!mounted) return;
      setState(() => _isChangingAccount = false);
      AppNotification.showError(
        context,
        title: 'Ganti Akun Gagal',
        message: 'Tidak dapat keluar dari akun Google. Silakan coba lagi.',
      );
      return;
    }

    if (!mounted) return;
    ref.read(authenticationProvider.notifier).changeGoogleAccount();
    context.go(LoginPage.route);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authenticationProvider, (previous, state) {
      _listen(context, state);
    });
    final state = ref.watch(authenticationProvider);
    if (_registration == null && _account == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go(LoginPage.route);
      });
      return const Scaffold(body: SizedBox.shrink());
    }
    return _buildRegistrationForm(state);
  }

  Widget _buildRegistrationForm(AuthenticationStates state) {
    final registration = _registration;
    final account = _account;
    final isLoading = state is GoogleRegistrationSubmitting || _isChangingRole;
    final isBusy = isLoading || _isChangingAccount;
    final bankName = widget.inviteBankName;
    final roleOptions = _roleOptions.where((option) {
      return bankName == null
          ? isRoleSupportedOnPlatform(option.value.wireValue, isWeb: kIsWeb)
          : option.value == GoogleRegistrationRole.pengelola;
    }).toList();
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: OnboardingFlowLayout(
        title: 'Daftar Akun',
        subtitle: bankName == null
            ? 'Pilih peran yang sesuai untuk melanjutkan pendaftaran.'
            : 'Daftar sebagai Pengurus untuk bergabung dengan $bankName.',
        // The account already exists once a role was saved; leaving it is
        // the profile step's logout, not a Google account switch.
        onExit: isBusy
            ? null
            : account != null
                ? () => confirmExitOnboarding(context,
                    title: 'Batal Lengkapi Profil?')
                : _changeAccount,
        progress: const OnboardingProgress(currentStep: 0),
        actions: OnboardingActions(
            secondary: account == null ? null : _backToProfile(isBusy),
            primary: AppButton(
              label: 'Lanjutkan',
              trailingIcon: Icons.arrow_forward,
              isLoading: isLoading,
              onPressed: _canContinue && !isBusy ? _continueRegistration : null,
            )),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _VerifiedIdentity(
              name: registration?.name ?? account!.name,
              email: registration?.email ?? account!.email,
              showChangeAccount: registration != null,
              onChangeAccount: isBusy ? null : _changeAccount,
            ),
            const SizedBox(height: 24),
            Text('Saya ingin mendaftar sebagai', style: AppTextStyle.title1),
            const SizedBox(height: 16),
            _buildRoleOptions(roleOptions, isBusy),
            if (account == null) ...[
              const SizedBox(height: 24),
              Text('Persetujuan', style: AppTextStyle.title1),
              const SizedBox(height: 8),
              _legalConsent(
                context: context,
                document: LegalDocument.privacyPolicy,
                title: 'Kebijakan Privasi',
                accepted: _acceptedPrivacyPolicy,
                enabled: !isBusy,
                onChanged: (accepted) => setState(
                  () => _acceptedPrivacyPolicy = accepted,
                ),
              ),
              _legalConsent(
                context: context,
                document: LegalDocument.termsAndConditions,
                title: 'Syarat & Ketentuan',
                accepted: _acceptedTermsAndConditions,
                enabled: !isBusy,
                onChanged: (accepted) => setState(
                  () => _acceptedTermsAndConditions = accepted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Kembali for a signed-in account. Lengkapi Profil pushed this page, and on
  /// web a push is not in the browser history, so the page offers the way
  /// back itself: pop when the push is on the stack, else go to the profile.
  Widget _backToProfile(bool isBusy) {
    return AppButton(
      label: 'Kembali',
      variant: AppButtonVariant.neutral,
      onPressed: isBusy
          ? null
          : () => handleOnboardingStepPop(
                context,
                didPop: false,
                isWizardStep: true,
              ),
    );
  }

  Widget _buildRoleOptions(List<_RoleOption> roleOptions, bool isBusy) {
    return LayoutBuilder(builder: (context, constraints) {
      final paired = roleOptions.length > 1 &&
          constraints.maxWidth >= LayoutBreakpoint.mediumMinWidth &&
          MediaQuery.textScalerOf(context).scale(16) <= 24;
      Widget roleCard(_RoleOption option) => _RoleCard(
            option: option,
            selected: _selectedRole == option.value,
            enabled: !isBusy,
            onTap: () => setState(() => _selectedRole = option.value),
          );

      if (!paired) {
        return Wrap(
          runSpacing: 16,
          children: [
            for (final option in roleOptions)
              SizedBox(
                width: constraints.maxWidth,
                child: roleCard(option),
              ),
          ],
        );
      }

      return Column(
        children: [
          for (var index = 0; index < roleOptions.length; index += 2) ...[
            if (index > 0) const SizedBox(height: 16),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: roleCard(roleOptions[index])),
                  const SizedBox(width: 16),
                  Expanded(
                    child: index + 1 < roleOptions.length
                        ? roleCard(roleOptions[index + 1])
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ],
        ],
      );
    });
  }
}

Widget _legalConsent({
  required BuildContext context,
  required LegalDocument document,
  required String title,
  required bool accepted,
  required bool enabled,
  required ValueChanged<bool> onChanged,
}) {
  return Row(
    children: [
      Checkbox(
        value: accepted,
        semanticLabel: 'Saya menyetujui $title',
        onChanged: enabled ? (value) => onChanged(value ?? false) : null,
      ),
      Expanded(
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InkWell(
              onTap: enabled ? () => onChanged(!accepted) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('Saya menyetujui ', style: AppTextStyle.small),
              ),
            ),
            TextButton(
              onPressed: () => context.push(document.path),
              child: Text(title),
            ),
          ],
        ),
      ),
    ],
  );
}

class _VerifiedIdentity extends StatelessWidget {
  final String name;
  final String email;
  final bool showChangeAccount;
  final VoidCallback? onChangeAccount;

  const _VerifiedIdentity({
    required this.name,
    required this.email,
    required this.showChangeAccount,
    required this.onChangeAccount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardOffWhite,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.grey200),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final identity = Row(children: [
          const CircleAvatar(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.grey100,
            child: Icon(Icons.verified_user_outlined),
          ),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: AppTextStyle.headline3),
              Text(email,
                  style: AppTextStyle.small.copyWith(color: AppColors.grey100)),
            ],
          )),
        ]);
        if (!showChangeAccount) return identity;
        final changeAccount = TextButton(
            onPressed: onChangeAccount, child: const Text('Ganti akun'));
        if (constraints.maxWidth < LayoutBreakpoint.mediumMinWidth ||
            MediaQuery.textScalerOf(context).scale(16) > 24) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                identity,
                const SizedBox(height: 8),
                changeAccount,
              ]);
        }
        return Row(children: [Expanded(child: identity), changeAccount]);
      }),
    );
  }
}

class _RoleOption {
  final GoogleRegistrationRole value;
  final String title;
  final String description;
  final IconData icon;

  const _RoleOption(this.value, this.title, this.description, this.icon);
}

const _roleOptions = [
  _RoleOption(
    GoogleRegistrationRole.nasabah,
    'Nasabah',
    'Menabung sampah dan memantau saldo.',
    Icons.recycling_outlined,
  ),
  _RoleOption(
    GoogleRegistrationRole.pengelola,
    'Pengurus Bank Sampah',
    'Mengelola transaksi dan anggota bank sampah.',
    Icons.storefront_outlined,
  ),
];

class _RoleCard extends StatelessWidget {
  final _RoleOption option;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _RoleCard({
    required this.option,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${option.title}. ${option.description}',
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      onTap: enabled ? onTap : null,
      child: ExcludeSemantics(
        child: Material(
          color: selected ? AppColors.greenLight : Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: Container(
              constraints: const BoxConstraints(minHeight: 80),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(
                  color: selected ? AppColors.greenDark : AppColors.grey200,
                  width: selected ? 2 : 1,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(option.icon, color: AppColors.greenDark, size: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(option.title, style: AppTextStyle.headline3),
                        const SizedBox(height: 4),
                        Text(option.description,
                            style: AppTextStyle.small.copyWith(
                              color: AppColors.grey100,
                            )),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color: selected ? AppColors.greenDark : AppColors.grey100,
                    ),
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
