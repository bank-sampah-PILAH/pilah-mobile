import 'package:dartz/dartz.dart';

import '../../../../core/client/network_exception.dart';
import '../model/auth.dart';

abstract class AuthenticationUseCases {
  /// Activates an assigned role for this device without changing the primary role.
  Future<Either<NetworkException, AuthEntity>> selectRole(String role);

  Future<Either<NetworkException, AuthEntity>> postLogin(
    String email,
    String password,
  );

  Future<Either<Exception, void>> saveToken(
    String accessToken,
    String refreshToken,
  );

  Future<Either<NetworkException, AuthEntity>> getMe();

  Future<Either<NetworkException, void>> logout();

  /// Deletes the signed-in profile-incomplete account so registration can
  /// restart with a different role.
  Future<Either<NetworkException, void>> discardRegistration();

  Future<bool> hasSession();

  /// Whether the stored session's active role is one the user chose, rather
  /// than the primary role a login defaults to. A restored session with this
  /// set is not asked to pick again. See [SessionTokens.roleConfirmed].
  Future<bool> isActiveRoleConfirmed();
}
