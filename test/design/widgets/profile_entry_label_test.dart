import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'package:pilah_mobile/design/widgets/profile_entry_label.dart';

void main() {
  group('the screen-reader label', () {
    test('names the card, the person and their email', () {
      expect(
        ProfileEntryLabel.semanticsLabel(
            name: 'Sari Dewi', email: 'sari@example.test'),
        'Buka profil, Sari Dewi, sari@example.test',
      );
    });

    // An account can reach the shell before its email is known; the label
    // must not end in a dangling comma then.
    test('leaves the email out when there is none', () {
      expect(ProfileEntryLabel.semanticsLabel(name: 'Sari Dewi'),
          'Buka profil, Sari Dewi');
    });
  });

  testWidgets('shows the name masked and "Profil saya" revealed',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: ProfileEntryLabel(name: 'Sari Dewi')),
    ));

    Finder revealed(String text) => find.ancestor(
        of: find.text(text), matching: find.byType(RevealInReplay));
    expect(find.text('Sari Dewi'), findsOneWidget);
    expect(revealed('Sari Dewi'), findsNothing);
    expect(revealed(ProfileEntryLabel.label), findsOneWidget);
  });
}
