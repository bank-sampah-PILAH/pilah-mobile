import 'package:pilah_mobile/features/beranda/presentation/pages/beranda_nasabah_page.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/bank_sampah_detail_page.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/cari_bank_page.dart';
import 'package:pilah_mobile/features/perbandingan_harga/presentation/pages/perbandingan_harga_page.dart';
import 'package:pilah_mobile/core/router/app_locations.dart';
import 'package:pilah_mobile/features/beranda/presentation/pages/nasabah_bank_page.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/domain/entities/nasabah_membership_entity.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/pages/approval_bank_sampah_detail_page.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/pages/approval_bank_sampah_list_page.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/widgets/bank_membership_panel.dart';
import 'package:pilah_mobile/features/riwayat/presentation/pages/nasabah_history_screen.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/router/route_patterns.dart';
import 'package:pilah_mobile/core/router/auth_routing.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';
import 'package:pilah_mobile/core/router/locked_routes.dart';
import 'package:pilah_mobile/core/router/pending_invite.dart';
import 'package:pilah_mobile/core/router/route_access.dart';
import 'package:pilah_mobile/core/router/root_navigator_key.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/services/di.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/forgot_password_page.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/login_page.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/role_selection_page.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/active_role_selection_page.dart';
import 'package:pilah_mobile/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:pilah_mobile/features/harga/domain/entities/harga_entity.dart';
import 'package:pilah_mobile/features/harga/presentation/pages/harga_page.dart';
import 'package:pilah_mobile/features/harga/presentation/pages/riwayat_harga_page.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/presentation/widgets/active_membership_scope.dart';
import 'package:pilah_mobile/features/jadwal/presentation/pages/jadwal_page.dart';
import 'package:pilah_mobile/features/jadwal/presentation/pages/nasabah_jadwal_detail_page.dart';
import 'package:pilah_mobile/features/transaksi/presentation/pages/laporan/laporan_page.dart';
import 'package:pilah_mobile/features/main/presentation/pages/main_page.dart';

import 'package:pilah_mobile/features/nasabah/presentation/pages/nasabah_page.dart';

import 'package:pilah_mobile/features/pengumuman/presentation/pengumuman_routes.dart';
import 'package:pilah_mobile/features/pengumuman/presentation/pages/pengumuman_kelola_page.dart';

import 'package:pilah_mobile/features/profile/presentation/pages/profile_page.dart';
import 'package:pilah_mobile/features/legal/domain/legal_document.dart';
import 'package:pilah_mobile/features/legal/presentation/pages/legal_document_page.dart';
import 'package:pilah_mobile/features/legal/presentation/pages/legal_information_page.dart';
import 'package:pilah_mobile/features/draft_pencairan/presentation/draft_pencairan_routes.dart';
import 'package:pilah_mobile/features/pencairan/domain/model/pencairan.dart';
import 'package:pilah_mobile/features/pencairan/presentation/pages/edit_pencairan_page.dart';
import 'package:pilah_mobile/features/pencairan/presentation/pages/revisi_pencairan_page.dart';
import 'package:pilah_mobile/features/transaksi/presentation/pages/transaksi_baru_page.dart';
import 'package:pilah_mobile/features/transaksi/presentation/widgets/setoran_side_sheet.dart';

import 'package:pilah_mobile/features/onboarding/presentation/pages/complete_profile_screen.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/invite_gate_page.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/register_bank_sampah_screen.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/register_nasabah_screen.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/pending_approval_screen.dart';
import 'package:pilah_mobile/features/superadmin/presentation/pages/superadmin_dashboard_screen.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/splash_page.dart';
import 'package:pilah_mobile/features/onboarding/presentation/pages/role_handoff_page.dart';

class _AuthStateListenable extends ChangeNotifier {
  void notifyAuthStateChanged() => notifyListeners();
}

class AppRouterConfig {
  static final _AuthStateListenable _authStateChanges = _AuthStateListenable();

  static Listenable get authStateRefreshListenable => _authStateChanges;

  static void notifyAuthStateChanged() =>
      _authStateChanges.notifyAuthStateChanged();

  static void _captureInviteToken(GoRouterState state) {
    final path = state.uri.path;
    String? inviteToken;
    if (path == '/invite') {
      inviteToken = state.uri.queryParameters['token'];
    } else if (path.startsWith('/invite/')) {
      inviteToken = state.pathParameters['token'];
    }
    if (inviteToken != null) {
      di<InviteTokenStore>().save(inviteToken);
    }
  }

