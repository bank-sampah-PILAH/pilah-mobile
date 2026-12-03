import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:pilah_mobile/core/analytics/heatmap/heatmap_mirror_canvas.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface_source.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface_url.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_url_sanitizer.dart';
import 'package:pilah_mobile/core/analytics/heatmap/scroll_position_source.dart';
import 'package:web/web.dart' as web;

/// Where `web/index.html` leaves the state of a toolbar launch link
/// (`#__posthog=...`) for [PosthogWebHeatmap.openToolbarIfLaunched]. It has to
/// be taken out of the address before the router starts, which is earlier than
/// any Dart code runs.
const toolbarLaunchStateKey = '__phToolbarState';

/// Where `web/index.html` leaves what the toolbar's login came back with
/// (`__posthog_toolbar=code:...`), for [PosthogWebHeatmap.restoreToolbarLogin].
const toolbarLoginReturnKey = '__phToolbarCallback';

/// Where the toolbar keeps the secret of a login it started. It removes it as
/// soon as it reads the code.
const toolbarVerifierKey = '_postHogToolbarPKCE';

const _loginParam = '__posthog_toolbar=';

/// A login return: the code and the client, then the team and the project.
final _loginReturn = RegExp(
  r'^code:[^,&#?\s]+,client_id:[^,&#?\s]+(,[a-z_]+:[A-Za-z0-9_-]+)*$',
);

/// How often the code is put back while the toolbar has not read it.
const _holdEvery = Duration(milliseconds: 100);

/// Makes posthog-js's heatmaps work for an app that scrolls inside a canvas.
///
/// posthog-js records a click at `clientY + the document's scroll`. Flutter
/// never scrolls the document, so every click would land on the first
/// screenful. This tells the library where the app's page is scrolled to.
///
/// It also puts the panel that is open (the drawer, a sheet, a dialog) in the
/// address of the page, so the library files taps on the panel apart from the
/// page behind it.
class PosthogWebHeatmap {
  PosthogWebHeatmap({
    required this.scroll,
    required this.urls,
    this.surfaces,
    this.loginHold = const Duration(minutes: 1),
    this.verifierKey = toolbarVerifierKey,
  });

  final ScrollPositionSource scroll;
  final HeatmapUrlSanitizer urls;

  /// Which panel is open. Without it the address is never touched.
  final HeatmapSurfaceSource? surfaces;

  /// How long a login code is kept in the address for a toolbar that has not
  /// read it.
  final Duration loginHold;

  /// Where a started login's secret is looked for. A test file names its own:
  /// browser test files share one storage and run at the same time.
  final String verifierKey;

  final _mirror = HeatmapMirrorCanvas();
  Timer? _holdingLogin;

  /// True while the browser is handling a click.
  bool _clicking = false;
  late final JSFunction _onClick = ((web.Event _) {
    // The address may have lost the panel, or kept one that is gone, since the
    // last change: going back in the browser, or the router reporting the page
    // again. Only here is there a moment before the library reads it.
    _showSurface(surfaces?.surface);
    _clicking = true;
    // The library reads the position while the click is handled, which is
    // before this timer fires.
    web.window.setTimeout((() => _clicking = false).toJS, 0.toJS);
  }).toJS;

  /// Replaces the library's scroll position with the app's. Call it once, after
  /// the library has been initialised.
  ///
  /// A click is placed by the list that was tapped, not by the one that is
  /// scrolled when the library gets to it. While the pointer hovers, the
  /// overlay of the toolbar follows the main list instead.
  void install(JSObject posthog) {
    // A listener on the window in the capture phase runs before the document
    // listener posthog-js uses for clicks, whatever order they were added in.
    web.window.addEventListener('click', _onClick, true.toJS);
    final manager = posthog.getProperty<JSObject>('scrollManager'.toJS);
    manager.setProperty(
      'scrollY'.toJS,
      (() => (_clicking ? scroll.tapOffset : scroll.liveOffset).toJS).toJS,
    );
    // Flutter pages here scroll up and down only.
    manager.setProperty('scrollX'.toJS, (() => 0.toJS).toJS);
    // So that "Save to PostHog" has a canvas it can find; only for people who
    // opted in to viewing heatmaps.
    if (HeatmapMirrorCanvas.wanted()) _mirror.start();
    if (surfaces != null) {
      surfaces!.addListener(_onSurfaceChanged);
      // Also takes out a panel that a reload left in the address.
      _showSurface(surfaces!.surface);
    }
  }

  void _onSurfaceChanged() => _showSurface(surfaces?.surface);

  /// Makes the address of the page name [panel], or no panel when it is null,
  /// and does nothing when it already does. The history entry keeps the state
  /// the router put in it.
  void _showSurface(String? panel) {
    if (surfaces == null) return;
    final address = web.window.location.href;
    final wanted = withHeatmapSurface(address, panel);
    if (wanted == address) return;
    web.window.history.replaceState(web.window.history.state, '', wanted);
  }

  /// Opens PostHog's toolbar when the page was opened from its launch link, and
  /// does nothing on an ordinary visit or for a link that is not a toolbar login
  /// for this project.
  ///
  /// The library asks the same of a link it reads itself; handing the state
  /// over directly skips that, so it is checked here: any link, from anyone, can
  /// reach this page with whatever it carries after the `#`.
  ///
  /// Whoever opens the toolbar is going to view heatmaps, so the canvas copy
  /// that "Save to PostHog" needs is made too, and made again on every later
  /// visit: the library opens the toolbar by itself on each reload, when the
  /// link is long gone.
  void openToolbarIfLaunched(JSObject posthog) {
    final state = globalContext.getProperty<JSAny?>(toolbarLaunchStateKey.toJS);
    if (!_isLoginForThisProject(state, posthog)) return;
    HeatmapMirrorCanvas.optIn();
    _mirror.start();
    posthog.callMethod('loadToolbar'.toJS, state);
  }

