import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/invite_gate_page.dart';
import 'package:pilah_mobile/services/di.dart';

import '../../../../support/auth_support.dart';
import '../../../../support/onboarding_support.dart';
import '../../../../support/pump_app.dart';
import '../../../../support/stub_api.dart';

const _routes = [
  '/dashboard',
  '/profile',
  '/register-nasabah',
  '/pending-approval',
  '/register-bank-sampah',
];

AuthEntity _user({
  String? step,
  String? bankStatus,
  String role = 'pengelola',
  List<String> roles = const [],
}) =>
    AuthEntity(
      id: 'u1',
      name: 'Siti',
      email: 'siti@x.test',
      photoUrl: '',
      token: 't',
      role: role,
      roles: roles,
      nextStep: step,
      bankSampahStatus: bankStatus,
    );

void main() {
  late StubApi api;
  late InviteTokenStore store;
  late TestAuthenticationNotifier auth;

  setUp(() {
    api = StubApi();
    store = InviteTokenStore();
    di.registerSingleton<InviteTokenStore>(store);
  });

  tearDown(() => di.unregister<InviteTokenStore>());

  Future<void> open(
    WidgetTester tester,
    AuthEntity user, {
    void Function(TestAuthenticationNotifier auth)? onReload,
  }) async {
    auth = authNotifierIn(Authenticated(authEntity: user));
    if (onReload != null) auth.onRefreshUser = () => onReload(auth);
    await pumpRouted(
      tester,
      withOnboarding(
        withAuthenticationProvider(
          auth,
          // A non-const instance so the constructor itself runs.
          // ignore: prefer_const_constructors
          InviteGatePage(),
        ),
        buildOnboardingDataSource(api),
      ),
      extraRoutes: _routes,
    );
    await tester.pump();
    await pumpToast(tester);
  }

  testWidgets('without a token it falls back to the onboarding step',
      (tester) async {
    await open(tester, _user(step: 'register_nasabah'));

    expect(find.text('route:/register-nasabah'), findsOneWidget);
    expect(api.requests, isEmpty);
    await settleToasts(tester);
  });

  testWidgets('redeeming a fresh invite refreshes the user and joins',
      (tester) async {
    store.save('tok-1');
    api.on('POST', '/api/v1/invites/accept',
        json: {'next_step': 'dashboard', 'nama': 'Bank Melati'});

    await open(tester, _user(step: 'dashboard'));

    expect(find.text('route:/dashboard'), findsOneWidget);
    expect(find.text('Berhasil bergabung ke Bank Sampah Bank Melati'),
        findsOneWidget);
    expect(auth.calls, contains('refreshUser'));
    expect(store.hasToken, isFalse);
    await settleToasts(tester);
  });

  testWidgets('an invite to the bank the account is already in says so',
      (tester) async {
    store.save('tok-1');
    api.on('POST', '/api/v1/invites/accept',
        json: {'outcome': 'already_member', 'next_step': 'dashboard'});

    await open(tester, _user(step: 'dashboard'));

    expect(find.text('route:/dashboard'), findsOneWidget);
    expect(
        find.text('Anda sudah terdaftar pada bank sampah ini'), findsOneWidget);
    expect(auth.calls, isNot(contains('refreshUser')));
    await settleToasts(tester);
  });

  testWidgets('an account on a different bank keeps its own destination',
      (tester) async {
    store.save('tok-1');
    api.on('POST', '/api/v1/invites/accept',
        status: 400,
        json: {'error': 'Akun ini sudah tergabung dengan bank sampah'});

    await open(tester, _user(step: 'register_bank_sampah'));

    expect(find.text('route:/register-bank-sampah'), findsOneWidget);
    expect(find.text('Sudah Menjadi Pengurus'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('a pending registration gets the under-review wording',
      (tester) async {
    store.save('tok-1');
    api.on('POST', '/api/v1/invites/accept',
        status: 400,
        json: {'error': 'Akun ini sudah tergabung dengan bank sampah'});

    await open(tester, _user(step: 'approval_pending'));

    expect(find.text('route:/pending-approval'), findsOneWidget);
    expect(find.text('Pengajuan Sedang Ditinjau'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('an invalid link is reported with the backend wording',
      (tester) async {
    store.save('tok-1');
    api.on('POST', '/api/v1/invites/accept',
        status: 400, json: {'error': 'Tautan undangan tidak valid'});

    await open(tester, _user(step: 'dashboard', bankStatus: 'active'));

    expect(find.text('Tautan Undangan'), findsOneWidget);
    expect(find.text('Tautan undangan tidak valid'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('an unreachable server is reported as a failed join',
      (tester) async {
    store.save('tok-1');
    api.fail('POST', '/api/v1/invites/accept');

    await open(tester, _user(step: 'dashboard'));

    expect(find.text('Gagal Bergabung'), findsOneWidget);
    await settleToasts(tester);
  });

  group('a Nasabah session redeeming an invite (PIL-542)', () {
    final nasabah = _user(
      step: 'nasabah_dashboard',
      role: 'nasabah',
      roles: const ['nasabah'],
    );

    testWidgets('lands on the profile and says the account gained a role',
        (tester) async {
      store.save('tok-1');
      api.on('POST', '/api/v1/invites/accept',
          json: {'next_step': 'nasabah_dashboard', 'nama': 'Bank Melati'});

      await open(tester, nasabah, onReload: (auth) {
        auth.setStateForTest(Authenticated(
          authEntity: nasabah.withRoles(const ['nasabah', 'pengelola']),
        ));
      });

      expect(find.text('route:/profile'), findsOneWidget);
      expect(find.text('Role Bertambah'), findsOneWidget);
      expect(
        find.text('Akunmu kini punya role tambahan: Pengurus. '
            'Berhasil bergabung ke Bank Sampah Bank Melati.'),
        findsOneWidget,
      );
      expect(auth.calls, contains('refreshUser'));
      expect(store.hasToken, isFalse);
      await settleToasts(tester);
    });

    testWidgets('reports the join plainly when the reload shows no new role',
        (tester) async {
      store.save('tok-1');
      api.on('POST', '/api/v1/invites/accept',
          json: {'next_step': 'nasabah_dashboard', 'nama': 'Bank Melati'});

      await open(tester, nasabah);

      expect(find.text('route:/profile'), findsOneWidget);
      expect(find.text('Berhasil Bergabung'), findsOneWidget);
      expect(find.text('Role Bertambah'), findsNothing);
      await settleToasts(tester);
    });

    testWidgets('a refused invite leaves the Nasabah on its own beranda',
        (tester) async {
      store.save('tok-1');
      api.on('POST', '/api/v1/invites/accept',
          status: 400, json: {'error': 'Tautan undangan tidak valid'});

      await open(tester, nasabah);

      expect(find.text('route:/dashboard'), findsOneWidget);
      expect(find.text('Tautan Undangan'), findsOneWidget);
      expect(auth.calls, isNot(contains('refreshUser')));
      await settleToasts(tester);
    });
  });

  testWidgets('an unauthenticated visitor with no token still resolves',
      (tester) async {
    auth = authNotifierIn(Unauthenticated());
    await pumpRouted(
      tester,
      withOnboarding(
        withAuthenticationProvider(auth, const InviteGatePage()),
        buildOnboardingDataSource(api),
      ),
      extraRoutes: _routes,
    );
    await tester.pump();

    expect(find.text('route:/dashboard'), findsOneWidget);
  });
}
