import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/mapper/auth_mapper.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/responses/auth_response.dart';

void main() {
  test('retains assigned roles from login and session restore', () {
    final user = <String, dynamic>{
      'id': 'u1',
      'role': 'pengelola',
      'roles': ['pengelola', 'nasabah'],
    };
    final login = AuthMapper.mapResponseToDomain(AuthResponse.fromJson({
      'access_token': 'access',
      'refresh_token': 'refresh',
      'user': user,
    }));
    expect(login.roles, ['pengelola', 'nasabah']);
    expect(
        AuthMapper.mapMeResponseToDomain(user).roles, ['pengelola', 'nasabah']);
  });

  test('rejects non-string session roles inside the mapping error boundary',
      () {
    expect(
        () => AuthMapper.mapMeResponseToDomain({
              'id': 'u1',
              'role': 'pengelola',
              'roles': ['pengelola', 42],
            }),
        throwsA(isA<TypeError>()));
  });
}
