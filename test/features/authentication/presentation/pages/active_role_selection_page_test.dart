import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/active_role_selection_page.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import '../../../../support/auth_support.dart';
import '../../../../support/pump_app.dart';
import '../providers/multi_role_provider_test.dart' show account;

void main() {
  testWidgets('offers only the roles assigned to the account', (tester) async {
    final auth = TestAuthenticationNotifier(initialState: RoleSelectionRequired(
      authEntity: account(role: 'nasabah', roles: ['nasabah', 'superadmin']),
    ));
    await pumpRouted(tester, const ActiveRoleSelectionPage(),
      size: const Size(390, 844),
      wrap: (app) => ProviderScope(overrides: [
        authenticationProvider.overrideWith(() => auth),
      ], child: app),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nasabah'), findsOneWidget);
    expect(find.text('Super Admin'), findsOneWidget);
    expect(find.text('Pengurus Bank Sampah'), findsNothing);
  });
}
