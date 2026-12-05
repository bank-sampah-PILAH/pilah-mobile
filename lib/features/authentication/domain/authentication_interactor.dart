import 'package:pilah_mobile/core/client/network_exception.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/domain/repository/auth_repository.dart';
import 'package:pilah_mobile/features/authentication/domain/use_cases/authentication_use_cases.dart';
import 'package:dartz/dartz.dart';
import 'package:injectable/injectable.dart';

@LazySingleton(as: AuthenticationUseCases)
class AuthenticationInteractor implements AuthenticationUseCases {
  final AuthRepository _repository;

  const AuthenticationInteractor(this._repository);

  @override
  Future<Either<NetworkException, AuthEntity>> selectRole(String role) =>
      _repository.selectRole(role);

  @override
  Future<Either<NetworkException, AuthEntity>> postLogin(
    String email,
    String password,
  ) {
    return _repository.postLogin(email, password);
  }

  @override
  Future<Either<Exception, void>> saveToken(
      String accessToken, String refreshToken) {
    return _repository.saveToken(
      accessToken,
      refreshToken,
    );
  }

  @override
  Future<Either<NetworkException, AuthEntity>> getMe() => _repository.getMe();

  @override
  Future<Either<NetworkException, void>> logout() => _repository.logout();

  @override
  Future<Either<NetworkException, void>> discardRegistration() =>
      _repository.discardRegistration();

  @override
  Future<bool> hasSession() => _repository.hasSession();

  @override
  Future<bool> isActiveRoleConfirmed() => _repository.isActiveRoleConfirmed();
}
