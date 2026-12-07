import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'package:flutter/material.dart';
import 'package:pilah_mobile/core/utils/avatar_style.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/bank_sampah_label.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_destinations.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_navigation_config.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/role_switcher.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_transaction_menu.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

/// Bentuk navigasi untuk browser yang terlalu sempit untuk rail.
///
/// Aturannya tetap bahwa browser menyimpan navigasinya di sebelah kiri, tetapi
/// di bawah 600 rail 256px tidak dapat berbagi lebar dengan konten. Jadi
/// destinasi pindah ke balik tombol menu dan terbuka sebagai drawer dari tepi
/// kiri.
///
/// Seperti [RoleNavigationRail] dan [RoleNavigationBar], widget ini hanya
/// menggambar: destinasi dibaca dari [RoleDestinations], sehingga bentuk
/// ketiga ini tidak dapat memberi role mana pun destinasi tambahan.
class RoleNavigationDrawer extends StatelessWidget {
  const RoleNavigationDrawer({
    super.key,
    required this.navigation,
  });

  final RoleNavigationConfig navigation;

  static const brandKey = ValueKey('drawer-brand');
  static const profileKey = ValueKey('drawer-profile');
  static const profileCardKey = ValueKey('drawer-profile-card');
  static ValueKey<String> destinationKey(int index) =>
      ValueKey('drawer-destination-$index');

  /// Akordeon Transaksi (untuk pengurus), lalu destinasi. Aktivitas ikut
  /// akordeon sebagai Riwayat, jadi ia tidak digambar lagi sebagai destinasi.
  List<Widget> _menuRows(
      BuildContext context, List<RoleDestination> destinations) {
    final riwayat = navigation.riwayatIndex(destinations);
    return [
      if (navigation.hasTransactionMenu)
        RoleTransactionMenu(
          onSetoran: navigation.onAddTransaction!,
          onClose: () => Navigator.maybeOf(context)?.maybePop(),
          selected: navigation.transactionSelected,
          onRiwayat: navigation.riwayatOpener(riwayat),
          riwayatSelected: navigation.riwayatIsCurrent(riwayat),
        ),
      for (var index = 0; index < destinations.length; index++)
        if (index != riwayat)
          _Destination(
            key: destinationKey(index),
            destination: destinations[index],
            selected: navigation.currentIndex == index,
            onTap: () {
              Navigator.maybeOf(context)?.maybePop();
              navigation.onSelected(index);
            },
          ),
    ];
  }

  @override
  Widget build(BuildContext context) =>
      HeatmapSurface(name: 'drawer', child: _drawer(context));

