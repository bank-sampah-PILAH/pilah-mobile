import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/authentication/application/role_switch_coordinator.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/role_switch_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/pending_approval_screen.dart';

import '../../../../support/auth_support.dart';
import '../../../../support/pump_app.dart';

void main() {
  Future<void> open(
      WidgetTester tester, TestAuthenticationNotifier auth) async {
    await pumpRouted(
      tester,
      withAuthenticationProvider(
        auth,
        // A non-const instance so the constructor itself runs.
        // ignore: prefer_const_constructors
        PendingApprovalScreen(),
      ),
      extraRoutes: ['/login'],
      size: const Size(800, 1800),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tells the applicant the registration is under review',
      (tester) async {
    await open(tester, authNotifierIn(Authenticated(authEntity: testAuth())));

    expect(find.text('Pendaftaran Terkirim!'), findsOneWidget);
    expect(find.text('Sedang Diproses'), findsOneWidget);
    expect(find.text('Profil diri dilengkapi'), findsOneWidget);
    expect(find.text('Ditinjau Admin (Tahap Saat Ini)'), findsOneWidget);
  });

  testWidgets('going back to login asks the auth provider to log out',
      (tester) async {
    final notifier = authNotifierIn(Authenticated(authEntity: testAuth()));
    await open(tester, notifier);

    await tester.tap(find.text('Kembali ke Halaman Login'));
    await tester.pump();

    expect(notifier.calls, contains('logout'));
  });

  group('an account that is also a Nasabah (PIL-543)', () {
    const account = AuthEntity(
      id: 'u1',
      name: 'Siti',
      email: 'siti@example.test',
      photoUrl: '',
      token: 't',
      role: 'pengelola',
      roles: ['pengelola', 'nasabah'],
      nextStep: 'approval_pending',
      bankSampahStatus: 'pending',
    );

    testWidgets('can go back to being a Nasabah instead of only logging out',
        (tester) async {
      String? requested;
      final coordinator = RoleSwitchCoordinator(
        readSession: () => account,
        requestRole: (role) async {
          requested = role;
          throw StateError('stop after the request');
        },
        persistSession: (_, __) async {},
        resetRoleState: () {},
        publishSession: (_) {},
      );
      await pumpRouted(
        tester,
        withAuthenticationProvider(
          authNotifierIn(Authenticated(authEntity: account)),
          // ignore: prefer_const_constructors
          PendingApprovalScreen(),
          overrides: [roleSwitchProvider.overrideWith((_) => coordinator)],
        ),
        extraRoutes: ['/login'],
        size: const Size(800, 1800),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pindah Role ke Nasabah'));
      await tester.pumpAndSettle();

      expect(requested, 'nasabah');
      expect(find.text('Kembali ke Halaman Login'), findsOneWidget);
    });

    testWidgets('a single-role Pengurus is offered no switch', (tester) async {
      await open(tester, authNotifierIn(Authenticated(authEntity: testAuth())));

      expect(find.textContaining('Pindah Role'), findsNothing);
    });
  });

  testWidgets('routes to login once the session is gone', (tester) async {
    final auth = authNotifierIn(Authenticated(authEntity: testAuth()));

    await open(tester, auth);
    auth.setStateForTest(Unauthenticated());
    await tester.pumpAndSettle();

    expect(find.text('route:/login'), findsOneWidget);
  });
}
