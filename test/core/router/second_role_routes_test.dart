import '../../support/stub_api.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/router/app_router_config.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/features/authentication/application/role_switch_coordinator.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/role_switch_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/providers/nasabah_approval_provider.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/states/nasabah_approval_state.dart';
import 'package:pilah_mobile/features/beranda/data/nasabah_repository.dart';
import 'package:pilah_mobile/features/onboarding/presentation/providers/onboarding_provider.dart';
import 'package:pilah_mobile/features/pengumuman/data/nasabah_pengumuman_repository.dart';
import 'package:pilah_mobile/features/profile/presentation/providers/profile_provider.dart';
import 'package:pilah_mobile/preview/preview_nasabah_repository.dart';
import 'package:pilah_mobile/services/di.dart';

import '../../support/auth_support.dart';
import '../../support/nasabah_approval_support.dart';
import '../../support/onboarding_support.dart';
import '../../support/profile_support.dart';
import '../../support/pump_app.dart';

/// PIL-543: whether the router lets an account whose session is one role walk
/// the flows that add the other (PIL-541, PIL-542), against the real router.
///
/// One test, because [AppRouterConfig.getRouter] is a single static router that
/// the test disposes.
void main() {
  const nasabah = AuthEntity(
    id: 'u1',
    name: 'Siti Aminah',
    email: 'siti@example.test',
    photoUrl: '',
    token: 't',
    role: 'nasabah',
    roles: ['nasabah'],
    nextStep: 'nasabah_dashboard',
  );
  const pengurus = AuthEntity(
    id: 'u2',
    name: 'Budi',
    email: 'budi@example.test',
    photoUrl: '',
    token: 't',
    role: 'pengelola',
    roles: ['pengelola'],
    nextStep: 'dashboard',
    bankSampahStatus: 'active',
  );

  setUp(() {
    if (di.isRegistered<InviteTokenStore>()) {
      di.unregister<InviteTokenStore>();
    }
    if (di.isRegistered<NasabahRepository>()) {
      di.unregister<NasabahRepository>();
    }
    di.registerSingleton<InviteTokenStore>(InviteTokenStore());
    di.registerSingleton<NasabahRepository>(PreviewNasabahRepository());
    final pengumumanApi = StubApi();
    pengumumanApi.on('GET', '/api/v1/nasabah/me/pengumuman/beranda',
        json: {'items': [], 'unread_count': 0});
    di.registerSingleton<NasabahPengumumanRepository>(
        NasabahPengumumanRepository(pengumumanApi.network));
  });

  tearDown(() {
    di.unregister<InviteTokenStore>();
    di.unregister<NasabahRepository>();
    di.unregister<NasabahPengumumanRepository>();
  });

  testWidgets(
      'a Nasabah session reaches bank registration and redeems an invite, '
      'and a Pengurus session reaches the nasabah form', (tester) async {
    final api = StubApi()
      ..on('POST', '/api/v1/invites/accept',
          json: {'next_step': 'nasabah_dashboard', 'nama': 'Bank Melati'});
    final auth = authNotifierIn(Authenticated(authEntity: nasabah));
    final router = AppRouterConfig.getRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authenticationProvider.overrideWith(() => auth),
          onboardingProvider.overrideWith(
              () => OnboardingNotifier(buildOnboardingDataSource(api))),
          nasabahApprovalProvider.overrideWith(() =>
              TestNasabahApprovalNotifier(
                  initialState: const NasabahApprovalLoaded([]))),
          profileProvider.overrideWith(SilentProfileNotifier.new),
          // The profile of a dual-role account hosts the switch action.
          roleSwitchProvider.overrideWith((_) => RoleSwitchCoordinator(
                readSession: () => null,
                requestRole: (_) => throw StateError('not used'),
                persistSession: (_, __) async {},
                resetRoleState: () {},
                publishSession: (_) {},
              )),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    // A Nasabah opens the bank registration from Role saya: the in-app form,
    // not the onboarding step whose exit signs the account out, and not a
    // bounce to the beranda.
    router.go('/register-bank-sampah');
    await tester.pumpAndSettle();

    expect(find.text('Ajukan Pendaftaran'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.text('Keluar'), findsNothing);

    // An invite link opened by the same Nasabah is redeemed, not dropped, and
    // the profile shows the role it added.
    di<InviteTokenStore>().save('invite-token-abc');
    auth.onRefreshUser = () => auth.setStateForTest(Authenticated(
          authEntity: nasabah.withRoles(const ['nasabah', 'pengelola']),
        ));
    router.go('/dashboard');
    await pumpToast(tester);

    expect(api.requests.map((r) => r.path), contains('/api/v1/invites/accept'));
    expect(di<InviteTokenStore>().hasToken, isFalse);
    expect(find.text('Role saya'), findsOneWidget);
    expect(find.text('Role Bertambah'), findsOneWidget);
    await settleToasts(tester);

    // A Pengurus session opens the same in-app nasabah form for itself.
    auth.setStateForTest(Authenticated(authEntity: pengurus));
    router.go('/ajukan-bank-sampah');
    await tester.pumpAndSettle();

    expect(find.text('Daftar sebagai Nasabah'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
  });
}
