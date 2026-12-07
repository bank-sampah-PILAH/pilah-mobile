import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/transaksi/presentation/widgets/setoran_konfirmasi_simpan.dart';

import '../../../../support/pump_app.dart';

void main() {
  /// Opens the confirmation over a bare page. The answer it settles on is
  /// appended to the returned list, which stays empty while the question is
  /// still on screen.
  Future<List<bool>> ask(WidgetTester tester, {required Size window}) async {
    final answers = <bool>[];
    await pumpRouted(
      tester,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () async => answers.add(
              await showSetoranKonfirmasiSimpan(
                context,
                namaNasabah: 'Budi Santoso',
                jumlahItem: 2,
                totalBeratKg: 3.5,
                subtotal: 7000,
              ),
            ),
            child: const Text('buka'),
          ),
        ),
      ),
      size: window,
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    expect(answers, isEmpty, reason: 'the question is still unanswered');
    return answers;
  }

  // A bottom sheet on a phone and a centred dialog on a wide window, through
  // showAdaptiveConfirmation. The question has to read and answer the same in
  // both, so every case runs at both widths.
  for (final window in const [Size(390, 844), Size(1440, 900)]) {
    group('pada lebar ${window.width.toInt()}', () {
      testWidgets('menyebut nasabah, jumlah item, berat dan subtotal',
          (tester) async {
        await ask(tester, window: window);

        expect(find.text('Simpan setoran ini?'), findsOneWidget);
        expect(find.text('Budi Santoso'), findsOneWidget);
        expect(find.text('2 item'), findsOneWidget);
        expect(find.text('3,5 kg'), findsOneWidget,
            reason: 'berat berkoma lewat WeightFormatter, dengan satuannya');
        expect(find.text('Rp 7.000'), findsOneWidget,
            reason: 'rupiah bertitik ribuan lewat CurrencyFormatter');
        // Angkanya dihitung di klien; yang masuk ke saldo adalah totalNilai
        // dari server. Labelnya harus mengaku perkiraan, karena ia duduk di
        // bawah kalimat yang menjanjikan saldo bertambah.
        expect(find.text('Perkiraan subtotal'), findsOneWidget);
        expect(find.text('Subtotal item'), findsNothing);
      });

      testWidgets('menyebut akibatnya, bukan sekadar bertanya', (tester) async {
        await ask(tester, window: window);

        expect(
          find.textContaining('Saldo nasabah akan bertambah'),
          findsOneWidget,
        );
      });

      testWidgets('"Ya, Simpan" menjawab true', (tester) async {
        final answers = await ask(tester, window: window);

        await tester.tap(find.text('Ya, Simpan'));
        await tester.pumpAndSettle();

        expect(answers, [true]);
        expect(find.text('Simpan setoran ini?'), findsNothing);
      });

      testWidgets('"Batal" menjawab false', (tester) async {
        final answers = await ask(tester, window: window);

        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();

        expect(answers, [false]);
        expect(find.text('Simpan setoran ini?'), findsNothing);
      });

      testWidgets('ditutup tanpa dijawab berarti tidak', (tester) async {
        final answers = await ask(tester, window: window);

        // Tekan di luar: barrier sheet maupun dialog sama-sama menutup.
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();

        expect(answers, [false],
            reason: 'menutup pertanyaan tidak boleh berarti menyimpan');
        expect(find.text('Simpan setoran ini?'), findsNothing);
      });
    });
  }
}
