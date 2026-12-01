import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface_url.dart';

import '../support/design_ratchet.dart';

/// The names a heatmap gives to panels (`drawer`, `detail-nasabah`) are stored
/// in PostHog and are part of the address a tap is filed under. Renaming one
/// splits its history, and a name that held data would send that data. So every
/// name is a plain lowercase label, and a label names one widget only: two
/// widgets with the same label would pour their taps into one heatmap.
///
/// A panel is *opened* by `HeatmapSurface` or `heatmapPanel(...)`, which are the
/// generic names (`sheet`, `dialog`) and may repeat. It is *labelled* by
/// `HeatmapSurfaceLabel` or `.heatmapLabel(...)`, which are the exact names. A
/// page opened with push is marked by `PushedPageSurface` or
/// `.heatmapPushed(...)`, and each such page has a name of its own.
final _openers = RegExp(
  r"(?:HeatmapSurface\((?:[^()]*?)name:\s*|heatmapPanel\(\s*)'([^']*)'",
);
final _pushedPages = RegExp(
  r"(?:PushedPageSurface\((?:[^()]*?)name:\s*|\.heatmapPushed\(\s*)'([^']*)'",
);
final _labels = RegExp(
  r"(?:HeatmapSurfaceLabel\((?:[^()]*?)name:\s*|\.heatmapLabel\(\s*)'([^']*)'",
);

/// A page shown with `Navigator.push` is not in the router, so its address is
/// the page behind it and its taps would be filed there. Its route names its
/// builder with `heatmapPanel(...)`, one for each route.
final _customRoute = RegExp(
  r'(?:Material|Cupertino)PageRoute\b|PageRouteBuilder\b',
);
final _namedBuilder = RegExp(r'builder:\s*heatmapPanel\(');

List<String> _namesIn(RegExp pattern) {
  final found = <String>[];
  for (final source in designSources()) {
    // The mechanism writes about its own names in its comments.
    if (source.relativePath.startsWith('core/analytics/heatmap/')) continue;
    if (source.isGenerated) continue;
    for (final match in pattern.allMatches(source.read())) {
      found.add('${match.group(1)}  (${source.path})');
    }
  }
  return found;
}

String _nameOf(String found) => found.split('  (').first;

void main() {
  test('the patterns find the four ways of writing a name', () {
    expect(
      _openers.allMatches("HeatmapSurface(name: 'drawer', child: x)").length,
      1,
    );
    expect(
      _openers
          .allMatches("HeatmapSurface(key: k, name: 'a-b', child: x)")
          .length,
      1,
    );
    expect(_openers.allMatches("heatmapPanel('sheet', builder)").length, 1);
    expect(
      _labels
          .allMatches("HeatmapSurfaceLabel(name: 'detail-nasabah', child: x)")
          .length,
      1,
    );
    expect(_labels.allMatches("Foo().heatmapLabel('edit-nasabah')").length, 1);
    expect(_labels.allMatches('Foo().heatmapLabel(name)').length, 0);
    expect(
      _pushedPages
          .allMatches("PushedPageSurface(route: r, name: 'profil', child: x)")
          .length,
      1,
    );
    expect(
      _pushedPages
          .allMatches("Foo().heatmapPushed('profil', route: Foo.route)")
          .length,
      1,
    );
  });

  test('every name is a plain lowercase label', () {
    final bad = [
      for (final found in [
        ..._namesIn(_openers),
        ..._namesIn(_labels),
        ..._namesIn(_pushedPages),
      ])
        if (!isHeatmapSurfaceName(_nameOf(found))) found,
    ];

    expect(bad, isEmpty, reason: 'names must look like "detail-nasabah"');
  });

  test('each label names one widget', () {
    final seen = <String, List<String>>{};
    for (final found in _namesIn(_labels)) {
      seen.putIfAbsent(_nameOf(found), () => []).add(found);
    }
    final repeated = [
      for (final entry in seen.entries)
        if (entry.value.length > 1) '${entry.key}: ${entry.value.join(', ')}',
    ];

    expect(repeated, isEmpty);
  });

  test('a label is never also the generic name of an opener', () {
    final openers = _namesIn(_openers).map(_nameOf).toSet();
    final clash = _namesIn(_labels).where((f) => openers.contains(_nameOf(f)));

    expect(clash, isEmpty);
  });

  test('each page opened with push has a name of its own', () {
    final seen = <String, List<String>>{};
    for (final found in _namesIn(_pushedPages)) {
      seen.putIfAbsent(_nameOf(found), () => []).add(found);
    }
    final repeated = [
      for (final entry in seen.entries)
        if (entry.value.length > 1) '${entry.key}: ${entry.value.join(', ')}',
    ];
    final taken = {
      ..._namesIn(_openers).map(_nameOf),
      ..._namesIn(_labels).map(_nameOf),
    };
    final clash = seen.keys.where(taken.contains);

    expect(repeated, isEmpty);
    expect(clash, isEmpty);
  });

  test('the patterns find a custom page route and a builder that names it', () {
    expect(
        _customRoute.hasMatch('MaterialPageRoute<void>(builder: x)'), isTrue);
    expect(_customRoute.hasMatch('PageRouteBuilder(pageBuilder: x)'), isTrue);
    expect(_customRoute.hasMatch('MaterialPage(child: x)'), isFalse);
    expect(
      _namedBuilder.hasMatch("builder: heatmapPanel('pilih-titik-peta', f)"),
      isTrue,
    );
    expect(_namedBuilder.hasMatch('builder: (_) => Foo()'), isFalse);
  });

  test('every page pushed with a custom route is named as a panel', () {
    final unnamed = <String>[];
    for (final source in designSources()) {
      if (source.inDesignKit || source.isGenerated) continue;
      final text = source.read();
      final routes = _customRoute.allMatches(text).length;
      final named = _namedBuilder.allMatches(text).length;
      if (routes > named) {
        unnamed.add('${source.path}: $routes route(s), $named named');
      }
    }

    expect(unnamed, isEmpty, reason: 'use builder: heatmapPanel(name, ...)');
  });
}
