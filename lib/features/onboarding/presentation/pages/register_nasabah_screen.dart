import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/core/router/app_locations.dart';
import 'package:pilah_mobile/core/router/go.dart';
import 'package:pilah_mobile/core/router/auth_routing.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/authentication/application/role_gain.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/layout/content_frame.dart';
import 'package:pilah_mobile/design/layout/layout_breakpoint.dart';
import 'package:pilah_mobile/design/widgets/nasabah_page_app_bar.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/analytics/bank_saya_analytics.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/login_page.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/providers/nasabah_approval_provider.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';
import 'package:pilah_mobile/features/onboarding/presentation/providers/onboarding_provider.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/pilih_bank_sampah_section.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_layout.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_exit.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_flow_layout.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_step_scaffold.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

/// Where [RegisterNasabahScreen] was opened from.
enum RegisterNasabahMode {
  /// Step two of onboarding (PIL-204): the account's first application.
  onboarding,

  /// From "Bank sampah saya" (PIL-539): an account that already belongs to a
  /// bank sampah applies to another one, inside the app.
  additional,
}

/// The nasabah half of PIL-204: a calon nasabah, having already completed
/// their profile (including address) on the shared complete_profile step,
/// picks a bank sampah to apply to join.
///
/// In [RegisterNasabahMode.additional] the same form is a page of the app:
/// no onboarding stepper or exit, and no one-membership lock.
class RegisterNasabahScreen extends ConsumerStatefulWidget {
  const RegisterNasabahScreen({
    super.key,
    this.mode = RegisterNasabahMode.onboarding,
  });

  final RegisterNasabahMode mode;

  static const route = '/register-nasabah';

  /// The same form, opened from "Bank sampah saya" by a nasabah who already
  /// has a membership and applies to another bank sampah (PIL-539).
  static const additionalRoute = '/ajukan-bank-sampah';

  @override
  ConsumerState<RegisterNasabahScreen> createState() =>
      _RegisterNasabahScreenState();
}

class _RegisterNasabahScreenState extends ConsumerState<RegisterNasabahScreen> {
  final _formKey = GlobalKey<FormState>();

  BankSampahDirectoryEntity? _selectedBank;
  // Only shown once a submit attempt happens, matching the text fields'
  // AutovalidateMode.onUserInteraction: a blank picker isn't an error before
  // the user has done anything.
  bool _showBankError = false;
  bool _isLoading = false;

  List<NasabahMembershipEntity> _memberships = const [];

  bool get _isAdditional => widget.mode == RegisterNasabahMode.additional;

  /// PIL-541: a Pengurus applying as a Nasabah from "Role saya". The session
  /// stays the Pengurus one, so the endpoints that read a Nasabah's own
  /// memberships are not for it, and the account has no membership list to
  /// return to.
  late final bool _asPengurus = _isAdditional && _signedInAs('pengelola');

  bool _signedInAs(String role) {
    final state = ref.read(authenticationProvider);
    return state is Authenticated && state.authEntity.role == role;
  }

  /// During onboarding (PIL-204) an existing membership — usually a
  /// pengurus-entered record auto-linked at login — locks the picker, so the
  /// step only lands the profile. Applying from inside the app (PIL-539) is
  /// how a second membership is made, so it is never locked.
  bool get _isLocked => !_isAdditional && _memberships.isNotEmpty;

  /// Only the application a nasabah makes from inside the app is followed: the
  /// onboarding step is watched in person, and a pengurus is not the subject.
  ApplicationFormTracking? _tracking;

  @override
  void initState() {
    super.initState();
    if (_asPengurus) return;
    if (_isAdditional) {
      _tracking = ApplicationFormTracking(ref.read(analyticsClientProvider));
    }
    _loadMemberships();
  }

  @override
  void dispose() {
    _tracking?.closed(bankChosen: _selectedBank != null);
    super.dispose();
  }

  Future<void> _loadMemberships() async {
    final (:result, :error) =
        await ref.read(onboardingProvider.notifier).loadMyMemberships();
    if (!mounted || error != null) return;
    setState(() => _memberships = result ?? const []);
  }

