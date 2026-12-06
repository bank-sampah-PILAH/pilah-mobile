import 'package:pilah_mobile/core/router/pushed_page_surface.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/design/layout/layout_breakpoint.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/core/bases/widgets/app_refresh_indicator.dart';
import 'package:pilah_mobile/core/bases/widgets/custom_search_field.dart';
import 'package:pilah_mobile/core/bases/widgets/empty_view.dart';
import 'package:pilah_mobile/core/bases/widgets/skeleton_list_item.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/layout/content_frame.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/widgets/app_back_header.dart';
import '../../domain/model/draft_pencairan.dart';
import '../providers/draft_list_provider.dart';
import '../states/draft_list_state.dart';
import '../widgets/draft_format.dart';
import '../widgets/draft_status_badge.dart';
import '../widgets/pencairan_konfirmasi_sheet.dart';
import '../widgets/pencairan_sort_button.dart';
import '../widgets/pencairan_ui.dart';
import 'draft_editor_args.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

/// The pencairan screen: saved drafts to resume, and the way to start a new one.
class DraftListPage extends StatelessWidget {
  static const route = '/draft-pencairan';
  static const routePilih = '/draft-pencairan/pilih';
  static const routeEditor = '/draft-pencairan/editor';

  const DraftListPage({super.key});

  @override
  Widget build(BuildContext context) => const DraftListView()
      .heatmapPushed('daftar-draft', route: DraftListPage.route);
}

class DraftListView extends ConsumerStatefulWidget {
  const DraftListView({super.key});

  @override
  ConsumerState<DraftListView> createState() => _DraftListViewState();
}

class _DraftListViewState extends ConsumerState<DraftListView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(draftListProvider.notifier).load();
    });
  }

  Future<void> _open(BuildContext context, WidgetRef ref, String route,
      {Object? extra}) async {
    await context.push<Object?>(route, extra: extra);
    // Whatever happened over there, the list may have changed.
    if (mounted) await ref.read(draftListProvider.notifier).load();
  }

  /// The picker hands back who was picked, and the editor is opened from here
  /// rather than in its place, so the list reloads when the editor is left and
  /// shows the draft that was just saved.
  Future<void> _buat(BuildContext context, WidgetRef ref) async {
    final terpilih =
        await context.push<List<Kandidat>>(DraftListPage.routePilih);
    if (terpilih != null && terpilih.isNotEmpty && context.mounted) {
      await context.push<Object?>(
        DraftListPage.routeEditor,
        extra: DraftEditorArgs.baru(terpilih),
      );
    }
    if (mounted) await ref.read(draftListProvider.notifier).load();
  }

  @override
  Widget build(BuildContext context) {
    // Di layar lebar tombol buat ada di header halaman, seperti Nasabah dan
    // Harga; FAB hanya untuk layar sempit.
    final wide = context.layoutBreakpoint != LayoutBreakpoint.compact;
    final state = ref.watch(draftListProvider);
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        // A desktop window keeps the list to the same column as the laporan;
        // the lists scroll across the body so their scrollbar is at the edge.
        child: ContentFrame(
          child: Column(
            children: [
              ContentInset(
                child: AppBackHeader(
                  backKey: const Key('kembali'),
                  title: 'Pencairan',
                  actions: [
                    if (wide)
                      AppButton(
                        key: const Key('buat-pencairan'),
                        label: 'Buat Pencairan',
                        icon: Icons.add,
                        expand: false,
                        onPressed: () => _buat(context, ref),
                      ),
                  ],
                ),
              ),
              const ContentInset(child: _SearchBar()),
              ContentInset(child: _FilterChips(state: state)),
              Expanded(
                child: _Body(
                  state: state,
                  onOpen: (context, route, {extra}) =>
                      _open(context, ref, route, extra: extra),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: wide
          ? null
          : FloatingActionButton.extended(
              heroTag: 'draft_list_fab',
              backgroundColor: AppColors.greenDark,
              foregroundColor: Colors.white,
              onPressed: () => _buat(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Buat Pencairan'),
            ),
    );
  }
}

/// The search field stays in step with state so clearing the search empties it.
class _SearchBar extends ConsumerStatefulWidget {
  const _SearchBar();

  @override
  ConsumerState<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends ConsumerState<_SearchBar> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(draftListProvider);
    final notifier = ref.read(draftListProvider.notifier);
    ref.listen<DraftListState>(draftListProvider, (previous, next) {
      if (previous?.query != next.query && _controller.text != next.query) {
        _controller.text = next.query;
      }
    });
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: CustomSearchField(
              key: const Key('cari-draft'),
              controller: _controller,
              hintText: 'Cari nama, pembuat, atau tanggal',
              onChanged: notifier.setQuery,
            ),
          ),
          const SizedBox(width: 8),
          PencairanSortButton<DraftSortField>(
            buttonKey: const Key('urutkan-draft'),
            itemKeyPrefix: 'urut-draft-',
            fields: DraftSortField.values,
            labelOf: (field) => field.label,
            current: state.urutan.field,
            ascending: state.urutan.ascending,
            onSort: notifier.setUrutan,
          ),
        ],
      ),
    );
  }
}

