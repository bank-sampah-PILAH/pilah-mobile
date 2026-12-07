import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pilah_mobile/core/router/auth_routing.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/features/authentication/application/role_gain.dart';
import '../../application/role_switch_coordinator.dart';
import '../providers/authentication_provider.dart';
import '../providers/role_switch_provider.dart';
import '../states/authentication_states.dart';

class RoleSwitchObserver extends ConsumerWidget {
  const RoleSwitchObserver({
    super.key,
    required this.child,
    required this.navigate,
    this.onError,
    this.onSuccess,
  });
  final Widget child;
  final void Function(String location) navigate;
  final void Function(String message)? onError;

  /// Takes the confirmation instead of a toast, for a test that asserts it
  /// without driving the notification overlay.
  final void Function(String message)? onSuccess;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authenticationProvider);
    if (auth is! Authenticated || auth.authEntity.ownedRoles.length < 2) {
      return child;
    }
    ref.listen(roleSwitchProvider,
        (_, coordinator) => _handleSwitch(context, ref, coordinator));
    return child;
  }

  void _handleSwitch(
      BuildContext context, WidgetRef ref, RoleSwitchCoordinator coordinator) {
    if (coordinator.busy) return;
    final error = coordinator.error;
    if (error != null) _showError(error);
    final completed = coordinator.completedSession;
    if (completed == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final live = ref.read(authenticationProvider);
      if (live is! Authenticated || live.authEntity != completed) return;
      navigate(locationForAuthStep(completed.nextStep, role: completed.role));
      // Navigate first, then confirm: without this the only sign a switch
      // worked was the page changing, which on web also rebuilds the URL and
      // the nav and so reads as a glitch rather than a new role (UAT finding).
      _showSuccess(completed.role);
    });
  }

  void _showSuccess(String? role) {
    final name = role == null ? null : roleLabel(role);
    if (name == null) return;
    final message = 'Kamu sekarang menggunakan PILAH sebagai $name.';
    final report = onSuccess;
    if (report != null) {
      report(message);
      return;
    }
    AppNotification.afterNavigation((context) => AppNotification.showSuccess(
        context,
        title: 'Peran aktif: $name',
        message: message));
  }

  void _showError(String message) {
    final reportError = onError;
    if (reportError != null) {
      reportError(message);
      return;
    }
    AppNotification.afterNavigation((context) => AppNotification.showError(
        context,
        title: 'Gagal mengganti role',
        message: message));
  }
}
