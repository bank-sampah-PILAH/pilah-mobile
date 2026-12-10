import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'bank_sampah_label.dart';
import 'package:flutter/material.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/core/utils/avatar_style.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/layout/layout_breakpoint.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_destinations.dart';
import 'package:pilah_mobile/design/widgets/profile_entry_label.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_navigation_config.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/role_switcher.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_transaction_menu.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

/// Bentuk navigasi untuk layar lebar.
///
/// Dibuat sebagai widget terpisah dan bukan sebagai cabang di dalam
/// [RoleNavigationBar], supaya jalur render bottom bar yang sudah terbukti
/// tidak ikut berubah. Keduanya membaca destinasi dari sumber yang sama,
/// [RoleDestinations], sehingga menambah bentuk ini tidak dapat mengubah
/// destinasi siapa pun.
///
/// Label ditampilkan di samping ikon hanya pada blok expanded. Pada medium
/// lebarnya tidak cukup, jadi rail tetap sempit dan hanya memperlihatkan ikon
/// beserta label pendek di bawahnya.
class RoleNavigationRail extends StatelessWidget {
  const RoleNavigationRail({
    super.key,
    required this.navigation,
  });

  final RoleNavigationConfig navigation;

  /// Kunci panel dan logo, untuk test.
  static const panelKey = ValueKey('rail-panel');
  static const logoKey = ValueKey('rail-logo');
  static const brandKey = ValueKey('rail-brand');
  static const headerDividerKey = ValueKey('rail-header-divider');
  static const profileKey = ValueKey('rail-profile');
  static const profileCardKey = ValueKey('rail-profile-card');

  /// Posisi destinasi yang sedang terbuka di antara yang digambar, atau null
  /// bila halaman terbuka bukan salah satunya (mis. Riwayat di akordeon).
  int? _selectedPosition(List<int> listed) {
    final current = navigation.currentIndex;
    final position = current == null ? -1 : listed.indexOf(current);
    return position < 0 ? null : position;
  }

  /// Apakah kartu profil rail sempit diberi label "Profil" di bawah avatar.
  ///
  /// Tidak bila menunya sudah punya Profil (Nasabah punya), dan tidak bila
  /// jendelanya terlalu pendek untuk 22 piksel tambahan di kolom yang tidak
  /// bergulir ini.
  static bool _showsProfileCaption(
          BuildContext context, List<RoleDestination> destinations) =>
      !RoleDestinations.listsProfile(destinations) &&
      context.hasRoomForProfileCaption;

