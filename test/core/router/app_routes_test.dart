import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/domain/entities/nasabah_membership_entity.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/domain/use_cases/appeal_membership_usecase.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/pages/approval_bank_sampah_detail_page.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/widgets/bank_membership_panel.dart';
import 'package:pilah_mobile/features/beranda/presentation/pages/nasabah_bank_page.dart';
import 'package:pilah_mobile/features/jadwal/presentation/pages/jadwal_page.dart';
import 'package:pilah_mobile/features/draft_pencairan/domain/model/draft_pencairan.dart';
import 'package:pilah_mobile/features/draft_pencairan/presentation/pages/draft_editor_args.dart';
import 'package:pilah_mobile/features/draft_pencairan/presentation/pages/draft_editor_page.dart';
import 'package:pilah_mobile/features/draft_pencairan/presentation/pages/draft_list_page.dart';
import 'package:pilah_mobile/features/pengumuman/presentation/pages/pengumuman_detail_page.dart';
import 'package:pilah_mobile/features/pengumuman/presentation/pages/pengumuman_page.dart';
import 'package:pilah_mobile/features/pengumuman/presentation/pages/pengumuman_form_page.dart';
import 'package:pilah_mobile/features/pengumuman/presentation/pages/pengumuman_kelola_page.dart';
import 'package:pilah_mobile/features/draft_pencairan/presentation/pages/pilih_nasabah_pencairan_page.dart';
import 'package:pilah_mobile/features/pencairan/domain/model/pencairan.dart';
import 'package:pilah_mobile/features/pencairan/presentation/pages/edit_pencairan_page.dart';
import 'package:pilah_mobile/features/pencairan/presentation/pages/revisi_pencairan_page.dart';
import 'package:pilah_mobile/features/riwayat/presentation/pages/nasabah_history_screen.dart';
import 'package:pilah_mobile/services/di.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/router/app_locations.dart';
import 'package:pilah_mobile/core/router/app_router_config.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/forgot_password_page.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/login_page.dart';
import 'package:pilah_mobile/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:pilah_mobile/features/harga/domain/entities/harga_entity.dart';
import 'package:pilah_mobile/features/harga/presentation/pages/harga_page.dart';
import 'package:pilah_mobile/features/harga/presentation/pages/riwayat_harga_page.dart';
import 'package:pilah_mobile/features/nasabah/presentation/pages/nasabah_page.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/complete_profile_screen.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/invite_gate_page.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/pending_approval_screen.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/register_bank_sampah_screen.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/register_nasabah_screen.dart';
import 'package:pilah_mobile/features/profile/presentation/pages/profile_page.dart';
import 'package:pilah_mobile/features/superadmin/presentation/pages/superadmin_dashboard_screen.dart';
import 'package:pilah_mobile/features/transaksi/presentation/pages/laporan/laporan_page.dart';
import 'package:pilah_mobile/features/transaksi/presentation/pages/transaksi_baru_page.dart';

import '../../support/app_shell_support.dart';
import '../../support/draft_pencairan_support.dart';
import '../../support/stub_api.dart';

class _MockAppeal extends Mock implements AppealMembershipUseCase {}

class _SavingInviteStore extends InviteTokenStore {
  final pending = Completer<bool>();

  @override
  Future<bool> accept(String token, String bankName, {String? accountId}) =>
      pending.future;
}

const _otherInviteAccount = AuthEntity(
  id: 'other-account',
  name: 'Ayu Demo',
  email: 'ayu@example.test',
  photoUrl: '',
  token: 'demo-session',
  role: 'pengelola',
  roles: ['pengelola', 'nasabah'],
  nextStep: 'complete_profile',
);

