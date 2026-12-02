import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';

/// Marks a page as a panel for the heatmap when it was opened with `push`.
///
/// go_router leaves the address of the page underneath unchanged when a page
/// is pushed, so a heatmap would file the pushed page's taps under the page
/// behind it. The same page reached with `go` has an address of its own, and
/// is just a page: marking that too would file it under two names.
///
/// Whether it was pushed is decided once, when the page appears, by comparing
/// the location the router is at, not counting pushed pages, with this page's
/// [route]. Without a router around it, it only shows [child].
class PushedPageSurface extends StatefulWidget {
  const PushedPageSurface({
    super.key,
    required this.route,
    required this.name,
    required this.child,
  });

  /// The path of this page in the router, such as `/profile`.
  final String route;

  /// What the page is called in the heatmap, a plain lowercase label.
  final String name;

  final Widget child;

  @override
  State<PushedPageSurface> createState() => _PushedPageSurfaceState();
}

class _PushedPageSurfaceState extends State<PushedPageSurface> {
  bool? _pushed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pushed ??= _wasPushed(context);
  }

  bool _wasPushed(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return false;
    // The location the router is at without the pages that were pushed on it,
    // which is also what go_router writes in the address bar.
    return router.routerDelegate.currentConfiguration.uri.path != widget.route;
  }

  @override
  Widget build(BuildContext context) => _pushed!
      ? HeatmapSurface(name: widget.name, child: widget.child)
      : widget.child;
}

extension PushedPageHeatmap on Widget {
  /// This page marked as a panel when it was opened with `push`: the short way
  /// to write a [PushedPageSurface] at the end of a `build`, without moving the
  /// page a level deeper.
  Widget heatmapPushed(String name, {required String route}) =>
      PushedPageSurface(route: route, name: name, child: this);
}
