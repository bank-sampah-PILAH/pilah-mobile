import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/preview/preview_authentication.dart';

void main() {
  test('preview restores, refreshes and logs out the offline session',
      () async {
    final container = ProviderContainer(
      overrides: [
        authenticationProvider
            .overrideWith(createPreviewAuthenticationNotifier),
      ],
    );
    addTearDown(container.dispose);
    final states = <AuthenticationStates>[];
    final subscription = container.listen(authenticationProvider, (_, next) {
      states.add(next);
    });
    addTearDown(subscription.close);

    expect(container.read(authenticationProvider), isA<Authenticated>());
    expect((container.read(authenticationProvider) as Authenticated).authEntity,
        PreviewAuthenticationSession.auth);
    // The preview account holds one role, so its session answers the restore's
    // role question without ever showing the picker.
    expect(
        await PreviewAuthenticationSession().isActiveRoleConfirmed(), isTrue);

    await container.read(authenticationProvider.notifier).refreshUser();
    await container.read(authenticationProvider.notifier).logout();
    expect(container.read(authenticationProvider), isA<Unauthenticated>());

    await container.read(authenticationProvider.notifier).checkSession();
    expect(container.read(authenticationProvider), isA<Unauthenticated>());
    expect(states, contains(isA<Unauthenticated>()));
  });

  test('preview discard registration ends the offline session', () async {
    final container = ProviderContainer(
      overrides: [
        authenticationProvider
            .overrideWith(createPreviewAuthenticationNotifier),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authenticationProvider.notifier).discardRegistration();

    expect(container.read(authenticationProvider), isA<Unauthenticated>());
    await container.read(authenticationProvider.notifier).checkSession();
    expect(container.read(authenticationProvider), isA<Unauthenticated>(),
        reason: 'the discarding cleared the preview session for good');
  });
}
