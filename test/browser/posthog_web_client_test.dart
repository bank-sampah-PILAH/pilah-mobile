@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:pilah_mobile/core/analytics/heatmap/heatmap_mirror_canvas.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_url_sanitizer.dart';
import 'package:pilah_mobile/core/analytics/heatmap/posthog_web_heatmap.dart';
import 'package:pilah_mobile/core/analytics/heatmap/scroll_position_source.dart';
import 'package:pilah_mobile/core/analytics/posthog_web_client.dart';
import 'package:pilah_mobile/core/errors/web_exception_event_scrubber.dart';
import 'package:test/test.dart';
import 'package:web/web.dart' as web;

/// Served next to this test by the test runner, so it has a normal address
/// (a `data:` script breaks the runner's coverage collection).
final _fakeLibraryUrl = Uri.base.resolve('fake_posthog_library.js').toString();
final _emptyLibraryUrl =
    Uri.base.resolve('empty_posthog_library.js').toString();

List<web.HTMLScriptElement> _scriptsWithSource(String source) {
  final all = web.document.scripts;
  return [
    for (var i = 0; i < all.length; i++)
      if ((all.item(i)! as web.HTMLScriptElement).src == source)
        all.item(i)! as web.HTMLScriptElement,
  ];
}

/// What the fake library was asked to do, in order. Empty if it never loaded.
List<String> _libraryCalls() {
  final calls = globalContext.getProperty<JSAny?>('__calls'.toJS).dartify();
  return calls == null ? [] : (calls as List<Object?>).cast<String>();
}

/// Each event the fake library was asked to capture, as `[name, properties]`.
List<List<Object?>> _captures() {
  final captures =
      globalContext.getProperty<JSAny?>('__captures'.toJS).dartify();
  return captures == null
      ? []
      : (captures as List<Object?>).map((e) => e as List<Object?>).toList();
}

List<Object?> _identified() {
  final ids = globalContext.getProperty<JSAny?>('__identified'.toJS).dartify();
  return ids == null ? [] : (ids as List<Object?>);
}

List<Map<Object?, Object?>> _registered() {
  final all = globalContext.getProperty<JSAny?>('__registered'.toJS).dartify();
  return all == null
      ? []
      : (all as List<Object?>).map((e) => e as Map<Object?, Object?>).toList();
}

/// Whether the library holds back what it captures by itself, such as the
/// screen recording and the heatmaps.
bool _libraryOptedOut() =>
    globalContext.getProperty<JSAny?>('__optedOut'.toJS).dartify() == true;

PosthogWebClient _client({String? environment, String appVersion = ''}) =>
    PosthogWebClient(
      apiKey: 'phc_test_key',
      host: 'https://us.i.posthog.com',
      libraryUrl: _fakeLibraryUrl,
      environment: environment,
      appVersion: appVersion,
    );

