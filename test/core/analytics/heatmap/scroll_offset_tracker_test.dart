import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surfaces.dart';
import 'package:pilah_mobile/core/analytics/heatmap/scroll_offset_tracker.dart';

/// A screen as the app draws it: a fixed bar on top, a scrolling body under it.
Widget _screen(ScrollOffsetTracker tracker, Widget body) => MaterialApp(
      home: tracker.track(
        Scaffold(appBar: AppBar(title: const Text('bar')), body: body),
      ),
    );

Widget _list(ScrollController controller) => ListView.builder(
      controller: controller,
      itemCount: 60,
      itemExtent: 100,
      itemBuilder: (_, i) => Text('row $i'),
    );

void main() {
  testWidgets('a tap on a scrolled list reports how far the list is scrolled', (
    tester,
  ) async {
    final tracker = ScrollOffsetTracker();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_screen(tracker, _list(controller)));

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 300));

    expect(controller.offset, greaterThan(400));
    expect(tracker.tapOffset, controller.offset);
  });

  testWidgets('a tap on the fixed bar reports 0 even when the list is scrolled',
      (
    tester,
  ) async {
    final tracker = ScrollOffsetTracker();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_screen(tracker, _list(controller)));
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();

    await tester.tap(find.text('bar'));

    expect(controller.offset, greaterThan(400));
    expect(tracker.tapOffset, 0);
  });

  testWidgets('the live offset follows the main list while nothing is tapped', (
    tester,
  ) async {
    final tracker = ScrollOffsetTracker();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_screen(tracker, _list(controller)));
    expect(tracker.liveOffset, 0);

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(tracker.liveOffset, controller.offset);
  });

  testWidgets('a screen that is gone is forgotten once another list reports',
      (tester) async {
    final tracker = ScrollOffsetTracker();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    Widget screen(String name) => _screen(
          tracker,
          KeyedSubtree(key: ValueKey(name), child: _list(controller)),
        );
    await tester.pumpWidget(screen('first'));
    expect(tracker.trackedScrollables, 1);

    // The first screen is unmounted and the second one reports its list, with
    // nobody tapping or reading the offset in between.
    await tester.pumpWidget(screen('second'));

    expect(tracker.trackedScrollables, 1);
  });

  testWidgets('a tap on a scrolling column (not a list) reports its offset', (
    tester,
  ) async {
    final tracker = ScrollOffsetTracker();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _screen(
        tracker,
        SingleChildScrollView(
          controller: controller,
          child: Column(
            children: [
              for (var i = 0; i < 60; i++)
                SizedBox(
                    width: double.infinity, height: 100, child: Text('row $i'))
            ],
          ),
        ),
      ),
    );
    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 300));

    expect(controller.offset, greaterThan(400));
    expect(tracker.tapOffset, controller.offset);
    expect(tracker.liveOffset, controller.offset);
  });

  testWidgets(
      'a tap on a small list inside a scrolled page reports the inner offset', (
    tester,
  ) async {
    final tracker = ScrollOffsetTracker();
    final page = ScrollController();
    final inner = ScrollController();
    addTearDown(page.dispose);
    addTearDown(inner.dispose);
    await tester.pumpWidget(
      _screen(
        tracker,
        SingleChildScrollView(
          controller: page,
          child: Column(
            children: [
              SizedBox(
                height: 200,
                child: ListView.builder(
                  controller: inner,
                  itemCount: 40,
                  itemExtent: 50,
                  itemBuilder: (_, i) => Text('inner $i'),
                ),
              ),
              for (var i = 0; i < 30; i++)
                SizedBox(
                    width: double.infinity, height: 100, child: Text('row $i')),
            ],
          ),
        ),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 150));

    expect(inner.offset, greaterThan(100));
    expect(tracker.tapOffset, inner.offset);
    // The overlay follows the page, not the little list.
    expect(tracker.liveOffset, page.offset);
  });

  testWidgets(
      'a list that never scrolls itself does not claim a tap on a scrolled page',
      (tester) async {
    final tracker = ScrollOffsetTracker();
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(
      _screen(
        tracker,
        SingleChildScrollView(
          controller: page,
          child: Column(
            children: [
              // Like a grid of cards laid out inside the page: it is a
              // scrollable, but it has nothing to scroll.
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 5,
                itemBuilder: (_, i) => SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: Text('card $i'),
                ),
              ),
              for (var i = 0; i < 30; i++)
                SizedBox(
                  width: double.infinity,
                  height: 100,
                  child: Text('row $i'),
                ),
            ],
          ),
        ),
      ),
    );
    page.jumpTo(100);
    await tester.pump();
    await tester.tapAt(const Offset(200, 150));

    expect(tracker.tapOffset, 100);
    expect(tracker.liveOffset, 100);
  });

  testWidgets(
      'a screen kept alive behind the visible one does not claim the taps',
      (tester) async {
    final tracker = ScrollOffsetTracker();
    final hidden = ScrollController();
    final shown = ScrollController();
    addTearDown(hidden.dispose);
    addTearDown(shown.dispose);
    Widget page(ScrollController controller) => ListView.builder(
          controller: controller,
          itemCount: 60,
          itemExtent: 100,
          itemBuilder: (_, i) => Text('row $i'),
        );
    // Like the tabs of the app: the one that is not showing stays mounted, with
    // its animations switched off, in the same place as the one that is.
    await tester.pumpWidget(
      _screen(
        tracker,
        Stack(
          children: [
            Positioned.fill(
              child: Offstage(
                child: TickerMode(enabled: false, child: page(hidden)),
              ),
            ),
            Positioned.fill(child: page(shown)),
          ],
        ),
      ),
    );
    shown.jumpTo(300);
    await tester.pump();
    await tester.tapAt(const Offset(200, 300));

    expect(tracker.tapOffset, 300);
    expect(tracker.liveOffset, 300);
  });

  group('with a panel open over a scrolled page', () {
    late HeatmapSurfaces surfaces;
    late ScrollOffsetTracker tracker;
    late ScrollController page;
    setUp(() {
      surfaces = HeatmapSurfaces();
      tracker = ScrollOffsetTracker(surfaces: surfaces);
      page = ScrollController();
      addTearDown(page.dispose);
    });

    /// The page, with a panel drawn over its left part when [panel] is given.
    Widget screen(Widget? panel) => HeatmapSurfaceScope(
          surfaces: surfaces,
          child: _screen(
            tracker,
            Stack(children: [
              Positioned.fill(child: _list(page)),
              if (panel != null) panel,
            ]),
          ),
        );

    /// Like the side menu: it covers the page and has nothing to scroll.
    Widget drawer() => Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 200,
          child: HeatmapSurface(
            name: 'drawer',
            child: const ColoredBox(color: Colors.white),
          ),
        );

    testWidgets('a tap on the panel is not placed by the page behind it',
        (tester) async {
      await tester.pumpWidget(screen(null));
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(page.offset, greaterThan(400));

      await tester.pumpWidget(screen(drawer()));
      await tester.tapAt(const Offset(100, 300));

      expect(tracker.tapOffset, 0);
      expect(tracker.liveOffset, 0);
    });

    testWidgets('the page is the page again once the panel is gone',
        (tester) async {
      await tester.pumpWidget(screen(null));
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      await tester.pumpWidget(screen(drawer()));

      await tester.pumpWidget(screen(null));
      await tester.tapAt(const Offset(100, 300));

      expect(tracker.tapOffset, page.offset);
      expect(tracker.liveOffset, page.offset);
    });

    testWidgets('a list inside the panel still places the taps on it',
        (tester) async {
      final sheet = ScrollController();
      addTearDown(sheet.dispose);
      Widget sheetPanel() => Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 300,
            child: HeatmapSurface(
              name: 'sheet',
              child: ColoredBox(
                color: Colors.white,
                child: ListView.builder(
                  controller: sheet,
                  itemCount: 40,
                  itemExtent: 50,
                  itemBuilder: (_, i) => Text('item $i'),
                ),
              ),
            ),
          );
      await tester.pumpWidget(screen(null));
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();

      await tester.pumpWidget(screen(sheetPanel()));
      await tester.drag(find.text('item 3'), const Offset(0, -150));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(200, 450));

      expect(sheet.offset, greaterThan(100));
      expect(tracker.tapOffset, sheet.offset);
      expect(tracker.liveOffset, sheet.offset);
    });
  });
}
