import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';
import 'package:pilah_mobile/features/onboarding/presentation/providers/onboarding_provider.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/complete_profile_screen.dart';
import 'package:pilah_mobile/services/di.dart';

import '../../../../support/auth_support.dart';
import '../../../../support/onboarding_support.dart';
import '../../../../support/pump_app.dart';
import '../../../../support/stub_api.dart';

const _profile = '/api/v1/onboarding/profile';
const _accept = '/api/v1/invites/accept';

const _routes = [
  '/dashboard',
  '/register-bank-sampah',
  '/pending-approval',
  '/superadmin-dashboard',
  '/register-nasabah',
  '/nasabah-dashboard',
  '/login',
];

AuthEntity _account({
  String role = 'pengelola',
  String? bankStatus,
  String name = '',
  String noHp = '',
  String jenisKelamin = '',
  String? tanggalLahir,
  String alamat = '',
}) =>
    AuthEntity(
      id: 'u1',
      name: name,
      email: 'u@x.test',
      photoUrl: '',
      token: 't',
      role: role,
      nextStep: 'complete_profile',
      bankSampahStatus: bankStatus,
      noHp: noHp,
      jenisKelamin: jenisKelamin,
      tanggalLahir: tanggalLahir,
      alamat: alamat,
    );

void main() {
  late StubApi api;
  late ProviderContainer onboarding;
  late InviteTokenStore store;
  late TestAuthenticationNotifier auth;

  setUp(() {
    api = StubApi();
    onboarding = buildOnboardingContainer(buildOnboardingDataSource(api));
    store = InviteTokenStore();
    di.registerSingleton<InviteTokenStore>(store);
  });

  tearDown(() async {
    onboarding.dispose();
    await di.unregister<InviteTokenStore>();
  });

  Future<void> open(
    WidgetTester tester,
    AuthEntity account, {
    bool inviteMode = false,
    TestAuthenticationNotifier? authNotifier,
  }) async {
    auth = authNotifier ?? authNotifierIn(Authenticated(authEntity: account));
    await pumpRouted(
      tester,
      UncontrolledProviderScope(
        container: onboarding,
        child: withAuthenticationProvider(
          auth,
          // A non-const instance so the constructor itself runs.
          // ignore: prefer_const_constructors
          CompleteProfileScreen(isInviteMode: inviteMode),
        ),
      ),
      extraRoutes: _routes,
      size: const Size(800, 2600),
    );
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester,
      {bool alamat = false, String nama = 'Siti Rahayu'}) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), nama);
    await tester.ensureVisible(find.text('Pilih jenis kelamin'));
    await tester.tap(find.text('Pilih jenis kelamin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perempuan').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(fields.at(1));
    await tester.tap(fields.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(2), '81234567890');
    if (alamat) await tester.enterText(fields.at(3), 'Jl. Melati No. 1');
  }

  Future<void> submit(WidgetTester tester) async {
    final button = find.byType(ElevatedButton).first;
    await tester.ensureVisible(button);
    await tester.tap(button);
    await pumpToast(tester);
  }

  testWidgets('an empty form flags the required fields', (tester) async {
    await open(tester, _account());

    await submit(tester);

    expect(find.text('Nama minimal 3 karakter'), findsOneWidget);
    expect(find.text('Tanggal lahir wajib diisi'), findsOneWidget);
    expect(find.text('Nomor HP wajib diisi'), findsOneWidget);
    expect(api.requests, isEmpty);
    await settleToasts(tester);
  });

  group('tanggal lahir is optional for a nasabah (PIL-478)', () {
    /// Everything [fill] does except pick a date, since that is the point.
    Future<void> fillWithoutDate(WidgetTester tester) async {
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Siti Rahayu');
      await tester.ensureVisible(find.text('Pilih jenis kelamin'));
      await tester.tap(find.text('Pilih jenis kelamin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perempuan').last);
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(2), '81234567890');
      await tester.enterText(fields.at(3), 'Jl. Melati No. 1');
    }

    testWidgets('an empty nasabah form does not ask for a birth date',
        (tester) async {
      await open(tester, _account(role: 'nasabah'));

      await submit(tester);

      expect(find.text('Tanggal lahir wajib diisi'), findsNothing);
      // The other required fields still speak up, so this is the one field
      // relaxing and not validation falling over.
      expect(find.text('Nama minimal 3 karakter'), findsOneWidget);
      expect(find.text('Nomor HP wajib diisi'), findsOneWidget);
      await settleToasts(tester);
    });

    testWidgets('a nasabah banks a draft with no birth date at all',
        (tester) async {
      await open(tester, _account(role: 'nasabah'));
      await fillWithoutDate(tester);

      await submit(tester);

      expect(find.text('route:/register-nasabah'), findsOneWidget);
      final draft = onboarding.read(onboardingProvider.notifier).profileDraft!;
      expect(draft.tanggalLahir, isNull);
      expect(draft.alamat, 'Jl. Melati No. 1');
      await settleToasts(tester);
    });

    testWidgets('a pengelola is still asked for one', (tester) async {
      // Their `is_profile_complete` gates a bank registration on it
      // server-side, so relaxing it here would only fail later.
      await open(tester, _account());

      await submit(tester);

      expect(find.text('Tanggal lahir wajib diisi'), findsOneWidget);
      await settleToasts(tester);
    });
  });

  testWidgets('a malformed phone number is rejected', (tester) async {
    await open(tester, _account(bankStatus: 'active'));
    await fill(tester);
    await tester.enterText(find.byType(TextFormField).at(2), '123');

    await submit(tester);

    expect(find.text('Format nomor tidak valid.'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('a nasabah banks a draft with no address at all (PIL-565)',
      (tester) async {
    await open(tester, _account(role: 'nasabah'));
    await fill(tester);

    await submit(tester);

    expect(find.text('Alamat wajib diisi'), findsNothing);
    expect(find.text('route:/register-nasabah'), findsOneWidget);
    final draft = onboarding.read(onboardingProvider.notifier).profileDraft!;
    expect(draft.toJson(), containsPair('alamat', ''));
    expect(api.requests, isEmpty);
    await settleToasts(tester);
  });

  testWidgets('a nasabah who deletes a saved address sends it emptied',
      (tester) async {
    await open(
        tester, _account(role: 'nasabah', alamat: 'Jl. Lama Nomor 1, Depok'));
    await fill(tester);
    await tester.enterText(find.byType(TextFormField).at(3), '');

    await submit(tester);

    expect(onboarding.read(onboardingProvider.notifier).profileDraft!.toJson(),
        containsPair('alamat', ''));
    await settleToasts(tester);
  });

  testWidgets('a pengelola save leaves the stored address alone',
      (tester) async {
    api.on('PUT', _profile, json: {'next_step': 'dashboard'});
    await open(tester,
        _account(bankStatus: 'active', alamat: 'Jl. Lama Nomor 1, Depok'));
    await fill(tester);

    await submit(tester);

    expect(api.last.json.containsKey('alamat'), isFalse);
    await settleToasts(tester);
  });

  testWidgets('a nasabah who gives an address keeps it in the draft',
      (tester) async {
    await open(tester, _account(role: 'nasabah'));
    await fill(tester, alamat: true);

    await submit(tester);

    expect(find.text('route:/register-nasabah'), findsOneWidget);
    expect(onboarding.read(onboardingProvider.notifier).profileDraft!.alamat,
        'Jl. Melati No. 1');
    await settleToasts(tester);
  });

  testWidgets('a new pengelola banks the draft and moves to registration',
      (tester) async {
    await open(tester, _account());
    await fill(tester);

    await submit(tester);

    expect(find.text('route:/register-bank-sampah'), findsOneWidget);
    expect(
        onboarding.read(onboardingProvider.notifier).profileDraft!.jenisKelamin,
        'perempuan');
    expect(api.requests, isEmpty);
    await settleToasts(tester);
  });

  group('an existing account saves right away and follows next_step', () {
    const cases = {
      'dashboard': 'route:/dashboard',
      'register_bank_sampah': 'route:/register-bank-sampah',
      'approval_pending': 'route:/pending-approval',
      'superadmin_dashboard': 'route:/superadmin-dashboard',
      'register_nasabah': 'route:/register-nasabah',
      'nasabah_dashboard': 'route:/nasabah-dashboard',
      'something_new': 'route:/register-bank-sampah',
    };
    for (final entry in cases.entries) {
      testWidgets(entry.key, (tester) async {
        api.on('PUT', _profile, json: {'next_step': entry.key});
        await open(tester, _account(bankStatus: 'active'));
        await fill(tester);

        await submit(tester);

        expect(find.text(entry.value), findsOneWidget);
        expect(auth.calls, contains('refreshUser'));
        await settleToasts(tester);
      });
    }
  });

  testWidgets('a rejected save shows the message and keeps the form',
      (tester) async {
    api.on('PUT', _profile, status: 422, json: {
      'errors': {
        'no_hp': ['Nomor sudah dipakai']
      }
    });
    await open(tester, _account(bankStatus: 'active'));
    await fill(tester);

    await submit(tester);

    expect(find.text('Nomor sudah dipakai'), findsOneWidget);
    expect(find.byType(TextFormField), findsWidgets);
    await settleToasts(tester);
  });

  group('invite mode', () {
    Future<void> openInvite(WidgetTester tester,
        {String? bankStatus, String profileStep = 'dashboard'}) async {
      store.save('tok-1');
      api.on('PUT', _profile, json: {'next_step': profileStep});
      await open(tester, _account(bankStatus: bankStatus), inviteMode: true);
      await fill(tester);
      expect(find.text('Simpan & Masuk Dashboard'), findsOneWidget);
    }

    testWidgets('joining the inviting bank lands on the dashboard',
        (tester) async {
      api.on('POST', _accept,
          json: {'next_step': 'dashboard', 'nama': 'Bank A'});
      await openInvite(tester);

      await submit(tester);

      expect(find.text('route:/dashboard'), findsOneWidget);
      expect(store.hasToken, isFalse);
      expect(find.text('Berhasil bergabung ke Bank Sampah Bank A'),
          findsOneWidget);
      await settleToasts(tester);
    });

    testWidgets('being a member already says so', (tester) async {
      api.on('POST', _accept, json: {'outcome': 'already_member'});
      await openInvite(tester);

      await submit(tester);

      expect(find.text('route:/dashboard'), findsOneWidget);
      expect(find.text('Sudah Terdaftar'), findsOneWidget);
      await settleToasts(tester);
    });

    testWidgets('another bank keeps the account on its own route',
        (tester) async {
      api.on('POST', _accept,
          status: 400,
          json: {'error': 'Akun ini sudah tergabung dengan bank sampah'});
      await openInvite(tester,
          bankStatus: 'pending', profileStep: 'approval_pending');

      await submit(tester);

      expect(find.text('route:/pending-approval'), findsOneWidget);
      expect(find.text('Pengajuan Sedang Ditinjau'), findsOneWidget);
      await settleToasts(tester);
    });

    testWidgets('an invalid link is reported and the token is retired',
        (tester) async {
      api.on('POST', _accept,
          status: 400, json: {'error': 'Tautan undangan tidak valid'});
      await openInvite(tester);

      await submit(tester);

      expect(find.text('Tautan undangan tidak valid'), findsOneWidget);
      expect(store.hasToken, isFalse);
      await settleToasts(tester);
    });

    testWidgets('a network failure keeps the token for a retry',
        (tester) async {
      api.fail('POST', _accept);
      await openInvite(tester);

      await submit(tester);

      expect(find.text('Gagal Bergabung'), findsOneWidget);
      expect(store.hasToken, isTrue);
      expect(find.byType(TextFormField), findsWidgets);
      await settleToasts(tester);
    });

    testWidgets(
        'a token arriving while the form is open switches to invite mode',
        (tester) async {
      await open(tester, _account(bankStatus: 'active'));
      expect(find.text('Simpan Profil & Lanjut'), findsOneWidget);

      store.save('late-token');
      await tester.pump();

      expect(find.text('Simpan & Masuk Dashboard'), findsOneWidget);
    });
  });

  group('prefilling', () {
    testWidgets('restores a banked draft', (tester) async {
      onboarding
          .read(onboardingProvider.notifier)
          .saveProfileDraft(const CompleteProfileDraftForTest().request);
      await open(tester, _account());

      expect(
          find.widgetWithText(TextFormField, 'Budi Santoso'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '17/04/1990'), findsOneWidget);
      expect(find.text('Laki-laki'), findsOneWidget);
    });

    testWidgets('an unparsable draft date leaves the date empty',
        (tester) async {
      onboarding.read(onboardingProvider.notifier).saveProfileDraft(
          const CompleteProfileDraftForTest(tanggal: 'bukan-tanggal').request);
      await open(tester, _account());

      expect(find.widgetWithText(TextFormField, '17/04/1990'), findsNothing);
    });

    testWidgets('uses the account\'s saved profile when there is no draft',
        (tester) async {
      await open(
          tester,
          _account(
            role: 'nasabah',
            name: 'Siti Aminah',
            noHp: '+6281234567890',
            jenisKelamin: 'perempuan',
            tanggalLahir: '1998-05-17',
            alamat: 'Jl. Melati 1',
          ));

      expect(find.widgetWithText(TextFormField, 'Siti Aminah'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '81234567890'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '17/05/1998'), findsOneWidget);
      expect(
          find.widgetWithText(TextFormField, 'Jl. Melati 1'), findsOneWidget);
    });

    testWidgets('a local-format phone number loses its leading zero',
        (tester) async {
      await open(tester, _account(noHp: '081234567890', tanggalLahir: 'x'));

      expect(find.widgetWithText(TextFormField, '81234567890'), findsOneWidget);
    });
  });

  group('leaving', () {
    testWidgets('system back asks before logging out', (tester) async {
      await open(tester, _account());

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Batal Lengkapi Profil?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(auth.calls, isNot(contains('logout')));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, Keluar'));
      await tester.pumpAndSettle();
      expect(auth.calls, contains('logout'));
    });

    testWidgets('the logout button in the header asks before logging out',
        (tester) async {
      await open(tester, _account());

      await tester.tap(find.byTooltip('Keluar'));
      await tester.pumpAndSettle();
      expect(find.text('Batal Lengkapi Profil?'), findsOneWidget);

      await tester.tap(find.text('Ya, Keluar'));
      await tester.pumpAndSettle();
      expect(auth.calls, contains('logout'));
    });

    testWidgets('signing out routes to the login page', (tester) async {
      final signedOut = authNotifierIn(Authenticated(authEntity: _account()));

      await open(tester, _account(), authNotifier: signedOut);
      signedOut.setStateForTest(Unauthenticated());
      await tester.pumpAndSettle();

      expect(find.text('route:/login'), findsOneWidget);
    });

    testWidgets(
        'a fresh registration exit deletes the account, not just logs '
        'out', (tester) async {
      await open(tester, _account());

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, Keluar'));
      await tester.pumpAndSettle();
      expect(auth.discardFailure, isNull);
      expect(auth.calls, contains('logout'),
          reason: 'discardRegistration shares the exit path with logout');
    });

    testWidgets('an invite-mode exit keeps the account', (tester) async {
      await open(tester, _account(), inviteMode: true);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, Keluar'));
      await tester.pumpAndSettle();
      expect(find.text('Akun Tidak Dihapus'), findsNothing);
    });

    testWidgets('a backend refusal still logs out and explains itself',
        (tester) async {
      await open(tester, _account());
      auth.discardFailure = 'Profil sudah lengkap.';

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, Keluar'));
      await pumpToast(tester);

      expect(find.text('Akun Tidak Dihapus'), findsOneWidget);
      expect(find.text('Profil sudah lengkap.'), findsOneWidget);
      await settleToasts(tester);
    });
  });
}

/// A banked draft with overridable date, as the wizard would leave behind.
class CompleteProfileDraftForTest {
  const CompleteProfileDraftForTest({this.tanggal = '1990-04-17'});

  final String tanggal;

  CompleteProfileRequest get request => CompleteProfileRequest(
        nama: 'Budi Santoso',
        jenisKelamin: 'laki-laki',
        tanggalLahir: tanggal,
        noHp: '81234567890',
        alamat: 'Jl. Draft',
      );
}
