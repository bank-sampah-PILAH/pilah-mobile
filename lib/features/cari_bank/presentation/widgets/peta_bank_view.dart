import 'package:flutter/material.dart';
import 'package:pilah_mobile/core/bases/widgets/custom_status_badge.dart';
import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:pilah_mobile/core/bases/widgets/bottom_sheet_header.dart';
import 'package:pilah_mobile/core/utils/formatter/jarak_formatter.dart';
import 'package:pilah_mobile/design/layout/adaptive_surface.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/nasabah_style.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/bank_sampah_detail_page.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/widgets/bank_marker_cluster.dart';
import 'package:pilah_mobile/features/map/presentation/widgets/location_service.dart';
import 'package:pilah_mobile/features/map/presentation/widgets/osm_tiles.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';
import 'package:pilah_mobile/services/di.dart';

/// The rich side of the PIL-330 list/map toggle: the current search results
/// as clustered OSM markers that fit the results, with an optional jump to
/// the user location.
///
/// Tests inject [tileLayerBuilder] the same way the map picker does; the OSM
/// layer here must never be fetched inside `flutter test`.
class PetaBankView extends StatefulWidget {
  const PetaBankView({super.key, required this.banks, this.tileLayerBuilder});

  final List<BankSampahDirectoryEntity> banks;

  /// Test seam; defaults to the shared OSM layer (kept nullable so the page
  /// can pass `null` through without every caller importing the tile widget).
  final Widget Function()? tileLayerBuilder;

  @override
  State<PetaBankView> createState() => _PetaBankViewState();
}

class _PetaBankViewState extends State<PetaBankView> {
  late final MapController _controller = MapController();

  static const double _zoomAwal = 5;
  static const double _zoomUser = 15;

  /// User's own fix; drawn as the blue-style dot (kept green, per design)
  /// so "where am I" is visible while browsing bank markers (PIL-330).
  Lokasi? _titikSaya;

  /// Camera zoom the clusters were built for; the map view only ever reacts
  /// through this — nothing re-clusters silently behind a still frame.
  late double _zoom = _zoomAwal;

  /// Set once the map's camera exists; fitting before that is a no-op.
  bool _ready = false;

  void _syncZoom() {
    if (!mounted) return;
    final zoom = _controller.camera.zoom;
    if (zoom != _zoom) setState(() => _zoom = zoom);
  }

  List<LatLng> get _points => [
        for (final bank in widget.banks)
          if (bank.lokasi != null)
            LatLng(bank.lokasi!.latitude, bank.lokasi!.longitude),
      ];

  /// Refits the camera to the search results — a new query/filter is a new
  /// extent. Keys on list identity, not length: a reload may return the same
  /// count of banks.
  void _fitToResults() {
    if (_ready && _points.isNotEmpty) {
      _controller.fitCamera(
        CameraFit.coordinates(
          coordinates: _points,
          padding: const EdgeInsets.all(48),
          // A single bank has no area: without a ceiling the fitted zoom is
          // infinite and the camera ctor asserts it away.
          maxZoom: 17,
        ),
      );
      _syncZoom();
    }
  }

  @override
  void initState() {
    super.initState();
    _lokasiPengguna();
  }

  /// Centers on the user when permission allows; a denial is not an error —
  /// the map just starts on the results fit (LocationService's contract).
  Future<void> _lokasiPengguna() async {
    final lokasi = await di<LocationService>().currentLocation();
    if (lokasi == null || !mounted) return;
    setState(() => _titikSaya = lokasi);
    _controller.move(
      LatLng(lokasi.latitude, lokasi.longitude),
      _zoomUser,
    );
  }

