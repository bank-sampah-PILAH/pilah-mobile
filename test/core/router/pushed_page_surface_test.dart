import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surfaces.dart';
import 'package:pilah_mobile/core/router/pushed_page_surface.dart';

/// go_router keeps the address of the page underneath when a page is pushed, so
/// a heatmap would file the pushed page's taps under the page behind it. A page
/// that was pushed is therefore marked as a panel; the same page reached by
/// `go` has an address of its own and is just a page.
void main() {
  late HeatmapSurfaces surfaces;
  late GoRouter router;

  setUp(() {
    surfaces = HeatmapSurfaces();
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/page'),
              child: const Text('open'),
            ),
          ),
        ),
        GoRoute(
          path: '/page',
          builder: (_, __) => const PushedPageSurface(
            route: '/page',
            name: 'a-page',
            child: Scaffold(body: Text('the page')),
          ),
        ),
      ],
    );
  });

  Widget app() => HeatmapSurfaceScope(
        surfaces: surfaces,
        child: MaterialApp.router(routerConfig: router),
      );

  testWidgets('a page opened with push is a panel while it is there', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    expect(surfaces.surface, isNull);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('the page'), findsOneWidget);
    expect(surfaces.surface, 'a-page');

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('the page'), findsNothing);
    expect(surfaces.surface, isNull);
  });

  testWidgets('the same page reached with go is the page itself', (
    tester,
  ) async {
    await tester.pumpWidget(app());

    router.go('/page');
    await tester.pumpAndSettle();

    expect(find.text('the page'), findsOneWidget);
    expect(surfaces.surface, isNull);
  });

  testWidgets('without a router around it, it only shows its page', (
    tester,
  ) async {
    await tester.pumpWidget(
      HeatmapSurfaceScope(
        surfaces: surfaces,
        child: const MaterialApp(
          home: PushedPageSurface(
            route: '/page',
            name: 'a-page',
            child: Text('the page'),
          ),
        ),
      ),
    );

    expect(find.text('the page'), findsOneWidget);
    expect(surfaces.surface, isNull);
  });

  testWidgets('the short call marks a page the same way', (tester) async {
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => TextButton(
            onPressed: () => context.push('/page'),
            child: const Text('open'),
          ),
        ),
        GoRoute(
          path: '/page',
          builder: (_, __) => const Scaffold(body: Text('the page'))
              .heatmapPushed('a-page', route: '/page'),
        ),
      ],
    );
    await tester.pumpWidget(app());

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(surfaces.surface, 'a-page');
  });
}
