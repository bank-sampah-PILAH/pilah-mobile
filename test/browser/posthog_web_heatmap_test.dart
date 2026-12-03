@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:pilah_mobile/core/analytics/heatmap/heatmap_mirror_canvas.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface_source.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_url_sanitizer.dart';
import 'package:pilah_mobile/core/analytics/heatmap/posthog_web_heatmap.dart';
import 'package:pilah_mobile/core/analytics/heatmap/scroll_position_source.dart';
import 'package:test/test.dart';
import 'package:web/web.dart' as web;

import 'blocked_storage.dart';

/// Where the page is scrolled, as the test says it is.
class _Scroll implements ScrollPositionSource {
  @override
  double tapOffset = 120;

  @override
  double liveOffset = 480;
}

/// The part of posthog-js the heatmap reads: a scroll manager whose methods the
/// app may replace.
JSObject _fakePosthog() {
  final manager = JSObject()
    ..setProperty('scrollY'.toJS, (() => 0.toJS).toJS)
    ..setProperty('scrollX'.toJS, (() => 7.toJS).toJS);
  return JSObject()..setProperty('scrollManager'.toJS, manager);
}

double _scrollY(JSObject posthog) => posthog
    .getProperty<JSObject>('scrollManager'.toJS)
    .callMethod<JSNumber>('scrollY'.toJS)
    .toDartDouble;

/// The panels that are open, as the test says they are.
class _Panels implements HeatmapSurfaceSource {
  @override
  String? surface;
  final listeners = <void Function()>[];

  void show(String? name) {
    surface = name;
    for (final listener in [...listeners]) {
      listener();
    }
  }

  @override
  void addListener(void Function() listener) => listeners.add(listener);

  @override
  void removeListener(void Function() listener) => listeners.remove(listener);
}

/// This file's own stand-in for the toolbar's key: the client's tests use the
/// real one, in the same storage, at the same time.
const _verifierKey = 'test_heatmap_toolbar_verifier';

PosthogWebHeatmap _heatmap(
  _Scroll scroll, {
  HeatmapSurfaceSource? surfaces,
  Duration loginHold = const Duration(seconds: 5),
}) =>
    PosthogWebHeatmap(
      scroll: scroll,
      urls: HeatmapUrlSanitizer(const ['/nasabah/:id']),
      surfaces: surfaces,
      loginHold: loginHold,
      verifierKey: _verifierKey,
    );

