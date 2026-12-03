import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/errors/server_error_naming.dart';

void main() {
  group('serverErrorNaming', () {
    test('files an answer of 500 as a server error with the status in it', () {
      final naming = serverErrorNaming(500)!;

      expect(naming.type, 'ServerError 500');
      expect(naming.value, 'HTTP 500');
    });

    test('keeps the status, so a proxy answering 503 is told from a bug', () {
      expect(serverErrorNaming(502)!.type, 'ServerError 502');
      expect(serverErrorNaming(503)!.value, 'HTTP 503');
      expect(serverErrorNaming(599)!.type, 'ServerError 599');
    });

    test('accepts the status as the number it becomes in the browser', () {
      expect(serverErrorNaming(500.0)!.type, 'ServerError 500');
    });

    test('leaves everything that is not a server answer alone', () {
      expect(serverErrorNaming(499), isNull);
      expect(serverErrorNaming(404), isNull);
      expect(serverErrorNaming(600), isNull);
      expect(serverErrorNaming(500.5), isNull);
      expect(serverErrorNaming(null), isNull);
    });

    test('gives no name, without throwing, for a number that is not finite',
        () {
      // A before_send hook must never throw, whatever it is handed.
      expect(serverErrorNaming(double.nan), isNull);
      expect(serverErrorNaming(double.infinity), isNull);
      expect(serverErrorNaming(double.negativeInfinity), isNull);
    });

    test('never builds a name from something that is not a number', () {
      // The status is the only thing that ends up in the name, so a text in
      // its place (a name, an amount) must not.
      expect(serverErrorNaming('500'), isNull);
      expect(serverErrorNaming('Budi Santoso'), isNull);
      expect(serverErrorNaming(<String, Object>{'status': 500}), isNull);
    });
  });
}