class _FilterChips extends ConsumerWidget {
  final DraftListState state;

  const _FilterChips({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(draftListProvider.notifier);
    Widget chip(Key key, String label, DraftStatus? value) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: PencairanChip(
            key: key,
            label: label,
            selected: state.filter == value,
            count: state.status == DraftListStatus.loaded
                ? state.jumlah(value)
                : null,
            onTap: () => notifier.setFilter(value),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(children: [
        chip(const Key('filter-semua'), 'Semua', null),
        chip(const Key('filter-draft'), 'Draft', DraftStatus.draft),
        chip(const Key('filter-dikonfirmasi'), 'Dikonfirmasi',
            DraftStatus.dikonfirmasi),
        chip(const Key('filter-dibatalkan'), 'Dibatalkan',
            DraftStatus.dibatalkan),
      ]),
    );
  }
}

class _Body extends ConsumerWidget {
  final DraftListState state;
  final Future<void> Function(BuildContext, String, {Object? extra}) onOpen;

  const _Body({required this.state, required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(draftListProvider.notifier);
    switch (state.status) {
      case DraftListStatus.loading:
        return ListView(
          padding: ContentFrame.insetOf(context)
              .add(const EdgeInsets.symmetric(horizontal: 16)),
          children: List.generate(4, (_) => const SkeletonListItem()),
        );
      case DraftListStatus.failure:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(state.errorMessage ?? 'Gagal memuat draft',
                  style: AppTextStyle.small),
              TextButton(
                  onPressed: notifier.load, child: const Text('Coba lagi')),
            ],
          ),
        );
      case DraftListStatus.loaded:
        final drafts = state.tampil;
        final dicari = state.query.trim().isNotEmpty;
        if (drafts.isEmpty && dicari) {
          return AppRefreshIndicator(
            onRefresh: notifier.load,
            child: _TidakAdaHasil(
              query: state.query.trim(),
              onClear: () => notifier.setQuery(''),
            ),
          );
        }
        final entries = _susun(drafts, state.urutan);
        return AppRefreshIndicator(
          onRefresh: notifier.load,
          child: drafts.isEmpty
              ? const EmptyView(
                  title: 'Belum ada draft pencairan',
                  subtitle: 'Buat pencairan untuk satu atau banyak nasabah.',
                  icon: Icons.payments_outlined,
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: ContentFrame.insetOf(context)
                      .add(const EdgeInsets.fromLTRB(16, 4, 16, 96)),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    if (entry is String) return _KelompokHeader(entry);
                    final draft = entry as DraftRingkasan;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _DraftCard(
                        draft: draft,
                        onTap: () => onOpen(
                          context,
                          DraftListPage.routeEditor,
                          extra: DraftEditorArgs.lanjutkan(draft.id),
                        ),
                        onCancel: () => _batalkan(context, draft, notifier),
                      ),
                    );
                  },
                ),
        );
    }
  }
}

/// The list as drawn: a heading before the first draft of each date group, in
/// the time orders, and the drafts alone otherwise.
List<Object> _susun(List<DraftRingkasan> drafts, DraftSort urutan) {
  if (!urutan.perTanggal) return drafts;
  final entries = <Object>[];
  String? terakhir;
  for (final draft in drafts) {
    final label = labelKelompok(draft.createdAt);
    if (label != terakhir) {
      entries.add(label);
      terakhir = label;
    }
    entries.add(draft);
  }
  return entries;
}

class _KelompokHeader extends StatelessWidget {
  final String label;

  const _KelompokHeader(this.label);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
        child: Text(
          label,
          style: AppTextStyle.extraSmall.copyWith(
            color: AppColors.inkSoft,
            fontWeight: AppFontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
      );
}

class _TidakAdaHasil extends StatelessWidget {
  final String query;
  final VoidCallback onClear;

