import 'package:flutter/widgets.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface_url.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surfaces.dart';

/// Gives the panels below it the heatmap's bookkeeping. `wrapApp` puts it
/// around the whole app, so that dialogs and sheets, which the navigator draws
/// beside the page and not inside it, can reach it too.
class HeatmapSurfaceScope extends InheritedWidget {
  const HeatmapSurfaceScope({
    super.key,
    required this.surfaces,
    required super.child,
  });

  final HeatmapSurfaces surfaces;

  @override
  bool updateShouldNotify(HeatmapSurfaceScope oldWidget) =>
      !identical(surfaces, oldWidget.surfaces);
}

/// Marks what it wraps as a panel that is open over the page: the drawer, a
/// sheet, a dialog. Taps made while it is on screen are filed under [name]
/// instead of under the page behind it.
///
/// Put it where a panel is made, around the whole of what the panel shows, such
/// as in the helper that opens sheets. Inside another panel that is already
/// open it does nothing. Without the heatmap around the app it only shows its
/// child.
///
/// [name] is a plain lowercase label such as `drawer`. It becomes part of an
/// address that is sent to PostHog, so it must never hold data.
class HeatmapSurface extends StatefulWidget {
  const HeatmapSurface({super.key, required this.name, required this.child});

  final String name;
  final Widget child;

  @override
  State<HeatmapSurface> createState() => _HeatmapSurfaceState();
}

class _HeatmapSurfaceState extends State<HeatmapSurface> {
  HeatmapOpenSurface? _open;

  @override
  void initState() {
    super.initState();
    assert(
      isHeatmapSurfaceName(widget.name),
      '"${widget.name}" is not a plain lowercase label',
    );
    final surfaces =
        context.getInheritedWidgetOfExactType<HeatmapSurfaceScope>()?.surfaces;
    final inside = context.getInheritedWidgetOfExactType<_OpenPanel>() != null;
    if (surfaces != null && !inside) {
      _open = surfaces.open(widget.name, context);
    }
  }

  @override
  void dispose() {
    _open?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    return open == null
        ? widget.child
        : _OpenPanel(open: open, child: widget.child);
  }
}

/// Tells what is below a [HeatmapSurface] which panel it is in.
class _OpenPanel extends InheritedWidget {
  const _OpenPanel({required this.open, required super.child});

  final HeatmapOpenSurface open;

  @override
  bool updateShouldNotify(_OpenPanel oldWidget) => false;
}

/// Names what a panel shows, more exactly than the name it was opened with: the
/// sheet that [HeatmapSurface] called `sheet` is the one for `detail-nasabah`.
///
/// Put it inside the widget a panel shows. Where that widget is shown in a page
/// instead of a panel, there is no panel to name and it does nothing, so a
/// label can never claim the taps of a page.
class HeatmapSurfaceLabel extends StatefulWidget {
  const HeatmapSurfaceLabel({
    super.key,
    required this.name,
    required this.child,
  });

  final String name;
  final Widget child;

  @override
  State<HeatmapSurfaceLabel> createState() => _HeatmapSurfaceLabelState();
}

class _HeatmapSurfaceLabelState extends State<HeatmapSurfaceLabel> {
  HeatmapOpenSurface? _panel;

  @override
  void initState() {
    super.initState();
    assert(
      isHeatmapSurfaceName(widget.name),
      '"${widget.name}" is not a plain lowercase label',
    );
    _panel = context.getInheritedWidgetOfExactType<_OpenPanel>()?.open
      ?..label = widget.name;
  }

  @override
  void dispose() {
    final panel = _panel;
    if (panel != null && panel.label == widget.name) panel.label = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// For the `builder:` of a route that opens a panel: [builder] with a
/// [HeatmapSurface] called [name] around what it makes. It keeps the line that
/// opens the panel as short as it was.
Widget Function(BuildContext) heatmapPanel(
  String name,
  Widget Function(BuildContext) builder,
) =>
    (context) => HeatmapSurface(name: name, child: builder(context));

extension HeatmapLabelling on Widget {
  /// This widget, labelled [name] for the panel it is shown in: the short way
  /// to write a [HeatmapSurfaceLabel] at the end of a `build`, without moving
  /// the widget a level deeper.
  Widget heatmapLabel(String name) =>
      HeatmapSurfaceLabel(name: name, child: this);
}
