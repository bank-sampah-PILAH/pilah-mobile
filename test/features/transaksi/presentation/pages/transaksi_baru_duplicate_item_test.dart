import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/transaksi/domain/entities/setoran_draft_item.dart';
import 'package:pilah_mobile/features/transaksi/presentation/widgets/setoran_form_view.dart';

void main() {
  test('jenis sampah duplicate check ignores the edited item itself', () {
    final items = [
      SetoranDraftItem(jenisSampahId: 'kind-1'),
      SetoranDraftItem(jenisSampahId: 'kind-2'),
    ];
    expect(jenisSampahSudahAda(items, 0, 'kind-1'), isFalse);
    expect(jenisSampahSudahAda(items, 0, 'kind-2'), isTrue);
  });

  test('jenis sampah duplicate check ignores blank (null) ids', () {
    final items = [
      SetoranDraftItem(jenisSampahId: null),
      SetoranDraftItem(jenisSampahId: 'kind-2'),
    ];
    // Belum dipilih: null tidak boleh menghalangi item lain.
    expect(jenisSampahSudahAda(items, 0, null), isFalse);
    // Kartu kosong lebih dari satu tidak saling bertabrakan, jadi edit berat
    // di kartu yang belum memilih jenis tetap tersimpan (review P2 PR 54).
    expect(
        jenisSampahSudahAda([
          SetoranDraftItem(jenisSampahId: null),
          SetoranDraftItem(jenisSampahId: null)
        ], 0, null),
        isFalse);
  });

  test('submission idempotency keys are UUID v4 values', () {
    expect(
      newTransaksiIdempotencyKey(),
      matches(RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')),
    );
  });
}