  const _TidakAdaHasil({required this.query, required this.onClear});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.search_off,
                        size: 48, color: AppColors.grey200),
                    const SizedBox(height: 12),
                    Text(
                      "Tidak ada pencairan untuk '$query'",
                      textAlign: TextAlign.center,
                      style: AppTextStyle.small,
                    ),
                    TextButton(
                      key: const Key('hapus-pencarian'),
                      onPressed: onClear,
                      child: const Text('Hapus pencarian'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

Future<void> _batalkan(
  BuildContext context,
  DraftRingkasan draft,
  DraftListNotifier notifier,
) async {
  final ok = await showPencairanKonfirmasi(
    context,
    icon: Icons.delete_outline,
    judul: 'Batalkan draft?',
    pesan: 'Draft ini tidak akan dibayarkan. Saldo nasabah tidak berubah.',
    isi: Container(
      key: const Key('batalkan-ringkasan'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(draft.nama,
              style:
                  AppTextStyle.small.copyWith(fontWeight: AppFontWeight.bold)),
          const SizedBox(height: 2),
          Text(
            '${draft.jumlahItem} nasabah \u00b7 ${rupiah(draft.totalDibayar)}',
            style: AppTextStyle.extraSmall,
          ),
        ],
      ),
    ),
    jawaban: const KonfirmasiJawaban('Ya, batalkan', 'Kembali'),
    nada: KonfirmasiNada.bahaya,
  );
  if (!ok || !context.mounted) return;
  final error = await notifier.batalkan(draft.id);
  if (error != null && context.mounted) {
    AppNotification.showError(context, title: 'Gagal', message: error);
  }
}

class _DraftCard extends StatefulWidget {
  final DraftRingkasan draft;
  final VoidCallback onTap;
  final VoidCallback onCancel;

  const _DraftCard({
    required this.draft,
    required this.onTap,
    required this.onCancel,
  });

  @override
  State<_DraftCard> createState() => _DraftCardState();
}

class _DraftCardState extends State<_DraftCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    return InkWell(
      key: Key('draft-${draft.id}'),
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: PencairanCard.shadow(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    draft.nama,
                    style: AppTextStyle.headline3,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                DraftStatusBadge(status: draft.status),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.people_outline,
                    size: 16, color: AppColors.inkSoft),
                const SizedBox(width: 4),
                Text('${draft.jumlahItem} nasabah',
                    style: AppTextStyle.extraSmall),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total dibayar',
                          style: AppTextStyle.extraSmall
                              .copyWith(color: AppColors.inkSoft)),
                      Text(
                        rupiah(draft.totalDibayar),
                        style: AppTextStyle.headline3.copyWith(
                          color: AppColors.greenDark,
                          fontWeight: AppFontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('ekspan-${draft.id}'),
                  tooltip: _expanded ? 'Sembunyikan rincian' : 'Lihat rincian',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
            if (_expanded) ...[
              const SizedBox(height: 8),
              _Rincian(draft: draft),
            ],
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, color: AppColors.border),
            ),
            _Footer(draft: draft, onCancel: widget.onCancel),
          ],
        ),
      ),
    );
  }
}

/// What the total paid is made of: the saldo and what comes off it.
class _Rincian extends StatelessWidget {
  final DraftRingkasan draft;

  const _Rincian({required this.draft});

  @override
  Widget build(BuildContext context) {
    Widget row(Key key, String label, String value, {Color? color}) => Row(
          key: key,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTextStyle.small),
            Text(
              value,
              style: AppTextStyle.small.copyWith(
                fontWeight: AppFontWeight.semibold,
                color: color ?? AppColors.black,
              ),
            ),
          ],
        );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.greenLight,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        children: [
          row(Key('total-saldo-${draft.id}'), 'Total saldo',
              rupiah(draft.totalNominal)),
          const SizedBox(height: 8),
          row(
            Key('total-potongan-${draft.id}'),
            'Potongan',
            draft.totalPotongan > 0
                ? '\u2212 ${rupiah(draft.totalPotongan)}'
                : rupiah(0),
            color: draft.totalPotongan > 0 ? AppColors.statOrange : null,
          ),
        ],
      ),
    );
  }
}

/// Who made the draft and when, with the way to throw it away at the far end.
class _Footer extends StatelessWidget {
  final DraftRingkasan draft;
  final VoidCallback onCancel;

  const _Footer({required this.draft, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final muted = AppTextStyle.extraSmall.copyWith(color: AppColors.inkSoft);
    final time = waktu(draft.createdAt);
    return Row(
      key: Key('footer-${draft.id}'),
      children: [
        if (draft.dibuatOlehNama.isNotEmpty) ...[
          PencairanAvatar(nama: draft.dibuatOlehNama, size: 32),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (draft.dibuatOlehNama.isNotEmpty)
                Text(
                  draft.dibuatOlehNama,
                  style: AppTextStyle.small
                      .copyWith(fontWeight: AppFontWeight.semibold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              if (time.isNotEmpty)
                Row(
                  children: [
                    const Icon(Icons.schedule,
                        size: 14, color: AppColors.inkSoft),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(time,
                          style: muted,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
            ],
          ),
        ),
        if (draft.status == DraftStatus.draft)
          IconButton(
            key: Key('batalkan-${draft.id}'),
            tooltip: 'Batalkan draft',
            visualDensity: VisualDensity.compact,
            onPressed: onCancel,
            icon: const Icon(Icons.delete_outline, color: AppColors.danger),
          ),
      ],
    );
  }
}
