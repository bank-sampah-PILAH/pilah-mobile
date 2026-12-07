import 'package:dartz/dartz.dart';
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/features/authentication/data/auth_repository_impl.dart';
import 'package:pilah_mobile/features/authentication/data/local/auth_local_data_sources.dart';
import 'package:pilah_mobile/features/authentication/data/remote/auth_remote_data_sources.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/request/post_login_request.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/request/save_token_request.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/responses/auth_response.dart';

class _MockAuthRemote extends Mock implements AuthRemoteDataSources {}

class _MockAuthLocal extends Mock implements AuthLocalDataSources {}

void main() {
  late _MockAuthRemote remote;
  late _MockAuthLocal local;
  late AuthRepositoryImpl repo;

  setUpAll(() {
    registerFallbackValue(
      const SaveTokenRequest(
          accessToken: '', refreshToken: '', roleConfirmed: false),
    );
    registerFallbackValue(
      const PostLoginRequest(email: '', password: ''),
    );
  });

  setUp(() {
    remote = _MockAuthRemote();
    local = _MockAuthLocal();
    repo = AuthRepositoryImpl(remote, local);
    // `saveToken` carries the stored confirmation over rather than
    // re-defaulting it, so it reads the flag on every call. Tests that care
    // about the value stub it again.
    when(() => local.readRoleConfirmed()).thenAnswer((_) async => false);
  });

  test('does not save a session whose active role differs from the selection',
      () async {
    when(() => remote.selectRole('nasabah'))
        .thenAnswer((_) async => const AuthResponse(
              accessToken: 'wrong-access',
              refreshToken: 'wrong-refresh',
              user: UserResponse(
                  id: 'u1', role: 'pengelola', roles: ['pengelola', 'nasabah']),
            ));
    when(() => local.saveToken(any())).thenAnswer((_) async {});
    final result = await repo.selectRole('nasabah');
    expect(result.isLeft(), isTrue);
    verifyNever(() => local.saveToken(any()));
  });

  /// The picker's answer is the user's own choice, so the stored session says
  /// so and a later restore resumes in it instead of asking again. A plain
  /// login must not claim the same, since its role is only the account default.
  test('an answered picker is stored as a confirmed role, a login is not',
      () async {
    const response = AuthResponse(
      accessToken: 'access',
      refreshToken: 'refresh',
      user: UserResponse(
          id: 'u1', role: 'nasabah', roles: ['pengelola', 'nasabah']),
    );
    when(() => remote.selectRole('nasabah')).thenAnswer((_) async => response);
    when(() => local.saveToken(any())).thenAnswer((_) async {});
    expect((await repo.selectRole('nasabah')).isRight(), isTrue);
    final selected = verify(() => local.saveToken(captureAny())).captured.single
        as SaveTokenRequest;
    expect(selected.roleConfirmed, isTrue);

    when(() => remote.postLogin(any())).thenAnswer((_) async => response);
    expect(
        (await repo.postLogin('ayu@example.test', 'secret')).isRight(), isTrue);
    final loggedIn = verify(() => local.saveToken(captureAny())).captured.single
        as SaveTokenRequest;
    expect(loggedIn.roleConfirmed, isFalse);
  });

  test('isActiveRoleConfirmed reports what the keystore holds', () async {
    when(() => local.readRoleConfirmed()).thenAnswer((_) async => true);
    expect(await repo.isActiveRoleConfirmed(), isTrue);
    when(() => local.readRoleConfirmed()).thenAnswer((_) async => false);
    expect(await repo.isActiveRoleConfirmed(), isFalse);
  });

  test('a superseded role activation returns a displayable session error',
      () async {
    final response = Completer<AuthResponse>();
    when(() => remote.selectRole('nasabah')).thenAnswer((_) => response.future);
    when(() => local.readRefreshToken()).thenAnswer((_) async => null);
    when(() => local.clearToken()).thenAnswer((_) async {});
    final activation = repo.selectRole('nasabah');
    await repo.logout();
    response.complete(const AuthResponse(
      accessToken: 'stale-access',
      refreshToken: 'stale-refresh',
      user: UserResponse(id: 'u1', role: 'nasabah'),
    ));

    final result = await activation;

    result.fold(
      (failure) => expect(failure.displayMessage, 'Sesi telah berubah.'),
      (_) => fail('a superseded session must not be activated'),
    );
    verifyNever(() => local.saveToken(any()));
  });

  test('malformed activation data returns failure without saving tokens',
      () async {
    when(() => remote.selectRole('nasabah'))
        .thenAnswer((_) async => AuthResponse.fromJson({
              'access_token': 'invalid-access',
              'refresh_token': 'invalid-refresh',
              'user': {
                'id': 'u1',
                'role': 'nasabah',
                'roles': ['nasabah', 42],
              },
            }));

    final result = await repo.selectRole('nasabah');

    expect(result.isLeft(), isTrue);
    verifyNever(() => local.saveToken(any()));
  });

  test(
      'an overtaken compatibility token write returns failure without throwing',
      () async {
    when(() => local.readRefreshToken()).thenAnswer((_) async => null);
    when(() => local.clearToken()).thenAnswer((_) async {});
    final pending = repo.saveToken('old-access', 'old-refresh');
    final logout = repo.logout();
    final result = await pending;
    await logout;
    expect(result.isLeft(), isTrue);
    result.fold(
      (failure) => expect(failure.toString(), 'Sesi telah berubah.'),
      (_) => fail('the superseded token write must fail'),
    );
    verifyNever(() => local.saveToken(any()));
  });

  group('loginWithGoogle error handling', () {
    test('surfaces a parse Error as a Left instead of throwing (M1)', () async {
      // A malformed 2xx body makes AuthResponse.fromJson throw a
      // TypeError/CastError — a Dart *Error*, not an Exception. The old
      // `on Exception` guard missed it and crashed the login screen. ArgumentError
      // stands in for that class of failure (an Error, not an Exception).
      when(() => remote.loginWithGoogle(any()))
          .thenThrow(ArgumentError('malformed 2xx body'));

      // The assertion is that this line does not throw.
      final result = await repo.loginWithGoogle('id-token');

      expect(result.isLeft(), isTrue);
      expect(result, isA<Left>());
    });

    test('still maps a normal Exception to a Left', () async {
      when(() => remote.loginWithGoogle(any()))
          .thenThrow(Exception('network down'));

      final result = await repo.loginWithGoogle('id-token');

      expect(result.isLeft(), isTrue);
    });
  });

  group('Google registration handshake', () {
    test('returns registration details without persisting a session', () async {
      when(() => remote.loginWithGoogle('id-token')).thenAnswer(
        (_) async => <String, dynamic>{
          'registration_required': true,
          'registration_token': 'signed-registration-token',
          'expires_in': 600,
          'google_profile': {
            'name': 'Ayu',
            'email': 'ayu@example.com',
            'picture': 'https://example.com/ayu.png',
          },
        },
      );

      final result = await repo.loginWithGoogle('id-token');

      final outcome = result.getOrElse(() => throw StateError('failed'));
      expect(outcome, isA<GoogleRegistrationRequired>());
      final registration = outcome as GoogleRegistrationRequired;
      expect(registration.registrationToken, 'signed-registration-token');
      expect(registration.email, 'ayu@example.com');
      verifyNever(() => local.saveToken(any()));
    });

    test('registration stores the returned JWT session', () async {
      when(() => remote.registerGoogleUser(any(), any())).thenAnswer(
        (_) async => <String, dynamic>{
          'access_token': 'access-token',
          'refresh_token': 'refresh-token',
          'user': {
            'id': 'user-1',
            'name': 'Ayu',
            'email': 'ayu@example.com',
            'role': 'nasabah',
          },
          'next_step': 'complete_profile',
        },
      );
      when(() => local.saveToken(any())).thenAnswer((_) async {});

      final result = await repo.registerGoogleUser(
        registrationToken: 'signed-registration-token',
        role: GoogleRegistrationRole.nasabah,
      );

      expect(result.isRight(), isTrue);
      verify(() => local.saveToken(any())).called(1);
    });
  });

  group('role change (PIL-451)', () {
    test('stores the session issued for the new role', () async {
      when(() => remote.changeRole('nasabah')).thenAnswer(
        (_) async => <String, dynamic>{
          'access_token': 'access-new',
          'refresh_token': 'refresh-new',
          'user': {
            'id': 'user-1',
            'name': 'Ayu',
            'email': 'ayu@example.com',
            'role': 'nasabah',
          },
          'next_step': 'complete_profile',
        },
      );
      when(() => local.saveToken(any())).thenAnswer((_) async {});

      final result = await repo.changeRole(GoogleRegistrationRole.nasabah);

      final auth = result.getOrElse(() => throw 'expected a session');
      expect(auth.role, 'nasabah');
      expect(auth.nextStep, 'complete_profile');
      final saved = verify(() => local.saveToken(captureAny())).captured.single
          as SaveTokenRequest;
      expect(saved.accessToken, 'access-new');
      expect(saved.refreshToken, 'refresh-new');
    });

    test('a refused change keeps the stored session and says why', () async {
      final options = RequestOptions(path: '/api/v1/onboarding/role');
      when(() => remote.changeRole('nasabah')).thenThrow(DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: options,
          statusCode: 409,
          data: {
            'error': 'Peran tidak dapat diganti setelah pendaftaran berjalan.',
            'code': 'role_locked',
          },
        ),
      ));

      final result = await repo.changeRole(GoogleRegistrationRole.nasabah);

      final failure = result.swap().getOrElse(() => throw 'expected a failure');
      expect(failure.displayMessage,
          'Peran tidak dapat diganti setelah pendaftaran berjalan.');
      verifyNever(() => local.saveToken(any()));
    });

    test('saveToken stores both tokens as given', () async {
      when(() => local.saveToken(any())).thenAnswer((_) async {});

      final result = await repo.saveToken('access-x', 'refresh-x');

      expect(result.isRight(), isTrue);
      final saved = verify(() => local.saveToken(captureAny())).captured.single
          as SaveTokenRequest;
      expect(saved.accessToken, 'access-x');
      expect(saved.refreshToken, 'refresh-x');
      // Unconfirmed in, unconfirmed out: the role is untouched by this path.
      expect(saved.roleConfirmed, isFalse);
    });

    test('saveToken carries a stored confirmation into the new record',
        () async {
      when(() => local.readRoleConfirmed()).thenAnswer((_) async => true);
      when(() => local.saveToken(any())).thenAnswer((_) async {});

      await repo.saveToken('access-x', 'refresh-x');

      final saved = verify(() => local.saveToken(captureAny())).captured.single
          as SaveTokenRequest;
      expect(saved.roleConfirmed, isTrue);
    });

    test('a malformed 2xx body is a failure, not a crash', () async {
      // Same class of failure as loginWithGoogle's M1 case: a Dart Error from
      // parsing, which the `on Exception` guard does not catch.
      when(() => remote.changeRole('nasabah'))
          .thenThrow(ArgumentError('malformed 2xx body'));

      final result = await repo.changeRole(GoogleRegistrationRole.nasabah);

      expect(result.isLeft(), isTrue);
      verifyNever(() => local.saveToken(any()));
    });
  });

  group('discardRegistration', () {
    test('clears the persisted session after a successful delete', () async {
      when(() => remote.discardRegistration()).thenAnswer((_) async {});
      when(() => local.clearToken()).thenAnswer((_) async {});

      expect((await repo.discardRegistration()).isRight(), isTrue);
      verify(() => local.clearToken()).called(1);
    });

    test('surfaces an Error as a Left instead of throwing', () async {
      // The remote source may fail outside Dio's exception wrapping (a decode
      // Error on an unexpected reply shape) — an Error, not an Exception.
      when(() => remote.discardRegistration())
          .thenThrow(ArgumentError('unexpected reply shape'));
      when(() => local.clearToken()).thenAnswer((_) async {});

      final result = await repo.discardRegistration();

      expect(result.isLeft(), isTrue);
      // A refusal still ends the session in the notifier, so the token must
      // not survive to restore it on the next cold start.
      verify(() => local.clearToken()).called(1);
    });
  });
}
