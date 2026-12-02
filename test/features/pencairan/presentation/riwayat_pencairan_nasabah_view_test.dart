import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/client/network_exception.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/pencairan/domain/model/pencairan.dart';
import 'package:pilah_mobile/features/pencairan/domain/model/riwayat_pencairan_filter.dart';
import 'package:pilah_mobile/features/pencairan/domain/use_cases/pencairan_use_cases.dart';
import 'package:pilah_mobile/features/pencairan/presentation/providers/riwayat_pencairan_provider.dart';
import 'package:pilah_mobile/features/pencairan/presentation/widgets/pencairan_history_tab.dart';

import '../../../support/fake_analytics_client.dart';

class _MockUseCases extends Mock implements PencairanUseCases {}

Pencairan _row({
  String id = 'p-1',
  String bankSampahNama = 'Bank Sampah Kenanga',
}) =>
    Pencairan(
      id: id,
      nasabahId: 'n-1',
      nasabahNama: 'Ayu Nasabah',
      bankSampahNama: bankSampahNama,
      nominal: 150000,
      metode: MetodePencairan.transfer,
      tanggal: DateTime(2026, 9, 27, 9, 5),
      keterangan: 'Keterangan terbaru',
      status: 'tercatat',
      saldoSebelum: 200000,
      saldoSesudah: 50000,
      diperbarui: true,
    );

