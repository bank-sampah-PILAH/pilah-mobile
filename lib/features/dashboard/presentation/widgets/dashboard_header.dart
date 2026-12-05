import 'package:pilah_mobile/core/notifications/notifications_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/design/widgets/app_tap_target.dart';
import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/profile_entry_label.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

class DashboardHeader extends ConsumerWidget {
  const DashboardHeader({super.key, this.showProfile = true});

  /// Avatar yang membuka profil. Dimatikan ketika profil sudah ada di sidebar.
  final bool showProfile;

  String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'P';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authenticationProvider);
    final auth = state is Authenticated ? state.authEntity : null;
    final name =
        (auth?.name.trim().isNotEmpty ?? false) ? auth!.name : 'Pengurus';
    final bankName = (auth?.bankSampahNama?.trim().isNotEmpty ?? false)
        ? auth!.bankSampahNama!
        : 'Bank Sampah';

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bankName,
                style: AppTextStyle.small.copyWith(color: AppColors.grey100),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              // Wraps to a second line instead of cutting a long name off.
              Text.rich(
                TextSpan(
                  text: 'Selamat datang, $name ',
                  children: const [
                    TextSpan(
                        text: '👋', style: TextStyle(fontSize: AppFontSize.xl)),
                  ],
                ),
                style: AppTextStyle.title1.copyWith(
                  color: AppColors.black,
                  fontWeight: AppFontWeight.bold,
                  fontSize: AppFontSize.xxl,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        AppTapTarget(
          label: 'Notifikasi',
          onTap: () => NotificationsPage.open(context),
          child: const Icon(Icons.notifications_outlined),
        ),
        if (showProfile) ...[
          const SizedBox(width: 12),
          AppTapTarget(
            label: 'Buka profil',
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () {
              context.push('/profile');
            },
            // Di ponsel ini satu-satunya jalan Pengurus ke Profil (dan ke
            // ganti peran): bilah bawah staf tidak punya tab Profil. Inisial
            // dalam lingkaran tidak terbaca sebagai tombol (uji usability
            // 4 Des 2026), jadi avatarnya kini diberi label.
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.greenDark,
                  child: Text(
                    _initials(name),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: AppFontWeight.bold,
                      fontSize: AppFontSize.xl,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                FixedText(
                  ProfileEntryLabel.shortLabel,
                  style: AppTextStyle.small.copyWith(
                    color: AppColors.inkSoft,
                    fontWeight: AppFontWeight.medium,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
