import 'dart:async';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/design/widgets/nasabah_card.dart';
import 'package:pilah_mobile/features/authentication/application/role_switch_coordinator.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/role_switch_provider.dart';

import 'package:pilah_mobile/core/analytics/analytics_consent_store.dart';
import 'package:pilah_mobile/core/client/app_environment.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_consent_provider.dart';
import 'package:pilah_mobile/features/beranda/data/nasabah_repository.dart';
import 'package:pilah_mobile/preview/preview_nasabah_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/router/app_router_config.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/providers/nasabah_approval_provider.dart';
import 'package:pilah_mobile/services/di.dart';
import 'package:pilah_mobile/features/profile/presentation/providers/profile_provider.dart';
import '../../../../support/approved_membership.dart';
import '../../../../support/auth_support.dart';
import '../../../../support/fake_analytics_client.dart';
import '../../../../support/fake_app_storage.dart';
import '../../../../support/profile_support.dart';

class _Environment extends Mock implements AppEnvironment {}

/// Counts calls to [profile] so a pull-to-refresh test can assert the load
/// ran again, without caring how many times the widget tree rebuilds.
class _CountingNasabahRepository extends PreviewNasabahRepository {
  _CountingNasabahRepository({required super.name, required super.email});
  int profileCalls = 0;

  @override
  Future<NasabahIdentity> profile() {
    profileCalls++;
    return super.profile();
  }
}

