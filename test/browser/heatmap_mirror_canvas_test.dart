@TestOn('browser')
library;

import 'dart:js_interop';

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

web.HTMLCanvasElement? _mirror() =>
    web.document.getElementById('ph-heatmap-mirror') as web.HTMLCanvasElement?;

void main() {
  late web.HTMLElement pane;
  late HeatmapMirrorCanvas mirror;

  setUp(() {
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
