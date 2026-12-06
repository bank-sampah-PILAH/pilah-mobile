import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/core/client/network_exception.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/riwayat/presentation/pages/nasabah_pdf_preview_button.dart';
import 'package:pilah_mobile/features/riwayat/presentation/pages/nasabah_pdf_preview_page.dart';
import 'package:pilah_mobile/features/statement/domain/model/statement_export.dart';
import 'package:pilah_mobile/features/statement/domain/use_cases/statement_use_cases.dart';
import 'package:pilah_mobile/features/statement/presentation/providers/statement_export_provider.dart';

import '../../../support/fake_analytics_client.dart';
import '../../../support/platform_fakes.dart';
import '../../../support/pump_app.dart';

class _UseCases extends Mock implements StatementUseCases {}

void main() {
  late _UseCases useCases;
  late StatementExportNotifier notifier;
  late FakeAnalyticsClient analytics;

  setUp(() {
    analytics = FakeAnalyticsClient();
    useCases = _UseCases();
    notifier = StatementExportNotifier(useCases);
  });

  Future<void> pumpButton(WidgetTester tester, {Widget? viewer}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        statementExportProvider.overrideWith(() => notifier),
        analyticsClientProvider.overrideWithValue(analytics),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: NasabahPdfPreviewButton(
                membershipId: 'member-b', previewViewer: viewer),
          ),
        ),
      ),
    ));
  }

  const export = StatementExport(
      bytes: [0x25, 0x50, 0x44, 0x46], filename: 'Riwayat_Aktivitas.pdf');

  testWidgets('a successful export pushes the in-app preview page',
      (tester) async {
    when(() => useCases.exportPdf('member-b'))
        .thenAnswer((_) async => const Right(export));
    await pumpButton(tester);

    await tester.tap(find.byType(NasabahPdfPreviewButton));
    await tester.pumpAndSettle();

    expect(find.byType(NasabahPdfPreviewPage), findsOneWidget);
    expect(find.text('Riwayat_Aktivitas.pdf'), findsOneWidget);
    // That the report was prepared, never what is in it or what it is named.
    expect(analytics.events.single.name, 'riwayat_diekspor');
    expect(analytics.events.single.properties,
        {'format': 'pdf', 'berhasil': true});
  });

  testWidgets('saving from the preview is noted', (tester) async {
    installFakePathProvider(downloads: 'Downloads', temporary: 'tmp');
    installFakeSharePlatform();
    when(() => useCases.exportPdf('member-b'))
        .thenAnswer((_) async => const Right(export));
    await pumpButton(tester, viewer: const Text('fake viewer'));
    await tester.tap(find.byType(NasabahPdfPreviewButton));
    await tester.pumpAndSettle();
    analytics.events.clear();

    await tester.tap(find.byTooltip('Unduh'));
    await pumpUntilFound(tester, find.textContaining('tersimpan di folder'));

    expect(analytics.events.single.name, 'laporan_diunduh');
    expect(analytics.events.single.properties, {'format': 'pdf'});
    await settleToasts(tester);
  });

  testWidgets(
      'a failed export keeps the app on the screen with an error '
      'toast, and pushes no preview', (tester) async {
    // A real delay, not an instantly-resolved future: the loading route must
    // finish its entrance animation before dismiss pops it, or the pop lands
    // mid-push (the navigator lock race the button itself works around).
    when(() => useCases.exportPdf('member-b')).thenAnswer((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      return Left(NetworkException(message: 'kesalahan server'));
    });
    await pumpButton(tester);

    await tester.tap(find.byType(NasabahPdfPreviewButton));
    await pumpUntilFound(tester, find.textContaining('kesalahan server'));

    expect(find.byType(NasabahPdfPreviewPage), findsNothing);
    expect(analytics.events.single.properties,
        {'format': 'pdf', 'berhasil': false});
    expect(find.text('Gagal'), findsOneWidget);
    expect(find.textContaining('kesalahan server'), findsOneWidget);

    await settleToasts(tester);
  });
}
