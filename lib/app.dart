import 'package:pilah_mobile/core/providers/session_scoped_state.dart';
import 'package:pilah_mobile/features/authentication/presentation/widgets/role_switch_observer.dart';
import 'dart:async';
import 'package:pilah_mobile/core/client/pengurus_dikeluarkan.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/theme/app_theme.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pilah_mobile/features/analytics/presentation/widgets/analytics_recording_root.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_screen_tracker_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/core/router/auth_routing.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/core/router/pending_invite.dart';

import 'package:pilah_mobile/services/di.dart';
import 'core/router/app_router_config.dart';

String browserTitleForPath(String path) {
  if (isInviteDecisionPath(path)) return 'PILAH | Undangan';
  if (path == inviteRegistrationLocation) return 'PILAH | Daftar Akun';
  final words = path
      .split('/')
      .where((segment) => segment.isNotEmpty)
      .join(' ')
      .replaceAll(RegExp(r'[-_]'), ' ')
      .split(RegExp(r'\s+'));
  final pageName = words
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
      .join(' ');
  return 'PILAH | ${pageName.isEmpty ? 'Beranda' : pageName}';
}

class _BrowserTitleUpdater extends StatefulWidget {
  const _BrowserTitleUpdater({
    required this.router,
    required this.enabled,
    required this.child,
  });

  final GoRouter router;
  final bool enabled;
  final Widget child;

  @override
  State<_BrowserTitleUpdater> createState() => _BrowserTitleUpdaterState();
}

class _BrowserTitleUpdaterState extends State<_BrowserTitleUpdater> {
  @override
  void initState() {
    super.initState();
    if (widget.enabled) {
      widget.router.routeInformationProvider.addListener(_scheduleUpdate);
      _scheduleUpdate();
    }
  }

  void _scheduleUpdate() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.enabled) return;
      SystemChrome.setApplicationSwitcherDescription(
        ApplicationSwitcherDescription(
          label: browserTitleForPath(
            widget.router.routeInformationProvider.value.uri.path,
          ),
          primaryColor: AppColors.primary.toARGB32(),
        ),
      );
    });
  }

  @override
  void dispose() {
    widget.router.routeInformationProvider.removeListener(_scheduleUpdate);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class App extends StatelessWidget {
  // The constructor line is only credited when the first coverage report merged
  // for this file happens to be from the test that builds `const App()` (the
  // merge keeps the first value seen), so it is excluded to stay deterministic.
  @visibleForTesting
  final bool? isWebOverride;

  @visibleForTesting
  final Widget Function(Widget child)? providerScopeBuilder;

  const App({
    super.key,
    @visibleForTesting this.isWebOverride,
    @visibleForTesting this.providerScopeBuilder,
  }); // coverage:ignore-line

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    final isWeb = isWebOverride ?? kIsWeb;
    final router = AppRouterConfig.getRouter();
    final app = Consumer(
      builder: (context, ref, child) {
        // Listening from the root means every screen is reported, wherever the
        // user goes; the client ignores it all until they have agreed.
        ref.watch(analyticsScreenTrackerProvider);
        // Session hygiene belongs above the router so every logout and
        // rejected session resets user-scoped state, regardless of route.
        ref.listen(authenticationProvider, (previous, current) {
          AppRouterConfig.notifyAuthStateChanged();
          if (current is Unauthenticated) {
            resetSessionScopedState(context);
          }
          if (isWeb &&
              current is Authenticated &&
              !isSupportedWebRole(current.authEntity.role)) {
            // Flag before logging out, and raise the toast from the shell
            // itself via afterNavigation: the bounce lands on whatever page
            // the user is on, and the toast must survive both the page
            // teardown and the redirect (CPBI-21 UAT finding). Toasting
            // directly here dies with the page being torn down within one
            // frame.
            WebRoleBounceNotice.arm();
            AppNotification.afterNavigation((context) {
              AppNotification.showError(
                context,
                title: 'Peran Tidak Didukung',
                message: webRoleBounceMessage,
              );
            });
            ref.read(authenticationProvider.notifier).logout();
          }
        });
        return RoleSwitchObserver(
            navigate: router.go,
            child: _PendingInviteResumeWatcher(
              child: _PengurusDikeluarkanWatcher(
                router: router,
                child: _BrowserTitleUpdater(
                  router: router,
                  enabled: isWeb,
                  child: AnalyticsRecordingRoot(
                    child: MaterialApp.router(
                      // The banner is drawn over the whole screen, so it would be in
                      // every frame of the recording of a debug build.
                      debugShowCheckedModeBanner: false,
                      title: isWeb ? 'PILAH | Beranda' : 'Flutter Pilah Mobile',
                      theme: AppTheme.light,
                      // Material widgets (date pickers, dialog buttons) in
                      // Indonesian.
                      locale: const Locale('id'),
                      supportedLocales: const [Locale('id')],
                      localizationsDelegates:
                          GlobalMaterialLocalizations.delegates,
                      routerConfig: router,
                    ),
                  ),
                ),
              ),
            ));
      },
    );
    return providerScopeBuilder?.call(app) ?? ProviderScope(child: app);
  }
}

