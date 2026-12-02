import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surfaces.dart';
import 'package:pilah_mobile/core/bases/widgets/app_confirm_dialog.dart';
import 'package:pilah_mobile/design/layout/adaptive_surface.dart';
import 'package:pilah_mobile/design/layout/picker_presentation.dart';
import 'package:pilah_mobile/design/layout/side_sheet_presentation.dart';
import 'package:pilah_mobile/design/theme/app_theme.dart';
import 'package:pilah_mobile/design/widgets/app_dialog.dart';
import 'package:pilah_mobile/design/widgets/app_media_dialog.dart';

/// The panels the app opens through its shared helpers say that they are open
/// by themselves, so a screen that opens one never has to.
void main() {
  const phone = Size(390, 844);
  const desktop = Size(1200, 800);

  late HeatmapSurfaces surfaces;
  setUp(() => surfaces = HeatmapSurfaces());

  /// Opens a panel with [open] in a window of [size], and leaves it open.
  Future<void> openPanel(
    WidgetTester tester,
    Size size,
    void Function(BuildContext context) open,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      HeatmapSurfaceScope(
        surfaces: surfaces,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => open(context),
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      ),
    );
    expect(surfaces.surface, isNull);
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
  }

  for (final (label, size) in [('phone', phone), ('desktop', desktop)]) {
    group('on a $label', () {
      testWidgets('a sheet or form is a "sheet"', (tester) async {
        await openPanel(
          tester,
          size,
          (context) => showAdaptiveSurface<void>(
            context,
            builder: (_) => const SizedBox(height: 40, child: Text('isi')),
          ),
        );

        expect(surfaces.surface, 'sheet');
      });

      testWidgets('a picker is a "picker"', (tester) async {
        await openPanel(
          tester,
          size,
          (context) => showAdaptivePicker<void>(
            context: context,
            builder: (_, __) => const Text('isi'),
          ),
        );

        expect(surfaces.surface, 'picker');
      });

      testWidgets('a confirmation is a "confirmation"', (tester) async {
        await openPanel(
          tester,
          size,
          (context) => showAdaptiveConfirmation<void>(
            context: context,
            builder: (_, __) => const Text('isi'),
          ),
        );

        expect(surfaces.surface, 'confirmation');
      });
    });
  }

  testWidgets('a panel is gone from the record once it is closed',
      (tester) async {
    await openPanel(
      tester,
      phone,
      (context) => showAdaptiveSurface<void>(
        context,
        builder: (_) => const SizedBox(height: 40, child: Text('isi')),
      ),
    );
    expect(surfaces.surface, 'sheet');

    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();

    expect(find.text('isi'), findsNothing);
    expect(surfaces.surface, isNull);
  });

  testWidgets('a side sheet is a "side-sheet" while it is a route', (
    tester,
  ) async {
    tester.view.physicalSize = desktop;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Widget app({required bool sheet}) => HeatmapSurfaceScope(
          surfaces: surfaces,
          child: MaterialApp(
            home: Navigator(
              pages: [
                const MaterialPage<void>(
                  key: ValueKey('page'),
                  child: Text('halaman'),
                ),
                if (sheet)
                  const SideSheetPage<void>(
                    key: ValueKey('sheet'),
                    child: Text('panel'),
                  ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
        );

    await tester.pumpWidget(app(sheet: false));
    expect(surfaces.surface, isNull);

    await tester.pumpWidget(app(sheet: true));
    await tester.pumpAndSettle();
    expect(find.text('panel'), findsOneWidget);
    expect(surfaces.surface, 'side-sheet');

    await tester.pumpWidget(app(sheet: false));
    await tester.pumpAndSettle();
    expect(surfaces.surface, isNull);
  });

  testWidgets('a yes or no question is a "confirm"', (tester) async {
    await openPanel(
      tester,
      phone,
      (context) => showAppConfirmDialog(
        context,
        title: 'Keluar dari akun?',
        message: 'Anda perlu masuk kembali.',
        confirmLabel: 'Ya, Keluar',
      ),
    );

    // AppDialog is a "dialog" of its own; the one that opened it is in front.
    expect(surfaces.surface, 'confirm');
  });

  testWidgets('a dialog from the design kit is a "dialog"', (tester) async {
    await openPanel(
      tester,
      phone,
      (context) => showDialog<void>(
        context: context,
        builder: (_) => AppDialog(
          title: 'Judul',
          message: 'Pesan',
          confirmLabel: 'Ya',
          onConfirm: () {},
          onCancel: () {},
        ),
      ),
    );

    expect(surfaces.surface, 'dialog');
  });

  testWidgets('a dialog about a person or an item is a "dialog"',
      (tester) async {
    await openPanel(
      tester,
      phone,
      (context) => showDialog<void>(
        context: context,
        builder: (_) => AppIconDialog(
          icon: Icons.warning,
          tone: AppDialogTone.values.first,
          title: 'Judul',
          message: const [TextSpan(text: 'Pesan')],
          confirmLabel: 'Ya',
          onConfirm: () {},
          onCancel: () {},
        ),
      ),
    );

    expect(surfaces.surface, 'dialog');
  });

  testWidgets('a photo or document preview is a "media"', (tester) async {
    await openPanel(
      tester,
      phone,
      (context) => showAppMediaDialog(context, child: const Text('foto')),
    );

    expect(surfaces.surface, 'media');
  });
}
