import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pilah_mobile/core/analytics/analytics_consent_store.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_consent_provider.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/domain/entities/nasabah_membership_entity.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/providers/nasabah_approval_provider.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/states/nasabah_approval_state.dart';
import 'package:pilah_mobile/features/main/presentation/pages/main_page.dart';
import 'package:pilah_mobile/features/authentication/application/role_switch_coordinator.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/role_switch_provider.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_navigation_drawer.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_navigation_rail.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/role_switcher.dart';
import 'package:pilah_mobile/features/profile/domain/entities/profile_entities.dart';
import 'package:pilah_mobile/features/profile/presentation/providers/profile_provider.dart';
import 'package:pilah_mobile/features/profile/presentation/states/profile_state.dart';
import '../../support/auth_support.dart';
import '../../support/fake_image_download.dart';
import '../../support/fake_analytics_client.dart';
import '../../support/fake_app_storage.dart';
import '../../support/nasabah_approval_support.dart';
import '../../support/profile_support.dart';

const _approved = NasabahMembershipEntity(
  id: 'application-1',
  bankSampahId: 'bank-1',
  bankSampahNama: 'Bank Sampah Melati',
  bankSampahKota: 'Bandung',
  bankSampahAlamat: 'Jl. Melati',
  status: MembershipStatus.approved,
  isActive: true,
);

NasabahMembershipEntity _membership(MembershipStatus status,
        {required bool isActive}) =>
    NasabahMembershipEntity(
      id: 'application-${status.name}',
      bankSampahId: 'bank-1',
      bankSampahNama: 'Bank Sampah Melati',
      bankSampahKota: 'Bandung',
      bankSampahAlamat: 'Jl. Melati',
      status: status,
      isActive: isActive,
    );