  /// Hands the toolbar the login it left the page for.
  ///
  /// "Authenticate" in the toolbar leaves for PostHog, which sends the page back
  /// with a code in the address. The toolbar reads it once, when it mounts, and
  /// here that is long after the app has rewritten the address: it signs the
  /// person in, asks for the role, and only then starts the library. So the code
  /// `web/index.html` kept is put back, and kept there until the toolbar has
  /// read it, or it would ask to authenticate again and again.
  void restoreToolbarLogin() {
    final back =
        globalContext.getProperty<JSAny?>(toolbarLoginReturnKey.toJS).dartify();
    globalContext.delete(toolbarLoginReturnKey.toJS);
    // Any link can carry a code. It is only worth anything in a browser that
    // started the login itself, and so still holds its secret.
    if (back is String && _loginReturn.hasMatch(back) && _loginStarted) {
      _holdInAddress(back);
    }
  }

  void _holdInAddress(String back) {
    var ticks = loginHold.inMilliseconds ~/ _holdEvery.inMilliseconds;
    _keepInAddress(back);
    _holdingLogin = Timer.periodic(_holdEvery, (timer) {
      if (_loginStarted && --ticks >= 0) {
        _keepInAddress(back);
      } else {
        timer.cancel();
      }
    });
  }

  /// Whether a login this browser started is still waiting for its code.
  bool get _loginStarted {
    var started = false;
    try {
      started = web.window.localStorage.getItem(verifierKey) != null;
    } catch (_) {
      // The browser blocks storage, so no login can have been started here,
      // and analytics has to start all the same.
    }
    return started;
  }

  /// Puts [back] in the address unless it is there, beside whatever the app has
  /// in it. The history entry keeps the state the router put in it.
  static void _keepInAddress(String back) {
    final location = web.window.location;
    var hash = location.hash;
    if (hash.contains(_loginParam)) return;
    if (hash.isEmpty) {
      hash = '#';
    } else {
      hash += hash.contains('?') ? '&' : '?';
    }
    web.window.history.replaceState(
      web.window.history.state,
      '',
      '${location.pathname}${location.search}$hash$_loginParam$back',
    );
  }

  /// Whether [state] is an object that asks for the toolbar login
  /// (`action: ph_authorize`) with the token of the project that is running.
  static bool _isLoginForThisProject(JSAny? state, JSObject posthog) {
    final launch = state.dartify();
    final config = posthog.getProperty<JSObject?>('config'.toJS);
    final project = config?.getProperty<JSAny?>('token'.toJS).dartify();
    return launch is Map &&
        project is String &&
        launch['action'] == 'ph_authorize' &&
        launch['token'] == project;
  }

  /// The `before_send` step for a heatmap event: its clicks are filed under the
  /// address they happened on, which can hold an id, so each address is
  /// replaced by the route pattern of its screen. Clicks on a screen the app
  /// does not know are dropped, and so are dead clicks, and so is an event left
  /// with nothing. Every other event passes untouched.
  JSAny? scrub(JSAny? captureResult) {
    if (captureResult == null) return null;
    try {
      final result = captureResult as JSObject;
      if (result.getProperty<JSAny?>('event'.toJS).dartify() != _heatmapEvent) {
        return captureResult;
      }
      final properties = result.getProperty<JSObject?>('properties'.toJS);
      final data = properties?.getProperty<JSObject?>(_dataKey.toJS);
      if (properties == null || data == null) return null;

      final byPattern = <String, List<JSAny?>>{};
      for (final address in _keysOf(data)) {
        final pattern = urls.sanitize(address);
        if (pattern == null) continue;
        final points = data.getProperty<JSArray<JSAny?>>(address.toJS).toDart;
        byPattern.putIfAbsent(pattern, () => []).addAll(points.where(_isKept));
      }
      byPattern.removeWhere((_, points) => points.isEmpty);
      if (byPattern.isEmpty) return null;

      final clean = JSObject();
      byPattern.forEach(
        (pattern, clicks) => clean.setProperty(pattern.toJS, clicks.toJS),
      );
      properties.setProperty(_dataKey.toJS, clean);
      return captureResult;
    } catch (_) {
      // A heatmap event in a shape nobody planned for may still carry an
      // address, so it is dropped rather than sent as it is.
      return null;
    }
  }

  /// A canvas has no page changes for the library to watch, so it takes every
  /// click for a dead one and its dead clicks say nothing.
  static bool _isKept(JSAny? point) =>
      (point as JSObject?)?.getProperty<JSAny?>('type'.toJS).dartify() !=
      'deadclick';

  static const _heatmapEvent = r'$$heatmap';
  static const _dataKey = r'$heatmap_data';

  static List<String> _keysOf(JSObject object) => globalContext
      .getProperty<JSObject>('Object'.toJS)
      .callMethod<JSArray<JSString>>('keys'.toJS, object)
      .toDart
      .map((key) => key.toDart)
      .toList();

  void dispose() {
    _holdingLogin?.cancel();
    _mirror.dispose();
    web.window.removeEventListener('click', _onClick, true.toJS);
    if (surfaces != null) {
      surfaces!.removeListener(_onSurfaceChanged);
      _showSurface(null);
    }
  }
}
