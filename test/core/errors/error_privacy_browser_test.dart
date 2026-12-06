@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/client/network_exception.dart';
import 'package:pilah_mobile/core/errors/error_reporter_factory.dart';
import 'package:pilah_mobile/core/errors/web_exception_event_scrubber.dart';
import 'package:web/web.dart' as web;

/// What a pengurus must never see leave the app inside an error: names,
/// amounts, addresses and numbers that were in the data being handled.
const _personal = [
  'Budi Santoso',
  'Rp 50.000',
  'Jl. Melati 5',
  '081234567890',
];

String get _message =>
    'Gagal menyimpan setoran ${_personal[1]} untuk ${_personal[0]} '
    'di ${_personal[2]} (${_personal[3]})';

/// A stand-in for posthog-js that records what it is handed.
const _fakeLibrary = '''
window.__exceptions = [];
window.posthog = {
  captureException: function (error, props) {
    window.__exceptions.push([error, props]);
  },
};
''';

void main() {
  setUp(() {
    web.document.head!.append(web.HTMLScriptElement()
      ..id = 'fake-posthog-library'
      ..text = _fakeLibrary);
  });

  tearDown(() {
    web.document.getElementById('fake-posthog-library')?.remove();
    globalContext
      ..delete('posthog'.toJS)
      ..delete('__exceptions'.toJS);
  });

  JSObject sentError() {
    final all = globalContext.getProperty<JSArray<JSAny?>>('__exceptions'.toJS);
    return (all.toDart.single! as JSArray<JSAny?>).toDart[0]! as JSObject;
  }

  group('what the real web reporter sends for an error full of personal data',
      () {
    test('is only the type, in the name and in the message', () {
      createPlatformErrorReporter().report(
        StateError(_message),
        StackTrace.fromString('#0 main (app.dart:1:1)'),
      );

      final error = sentError();
      expect(error.getProperty<JSString>('message'.toJS).toDart, 'StateError');
      expect(error.getProperty<JSString>('name'.toJS).toDart, 'StateError');
      for (final text in _personal) {
        expect(error.dartify().toString(), isNot(contains(text)));
        expect(error.getProperty<JSString>('stack'.toJS).toDart,
            isNot(contains(text)));
      }
    });

    test('is also only the type for a FormatException that quotes its input',
        () {
      createPlatformErrorReporter().report(
        FormatException('tidak bisa dibaca', _personal[0]),
        StackTrace.current,
      );

      final message = sentError().getProperty<JSString>('message'.toJS).toDart;
      expect(message, 'FormatException');
    });
  });

  group('a server error whose answer carries personal data', () {
    Response<dynamic> answer() => Response<dynamic>(
          requestOptions: RequestOptions(path: '/api/v1/setoran'),
          statusCode: 500,
          data: {'error': _message, 'detail': _message},
        );

    test('is sent as its type, not with what the server said', () {
      createPlatformErrorReporter().report(
        InternalServerErrorException(response: answer()),
        StackTrace.current,
      );

      final error = sentError();
      expect(error.getProperty<JSString>('message'.toJS).toDart,
          'InternalServerErrorException');
      for (final text in _personal) {
        expect(error.dartify().toString(), isNot(contains(text)));
      }
    });

    test('is sent as its type when it arrives as a raw DioException', () {
      createPlatformErrorReporter().report(
        DioException(
          requestOptions: RequestOptions(path: '/api/v1/setoran'),
          response: answer(),
          message: _message,
          type: DioExceptionType.badResponse,
        ),
        StackTrace.current,
      );

      final message = sentError().getProperty<JSString>('message'.toJS).toDart;
      expect(message, 'DioException');
    });
  });

  group('what the before_send step lets through', () {
    test('an exception event keeps its type and loses its message', () {
      final out = scrubWebExceptionEvent({
        'event': r'$exception',
        'properties': {
          r'$exception_list': [
            {'type': 'StateError', 'value': _message},
          ],
        },
      }.jsify())! as JSObject;

      final dart = out.dartify()! as Map;
      final text = dart.toString();
      for (final personal in _personal) {
        expect(text, isNot(contains(personal)));
      }
      final entry = ((dart['properties']! as Map)[r'$exception_list']! as List)
          .single as Map;
      expect(entry['value'], 'StateError');
    });

    test('a failed server call is filed as ServerError with its status', () {
      final out = scrubWebExceptionEvent({
        'event': r'$exception',
        'properties': {
          'http_status': 503,
          r'$exception_list': [
            {'type': 'DioException', 'value': _message},
          ],
        },
      }.jsify())! as JSObject;

      final dart = out.dartify()! as Map;
      final entry = ((dart['properties']! as Map)[r'$exception_list']! as List)
          .single as Map;
      expect(entry['type'], 'ServerError 503');
      expect(entry['value'], 'HTTP 503');
      for (final personal in _personal) {
        expect(dart.toString(), isNot(contains(personal)));
      }
    });

    test('an error whose status is not a server answer keeps its type', () {
      final out = scrubWebExceptionEvent({
        'event': r'$exception',
        'properties': {
          'http_status': _message,
          r'$exception_list': [
            {'type': 'DioException', 'value': _message},
          ],
        },
      }.jsify())! as JSObject;

      final entry = (((out.dartify()! as Map)['properties']!
              as Map)[r'$exception_list']! as List)
          .single as Map;
      expect(entry['type'], 'DioException');
      expect(entry['value'], 'DioException');
    });
  });
}