/// The lead dev's rule: in the app the navigation sits at the bottom, in a
/// browser it sits on the left. So the shell picks the navigation *family* from
/// the platform, and uses width only to decide how much of the left-hand
/// navigation fits.
///
/// Choosing on width alone was wrong in both directions. A native phone held
/// sideways is wider than 840 and lost its bottom bar; a browser window
/// narrowed below 600 grew one.
void main() {
  Future<GoRouter> mountShell(
    WidgetTester tester, {
    required String role,
    required Size window,
    required bool isWeb,
    List<String> roles = const [],
    String initialLocation = '/home',
    ProfileNotifier? profile,
    NasabahApprovalState approvalState =
        const NasabahApprovalLoaded([_approved]),
    List<Override> extraOverrides = const [],
  }) async {
    tester.view.physicalSize = window;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final approval = TestNasabahApprovalNotifier(initialState: approvalState);

    final state = Authenticated(
      authEntity: AuthEntity(
        id: 'u1',
        name: 'Sari',
        email: 'sari@example.test',
        photoUrl: '',
        token: 'test',
        role: role,
        roles: roles,
        nextStep: 'dashboard',
      ),
    );
    final auth = authNotifierIn(state);

    final router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, __, shell) =>
              MainPage(navigationShell: shell, isWebOverride: isWeb),
          branches: [
            for (final path in [
              '/home',
              '/customers',
              '/prices',
              '/reports',
              '/schedule',
              '/riwayat',
              '/bank',
              '/profile'
            ])
              StatefulShellBranch(routes: [
                GoRoute(
                    path: path,
                    builder: (_, __) => Center(child: Text('body:$path'))),
              ]),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        nasabahApprovalProvider.overrideWith(() => approval),
        authenticationProvider.overrideWith(() => auth),
        // The shell watches the profile for its logo; mounts that do not care
        // about it answer the silent load without a data source.
        profileProvider.overrideWith(() => profile ?? SilentProfileNotifier()),
        ...extraOverrides,
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('direct history branch stays gated until membership is active',
      (tester) async {
    final cases = [
      (
        const NasabahApprovalLoaded([]),
        'Belum ada pengajuan',
      ),
      (
        NasabahApprovalLoaded([
          _membership(MembershipStatus.pending, isActive: false),
        ]),
        'Pengajuan sedang ditinjau',
      ),
      (
        NasabahApprovalLoaded([
          _membership(MembershipStatus.rejected, isActive: false),
        ]),
        'Pengajuan belum disetujui',
      ),
      (
        NasabahApprovalLoaded([
          _membership(MembershipStatus.approved, isActive: false),
        ]),
        'Keanggotaan belum aktif',
      ),
      (
        const NasabahApprovalLoaded([_approved]),
        'body:/riwayat',
      ),
    ];

    for (final (state, expected) in cases) {
      await mountShell(
        tester,
        role: 'nasabah',
        window: const Size(1440, 900),
        isWeb: true,
        initialLocation: '/riwayat',
        approvalState: state,
      );
      expect(find.text(expected), findsOneWidget, reason: '$state');
      if (expected != 'body:/riwayat') {
        expect(find.text('body:/riwayat'), findsNothing);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  group('opening Tabungan or Jadwal from the navigation', () {
    // Not available, so no consent dialog comes up; the fake still records.
    late FakeAnalyticsClient client;

    setUp(() => client = FakeAnalyticsClient(isAvailable: false));

    Future<void> open(WidgetTester tester, String role) => mountShell(tester,
        role: role,
        window: const Size(390, 844),
        isWeb: false,
        extraOverrides: [analyticsClientProvider.overrideWithValue(client)]);

    List<String> captured() => [
          for (final event in client.events)
            '${event.name} ${event.properties['sumber']}',
        ];

    testWidgets('is noted for a nasabah, once per move', (tester) async {
      await open(tester, 'nasabah');

      await tester.tap(find.text('Tabungan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jadwal'));
      await tester.pumpAndSettle();
      // Already there: tapping it again is not opening it.
      await tester.tap(find.text('Jadwal'));
      await tester.pumpAndSettle();

      expect(captured(), [
        'tabungan_dibuka navigasi',
        'kalender_jadwal_dibuka navigasi',
      ]);
    });

    testWidgets('is not noted for a pengurus', (tester) async {
      await open(tester, 'pengelola');

      await tester.tap(find.text('Jadwal'));
      await tester.pumpAndSettle();

      expect(find.text('body:/schedule'), findsOneWidget);
      expect(client.events, isEmpty);
    });
  });

  group('asking for consent to be recorded', () {
    late FakeAppStorage storage;
    late FakeAnalyticsClient client;

    setUp(() {
      storage = FakeAppStorage();
      client = FakeAnalyticsClient();
    });

    List<Override> analytics() => [
          analyticsClientProvider.overrideWithValue(client),
          analyticsConsentStoreProvider
              .overrideWithValue(AnalyticsConsentStore(storage)),
        ];

    testWidgets('a pengurus is asked once, and agreeing starts recording',
        (tester) async {
      await mountShell(tester,
          role: 'pengelola',
          window: const Size(390, 844),
          isWeb: false,
          extraOverrides: analytics());

      expect(
          find.text('Bantu kami meningkatkan pengalaman Anda'), findsOneWidget);
      await tester.tap(find.text('Setuju'));
      await tester.pumpAndSettle();

      expect(client.calls, ['start']);
      expect(
          find.text('Bantu kami meningkatkan pengalaman Anda'), findsNothing);
    });

    testWidgets('a nasabah is asked too, and nothing starts before they answer',
        (tester) async {
      await mountShell(tester,
          role: 'nasabah',
          window: const Size(390, 844),
          isWeb: false,
          extraOverrides: analytics());

      expect(
          find.text('Bantu kami meningkatkan pengalaman Anda'), findsOneWidget);
      expect(client.calls, isNot(contains('start')));
    });
  });

  group('the app always keeps its navigation at the bottom', () {
    testWidgets('a phone gets the bottom bar', (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(390, 844), isWeb: false);
      expect(find.byType(BottomNavigationBar), findsOneWidget);
      expect(find.byType(RoleNavigationRail), findsNothing);
    });

    testWidgets('a tablet keeps the bottom bar', (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(820, 1180), isWeb: false);
      expect(find.byType(BottomNavigationBar), findsOneWidget);
      expect(find.byType(RoleNavigationRail), findsNothing,
          reason: 'width must not turn the app into a desktop layout');
    });

    testWidgets('a phone held sideways keeps the bottom bar', (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(844, 390), isWeb: false);
      expect(find.byType(BottomNavigationBar), findsOneWidget);
      expect(find.byType(RoleNavigationRail), findsNothing,
          reason: 'this is the landscape bug: 844 is wide, but it is a phone');
    });
  });

  group('the browser always keeps its navigation on the left', () {
    testWidgets('a desktop window uses the rail', (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(1440, 900), isWeb: true);
      expect(find.byType(RoleNavigationRail), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing,
          reason: 'showing both would offer the same menu twice');
    });

    testWidgets('a tablet window uses the rail', (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(720, 900), isWeb: true);
      expect(find.byType(RoleNavigationRail), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing);
    });

    testWidgets('a phone browser moves the menu behind a button',
        (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(390, 844), isWeb: true);
      expect(find.byIcon(Icons.menu), findsOneWidget);
      expect(find.byType(RoleNavigationRail), findsNothing,
          reason: 'a 256px rail cannot share a 390px window with content');
      expect(find.byType(BottomNavigationBar), findsNothing,
          reason: 'a browser keeps its navigation on the left, not the bottom');
    });
  });

  group('navigating', () {
    testWidgets('the rail moves between branches', (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(1440, 900), isWeb: true);
      expect(find.text('body:/home'), findsOneWidget);

      await tester.tap(find.text('Nasabah'));
      await tester.pumpAndSettle();

      expect(find.text('body:/customers'), findsOneWidget);
    });

    testWidgets('the menu button opens a drawer that moves between branches',
        (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(390, 844), isWeb: true);

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      expect(find.byType(RoleNavigationDrawer), findsOneWidget);

      await tester.tap(find.text('Harga'));
      await tester.pumpAndSettle();

      expect(find.text('body:/prices'), findsOneWidget);
    });

    testWidgets('the mobile drawer matches the sidebar and opens the profile',
        (tester) async {
      final router = await mountShell(tester,
          role: 'pengelola', window: const Size(390, 844), isWeb: true);

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      expect(find.text('PILAH'), findsOneWidget);
      expect(find.text('MENU'), findsOneWidget);
      expect(find.text('Sari'), findsOneWidget);
      // The card says what it opens; the email moved to its tooltip.
      expect(find.text('Profil saya'), findsOneWidget);
      expect(find.byTooltip('sari@example.test'), findsOneWidget);

      await tester.tap(find.text('Sari'));
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/profile');
      expect(find.text('body:/profile'), findsOneWidget);
      expect(find.byIcon(Icons.menu), findsOneWidget,
          reason: 'the narrow-browser navigation stays available on profile');
    });

    testWidgets('widening the browser keeps the selected destination',
        (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(390, 844), isWeb: true);
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Harga'));
      await tester.pumpAndSettle();
      expect(find.text('body:/prices'), findsOneWidget);

      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpAndSettle();

      expect(find.byType(RoleNavigationRail), findsOneWidget);
      expect(find.text('body:/prices'), findsOneWidget,
          reason: 'a resize must not send the user back to the dashboard');
    });
  });

  /// Review finding from @HeraldoArman on PR #70.
  ///
  /// A staff profile route is branch 7, outside the five navigation
  /// destinations, so `selected` is negative and `main_page.dart` returns the
  /// shell raw. On the app that is exactly right — the bottom bar was never
  /// there. In a browser it means the rail, the drawer and `ContentBounds` all
  /// disappear, leaving a full-bleed page whose only way back is the browser's
  /// own back button.
  ///
  /// The guard itself is older than this PR (`04994da`, PIL-228); what this PR
  /// changed is that there is now left-hand navigation to lose.
  group('tapping the rail profile', () {
    /// How many times the back button has to be pressed to leave the pages
    /// that were pushed. Consumes the stack.
    Future<int> backPresses(WidgetTester tester, GoRouter router) async {
      var presses = 0;
      while (router.canPop() && presses < 10) {
        router.pop();
        await tester.pumpAndSettle();
        presses++;
      }
      return presses;
    }

    testWidgets('opens the profile from another page', (tester) async {
      final router = await mountShell(tester,
          role: 'pengelola', window: const Size(1280, 900), isWeb: true);

      await tester.tap(find.byKey(RoleNavigationRail.profileKey));
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/profile');
    });

    testWidgets('does not stack another profile page when already there',
        (tester) async {
      final router = await mountShell(tester,
          role: 'pengelola', window: const Size(1280, 900), isWeb: true);

      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byKey(RoleNavigationRail.profileKey));
        await tester.pumpAndSettle();
      }

      expect(await backPresses(tester, router), 0,
          reason: 'the profile is a destination of the shell, not a page '
              'pushed over it, so there is nothing to pop');
    });

    testWidgets('opening it keeps the rail and marks no other item',
        (tester) async {
      await mountShell(tester,
          role: 'pengelola',
          window: const Size(1280, 900),
          isWeb: true,
          initialLocation: '/customers');
      expect(
          tester
              .widget<NavigationRail>(find.byType(NavigationRail))
              .selectedIndex,
          1);

      await tester.tap(find.byKey(RoleNavigationRail.profileKey));
      await tester.pumpAndSettle();

      expect(find.byType(RoleNavigationRail), findsOneWidget);
      expect(
          tester
              .widget<NavigationRail>(find.byType(NavigationRail))
              .selectedIndex,
          isNull,
          reason: 'Nasabah must not stay highlighted behind the profile');
    });

    testWidgets('another rail item leads back out of the profile',
        (tester) async {
      final router = await mountShell(tester,
          role: 'pengelola',
          window: const Size(1280, 900),
          isWeb: true,
          initialLocation: '/profile');

      await tester.tap(find.text('Nasabah'));
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/customers');
    });
  });

  testWidgets('the rail logo returns to the home branch', (tester) async {
    final router = await mountShell(tester,
        role: 'pengelola',
        window: const Size(1280, 900),
        isWeb: true,
        initialLocation: '/customers');
    expect(
        tester
            .widget<NavigationRail>(find.byType(NavigationRail))
            .selectedIndex,
        1);

    await tester.tap(find.byKey(RoleNavigationRail.logoKey));
    await tester.pumpAndSettle();

    expect(
        tester
            .widget<NavigationRail>(find.byType(NavigationRail))
            .selectedIndex,
        0);
    expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/home');
  });

  group('a route outside the destinations keeps its navigation on web', () {
    testWidgets('the staff profile keeps the rail on a desktop window',
        (tester) async {
      await mountShell(tester,
          role: 'pengelola',
          window: const Size(1280, 900),
          isWeb: true,
          initialLocation: '/profile');

      expect(find.text('body:/profile'), findsOneWidget);
      expect(find.byType(RoleNavigationRail), findsOneWidget,
          reason: 'losing the whole shell leaves the browser back button as '
              'the only way out of the profile page');
    });

    testWidgets('nothing is marked selected on that route', (tester) async {
      await mountShell(tester,
          role: 'pengelola',
          window: const Size(1280, 900),
          isWeb: true,
          initialLocation: '/profile');

      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.selectedIndex, isNull,
          reason: 'the pengelola is not on Beranda, so highlighting Beranda '
              'would misreport where they are');
    });

    testWidgets('a narrow browser keeps the menu button', (tester) async {
      await mountShell(tester,
          role: 'pengelola',
          window: const Size(390, 844),
          isWeb: true,
          initialLocation: '/profile');

      expect(find.byIcon(Icons.menu), findsOneWidget,
          reason: 'the drawer is the narrow-browser form of the same shell');
    });

    testWidgets('the app is left exactly as it was', (tester) async {
      await mountShell(tester,
          role: 'pengelola',
          window: const Size(390, 844),
          isWeb: false,
          initialLocation: '/profile');

      expect(find.text('body:/profile'), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing,
          reason: 'parity with the behaviour before this PR: the bottom bar '
              'was never on the profile route, and web is the only gap');
    });
  });

  group('Pengumuman is not a destination on any form factor', () {
    testWidgets('the rail draws no Pengumuman destination', (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(1280, 900), isWeb: true);

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.text('Pengumuman'), findsNothing);
    });

    testWidgets('the app keeps five bottom tabs', (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(390, 844), isWeb: false);

      final bar =
          tester.widget<BottomNavigationBar>(find.byType(BottomNavigationBar));
      expect(bar.items.length, 5);
      expect(find.text('Pengumuman'), findsNothing);
    });
  });

  /// Guards the shared-helper extraction asked for in the same review: the
  /// fallback was only covered on the rail side, so the drawer could have
  /// drifted silently.
  group('both navigation headers name the bank sampah the same way', () {
    testWidgets('the drawer falls back when the name is missing',
        (tester) async {
      await mountShell(tester,
          role: 'pengelola', window: const Size(390, 844), isWeb: true);

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      expect(find.text('Bank Sampah'), findsOneWidget,
          reason: 'the session in this test carries no bankSampahNama');
    });
  });

  group('the bank logo reaches the shell from the profile', () {
    testWidgets('a loaded profile draws its logo in the rail header',
        (tester) async {
      final debugImage = FakeImageDownload.install();
      final profile = _LoadedProfileNotifier(BankSampahProfile(
        id: 'bank-1',
        nama: 'Bank Sampah Melati',
        alamat: 'Jl. Melati',
        kota: 'Depok',
        noHpPic: '+62812',
        status: 'active',
        fotoLogo: 'https://media.test/logo.png',
      ));
      await mountShell(tester,
          role: 'pengelola',
          window: const Size(1440, 900),
          isWeb: true,
          profile: profile);
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      debugImage.finish();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();

      final logos = tester
          .widgetList<Image>(find.byType(Image))
          .where((i) => i.image is NetworkImage)
          .toList();
      expect(logos, isNotEmpty,
          reason: 'the rail header shows the stored bank logo');
      expect((logos.first.image as NetworkImage).url,
          'https://media.test/logo.png');
      FakeImageDownload.uninstall();
    });

    testWidgets('a Pengurus whose profile never loaded is fetched silently',
        (tester) async {
      var loaded = 0;
      final profile = _CountingProfileNotifier((_) => loaded++);
      await mountShell(tester,
          role: 'pengelola',
          window: const Size(1440, 900),
          isWeb: true,
          profile: profile);
      await tester.pump();

      expect(loaded, 1,
          reason: 'the shell seeds the profile the session never opened');
    });

    testWidgets('a logo that arrives after the first frame still appears',
        (tester) async {
      final debugImage = FakeImageDownload.install();
      final profile = _CountingProfileNotifier((_) {});
      await mountShell(tester,
          role: 'pengelola',
          window: const Size(1440, 900),
          isWeb: true,
          profile: profile);

      profile.setStateForTest(const ProfileState(
        status: ProfileStatus.loaded,
        bankSampah: BankSampahProfile(
          id: 'bank-1',
          nama: 'Bank Sampah Melati',
          alamat: 'Jl. Melati',
          kota: 'Depok',
          noHpPic: '+62812',
          status: 'active',
          fotoLogo: 'https://media.test/late-logo.png',
        ),
      ));
      await tester.pump();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      debugImage.finish();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();

      final logos = tester
          .widgetList<Image>(find.byType(Image))
          .where((i) => i.image is NetworkImage)
          .map((i) => (i.image as NetworkImage).url)
          .toList();
      expect(logos, contains('https://media.test/late-logo.png'),
          reason: 'the shell must watch the profile, not read it once');
      FakeImageDownload.uninstall();
    });
  });

  /// The seam the rail and drawer tests cannot reach: they are handed a
  /// [RoleNavigationConfig] directly, so nothing checked that the shell builds
  /// one from the live session and the switch coordinator. A single-role shell
  /// must not even touch the coordinator, since reading it would construct one
  /// for an account that can never switch.
  group('the shell wires the role switch', () {
    late List<String> asked;
    late Completer<RoleSwitchSession> pending;
    late RoleSwitchCoordinator coordinator;

    const dual = AuthEntity(
      id: 'u1',
      name: 'Sari',
      email: 'sari@example.test',
      photoUrl: '',
      token: 'test',
      role: 'pengelola',
      roles: ['pengelola', 'nasabah'],
      nextStep: 'dashboard',
    );

    setUp(() {
      asked = <String>[];
      pending = Completer<RoleSwitchSession>();
      coordinator = RoleSwitchCoordinator(
        readSession: () => dual,
        requestRole: (role) {
          asked.add(role);
          return pending.future;
        },
        persistSession: (_, __) async {},
        resetRoleState: () {},
        publishSession: (_) => fail('the shell does not publish the session'),
      );
      // No explicit dispose: the ProviderScope owns the coordinator it
      // overrode.
    });

    Future<GoRouter> mountDual(WidgetTester tester,
            {List<String> roles = const []}) =>
        mountShell(
          tester,
          role: 'pengelola',
          roles: roles,
          window: const Size(1440, 900),
          isWeb: true,
          extraOverrides: [roleSwitchProvider.overrideWith((_) => coordinator)],
        );

    testWidgets('a dual-role rail switches into the role it offers',
        (tester) async {
      await mountDual(tester, roles: const ['pengelola', 'nasabah']);

      expect(find.text('Peran aktif'), findsOneWidget);
      await tester.tap(find.byKey(RoleSwitchNavTile.buttonKey));
      await tester.pump();

      expect(asked, ['nasabah']);
      // Mid-flight the shell passes the coordinator's busy flag down, so the
      // one control that moves the whole app cannot be fired twice.
      await tester.tap(find.byKey(RoleSwitchNavTile.buttonKey));
      await tester.pump();
      expect(asked, ['nasabah']);

      // The request is still in flight, so the tree comes down rather than
      // leaving a spinner animating past the end of the test.
      await tester.pumpWidget(const SizedBox.shrink());
    });

    /// Regression test for the card's cost in rail height. `NavigationRail`
    /// does not scroll its destinations, so the card pushed the rail's foot
    /// past the bottom of any window shorter than about 720 -- a browser
    /// maximised on a 768-pixel laptop screen, among others. An overflow fails
    /// a widget test on its own, so mounting the shell is the assertion; the
    /// card gives up its caption at this height and still offers the switch.
    testWidgets('a laptop-height window keeps the whole rail on screen',
        (tester) async {
      await mountShell(
        tester,
        role: 'pengelola',
        roles: const ['pengelola', 'nasabah'],
        window: const Size(1440, 680),
        isWeb: true,
        extraOverrides: [roleSwitchProvider.overrideWith((_) => coordinator)],
      );

      expect(find.text('Peran aktif'), findsNothing);
      await tester.tap(find.byKey(RoleSwitchNavTile.buttonKey));
      await tester.pump();
      expect(asked, ['nasabah']);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a single-role rail offers nothing', (tester) async {
      await mountDual(tester);

      expect(find.byKey(RoleSwitchNavTile.tileKey), findsNothing);
      expect(asked, isEmpty);
    });
  });
}

/// Counts silent loads so the shell's lazy profile seeding can be observed
/// without stubbing the three HTTP endpoints a full load reads.
class _CountingProfileNotifier extends TestProfileNotifier {
  _CountingProfileNotifier(this.onLoad) : super.noDataSource();

  final void Function(bool silent) onLoad;

  @override
  Future<void> load({bool silent = false, bool syncSession = false}) =>
      Future.sync(() => onLoad(silent));
}

/// Starts loaded with the stored logo, as though the session had opened the
/// profile page before reaching the shell.
class _LoadedProfileNotifier extends _CountingProfileNotifier {
  _LoadedProfileNotifier(BankSampahProfile bank) : super((_) {}) {
    _loadedBank = bank;
    _loaded = true;
  }

  bool _loaded = false;
  BankSampahProfile? _loadedBank;

  @override
  ProfileState build() => _loaded
      ? ProfileState(status: ProfileStatus.loaded, bankSampah: _loadedBank)
      : const ProfileState();
}
