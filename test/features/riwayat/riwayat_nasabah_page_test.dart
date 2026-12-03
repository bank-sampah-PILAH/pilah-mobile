import 'dart:async';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/client/network_exception.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/riwayat/domain/entities/riwayat_entities.dart';
import 'package:pilah_mobile/features/riwayat/domain/repositories/riwayat_repository.dart';
import 'package:pilah_mobile/features/riwayat/domain/use_cases/riwayat_use_cases.dart';
import 'package:pilah_mobile/features/riwayat/presentation/providers/riwayat_history_provider.dart';
import 'package:pilah_mobile/features/riwayat/presentation/pages/riwayat_nasabah_page.dart';

import '../../support/fake_analytics_client.dart';

class TestRiwayatRepository extends Mock implements RiwayatRepository {}

/// Hosts the page under a notifier backed by a mocked repository.
Future<void> host(
  WidgetTester tester,
  TestRiwayatRepository repo, {
  List<NasabahActivity> initial = const [],
  bool hasNext = false,
  FakeAnalyticsClient? analytics,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (analytics != null)
          analyticsClientProvider.overrideWithValue(analytics),
        riwayatHistoryProvider.overrideWith(
          () => RiwayatHistoryNotifier(
            GetRiwayatHistoryUseCase(repo),
            GetRiwayatSetoranDetailUseCase(repo),
          ),
        ),
      ],
      child: const MaterialApp(
        home: Scaffold(body: RiwayatNasabahPage(membershipId: 'member-b')),
      ),
    ),
  );
}

NasabahActivity row(String id, String amount) => NasabahActivity.fromJson({
      'id': id,
      'tanggal': '2026-09-23T08:00:00+07:00',
      'tipe': 'setoran',
      'total_nilai': amount,
    });

