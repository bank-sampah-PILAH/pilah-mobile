import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:pilah_mobile/core/notifications/push_presentation.dart';
import 'dart:async';
import 'package:pilah_mobile/core/client/network_service.dart';
import 'package:pilah_mobile/core/providers/session_scoped_state.dart';
import 'package:pilah_mobile/core/notifications/firebase_push.dart';
import 'package:pilah_mobile/core/notifications/push_session.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/domain/use_cases/authentication_use_cases.dart';
import 'package:pilah_mobile/features/authentication/domain/use_cases/login_with_google_usecase.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/services/di.dart';

final authenticationProvider =
    NotifierProvider<AuthenticationNotifier, AuthenticationStates>(
  () => AuthenticationNotifier(
    di<AuthenticationUseCases>(),
    di<LoginWithGoogleUseCase>(),
    pushSession: createPushSession(di<NetworkService>()),
    pushPresentation: createPushPresentation(),
  ),
);

class AuthenticationNotifier extends Notifier<AuthenticationStates> {
  AuthenticationNotifier(
    this._useCases,
    this._loginWithGoogleUseCase, {
    bool? isWebOverride,
    PushSession? pushSession,
    PushPresentation<RemoteMessage>? pushPresentation,
  })  : _pushPresentation = pushPresentation,
        _pushSession = pushSession,
        _isWeb = isWebOverride ?? kIsWeb,
        super();

  final AuthenticationUseCases _useCases;
  final LoginWithGoogleUseCase _loginWithGoogleUseCase;
  final bool _isWeb;
  final PushSession? _pushSession;
  final PushPresentation<RemoteMessage>? _pushPresentation;
  AuthEntity? _activeSession;
  int _sessionRevision = 0;

  @override
  AuthenticationStates build() => AuthenticationInitial();

  Future<void> postLogin(String email, String password) async {
    ++_sessionRevision;
    _rememberCurrentSession();
    state = AuthenticationLoading();
    final response = await _useCases.postLogin(email, password);
    if (!ref.mounted) return;
    response.fold(
      (failure) => state = AuthenticationFailure(
        message: failure.displayMessage,
      ),
      _completeLogin,
    );
  }

  void refreshLogin() {
    if (state is AuthenticationFailure) {
      state = AuthenticationInitial();
    }
  }

  Future<void> selectRole(String role) async {
    final current = state;
    if (current is! RoleSelectionRequired || current.isSubmitting) return;
    if (!current.authEntity.hasValidAssignedRoles ||
        !current.authEntity.ownedRoles.contains(role)) {
      return;
    }
    final revision = ++_sessionRevision;
    state = RoleSelectionRequired(
        authEntity: current.authEntity, isSubmitting: true);
    final result = await _useCases.selectRole(role);
    if (!ref.mounted || revision != _sessionRevision) return;
    result.fold(
      (failure) => state = RoleSelectionRequired(
        authEntity: current.authEntity,
        message: failure.displayMessage,
      ),
      (entity) {
        resetSessionState(ref.container);
        _emitAuthenticated(entity);
      },
    );
  }

  Future<void> loginWithGoogle(String idToken) async {
    ++_sessionRevision;
    _rememberCurrentSession();
    state = AuthenticationLoading();
    final response = await _loginWithGoogleUseCase.execute(idToken);
    if (!ref.mounted) return;
    response.fold(
      (failure) => state = AuthenticationFailure(
        message: failure.message ?? 'Unknown error occurred',
      ),
      (outcome) {
        if (outcome is GoogleSession) {
          _completeLogin(outcome.auth);
        } else if (outcome is GoogleRegistrationRequired) {
          state = GoogleRegistrationPending(registration: outcome);
        } else {
          state = AuthenticationFailure(
            message: 'Invalid response from server',
          );
        }
      },
    );
  }

  Future<void> registerGoogleRole(GoogleRegistrationRole role) async {
    ++_sessionRevision;
    final registration = switch (state) {
      GoogleRegistrationPending(:final registration) => registration,
      GoogleRegistrationFailure(:final registration) => registration,
      _ => null,
    };
    if (registration == null) return;

    state = GoogleRegistrationSubmitting(
      registration: registration,
      role: role,
    );
    final result = await _loginWithGoogleUseCase.register(
      registrationToken: registration.registrationToken,
      role: role,
    );
    if (!ref.mounted) return;
    result.fold(
      (failure) {
        final data = failure.response?.data;
        final code = data is Map ? data['code']?.toString() : null;
        if (code == 'registration_token_expired' ||
            code == 'registration_token_invalid') {
          state = GoogleRegistrationExpired(message: failure.displayMessage);
        } else {
          state = GoogleRegistrationFailure(
            registration: registration,
            message: failure.displayMessage,
          );
        }
      },
      _emitAuthenticated,
    );
  }

  /// Switches a registering account to [role]. Returns null once the session
  /// for the new role is in place, or the server's reason when the change is
  /// refused, in which case the current session is left as it was.
  Future<String?> changeRole(GoogleRegistrationRole role) async {
    ++_sessionRevision;
    final result = await _loginWithGoogleUseCase.changeRole(role);
    return result.fold(
      (failure) => failure.displayMessage,
      (entity) {
        _emitAuthenticated(entity);
        return null;
      },
    );
  }

  /// Disconnect Google too; otherwise the next authenticate call reuses its
  /// account and cannot switch identities. PILAH state is still cleared on error.
  Future<void> changeGoogleAccount() async {
    ++_sessionRevision;
    _rememberCurrentSession();
    try {
      await GoogleSignIn.instance.disconnect();
    } catch (_) {}
    if (ref.mounted) state = AuthenticationInitial();
  }

