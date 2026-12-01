import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface_url.dart';

void main() {
  const origin = 'https://app.example.com';

  group('putting the open surface in the address', () {
    test('adds it to an address without a query', () {
      expect(
        withHeatmapSurface('$origin/#/dashboard', 'drawer'),
        '$origin/#/dashboard?surface=drawer',
      );
    });

    test('keeps the other parts of the query', () {
      expect(
        withHeatmapSurface('$origin/#/dashboard?periode=7', 'drawer'),
        '$origin/#/dashboard?periode=7&surface=drawer',
      );
    });

    test('replaces a surface that is already there', () {
      expect(
        withHeatmapSurface('$origin/#/dashboard?surface=sheet', 'drawer'),
        '$origin/#/dashboard?surface=drawer',
      );
    });

    test('takes the surface out again, wherever it sits in the query', () {
      expect(
        withHeatmapSurface('$origin/#/dashboard?surface=drawer', null),
        '$origin/#/dashboard',
      );
      expect(
        withHeatmapSurface(
          '$origin/#/dashboard?periode=7&surface=drawer',
          null,
        ),
        '$origin/#/dashboard?periode=7',
      );
      expect(
        withHeatmapSurface(
          '$origin/#/dashboard?surface=drawer&periode=7',
          null,
        ),
        '$origin/#/dashboard?periode=7',
      );
    });

    test('leaves an address that has no route in its hash as it is', () {
      expect(withHeatmapSurface('$origin/dashboard', 'drawer'),
          '$origin/dashboard');
      expect(withHeatmapSurface('$origin/', 'drawer'), '$origin/');
      expect(withHeatmapSurface('$origin/#', 'drawer'), '$origin/#');
    });

    test('a name that is not a plain label is treated as no surface', () {
      expect(
        withHeatmapSurface('$origin/#/dashboard', 'Budi Santoso'),
        '$origin/#/dashboard',
      );
      expect(
        withHeatmapSurface('$origin/#/dashboard?surface=drawer', 'a_b'),
        '$origin/#/dashboard',
      );
    });
  });

  group('reading the surface out of an address', () {
    test('finds a plain label', () {
      expect(
        heatmapSurfaceOf('$origin/#/dashboard?surface=detail-nasabah'),
        'detail-nasabah',
      );
      expect(
        heatmapSurfaceOf('$origin/#/dashboard?periode=7&surface=drawer'),
        'drawer',
      );
    });

    test('finds nothing when there is none', () {
      expect(heatmapSurfaceOf('$origin/#/dashboard'), isNull);
      expect(heatmapSurfaceOf('$origin/#/dashboard?periode=7'), isNull);
      expect(heatmapSurfaceOf('$origin/dashboard?surface=drawer'), isNull);
    });

    test('ignores anything that is not a plain label', () {
      expect(heatmapSurfaceOf('$origin/#/dashboard?surface=Budi%20S'), isNull);
      expect(heatmapSurfaceOf('$origin/#/dashboard?surface=a_b'), isNull);
      expect(heatmapSurfaceOf('$origin/#/dashboard?surface='), isNull);
    });
  });

  test('which names are plain labels', () {
    for (final ok in ['drawer', 'detail-nasabah', 'pilih-jenis-sampah']) {
      expect(isHeatmapSurfaceName(ok), isTrue, reason: ok);
    }
    for (final bad in [
      '',
      'Drawer',
      'a_b',
      '-a',
      'a-',
      'a--b',
      'a b',
      'a/b',
      // A digit is how a copy or a state gets into a name: `detail-2`.
      'a1',
      'detail-2',
    ]) {
      expect(isHeatmapSurfaceName(bad), isFalse, reason: bad);
    }
  });
}
