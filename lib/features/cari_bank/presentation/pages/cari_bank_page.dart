import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/core/analytics/search_analytics.dart';
import 'package:pilah_mobile/core/analytics/browse_analytics.dart';
import 'package:flutter/material.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/bases/widgets/app_refresh_indicator.dart';
import 'package:pilah_mobile/core/bases/widgets/custom_search_field.dart';
import 'package:pilah_mobile/core/bases/widgets/empty_view.dart';
import 'package:pilah_mobile/core/bases/widgets/skeleton_list_item.dart';
import 'package:pilah_mobile/core/utils/formatter/jarak_formatter.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/layout/app_page_header.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/bandingkan_bank_page.dart';
import 'package:pilah_mobile/design/constants/nasabah_style.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/cubit/cari_bank_cubit.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/widgets/bank_item_card.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/cubit/cari_bank_state.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/bank_sampah_detail_page.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/widgets/peta_bank_view.dart';
import 'package:pilah_mobile/features/map/presentation/pages/map_picker_page.dart';
import 'package:pilah_mobile/features/map/presentation/widgets/tile_health.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';
import 'package:pilah_mobile/services/di.dart';

/// Pencarian bank sampah untuk calon nasabah (PIL-308), paged by the backend.
class CariBankPage extends StatelessWidget {
  static const route = '/cari-bank-sampah';

  const CariBankPage({super.key, this.tileLayerBuilder});

  /// Test seam threaded to the map mode (PIL-330); null = the real OSM layer.
  final Widget Function()? tileLayerBuilder;

  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) => di<CariBankCubit>(),
        child: CariBankView(tileLayerBuilder: tileLayerBuilder),
      );
}

class CariBankView extends StatefulWidget {
  const CariBankView({super.key, this.tileLayerBuilder});

  final Widget Function()? tileLayerBuilder;

  @override
  State<CariBankView> createState() => _CariBankViewState();
}

class _CariBankViewState extends State<CariBankView> {
  /// Daftar first: the map is the fancy view, not the default reading flow.
  String _mode = 'Daftar';

  late final BrowseAnalytics _browse;
  late final SearchAnalytics _search;
  int _muatanNoted = 0;
  int _halamanNoted = 1;

  /// Whether this tab is the one shown. The shell keeps a tab that is not shown
  /// and turns its tickers off; leaving it ends the search.
  bool _shown = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = TickerMode.valuesOf(context).enabled;
    if (_shown && !shown) _search.closed();
    _shown = shown;
  }

  /// Notes what the list now holds: a first page that has just landed is a new
  /// visit and the answer to the words typed, a longer list is a page added.
  void _noteList(BuildContext context, CariBankState state) {
    if (state is! CariBankLoaded) return;
    if (state.muatan != _muatanNoted) {
      _muatanNoted = state.muatan;
      _halamanNoted = state.halaman;
      _browse.shown(count: state.totalCount);
      _search.resultsSettled(query: state.searchQuery, count: state.totalCount);
    } else if (state.halaman > _halamanNoted) {
      _halamanNoted = state.halaman;
      _browse.loadedMore(state.halaman);
    }
  }

  /// Notes that the bank at [position], counting from 1, was opened.
  void noteOpened(int position) {
    _browse.opened(position: position);
    _search.picked(position: position);
  }

  void _ketik(String kata) {
    _search.queryChanged(kata);
    context.read<CariBankCubit>().ketikKataKunci(kata);
  }

  @override
  void initState() {
    super.initState();
    final analytics = ProviderScope.containerOf(context, listen: false)
        .read(analyticsClientProvider);
    _browse = BrowseAnalytics(analytics, area: 'cari_bank');
    _search = SearchAnalytics(analytics, area: 'cari_bank');
    // Marketplace-style default: the origin starts on its own — a saved
    // manual pick from local storage, else the device fix.
    context.read<CariBankCubit>().load();
    context.read<CariBankCubit>().muatLokasiAwal();
    TileHealth.instance.addListener(_petaBerubah);
  }

  @override
  void dispose() {
    _search.closed();
    TileHealth.instance.removeListener(_petaBerubah);
    super.dispose();
  }

  /// PIL-326: when the tiles stop answering, the map mode leaves the screen
  /// instead of showing an empty grid. The list is already nearest-first, so
  /// losing the map costs no information.
  void _petaBerubah() {
    if (!mounted) return;
    setState(() {
      if (TileHealth.instance.buruk) _mode = 'Daftar';
    });
  }

  Widget _buildHeader() => const Padding(
        padding: EdgeInsets.all(16),
        child: AppPageHeader(title: 'Cari Bank Sampah'),
      );

  @override
  Widget build(BuildContext context) {
    final petaTersedia = !TileHealth.instance.buruk;
    return BlocConsumer<CariBankCubit, CariBankState>(
      listener: _noteList,
      builder: (context, state) => Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children: [
            _buildHeader(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  key: const Key('cari_bank_bandingkan'),
                  variant: AppButtonVariant.tonal,
                  size: AppButtonSize.compact,
                  expand: false,
                  onPressed: () => Navigator.of(context, rootNavigator: true)
                      .push(MaterialPageRoute<void>(
                    builder: heatmapPanel(
                      'bandingkan-bank-sampah',
                      (_) => const BandingkanBankPage(),
                    ),
                  )),
                  icon: Icons.compare_arrows,
                  label: 'Bandingkan Bank',
                ),
              ),
            ),
            if (!petaTersedia) const _PetaTidakTersedia(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: CustomSearchField(
                key: const Key('cari_bank_kata_kunci'),
                hintText: 'Cari nama, alamat, atau kota...',
                onChanged: _ketik,
              ),
            ),
            if (state is CariBankLoaded &&
                state.searchQuery.length >= 2 &&
                context.read<CariBankCubit>().modeLokasi)
              const Text('Pencarian mencakup semua wilayah'),
            // Satu kolom pencarian: q mencocokkan nama + alamat + kota
            // di backend, jadi kolom kota terpisah tidak diperlukan.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: _ModeSwitch(
                key: const Key('cari_bank_mode'),
                mode: _mode,
                petaTersedia: petaTersedia,
                pilihDiPeta: () =>
                    _pilihDiPeta(context, widget.tileLayerBuilder),
                onPilih: (mode) => setState(() => _mode = mode),
              ),
            ),
            Expanded(child: _CariBankBody(state: state)),
          ],
        ),
      ),
    );
  }
}

