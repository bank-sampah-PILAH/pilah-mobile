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

  RoleNavigationConfig config() => RoleNavigationConfig(
        role: 'pengelola',
        currentIndex: 0,
        profileName: 'Sari Dewi',
        profileEmail: 'sari@example.test',
        onProfile: () => profileTaps++,
        onSelected: (_) {},
      );

  Finder revealed(Finder text) =>
      find.ancestor(of: text, matching: find.byType(RevealInReplay));

  Future<void> pumpRail(WidgetTester tester, Size window) {
    profileTaps = 0;
    return pumpRouted(
      tester,
      Scaffold(
        body: Row(children: [
          RoleNavigationRail(navigation: config()),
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
  });
}
