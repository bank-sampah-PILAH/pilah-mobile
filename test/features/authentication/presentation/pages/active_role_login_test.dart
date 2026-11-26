import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/login_page.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import '../../../../support/auth_support.dart';
import '../../../../support/pump_app.dart';
import '../providers/multi_role_provider_test.dart' show account;

void main() {
  testWidgets('login sends a multi-role account to active-role selection',
      (tester) async {
    final auth = TestAuthenticationNotifier();
    await pumpRouted(
      tester,
      const LoginPage(debugShowDemoLogin: false),
      extraRoutes: ['/select-role', '/dashboard'],
      size: const Size(390, 844),
      wrap: (app) => ProviderScope(overrides: [
        authenticationProvider.overrideWith(() => auth),
      ], child: app),
    );
    auth.setStateForTest(RoleSelectionRequired(
      authEntity: account(roles: ['pengelola', 'nasabah']),
    ));
    await tester.pumpAndSettle();
    expect(find.text('route:/select-role'), findsOneWidget);
    expect(find.text('route:/dashboard'), findsNothing);
  });
}