  Widget _drawer(BuildContext context) {
    final destinations = RoleDestinations.forRole(
      navigation.role,
      limitedNasabah: navigation.limitedNasabah,
    );
    if (destinations.isEmpty) return const SizedBox.shrink();
    final name = navigation.profileName?.trim() ?? '';
    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BrandHeader(onHome: navigation.onHome),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Divider(height: 1, color: AppColors.border),
            ),
            _BankHeader(
              label: BankSampahLabel.of(navigation.bankSampahNama),
              initials: BankSampahLabel.initialsOf(navigation.bankSampahNama),
              logoUrl: navigation.bankSampahLogoUrl,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 16, 8),
              child: FixedText('MENU',
                  style: AppTextStyle.extraSmall.copyWith(
                    color: AppColors.grey100,
                    fontWeight: AppFontWeight.semibold,
                    letterSpacing: 0.8,
                  )),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: _menuRows(context, destinations),
              ),
            ),
            // Kaki drawer: kartu peran lalu kartu profil, keduanya dalam satu
            // slot lentur yang bisa digulung sendiri.
            //
            // Daftar menu di atas memang sudah bergulung, tetapi dua kartu ini
            // dulunya anak Column berukuran tetap. Jendela browser yang sempit
            // *dan* pendek (sekitar 500x300) karena itu melewati tinggi Column
            // dan memotong keduanya tanpa suara di release. Flexible yang
            // loose membuat keduanya menyerah lebih dulu daripada meluber:
            // selama masih ada ruang tingginya apa adanya dan tetap menempel
            // di kaki drawer, dan begitu ruangnya habis isinya digulung.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Sejajar dengan rail: peran aktif dan penggantinya di atas
                    // kartu profil, bukan terkubur di halaman Profil (temuan
                    // UAT web).
                    RoleSwitchNavTile(
                      activeRole: navigation.role,
                      targetRole: navigation.switchRoleTarget,
                      busy: navigation.switchingRole,
                      // Tutup drawer dulu: pergantian peran menavigasi di
                      // belakangnya, dan lembarnya akan menutupi halaman peran
                      // yang baru.
                      onSwitch: navigation.canSwitchRole
                          ? () {
                              Navigator.maybeOf(context)?.maybePop();
                              navigation.onSwitchRole!();
                            }
                          : null,
                    ),
                    if (name.isNotEmpty)
                      _ProfileFooter(
                        name: name,
                        email: navigation.profileEmail?.trim() ?? '',
                        selected: navigation.profileSelected,
                        onTap: navigation.profileSelected ||
                                navigation.onProfile == null
                            ? null
                            : () {
                                Navigator.maybeOf(context)?.maybePop();
                                navigation.onProfile!();
                              },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({this.onHome});

  final VoidCallback? onHome;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 16, 12),
        child: Semantics(
          button: true,
          label: 'Ke beranda',
          excludeSemantics: true,
          child: InkWell(
            key: RoleNavigationDrawer.brandKey,
            onTap: onHome,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/logo.png',
                    width: 36,
                    height: 36,
                    semanticLabel: 'PILAH',
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'PILAH',
                    style: AppTextStyle.headline1.copyWith(
                      color: AppColors.black,
                      fontWeight: AppFontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _BankHeader extends StatelessWidget {
  const _BankHeader({
    required this.label,
    required this.initials,
    this.logoUrl,
  });

  final String label;
  final String initials;

  /// Logo tersimpan bank sampah; null/kosong menggambar inisial.
  final String? logoUrl;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 16, 8),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.greenDark,
              foregroundImage: (logoUrl?.isNotEmpty ?? false)
                  ? NetworkImage(logoUrl!)
                  : null,
              onForegroundImageError:
                  (logoUrl?.isNotEmpty ?? false) ? (_, __) {} : null,
              child: Text(
                initials,
                style: AppTextStyle.extraSmall.copyWith(
                  color: Colors.white,
                  fontWeight: AppFontWeight.semibold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.small
                    .copyWith(fontWeight: AppFontWeight.medium),
              ),
            ),
          ],
        ),
      );
}

class _Destination extends StatelessWidget {
  const _Destination({
    super.key,
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final RoleDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Semantics(
          button: true,
          selected: selected,
          label: destination.label,
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected ? AppColors.greenLight : null,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      destination.icon,
                      color: selected ? AppColors.greenDark : AppColors.inkSoft,
                    ),
                  ),
                  const SizedBox(width: 12),
                  FixedText(destination.label,
                      style: AppTextStyle.small.copyWith(
                        color:
                            selected ? AppColors.greenDark : AppColors.inkSoft,
                        fontWeight: selected
                            ? AppFontWeight.semibold
                            : AppFontWeight.medium,
                      )),
                ],
              ),
            ),
          ),
        ),
      );
}

class _ProfileFooter extends StatelessWidget {
  const _ProfileFooter({
    required this.name,
    required this.email,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final String email;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(12),
        child: Semantics(
          key: RoleNavigationDrawer.profileKey,
          button: true,
          selected: selected,
          label: 'Buka profil, $name',
          excludeSemantics: true,
          child: DecoratedBox(
            key: RoleNavigationDrawer.profileCardKey,
            decoration: BoxDecoration(
              color: selected ? AppColors.greenLight : null,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.greenDark,
                      child: Text(
                        initialsOf(name),
                        style: AppTextStyle.extraSmall.copyWith(
                          color: Colors.white,
                          fontWeight: AppFontWeight.semibold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.small.copyWith(
                              fontWeight: AppFontWeight.semibold,
                              color: AppColors.black,
                            ),
                          ),
                          if (email.isNotEmpty)
                            Text(
                              email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.extraSmall
                                  .copyWith(color: AppColors.grey100),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
