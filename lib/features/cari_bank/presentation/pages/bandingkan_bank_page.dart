import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/core/utils/formatter/currency_formatter.dart';
import 'package:pilah_mobile/core/utils/formatter/jarak_formatter.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';
import 'package:pilah_mobile/design/constants/form_style.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/layout/content_frame.dart';
import 'package:pilah_mobile/design/widgets/app_back_header.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/cari_bank/data/datasources/cari_bank_remote_data_source.dart';
import 'package:pilah_mobile/features/cari_bank/domain/entities/cari_bank_entities.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/bank_sampah_detail_page.dart';
import 'package:pilah_mobile/features/map/presentation/widgets/location_service.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';
import 'package:pilah_mobile/services/di.dart';

/// Compare the services and current prices of up to three active banks.
class BandingkanBankPage extends StatefulWidget {
  const BandingkanBankPage({super.key, this.initialBank, this.eligibleBanks});

  /// A bank already viewed by the user, ready to compare with another one.
  final BankSampahDetailEntity? initialBank;

  /// When opened from registration, only these banks can be compared or chosen.
  final List<BankSampahDirectoryEntity>? eligibleBanks;

  @override
  State<BandingkanBankPage> createState() => _BandingkanBankPageState();
}

class _BandingkanBankPageState extends State<BandingkanBankPage> {
  static const int _maksimumBank = 3;
  final _search = TextEditingController();
  final _selected = <BankSampahDirectoryEntity>[];
  final _details = <String, BankSampahDetailEntity>{};
  final _errors = <String>{};
  final _detailGeneration = <String, int>{};
  List<BankSampahDirectoryEntity> _options = [];
  bool _loading = true;
  bool _listError = false;
  bool _hasMore = false;
  int _page = 1;
  int _generation = 0;
  String _query = '';
  bool _pickerOpen = false;
  Timer? _searchDelay;
  Lokasi? _userLocation;
  bool _loadingLocation = true;

  @override
  void initState() {
    super.initState();
    _pickerOpen = widget.eligibleBanks != null;
    final initial = widget.initialBank;
    if (initial != null) {
      _selected.add(BankSampahDirectoryEntity(
        id: initial.id,
        nama: initial.nama,
        alamat: initial.alamat,
        kota: initial.kota,
        lokasi: initial.lokasi,
        fotoLogo: initial.fotoLogo,
      ));
      _details[initial.id] = initial;
      _pickerOpen = true;
    }
    _loadOptions();
    _loadLocation();
  }

  Future<void> _loadLocation() async {
    final location = await di<LocationService>().currentLocation();
    if (!mounted) return;
    setState(() {
      _userLocation = location;
      _loadingLocation = false;
    });
  }

