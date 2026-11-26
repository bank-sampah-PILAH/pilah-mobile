import 'package:pilah_mobile/core/client/api_call.dart';
import 'package:pilah_mobile/core/client/network_exception.dart';
import 'package:pilah_mobile/features/authentication/data/local/auth_local_data_sources.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/mapper/auth_mapper.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/request/post_login_request.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/request/save_token_request.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/responses/auth_response.dart';
import 'package:pilah_mobile/features/authentication/data/remote/auth_remote_data_sources.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/domain/repository/auth_repository.dart';
import 'package:dartz/dartz.dart';
import 'package:injectable/injectable.dart';

@LazySingleton(as: AuthRepository)
class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSources _remoteDataSources;
  final AuthLocalDataSources _localDataSources;

  const AuthRepositoryImpl(
    this._remoteDataSources,
    this._localDataSources,
  );

  Future<AuthEntity> _persistSession(AuthResponse response) async {
    final entity = AuthMapper.mapResponseToDomain(response);
    if (!entity.hasValidAssignedRoles) {
      throw const FormatException(
          'Peran akun tidak valid. Silakan masuk kembali.');
    }
    await _localDataSources.saveToken(
      SaveTokenRequest(
        accessToken: response.accessToken,
        refreshToken: response.refreshToken,
      ),
    );
    return entity;
  }

  @override
  Future<Either<NetworkException, AuthEntity>> selectRole(String role) async {
    try {
      final response = await _remoteDataSources.selectRole(role);
      if (response.user.role != role) {
        throw const FormatException('Peran aktif tidak sesuai pilihan. Silakan coba lagi.');
      }
      return Right(await _persistSession(response));
    } on Exception catch (error) {
      return Left(NetworkException.handleException(error));
    } catch (error) {
      return Left(GeneralException(message: error.toString()));
    }
  }

  @override
  Future<Either<NetworkException, AuthEntity>> postLogin(
    String email,
    String password,
  ) async {
    final request = PostLoginRequest(email: email, password: password);
    try {
      final response = await _remoteDataSources.postLogin(request);
      return Right(await _persistSession(response));
    } on Exception catch (error) {
      return Left(NetworkException.handleException(error));
    } catch (error) {
      return Left(GeneralException(message: error.toString()));
    }
  }

  @override
  Future<Either<NetworkException, GoogleAuthOutcome>> loginWithGoogle(
      String idToken) async {
    try {
      final payload = await _remoteDataSources.loginWithGoogle(idToken);
      if (payload['registration_required'] == true) {
        final profile = payload['google_profile'] as Map<String, dynamic>? ??
            <String, dynamic>{};
        return Right(GoogleRegistrationRequired(
          registrationToken: payload['registration_token']?.toString() ?? '',
          expiresIn: (payload['expires_in'] as num?)?.toInt() ?? 600,
          name: profile['name']?.toString() ?? '',
          email: profile['email']?.toString() ?? '',
          photoUrl: profile['picture']?.toString() ?? '',
        ));
      }
      final entity = await _persistSession(AuthResponse.fromJson(payload));
      return Right(GoogleSession(entity));
    } on Exception catch (e) {
      return Left(NetworkException.handleException(e));
    } catch (e) {
      // Parse failures from AuthMapper / AuthResponse.fromJson on a malformed
      // 2xx body throw a TypeError/CastError — a Dart Error, not an Exception —
      // which the guard above would miss, crashing the login screen. Catch it
      // here and surface it like any other failure instead.
      return Left(GeneralException(message: e.toString()));
    }
  }

  @override
  Future<Either<NetworkException, AuthEntity>> registerGoogleUser({
    required String registrationToken,
    required GoogleRegistrationRole role,
  }) async {
    try {
      final payload = await _remoteDataSources.registerGoogleUser(
        registrationToken,
        role.wireValue,
      );
      final entity = await _persistSession(AuthResponse.fromJson(payload));
      return Right(entity);
    } on Exception catch (error) {
      return Left(NetworkException.handleException(error));
    } catch (error) {
      return Left(GeneralException(message: error.toString()));
    }
  }

  @override
  Future<Either<NetworkException, AuthEntity>> changeRole(
      GoogleRegistrationRole role) async {
    try {
      final payload = await _remoteDataSources.changeRole(role.wireValue);
      return Right(await _persistSession(AuthResponse.fromJson(payload)));
    } on Exception catch (error) {
      return Left(NetworkException.handleException(error));
    } catch (error) {
      return Left(GeneralException(message: error.toString()));
    }
  }

  @override
  Future<Either<Exception, void>> saveToken(
      String accessToken, String refreshToken) async {
    try {
      final request = SaveTokenRequest(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
      await _localDataSources.saveToken(request);
      return const Right(null);
    } catch (e) {
      return Left(e as Exception);
    }
  }

  @override
  Future<Either<NetworkException, AuthEntity>> getMe() {
    return apiCall<AuthEntity>(
      func: _remoteDataSources.getMe(),
      mapper: (value) => value as AuthEntity,
    );
  }

  @override
  Future<Either<NetworkException, void>> logout() async {
    // Best effort: revoke the refresh token server-side, but never block the
    // local sign-out on a network failure (expired token, offline, etc.).
    try {
      final refreshToken = await _localDataSources.readRefreshToken() ?? '';
      if (refreshToken.isNotEmpty) {
        await _remoteDataSources.logout(refreshToken);
      }
    } catch (_) {
      // Ignore — the token is cleared locally regardless.
    }
    await _localDataSources.clearToken();
    return const Right(null);
  }

  @override
  Future<Either<NetworkException, void>> discardRegistration() async {
    // Unlike logout, a failure here is worth reporting: the caller offers the
    // user an explanation when the backend refuses to delete a committed
    // account (a profile already complete, or a linked membership row).
    // Tokens are cleared either way — the notifier ends the session regardless,
    // so a surviving token would restore it on the next cold start.
    try {
      await _remoteDataSources.discardRegistration();
      return const Right(null);
    } on Exception catch (e) {
      return Left(NetworkException.handleException(e));
    } catch (e) {
      return Left(GeneralException(message: e.toString()));
    } finally {
      await _localDataSources.clearToken();
    }
  }

  @override
  Future<bool> hasSession() async {
    final token = await _localDataSources.readAccessToken();
    return token != null && token.isNotEmpty;
  }
}