  @override
  void didUpdateWidget(covariant PetaBankView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.banks, widget.banks)) _fitToResults();
  }

  void _tapKelompok(BankKelompok kelompok) {
    if (kelompok.banks.length > 1) {
      // Zooming one step in splits the cell; move also fires onMapEvent.
      _controller.move(kelompok.center, _zoom + 1);
      return;
    }
    _bukaRingkasan(kelompok.banks.single);
  }

  void _bukaRingkasan(BankSampahDirectoryEntity bank) {
    final lokasi = bank.lokasi!;
    showAdaptiveSurface<void>(
      context,
      builder: (sheetContext) => Container(
        // Sheet mengambang dengan radius atas — pola Google Maps place card.
        margin: const EdgeInsets.only(top: 48),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const BottomSheetHeader(title: 'Bank Sampah'),
                const SizedBox(height: 12),
                Text(
                  bank.nama,
                  style: AppTextStyle.title1.copyWith(
                    fontWeight: AppFontWeight.bold,
                    fontSize: AppFontSize.lg + 1,
                  ),
                ),
                if (!bank.isActive) ...[
                  const SizedBox(height: 8),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child:
                        HideInReplay(child: CustomStatusBadge(isActive: false)),
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.place_outlined,
                      size: 16,
                      color: AppColors.greenDark,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${bank.kota} · ${bank.alamat}',
                        style: NasabahStyle.text(13, color: NasabahStyle.muted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${lokasi.latitude.toStringAsFixed(6)}, '
                  '${lokasi.longitude.toStringAsFixed(6)}',
                  style: NasabahStyle.text(
                    12,
                    color: NasabahStyle.muted,
                    tabularFigures: true,
                  ),
                ),
                if (bank.dalamRadius != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    bank.dalamRadius! ? 'Dalam radius' : 'Di luar radius',
                    style: AppTextStyle.small.copyWith(
                      color: bank.dalamRadius!
                          ? AppColors.greenDark
                          : AppColors.warning,
                      fontWeight: AppFontWeight.semibold,
                    ),
                  ),
                ],
                if (double.tryParse(bank.jarakKm ?? '')
                    case final double jarak) ...[
                  const SizedBox(height: 4),
                  Text('Jarak ${formatJarakId(jarak)}',
                      style: AppTextStyle.small),
                ],
                const SizedBox(height: 16),
                AppButton(
                  key: const Key('cari_bank_lihat_detail'),
                  label: 'Lihat Detail',
                  icon: Icons.description_outlined,
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    context.push(BankSampahDetailPage.route, extra: bank.id);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kelompok = kelompokkanBank(widget.banks, _zoom);
    // Drawn around where the user is, so no part of it goes into a recording.
    return HideInReplay(
        child: FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCameraFit: _points.isEmpty
            ? null
            : CameraFit.coordinates(
                coordinates: _points,
                padding: const EdgeInsets.all(48),
                maxZoom: 17,
              ),
        onMapEvent: (_) => _syncZoom(),
        onMapReady: () {
          _ready = true;
          _syncZoom();
        },
      ),
      children: [
        (widget.tileLayerBuilder ?? osmTileLayer)(),
        osmAttribution(),
        MarkerLayer(
          markers: [
            // Titik pengguna di bawah pin-pin bank, supaya "di mana saya"
            // terlihat sambil menelusuri hasil.
            if (_titikSaya != null)
              Marker(
                point: LatLng(
                  _titikSaya!.latitude,
                  _titikSaya!.longitude,
                ),
                width: 26,
                height: 26,
                child: const KeyedSubtree(
                  key: Key('cari_bank_titik_saya'),
                  child: _TitikSaya(),
                ),
              ),
            for (final k in kelompok)
              Marker(
                point: k.center,
                width: 40,
                height: 40,
                child: GestureDetector(
                  key: k.banks.length > 1
                      ? const Key('cari_bank_cluster')
                      : Key('cari_bank_marker_${k.banks.first.id}'),
                  onTap: () => _tapKelompok(k),
                  child: k.banks.length > 1
                      ? _BadgeKelompok(count: k.banks.length)
                      : _MarkerBank(
                          name: k.banks.first.nama,
                          isActive: k.banks.first.isActive,
                        ),
                ),
              ),
          ],
        ),
      ],
    ));
  }
}

class _MarkerBank extends StatelessWidget {
  const _MarkerBank({required this.name, required this.isActive});

  final String name;
  final bool isActive;

  @override
  Widget build(BuildContext context) => HideInReplay(
        child: Semantics(
          label: '$name, ${isActive ? 'aktif' : 'nonaktif'}',
          child: _PinHijau(
            color: isActive ? AppColors.greenDark : AppColors.danger,
            child: HideInReplay(
              child: Icon(
                isActive ? Icons.store : Icons.store_mall_directory_outlined,
                size: 18,
                color: Colors.white,
              ),
            ),
          ),
        ),
      );
}

/// Pin tetangga setengah turun (GM-style): lingkaran hijau dengan titik
/// runcing di bawah, latar tetap terlihat di sekelilingnya.
class _PinHijau extends StatelessWidget {
  const _PinHijau({required this.child, required this.color});

  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: AppColors.black.withValues(alpha: 0.3),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: child,
          ),
        ],
      );
}

class _BadgeKelompok extends StatelessWidget {
  const _BadgeKelompok({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.greenDark,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.3),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          '$count',
          style: AppTextStyle.small.copyWith(
            color: Colors.white,
            fontWeight: AppFontWeight.bold,
          ),
        ),
      );
}

/// Titik lokasi pengguna: bulatan hijau dengan cincin putih transparan —
/// beda bentuk dari pin bank supaya tak tertukar.
class _TitikSaya extends StatelessWidget {
  const _TitikSaya();

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: AppColors.greenDark.withValues(alpha: 0.3),
            width: 4,
          ),
        ),
        alignment: Alignment.center,
        child: Container(
          width: 14,
          height: 14,
          decoration: const BoxDecoration(
            color: AppColors.greenDark,
            shape: BoxShape.circle,
            border: Border.fromBorderSide(
              BorderSide(color: Colors.white, width: 2),
            ),
          ),
        ),
      );
}
