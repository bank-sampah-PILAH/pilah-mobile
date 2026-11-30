import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/client/network_utils.dart';
import 'package:pilah_mobile/core/client/session_tokens.dart';
import 'package:pilah_mobile/core/database/secure_database.dart';

class _Database extends Mock implements SecureDatabase {}

void main() {
  test('corrupt canonical session clears stale legacy tokens across restarts',
      () async {
    FlutterSecureStorage.setMockInitialValues({
      SessionTokens.key: '{"access_token":',
      'token': 'legacy-access',
      'refresh_token': 'legacy-refresh',
    });
    const database = SecureDatabaseImpl();
    final network = NetworkUtils(database);

    await network.init();

    expect(network.accessToken, isEmpty);
    expect(network.refreshToken, isEmpty);
    expect(await database.getString(SessionTokens.key), isNull);
    expect(await database.getString('token'), isNull);
    expect(await database.getString('refresh_token'), isNull);
    final restarted = NetworkUtils(database);
    await restarted.init();
    expect(restarted.accessToken, isEmpty);
    expect(restarted.refreshToken, isEmpty);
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

        expect(network.accessToken, isEmpty);
        expect(network.refreshToken, isEmpty);
        expect(await database.getString(SessionTokens.key), isNull);
      });
    }
  }

  test('unmigrated legacy-only sessions still restore', () async {
    FlutterSecureStorage.setMockInitialValues({
      'token': 'legacy-access',
      'refresh_token': 'legacy-refresh',
    });
    final network = NetworkUtils(const SecureDatabaseImpl());
    await network.init();
    expect(network.accessToken, 'legacy-access');
    expect(network.refreshToken, 'legacy-refresh');
  });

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
    when(() => database.delete(any())).thenAnswer((_) async {});
    when(() => database.delete(SessionTokens.key)).thenThrow(failure);

    await expectLater(NetworkUtils(database).init(), throwsA(same(failure)));

    verifyNever(() => database.getString('token'));
  });

  test('failed legacy cleanup keeps the corrupt canonical record as a barrier',
      () async {
    final database = _Database();
    final failure = StateError('legacy cleanup unavailable');
    when(() => database.getString(SessionTokens.key))
        .thenAnswer((_) async => '{');
    when(() => database.delete('token')).thenThrow(failure);

    await expectLater(NetworkUtils(database).init(), throwsA(same(failure)));

    verifyNever(() => database.delete(SessionTokens.key));
    verifyNever(() => database.getString('token'));
  });
}
