import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dartz/dartz.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/core/client/network_exception.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/services/di.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/active_role_selection_page.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import '../../../../support/auth_support.dart';
import '../../../../support/pump_app.dart';
import '../providers/multi_role_provider_test.dart'
    show MockUseCases, MockGoogle;
import '../providers/role_activation_test.dart' show PendingNotifier;

void main() {
  setUp(() => di.registerSingleton<InviteTokenStore>(InviteTokenStore()));
  tearDown(() async => di.unregister<InviteTokenStore>());

  testWidgets('offers only the roles assigned to the account', (tester) async {
    final auth = TestAuthenticationNotifier(
        initialState: RoleSelectionRequired(
      authEntity: account(role: 'nasabah', roles: ['nasabah', 'superadmin']),
    ));
    await pumpRouted(
      tester,
      const ActiveRoleSelectionPage(),
      size: const Size(390, 844),
      wrap: (app) => ProviderScope(overrides: [
        authenticationProvider.overrideWith(() => auth),
      ], child: app),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nasabah'), findsOneWidget);
    expect(find.text('Super Admin'), findsOneWidget);
    expect(find.text('Pengurus Bank Sampah'), findsNothing);
  });

  testWidgets(
      'selects Pengurus then enters its home with the activated session',
      (tester) async {
    final useCases = MockUseCases();
    when(() => useCases.selectRole('pengelola')).thenAnswer((_) async => Right(
          account(roles: ['pengelola', 'nasabah']),
        ));
    await pumpRouted(
      tester,
      const ActiveRoleSelectionPage(),
      extraRoutes: ['/dashboard'],
      wrap: (app) => ProviderScope(overrides: [
        authenticationProvider
            .overrideWith(() => PendingNotifier(useCases, MockGoogle())),
      ], child: app),
    );
    expect(tester.widget<AppButton>(find.byType(AppButton)).onPressed, isNull);
    await tester.tap(find.text('Pengurus Bank Sampah'));
    await tester.pump();
    expect(
        tester.widget<AppButton>(find.byType(AppButton)).onPressed, isNotNull);
    await tester.tap(find.text('Lanjutkan'));
    await tester.pumpAndSettle();
    verify(() => useCases.selectRole('pengelola')).called(1);
    expect(find.text('route:/dashboard'), findsOneWidget);
  });

  testWidgets(
      'failed activation keeps the choice, reports the error and can retry',
      (tester) async {
    final useCases = MockUseCases();
    var attempts = 0;
    when(() => useCases.selectRole('nasabah')).thenAnswer((_) async {
      attempts++;
      return attempts == 1
          ? Left(GeneralException(message: 'Koneksi terputus. Coba lagi.'))
          : Right(account(role: 'nasabah', roles: ['pengelola', 'nasabah']));
    });
    await pumpRouted(
      tester,
      const ActiveRoleSelectionPage(),
      extraRoutes: ['/dashboard'],
      wrap: (app) => ProviderScope(overrides: [
        authenticationProvider
            .overrideWith(() => PendingNotifier(useCases, MockGoogle())),
      ], child: app),
    );
    await tester.tap(find.text('Nasabah'));
    await tester.pump();
    await tester.tap(find.text('Lanjutkan'));
    await tester.pumpAndSettle();
    expect(find.text('Koneksi terputus. Coba lagi.'), findsOneWidget);
    expect(find.text('route:/dashboard'), findsNothing);
    expect(
        tester.widget<AppButton>(find.byType(AppButton)).onPressed, isNotNull);
    await tester.tap(find.text('Lanjutkan'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('route:/dashboard'), findsOneWidget);
  });

  testWidgets('can confirm logout and choose a different account',
      (tester) async {
    final auth = TestAuthenticationNotifier(
        initialState: RoleSelectionRequired(
      authEntity: account(roles: ['pengelola', 'nasabah']),
    ));
    await pumpRouted(
      tester,
      const ActiveRoleSelectionPage(),
      extraRoutes: ['/login'],
      wrap: (app) => ProviderScope(overrides: [
        authenticationProvider.overrideWith(() => auth),
      ], child: app),
    );
    expect(find.text('Keluar'), findsOneWidget);
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(auth.calls, isNot(contains('logout')));
    await tester.tap(find.widgetWithText(AppButton, 'Keluar'));
    await tester.pumpAndSettle();
    expect(auth.calls, contains('logout'));
    expect(find.text('route:/login'), findsOneWidget);
  });

  /// Hanya web punya menu navigasi: native dapat bilah bawah, dan bilah itu
  /// tidak memuat kartu peran. Jadi di ponsel satu-satunya jalan adalah
  /// halaman Profil, dan menyebut "menu" mengirim pengguna mencari yang tidak
  /// ada.
  group('the closing line names only the surfaces that exist', () {
    testWidgets('web names the menu and Profil', (tester) async {
      final auth = TestAuthenticationNotifier(
          initialState: RoleSelectionRequired(
        authEntity: account(roles: ['pengelola', 'nasabah']),
      ));
      await pumpRouted(
        tester,
        const ActiveRoleSelectionPage(isWebOverride: true),
        wrap: (app) => ProviderScope(overrides: [
          authenticationProvider.overrideWith(() => auth),
        ], child: app),
      );
      expect(
          find.textContaining('dari menu atau halaman Profil'), findsOneWidget);
    });

    testWidgets('a phone names Profil alone', (tester) async {
      final auth = TestAuthenticationNotifier(
          initialState: RoleSelectionRequired(
        authEntity: account(roles: ['pengelola', 'nasabah']),
      ));
      await pumpRouted(
        tester,
        const ActiveRoleSelectionPage(isWebOverride: false),
        wrap: (app) => ProviderScope(overrides: [
          authenticationProvider.overrideWith(() => auth),
        ], child: app),
      );
      expect(find.textContaining('dari halaman Profil'), findsOneWidget);
      expect(find.textContaining('menu'), findsNothing);
    });
  });
}
