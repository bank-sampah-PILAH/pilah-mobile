import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/transaksi/data/repositories/aktivitas_repository_impl.dart';
import 'package:pilah_mobile/features/transaksi/domain/use_cases/get_aktivitas_usecase.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:pilah_mobile/features/dashboard/presentation/providers/recent_activity_provider.dart';
import 'package:pilah_mobile/features/profile/presentation/providers/profile_provider.dart';
import 'package:pilah_mobile/features/transaksi/domain/use_cases/get_transaksi_usecase.dart';
import 'package:pilah_mobile/features/transaksi/presentation/providers/riwayat_aktivitas_provider.dart';
import 'package:pilah_mobile/features/transaksi/data/datasources/transaksi_remote_data_source_impl.dart';
import 'package:pilah_mobile/features/transaksi/data/repositories/transaksi_repository_impl.dart';
import 'package:pilah_mobile/features/transaksi/domain/use_cases/export_transaksi_usecase.dart';
import 'package:pilah_mobile/features/transaksi/presentation/pages/transaksi_baru_page.dart';
import 'package:pilah_mobile/features/transaksi/presentation/widgets/setoran_form_view.dart';
import 'package:pilah_mobile/features/transaksi/presentation/widgets/item_setoran_card.dart';
import 'package:pilah_mobile/features/transaksi/presentation/widgets/pilih_nasabah_section.dart';
import 'package:pilah_mobile/features/transaksi/presentation/widgets/transaksi_berhasil_panel.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../../../support/dashboard_support.dart';
import '../../../../support/fake_analytics_client.dart';
import '../../../../support/harga_support.dart';
import '../../../../support/nasabah_support.dart';
import '../../../../support/pencairan_support.dart';
import '../../../../support/profile_support.dart';
import '../../../../support/pump_app.dart';
import '../../../../support/stub_api.dart';
import '../../../../support/transaksi_support.dart';

class _MockUrlLauncher extends Mock
    with MockPlatformInterfaceMixin
    implements UrlLauncherPlatform {}

class _FakeLaunchOptions extends Fake implements LaunchOptions {}

class _FailingSharedPreferencesStore extends SharedPreferencesStorePlatform {
  _FailingSharedPreferencesStore({this.failRead = true});

  final bool failRead;

  @override
  Future<bool> clear() async => true;

  @override
  Future<Map<String, Object>> getAll() async {
    if (failRead) throw PlatformException(code: 'storage-unavailable');
    return {};
  }

  @override
  Future<bool> remove(String key) async => true;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      throw PlatformException(code: 'storage-unavailable');
}

Map<String, dynamic> _jenis(String id, String nama, String harga,
        {String kategori = 'plastik', bool active = true}) =>
    {
      'id': id,
      'kode': 'K-$id',
      'nama_sampah': nama,
      'kategori': kategori,
      'deskripsi': '',
      'harga_per_kg': harga,
      'is_active': active,
    };

