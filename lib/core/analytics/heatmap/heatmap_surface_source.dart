/// Which panel (the drawer, a sheet, a dialog) is open over the page, for the
/// part of the heatmap that runs in the browser.
///
/// An interface of its own for the same reason as `ScrollPositionSource`: the
/// browser side compiles under a test runner that has no Flutter, so it must not
/// import the classes that do.
abstract interface class HeatmapSurfaceSource {
  /// The name of the panel in front, or null when only the page is showing.
  String? get surface;

  /// Calls [listener] each time [surface] changes.
  void addListener(void Function() listener);

  void removeListener(void Function() listener);
}
