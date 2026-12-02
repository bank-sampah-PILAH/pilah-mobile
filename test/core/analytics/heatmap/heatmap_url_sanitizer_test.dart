import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_url_sanitizer.dart';

void main() {
  const origin = 'https://app.example.com';
  final sanitizer = HeatmapUrlSanitizer(const [
    '/dashboard',
    '/nasabah',
    '/nasabah/new',
    '/nasabah/:id',
    '/nasabah/:id/transaksi/:transaksiId',
  ]);

  test('an id in the address is replaced by its route pattern', () {
    expect(
      sanitizer.sanitize('$origin/#/nasabah/8f14e45f-ceea-467f'),
      '$origin/#/nasabah/:id',
    );
  });

  test('a fixed route keeps its name and loses its query', () {
    expect(
      sanitizer.sanitize('$origin/#/dashboard?periode=7&q=budi'),
      '$origin/#/dashboard',
    );
  });

  test('a route that is not in the app is dropped, not sent as it is', () {
    expect(sanitizer.sanitize('$origin/#/rahasia/budi-santoso'), isNull);
    expect(sanitizer.sanitize('$origin/#/nasabah/1/lain'), isNull);
  });

  test('a fixed route beats a pattern with a value in its place', () {
    final reversed =
        HeatmapUrlSanitizer(const ['/nasabah/:id', '/nasabah/new']);

    expect(reversed.sanitize('$origin/#/nasabah/new'), '$origin/#/nasabah/new');
  });

  group('where the app is served', () {
    test(
        'a deploy under a sub-path keeps its path, so the address still matches',
        () {
      expect(
        sanitizer.sanitize('$origin/pilah/#/nasabah/12'),
        '$origin/pilah/#/nasabah/:id',
      );
    });

    test('a query before the hash is dropped, the path before it is not', () {
      expect(
        sanitizer.sanitize('$origin/?notification=1#/dashboard'),
        '$origin/#/dashboard',
      );
      expect(
        sanitizer.sanitize('$origin/pilah/index.html?x=1#/dashboard'),
        '$origin/pilah/index.html#/dashboard',
      );
    });
  });

  test('an address with nothing between the origin and the hash is the root',
      () {
    expect(sanitizer.sanitize('$origin#/dashboard'), '$origin/#/dashboard');
  });

  group('an open panel (surface) in the address', () {
    test('is kept, so its taps are filed apart from the screen behind it', () {
      expect(
        sanitizer.sanitize('$origin/#/dashboard?surface=drawer'),
        '$origin/#/dashboard?surface=drawer',
      );
    });

    test('is kept while the rest of the query is dropped', () {
      expect(
        sanitizer.sanitize('$origin/#/dashboard?periode=7&surface=sheet'),
        '$origin/#/dashboard?surface=sheet',
      );
    });

    test('goes after the pattern of a screen with an id', () {
      expect(
        sanitizer.sanitize('$origin/#/nasabah/12?surface=detail-nasabah'),
        '$origin/#/nasabah/:id?surface=detail-nasabah',
      );
    });

    test('is dropped when it is not a plain label, the screen is kept', () {
      expect(
        sanitizer.sanitize('$origin/#/dashboard?surface=Budi%20Santoso'),
        '$origin/#/dashboard',
      );
    });

    test('does not make an unknown route known', () {
      expect(sanitizer.sanitize('$origin/#/rahasia/x?surface=drawer'), isNull);
    });
  });

  test('every value of a longer route is replaced', () {
    expect(
      sanitizer.sanitize('$origin/#/nasabah/12/transaksi/99'),
      '$origin/#/nasabah/:id/transaksi/:transaksiId',
    );
  });
}