/// Inline notice that the map screens are down (PIL-326). Sits with the search
/// bar so the reason the Peta tab vanished is visible, not just absent.
class _PetaTidakTersedia extends StatelessWidget {
  const _PetaTidakTersedia();

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('cari_bank_peta_galat'),
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.warningLight,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            const Icon(Icons.map_outlined, size: 18, color: AppColors.warning),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Peta sedang tidak tersedia. Menampilkan bank dalam daftar.',
                style: NasabahStyle.text(12, color: AppColors.warning),
              ),
            ),
          ],
        ),
      );
}

/// Dua pintu masuk titik lokasi (PIL-314): perangkat sekarang atau titik yang
/// dipilih di peta (MapPickerPage — bukan rute go_router, pola Navigator push).
Future<void> _pilihDiPeta(
  BuildContext context,
  Widget Function()? tileLayerBuilder,
) async {
  final cubit = context.read<CariBankCubit>();
  final titik = await Navigator.of(context, rootNavigator: true)
      .push<({double latitude, double longitude, double radiusKm})>(
    MaterialPageRoute(
      builder: heatmapPanel(
          'pilih-titik-peta',
          (_) => tileLayerBuilder == null
              ? const MapPickerPage(showRadius: true)
              : MapPickerPage(
                  tileLayerBuilder: tileLayerBuilder,
                  showRadius: true,
                )),
    ),
  );
  if (titik != null && context.mounted) {
    await cubit.pilihDariPeta(
      (latitude: titik.latitude, longitude: titik.longitude),
    );
    cubit.pilihRadiusKm(titik.radiusKm);
  }
}

class _CariBankBody extends StatelessWidget {
  final CariBankState state;

  const _CariBankBody({required this.state});

  @override
  Widget build(BuildContext context) {
    final state = this.state;
    // Body reads the view's mode through the enclosing state widget.
    final view = context.findAncestorStateOfType<_CariBankViewState>()!;
    if (state is CariBankError) {
      return Column(
        children: [
          const Spacer(),
          SizedBox(
            height: 280,
            child: EmptyView(
              title: 'Gagal Memuat Bank Sampah',
              subtitle: state.message,
              icon: Icons.wifi_off_outlined,
            ),
          ),
          TextButton.icon(
            key: const Key('cari_bank_coba_lagi'),
            onPressed: context.read<CariBankCubit>().load,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Coba Lagi'),
          ),
          const Spacer(),
        ],
      );
    }

    if (state is CariBankLoading || state is CariBankInitial) {
      return ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: 5,
        itemBuilder: (context, index) => const SkeletonListItem(),
      );
    }

