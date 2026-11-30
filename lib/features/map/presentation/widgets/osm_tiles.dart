import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:pilah_mobile/features/map/presentation/widgets/tile_health.dart';

/// The map furniture both OSM screens share (PIL-326): exactly one place
/// carries the tile sources and attribution decided in PIL-326 — the tile
/// policy asks for a per-app user agent and a visible attribution line.
///
/// Failed OpenStreetMap tiles trigger the shared degraded state. A secondary
/// host must not be added without a working, configured provider: an image
/// containing an API-key error is indistinguishable from a successful tile.
///
/// Tiles are also cached on disk by flutter_map's default network provider on
/// native; on web the browser HTTP cache does the same job.
Widget osmTileLayer() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'id.pilah.app',
      // The degraded screens respond when the primary source fails.
      errorTileCallback: (tile, error, stackTrace) =>
          TileHealth.instance.catatGalat(),
    );

RichAttributionWidget osmAttribution() => const RichAttributionWidget(
      attributions: [
        TextSourceAttribution('© OpenStreetMap contributors'),
      ],
    );
