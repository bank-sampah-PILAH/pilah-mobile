import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/register_bank_sampah_screen.dart';

import '../../../../support/auth_support.dart';
import '../../../../support/image_picker_channel.dart';
import '../../../../support/onboarding_support.dart';
import '../../../../support/pump_app.dart';
import '../../../../support/stub_api.dart';

const _nasabah = AuthEntity(
  id: 'u1',
  name: 'Siti',
  email: 'siti@example.test',
  photoUrl: '',
  token: 't',
  role: 'nasabah',
  roles: ['nasabah'],
  nextStep: 'nasabah_dashboard',
);

/// The same account once the server added the Pengurus role (PIL-542).
final _nasabahAndPengurus = _nasabah.withRoles(const ['nasabah', 'pengelola']);

void main() {
  late StubApi api;
  late ProviderContainer onboarding;
  late TestAuthenticationNotifier auth;

  setUp(() {
    api = StubApi();
    onboarding = buildOnboardingContainer(buildOnboardingDataSource(api));
    auth = authNotifierIn(Authenticated(authEntity: _nasabah));
  });

  tearDown(() => onboarding.dispose());

  Future<void> open(WidgetTester tester, {bool pushed = true}) async {
    await pumpRouted(
      tester,
      UncontrolledProviderScope(
        container: onboarding,
        child: withAuthenticationProvider(
          auth,
          // A non-const instance so the constructor itself runs.
          // ignore: prefer_const_constructors
          RegisterBankSampahScreen(mode: RegisterBankSampahMode.additional),
        ),
      ),
      extraRoutes: ['/login', '/profile', '/pending-approval'],
      size: const Size(800, 2600),
      pushed: pushed,
    );
    await tester.pumpAndSettle();
  }

  Future<void> fillAndSubmit(WidgetTester tester) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Bank Melati');
    await tester.enterText(fields.at(1), 'Jl. Melati No. 1');
    await tester.enterText(fields.at(2), '81234567890');
    await tester.ensureVisible(find.text('Pilih foto'));
    await tester.tap(find.text('Pilih foto'));
    await pumpReal(tester);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ajukan Pendaftaran'));
    await tester.tap(find.text('Ajukan Pendaftaran'));
    await pumpReal(tester);
    await pumpToast(tester);
  }

  testWidgets('is a page of the app: no stepper, no exit, a way back',
      (tester) async {
    await open(tester);

    expect(find.text('Daftarkan Bank Sampah'), findsWidgets);
    expect(find.text('Ajukan Pendaftaran'), findsOneWidget);
    expect(find.text('Keluar'), findsNothing,
        reason: 'the account is not mid-onboarding');
    expect(find.textContaining('Langkah'), findsNothing);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('route:/'), findsOneWidget);
    expect(auth.calls, isNot(contains('logout')));
  });

  testWidgets('back goes to the profile when nothing is left to pop to',
      (tester) async {
    // A refreshed browser tab opens this page with no history behind it.
    await open(tester, pushed: false);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('route:/profile'), findsOneWidget);
  });

  testWidgets('lands on the profile and says the account gained a role',
      (tester) async {
    mockImagePicker(writeTinyPng('bank_additional_a.png').path);
    api.on('POST', '/api/v1/onboarding/bank-sampah',
        status: 201, json: {'next_step': 'nasabah_dashboard'});
    await open(tester);
    auth.onRefreshUser = () =>
        auth.setStateForTest(Authenticated(authEntity: _nasabahAndPengurus));

    await fillAndSubmit(tester);

    expect(api.last.path, '/api/v1/onboarding/bank-sampah');
    expect(auth.calls, contains('refreshUser'));
    expect(find.text('route:/profile'), findsOneWidget,
        reason: 'not the pending screen, which only offers a logout');
    expect(find.text('Role Bertambah'), findsOneWidget);
    expect(
      find.text('Akunmu kini punya role tambahan: Pengurus. '
          'Pendaftaran bank sampahmu menunggu peninjauan Admin PILAH.'),
      findsOneWidget,
    );
    await settleToasts(tester);
  });

  testWidgets('still reports the submission when the reload shows no new role',
      (tester) async {
    mockImagePicker(writeTinyPng('bank_additional_b.png').path);
    api.on('POST', '/api/v1/onboarding/bank-sampah',
        status: 201, json: {'next_step': 'nasabah_dashboard'});
    await open(tester);

    await fillAndSubmit(tester);

    expect(find.text('route:/profile'), findsOneWidget);
    expect(find.text('Pendaftaran Terkirim'), findsOneWidget);
    expect(find.text('Role Bertambah'), findsNothing);
    await settleToasts(tester);
  });

  testWidgets('a refusal keeps the form and says why', (tester) async {
    mockImagePicker(writeTinyPng('bank_additional_c.png').path);
    api.on('POST', '/api/v1/onboarding/bank-sampah',
        status: 400,
        json: {'error': 'Pendaftaran bank sampah sedang diproses'});
    await open(tester);

    await fillAndSubmit(tester);

    expect(
        find.text('Pendaftaran bank sampah sedang diproses'), findsOneWidget);
    expect(find.text('route:/profile'), findsNothing);
    expect(auth.calls, isNot(contains('refreshUser')));
    await settleToasts(tester);
  });
}
