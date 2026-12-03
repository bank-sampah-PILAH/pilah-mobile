import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pilah_mobile/design/constants/nasabah_style.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/transaksi/analytics/riwayat_analytics.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/widgets/nasabah_page_app_bar.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/widgets/active_membership_scope.dart';
import 'package:pilah_mobile/features/beranda/data/nasabah_repository.dart';
import 'package:pilah_mobile/features/beranda/presentation/widgets/nasabah_membership_content.dart';
import 'package:pilah_mobile/features/beranda/presentation/widgets/nasabah_resource.dart';
import 'package:pilah_mobile/features/pencairan/presentation/widgets/pencairan_history_tab.dart';
import 'package:pilah_mobile/features/riwayat/presentation/pages/riwayat_nasabah_page.dart';
import 'package:pilah_mobile/features/riwayat/presentation/pages/nasabah_pdf_preview_button.dart';
import 'package:pilah_mobile/services/di.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

/// Re-key history on account or membership changes to discard stale responses.
class NasabahHistoryScreen extends ConsumerStatefulWidget {
  const NasabahHistoryScreen({
    super.key,
    required this.membershipId,
    this.initialPencairan = false,
  });
  final String? membershipId;
  final bool initialPencairan;

  @override
  ConsumerState<NasabahHistoryScreen> createState() =>
      _NasabahHistoryScreenState();
}

class _NasabahHistoryScreenState extends ConsumerState<NasabahHistoryScreen> {
  Future<void> Function()? _reloadBalance;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authenticationProvider);
    final auth = state is Authenticated ? state.authEntity : null;
    final member = widget.membershipId;
    return Scaffold(
      backgroundColor: NasabahStyle.background,
      appBar: const NasabahPageAppBar(title: 'Tabungan Saya'),
      body: SafeArea(
        child: auth?.role != 'nasabah'
            ? const Center(child: Text('Silakan masuk sebagai nasabah.'))
            : ActiveMembershipScope(
                membershipId: member,
                builder: (context, membership) => NasabahMembershipContent(
                  key: ValueKey(
                      (auth!.id, auth.email, auth.token, membership.id)),
                  membershipId: membership.id,
                  onSelect: membership.select,
                  // One column for balance, tabs and both lists, so a wide window
                  // does not stretch the card and the Pencairan list.
                  builder: (id) => Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints:
                          const BoxConstraints(maxWidth: NasabahStyle.maxWidth),
                      child: Column(
                        children: [
                          NasabahResource<NasabahBalance>(
                            refreshOnResume: true,
                            key: ValueKey((
                              'balance',
                              auth.id,
                              auth.email,
                              auth.token,
                              id,
                            )),
                            load: () => di<NasabahRepository>().balance(id),
                            registerReload: (reload) => _reloadBalance = reload,
                            builder: (_, balance) => Container(
                              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: NasabahStyle.emerald,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.lg),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'SALDO TABUNGAN',
                                          style: NasabahStyle.text(
                                            11,
                                            weight: AppFontWeight.semibold,
                                            color: NasabahStyle.emeraldLight,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          nasabahRupiah(balance.amount),
                                          style: NasabahStyle.text(
                                            24,
                                            weight: AppFontWeight.bold,
                                            color: Colors.white,
                                            height: 1.25,
                                          ),
                                        ),
                                        Text(
                                          balance.updatedAt == null
                                              ? 'Saldo saat ini'
                                              : 'Diperbarui ${nasabahDate(balance.updatedAt!)}',
                                          style: NasabahStyle.text(
                                            12,
                                            color: NasabahStyle.emeraldLight,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  const Icon(
                                    Icons.account_balance_wallet_outlined,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            child: DefaultTabController(
                              length: 2,
                              initialIndex: widget.initialPencairan ? 1 : 0,
                              child: _NoteTabChanges(
                                  child: Column(
                                children: [
                                  Container(
                                    margin: const EdgeInsets.fromLTRB(
                                        16, 12, 16, 8),
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: NasabahStyle.line
                                          .withValues(alpha: 0.25),
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.md),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: TabBar(
                                            dividerColor: Colors.transparent,
                                            indicatorSize:
                                                TabBarIndicatorSize.tab,
                                            indicator: BoxDecoration(
                                              color: NasabahStyle.emerald,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                      AppRadius.md),
                                            ),
                                            labelColor: Colors.white,
                                            unselectedLabelColor:
                                                NasabahStyle.muted,
                                            labelStyle: NasabahStyle.text(14,
                                                weight: AppFontWeight.semibold),
                                            tabs: const [
                                              Tab(text: 'Setoran'),
                                              Tab(text: 'Pencairan'),
                                            ],
                                          ),
                                        ),
                                        NasabahPdfPreviewButton(
                                            membershipId: id),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: TabBarView(
                                      children: [
                                        ProviderScope(
                                          key: ValueKey((
                                            auth.id,
                                            auth.email,
                                            auth.token,
                                            id,
                                          )),
                                          child: RiwayatNasabahPage(
                                            membershipId: id,
                                            onRefresh: () async {
                                              await _reloadBalance?.call();
                                            },
                                          ),
                                        ),
                                        const PencairanHistoryTab(),
                                      ],
                                    ),
                                  ),
                                ],
                              )),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Notes a move between the Setoran and Pencairan tabs, by tap or by swipe.
class _NoteTabChanges extends ConsumerStatefulWidget {
  const _NoteTabChanges({required this.child});

  final Widget child;

  @override
  ConsumerState<_NoteTabChanges> createState() => _NoteTabChangesState();
}

class _NoteTabChangesState extends ConsumerState<_NoteTabChanges> {
  TabController? _tabs;
  late int _shown;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = DefaultTabController.of(context);
    if (identical(tabs, _tabs)) return;
    _tabs?.removeListener(_onChange);
    _tabs = tabs..addListener(_onChange);
    _shown = tabs.index;
  }

  void _onChange() {
    final tabs = _tabs!;
    // The controller also speaks while the tabs are still moving.
    if (tabs.indexIsChanging || tabs.index == _shown) return;
    _shown = tabs.index;
    riwayatFilterChanged(
      ref.read(analyticsClientProvider),
      RiwayatFilterKind.tipe,
      value: _shown == 0 ? 'setoran' : 'pencairan',
    );
  }

  @override
  void dispose() {
    _tabs?.removeListener(_onChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
