import 'package:flutter/material.dart';
import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';

/// What the profile card at the foot of the web rail and drawer says: the
/// name, then what the card opens.
///
/// Usability test, 4 Dec 2026: with an avatar, a name and an email, clients did
/// not read the card as something to click, so they never found the profile or
/// the role switch behind it. They pointed at WhatsApp, whose own entry says
/// "You". The second line now says "Profil saya", in the link green, and the
/// email moves to the card's tooltip.
///
/// The label is fixed wording, so the screen recording shows it; the name
/// stays masked.
class ProfileEntryLabel extends StatelessWidget {
  const ProfileEntryLabel({super.key, required this.name});

  /// The card's second line.
  static const label = 'Profil saya';

  /// Under the avatar on the narrow rail, where a line has room for one word.
  static const shortLabel = 'Profil';

  /// The card ends in this, as a row that leads somewhere does.
  static const chevron =
      Icon(Icons.chevron_right, size: 20, color: AppColors.inkSoft);

  /// What a screen reader announces for the whole card.
  ///
  /// The card merges its children with `excludeSemantics`, which also drops
  /// the email tooltip, so the email that used to be a visible line is named
  /// here instead.
  static String semanticsLabel({required String name, String email = ''}) =>
      email.isEmpty ? 'Buka profil, $name' : 'Buka profil, $name, $email';

  final String name;

  @override
  Widget build(BuildContext context) => Column(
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
          FixedText(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.extraSmall.copyWith(
              fontWeight: AppFontWeight.semibold,
              color: AppColors.greenDark,
            ),
          ),
        ],
      );
}
