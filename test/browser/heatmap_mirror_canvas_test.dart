@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:pilah_mobile/core/analytics/heatmap/heatmap_mirror_canvas.dart';
import 'package:test/test.dart';
import 'package:web/web.dart' as web;

/// Stands in for Flutter's page: a `flt-glass-pane` whose shadow root holds one
/// canvas, painted red.
web.HTMLElement _fakeFlutterPane() {
  final pane = web.document.createElement('flt-glass-pane') as web.HTMLElement;
  final shadow = pane.attachShadow(web.ShadowRootInit(mode: 'open'));
  final canvas = web.document.createElement('canvas') as web.HTMLCanvasElement
    ..width = 40
    ..height = 30;
  (canvas.getContext('2d')! as web.CanvasRenderingContext2D)
    ..fillStyle = 'rgb(255, 0, 0)'.toJS
    ..fillRect(0, 0, 40, 30);
  shadow.append(canvas);
  web.document.body!.append(pane);
  return pane;
}

/// Makes `window.localStorage` throw, as it does where a browser blocks site
/// data, until the test is over.
void _blockStorage() {
  final object = globalContext.getProperty<JSObject>('Object'.toJS);
  final original = object.callMethod<JSObject?>(
    'getOwnPropertyDescriptor'.toJS,
    globalContext,
    'localStorage'.toJS,
  );
  void refuse() => throw StateError('storage is blocked');
  final blocked = {'configurable': true}.jsify()! as JSObject
    ..setProperty('get'.toJS, refuse.toJS);
  object.callMethod<JSAny?>(
    'defineProperty'.toJS,
    globalContext,
    'localStorage'.toJS,
    blocked,
  );
  addTearDown(() {
    if (original == null) {
      globalContext.delete('localStorage'.toJS);
    } else {
      object.callMethod<JSAny?>(
        'defineProperty'.toJS,
        globalContext,
        'localStorage'.toJS,
        original,
      );
    }
  });
}

web.HTMLCanvasElement? _mirror() =>
    web.document.getElementById('ph-heatmap-mirror') as web.HTMLCanvasElement?;

void main() {
  late web.HTMLElement pane;
  late HeatmapMirrorCanvas mirror;

  setUp(() {
    // Another test file may have run before this one in the same browser.
    web.window.localStorage.removeItem(HeatmapMirrorCanvas.optInKey);
    pane = _fakeFlutterPane();
    mirror = HeatmapMirrorCanvas();
  });

  tearDown(() {
    mirror.dispose();
    pane.remove();
    web.window.localStorage.removeItem(HeatmapMirrorCanvas.optInKey);
  });

  test('is not wanted on an ordinary visit', () {
    expect(HeatmapMirrorCanvas.wanted(), isFalse);
  });

  test('is wanted once someone has opted in to viewing heatmaps', () {
    web.window.localStorage.setItem(HeatmapMirrorCanvas.optInKey, '1');

    expect(HeatmapMirrorCanvas.wanted(), isTrue);
  });

  group('where the browser blocks site data', () {
    test('nobody has opted in, and asking does not throw', () {
      _blockStorage();

      expect(HeatmapMirrorCanvas.wanted(), isFalse);
    });

    test('opting in does not throw either, it only lasts this visit', () {
      _blockStorage();

      expect(HeatmapMirrorCanvas.optIn, returnsNormally);
    });
  });

  test('a Flutter canvas that has no size yet is not drawn, and nothing throws',
      () {
    final canvas =
        pane.shadowRoot!.querySelector('canvas')! as web.HTMLCanvasElement
          ..width = 0
          ..height = 0;

    expect(mirror.start, returnsNormally);
    expect([canvas.width, canvas.height], [0, 0]);
  });

  test('opting in is remembered for the next visit', () {
    HeatmapMirrorCanvas.optIn();

    expect(HeatmapMirrorCanvas.wanted(), isTrue);
    expect(web.window.localStorage.getItem(HeatmapMirrorCanvas.optInKey), '1');
  });

  test('puts a copy of the Flutter canvas in the page, in front of the body',
      () {
    mirror.start();

    final copy = _mirror()!;
    expect(web.document.body!.firstElementChild, same(copy));
    expect([copy.width, copy.height], [40, 30]);
    final pixel = (copy.getContext('2d')! as web.CanvasRenderingContext2D)
        .getImageData(5, 5, 1, 1)
        .data
        .toDart;
    expect(pixel.take(3), [255, 0, 0]);
  });

  test('keeps following the Flutter canvas as it paints something else',
      () async {
    mirror = HeatmapMirrorCanvas(every: const Duration(milliseconds: 20))
      ..start();
    final source =
        pane.shadowRoot!.querySelector('canvas')! as web.HTMLCanvasElement;
    (source.getContext('2d')! as web.CanvasRenderingContext2D)
      ..fillStyle = 'rgb(0, 255, 0)'.toJS
      ..fillRect(0, 0, 40, 30);

    await Future<void>.delayed(const Duration(milliseconds: 150));

    final pixel = (_mirror()!.getContext('2d')! as web.CanvasRenderingContext2D)
        .getImageData(5, 5, 1, 1)
        .data
        .toDart;
    expect(pixel.take(3), [0, 255, 0]);
  });

  test('does nothing while there is no Flutter canvas yet', () {
    pane.remove();

    expect(mirror.start, returnsNormally);
    expect(_mirror(), isNotNull);
  });

  test('takes its copy away again', () {
    mirror.start();

    mirror.dispose();

    expect(_mirror(), isNull);
  });

  test('starting twice leaves one copy', () {
    mirror
      ..start()
      ..start();

    expect(web.document.querySelectorAll('#ph-heatmap-mirror').length, 1);
  });
}