  @override
  void dispose() {
    _searchDelay?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadOptions({bool more = false}) async {
    final eligible = widget.eligibleBanks;
    if (eligible != null) {
      final query = _query.toLowerCase();
      setState(() {
        _options = eligible
            .where((bank) =>
                bank.nama.toLowerCase().contains(query) ||
                bank.kota.toLowerCase().contains(query))
            .toList();
        _loading = false;
      });
      return;
    }
    final generation = ++_generation;
    final page = more ? _page + 1 : 1;
    setState(() {
      _loading = true;
      _listError = false;
      if (!more) {
        _options = [];
        _hasMore = false;
      }
    });
    try {
      final result =
          await di<CariBankRemoteDataSource>().search(q: _query, page: page);
      if (!mounted || generation != _generation) return;
      setState(() {
        _options = more ? [..._options, ...result.items] : result.items;
        _page = page;
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _listError = true;
        _loading = false;
      });
    }
  }

  void _searchBanks() {
    _searchDelay?.cancel();
    _query = _search.text.trim();
    _loadOptions();
  }

  void _onSearchChanged(String value) {
    _searchDelay?.cancel();
    _searchDelay = Timer(const Duration(milliseconds: 300), _searchBanks);
  }

  void _toggle(BankSampahDirectoryEntity bank) {
    if (_selected.any((item) => item.id == bank.id)) {
      setState(() {
        _selected.removeWhere((item) => item.id == bank.id);
        _details.remove(bank.id);
        _errors.remove(bank.id);
        _detailGeneration[bank.id] = (_detailGeneration[bank.id] ?? 0) + 1;
      });
    } else if (_selected.length < _maksimumBank) {
      setState(() => _selected.add(bank));
      _loadDetail(bank.id);
    }
  }

  Future<void> _loadDetail(String id) async {
    final generation = (_detailGeneration[id] ?? 0) + 1;
    _detailGeneration[id] = generation;
    setState(() {
      _errors.remove(id);
      _details.remove(id);
    });
    try {
      final detail = await di<CariBankRemoteDataSource>().detail(id);
      if (!mounted || _detailGeneration[id] != generation) return;
      setState(() => _details[id] = detail);
    } catch (_) {
      if (!mounted || _detailGeneration[id] != generation) return;
      setState(() => _errors.add(id));
    }
  }

  static const _titleStyle = TextStyle(
    color: AppColors.black,
    fontSize: AppFontSize.lg,
    fontWeight: AppFontWeight.semibold,
  );
  static const _bodyStyle = TextStyle(
    color: AppColors.inkSoft,
    fontSize: AppFontSize.md,
  );
  static const _captionStyle = TextStyle(
    color: AppColors.grey100,
    fontSize: AppFontSize.sm,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ContentFrame(
          maxWidth: 1100,
          child: Column(children: [
            const ContentInset(
              child: AppBackHeader(title: 'Bandingkan Bank Sampah'),
            ),
            Expanded(
              child: Builder(builder: (context) {
                return ListView(
                  padding: ContentFrame.insetOf(context).add(
                    const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm,
                        AppSpacing.lg, AppSpacing.xxl),
                  ),
                  children: [
                    _introduction(),
                    const SizedBox(height: AppSpacing.xl),
                    _picker(),
                    const SizedBox(height: AppSpacing.xl),
                    if (_selected.length < 2)
                      _emptyComparison()
                    else
                      _comparison(),
                  ],
                );
              }),
            ),
          ]),
        ),
      );

