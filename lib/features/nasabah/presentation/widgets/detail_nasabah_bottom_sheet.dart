import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/design/constants/not_filled.dart';
import 'package:pilah_mobile/design/layout/dialog_surface.dart';
import 'package:pilah_mobile/core/bases/widgets/app_confirm_dialog.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/design/widgets/app_sheet_container.dart';
import 'package:pilah_mobile/design/widgets/app_sheet_handle.dart';
import 'package:pilah_mobile/features/nasabah/domain/entities/nasabah_entity.dart';
import 'package:pilah_mobile/features/nasabah/presentation/providers/nasabah_provider.dart';
import 'package:pilah_mobile/features/nasabah/presentation/widgets/edit_nasabah_bottom_sheet.dart';
import 'package:pilah_mobile/features/nasabah/presentation/widgets/email_dikelola_nasabah_notice.dart';
import 'package:pilah_mobile/design/layout/adaptive_surface.dart';
import 'package:pilah_mobile/features/nasabah/presentation/widgets/nasabah_confirmation_dialog.dart';
import 'package:pilah_mobile/core/bases/widgets/custom_status_badge.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

class DetailNasabahBottomSheet extends ConsumerStatefulWidget {
  static const dragHandleKey = ValueKey('detail-drag-handle');

  /// Nasabah yang ditampilkan, memakai entity domain apa adanya.
  final NasabahEntity nasabah;

  const DetailNasabahBottomSheet({
    super.key,
    required this.nasabah,
  });

  static const Color mintTint = AppColors.greenLight;
  static const Color errorColor = AppColors.danger;

  @override
  ConsumerState<DetailNasabahBottomSheet> createState() =>
      _DetailNasabahBottomSheetState();
}