void main() {
  late PosthogWebHeatmap heatmap;

  tearDown(() => heatmap.dispose());

  test('away from a click, the page is where the main list is scrolled to', () {
    final posthog = _fakePosthog();
    heatmap = _heatmap(_Scroll())..install(posthog);

    expect(_scrollY(posthog), 480);
  });

  test(
      'while a click is handled, the page is where the tapped list is scrolled',
      () async {
    final posthog = _fakePosthog();
    heatmap = _heatmap(_Scroll())..install(posthog);
    double? seenByLibrary;
    // posthog-js listens on the document; this runs there, after the window.
    final listener = ((web.Event _) => seenByLibrary = _scrollY(posthog)).toJS;
    web.document.addEventListener('click', listener);
    addTearDown(() => web.document.removeEventListener('click', listener));

    web.document.body!.dispatchEvent(
        web.MouseEvent('click', web.MouseEventInit(bubbles: true)));
    await Future<void>.delayed(Duration.zero);

    expect(seenByLibrary, 120);
    expect(_scrollY(posthog), 480);
  });

  test('the page is never scrolled sideways', () {
    final posthog = _fakePosthog();
    heatmap = _heatmap(_Scroll())..install(posthog);

    final manager = posthog.getProperty<JSObject>('scrollManager'.toJS);

    expect(manager.callMethod<JSNumber>('scrollX'.toJS).toDartDouble, 0);
  });

  test('after dispose a click no longer changes what the library reads',
      () async {
    final posthog = _fakePosthog();
    heatmap = _heatmap(_Scroll())..install(posthog);
    heatmap.dispose();
    double? seen;
    final listener = ((web.Event _) => seen = _scrollY(posthog)).toJS;
    web.document.addEventListener('click', listener);
    addTearDown(() => web.document.removeEventListener('click', listener));

    web.document.body!.dispatchEvent(
        web.MouseEvent('click', web.MouseEventInit(bubbles: true)));
    await Future<void>.delayed(Duration.zero);

    expect(seen, 480);
  });

  group('the panel that is open, in the address of the page', () {
    late String originalAddress;
    late _Panels panels;

    void goTo(String hash, [JSAny? state]) =>
        web.window.history.replaceState(state, '', hash);
    String hash() => web.window.location.hash;

    setUp(() {
      originalAddress = web.window.location.href;
      panels = _Panels();
      goTo('#/dashboard');
    });

    tearDown(() => web.window.history.replaceState(null, '', originalAddress));

    test('a panel that opens is named in the address, and not after it closes',
        () {
      heatmap = _heatmap(_Scroll(), surfaces: panels)..install(_fakePosthog());

      panels.show('drawer');
      expect(hash(), '#/dashboard?surface=drawer');

      panels.show('detail-nasabah');
      expect(hash(), '#/dashboard?surface=detail-nasabah');

      panels.show(null);
      expect(hash(), '#/dashboard');
    });

    test('a name left in the address by an earlier visit is taken out', () {
      goTo('#/dashboard?surface=drawer');

      heatmap = _heatmap(_Scroll(), surfaces: panels)..install(_fakePosthog());

      expect(hash(), '#/dashboard');
    });

    test('the history entry keeps the state the router gave it', () {
      goTo('#/dashboard', {'serialCount': 3, 'state': 'x'}.jsify());
      heatmap = _heatmap(_Scroll(), surfaces: panels)..install(_fakePosthog());

      panels.show('drawer');

      expect(hash(), '#/dashboard?surface=drawer');
      expect(
        web.window.history.state.dartify(),
        {'serialCount': 3, 'state': 'x'},
      );
    });

    group('when a click is handled', () {
      Future<String> addressTheLibrarySees() async {
        late String seen;
        final listener = ((web.Event _) => seen = hash()).toJS;
        web.document.addEventListener('click', listener);
        addTearDown(() => web.document.removeEventListener('click', listener));
        web.document.body!.dispatchEvent(
            web.MouseEvent('click', web.MouseEventInit(bubbles: true)));
        await Future<void>.delayed(Duration.zero);
        return seen;
      }

      test('a name no panel is behind is not in the address', () async {
        heatmap = _heatmap(_Scroll(), surfaces: panels)
          ..install(_fakePosthog());
        // Back into an entry that still carries the name.
        goTo('#/dashboard?surface=drawer');

        expect(await addressTheLibrarySees(), '#/dashboard');
      });

      test('the panel in front is, even if the router reported the page again',
          () async {
        heatmap = _heatmap(_Scroll(), surfaces: panels)
          ..install(_fakePosthog());
        panels.show('drawer');
        goTo('#/dashboard');

        expect(await addressTheLibrarySees(), '#/dashboard?surface=drawer');
      });
    });

    test('after dispose the address is plain and no longer follows the panels',
        () {
      heatmap = _heatmap(_Scroll(), surfaces: panels)..install(_fakePosthog());
      panels.show('drawer');

      heatmap.dispose();
      expect(hash(), '#/dashboard');

      panels.show('sheet');
      expect(hash(), '#/dashboard');
    });

    test('without a source of panels the address is left alone', () {
      goTo('#/dashboard?surface=drawer');

      heatmap = _heatmap(_Scroll())..install(_fakePosthog());

      expect(hash(), '#/dashboard?surface=drawer');
    });
  });

  group('scrub, the last step before a heatmap event is sent', () {
    const origin = 'https://app.example.com';

    JSAny? scrub(Map<String, Object?> event) {
      heatmap = _heatmap(_Scroll());
      return heatmap.scrub(event.jsify());
    }

    Map<Object?, Object?> sentData(JSAny? result) {
      final properties =
          (result! as JSObject).getProperty<JSAny?>('properties'.toJS);
      return ((properties.dartify()! as Map)[r'$heatmap_data'] as Map)
          .cast<Object?, Object?>();
    }

    test('the address of a click is replaced by its route pattern', () {
      final result = scrub({
        'event': r'$$heatmap',
        'properties': {
          r'$heatmap_data': {
            '$origin/#/nasabah/8f14e45f': [
              {'x': 10, 'y': 20, 'type': 'click'},
            ],
          },
        },
      });

      expect(sentData(result).keys, ['$origin/#/nasabah/:id']);
      expect(
        (sentData(result)['$origin/#/nasabah/:id'] as List).single,
        {'x': 10, 'y': 20, 'type': 'click'},
      );
    });

    test('a click on a panel is filed under the panel, not the screen', () {
      final result = scrub({
        'event': r'$$heatmap',
        'properties': {
          r'$heatmap_data': {
            '$origin/#/nasabah/8f14e45f?surface=detail-nasabah': [
              {'x': 10, 'y': 20, 'type': 'click'},
            ],
            '$origin/#/nasabah/8f14e45f': [
              {'x': 30, 'y': 40, 'type': 'click'},
            ],
          },
        },
      });

      expect(sentData(result).keys, [
        '$origin/#/nasabah/:id?surface=detail-nasabah',
        '$origin/#/nasabah/:id',
      ]);
    });

    test('two addresses of one pattern are filed together', () {
      final result = scrub({
        'event': r'$$heatmap',
        'properties': {
          r'$heatmap_data': {
            '$origin/#/nasabah/1': [
              {'x': 1, 'y': 2, 'type': 'click'},
            ],
            '$origin/#/nasabah/2': [
              {'x': 3, 'y': 4, 'type': 'click'},
            ],
          },
        },
      });

      expect(sentData(result)['$origin/#/nasabah/:id'] as List, hasLength(2));
    });

    test('clicks on a screen the app does not know are not sent', () {
      final result = scrub({
        'event': r'$$heatmap',
        'properties': {
          r'$heatmap_data': {
            '$origin/#/rahasia/budi': [
              {'x': 1, 'y': 2, 'type': 'click'},
            ],
            '$origin/#/nasabah/1': [
              {'x': 3, 'y': 4, 'type': 'click'},
            ],
          },
        },
      });

      expect(sentData(result).keys, ['$origin/#/nasabah/:id']);
    });

    test('an event left with no clicks is dropped', () {
      final result = scrub({
        'event': r'$$heatmap',
        'properties': {
          r'$heatmap_data': {
            '$origin/#/rahasia/budi': [
              {'x': 1, 'y': 2, 'type': 'click'},
            ],
          },
        },
      });

      expect(result, isNull);
    });

    test('dead clicks are dropped: on a canvas every click looks dead', () {
      final result = scrub({
        'event': r'$$heatmap',
        'properties': {
          r'$heatmap_data': {
            '$origin/#/nasabah/1': [
              {'x': 1, 'y': 2, 'type': 'click'},
              {'x': 1, 'y': 2, 'type': 'deadclick'},
              {'x': 5, 'y': 6, 'type': 'rageclick'},
              {'x': 7, 'y': 8, 'type': 'mousemove'},
            ],
          },
        },
      });

      final kept = sentData(result)['$origin/#/nasabah/:id'] as List;
      expect(kept.map((c) => (c as Map)['type']),
          ['click', 'rageclick', 'mousemove']);
    });

    test('an event with only dead clicks is dropped', () {
      final result = scrub({
        'event': r'$$heatmap',
        'properties': {
          r'$heatmap_data': {
            '$origin/#/nasabah/1': [
              {'x': 1, 'y': 2, 'type': 'deadclick'},
            ],
          },
        },
      });

      expect(result, isNull);
    });

    group(
        'an event in a shape nobody planned for is dropped, not sent as it is',
        () {
      test('data that is not an object', () {
        expect(
          scrub({
            'event': r'$$heatmap',
            'properties': {r'$heatmap_data': 'not an object'},
          }),
          isNull,
        );
      });

      test('clicks that are not a list', () {
        expect(
          scrub({
            'event': r'$$heatmap',
            'properties': {
              r'$heatmap_data': {'$origin/#/nasabah/1': 'not a list'},
            },
          }),
          isNull,
        );
      });
    });

    test('an event that is not a heatmap passes untouched', () {
      final event = {
        'event': 'setoran_disimpan',
        'properties': {'jumlah_item': 2},
      }.jsify();

      heatmap = _heatmap(_Scroll());

      expect(identical(heatmap.scrub(event), event), isTrue);
    });
  });

  group('opening the toolbar from the link PostHog gives', () {
    // The library the app runs asks the same of a link: it belongs to this
    // project (its token) and is a toolbar login.
    JSObject posthogThatRemembersToolbar(
      List<JSAny?> opened, {
      String? projectToken = 'abc',
    }) {
      final posthog = _fakePosthog()
        ..setProperty(
          'loadToolbar'.toJS,
          ((JSAny? state) {
            opened.add(state);
            return true.toJS;
          }).toJS,
        );
      if (projectToken != null) {
        posthog.setProperty('config'.toJS, {'token': projectToken}.jsify());
      }
      return posthog;
    }

    void launchedWith(Object? state) =>
        globalContext.setProperty(toolbarLaunchStateKey.toJS, state.jsify());

    web.HTMLCanvasElement? mirror() =>
        web.document.getElementById('ph-heatmap-mirror')
            as web.HTMLCanvasElement?;

    tearDown(() {
      globalContext.delete(toolbarLaunchStateKey.toJS);
      web.window.localStorage.removeItem(HeatmapMirrorCanvas.optInKey);
    });

    test('a launch link hands its state to the library', () {
      final opened = <JSAny?>[];
      final state = {'token': 'abc', 'action': 'ph_authorize'}.jsify();
      globalContext.setProperty(toolbarLaunchStateKey.toJS, state);
      heatmap = _heatmap(_Scroll());

      heatmap.openToolbarIfLaunched(posthogThatRemembersToolbar(opened));

      expect(opened, [state]);
    });

    test('an ordinary visit opens nothing', () {
      final opened = <JSAny?>[];
      heatmap = _heatmap(_Scroll());

      heatmap.openToolbarIfLaunched(posthogThatRemembersToolbar(opened));

      expect(opened, isEmpty);
      expect(mirror(), isNull);
      expect(HeatmapMirrorCanvas.wanted(), isFalse);
    });

    test('a launch link also gives "Save to PostHog" its canvas, for good', () {
      globalContext.setProperty(
        toolbarLaunchStateKey.toJS,
        {'token': 'abc', 'action': 'ph_authorize'}.jsify(),
      );
      heatmap = _heatmap(_Scroll());

      heatmap.openToolbarIfLaunched(posthogThatRemembersToolbar([]));

      expect(mirror(), isNotNull);
      // The library opens the toolbar again on every reload, long after the
      // link is gone, so the next visit has to make the copy by itself.
      expect(HeatmapMirrorCanvas.wanted(), isTrue);
    });

    group('a link that is not a toolbar login for this project', () {
      late List<JSAny?> opened;
      setUp(() {
        opened = <JSAny?>[];
        heatmap = _heatmap(_Scroll());
      });

      test('for another project is ignored', () {
        launchedWith({'token': 'someone-else', 'action': 'ph_authorize'});

        heatmap.openToolbarIfLaunched(posthogThatRemembersToolbar(opened));

        expect(opened, isEmpty);
      });

      test('with another action is ignored', () {
        launchedWith({'token': 'abc', 'action': 'ph_something_else'});

        heatmap.openToolbarIfLaunched(posthogThatRemembersToolbar(opened));

        expect(opened, isEmpty);
      });

      test('that is not an object is ignored', () {
        launchedWith('ph_authorize');

        heatmap.openToolbarIfLaunched(posthogThatRemembersToolbar(opened));

        expect(opened, isEmpty);
      });

      test('is ignored by a library that knows no project token', () {
        launchedWith({'token': 'abc', 'action': 'ph_authorize'});

        heatmap.openToolbarIfLaunched(
          posthogThatRemembersToolbar(opened, projectToken: null),
        );

        expect(opened, isEmpty);
      });
    });
  });

  group('coming back from the login the toolbar left the page for', () {
    const login = 'code:abc,client_id:def,team_id:1,project_id:2';
    const param = '__posthog_toolbar=$login';
    late String originalAddress;

    void goTo(String hash, [JSAny? state]) =>
        web.window.history.replaceState(state, '', hash);
    String hash() => web.window.location.hash;
    void cameBackWith(Object? value) =>
        globalContext.setProperty(toolbarLoginReturnKey.toJS, value.jsify());
    void startedLogin() => web.window.localStorage
        .setItem(_verifierKey, '{"verifier":"v","ts":1}');
    void toolbarUsedIt() => web.window.localStorage.removeItem(_verifierKey);
    Future<void> aMoment([int milliseconds = 300]) =>
        Future<void>.delayed(Duration(milliseconds: milliseconds));

    setUp(() {
      originalAddress = web.window.location.href;
      goTo('#/dashboard');
    });

    tearDown(() {
      globalContext.delete(toolbarLoginReturnKey.toJS);
      toolbarUsedIt();
      web.window.history.replaceState(null, '', originalAddress);
    });

    test('the code goes back into the address, for the toolbar to read', () {
      goTo('#/dashboard', {'router': 'state'}.jsify());
      startedLogin();
      cameBackWith(login);
      heatmap = _heatmap(_Scroll());

      heatmap.restoreToolbarLogin();

      expect(hash(), '#/dashboard?$param');
      expect(web.window.history.state.dartify(), {'router': 'state'});
    });

    test('it joins a query that is already there', () {
      goTo('#/dashboard?surface=drawer');
      startedLogin();
      cameBackWith(login);
      heatmap = _heatmap(_Scroll());

      heatmap.restoreToolbarLogin();

      expect(hash(), '#/dashboard?surface=drawer&$param');
    });

    test('an address with no route gets the code alone', () {
      goTo(web.window.location.pathname);
      startedLogin();
      cameBackWith(login);
      heatmap = _heatmap(_Scroll());

      heatmap.restoreToolbarLogin();

      expect(hash(), '#$param');
    });

    test('it stays while the app rewrites the address, until it is used',
        () async {
      startedLogin();
      cameBackWith(login);
      heatmap = _heatmap(_Scroll())..restoreToolbarLogin();

      goTo('#/nasabah');
      await aMoment();
      expect(hash(), '#/nasabah?$param');

      toolbarUsedIt();
      await aMoment();
      goTo('#/profile');
      await aMoment();
      expect(hash(), '#/profile');
    });

    test('a code nobody reads is given up on', () async {
      startedLogin();
      cameBackWith(login);
      heatmap = _heatmap(
        _Scroll(),
        loginHold: const Duration(milliseconds: 200),
      )..restoreToolbarLogin();

      await aMoment(700);
      goTo('#/profile');
      await aMoment();

      expect(hash(), '#/profile');
    });

    test('a disposed heatmap leaves the address alone', () async {
      startedLogin();
      cameBackWith(login);
      heatmap = _heatmap(_Scroll())..restoreToolbarLogin();

      heatmap.dispose();
      goTo('#/profile');
      await aMoment();

      expect(hash(), '#/profile');
    });

    test('it is handed over once only', () {
      startedLogin();
      cameBackWith(login);
      heatmap = _heatmap(_Scroll())..restoreToolbarLogin();
      heatmap.dispose();
      goTo('#/profile');

      heatmap.restoreToolbarLogin();

      expect(hash(), '#/profile');
    });

    test('an ordinary visit leaves the address alone', () {
      startedLogin();
      heatmap = _heatmap(_Scroll());

      heatmap.restoreToolbarLogin();

      expect(hash(), '#/dashboard');
    });

    test('a link from someone else does nothing: no login was started here',
        () {
      cameBackWith(login);
      heatmap = _heatmap(_Scroll());

      heatmap.restoreToolbarLogin();

      expect(hash(), '#/dashboard');
    });

    test('anything but a login return is ignored', () {
      startedLogin();
      heatmap = _heatmap(_Scroll());

      for (final value in <Object>[
        'code:abc',
        'client_id:def,code:abc',
        'code:abc,client_id:def&surface=x',
        {'code': 'abc'},
      ]) {
        cameBackWith(value);
        heatmap.restoreToolbarLogin();

        expect(hash(), '#/dashboard', reason: '$value');
      }
    });

    test('blocked storage does not stop analytics from starting', () {
      // A login was started, so only the block keeps the code out.
      startedLogin();
      cameBackWith(login);
      heatmap = _heatmap(_Scroll());
      blockStorage();

      expect(heatmap.restoreToolbarLogin, returnsNormally);
      expect(hash(), '#/dashboard');
    });
  });

  group('the copy of the Flutter canvas for "Save to PostHog"', () {
    web.HTMLCanvasElement? mirror() =>
        web.document.getElementById('ph-heatmap-mirror')
            as web.HTMLCanvasElement?;

    tearDown(() {
      web.window.localStorage.removeItem(HeatmapMirrorCanvas.optInKey);
    });

    test('is not made on an ordinary visit', () {
      heatmap = _heatmap(_Scroll())..install(_fakePosthog());

      expect(mirror(), isNull);
    });

    test('is made for someone who opted in, and removed with the heatmap', () {
      web.window.localStorage.setItem(HeatmapMirrorCanvas.optInKey, '1');
      heatmap = _heatmap(_Scroll())..install(_fakePosthog());

      expect(mirror(), isNotNull);

      heatmap.dispose();

      expect(mirror(), isNull);
    });
  });
}