  Widget _introduction() => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Temukan pilihan yang tepat', style: _titleStyle),
          SizedBox(height: AppSpacing.xs),
          Text('Bandingkan lokasi, layanan, dan harga dari 2–3 bank sampah.',
              style: _bodyStyle),
        ],
      );

  Widget _picker() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(
                child: Text('Pilih bank sampah', style: _titleStyle)),
            Text('${_selected.length}/$_maksimumBank dipilih',
                style: _captionStyle),
          ]),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _search,
            key: const Key('bandingkan_pencarian'),
            onTap: () => setState(() => _pickerOpen = true),
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _searchBanks(),
            decoration: appInputDecoration(
              hintText: 'Cari nama atau kota bank sampah',
              prefixIcon: const Icon(Icons.search, color: AppColors.inkSoft),
              suffixIcon: IconButton(
                tooltip: _pickerOpen
                    ? 'Tutup pilihan bank'
                    : 'Tampilkan pilihan bank',
                icon: _pickerOpen
                    ? const Icon(Icons.keyboard_arrow_up)
                    : const Icon(Icons.keyboard_arrow_down),
                onPressed: () => setState(() => _pickerOpen = !_pickerOpen),
              ),
            ),
          ),
          if (_pickerOpen) _pickerResults(),
          if (_selected.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: _selected.map(_selectedChip).toList(),
            ),
          ],
        ],
      );

  Widget _pickerResults() => Container(
        margin: const EdgeInsets.only(top: AppSpacing.xs),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_loading) const LinearProgressIndicator(),
              if (_listError)
                TextButton(
                  onPressed: _loadOptions,
                  child: const Text('Gagal memuat bank. Coba lagi'),
                ),
              if (!_loading && !_listError && _options.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child:
                      Text('Tidak ada bank yang ditemukan.', style: _bodyStyle),
                ),
              ..._options.map(_bankOption),
              if (_hasMore && !_loading)
                TextButton(
                  onPressed: () => _loadOptions(more: true),
                  child: const Text('Muat lebih banyak bank'),
                ),
            ]),
          ),
        ),
      );

  Widget _bankOption(BankSampahDirectoryEntity bank) {
    final chosen = _selected.any((item) => item.id == bank.id);
    return CheckboxListTile(
      key: Key('bandingkan_pilih_${bank.id}'),
      title: Text(bank.nama, style: _bodyStyle),
      subtitle: Text(bank.kota, style: _captionStyle),
      value: chosen,
      onChanged: _selected.length >= _maksimumBank && !chosen
          ? null
          : (_) {
              _toggle(bank);
              FocusManager.instance.primaryFocus?.unfocus();
              if (_search.text.isNotEmpty) {
                _search.clear();
                _searchBanks();
              }
              if (!chosen && _selected.length >= 2) {
                setState(() => _pickerOpen = false);
              }
            },
      controlAffinity: ListTileControlAffinity.trailing,
    );
  }

  Widget _selectedChip(BankSampahDirectoryEntity bank) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.greenLight,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: Padding(
                padding: const EdgeInsets.only(left: AppSpacing.md),
                child: Text(bank.nama,
                    style: const TextStyle(
                        color: AppColors.greenDark,
                        fontWeight: AppFontWeight.medium)),
              ),
            ),
            IconButton(
              tooltip: 'Hapus ${bank.nama}',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => _toggle(bank),
            ),
          ]),
        ),
      );

  Widget _emptyComparison() => Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: const Column(children: [
          Icon(Icons.compare_arrows, color: AppColors.greenDark, size: 32),
          SizedBox(height: AppSpacing.md),
          Text('Mulai bandingkan bank sampah',
              style: _titleStyle, textAlign: TextAlign.center),
          SizedBox(height: AppSpacing.xs),
          Text('Pilih minimal dua bank untuk membandingkan.',
              style: _bodyStyle, textAlign: TextAlign.center),
        ]),
      );

  Map<String, String> _serviceNames() {
    final jenis = <String, String>{};
    for (final detail in _details.values) {
      if (!detail.isActive) continue;
      for (final layanan in detail.layanan) {
        jenis[_jenisKey(layanan)] = layanan.namaSampah;
      }
    }
    return jenis;
  }

  Widget _comparison() {
    final jenis = _serviceNames();
    final codes = jenis.keys.toList()..sort();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Hasil perbandingan', style: _titleStyle),
      const SizedBox(height: AppSpacing.xs),
      const Text('Harga ditampilkan sesuai informasi terbaru dari setiap bank.',
          style: _captionStyle),
      const SizedBox(height: AppSpacing.md),
      if (widget.eligibleBanks != null) ...[
        const Text(
            'Pilih bank untuk kembali ke pendaftaran. Pengajuan belum dikirim.',
            style: _bodyStyle),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: _selected
              .map((bank) => AppButton(
                    key: Key('bandingkan_gunakan_${bank.id}'),
                    label: 'Pilih ${bank.nama}',
                    variant: AppButtonVariant.outlined,
                    size: AppButtonSize.compact,
                    expand: false,
                    onPressed: _details[bank.id]?.isActive == true
                        ? () => Navigator.of(context).pop(bank)
                        : null,
                  ))
              .toList(),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      LayoutBuilder(builder: (context, constraints) {
        return constraints.maxWidth < 600
            ? _mobileComparison(jenis, codes)
            : _desktopComparison(jenis, codes);
      }),
    ]);
  }

  Widget _desktopComparison(Map<String, String> jenis, List<String> codes) =>
      Container(
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        clipBehavior: Clip.antiAlias,
        child: Table(
          columnWidths: const {0: FlexColumnWidth(0.85)},
          defaultColumnWidth: const FlexColumnWidth(),
          border: const TableBorder(
              horizontalInside: BorderSide(color: AppColors.border)),
          children: [
            TableRow(
                decoration: const BoxDecoration(color: AppColors.greenLight),
                children: [
                  _tableCell(const Text('Informasi', style: _titleStyle)),
                  ..._selected.map((bank) => _tableCell(_bankHeading(bank))),
                ]),
            TableRow(children: [
              _tableCell(const Text('Lokasi', style: _bodyStyle)),
              ..._selected.map((bank) => _tableCell(
                  Text('${bank.kota} · ${bank.alamat}', style: _bodyStyle))),
            ]),
            TableRow(children: [
              _tableCell(_distanceHeading()),
              ..._selected.map((bank) => _tableCell(_distance(bank))),
            ]),
            if (codes.isEmpty)
              TableRow(children: [
                _tableCell(const Text('Layanan', style: _bodyStyle)),
                ..._selected
                    .map((bank) => _tableCell(_serviceCell(bank.id, null))),
              ]),
            ...codes.map((code) => TableRow(children: [
                  _tableCell(_serviceHeading(jenis[code]!, code)),
                  ..._selected
                      .map((bank) => _tableCell(_serviceCell(bank.id, code))),
                ])),
          ],
        ),
      );

  Widget _mobileComparison(Map<String, String> jenis, List<String> codes) =>
      Column(
        children: [
          _mobileRow('Lokasi', null),
          _mobileDistance(),
          if (codes.isEmpty) _mobileRow('Layanan', null, services: true),
          ...codes
              .map((code) => _mobileRow(jenis[code]!, code, services: true)),
        ],
      );

  Widget _distanceHeading() => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Jarak dari lokasi Anda', style: _bodyStyle),
          Text('Jarak garis lurus', style: _captionStyle),
        ],
      );

  Widget _mobileDistance() => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: AppSpacing.md),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _distanceHeading(),
          const SizedBox(height: AppSpacing.sm),
          ..._selected.map((bank) => Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _bankHeading(bank)),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(child: _distance(bank)),
                    ]),
              )),
        ]),
      );

  Widget _distance(BankSampahDirectoryEntity bank) {
    if (_loadingLocation) {
      return const Text('Mencari lokasi Anda...', style: _captionStyle);
    }
    final origin = _userLocation;
    if (origin == null) {
      return const Text('Lokasi Anda tidak tersedia', style: _captionStyle);
    }
    final destination = _details[bank.id]?.lokasi ?? bank.lokasi;
    if (destination == null) {
      return const Text('Lokasi bank tidak tersedia', style: _captionStyle);
    }
    final meters = Geolocator.distanceBetween(origin.latitude, origin.longitude,
        destination.latitude, destination.longitude);
    final distance = meters < 1000
        ? '${(meters / 10).round() * 10} m'
        : formatJarakId(meters / 1000);
    return Text(distance, style: _bodyStyle);
  }

  Widget _mobileRow(String title, String? code, {bool services = false}) =>
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: AppSpacing.md),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: _titleStyle),
          if (code != null) Text(code.toUpperCase(), style: _captionStyle),
          const SizedBox(height: AppSpacing.sm),
          ..._selected.map((bank) => Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _bankHeading(bank)),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                          child: services
                              ? _serviceCell(bank.id, code)
                              : Text('${bank.kota} · ${bank.alamat}',
                                  style: _bodyStyle)),
                    ]),
              )),
        ]),
      );

  Widget _tableCell(Widget child) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: child,
      );

  Widget _serviceHeading(String name, String code) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: _bodyStyle),
          Text(code.toUpperCase(), style: _captionStyle)
        ],
      );

  Widget _bankHeading(BankSampahDirectoryEntity bank) => TextButton(
        onPressed: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: heatmapPanel(
              'detail-bank-sampah',
              (_) => BankSampahDetailPage(bankSampahId: bank.id),
            ),
          ),
        ),
        child: Text(bank.nama, textAlign: TextAlign.start),
      );

  Widget _serviceCell(String id, String? code) {
    if (_errors.contains(id)) {
      return TextButton(
        onPressed: () => _loadDetail(id),
        child: const Text('Gagal memuat. Coba lagi'),
      );
    }
    final detail = _details[id];
    if (detail == null) return const Text('Memuat...');
    if (!detail.isActive) return const Text('Bank tidak aktif');
    if (code == null) return const Text('Tidak ada layanan');
    final matches = detail.layanan.where((item) => _jenisKey(item) == code);
    if (matches.isEmpty) return const Text('Tidak diterima');
    final layanan = matches.first;
    final amount =
        layanan.hargaTersedia ? double.tryParse(layanan.hargaPerKg) : null;
    if (amount == null) return const Text('Harga belum tersedia');
    final sejak = DateTime.tryParse(layanan.hargaBerlakuMulai ?? '');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        '${CurrencyFormatter.formatRupiah(amount.floor())}/${layanan.satuan}',
        style: const TextStyle(
          color: AppColors.greenDark,
          fontSize: AppFontSize.md,
          fontWeight: AppFontWeight.semibold,
        ),
      ),
      if (sejak != null)
        Text(
            'Berlaku sejak ${sejak.toLocal().toIso8601String().substring(0, 10)}',
            style: _captionStyle),
    ]);
  }

  String _jenisKey(LayananEntity layanan) => layanan.kode.trim().isEmpty
      ? layanan.namaSampah.trim().toLowerCase()
      : layanan.kode.trim().toLowerCase();
}