class _DetailNasabahBottomSheetState
    extends ConsumerState<DetailNasabahBottomSheet> {
  Future<NasabahRingkasan?>? _ringkasanFuture;

  /// Menyamakan sedang berjalan; tombolnya nonaktif supaya tidak terkirim dua kali.
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    final id = widget.nasabah.id;
    if (id.isNotEmpty) {
      _ringkasanFuture = ref.read(nasabahProvider.notifier).fetchRingkasan(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nasabah = widget.nasabah;
    final bool isActive = nasabah.isActive;
    final String initials = nasabah.initials;
    final String name = nasabah.name;
    final String phone = nasabah.phone;
    final String balance = nasabah.balance;
    final String idNasabah = nasabah.idNasabah;
    final String email = _orDash(nasabah.email);
    final String jenisKelamin = _orDash(nasabah.jenisKelamin);
    final String tanggalLahir = _orDash(nasabah.tanggalLahir);
    // Optional since PIL-565, so say it was not given rather than draw a dash.
    // Trimmed like `NasabahAddressField.errorFor`: spaces alone are no address.
    final String address =
        nasabah.address.trim().isEmpty ? notFilledLabel : nasabah.address;
    final String tanggalDaftar = _orDash(nasabah.tanggalDaftar);
    // Email nasabah berakun menjadi kunci penautan ke akunnya dan tidak dapat
    // diubah pengurus (PIL-288). Tanpa penanda ini, pengurus baru tahu batas
    // itu dari 403 setelah mengisi form. Default tidak terkunci: payload lama
    // belum membawa penandanya.
    final bool punyaAkun = nasabah.punyaAkun;

    return AppSheetContainer(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A dialog cannot be dragged, so it has no handle there.
          if (!DialogSurface.of(context)) ...[
            const AppSheetHandle(key: DetailNasabahBottomSheet.dragHandleKey),
            const SizedBox(height: 24),
          ],

          // Header Section
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: isActive
                      ? DetailNasabahBottomSheet.mintTint
                      : AppColors.dangerLight,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                alignment: Alignment.center,
                child: Text(
                  initials,
                  style: AppTextStyle.headline1.copyWith(
                    color: isActive ? AppColors.greenDark : AppColors.danger,
                    fontWeight: AppFontWeight.bold,
                    fontSize: AppFontSize.display,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: AppTextStyle.headline1.copyWith(
                        color: AppColors.black,
                        fontWeight: AppFontWeight.bold,
                        fontSize: AppFontSize.xxl,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          idNasabah,
                          style: AppTextStyle.small.copyWith(
                            color: AppColors.grey100,
                            fontWeight: AppFontWeight.medium,
                          ),
                        ),
                        const SizedBox(width: 8),
                        CustomStatusBadge(isActive: isActive),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Info Card Section
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInfoRow('ID Nasabah', idNasabah, isBold: true),
                const SizedBox(height: 16),
                _buildInfoRow('Email', email, isBold: true),
                const SizedBox(height: 16),
                _buildInfoRow(
                  'Jenis Kelamin',
                  jenisKelamin,
                  isBold: true,
                  icon: HideInReplay(
                    child: Icon(
                      jenisKelamin.toLowerCase() == 'perempuan'
                          ? Icons.female
                          : Icons.male,
                      size: 16,
                      color: AppColors.grey100,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _buildInfoRow('Tanggal Lahir', tanggalLahir, isBold: true),
                const SizedBox(height: 16),
                _buildInfoRow('Nomor WA', phone, isBold: true),
                const SizedBox(height: 16),
                _buildInfoRow(
                  'Saldo',
                  balance,
                  isBold: true,
                  valueColor: AppColors.greenDark,
                ),
                const SizedBox(height: 16),
                _buildInfoRow(
                  'Tanggal Daftar',
                  tanggalDaftar,
                  isBold: true,
                  icon: const Icon(Icons.calendar_month,
                      size: 16, color: AppColors.blue),
                ),
                const SizedBox(height: 16),
                _buildRingkasanRow(),
                const SizedBox(height: 20),
                FixedText('Alamat',
                    style: AppTextStyle.small.copyWith(
                      color: AppColors.grey100,
                    )),
                const SizedBox(height: 8),
                Text(
                  address,
                  style: AppTextStyle.title1.copyWith(
                    color: AppColors.black,
                    fontWeight: AppFontWeight.semibold,
                    fontSize: AppFontSize.md,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          if (punyaAkun) ...[
            const SizedBox(height: 16),
            EmailDikelolaNasabahNotice(
              backgroundColor: DetailNasabahBottomSheet.mintTint,
              titleStyle: AppTextStyle.title1.copyWith(
                color: AppColors.greenDark,
                fontWeight: AppFontWeight.bold,
                fontSize: AppFontSize.md,
              ),
              messageStyle: AppTextStyle.small.copyWith(
                color: AppColors.black,
                height: 1.4,
              ),
              message:
                  'Pengurus dapat memperbaiki data lain, tetapi tidak emailnya.',
            ),
          ],
          if (punyaAkun) _buildProfilAkunBerbeda(),
          const SizedBox(height: 24),

          // Action Buttons
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Edit Data',
                  variant: AppButtonVariant.outlined,
                  icon: Icons.edit,
                  onPressed: () {
                    final rootContext =
                        Navigator.of(context, rootNavigator: true).context;
                    context.pop();
                    showAdaptiveSurface<void>(
                      rootContext,
                      builder: (context) =>
                          EditNasabahBottomSheet(nasabah: nasabah),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton(
                  label: isActive ? 'Nonaktifkan' : 'Aktifkan',
                  variant: isActive
                      ? AppButtonVariant.destructive
                      : AppButtonVariant.primary,
                  icon: isActive ? Icons.block : Icons.check_circle_outline,
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (context) => NasabahConfirmationDialog(
                        isActivating: !isActive,
                        customerName: name,
                        customerId:
                            nasabah.id.isNotEmpty ? nasabah.id : idNasabah,
                        nasabahNotifier: ref.read(nasabahProvider.notifier),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    ).heatmapLabel('detail-nasabah');
  }

  String _orDash(String value) => value.isNotEmpty ? value : '-';

  /// Labels for the backend keys of `profil_berbeda`.
  static const Map<String, String> _labelField = {
    'nama': 'Nama',
    'jenis_kelamin': 'Jenis kelamin',
    'tanggal_lahir': 'Tanggal lahir',
    'alamat': 'Alamat',
    'no_hp': 'Nomor HP',
  };

  String _nilaiAkun(NasabahProfilAkun akun, String field) {
    final value = switch (field) {
      'nama' => akun.nama,
      'jenis_kelamin' => akun.jenisKelamin,
      'tanggal_lahir' => akun.tanggalLahir,
      'alamat' => akun.alamat,
      'no_hp' => akun.noHp,
      _ => '',
    };
    return value.isNotEmpty ? value : '-';
  }

  /// Catatan pengurus dan profil akun nasabah terpisah. Bila nasabah mengisi
  /// hal yang berbeda, tunjukkan bedanya dan tawarkan untuk menyamakan.
  Widget _buildProfilAkunBerbeda() {
    return FutureBuilder<NasabahRingkasan?>(
      future: _ringkasanFuture,
      builder: (context, snapshot) {
        final ringkasan = snapshot.data;
        final akun = ringkasan?.profilAkun;
        final berbeda = ringkasan?.profilBerbeda ?? const <String>[];
        if (akun == null || berbeda.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.warningLight,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.sync_problem,
                        size: 18, color: AppColors.warning),
                    const SizedBox(width: 8),
                    Text(
                      'Data akun berbeda',
                      style: AppTextStyle.title1.copyWith(
                        color: AppColors.warning,
                        fontWeight: AppFontWeight.bold,
                        fontSize: AppFontSize.md,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Nasabah ini memiliki data berbeda dari catatan yang anda miliki.',
                  style: AppTextStyle.small.copyWith(
                    color: AppColors.black,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                for (final field in berbeda)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildInfoRow(
                      _labelField[field] ?? field,
                      _nilaiAkun(akun, field),
                    ),
                  ),
                // Backend selalu menolak nasabah nonaktif (403), jadi bedanya
                // tetap ditampilkan sebagai informasi tetapi tanpa aksi.
                if (widget.nasabah.isActive) ...[
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: AppButton(
                      label: 'Samakan dengan data akun',
                      variant: AppButtonVariant.warningOutlined,
                      onPressed: _isSyncing ? null : _samakan,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _samakan() async {
    final nama = widget.nasabah.name;
    final konfirmasi = await showAppConfirmDialog(
      context,
      title: 'Samakan dengan data akun?',
      message: 'Catatan $nama di bank sampah ini akan diganti dengan data yang '
          'nasabah isikan pada akunnya. Anda tetap dapat menyuntingnya lagi.',
      confirmLabel: 'Samakan',
    );
    if (!konfirmasi || !mounted) return;

    // The root overlay outlives this sheet, so it hosts the notification.
    final overlayContext = Navigator.of(context, rootNavigator: true).context;
    final sheetContext = context;
    setState(() => _isSyncing = true);
    final error = await ref
        .read(nasabahProvider.notifier)
        .sinkronProfil(widget.nasabah.id);
    if (!mounted || !sheetContext.mounted) return;
    setState(() => _isSyncing = false);

    if (error == null) {
      sheetContext.pop();
      AppNotification.showSuccess(
        overlayContext,
        title: 'Data disamakan',
        message: 'Catatan $nama sekarang sama dengan data akunnya.',
      );
    } else {
      AppNotification.showError(
        overlayContext,
        title: 'Gagal',
        message: error.displayMessage,
      );
    }
  }

  Widget _buildRingkasanRow() {
    return FutureBuilder<NasabahRingkasan?>(
      future: _ringkasanFuture,
      builder: (context, snapshot) {
        String value;
        if (_ringkasanFuture == null) {
          value = '-';
        } else if (snapshot.connectionState == ConnectionState.waiting) {
          value = 'Memuat...';
        } else if (snapshot.hasData && snapshot.data != null) {
          final r = snapshot.data!;
          value = '${r.jumlahTransaksi} Trx | ${r.totalKg} kg';
        } else {
          value = '-';
        }
        return _buildInfoRow(
          'Ringkasan Trx',
          value,
          isBold: true,
          valueColor: AppColors.statPurple,
          icon: const Icon(Icons.bar_chart,
              size: 16, color: AppColors.statPurple),
        );
      },
    );
  }

  Widget _buildInfoRow(
    String label,
    String value, {
    bool isBold = false,
    Color? valueColor,
    Widget? icon,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FixedText(label,
            style: AppTextStyle.small.copyWith(
              color: AppColors.grey100,
            )),
        const SizedBox(width: 16),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (icon != null) ...[
                icon,
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  value,
                  style: AppTextStyle.title1.copyWith(
                    color: valueColor ?? AppColors.black,
                    fontWeight:
                        isBold ? AppFontWeight.bold : AppFontWeight.medium,
                    fontSize: AppFontSize.md,
                  ),
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