  /// Label bank sampah, atau label umum bila namanya tidak diketahui.
  @override
  Widget build(BuildContext context) {
    final destinations = RoleDestinations.forRole(
      navigation.role,
      limitedNasabah: navigation.limitedNasabah,
    );
    if (destinations.isEmpty) return const SizedBox.shrink();
    final extended = context.layoutBreakpoint == LayoutBreakpoint.expanded;
    // Pengurus di rail lebar membuka Aktivitas sebagai Riwayat dari akordeon
    // Transaksi, jadi ia tidak lagi menjadi destinasi sendiri. `listed` memuat
    // indeks menu (pada daftar penuh) dari destinasi yang tetap digambar.
    final riwayat = extended ? navigation.riwayatIndex(destinations) : null;
    final listed = [
      for (var i = 0; i < destinations.length; i++)
        if (i != riwayat) i,
    ];
    final labelStyle = AppTextStyle.small;
    final name = navigation.profileName?.trim() ?? '';
    return DecoratedBox(
      key: panelKey,
      // Di atas isi rail: lebar minimumnya 256, jadi isinya melewati tepi yang
      // dibatasi border dan menimpanya bila border digambar di belakang.
      position: DecorationPosition.foreground,
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: AppColors.grey200)),
      ),
      child: ColoredBox(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: NavigationRail(
            extended: extended,
            leading: _RailHeader(
              label: BankSampahLabel.of(navigation.bankSampahNama),
              initials: BankSampahLabel.initialsOf(navigation.bankSampahNama),
              logoUrl: navigation.bankSampahLogoUrl,
              extended: extended,
              onHome: navigation.onHome,
              onAddTransaction: navigation.role == 'pengelola'
                  ? navigation.onAddTransaction
                  : null,
              transactionSelected: navigation.transactionSelected,
              onRiwayat: navigation.riwayatOpener(riwayat),
              riwayatSelected: navigation.riwayatIsCurrent(riwayat),
            ),
            backgroundColor: Colors.white,
            indicatorColor: AppColors.greenLight,
            selectedIndex: _selectedPosition(listed),
            onDestinationSelected: (position) =>
                navigation.onSelected(listed[position]),
            // none hanya wajib ketika extended; pada rail ringkas ia menyembunyikan
            // nama destinasi tanpa alasan dan meninggalkan ikon tanpa keterangan.
            labelType: extended
                ? NavigationRailLabelType.none
                : NavigationRailLabelType.all,
            selectedIconTheme: const IconThemeData(color: AppColors.greenDark),
            unselectedIconTheme: const IconThemeData(color: AppColors.inkSoft),
            selectedLabelTextStyle: labelStyle.copyWith(
              color: AppColors.greenDark,
              fontWeight: AppFontWeight.semibold,
            ),
            unselectedLabelTextStyle: labelStyle.copyWith(
              color: AppColors.inkSoft,
              fontWeight: AppFontWeight.medium,
            ),
            // Peran aktif dan penggantinya duduk di atas kartu profil: satu
            // blok konteks di kaki rail, bukan tombol yang terkubur di
            // halaman Profil (temuan UAT web). Tetap null bila tak ada
            // keduanya, supaya rail tanpa kaki tidak berubah tata letaknya.
            trailing: name.isEmpty && !navigation.canSwitchRole
                ? null
                : Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Slot `trailing` memberi constraint lebar tak terbatas,
                          // sama seperti `leading`; kartu peran harus dibatasi
                          // seperti kartu profil di bawahnya.
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                                maxWidth: _leadingMaxWidth),
                            child: RoleSwitchNavTile(
                              activeRole: navigation.role,
                              targetRole: navigation.switchRoleTarget,
                              onSwitch: navigation.onSwitchRole,
                              busy: navigation.switchingRole,
                              extended: extended,
                              // Jendela pendek: kartu peran menanggalkan
                              // baris "Peran aktif" supaya kaki rail tidak
                              // terpotong. NavigationRail tidak menggulung
                              // daftar menunya, jadi tinggi di sini memang
                              // harus ikut diperhitungkan.
                              showActiveRole: context.hasRoomForRoleCaption,
                            ),
                          ),
                          if (name.isNotEmpty)
                            _ProfileFooter(
                              name: name,
                              email: navigation.profileEmail?.trim() ?? '',
                              extended: extended,
                              showCaption:
                                  _showsProfileCaption(context, destinations),
                              onTap: navigation.profileSelected
                                  ? null
                                  : navigation.onProfile,
                              selected: navigation.profileSelected,
                            ),
                        ],
                      ),
                    ),
                  ),
            destinations: [
              for (final index in listed)
                NavigationRailDestination(
                  icon: Icon(destinations[index].icon),
                  label: FixedText(destinations[index].label),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lebar maksimum isi slot `leading`.
///
/// NavigationRail yang extended memakai `minExtendedWidth` 256 secara bawaan;
/// dikurangi padding horizontal 12 di kedua sisi, isinya mendapat 232.
const double _leadingMaxWidth = 232;

/// Penanda bank sampah pada kepala rail.
///
/// Pada rail yang extended nama ditulis penuh; pada rail collapsed lebarnya
/// hanya cukup untuk inisial, dan nama penuh dipasang sebagai tooltip supaya
/// konteksnya tidak hilang sama sekali.
class _RailHeader extends StatelessWidget {
  const _RailHeader({
    required this.label,
    required this.initials,
    this.logoUrl,
    required this.extended,
    this.onHome,
    this.onAddTransaction,
    this.transactionSelected = false,
    this.onRiwayat,
    this.riwayatSelected = false,
  });

  final String label;
  final String initials;

  /// Logo tersimpan bank sampah; null/kosong menggambar inisial.
  final String? logoUrl;
  final bool extended;
  final VoidCallback? onHome;
  final VoidCallback? onAddTransaction;
  final bool transactionSelected;
  final VoidCallback? onRiwayat;
  final bool riwayatSelected;

  Widget _badgeText(String text) => Center(
        child: Text(
          text,
          style: AppTextStyle.extraSmall.copyWith(
            color: Colors.white,
            fontWeight: AppFontWeight.semibold,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      height: 36,
      width: 36,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.greenDark,
        shape: BoxShape.circle,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (logoUrl?.isNotEmpty ?? false)
            ClipOval(
              child: Image.network(
                logoUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _badgeText(initials),
              ),
            )
          else
            _badgeText(initials),
        ],
      ),
    );

    final logo = RevealInReplay(
      child: Image.asset(
        'assets/logo.png',
        key: RoleNavigationRail.logoKey,
        width: extended ? 44 : 40,
        height: extended ? 44 : 40,
        semanticLabel: 'PILAH',
      ),
    );

    final bank = extended
        // Slot `leading` pada NavigationRail memberi constraint lebar tak
        // terbatas karena ia shrink-wrap isinya. Flex tidak dapat bekerja di
        // bawah constraint tak terbatas, jadi lebar dibatasi lebih dulu;
        // tanpa ini Row dengan Flexible melempar saat layout.
        ? ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _leadingMaxWidth),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                badge,
                const SizedBox(width: 12),
                // Nama panjang menyusut dan dipotong, bukan overflow.
                Flexible(
                  child: Text(
                    label,
                    style: AppTextStyle.small.copyWith(
                      fontWeight: AppFontWeight.semibold,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          )
        : Tooltip(message: label, child: badge);

    // Brand dan pembatas selebar header, supaya area hover logo sepanjang
    // sidebar. Pada rail sempit hanya selebar logo.
    final headerWidth = extended ? _leadingMaxWidth : 48.0;

    return Padding(
      // Dengan menu Transaksi, baris terakhirnya langsung disusul destinasi:
      // NavigationRail sudah memberi jarak atas sendiri, jadi tidak ada
      // jarak bawah tambahan di sini.
      padding:
          EdgeInsets.fromLTRB(12, 16, 12, onAddTransaction == null ? 16 : 0),
      child: Column(
        crossAxisAlignment:
            extended ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Semantics(
            button: true,
            label: 'Ke beranda',
            excludeSemantics: true,
            child: SizedBox(
              width: headerWidth,
              child: InkWell(
                key: RoleNavigationRail.brandKey,
                onTap: onHome,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: extended
                      ? Row(mainAxisSize: MainAxisSize.min, children: [
                          logo,
                          const SizedBox(width: 8),
                          FixedText('PILAH',
                              style: AppTextStyle.headline1.copyWith(
                                color: AppColors.black,
                                fontWeight: AppFontWeight.bold,
                              )),
                        ])
                      : logo,
                ),
              ),
            ),
          ),
          // Lebar dibatasi: slot leading memberi constraint tak terbatas.
          SizedBox(
            width: headerWidth,
            child: const Divider(
              key: RoleNavigationRail.headerDividerKey,
              height: 33,
              color: AppColors.border,
            ),
          ),
          bank,
          if (extended) ...[
            const SizedBox(height: 24),
            FixedText('MENU',
                style: AppTextStyle.extraSmall.copyWith(
                  color: AppColors.grey100,
                  fontWeight: AppFontWeight.semibold,
                  letterSpacing: 0.8,
                )),
          ],
          if (onAddTransaction != null) ...[
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: headerWidth,
              child: RoleTransactionMenu(
                onSetoran: onAddTransaction!,
                onRiwayat: onRiwayat,
                compact: !extended,
                selected: transactionSelected,
                riwayatSelected: riwayatSelected,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Akun yang sedang masuk, menempel di dasar rail.
///
/// Pada rail yang sempit avatar dengan nama sebagai tooltip, dan label
/// "Profil" di bawahnya bila [showCaption].
class _ProfileFooter extends StatelessWidget {
  const _ProfileFooter({
    required this.name,
    required this.email,
    required this.extended,
    required this.showCaption,
    required this.onTap,
    required this.selected,
  });

  final bool selected;
  final String name;
  final String email;
  final bool extended;
  final bool showCaption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final avatar = CircleAvatar(
      radius: 18,
      backgroundColor: AppColors.greenDark,
      child: Text(
        initialsOf(name),
        style: AppTextStyle.extraSmall.copyWith(
          color: Colors.white,
          fontWeight: AppFontWeight.semibold,
        ),
      ),
    );

    // Garis tepi saja, tanpa isi: ripple InkWell digambar di Material di
    // bawahnya, dan isi yang menutupinya akan menyembunyikan ripple itu.
    final card = DecoratedBox(
      key: RoleNavigationRail.profileCardKey,
      decoration: BoxDecoration(
        color: selected ? AppColors.greenLight : null,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: InkWell(
        key: RoleNavigationRail.profileKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: extended
            ? ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _leadingMaxWidth),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(children: [
                    avatar,
                    const SizedBox(width: 12),
                    Expanded(child: ProfileEntryLabel(name: name)),
                    ProfileEntryLabel.chevron,
                  ]),
                ),
              )
            // Rail sempit: cukup satu kata di bawah avatar, seperti label
            // menu di atasnya.
            : Padding(
                padding: const EdgeInsets.all(4),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Tooltip(message: name, child: avatar),
                  if (showCaption) ...[
                    const SizedBox(height: AppSpacing.xs),
                    FixedText(
                      ProfileEntryLabel.shortLabel,
                      style: AppTextStyle.small.copyWith(
                        color: AppColors.inkSoft,
                        fontWeight: AppFontWeight.medium,
                      ),
                    ),
                  ],
                ]),
              ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Semantics(
        button: true,
        label: ProfileEntryLabel.semanticsLabel(name: name, email: email),
        excludeSemantics: true,
        // Email tidak lagi jadi baris kartu ("Profil saya" menggantikannya),
        // tetapi tetap terbaca saat kursor diarahkan ke kartu, dan pembaca
        // layar mendengarnya lewat label di atas.
        child: extended && email.isNotEmpty
            ? Tooltip(message: email, child: card)
            : card,
      ),
    );
  }
}
