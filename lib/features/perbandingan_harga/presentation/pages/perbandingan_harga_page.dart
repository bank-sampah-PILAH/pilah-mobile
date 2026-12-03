import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:pilah_mobile/features/perbandingan_harga/analytics/perbandingan_analytics.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pilah_mobile/core/bases/widgets/bottom_sheet_header.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/design/constants/form_style.dart';
import 'package:pilah_mobile/design/layout/adaptive_surface.dart';
import 'package:pilah_mobile/core/bases/widgets/custom_search_field.dart';
import 'package:pilah_mobile/core/bases/widgets/empty_view.dart';
import 'package:pilah_mobile/core/utils/formatter/currency_formatter.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/widgets/app_back_header.dart';
import 'package:pilah_mobile/design/constants/nasabah_style.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/features/cari_bank/data/datasources/cari_bank_remote_data_source.dart';
import 'package:pilah_mobile/features/cari_bank/domain/entities/cari_bank_entities.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';
import 'package:pilah_mobile/features/perbandingan_harga/domain/entities/perbandingan_harga_entities.dart';
import 'package:pilah_mobile/features/perbandingan_harga/presentation/cubit/perbandingan_harga_cubit.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/widgets/bank_item_card.dart';
import 'package:pilah_mobile/features/perbandingan_harga/presentation/cubit/perbandingan_harga_state.dart';
import 'package:pilah_mobile/services/di.dart';

/// Seed yang dibawa halaman detail saat masuk ke perbandingan: jenis awal
/// (kode pertama layanan) dan bank acuannya.
class PerbandinganSeed {
  final String jenisSampahId;
  final String bankAsalId;
  final String bankAsalNama;
  final List<LayananEntity> layananAsal;

  const PerbandinganSeed({
    required this.jenisSampahId,
    required this.bankAsalId,
    required this.bankAsalNama,
    required this.layananAsal,
  });
}

/// Jumlah bank maksimal pada satu perbandingan — sama dengan batas endpoint.
const int _bankMaksimal = 10;

