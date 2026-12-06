import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/client/network_exception.dart';
import 'package:pilah_mobile/design/constants/nasabah_style.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/beranda/data/nasabah_repository.dart';
import 'package:pilah_mobile/features/riwayat/domain/entities/riwayat_entities.dart';
import 'package:pilah_mobile/features/riwayat/domain/repositories/riwayat_repository.dart';
import 'package:pilah_mobile/features/riwayat/domain/use_cases/riwayat_use_cases.dart';
import 'package:pilah_mobile/features/pencairan/domain/use_cases/pencairan_use_cases.dart';
import 'package:pilah_mobile/features/riwayat/presentation/providers/riwayat_history_provider.dart';
import 'package:pilah_mobile/features/riwayat/presentation/pages/nasabah_history_screen.dart';
import 'package:pilah_mobile/preview/preview_nasabah_repository.dart';
import 'package:pilah_mobile/services/di.dart';

import 'package:pilah_mobile/features/bank_sampah_approval/domain/active_membership_selection.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/domain/entities/nasabah_membership_entity.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/providers/active_membership_provider.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/providers/nasabah_approval_provider.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/states/nasabah_approval_state.dart';

import '../../support/active_membership_support.dart';
import '../../support/auth_support.dart';
import '../../support/fake_analytics_client.dart';
import '../../support/nasabah_approval_support.dart';
import '../../support/pencairan_support.dart';
import '../../support/stub_api.dart';

/// Serves the balance card through [NasabahRepository] — the contract the
/// screen's saldo column reads directly.
/// A repository whose balance call is refused the way the backend refuses a
/// bank that stopped being openable.
class _LockedRepository extends PreviewNasabahRepository {
  @override
  Future<NasabahBalance> balance(String membershipId) async =>
      throw const NasabahApiException(
        'Akses belum tersedia. Pastikan akun, keanggotaan, dan bank sampah aktif.',
        statusCode: 403,
      );
}

class _Repository extends PreviewNasabahRepository {
  _Repository({this.updatedAt});

  final DateTime? updatedAt;
  String amount = '12500.50';
  int balanceRequests = 0;

  /// Banks the screen asked for, in order, so a test can say which one it
  /// opened on rather than only how many times it loaded.
  final askedFor = <String>[];

  @override
  Future<NasabahBalance> balance(String membershipId) async {
    balanceRequests++;
    askedFor.add(membershipId);
    return NasabahBalance(amount, updatedAt);
  }
}

/// The setoran tab loads through the same repository-backed provider as the
/// production screen.
class _RiwayatRepository implements RiwayatRepository {
  _RiwayatRepository({this.pendingHistory});

  final Completer<Either<NetworkException, RiwayatHistory>>? pendingHistory;
  final detailRequests = <(String, String)>[];

  @override
  Future<Either<NetworkException, RiwayatHistory>> history(
    String membershipId, {
    int page = 1,
  }) =>
      pendingHistory?.future ??
      Future.value(Right(NasabahHistory([
        NasabahActivity('t1', DateTime(2026, 9, 23), 'setoran', '5000.00'),
      ], false)));

  @override
  Future<Either<NetworkException, RiwayatSetoranDetail>> setoranDetail(
    String membershipId,
    String transactionId,
  ) async {
    detailRequests.add((membershipId, transactionId));
    return Right(
      NasabahSetoranDetail(
        date: DateTime(2026, 9, 23),
        type: 'setoran',
        amount: '5000.00',
        note: 'Setoran rutin',
        balanceAfter: '12500.50',
        items: const [
          NasabahSetoranItem(
              name: 'Plastik PET',
              weight: '1.000',
              price: '5000.00',
              subtotal: '5000.00'),
        ],
      ),
    );
  }
}

