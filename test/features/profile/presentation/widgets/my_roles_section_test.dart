import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/my_roles_section.dart';

import '../../../../support/auth_support.dart';
import '../../../../support/pump_app.dart';

AuthEntity _account({
  required String role,
  List<String>? roles,
  String? bankStatus,
}) =>
    AuthEntity(
      id: 'u1',
      name: 'Siti',
      email: 'siti@example.test',
      photoUrl: '',
      token: 't',
      role: role,
      roles: roles ?? [role],
      bankSampahStatus: bankStatus,
    );

void main() {
  Future<void> open(
    WidgetTester tester,
    AuthenticationStates state, {
    Size? size,
  }) async {
    await pumpRouted(
      tester,
      withAuthenticationProvider(
        authNotifierIn(state),
        const Scaffold(body: SingleChildScrollView(child: MyRolesSection())),
      ),
      extraRoutes: const ['/ajukan-bank-sampah', '/register-bank-sampah'],
      size: size,
    );
  }

  Future<void> openAs(WidgetTester tester, AuthEntity account) =>
      open(tester, Authenticated(authEntity: account));

  group('a Pengurus who is not yet a Nasabah', () {
    testWidgets('sees its role and the way to register as a Nasabah',
        (tester) async {
      await openAs(tester, _account(role: 'pengelola'));

      expect(find.text('Role saya'), findsOneWidget);
      expect(find.text('Pengurus'), findsOneWidget);
      expect(find.text('Aktif'), findsOneWidget);
      expect(find.text('Daftar sebagai Nasabah'), findsOneWidget);
      expect(find.text('Jadi Pengurus'), findsNothing);
      expect(find.text('Pindah Role ke Nasabah'), findsNothing);
    });

    testWidgets('opens the in-app nasabah form from the action',
        (tester) async {
      await openAs(tester, _account(role: 'pengelola'));

      await tester
          .tap(find.widgetWithText(AppButton, 'Daftar sebagai Nasabah'));
      await tester.pumpAndSettle();

      expect(find.text('route:/ajukan-bank-sampah'), findsOneWidget);
    });
  });

  group('a Nasabah who is not yet a Pengurus', () {
    testWidgets('sees its role, the bank registration and the invite hint',
        (tester) async {
      await openAs(tester, _account(role: 'nasabah'));

      expect(find.text('Role saya'), findsOneWidget);
      expect(find.text('Nasabah'), findsOneWidget);
      expect(find.text('Aktif'), findsOneWidget);
      expect(find.text('Jadi Pengurus'), findsOneWidget);
      expect(find.textContaining('tautan undangan'), findsOneWidget);
      expect(find.text('Daftar sebagai Nasabah'), findsNothing);
    });

    testWidgets('opens the bank registration from the action', (tester) async {
      await openAs(tester, _account(role: 'nasabah'));

      await tester.tap(find.widgetWithText(AppButton, 'Jadi Pengurus'));
      await tester.pumpAndSettle();

      expect(find.text('route:/register-bank-sampah'), findsOneWidget);
    });
  });

  group('an account with both roles', () {
    testWidgets('lists both and offers no role to add', (tester) async {
      await openAs(
        tester,
        _account(role: 'nasabah', roles: const ['nasabah', 'pengelola']),
      );

      expect(find.text('Role saya'), findsOneWidget);
      expect(find.text('Pengurus'), findsOneWidget);
      expect(find.text('Nasabah'), findsOneWidget);
      expect(find.text('Aktif'), findsOneWidget);
      expect(find.byType(AppButton), findsNothing);
    });

    testWidgets('marks a Pengurus role whose bank is still under review',
        (tester) async {
      await openAs(
        tester,
        _account(
          role: 'nasabah',
          roles: const ['nasabah', 'pengelola'],
          bankStatus: 'pending',
        ),
      );

      expect(find.text('Menunggu persetujuan'), findsOneWidget);
      expect(find.text('Aktif'), findsOneWidget,
          reason: 'the Nasabah role is the one in use');
    });

    testWidgets('marks a Pengurus role whose bank was rejected',
        (tester) async {
      await openAs(
        tester,
        _account(
          role: 'nasabah',
          roles: const ['nasabah', 'pengelola'],
          bankStatus: 'rejected',
        ),
      );

      expect(find.text('Ditolak'), findsOneWidget);
    });

    testWidgets('leaves the role in use unmarked when it has no status',
        (tester) async {
      await openAs(
        tester,
        _account(role: 'pengelola', roles: const ['nasabah', 'pengelola']),
      );

      expect(find.text('Aktif'), findsOneWidget);
      expect(find.text('Menunggu persetujuan'), findsNothing);
    });
  });

  group('where it does not apply', () {
    testWidgets('a superadmin has no section', (tester) async {
      await openAs(tester, _account(role: 'superadmin'));

      expect(find.text('Role saya'), findsNothing);
      expect(find.byType(AppButton), findsNothing);
    });

    testWidgets('a signed-out visitor has no section', (tester) async {
      await open(tester, Unauthenticated());

      expect(find.text('Role saya'), findsNothing);
    });
  });

  testWidgets('fits a 390 px phone without overflow', (tester) async {
    await open(
      tester,
      Authenticated(authEntity: _account(role: 'nasabah')),
      size: const Size(390, 800),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Jadi Pengurus'), findsOneWidget);
  });
}
