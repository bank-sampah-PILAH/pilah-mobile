import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_navigation_config.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_navigation_drawer.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_navigation_rail.dart';

import '../../support/pump_app.dart';

/// Usability test, 4 Dec 2026: clients did not see the profile card at the foot
/// of the web navigation as something to click (an avatar, a name and an email,
/// nothing else), so they never found the profile, and the role switch behind
/// it. They pointed at WhatsApp, whose own entry says "You". The card now says
/// what it opens, "Profil saya", and ends in a chevron.
void main() {
  var profileTaps = 0;

  RoleNavigationConfig config({
    String role = 'pengelola',
    String? switchTo,
  }) =>
      RoleNavigationConfig(
        role: role,
        currentIndex: 0,
        profileName: 'Sari Dewi',
        profileEmail: 'sari@example.test',
        onProfile: () => profileTaps++,
        onSelected: (_) {},
        // What a Pengurus rail carries above its menu in the shell. Without
        // them the rail is shorter than the real one and a short window would
        // not overflow here at all.
        bankSampahNama: 'Bank Sampah Melati Bersih',
        onHome: () {},
        onAddTransaction: role == 'pengelola' ? () {} : null,
        switchRoleTarget: switchTo,
        onSwitchRole: switchTo == null ? null : () {},
      );

  Finder revealed(Finder text) =>
      find.ancestor(of: text, matching: find.byType(RevealInReplay));

  Future<void> pumpRail(
    WidgetTester tester,
    Size window, {
    String role = 'pengelola',
    String? switchTo,
  }) {
    profileTaps = 0;
    return pumpRouted(
      tester,
      Scaffold(
        body: Row(children: [
          RoleNavigationRail(
              navigation: config(role: role, switchTo: switchTo)),
          const Expanded(child: SizedBox.shrink()),
        ]),
      ),
      size: window,
    );
  }

  Future<void> pumpDrawer(WidgetTester tester) {
    profileTaps = 0;
    return pumpRouted(
      tester,
      Scaffold(body: RoleNavigationDrawer(navigation: config())),
      size: const Size(390, 844),
    );
  }

  group('the rail profile card', () {
    testWidgets('says it opens your profile and ends in a chevron',
        (tester) async {
      await pumpRail(tester, const Size(1440, 900));

      final card = find.byKey(RoleNavigationRail.profileKey);
      expect(find.descendant(of: card, matching: find.text('Sari Dewi')),
          findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Profil saya')),
          findsOneWidget);
      expect(
          find.descendant(of: card, matching: find.byIcon(Icons.chevron_right)),
          findsOneWidget);
    });

    testWidgets('keeps the email for a hover, not a line of the card',
        (tester) async {
      await pumpRail(tester, const Size(1440, 900));

      expect(find.text('sari@example.test'), findsNothing);
      expect(find.byTooltip('sari@example.test'), findsOneWidget);
    });

    testWidgets('names itself under the avatar on the narrow rail',
        (tester) async {
      await pumpRail(tester, const Size(700, 900));

      final card = find.byKey(RoleNavigationRail.profileKey);
      expect(find.descendant(of: card, matching: find.text('Profil')),
          findsOneWidget);
      await tester
          .tap(find.descendant(of: card, matching: find.text('Profil')));
      expect(profileTaps, 1);
    });

    testWidgets('shows its label in the screen recording, not the name',
        (tester) async {
      await pumpRail(tester, const Size(1440, 900));

      expect(revealed(find.text('Profil saya')), findsOneWidget);
      expect(revealed(find.text('Sari Dewi')), findsNothing);
    });

    // Tristan's review: the email moved from a line of the card to a hover
    // tooltip, and the card's `excludeSemantics` hides that tooltip, so a
    // screen reader lost the email the card used to show.
    testWidgets('still tells a screen reader the email', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpRail(tester, const Size(1440, 900));

      expect(
          find.bySemanticsLabel(RegExp('sari@example\\.test')), findsOneWidget);
      handle.dispose();
    });

    // Gabriel's measurement: NavigationRail does not scroll, so on a
    // dual-role Pengurus at 820 x 680 the caption under the avatar pushed the
    // rail's foot 1 px past the window (21 px at 660). Below the rail's
    // caption height the caption goes, as the role card's "Peran aktif" line
    // does; the tooltip still names the card.
    testWidgets('drops the narrow-rail caption on a short window',
        (tester) async {
      await pumpRail(tester, const Size(820, 680), switchTo: 'nasabah');

      final card = find.byKey(RoleNavigationRail.profileKey);
      expect(find.descendant(of: card, matching: find.text('Profil')),
          findsNothing);
      expect(find.byTooltip('Sari Dewi'), findsOneWidget);
      await tester.tap(card);
      expect(profileTaps, 1);
    });

    testWidgets('keeps the narrow-rail caption where it fits', (tester) async {
      await pumpRail(tester, const Size(820, 900), switchTo: 'nasabah');

      final card = find.byKey(RoleNavigationRail.profileKey);
      expect(find.descendant(of: card, matching: find.text('Profil')),
          findsOneWidget);
      // The narrow card is an avatar over one word, the way the menu above it
      // reads; a chevron belongs to the wide card's row only.
      expect(
          find.descendant(of: card, matching: find.byIcon(Icons.chevron_right)),
          findsNothing);
    });

    // Aldo's review: a Nasabah rail already has a "Profil" destination, so on
    // the narrow rail the caption made two entries with the same word.
    testWidgets('says "Profil" once on a Nasabah narrow rail', (tester) async {
      await pumpRail(tester, const Size(820, 900), role: 'nasabah');

      expect(find.text('Profil'), findsOneWidget);
      final card = find.byKey(RoleNavigationRail.profileKey);
      expect(find.descendant(of: card, matching: find.text('Profil')),
          findsNothing);
    });
  });

  group('the drawer profile card', () {
    testWidgets('says it opens your profile and ends in a chevron',
        (tester) async {
      await pumpDrawer(tester);

      final card = find.byKey(RoleNavigationDrawer.profileCardKey);
      expect(find.descendant(of: card, matching: find.text('Sari Dewi')),
          findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Profil saya')),
          findsOneWidget);
      expect(
          find.descendant(of: card, matching: find.byIcon(Icons.chevron_right)),
          findsOneWidget);
      expect(find.text('sari@example.test'), findsNothing);
      expect(revealed(find.text('Profil saya')), findsOneWidget);
    });

    testWidgets('opens the profile from its label', (tester) async {
      await pumpDrawer(tester);

      await tester.tap(find.text('Profil saya'));
      expect(profileTaps, 1);
    });

    testWidgets('keeps the email for a long press and a screen reader',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpDrawer(tester);

      expect(find.byTooltip('sari@example.test'), findsOneWidget);
      expect(
          find.bySemanticsLabel(RegExp('sari@example\\.test')), findsOneWidget);
      handle.dispose();
    });
  });
}
