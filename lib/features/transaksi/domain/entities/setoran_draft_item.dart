/// An immutable item being prepared in the deposit form.
class SetoranDraftItem {
  final String? jenisSampahId;
  final String? namaSampah;
  final int hargaPerKg;
  final double beratKg;

  const SetoranDraftItem({
    this.jenisSampahId,
    this.namaSampah,
    this.hargaPerKg = 0,
    this.beratKg = 1.0,
  });
}