    final loaded = state as CariBankLoaded;
    if (loaded.items.isEmpty) {
      return EmptyView(
        title: 'Bank Tidak Ditemukan',
        subtitle: loaded.dalamRadiusKm != null
            ? 'Tidak ada bank sampah dengan lokasi yang tersedia.'
            : loaded.searchQuery.isEmpty
                ? 'Belum ada bank sampah terdaftar.'
                : 'Tidak ada bank yang cocok dengan pencarian.',
        icon: Icons.search_off,
      );
    }
    if (view._mode == 'Peta') {
      return _PetaBank(
        loaded: loaded,
        tileLayerBuilder: view.widget.tileLayerBuilder,
      );
    }
    return _DaftarBank(loaded: loaded);
  }
}

class _PetaBank extends StatelessWidget {
  final CariBankLoaded loaded;
  final Widget Function()? tileLayerBuilder;

  const _PetaBank({required this.loaded, required this.tileLayerBuilder});

  @override
  Widget build(BuildContext context) {
    final adaLokasi = loaded.items.any((bank) => bank.lokasi != null);
    return Column(
      children: [
        if (loaded.hasMore || loaded.loadMoreError != null)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                  '${loaded.items.length} dari ${loaded.totalCount} bank dimuat'),
              TextButton(
                key: const Key('cari_bank_peta_muat_lagi'),
                onPressed: loaded.isLoadingMore
                    ? null
                    : context.read<CariBankCubit>().muatBerikutnya,
                child: Text(loaded.isLoadingMore ? 'Memuat...' : 'Muat lagi'),
              ),
            ],
          ),
        if (loaded.loadMoreError != null) Text(loaded.loadMoreError!),
        Expanded(
          child: adaLokasi
              ? PetaBankView(
                  banks: loaded.items,
                  tileLayerBuilder: tileLayerBuilder,
                )
              : const EmptyView(
                  title: 'Tidak Ada Bank Dengan Lokasi',
                  subtitle:
                      'Bank yang dimuat tidak memasang koordinat di peta.',
                  icon: Icons.map_outlined,
                ),
        ),
      ],
    );
  }
}

class _DaftarBank extends StatelessWidget {
  final CariBankLoaded loaded;

  const _DaftarBank({required this.loaded});

  /// Jarak dari dasar daftar saat halaman berikutnya mulai diambil, supaya
  /// datanya sudah siap sebelum pengguna benar-benar sampai ke ujung.
  static const double _ambangMuat = 200;

  bool _hampirUjung(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (!metrics.hasContentDimensions) return false;
    return metrics.pixels >= metrics.maxScrollExtent - _ambangMuat;
  }

  Widget _tile(BuildContext context, int index) {
    final bank = loaded.items[index];
    final tile = _BankTile(
      bank: bank,
      onOpen: () => context
          .findAncestorStateOfType<_CariBankViewState>()!
          .noteOpened(index + 1),
    );
    final kelompokBaru = bank.dalamRadius != null &&
        (index == 0 || loaded.items[index - 1].dalamRadius != bank.dalamRadius);
    if (!kelompokBaru) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (index == 0 && bank.dalamRadius == false) ...[
          Text('Dalam radius', style: AppTextStyle.title1),
          const Text('Tidak ada bank sampah dalam radius.'),
          const SizedBox(height: 12),
        ],
        Text(bank.dalamRadius == true ? 'Dalam radius' : 'Di luar radius',
            style: AppTextStyle.title1),
        const SizedBox(height: 8),
        tile,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CariBankCubit>();
    return AppRefreshIndicator(
      onRefresh: () => cubit.load(),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (loaded.hasMore &&
              !loaded.isLoadingMore &&
              _hampirUjung(notification)) {
            cubit.muatBerikutnya();
          }
          return false;
        },
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          itemCount: loaded.items.length + (loaded.hasMore ? 1 : 0),
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            if (index == loaded.items.length) {
              // Ujung daftar: pemuat halaman berikutnya, retry bila gagal,
              // atau diam.
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: loaded.isLoadingMore
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : loaded.loadMoreError == null
                          ? const SizedBox.shrink()
                          : Column(
                              children: [
                                Text(
                                  loaded.loadMoreError!,
                                  key: const Key('cari_bank_muat_error'),
                                  textAlign: TextAlign.center,
                                  style: NasabahStyle.text(
                                    12,
                                    color: NasabahStyle.muted,
                                  ),
                                ),
                                TextButton.icon(
                                  key: const Key('cari_bank_muat_lagi'),
                                  onPressed: cubit.muatBerikutnya,
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: const Text('Coba Lagi'),
                                ),
                              ],
                            ),
                ),
              );
            }
            return _tile(context, index);
          },
        ),
      ),
    );
  }
}

