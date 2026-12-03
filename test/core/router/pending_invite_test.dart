import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/core/router/pending_invite.dart';
import 'package:pilah_mobile/services/di.dart';

void main() {
  setUp(() {
    if (di.isRegistered<InviteTokenStore>()) {
      di.unregister<InviteTokenStore>();
    }
    di.registerSingleton<InviteTokenStore>(InviteTokenStore());
  });

  tearDown(() {
    if (di.isRegistered<InviteTokenStore>()) {
      di.unregister<InviteTokenStore>();
    }
  });

  group('InviteTokenStore change notification', () {
    test('announces a token arriving and a token being spent', () {
      final store = di<InviteTokenStore>();
      var notifications = 0;
      store.addListener(() => notifications++);

      store.save('invite-token-abc');
      expect(notifications, 1,
          reason: 'a screen already on top has no other way to learn the app '
              'just entered invite mode');

      store.clear();
      expect(notifications, 2);
    });

    test('stays quiet when nothing actually changed', () {
      final store = di<InviteTokenStore>()..save('invite-token-abc');
      var notifications = 0;
      store.addListener(() => notifications++);

      store.save('invite-token-abc');
      store.save('   ');
      expect(notifications, 0);

      store.clear();
      store.clear();
      expect(notifications, 1);
    });
  });

  group('resolvePendingInvite', () {
    test('is null with no token banked', () {
      expect(
          resolvePendingInvite(step: 'dashboard', role: 'pengelola'), isNull);
    });

    test('points a pengelola at the screen that can redeem the token', () {
      di<InviteTokenStore>().save('invite-token-abc');

      expect(
        resolvePendingInvite(step: 'dashboard', role: 'pengelola'),
        '/invite-processing',
      );
      expect(
        resolvePendingInvite(step: 'complete_profile', role: 'pengelola'),
        '/complete-profile',
      );
      expect(
        di<InviteTokenStore>().hasToken,
        isTrue,
        reason: 'the token is only spent by the screen that redeems it',
      );
    });

    test('points an onboarded nasabah at the gate and keeps the token', () {
      di<InviteTokenStore>().save('invite-token-abc');

      expect(
        resolvePendingInvite(step: 'nasabah_dashboard', role: 'nasabah'),
        '/invite-processing',
        reason: 'POST /invites/accept takes a Nasabah session (PIL-542)',
      );
      expect(di<InviteTokenStore>().hasToken, isTrue);
    });

    test('discards a token a nasabah still mid-onboarding cannot spend', () {
      for (final step in ['register_nasabah', 'complete_profile']) {
        di<InviteTokenStore>().save('invite-token-abc');

        expect(resolvePendingInvite(step: step, role: 'nasabah'), isNull);
        expect(di<InviteTokenStore>().hasToken, isFalse, reason: step);
      }
    });

    test('discards a token a role that cannot redeem has no use for', () {
      for (final role in ['superadmin', 'nasabah']) {
        di<InviteTokenStore>().save('invite-token-abc');

        expect(
          resolvePendingInvite(step: 'dashboard', role: role),
          isNull,
          reason: '$role has no invite to redeem at this step',
        );
        expect(
          di<InviteTokenStore>().hasToken,
          isFalse,
          reason: 'the rejected invite must not follow the next account',
        );
      }
    });

    test('the role gate wins even if the step can otherwise redeem', () {
      di<InviteTokenStore>().save('invite-token-abc');

      expect(
        resolvePendingInvite(step: 'complete_profile', role: 'nasabah'),
        isNull,
      );
      expect(di<InviteTokenStore>().hasToken, isFalse);
    });

    test('keeps the token when the role is missing or unknown', () {
      for (final role in [null, 'future_role']) {
        di<InviteTokenStore>().save('invite-token-abc');

        expect(
          resolvePendingInvite(step: 'dashboard', role: role),
          isNull,
        );
        expect(
          di<InviteTokenStore>().hasToken,
          isTrue,
          reason: 'the token should remain until the role is known',
        );
        di<InviteTokenStore>().clear();
      }
    });
  });
}
