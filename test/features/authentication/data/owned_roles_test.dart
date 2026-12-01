import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/mapper/auth_mapper.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/responses/auth_response.dart';
import '../../../support/auth_data_support.dart';

void main() {
  test('missing and empty roles use the same legacy single-role contract', () {
    for (final payload in <Map<String, dynamic>>[
      {'role': 'pengelola'},
      {'role': 'pengelola', 'roles': <String>[]},
    ]) {
      final legacy = AuthMapper.mapMeResponseToDomain(payload);
      expect(legacy.roles, isEmpty);
      expect(legacy.ownedRoles, ['pengelola']);
      expect(legacy.hasValidAssignedRoles, isTrue);
    }
  });

  test(
      'invalid assigned roles and missing or unsupported active roles fail closed',
      () {
    for (final roles in <List<String>>[
      ['nasabah'],
      ['pengelola', 'pengelola'],
      ['pengelola', 'unknown'],
    ]) {
      final auth = AuthMapper.mapMeResponseToDomain({
        'role': 'pengelola',
        'roles': roles,
      });
      expect(auth.roles, roles);
      expect(auth.ownedRoles, roles);
      expect(auth.hasValidAssignedRoles, isFalse);
    }
    for (final payload in <Map<String, dynamic>>[
      {},
      {'role': 'unknown'}
    ]) {
      expect(AuthMapper.mapMeResponseToDomain(payload).hasValidAssignedRoles,
          isFalse);
    }
  });

  test('malformed login roles are rejected instead of filtering entries', () {
    final payload = authPayload();
    payload['user'] = <String, dynamic>{
      ...payload['user'] as Map<String, dynamic>,
      'roles': ['pengelola', 42],
    };
    expect(() => AuthResponse.fromJson(payload), throwsA(isA<TypeError>()));
  });

  test('login retains owned roles while old single-role payloads still work',
      () {
    final payload = authPayload();
    payload['user'] = <String, dynamic>{
      ...payload['user'] as Map<String, dynamic>,
      'roles': ['pengelola', 'nasabah'],
    };
    final auth = AuthMapper.mapResponseToDomain(AuthResponse.fromJson(payload));
    expect(auth.ownedRoles, ['pengelola', 'nasabah']);
    final legacy =
        AuthMapper.mapResponseToDomain(AuthResponse.fromJson(authPayload()));
    expect(legacy.ownedRoles, ['pengelola']);
  });

  test('session restore preserves both owned roles and the active role', () {
    final auth = AuthMapper.mapMeResponseToDomain({
      'id': 'u1',
      'role': 'nasabah',
      'roles': ['pengelola', 'nasabah'],
    });
    expect(auth.role, 'nasabah');
    expect(auth.ownedRoles, ['pengelola', 'nasabah']);
  });
}
