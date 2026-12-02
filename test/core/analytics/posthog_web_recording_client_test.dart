@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/core/analytics/replay_masks.dart';
import 'package:pilah_mobile/core/analytics/posthog_web_recording_client.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:posthog_flutter/src/posthog_flutter_platform_interface.dart';
import 'package:web/web.dart' as web;

/// The plugin's side of the web, recording what the app asks of it and when
/// the browser library had been initialised by then.
class _FakePlatform extends PosthogFlutterPlatformInterface
    with MockPlatformInterfaceMixin {
  PostHogConfig? config;
  List<String>? libraryCallsAtSetup;
  Completer<void>? setupGate;

  @override
  Future<void> setup(PostHogConfig config) async {
    this.config = config;
    final calls = globalContext.getProperty<JSAny?>('__calls'.toJS).dartify();
    libraryCallsAtSetup = (calls as List<Object?>?)?.cast<String>().toList();
    await setupGate?.future;
  }
}

final _fakeLibraryUrl = Uri.base.resolve('fake_posthog_library.js').toString();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakePlatform platform;
  late PosthogWebRecordingClient client;
  final original = PosthogFlutterPlatformInterface.instance;

  setUp(() {
    platform = _FakePlatform();
    PosthogFlutterPlatformInterface.instance = platform;
    client = PosthogWebRecordingClient(
      apiKey: 'phc_test',
      host: 'https://us.i.posthog.com',
      libraryUrl: _fakeLibraryUrl,
    );
  });

  tearDown(() {
    PosthogFlutterPlatformInterface.instance = original;
    final all = web.document.scripts;
    for (var i = all.length - 1; i >= 0; i--) {
      final script = all.item(i)! as web.HTMLScriptElement;
      if (script.src == _fakeLibraryUrl) script.remove();
    }
    globalContext
      ..delete('posthog'.toJS)
      ..delete('__calls'.toJS)
      ..delete('__captures'.toJS)
      ..delete('__identified'.toJS)
      ..delete('__registered'.toJS)
      ..delete('__initCalls'.toJS)
      ..delete('__initArgs'.toJS)
      ..delete('__optInOptions'.toJS);
  });

  testWidgets('records the screen, and the recorder waits for the library', (
    tester,
  ) async {
    const app = SizedBox();

    expect(client.recordsScreen, isTrue);
    expect(client.wrapApp(app), same(app));

    await tester.runAsync(client.start);

    await tester.pumpWidget(
      Directionality(
          textDirection: TextDirection.ltr, child: client.wrapApp(app)),
    );
    expect(find.byType(PostHogWidget), findsOneWidget);
    expect(
      tester.widget<PostHogWidget>(find.byType(PostHogWidget)).child,
      same(app),
    );
  });

  test('hands the plugin the library only after it is set up, masked',
      () async {
    await client.start();

    // The plugin hooks into the library that is already running: if it ran
    // first it would find nothing to register its masks with.
    expect(platform.libraryCallsAtSetup, contains('init'));
    final config = platform.config!;
    expect(config.sessionReplay, isTrue);
    expect(config.sessionReplayConfig.maskAllTexts, isTrue);
    expect(config.sessionReplayConfig.maskAllImages, isTrue);
    // Icons are shown; every other text stays hidden.
    expect(config.sessionReplayConfig.textMaskPolicy, same(replayTextMask));
  });

  test('is not a recorder around the app when the library cannot load',
      () async {
    final broken = PosthogWebRecordingClient(
      apiKey: 'phc_test',
      host: 'https://us.i.posthog.com',
      libraryUrl: Uri.base.resolve('missing_library.js').toString(),
      loadTimeout: const Duration(seconds: 2),
    );
    const app = SizedBox();

    await expectLater(broken.start(), throwsStateError);

    expect(broken.wrapApp(app), same(app));
    expect(platform.config, isNull);
  });

  testWidgets('heatmaps follow the scroll of the app it records', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.runAsync(client.start);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: client.wrapApp(
          ListView(
            controller: controller,
            children: [
              for (var i = 0; i < 40; i++) const SizedBox(height: 100)
            ],
          ),
        ),
      ),
    );
    controller.jumpTo(300);
    await tester.pump();

    final manager = globalContext
        .getProperty<JSObject>('posthog'.toJS)
        .getProperty<JSObject>('scrollManager'.toJS);
    expect(manager.callMethod<JSNumber>('scrollY'.toJS).toDartDouble, 300);
  });

  testWidgets(
      'a dialog on the root navigator is named in the address while it is open',
      (tester) async {
    final before = web.window.location.href;
    web.window.history.replaceState(null, '', '#/dashboard');
    addTearDown(() => web.window.history.replaceState(null, '', before));
    await tester.runAsync(client.start);

    await tester.pumpWidget(
      client.wrapApp(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                useRootNavigator: true,
                builder: (_) => const HeatmapSurface(
                  name: 'probe',
                  // Centred, so that the barrier around it can be tapped.
                  child: Center(child: Text('the dialog')),
                ),
              ),
              child: const Text('open it'),
            ),
          ),
        ),
      ),
    );
    expect(web.window.location.hash, '#/dashboard');

    await tester.tap(find.text('open it'));
    await tester.pumpAndSettle();
    expect(find.text('the dialog'), findsOneWidget);
    expect(web.window.location.hash, '#/dashboard?surface=probe');

    // Tap on the barrier, outside the dialog.
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(find.text('the dialog'), findsNothing);
    expect(web.window.location.hash, '#/dashboard');
  });

  test('files a heatmap under the route patterns it was given', () async {
    final withRoutes = PosthogWebRecordingClient(
      apiKey: 'phc_test',
      host: 'https://us.i.posthog.com',
      libraryUrl: _fakeLibraryUrl,
      routePatterns: const ['/nasabah/:id'],
    );
    await withRoutes.start();
    final options = globalContext
        .getProperty<JSObject>('__initArgs'.toJS)
        .getProperty<JSObject>(1.toJS);

    final sent =
        options.getProperty<JSFunction>('before_send'.toJS).callAsFunction(
              null,
              {
                'event': r'$$heatmap',
                'properties': {
                  r'$heatmap_data': {
                    'https://app.example.com/#/nasabah/77': [
                      {'x': 1, 'y': 2, 'type': 'click'},
                    ],
                  },
                },
              }.jsify(),
            )! as JSObject;

    expect(
      (((sent.dartify()! as Map)['properties'] as Map)[r'$heatmap_data'] as Map)
          .keys,
      ['https://app.example.com/#/nasabah/:id'],
    );
  });
}