String _formatTanggal(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

/// Perbandingan harga satu jenis sampah antar bank (PIL-309), diambil dari
/// layanan (kode) sebuah bank acuan — kode yang sama mencari baris yang
/// sejenis di bank lain.
class PerbandinganHargaPage extends StatefulWidget {
  static const route = '/perbandingan-harga';

  final String jenisSampahId;

  /// Bank yang jadi acuan (pre-check): id, nama, dan layanannya untuk
  /// dropdown jenis.
  final String bankAsalId;
  final String bankAsalNama;
  final List<LayananEntity> layananAsal;

  const PerbandinganHargaPage({
    super.key,
    required this.jenisSampahId,
    required this.bankAsalId,
    required this.bankAsalNama,
    required this.layananAsal,
  });

  @override
  State<PerbandinganHargaPage> createState() => _PerbandinganHargaPageState();
}

class _PerbandinganHargaPageState extends State<PerbandinganHargaPage> {
  late final PerbandinganHargaCubit _cubit = di<PerbandinganHargaCubit>();
  late final List<String> _bankIds = [widget.bankAsalId];
  late String _jenisSampahId = widget.jenisSampahId;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  void _muat() => _cubit.muat(
        jenisSampahId: _jenisSampahId,
        bankIds: _bankIds,
      );

  Future<void> _pilihJenis(String? layananId) async {
    if (layananId == null || layananId == _jenisSampahId) return;
    setState(() => _jenisSampahId = layananId);
    _muat();
  }

  Future<void> _tambahBank() async {
    if (_bankIds.length >= _bankMaksimal) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Maksimal $_bankMaksimal bank dalam satu perbandingan.'),
        ),
      );
      return;
    }
    final terpilih = await showAdaptiveSurface<BankSampahDirectoryEntity>(
      context,
      builder: (_) => _PilihBankSheet(
        bankTerpilih: _bankIds.toSet(),
      ),
    );
    if (terpilih == null || !mounted) return;
    setState(() => _bankIds.add(terpilih.id));
    comparisonBankAdded(
        ProviderScope.containerOf(context, listen: false)
            .read(analyticsClientProvider),
        _bankIds.length);
    _muat();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
        value: _cubit,
        child: BlocBuilder<PerbandinganHargaCubit, PerbandinganHargaState>(
          builder: (context, state) => Scaffold(
            backgroundColor: Colors.white,
            body: Column(
              children: [
                const AppBackHeader(
                  title: 'Bandingkan Harga',
                  backKey: Key('perbandingan_kembali'),
                ),
                Expanded(child: _body(state)),
              ],
            ),
          ),
        ),
      );

  Widget _body(PerbandinganHargaState state) {
    if (state is PerbandinganHargaError) {
      return Column(
        children: [
          const Spacer(),
          SizedBox(
            height: 280,
            child: EmptyView(
              title: 'Gagal Memuat Perbandingan',
              subtitle: state.message,
              icon: Icons.wifi_off_outlined,
            ),
          ),
          const Spacer(),
        ],
      );
    }
    if (state is PerbandinganHargaLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final loaded = state as PerbandinganHargaLoaded;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<String>(
          initialValue: _jenisSampahId,
          isExpanded: true,
          style: NasabahStyle.text(14),
          dropdownColor: Colors.white,
          decoration: appInputDecoration(hintText: 'Jenis sampah')
              .copyWith(labelText: 'Jenis sampah'),
          items: widget.layananAsal
              .map(
                (layanan) => DropdownMenuItem(
                  value: layanan.id,
                  child: Text('${layanan.kode} · ${layanan.namaSampah}'),
                ),
              )
              .toList(),
          onChanged: _pilihJenis,
        ),
        const SizedBox(height: 8),
        // Satuan comes from the backend envelope of the loaded comparison.
        Text(
          'Satuan: ${loaded.data.jenisSampah.satuan}',
          style: NasabahStyle.text(13, color: NasabahStyle.muted),
        ),
        const SizedBox(height: 8),
        AppButton(
          key: const Key('perbandingan_tambah_bank'),
          label: 'Tambah bank pembanding',
          variant: AppButtonVariant.outlined,
          size: AppButtonSize.compact,
          trailingIcon: Icons.add_business_outlined,
          onPressed: _tambahBank,
        ),
        const SizedBox(height: 12),
        ...loaded.data.perbandingan.map(_barisBank),
      ],
    );
  }

  Widget _barisBank(PerbandinganBankHargaEntity row) {
    // The backend sends a decimal string ("3000.00"); rupiah display keeps
    // the whole part (no sen — kaidah rupiah bulat).
    final rupiah = double.tryParse(row.hargaPerKg ?? '')?.floor();
    final hargaTampil = row.hargaTidakTersedia || rupiah == null
        ? 'Harga belum tersedia'
        : CurrencyFormatter.formatRupiah(rupiah);
    final nama = row.nama ?? '(bank tidak bisa dibandingkan)';
    final berlaku = row.berlakuMulai == null
        ? null
        : 'Berlaku ${_formatTanggal(DateTime.parse(row.berlakuMulai!).toLocal())}';
    final tersedia = !row.hargaTidakTersedia && rupiah != null;
    return Container(
      key: Key('perbandingan_baris_${row.bankSampahId}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: [
          BoxShadow(
            color: AppColors.grey100.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tersedia ? AppColors.greenLight : AppColors.grey100,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.storefront_outlined,
              size: 22,
              color: tersedia ? AppColors.greenDark : AppColors.grey100,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nama,
                  style: AppTextStyle.title1.copyWith(
                    fontWeight: AppFontWeight.bold,
                    fontSize: AppFontSize.md + 1,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (row.kota != null && row.kota!.isNotEmpty) row.kota!,
                    if (berlaku != null) berlaku,
                  ].join(' · '),
                  style: AppTextStyle.small.copyWith(
                    color: AppColors.grey100,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            hargaTampil,
            style: AppTextStyle.title1.copyWith(
              fontSize: AppFontSize.md,
              fontWeight: AppFontWeight.bold,
              color: tersedia ? AppColors.greenDark : AppColors.grey100,
            ),
          ),
        ],
      ),
    );
  }
}

