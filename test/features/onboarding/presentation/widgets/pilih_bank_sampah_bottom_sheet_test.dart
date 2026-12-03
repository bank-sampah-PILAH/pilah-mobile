import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/pilih_bank_sampah_bottom_sheet.dart';
import 'package:pilah_mobile/features/cari_bank/data/datasources/cari_bank_remote_data_source.dart';
import 'package:pilah_mobile/features/map/presentation/widgets/location_service.dart';
import 'package:pilah_mobile/services/di.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';

import '../../../../support/cari_bank_support.dart';
import '../../../../support/onboarding_support.dart';
import '../../../../support/pump_app.dart';
import '../../../../support/stub_api.dart';

const _path = '/api/v1/bank-sampah';

class _Location extends LocationService {
  @override
  Future<Lokasi?> currentLocation() async => null;
}

// PIL-308 paginated the directory — stubs answer the envelope form.
Map<String, dynamic> _page(List<dynamic> results) => {
      'count': results.length,
      'previous': null,
      'next': null,
      'results': results
    };

Map<String, dynamic> _bank(String id, String nama, {String kota = 'Depok'}) =>
    {'id': id, 'nama': nama, 'alamat': 'Jl. $nama', 'kota': kota};

void main() {
  late StubApi api;
  BankSampahDirectoryEntity? picked;

  setUp(() {
    api = StubApi();
    picked = null;
    di.allowReassignment = true;
    di.registerSingleton<LocationService>(_Location());
    di.registerSingleton<CariBankRemoteDataSource>(
        CariBankRemoteDataSourceImpl(api.network));
    addTearDown(() => di.unregister<LocationService>());
    addTearDown(() => di.unregister<CariBankRemoteDataSource>());
    api.on('GET', _path,
        json: _page([
          _bank('b1', 'Bank Melati'),
          _bank('b2', 'Bank Mawar', kota: ''),
        ]));
  });

  Future<void> openSheet(WidgetTester tester,
      {Map<String, String> joined = const {}}) async {
    await pumpRouted(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            onPressed: () async {
              picked = await showModalBottomSheet<BankSampahDirectoryEntity>(
                context: context,
                isScrollControlled: true,
                builder: (_) => PilihBankSampahBottomSheet(joinedBanks: joined),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
      wrap: (app) => withOnboarding(app, buildOnboardingDataSource(api)),
      size: const Size(800, 1800),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
  }

  testWidgets('shows a spinner, then the directory', (tester) async {
    await openSheet(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();

    expect(find.text('Bank Melati'), findsOneWidget);
    expect(find.text('Depok · Jl. Bank Melati'), findsOneWidget);
    expect(find.text('Jl. Bank Mawar'), findsOneWidget);
  });

  testWidgets('searching narrows the list, with a note when nothing matches',
      (tester) async {
    await openSheet(tester);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Bank Melati');
    await tester.pump();
    expect(find.text('Bank Mawar'), findsNothing);
    expect(find.text('Depok · Jl. Bank Melati'), findsOneWidget);

    // Matching by kota too — Mawar has an empty kota so only Melati matches.
    await tester.enterText(find.byType(TextField), 'depok');
    await tester.pump();
    expect(find.text('Depok · Jl. Bank Melati'), findsOneWidget);
    expect(find.text('Jl. Bank Mawar'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.text('Bank sampah tidak ditemukan.'), findsOneWidget);
  });

  testWidgets('marks banks the nasabah already joined instead of hiding them',
      (tester) async {
    // PIL-539: a joined bank stays visible with its label in place of the
    // address, and tapping it does not pick it.
    await openSheet(tester, joined: {'b1': 'Sudah tergabung'});
    await tester.pumpAndSettle();

    expect(find.text('Bank Melati'), findsOneWidget);
    expect(find.text('Sudah tergabung'), findsOneWidget);
    expect(find.text('Depok · Jl. Bank Melati'), findsNothing);
    expect(find.text('Bank Mawar'), findsOneWidget);

    await tester.tap(find.text('Bank Melati'));
    await tester.pumpAndSettle();
    expect(find.text('Cari nama bank sampah...'), findsOneWidget);
  });

  testWidgets('an empty directory says so', (tester) async {
    api.on('GET', _path, json: _page(const []));
    await openSheet(tester);
    await tester.pumpAndSettle();

    expect(find.text('Belum ada bank sampah yang tersedia.'), findsOneWidget);
  });

  testWidgets('a failed load shows the message and can be retried',
      (tester) async {
    api.on('GET', _path, status: 500, json: {});
    await openSheet(tester);
    await tester.pumpAndSettle();
    expect(find.text('Internal Server Error'), findsOneWidget);

    api.on('GET', _path, json: _page([_bank('b1', 'Bank Melati')]));
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();

    expect(find.text('Bank Melati'), findsOneWidget);
  });

  testWidgets('a bank on page two is listed and selectable', (tester) async {
    api.onRequest('GET', _path, json: (options) {
      if (options.uri.queryParameters['page'] == '2') {
        return _page([_bank('b21', 'Bank Kedua Puluh Satu')]);
      }
      return {
        'count': 21,
        'previous': null,
        'next': 'http://api.test$_path?page=2',
        'results': [_bank('b1', 'Bank Melati')],
      };
    });

    await openSheet(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bank Kedua Puluh Satu'));
    await tester.pumpAndSettle();
    expect(picked?.id, 'b21');
  });

  testWidgets('choosing a bank closes the sheet with it', (tester) async {
    await openSheet(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bank Melati'));
    await tester.pumpAndSettle();

    expect(picked?.id, 'b1');
  });

  testWidgets('comparison excludes joined banks and returns an eligible choice',
      (tester) async {
    api.on('GET', _path,
        json: _page([
          _bank('b1', 'Bank Melati'),
          _bank('b2', 'Bank Mawar'),
          _bank('b3', 'Bank Lama')
        ]));
    api.on('GET', '$_path/b1', json: bankDetailJson());
    api.on('GET', '$_path/b2', json: bankDetailJson());
    await openSheet(tester, joined: {'b3': 'Sudah tergabung'});
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bandingkan Bank Sampah'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bandingkan_pilih_b3')), findsNothing);
    await tester.enterText(
        find.byKey(const Key('bandingkan_pencarian')), 'Mawar');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bandingkan_pilih_b1')), findsNothing);
    expect(find.byKey(const Key('bandingkan_pilih_b2')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('bandingkan_pencarian')), '');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bandingkan_pilih_b1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bandingkan_pilih_b2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bandingkan_gunakan_b2')));
    await tester.pumpAndSettle();
    expect(picked?.id, 'b2');
    expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
  });

  testWidgets(
      'cancel keeps picker open and insufficient banks explains next step',
      (tester) async {
    await openSheet(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bandingkan Bank Sampah'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back).last);
    await tester.pumpAndSettle();
    expect(picked, isNull);
    expect(find.text('Cari nama bank sampah...'), findsOneWidget);
  });

  testWidgets(
      'comparison is unavailable when fewer than two eligible banks remain',
      (tester) async {
    await openSheet(tester, joined: {'b1': 'Sudah tergabung'});
    await tester.pumpAndSettle();
    final button = tester.widget<AppButton>(
        find.widgetWithText(AppButton, 'Bandingkan Bank Sampah'));
    expect(button.onPressed, isNull);
    expect(find.textContaining('setidaknya dua bank'), findsOneWidget);
    await tester.tap(find.text('Bank Mawar'));
    await tester.pumpAndSettle();
    expect(picked?.id, 'b2');
  });

  testWidgets('a bank removed while comparing cannot be returned',
      (tester) async {
    api.on('GET', '$_path/b1', json: bankDetailJson());
    api.on('GET', '$_path/b2', json: bankDetailJson());
    await openSheet(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bandingkan Bank Sampah'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bandingkan_pilih_b1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bandingkan_pilih_b2')));
    await tester.pumpAndSettle();
    api.on('GET', _path, json: _page([_bank('b1', 'Bank Melati')]));
    await tester.tap(find.byKey(const Key('bandingkan_gunakan_b2')));
    await tester.pumpAndSettle();
    expect(picked, isNull);
    expect(find.textContaining('tidak lagi tersedia'), findsOneWidget);
  });

  testWidgets('an inactive bank cannot be chosen after its details load',
      (tester) async {
    api.on('GET', '$_path/b1', json: bankDetailJson(isActive: false));
    api.on('GET', '$_path/b2', json: bankDetailJson());
    await openSheet(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bandingkan Bank Sampah'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bandingkan_pilih_b1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bandingkan_pilih_b2')));
    await tester.pumpAndSettle();
    final button = tester
        .widget<AppButton>(find.byKey(const Key('bandingkan_gunakan_b1')));
    expect(button.onPressed, isNull);
    expect(find.text('Bank tidak aktif'), findsOneWidget);
  });

  testWidgets('failed availability check stays in the picker and allows retry',
      (tester) async {
    api.on('GET', '$_path/b1', json: bankDetailJson());
    api.on('GET', '$_path/b2', json: bankDetailJson());
    await openSheet(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bandingkan Bank Sampah'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bandingkan_pilih_b1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bandingkan_pilih_b2')));
    await tester.pumpAndSettle();
    api.on('GET', _path, status: 500, json: {});
    await tester.tap(find.byKey(const Key('bandingkan_gunakan_b2')));
    await tester.pumpAndSettle();
    expect(picked, isNull);
    expect(find.text('Coba Lagi'), findsOneWidget);
    api.on('GET', _path, json: _page([_bank('b1', 'Bank Melati')]));
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Bank Melati'), findsOneWidget);
  });
}
