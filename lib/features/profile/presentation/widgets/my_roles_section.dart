import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/bases/widgets/custom_status_badge.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/authentication/application/role_gain.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/register_bank_sampah_screen.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/register_nasabah_screen.dart';

/// "Role saya" on the profile (PIL-543): the roles this account holds, and the
/// way to take on the one it lacks.
///
/// A Pengurus can register as a Nasabah; a Nasabah can become a Pengurus by
/// registering a bank sampah, or by opening an invite link from the Pengurus
/// Utama. There is no endpoint that adds a role by itself: the server adds it
/// when one of those flows succeeds (PIL-541, PIL-542), and the app reloads the
/// account to see it ([reloadOwnedRoles]). So an action is only offered for a
/// role the account does not have, and an account with both gets the list alone;
/// switching between them stays where it was, on the account card.
///
/// Superadmin and a signed-out visitor get nothing.
class MyRolesSection extends ConsumerWidget {
  const MyRolesSection({super.key});

  static const _pengurus = 'pengelola';
  static const _nasabah = 'nasabah';

  /// Whether [auth] gets the section at all, so a page can leave out the gap
  /// around it as well.
  static bool appliesTo(AuthEntity? auth) =>
      auth != null && const [_pengurus, _nasabah].contains(auth.role);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authenticationProvider);
    final auth = state is Authenticated ? state.authEntity : null;
    if (auth == null || !appliesTo(auth)) return const SizedBox.shrink();
    final owned = auth.ownedRoles;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Role saya', style: AppTextStyle.title1),
          const SizedBox(height: AppSpacing.md),
          if (owned.contains(_pengurus))
            _RoleRow(
              leading: const Icon(Icons.storefront_outlined,
                  color: AppColors.greenDark, size: 22),
              role: _pengurus,
              badge: _badgeFor(auth, _pengurus),
            ),
          if (owned.contains(_nasabah))
            _RoleRow(
              leading: const Icon(Icons.person_outline,
                  color: AppColors.greenDark, size: 22),
              role: _nasabah,
              badge: _badgeFor(auth, _nasabah),
            ),
          if (!owned.contains(_nasabah))
            const _RoleOffer(
              description:
                  'Ajukan keanggotaan ke sebuah bank sampah untuk menabung '
                  'sebagai Nasabah. Pengajuanmu ditinjau pengurus bank sampah '
                  'itu.',
              action: 'Daftar sebagai Nasabah',
              location: RegisterNasabahScreen.additionalRoute,
            ),
          if (!owned.contains(_pengurus))
            const _RoleOffer(
              description:
                  'Daftarkan bank sampahmu untuk ditinjau Admin PILAH. Sudah '
                  'punya tautan undangan dari Pengurus Utama? Buka tautan itu '
                  'di perangkat ini untuk bergabung ke bank sampah yang sudah '
                  'ada.',
              action: 'Jadi Pengurus',
              location: RegisterBankSampahScreen.route,
            ),
        ],
      ),
    );
  }

  /// "Aktif" beside the role this session runs as.
  ///
  /// Nothing says more than that: `bank_sampah_status` in the session describes
  /// the bank of the *active* role (a Nasabah session reports its membership
  /// bank, not a Pengurus bank still under review), so it cannot label the
  /// other role's row.
  static CustomStatusBadge? _badgeFor(AuthEntity auth, String role) =>
      auth.role == role ? const CustomStatusBadge(statusText: 'Aktif') : null;
}

class _RoleRow extends StatelessWidget {
  const _RoleRow({required this.leading, required this.role, this.badge});

  final Widget leading;
  final String role;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          leading,
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              roleLabel(role),
              style: const TextStyle(
                fontSize: AppFontSize.lg,
                fontWeight: AppFontWeight.semibold,
                color: AppColors.black,
              ),
            ),
          ),
          if (badge != null) badge!,
        ],
      ),
    );
  }
}

class _RoleOffer extends StatelessWidget {
  const _RoleOffer({
    required this.description,
    required this.action,
    required this.location,
  });

  final String description;
  final String action;
  final String location;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: AppSpacing.lg),
          // "Tambah peran" so this half is not read as another way to switch:
          // it registers for a role the account does not have yet.
          Text('Tambah peran',
              style: AppTextStyle.small.copyWith(
                color: AppColors.black,
                fontWeight: AppFontWeight.semibold,
              )),
          const SizedBox(height: AppSpacing.sm),
          Text(
            description,
            style: AppTextStyle.small.copyWith(
              color: AppColors.inkSoft,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: action,
            variant: AppButtonVariant.outlined,
            onPressed: () => context.push(location),
          ),
        ],
      ),
    );
  }
}
