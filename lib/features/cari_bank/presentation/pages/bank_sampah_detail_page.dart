import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:pilah_mobile/features/perbandingan_harga/analytics/perbandingan_analytics.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';
import 'package:pilah_mobile/core/client/api_call.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/core/bases/widgets/custom_status_badge.dart';
import 'package:pilah_mobile/core/bases/widgets/empty_view.dart';
import 'package:pilah_mobile/core/utils/formatter/currency_formatter.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/widgets/app_back_header.dart';
import 'package:pilah_mobile/design/constants/nasabah_style.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/features/cari_bank/data/datasources/cari_bank_remote_data_source.dart';
import 'package:pilah_mobile/features/cari_bank/domain/entities/cari_bank_entities.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/bank_lokasi_map_page.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/bandingkan_bank_page.dart';
import 'package:pilah_mobile/services/di.dart';
import 'package:pilah_mobile/features/perbandingan_harga/presentation/pages/perbandingan_harga_page.dart';

/// Detail layanan satu bank sampah (PIL-308): profil, status, koordinat, dan
/// daftar layanan (jenis sampah + harga master).
class BankSampahDetailPage extends StatefulWidget {
  static const route = '/cari-bank-sampah/detail';

  final String bankSampahId;

  const BankSampahDetailPage({super.key, required this.bankSampahId});

  @override
  State<BankSampahDetailPage> createState() => _BankSampahDetailPageState();
}

enum _Muat { loading, gagal, selesai }

class _BankSampahDetailPageState extends State<BankSampahDetailPage> {
  _Muat _state = _Muat.loading;
  BankSampahDetailEntity? _detail;
  String? _pesan;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() {
      _state = _Muat.loading;
      _pesan = null;
    });
    final either = await apiCall<BankSampahDetailEntity>(
      func: di<CariBankRemoteDataSource>().detail(widget.bankSampahId),
      mapper: (value) => value as BankSampahDetailEntity,
    );
    if (!mounted) return;
    either.fold(
      (error) => setState(() {
        _state = _Muat.gagal;
        _pesan = error.displayMessage;
      }),
      (detail) => setState(() {
        _state = _Muat.selesai;
        _detail = detail;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          AppBackHeader(
            title: detail?.nama ?? 'Bank Sampah',
            backKey: const Key('detail_bank_kembali'),
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    switch (_state) {
      case _Muat.loading:
        return const Center(child: CircularProgressIndicator());
      case _Muat.gagal:
        return Column(
          children: [
            const Spacer(),
            SizedBox(
              height: 280,
              child: EmptyView(
                title: 'Detail Bank Sampah Belum Ditemukan',
                subtitle: _pesan,
                icon: Icons.error_outline,
              ),
            ),
            TextButton.icon(
              key: const Key('detail_bank_coba_lagi'),
              onPressed: _muat,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Coba Lagi'),
            ),
            const Spacer(),
          ],
        );
      case _Muat.selesai:
        return _IsiDetail(detail: _detail!);
    }
  }
}

class _IsiDetail extends StatelessWidget {
  final BankSampahDetailEntity detail;

  const _IsiDetail({required this.detail});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Header(detail: detail),
        const SizedBox(height: 8),
        if (!detail.isActive)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Bank sampah ini saat ini tidak aktif.',
              key: const Key('detail_bank_tidak_aktif'),
              style: NasabahStyle.text(14, color: NasabahStyle.muted),
            ),
          ),
        _row('Kota', detail.kota),
        _row('Alamat', detail.alamat),
        if (detail.lokasi != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: AppButton(
              key: const Key('detail_bank_buka_peta'),
              label: 'Buka di Peta',
              variant: AppButtonVariant.outlined,
              size: AppButtonSize.compact,
              trailingIcon: Icons.map_outlined,
              onPressed: () => Navigator.of(context, rootNavigator: true)
                  .push(MaterialPageRoute(
                builder: heatmapPanel(
                    'peta-bank-sampah',
                    (_) => BankLokasiMapPage(
                          nama: detail.nama,
                          latitude: detail.lokasi!.latitude,
                          longitude: detail.lokasi!.longitude,
                        )),
              )),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          'Layanan',
          style: NasabahStyle.text(15, weight: AppFontWeight.semibold),
        ),
        if (detail.layanan.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Belum ada jenis sampah aktif pada bank ini.',
              style: NasabahStyle.text(14, color: NasabahStyle.muted),
            ),
          )
        else
          ...detail.layanan.map(_LayananBaris.new),
        if (detail.isActive && detail.layanan.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: AppButton(
              key: const Key('detail_bank_bandingkan_harga'),
              label: 'Bandingkan Harga',
              onPressed: () {
                comparisonOpened(
                    ProviderScope.containerOf(context, listen: false)
                        .read(analyticsClientProvider));
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute<void>(
                    builder: heatmapPanel(
                      'bandingkan-bank-sampah',
                      (_) => BandingkanBankPage(initialBank: detail),
                    ),
                  ),
                );
              },
            ),
          ),
        if (detail.isActive && detail.layanan.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: AppButton(
              key: const Key('detail_bank_bandingkan_jenis'),
              label: 'Bandingkan Harga per Jenis',
              variant: AppButtonVariant.outlined,
              onPressed: () => context.push(
                PerbandinganHargaPage.route,
                extra: PerbandinganSeed(
                  jenisSampahId: detail.layanan.first.id,
                  bankAsalId: detail.id,
                  bankAsalNama: detail.nama,
                  layananAsal: detail.layanan,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 110,
              child: Text(
                label,
                style: NasabahStyle.text(13, color: NasabahStyle.muted),
              ),
            ),
            Expanded(
              child: Text(
                value.isEmpty ? '—' : value,
                style: NasabahStyle.text(14),
              ),
            ),
          ],
        ),
      );
}

class _Header extends StatelessWidget {
  final BankSampahDetailEntity detail;

  const _Header({required this.detail});

  String get _initials => detail.nama
      .split(RegExp(r'\s+'))
      .where((kata) => kata.isNotEmpty)
      .take(2)
      .map((kata) => kata[0].toUpperCase())
      .join();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: AppColors.greenLight,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          alignment: Alignment.center,
          child: Text(
            _initials,
            style: AppTextStyle.title1.copyWith(
              color: AppColors.greenDark,
              fontWeight: AppFontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                detail.nama,
                style: AppTextStyle.title1.copyWith(
                  fontWeight: AppFontWeight.bold,
                  fontSize: AppFontSize.lg,
                ),
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: CustomStatusBadge(isActive: detail.isActive),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LayananBaris extends StatelessWidget {
  final LayananEntity layanan;

  const _LayananBaris(this.layanan);

  @override
  Widget build(BuildContext context) {
    final harga = double.tryParse(layanan.hargaPerKg) ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${layanan.kode} · ${layanan.namaSampah}',
                  style: NasabahStyle.text(14, weight: AppFontWeight.medium),
                ),
                if (layanan.deskripsi.isNotEmpty)
                  Text(
                    layanan.deskripsi,
                    style:
                        NasabahStyle.text(12, color: NasabahStyle.labelMuted),
                  ),
              ],
            ),
          ),
          Text(
            '${CurrencyFormatter.formatRupiah(harga.round())}/kg',
            style: NasabahStyle.text(
              14,
              weight: AppFontWeight.semibold,
              color: AppColors.greenDark,
            ),
          ),
        ],
      ),
    );
  }
}
