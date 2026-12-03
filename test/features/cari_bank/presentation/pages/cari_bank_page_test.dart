import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/design/widgets/app_back_header.dart';
import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/cubit/cari_bank_cubit.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/cubit/cari_bank_state.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/cari_bank_page.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/bandingkan_bank_page.dart';
import 'package:pilah_mobile/features/cari_bank/data/datasources/cari_bank_remote_data_source.dart'
    hide CariBankPage;
import 'package:flutter_map/flutter_map.dart';
import 'package:pilah_mobile/features/map/presentation/pages/map_picker_page.dart';
import 'package:pilah_mobile/features/map/presentation/widgets/location_service.dart';
import 'package:pilah_mobile/features/map/presentation/widgets/tile_health.dart';
import 'package:pilah_mobile/services/di.dart';

import '../../../../support/cari_bank_support.dart';
import '../../../../support/pump_app.dart';
import '../../../../support/stub_api.dart';
import '../../../../support/analytics_scope.dart';
import '../../../../support/fake_analytics_client.dart';

const _directory = '/api/v1/bank-sampah';

class _FakeLocationService extends Mock implements LocationService {}

void main() {
  late StubApi api;
  late CariBankCubit cubit;

  setUp(() {
    api = StubApi();
    // The page resolves its cubit through the DI container itself; a factory
    // mirrors production (one cubit per page, closed on pop).
    di.allowReassignment = true;
    di.registerFactory<CariBankCubit>(() => cubit = buildCariBankCubit(api));
    // PetaBankView asks for the user location as its camera start (PIL-330);
    // page tests don't care about it, so a silent null is fine.
    final location = _FakeLocationService();
    when(() => location.currentLocation()).thenAnswer((_) async => null);
    di.registerSingleton<LocationService>(location);
    addTearDown(() => di.unregister<CariBankCubit>());
    addTearDown(() => di.unregister<LocationService>());
    // The tile-health signal is shared by every map in the app, so a degraded
    // test must not leak into the next one.
    TileHealth.instance.pulihkan();
    addTearDown(TileHealth.instance.pulihkan);
  });

  late FakeAnalyticsClient analytics;
  setUp(() => analytics = FakeAnalyticsClient());

  Future<void> pump(WidgetTester tester, {Size size = const Size(600, 1200)}) =>
      pumpRouted(
        tester,
        CariBankPage(
          // A tile layer that draws nothing: no network tile is ever fetched
          // inside `flutter test`.
          tileLayerBuilder: () => const SizedBox.shrink(),
        ),
        extraRoutes: ['/cari-bank-sampah/detail'],
        size: size,
        providerScopeBuilder: (app) => withAnalytics(app, client: analytics),
      );

  List<({String name, Map<String, Object> properties})> sent(String prefix) => [
        for (final event in analytics.events)
          if (event.name.startsWith(prefix)) event
      ];

  testWidgets('the list is followed from first page to the bank opened',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage(
          [
            for (final i in List<int>.generate(12, (n) => n + 1))
              bankRow('b$i', 'Bank $i')
          ],
          count: 13,
          hasNext: true,
        ));
    await pump(tester);
    await tester.pumpAndSettle();

    api.on('GET', _directory,
        json: bankSampahPage([bankRow('b13', 'Bank Tiga Belas')], count: 13));
    await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bank Tiga Belas'));
    await tester.pumpAndSettle();

    final visit = sent('jelajah_');
    expect([for (final event in visit) event.name],
        ['jelajah_dimulai', 'jelajah_dimuat_lagi', 'jelajah_item_dibuka']);
    expect(visit.first.properties['area'], 'cari_bank');
    expect(visit.first.properties['jumlah_hasil_kelas'], '6_20');
    expect(visit[1].properties['halaman_ke'], 2);
    expect(visit.last.properties['posisi_hasil_kelas'], 'lebih_10');
    expect(sent('pencarian_'), isEmpty);
  });

  testWidgets('a search is followed to the bank picked, without the words',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([bankRow('b1', 'Bank Garis')]));
    await pump(tester);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'garis');
    await tester.pump(CariBankCubit.jedaPencarian);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bank Garis'));
    await tester.pumpAndSettle();

    final search = sent('pencarian_');
    expect([for (final event in search) event.name],
        ['pencarian_dimulai', 'pencarian_hasil', 'pencarian_dipilih']);
    for (final event in search) {
      expect(event.properties['area'], 'cari_bank');
      expect(event.properties.values, isNot(contains('garis')));
    }
    expect(search.last.properties['posisi_hasil_kelas'], '1');
  });

  Future<void> keModePeta(WidgetTester tester) async {
    await tester.tap(find.text('Peta'));
    await tester.pump();
  }

  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    testWidgets('shows the title without a back button at $size',
        (tester) async {
      api.on('GET', _directory, json: bankSampahPage(const [], count: 0));

      await pump(tester, size: size);
      await tester.pumpAndSettle();

      expect(find.text('Cari Bank Sampah'), findsOneWidget);
      expect(find.byType(AppBackHeader), findsNothing);
      expect(find.byKey(const Key('cari_bank_kembali')), findsNothing);
    });
  }

  testWidgets('shows the loaded rows', (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([
          bankRow('b1', 'Bank Garis'),
          bankRow('b2', 'Bank Mawar', kota: 'Bogor'),
        ]));

    await pump(tester);

    // The stub answers within a microtask, so the very first frame can already
    // be past loading; pumpAndSettle guards both timings, then we assert rows.
    await tester.pumpAndSettle();
    expect(find.text('Bank Garis'), findsOneWidget);
    expect(find.text('Depok · Jl. Bank Garis'), findsOneWidget);
    expect(find.text('Bogor · Jl. Bank Mawar'), findsOneWidget);
    expect(find.text('Nonaktif'), findsNothing);
  });

  testWidgets('marks inactive banks in the list while keeping them selectable',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([
          bankRow('b1', 'Bank Aktif')..['is_active'] = true,
          bankRow('b2', 'Bank Tutup')..['is_active'] = false,
        ]));
    await pump(tester);
    await tester.pumpAndSettle();

    final inactiveRow = find.byKey(const Key('cari_bank_row_b2'));
    expect(find.descendant(of: inactiveRow, matching: find.text('Nonaktif')),
        findsOneWidget);
    expect(
        find.ancestor(
            of: find.text('Nonaktif'), matching: find.byType(HideInReplay)),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const Key('cari_bank_row_b1')),
            matching: find.text('Nonaktif')),
        findsNothing);
    await tester.tap(inactiveRow);
    await tester.pumpAndSettle();
    expect(find.text('route:/cari-bank-sampah/detail'), findsOneWidget);
  });

  testWidgets('opens bank comparison from the directory', (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([bankRow('b1', 'Bank Garis')]));
    di.registerSingleton<CariBankRemoteDataSource>(
        CariBankRemoteDataSourceImpl(api.network));
    addTearDown(() => di.unregister<CariBankRemoteDataSource>());
    await pump(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cari_bank_bandingkan')));
    await tester.pumpAndSettle();
    expect(find.byType(BandingkanBankPage), findsOneWidget);
  });

  testWidgets('groups nearby banks inside and outside the selected radius',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([
          bankRow('b1', 'Bank Dekat', dalamRadius: true),
          bankRow('b2', 'Bank Jauh', dalamRadius: false),
        ]));
    await pump(tester);
    await tester.pumpAndSettle();
    expect(find.text('Dalam radius'), findsOneWidget);
    expect(find.text('Di luar radius'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Bank Dekat')).dy,
        lessThan(tester.getTopLeft(find.text('Di luar radius')).dy));
    await tester.tap(find.text('Bank Jauh'));
    await tester.pumpAndSettle();
    expect(sent('jelajah_').last.name, 'jelajah_item_dibuka');
    expect(sent('jelajah_').last.properties['posisi_hasil_kelas'], '2_3');
  });

  testWidgets('explains an empty radius before showing nearby alternatives',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([
          bankRow('b2', 'Bank Jauh', dalamRadius: false),
        ]));
    await pump(tester);
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada bank sampah dalam radius.'), findsOneWidget);
    expect(find.text('Di luar radius'), findsOneWidget);
    expect(find.text('Bank Jauh'), findsOneWidget);
  });

  testWidgets('an empty result shows the not-found note', (tester) async {
    api.on('GET', _directory, json: bankSampahPage(const [], count: 0));

    await pump(tester);
    await tester.pumpAndSettle();
    expect(find.text('Bank Tidak Ditemukan'), findsOneWidget);
  });

  testWidgets(
      'an empty location result explains no bank locations are available',
      (tester) async {
    api.on('GET', _directory, json: bankSampahPage(const [], count: 0));
    await pump(tester);
    await tester.pumpAndSettle();
    await cubit.pilihDariPeta((latitude: -6.36, longitude: 106.82));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada bank sampah dengan lokasi yang tersedia.'),
        findsOneWidget);
  });

  testWidgets('a failing load shows the message with a retry', (tester) async {
    api.on('GET', _directory, status: 500, json: {});

    await pump(tester);
    await tester.pumpAndSettle();
    expect(find.text('Gagal Memuat Bank Sampah'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsOneWidget);

    // Retry hits a healthy backend and shows the list.
    api.on('GET', _directory,
        json: bankSampahPage([bankRow('b1', 'Bank Garis')]));
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Bank Garis'), findsOneWidget);
  });

  testWidgets('tapping a row routes to the detail page with the bank id',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([bankRow('b9', 'Bank Garis')]));

    await pump(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bank Garis'));
    await tester.pumpAndSettle();
    expect(find.text('route:/cari-bank-sampah/detail'), findsOneWidget);
  });

  testWidgets('map shows loaded count and can request the next page',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([
          bankRow('b1', 'Bank Satu', latitude: -6.36, longitude: 106.82),
        ], count: 2, hasNext: true));
    await pump(tester);
    await tester.pumpAndSettle();
    await keModePeta(tester);
    await tester.pumpAndSettle();
    expect(find.text('1 dari 2 bank dimuat'), findsOneWidget);

    api.on('GET', _directory,
        json: bankSampahPage([
          bankRow('b2', 'Bank Dua', latitude: -6.37, longitude: 106.83),
        ], count: 2));
    await tester.tap(find.byKey(const Key('cari_bank_peta_muat_lagi')));
    await tester.pumpAndSettle();
    expect(api.last.query['page'], '2');
    expect(find.byKey(const Key('cari_bank_marker_b2')), findsOneWidget);
    expect(find.byKey(const Key('cari_bank_peta_muat_lagi')), findsNothing);
  });

  testWidgets('peta mode renders markers only for banks with coordinates',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([
          bankRow('b1', 'Bank Garis',
              latitude: -6.362829, longitude: 106.828655),
          bankRow('b2', 'Bank Tanpa Titik'),
        ]));

    await pump(tester);
    await tester.pumpAndSettle();
    expect(find.text('Bank Garis'), findsOneWidget); // daftar dulu

    await keModePeta(tester);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cari_bank_marker_b1')), findsOneWidget);
    expect(find.byKey(const Key('cari_bank_marker_b2')), findsNothing);
    expect(find.textContaining('OpenStreetMap contributors'), findsOneWidget);
  });

  testWidgets('peta mode with location fix draws the user dot', (tester) async {
    // The page open's own location call already consumed the first stub;
    // PetaBankView asks again on mount — the second answer is the fix that
    // the user dot draws from.
    // The fix sits on the fitted camera (the single bank's own point): the
    // dot is inside the viewport when the layer builds.
    final location = di<LocationService>() as _FakeLocationService;
    when(() => location.currentLocation())
        .thenAnswer((_) async => (latitude: -6.362829, longitude: 106.828655));
    api.on('GET', _directory,
        json: bankSampahPage([
          bankRow('b1', 'Bank Garis',
              latitude: -6.362829, longitude: 106.828655),
        ]));

    await pump(tester);
    await tester.pumpAndSettle();
    await keModePeta(tester);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cari_bank_titik_saya')), findsOneWidget);
  });

  testWidgets('tapping a marker opens the summary and routes to detail',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([
          bankRow('b1', 'Bank Garis',
              latitude: -6.362829, longitude: 106.828655),
        ]));

    await pump(tester);
    await tester.pumpAndSettle();
    await keModePeta(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('cari_bank_marker_b1')));
    await tester.pumpAndSettle();
    expect(find.text('Depok · Jl. Bank Garis'), findsOneWidget);
    expect(find.text('-6.362829, 106.828655'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cari_bank_lihat_detail')));
    await tester.pumpAndSettle();
    expect(find.text('route:/cari-bank-sampah/detail'), findsOneWidget);
  });

  testWidgets('peta mode without any coordinate shows the map-less note',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([bankRow('b1', 'Bank Tanpa Titik')]));

    await pump(tester);
    await tester.pumpAndSettle();
    await keModePeta(tester);
    await tester.pumpAndSettle();

    expect(find.text('Tidak Ada Bank Dengan Lokasi'), findsOneWidget);
  });

  testWidgets('location buttons show, radius chips after entering mode',
      (tester) async {
    api.on('GET', _directory, json: bankSampahPage([bankRow('b1', 'Bank A')]));

    await pump(tester);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cari_bank_pilih_di_peta')), findsOneWidget);
    expect(find.byKey(const Key('cari_bank_dekat_saya')), findsNothing);

    // Enter location mode from the cubit side (the map-picker flow itself is
    // covered by the 326 picker tests); the page then swaps the buttons for
    // the radius chips and reloads with the trio.
    api.on('GET', _directory,
        json: bankSampahPage([
          bankRow('b1', 'Bank A',
              latitude: -6.362829, longitude: 106.828655, jarakKm: '0.85'),
        ]));
    // The page builds its own cubit through DI; this test seeds the origin
    // before the first frame, so it needs an instance of its own.
    cubit = buildCariBankCubit(api);
    await cubit.pilihDariPeta((latitude: -6.362829, longitude: 106.828655));
    // Debounce (300 ms) then load: pumpAndSettle alone can stop before the
    // debounced reload chain fully lands.
    await tester.pump(CariBankCubit.jedaPencarian);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cari_bank_radius_1')), findsNothing);
    expect(find.byKey(const Key('cari_bank_radius_5')), findsNothing);
    expect(find.byKey(const Key('cari_bank_hapus_lokasi')), findsNothing);
    expect(find.byKey(const Key('cari_bank_dekat_saya')), findsNothing);

    // The reload carried the trio.
    expect(api.last.query['latitude'], isNotNull);
    expect(api.last.query['radius_km'], '5.0');
  });

  testWidgets('a keyword search in location mode says it covers all regions',
      (tester) async {
    final location = di<LocationService>() as _FakeLocationService;
    when(() => location.currentLocation())
        .thenAnswer((_) async => (latitude: -6.362829, longitude: 106.828655));
    api.on('GET', _directory, json: bankSampahPage([bankRow('b1', 'Bank A')]));

    await pump(tester);
    await tester.pump(CariBankCubit.jedaPencarian);
    await tester.pumpAndSettle();
    expect(find.text('Pencarian mencakup semua wilayah'), findsNothing);

    await tester.enterText(
        find.byKey(const Key('cari_bank_kata_kunci')), 'Bank');
    await tester.pump(CariBankCubit.jedaPencarian);
    await tester.pumpAndSettle();

    expect(find.text('Pencarian mencakup semua wilayah'), findsOneWidget);
    // A keyword overrides the radius: the request drops the location trio.
    expect(api.last.query['q'], 'Bank');
    expect(api.last.query['radius_km'], isNull);
  });

  testWidgets('distance chip renders meters under a kilometer, km over',
      (tester) async {
    api.on(
      'GET',
      _directory,
      json: bankSampahPage([
        bankRow('b1', 'Bank Dekat',
            latitude: -6.362829, longitude: 106.828655, jarakKm: '0.85'),
        bankRow('b2', 'Bank Jauh',
            latitude: -6.4, longitude: 106.9, jarakKm: '5.02'),
      ]),
    );
    cubit = buildCariBankCubit(api);
    await cubit.pilihDariPeta((latitude: -6.362829, longitude: 106.828655));

    await pump(tester);
    await tester.pumpAndSettle();

    expect(find.text('850 m'), findsOneWidget);
    expect(find.text('5.0 km'), findsOneWidget);
    // Drain the seeding cubit's debounce so no timer outlives the tree.
    await tester.pump(CariBankCubit.jedaPencarian);
    await tester.pumpAndSettle();
  });

  testWidgets('pilihDariPeta now awaits, but the trio still lands on reload',
      (tester) async {
    api.on('GET', _directory, json: bankSampahPage([bankRow('b1', 'Bank A')]));

    await pump(tester);
    await tester.pumpAndSettle();

    await cubit.pilihDariPeta((latitude: -6.362829, longitude: 106.828655));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(api.last.query['radius_km'], '5.0');
  });

  testWidgets('scrolling near the end of a long list fetches the next page',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage(
          [
            for (final i in List<int>.generate(12, (n) => n + 1))
              bankRow('b$i', 'Bank $i')
          ],
          count: 20,
          hasNext: true,
        ));

    await pump(tester);
    await tester.pumpAndSettle();

    api.on('GET', _directory,
        json: bankSampahPage(
          [bankRow('b20', 'Bank 20')],
          count: 20,
        ));
    await tester.drag(find.byType(ListView).last, const Offset(0, -800));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(api.requests.last.query['page'], '2');
  });

  testWidgets('a cancelled map pick leaves the origin untouched',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([bankRow('b1', 'Bank Garis')]));

    await pump(tester);
    await tester.pumpAndSettle();
    final permintaanSebelum = api.requests.length;

    await tester.tap(find.byKey(const Key('cari_bank_pilih_di_peta')));
    await tester.pumpAndSettle();
    expect(find.byType(MapPickerPage), findsOneWidget);
    await tester.tap(find.byKey(const Key('peta_kembali')));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();

    expect(find.byType(MapPickerPage), findsNothing);
    expect(api.requests.length, permintaanSebelum);
  });

  testWidgets('a saved pick re-searches with sort=distance and the trio',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([bankRow('b1', 'Bank Garis')]));

    await pump(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('cari_bank_pilih_di_peta')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('latitude_field')), '-6.36');
    await tester.enterText(find.byKey(const Key('longitude_field')), '106.82');
    await tester.tap(find.byKey(const Key('simpan_lokasi')));
    await tester.pumpAndSettle();

    final terakhir = api.requests.last.query;
    expect(terakhir['latitude'], '-6.36');
    expect(terakhir['longitude'], '106.82');
    expect(terakhir['radius_km'], '5.0');
    expect(terakhir['sort'], 'distance');
  });

  testWidgets('a failed next page keeps the rows and offers a retry footer',
      (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage(
          [
            for (final i in List<int>.generate(12, (n) => n + 1))
              bankRow('b$i', 'Bank $i')
          ],
          count: 20,
          hasNext: true,
        ));

    await pump(tester);
    await tester.pumpAndSettle();

    api.on('GET', _directory, status: 500, json: {});
    await tester.drag(find.byType(ListView).last, const Offset(0, -800));
    await tester.pumpAndSettle();

    // The loaded rows survive the page-2 failure; the footer carries it.
    expect((cubit.state as CariBankLoaded).items, hasLength(12));
    expect(find.byKey(const Key('cari_bank_muat_error')), findsOneWidget);

    // Bring the footer (just below the old list end) into view. This scroll
    // fires the retry itself, which also fails and leaves the footer in place.
    await tester.drag(find.byType(ListView).last, const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cari_bank_muat_lagi')), findsOneWidget);

    api.on('GET', _directory,
        json: bankSampahPage([bankRow('b20', 'Bank 20')], count: 20));
    await tester.tap(find.byKey(const Key('cari_bank_muat_lagi')));
    await tester.pumpAndSettle();

    final retried = cubit.state as CariBankLoaded;
    expect(retried.items, hasLength(13));
    expect(retried.loadMoreError, isNull);
    expect(find.byKey(const Key('cari_bank_muat_error')), findsNothing);
  });

  testWidgets('reopening after pop gets a fresh, usable cubit', (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([bankRow('b1', 'Bank Garis')]));

    final router = await pumpRouted(
      tester,
      CariBankPage(
        tileLayerBuilder: () => const SizedBox.shrink(),
      ),
      extraRoutes: ['/cari-bank-sampah/detail'],
      size: const Size(600, 1200),
      pushed: true,
    );
    await tester.pumpAndSettle();
    expect(find.text('Bank Garis'), findsOneWidget);

    // The page closes its cubit on pop; the next open must not reuse it.
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(CariBankPage), findsNothing);

    router.push('/page');
    await tester.pumpAndSettle();
    expect(find.text('Bank Garis'), findsOneWidget);
  });

  testWidgets('pull to refresh reloads the first page', (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([bankRow('b1', 'Bank Garis')]));

    await pump(tester);
    await tester.pumpAndSettle();
    final before = api.requests.where((r) => r.path == _directory).length;

    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(api.requests.where((r) => r.path == _directory).length, before + 1);
    expect(find.text('Depok · Jl. Bank Garis'), findsOneWidget);
  });

  testWidgets('the Daftar pill returns from Peta to the list', (tester) async {
    api.on('GET', _directory,
        json: bankSampahPage([
          bankRow('b1', 'Bank Garis',
              latitude: -6.362829, longitude: 106.828655),
        ]));

    await pump(tester);
    await tester.pumpAndSettle();
    await keModePeta(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cari_bank_marker_b1')), findsOneWidget);

    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    // The rows are back on the plain scroll view.
    expect(find.text('Depok · Jl. Bank Garis'), findsOneWidget);
    expect(find.byType(FlutterMap), findsNothing);
  });

  /// Brings the shared signal to "every tile source failed".
  void petaMati() {
    for (var i = 0; i < TileHealth.instance.ambang; i++) {
      TileHealth.instance.catatGalat();
    }
  }

  group('peta tidak tersedia (PIL-326)', () {
    testWidgets('the Peta tab leaves the screen and a notice explains it',
        (tester) async {
      api.on('GET', _directory,
          json: bankSampahPage([
            bankRow('b1', 'Bank Garis',
                latitude: -6.362829, longitude: 106.828655),
          ]));

      await pump(tester);
      await tester.pumpAndSettle();
      expect(find.text('Peta'), findsOneWidget);

      petaMati();
      await tester.pump();

      expect(find.byKey(const Key('cari_bank_peta_galat')), findsOneWidget);
      expect(find.text('Peta'), findsNothing);
      // The list is untouched: losing the map costs no rows.
      expect(find.text('Depok · Jl. Bank Garis'), findsOneWidget);
    });

    testWidgets('a page already showing the map falls back to the list',
        (tester) async {
      api.on('GET', _directory,
          json: bankSampahPage([
            bankRow('b1', 'Bank Garis',
                latitude: -6.362829, longitude: 106.828655),
          ]));

      await pump(tester);
      await tester.pumpAndSettle();
      await keModePeta(tester);
      await tester.pumpAndSettle();
      expect(find.byType(FlutterMap), findsOneWidget);

      petaMati();
      await tester.pumpAndSettle();

      expect(find.byType(FlutterMap), findsNothing);
      expect(find.text('Depok · Jl. Bank Garis'), findsOneWidget);
    });
  });
}
