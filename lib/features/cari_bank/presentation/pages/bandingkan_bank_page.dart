import 'package:flutter/material.dart';
import 'package:pilah_mobile/core/utils/formatter/currency_formatter.dart';
import 'package:pilah_mobile/design/constants/form_style.dart';
import 'package:pilah_mobile/design/widgets/app_back_header.dart';
import 'package:pilah_mobile/features/cari_bank/data/datasources/cari_bank_remote_data_source.dart';
import 'package:pilah_mobile/features/cari_bank/domain/entities/cari_bank_entities.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/bank_sampah_detail_page.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';
import 'package:pilah_mobile/services/di.dart';

/// Compare the services and current prices of up to three active banks.
class BandingkanBankPage extends StatefulWidget {
  const BandingkanBankPage({super.key});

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

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadOptions({bool more = false}) async {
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
    _query = _search.text.trim();
    _loadOptions();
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

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: Column(children: [
          const AppBackHeader(title: 'Bandingkan Bank Sampah'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('Pilih 2–3 bank sampah untuk dibandingkan.'),
                const SizedBox(height: 8),
                if (_selected.length < 2)
                  const Text('Pilih minimal dua bank untuk membandingkan.')
                else ...[
                  const Text('Geser ke samping untuk melihat semua bank.'),
                  _comparison(),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: _search,
                  decoration:
                      appInputDecoration(hintText: 'Cari bank sampah').copyWith(
                    labelText: 'Cari bank sampah',
                    suffixIcon: IconButton(
                      onPressed: _searchBanks,
                      icon: const Icon(Icons.search),
                      tooltip: 'Cari',
                    ),
                  ),
                  onSubmitted: (_) => _searchBanks(),
                ),
                if (_loading) const LinearProgressIndicator(),
                if (_listError)
                  TextButton(
                    onPressed: _loadOptions,
                    child: const Text('Gagal memuat bank. Coba lagi'),
                  ),
                if (!_loading && !_listError && _options.isEmpty)
                  const Text('Tidak ada bank yang ditemukan.'),
                ..._options.map((bank) => CheckboxListTile(
                      key: Key('bandingkan_pilih_${bank.id}'),
                      title: Text(bank.nama),
                      subtitle: Text(bank.kota),
                      value: _selected.any((item) => item.id == bank.id),
                      onChanged: _selected.length >= _maksimumBank &&
                              !_selected.any((item) => item.id == bank.id)
                          ? null
                          : (_) => _toggle(bank),
                    )),
                if (_hasMore && !_loading)
                  TextButton(
                    onPressed: () => _loadOptions(more: true),
                    child: const Text('Muat lebih banyak bank'),
                  ),
              ],
            ),
          ),
        ]),
      );

  Widget _comparison() {
    final jenis = <String, String>{};
    for (final detail in _details.values) {
      if (!detail.isActive) continue;
      for (final layanan in detail.layanan) {
        jenis[_jenisKey(layanan)] = layanan.namaSampah;
      }
    }
    final codes = jenis.keys.toList()..sort();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 150,
        dataRowMinHeight: 80,
        dataRowMaxHeight: 120,
        columnSpacing: 24,
        columns: [
          const DataColumn(label: Text('Informasi')),
          ..._selected.map((bank) => DataColumn(
                label: SizedBox(
                  width: 200,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () =>
                            Navigator.of(context, rootNavigator: true).push(
                                MaterialPageRoute<void>(
                                    builder: (_) => BankSampahDetailPage(
                                        bankSampahId: bank.id))),
                        child: Text(bank.nama,
                            maxLines: 3, overflow: TextOverflow.ellipsis),
                      ),
                      IconButton(
                        tooltip: 'Hapus ${bank.nama}',
                        icon: const Icon(Icons.close),
                        onPressed: () => _toggle(bank),
                      ),
                    ],
                  ),
                ),
              )),
        ],
        rows: [
          DataRow(cells: [
            const DataCell(Text('Lokasi')),
            ..._selected.map((bank) => DataCell(SizedBox(
                width: 200, child: Text('${bank.kota} · ${bank.alamat}')))),
          ]),
          if (codes.isEmpty)
            DataRow(cells: [
              const DataCell(Text('Layanan')),
              ..._selected.map((bank) => DataCell(_serviceCell(bank.id, null))),
            ]),
          ...codes.map((code) => DataRow(cells: [
                DataCell(Text('${jenis[code]} ($code)')),
                ..._selected
                    .map((bank) => DataCell(_serviceCell(bank.id, code))),
              ])),
        ],
      ),
    );
  }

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
    return SizedBox(
      width: 200,
      child: Text(
          '${CurrencyFormatter.formatRupiah(amount.floor())}/${layanan.satuan}'
          '${sejak == null ? '' : '\nBerlaku sejak ${sejak.toLocal().toIso8601String().substring(0, 10)}'}'),
    );
  }

  String _jenisKey(LayananEntity layanan) => layanan.kode.trim().isEmpty
      ? layanan.namaSampah.trim().toLowerCase()
      : layanan.kode.trim().toLowerCase();
}
