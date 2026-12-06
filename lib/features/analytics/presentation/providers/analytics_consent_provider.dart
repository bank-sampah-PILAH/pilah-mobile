import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pilah_mobile/core/analytics/analytics_consent_store.dart';
import 'package:pilah_mobile/core/analytics/consent_revocation_channel.dart';
import 'package:pilah_mobile/core/storage/app_storage.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_screen_tracker_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/role_destinations.dart';
import 'package:pilah_mobile/services/di.dart';

/// Where choices are kept. Like the client, it does not insist on being
/// registered: without it the store is built over the same storage the module
/// would have used.
final analyticsConsentStoreProvider = Provider<AnalyticsConsentStore>((ref) =>
    di.isRegistered<AnalyticsConsentStore>()
        ? di<AnalyticsConsentStore>()
        : AnalyticsConsentStore(
            di<AppStorage>(instanceName: 'shared_preferences')));

/// How a withdrawal reaches the other tabs. Outside the web it tells nobody.
final consentRevocationChannelProvider = Provider<ConsentRevocationChannel>(
  (ref) {
    final channel = createConsentRevocationChannel();
    ref.onDispose(channel.close);
    return channel;
  },
);

/// Who is signed in, as the id a choice is kept under. Empty when nobody is,
/// or when the account has no id.
final analyticsUserIdProvider = Provider<String>(
  (ref) {
    final auth = ref.watch(authenticationProvider);
    return auth is Authenticated ? auth.authEntity.id ?? '' : '';
  },
  dependencies: [authenticationProvider],
);

/// The role the signed-in account is acting as, or null when nobody is signed
/// in. An account with two roles switches between them without signing out.
final analyticsRoleProvider = Provider<String?>(
  (ref) {
    final auth = ref.watch(authenticationProvider);
    return auth is Authenticated ? auth.authEntity.role : null;
  },
  dependencies: [authenticationProvider],
);

/// Whether the signed-in user is a pengurus or a nasabah, the only people who
/// may be recorded. A Super Admin and signed-out users never are.
final analyticsEligibleProvider = Provider<bool>(
  (ref) {
    final auth = ref.watch(authenticationProvider);
    final role = auth is Authenticated ? auth.authEntity.role : null;
    return role == 'nasabah' || RoleDestinations.isStaff(role);
  },
  dependencies: [authenticationProvider],
);

/// Whether the "Analitik penggunaan" switch applies: to someone who may be
/// recorded, on a platform that can send events, whatever they chose before.
final analyticsToggleVisibleProvider = Provider<bool>(
  (ref) =>
      ref.watch(analyticsEligibleProvider) &&
      ref.watch(analyticsClientProvider).isAvailable,
  dependencies: [analyticsEligibleProvider, analyticsClientProvider],
);

/// Whether to ask for consent now: someone who may be recorded and has not
/// chosen yet, on a platform where analytics is possible. Anyone who answered is not asked
/// again, and nobody is told events are sent when nothing sends them.
final analyticsNeedsPromptProvider = Provider<bool>(
  (ref) {
    // Cheapest checks first: the saved choice is only read when it can matter.
    if (!ref.watch(analyticsEligibleProvider)) return false;
    if (!ref.watch(analyticsClientProvider).isAvailable) return false;
    // While the saved choice is being read again, the old answer is still
    // there: after signing in it is the "unset" of nobody being signed in.
    // Only an answer that has finished loading says whether to ask.
    final consent = ref.watch(analyticsConsentProvider);
    return !consent.isLoading && consent.value == ConsentChoice.unset;
  },
  dependencies: [
    analyticsEligibleProvider,
    analyticsClientProvider,
    analyticsConsentProvider,
  ],
);

/// The user's recording choice, and the only place that starts or stops the
/// analytics client.
final analyticsConsentProvider =
    AsyncNotifierProvider<AnalyticsConsentController, ConsentChoice>(
  AnalyticsConsentController.new,
  dependencies: [
    analyticsEligibleProvider,
    analyticsUserIdProvider,
    analyticsRoleProvider,
    analyticsClientProvider,
    analyticsConsentStoreProvider,
    consentRevocationChannelProvider,
    analyticsScreenTrackerProvider,
    authenticationProvider,
  ],
);

class AnalyticsConsentController extends AsyncNotifier<ConsentChoice> {
  /// Whose analytics the client is running for, or null when it is not.
  String? _recordingFor;

  StreamSubscription<String>? _otherTabs;

