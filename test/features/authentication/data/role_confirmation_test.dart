import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/client/network_utils.dart';
import 'package:pilah_mobile/core/client/session_tokens.dart';
import 'package:pilah_mobile/core/constants/app_key.dart';
import 'package:pilah_mobile/core/database/secure_database.dart';
import 'package:pilah_mobile/features/authentication/data/local/auth_local_data_sources.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/request/save_token_request.dart';
import 'package:pilah_mobile/features/authentication/data/role_session_store.dart';

class _Database extends Mock implements SecureDatabase {}

/// Fix 1 of the role-switch clarity work. A dual-role user was asked to pick a
/// role again on every browser refresh, because the restore could not tell a
/// role the user chose from the primary role a login defaults to. The stored
/// session now records which it is.
///
/// The flag rides in the same keystore record as the token pair, so it can
/// never outlive the tokens it describes or be paired with another role's.
void main() {
  late _Database db;
  late Map<String, String> disk;

  setUp(() {
    db = _Database();
    disk = <String, String>{};
    when(() => db.write(key: any(named: 'key'), value: any(named: 'value')))
        .thenAnswer((call) async {
      disk[call.namedArguments[#key] as String] =
          call.namedArguments[#value] as String;
    });
    when(() => db.getString(any()))
        .thenAnswer((call) async => disk[call.positionalArguments.single]);
    when(() => db.delete(any())).thenAnswer((call) async {
      disk.remove(call.positionalArguments.single);
    });
  });

  group('SessionTokens', () {
    test('reads back a confirmed session', () async {
      disk[SessionTokens.key] =
          SessionTokens.record('a', 'r', roleConfirmed: true);
      final tokens = await SessionTokens.read(db);
      expect(tokens.access, 'a');
      expect(tokens.refresh, 'r');
      expect(tokens.roleConfirmed, isTrue);
    });

    test('an unconfirmed session reads back as unconfirmed', () async {
      disk[SessionTokens.key] =
          SessionTokens.record('a', 'r', roleConfirmed: false);
      expect((await SessionTokens.read(db)).roleConfirmed, isFalse);
    });

    /// A record written before this change has no flag. It must read as
    /// unconfirmed: its role may be the login default, and treating it as a
    /// choice would land an upgrading user in a role they never picked.
    test('a record without the field is not a confirmation', () async {
      disk[SessionTokens.key] =
          jsonEncode({'access_token': 'a', 'refresh_token': 'r'});
      final tokens = await SessionTokens.read(db);
      expect(tokens.access, 'a');
      expect(tokens.roleConfirmed, isFalse);
    });

    test('a non-boolean flag is not a confirmation', () async {
      disk[SessionTokens.key] = jsonEncode(
          {'access_token': 'a', 'refresh_token': 'r', 'role_confirmed': 'yes'});
      expect((await SessionTokens.read(db)).roleConfirmed, isFalse);
    });

    test('legacy single-key tokens are not a confirmation', () async {
      disk[AppKey.token] = 'a';
      disk[AppKey.refreshToken] = 'r';
      final tokens = await SessionTokens.read(db);
      expect(tokens.access, 'a');
      expect(tokens.roleConfirmed, isFalse);
    });
  });

  group('the local data source', () {
    test('a login is stored without a confirmation', () async {
      final local = AuthLocalDataSourcesImpl(db, NetworkUtils(db));
      await local.saveToken(
          const SaveTokenRequest(accessToken: 'a', refreshToken: 'r'));
      expect(await local.readRoleConfirmed(), isFalse);
      expect(await local.readAccessToken(), 'a');
    });

    test('an answered picker is stored as a confirmation', () async {
      final local = AuthLocalDataSourcesImpl(db, NetworkUtils(db));
      await local.saveToken(const SaveTokenRequest(
          accessToken: 'a', refreshToken: 'r', roleConfirmed: true));
      expect(await local.readRoleConfirmed(), isTrue);
    });

    test('a later login clears an earlier confirmation', () async {
      final local = AuthLocalDataSourcesImpl(db, NetworkUtils(db));
      await local.saveToken(const SaveTokenRequest(
          accessToken: 'a', refreshToken: 'r', roleConfirmed: true));
      await local.saveToken(
          const SaveTokenRequest(accessToken: 'b', refreshToken: 's'));
      expect(await local.readRoleConfirmed(), isFalse);
    });

    test('signing out takes the confirmation with the tokens', () async {
      final local = AuthLocalDataSourcesImpl(db, NetworkUtils(db));
      await local.saveToken(const SaveTokenRequest(
          accessToken: 'a', refreshToken: 'r', roleConfirmed: true));
      await local.clearToken();
      expect(await local.readRoleConfirmed(), isFalse);
      expect(await local.readAccessToken(), isNull);
    });
  });

  /// An in-app switch is always a deliberate choice, so the store needs no
  /// argument for it.
  test('a switched session is always confirmed', () async {
    final network = NetworkUtils(db);
    await network.setToken(accessToken: 'old', refreshToken: 'old-refresh');
    await RoleSessionStore(db, network).save('new', 'new-refresh');
    final tokens = await SessionTokens.read(db);
    expect(tokens.access, 'new');
    expect(tokens.roleConfirmed, isTrue);
  });
}
