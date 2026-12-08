import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/core/router/auth_routing.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/services/di.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/login_page.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/active_role_selection_page.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key, this.from, this.restoreInvite = false});

  final bool restoreInvite;

  /// The page a web refresh interrupted, restored once the session is back.
  final String? from;

  static const route = '/splash';

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> {
  bool _isVisible = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    // Trigger fade-in animation shortly after render
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) {
        setState(() {
          _isVisible = true;
        });
      }
    });

    // Restore persisted session after the first frame so Riverpod can notify
    // listeners without mutating provider state during tree construction.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (widget.restoreInvite) await di<InviteTokenStore>().restore();
      if (mounted) ref.read(authenticationProvider.notifier).checkSession();
    });
  }

  /// Routes based on the restored session. Fully onboarded users land on their
  /// dashboard; everyone else (no session, expired token, or onboarding not yet
  /// completed server-side) goes to login.
  void _handleState(BuildContext context, AuthenticationStates state) {
    if (_navigated) return;

    if (state is Authenticated) {
      _navigated = true;
      final store = di<InviteTokenStore>();
      if (!store.belongsTo(state.authEntity.id,
          restoring: widget.restoreInvite)) {
        store.clear();
      }
      context.go(locationAfterRestore(
        target: locationForAuthStep(
          state.authEntity.nextStep,
          hasPendingInvite: store.hasToken,
          role: state.authEntity.role,
        ),
        from: widget.from,
      ));
    } else if (state is RoleSelectionRequired) {
      _navigated = true;
      final store = di<InviteTokenStore>();
      if (!store.belongsTo(state.authEntity.id,
          restoring: widget.restoreInvite)) {
        store.clear();
      }
      context.go(ActiveRoleSelectionPage.route);
    } else if (state is Unauthenticated || state is AuthenticationFailure) {
      _navigated = true;
      final store = di<InviteTokenStore>();
      if (store.isBoundToAccount) store.clear();
      context.go(store.bankName == null
          ? LoginPage.route
          : inviteRegistrationLocation);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authenticationProvider, (previous, state) {
      _handleState(context, state);
    });
    return Scaffold(
      // White, matching the native launch background (a plain white
      // launch_background.xml). The two are the same colour on purpose: this
      // page used to be greenDark, so launching showed a white native splash
      // and then a green Dart one — the "double splash". Same colour, one
      // apparent splash.
      backgroundColor: Colors.white,
      body: AnimatedOpacity(
        opacity: _isVisible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeInOut,
        child: SafeArea(
          child: Stack(
            children: [
              // Center content
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Logo — the same mark the login page shows, so the two
                    // brand moments match.
                    SvgPicture.asset(
                      'assets/svg/logo.svg',
                      height: 120,
                      semanticsLabel: 'Logo PILAH',
                    ),
                    const SizedBox(height: 24),
                    // PILAH text
                    Text(
                      'PILAH',
                      style: AppTextStyle.headline1.copyWith(
                        color: AppColors.greenDark,
                        fontSize: AppFontSize.jumbo,
                        fontWeight: AppFontWeight.bold,
                        letterSpacing: 2.0,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Tagline
                    Text(
                      'Sistem Manajemen Bank Sampah',
                      style: AppTextStyle.small.copyWith(
                        color: AppColors.grey100,
                        fontSize: AppFontSize.md,
                      ),
                    ),
                  ],
                ),
              ),
              // Bottom content
              Positioned(
                bottom: 32,
                left: 0,
                right: 0,
                child: Column(
                  children: [
                    Container(
                      width: 32,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.greenDark,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Bank Sampah BTH, Depok',
                      style: AppTextStyle.extraSmall.copyWith(
                        color: AppColors.grey100,
                        fontSize: AppFontSize.sm,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