void main() {
  late _RiwayatRepository riwayatRepository;

  Future<void> pumpScreen(
    WidgetTester tester,
    PreviewNasabahRepository repo, {
    _RiwayatRepository? historyRepository,
    bool settle = true,
    String? membershipId = 'm1',
    MemoryAppStorage? storage,
    List<NasabahMembershipEntity>? memberships,
    FakeAnalyticsClient? analytics,
  }) async {
    riwayatRepository = historyRepository ?? _RiwayatRepository();
    di.registerSingleton<NasabahRepository>(repo);
    di.registerFactory<RiwayatRepository>(() => riwayatRepository);
    di.registerFactory<PencairanUseCases>(
        () => buildPencairanUseCases(StubApi()));
    addTearDown(() async {
      await di.unregister<NasabahRepository>();
      await di.unregister<RiwayatRepository>();
      await di.unregister<PencairanUseCases>();
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [
        if (analytics != null)
          analyticsClientProvider.overrideWithValue(analytics),
        authenticationProvider.overrideWith(
          () => authNotifierIn(
              Authenticated(authEntity: testAuth(role: 'nasabah'))),
        ),
        riwayatHistoryProvider.overrideWith(
          () => RiwayatHistoryNotifier(
            GetRiwayatHistoryUseCase(riwayatRepository),
            GetRiwayatSetoranDetailUseCase(riwayatRepository),
          ),
        ),
        activeMembershipSelectionProvider.overrideWithValue(
          storage == null
              ? ActiveMembershipSelection.none()
              : ActiveMembershipSelection(storage),
        ),
        if (memberships != null)
          nasabahApprovalProvider.overrideWith(
            () => TestNasabahApprovalNotifier(
              initialState: NasabahApprovalLoaded(memberships),
            ),
          ),
      ],
      child: MaterialApp(
        home: NasabahHistoryScreen(membershipId: membershipId),
      ),
    ));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  testWidgets('opens on the active bank when the route names none',
      (tester) async {
    final storage = MemoryAppStorage();
    await ActiveMembershipSelection(storage).select('u1', 'membership-a');
    final repository = _Repository();

    // Reached from the navigation bar rather than from the beranda, so there
    // is no `keanggotaan_id` on the route. Before PIL-235 that left a nasabah
    // with two banks facing the picker on a screen they had just opened.
    await pumpScreen(
      tester,
      repository,
      membershipId: null,
      storage: storage,
      memberships: [
        membershipRow('membership-a'),
        membershipRow('membership-b'),
      ],
    );

    expect(repository.askedFor, ['membership-a']);
  });

  testWidgets('a bank that may not be opened is not offered a retry',
      (tester) async {
    await pumpScreen(tester, _LockedRepository());

    // Same shape as jadwal: the refusal is the answer, so reloading cannot
    // help and the way out is another bank.
    expect(
      find.text(
          'Akses belum tersedia. Pastikan akun, keanggotaan, dan bank sampah aktif.'),
      findsOneWidget,
    );
    expect(find.text('Coba lagi'), findsNothing);
    expect(find.text('Bank sampah saya'), findsOneWidget);
  });

  testWidgets('shows when the balance was last updated', (tester) async {
    await pumpScreen(tester, _Repository(updatedAt: DateTime(2026, 9, 20, 9)));

    expect(find.text('Diperbarui 20/09/2026'), findsOneWidget);
  });

  testWidgets('shows a loading indicator while history is pending',
      (tester) async {
    final pending = Completer<Either<NetworkException, RiwayatHistory>>();
    await pumpScreen(
      tester,
      _Repository(),
      historyRepository: _RiwayatRepository(pendingHistory: pending),
      settle: false,
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending.complete(Right(NasabahHistory([], false)));
    await tester.pumpAndSettle();
  });

  testWidgets('says "Saldo saat ini" when no update time is known',
      (tester) async {
    await pumpScreen(tester, _Repository());

    expect(find.text('Saldo saat ini'), findsOneWidget);
  });

  testWidgets('refreshes the balance from the server when the app resumes',
      (tester) async {
    final repository = _Repository();
    await pumpScreen(tester, repository);
    expect(repository.balanceRequests, 1);

    repository.amount = '494000.00';
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(repository.balanceRequests, 2);
    expect(find.text('Rp 494.000'), findsOneWidget);
  });

  testWidgets('tab refresh (Muat ulang) reloads the saldo too', (tester) async {
    final repository = _Repository();
    await pumpScreen(tester, repository);
    expect(repository.balanceRequests, 1);

    repository.amount = '494000.00';
    await tester.tap(find.byTooltip('Muat ulang'));
    await tester.pumpAndSettle();

    expect(repository.balanceRequests, 2);
    expect(find.text('Rp 494.000'), findsOneWidget);
  });

  testWidgets('changing between Setoran and Pencairan is noted',
      (tester) async {
    final analytics = FakeAnalyticsClient();
    await pumpScreen(tester, _Repository(), analytics: analytics);
    bool isTabChange(({String name, Map<String, Object> properties}) event) =>
        event.name == 'riwayat_filter_diubah';
    expect(analytics.events.where(isTabChange), isEmpty);

    await tester.tap(find.widgetWithText(Tab, 'Pencairan'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Setoran'));
    await tester.pumpAndSettle();

    expect([
      for (final event in analytics.events.where(isTabChange))
        '${event.name} ${event.properties['jenis_filter']} '
            '${event.properties['nilai_kelas']}'
    ], [
      'riwayat_filter_diubah tipe pencairan',
      'riwayat_filter_diubah tipe setoran',
    ]);
  });

  testWidgets('opening a setoran loads its detail for this membership',
      (tester) async {
    await pumpScreen(tester, _Repository());

    await tester.tap(find.textContaining('5.000'));
    await tester.pumpAndSettle();

    expect(riwayatRepository.detailRequests, [('m1', 't1')]);
    expect(find.text('Plastik PET'), findsOneWidget);
  });

  testWidgets('a wide window keeps balance, tabs and both lists in one column',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpScreen(tester, _Repository());

    expect(tester.getSize(find.byType(TabBar)).width,
        lessThanOrEqualTo(NasabahStyle.maxWidth));
    expect(tester.getSize(find.byType(TabBarView)).width,
        lessThanOrEqualTo(NasabahStyle.maxWidth));
    expect(
        tester.getCenter(find.byType(TabBarView)).dx, closeTo(1400 / 2, 0.5));
  });

  testWidgets('a phone-width window still uses the full width', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpScreen(tester, _Repository());

    expect(tester.getSize(find.byType(TabBarView)).width, 400);
  });
}
