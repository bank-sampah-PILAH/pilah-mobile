import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/client/network_service.dart';
import 'package:pilah_mobile/features/authentication/data/remote/auth_remote_data_sources.dart';

class _MockNetworkService extends Mock implements NetworkService {}

void main() {
  test('role selection uses the PIL-540 switch-role API and maps its session',
      () async {
    final network = _MockNetworkService();
    when(() => network.post(any(), data: any(named: 'data')))
        .thenAnswer((_) async => Response<Map<String, dynamic>>(
              requestOptions: RequestOptions(path: '/api/v1/auth/switch-role'),
              data: {
                'access_token': 'selected-access',
                'refresh_token': 'selected-refresh',
                'next_step': 'nasabah_dashboard',
                'user': {
                  'id': 'user-1',
                  'nama': 'Ayu',
                  'email': 'ayu@example.test',
                  'role': 'nasabah',
                  'roles': ['pengelola', 'nasabah'],
                },
              },
            ));

    final selected =
        await AuthRemoteDataSourceImpl(network).selectRole('nasabah');

    expect(selected.accessToken, 'selected-access');
    expect(selected.refreshToken, 'selected-refresh');
    expect(selected.nextStep, 'nasabah_dashboard');
    expect(selected.user.role, 'nasabah');
    expect(selected.user.roles, ['pengelola', 'nasabah']);
    verify(() =>
            network.post('/api/v1/auth/switch-role', data: {'role': 'nasabah'}))
        .called(1);
  });

  test('a role change PATCHes onboarding/role and returns the session body',
      () async {
    final network = _MockNetworkService();
    final session = <String, dynamic>{
      'access_token': 'access-new',
      'next_step': 'complete_profile',
    };
    when(() => network.patch(
          '/api/v1/onboarding/role',
          data: {'role': 'nasabah'},
        )).thenAnswer((_) async => Response<Map<String, dynamic>>(
          requestOptions: RequestOptions(path: '/api/v1/onboarding/role'),
          data: session,
        ));

    final body = await AuthRemoteDataSourceImpl(network).changeRole('nasabah');

    expect(body, session);
  });

  test('restoring a session GETs auth/me and maps the user', () async {
    final network = _MockNetworkService();
    when(() => network.get('/api/v1/auth/me')).thenAnswer(
      (_) async => Response<Map<String, dynamic>>(
        requestOptions: RequestOptions(path: '/api/v1/auth/me'),
        data: {
          'id': 'user-1',
          'nama': 'Ayu',
          'email': 'ayu@example.com',
          'role': 'nasabah',
          'state': 'complete_profile',
        },
      ),
    );

    final auth = await AuthRemoteDataSourceImpl(network).getMe();

    expect(auth.email, 'ayu@example.com');
    expect(auth.role, 'nasabah');
  });
}
