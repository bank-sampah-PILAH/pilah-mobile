import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// A copy of Flutter's canvas in the normal page, for whoever is viewing the
/// heatmaps.
///
/// PostHog's "Save to PostHog" rebuilds the page's DOM at several widths and
/// copies only the canvases it finds in the normal page. Flutter's canvas sits
/// inside the shadow root of `flt-glass-pane`, so the saved picture would be
/// white. This canvas is found and copied instead. It sits first in `<body>`,
/// under Flutter's own layer, so nobody sees it in the app.
class HeatmapMirrorCanvas {
  /// Set to `1` in `localStorage` to turn the copy on in this browser. The
  /// toolbar's launch link sets it ([optIn]); it can also be set by hand.
  static const optInKey = 'ph_heatmap_view';

  static const _id = 'ph-heatmap-mirror';

  HeatmapMirrorCanvas({this.every = const Duration(milliseconds: 500)});

  /// How often the copy is redrawn from Flutter's canvas.
  final Duration every;

  /// Whether someone has opted in to viewing heatmaps. Ordinary visitors never
  /// get the copy.
  static bool wanted() {
    try {
      return web.window.localStorage.getItem(optInKey) == '1';
    } catch (_) {
      // Storage can be blocked; then nobody has opted in.
      return false;
    }
  }

  /// Remembers in this browser that heatmaps are being viewed, so every later
  /// visit makes the copy too.
  static void optIn() {
    try {
      web.window.localStorage.setItem(optInKey, '1');
    } catch (_) {
      // Storage can be blocked; the copy then lasts for this visit only.
    }
  }

  web.HTMLCanvasElement? _copy;
  int? _timer;

  void start() {
    if (_copy != null) return;
    final copy = web.document.createElement('canvas') as web.HTMLCanvasElement
      ..id = _id
      ..style.cssText =
          'position:fixed;top:0;left:0;width:100vw;height:auto;z-index:0;'
              'pointer-events:none;';
    web.document.body!.insertBefore(copy, web.document.body!.firstChild);
    _copy = copy;
    _draw();
    _timer = web.window.setInterval(
      (() => _draw()).toJS,
      every.inMilliseconds.toJS,
    );
  }

  void dispose() {
    final timer = _timer;
    if (timer != null) web.window.clearInterval(timer);
    _timer = null;
    _copy?.remove();
    _copy = null;
  }

  void _draw() {
    final copy = _copy;
    final source = _flutterCanvas();
    if (copy == null || source == null) return;
    // Flutter's canvas has no size until the app has laid out, and drawing a
    // canvas with none throws.
    if (source.width == 0 || source.height == 0) return;
    if (copy.width != source.width || copy.height != source.height) {
      copy
        ..width = source.width
        ..height = source.height;
    }
    (copy.getContext('2d')! as web.CanvasRenderingContext2D)
        .drawImage(source, 0, 0);
  }

  static web.HTMLCanvasElement? _flutterCanvas() {
    final pane = web.document.querySelector('flt-glass-pane');
    return pane?.shadowRoot?.querySelector('canvas') as web.HTMLCanvasElement?;
  }
}