/// Kartu bank — pola [NasabahListItem]: avatar inisial, nama tegas, sub
/// kota/alamat, jarak sebagai tag hijau di kanan.
class _BankTile extends StatelessWidget {
  final BankSampahDirectoryEntity bank;

  const _BankTile({required this.bank, required this.onOpen});

  /// Told when the row is tapped, before the detail opens.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final sub = '${bank.kota} · ${bank.alamat}';
    return GestureDetector(
      onTap: () {
        onOpen();
        context.push(
          BankSampahDetailPage.route,
          extra: bank.id,
        );
      },
      child: BankItemCard(
        key: Key('cari_bank_row_${bank.id}'),
        bank: bank,
        subtitle: sub,
        trailing: bank.jarakKm == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(left: 8),
                child:
                    PillTag(text: formatJarakId(double.parse(bank.jarakKm!))),
              ),
      ),
    );
  }
}

/// Tag kecil bentuk pil untuk satu label pendek (jarak, mode, dsb.).
class PillTag extends StatelessWidget {
  final String text;

  const PillTag({super.key, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.greenLight,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          text,
          style: AppTextStyle.extraSmall.copyWith(
            color: AppColors.greenDark,
            fontWeight: AppFontWeight.semibold,
          ),
        ),
      );
}

/// Satu baris kontrol: Daftar/Peta + (saat berlaku) dua pintu lokasi —
/// dekat-saya (ikon) dan pilih-titik-di-peta (ikon). Empat tombol jadi satu
/// baris kecil supaya pilihan jelas.
class _ModeSwitch extends StatelessWidget {
  final String mode;
  final ValueChanged<String> onPilih;
  final VoidCallback pilihDiPeta;

  /// False while the tile sources are down: an empty grid is not a map view.
  final bool petaTersedia;

  const _ModeSwitch({
    super.key,
    required this.mode,
    required this.onPilih,
    required this.pilihDiPeta,
    this.petaTersedia = true,
  });

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: _ModePill(
              label: 'Daftar',
              icon: Icons.list_outlined,
              dipilih: mode == 'Daftar',
              onTap: () => onPilih('Daftar'),
            ),
          ),
          if (petaTersedia) ...[
            const SizedBox(width: 8),
            Expanded(
              child: _ModePill(
                label: 'Peta',
                icon: Icons.map_outlined,
                dipilih: mode == 'Peta',
                onTap: () => onPilih('Peta'),
              ),
            ),
          ],
          const SizedBox(width: 8),
          _IkonAksi(
            key: const Key('cari_bank_pilih_di_peta'),
            icon: Icons.travel_explore_outlined,
            pesan: 'Pilih titik pencarian di peta',
            onTap: pilihDiPeta,
          ),
        ],
      );
}

/// Tombol ikon bulat hijau muda untuk aksi lokasi.
class _IkonAksi extends StatelessWidget {
  final IconData icon;
  final String pesan;
  final VoidCallback onTap;

  const _IkonAksi({
    super.key,
    required this.icon,
    required this.pesan,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Tooltip(
        message: pesan,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AppColors.greenLight,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 20, color: AppColors.greenDark),
          ),
        ),
      );
}

/// Pil Daftar/Peta bertema hijau (pola nasabah_filter_chips).
class _ModePill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool dipilih;
  final VoidCallback onTap;

  const _ModePill({
    required this.label,
    required this.icon,
    required this.dipilih,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 40,
          decoration: BoxDecoration(
            color: dipilih ? AppColors.greenDark : Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(
              color: dipilih ? AppColors.greenDark : NasabahStyle.line,
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: dipilih ? Colors.white : NasabahStyle.muted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppTextStyle.small.copyWith(
                  color: dipilih ? Colors.white : NasabahStyle.muted,
                  fontWeight: AppFontWeight.semibold,
                ),
              ),
            ],
          ),
        ),
      );
}