void main() {
  late StubApi api;
  late _MockUrlLauncher launcher;

  setUpAll(() {
    registerFallbackValue(_FakeLaunchOptions());
    registerFallbackValue(PreferredLaunchMode.externalApplication);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = StubApi();
    launcher = _MockUrlLauncher();
    UrlLauncherPlatform.instance = launcher;
    when(() => launcher.supportsMode(any())).thenAnswer((_) async => true);
    when(() => launcher.supportsCloseForMode(any()))
        .thenAnswer((_) async => false);
    when(() => launcher.launchUrl(any(), any())).thenAnswer((_) async => true);

    api.on('GET', '/api/v1/jenis-sampah', json: {
      'results': [
        _jenis('j1', 'Botol PET', '2000'),
        _jenis('j2', 'Kardus', '1000', kategori: 'kertas'),
      ],
    });
    stubProfile(api);
    api.on('GET', '/api/v1/nasabah',
        json: nasabahPage([
          nasabahRow('n1', nama: 'Budi Santoso'),
        ]));
    api.on('GET', '/api/v1/transaksi', json: {'results': []});
    api.on('GET', '/api/v1/pencairan', json: {'results': [], 'next': null});
    api.on('GET', '/api/v1/dashboard/stats', json: <String, dynamic>{});
  });

  /// Opens the real page with its controllers, over the stubbed API.
  Future<GoRouter> open(WidgetTester tester,
      {Size window = const Size(800, 2600),
      bool closeTutorial = true,
      FakeAnalyticsClient? analytics}) async {
    final harga = buildHargaNotifier(api);
    final profile = buildProfileNotifier(api);
    final transaksi = buildTransaksiNotifier(api);
    final dashboard = buildDashboardNotifier(api);
    final pencairan = buildPencairanUseCases(api);
    final getTransaksi = GetTransaksiUseCase(
        TransaksiRepositoryImpl(TransaksiRemoteDataSourceImpl(api.network)));
    final export = ExportTransaksiUseCase(
        TransaksiRepositoryImpl(TransaksiRemoteDataSourceImpl(api.network)));
    final recent = RecentActivityNotifier(getTransaksi, pencairan);
    final riwayat = RiwayatAktivitasNotifier(
        GetAktivitasUseCase(AktivitasRepositoryImpl(api.network)), export);
    final nasabah = buildNasabahNotifier(api);

    final router = await pumpRouted(
      tester,
      // A non-const instance so the constructor itself runs.
      // ignore: prefer_const_constructors
      TransaksiBaruPage(),
      wrap: (app) => ProviderScope(
        overrides: [
          dashboardProvider.overrideWith(() => dashboard),
          recentActivityProvider.overrideWith(() => recent),
          profileProvider.overrideWith(() => profile),
          if (analytics != null)
            analyticsClientProvider.overrideWithValue(analytics),
        ],
        child: withTransaksiProviders(
          child: app,
          harga: harga,
          transaksi: transaksi,
          riwayat: riwayat,
          nasabah: nasabah,
        ),
      ),
      pushed: true,
      size: window,
    );
    await tester.pumpAndSettle();
    if (closeTutorial && find.text('Lewati').evaluate().isNotEmpty) {
      await tester.tap(find.text('Lewati'));
      await tester.pumpAndSettle();
    }
    return router;
  }

  Future<void> pickNasabah(WidgetTester tester) async {
    await tester.tap(find.text('Tap untuk pilih nasabah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Budi Santoso'));
    await tester.pumpAndSettle();
  }

  Future<void> addItem(WidgetTester tester, String jenis,
      {int index = 0}) async {
    await tester.ensureVisible(find.text('Tambah Item Setoran'));
    await tester.tap(find.text('Tambah Item Setoran'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih Jenis').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(jenis).last);
    await tester.pumpAndSettle();
  }

  /// Presses save and answers the confirmation a valid form raises before
  /// anything is sent (PIL-566).
  ///
  /// Whether the confirmation is expected is stated by the caller, not
  /// discovered from the tree. It used to tap the confirmation only if it
  /// happened to be there, which meant a regression that stopped the dialog
  /// appearing would have slipped silently past every test that just calls
  /// `save(tester)` -- the form would simply have saved without asking.
  ///
  /// [expectConfirmation] false is for forms that fail validation and so
  /// never reach the question. [confirm] false raises the question and leaves
  /// it open for the caller to answer.
  Future<void> save(
    WidgetTester tester, {
    bool confirm = true,
    bool expectConfirmation = true,
  }) async {
    await tester.ensureVisible(find.text('Simpan Transaksi'));
    await tester.tap(find.text('Simpan Transaksi'));
    await pumpToast(tester);
    final question = find.text('Ya, Simpan');
    if (!expectConfirmation) {
      expect(question, findsNothing,
          reason: 'this form cannot be saved, so it must not ask');
      return;
    }
    expect(question, findsOneWidget,
        reason: 'a valid form must ask before anything is sent');
    if (confirm) {
      await tester.tap(question);
      await pumpToast(tester);
    }
  }

  test('tutorial progress stays in memory on mobile', () async {
    final progress = SetoranTutorialProgress(isWeb: false);
    expect(await progress.hasSeen(), isFalse);
    await progress.markSeen();
    expect(await progress.hasSeen(), isTrue);
  });

  test('web tutorial progress handles failed preference reads and writes',
      () async {
    final progress = SetoranTutorialProgress(isWeb: true);
    SharedPreferences.setMockInitialValues({});
    expect(await progress.hasSeen(), isFalse);
    await progress.markSeen();
    expect(await progress.hasSeen(), isTrue);

    SharedPreferencesStorePlatform.instance =
        _FailingSharedPreferencesStore(failRead: true);
    SharedPreferences.resetStatic();
    expect(await progress.hasSeen(), isFalse);

    SharedPreferencesStorePlatform.instance =
        _FailingSharedPreferencesStore(failRead: false);
    SharedPreferences.resetStatic();
    expect(await progress.hasSeen(), isFalse);
    await progress.markSeen();
  });

  testWidgets('shows the setoran tutorial on first visit and can replay it',
      (tester) async {
    await open(tester, closeTutorial: false);

    expect(find.text('Pilih nasabah'), findsOneWidget);

    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    await pickNasabah(tester);
    await tester.tap(find.byTooltip('Panduan setoran'));
    await tester.pumpAndSettle();

    expect(find.text('Pilih nasabah'), findsOneWidget);
    expect(
      find.text(wrapTutorialText(
          'Ketuk kolom ini untuk memilih nasabah. Untuk mengganti, '
          'ketuk lagi nama nasabah yang tampil.')),
      findsOneWidget,
    );
    expect(find.text('Budi Santoso'), findsOneWidget);
  });

  testWidgets('tutorial covers item actions and uses white action labels',
      (tester) async {
    await open(tester, closeTutorial: false);

    final skipButton = tester.widget<AppButton>(
      find.ancestor(
        of: find.text('Lewati'),
        matching: find.byType(AppButton),
      ),
    );
    expect(skipButton.variant, AppButtonVariant.primary);
    expect(skipButton.expand, isFalse);
    expect(
      Theme.of(tester.element(find.text('Lewati'))).colorScheme.onPrimary,
      Colors.white,
    );

    for (final title in [
      'Tambah item setoran',
      'Atur item setoran',
      'Periksa total',
      'Simpan transaksi',
    ]) {
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      if (title == 'Atur item setoran') {
        expect(
          find.text(wrapTutorialText(
              'Setelah menambah item, pilih jenis sampah dan isi berat (kg). '
              'Harga/kg dan subtotal dihitung otomatis.')),
          findsOneWidget,
        );
      }
    }

    await tester.tap(find.text('Sebelumnya'));
    await tester.pumpAndSettle();
    expect(find.text('Periksa total'), findsOneWidget);
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Simpan transaksi'), findsNothing);
  });

  testWidgets('item tutorial highlights the first item card', (tester) async {
    await open(tester);
    await pickNasabah(tester);
    await addItem(tester, 'Botol PET');

    await tester.tap(find.byTooltip('Panduan setoran'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();

    expect(find.text('Atur item setoran'), findsOneWidget);
    expect(
      find.text(wrapTutorialText(
          'Pilih jenis sampah dan isi berat (kg). Harga/kg dan subtotal '
          'otomatis; tekan × untuk menghapus item.')),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.byType(ItemSetoranCard),
        matching: find.byType(Showcase),
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows automatically once but can be reopened with help',
      (tester) async {
    final router = await open(tester, closeTutorial: false);
    expect(find.text('Pilih nasabah'), findsOneWidget);

    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();
    router.push('/page');
    await tester.pumpAndSettle();

    expect(find.text('Pilih nasabah'), findsNothing);
    await tester.tap(find.byTooltip('Panduan setoran'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih nasabah'), findsOneWidget);
  });

  testWidgets('loads the price list and the WhatsApp template on open',
      (tester) async {
    await open(tester);

    expect(api.requests.any((r) => r.path == '/api/v1/jenis-sampah'), isTrue);
    expect(api.requests.any((r) => r.path == '/api/v1/pengaturan/wa-template'),
        isTrue);
    expect(find.text('Transaksi Baru'), findsOneWidget);
    expect(find.text('Belum Ada Item Setoran'), findsOneWidget);
    expect(find.text('0 item'), findsOneWidget);
  });

  testWidgets('marks the customer and the item list as required fields',
      (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);

    expect(find.bySemanticsLabel('PILIH NASABAH, wajib diisi'), findsOneWidget);
    expect(
        find.bySemanticsLabel('DAFTAR SETORAN, wajib diisi'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('submitting an empty form flags the customer and the items',
      (tester) async {
    await open(tester);

    await save(tester, expectConfirmation: false);

    expect(find.text('Nasabah harus dipilih'), findsOneWidget);
    expect(find.text('Daftar setoran tidak boleh kosong'), findsOneWidget);
    expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    await settleToasts(tester);
  });

  group('the form on a wide window', () {
    testWidgets('the summary and save sit beside the fields, not below',
        (tester) async {
      await open(tester, window: const Size(1440, 1200));
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');

      final card = tester.getRect(find.byType(ItemSetoranCard));
      final save = tester.getRect(find.text('Simpan Transaksi'));

      expect(save.left, greaterThanOrEqualTo(card.right),
          reason: 'a 1440px window has room for two columns; stacking the '
              'summary below the fields wastes all of it');
    });

    testWidgets('the content is bounded rather than stretched edge to edge',
        (tester) async {
      await open(tester, window: const Size(1440, 1200));
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');

      final card = tester.getRect(find.byType(ItemSetoranCard));
      expect(card.left, greaterThan(100),
          reason: 'content capped at 1200 and centred leaves a gutter; '
              'full-bleed fields would start at the page padding');
    });

    testWidgets('both columns scroll out to the window edges', (tester) async {
      await open(tester, window: const Size(1440, 1200));

      final scrolls = find
          .byType(SingleChildScrollView)
          .evaluate()
          .map((e) => tester.getRect(find.byWidget(e.widget)));
      final left = scrolls.map((r) => r.left).reduce((a, b) => a < b ? a : b);
      final right = scrolls.map((r) => r.right).reduce((a, b) => a > b ? a : b);
      expect(left, 0, reason: 'the fields scroll from the window edge');
      expect(right, 1440, reason: 'so the panel scrollbar is at the edge');
    });

    testWidgets('a phone still stacks the save button below the fields',
        (tester) async {
      await open(tester, window: const Size(390, 2600));
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');

      final card = tester.getRect(find.byType(ItemSetoranCard));
      final save = tester.getRect(find.text('Simpan Transaksi'));

      expect(save.top, greaterThan(card.bottom),
          reason: 'the phone layout must not change');
    });
  });

  /// The weight box is the last text field in the card; the price field above
  /// it is read-only.
  Future<void> setBerat(WidgetTester tester, String value) async {
    final berat = find
        .descendant(
            of: find.byType(ItemSetoranCard),
            matching: find.byType(TextFormField))
        .last;
    await tester.enterText(berat, value);
    await tester.pumpAndSettle();
  }

  testWidgets('an item left at zero weight is flagged, not posted',
      (tester) async {
    await open(tester);
    await pickNasabah(tester);
    await addItem(tester, 'Botol PET');
    await setBerat(tester, '0');

    await save(tester, expectConfirmation: false);

    expect(api.requests.where((r) => r.method == 'POST'), isEmpty,
        reason: 'a 0 kg setoran must not be sent at all');
    expect(find.text('Berat harus lebih dari 0'), findsOneWidget,
        reason: 'the backend rejects it (PIL-224), so the form should say so '
            'before the round trip rather than after it');
    await settleToasts(tester);
  });

  /// Flagging only after the save button is pressed means the pengelola can
  /// clear a weight box, look away, and learn about it a minute later. A zero
  /// weight is worth saying at once, because — unlike a missing jenis — it is
  /// unreachable without an edit: `_addItem` starts every card at 1 kg. So the
  /// two problems get different timing, and a brand-new card stays neutral.
  ///
  /// Pressing save must also *say* something. Today an invalid form returns
  /// silently and only the inline text changes, which is easy to miss when the
  /// offending card has scrolled out of view.
  group('menandai sebelum tombol simpan ditekan', () {
    testWidgets('a freshly added card is not flagged', (tester) async {
      await open(tester);
      await pickNasabah(tester);
      await tester.ensureVisible(find.text('Tambah Item Setoran'));
      await tester.tap(find.text('Tambah Item Setoran'));
      await tester.pumpAndSettle();

      expect(find.text('Pilih jenis sampah'), findsNothing,
          reason: 'a new card has no jenis yet; reddening it before the '
              'pengelola has done anything is nagging, not reminding');
      expect(find.text('Berat harus lebih dari 0'), findsNothing);
    });

    testWidgets('clearing the weight flags the card without pressing save',
        (tester) async {
      await open(tester);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');
      await setBerat(tester, '0');

      expect(find.text('Berat harus lebih dari 0'), findsOneWidget,
          reason: '0 kg can only be reached by editing, so it can be flagged '
              'at once instead of waiting for the save button');
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets('a blocked save raises a notification', (tester) async {
      await open(tester);

      await save(tester, expectConfirmation: false);

      expect(find.text('Belum Bisa Disimpan'), findsOneWidget);
      await settleToasts(tester);
    });

    testWidgets('the notification names what is missing', (tester) async {
      await open(tester);
      await pickNasabah(tester);
      await tester.ensureVisible(find.text('Tambah Item Setoran'));
      await tester.tap(find.text('Tambah Item Setoran'));
      await tester.pumpAndSettle();

      await save(tester, expectConfirmation: false);

      expect(find.textContaining('ada item tanpa jenis sampah'), findsOneWidget,
          reason: 'wording distinct from the inline "Pilih jenis sampah", so '
              'this cannot pass by matching the card text instead');
      await settleToasts(tester);
    });

    testWidgets('the notification comes back on every blocked attempt',
        (tester) async {
      await open(tester);

      await save(tester, expectConfirmation: false);
      expect(find.text('Belum Bisa Disimpan'), findsOneWidget);
      await settleToasts(tester);
      expect(find.text('Belum Bisa Disimpan'), findsNothing);

      await save(tester, expectConfirmation: false);

      expect(find.text('Belum Bisa Disimpan'), findsOneWidget,
          reason: 'a second press must not be silent just because the first '
              'one already complained');
      await settleToasts(tester);
    });
  });

  testWidgets('an item with no jenis chosen is flagged', (tester) async {
    await open(tester);
    await pickNasabah(tester);
    await tester.tap(find.text('Tambah Item Setoran'));
    await tester.pumpAndSettle();

    await save(tester, expectConfirmation: false);

    expect(find.text('Pilih jenis sampah'), findsOneWidget);
    expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    await settleToasts(tester);
  });

  testWidgets('picking a customer and a jenis fills in price and totals',
      (tester) async {
    await open(tester);
    await pickNasabah(tester);
    expect(find.text('NAS-n1'), findsOneWidget);

    await addItem(tester, 'Botol PET');

    expect(find.text('1 item'), findsOneWidget);
    expect(find.text('Rp 2.000'), findsWidgets);

    await tester.enterText(find.byType(TextFormField).last, '2,5');
    await tester.pump();
    expect(find.text('Rp 5.000'), findsWidgets);
  });

  group('jenis picker', () {
    Future<void> openPicker(WidgetTester tester) async {
      await open(tester);
      await tester.ensureVisible(find.text('Tambah Item Setoran'));
      await tester.tap(find.text('Tambah Item Setoran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih Jenis').last);
      await tester.pumpAndSettle();
    }

    List<String> order(WidgetTester tester) => ['Botol PET', 'Kardus'].toList()
      ..sort((a, b) => tester
          .getTopLeft(find.text(a).last)
          .dy
          .compareTo(tester.getTopLeft(find.text(b).last).dy));

    testWidgets('searching narrows the list and can be reset', (tester) async {
      await openPicker(tester);

      await tester.enterText(find.byKey(const Key('cari-jenis-sampah')), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Jenis sampah tidak ditemukan.'), findsOneWidget);

      await tester.tap(find.text('Reset filter'));
      await tester.pumpAndSettle();
      expect(find.text('Botol PET'), findsOneWidget);
      expect(find.text('Kardus'), findsOneWidget);
    });

    testWidgets('unticking a category filters the list', (tester) async {
      await openPicker(tester);

      await tester.tap(find.byKey(const Key('filter-kategori')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('kategori-plastik')).first);
      await tester.pumpAndSettle();
      expect(find.text('Kertas'), findsWidgets, reason: 'the chip names it');

      expect(find.text('Kardus'), findsOneWidget);
      expect(find.text('Botol PET'), findsNothing);
    });

    testWidgets('with no category ticked it says so and offers all of them',
        (tester) async {
      await openPicker(tester);

      await tester.tap(find.byKey(const Key('filter-kategori')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('kategori-semua')).first);
      await tester.pumpAndSettle();

      expect(find.text('Tidak ada kategori'), findsOneWidget);
      expect(find.text('Tidak ada kategori yang dipilih.'), findsOneWidget);
      expect(find.text('Botol PET'), findsNothing);
      expect(find.text('Jenis sampah tidak ditemukan.'), findsNothing,
          reason: 'not a failed search');

      // The menu is still open; a tap outside only closes it.
      await tester.tap(find.byKey(const Key('filter-kategori')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pilih-semua-kategori')));
      await tester.pumpAndSettle();
      expect(find.text('Botol PET'), findsOneWidget);
      expect(find.text('Kardus'), findsOneWidget);
    });

    testWidgets('a jenis already chosen on the row is ticked when it reopens',
        (tester) async {
      await open(tester);
      await addItem(tester, 'Botol PET');

      await tester.tap(find.byKey(const Key('pilih-jenis-sampah')).first);
      await tester.pumpAndSettle();

      Finder tick(String id) => find.descendant(
          of: find.byKey(Key('jenis-sampah-$id')),
          matching: find.byIcon(Icons.check));
      expect(tick('j1'), findsOneWidget);
      expect(tick('j2'), findsNothing);
    });

    testWidgets('an empty catalog says there is nothing to pick yet',
        (tester) async {
      api.on('GET', '/api/v1/jenis-sampah', json: {'results': []});

      await openPicker(tester);

      expect(find.text('Belum ada jenis sampah aktif.'), findsOneWidget);
    });

    testWidgets('a catalog that failed to load says why', (tester) async {
      api.fail('GET', '/api/v1/jenis-sampah', DioExceptionType.receiveTimeout);

      await openPicker(tester);

      expect(find.text('Receive Timeout'), findsOneWidget);
      expect(find.text('Belum ada jenis sampah aktif.'), findsNothing);
    });

    testWidgets('sorting by price flips with a second tap', (tester) async {
      await openPicker(tester);
      expect(order(tester), ['Botol PET', 'Kardus'], reason: 'A-Z by default');

      await tester.tap(find.byKey(const Key('urutkan-jenis-sampah')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('urut-jenis-sampah-harga')));
      await tester.pumpAndSettle();
      expect(order(tester), ['Kardus', 'Botol PET'], reason: 'cheapest first');

      await tester.tap(find.byKey(const Key('urut-jenis-sampah-harga')));
      await tester.pumpAndSettle();
      expect(order(tester), ['Botol PET', 'Kardus'], reason: 'dearest first');
    });
  });

  testWidgets('the same jenis cannot be added twice', (tester) async {
    await open(tester);
    await addItem(tester, 'Botol PET');

    await tester.ensureVisible(find.text('Tambah Item Setoran'));
    await tester.tap(find.text('Tambah Item Setoran'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih Jenis').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Botol PET').last);
    await pumpToast(tester);

    expect(find.text('Jenis Sudah Dipilih'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('an item can be removed again', (tester) async {
    await open(tester);
    await addItem(tester, 'Kardus');

    await tester.tap(find.byIcon(Icons.close).first);
    await pumpToast(tester);

    expect(find.text('Item setoran berhasil dihapus.'), findsOneWidget);
    expect(find.text('0 item'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('a rejected save shows the message and keeps the form',
      (tester) async {
    api.on('POST', '/api/v1/transaksi', status: 422, json: {
      'errors': {
        'items': ['Berat harus positif']
      }
    });
    await open(tester);
    await pickNasabah(tester);
    await addItem(tester, 'Botol PET');

    await save(tester);

    expect(find.text('Berat harus positif'), findsOneWidget);
    expect(find.text('Simpan Transaksi'), findsOneWidget);
    await settleToasts(tester);

    // A retry reuses the same idempotency key.
    await save(tester);
    final keys = api.requests
        .where((r) => r.method == 'POST')
        .map((r) => r.headers['Idempotency-Key'])
        .toSet();
    expect(keys, hasLength(1));
    await settleToasts(tester);
  });

  testWidgets('a saved transaksi is reported to analytics by its item count',
      (tester) async {
    final analytics = FakeAnalyticsClient();
    api.on('POST', '/api/v1/transaksi', status: 201, json: {
      'id': 't1',
      'total_nilai': '5000',
      'saldo_setelah_transaksi': '30000',
      'items': [{}],
    });
    await open(tester, analytics: analytics);
    await pickNasabah(tester);
    await addItem(tester, 'Botol PET');

    await save(tester);

    final saved =
        analytics.events.singleWhere((e) => e.name == 'setoran_disimpan');
    expect(saved.properties['jumlah_item'], 1);
  });

  testWidgets('a transaksi the server refuses is not reported as saved',
      (tester) async {
    final analytics = FakeAnalyticsClient();
    api.on('POST', '/api/v1/transaksi', status: 500, json: {'detail': 'x'});
    await open(tester, analytics: analytics);
    await pickNasabah(tester);
    await addItem(tester, 'Botol PET');

    await save(tester);

    expect(analytics.events.map((e) => e.name),
        isNot(contains('setoran_disimpan')));
    await settleToasts(tester);
  });

  group('the events of a setoran', () {
    List<String> names(FakeAnalyticsClient a) =>
        a.events.map((e) => e.name).toList();

    testWidgets('opening the form starts a flow', (tester) async {
      final analytics = FakeAnalyticsClient();

      await open(tester, analytics: analytics);

      expect(names(analytics), ['setoran_dimulai']);
      expect(analytics.events.single.properties['alur_id'], isNotEmpty);
    });

    testWidgets('saving walks the funnel, all under one flow id',
        (tester) async {
      final analytics = FakeAnalyticsClient();
      api.on('POST', '/api/v1/transaksi', status: 201, json: {
        'id': 't1',
        'total_nilai': '5000',
        'saldo_setelah_transaksi': '30000',
        'items': [{}],
      });
      await open(tester, analytics: analytics);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');

      await save(tester);

      expect(names(analytics), [
        'setoran_dimulai',
        'setoran_nasabah_dipilih',
        'setoran_item_diisi',
        'setoran_simpan_ditekan',
        // Pressing save is intent; this is the commit (PIL-566).
        'setoran_konfirmasi_simpan',
        'setoran_disimpan',
      ]);
      expect(analytics.events.map((e) => e.properties['alur_id']).toSet(),
          hasLength(1));
      final saved = analytics.events.last.properties;
      expect(saved['jumlah_item'], 1);
      expect(saved['jumlah_jenis_berbeda'], 1);
      expect(saved['berat_total_kg'], 1.0);
      expect(saved['percobaan_ke'], 1);
      // Nobody and nothing worth money is named.
      expect(
          saved.values.whereType<String>(), isNot(contains(contains('Budi'))));
    });

    testWidgets('each item that gets filled is reported once, in order',
        (tester) async {
      final analytics = FakeAnalyticsClient();
      await open(tester, analytics: analytics);
      await pickNasabah(tester);

      await addItem(tester, 'Botol PET');
      await addItem(tester, 'Kardus');
      // Editing the weight of a counted item is not a new item.
      await tester.enterText(find.byType(TextFormField).first, '3');
      await tester.pumpAndSettle();

      final filled = analytics.events
          .where((e) => e.name == 'setoran_item_diisi')
          .toList();
      expect(filled.map((e) => e.properties['item_ke']), [1, 2]);
      expect(filled.first.properties.keys.toSet(), {'alur_id', 'item_ke'});
    });

    testWidgets('an item card that has no jenis yet is not reported',
        (tester) async {
      final analytics = FakeAnalyticsClient();
      await open(tester, analytics: analytics);
      await pickNasabah(tester);

      await tester.ensureVisible(find.text('Tambah Item Setoran'));
      await tester.tap(find.text('Tambah Item Setoran'));
      await tester.pumpAndSettle();

      expect(names(analytics), isNot(contains('setoran_item_diisi')));
    });

    testWidgets(
        'an empty form is refused with the fixed names of what is missing',
        (tester) async {
      final analytics = FakeAnalyticsClient();
      await open(tester, analytics: analytics);

      await save(tester, expectConfirmation: false);

      expect(names(analytics),
          ['setoran_dimulai', 'setoran_simpan_ditekan', 'validasi_gagal']);
      final refused = analytics.events.last.properties;
      expect(refused['tugas'], 'setoran');
      expect(refused['masalah'], ['nasabah_belum_dipilih', 'belum_ada_item']);
      await settleToasts(tester);
    });

    testWidgets('a failed save is not counted as saved', (tester) async {
      final analytics = FakeAnalyticsClient();
      api.on('POST', '/api/v1/transaksi', status: 500, json: {'detail': 'x'});
      await open(tester, analytics: analytics);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');

      await save(tester);

      expect(names(analytics).last, 'setoran_konfirmasi_simpan',
          reason: 'the pengurus got as far as confirming (PIL-566)');
      expect(analytics.events.last.properties['dilanjutkan'], isTrue);
      expect(names(analytics), isNot(contains('setoran_disimpan')));
      await settleToasts(tester);
    });

    testWidgets('sending the WhatsApp message after saving is reported',
        (tester) async {
      final analytics = FakeAnalyticsClient();
      api.on('POST', '/api/v1/transaksi', status: 201, json: {
        'id': 't1',
        'total_nilai': '5000',
        'saldo_setelah_transaksi': '30000',
        'items': [{}],
      });
      await open(tester, analytics: analytics);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');
      await save(tester);

      await tester.tap(find.text('Kirim WhatsApp'));
      await pumpToast(tester);

      final after = analytics.events
          .singleWhere((e) => e.name == 'setoran_aksi_sesudah_simpan');
      expect(after.properties['aksi'], 'kirim_wa');
      expect(after.properties['berhasil'], isA<bool>());
      expect(after.properties['template_wa_dipakai'], isA<bool>());
      // Finishing after a save is not walking away from it.
      expect(names(analytics), isNot(contains('setoran_dibatalkan')));
      await settleToasts(tester);
    });

    testWidgets('finishing without sending the message is reported too',
        (tester) async {
      final analytics = FakeAnalyticsClient();
      api.on('POST', '/api/v1/transaksi', status: 201, json: {
        'id': 't1',
        'total_nilai': '5000',
        'saldo_setelah_transaksi': '30000',
        'items': [{}],
      });
      await open(tester, analytics: analytics);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');
      await save(tester);

      await tester.tap(find.text('Selesai'));
      await pumpToast(tester);

      final after = analytics.events
          .singleWhere((e) => e.name == 'setoran_aksi_sesudah_simpan');
      expect(after.properties, {'aksi': 'selesai', 'alur_id': isA<String>()});
      expect(names(analytics), isNot(contains('setoran_dibatalkan')));
      await settleToasts(tester);
    });

    testWidgets('leaving before saving says how far the pengurus got',
        (tester) async {
      final analytics = FakeAnalyticsClient();
      await open(tester, analytics: analytics);
      await pickNasabah(tester);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(names(analytics).last, 'setoran_dibatalkan');
      expect(analytics.events.last.properties['langkah_terakhir'], 'item');
    });

    testWidgets('leaving without choosing a nasabah is the first step',
        (tester) async {
      final analytics = FakeAnalyticsClient();
      await open(tester, analytics: analytics);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(analytics.events.last.properties['langkah_terakhir'], 'nasabah');
    });
  });

  testWidgets('a saved transaksi opens the success sheet and WhatsApp draft',
      (tester) async {
    api.on('POST', '/api/v1/transaksi', status: 201, json: {
      'id': 't1',
      'total_nilai': '5000',
      'saldo_setelah_transaksi': '30000',
      'items': [{}],
    });
    await open(tester);
    await pickNasabah(tester);
    await addItem(tester, 'Botol PET');
    await tester.enterText(find.byType(TextFormField).last, '2,5');
    await tester.pump();

    await save(tester);

    expect(find.byType(TransaksiBerhasilPanel), findsOneWidget);
    expect(find.text('Transaksi Berhasil!'), findsOneWidget);
    expect(find.text('Budi Santoso'), findsWidgets);
    expect(find.text('+Rp 5.000'), findsOneWidget);
    expect(find.text('Rp 30.000'), findsOneWidget);
    final submit = api.requests.singleWhere(
      (request) =>
          request.method == 'POST' && request.path == '/api/v1/transaksi',
    );
    expect(submit.json['nasabah_id'], 'n1');
    // The shell tabs that stay alive were nudged to refresh.
    expect(
        api.requests.any((r) => r.path == '/api/v1/dashboard/stats'), isTrue);
    expect(
      api.requests.any((r) =>
          r.method == 'GET' &&
          r.path == '/api/v1/nasabah' &&
          r.query['status'] == 'aktif' &&
          r.query['page'] == '1'),
      isTrue,
      reason:
          'the nasabah tab keeps its cached balance while this page is open',
    );

    await tester.tap(find.text('Kirim WhatsApp'));
    await pumpToast(tester);

    final launched = verify(() => launcher.launchUrl(captureAny(), any()))
        .captured
        .single as String;
    expect(launched, startsWith('https://wa.me/'));
    expect(find.text('route:/'), findsOneWidget);
    expect(
        find.textContaining('Pesan WhatsApp sudah disiapkan'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('finishing after a save leaves the form without opening WhatsApp',
      (tester) async {
    api.on('POST', '/api/v1/transaksi', status: 201, json: {
      'id': 't1',
      'total_nilai': '5000',
      'saldo_setelah_transaksi': '30000',
      'items': [{}],
    });
    await open(tester);
    await pickNasabah(tester);
    await addItem(tester, 'Botol PET');
    await save(tester);
    expect(find.byType(TransaksiBerhasilPanel), findsOneWidget);

    await tester.tap(find.text('Selesai'));
    await pumpToast(tester);

    verifyNever(() => launcher.launchUrl(any(), any()));
    expect(find.byType(TransaksiBerhasilPanel), findsNothing);
    expect(find.text('route:/'), findsOneWidget);
    expect(find.textContaining('Transaksi disimpan'), findsOneWidget);
    expect(find.textContaining('WhatsApp'), findsNothing);
    await settleToasts(tester);
  });

  testWidgets('the success panel cannot be dismissed without choosing',
      (tester) async {
    api.on('POST', '/api/v1/transaksi', status: 201, json: {
      'id': 't1',
      'total_nilai': '5000',
      'saldo_setelah_transaksi': '30000',
      'items': [{}],
    });
    await open(tester);
    await pickNasabah(tester);
    await addItem(tester, 'Botol PET');
    await save(tester);

    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(TransaksiBerhasilPanel), findsOneWidget);
  });

  /// On a phone the success panel is a bottom sheet, and a sheet route pops on
  /// Android back unless something intercepts it. Back would leave the pengurus
  /// on a still-filled form whose idempotency key was already spent, one tap
  /// from recording the same setoran twice.
  testWidgets('on a phone the success panel survives the back button',
      (tester) async {
    api.on('POST', '/api/v1/transaksi', status: 201, json: {
      'id': 't1',
      'total_nilai': '5000',
      'saldo_setelah_transaksi': '30000',
      'items': [{}],
    });
    await open(tester, window: const Size(390, 2600));
    await pickNasabah(tester);
    await addItem(tester, 'Botol PET');
    await save(tester);
    expect(find.byType(TransaksiBerhasilPanel), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(TransaksiBerhasilPanel), findsOneWidget);
    await settleToasts(tester);
  });

  /// `_isSaving` only disables the save button. Every other control stays
  /// live while the POST is in flight — the nasabah picker, the weight boxes,
  /// the per-item delete.
  ///
  /// That matters because `buildWaSetoranLink` is built *after* the await, from
  /// `selectedCustomer` and `setoranItems` as they are then, while its own
  /// comment claims it is "a snapshot of what was actually submitted". Edit the
  /// form during the round trip and the WhatsApp draft describes a setoran the
  /// server never saw.
  group('the form while a save is in flight', () {
    /// Taps save and returns with the POST still unresolved. The `save` helper
    /// cannot be used here: its `pumpToast` advances 1.2s and would finish it.
    Future<void> beginSave(WidgetTester tester) async {
      api.latency = const Duration(seconds: 1);
      await tester.ensureVisible(find.text('Simpan Transaksi'));
      await tester.tap(find.text('Simpan Transaksi'));
      // Answering the confirmation is what starts the POST (PIL-566), so the
      // in-flight window only opens here. The sheet is given time to animate
      // away, which still leaves most of the latency to act inside.
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, Simpan'));
      // Several frames, not one jump: the confirmation's route needs a frame
      // after its exit animation ends before it leaves the tree.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));
    }

    /// Lets the held request resolve. The clock has to be advanced explicitly:
    /// `pumpAndSettle` alone returns as soon as the tree stops animating and
    /// does not wait for a pending `Future.delayed`.
    Future<void> finishSave(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    }

    testWidgets('the WhatsApp draft describes the setoran that was saved',
        (tester) async {
      api.on('POST', '/api/v1/transaksi', json: {
        'id': 't1',
        'total_nilai': '5000',
        'saldo_setelah_transaksi': '30000',
        'items': [{}],
      });
      // The default stub template is `Halo {nama}`, which contains no item
      // placeholder at all and so could never tell the two outcomes apart.
      stubProfile(api, wa: {
        'template': 'Setoran: {daftar_item}',
        'preview_contoh': 'Setoran: -',
        'variabel_tersedia': ['{daftar_item}'],
      });
      await open(tester);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');

      await beginSave(tester);
      // Deleting an item is pure local state, so it needs no network and lands
      // squarely inside the round trip.
      await tester.tap(find.byIcon(Icons.close).first);
      await finishSave(tester);

      await tester.tap(find.text('Kirim WhatsApp'));
      await pumpToast(tester);

      final launched = verify(() => launcher.launchUrl(captureAny(), any()))
          .captured
          .single as String;
      expect(launched, contains('Botol'),
          reason: 'the nasabah is told what was actually recorded against '
              'their balance, not what the form happened to hold afterwards');
      await settleToasts(tester);
    });

    testWidgets('the form cannot be edited while the save is in flight',
        (tester) async {
      api.on('POST', '/api/v1/transaksi', json: {
        'id': 't1',
        'total_nilai': '5000',
        'saldo_setelah_transaksi': '30000',
        'items': [{}],
      });
      await open(tester);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');

      await beginSave(tester);
      await tester.tap(find.byType(PilihNasabahSection));
      await tester.pump();

      expect(find.byType(Dialog), findsNothing,
          reason: 'changing the nasabah mid-request would describe one '
              'setoran to a different person');
      await finishSave(tester);
      await settleToasts(tester);
    });
  });

  /// A pengelola records a setoran with one hand on a weighing scale. Reaching
  /// for the mouse between every item is the slow part, so the keyboard has to
  /// carry the whole loop: type a weight, submit, move to the next box.
  ///
  /// Two things block that today. The price box is `readOnly` but still takes
  /// focus, so Tab stops on a field that cannot be typed into. And the weight
  /// box has no submit action at all, so Enter does nothing.
  ///
  /// There is also a hole left by the in-flight freeze: `AbsorbPointer` stops
  /// pointers, not keys, so Enter can still reach a form that is mid-save.
  group('the keyboard can drive the form', () {
    Finder weightOf(int index) => find
        .descendant(
            of: find.byType(ItemSetoranCard).at(index),
            matching: find.byType(TextFormField))
        .last;

    testWidgets('Enter in the weight box saves the setoran', (tester) async {
      api.on('POST', '/api/v1/transaksi', json: {
        'id': 't1',
        'total_nilai': '5000',
        'saldo_setelah_transaksi': '30000',
        'items': [{}],
      });
      await open(tester);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');

      await tester.enterText(weightOf(0), '2,5');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ya, Simpan'));
      await tester.pumpAndSettle();

      expect(api.requests.where((r) => r.method == 'POST').length, 1,
          reason: 'the whole loop should be typeable without the mouse');
      await settleToasts(tester);
    });

    testWidgets('Enter does nothing while a save is in flight', (tester) async {
      api.on('POST', '/api/v1/transaksi', json: {
        'id': 't1',
        'total_nilai': '5000',
        'saldo_setelah_transaksi': '30000',
        'items': [{}],
      });
      await open(tester);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');
      await tester.enterText(weightOf(0), '2,5');
      await tester.pump();

      api.latency = const Duration(seconds: 1);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      // Confirming is what starts the round trip (PIL-566).
      await tester.tap(find.text('Ya, Simpan'));
      await tester.pump(const Duration(milliseconds: 400));
      // The freeze stops pointers, not keys, so this is the path around it.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(api.requests.where((r) => r.method == 'POST').length, 1,
          reason: 'a second Enter during the round trip must not post twice');
      await settleToasts(tester);
    });

    testWidgets('tab skips the read-only price box', (tester) async {
      await open(tester);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');
      await addItem(tester, 'Kardus');

      await tester.tap(weightOf(0));
      await tester.pumpAndSettle();

      // Swept rather than asserted one step at a time: the delete button and
      // the jenis selector legitimately take focus between the two weight
      // boxes, so the order is not ours to pin down. What is ours is that a
      // box nobody can type into never takes a turn.
      var reachedSecondWeight = false;
      for (var step = 0; step < 14; step++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();

        final fields =
            tester.widgetList<EditableText>(find.byType(EditableText));
        expect(
          fields.where((field) => field.readOnly && field.focusNode.hasFocus),
          isEmpty,
          reason: 'step $step put focus on a read-only price box; Tab must '
              'never stop on a field that cannot be typed in',
        );
        if (tester
            .widget<EditableText>(find.byType(EditableText).last)
            .focusNode
            .hasFocus) {
          reachedSecondWeight = true;
        }
      }

      expect(reachedSecondWeight, isTrue,
          reason: 'the second weight box must be reachable by Tab, or the '
              'keyboard loop stops at the first item');
      await settleToasts(tester);
    });
  });

  /// The success confirmation is the last step of the flow and still arrives
  /// as a bottom sheet on every window. On a 1440px monitor that means a band
  /// across the bottom edge, far from the save button that produced it — which
  /// on a wide window lives in the right-hand summary panel.
  ///
  /// It is deliberately not dismissible: the pengelola has to choose whether to
  /// send the WhatsApp draft. Whatever container it gets must keep that.
  group('the success confirmation follows the window width', () {
    Future<void> saveSuccessfully(WidgetTester tester, Size window) async {
      api.on('POST', '/api/v1/transaksi', json: {
        'id': 't1',
        'total_nilai': '5000',
        'saldo_setelah_transaksi': '30000',
        'items': [{}],
      });
      await open(tester, window: window);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');
      await save(tester);
    }

    testWidgets('a wide window gets a dialog', (tester) async {
      await saveSuccessfully(tester, const Size(1440, 1200));

      expect(find.text('Transaksi Berhasil!'), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget,
          reason: 'the save button is in the right-hand panel on this width; '
              'the answer should not appear at the opposite edge');
      expect(find.byType(BottomSheet), findsNothing);
      await settleToasts(tester);
    });

    testWidgets('a phone keeps the bottom sheet', (tester) async {
      await saveSuccessfully(tester, const Size(390, 2600));

      expect(find.text('Transaksi Berhasil!'), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      await settleToasts(tester);
    });

    testWidgets('it still cannot be dismissed by tapping outside',
        (tester) async {
      await saveSuccessfully(tester, const Size(1440, 1200));

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.text('Transaksi Berhasil!'), findsOneWidget,
          reason: 'choosing whether to send the WhatsApp draft is the point of '
              'this step, so it must not be dismissable by accident');
      await settleToasts(tester);
    });

    testWidgets('the WhatsApp draft still opens from the dialog',
        (tester) async {
      await saveSuccessfully(tester, const Size(1440, 1200));

      await tester.tap(find.text('Kirim WhatsApp'));
      await pumpToast(tester);

      final launched = verify(() => launcher.launchUrl(captureAny(), any()))
          .captured
          .single as String;
      expect(launched, startsWith('https://wa.me/'));
      expect(find.text('route:/'), findsOneWidget,
          reason: 'the dialog closes and the page leaves, as the sheet did');
      await settleToasts(tester);
    });
  });

  testWidgets('a WhatsApp that cannot be opened is only a warning',
      (tester) async {
    when(() => launcher.launchUrl(any(), any())).thenAnswer((_) async => false);
    api.on('POST', '/api/v1/transaksi', status: 201, json: {
      'id': 't1',
      'total_nilai': '2000',
      'saldo_setelah_transaksi': '2000',
      'items': [{}],
    });
    await open(tester);
    await pickNasabah(tester);
    await addItem(tester, 'Botol PET');
    await save(tester);

    await tester.tap(find.text('Kirim WhatsApp'));
    await pumpToast(tester);

    expect(find.textContaining('WhatsApp tidak dapat dibuka'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('a launcher that throws is handled like a failure to open',
      (tester) async {
    when(() => launcher.launchUrl(any(), any()))
        .thenAnswer((_) async => throw PlatformException(code: 'x'));
    api.on('POST', '/api/v1/transaksi', status: 201, json: {
      'id': 't1',
      'total_nilai': '2000',
      'saldo_setelah_transaksi': '2000',
      'items': [{}],
    });
    await open(tester);
    await pickNasabah(tester);
    await addItem(tester, 'Botol PET');
    await save(tester);

    await tester.tap(find.text('Kirim WhatsApp'));
    await pumpToast(tester);

    expect(find.textContaining('WhatsApp tidak dapat dibuka'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('the back button leaves the page', (tester) async {
    await open(tester);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('route:/'), findsOneWidget);
  });

  testWidgets('the page title is shown in the screen recording',
      (tester) async {
    await open(tester);

    expect(
      find.ancestor(
        of: find.text('Transaksi Baru'),
        matching: find.byType(RevealInReplay),
      ),
      findsOneWidget,
    );
  });

  group('konfirmasi sebelum menyimpan (PIL-566)', () {
    void stubCreated() =>
        api.on('POST', '/api/v1/transaksi', status: 201, json: {
          'id': 't1',
          'total_nilai': '5000',
          'saldo_setelah_transaksi': '30000',
          'items': [{}],
        });

    testWidgets('a valid form asks before anything is sent', (tester) async {
      stubCreated();
      await open(tester);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');

      await save(tester, confirm: false);

      expect(find.text('Simpan setoran ini?'), findsOneWidget);
      expect(
        api.requests.where((r) => r.method == 'POST'),
        isEmpty,
        reason: 'nothing may be sent before the pengurus answers',
      );
      await settleToasts(tester);
    });

    /// `setoran_simpan_ditekan` now means intent rather than a commit, so the
    /// funnel needs the answer that follows it. Without it the drop between
    /// pressing save and a saved setoran cannot be told from a failed request.
    testWidgets('the answer to the confirmation is recorded', (tester) async {
      final analytics = FakeAnalyticsClient();
      stubCreated();
      await open(tester, analytics: analytics);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');

      await save(tester, confirm: false);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(analytics.events.map((e) => e.name).toList(), [
        'setoran_dimulai',
        'setoran_nasabah_dipilih',
        'setoran_item_diisi',
        'setoran_simpan_ditekan',
        'setoran_konfirmasi_simpan',
      ]);
      expect(analytics.events.last.properties['dilanjutkan'], isFalse);
      // The nasabah is not named in the answer.
      expect(
        analytics.events.last.properties.values.whereType<String>(),
        isNot(contains(contains('Budi'))),
      );

      await save(tester);

      expect(analytics.events.map((e) => e.name).toList().sublist(5), [
        'setoran_simpan_ditekan',
        'setoran_konfirmasi_simpan',
        'setoran_disimpan',
      ]);
      expect(analytics.events[6].properties['dilanjutkan'], isTrue);
      await settleToasts(tester);
    });

    testWidgets('Batal sends nothing and leaves the form ready to try again',
        (tester) async {
      stubCreated();
      await open(tester);
      await pickNasabah(tester);
      await addItem(tester, 'Botol PET');
      await tester.enterText(find.byType(TextFormField).last, '2,5');
      await tester.pump();

      await save(tester, confirm: false);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      expect(find.text('Simpan setoran ini?'), findsNothing);
      expect(find.byType(ItemSetoranCard), findsOneWidget,
          reason: 'the item the pengurus entered is still there');
      expect(find.text('2,5'), findsOneWidget,
          reason: 'and its weight, exactly as typed');

      await save(tester);

      expect(find.byType(TransaksiBerhasilPanel), findsOneWidget,
          reason: 'the second attempt goes through');
      final posts = api.requests
          .where((r) => r.method == 'POST' && r.path == '/api/v1/transaksi');
      expect(posts, hasLength(1), reason: 'recorded once, not twice');
      expect(
          posts.map((r) => r.headers['Idempotency-Key']).toSet(), hasLength(1),
          reason: 'the declined attempt left no key behind to reuse');
      await settleToasts(tester);
    });
  });
}
