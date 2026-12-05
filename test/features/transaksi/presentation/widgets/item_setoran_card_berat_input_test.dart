import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pilah_mobile/features/harga/domain/entities/harga_entity.dart';
import 'package:pilah_mobile/features/harga/presentation/cubit/harga_cubit.dart';
import 'package:pilah_mobile/features/harga/presentation/cubit/harga_state.dart';
import 'package:pilah_mobile/features/transaksi/domain/entities/setoran_draft_item.dart';
import 'package:pilah_mobile/features/transaksi/presentation/widgets/item_setoran_card.dart';

class _MockHargaCubit extends MockCubit<HargaState> implements HargaCubit {}

void main() {
  late _MockHargaCubit hargaCubit;

  setUp(() {
    hargaCubit = _MockHargaCubit();
    when(() => hargaCubit.state).thenReturn(HargaInitial());
    // The dropdown reads this getter directly; the berat field under test does
    // not care about it, so an empty list keeps the card renderable.
    when(() => hargaCubit.activeJenisSampah).thenReturn(const <HargaEntity>[]);
  });

  tearDown(() => hargaCubit.close());

  /// Pumps a card seeded with [berat] and captures every value its `onChanged`
  /// reports, so a test can read back the parsed weight.
  Future<List<SetoranDraftItem>> pumpCard(
    WidgetTester tester, {
    double berat = 1.0,
  }) async {
    final changes = <SetoranDraftItem>[];
    await tester.pumpWidget(
      BlocProvider<HargaCubit>.value(
        value: hargaCubit,
        child: MaterialApp(
          home: Scaffold(
            body: ItemSetoranCard(
              index: 0,
              itemData: SetoranDraftItem(beratKg: berat),
              onChanged: changes.add,
              onDelete: () {},
            ),
          ),
        ),
      ),
    );
    return changes;
  }

  /// The berat input is the second (editable) TextFormField; the harga one above
  /// it is read-only.
  Finder beratField() => find.byType(TextFormField).last;

  group('ItemSetoranCard berat input', () {
    testWidgets('clearing weight reports zero rather than the default weight',
        (tester) async {
      final changes = await pumpCard(tester, berat: 2.5);
      await tester.enterText(beratField(), '');
      expect(changes.last.beratKg, 0);
    });

    testWidgets(
        'selecting a waste type preserves weight and leaves the original item intact',
        (tester) async {
      final type = HargaEntity(
        id: 'pet',
        kodeSampah: 'JS-0001',
        name: 'Plastik PET',
        price: 3500,
        priceFormatted: 'Rp 3.500',
        category: 'plastik',
        subtitle: '',
        badgeText: '',
        icon: Icons.recycling,
        iconColor: Colors.green,
        isActive: true,
      );
      when(() => hargaCubit.activeJenisSampah).thenReturn([type]);
      const original = SetoranDraftItem(beratKg: 2.5);
      SetoranDraftItem? updated;
      await tester.pumpWidget(BlocProvider<HargaCubit>.value(
        value: hargaCubit,
        child: MaterialApp(
            home: Scaffold(
                body: ItemSetoranCard(
          index: 0,
          itemData: original,
          onChanged: (item) => updated = item,
          onDelete: () {},
        ))),
      ));
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plastik PET').last);
      await tester.pumpAndSettle();
      expect(
          updated,
          const SetoranDraftItem(
              namaSampah: 'Plastik PET',
              jenisSampahId: 'pet',
              hargaPerKg: 3500,
              beratKg: 2.5));
      expect(original.jenisSampahId, isNull);
      expect(original.beratKg, 2.5);
    });

    testWidgets('seeds the field with a comma-formatted weight',
        (tester) async {
      await pumpCard(tester, berat: 2.5);

      // The berat field shows the same comma format used across the app.
      expect(find.text('2,5'), findsOneWidget);
      expect(find.text('2.5'), findsNothing);
    });

    testWidgets(
        'accepts a comma decimal and normalises it to a dot for parsing',
        (tester) async {
      final changes = await pumpCard(tester);

      await tester.enterText(beratField(), '2,3');

      expect(changes.last.beratKg, 2.3);
    });

    testWidgets('accepts a dot decimal unchanged', (tester) async {
      final changes = await pumpCard(tester);

      await tester.enterText(beratField(), '2.3');

      expect(changes.last.beratKg, 2.3);
    });

    testWidgets('parses a multi-digit comma weight (10,75 -> 10.75)',
        (tester) async {
      final changes = await pumpCard(tester);

      await tester.enterText(beratField(), '10,75');

      expect(changes.last.beratKg, 10.75);
    });

    testWidgets('blocks a second decimal separator', (tester) async {
      await pumpCard(tester);

      await tester.enterText(beratField(), '2,,3');
      await tester.pump();

      // The anchored formatter keeps only the first separator.
      final editable =
          tester.widgetList<EditableText>(find.byType(EditableText)).last;
      expect(editable.controller.text, '2,');
      expect(editable.controller.text.split(RegExp(r'[.,]')).length - 1, 1);
    });

    testWidgets('lets a dot decimal be typed character by character',
        (tester) async {
      final changes = await pumpCard(tester);

      // enterText replaces wholesale; showKeyboard + per-character entry proves
      // the formatter does not reject the separator mid-typing.
      await tester.enterText(beratField(), '2');
      await tester.enterText(beratField(), '2.');
      await tester.enterText(beratField(), '2.5');

      expect(changes.last.beratKg, 2.5);
    });
  });
}