/// Re-checks for a pending invite every time the app comes to the foreground.
///
/// The router's own redirect already prioritises a banked token on any routing
/// pass, and an invite link tapped from outside the app is one. This is the
/// backstop for when it isn't: an invite that was captured but left unredeemed
/// (the tap arrived while the session was expiring, the process was killed
/// mid-flow, the link was tapped twice) otherwise sits in the store doing
/// nothing until the user happens to navigate.
///
/// Inert without a token, and inert for accounts that cannot redeem one — see
/// [pendingInviteLocation].
class _PendingInviteResumeWatcher extends StatefulWidget {
  const _PendingInviteResumeWatcher({required this.child});

  final Widget child;

  @override
  State<_PendingInviteResumeWatcher> createState() =>
      _PendingInviteResumeWatcherState();
}

class _PendingInviteResumeWatcherState
    extends State<_PendingInviteResumeWatcher> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // One frame of slack: on Android the new intent is delivered before resume,
    // but the platform route push that carries `/invite?token=…` into the router
    // still has to land before the store can be asked about it.
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _routeToPendingInvite());
  }

  void _routeToPendingInvite() {
    if (!mounted) return;
    if (!di<InviteTokenStore>().hasToken) return;

    final authState = ProviderScope.containerOf(context, listen: false)
        .read(authenticationProvider);
    if (authState is! Authenticated) return;

    final target = resolvePendingInvite(
      step: authState.authEntity.nextStep,
      role: authState.authEntity.role,
    );
    if (target == null) return;

    // `currentConfiguration` rather than `GoRouter.state`: the latter reads
    // `matches.last` and throws before the router has resolved anything, and a
    // resume handler is not a place to risk that.
    final router = AppRouterConfig.getRouter();
    if (router.routerDelegate.currentConfiguration.uri.path == target) return;
    router.go(target);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Sends a pengurus whom the Pengurus Utama has removed away from the bank
/// sampah's screens, wherever they are when the server first refuses them.
///
/// The session is read again so the app knows the pengurus no longer has a bank
/// sampah; the step the server then reports decides where they land, and
/// without a clearer answer it is the screen for someone with no bank sampah at
/// all. Everything cached for the old bank is dropped, and the reason is shown
/// once they have arrived.
class _PengurusDikeluarkanWatcher extends StatefulWidget {
  const _PengurusDikeluarkanWatcher({
    required this.router,
    required this.child,
  });

  final GoRouter router;
  final Widget child;

  @override
  State<_PengurusDikeluarkanWatcher> createState() =>
      _PengurusDikeluarkanWatcherState();
}

class _PengurusDikeluarkanWatcherState
    extends State<_PengurusDikeluarkanWatcher> {
  StreamSubscription<String>? _subscription;
  bool _handling = false;

  @override
  void initState() {
    super.initState();
    _subscription = PengurusDikeluarkanSignal.stream.listen(_onRemoved);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _onRemoved(String message) async {
    // Every request in flight when the removal happens is refused, and each
    // one raises the signal: the first is enough.
    if (_handling) return;
    _handling = true;
    try {
      await _sendAway(message);
    } finally {
      _handling = false;
    }
  }

  Future<void> _sendAway(String message) async {
    final container = ProviderScope.containerOf(context, listen: false);
    if (container.read(authenticationProvider) is! Authenticated) return;

    await container.read(authenticationProvider.notifier).refreshUser();
    if (!mounted) return;
    final session = container.read(authenticationProvider);
    if (session is! Authenticated) return;

    final reported = session.authEntity.nextStep;
    final target = locationForAuthStep(
      reported == null || reported == 'dashboard'
          ? 'register_bank_sampah'
          : reported,
      role: session.authEntity.role,
    );
    // Requests that were refused after the user had already been sent away:
    // once they are where they belong there is nothing to add.
    if (widget.router.routerDelegate.currentConfiguration.uri.path == target) {
      return;
    }

    resetSessionScopedState(context);
    widget.router.go(target);
    AppNotification.afterNavigation((context) {
      AppNotification.showError(
        context,
        title: 'Anda dikeluarkan',
        message: message,
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Clears all state that outlives a single session, on logout or a
/// rejected/expired session. Top-level so it can be exercised directly in tests
/// rather than only through the full [App] widget tree.
void resetSessionScopedState(BuildContext context) {
  resetSessionState(ProviderScope.containerOf(context, listen: false));
}