void main() {
  setUp(() {
    registerFallbackValue(
      Left<NetworkException, RiwayatHistory>(
          NetworkException(message: 'offline')),
    );
  });

  testWidgets('loads page 1 and renders amounts with rupiah grouping',
      (tester) async {
    final repo = TestRiwayatRepository();
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
      (_) async => Right(RiwayatHistory([row('a', '12500.00')], false)),
    );
    await host(tester, repo, initial: [row('a', '12500.00')]);
    await tester.pumpAndSettle();

    verify(() => repo.history('member-b', page: 1)).called(1);
    expect(find.text('Riwayat Setoran'), findsOneWidget);
    expect(find.textContaining('12.500'), findsOneWidget);
    expect(find.text('Belum ada aktivitas'), findsNothing);
  });

  testWidgets('a failed request offers retry without an empty claim',
      (tester) async {
    final repo = TestRiwayatRepository();
    var calls = 0;
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
      (_) async {
        calls++;
        return calls == 1
            ? Left(NetworkException(message: 'offline'))
            : Right(RiwayatHistory([row('a', '12500.00')], false));
      },
    );
    await host(tester, repo);
    await tester.pumpAndSettle();

    expect(find.text('Belum ada aktivitas'), findsNothing);
    expect(find.text('Coba Lagi'), findsOneWidget);
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('12.500'), findsOneWidget);
  });

  testWidgets('an empty response has an explicit empty state', (tester) async {
    final repo = TestRiwayatRepository();
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
      (_) async => Right(const RiwayatHistory([], false)),
    );
    await host(tester, repo);
    await tester.pumpAndSettle();

    expect(find.text('Belum ada aktivitas'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsNothing);
  });

  testWidgets('loads the next page without replacing earlier activities',
      (tester) async {
    final repo = TestRiwayatRepository();
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
      (invocation) async {
        final page = invocation.namedArguments[#page] as int;
        return Right(RiwayatHistory(
          [row(page == 1 ? 'a' : 'b', page == 1 ? '12500.00' : '20000.00')],
          page == 1,
        ));
      },
    );
    await host(tester, repo);
    await tester.pumpAndSettle();
    expect(find.text('Muat Lagi'), findsOneWidget);
    await tester.tap(find.text('Muat Lagi'));
    await tester.pumpAndSettle();

    verify(() => repo.history('member-b', page: 2)).called(1);
    expect(find.textContaining('12.500'), findsOneWidget);
    expect(find.textContaining('20.000'), findsOneWidget);
    expect(find.text('Muat Lagi'), findsNothing);
  });

  testWidgets('tapping a row opens the itemized detail sheet', (tester) async {
    final repo = TestRiwayatRepository();
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
      (_) async =>
          Right(RiwayatHistory([row('transaction-1', '12500.00')], false)),
    );
    when(() => repo.setoranDetail(any(), any())).thenAnswer(
      (_) async => Right(
        NasabahSetoranDetail.fromJson(const {
          'tanggal': '2026-09-23T08:00:00+07:00',
          'tipe': 'setoran',
          'total_nilai': '12500.00',
          'catatan': 'Setoran rutin',
          'saldo_setelah_transaksi': '25000.00',
          'items': [
            {
              'nama_sampah_snapshot': 'Plastik PET',
              'berat': '1.000',
              'harga_snapshot': '12500.00',
              'subtotal': '12500.00',
            },
          ],
        }),
      ),
    );
    await host(tester, repo);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Setoran'));
    await tester.pumpAndSettle();

    verify(() => repo.setoranDetail('member-b', 'transaction-1')).called(1);
    expect(find.text('Detail Setoran'), findsOneWidget);
    expect(find.text('Plastik PET'), findsOneWidget);
    expect(find.text('1 kg'), findsOneWidget);
    expect(find.text('Setoran rutin'), findsOneWidget);
  });

  testWidgets('opening a setoran is noted, with no word of what is in it',
      (tester) async {
    final repo = TestRiwayatRepository();
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
      (_) async => Right(RiwayatHistory([row('a', '12500.00')], false)),
    );
    when(() => repo.setoranDetail(any(), any())).thenAnswer(
      (_) async => Left(NetworkException(message: 'offline')),
    );
    final analytics = FakeAnalyticsClient();
    await host(tester, repo, analytics: analytics);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Setoran'));
    await tester.pumpAndSettle();

    final opened = analytics.events
        .singleWhere((event) => event.name == 'riwayat_detail_dibuka');
    expect(opened.properties, {'jenis_aktivitas': 'setoran'});
  });

  testWidgets('the list is followed from first page to the row opened',
      (tester) async {
    final repo = TestRiwayatRepository();
    when(() => repo.history(any(), page: 1)).thenAnswer((_) async => Right(
        RiwayatHistory([row('a', '1000.00'), row('b', '2000.00')], true)));
    when(() => repo.history(any(), page: 2)).thenAnswer(
        (_) async => Right(RiwayatHistory([row('c', '3000.00')], false)));
    when(() => repo.setoranDetail(any(), any())).thenAnswer(
      (_) async => Left(NetworkException(message: 'offline')),
    );
    final analytics = FakeAnalyticsClient();
    await host(tester, repo, analytics: analytics);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Muat Lagi'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('3.000'));
    await tester.pumpAndSettle();

    final list = [
      for (final event in analytics.events)
        if (event.name.startsWith('jelajah_')) event
    ];
    expect([for (final event in list) event.name],
        ['jelajah_dimulai', 'jelajah_dimuat_lagi', 'jelajah_item_dibuka']);
    expect(list.first.properties['area'], 'riwayat_setoran');
    expect(list.first.properties['jumlah_hasil_kelas'], '1_5');
    expect(list[1].properties['halaman_ke'], 2);
    expect(list.last.properties['posisi_hasil_kelas'], '2_3');
    expect(
        {for (final event in list) event.properties['alur_id']}, hasLength(1));
  });

  testWidgets('pulling down reloads the first page', (tester) async {
    final repo = TestRiwayatRepository();
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
      (_) async => Right(RiwayatHistory([row('a', '12500.00')], false)),
    );
    await host(tester, repo);
    await tester.pumpAndSettle();
    clearInteractions(repo);
    unawaited(tester
        .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
        .show());
    await tester.pumpAndSettle();
    verify(() => repo.history('member-b', page: 1)).called(1);
  });

  testWidgets('detail failure retains its message and retries', (tester) async {
    final repo = TestRiwayatRepository();
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
      (_) async => Right(RiwayatHistory([row('a', '12500.00')], false)),
    );
    var calls = 0;
    when(() => repo.setoranDetail(any(), any())).thenAnswer((_) async {
      if (++calls == 1) {
        return Left(NetworkException(message: 'Data tidak ditemukan.'));
      }
      return Right(NasabahSetoranDetail.fromJson({
        'tanggal': '2026-09-23T08:00:00+07:00',
        'tipe': 'setoran',
        'total_nilai': '12500.00',
        'saldo_setelah_transaksi': '25000.00',
        'catatan': '',
        'items': [],
      }));
    });
    await host(tester, repo);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Setoran'));
    await tester.pumpAndSettle();
    expect(find.text('Data tidak ditemukan.'), findsOneWidget);
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Data tidak ditemukan.'), findsNothing);
  });
  testWidgets('the reload icon resets history to the first page',
      (tester) async {
    final repo = TestRiwayatRepository();
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
        (_) async => Right(RiwayatHistory([row('a', '12500.00')], false)));
    await host(tester, repo);
    await tester.pumpAndSettle();
    clearInteractions(repo);
    await tester.tap(find.byTooltip('Muat ulang'));
    await tester.pumpAndSettle();
    verify(() => repo.history('member-b', page: 1)).called(1);
    verifyNever(() => repo.history('member-b', page: 2));
  });
  testWidgets('retries the detail request after a failed sheet load',
      (tester) async {
    final repo = TestRiwayatRepository();
    var calls = 0;
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
      (_) async =>
          Right(RiwayatHistory([row('transaction-1', '12500.00')], false)),
    );
    when(() => repo.setoranDetail(any(), any())).thenAnswer(
      (_) async {
        calls++;
        if (calls == 1) {
          return Left(NetworkException(message: 'offline'));
        }
        return Right(
          NasabahSetoranDetail.fromJson(const {
            'tanggal': '2026-09-23T08:00:00+07:00',
            'tipe': 'setoran',
            'total_nilai': '12500.00',
            'saldo_setelah_transaksi': '25000.00',
            'items': [
              {
                'nama_sampah_snapshot': 'Plastik PET',
                'berat': '1.000',
                'harga_snapshot': '12500.00',
                'subtotal': '12500.00',
              },
            ],
          }),
        );
      },
    );
    await host(tester, repo);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Setoran'));
    await tester.pumpAndSettle();
    expect(find.text('Plastik PET'), findsNothing);

    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text('Plastik PET'), findsOneWidget);
  });

  testWidgets('the Muat ulang button re-asks page 1, not the next page',
      (tester) async {
    final repo = TestRiwayatRepository();
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
      (invocation) async {
        final page = invocation.namedArguments[#page] as int;
        return Right(RiwayatHistory(
          [row('a$page', '12500.00')],
          page == 1,
        ));
      },
    );
    await host(tester, repo);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Muat ulang'));
    await tester.pumpAndSettle();

    // Reset, not page+1: a refresh that appended page 2's rows would be
    // indistinguishable from paging.
    verify(() => repo.history('member-b', page: 1)).called(2);
    verifyNever(() => repo.history(any(), page: 2));
    expect(find.textContaining('12.500'), findsOneWidget);
  });

  testWidgets('pull-to-refresh re-asks page 1 too', (tester) async {
    final repo = TestRiwayatRepository();
    when(() => repo.history(any(), page: any(named: 'page'))).thenAnswer(
      (invocation) async =>
          Right(RiwayatHistory([row('a', '12500.00')], false)),
    );
    await host(tester, repo);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, 200));
    await tester.pumpAndSettle();

    verify(() => repo.history('member-b', page: 1)).called(2);
    verifyNever(() => repo.history(any(), page: 2));
  });
}
