import 'package:dio/dio.dart';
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
import 'multi_role_provider_test.dart' show account;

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
        const SaveTokenRequest(accessToken: '', refreshToken: ''),
      ));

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
            network.post('/api/v1/auth/select-role', data: {'role': 'nasabah'}))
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
