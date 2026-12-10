import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/router/auth_routing.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/active_role_selection_page.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/login_page.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/onboarding/data/datasources/onboarding_remote_data_source.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/invite_panel.dart';
import 'package:pilah_mobile/services/di.dart';

class InviteDecisionPage extends ConsumerStatefulWidget {
  const InviteDecisionPage({super.key, required this.token});

  final String token;

  @override
  ConsumerState<InviteDecisionPage> createState() => _InviteDecisionPageState();
}

class _InviteDecisionPageState extends ConsumerState<InviteDecisionPage> {
  late Future<String>? _preview = widget.token.isEmpty ? null : _loadPreview();
  bool _saving = false;
  bool _saveFailed = false;

  Future<String> _loadPreview() =>
      di<OnboardingRemoteDataSource>().previewInvite(widget.token);

  @override
  void initState() {
    super.initState();
    di<InviteTokenStore>().clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          ref.read(authenticationProvider) is AuthenticationInitial) {
        ref.read(authenticationProvider.notifier).checkSession();
      }
    });
  }

  String _destination(AuthenticationStates auth, {required bool accepted}) =>
      switch (auth) {
        Authenticated(:final authEntity) => locationForAuthStep(
            authEntity.nextStep,
            hasPendingInvite: accepted,
            role: authEntity.role,
          ),
        RoleSelectionRequired() => ActiveRoleSelectionPage.route,
        _ => accepted ? inviteRegistrationLocation : LoginPage.route,
      };

  Future<void> _continue(AuthenticationStates auth, String bankName) async {
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    final accountId = switch (auth) {
      Authenticated(:final authEntity) ||
      RoleSelectionRequired(:final authEntity) =>
        authEntity.id,
      _ => null,
    };
    final saved = await di<InviteTokenStore>()
        .accept(widget.token, bankName, accountId: accountId);
    if (!mounted) return;
    if (saved && identical(ref.read(authenticationProvider), auth)) {
      _leave(_destination(auth, accepted: true));
      return;
    }
    if (saved) di<InviteTokenStore>().clear();
    setState(() {
      _saving = false;
      _saveFailed = true;
    });
  }

  void _leave(String location) =>
      Router.neglect(context, () => context.go(location));

  Widget _failure(AuthenticationStates auth, Object? error) {
    final status = error is DioException ? error.response?.statusCode : null;
    final invalid = widget.token.isEmpty || status == 400;
    final retryable =
        !invalid && (status == null || status == 429 || status >= 500);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          headingLevel: 1,
          liveRegion: true,
          child: Text(
            invalid
                ? 'Tautan undangan tidak valid atau sudah kedaluwarsa.'
                : 'Undangan tidak dapat dibuka.',
            style: AppTextStyle.headline1,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(retryable
            ? 'Periksa koneksi Anda atau coba lagi sebentar lagi.'
            : 'Minta tautan undangan baru kepada pengirim.'),
        const SizedBox(height: AppSpacing.xl),
        if (retryable) ...[
          AppButton(
            label: 'Coba lagi',
            onPressed: () => setState(() {
              _preview = _loadPreview();
            }),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        AppButton(
          label: 'Kembali',
          variant: AppButtonVariant.neutral,
          onPressed: () => _leave(_destination(auth, accepted: false)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authenticationProvider);
    final restoring =
        auth is AuthenticationInitial || auth is AuthenticationLoading;
    return InvitePanel(
      child: FutureBuilder<String>(
        future: _preview,
        builder: (context, snapshot) {
          if (restoring ||
              snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                  semanticsLabel: 'Memeriksa undangan'),
            );
          }
          final bankName = snapshot.data;
          return bankName == null
              ? _failure(auth, snapshot.error)
              : _decision(auth, bankName);
        },
      ),
    );
  }

  Widget _decision(AuthenticationStates auth, String bankName) {
    final eligible = auth is! Authenticated ||
        canRedeemInvite(auth.authEntity.nextStep, auth.authEntity.role);
    final message = switch (auth) {
      Authenticated() when !eligible =>
        'Akun ini belum dapat menerima undangan. Gunakan akun Pengurus atau '
            'akun Nasabah yang sudah selesai mendaftar.',
      Authenticated() ||
      RoleSelectionRequired() =>
        'Lanjutkan dengan akun yang sedang Anda gunakan.',
      _ => 'Anda akan melanjutkan pendaftaran atau masuk ke akun PILAH.',
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Anda diundang untuk bergabung dengan'),
        const SizedBox(height: AppSpacing.xs),
        Semantics(
          container: true,
          headingLevel: 1,
          child: Text(bankName, style: AppTextStyle.headline1),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(message),
        const SizedBox(height: AppSpacing.xl),
        if (eligible) ...[
          if (_saveFailed) ...[
            Semantics(
              liveRegion: true,
              child:
                  const Text('Persetujuan belum tersimpan. Silakan coba lagi.'),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          AppButton(
            label: 'Terima undangan',
            isLoading: _saving,
            onPressed: _saving ? null : () => _continue(auth, bankName),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        AppButton(
          label: eligible ? 'Tolak undangan' : 'Kembali',
          variant: AppButtonVariant.neutral,
          onPressed: _saving
              ? null
              : () => _leave(_destination(auth, accepted: false)),
        ),
      ],
    );
  }
}
