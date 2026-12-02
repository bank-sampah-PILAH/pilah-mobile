import 'package:pilah_mobile/features/bank_sampah_approval/analytics/bank_saya_analytics.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/core/bases/widgets/expandable_text.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/form_style.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/design/widgets/app_dialog.dart';
import 'package:pilah_mobile/design/widgets/nasabah_page_app_bar.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/domain/entities/nasabah_membership_entity.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/providers/active_membership_provider.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/providers/nasabah_appeal_provider.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/states/nasabah_appeal_state.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/widgets/membership_approval_timeline.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/widgets/membership_bank_identity.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

/// Detail view for one membership, pushed from [ApprovalBankSampahListView]
/// with the tapped [NasabahMembershipEntity] passed directly via GoRouter's
/// `extra` — the list already holds the full object, so this never re-fetches
/// by id.
class ApprovalBankSampahDetailPage extends StatelessWidget {
  final NasabahMembershipEntity membership;

  const ApprovalBankSampahDetailPage({super.key, required this.membership});

  static const route = '/approval-bank-sampah/detail';

  @override
  Widget build(BuildContext context) =>
      ApprovalBankSampahDetailView(membership: membership);
}

/// The detail body, split out from [ApprovalBankSampahDetailPage] so widget
/// tests can override its provider without going through the DI container.
class ApprovalBankSampahDetailView extends ConsumerWidget {
  final NasabahMembershipEntity membership;

  const ApprovalBankSampahDetailView({
    super.key,
    required this.membership,
    this.allowActiveSwitch = true,
  });

  final bool allowActiveSwitch;

  Future<void> _appeal(BuildContext context, WidgetRef ref) async {
    final pesan = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _AppealMessageDialog(),
    );
    if (pesan == null) return;
    ref
        .read(nasabahAppealProvider.notifier)
        .submit(membership.bankSampahId, pesan: pesan);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<NasabahAppealState>(nasabahAppealProvider, (previous, state) {
      if (state is NasabahAppealSuccess) {
        context.pop(true);
        AppNotification.afterNavigation((ctx) => AppNotification.showSuccess(
              ctx,
              title: 'Banding Diajukan',
              message:
                  'Pengajuan Anda telah dikirim ulang untuk ditinjau pengurus.',
            ));
      } else if (state is NasabahAppealFailure) {
        AppNotification.showError(
          context,
          title: 'Gagal Mengajukan Banding',
          message: state.message,
        );
      }
    });
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: NasabahPageAppBar(
        title: membership.bankSampahNama,
        showBack: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildStatusCard(),
              const SizedBox(height: 24),
              if (allowActiveSwitch && _canBeMadeActive(ref)) ...[
                _buildMakeActiveButton(context, ref),
                const SizedBox(height: 24),
              ],
              if (membership.status == MembershipStatus.rejected) ...[
                _buildAppealButton(context, ref),
                const SizedBox(height: 24),
              ],
              Text(
                'Riwayat Persetujuan',
                style: AppTextStyle.title1.copyWith(fontSize: AppFontSize.lg),
              ),
              const SizedBox(height: 16),
              MembershipApprovalTimeline(membership: membership),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.cardOffWhite,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            switch (membership.status) {
              MembershipStatus.pending => 'Pengajuan sedang ditinjau',
              MembershipStatus.approved => 'Keanggotaan aktif',
              MembershipStatus.rejected => 'Pengajuan belum disetujui',
            },
            style: AppTextStyle.title1.copyWith(
              color: AppColors.greenDark,
              fontSize: AppFontSize.xl,
            ),
          ),
          const SizedBox(height: 16),
          MembershipBankIdentity(
            membership: membership,
            nameStyle: AppTextStyle.title1.copyWith(
              color: AppColors.black,
              fontWeight: AppFontWeight.bold,
              fontSize: AppFontSize.lg,
            ),
            locationStyle: AppTextStyle.small.copyWith(
              color: AppColors.grey100,
            ),
          ),
          if (membership.status == MembershipStatus.rejected) ...[
            const SizedBox(height: 16),
            Text(
              'Alasan Penolakan',
              style: AppTextStyle.extraSmall.copyWith(
                color: AppColors.grey100,
                fontWeight: AppFontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 4),
            ExpandableText(
              text: membership.alasanPenolakan ?? '-',
              style: AppTextStyle.small.copyWith(color: AppColors.black),
            ),
          ],
        ],
      ),
    );
  }

  /// Whether this bank can be switched to: the backend says it is openable,
  /// and it is not already the one being used.
  bool _canBeMadeActive(WidgetRef ref) {
    if (!membership.dapatDibuka) return false;
    final active = ref.watch(activeMembershipProvider);
    // Until the saved choice has been read, offering the switch could make
    // the active bank look inactive, so wait for it.
    if (active.isLoading) return false;
    return active.value != membership.id;
  }

  Widget _buildMakeActiveButton(BuildContext context, WidgetRef ref) =>
      AppButton(
        label: 'Jadikan bank aktif',
        onPressed: () => _makeActive(context, ref),
      );

  Future<void> _makeActive(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(activeMembershipProvider.notifier);
    // select() never throws; it answers false when the choice was not saved.
    final saved = await notifier.select(membership.id);
    if (!context.mounted) return;
    if (!saved) {
      AppNotification.showError(
        context,
        title: 'Gagal Mengubah Bank Aktif',
        message: 'Pilihan bank aktif belum tersimpan. Coba lagi.',
      );
      return;
    }
    activeBankChanged(
        ref.read(analyticsClientProvider), ActiveBankSource.applicationDetail);
    AppNotification.showSuccess(
      context,
      title: 'Bank Aktif Diubah',
      message: '${membership.bankSampahNama} sekarang menjadi bank aktif Anda.',
    );
  }

  Widget _buildAppealButton(BuildContext context, WidgetRef ref) {
    final state = ref.watch(nasabahAppealProvider);
    return AppButton(
      label: 'Ajukan Banding',
      isLoading: state is NasabahAppealSubmitting,
      onPressed: () => _appeal(context, ref),
    );
  }
}

/// Collects the nasabah's appeal message before an appeal is submitted.
/// Pops `null` on cancel, or the entered text (possibly empty — the backend
/// treats a blank message as optional) on confirm.
class _AppealMessageDialog extends StatefulWidget {
  @override
  State<_AppealMessageDialog> createState() => _AppealMessageDialogState();
}

class _AppealMessageDialogState extends State<_AppealMessageDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: 'Ajukan Banding',
      content: TextField(
        controller: _controller,
        maxLines: 3,
        decoration: appInputDecoration(
            hintText: 'Jelaskan perbaikan yang sudah Anda lakukan (opsional)'),
      ),
      confirmLabel: 'Kirim',
      onConfirm: () => Navigator.of(context).pop(_controller.text.trim()),
      onCancel: () => Navigator.of(context).pop(),
    ).heatmapLabel('ajukan-banding');
  }
}
