import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/router/auth_routing.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/layout/layout_breakpoint.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/login_page.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/onboarding/data/datasources/onboarding_remote_data_source.dart';
import 'package:pilah_mobile/services/di.dart';

class InviteDecisionPage extends ConsumerStatefulWidget {
  const InviteDecisionPage({super.key, required this.token});

  final String token;

  @override
  ConsumerState<InviteDecisionPage> createState() => _InviteDecisionPageState();
}

class _InviteDecisionPageState extends ConsumerState<InviteDecisionPage> {
  late final _preview =
      di<OnboardingRemoteDataSource>().previewInvite(widget.token);

  void _continue(Authenticated auth) {
    final user = auth.authEntity;
    di<InviteTokenStore>().save(widget.token);
    context.replace(locationForAuthStep(
      user.nextStep,
      hasPendingInvite: true,
      role: user.role,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authenticationProvider);
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                  maxWidth: LayoutBreakpoint.mediumMinWidth),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: FutureBuilder<String>(
                    future: _preview,
                    builder: (context, snapshot) {
                      final bankName = snapshot.data;
                      if (bankName == null) {
                        return snapshot.hasError
                            ? const Text('Undangan tidak dapat dibuka.')
                            : const Center(
                                child: CircularProgressIndicator(
                                semanticsLabel: 'Memeriksa undangan',
                              ));
                      }
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('Anda diundang untuk bergabung dengan'),
                          const SizedBox(height: AppSpacing.xs),
                          Semantics(
                            header: true,
                            child:
                                Text(bankName, style: AppTextStyle.headline1),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          const Text(
                              'Lanjutkan dengan akun yang sedang Anda gunakan.'),
                          const SizedBox(height: AppSpacing.xl),
                          AppButton(
                            label: 'Terima undangan',
                            onPressed: auth is Authenticated
                                ? () => _continue(auth)
                                : null,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          AppButton(
                            label: 'Tolak undangan',
                            variant: AppButtonVariant.neutral,
                            onPressed: () => context.replace(auth
                                    is Authenticated
                                ? locationForAuthStep(auth.authEntity.nextStep)
                                : LoginPage.route),
                          ),
                        ],
                      );
                    },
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
