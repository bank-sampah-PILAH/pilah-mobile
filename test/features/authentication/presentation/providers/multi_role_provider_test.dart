import '../../../../support/auth_support.dart' show account;
import 'package:dartz/dartz.dart';
import 'dart:async';
import 'package:pilah_mobile/core/client/network_exception.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/domain/use_cases/authentication_use_cases.dart';
import 'package:pilah_mobile/features/authentication/domain/use_cases/login_with_google_usecase.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';

class MockUseCases extends Mock implements AuthenticationUseCases {}

class MockGoogle extends Mock implements LoginWithGoogleUseCase {}

void main() {
  late MockUseCases useCases;
  late MockGoogle google;
  late ProviderContainer container;
  late AuthenticationNotifier notifier;

  setUp(() {
    useCases = MockUseCases();
    google = MockGoogle();
    container = ProviderContainer(overrides: [
      authenticationProvider
          .overrideWith(() => AuthenticationNotifier(useCases, google)),
    ]);
    notifier = container.read(authenticationProvider.notifier);
  });
  tearDown(() => container.dispose());

  test('multi-role password login waits for a role before authenticating',
      () async {
    final auth = account(roles: ['pengelola', 'nasabah']);
    when(() => useCases.postLogin('ayu@example.test', 'secret'))
        .thenAnswer((_) async => Right(auth));
    await notifier.postLogin('ayu@example.test', 'secret');
    expect(
        container.read(authenticationProvider),
        isA<RoleSelectionRequired>()
            .having((s) => s.authEntity, 'account', same(auth)));
  });

  test('invalid assigned-role data cannot enter the app', () async {
    for (final roles in <List<String>>[
      ['unknown'],
      ['pengelola', 'unknown']
    ]) {
      when(() => useCases.postLogin('ayu@example.test', 'secret'))
          .thenAnswer((_) async => Right(account(roles: roles)));
      await notifier.postLogin('ayu@example.test', 'secret');
      expect(
          container.read(authenticationProvider), isA<AuthenticationFailure>(),
          reason: 'Invalid role list: $roles');
    }
  });

  test('does not submit the same role twice while activation is pending',
      () async {
    final auth = account(roles: ['pengelola', 'nasabah']);
    when(() => useCases.postLogin('ayu@example.test', 'secret'))
        .thenAnswer((_) async => Right(auth));
    await notifier.postLogin('ayu@example.test', 'secret');
    final response = Completer<Either<NetworkException, AuthEntity>>();
    when(() => useCases.selectRole('nasabah'))
        .thenAnswer((_) => response.future);
    final first = notifier.selectRole('nasabah');
    final second = notifier.selectRole('nasabah');
    expect(
        container.read(authenticationProvider),
        isA<RoleSelectionRequired>()
            .having((s) => s.isSubmitting, 'busy', isTrue));
    response.complete(Right(account(role: 'nasabah', roles: auth.roles)));
    await Future.wait([first, second]);
    verify(() => useCases.selectRole('nasabah')).called(1);
  });

  test('cannot activate a role that was not offered to the account', () async {
    when(() => useCases.postLogin('ayu@example.test', 'secret')).thenAnswer(
        (_) async => Right(account(roles: ['pengelola', 'nasabah'])));
    await notifier.postLogin('ayu@example.test', 'secret');
    when(() => useCases.selectRole('superadmin')).thenAnswer(
        (_) async => Left(GeneralException(message: 'Peran tidak diberikan.')));
    await notifier.selectRole('superadmin');
    verifyNever(() => useCases.selectRole(any()));
    expect(
        container.read(authenticationProvider), isA<RoleSelectionRequired>());
  });

  test('single-role and legacy accounts still enter directly', () async {
    for (final auth in [
      account(roles: ['pengelola']),
      account(roles: []),
      account()
    ]) {
      when(() => useCases.postLogin('ayu@example.test', 'secret'))
          .thenAnswer((_) async => Right(auth));
      await notifier.postLogin('ayu@example.test', 'secret');
      expect(
          container.read(authenticationProvider),
          isA<Authenticated>()
              .having((s) => s.authEntity.role, 'role', 'pengelola'));
    }
  });

  test('Google login gates a multi-role account too', () async {
    final auth = account(roles: ['pengelola', 'nasabah']);
    when(() => google.execute('google-token'))
        .thenAnswer((_) async => Right(GoogleSession(auth)));
    await notifier.loginWithGoogle('google-token');
    expect(
        container.read(authenticationProvider), isA<RoleSelectionRequired>());
  });

  /// A restore is not a login. The stored token carries whichever role the
  /// picker or a switch committed, so re-asking threw a dual-role user back to
  /// the picker on every browser refresh; what it must still not trust is the
  /// primary role a login defaulted to.
  group('session restore', () {
    setUp(() {
      when(() => useCases.hasSession()).thenAnswer((_) async => true);
    });

    test('resumes a role the user confirmed, without asking again', () async {
      final auth = account(roles: ['pengelola', 'nasabah']);
      when(() => useCases.getMe()).thenAnswer((_) async => Right(auth));
      when(() => useCases.isActiveRoleConfirmed())
          .thenAnswer((_) async => true);
      await notifier.checkSession();
      expect(
          container.read(authenticationProvider),
          isA<Authenticated>()
              .having((s) => s.authEntity.role, 'role', 'pengelola'));
    });

    test('still gates a role the account never chose', () async {
      final auth = account(roles: ['pengelola', 'nasabah']);
      when(() => useCases.getMe()).thenAnswer((_) async => Right(auth));
      when(() => useCases.isActiveRoleConfirmed())
          .thenAnswer((_) async => false);
      await notifier.checkSession();
      expect(
          container.read(authenticationProvider), isA<RoleSelectionRequired>());
    });

    test('a single-role account never consults the flag', () async {
      when(() => useCases.getMe())
          .thenAnswer((_) async => Right(account(roles: ['pengelola'])));
      await notifier.checkSession();
      expect(container.read(authenticationProvider), isA<Authenticated>());
      verifyNever(() => useCases.isActiveRoleConfirmed());
    });

    test('an invalid role set fails the restore rather than gating it',
        () async {
      when(() => useCases.getMe()).thenAnswer(
          (_) async => Right(account(role: 'nasabah', roles: ['pengelola'])));
      await notifier.checkSession();
      expect(
          container.read(authenticationProvider), isA<AuthenticationFailure>());
    });
  });

  test('an earlier user refresh cannot bypass a new role selection', () async {
    when(() => useCases.postLogin('ayu@example.test', 'secret'))
        .thenAnswer((_) async => Right(account()));
    await notifier.postLogin('ayu@example.test', 'secret');
    final response = Completer<Either<NetworkException, AuthEntity>>();
    when(() => useCases.getMe()).thenAnswer((_) => response.future);
    final refresh = notifier.refreshUser();
    when(() => useCases.postLogin('ayu@example.test', 'secret')).thenAnswer(
        (_) async => Right(account(roles: ['pengelola', 'nasabah'])));
    await notifier.postLogin('ayu@example.test', 'secret');
    response.complete(Right(account()));
    await refresh;
    expect(
        container.read(authenticationProvider), isA<RoleSelectionRequired>());
  });

  test('an earlier refresh cannot undo a published in-app role switch',
      () async {
    when(() => useCases.postLogin('ayu@example.test', 'secret'))
        .thenAnswer((_) async => Right(account()));
    await notifier.postLogin('ayu@example.test', 'secret');
    final response = Completer<Either<NetworkException, AuthEntity>>();
    when(() => useCases.getMe()).thenAnswer((_) => response.future);
    final refresh = notifier.refreshUser();

    notifier.applyRoleSession(
        account(role: 'nasabah', roles: ['pengelola', 'nasabah']));
    response.complete(Right(account()));
    await refresh;

    expect(
        container.read(authenticationProvider),
        isA<Authenticated>()
            .having((s) => s.authEntity.role, 'role', 'nasabah'));
  });

  test('changing active role on the same account resets session-scoped data',
      () async {
    when(() => useCases.postLogin('ayu@example.test', 'secret'))
        .thenAnswer((_) async => Right(account()));
    await notifier.postLogin('ayu@example.test', 'secret');
    when(() => useCases.postLogin('ayu@example.test', 'secret')).thenAnswer(
        (_) async => Right(account(roles: ['pengelola', 'nasabah'])));
    await notifier.postLogin('ayu@example.test', 'secret');
    when(() => useCases.selectRole('nasabah')).thenAnswer((_) async =>
        Right(account(role: 'nasabah', roles: ['pengelola', 'nasabah'])));
    final states = <AuthenticationStates>[];
    final subscription =
        container.listen(authenticationProvider, (_, next) => states.add(next));
    await notifier.selectRole('nasabah');
    subscription.close();
    expect(states, contains(isA<Unauthenticated>()));
    expect(
        states.last,
        isA<Authenticated>()
            .having((s) => s.authEntity.role, 'active role', 'nasabah'));
  });
}