  static final GoRouter _router = GoRouter(
    refreshListenable: _authStateChanges,
    initialLocation: SplashPage.route,
    navigatorKey: rootNavigatorKey,
    // Global redirect: bank an incoming invite token, then act on it.
    //
    // It runs before any route-level redirect for every incoming URI —
    // including the very first one when a deep link cold-starts the app — so
    // A native `/invite?token=…` or browser `/invite/:token` token is captured
    // before anything can route the user elsewhere.
    //
    // Capturing and prioritising deliberately happen in the same pass. go_router
    // 17 runs this top-level redirect *at most once per navigation*, before
    // route-level redirects and never again on whatever it resolves to (see
    // `RouteConfiguration.applyTopLegacyRedirect`), so there is no second pass
    // to defer the decision to. Banking the token here and hoping a later
    // evaluation picks it up is precisely how a warm-start invite used to be
    // swallowed: the tap landed on `/invite`, the token was stored, the route
    // handed off to the splash, and an already-signed-in user was put straight
    // back on their dashboard without `POST /invites/accept` ever being called.
    //
    // Where to go stays with [locationForAuthStep]; this only decides *whether*
    // the invite outranks wherever the user was headed.
    redirect: (context, state) {
      final path = state.uri.path;
      // Registration must be able to open these without a session or redeeming an invite.
      if (path == LegalInformationPage.route ||
          LegalDocument.values.any((document) => document.path == path)) {
        return null;
      }

      final restore = sessionRestoreRedirect(
        sessionChecked: ProviderScope.containerOf(context, listen: false)
            .read(authenticationProvider) is! AuthenticationInitial,
        path: path,
        query: state.uri.query,
      );
      if (restore != null) return restore;

      final signedOut = signedOutRedirect(
        signedOut: ProviderScope.containerOf(context, listen: false)
            .read(authenticationProvider) is Unauthenticated,
        path: path,
      );
      if (signedOut != null) return signedOut;

      _captureInviteToken(state);

      final accountState = ProviderScope.containerOf(context, listen: false)
          .read(authenticationProvider);
      if (accountState is RoleSelectionRequired) {
        return path == ActiveRoleSelectionPage.route
            ? null
            : ActiveRoleSelectionPage.route;
      }
      if (path == ActiveRoleSelectionPage.route &&
          accountState is Authenticated) {
        return locationForAuthStep(
          accountState.authEntity.nextStep,
          role: accountState.authEntity.role,
          hasPendingInvite: di<InviteTokenStore>().hasToken,
        );
      }

      final store = di<InviteTokenStore>();
      if (!store.hasToken) return _roleRedirect(context, path);

      // No session yet (signed out, or a cold start still restoring one): the
      // token keeps until there is an account to redeem it with, and `/invite`
      // falls through to its own redirect → splash → login. The login and
      // splash flows re-check the store once they have a user.
      final authState = ProviderScope.containerOf(context, listen: false)
          .read(authenticationProvider);
      if (authState is! Authenticated) return null;

      // `null` means this account can't redeem an invite at all — in which
      // case the token is dropped here rather than left to follow the next
      // account onto this device. See [resolvePendingInvite].
      final target = resolvePendingInvite(
        step: authState.authEntity.nextStep,
        role: authState.authEntity.role,
      );
      if (target == null || target == path) return _roleRedirect(context, path);
      return target;
    },
    routes: <RouteBase>[
      GoRoute(
        path: LegalInformationPage.route,
        builder: (context, state) => const LegalInformationPage(),
      ),
      for (final document in LegalDocument.values)
        GoRoute(
          path: document.path,
          builder: (context, state) => LegalDocumentPage(document: document),
        ),
      GoRoute(
        path: SplashPage.route,
        name: SplashPage.route,
        builder: (context, state) =>
            SplashPage(from: state.uri.queryParameters['from']),
      ),
      GoRoute(
        path: LoginPage.route,
        name: LoginPage.route,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: ActiveRoleSelectionPage.route,
        builder: (context, state) => const ActiveRoleSelectionPage(),
      ),
      GoRoute(
        path: RoleSelectionPage.route,
        name: RoleSelectionPage.route,
        builder: (context, state) => const RoleSelectionPage(),
      ),
      // Native query links and browser hash-path links both land here only when
      // there is no session: signed-in users are sent to redemption above.
      // The token is already banked; these routes hand off to session restore.
      GoRoute(path: '/invite', redirect: (context, state) => SplashPage.route),
      GoRoute(
        path: '/invite/:token',
        redirect: (context, state) => SplashPage.route,
      ),
      GoRoute(
        path: ForgotPasswordPage.route,
        name: ForgotPasswordPage.route,
        builder: (context, state) => const ForgotPasswordPage(),
      ),
      GoRoute(
        path: TransaksiBaruPage.route,
        name: TransaksiBaruPage.route,
        builder: (context, state) => const TransaksiBaruPage(),
      ),
      // Panel setoran: route sendiri, bukan dialog yang dibuka pada navigator.
      // Hanya route yang punya entri riwayat peramban, dan tanpa entri itu
      // tombol kembali mem-pop halaman di belakang panel dan membuang isian
      // yang belum tersimpan tanpa bertanya.
      setoranSideSheetRoute(),
      // Creating a pencairan is locked for handover (PIL-434), the same way
      // and for the same reason as pengumuman below: the paths come from
      // [draftPencairanRoutes], which keeps the routes as they were, the
      // editor's guard included, compiled and tested but not registered.
      // Re-enabling the flow is registering that list in place of this call -
      // together with putting Pencairan back in transaksiPilihanTerbuka, the
      // other half of the lock.
      ...lockedRoutes(draftPencairanRoutes),
      // Pengumuman is locked for handover (PIL-436); [lockedRoutes] carries
      // why a lock is a redirect rather than a deletion. The paths come from
      // [pengumumanRoutes] rather than being retyped here, so the locked set
      // cannot drift from the real one: that list holds the routes as they
      // were, guards included, compiled and tested but not registered.
      // Re-enabling the feature is registering it in place of this call.
      ...lockedRoutes(pengumumanRoutes),
      // Kelola Pengumuman is not in that list because it was a shell branch,
      // not a top-level route, so its lock is declared here on its own and
      // restoring it means bringing the branch and its rail destination back.
      lockedRoute(PengumumanKelolaPage.route),
      // Both pages take their pencairan as extra, which a refreshed web tab
      // or a pasted link doesn't carry; those go back to the laporan, where
      // the pencairan is picked from the activity list.
      GoRoute(
        path: BankSampahDetailPage.route,
        name: BankSampahDetailPage.route,
        builder: (context, state) => BankSampahDetailPage(
          bankSampahId: state.extra! as String,
        ),
      ),
      // PIL-309: reached via the detail page's "Bandingkan Harga"; the seed
      // (jenis id + asal bank) travels as an extra record.
      GoRoute(
        path: PerbandinganHargaPage.route,
        name: PerbandinganHargaPage.route,
        builder: (context, state) {
          final seed = state.extra! as PerbandinganSeed;
          return PerbandinganHargaPage(
            jenisSampahId: seed.jenisSampahId,
            bankAsalId: seed.bankAsalId,
            bankAsalNama: seed.bankAsalNama,
            layananAsal: seed.layananAsal,
          );
        },
      ),
      GoRoute(
        path: EditPencairanPage.route,
        name: EditPencairanPage.route,
        redirect: (context, state) =>
            state.extra is Pencairan ? null : LaporanPage.route,
        builder: (context, state) =>
            EditPencairanPage(pencairan: state.extra! as Pencairan),
      ),
      GoRoute(
        path: RevisiPencairanPage.route,
        name: RevisiPencairanPage.route,
        redirect: (context, state) =>
            state.extra is String ? null : LaporanPage.route,
        builder: (context, state) =>
            RevisiPencairanPage(pencairanId: state.extra! as String),
      ),
      GoRoute(
        path: RiwayatHargaPage.route,
        name: RiwayatHargaPage.route,
        // The jenis travels as extra, which a refreshed web tab or a pasted
        // link doesn't carry; send those back to the list to pick one.
        redirect: (context, state) =>
            state.extra is HargaEntity ? null : HargaPage.route,
        builder: (context, state) =>
            RiwayatHargaPage(jenis: state.extra! as HargaEntity),
      ),
      GoRoute(
        path: InviteGatePage.route,
        name: InviteGatePage.route,
        pageBuilder: (context, state) => MaterialPage(
          // Keyed by the token, not by the path. The gate redeems once, from
          // initState; a second invite tapped while the first is still in
          // flight resolves to this same location, and an unkeyed page would be
          // reused rather than remounted — leaving the newer token banked and
          // the user on a spinner that never resolves.
          key: ValueKey('invite-gate-${di<InviteTokenStore>().token ?? ''}'),
          child: const InviteGatePage(),
        ),
      ),
      GoRoute(
        path: CompleteProfileScreen.route,
        name: CompleteProfileScreen.route,
        builder: (context, state) {
          // Invite mode is entirely driven by a token captured from a deep
          // link: with no token there is nothing to join with, so the screen is
          // a plain profile-completion form.
          return CompleteProfileScreen(
            isInviteMode: di<InviteTokenStore>().hasToken,
          );
        },
      ),
      GoRoute(
        path: RegisterBankSampahScreen.route,
        name: RegisterBankSampahScreen.route,
        builder: (context, state) {
          // Re-application mode: the user reached this form because their
          // previous registration was rejected (bank_sampah_status ==
          // 'rejected'), not as a first-time onboarding step. The screen reads
          // the flag to swap the stepper for a rejection notice.
          final authState = ProviderScope.containerOf(context, listen: false)
              .read(authenticationProvider);
          final isRejected = authState is Authenticated &&
              authState.authEntity.bankSampahStatus == 'rejected';
          // A Nasabah session never onboards a bank sampah: it is here from
          // Role saya to become a Pengurus as well (PIL-543), so the form is
          // a page of the app rather than a step that ends in a logout.
          final addsRole = authState is Authenticated &&
              authState.authEntity.role == 'nasabah';
          return RegisterBankSampahScreen(
            isRejectedReapplication: isRejected,
            mode: addsRole
                ? RegisterBankSampahMode.additional
                : RegisterBankSampahMode.onboarding,
          );
        },
      ),
      GoRoute(
        path: PendingApprovalScreen.route,
        name: PendingApprovalScreen.route,
        builder: (context, state) => const PendingApprovalScreen(),
      ),
      GoRoute(
        path: SuperAdminDashboardScreen.route,
        name: SuperAdminDashboardScreen.route,
        builder: (context, state) => const SuperAdminDashboardScreen(),
      ),
      GoRoute(
        path: RegisterNasabahScreen.route,
        name: RegisterNasabahScreen.route,
        redirect: (_, __) => isRoleSupportedOnPlatform(
          'nasabah',
          isWeb: kIsWeb,
        )
            ? null
            : LoginPage.route,
        builder: (context, state) => const RegisterNasabahScreen(),
      ),
      GoRoute(
        path: RegisterNasabahScreen.additionalRoute,
        name: RegisterNasabahScreen.additionalRoute,
        redirect: (_, __) => isRoleSupportedOnPlatform(
          'nasabah',
          isWeb: kIsWeb,
        )
            ? null
            : LoginPage.route,
        builder: (context, state) => const RegisterNasabahScreen(
          mode: RegisterNasabahMode.additional,
        ),
      ),
      GoRoute(
        path: RoleHandoffPage.nasabahDashboardRoute,
        redirect: (_, __) => '/dashboard',
      ),
      GoRoute(
        path: ApprovalBankSampahListPage.route,
        name: ApprovalBankSampahListPage.route,
        builder: (context, state) => Consumer(
          builder: (context, ref, child) {
            final auth = ref.watch(authenticationProvider);
            if (auth is! Authenticated || auth.authEntity.role != 'nasabah') {
              return const Scaffold(
                body: Center(child: Text('Silakan masuk sebagai nasabah.')),
              );
            }
            return BankMembershipPanel(
              owner: auth.authEntity,
              scrollToHistory: state.uri.queryParameters['tab'] == 'history',
            );
          },
        ),
      ),
      GoRoute(
        path: ApprovalBankSampahDetailPage.route,
        name: ApprovalBankSampahDetailPage.route,
        builder: (context, state) => ApprovalBankSampahDetailPage(
          membership: state.extra as NasabahMembershipEntity,
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainPage(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: DashboardPage.route,
                name: DashboardPage.route,
                builder: (context, state) => Consumer(
                  builder: (context, ref, child) {
                    final authState = ref.watch(authenticationProvider);
                    if (authState is! Authenticated) {
                      return const Scaffold(
                          body: Center(
                        child: Text('Silakan masuk untuk melihat Beranda.'),
                      ));
                    }
                    if (authState.authEntity.role == 'nasabah') {
                      return const BerandaNasabahPage();
                    }
                    return const DashboardPage();
                  },
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: NasabahPage.route,
                name: NasabahPage.route,
                builder: (context, state) => const NasabahPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: HargaPage.route,
                name: HargaPage.route,
                builder: (context, state) => const HargaPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: LaporanPage.route,
                name: LaporanPage.route,
                builder: (context, state) => const LaporanPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: JadwalPage.route,
                name: JadwalPage.route,
                routes: [
                  GoRoute(
                    path: ':id',
                    // The detail is membership-scoped like the list, so it
                    // resolves a bank the same way rather than letting the
                    // backend answer 422 for an account with several.
                    builder: (_, state) => ActiveMembershipScope(
                      membershipId: state.uri.queryParameters['keanggotaan_id'],
                      builder: (context, membership) => NasabahJadwalDetailPage(
                        id: state.pathParameters['id']!,
                        membershipId: membership.id,
                      ),
                    ),
                  ),
                ],
                builder: (context, state) => Consumer(
                  builder: (context, ref, child) {
                    final authState = ref.watch(authenticationProvider);
                    if (authState is! Authenticated) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final auth = authState.authEntity;
                    final initialDate = DateTime.tryParse(
                        state.uri.queryParameters['date'] ?? '');
                    if (auth.role != 'pengelola') {
                      // A nasabah reads one bank at a time (PIL-235), and the
                      // backend refuses the list outright when it cannot tell
                      // which. The scope answers that before the page loads.
                      return ActiveMembershipScope(
                        membershipId:
                            state.uri.queryParameters['keanggotaan_id'],
                        builder: (context, membership) => JadwalPage(
                          key: ValueKey(auth.id ?? auth.email),
                          customerMode: true,
                          initialDate: initialDate,
                          membershipId: membership.id,
                        ),
                      );
                    }
                    return JadwalPage(
                      key: ValueKey(auth.id ?? auth.email),
                      customerMode: false,
                      initialDate: initialDate,
                    );
                  },
                ),
              ),
            ],
          ),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppLocations.history,
                builder: (_, state) => NasabahHistoryScreen(
                      membershipId: state.uri.queryParameters['keanggotaan_id'],
                      initialPencairan:
                          state.uri.queryParameters['filter'] == 'pencairan',
                    )),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppLocations.customerBank,
                // coverage:ignore-start
                // Not built by any navigation destination: MainPage shows
                // "Kembali ke Beranda" for this branch instead of the page.
                builder: (_, __) => const NasabahBankPage()),
            // coverage:ignore-end
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: ProfilePage.route,
                name: ProfilePage.route,
                builder: (_, __) => const ProfilePage()),
          ]),
          // Branch 8 — Cari Bank Sampah: nasabah's bottom-nav tab (replaces
          // the old Beranda button entry).
          StatefulShellBranch(routes: [
            GoRoute(
                path: CariBankPage.route,
                name: CariBankPage.route,
                builder: (_, __) => const CariBankPage()),
          ]),
        ],
      ),
    ],
  );

  static GoRouter getRouter() => _router;

  /// The route patterns of every screen, such as `/nasabah/:id`.
  static List<String> routePatterns() =>
      routePatternsOf(_router.configuration.routes);

  /// The route pattern of the screen showing now, such as `/nasabah/:id`, or
  /// null before the router has a page.
  static String? currentPath() {
    final shown = _router.routerDelegate.currentConfiguration;
    return shown.isEmpty ? null : shown.fullPath;
  }

  static String? _roleRedirect(BuildContext context, String path) {
    final state = ProviderScope.containerOf(context, listen: false)
        .read(authenticationProvider);
    if (state is! Authenticated) return null;
    final role = state.authEntity.role;
    final webRedirect = webRoleRedirect(
      isWeb: kIsWeb,
      path: path,
      loginPath: LoginPage.route,
      role: role,
    );
    if (webRedirect != null) return webRedirect;
    // Who may be where lives in [roleRouteRedirect], which answers for every
    // path rather than for two listed sets. Returning null for the path we are
    // already on keeps a refusal from redirecting to itself.
    final denied = roleRouteRedirect(path: path, role: role);
    return denied == path ? null : denied;
  }
}