void main() {
  late AppShell shell;
  late StubApi api;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    api = StubApi();
    shell = AppShell(api);
    await shell.registerDi();
  });

  tearDown(() => shell.unregisterDi());

  Future<GoRouter> boot(WidgetTester tester, {String? initialLocation}) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = AppRouterConfig.getRouter();
    router.go(initialLocation ?? '/login');
    await tester
        .pumpWidget(shell.wrap(MaterialApp.router(routerConfig: router)));
    await tester.pump();
    return router;
  }

  Future<void> visit(WidgetTester tester, GoRouter router, String path,
      {bool settle = true}) async {
    router.go(path);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // Pages with an endless animation (a progress spinner) never settle.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
  }

  group('a pengelola', () {
    setUp(() => shell.signedInAsRole('pengelola', bankStatus: 'active'));

    testWidgets('an activated session cannot reopen the role-selection gate',
        (tester) async {
      final router = await boot(tester);
      await visit(tester, router, '/select-role');

      expect(router.routeInformationProvider.value.uri.path, '/dashboard');
      expect(find.byType(DashboardPage), findsOneWidget);
      expect(find.text('Masuk sebagai'), findsNothing);
    });

    testWidgets('reaches every staff and onboarding page', (tester) async {
      final router = await boot(tester);
      final pages = <String, Type>{
        '/dashboard': DashboardPage,
        '/nasabah': NasabahPage,
        '/harga': HargaPage,
        '/laporan': LaporanPage,
        '/profile': ProfilePage,
        '/transaksi-baru': TransaksiBaruPage,
        '/forgot_password': ForgotPasswordPage,
        '/pending-approval': PendingApprovalScreen,
        '/register-nasabah': RegisterNasabahScreen,
        '/complete-profile': CompleteProfileScreen,
        '/register-bank-sampah': RegisterBankSampahScreen,
      };

      for (final entry in pages.entries) {
        await visit(tester, router, entry.key);
        expect(find.byType(entry.value), findsOneWidget, reason: entry.key);
      }
    });

    testWidgets('every pengumuman URL lands on the dashboard, not an error',
        (tester) async {
      // The redirect lands on the dashboard, so its own fetches need quiet
      // stubs.
      api.on('GET', '/api/v1/dashboard/stats', json: <String, dynamic>{});
      api.on('GET', '/api/v1/transaksi', json: {'results': []});
      api.on('GET', '/api/v1/pencairan',
          json: {'count': 0, 'next': null, 'results': []});
      final router = await boot(tester);

      for (final path in const [
        '/pengumuman',
        '/pengumuman/detail',
        '/pengumuman/kelola',
        '/pengumuman/kelola/ubah',
      ]) {
        await visit(tester, router, path);

        expect(find.byType(PengumumanPage), findsNothing, reason: path);
        expect(find.byType(PengumumanDetailPage), findsNothing, reason: path);
        expect(find.byType(PengumumanKelolaPage), findsNothing, reason: path);
        expect(find.byType(PengumumanFormPage), findsNothing, reason: path);
        // A deleted route would show go_router's "page not found" screen,
        // which PIL-392 forbids as much as it forbids the page itself.
        expect(find.byType(DashboardPage), findsOneWidget, reason: path);
        expect(router.routerDelegate.currentConfiguration.uri.path,
            isNot(startsWith('/pengumuman')),
            reason: path);
      }
    });

    testWidgets('can open the pencairan edit and revision pages',
        (tester) async {
      final router = await boot(tester);

      router.go(
        '/edit-pencairan',
        extra: const Pencairan(
          id: 'p1',
          nasabahNama: 'Budi',
          nominal: 50000,
          metode: MetodePencairan.tunai,
          tanggal: null,
          keterangan: '',
          status: 'tercatat',
          saldoSebelum: 100000,
          saldoSesudah: 50000,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EditPencairanPage), findsOneWidget);

      router.go('/riwayat-perubahan-pencairan', extra: 'p1');
      await tester.pumpAndSettle();
      expect(find.byType(RevisiPencairanPage), findsOneWidget);
    });

    testWidgets(
        'the pencairan edit and revision pages without their pencairan '
        '(a refreshed web tab) fall back to the laporan', (tester) async {
      final router = await boot(tester);

      await visit(tester, router, '/edit-pencairan');
      expect(find.byType(EditPencairanPage), findsNothing);
      expect(find.byType(LaporanPage), findsOneWidget);

      await visit(tester, router, '/riwayat-perubahan-pencairan');
      expect(find.byType(RevisiPencairanPage), findsNothing);
      expect(find.byType(LaporanPage), findsOneWidget);
    });

    testWidgets('can open the price history of a jenis sampah', (tester) async {
      final router = await boot(tester);

      router.go(
        '/riwayat-harga',
        extra: HargaEntity(
          id: 'j-1',
          kodeSampah: 'PLS-001',
          name: 'Botol PET',
          price: 3500,
          priceFormatted: 'Rp 3500',
          category: 'plastik',
          subtitle: '',
          badgeText: 'Anorganik',
          icon: Icons.recycling,
          iconColor: Colors.green,
          isActive: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RiwayatHargaPage), findsOneWidget);
      expect(find.text('Botol PET'), findsOneWidget);
    });

    testWidgets(
        'the price history without a jenis (a refreshed web tab) '
        'falls back to the harga list', (tester) async {
      final router = await boot(tester);

      await visit(tester, router, '/riwayat-harga');

      expect(find.byType(RiwayatHargaPage), findsNothing);
      expect(find.byType(HargaPage), findsOneWidget);
    });

    /// The dashboard every locked path falls back to does its own fetching.
    void stubDashboard() {
      api.on('GET', '/api/v1/dashboard/stats', json: <String, dynamic>{});
      api.on('GET', '/api/v1/transaksi', json: {'results': []});
      api.on('GET', '/api/v1/pencairan',
          json: {'count': 0, 'next': null, 'results': []});
    }

    testWidgets(
        'every draft pencairan URL lands on the dashboard, not an '
        'error', (tester) async {
      stubDashboard();
      final router = await boot(tester);

      for (final path in const [
        '/draft-pencairan',
        '/draft-pencairan/pilih',
        '/draft-pencairan/editor',
      ]) {
        await visit(tester, router, path);

        expect(find.byType(DraftListPage), findsNothing, reason: path);
        expect(find.byType(PilihNasabahPencairanPage), findsNothing,
            reason: path);
        expect(find.byType(DraftEditorPage), findsNothing, reason: path);
        // A deleted route would show go_router's "page not found" screen,
        // which PIL-392 forbids as much as it forbids the page itself.
        expect(find.byType(DashboardPage), findsOneWidget, reason: path);
        expect(router.routerDelegate.currentConfiguration.uri.path,
            isNot(startsWith('/draft-pencairan')),
            reason: path);
      }
    });

    testWidgets('a locked path redirects by name as well as by URL',
        (tester) async {
      // The lock keeps the real route's name, so navigation that asks for a
      // route by name lands on the dashboard too. Without the name,
      // `goNamed` throws `GoError: no route with name` - a crash where the
      // lock promises a redirect. Nothing in lib/ navigates by name today;
      // this holds the stub to the promise for whatever does later.
      stubDashboard();
      final router = await boot(tester);

      router.goNamed(DraftListPage.route);
      await tester.pumpAndSettle();

      expect(find.byType(DraftListPage), findsNothing);
      expect(find.byType(DashboardPage), findsOneWidget);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/dashboard');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a saved draft cannot be continued from its id either',
        (tester) async {
      // The lock sits in front of the guard: args that used to open the
      // editor - a ?id= a refreshed tab carries, or a draft in extra - do
      // not get past it, and nothing is fetched for them.
      stubDashboard();
      api.on('GET', '/api/v1/draft-pencairan/d-1', json: draftJson());
      final router = await boot(tester);

      router.go(
        '/draft-pencairan/editor?id=d-1',
        extra: const DraftEditorArgs.lanjutkan('d-1'),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DraftEditorPage), findsNothing);
      expect(find.text('Cair Oktober'), findsNothing);
      expect(find.byType(DashboardPage), findsOneWidget);
    });

    testWidgets('a new draft in extra cannot open the editor', (tester) async {
      stubDashboard();
      final router = await boot(tester);

      router.go(
        '/draft-pencairan/editor',
        extra: const DraftEditorArgs.baru([
          Kandidat(id: 'n-1', kode: 'NAS-1', nama: 'Ahmad', saldo: 1000),
        ]),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DraftEditorPage), findsNothing);
      expect(find.text('Ahmad'), findsNothing);
      expect(find.byType(DashboardPage), findsOneWidget);
    });

    testWidgets('the editor without a draft does not bounce through the list',
        (tester) async {
      // Its own guard sends it to the draft list, which is locked too. The
      // lock replaces that guard rather than running before it, so there is
      // one redirect to the dashboard, not a chain through a locked path.
      stubDashboard();
      final router = await boot(tester);

      await visit(tester, router, '/draft-pencairan/editor');

      expect(find.byType(DraftListPage), findsNothing);
      expect(find.byType(DraftEditorPage), findsNothing);
      expect(find.byType(DashboardPage), findsOneWidget);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/dashboard');
    });

    testWidgets('opens the jadwal page, honouring a date in the link',
        (tester) async {
      final router = await boot(tester);

      await visit(tester, router, '/jadwal?date=2026-10-12');

      expect(find.byType(JadwalPage), findsOneWidget);
      expect(tester.widget<JadwalPage>(find.byType(JadwalPage)).customerMode,
          isFalse);
    });

    testWidgets('still reaches the setoran panel route', (tester) async {
      // The panel is now staff-gated by its parent path. Without the entry
      // argument it still falls back to the page behind it rather than being
      // refused outright.
      final router = await boot(tester);

      await visit(tester, router, '/transaksi-baru/panel');

      expect(router.routerDelegate.currentConfiguration.uri.path,
          TransaksiBaruPage.route);
    });

    testWidgets('is kept off the customer-only pages', (tester) async {
      final router = await boot(tester);

      for (final path in ['/riwayat', '/bank-sampah']) {
        await visit(tester, router, path);
        expect(find.byType(DashboardPage), findsOneWidget, reason: path);
      }
    });

    testWidgets(
        'a rejected bank sampah opens the registration in re-apply mode',
        (tester) async {
      shell.signedInAsRole('pengelola', bankStatus: 'rejected');
      final router = await boot(tester);

      await visit(tester, router, '/register-bank-sampah');

      expect(
          tester
              .widget<RegisterBankSampahScreen>(
                  find.byType(RegisterBankSampahScreen))
              .isRejectedReapplication,
          isTrue);
    });

    testWidgets('a warm browser invite waits for an explicit decision',
        (tester) async {
      stubDashboard();
      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});
      api.on('POST', '/api/v1/invites/accept',
          json: {'next_step': 'dashboard', 'nama': 'Bank Cempaka'});
      final router = await boot(tester, initialLocation: '/dashboard');
      await tester.pumpAndSettle();

      await visit(tester, router, '/invite/web-token-9?bank=Nama Palsu');

      final semantics = tester.ensureSemantics();
      await tester.pump();
      final bankHeading =
          tester.getSemantics(find.text('Bank Cempaka')).getSemanticsData();
      semantics.dispose();
      expect(bankHeading.label, 'Bank Cempaka');
      expect(bankHeading.headingLevel, 1);
      expect(find.text('Nama Palsu'), findsNothing);
      expect(find.text('Lanjutkan dengan akun yang sedang Anda gunakan.'),
          findsOneWidget);
      expect(shell.invites.hasToken, isFalse);
      expect(
          api.requests
              .where((r) => r.path.contains('/invites/'))
              .map((r) => r.path),
          ['/api/v1/invites/preview']);
      expect(api.requests.last.json, {'token': 'web-token-9'});
      expect(api.requests.last.headers, isNot(contains('Authorization')));

      await tester.tap(find.text('Terima undangan'));
      await tester.pumpAndSettle();

      final accept =
          api.requests.singleWhere((r) => r.path.endsWith('/invites/accept'));
      expect(accept.headers['Authorization'], 'Bearer token-123');
      expect(shell.invites.hasToken, isFalse);
      expect(find.byType(DashboardPage), findsOneWidget);
    });
  });

  group('a superadmin', () {
    testWidgets('is sent to the superadmin dashboard from protected pages',
        (tester) async {
      shell.signedInAsRole('superadmin', step: 'superadmin_dashboard');
      final router = await boot(tester);

      for (final path in ['/dashboard', '/nasabah', '/profile', '/riwayat']) {
        await visit(tester, router, path);
        expect(find.byType(SuperAdminDashboardScreen), findsOneWidget,
            reason: path);
      }
    });

    testWidgets('can open the superadmin route directly', (tester) async {
      shell.signedInAsRole('superadmin', step: 'superadmin_dashboard');
      final router = await boot(tester);

      await visit(tester, router, '/superadmin-dashboard');

      expect(find.byType(SuperAdminDashboardScreen), findsOneWidget);
    });
  });

  group('a nasabah', () {
    setUp(() => shell.signedInAsRole('nasabah', step: 'nasabah_dashboard'));

    testWidgets('is bounced from the staff pages to the home', (tester) async {
      final router = await boot(tester);

      for (final path in [
        '/nasabah',
        '/harga',
        '/laporan',
        '/transaksi-baru'
      ]) {
        await visit(tester, router, path);
        expect(find.byType(DashboardPage), findsNothing, reason: path);
        expect(find.byType(NasabahPage), findsNothing, reason: path);
      }
    });

    testWidgets('cannot reach the staff pages that sat outside the guard',
        (tester) async {
      // None of these were in the guard's staff set, so each one opened for a
      // nasabah: the setoran panel is a child path, the superadmin dashboard
      // was never listed, and the two `extra`-guarded pages only checked
      // whether they had their argument, not who was asking.
      final router = await boot(tester);

      for (final path in const [
        '/transaksi-baru/panel',
        '/superadmin-dashboard',
        '/edit-pencairan',
        '/riwayat-harga',
      ]) {
        await visit(tester, router, path);
        expect(router.routerDelegate.currentConfiguration.uri.path,
            AppLocations.dashboard,
            reason: path);
      }
    });

    testWidgets('reaches the customer pages', (tester) async {
      final router = await boot(tester);

      await visit(
          tester, router, '/riwayat?keanggotaan_id=m1&filter=pencairan');
      expect(find.byType(NasabahHistoryScreen), findsOneWidget);

      // The bank page is a shell branch no navigation destination points at,
      // so the shell offers a way back instead of rendering it.
      await visit(tester, router, '/bank-sampah');
      expect(find.text('Kembali ke Beranda'), findsOneWidget);
      expect(find.byType(NasabahBankPage), findsNothing);

      await visit(tester, router, '/approval-bank-sampah');
      expect(find.byType(BankMembershipPanel), findsOneWidget);

      // PIL-539: applying to another bank sampah from Bank sampah saya.
      await visit(tester, router, '/ajukan-bank-sampah');
      expect(find.text('Ajukan bank sampah baru'), findsOneWidget);

      di.registerFactory<AppealMembershipUseCase>(() => _MockAppeal());
      addTearDown(() => di.unregister<AppealMembershipUseCase>());
      router.go(
        '/approval-bank-sampah/detail',
        extra: const NasabahMembershipEntity(
          id: 'm1',
          bankSampahId: 'b1',
          bankSampahNama: 'Bank Melati',
          bankSampahKota: 'Bandung',
          bankSampahAlamat: 'Jl. Melati',
          status: MembershipStatus.pending,
          isActive: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ApprovalBankSampahDetailPage), findsOneWidget);

      // The router is a process-wide singleton; leave it somewhere harmless.
      await visit(tester, router, '/forgot_password');
    });

    testWidgets('sees the jadwal page in customer mode', (tester) async {
      final router = await boot(tester);

      await visit(tester, router, '/jadwal');

      expect(tester.widget<JadwalPage>(find.byType(JadwalPage)).customerMode,
          isTrue);
    });

    testWidgets('pengumuman URLs no longer open a page for a nasabah',
        (tester) async {
      final router = await boot(tester);

      for (final path in const [
        '/pengumuman?keanggotaan_id=m1',
        '/pengumuman/detail'
      ]) {
        await visit(tester, router, path);

        expect(find.byType(PengumumanPage), findsNothing, reason: path);
        expect(find.byType(PengumumanDetailPage), findsNothing, reason: path);
        expect(router.routerDelegate.currentConfiguration.uri.path,
            isNot(startsWith('/pengumuman')),
            reason: path);
      }
    });

    testWidgets('/nasabah-dashboard is an alias of the home', (tester) async {
      final router = await boot(tester);

      await visit(tester, router, '/nasabah-dashboard');

      expect(router.routerDelegate.currentConfiguration.uri.path, '/dashboard');
    });
  });

  group('without a recognised role', () {
    testWidgets('protected pages fall back to the login page', (tester) async {
      shell.signedInAsRole('tamu');
      final router = await boot(tester);

      await visit(tester, router, '/dashboard');

      expect(find.byType(LoginPage), findsOneWidget);
    });

    testWidgets('the role chooser route builds its page', (tester) async {
      shell.signedInAs(Unauthenticated());
      final router = await boot(tester);

      await visit(tester, router, '/choose-role');

      expect(router.routerDelegate.currentConfiguration.uri.path, isNotEmpty);
    });

    testWidgets('a signed-out visitor is not redirected by role',
        (tester) async {
      shell.signedInAs(Unauthenticated());
      final router = await boot(tester);

      await visit(tester, router, '/login');

      expect(find.byType(LoginPage), findsOneWidget);
    });

    testWidgets('accepting a native link keeps the bank through signup',
        (tester) async {
      shell.signedInAs(Unauthenticated());
      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});
      final router = await boot(tester);
      await visit(tester, router, '/invite?token=abc');

      expect(shell.invites.token, isNull);
      expect(find.text('Bank Cempaka'), findsOneWidget);
      expect(
          find.text(
              'Anda akan melanjutkan pendaftaran atau masuk ke akun PILAH.'),
          findsOneWidget);
      await tester.tap(find.text('Terima undangan'));
      await tester.pumpAndSettle();

      expect(find.text('Daftar Akun'), findsOneWidget);
      expect(find.text('Bank Cempaka'), findsOneWidget);
      expect(find.text('Masuk dengan Google'), findsOneWidget);
      expect(find.text('Masuk dengan Email'), findsOneWidget);
      expect(shell.invites.token, 'abc');

      shell.signedInAs(AuthenticationLoading());
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      shell.signedInAs(GoogleRegistrationPending(
        registration: GoogleRegistrationRequired(
          registrationToken: 'registration-token',
          expiresIn: 600,
          name: 'Ayu Demo',
          email: 'ayu@example.test',
          photoUrl: '',
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Daftar Akun'), findsOneWidget);
      expect(find.textContaining('Bank Cempaka'), findsOneWidget);
      expect(find.text('Nasabah'), findsNothing);
      for (final checkbox in find.byType(Checkbox).evaluate().toList()) {
        await tester
            .tap(find.byElementPredicate((element) => element == checkbox));
        await tester.pump();
      }
      await tester.tap(find.text('Lanjutkan'));
      expect(shell.auth.lastRole, GoogleRegistrationRole.pengelola);

      shell.signedInAsRole('pengelola', step: 'complete_profile');
      await tester.pumpAndSettle();
      expect(find.byType(CompleteProfileScreen), findsOneWidget);
      expect(find.textContaining('Bank Cempaka'), findsOneWidget);
      expect(find.text('Simpan & Masuk Dashboard'), findsOneWidget);
      expect(api.requests.map((r) => r.path), ['/api/v1/invites/preview']);
    });

    testWidgets(
        'password sign-in can retry then redeem the accepted invite once',
        (tester) async {
      shell.signedInAs(Unauthenticated());
      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});
      api.on('POST', '/api/v1/invites/accept',
          json: {'next_step': 'dashboard', 'nama': 'Bank Cempaka'});
      api.delay('POST', '/api/v1/invites/accept', const Duration(seconds: 2));
      final router = await boot(tester, initialLocation: '/invite/email-demo');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terima undangan'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('login-email-field')),
          ' demo@example.test ');
      await tester.enterText(
          find.byKey(const ValueKey('login-password-field')), 'demo-password');
      await tester.pump();
      final submit = find.byKey(const ValueKey('login-email-submit'));
      await tester.tap(submit);
      expect(shell.auth.lastEmail, 'demo@example.test');
      expect(shell.auth.lastPassword, 'demo-password');
      shell.signedInAs(AuthenticationFailure(message: 'Kata sandi salah.'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Kata sandi salah.'), findsOneWidget);
      expect(router.routerDelegate.currentConfiguration.uri.path,
          '/invite-registration');
      expect(shell.invites.hasToken, isTrue);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.tap(submit);
      expect(
          shell.auth.calls.where((call) => call == 'postLogin'), hasLength(2));

      shell.signedInAsRole('pengelola', bankStatus: 'active');
      await tester.pump();
      await tester.pump();
      expect(router.routerDelegate.currentConfiguration.uri.toString(),
          '/invite-processing');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(api.requests.where((r) => r.path.endsWith('/invites/accept')),
          hasLength(1));
      expect(router.routerDelegate.currentConfiguration.uri.path, '/dashboard');
      expect(shell.invites.hasToken, isFalse);
    });

    for (final startupPath in ['/splash', '/invite-registration']) {
      testWidgets('a fresh launch at $startupPath resumes explicit consent',
          (tester) async {
        shell.signedInAs(Unauthenticated());
        api.on('POST', '/api/v1/invites/preview',
            json: {'bank_sampah_nama': 'Bank Cempaka'});
        final messenger = tester.binding.defaultBinaryMessenger;
        final updates = <Map<Object?, Object?>>[];
        messenger.setMockMethodCallHandler(SystemChannels.navigation,
            (call) async {
          if (call.method == 'routeInformationUpdated') {
            updates.add(call.arguments as Map<Object?, Object?>);
          }
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(
            SystemChannels.navigation, null));
        final router =
            await boot(tester, initialLocation: '/invite/reload-demo');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Terima undangan'));
        await tester.pumpAndSettle();
        expect(router.routerDelegate.currentConfiguration.uri.toString(),
            '/invite-registration');

        expect(updates.last['uri'], '/invite-registration');
        expect(updates.last['replace'], isTrue);
        expect(
            updates.last['state'].toString(), isNot(contains('reload-demo')));

        await di.unregister<InviteTokenStore>();
        di.registerSingleton(InviteTokenStore());
        shell.auth.restoredState = Unauthenticated();
        shell.signedInAs(AuthenticationInitial());
        await visit(tester, router, startupPath);

        expect(find.text('Bank Cempaka'), findsOneWidget);
        expect(router.routerDelegate.currentConfiguration.uri.toString(),
            '/invite-registration');
        expect(api.requests.map((r) => r.path), ['/api/v1/invites/preview']);
      });
    }

    for (final (restored, destination) in [
      (Unauthenticated(), '/login'),
      (Authenticated(authEntity: _otherInviteAccount), '/complete-profile'),
      (RoleSelectionRequired(authEntity: _otherInviteAccount), '/select-role'),
    ]) {
      testWidgets('cold $destination cannot claim another account’s invite',
          (tester) async {
        await shell.invites.accept('accepted-demo', 'Bank Cempaka',
            accountId: 'original-account');
        await di.unregister<InviteTokenStore>();
        final store = InviteTokenStore();
        di.registerSingleton(store);
        shell.auth.restoredState = restored;
        final router =
            await boot(tester, initialLocation: '/invite-registration');
        await tester.pumpAndSettle();

        expect(
            router.routerDelegate.currentConfiguration.uri.path, destination);
        expect(find.textContaining('Bank Cempaka'), findsNothing);
        expect(store.hasToken, isFalse);
        expect(api.requests.where((r) => r.path.endsWith('/invites/accept')),
            isEmpty);
      });
    }

    for (final (state, destination) in [
      (Unauthenticated(), '/login'),
      (Authenticated(authEntity: _otherInviteAccount), '/complete-profile'),
    ]) {
      testWidgets(
          'account changes in the live flow clear earlier consent ($destination)',
          (tester) async {
        shell.signedInAsRole('pengelola', step: 'complete_profile');
        final router = await boot(tester);
        await shell.invites
            .accept('accepted-demo', 'Bank Cempaka', accountId: 'u1');
        await visit(tester, router, '/complete-profile');
        expect(find.textContaining('Bank Cempaka'), findsOneWidget);

        shell.signedInAs(state);
        await visit(tester, router, '/complete-profile');
        expect(
            router.routerDelegate.currentConfiguration.uri.path, destination);
        expect(find.textContaining('Bank Cempaka'), findsNothing);
        expect(shell.invites.hasToken, isFalse);
      });
    }

    testWidgets('a signed-out visit cannot continue another account’s consent',
        (tester) async {
      shell.signedInAs(Unauthenticated());
      final router = await boot(tester);
      await shell.invites.accept('accepted-demo', 'Bank Cempaka',
          accountId: 'original-account');
      await visit(tester, router, '/invite-registration');

      expect(router.routerDelegate.currentConfiguration.uri.path, '/login');
      expect(find.text('Bank Cempaka'), findsNothing);
      expect(shell.invites.hasToken, isFalse);
    });

    testWidgets('a late persistence result cannot reopen an exited decision',
        (tester) async {
      await di.unregister<InviteTokenStore>();
      final store = _SavingInviteStore();
      di.registerSingleton<InviteTokenStore>(store);
      shell.signedInAs(Unauthenticated());
      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});
      final router = await boot(tester, initialLocation: '/invite/slow-save');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terima undangan'));
      await tester.pump();

      await visit(tester, router, '/forgot_password');
      store.pending.complete(true);
      await tester.pumpAndSettle();

      expect(find.byType(ForgotPasswordPage), findsOneWidget);
      expect(store.hasToken, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an account change while saving invalidates the decision',
        (tester) async {
      const storage = FlutterSecureStorage();
      const key = 'pilah.accepted_invite';
      shell.signedInAs(Unauthenticated());
      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});
      final router =
          await boot(tester, initialLocation: '/invite/account-change');
      await tester.pumpAndSettle();
      void switchAccount(String? value) {
        if (value != null) shell.signedInAsRole('pengelola');
      }

      storage.registerListener(key: key, listener: switchAccount);
      addTearDown(
          () => storage.unregisterListener(key: key, listener: switchAccount));
      await tester.tap(find.text('Terima undangan'));
      await tester.pumpAndSettle();

      expect(find.text('Persetujuan belum tersimpan. Silakan coba lagi.'),
          findsOneWidget);
      expect(router.routerDelegate.currentConfiguration.uri.path,
          '/invite/account-change');
      expect(shell.invites.hasToken, isFalse);
      expect(await storage.read(key: key), isNull);
      expect(api.requests.map((r) => r.path), ['/api/v1/invites/preview']);
    });

    testWidgets('a failed keystore write leaves the decision open to retry',
        (tester) async {
      const storage = FlutterSecureStorage();
      const key = 'pilah.accepted_invite';
      void failWrite(String? value) {
        if (value != null) throw StateError('demo keystore failure');
      }

      storage.registerListener(key: key, listener: failWrite);
      addTearDown(
          () => storage.unregisterListener(key: key, listener: failWrite));
      shell.signedInAs(Unauthenticated());
      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});
      final router =
          await boot(tester, initialLocation: '/invite/write-failure');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terima undangan'));
      await tester.pumpAndSettle();

      expect(find.text('Persetujuan belum tersimpan. Silakan coba lagi.'),
          findsOneWidget);
      expect(shell.invites.hasToken, isFalse);
      expect(await storage.read(key: key), isNull);

      storage.unregisterListener(key: key, listener: failWrite);
      await tester.tap(find.text('Terima undangan'));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path,
          '/invite-registration');
    });

    testWidgets('unrelated navigation discards consent before a fresh launch',
        (tester) async {
      shell.signedInAs(Unauthenticated());
      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});
      final router = await boot(tester, initialLocation: '/invite/exit-demo');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terima undangan'));
      await tester.pumpAndSettle();
      await visit(tester, router, '/forgot_password');

      expect(shell.invites.hasToken, isFalse);
      final fresh = InviteTokenStore();
      await fresh.restore();
      expect(fresh.hasToken, isFalse);
    });

    testWidgets('declining does not carry an earlier invite into login',
        (tester) async {
      shell.signedInAs(Unauthenticated());
      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});
      final router = await boot(tester);
      await visit(tester, router, '/invite/earlier-token');
      await tester.tap(find.text('Terima undangan'));
      await tester.pumpAndSettle();
      expect(shell.invites.token, 'earlier-token');

      await visit(tester, router, '/invite?token=declined-token');
      await tester.tap(find.text('Tolak undangan'));
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(shell.invites.hasToken, isFalse);
      expect(shell.invites.bankName, isNull);
      await visit(tester, router, '/invite-registration');
      expect(find.text('Daftar Akun'), findsNothing);

      // Back can reopen a shared link, but it still requires a fresh decision.
      await visit(tester, router, '/invite?token=declined-token');
      expect(find.text('Terima undangan'), findsOneWidget);
      expect(shell.invites.hasToken, isFalse);
      expect(api.requests.map((r) => r.path),
          List.filled(3, '/api/v1/invites/preview'));
    });

    for (final status in [429, 503]) {
      testWidgets('a $status preview offers a retry without accepting',
          (tester) async {
        shell.signedInAs(Unauthenticated());
        api.on('POST', '/api/v1/invites/preview', status: status, json: {});
        final router = await boot(tester);
        await visit(tester, router, '/invite/retry-demo');
        expect(find.text('Coba lagi'), findsOneWidget);
        expect(find.text('Terima undangan'), findsNothing);
        expect(shell.invites.hasToken, isFalse);
      });
    }

    testWidgets('a failed preview can be retried without accepting it',
        (tester) async {
      shell.signedInAs(Unauthenticated());
      api.fail('POST', '/api/v1/invites/preview');
      final router = await boot(tester);
      await visit(tester, router, '/invite/preview-retry');
      expect(find.text('Undangan tidak dapat dibuka.'), findsOneWidget);
      expect(find.text('Terima undangan'), findsNothing);
      expect(shell.invites.hasToken, isFalse);

      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(find.text('Bank Cempaka'), findsOneWidget);
      expect(shell.invites.hasToken, isFalse);
      expect(api.requests.map((r) => r.path),
          List.filled(2, '/api/v1/invites/preview'));
    });

    testWidgets('leaving registration cancels the accepted invite',
        (tester) async {
      shell.signedInAs(Unauthenticated());
      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});
      final router = await boot(tester);
      await visit(tester, router, '/invite/token-for-cancel');
      await tester.tap(find.text('Terima undangan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batalkan pendaftaran'));
      await tester.pumpAndSettle();

      expect(shell.invites.hasToken, isFalse);
      await visit(tester, router, '/invite-registration');
      expect(find.text('Masuk dengan Email'), findsOneWidget);
      expect(api.requests.map((r) => r.path), ['/api/v1/invites/preview']);
    });

    testWidgets('a missing token never sends a preview request',
        (tester) async {
      shell.signedInAs(Unauthenticated());
      final router = await boot(tester);
      await visit(tester, router, '/invite?token=%20');
      expect(find.text('Tautan undangan tidak valid atau sudah kedaluwarsa.'),
          findsOneWidget);
      expect(find.text('Coba lagi'), findsNothing);
      expect(find.text('Terima undangan'), findsNothing);
      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(api.requests, isEmpty);
    });

    for (final (status, payload) in <(int, Object)>[
      (400, {'error': 'Tautan undangan sudah kedaluwarsa'}),
      (200, {'bank_sampah_nama': ' '}),
      (200, {'nama': 'Nama palsu'}),
    ]) {
      testWidgets('invalid preview ($status, $payload) offers no decision',
          (tester) async {
        shell.signedInAs(Unauthenticated());
        api.on('POST', '/api/v1/invites/preview',
            status: status, json: payload);
        final router = await boot(tester);
        await visit(tester, router, '/invite/bad-token');
        expect(
            find.text(status == 400
                ? 'Tautan undangan tidak valid atau sudah kedaluwarsa.'
                : 'Undangan tidak dapat dibuka.'),
            findsOneWidget);
        if (status == 400) expect(find.text('Coba lagi'), findsNothing);
        expect(find.text('Terima undangan'), findsNothing);
        expect(api.requests.map((r) => r.path), ['/api/v1/invites/preview']);
        expect(shell.invites.hasToken, isFalse);
      });
    }

    testWidgets(
        'an account still choosing a session role sees the decision first',
        (tester) async {
      const user = AuthEntity(
          name: 'Ayu Demo',
          email: 'ayu@example.test',
          photoUrl: '',
          token: 'demo-session',
          role: 'pengelola',
          roles: ['pengelola', 'nasabah']);
      shell.signedInAs(RoleSelectionRequired(authEntity: user));
      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});
      final router = await boot(tester, initialLocation: '/invite/role-token');
      await tester.pumpAndSettle();
      expect(find.text('Lanjutkan dengan akun yang sedang Anda gunakan.'),
          findsOneWidget);
      await tester.tap(find.text('Terima undangan'));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/select-role');
      expect(shell.invites.token, 'role-token');
      expect(find.text('Bank Cempaka'), findsOneWidget);
      await visit(tester, router, '/complete-profile');
      expect(router.routeInformationProvider.value.uri.path, '/select-role');

      shell.signedInAsRole('pengelola', step: 'complete_profile');
      await tester.pumpAndSettle();
      await visit(tester, router, '/invite-processing');
      expect(find.byType(CompleteProfileScreen), findsOneWidget);
      expect(find.textContaining('Bank Cempaka'), findsOneWidget);
      expect(api.requests.map((r) => r.path), ['/api/v1/invites/preview']);
    });

    testWidgets('a cold invite restores the saved account before the choice',
        (tester) async {
      shell.auth.restoredState = Authenticated(
        authEntity: const AuthEntity(
            name: 'Ayu Demo',
            email: 'ayu@example.test',
            photoUrl: '',
            token: 'demo-session',
            role: 'pengelola',
            nextStep: 'dashboard'),
      );
      api.on('POST', '/api/v1/invites/preview',
          json: {'bank_sampah_nama': 'Bank Cempaka'});

      await boot(tester, initialLocation: '/invite?token=cold-start-token');
      await tester.pumpAndSettle();

      expect(shell.auth.calls, ['checkSession']);
      expect(find.text('Bank Cempaka'), findsOneWidget);
      expect(find.text('Lanjutkan dengan akun yang sedang Anda gunakan.'),
          findsOneWidget);
      expect(shell.invites.hasToken, isFalse);
      expect(api.requests.map((r) => r.path), ['/api/v1/invites/preview']);
    });
  });

  group('invites for other roles', () {
    for (final (role, step) in [
      ('superadmin', 'superadmin_dashboard'),
      ('nasabah', 'register_nasabah'),
    ]) {
      testWidgets('explains why a $role at $step cannot accept',
          (tester) async {
        shell.signedInAsRole(role, step: step);
        api.on('POST', '/api/v1/invites/preview',
            json: {'bank_sampah_nama': 'Bank Cempaka'});
        final router = await boot(tester, initialLocation: '/invite/role-demo');
        await tester.pumpAndSettle();

        expect(find.text('Bank Cempaka'), findsOneWidget);
        expect(find.textContaining('Akun ini belum dapat menerima undangan'),
            findsOneWidget);
        expect(find.text('Terima undangan'), findsNothing);
        expect(shell.invites.hasToken, isFalse);
        expect(api.requests.map((r) => r.path), ['/api/v1/invites/preview']);

        await tester.tap(find.text('Kembali'));
        await tester.pumpAndSettle();
        expect(router.routerDelegate.currentConfiguration.uri.path,
            role == 'nasabah' ? '/register-nasabah' : '/superadmin-dashboard');
      });
    }

    for (final role in ['nasabah', 'superadmin']) {
      testWidgets('are discarded for a $role', (tester) async {
        shell.signedInAsRole(role);
        final router = await boot(tester);
        shell.invites.save('tok');

        await visit(tester, router, '/forgot_password');

        expect(shell.invites.token, isNull);
      });
    }

    testWidgets('a pengelola on the target page is not redirected again',
        (tester) async {
      shell.signedInAsRole('pengelola',
          step: 'dashboard', bankStatus: 'active');
      final router = await boot(tester);
      shell.invites.save('tok');

      await visit(tester, router, '/invite-processing');

      expect(find.byType(InviteGatePage), findsNothing,
          reason: 'the gate redeems and leaves');
    });
  });
}
