import 'package:flutter/widgets.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface_source.dart';

/// Keeps track of which panels are open over the page, so a tap can be filed
/// under the panel it landed on instead of the page behind it.
///
/// The panels tell it themselves (see `HeatmapSurface`), in the order they open.
/// The one in front is the newest.
class HeatmapSurfaces implements HeatmapSurfaceSource {
  final List<HeatmapOpenSurface> _open = [];
  final List<void Function()> _listeners = [];

  @override
  String? get surface => _open.isEmpty ? null : _open.last._shown;

  @override
  void addListener(void Function() listener) => _listeners.add(listener);

  @override
  void removeListener(void Function() listener) => _listeners.remove(listener);

  /// Whether [context] is drawn inside the panel in front. A list inside a
  /// sheet is; the page behind the sheet is not.
  bool isInsideFront(BuildContext context) {
    if (_open.isEmpty) return false;
    final front = _open.last._context;
    var found = false;
    context.visitAncestorElements((ancestor) {
      found = identical(ancestor, front);
      return !found;
    });
    return found;
  }

  /// A panel opened, drawn by [context]. Close the result when it goes.
  HeatmapOpenSurface open(String name, BuildContext context) {
    final open = HeatmapOpenSurface._(this, name, context);
    _changing(() => _open.add(open));
    return open;
  }

  /// Runs [change] and tells the listeners if the panel in front is not the
  /// one it was.
  void _changing(void Function() change) {
    final before = surface;
    change();
    if (surface == before) return;
    // Copied: a listener may take itself away.
    for (final listener in [..._listeners]) {
      listener();
    }
  }
}

/// One panel that is open now.
class HeatmapOpenSurface {
  HeatmapOpenSurface._(this._owner, this._name, this._context);

  final HeatmapSurfaces _owner;
  final String _name;
  final BuildContext _context;
  String? _label;

  String get _shown => _label ?? _name;

  /// The name of what the panel shows, when that is more exact than the name it
  /// was opened with. Null puts the first name back.
  set label(String? value) => _owner._changing(() => _label = value);

  String? get label => _label;

  void close() => _owner._changing(() => _owner._open.remove(this));
}
