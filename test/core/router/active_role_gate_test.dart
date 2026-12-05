import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/router/app_router_config.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/services/di.dart';
import '../../support/auth_support.dart';

void main() {
  testWidgets('pending role selection stays gated when another URL is opened',
      (tester) async {
    di.registerSingleton<InviteTokenStore>(InviteTokenStore());
    addTearDown(() => di.unregister<InviteTokenStore>());
    final auth = TestAuthenticationNotifier(
        initialState: RoleSelectionRequired(
      authEntity: account(roles: ['pengelola', 'nasabah']),
    ));
    final router = AppRouterConfig.getRouter();
    router.go('/forgot_password');
    await tester.pumpWidget(ProviderScope(overrides: [
      authenticationProvider.overrideWith(() => auth),
    ], child: MaterialApp.router(routerConfig: router)));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/select-role');
    expect(find.text('Masuk sebagai'), findsOneWidget);
  });
}
