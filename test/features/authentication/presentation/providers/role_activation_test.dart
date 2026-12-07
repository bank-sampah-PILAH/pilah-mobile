import 'package:dio/dio.dart';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/client/network_service.dart';
import 'package:pilah_mobile/features/authentication/data/auth_repository_impl.dart';
import 'package:pilah_mobile/features/authentication/data/local/auth_local_data_sources.dart';
import 'package:pilah_mobile/features/authentication/data/remote/auth_remote_data_sources.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/request/save_token_request.dart';
import 'package:pilah_mobile/features/authentication/domain/authentication_interactor.dart';
import 'package:pilah_mobile/features/authentication/domain/use_cases/login_with_google_usecase.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import '../../../../support/auth_support.dart' show account;

class MockNetwork extends Mock implements NetworkService {}

class MockLocal extends Mock implements AuthLocalDataSources {}

class PendingNotifier extends AuthenticationNotifier {
  PendingNotifier(super.useCases, super.google);
  @override
  AuthenticationStates build() => RoleSelectionRequired(
        authEntity: account(roles: ['pengelola', 'nasabah']),
      );
}

void main() {
  setUpAll(() => registerFallbackValue(
        const SaveTokenRequest(
            accessToken: '', refreshToken: '', roleConfirmed: false),
      ));

  test('logout wins over an activation response that arrives later', () async {
    final network = MockNetwork();
    final local = MockLocal();
    final repo = AuthRepositoryImpl(AuthRemoteDataSourceImpl(network), local);
    final container = ProviderContainer(overrides: [
      authenticationProvider.overrideWith(() => PendingNotifier(
          AuthenticationInteractor(repo), LoginWithGoogleUseCase(repo))),
    ]);
    addTearDown(container.dispose);
    final response = Completer<Response>();
    when(() =>
            network.post('/api/v1/auth/switch-role', data: {'role': 'nasabah'}))
        .thenAnswer((_) => response.future);
    when(() => local.readRefreshToken()).thenAnswer((_) async => null);
    when(() => local.clearToken()).thenAnswer((_) async {});
    when(() => local.saveToken(any())).thenAnswer((_) async {});
    final notifier = container.read(authenticationProvider.notifier);
    final pending = notifier.selectRole('nasabah');
    await notifier.logout();
    response.complete(Response(requestOptions: RequestOptions(), data: {
      'access_token': 'late-access',
      'refresh_token': 'late-refresh',
      'user': {
        'id': 'u1',
        'role': 'nasabah',
        'roles': ['pengelola', 'nasabah']
      },
      'next_step': 'nasabah_dashboard',
    }));
    await pending;
    expect(container.read(authenticationProvider), isA<Unauthenticated>());
    verifyNever(() => local.saveToken(any()));
  });

  test(
      'activates Nasabah and stores both returned tokens before entering the app',
      () async {
    final network = MockNetwork();
    final local = MockLocal();
    final repo = AuthRepositoryImpl(AuthRemoteDataSourceImpl(network), local);
    final container = ProviderContainer(overrides: [
      authenticationProvider.overrideWith(() => PendingNotifier(
          AuthenticationInteractor(repo), LoginWithGoogleUseCase(repo))),
    ]);
    addTearDown(container.dispose);
    when(() =>
            network.post('/api/v1/auth/switch-role', data: {'role': 'nasabah'}))
        .thenAnswer(
            (_) async => Response(requestOptions: RequestOptions(), data: {
                  'access_token': 'nasabah-access',
                  'refresh_token': 'nasabah-refresh',
                  'user': {
                    'id': 'u1',
                    'name': 'Ayu',
                    'email': 'ayu@example.test',
                    'role': 'nasabah',
                    'roles': ['pengelola', 'nasabah']
                  },
                  'next_step': 'nasabah_dashboard',
                }));
    when(() => local.saveToken(any())).thenAnswer((_) async {});

    await container.read(authenticationProvider.notifier).selectRole('nasabah');

    final state = container.read(authenticationProvider);
    expect(state, isA<Authenticated>());
    final auth = (state as Authenticated).authEntity;
    expect(auth.role, 'nasabah');
    expect(auth.nextStep, 'nasabah_dashboard');
    expect(auth.roles, ['pengelola', 'nasabah']);
    final saved = verify(() => local.saveToken(captureAny())).captured.single
        as SaveTokenRequest;
    expect(saved.accessToken, 'nasabah-access');
    expect(saved.refreshToken, 'nasabah-refresh');
  });
}
