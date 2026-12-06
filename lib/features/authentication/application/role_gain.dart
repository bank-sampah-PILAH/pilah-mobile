import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';

/// A role as the profile names it. Pengurus is `pengelola` on the wire.
String roleLabel(String role) => switch (role) {
      'pengelola' => 'Pengurus',
      'nasabah' => 'Nasabah',
      _ => role,
    };

/// Reloads the signed-in account and returns the roles it did not own before.
///
/// A second role arrives as a side effect of a bank registration, an accepted
/// invite or a nasabah application, and none of those answers says so. The
/// answer is in `GET /auth/me`, which [AuthenticationNotifier.refreshUser]
/// reads without a loading state and silently keeps the old session when it
/// fails. A failed reload therefore looks the same as an unchanged account:
/// both return an empty list, and the caller has nothing to announce.
///
/// Takes the [container] rather than a `WidgetRef` because callers reach it
/// after an `await`, where their own `ref` may already be disposed.
Future<List<String>> reloadOwnedRoles(ProviderContainer container) async {
  List<String> owned() {
    final state = container.read(authenticationProvider);
    return state is Authenticated ? state.authEntity.ownedRoles : const [];
  }

  final before = owned();
  await container.read(authenticationProvider.notifier).refreshUser();
  return [
    for (final role in owned())
      if (!before.contains(role)) role,
  ];
}

/// "Akunmu kini punya role tambahan: Pengurus." plus [detail], the sentence
/// that says what the flow itself did.
String roleGainMessage(List<String> gained, {String? detail}) {
  final roles = gained.map(roleLabel).join(', ');
  final message = 'Akunmu kini punya role tambahan: $roles.';
  return detail == null ? message : '$message $detail';
}

/// Raises the success toast for [gained] on the screen the caller just routed
/// to. Navigate first: the toast rides [AppNotification.afterNavigation].
void showRoleGain(List<String> gained, {String? detail}) {
  AppNotification.afterNavigation(
    (context) => AppNotification.showSuccess(
      context,
      title: 'Role Bertambah',
      message: roleGainMessage(gained, detail: detail),
    ),
  );
}
