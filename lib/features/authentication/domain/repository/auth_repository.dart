import 'package:pilah_mobile/core/client/network_exception.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:dartz/dartz.dart';

abstract class AuthRepository {
  /// Activates an assigned role for this device without changing the primary role.
  Future<Either<NetworkException, AuthEntity>> selectRole(String role);

  Future<Either<NetworkException, AuthEntity>> postLogin(
    String email,
    String password,
  );

  Future<Either<NetworkException, GoogleAuthOutcome>> loginWithGoogle(
      String idToken);

  Future<Either<NetworkException, AuthEntity>> registerGoogleUser({
    required String registrationToken,
    required GoogleRegistrationRole role,
  });

  /// Switches a registering account's role while onboarding has not committed
  /// anything for it, and keeps the session the backend issues for the new
  /// role. A refusal leaves the stored session as it was.
  Future<Either<NetworkException, AuthEntity>> changeRole(
      GoogleRegistrationRole role);

  Future<Either<Exception, void>> saveToken(
    String accessToken,
    String refreshToken,
  );

  /// Restores the session from `GET /auth/me` using the persisted bearer token.
  Future<Either<NetworkException, AuthEntity>> getMe();

  /// Revokes the refresh token server-side (best effort) and clears the local
  /// session. Always succeeds locally even if the network call fails.
  Future<Either<NetworkException, void>> logout();

  /// Deletes the signed-in profile-incomplete account so registration can
  /// restart with a different role. Fails (Left) when the account has
  /// committed data the backend refuses to discard.
  Future<Either<NetworkException, void>> discardRegistration();

  /// Whether a bearer token is currently persisted on the device.
  Future<bool> hasSession();

  /// Whether the stored session's active role is one the user chose, rather
  /// than the primary role a login defaults to. A restored session with this
  /// set is not asked to pick again. See [SessionTokens.roleConfirmed].
  Future<bool> isActiveRoleConfirmed();
}
