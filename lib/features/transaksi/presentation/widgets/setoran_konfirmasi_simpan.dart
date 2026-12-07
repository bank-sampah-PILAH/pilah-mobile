import 'package:flutter/material.dart';
import 'package:pilah_mobile/core/utils/formatter/currency_formatter.dart';
import 'package:pilah_mobile/core/utils/formatter/weight_formatter.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/layout/picker_presentation.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/design/widgets/app_detail_row.dart';

/// Meminta pengurus memastikan setoran sebelum dikirim, dan menjawab `true`
/// hanya ketika mereka memilih untuk melanjutkan (PIL-566).
///
/// Dipanggil setelah validasi lolos dan sebelum permintaan dibuat, karena
/// menyimpan setoran memindahkan saldo nasabah: salah nasabah atau salah berat
/// baru terlihat setelah saldonya berubah, dan satu-satunya jalan pulang adalah
/// Ubah Setoran, yang menyimpan versi lama di riwayat perubahan.
///
/// Bottom sheet pada telepon, dialog di tengah pada jendela yang lebih lebar,
/// lewat [showAdaptiveConfirmation]. Ditutup dengan cara apa pun berarti tidak:
/// pilihan ini masih dapat dibatalkan, tidak seperti panel sukses sesudah
/// simpan, jadi ia tetap `dismissible`.
Future<bool> showSetoranKonfirmasiSimpan(
  BuildContext context, {
  required String namaNasabah,
  required int jumlahItem,
  required double totalBeratKg,
  required int subtotal,
}) async {
  final lanjut = await showAdaptiveConfirmation<bool>(
    context: context,
    builder: (sheetContext, _) => _KonfirmasiSimpan(
      namaNasabah: namaNasabah,
      jumlahItem: jumlahItem,
      totalBeratKg: totalBeratKg,
      subtotal: subtotal,
      onJawab: (jawaban) => Navigator.of(sheetContext).pop(jawaban),
    ),
  );
  return lanjut ?? false;
}

/// Isi konfirmasi: pertanyaannya, akibatnya, ringkasan yang akan dikirim, lalu
/// dua jalan keluar.
class _KonfirmasiSimpan extends StatelessWidget {
  const _KonfirmasiSimpan({
    required this.namaNasabah,
    required this.jumlahItem,
    required this.totalBeratKg,
    required this.subtotal,
    required this.onJawab,
  });

  final String namaNasabah;
  final int jumlahItem;
  final double totalBeratKg;
  final int subtotal;
  final ValueChanged<bool> onJawab;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                color: AppColors.greenLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.save_outlined,
                color: AppColors.greenDark,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Simpan setoran ini?',
                style: AppTextStyle.headline3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Akibatnya, bukan sekadar "Anda yakin?": saldo nasabah ikut bergerak,
        // dan itulah alasan langkah ini ada.
        Text(
          'Saldo nasabah akan bertambah begitu setoran ini disimpan. '
          'Perbaikan sesudahnya hanya bisa lewat Ubah Setoran.',
          style: AppTextStyle.small.copyWith(color: AppColors.inkSoft),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.cardOffWhite,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.grey200),
          ),
          child: Column(
            children: [
              AppDetailRow(label: 'Nasabah', value: namaNasabah),
              AppDetailRow(label: 'Jumlah item', value: '$jumlahItem item'),
              AppDetailRow(
                label: 'Total berat',
                // formatKg carries no unit; the caller appends it.
                value: '${WeightFormatter.formatKg(totalBeratKg)} kg',
              ),
              // "Perkiraan", karena angka ini dihitung di klien dari harga
              // yang sedang dipegang formulir, sementara yang benar-benar
              // masuk ke saldo adalah `totalNilai` dari server. Harga master
              // yang sudah berubah atau jenis berharga nol membuat keduanya
              // berbeda, dan baris ini duduk persis di bawah kalimat yang
              // menjanjikan saldo bertambah -- jadi ia harus mengaku sebagai
              // perkiraan, bukan sebagai jumlah yang akan dibukukan.
              AppDetailRow(
                label: 'Perkiraan subtotal',
                value: CurrencyFormatter.formatRupiah(subtotal),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Batal',
                variant: AppButtonVariant.neutral,
                onPressed: () => onJawab(false),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppButton(
                label: 'Ya, Simpan',
                onPressed: () => onJawab(true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