  /// Restores a persisted session on app start; rejected tokens are cleared.
  Future<void> checkSession() async {
    final revision = ++_sessionRevision;
    _rememberCurrentSession();
    state = AuthenticationLoading();
    if (!await _useCases.hasSession()) {
      if (ref.mounted) _emitUnauthenticated();
      return;
    }

    final result = await _useCases.getMe();
    if (!ref.mounted) return;
    await result.fold(
      (failure) async {
        await _useCases.logout();
        if (ref.mounted) _emitUnauthenticated();
      },
      (entity) async => _restoreSession(entity, revision),
    );
  }

  /// Publishes a restored session, asking for a role only when the stored one
  /// was never chosen.
  ///
  /// A login gates every multi-role account through the picker
  /// ([_completeLogin]), but a restore must not: the token already carries the
  /// role the user committed to, and `GET /auth/me` reports it. Re-asking here
  /// made every browser refresh throw a dual-role user back to "Masuk sebagai"
  /// mid-task, since the web shell restores through the splash on each hard
  /// load (CPBI UAT finding: role switching reads as confusing on web).
  ///
  /// What it still cannot trust is the role a login *defaulted* to. The backend
  /// issues the account's primary role when no choice has been made, so a user
  /// who closed the tab on the picker must meet it again rather than land in a
  /// role they never picked. [AuthenticationUseCases.isActiveRoleConfirmed]
  /// tells the two apart.
  Future<void> _restoreSession(AuthEntity entity, int revision) async {
    if (!entity.hasValidAssignedRoles) {
      state = AuthenticationFailure(
          message: 'Peran akun tidak valid. Silakan masuk kembali.');
      return;
    }
    if (entity.ownedRoles.length > 1 &&
        !await _useCases.isActiveRoleConfirmed()) {
      // Another login or switch may have landed while the keystore was read.
      if (!ref.mounted || revision != _sessionRevision) return;
      state = RoleSelectionRequired(authEntity: entity);
      return;
    }
    if (!ref.mounted || revision != _sessionRevision) return;
    _emitAuthenticated(entity);
  }

  Future<void> logout() async {
    ++_sessionRevision;
    state = AuthenticationLoading();
    if (_isWeb) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Clear the PILAH session even if Google's sign-out fails.
      }
    }
    try {
      await _pushPresentation?.stop();
      await _pushSession?.stop();
    } catch (_) {}
    await _useCases.logout();
    if (ref.mounted) _emitUnauthenticated();
  }

  /// Leaves mid-registration and DELETES the fresh account, so signing in
  /// again offers the role choice from scratch (UAT 2026-11: a wrong tap on
  /// role selection used to be final).
  ///
  /// The Google identity stays signed in with Google itself — only PILAH's
  /// account row goes. When the backend refuses (profile already complete,
  /// membership attached) the session is kept so the user keeps their state;
  /// a failure is reported through [onError].
  Future<void> discardRegistration(
      {void Function(String message)? onError}) async {
    ++_sessionRevision;
    state = AuthenticationLoading();
    if (_isWeb) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Account deletion must not depend on Google's sign-out succeeding.
      }
    }
    try {
      await _pushPresentation?.stop();
      await _pushSession?.stop();
    } catch (_) {}
    final result = await _useCases.discardRegistration();
    if (!ref.mounted) return;
    result.fold(
      (failure) {
        onError?.call(failure.displayMessage);
        _emitUnauthenticated();
      },
      (_) => _emitUnauthenticated(),
    );
  }

  /// Refreshes user data without a loading state and keeps the session on error.
  Future<void> refreshUser() async {
    if (state is! Authenticated) return;
    final revision = _sessionRevision;
    final result = await _useCases.getMe();
    if (!ref.mounted ||
        revision != _sessionRevision ||
        state is! Authenticated) {
      return;
    }
    result.fold((_) {}, _emitAuthenticated);
  }

  /// Called by the coordinator only after the new token pair is persisted.
  void applyRoleSession(AuthEntity entity) {
    ++_sessionRevision;
    _emitAuthenticated(entity);
  }

  void _rememberCurrentSession() {
    final current = state;
    if (current is Authenticated) _activeSession = current.authEntity;
  }

  /// Publishes a fresh login, gating a multi-role account through the picker.
  ///
  /// A restore goes through [_restoreSession] instead, which honours a role the
  /// user already chose.
  void _completeLogin(AuthEntity entity) {
    if (!entity.hasValidAssignedRoles) {
      state = AuthenticationFailure(
          message: 'Peran akun tidak valid. Silakan masuk kembali.');
      return;
    }
    if (entity.ownedRoles.length > 1) {
      state = RoleSelectionRequired(authEntity: entity);
      return;
    }
    _emitAuthenticated(entity);
  }

  void _emitAuthenticated(AuthEntity entity) {
    if (!ref.mounted) return;
    final current = state;
    final previous = _activeSession ??
        (current is Authenticated ? current.authEntity : null);
    final previousId = previous?.id;
    final nextId = entity.id;
    final sameAccount = previousId != null && nextId != null
        ? previousId == nextId
        : previous?.email.trim().toLowerCase() ==
            entity.email.trim().toLowerCase();
    if (previous != null && (!sameAccount || previous.role != entity.role)) {
      _emitUnauthenticated();
    }
    if (previous == null || !sameAccount) {
      unawaited(
          _pushSession?.start().catchError((_) {}) ?? Future<void>.value());
      unawaited(_pushPresentation?.start().catchError((_) {}) ??
          Future<void>.value());
    }
    _activeSession = entity;
    state = Authenticated(authEntity: entity);
  }

  void _emitUnauthenticated() {
    _activeSession = null;
    state = Unauthenticated();
  }
}
