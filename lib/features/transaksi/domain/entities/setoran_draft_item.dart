import 'package:equatable/equatable.dart';
import 'package:pilah_mobile/core/utils/formatter/setoran_subtotal.dart';

/// Value Object for an item being prepared in the deposit form.
///
/// Equality includes every field; edits create a new item through [copyWith].
/// An unselected draft is allowed while the user is filling in the form.
class SetoranDraftItem extends Equatable {
  final String? jenisSampahId;
  final String? namaSampah;
  final int hargaPerKg;
  final double beratKg;

  /// Stable form row used only to de-duplicate analytics events.
  final int? analyticsRow;

  const SetoranDraftItem({
    this.jenisSampahId,
    this.namaSampah,
    this.hargaPerKg = 0,
    this.beratKg = 1.0,
    this.analyticsRow,
  });

  bool get hasSelectedJenis => jenisSampahId != null;

  /// Form estimate only; the backend determines the saved transaction total.
  int get estimatedSubtotal => setoranSubtotal(hargaPerKg, beratKg);

  /// Null arguments retain their current value.
  SetoranDraftItem copyWith({
    String? jenisSampahId,
    String? namaSampah,
    int? hargaPerKg,
    double? beratKg,
  }) =>
      SetoranDraftItem(
        jenisSampahId: jenisSampahId ?? this.jenisSampahId,
        namaSampah: namaSampah ?? this.namaSampah,
        hargaPerKg: hargaPerKg ?? this.hargaPerKg,
        beratKg: beratKg ?? this.beratKg,
        analyticsRow: analyticsRow,
      );

  @override
  List<Object?> get props =>
      [jenisSampahId, namaSampah, hargaPerKg, beratKg, analyticsRow];
}
