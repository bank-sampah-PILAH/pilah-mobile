import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/transaksi/domain/entities/setoran_draft_item.dart';

void main() {
  test('draft items compare by all their values, including hash codes', () {
    final first = SetoranDraftItem(
      jenisSampahId: 'pet',
      namaSampah: 'Plastik PET',
      hargaPerKg: 3500,
      beratKg: 2.5,
    );
    final same = SetoranDraftItem(
      jenisSampahId: 'pet',
      namaSampah: 'Plastik PET',
      hargaPerKg: 3500,
      beratKg: 2.5,
    );
    expect(first, same);
    expect(first.hashCode, same.hashCode);
    for (final different in [
      const SetoranDraftItem(
          jenisSampahId: 'paper',
          namaSampah: 'Plastik PET',
          hargaPerKg: 3500,
          beratKg: 2.5),
      const SetoranDraftItem(
          jenisSampahId: 'pet',
          namaSampah: 'PET',
          hargaPerKg: 3500,
          beratKg: 2.5),
      const SetoranDraftItem(
          jenisSampahId: 'pet',
          namaSampah: 'Plastik PET',
          hargaPerKg: 4000,
          beratKg: 2.5),
      const SetoranDraftItem(
          jenisSampahId: 'pet',
          namaSampah: 'Plastik PET',
          hargaPerKg: 3500,
          beratKg: 3),
    ]) {
      expect(first, isNot(different));
    }
  });

  test('changing weight preserves the selection and original item', () {
    const original = SetoranDraftItem(
      jenisSampahId: 'pet',
      namaSampah: 'Plastik PET',
      hargaPerKg: 3500,
      beratKg: 2.5,
    );
    final updated = original.copyWith(beratKg: 0);
    expect(
        updated,
        const SetoranDraftItem(
          jenisSampahId: 'pet',
          namaSampah: 'Plastik PET',
          hargaPerKg: 3500,
          beratKg: 0,
        ));
    expect(original.beratKg, 2.5);
    expect(original.copyWith(), original);
    expect(
        original.copyWith(
            jenisSampahId: 'paper', namaSampah: 'Kertas', hargaPerKg: 2000),
        const SetoranDraftItem(
            jenisSampahId: 'paper',
            namaSampah: 'Kertas',
            hargaPerKg: 2000,
            beratKg: 2.5));
  });

  test(
      'estimated subtotal preserves staging backend floor rounding and zero amounts',
      () {
    const item = SetoranDraftItem(hargaPerKg: 1500, beratKg: 2.333);
    expect(item.estimatedSubtotal, 3499);
    expect(item.copyWith(beratKg: 0).estimatedSubtotal, 0);
    expect(item.copyWith(hargaPerKg: 0).estimatedSubtotal, 0);
    const empty = SetoranDraftItem();
    expect(empty.beratKg, 1);
    expect(empty.estimatedSubtotal, 0);
  });

  test('selection depends on the waste type id, not its display name', () {
    const empty = SetoranDraftItem();
    expect(empty.hasSelectedJenis, isFalse);
    expect(empty.copyWith(namaSampah: 'Plastik PET').hasSelectedJenis, isFalse);
    expect(empty.copyWith(jenisSampahId: 'pet').hasSelectedJenis, isTrue);
  });
  test('immutable edits retain the analytics row and distinguish separate rows',
      () {
    const item = SetoranDraftItem(analyticsRow: 0);
    expect(item.copyWith(beratKg: 2.5).analyticsRow, 0);
    expect(item.copyWith(jenisSampahId: 'pet').analyticsRow, 0);
    expect(item, isNot(const SetoranDraftItem(analyticsRow: 1)));
  });
}
