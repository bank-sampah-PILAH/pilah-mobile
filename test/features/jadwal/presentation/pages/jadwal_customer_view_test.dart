import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:flutter/material.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/client/network_exception.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/design/layout/app_page_header.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/pages/approval_bank_sampah_list_page.dart';
import 'package:pilah_mobile/features/jadwal/domain/entities/jadwal_entity.dart';
import 'package:pilah_mobile/features/jadwal/domain/entities/jadwal_page_result.dart';
import 'package:pilah_mobile/features/jadwal/domain/repositories/jadwal_repository.dart';
import 'package:pilah_mobile/features/jadwal/presentation/states/jadwal_state.dart';
import 'package:pilah_mobile/features/jadwal/presentation/pages/jadwal_page.dart';
import 'package:pilah_mobile/features/jadwal/presentation/providers/jadwal_provider.dart';
import 'package:pilah_mobile/features/jadwal/presentation/widgets/jadwal_calendar.dart';
import '../../../../support/jadwal_provider_support.dart';

import '../../../../support/fake_analytics_client.dart';

class _JadwalRepository extends Mock implements JadwalRepository {}

void main() {
  testWidgets('marked day shows no count until its latest agenda resolves', (
    tester,
  ) async {
    final repository = _JadwalRepository();
    final today = DateTime(2026, 12, 3);
    final marked = DateTime(2026, 12, 4);
    const member = 'membership-a';
    final selected = Completer<Either<NetworkException, JadwalPageResult>>();
    final refreshed = Completer<Either<NetworkException, JadwalPageResult>>();
    var loads = 0;
    registerFallbackValue(today);
    when(() => repository.getCalendarDates(any(), any(), membershipId: member))
        .thenAnswer((_) async => Right({marked}));
    when(() => repository.getJadwal(page: 1, date: today, membershipId: member))
        .thenAnswer((_) async => const Right(
            JadwalPageResult(items: [], totalCount: 0, hasMore: false)));
    when(() =>
            repository.getJadwal(page: 1, date: marked, membershipId: member))
        .thenAnswer((_) => (++loads == 1 ? selected : refreshed).future);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        jadwalProvider.overrideWith(() => JadwalNotifier(repository))
      ],
      child: MaterialApp(
        home: JadwalPage(
            customerMode: true, initialDate: today, membershipId: member),
      ),
    ));
    await tester.pumpAndSettle();
    final marker = find.byKey(const ValueKey('jadwal-marker-2026-12-4'));
    expect(marker, findsOneWidget);
    expect(find.text('0 jadwal'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('jadwal-date-2026-12-4')));
    await tester.pump();
    expect(find.text('0 jadwal'), findsNothing);
    expect(find.text('Belum ada jadwal kegiatan'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(marker, findsOneWidget);

    final refresh =
        tester.widget<RefreshIndicator>(find.byType(RefreshIndicator));
    final pendingRefresh = refresh.onRefresh();
    final result = Right<NetworkException, JadwalPageResult>(JadwalPageResult(
      items: [
        JadwalEntity(
          id: 'marked',
          bankSampahId: 'bank-a',
          jenisKegiatan: 'penimbangan',
          mulaiPada: marked.add(const Duration(hours: 9)),
          selesaiPada: marked.add(const Duration(hours: 11)),
          lokasi: 'Balai Sintetis',
          status: 'diterbitkan',
        ),
      ],
      totalCount: 1,
      hasMore: false,
    ));
    selected.complete(result);
    await tester.pump();
    expect(find.text('0 jadwal'), findsNothing);
    expect(find.text('Balai Sintetis'), findsNothing);
    expect(marker, findsOneWidget);

    refreshed.complete(result);
    await pendingRefresh;
    await tester.pumpAndSettle();
    expect(find.text('1 jadwal'), findsOneWidget);
    expect(find.text('Balai Sintetis'), findsOneWidget);
    expect(marker, findsOneWidget);
  });

  testWidgets('wide customer agenda reuses the web header and side calendar',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _pumpCustomer(tester, const JadwalLoaded([]));

    expect(find.byType(AppPageHeader), findsOneWidget);
    final calendar = tester.getRect(find.byType(JadwalCalendar));
    final agenda = tester.getRect(find.text('0 jadwal'));
    expect(agenda.left, greaterThan(calendar.right));
    expect(find.text('Belum ada jadwal kegiatan'), findsOneWidget);
    expect(find.text('Buat Jadwal'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('customer sees only published schedules in a read-only view', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final schedules = [
      _schedule(
        id: 'published',
        location: 'Balai Warga',
        status: 'diterbitkan',
        isOverlapping: true,
      ),
      _schedule(id: 'draft', location: 'Draf', status: 'draft'),
      _schedule(id: 'cancelled', location: 'Dibatalkan', status: 'dibatalkan'),
      _schedule(id: 'completed', location: 'Selesai', status: 'selesai'),
    ];
    await _pumpCustomer(
        tester,
        JadwalLoaded(
          schedules,
          scheduledDates: {today},
          totalCount: 1,
        ));

    expect(find.text('Balai Warga'), findsOneWidget);
    expect(find.text('Penimbangan Sampah'), findsOneWidget);
    expect(find.byType(JadwalCalendar), findsOneWidget);
    expect(find.text(formatJadwalDayHeading(today)), findsOneWidget);
    expect(find.text('Draf'), findsNothing);
    expect(find.text('Dibatalkan'), findsNothing);
    expect(find.text('Selesai'), findsNothing);
    expect(find.textContaining('Diterbitkan'), findsOneWidget);
    expect(find.textContaining('diterbitkan'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Batalkan'), findsNothing);
    expect(find.text('Tandai Selesai'), findsNothing);
    expect(find.text('Buat Jadwal'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip &&
            widget.message == 'Jadwal bertumpuk di lokasi yang sama',
      ),
      findsNothing,
    );

    await tester.tap(find.text('Balai Warga'));
    await tester.pumpAndSettle();
    expect(find.text('Detail Jadwal'), findsOneWidget);
    expect(find.text('Ubah Jadwal'), findsNothing);
  });

  testWidgets('customer sees a spinner, not the empty state, while loading',
      (tester) async {
    await _pumpCustomer(tester, const JadwalLoaded([], isLoading: true));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Belum ada jadwal kegiatan'), findsNothing);
  });

  testWidgets('customer pull-to-refresh reloads visible calendar dates', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final agendaLoads = <({bool silent, DateTime? date})>[];
    final calendarLoads = <(DateTime, DateTime)>[];
    await _pumpCustomer(
      tester,
      const JadwalLoaded([]),
      onLoadJadwal: (
          {bool silent = false, DateTime? date, DateTime? dateTo}) async {
        agendaLoads.add((silent: silent, date: date));
      },
      onLoadCalendarDates: ({required startDate, required endDate}) async {
        calendarLoads.add((startDate, endDate));
      },
    );

    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pumpAndSettle();

    expect(
      agendaLoads.where((call) => call.silent && call.date == today),
      hasLength(1),
    );
    expect(calendarLoads, hasLength(2));
  });

  testWidgets('customer can select a date and sees a read-only empty state', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selectedDate = today.add(
      Duration(days: today.weekday == DateTime.sunday ? -1 : 1),
    );
    final agendaLoads = <DateTime?>[];
    await _pumpCustomer(
      tester,
      JadwalLoaded(
        [
          _schedule(
            id: 'published',
            location: 'Balai Warga',
            status: 'diterbitkan',
          ),
        ],
        scheduledDates: {today},
        totalCount: 1,
      ),
      onLoadJadwal: ({date, bool silent = false, dateTo}) async {
        if (!silent) agendaLoads.add(date);
      },
    );

    await tester.tap(
      find.byKey(
        ValueKey(
          'jadwal-date-${selectedDate.year}-${selectedDate.month}-${selectedDate.day}',
        ),
      ),
    );
    await tester.pump();

    expect(agendaLoads, contains(selectedDate));
    expect(find.text(formatJadwalDayHeading(selectedDate)), findsOneWidget);
    expect(find.text('Belum ada jadwal kegiatan'), findsOneWidget);
    expect(find.text('Buat Jadwal'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
  });
  testWidgets('the schedules are read for the bank the page was given',
      (tester) async {
    final notifier = await _pumpCustomer(
      tester,
      const JadwalLoaded([]),
      membershipId: 'membership-a',
    );

    // Told before the first load, so the list and the calendar dots are asked
    // for the same bank from the start rather than after a correction.
    expect(notifier.membershipCalls, ['membership-a']);
  });

  testWidgets('opening a schedule keeps the bank it was read for',
      (tester) async {
    final schedule = _schedule(
      id: 'schedule-1',
      location: 'Balai RW 03',
      status: 'diterbitkan',
    );
    await _pumpCustomer(
      tester,
      JadwalLoaded([schedule]),
      membershipId: 'membership-a',
    );

    await tester.tap(find.text('Balai RW 03'));
    await tester.pumpAndSettle();

    // The backend resolves a membership for the detail as well, so a card that
    // forgets the bank sends a nasabah with two banks to a 422.
    expect(_lastLocation, contains('keanggotaan_id=membership-a'));
  });

  testWidgets('a bank the nasabah may not open is not offered a retry',
      (tester) async {
    await _pumpCustomer(
      tester,
      const JadwalLocked('Keanggotaan dan bank sampah harus aktif.'),
      membershipId: 'membership-a',
    );

    expect(
        find.text('Keanggotaan dan bank sampah harus aktif.'), findsOneWidget);
    // Reloading cannot help; picking another bank can.
    expect(find.text('Coba Lagi'), findsNothing);
    expect(find.text('Bank sampah saya'), findsOneWidget);
  });

  testWidgets('the locked screen leads to the banks the nasabah does have',
      (tester) async {
    final analytics = FakeAnalyticsClient();
    await _pumpCustomer(
      tester,
      const JadwalLocked('Keanggotaan dan bank sampah harus aktif.'),
      membershipId: 'membership-a',
      analytics: analytics,
    );

    await tester.tap(find.text('Bank sampah saya'));
    await tester.pumpAndSettle();

    // The only way out of a bank that is no longer theirs is another bank, so
    // the button has to actually go there rather than just say so.
    expect(_lastLocation, ApprovalBankSampahListPage.route);
    expect(find.text('Bank Sampah Saya'), findsOneWidget);
    expect(analytics.events.single.name, 'bank_saya_dibuka');
    expect(analytics.events.single.properties, {'sumber': 'jadwal'});
  });

  group('which days a nasabah looked at, and what they found', () {
    final today = DateUtils.dateOnly(DateTime.now());
    final other = today.add(
      Duration(days: today.weekday == DateTime.sunday ? -1 : 1),
    );

    List<Map<String, Object>> viewed(FakeAnalyticsClient analytics) => [
          for (final event in analytics.events)
            if (event.name == 'jadwal_tanggal_dilihat') event.properties,
        ];

    Finder dayCell(DateTime date) => find.byKey(
          ValueKey('jadwal-date-${date.year}-${date.month}-${date.day}'),
        );

    testWidgets('the day it opens on, and whether one is coming', (
      tester,
    ) async {
      final analytics = FakeAnalyticsClient();
      await _pumpCustomer(
        tester,
        JadwalLoaded(const [], upcomingDates: {other}),
        analytics: analytics,
      );
      await tester.pump();

      expect(viewed(analytics), [
        {'cara': 'awal', 'ada_hasil': false, 'ada_mendatang': true},
      ]);
    });

    testWidgets('a day tapped that has a schedule', (tester) async {
      final analytics = FakeAnalyticsClient();
      await _pumpCustomer(
        tester,
        JadwalLoaded([
          _schedule(id: 'today', location: 'Balai', status: 'diterbitkan'),
        ]),
        analytics: analytics,
      );
      await tester.pump();

      await tester.tap(dayCell(other));
      await tester.pump();
      await tester.tap(dayCell(today));
      await tester.pump();

      expect(viewed(analytics), [
        {'cara': 'awal', 'ada_hasil': true, 'ada_mendatang': false},
        {'cara': 'ketuk', 'ada_hasil': false},
        {'cara': 'ketuk', 'ada_hasil': true},
      ]);
    });

    testWidgets('moving by week and by month, and changing the view', (
      tester,
    ) async {
      final analytics = FakeAnalyticsClient();
      await _pumpCustomer(tester, const JadwalLoaded([]), analytics: analytics);
      await tester.pump();

      await tester.tap(find.byTooltip('Minggu berikutnya'));
      await tester.pump();
      await tester.tap(find.byTooltip('Tampilkan kalender sebulan'));
      await tester.pump();
      await tester.tap(find.byTooltip('Bulan berikutnya'));
      await tester.pump();
      await tester.tap(find.byTooltip('Tampilkan satu minggu'));
      await tester.pump();

      expect(viewed(analytics).map((event) => event['cara']), [
        'awal',
        'minggu',
        'bulan',
      ]);
      expect([
        for (final event in analytics.events)
          if (event.name == 'jadwal_tampilan_diubah')
            event.properties['tampilan'],
      ], [
        'bulan',
        'minggu'
      ]);
    });

    testWidgets('a day left before it finished loading is not counted', (
      tester,
    ) async {
      final slow = Completer<void>();
      final analytics = FakeAnalyticsClient();
      await _pumpCustomer(
        tester,
        const JadwalLoaded([]),
        analytics: analytics,
        onLoadJadwal: ({date, bool silent = false, dateTo}) =>
            date == other ? slow.future : Future<void>.value(),
      );
      await tester.pump();

      await tester.tap(dayCell(other));
      await tester.pump();
      await tester.tap(dayCell(today));
      await tester.pump();
      slow.complete();
      await tester.pump();

      expect(viewed(analytics).map((event) => event['cara']), [
        'awal',
        'ketuk',
      ]);
    });
  });
}

/// The location the `:id` route was last built with, so a test can read what
/// the card actually asked for.
String? _lastLocation;

Future<TestJadwalNotifier> _pumpCustomer(
  WidgetTester tester,
  JadwalState initialState, {
  Future<void> Function({
    bool silent,
    DateTime? date,
    DateTime? dateTo,
  })? onLoadJadwal,
  Future<void> Function({
    required DateTime startDate,
    required DateTime endDate,
  })? onLoadCalendarDates,
  String? membershipId,
  FakeAnalyticsClient? analytics,
}) async {
  final notifier = TestJadwalNotifier(
    repository: UnusedJadwalRepository(),
    initialState: initialState,
    onLoadJadwal: onLoadJadwal,
    onLoadCalendarDates: onLoadCalendarDates,
  );
  final router = GoRouter(initialLocation: '/jadwal', routes: [
    GoRoute(
        path: '/jadwal',
        builder: (_, __) =>
            JadwalPage(customerMode: true, membershipId: membershipId),
        routes: [
          GoRoute(
              path: ':id',
              builder: (_, state) {
                _lastLocation = state.uri.toString();
                return const Scaffold(body: Text('Detail Jadwal'));
              }),
        ]),
    GoRoute(
        path: ApprovalBankSampahListPage.route,
        builder: (_, state) {
          _lastLocation = state.uri.toString();
          return const Scaffold(body: Text('Bank Sampah Saya'));
        }),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        jadwalProvider.overrideWith(() => notifier),
        if (analytics != null)
          analyticsClientProvider.overrideWithValue(analytics),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
  return notifier;
}

JadwalEntity _schedule({
  required String id,
  required String location,
  required String status,
  bool isOverlapping = false,
}) {
  final start = _todayAt(9).toUtc();
  return JadwalEntity(
    id: id,
    bankSampahId: 'bank-1',
    jenisKegiatan: 'penimbangan',
    mulaiPada: start,
    selesaiPada: start.add(const Duration(hours: 2)),
    lokasi: location,
    status: status,
    isOverlapping: isOverlapping,
  );
}

DateTime _todayAt(int hour) {
  final today = DateUtils.dateOnly(DateTime.now());
  return DateTime(today.year, today.month, today.day, hour);
}
