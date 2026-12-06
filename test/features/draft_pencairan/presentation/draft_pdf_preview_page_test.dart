import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/design/layout/layout_breakpoint.dart';
import 'package:pilah_mobile/features/draft_pencairan/domain/model/draft_pencairan.dart';
import 'package:pilah_mobile/features/draft_pencairan/presentation/pages/draft_pdf_preview_page.dart';

import '../../../support/platform_fakes.dart';
import '../../../support/pump_app.dart';

void main() {
  final file = DraftExport(
    bytes: Uint8List.fromList([1, 2, 3, 4]),
    filename: 'draft-pencairan.pdf',
  );

  setUp(() {
    DraftPdfPreviewPage.viewBuilder =
        (_, bytes) => Center(child: Text('halaman pdf ${bytes.length} byte'));
    addTearDown(() => DraftPdfPreviewPage.viewBuilder = null);
  });

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
        MaterialApp(home: DraftPdfPreviewPage(file: file)),
      );

  // Disk writes complete in real time, while toast animations run on the
  // test clock. Wait for the actual message instead of guessing how quickly
  // the filesystem will finish under a loaded test runner.
  Future<void> waitForToast(WidgetTester tester, Finder message) async {
    for (var i = 0; i < 100 && message.evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(message, findsOneWidget);
    await pumpToast(tester);
  }

  testWidgets('shows the generated PDF under a Pratinjau PDF header',
      (tester) async {
    await pump(tester);

    expect(find.text('Pratinjau PDF'), findsOneWidget);
    expect(find.byKey(const Key('kembali')), findsOneWidget);
    expect(find.text('halaman pdf 4 byte'), findsOneWidget);
  });

  testWidgets('has Bagikan and Unduh side by side, with icons', (tester) async {
    await pump(tester);

    final bagikan = tester.getCenter(find.byKey(const Key('bagikan')));
    final unduh = tester.getCenter(find.byKey(const Key('unduh')));
    expect(bagikan.dy, unduh.dy);
    expect(bagikan.dx, lessThan(unduh.dx));
    expect(find.byIcon(Icons.share_outlined), findsOneWidget);
    expect(find.byIcon(Icons.download_outlined), findsOneWidget);
  });

  testWidgets('on a desktop window the buttons stay under the page',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester);

    const kolom = LayoutBreakpoint.formMaxWidth;
    expect(tester.getTopLeft(find.byKey(const Key('bagikan'))).dx,
        greaterThanOrEqualTo(720 - kolom / 2));
    expect(tester.getTopRight(find.byKey(const Key('unduh'))).dx,
        lessThanOrEqualTo(720 + kolom / 2));
  });

  testWidgets('Unduh saves the file and says where it went', (tester) async {
    final paths = installFakePathProvider(downloads: 'Download');
    await pump(tester);

    await tester.runAsync(() => tester.tap(find.byKey(const Key('unduh'))));
    await waitForToast(tester, find.textContaining('Berkas disimpan'));

    expect(File('${paths.downloads}/draft-pencairan.pdf').existsSync(), isTrue);
    expect(find.textContaining('Berkas disimpan'), findsOneWidget);
    // Let the toast's timers run out.
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Bagikan hands the PDF to the share sheet', (tester) async {
    final share = installFakeSharePlatform();
    await pump(tester);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('bagikan')));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });

    expect(share.shared, hasLength(1));
    expect(share.shared.single.fileNameOverrides, ['draft-pencairan.pdf']);
  });

  testWidgets('Unduh says so when the file cannot be saved', (tester) async {
    // The documents path is a file, so no folder will take the PDF.
    final paths = installFakePathProvider();
    File(paths.documents).createSync(recursive: true);
    await pump(tester);

    await tester.runAsync(() => tester.tap(find.byKey(const Key('unduh'))));
    await waitForToast(tester, find.text('Gagal Menyimpan'));

    expect(find.text('Gagal Menyimpan'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the toast after saving can share the saved file',
      (tester) async {
    final paths = installFakePathProvider(downloads: 'Download');
    final share = installFakeSharePlatform();
    await pump(tester);
    await tester.runAsync(() => tester.tap(find.byKey(const Key('unduh'))));
    await waitForToast(tester, find.textContaining('Berkas disimpan'));

    await tester.runAsync(() async {
      await tester.tap(find.text('Bagikan').last);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });

    expect(share.shared, hasLength(1));
    expect(share.shared.single.files!.single.path,
        '${paths.downloads}/draft-pencairan.pdf');
    await tester.pump(const Duration(seconds: 10));
  });
}
