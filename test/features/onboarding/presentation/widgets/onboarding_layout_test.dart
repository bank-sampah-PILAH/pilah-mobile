import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_layout.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))),
    );

void main() {
  group('OnboardingFormField', () {
    testWidgets('puts a required label above the field', (tester) async {
      await _pump(
        tester,
        const OnboardingFormField(
          label: 'NAMA LENGKAP',
          child: TextField(key: Key('field')),
        ),
      );

      expect(
        find.textContaining('NAMA LENGKAP', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('*', findRichText: true), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const Key('field'))).dy,
        greaterThan(
          tester
              .getBottomLeft(
                  find.textContaining('NAMA LENGKAP', findRichText: true))
              .dy,
        ),
      );
    });

    testWidgets('shows the description between label and field',
        (tester) async {
      await _pump(
        tester,
        const OnboardingFormField(
          label: 'BANK SAMPAH',
          description: 'Tempat Anda menabung',
          child: SizedBox(key: Key('field'), height: 10),
        ),
      );

      expect(find.text('Tempat Anda menabung'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Tempat Anda menabung')).dy,
        lessThan(tester.getTopLeft(find.byKey(const Key('field'))).dy),
      );
    });

    testWidgets('has no description line when none is given', (tester) async {
      await _pump(
        tester,
        const OnboardingFormField(label: 'X', child: SizedBox()),
      );

      expect(find.byType(Text), findsOneWidget);
    });

    testWidgets('drops the star when the field is not required',
        (tester) async {
      await _pump(
        tester,
        const OnboardingFormField(
          label: 'TANGGAL LAHIR',
          isRequired: false,
          child: TextField(key: Key('field')),
        ),
      );

      expect(
        find.textContaining('TANGGAL LAHIR', findRichText: true),
        findsOneWidget,
      );
      // The form's own line reads "Semua kolom bertanda * wajib diisi.", so a
      // star here would tell the user the opposite of the truth (PIL-478).
      expect(find.textContaining('*', findRichText: true), findsNothing);
    });

    testWidgets('tells a screen reader whether the field is required',
        (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        const Column(
          children: [
            OnboardingFormField(
              label: 'NAMA LENGKAP',
              child: TextField(key: Key('wajib')),
            ),
            OnboardingFormField(
              label: 'TANGGAL LAHIR',
              isRequired: false,
              child: TextField(key: Key('opsional')),
            ),
          ],
        ),
      );

      expect(
          find.bySemanticsLabel('NAMA LENGKAP, wajib diisi'), findsOneWidget);
      expect(find.bySemanticsLabel('TANGGAL LAHIR, opsional'), findsOneWidget);
      expect(find.bySemanticsLabel('TANGGAL LAHIR, wajib diisi'), findsNothing);
      handle.dispose();
    });
  });
}