/// Sheet pemilih bank pembanding: satu halaman direktori (joinable-filtered
/// di backend), pencarian klien, bank yang sudah dibandingkan disembunyikan.
class _PilihBankSheet extends StatefulWidget {
  final Set<String> bankTerpilih;

  const _PilihBankSheet({required this.bankTerpilih});

  @override
  State<_PilihBankSheet> createState() => _PilihBankSheetState();
}

class _PilihBankSheetState extends State<_PilihBankSheet> {
  List<BankSampahDirectoryEntity> _semua = [];
  String _query = '';
  _MuatSheet _state = _MuatSheet.loading;
  String? _pesan;
  Timer? _jeda;
  int _generasi = 0;

  @override
  void initState() {
    super.initState();
    _muat(_query, ++_generasi);
  }

  @override
  void dispose() {
    _jeda?.cancel();
    super.dispose();
  }

  void _cari(String query) {
    _jeda?.cancel();
    _query = query.trim();
    final generasi = ++_generasi;
    setState(() => _state = _MuatSheet.loading);
    _jeda = Timer(const Duration(milliseconds: 300), () {
      _muat(_query, generasi);
    });
  }

  Future<void> _muat(String query, int generasi) async {
    setState(() => _state = _MuatSheet.loading);
    try {
      final page =
          await di<CariBankRemoteDataSource>().search(page: 1, q: query);
      if (!mounted || generasi != _generasi) return;
      setState(() {
        _semua = page.items
            .where((b) => !widget.bankTerpilih.contains(b.id))
            .toList();
        _state = _semua.isEmpty ? _MuatSheet.kosong : _MuatSheet.selesai;
      });
    } catch (_) {
      if (!mounted || generasi != _generasi) return;
      setState(() {
        _state = _MuatSheet.gagal;
        _pesan = 'Periksa koneksi internet dan coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        // Sheet mengambang dengan radius atas — pola sheet pemilih lainnya.
        margin: const EdgeInsets.only(top: 48),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        child: SafeArea(
          child: SizedBox(
            height: 480,
            child: Column(
              children: [
                const BottomSheetHeader(title: 'Pilih Bank Pembanding'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: CustomSearchField(
                    key: const Key('perbandingan_picker_cari'),
                    hintText: 'Cari bank sampah',
                    onChanged: _cari,
                  ),
                ),
                Expanded(child: _isi()),
              ],
            ),
          ),
        ),
      );

  Widget _isi() => switch (_state) {
        _MuatSheet.loading => const Center(child: CircularProgressIndicator()),
        _MuatSheet.gagal => Center(
            child: EmptyView(
              title: 'Gagal Memuat Daftar Bank',
              subtitle: _pesan,
              icon: Icons.wifi_off_outlined,
            ),
          ),
        _MuatSheet.kosong => const Center(
            child: EmptyView(
              title: 'Tidak Ada Bank Sampah Lain',
              subtitle: 'Semua bank sudah masuk perbandingan.',
              icon: Icons.search_off,
            ),
          ),
        _MuatSheet.selesai => ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            shrinkWrap: true,
            itemCount: _semua.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) {
              final bank = _semua[i];
              return _PilihanBank(bank: bank);
            },
          ),
      };
}

/// Baris pilihan bank — pola kartu daftar nasabah (avatar inisial + nama
/// tegas + kota), ketuk untuk memilih.
class _PilihanBank extends StatelessWidget {
  final BankSampahDirectoryEntity bank;

  const _PilihanBank({required this.bank});

  @override
  Widget build(BuildContext context) => GestureDetector(
        key: Key('perbandingan_picker_bank_${bank.id}'),
        onTap: () => Navigator.pop(context, bank),
        child: BankItemCard(
          bank: bank,
          subtitle: bank.kota,
          trailing: const Icon(
            Icons.chevron_right,
            color: AppColors.greenDark,
          ),
        ),
      );
}

enum _MuatSheet { loading, gagal, kosong, selesai }