  Future<void> _onSubmit() async {
    if (_isAdditional) return _applyToAnotherBank();

    // Locked means a membership already exists — usually because the
    // pengurus-entered record auto-linked at login, before this draft was
    // ever sent. There's no new bank to register, but the profile itself
    // still needs to land: OnboardingNotifier.submitNasabahRegistration skips
    // its own registerNasabah call once completing the profile already
    // reaches nasabah_dashboard, so a placeholder bank id here is never
    // actually sent anywhere.
    if (!_isLocked) {
      setState(() => _showBankError = _selectedBank == null);
      final formValid = _formKey.currentState?.validate() ?? false;
      if (!formValid || _selectedBank == null) return;
    }

    setState(() => _isLoading = true);

    final request = RegisterNasabahRequest(
      bankSampahId:
          _isLocked ? _memberships.first.bankSampahId : _selectedBank!.id,
    );
    final (:result, :error) = await ref
        .read(onboardingProvider.notifier)
        .submitNasabahRegistration(request);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (error != null) {
      _showError(error.displayMessage);
      return;
    }

    // Membership now linked to the account; refresh the cached session so a
    // relaunch mid-flow lands on the right step.
    ref.read(authenticationProvider.notifier).refreshUser();
    unawaited(ref.read(nasabahApprovalProvider.notifier).load());
    context.go(locationForAuthStep(result?.nextStep));
  }

  /// PIL-539: the account is signed in and onboarded, so only the
  /// membership request is sent: no profile draft, no session refresh, no
  /// onboarding redirect. The server owns the one-membership-per-bank rule
  /// and answers a duplicate with its own reason, shown as is.
  Future<void> _applyToAnotherBank() async {
    setState(() => _showBankError = _selectedBank == null);
    final bank = _selectedBank;
    if (bank == null) {
      _tracking?.noBankChosen();
      return;
    }

    final tracking = _tracking;
    tracking?.sending();
    setState(() => _isLoading = true);
    final (:result, :error) = await ref
        .read(onboardingProvider.notifier)
        .registerNasabah(RegisterNasabahRequest(bankSampahId: bank.id));
    error == null ? tracking?.sent() : tracking?.refused();
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (error != null) {
      _showError(error.displayMessage);
      return;
    }

    const waiting = 'menunggu persetujuan pengurus.';
    final detail = 'Pengajuan ke ${bank.nama} $waiting';
    if (_asPengurus) return _finishAsPengurus(detail);

    // Back to Bank sampah saya, which reloads on `true` and shows the new
    // application as pending. The toast is raised once that page is back.
    context.pop(true);
    AppNotification.afterNavigation(
      (context) => AppNotification.showSuccess(
        context,
        title: 'Pengajuan terkirim',
        message: detail,
      ),
    );
  }

