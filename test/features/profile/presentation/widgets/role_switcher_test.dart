import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/role_switch_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'dart:async';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/authentication/application/role_switch_coordinator.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/role_switcher.dart';
import '../../../../support/auth_support.dart';

void main() {
  testWidgets('unowned targets never render a switch button', (tester) async {
    final cases = [
      ('pengelola', ['pengelola', 'superadmin']),
      ('nasabah', ['nasabah', 'superadmin']),
      ('pengelola', ['pengelola', 'pengelola']),
      ('pengelola', ['pengelola']),
      ('superadmin', ['pengelola', 'nasabah', 'superadmin']),
    ];
    for (final (role, roles) in cases) {
      final auth = AuthEntity(
          name: '',
          email: '',
          photoUrl: '',
          token: 'old',
          role: role,
          roles: roles);
      await tester.pumpWidget(ProviderScope(
          overrides: [
            authenticationProvider.overrideWith(
                () => authNotifierIn(Authenticated(authEntity: auth))),
            roleSwitchProvider
                .overrideWith((_) => throw StateError('must not subscribe')),
          ],
          child: const MaterialApp(
              home: Scaffold(body: ConnectedRoleSwitcher()))));
      expect(find.byType(AppButton), findsNothing, reason: '$roles');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('standalone switcher also rejects an unowned target',
      (tester) async {
    const auth = AuthEntity(
        name: '',
        email: '',
        photoUrl: '',
        token: 'old',
        role: 'pengelola',
        roles: ['pengelola', 'superadmin']);
    final coordinator = RoleSwitchCoordinator(
      readSession: () => auth,
      requestRole: (_) => throw StateError('must not request an unowned role'),
      persistSession: (_, __) async {},
      resetRoleState: () {},
      publishSession: (_) {},
    );
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: RoleSwitcher(auth: auth, coordinator: coordinator))));
    expect(find.byType(AppButton), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    coordinator.dispose();
  });

  testWidgets('pending switch disables actions and failed switch offers retry',
      (tester) async {
    final semantics = tester.ensureSemantics();
    const auth = AuthEntity(
        id: 'u1',
        name: '',
        email: '',
        photoUrl: '',
        token: 'old',
        role: 'pengelola',
        roles: ['pengelola', 'nasabah']);
    final pending = Completer<RoleSwitchSession>();
    final coordinator = RoleSwitchCoordinator(
      readSession: () => auth,
      requestRole: (_) => pending.future,
      persistSession: (_, __) async {},
      resetRoleState: () {},
      publishSession: (_) => fail('failed switch must not publish'),
    );
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: RoleSwitcher(auth: auth, coordinator: coordinator))));
    await tester.tap(find.text('Ganti ke Nasabah'));
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('Ganti ke Nasabah')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<AppButton>(find.byType(AppButton)).onPressed, isNull);
    pending.completeError(StateError('connection lost'));
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('Role sebelumnya tetap aktif'), findsNothing);
    expect(
        tester.widget<AppButton>(find.byType(AppButton)).onPressed, isNotNull);
    expect(find.text('Ganti ke Nasabah'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    semantics.dispose();
    coordinator.dispose();
  });

  testWidgets('the switch names the active role and moves to the other one',
      (tester) async {
    for (final (role, owned) in const [
      ('pengelola', ['pengelola', 'nasabah']),
      ('nasabah', ['pengelola', 'nasabah']),
      ('pengelola', ['superadmin', 'pengelola', 'nasabah']),
      ('nasabah', ['superadmin', 'pengelola', 'nasabah']),
    ]) {
      final auth = AuthEntity(
          id: 'u1',
          name: 'Siti',
          email: '',
          photoUrl: '',
          token: 'old',
          role: role,
          roles: owned);
      final target = role == 'nasabah' ? 'pengelola' : 'nasabah';
      var requested = '';
      final coordinator = RoleSwitchCoordinator(
        readSession: () => auth,
        requestRole: (value) async {
          requested = value;
          return RoleSwitchSession(
              AuthEntity(
                  id: 'u1',
                  name: 'Siti',
                  email: '',
                  photoUrl: '',
                  token: 'new',
                  role: value,
                  nextStep:
                      value == 'nasabah' ? 'nasabah_dashboard' : 'dashboard'),
              'refresh');
        },
        persistSession: (_, __) async {},
        resetRoleState: () {},
        publishSession: (_) {},
      );
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: RoleSwitcher(auth: auth, coordinator: coordinator))));
      final label = 'Ganti ke ${target == 'nasabah' ? 'Nasabah' : 'Pengurus'}';
      expect(find.byType(AppButton), findsOneWidget);
      expect(find.byType(Card), findsNothing);
      expect(find.text('Role saya'), findsNothing);
      expect(find.text('Aktif'), findsNothing);
      // "Ganti ke X" beside the identity badge that names the active role:
      // the old "Pindah Role ke X" said only where you would go.
      expect(find.text('Peran aktif'), findsNothing);
      expect(tester.widget<AppButton>(find.byType(AppButton)).variant,
          AppButtonVariant.outlined);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(requested, target);
      await tester.pumpWidget(const SizedBox.shrink());
      coordinator.dispose();
    }
  });
}
