import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/cari_bank/data/datasources/cari_bank_remote_data_source.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/bandingkan_bank_page.dart';
import 'package:pilah_mobile/services/di.dart';
import 'package:pilah_mobile/features/map/presentation/widgets/location_service.dart';

import '../../../../support/cari_bank_support.dart';
import '../../../../support/pump_app.dart';
import '../../../../support/stub_api.dart';

class _TestLocationService extends LocationService {
  Lokasi? location;
  Completer<Lokasi?>? pending;
  @override
  Future<Lokasi?> currentLocation() =>
      pending?.future ?? Future.value(location);
}

void main() {
  late StubApi api;
  late _TestLocationService location;
  const directory = '/api/v1/bank-sampah';

  setUp(() {
    api = StubApi();
    location = _TestLocationService();
    di.allowReassignment = true;
    di.registerSingleton<LocationService>(location);
    addTearDown(() => di.unregister<LocationService>());
    di.allowReassignment = true;
    di.registerSingleton<CariBankRemoteDataSource>(
        CariBankRemoteDataSourceImpl(api.network));
    addTearDown(() => di.unregister<CariBankRemoteDataSource>());
  });

  Future<void> showPage(WidgetTester tester) async {
    await pumpRouted(tester, const BandingkanBankPage(),
        pushed: true, size: const Size(900, 1200));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bandingkan_pencarian')));
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String id) async {
    final tile = find.byKey(Key('bandingkan_pilih_$id'));
    if (tile.evaluate().isEmpty) {
      await tester.tap(find.byTooltip('Tampilkan pilihan bank'));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  testWidgets('compares services and prices side by side and removes a bank',
      (tester) async {
    api.on('GET', directory,
        json: bankSampahPage(
            [bankRow('b1', 'Bank Satu'), bankRow('b2', 'Bank Dua')]));
    api.on('GET', '$directory/b1',
        json: bankDetailJson(layanan: [
          layananJson('PET', 'Botol', '1500.00')
            ..['harga_berlaku_mulai'] = '2026-12-01',
          layananJson('KRS', 'Kardus', '2000.00')..['harga_per_kg'] = null,
          layananJson('', 'Lain', '100.00'),
        ])
          ..['nama'] = 'Bank Satu');
    api.on('GET', '$directory/b2',
        json: bankDetailJson(layanan: [
          layananJson('PET', 'Botol', '2500.00'),
        ])
          ..['nama'] = 'Bank Dua');
    await showPage(tester);
    await choose(tester, 'b1');
    await choose(tester, 'b2');
    expect(find.text('Rp 1.500/kg'), findsOneWidget);
    expect(find.text('Berlaku sejak 1 Desember 2026'), findsOneWidget);
    expect(find.text('Rp 2.500/kg'), findsOneWidget);
    expect(find.text('Harga belum tersedia'), findsOneWidget);
    expect(find.text('Tidak diterima'), findsNWidgets(2));
    await tester.tap(find.widgetWithText(TextButton, 'Bank Satu').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail_bank_kembali')), findsOneWidget);
    await tester.tap(find.byKey(const Key('detail_bank_kembali')));
    await tester.pumpAndSettle();
    expect(find.text('Rp 2.500/kg'), findsOneWidget);
    await tester.tap(find.byTooltip('Hapus Bank Dua'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih minimal dua bank untuk membandingkan.'),
        findsOneWidget);
  });

  testWidgets('matches material and category instead of bank-specific codes',
      (tester) async {
    api.on('GET', directory,
        json: bankSampahPage(
            [bankRow('b1', 'Bank Satu'), bankRow('b2', 'Bank Dua')]));
    api.on('GET', '$directory/b1',
        json: bankDetailJson(layanan: [
          layananJson('SM-001', 'Botol PET', '3000.00'),
          layananJson('SM-002', 'Kertas', '1200.00'),
        ]));
    api.on('GET', '$directory/b2',
        json: bankDetailJson(layanan: [
          layananJson('SM-001', 'Kardus', '800.00'),
          layananJson('OTHER', '  KERTAS  ', '1500.00'),
        ]));
    await showPage(tester);
    await choose(tester, 'b1');
    await choose(tester, 'b2');
    expect(find.text('Botol PET'), findsOneWidget);
    expect(find.text('Kardus'), findsOneWidget);
    expect(find.text('Rp 3.000/kg'), findsOneWidget);
    expect(find.text('Rp 800/kg'), findsOneWidget);
    expect(find.text('Rp 1.200/kg'), findsOneWidget);
    expect(find.text('Rp 1.500/kg'), findsOneWidget);
    expect(find.text('Tidak diterima'), findsNWidgets(2));
    final table = tester.widget<Table>(find.byType(Table));
    TableRow rowNamed(String name) => table.children.singleWhere((row) => find
        .descendant(
            of: find.byWidget(row.children.first), matching: find.text(name))
        .evaluate()
        .isNotEmpty);
    void expectCell(TableRow row, int column, String text) => expect(
        find.descendant(
            of: find.byWidget(row.children[column]), matching: find.text(text)),
        findsOneWidget);
    final botol = rowNamed('Botol PET');
    expectCell(botol, 1, 'Rp 3.000/kg');
    expectCell(botol, 2, 'Tidak diterima');
    final kardus = rowNamed('Kardus');
    expectCell(kardus, 1, 'Tidak diterima');
    expectCell(kardus, 2, 'Rp 800/kg');
    final kertas = rowNamed('  KERTAS  ');
    expectCell(kertas, 1, 'Rp 1.200/kg');
    expectCell(kertas, 2, 'Rp 1.500/kg');
  });

  testWidgets('retries a failed detail and reports an inactive bank',
      (tester) async {
    api.on('GET', directory,
        json: bankSampahPage(
            [bankRow('b1', 'Bank Satu'), bankRow('b2', 'Bank Dua')]));
    api.on('GET', '$directory/b1', status: 500, json: {});
    api.on('GET', '$directory/b2', json: bankDetailJson(isActive: false));
    await showPage(tester);
    await choose(tester, 'b1');
    await choose(tester, 'b2');
    expect(find.text('Bank tidak aktif'), findsOneWidget);
    api.on('GET', '$directory/b1', json: bankDetailJson());
    await tester.tap(find.text('Gagal memuat. Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada layanan'), findsOneWidget);
  });

  testWidgets('retries directory loading and searches active banks',
      (tester) async {
    api.on('GET', directory, status: 500, json: {});
    await showPage(tester);
    expect(find.text('Gagal memuat bank. Coba lagi'), findsOneWidget);
    api.on('GET', directory,
        json: bankSampahPage([bankRow('b1', 'Bank Satu')]));
    await tester.tap(find.text('Gagal memuat bank. Coba lagi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Satu');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(api.last.query['q'], 'Satu');
    expect(api.last.query.containsKey('include_inactive'), isFalse);
    expect(find.text('Bank Satu'), findsWidgets);
  });

  testWidgets('paginates banks, limits selection and handles an empty search',
      (tester) async {
    api.on('GET', directory,
        json: bankSampahPage(
            [bankRow('b1', 'Bank Satu'), bankRow('b2', 'Bank Dua')],
            count: 4, hasNext: true));
    for (final id in ['b1', 'b2', 'b3']) {
      api.on('GET', '$directory/$id', json: bankDetailJson());
    }
    await showPage(tester);
    api.on('GET', directory,
        json: bankSampahPage(
            [bankRow('b3', 'Bank Tiga'), bankRow('b4', 'Bank Empat')],
            count: 4));
    await tester.tap(find.text('Muat lebih banyak bank'));
    await tester.pumpAndSettle();
    expect(api.last.query['page'], '2');
    await choose(tester, 'b1');
    await choose(tester, 'b2');
    await choose(tester, 'b3');
    await tester.tap(find.byTooltip('Tampilkan pilihan bank'));
    await tester.pumpAndSettle();
    final fourth = tester
        .widget<CheckboxListTile>(find.byKey(const Key('bandingkan_pilih_b4')));
    expect(fourth.onChanged, isNull);
    api.on('GET', directory, json: bankSampahPage(const []));
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'tidak ada');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada bank yang ditemukan.'), findsOneWidget);
    expect(find.byTooltip('Hapus Bank Satu'), findsOneWidget);
  });

  testWidgets('phone comparison shows each bank without horizontal scrolling',
      (tester) async {
    api.on('GET', directory,
        json: bankSampahPage(
            [bankRow('b1', 'Bank Satu'), bankRow('b2', 'Bank Dua')]));
    api.on('GET', '$directory/b1',
        json:
            bankDetailJson(layanan: [layananJson('PET', 'Botol', '1500.00')]));
    api.on('GET', '$directory/b2', json: bankDetailJson());
    await pumpRouted(tester, const BandingkanBankPage(),
        pushed: true, size: const Size(390, 1000));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tampilkan pilihan bank'));
    await tester.pumpAndSettle();
    await choose(tester, 'b1');
    await choose(tester, 'b2');
    expect(find.byTooltip('Tampilkan pilihan bank'), findsOneWidget);
    expect(find.text('Hasil perbandingan'), findsOneWidget);
    expect(find.text('Lokasi Anda tidak tersedia'), findsNWidgets(2));
    expect(find.text('Botol'), findsOneWidget);
    expect(find.text('Rp 1.500/kg'), findsOneWidget);
    expect(find.text('Tidak diterima'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'phone shows an empty services state and picker searches as typed',
      (tester) async {
    api.on('GET', directory,
        json: bankSampahPage(
            [bankRow('b1', 'Bank Satu'), bankRow('b2', 'Bank Dua')]));
    api.on('GET', '$directory/b1', json: bankDetailJson());
    api.on('GET', '$directory/b2', json: bankDetailJson());
    await pumpRouted(tester, const BandingkanBankPage(),
        pushed: true, size: const Size(390, 1000));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tampilkan pilihan bank'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('bandingkan_pencarian')), 'Satu');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(api.last.query['q'], 'Satu');
    await choose(tester, 'b1');
    expect(api.last.query.containsKey('q'), isFalse);
    await choose(tester, 'b2');
    expect(find.text('Tidak ada layanan'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compares straight-line distances in meters and kilometers',
      (tester) async {
    location.pending = Completer<Lokasi?>();
    api.on('GET', directory,
        json: bankSampahPage([
          bankRow('b1', 'Bank Dekat', latitude: 0, longitude: 0.0005),
          bankRow('b2', 'Bank Jauh', latitude: 0, longitude: 0.01),
          bankRow('b3', 'Bank Hampir Satu Kilometer',
              latitude: 0, longitude: 0.0089),
          bankRow('b4', 'Bank Tanpa Lokasi'),
        ]));
    for (final id in ['b1', 'b2', 'b3', 'b4']) {
      api.on('GET', '$directory/$id',
          json: bankDetailJson()
            ..['id'] = id
            ..remove('latitude')
            ..remove('longitude'));
    }
    await showPage(tester);
    await choose(tester, 'b1');
    await choose(tester, 'b2');
    expect(find.text('Mencari lokasi Anda...'), findsNWidgets(2));
    location.pending!.complete((latitude: 0.0, longitude: 0.0));
    await tester.pumpAndSettle();
    expect(find.text('Jarak garis lurus'), findsOneWidget);
    expect(find.text('60 m'), findsOneWidget);
    expect(find.text('1.1 km'), findsOneWidget);
    await choose(tester, 'b3');
    expect(find.text('990 m'), findsOneWidget);
    await tester.tap(find.byTooltip('Hapus Bank Hampir Satu Kilometer'));
    await tester.pumpAndSettle();
    await choose(tester, 'b4');
    expect(find.text('Lokasi bank tidak tersedia'), findsOneWidget);
  });
}
