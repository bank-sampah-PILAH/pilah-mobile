import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/analytics/analytics_consent_store.dart';
import 'package:pilah_mobile/design/theme/app_theme.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_consent_provider.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/analytics/presentation/widgets/analytics_consent_card.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';

import '../../../../support/auth_support.dart';
import '../../../../support/fake_analytics_client.dart';
import '../../../../support/fake_app_storage.dart';

Authenticated _signedInAs(String role) => Authenticated(
      authEntity: AuthEntity(
        id: 'u1',
        name: 'Tester',
        email: 'tester@example.com',
        photoUrl: '',
        token: 'token',
        role: role,
      ),
    );

void main() {
  late FakeAppStorage storage;
  late FakeAnalyticsClient client;
  var role = 'pengelola';

  setUp(() {
    storage = FakeAppStorage();
    client = FakeAnalyticsClient();
    role = 'pengelola';
  });

  Future<void> openCard(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authenticationProvider.overrideWith(
            () => TestAuthenticationNotifier(initialState: _signedInAs(role))),
        analyticsClientProvider.overrideWithValue(client),
        analyticsConsentStoreProvider
            .overrideWithValue(AnalyticsConsentStore(storage)),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: AnalyticsConsentCard()),
      ),
    ));
    await tester.pumpAndSettle();
  }

  bool switchValue(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch)).value;

  testWidgets('where the screen is recorded, says it is masked', (
    tester,
  ) async {
    client = FakeAnalyticsClient(recordsScreen: true);
    await AnalyticsConsentStore(storage).grant('u1', screen: true);

    await openCard(tester);

    expect(
      find.textContaining(
        'Layar direkam. Data pribadi disamarkan, label tetap aplikasi tetap '
        'terlihat.',
      ),
      findsOneWidget,
    );
    expect(
        find.textContaining('Posisi ketukan dan gerakan kursor ikut dicatat'),
        findsOneWidget);
    expect(find.textContaining('semua tulisan'), findsNothing);
    expect(find.textContaining('Isi layar'), findsNothing);
  });

  testWidgets('shows the current choice: on after agreeing', (tester) async {
    await AnalyticsConsentStore(storage).grant('u1');

    await openCard(tester);

    expect(find.text('Analitik penggunaan'), findsOneWidget);
    expect(
        find.text('Izinkan PILAH mencatat langkah pemakaian aplikasi agar kami '
            'bisa meningkatkannya. Data dikirim ke PostHog, penyedia analitik '
            'di luar negeri, bersama jenis perangkat, peramban, dan perkiraan '
            'lokasi dari alamat IP. Isi layar dan alamat halaman tidak '
            'dicatat.'),
        findsOneWidget);
    expect(switchValue(tester), isTrue);
  });

  testWidgets('shows off when the pengurus has not agreed or has declined',
      (tester) async {
    await openCard(tester);
    expect(switchValue(tester), isFalse);

    await AnalyticsConsentStore(storage).deny('u1');
    await openCard(tester);
    expect(switchValue(tester), isFalse);
  });

  testWidgets('switching it on agrees and starts analytics', (tester) async {
    await openCard(tester);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(client.calls, ['start']);
    expect(
        await AnalyticsConsentStore(storage).read('u1'), ConsentChoice.granted);
    expect(switchValue(tester), isTrue);
  });

  testWidgets('switching it off withdraws consent and stops analytics',
      (tester) async {
    await AnalyticsConsentStore(storage).grant('u1');
    await openCard(tester);
    client.calls.clear();

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(client.calls, ['stop']);
    expect(
        await AnalyticsConsentStore(storage).read('u1'), ConsentChoice.denied);
    expect(switchValue(tester), isFalse);
  });

  testWidgets('is shown to a nasabah', (tester) async {
    role = 'nasabah';

    await openCard(tester);

    expect(find.byType(Switch), findsOneWidget);
    expect(find.text('Analitik penggunaan'), findsOneWidget);
  });

  testWidgets('is not shown to a Super Admin', (tester) async {
    role = 'superadmin';

    await openCard(tester);

    expect(find.byType(Switch), findsNothing);
    expect(find.text('Analitik penggunaan'), findsNothing);
  });

  testWidgets('is not shown where nothing can record', (tester) async {
    client = FakeAnalyticsClient(isAvailable: false);

    await openCard(tester);

    expect(find.byType(Switch), findsNothing);
  });
}