  /// Stops recording the signed-in user when another tab says they withdrew:
  /// a withdrawal has to end the recording everywhere, not only where the
  /// button was pressed.
  void _listenForWithdrawals() {
    _otherTabs ??= ref.read(consentRevocationChannelProvider).revoked.listen(
      (userId) async {
        if (userId.isEmpty || userId != ref.read(analyticsUserIdProvider)) {
          return;
        }
        await ref.read(analyticsClientProvider).stop();
        _recordingFor = null;
        state = const AsyncData(ConsentChoice.denied);
      },
    );
    ref.onDispose(() {
      _otherTabs?.cancel();
      _otherTabs = null;
    });
  }

  @override
  Future<ConsentChoice> build() async {
    _listenForWithdrawals();
    final eligible = ref.watch(analyticsEligibleProvider);
    final userId = ref.watch(analyticsUserIdProvider);
    final role = ref.watch(analyticsRoleProvider);
    final client = ref.read(analyticsClientProvider);
    // The same person, already recorded, now acts as another role. Said before
    // anything is awaited, or what they do next goes out under the role they
    // left. Nothing else changes: they have not opened the app again.
    if (eligible && _recordingFor == userId) {
      client.register({'peran': role});
      return ConsentChoice.granted;
    }
    final choice = await ref
        .read(analyticsConsentStoreProvider)
        .read(userId, screen: client.recordsScreen);
    // Somebody signed in or out while the saved choice was being read: this
    // run knows an old answer, and the newer run is the one that decides.
    if (_changedSince(eligible, userId)) return choice;
    if (!eligible) {
      // Whoever is signed in now may not be recorded, and the page may still
      // be recording the person who just left.
      await client.stop();
      _recordingFor = null;
      client.reset();
    } else if (choice == ConsentChoice.granted) {
      await client.start();
      _recordingFor = userId;
      _announceStart();
    } else if (_recordingFor != null) {
      // Another account took over, and has not agreed: the one before them
      // must not keep being recorded on their behalf.
      await client.stop();
      _recordingFor = null;
    }
    return choice;
  }

  /// Whether who is signed in, or whether they may be recorded, is no longer
  /// what it was when [eligible] and [userId] were read.
  bool _changedSince(bool eligible, String userId) =>
      ref.read(analyticsEligibleProvider) != eligible ||
      ref.read(analyticsUserIdProvider) != userId;

  /// The user agreed: remember it, then start recording.
  Future<void> grant() async {
    // Only someone who may be recorded can agree. The switch and the dialog
    // are only shown to them, but this is where recording starts, so it is
    // checked here too.
    final eligible = ref.read(analyticsEligibleProvider);
    if (!eligible) return;
    final userId = ref.read(analyticsUserIdProvider);
    await ref
        .read(analyticsConsentStoreProvider)
        .grant(userId, screen: ref.read(analyticsClientProvider).recordsScreen);
    // The choice is saved, but whoever is signed in now may not be recorded,
    // or may be somebody else: starting would record the wrong person.
    if (_changedSince(eligible, userId)) return;
    await ref.read(analyticsClientProvider).start();
    _recordingFor = userId;
    _announceStart();
    state = const AsyncData(ConsentChoice.granted);
  }

  /// The user declined: remember it and record nothing.
  Future<void> deny() async {
    await ref
        .read(analyticsConsentStoreProvider)
        .deny(ref.read(analyticsUserIdProvider));
    state = const AsyncData(ConsentChoice.denied);
  }

  /// The user withdrew an earlier agreement. Recording stops first, so a
  /// failure to save the choice can never leave them recorded.
  Future<void> revoke() async {
    final client = ref.read(analyticsClientProvider);
    await client.stop();
    client.reset();
    _recordingFor = null;
    final userId = ref.read(analyticsUserIdProvider);
    await ref.read(analyticsConsentStoreProvider).deny(userId);
    ref.read(consentRevocationChannelProvider).announce(userId);
    state = const AsyncData(ConsentChoice.denied);
  }

  /// Analytics has just started, so it has not heard yet that the app is open
  /// or which screen the user is on.
  void _announceStart() {
    final client = ref.read(analyticsClientProvider);
    final auth = ref.read(authenticationProvider);
    // The id is only sent for someone who may be recorded, whoever called this.
    if (auth is Authenticated && ref.read(analyticsEligibleProvider)) {
      final id = auth.authEntity.id;
      if (id != null && id.isNotEmpty) client.identify(id);
      client.register({'peran': auth.authEntity.role});
    }
    client.capture('app_dibuka');
    ref.read(analyticsScreenTrackerProvider).reportCurrent();
  }
}
