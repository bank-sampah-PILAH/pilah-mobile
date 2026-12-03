import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/router/root_navigator_key.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/onboarding/data/datasources/onboarding_remote_data_source.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/register_nasabah_screen.dart';

import '../../../../support/auth_support.dart';
import '../../../../support/onboarding_support.dart';
import '../../../../support/pump_app.dart';

/// PIL-541, PIL-543: the same in-app form, opened from "Role saya" by a
/// Pengurus who applies to a bank sampah as a Nasabah.
class _MockOnboardingDataSource extends Mock
    implements OnboardingRemoteDataSource {}

class _FakeRegisterNasabahRequest extends Fake
    implements RegisterNasabahRequest {}

const _pengurus = AuthEntity(
  id: 'u1',
  name: 'Siti',
  email: 'siti@example.test',
  photoUrl: '',
  token: 't',
  role: 'pengelola',
  roles: ['pengelola'],
  nextStep: 'dashboard',
);

/// The same account once the server added the Nasabah role.
final _pengurusAndNasabah = _pengurus.withRoles(const ['pengelola', 'nasabah']);

const _bankB = BankSampahDirectoryEntity(
  id: 'bank-b',
  nama: 'Bank Sampah Mawar',
  alamat: 'Jl. Mawar',
  kota: 'Depok',
  fotoLogo: '',
);

DioException _refusal(String message) => DioException(
      requestOptions: RequestOptions(path: '/api/v1/onboarding/nasabah'),
      type: DioExceptionType.badResponse,
      response: Response(
        requestOptions: RequestOptions(path: '/api/v1/onboarding/nasabah'),
        statusCode: 400,
        data: {'error': message},
      ),
    );

void main() {
  setUpAll(() => registerFallbackValue(_FakeRegisterNasabahRequest()));

  late TestAuthenticationNotifier auth;
  late _MockOnboardingDataSource dataSource;
  late ProviderContainer container;

  setUp(() {
    auth = authNotifierIn(Authenticated(authEntity: _pengurus));
    dataSource = _MockOnboardingDataSource();
    container = buildOnboardingContainer(dataSource);
    when(() => dataSource.listBankSampahDirectory())
        .thenAnswer((_) async => [_bankB]);
  });

  tearDown(() => container.dispose());

  Future<void> pumpFromProfile(WidgetTester tester,
      {bool pushed = true}) async {
    final router = GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation:
          pushed ? '/profile' : RegisterNasabahScreen.additionalRoute,
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, __) => const Scaffold(body: Text('PROFIL SAYA')),
        ),
        GoRoute(
          path: RegisterNasabahScreen.additionalRoute,
          builder: (_, __) =>
              const RegisterNasabahScreen(mode: RegisterNasabahMode.additional),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: withAuthenticationProvider(
          auth,
          MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    await tester.pump();
    if (pushed) router.push<bool>(RegisterNasabahScreen.additionalRoute);
    await tester.pumpAndSettle();
  }

  Future<void> applyToBankB(WidgetTester tester) async {
    await tester.tap(find.text('Tap untuk pilih bank sampah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bank Sampah Mawar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajukan Pendaftaran'));
    await pumpToast(tester);
  }

  testWidgets(
      'is named for what a Pengurus is doing and asks for no memberships',
      (tester) async {
    await pumpFromProfile(tester);

    expect(find.text('Daftar sebagai Nasabah'), findsOneWidget);
    expect(find.text('Ajukan bank sampah baru'), findsNothing);
    verifyNever(() => dataSource.listMyMemberships());
  });

  testWidgets('back goes to the profile when nothing is left to pop to',
      (tester) async {
    // A refreshed browser tab opens this page with no history behind it.
    await pumpFromProfile(tester, pushed: false);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('PROFIL SAYA'), findsOneWidget);
  });

  testWidgets('back returns to the profile it was opened from', (tester) async {
    await pumpFromProfile(tester);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('PROFIL SAYA'), findsOneWidget);
  });

  testWidgets('lands on the profile and says the account gained a role',
      (tester) async {
    when(() => dataSource.registerNasabah(any()))
        .thenAnswer((_) async => const OnboardingResult(nextStep: 'dashboard'));
    await pumpFromProfile(tester);
    auth.onRefreshUser = () =>
        auth.setStateForTest(Authenticated(authEntity: _pengurusAndNasabah));

    await applyToBankB(tester);

    final request = verify(() => dataSource.registerNasabah(captureAny()))
        .captured
        .single as RegisterNasabahRequest;
    expect(request.bankSampahId, 'bank-b');
    expect(auth.calls, contains('refreshUser'));
    expect(find.text('PROFIL SAYA'), findsOneWidget);
    expect(find.text('Role Bertambah'), findsOneWidget);
    expect(
      find.text('Akunmu kini punya role tambahan: Nasabah. '
          'Pengajuan ke Bank Sampah Mawar menunggu persetujuan pengurus.'),
      findsOneWidget,
    );
    await settleToasts(tester);
  });

  testWidgets('still reports the application when the reload shows no new role',
      (tester) async {
    when(() => dataSource.registerNasabah(any()))
        .thenAnswer((_) async => const OnboardingResult(nextStep: 'dashboard'));
    await pumpFromProfile(tester);

    await applyToBankB(tester);

    expect(find.text('PROFIL SAYA'), findsOneWidget);
    expect(find.text('Pengajuan terkirim'), findsOneWidget);
    expect(find.text('Role Bertambah'), findsNothing);
    await settleToasts(tester);
  });

  testWidgets('a refusal keeps the form and says why', (tester) async {
    const reason = 'Lengkapi alamat pada profil Anda terlebih dahulu';
    when(() => dataSource.registerNasabah(any()))
        .thenAnswer((_) async => throw _refusal(reason));
    await pumpFromProfile(tester);

    await applyToBankB(tester);

    expect(find.text(reason), findsOneWidget);
    expect(find.text('PROFIL SAYA'), findsNothing);
    expect(auth.calls, isNot(contains('refreshUser')));
    await settleToasts(tester);
  });
}
