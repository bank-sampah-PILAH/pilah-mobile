import 'package:flutter/widgets.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surfaces.dart';
import 'package:pilah_mobile/core/analytics/heatmap/scroll_position_source.dart';

/// Watches how far the app's lists are scrolled, so a heatmap can tell where on
/// the page a tap landed.
///
/// Flutter draws everything on one canvas and scrolls inside it, so the browser
/// never sees the page scroll. A tap's position on the screen alone would put
/// every tap on the first screenful.
class ScrollOffsetTracker implements ScrollPositionSource {
  /// [surfaces], when given, tells which panel is open over the page: while one
  /// is, only what is drawn inside it counts, because the page behind it is
  /// not what a tap on it landed on.
  ScrollOffsetTracker({HeatmapSurfaces? surfaces}) : _surfaces = surfaces;

  final HeatmapSurfaces? _surfaces;

  /// The last vertical position each scrollable reported.
  final Map<BuildContext, ({double offset, double extent})> _positions = {};
  double _tapOffset = 0;

  /// How far the list under the last tap was scrolled, or 0 when the tap landed
  /// on something that does not scroll (a bar, a dialog).
  @override
  double get tapOffset => _tapOffset;

  /// How far the main list of the screen (the largest one) is scrolled right
  /// now: what a heatmap overlay has to follow while the page scrolls.
  @override
  double get liveOffset {
    var offset = 0.0;
    var biggest = 0.0;
    for (final (:area, offset: scrolled) in _scrollables()) {
      final size = area.width * area.height;
      if (size > biggest) {
        biggest = size;
        offset = scrolled;
      }
    }
    return offset;
  }

  /// Wraps [child] so that scrolls and taps below it are seen.
  Widget track(Widget child) => NotificationListener<ScrollMetricsNotification>(
        onNotification: _onMetrics,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _onPointerDown,
            child: child,
          ),
        ),
      );

  /// A scrollable announces itself when it is laid out, so one that has not
  /// been scrolled yet is known too, at offset 0.
  bool _onMetrics(ScrollMetricsNotification notification) {
    _remember(notification.context, notification.metrics);
    return false;
  }

  bool _onScroll(ScrollNotification notification) {
    _remember(notification.context, notification.metrics);
    return false;
  }

  /// How many scrollables are remembered, for tests.
  @visibleForTesting
  int get trackedScrollables => _positions.length;

  void _remember(BuildContext? context, ScrollMetrics metrics) {
    if (context != null && metrics.axis == Axis.vertical) {
      // A screen that has gone leaves its context behind. Forgetting those when
      // a new list shows up keeps the map from growing while nobody taps.
      if (!_positions.containsKey(context)) {
        _positions.removeWhere((known, _) => !known.mounted);
      }
      _positions[context] = (
        offset: metrics.pixels,
        extent: metrics.maxScrollExtent,
      );
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    var offset = 0.0;
    var smallest = double.infinity;
    for (final (:area, offset: scrolled) in _scrollables()) {
      if (!area.contains(event.position)) continue;
      final size = area.width * area.height;
      if (size < smallest) {
        smallest = size;
        offset = scrolled;
      }
    }
    _tapOffset = offset;
  }

  /// The scrollables that are showing now and have something to scroll, with
  /// where each one is drawn. A list laid out inside the page that never
  /// scrolls itself (a grid of cards, say) is left out: it moves with the page,
  /// so the page is what places a tap. With a panel open, so is everything
  /// outside the panel.
  Iterable<({Rect area, double offset})> _scrollables() sync* {
    _positions.removeWhere((context, _) => !context.mounted);
    final surfaces = _surfaces;
    final panelOpen = surfaces != null && surfaces.surface != null;
    for (final entry in _positions.entries) {
      if (entry.value.extent <= 0) continue;
      if (panelOpen && !surfaces.isInsideFront(entry.key)) continue;
      // A tab or screen that is not showing stays mounted, in the same place as
      // the one that is, with its animations switched off.
      if (!TickerMode.valuesOf(entry.key).enabled) continue;
      final box = entry.key.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      yield (
        area: box.localToGlobal(Offset.zero) & box.size,
        offset: entry.value.offset,
      );
    }
  }
}
