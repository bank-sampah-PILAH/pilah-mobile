import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/client/network_service.dart';
import 'package:pilah_mobile/core/client/network_utils.dart';
import 'package:pilah_mobile/core/client/session_tokens.dart';
import 'package:pilah_mobile/core/constants/app_key.dart';
import 'package:pilah_mobile/core/database/secure_database.dart';
import 'package:pilah_mobile/features/authentication/data/auth_repository_impl.dart';
import 'package:pilah_mobile/features/authentication/data/local/auth_local_data_sources.dart';
import 'package:pilah_mobile/features/authentication/data/remote/auth_remote_data_sources.dart';
import 'package:pilah_mobile/features/authentication/data/remote/model/request/save_token_request.dart';
import 'package:pilah_mobile/features/authentication/data/role_session_store.dart';
import 'package:pilah_mobile/features/authentication/domain/authentication_interactor.dart';
import 'package:pilah_mobile/features/authentication/domain/use_cases/login_with_google_usecase.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';

class _Database extends Mock implements SecureDatabase {}

class _Network extends Mock implements NetworkService {}

/// `saveToken` is a local-only path, so the remote side is never called.
class _UnusedRemote extends Mock implements AuthRemoteDataSources {}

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
      await local.saveToken(const SaveTokenRequest(
          accessToken: 'a', refreshToken: 'r', roleConfirmed: false));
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
      await local.saveToken(const SaveTokenRequest(
          accessToken: 'b', refreshToken: 's', roleConfirmed: false));
      expect(await local.readRoleConfirmed(), isFalse);
    });

    /// `saveToken` replaces the tokens of a session that already exists and
    /// never changes the active role, so it has to carry the answer over. It
    /// used to build its request without the flag, which defaulted it to
    /// false: a refreshed token would have downgraded a confirmed session and
    /// re-opened "Masuk sebagai" on the next restore. The flag is a required
    /// parameter now, so that mistake cannot be made silently again.
    test('refreshing the tokens keeps an earlier confirmation', () async {
      final local = AuthLocalDataSourcesImpl(db, NetworkUtils(db));
      await local.saveToken(const SaveTokenRequest(
          accessToken: 'a', refreshToken: 'r', roleConfirmed: true));
      final repository = AuthRepositoryImpl(_UnusedRemote(), local);

      final result = await repository.saveToken('fresh', 'fresh-refresh');

      expect(result.isRight(), isTrue);
      expect(await local.readRoleConfirmed(), isTrue);
      expect(await local.readAccessToken(), 'fresh');
    });

    test('refreshing the tokens keeps an unconfirmed session unconfirmed',
        () async {
      final local = AuthLocalDataSourcesImpl(db, NetworkUtils(db));
      await local.saveToken(const SaveTokenRequest(
          accessToken: 'a', refreshToken: 'r', roleConfirmed: false));
      final repository = AuthRepositoryImpl(_UnusedRemote(), local);

      await repository.saveToken('fresh', 'fresh-refresh');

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

  /// The gap this closes: a role gained *after* login. `reloadOwnedRoles`
  /// refreshes the user over the network (`GET /auth/me`) and never rewrites
  /// the keystore record, so a session stored while the account had one role
  /// kept `role_confirmed: false` forever. Once a second role arrived --
  /// through a membership, an invitation, or registering a bank -- the next
  /// restore saw two roles with no confirmation and opened "Masuk sebagai" to
  /// someone who had never been offered a choice. Most of our dual-role
  /// accounts are built this way.
  ///
  /// These run the real repository, interactor, and notifier over a mocked
  /// network and keystore, because the bug lived in the seam between them: the
  /// record written at login is read back by a restore that happens later.
  group('a role gained after login', () {
    late _Network network;
    late ProviderContainer container;
    late AuthenticationNotifier notifier;

    Map<String, dynamic> session(List<String> roles) => {
          'access_token': 'access',
          'refresh_token': 'refresh',
          'user': {
            'id': 'u1',
            'name': 'Ayu',
            'email': 'ayu@example.test',
            'role': roles.first,
            'roles': roles,
          },
        };

    setUp(() {
      network = _Network();
      final local = AuthLocalDataSourcesImpl(db, NetworkUtils(db));
      final repo = AuthRepositoryImpl(AuthRemoteDataSourceImpl(network), local);
      container = ProviderContainer(overrides: [
        authenticationProvider.overrideWith(() => AuthenticationNotifier(
            AuthenticationInteractor(repo), LoginWithGoogleUseCase(repo))),
      ]);
      addTearDown(container.dispose);
      notifier = container.read(authenticationProvider.notifier);
    });

    void answerLogin(List<String> roles) {
      when(() => network.post('/api/v1/auth/login', data: any(named: 'data')))
          .thenAnswer((_) async =>
              Response(requestOptions: RequestOptions(), data: session(roles)));
    }

    void answerMe(List<String> roles) {
      when(() => network.get('/api/v1/auth/me')).thenAnswer(
          (_) async => Response(requestOptions: RequestOptions(), data: {
                'id': 'u1',
                'nama': 'Ayu',
                'email': 'ayu@example.test',
                'role': roles.first,
                'roles': roles,
              }));
    }

    test('a single-role login records its role as chosen', () async {
      answerLogin(['pengelola']);
      await notifier.postLogin('ayu@example.test', 'secret');
      expect(container.read(authenticationProvider), isA<Authenticated>());
      expect((await SessionTokens.read(db)).roleConfirmed, isTrue);
    });

    test('a second role does not send the next refresh to the picker',
        () async {
      answerLogin(['pengelola']);
      await notifier.postLogin('ayu@example.test', 'secret');

      // The membership is approved: /auth/me now reports both roles, while the
      // stored session still holds the one the login issued.
      answerMe(['pengelola', 'nasabah']);
      await notifier.checkSession();

      expect(
          container.read(authenticationProvider),
          isA<Authenticated>()
              .having((s) => s.authEntity.role, 'active role', 'pengelola'));
    });

    /// The other half of the rule. A login that *did* have a choice to offer
    /// must still be gated, so closing the tab on the picker cannot leave the
    /// user in the primary role the backend defaulted to.
    test('a dual-role login still meets the picker on the next refresh',
        () async {
      answerLogin(['pengelola', 'nasabah']);
      await notifier.postLogin('ayu@example.test', 'secret');
      expect(
          container.read(authenticationProvider), isA<RoleSelectionRequired>());
      expect((await SessionTokens.read(db)).roleConfirmed, isFalse);

      answerMe(['pengelola', 'nasabah']);
      await notifier.checkSession();

      expect(
          container.read(authenticationProvider), isA<RoleSelectionRequired>());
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