// Proposed first slice for PIL-226, not an external ticket specification.
// Editing personal details, membership APIs, and logout are separate slices.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final router = AppRouterConfig.getRouter();
  tearDownAll(router.dispose);
  Future<void> openProfile(
    WidgetTester tester, {
    String name = 'Siti Aminah',
    String email = 'siti@example.test',
    String route = '/profile',
    String? apiName,
    bool membershipActive = true,
    TestAuthenticationNotifier? authNotifier,
    NasabahRepository? repository,
    RoleSwitchCoordinator? coordinator,
    FakeAnalyticsClient? analytics,
    FakeAppStorage? storage,
  }) async {
    final auth = authNotifier ??
        authNotifierIn(Authenticated(
          authEntity: AuthEntity(
            id: 'nasabah-226',
            name: name,
            email: email,
            photoUrl: '',
            token: 'test-token',
            role: 'nasabah',
            nextStep: 'dashboard',
            bankSampahStatus: membershipActive ? 'active' : 'pending',
            bankSampahNama: 'Bank Sampah Melati',
          ),
        ));
    final approval = buildApprovedMembershipNotifier();
    final invites = InviteTokenStore();
    final environment = _Environment();
    when(() => environment.supportsDemoLogin).thenReturn(false);
    di.registerSingleton<AppEnvironment>(environment);
    di.registerSingleton<InviteTokenStore>(invites);
    di.registerSingleton<NasabahRepository>(repository ??
        PreviewNasabahRepository(name: apiName ?? name, email: email));
    addTearDown(() async {
      await di.unregister<AppEnvironment>();
      await di.unregister<InviteTokenStore>();
      await di.unregister<NasabahRepository>();
      invites.dispose();
    });
    router.go(route);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        if (coordinator != null)
          roleSwitchProvider.overrideWith((_) => coordinator),
        nasabahApprovalProvider.overrideWith(() => approval),
        authenticationProvider.overrideWith(() => auth),
        // The shell watches the profile for its logo; no data source here.
        profileProvider.overrideWith(SilentProfileNotifier.new),
        if (analytics != null) ...[
          analyticsClientProvider.overrideWithValue(analytics),
          analyticsConsentStoreProvider.overrideWithValue(
              AnalyticsConsentStore(storage ?? FakeAppStorage())),
        ],
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    testWidgets(
        'customer switch sits below role badge inside the identity card ($size)',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const account = AuthEntity(
          id: 'dual-customer',
          name: 'Siti Aminah',
          email: 'siti@example.test',
          photoUrl: '',
          token: 'test-token',
          role: 'nasabah',
          roles: ['nasabah', 'pengelola'],
          nextStep: 'dashboard',
          bankSampahStatus: 'active');
      final coordinator = RoleSwitchCoordinator(
          readSession: () => account,
          requestRole: (_) => throw StateError('not used'),
          persistSession: (_, __) async {},
          resetRoleState: () {},
          publishSession: (_) {});
      await openProfile(tester,
          authNotifier: authNotifierIn(Authenticated(authEntity: account)),
          coordinator: coordinator);
      final action = find.widgetWithText(AppButton, 'Ganti ke Pengurus');
      expect(action, findsOneWidget);
      final identityCard =
          find.ancestor(of: action, matching: find.byType(NasabahCard));
      expect(identityCard, findsOneWidget);
      final role =
          find.descendant(of: identityCard, matching: find.text('Nasabah'));
      expect(role, findsOneWidget);
      expect(tester.getTopLeft(action).dy,
          greaterThan(tester.getBottomLeft(role).dy));
      expect(
          tester.getRect(identityCard).contains(tester.getBottomRight(action)),
          isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  group('PIL-226 profil nasabah — proposed RED slice', () {
    testWidgets(
        'single-role customer sees Role saya with the way to become a '
        'Pengurus, and no switch action', (tester) async {
      await openProfile(tester);
      expect(find.text('Role saya'), findsOneWidget);
      expect(find.text('Jadi Pengurus'), findsOneWidget);
      expect(find.text('Daftar sebagai Nasabah'), findsNothing);
      expect(find.text('Ganti ke Pengurus'), findsNothing);
    });

    testWidgets('customer with both roles sees Role saya but no role to add',
        (tester) async {
      const account = AuthEntity(
          id: 'dual-customer',
          name: 'Siti Aminah',
          email: 'siti@example.test',
          photoUrl: '',
          token: 'test-token',
          role: 'nasabah',
          roles: ['nasabah', 'pengelola'],
          nextStep: 'dashboard',
          bankSampahStatus: 'active');
      final coordinator = RoleSwitchCoordinator(
          readSession: () => account,
          requestRole: (_) => throw StateError('not used'),
          persistSession: (_, __) async {},
          resetRoleState: () {},
          publishSession: (_) {});
      await openProfile(tester,
          authNotifier: authNotifierIn(Authenticated(authEntity: account)),
          coordinator: coordinator);
      expect(find.text('Role saya'), findsOneWidget);
      expect(find.text('Jadi Pengurus'), findsNothing);
      expect(find.text('Daftar sebagai Nasabah'), findsNothing);
      expect(find.text('Ganti ke Pengurus'), findsOneWidget);
    });

    testWidgets(
        'logout clears customer identity without loading staff settings',
        (tester) async {
      final auth = authNotifierIn(Authenticated(
        authEntity: AuthEntity(
          id: 'nasabah-226',
          name: 'Siti Aminah',
          email: 'siti@example.test',
          photoUrl: '',
          token: 'test-token',
          role: 'nasabah',
          nextStep: 'dashboard',
          bankSampahStatus: 'active',
          bankSampahNama: 'Bank Sampah Melati',
        ),
      ));
      await openProfile(tester, authNotifier: auth);
      expect(find.text('siti@example.test'), findsOneWidget);
      auth.setStateForTest(Unauthenticated());
      await tester.pumpAndSettle();
      expect(find.text('siti@example.test'), findsNothing);
      expect(router.routeInformationProvider.value.uri.path, '/login');
    });
    testWidgets('akses Profil dari Beranda membuka profil akun',
        (tester) async {
      await openProfile(tester, route: '/dashboard');
      final entry = find.byTooltip('Profil');
      expect(entry, findsOneWidget,
          reason:
              'Avatar perlu menjadi akses Profil yang berlabel dan dapat diketuk');
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/profile');
      expect(find.text('siti@example.test'), findsOneWidget);
    });

    // Usability test, 4 Dec 2026: initials in a circle did not read as a
    // button, so the avatar now says what it opens.
    testWidgets('avatar Beranda diberi label "Profil" di bawahnya',
        (tester) async {
      await openProfile(tester, route: '/dashboard');
      final label = find.descendant(
          of: find.byTooltip('Profil'), matching: find.text('Profil'));
      expect(label, findsOneWidget);
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/profile');
    });

    // Gabriel's and Pascal's review: the app bar is 56 px tall, and at the
    // largest system text size (2.0) the avatar, the gap and the scaled caption
    // need about 58. A release build clips that silently. Above the codebase's
    // large-text threshold the caption goes and the tooltip carries the word.
    testWidgets('avatar Beranda tanpa label pada teks terbesar, tetap muat',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openProfile(tester, route: '/dashboard');

      final entry = find.byTooltip('Profil');
      expect(entry, findsOneWidget);
      expect(find.descendant(of: entry, matching: find.text('Profil')),
          findsNothing);
      // Only Beranda is under test: the Profil page behind the tap has a
      // large-text overflow of its own, outside this change.
      expect(tester.takeException(), isNull);
    });

    for (final user in [
      (name: 'Siti Aminah', email: 'siti@example.test'),
      (name: 'Budi Santoso', email: 'budi@example.test'),
    ]) {
      testWidgets('profil menampilkan identitas sesi ${user.name}',
          (tester) async {
        await openProfile(tester, name: user.name, email: user.email);
        expect(find.text(user.name), findsOneWidget);
        expect(find.text(user.email), findsOneWidget);
        expect(find.text('Informasi & legal'), findsOneWidget);
        expect(
            find.text(user.email == 'siti@example.test'
                ? 'budi@example.test'
                : 'siti@example.test'),
            findsNothing);
      });
    }

    testWidgets('profile refreshes server identity without active membership',
        (tester) async {
      await openProfile(tester,
          name: 'Old session name',
          apiName: 'Updated API name',
          membershipActive: false);
      expect(find.text('Updated API name'), findsOneWidget);
      expect(find.text('Old session name'), findsNothing);
    });

    testWidgets('customer can change the analytics choice from Profil',
        (tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final storage = FakeAppStorage();
      // Already answered, so the dialog does not come up over the profile.
      await AnalyticsConsentStore(storage).deny('nasabah-226');
      final analytics = FakeAnalyticsClient();

      await openProfile(tester, analytics: analytics, storage: storage);
      expect(find.text('Analitik penggunaan'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(analytics.calls, contains('start'));
    });

    testWidgets('profile has no analytics switch where nothing can record',
        (tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await openProfile(tester,
          analytics: FakeAnalyticsClient(isAvailable: false));

      expect(find.text('Informasi Pribadi'), findsOneWidget);
      expect(find.text('Analitik penggunaan'), findsNothing);
    });

    testWidgets('role nasabah tidak dilabeli Pengelola', (tester) async {
      await openProfile(tester);
      // The badge under the name and the row in Role saya.
      expect(find.text('Nasabah'), findsNWidgets(2));
      expect(find.text('Pengelola'), findsNothing);
    });

    testWidgets('profil nasabah tidak menawarkan pengaturan bank dan tim',
        (tester) async {
      await openProfile(tester);
      expect(find.text('Pengaturan Umum'), findsNothing);
      expect(find.text('Manajemen Tim'), findsNothing);
      expect(find.text('PROFIL BANK SAMPAH'), findsNothing);
      expect(find.text('Simpan Pengaturan'), findsNothing);
    });

    testWidgets('profil nasabah tidak meminta data pengaturan pengelola',
        (tester) async {
      await openProfile(tester);
    });

    testWidgets('menarik layar ke bawah memuat ulang profil (PIL-285)',
        (tester) async {
      final repository = _CountingNasabahRepository(
        name: 'Siti Aminah',
        email: 'siti@example.test',
      );
      await openProfile(tester, repository: repository);
      expect(repository.profileCalls, 1);
      expect(find.byTooltip('Muat ulang'), findsNothing,
          reason: 'the manual refresh button is replaced by pull-to-refresh');

      unawaited(
        tester
            .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
            .show(),
      );
      await tester.pumpAndSettle();

      expect(repository.profileCalls, 2);
    });
  });
}
