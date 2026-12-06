import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/authentication/application/role_gain.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';

import '../../../support/auth_support.dart';

AuthEntity _account(List<String> roles, {String active = 'nasabah'}) =>
    AuthEntity(
      id: 'u1',
      name: 'Siti',
      email: 'siti@example.test',
      photoUrl: '',
      token: 't',
      role: active,
      roles: roles,
      nextStep: 'nasabah_dashboard',
    );

void main() {
  late TestAuthenticationNotifier auth;
  late ProviderContainer container;

  void signIn(AuthenticationStates state) {
    auth = TestAuthenticationNotifier(initialState: state);
    container = ProviderContainer(
      overrides: [authenticationProvider.overrideWith(() => auth)],
    );
    addTearDown(container.dispose);
    // Build the notifier so the test can change its state.
    container.read(authenticationProvider);
  }

  group('reloadOwnedRoles', () {
    test('reports the role the reload added', () async {
      signIn(Authenticated(authEntity: _account(['nasabah'])));
      auth.onRefreshUser = () => auth.setStateForTest(Authenticated(
            authEntity: _account(['nasabah', 'pengelola']),
          ));

      final gained = await reloadOwnedRoles(container);

      expect(auth.calls, ['refreshUser']);
      expect(gained, ['pengelola']);
    });

    test('reports nothing when the reload brought no new role', () async {
      signIn(Authenticated(authEntity: _account(['nasabah'])));

      expect(await reloadOwnedRoles(container), isEmpty);
      expect(auth.calls, ['refreshUser']);
    });

    test('does not call a role that was already owned new', () async {
      signIn(Authenticated(
        authEntity: _account(['nasabah', 'pengelola']),
      ));
      auth.onRefreshUser = () => auth.setStateForTest(Authenticated(
            authEntity: _account(['pengelola', 'nasabah']),
          ));

      expect(await reloadOwnedRoles(container), isEmpty);
    });

    test('reports nothing when no one is signed in', () async {
      signIn(Unauthenticated());

      expect(await reloadOwnedRoles(container), isEmpty);
    });

    test('reads a role-less session as owning only its active role', () async {
      // `ownedRoles` falls back to the active role while `roles` is empty, so
      // a server that starts listing the roles reports the other one.
      signIn(Authenticated(authEntity: _account(const [])));
      auth.onRefreshUser = () => auth.setStateForTest(Authenticated(
            authEntity: _account(['nasabah', 'pengelola']),
          ));

      expect(await reloadOwnedRoles(container), ['pengelola']);
    });
  });

  group('roleGainMessage', () {
    test('names the new role the way the profile does', () {
      expect(
        roleGainMessage(['pengelola']),
        'Akunmu kini punya role tambahan: Pengurus.',
      );
      expect(
        roleGainMessage(['nasabah']),
        'Akunmu kini punya role tambahan: Nasabah.',
      );
    });

    test('lists every role gained and appends what the flow adds', () {
      expect(
        roleGainMessage(['nasabah', 'pengelola'],
            detail: 'Pengajuanmu menunggu persetujuan.'),
        'Akunmu kini punya role tambahan: Nasabah, Pengurus. '
        'Pengajuanmu menunggu persetujuan.',
      );
    });
  });

  test('roleLabel falls back to the wire value for a role it does not know',
      () {
    expect(roleLabel('pengelola'), 'Pengurus');
    expect(roleLabel('nasabah'), 'Nasabah');
    expect(roleLabel('superadmin'), 'superadmin');
  });
}
