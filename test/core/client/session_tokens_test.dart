import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/client/network_utils.dart';
import 'package:pilah_mobile/core/client/session_tokens.dart';
import 'package:pilah_mobile/core/database/secure_database.dart';

class _Database extends Mock implements SecureDatabase {}

void main() {
  test('truncated session record is cleared and legacy tokens restore',
      () async {
    FlutterSecureStorage.setMockInitialValues({
      SessionTokens.key: '{"access_token":',
      'token': 'legacy-access',
      'refresh_token': 'legacy-refresh',
    });
    const database = SecureDatabaseImpl();
    final network = NetworkUtils(database);

    await network.init();

    expect(network.accessToken, 'legacy-access');
    expect(network.refreshToken, 'legacy-refresh');
    expect(await database.getString(SessionTokens.key), isNull);
    final restarted = NetworkUtils(database);
    await restarted.init();
    expect(restarted.accessToken, 'legacy-access');
    expect(restarted.refreshToken, 'legacy-refresh');
  });

  final malformed = {
    'array': '[]',
    'null': 'null',
    'string': '"record"',
    'numeric access token': '{"access_token":123,"refresh_token":"refresh"}',
    'array refresh token': '{"access_token":"access","refresh_token":[]}',
    'null access token': '{"access_token":null,"refresh_token":"refresh"}',
    'missing refresh token': '{"access_token":"access"}',
    'missing token pair': '{}',
    'invalid JSON': 'not-json',
  };
  for (final entry in malformed.entries) {
    for (final hasLegacy in [true, false]) {
      test('restore ${entry.key} with legacy tokens: $hasLegacy', () async {
        FlutterSecureStorage.setMockInitialValues({
          SessionTokens.key: entry.value,
          if (hasLegacy) ...{
            'token': 'legacy-access',
            'refresh_token': 'legacy-refresh',
          },
        });
        const database = SecureDatabaseImpl();
        final network = NetworkUtils(database);

        await network.init();

        expect(network.accessToken, hasLegacy ? 'legacy-access' : isEmpty);
        expect(network.refreshToken, hasLegacy ? 'legacy-refresh' : isEmpty);
        expect(await database.getString(SessionTokens.key), isNull);
      });
    }
  }

  test('valid canonical pair takes precedence over legacy tokens', () async {
    const record = '{"access_token":"current","refresh_token":"refresh"}';
    FlutterSecureStorage.setMockInitialValues({
      SessionTokens.key: record,
      'token': 'legacy-access',
      'refresh_token': 'legacy-refresh',
    });
    const database = SecureDatabaseImpl();
    final network = NetworkUtils(database);

    await network.init();

    expect(network.accessToken, 'current');
    expect(network.refreshToken, 'refresh');
    expect(await database.getString(SessionTokens.key), record);
  });

  test('storage read failures propagate without deleting or falling back',
      () async {
    final database = _Database();
    final failure = StateError('storage unavailable');
    when(() => database.getString(SessionTokens.key)).thenThrow(failure);

    await expectLater(NetworkUtils(database).init(), throwsA(same(failure)));

    verifyNever(() => database.delete(any()));
    verifyNever(() => database.getString('token'));
  });

  test('cleanup failures propagate instead of being treated as malformed JSON',
      () async {
    final database = _Database();
    final failure = StateError('delete unavailable');
    when(() => database.getString(SessionTokens.key))
        .thenAnswer((_) async => '{');
    when(() => database.delete(SessionTokens.key)).thenThrow(failure);

    await expectLater(NetworkUtils(database).init(), throwsA(same(failure)));

    verifyNever(() => database.getString('token'));
  });
}
