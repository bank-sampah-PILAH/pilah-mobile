import 'package:equatable/equatable.dart';

/// An immutable item being prepared in the deposit form.
class SetoranDraftItem extends Equatable {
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
  @override
  List<Object?> get props => [jenisSampahId, namaSampah, hargaPerKg, beratKg];
}
