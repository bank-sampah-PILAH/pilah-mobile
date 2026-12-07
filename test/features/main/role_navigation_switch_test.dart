import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/design/widgets/app_icon_button.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_navigation_config.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_navigation_drawer.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_navigation_rail.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/role_switcher.dart';

import '../../support/pump_app.dart';

/// Fix 2 of the role-switch clarity work: the switch used to live only on the
/// profile page, with no entry in the navigation, so a web user looking for an
/// account menu never found the one control that changes the whole app. The
/// rail and the drawer now state the active role and offer the other one.
///
/// The widgets stay pure: the shell reads the session and the coordinator and
/// passes the answer down through [RoleNavigationConfig], so a single-role
/// shell renders nothing here.
void main() {
  RoleNavigationConfig config({
    String? role = 'pengelola',
    String? target,
    VoidCallback? onSwitch,
    bool switching = false,
  }) =>
      RoleNavigationConfig(
        role: role,
        currentIndex: 0,
        onSelected: (_) {},
        profileName: 'Siti Aminah',
        profileEmail: 'siti@example.test',
        switchRoleTarget: target,
        onSwitchRole: onSwitch,
        switchingRole: switching,
      );

  group('the rail', () {
    Future<void> pumpRail(
      WidgetTester tester,
      RoleNavigationConfig navigation, {
      Size window = const Size(1440, 900),
    }) =>
        pumpRouted(
          tester,
          Scaffold(
            body: Row(children: [
              RoleNavigationRail(navigation: navigation),
              const Expanded(child: SizedBox.shrink()),
            ]),
          ),
          size: window,
        );

    testWidgets('offers nothing when the account holds one role',
        (tester) async {
      await pumpRail(tester, config());
      expect(find.byKey(RoleSwitchNavTile.tileKey), findsNothing);
      expect(find.textContaining('Ganti ke'), findsNothing);
    });

    testWidgets('offers nothing when the shell gives no action',
        (tester) async {
      await pumpRail(tester, config(target: 'nasabah'));
      expect(find.byKey(RoleSwitchNavTile.tileKey), findsNothing);
    });

    testWidgets('names the active role and switches to the other one',
        (tester) async {
      var switched = 0;
      await pumpRail(
          tester, config(target: 'nasabah', onSwitch: () => switched++));
      expect(find.text('Peran aktif'), findsOneWidget);
      expect(find.text('Pengurus'), findsOneWidget);
      await tester.tap(find.byKey(RoleSwitchNavTile.buttonKey));
      await tester.pump();
      expect(switched, 1);
    });

    testWidgets('locks the action while a switch is in flight', (tester) async {
      await pumpRail(
        tester,
        config(
            target: 'nasabah',
            onSwitch: () => fail('a busy switcher must not fire again'),
            switching: true),
      );
      final button =
          tester.widget<AppButton>(find.byKey(RoleSwitchNavTile.buttonKey));
      expect(button.onPressed, isNull);
      expect(button.isLoading, isTrue);
    });

    /// `NavigationRail` does not scroll its destinations, so everything in its
    /// column competes for the window's height. On a laptop-height viewport
    /// the card gives up its caption and keeps its action, which is what the
    /// rail cannot do without.
    testWidgets('drops the caption, not the action, on a short window',
        (tester) async {
      var switched = 0;
      await pumpRail(
        tester,
        config(target: 'nasabah', onSwitch: () => switched++),
        window: const Size(1440, 680),
      );

      expect(find.text('Peran aktif'), findsNothing);
      await tester.tap(find.byKey(RoleSwitchNavTile.buttonKey));
      await tester.pump();
      expect(switched, 1);
      expect(
          tester
              .widget<AppButton>(find.byKey(RoleSwitchNavTile.buttonKey))
              .label,
          'Ganti ke Nasabah');
    });

    testWidgets('shrinks to an icon with a tooltip on the collapsed rail',
        (tester) async {
      var switched = 0;
      await pumpRail(
        tester,
        config(target: 'nasabah', onSwitch: () => switched++),
        window: const Size(820, 900),
      );
      final button =
          tester.widget<AppIconButton>(find.byKey(RoleSwitchNavTile.buttonKey));
      expect(button.tooltip, 'Ganti ke Nasabah');
      // The caption has no room on a collapsed rail; the tooltip carries it,
      // and AppIconButton reads it out as its own semantics label.
      expect(find.text('Peran aktif'), findsNothing);
      await tester.tap(find.byKey(RoleSwitchNavTile.buttonKey));
      await tester.pump();
      expect(switched, 1);
    });
  });

  group('the drawer', () {
    testWidgets('a Nasabah session is offered the Pengurus role',
        (tester) async {
      var switched = 0;
      await pumpRouted(
        tester,
        Scaffold(
          drawer: RoleNavigationDrawer(
            navigation: config(
                role: 'nasabah',
                target: 'pengelola',
                onSwitch: () => switched++),
          ),
          body: Builder(
            builder: (context) => IconButton(
              icon: const Icon(Icons.menu),
              onPressed: Scaffold.of(context).openDrawer,
            ),
          ),
        ),
        size: const Size(420, 900),
      );
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      expect(find.text('Peran aktif'), findsOneWidget);
      expect(find.text('Nasabah'), findsOneWidget);
      await tester.tap(find.byKey(RoleSwitchNavTile.buttonKey));
      await tester.pumpAndSettle();
      expect(switched, 1);
      // The drawer closes first: the switch navigates underneath it, and the
      // sheet would otherwise sit over the new role's page.
      expect(find.byKey(RoleSwitchNavTile.buttonKey), findsNothing);
    });

    /// The menu is an `Expanded(ListView)`, so it was always safe. The role
    /// card and the profile card underneath it were not: as fixed siblings of
    /// the same Column they had no give, so a browser window that is narrow
    /// *and* short overflowed the column and clipped both -- silently, in a
    /// release build. They share a scrollable slot now, so the foot of the
    /// drawer gives way instead of overflowing.
    testWidgets('a narrow and short drawer clips nothing', (tester) async {
      await pumpRouted(
        tester,
        Scaffold(
          drawer: RoleNavigationDrawer(
            navigation:
                config(role: 'nasabah', target: 'pengelola', onSwitch: () {}),
          ),
          body: Builder(
            builder: (context) => IconButton(
              icon: const Icon(Icons.menu),
              onPressed: Scaffold.of(context).openDrawer,
            ),
          ),
        ),
        size: const Size(500, 300),
      );
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // Both cards are still mounted, and the foot scrolls to reach them.
      expect(find.byKey(RoleSwitchNavTile.tileKey), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(RoleNavigationDrawer.profileCardKey),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.byKey(RoleNavigationDrawer.profileCardKey), findsOneWidget);
    });

    testWidgets('a single-role drawer is untouched', (tester) async {
      await pumpRouted(
        tester,
        Scaffold(
          drawer: RoleNavigationDrawer(navigation: config()),
          body: Builder(
            builder: (context) => IconButton(
              icon: const Icon(Icons.menu),
              onPressed: Scaffold.of(context).openDrawer,
            ),
          ),
        ),
        size: const Size(420, 900),
      );
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      expect(find.byKey(RoleSwitchNavTile.tileKey), findsNothing);
    });
  });
}