  /// The server added the Nasabah role with the application. Reload the account
  /// to see it and show it on the profile, where the switch to it now is.
  Future<void> _finishAsPengurus(String detail) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final gained = await reloadOwnedRoles(container);
    if (!mounted) return;
    context.go(AppLocations.profile);
    if (gained.isNotEmpty) {
      showRoleGain(gained, detail: detail);
      return;
    }
    AppNotification.afterNavigation(
      (context) => AppNotification.showSuccess(
        context,
        title: 'Pengajuan terkirim',
        message: detail,
      ),
    );
  }

  void _showError(String message) {
    AppNotification.showError(context, title: 'Gagal', message: message);
  }

  String _membershipStatusLabel(NasabahMembershipEntity membership) {
    switch (membership.status) {
      case 'pending':
        return 'Menunggu';
      case 'rejected':
        return 'Ditolak';
      default:
        return membership.isActive ? 'Aktif' : 'Nonaktif';
    }
  }

  /// How the picker labels a bank this account already applied to.
  static String _joinedLabel(NasabahMembershipEntity membership) {
    switch (membership.status) {
      case 'pending':
        return 'Menunggu persetujuan';
      case 'rejected':
        return 'Pernah ditolak';
      default:
        return 'Sudah tergabung';
    }
  }

  void _onBankSelected(BankSampahDirectoryEntity bank) {
    setState(() {
      _selectedBank = bank;
      _showBankError = false;
    });
  }

  @override
  Widget build(BuildContext context) =>
      _isAdditional ? _additionalPage(context) : _onboardingStep(context);

  /// PIL-539: a page of the app, reached from "Bank sampah saya". Back (the
  /// app bar's and the system's) simply returns there; there is no stepper
  /// and no "Keluar", because the account is not mid-onboarding.
  Widget _additionalPage(BuildContext context) {
    return Scaffold(
      appBar: NasabahPageAppBar(
        title:
            _asPengurus ? 'Daftar sebagai Nasabah' : 'Ajukan bank sampah baru',
        showBack: true,
        onBack: _asPengurus ? () => Go.backToProfile(context) : null,
      ),
      body: SafeArea(
        child: ContentFrame(
          maxWidth: LayoutBreakpoint.formMaxWidth,
          child: Builder(builder: (context) {
            return SingleChildScrollView(
              padding: ContentFrame.insetOf(context)
                  .add(const EdgeInsets.all(AppSpacing.lg)),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ..._formFields(),
                    const SizedBox(height: AppSpacing.xl),
                    _submitButton(),
                    _reviewNote,
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _onboardingStep(BuildContext context) {
    return OnboardingStepScaffold(
      title: 'Daftar Sebagai Nasabah',
      subtitle: 'Pilih bank sampah untuk mengajukan keanggotaan.',
      onExit: () => confirmExitOnboarding(context),
      onUnauthenticated: () => context.go(LoginPage.route),
      progress: const OnboardingProgress(
        currentStep: 2,
        lastStepLabel: 'Pilih Bank Sampah',
      ),
      formKey: _formKey,
      formFields: _formFields(),
      footer: const [],
      notice: const Padding(
        padding: EdgeInsets.only(top: AppSpacing.xl),
        child: _reviewNoteText,
      ),
      actions: OnboardingActions(
        primary: _submitButton(),
        secondary: ref.read(onboardingProvider.notifier).hasProfileDraft
            ? AppButton(
                label: 'Kembali',
                variant: AppButtonVariant.neutral,
                onPressed: () => handleOnboardingStepPop(
                  context,
                  didPop: false,
                  isWizardStep: true,
                ),
              )
            : null,
      ),
    );
  }

  Widget _submitButton() => AppButton(
        label: _isLocked ? 'Lanjutkan' : 'Ajukan Pendaftaran',
        trailingIcon: Icons.arrow_forward,
        isLoading: _isLoading,
        onPressed: _onSubmit,
      );

  static const _reviewNoteText = Text(
    'Pengajuan akan ditinjau oleh pengurus bank sampah.',
    textAlign: TextAlign.center,
    style: TextStyle(fontSize: AppFontSize.sm, color: AppColors.grey200),
  );

  static const _reviewNote = Padding(
    padding: EdgeInsets.all(AppSpacing.xl),
    child: _reviewNoteText,
  );

  List<Widget> _formFields() => [
        if (_isLocked) ...[
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.warningLight,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: const Text(
              'Saat ini Anda hanya dapat terdaftar di 1 '
              'bank sampah.',
              style: TextStyle(
                fontSize: AppFontSize.sm,
                color: AppColors.inkSoft,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        OnboardingFormField(
          label: 'BANK SAMPAH',
          description: 'Bank sampah yang akan menjadi tempat Anda '
              'menabung sampah',
          child: PilihBankSampahSection(
            selectedBank: _selectedBank,
            onBankSelected: _onBankSelected,
            hasError: _showBankError,
            errorText: 'Bank sampah wajib dipilih',
            enabled: !_isLocked,
            joinedBanks: {
              for (final membership in _memberships)
                membership.bankSampahId: _joinedLabel(membership),
            },
          ),
        ),
        if (_memberships.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Text(
            'BANK SAMPAH YANG SUDAH TERGABUNG',
            style: TextStyle(
              fontSize: AppFontSize.sm,
              fontWeight: AppFontWeight.bold,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final membership in _memberships)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      membership.bankSampahNama,
                      style: const TextStyle(
                        fontWeight: AppFontWeight.semibold,
                      ),
                    ),
                  ),
                  Text(
                    _membershipStatusLabel(membership),
                    style: const TextStyle(
                      fontSize: AppFontSize.sm,
                      color: AppColors.grey100,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ];
}
