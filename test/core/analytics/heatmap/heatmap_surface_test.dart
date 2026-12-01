import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surfaces.dart';

/// The app with the heatmap's bookkeeping around it, as `wrapApp` puts it.
Widget _app(HeatmapSurfaces surfaces, Widget child) => HeatmapSurfaceScope(
      surfaces: surfaces,
      child: Directionality(textDirection: TextDirection.ltr, child: child),
    );

/// A panel the way a helper opens it: a marker around whatever it shows.
Widget _panel(String name, {Widget child = const SizedBox()}) =>
    HeatmapSurface(key: ValueKey(name), name: name, child: child);

void main() {
  late HeatmapSurfaces surfaces;
  setUp(() => surfaces = HeatmapSurfaces());

  group('a panel that opens', () {
    testWidgets('is known while it is on screen, and not after',
        (tester) async {
      await tester.pumpWidget(_app(surfaces, _panel('drawer')));

      expect(surfaces.surface, 'drawer');

      await tester.pumpWidget(_app(surfaces, const SizedBox()));

      expect(surfaces.surface, isNull);
    });

    testWidgets('the newest one wins, and closing an older one leaves it',
        (tester) async {
      Widget both({bool older = true, bool newer = true}) => _app(
            surfaces,
            Stack(children: [
              if (older) _panel('sheet'),
              if (newer) _panel('confirm'),
            ]),
          );
      await tester.pumpWidget(both());
      expect(surfaces.surface, 'confirm');

      await tester.pumpWidget(both(older: false));
      expect(surfaces.surface, 'confirm');

      await tester.pumpWidget(both(older: true, newer: false));
      expect(surfaces.surface, 'sheet');
    });

    testWidgets('inside one that is already open, it does not open another',
        (tester) async {
      await tester.pumpWidget(
        _app(surfaces, _panel('sheet', child: _panel('dialog'))),
      );

      expect(surfaces.surface, 'sheet');
    });

    testWidgets('does nothing without the heatmap around the app',
        (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: _panel('drawer', child: const Text('shown')),
        ),
      );

      expect(find.text('shown'), findsOneWidget);
      expect(surfaces.surface, isNull);
    });

    testWidgets('a name that is not a plain label is refused', (tester) async {
      await tester.pumpWidget(_app(surfaces, _panel('Budi Santoso')));

      expect(tester.takeException(), isA<AssertionError>());
    });
  });

  group('a label', () {
    testWidgets('renames the panel it is in while it is there', (tester) async {
      Widget panel({required bool labelled}) => _app(
            surfaces,
            _panel(
              'sheet',
              child: labelled
                  ? const HeatmapSurfaceLabel(
                      name: 'detail-nasabah',
                      child: SizedBox(),
                    )
                  : const SizedBox(),
            ),
          );
      await tester.pumpWidget(panel(labelled: true));
      expect(surfaces.surface, 'detail-nasabah');

      await tester.pumpWidget(panel(labelled: false));
      expect(surfaces.surface, 'sheet');
    });

    testWidgets('a name that is not a plain label is refused', (tester) async {
      await tester.pumpWidget(
        _app(
          surfaces,
          _panel(
            'sheet',
            child: const HeatmapSurfaceLabel(
              name: 'Budi Santoso',
              child: SizedBox(),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isA<AssertionError>());
    });

    testWidgets('can be put on a widget with a short call', (tester) async {
      await tester.pumpWidget(
        _app(
          surfaces,
          _panel('sheet',
              child: const SizedBox().heatmapLabel('detail-nasabah')),
        ),
      );

      expect(surfaces.surface, 'detail-nasabah');
    });

    testWidgets('shown inside a page, not a panel, it does nothing',
        (tester) async {
      await tester.pumpWidget(
        _app(
          surfaces,
          const HeatmapSurfaceLabel(
              name: 'detail-nasabah', child: Text('page')),
        ),
      );

      expect(find.text('page'), findsOneWidget);
      expect(surfaces.surface, isNull);
    });

    testWidgets('does not name a panel that opened after it', (tester) async {
      // A detail pane in a page, then a dialog opened over the page.
      await tester.pumpWidget(
        _app(
          surfaces,
          Stack(children: [
            const HeatmapSurfaceLabel(
                name: 'detail-nasabah', child: SizedBox()),
            _panel('confirm'),
          ]),
        ),
      );

      expect(surfaces.surface, 'confirm');
    });

    testWidgets('without the heatmap around the app, it shows its child',
        (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: HeatmapSurfaceLabel(name: 'detail-nasabah', child: Text('x')),
        ),
      );

      expect(find.text('x'), findsOneWidget);
    });
  });

  group('listeners', () {
    testWidgets('hear about each change of the panel in front, and only that',
        (tester) async {
      final heard = <String?>[];
      surfaces.addListener(() => heard.add(surfaces.surface));

      await tester
          .pumpWidget(_app(surfaces, Stack(children: [_panel('sheet')])));
      await tester.pumpWidget(
        _app(surfaces, Stack(children: [_panel('sheet'), _panel('confirm')])),
      );
      await tester.pumpWidget(_app(surfaces, const SizedBox()));

      expect(heard, containsAllInOrder(<String?>['sheet', 'confirm', null]));
      // A panel closing under the one in front changes nothing to look at.
      for (var i = 1; i < heard.length; i++) {
        expect(heard[i], isNot(heard[i - 1]), reason: '$heard');
      }
    });

    testWidgets('can be taken away again', (tester) async {
      final heard = <String?>[];
      void listener() => heard.add(surfaces.surface);
      surfaces.addListener(listener);
      surfaces.removeListener(listener);

      await tester.pumpWidget(_app(surfaces, _panel('sheet')));

      expect(heard, isEmpty);
    });
  });

  group('what is inside the panel in front', () {
    testWidgets('a widget under it is, a widget beside it is not',
        (tester) async {
      late BuildContext inside;
      late BuildContext beside;
      await tester.pumpWidget(
        _app(
          surfaces,
          Stack(children: [
            Builder(builder: (context) {
              beside = context;
              return const SizedBox();
            }),
            _panel(
              'drawer',
              child: Builder(builder: (context) {
                inside = context;
                return const SizedBox();
              }),
            ),
          ]),
        ),
      );

      expect(surfaces.isInsideFront(inside), isTrue);
      expect(surfaces.isInsideFront(beside), isFalse);
    });

    testWidgets('with no panel open, nothing is', (tester) async {
      late BuildContext page;
      await tester.pumpWidget(
        _app(
          surfaces,
          Builder(builder: (context) {
            page = context;
            return const SizedBox();
          }),
        ),
      );

      expect(surfaces.isInsideFront(page), isFalse);
    });
  });
}