void main() {
  setUpAll(() => registerFallbackValue(const RiwayatPencairanFilter()));

  late _MockUseCases useCases;

  setUp(() {
    useCases = _MockUseCases();
    when(() => useCases.getRiwayat(any()))
        .thenAnswer((_) async => Right([_row()]));
  });

  Future<void> pumpView(WidgetTester tester,
      {FakeAnalyticsClient? analytics}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (analytics != null)
            analyticsClientProvider.overrideWithValue(analytics),
          riwayatPencairanProvider.overrideWith(
            () => RiwayatPencairanNotifier(useCases),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PencairanHistoryTab())),
      ),
    );
  }

  testWidgets('shows payouts in the same activity card style as setoran',
      (tester) async {
    await pumpView(tester);
    await tester.pumpAndSettle();

    expect(find.text('Pencairan'), findsOneWidget);
    expect(find.text('− Rp 150.000'), findsOneWidget);
    expect(find.text('27/09/2026 · 09.05'), findsOneWidget);
    expect(find.text('Transfer'), findsNothing);
    expect(find.text('Keterangan terbaru'), findsNothing);
    expect(find.text('Riwayat Pencairan'), findsOneWidget);
    expect(find.text('Edit Pencairan'), findsNothing);
  });

  testWidgets('names the bank each payout came from', (tester) async {
    when(() => useCases.getRiwayat(any())).thenAnswer((_) async => Right([
          _row(),
          _row(id: 'p-2', bankSampahNama: 'Bank Sampah Induk Mawar'),
        ]));

    await pumpView(tester);
    await tester.pumpAndSettle();

    // This list is account-wide by design, unlike the setoran tab beside it,
    // so a nasabah with several banks needs to see which bank paid out.
    expect(find.text('Bank Sampah Kenanga'), findsOneWidget);
    expect(find.text('Bank Sampah Induk Mawar'), findsOneWidget);
  });

  testWidgets('tapping a payout opens a read-only detail sheet',
      (tester) async {
    await pumpView(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pencairan'));
    await tester.pumpAndSettle();

    expect(find.text('Detail Pencairan'), findsOneWidget);
    expect(find.text('Rp 150.000'), findsNWidgets(2),
        reason: 'nominal, and dibayar since nothing was taken off');
    expect(find.text('Potongan'), findsOneWidget);
    expect(find.text('Transfer'), findsOneWidget);
    expect(find.textContaining('27 September 2026'), findsOneWidget);
    expect(find.text('Keterangan terbaru'), findsOneWidget);
    expect(find.text('Saldo sebelum'), findsOneWidget);
    expect(find.text('Rp 200.000'), findsOneWidget);
    expect(find.text('Rp 50.000'), findsOneWidget);
    expect(find.text('Edit Pencairan'), findsNothing);
    expect(find.text('Riwayat Perubahan'), findsNothing);
  });

  testWidgets('opening a payout is noted, with no word of what is in it',
      (tester) async {
    final analytics = FakeAnalyticsClient();
    await pumpView(tester, analytics: analytics);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pencairan'));
    await tester.pumpAndSettle();

    final opened = analytics.events
        .singleWhere((event) => event.name == 'riwayat_detail_dibuka');
    expect(opened.properties, {'jenis_aktivitas': 'pencairan'});

    final list = [
      for (final event in analytics.events)
        if (event.name.startsWith('jelajah_')) event
    ];
    expect([for (final event in list) event.name],
        ['jelajah_dimulai', 'jelajah_item_dibuka']);
    expect(list.first.properties['area'], 'riwayat_pencairan');
    expect(list.first.properties['jumlah_hasil_kelas'], '1_5');
    expect(list.last.properties['posisi_hasil_kelas'], '1');
  });

  testWidgets('renders multiple payouts in the history list', (tester) async {
    when(() => useCases.getRiwayat(any())).thenAnswer(
      (_) async => Right([
        _row(),
        _row(id: 'p-2', bankSampahNama: 'Bank Sampah BTH'),
      ]),
    );

    await pumpView(tester);
    await tester.pumpAndSettle();

    expect(find.text('Pencairan'), findsNWidgets(2));
    expect(find.text('− Rp 150.000'), findsNWidgets(2));
  });

  testWidgets('shows a loading indicator while history is being fetched',
      (tester) async {
    final result = Completer<Either<NetworkException, List<Pencairan>>>();
    when(() => useCases.getRiwayat(any())).thenAnswer((_) => result.future);

    await pumpView(tester);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    result.complete(Right([_row()]));
    await tester.pumpAndSettle();
    expect(find.text('Pencairan'), findsOneWidget);
  });

  testWidgets('shows an empty state when the Nasabah has no payouts',
      (tester) async {
    when(() => useCases.getRiwayat(any())).thenAnswer((_) async => Right([]));

    await pumpView(tester);
    await tester.pumpAndSettle();

    expect(find.text('Belum ada riwayat pencairan'), findsOneWidget);
  });

  testWidgets('allows retry after a history request fails', (tester) async {
    var attempts = 0;
    when(() => useCases.getRiwayat(any())).thenAnswer((_) async {
      attempts++;
      if (attempts == 1) {
        return Left(NetworkException(message: 'Layanan tidak tersedia'));
      }
      return Right([_row()]);
    });

    await pumpView(tester);
    await tester.pumpAndSettle();

    expect(find.text('Layanan tidak tersedia'), findsOneWidget);
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.text('Pencairan'), findsOneWidget);
  });

  testWidgets('allows pull-to-refresh', (tester) async {
    await pumpView(tester);
    await tester.pumpAndSettle();

    unawaited(
      tester.state<RefreshIndicatorState>(find.byType(RefreshIndicator)).show(),
    );
    await tester.pumpAndSettle();

    verify(() => useCases.getRiwayat(any())).called(2);
  });

  testWidgets('refreshing keeps the list on screen with a spinner below it',
      (tester) async {
    await pumpView(tester);
    await tester.pumpAndSettle();
    final reload = Completer<Either<NetworkException, List<Pencairan>>>();
    when(() => useCases.getRiwayat(any())).thenAnswer((_) => reload.future);

    await tester.tap(find.byTooltip('Muat ulang'));
    await tester.pump();

    expect(find.text('Pencairan'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    reload.complete(Right([_row(), _row(id: 'p-2')]));
    await tester.pumpAndSettle();

    expect(find.text('Pencairan'), findsNWidgets(2));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    verify(() => useCases.getRiwayat(any())).called(2);
  });
}