void main() {
  tearDown(() {
    _scriptsWithSource(_fakeLibraryUrl).forEach((script) => script.remove());
    _scriptsWithSource(_emptyLibraryUrl).forEach((script) => script.remove());
    globalContext
      ..delete('posthog'.toJS)
      ..delete('__calls'.toJS)
      ..delete('__captures'.toJS)
      ..delete('__identified'.toJS)
      ..delete('__registered'.toJS)
      ..delete('__initCalls'.toJS)
      ..delete('__initArgs'.toJS)
      ..delete('__optInOptions'.toJS)
      ..delete('__optedOut'.toJS)
      ..delete('__toolbarState'.toJS)
      ..delete(toolbarLaunchStateKey.toJS)
      ..delete('__emptyLibraryLoaded'.toJS);
  });

  test('is available, so the consent dialog may be shown', () {
    expect(_client().isAvailable, isTrue);
  });

  test('records no screen unless it is asked to', () {
    expect(_client().recordsScreen, isFalse);
  });

  test('stop before start loads nothing and touches nothing', () async {
    await _client().stop();

    expect(_scriptsWithSource(_fakeLibraryUrl), isEmpty);
    expect(_libraryCalls(), isEmpty);
  });

  test('stop after start opts out of capturing', () async {
    final client = _client();
    await client.start();

    await client.stop();

    expect(_libraryCalls(), [
      'init',
      'opt_in_capturing',
      'register',
      'opt_out_capturing',
    ]);
  });

  test('start after stop opts back in without loading the library again',
      () async {
    final client = _client();
    await client.start();
    await client.stop();

    await client.start();

    expect(_scriptsWithSource(_fakeLibraryUrl), hasLength(1));
    expect(_libraryCalls(), [
      'init',
      'opt_in_capturing',
      'register',
      'opt_out_capturing',
      'opt_in_capturing',
      'register',
    ]);
  });

  test('events and screens sent before start go nowhere', () {
    final client = _client();

    client.capture('setoran_disimpan', {'jumlah_item': 2});
    client.screen('dashboard');

    expect(_scriptsWithSource(_fakeLibraryUrl), isEmpty);
    expect(_captures(), isEmpty);
  });

  test('capture passes the event and its cleaned properties on', () async {
    final client = _client();
    await client.start();

    client.capture('setoran_disimpan', {'jumlah_item': 2, 'durasi_detik': 30});

    expect(_captures(), [
      [
        'setoran_disimpan',
        {'jumlah_item': 2, 'durasi_detik': 30},
      ],
    ]);
  });

  test('screen sends a screen event named after the screen', () async {
    final client = _client();
    await client.start();

    client.screen('nasabah');

    expect(_captures(), [
      [
        r'$screen',
        {r'$screen_name': 'nasabah'},
      ],
    ]);
  });

  test('a screen can say which screen it follows and for how long', () async {
    final client = _client();
    await client.start();

    client.screen('nasabah', {
      'layar_sebelumnya': 'dashboard',
      'durasi_layar_sebelumnya_detik': 12,
    });

    expect(_captures(), [
      [
        r'$screen',
        {
          r'$screen_name': 'nasabah',
          'layar_sebelumnya': 'dashboard',
          'durasi_layar_sebelumnya_detik': 12,
        },
      ],
    ]);
  });

  test('nothing is sent after stop, and sending resumes after start', () async {
    final client = _client();
    await client.start();
    await client.stop();

    client.capture('setoran_disimpan', {'jumlah_item': 1});
    expect(_captures(), isEmpty);

    await client.start();
    client.capture('setoran_disimpan', {'jumlah_item': 1});
    expect(_captures(), hasLength(1));
  });

  test('identity sent before start goes nowhere and loads nothing', () {
    final client = _client();

    client.identify('user-1');
    client.register({'peran': 'pengelola'});
    client.reset();

    expect(_scriptsWithSource(_fakeLibraryUrl), isEmpty);
    expect(_libraryCalls(), isEmpty);
  });

  test('identify tells the library who the user is', () async {
    final client = _client();
    await client.start();

    client.identify('7c9819de-c44d-4fb3-acdf-b61d7d87174c');

    expect(_identified(), ['7c9819de-c44d-4fb3-acdf-b61d7d87174c']);
  });

  test('register passes cleaned properties for every event', () async {
    final client = _client();
    await client.start();

    client.register({'peran': 'pengelola'});

    expect(_registered().last, {'peran': 'pengelola'});
  });

  test('reset forgets the user, even after analytics was stopped', () async {
    final client = _client();
    await client.start();
    client.identify('user-1');
    await client.stop();

    client.reset();

    expect(_libraryCalls(), contains('reset'));
  });

  test('forgetting the user after a stop leaves capturing off', () async {
    final client = _client();
    await client.start();
    await client.stop();

    client.reset();

    expect(_libraryOptedOut(), isTrue);
  });

  test('forgetting the user while recording leaves capturing on', () async {
    final client = _client();
    await client.start();

    client.reset();

    expect(_libraryOptedOut(), isFalse);
  });

  test('identify does nothing after stop', () async {
    final client = _client();
    await client.start();
    await client.stop();

    client.identify('user-1');

    expect(_identified(), isEmpty);
  });

  test('the library is told the environment, the platform and the screen size',
      () async {
    final client = _client(environment: 'staging');

    await client.start();

    final registered = _registered().single;
    expect(registered['environment'], 'staging');
    expect(registered['platform'], 'web');
    expect(registered['kelas_layar'], isIn(['ponsel', 'tablet', 'desktop']));
  });

  test('signing out and in again tells the library where this runs once more',
      () async {
    final client = _client(environment: 'staging');
    await client.start();
    await client.stop();
    client.reset();

    await client.start();

    // posthog-js forgets what it was told when it is reset, so a start that
    // only opts back in would send every event without these.
    final all = _registered();
    expect(all, hasLength(2));
    expect(all.last['environment'], 'staging');
    expect(all.last['platform'], 'web');
    expect(all.last['kelas_layar'], isIn(['ponsel', 'tablet', 'desktop']));
  });

  test('the library is told which version of the app is running', () async {
    final client = _client(appVersion: '2.2.0+11-abc1234');

    await client.start();

    expect(_registered().single['versi_app'], '2.2.0+11-abc1234');
  });

  test('a version made of digits only is not mistaken for a phone number',
      () async {
    // The version ends in a commit hash, which is sometimes digits only.
    final client = _client(appVersion: '2.2.0+11-1234567');

    await client.start();

    expect(_registered().single['versi_app'], '2.2.0+11-1234567');
  });

  test('a build that was not given a version tells none', () async {
    final client = _client();

    await client.start();

    expect(_registered().single.keys, isNot(contains('versi_app')));
  });

  test('without an environment only the platform and screen size are told',
      () async {
    final client = _client();

    await client.start();

    expect(_registered().single.keys, isNot(contains('environment')));
    expect(_registered().single['platform'], 'web');
  });

  test('adds no PostHog script until start is called', () {
    PosthogWebClient(
      apiKey: 'phc_test_key',
      host: 'https://us.i.posthog.com',
      libraryUrl: _fakeLibraryUrl,
    );

    expect(_scriptsWithSource(_fakeLibraryUrl), isEmpty);
  });

  test('start loads the library and initialises it for usage events only',
      () async {
    final client = PosthogWebClient(
      apiKey: 'phc_test_key',
      host: 'https://us.i.posthog.com',
      libraryUrl: _fakeLibraryUrl,
    );

    await client.start();

    expect(_scriptsWithSource(_fakeLibraryUrl), hasLength(1));
    final args = globalContext.getProperty<JSAny?>('__initArgs'.toJS).dartify()!
        as List<Object?>;
    expect(args[0], 'phc_test_key');
    expect(args[1], {
      'api_host': 'https://us.i.posthog.com',
      'disable_session_recording': true,
      'autocapture': false,
      'capture_pageview': false,
      'enable_heatmaps': false,
      // posthog-js adds the address and referrer to every event by itself;
      // a route can carry an id, so none of them may leave the app.
      'property_denylist': [
        r'$current_url',
        r'$pathname',
        r'$referrer',
        r'$referring_domain',
        r'$host',
        r'$initial_current_url',
        r'$initial_pathname',
        r'$initial_referrer',
        r'$initial_referring_domain',
        r'$initial_host',
      ],
      // posthog-js builds the `$initial_*` person properties from storage and
      // sends them as `$set_once`, where the denylist above does not reach. Not
      // saving the referrer and the campaign parameters keeps it from storing
      // the first visit's address at all.
      'save_referrer': false,
      'save_campaign_params': false,
      'capture_performance': true,
      // posthog-js would send the message of any uncaught error as it is, and
      // the project setting "exception autocapture" turns that on for every
      // client at once. Errors go through ErrorReporter, which cleans them.
      'capture_exceptions': false,
      'before_send': isNotNull,
    });
  });

  group('error messages in what posthog-js is about to send', () {
    JSFunction beforeSend() {
      final args = globalContext.getProperty<JSObject>('__initArgs'.toJS);
      final options = args.getProperty<JSObject>(1.toJS);
      return options.getProperty<JSFunction>('before_send'.toJS);
    }

    Map<Object?, Object?> run(Map<String, Object?> captureResult) {
      final result = beforeSend().callAsFunction(
        null,
        captureResult.jsify(),
      ) as JSObject;
      return result.dartify()! as Map<Object?, Object?>;
    }

    test('keep only the type, whichever way the exception got there', () async {
      await _client().start();

      final out = run({
        'event': r'$exception',
        'properties': {
          r'$exception_list': [
            {
              'type': 'StateError',
              'value': 'Budi Santoso menyetor Rp 50.000 0812345678',
            },
          ],
        },
      });

      final list = (out['properties']! as Map)[r'$exception_list']! as List;
      expect((list.single as Map)['value'], 'StateError');
    });

    test(
        'are dropped when the event has no properties, no list or an empty one',
        () async {
      await _client().start();

      for (final event in [
        {'event': r'$exception'},
        {'event': r'$exception', 'properties': <String, Object?>{}},
        {
          'event': r'$exception',
          'properties': {r'$exception_list': <Object?>[]},
        },
      ]) {
        expect(beforeSend().callAsFunction(null, event.jsify()), isNull,
            reason: '$event');
      }
    });

    test('are dropped when an exception has no type', () async {
      await _client().start();

      final out = beforeSend().callAsFunction(
        null,
        {
          'event': r'$exception',
          'properties': {
            r'$exception_list': [
              {'value': 'Budi Santoso menyetor Rp 50.000'},
            ],
          },
        }.jsify(),
      );

      expect(out, isNull);
    });

    test('say the error was not handled when the reporter marked it so',
        () async {
      await _client().start();

      final out = run({
        'event': r'$exception',
        'properties': {
          webNotHandledMarker: false,
          r'$exception_handled': true,
          r'$exception_list': [
            {
              'type': 'Error',
              'value': 'x',
              'mechanism': {'handled': true, 'type': 'generic'},
            },
          ],
        },
      });

      final properties = out['properties']! as Map;
      final entry = (properties[r'$exception_list']! as List).single as Map;
      expect((entry['mechanism']! as Map)['handled'], isFalse);
      expect(properties[r'$exception_handled'], isFalse);
      expect(properties.containsKey(webNotHandledMarker), isFalse,
          reason: 'the marker is internal and is not sent');
    });

    test('stay handled when nothing says otherwise', () async {
      await _client().start();

      final out = run({
        'event': r'$exception',
        'properties': {
          r'$exception_handled': true,
          r'$exception_list': [
            {
              'type': 'Error',
              'value': 'x',
              'mechanism': {'handled': true, 'type': 'generic'},
            },
          ],
        },
      });

      final properties = out['properties']! as Map;
      final entry = (properties[r'$exception_list']! as List).single as Map;
      expect((entry['mechanism']! as Map)['handled'], isTrue);
    });

    test('are dropped rather than sent as they are when they cannot be read',
        () async {
      await _client().start();

      final out = beforeSend().callAsFunction(
        null,
        {
          'event': r'$exception',
          'properties': {r'$exception_list': 'not a list'},
        }.jsify(),
      );

      expect(out, isNull);
    });

    test('leave every other event alone', () async {
      await _client().start();

      final out = run({
        'event': 'app_dibuka',
        'properties': {'note': 'hubungi budi@example.com'},
      });

      expect((out['properties']! as Map)['note'], 'hubungi budi@example.com');
    });
  });

  group('when it records the screen', () {
    PosthogWebClient recording() => PosthogWebClient(
          apiKey: 'phc_test_key',
          host: 'https://us.i.posthog.com',
          libraryUrl: _fakeLibraryUrl,
          recordScreen: true,
        );

    JSObject sessionRecording() {
      final args = globalContext.getProperty<JSObject>('__initArgs'.toJS);
      final options = args.getProperty<JSObject>(1.toJS);
      return options.getProperty<JSObject>('session_recording'.toJS);
    }

    test('says so, and the plain client still does not', () {
      expect(recording().recordsScreen, isTrue);
      expect(_client().recordsScreen, isFalse);
    });

    test('turns the recording on and masks everything the page itself shows',
        () async {
      await recording().start();

      final args = globalContext
          .getProperty<JSAny?>('__initArgs'.toJS)
          .dartify()! as List<Object?>;
      final options = args[1]! as Map<Object?, Object?>;
      expect(options['disable_session_recording'], isFalse);
      // The browser console is not recorded: a debug build prints what the
      // server answered there, and that holds names.
      expect(options['enable_recording_console_log'], isFalse);
      final recordingOptions = options['session_recording']! as Map;
      expect(recordingOptions['maskAllInputs'], isTrue);
      // The page's own text is masked wholesale, and the mirror Flutter keeps
      // of its widgets for screen readers is not recorded at all.
      expect(recordingOptions['maskTextSelector'], '*');
      expect(recordingOptions['blockSelector'], 'flt-semantics-host');
      expect(recordingOptions['captureCanvas'], {
        'recordCanvas': true,
        'canvasFps': 2,
        'canvasQuality': '0.4',
      });
    });

    test('skips every canvas frame until the app says what to mask', () async {
      await recording().start();

      final canvasCapture =
          sessionRecording().getProperty<JSObject>('canvasCapture'.toJS);
      final maskRegionsFn =
          canvasCapture.getProperty<JSFunction>('maskRegionsFn'.toJS);
      // posthog-js reads null as "do not send this frame".
      expect(
          maskRegionsFn.callAsFunction(null, web.HTMLCanvasElement()), isNull);
    });

    test('leaves no network request in the recording', () async {
      await recording().start();

      final mask = sessionRecording()
          .getProperty<JSFunction>('maskCapturedNetworkRequestFn'.toJS);
      expect(mask.callAsFunction(null, <String, Object>{'name': '/x'}.jsify()),
          isNull);
    });
  });

  test('the library address follows the PostHog host', () {
    expect(
      PosthogWebClient(apiKey: 'k', host: 'https://us.i.posthog.com')
          .libraryUrl,
      'https://us-assets.i.posthog.com/static/array.js',
    );
    expect(
      PosthogWebClient(apiKey: 'k', host: 'https://eu.i.posthog.com')
          .libraryUrl,
      'https://eu-assets.i.posthog.com/static/array.js',
    );
  });

  test('start fails instead of hanging when the library cannot be loaded',
      () async {
    final client = PosthogWebClient(
      apiKey: 'phc_test_key',
      host: 'https://us.i.posthog.com',
      // Nothing listens on port 1, so the script request is refused at once.
      libraryUrl: 'http://127.0.0.1:1/array.js',
    );

    await expectLater(
      client.start().timeout(const Duration(seconds: 10)),
      throwsA(isA<StateError>()),
    );
  });

  test('calling start twice loads and initialises the library once', () async {
    final client = PosthogWebClient(
      apiKey: 'phc_test_key',
      host: 'https://us.i.posthog.com',
      libraryUrl: _fakeLibraryUrl,
    );

    await client.start();
    await client.start();

    expect(_scriptsWithSource(_fakeLibraryUrl), hasLength(1));
    expect(
        globalContext.getProperty<JSNumber>('__initCalls'.toJS).toDartInt, 1);
  });

  test('start fails instead of hanging when the library never answers',
      () async {
    // A new address each time, so the browser cannot answer from its cache.
    // The empty library: taking the script out again does not cancel a request
    // already sent, so the script may still run during a later test, and it
    // must not define `posthog` then.
    final uncachedUrl =
        '$_emptyLibraryUrl?t=${DateTime.now().microsecondsSinceEpoch}';
    final client = PosthogWebClient(
      apiKey: 'phc_test_key',
      host: 'https://us.i.posthog.com',
      libraryUrl: uncachedUrl,
      // Too short for any script to arrive, like a blackholed CDN.
      loadTimeout: Duration.zero,
    );

    await expectLater(
      client.start(),
      throwsA(isA<StateError>()
          .having((e) => e.message, 'message', contains('Timed out'))),
    );
    expect(_scriptsWithSource(uncachedUrl), isEmpty,
        reason: 'the script that never answered is taken out again');
  });

  test('a failed start is tried again by the next start, not remembered',
      () async {
    final client = PosthogWebClient(
      apiKey: 'phc_test_key',
      host: 'https://us.i.posthog.com',
      libraryUrl: 'http://127.0.0.1:1/array.js',
    );

    Object? first;
    Object? second;
    await client.start().catchError((Object e) => first = e);
    await client.start().catchError((Object e) => second = e);

    expect(first, isA<StateError>());
    expect(second, isA<StateError>());
    expect(identical(first, second), isFalse,
        reason: 'the second start made its own attempt');
  });

  test('a library that loads without defining posthog is a clear error',
      () async {
    final client = PosthogWebClient(
      apiKey: 'phc_test_key',
      host: 'https://us.i.posthog.com',
      libraryUrl: _emptyLibraryUrl,
    );

    await expectLater(
      client.start(),
      throwsA(isA<StateError>()
          .having((e) => e.message, 'message', contains('did not define'))),
    );
  });

  test('start opts in even when an earlier visit opted out', () async {
    // PostHog keeps an opt-out across page reloads. A fresh client has not
    // stopped anything itself, but the pengurus agreed again, so it opts in.
    final client = _client();

    await client.start();

    expect(_libraryCalls(), ['init', 'opt_in_capturing', 'register']);
  });

  test('opting in does not make PostHog send an event of its own', () async {
    // By default opt_in_capturing sends a `$opt_in` event, which would reach
    // PostHog without passing the sanitizer.
    final client = _client();

    await client.start();
    await client.stop();
    await client.start();

    final options = globalContext
        .getProperty<JSAny?>('__optInOptions'.toJS)
        .dartify()! as List<Object?>;
    expect(options, hasLength(2));
    expect(options, everyElement({'captureEventName': false}));
  });

  test('a stop that comes while the library is still loading wins', () async {
    final client = _client();

    final starting = client.start();
    final stopping = client.stop();
    await starting;
    await stopping;
    client.capture('app_dibuka');
    client.screen('dashboard');

    expect(_libraryCalls(), isNot(contains('capture')),
        reason: 'the pengurus withdrew before the library finished loading');
  });

  test('two starts at the same time still leave the client live', () async {
    // Consent and the saved choice can both start the client while the library
    // is loading. The later start must not leave the earlier caller's events
    // dropped.
    final client = _client();

    final first = client.start();
    final second = client.start();
    await first;
    client.capture('app_dibuka');
    await second;

    expect(_libraryCalls(), contains('capture'),
        reason: 'the caller of the first start was told the client is running');
  });

  group('when the library never loaded', () {
    PosthogWebClient failingClient() => PosthogWebClient(
          apiKey: 'phc_test_key',
          host: 'https://us.i.posthog.com',
          // Nothing listens on port 1, so the script request is refused.
          libraryUrl: 'http://127.0.0.1:1/array.js',
        );

    test('forgetting the user does nothing instead of throwing', () async {
      final client = failingClient();
      await client.start().catchError((Object _) {});

      expect(client.reset, returnsNormally);
    });

    test('stopping does nothing instead of throwing, so a withdrawal is kept',
        () async {
      final client = failingClient();
      await client.start().catchError((Object _) {});

      await expectLater(client.stop(), completes);
    });

    test('stopping while the library is still failing to load is kept too',
        () async {
      final client = failingClient();
      final started = client.start().then<void>((_) {}, onError: (Object _) {});

      await expectLater(client.stop(), completes);
      await started;
    });
  });

  test('the screen class follows the width of the window', () {
    expect(PosthogWebClient.screenClassFor(599), 'ponsel');
    expect(PosthogWebClient.screenClassFor(600), 'tablet');
    expect(PosthogWebClient.screenClassFor(1023), 'tablet');
    expect(PosthogWebClient.screenClassFor(1024), 'desktop');
    expect(PosthogWebClient.screenClassFor(0), 'ponsel');
    expect(PosthogWebClient.screenClassFor(1023.9), 'tablet');
    expect(PosthogWebClient.screenClassFor(5000), 'desktop');
  });

  group('heatmaps', () {
    PosthogWebClient withHeatmap() {
      final heatmap = PosthogWebHeatmap(
        scroll: _FixedScroll(),
        urls: HeatmapUrlSanitizer(const ['/nasabah/:id']),
      );
      // A launch link starts the canvas copy and sets its opt-in flag, which
      // lives in the browser's storage. Browser test files run one after the
      // other in the same browser, so neither may be left behind for them.
      addTearDown(() {
        heatmap.dispose();
        web.window.localStorage.removeItem(HeatmapMirrorCanvas.optInKey);
      });
      return PosthogWebClient(
        apiKey: 'phc_test_key',
        host: 'https://us.i.posthog.com',
        libraryUrl: _fakeLibraryUrl,
        heatmap: heatmap,
      );
    }

    JSObject initOptions() => globalContext
        .getProperty<JSObject>('__initArgs'.toJS)
        .getProperty<JSObject>(1.toJS);

    test('are switched on only when the app can say where its page is scrolled',
        () async {
      await withHeatmap().start();

      final options = initOptions().dartify()! as Map<Object?, Object?>;
      expect(options['enable_heatmaps'], isTrue);
    });

    test('the library reads the scroll position of the app', () async {
      await withHeatmap().start();

      final manager = globalContext
          .getProperty<JSObject>('posthog'.toJS)
          .getProperty<JSObject>('scrollManager'.toJS);
      expect(manager.callMethod<JSNumber>('scrollY'.toJS).toDartDouble, 480);
    });

    test('a heatmap event is sent under its route pattern, an error as before',
        () async {
      await withHeatmap().start();
      final beforeSend =
          initOptions().getProperty<JSFunction>('before_send'.toJS);

      final heatmap = beforeSend.callAsFunction(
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
          }.jsify())! as JSObject;
      final error = beforeSend.callAsFunction(
          null,
          {
            'event': r'$exception',
            'properties': {
              r'$exception_list': [
                {'type': 'StateError', 'value': 'Budi Santoso'},
              ],
            },
          }.jsify())! as JSObject;

      expect(
        ((heatmap.dartify()! as Map)['properties'] as Map)[r'$heatmap_data'],
        {
          'https://app.example.com/#/nasabah/:id': [
            {'x': 1, 'y': 2, 'type': 'click'},
          ],
        },
      );
      expect(
        (((error.dartify()! as Map)['properties'] as Map)[r'$exception_list']
                as List)
            .single,
        {'type': 'StateError', 'value': 'StateError'},
      );
    });

    test('clicks on a screen the app does not know are not sent at all',
        () async {
      await withHeatmap().start();
      final beforeSend =
          initOptions().getProperty<JSFunction>('before_send'.toJS);

      final sent = beforeSend.callAsFunction(
          null,
          {
            'event': r'$$heatmap',
            'properties': {
              r'$heatmap_data': {
                'https://app.example.com/#/rahasia/budi': [
                  {'x': 1, 'y': 2, 'type': 'click'},
                ],
              },
            },
          }.jsify());

      expect(sent, isNull);
    });

    test('the toolbar gets back the login it left the page for', () async {
      final originalAddress = web.window.location.href;
      addTearDown(() {
        web.window.localStorage.removeItem(toolbarVerifierKey);
        globalContext.delete(toolbarLoginReturnKey.toJS);
        web.window.history.replaceState(null, '', originalAddress);
      });
      web.window.localStorage.setItem(toolbarVerifierKey, '{}');
      web.window.history.replaceState(null, '', '#/dashboard');
      globalContext.setProperty(
        toolbarLoginReturnKey.toJS,
        'code:abc,client_id:def,team_id:1,project_id:2'.toJS,
      );

      await withHeatmap().start();

      expect(
        web.window.location.hash,
        '#/dashboard?__posthog_toolbar='
        'code:abc,client_id:def,team_id:1,project_id:2',
      );
    });

    test('a launch link opens the toolbar once the library is up', () async {
      const login = {'token': 'phc_test_key', 'action': 'ph_authorize'};
      globalContext.setProperty(toolbarLaunchStateKey.toJS, login.jsify());

      await withHeatmap().start();

      expect(_libraryCalls(), contains('loadToolbar'));
      expect(
        globalContext.getProperty<JSAny?>('__toolbarState'.toJS).dartify(),
        login,
      );
    });
  });
}

class _FixedScroll implements ScrollPositionSource {
  @override
  double get tapOffset => 120;

  @override
  double get liveOffset => 480;
}
