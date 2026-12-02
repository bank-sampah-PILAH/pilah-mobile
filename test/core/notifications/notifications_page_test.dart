import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/client/network_service.dart';
import 'package:pilah_mobile/core/notifications/notifications_page.dart';
import 'package:pilah_mobile/services/di.dart';

import '../../support/stub_api.dart';
import '../../support/pump_app.dart';
import '../../support/analytics_scope.dart';
import '../../support/fake_analytics_client.dart';

Map<String, dynamic> notificationPage(
  List<dynamic> results, {
  String? next,
  String? previous,
}) =>
    {
      'count': results.length,
      'next': next,
      'previous': previous,
      'results': results,
    };

void main() {
  testWidgets('does not load the same older page twice concurrently',
      (tester) async {
    final requestedPages = <int>[];
    final pageTwo = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(MaterialApp(
        home: NotificationsPage(
      loadPage: (page) {
        requestedPages.add(page);
        return page == 1
            ? Future.value(notificationPage([
                {
                  'id': 7,
                  'title': 'Jadwal baru',
                  'body': 'Ada jadwal baru.',
                  'read_at': null
                }
              ], next: '?page=2'))
            : pageTwo.future;
      },
      markRead: (_) async {},
      clear: () async => 0,
    )));
    await tester.pumpAndSettle();

    final position = tester.getCenter(find.text('Muat Lagi'));
    final firstTap = await tester.startGesture(position, pointer: 1);
    final secondTap = await tester.startGesture(position, pointer: 2);
    await firstTap.up();
    await secondTap.up();
    await tester.pump();

    expect(requestedPages, [1, 2]);
    expect(
        find.bySemanticsLabel('Memuat notifikasi berikutnya'), findsOneWidget);
    expect(find.text('Muat Lagi'), findsNothing);
    pageTwo.complete(notificationPage([
      {
        'id': 8,
        'title': 'Jadwal lama',
        'body': 'Ada jadwal lama.',
        'read_at': null
      }
    ]));
    await tester.pumpAndSettle();
  });

  testWidgets('loads older notifications on demand and avoids duplicates',
      (tester) async {
    final requestedPages = <int>[];
    await tester.pumpWidget(MaterialApp(
        home: NotificationsPage(
      loadPage: (page) async {
        requestedPages.add(page);
        return page == 1
            ? notificationPage([
                {
                  'id': 7,
                  'title': 'Jadwal baru',
                  'body': 'Ada jadwal baru.',
                  'read_at': null
                }
              ], next: '?page=2')
            : notificationPage([
                {
                  'id': 7,
                  'title': 'Jadwal baru',
                  'body': 'Ada jadwal baru.',
                  'read_at': null
                },
                {
                  'id': 8,
                  'title': 'Jadwal lama',
                  'body': 'Ada jadwal lama.',
                  'read_at': null
                }
              ], previous: '?page=1');
      },
      markRead: (_) async {},
      clear: () async => 0,
    )));
    await tester.pumpAndSettle();

    expect(requestedPages, [1]);
    expect(find.text('Jadwal baru'), findsOneWidget);
    expect(find.text('Jadwal lama'), findsNothing);

    await tester.tap(find.text('Muat Lagi'));
    await tester.pumpAndSettle();

    expect(requestedPages, [1, 2]);
    expect(find.text('Jadwal baru'), findsOneWidget);
    expect(find.text('Jadwal lama'), findsOneWidget);
    expect(find.text('Muat Lagi'), findsNothing);
  });

  testWidgets('retries a failed older page without skipping it',
      (tester) async {
    final requestedPages = <int>[];
    await tester.pumpWidget(MaterialApp(
        home: NotificationsPage(
      loadPage: (page) async {
        requestedPages.add(page);
        if (page == 1) {
          return notificationPage([
            {
              'id': 7,
              'title': 'Jadwal baru',
              'body': 'Ada jadwal baru.',
              'read_at': null
            }
          ], next: '?page=2');
        }
        if (requestedPages.where((value) => value == 2).length == 1) {
          throw StateError('offline');
        }
        return notificationPage([
          {
            'id': 8,
            'title': 'Jadwal lama',
            'body': 'Ada jadwal lama.',
            'read_at': null
          }
        ]);
      },
      markRead: (_) async {},
      clear: () async => 0,
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Muat Lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Notifikasi berikutnya gagal dimuat.'), findsOneWidget);

    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(requestedPages, [1, 2, 2]);
    expect(find.text('Jadwal lama'), findsOneWidget);
    expect(find.text('Muat Lagi'), findsNothing);
  });

  testWidgets('shows a notification and marks it read', (tester) async {
    final read = <int>[];
    await tester.pumpWidget(MaterialApp(
        home: NotificationsPage(
      loadPage: (_) async => notificationPage([
        {
          'id': 7,
          'title': 'Jadwal baru',
          'body': 'Ada jadwal baru.',
          'read_at': null
        },
        {
          'id': 8,
          'title': 'Jadwal lama',
          'body': 'Ada jadwal lama.',
          'read_at': null
        }
      ]),
      markRead: (id) async => read.add(id),
      clear: () async => 0,
    )));
    await tester.pumpAndSettle();
    expect(find.text('Jadwal baru'), findsOneWidget);
    await tester.tap(find.text('Jadwal baru'));
    await tester.pumpAndSettle();
    expect(read, [7]);
  });

  testWidgets('shows an error and retries loading', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(MaterialApp(
        home: NotificationsPage(
      loadPage: (_) {
        attempts++;
        return attempts == 1
            ? Future.error(StateError('offline'))
            : Future.value(notificationPage([]));
      },
      markRead: (_) async {},
      clear: () async => 0,
    )));
    await tester.pumpAndSettle();

    expect(find.text('Notifikasi gagal dimuat.'), findsOneWidget);
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.text('Belum ada notifikasi.'), findsOneWidget);
  });

  testWidgets('reports when marking a notification as read fails',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: NotificationsPage(
      loadPage: (_) async => notificationPage([
        {
          'id': 7,
          'title': 'Jadwal baru',
          'body': 'Ada jadwal baru.',
          'read_at': null
        }
      ]),
      markRead: (_) async => throw StateError('offline'),
      clear: () async => 0,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jadwal baru'));
    await tester.pump();

    expect(
        find.text('Notifikasi belum dapat ditandai dibaca.'), findsOneWidget);
  });

  testWidgets('confirms clearing, shows loading, and hides after success',
      (tester) async {
    final clearResult = Completer<int>();
    var clearCalls = 0;
    await tester.pumpWidget(MaterialApp(
        home: NotificationsPage(
      loadPage: (_) async => notificationPage([
        {
          'id': 7,
          'title': 'Jadwal baru',
          'body': 'Ada jadwal baru.',
          'read_at': null
        }
      ]),
      markRead: (_) async {},
      clear: () {
        clearCalls++;
        return clearResult.future;
      },
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bersihkan'));
    await tester.pumpAndSettle();
    expect(
        find.textContaining('disembunyikan dari kotak masuk'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(clearCalls, 0);
    expect(find.text('Jadwal baru'), findsOneWidget);

    await tester.tap(find.text('Bersihkan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bersihkan').last);
    await tester.pump();
    expect(clearCalls, 1);
    expect(find.text('Membersihkan...'), findsOneWidget);

    clearResult.complete(2);
    await pumpToast(tester);
    expect(find.text('Belum ada notifikasi.'), findsOneWidget);
    expect(find.text('2 notifikasi disembunyikan dari kotak masuk.'),
        findsOneWidget);
  });

  testWidgets('keeps notifications and reports when clearing fails',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: NotificationsPage(
      loadPage: (_) async => notificationPage([
        {
          'id': 7,
          'title': 'Jadwal baru',
          'body': 'Ada jadwal baru.',
          'read_at': null
        }
      ]),
      markRead: (_) async {},
      clear: () async => throw StateError('offline'),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bersihkan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bersihkan').last);
    await pumpToast(tester);

    expect(find.text('Notifikasi belum dapat dibersihkan.'), findsOneWidget);
    expect(find.text('Jadwal baru'), findsOneWidget);
    expect(find.text('Bersihkan'), findsOneWidget);
  });

  testWidgets('opens where there is no provider scope, noting nothing',
      (tester) async {
    final api = StubApi();
    api.on('GET', '/api/v1/notifications/', json: notificationPage([]));
    di.registerSingleton<NetworkService>(api.network);
    addTearDown(() => di.unregister<NetworkService>());

    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () => NotificationsPage.open(context),
                child: const Text('Open')))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Belum ada notifikasi.'), findsOneWidget);
  });

  group('how the list is gone through is noted, never what it says', () {
    late FakeAnalyticsClient analytics;
    setUp(() => analytics = FakeAnalyticsClient());

    Map<String, dynamic> item(int id) => {
          'id': id,
          'title': 'Judul $id',
          'body': 'Isi $id.',
          'read_at': null,
        };

    Future<void> openList(
      WidgetTester tester, {
      Future<int> Function()? clear,
    }) async {
      await tester.pumpWidget(withAnalytics(
          MaterialApp(
              home: NotificationsPage(
            loadPage: (page) async => page == 1
                ? notificationPage([item(7), item(8)], next: '?page=2')
                : notificationPage([item(9)]),
            markRead: (_) async {},
            clear: clear ?? () async => 2,
          )),
          client: analytics));
      await tester.pumpAndSettle();
    }

    Future<void> clearAll(WidgetTester tester) async {
      await tester.tap(find.text('Bersihkan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bersihkan').last);
      await pumpToast(tester);
      await settleToasts(tester);
    }

    testWidgets('the list shown, a row opened and more asked for',
        (tester) async {
      await openList(tester);
      await tester.tap(find.text('Judul 8'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Muat Lagi'));
      await tester.pumpAndSettle();

      expect([for (final event in analytics.events) event.name],
          ['jelajah_dimulai', 'jelajah_item_dibuka', 'jelajah_dimuat_lagi']);
      expect(analytics.events.map((event) => event.properties['area']).toSet(),
          {'notifikasi'});
      expect(analytics.events.first.properties['jumlah_hasil_kelas'], '1_5');
      expect(analytics.events[1].properties['posisi_hasil_kelas'], '2_3');
      expect(analytics.events.last.properties['halaman_ke'], 2);
    });

    testWidgets('clearing the list, and whether it worked', (tester) async {
      await openList(tester);
      await clearAll(tester);

      expect(analytics.events.last.name, 'notifikasi_dibersihkan');
      expect(analytics.events.last.properties, {'berhasil': true});
    });

    testWidgets('a clearing that failed', (tester) async {
      await openList(tester, clear: () async => throw StateError('offline'));
      await clearAll(tester);

      expect(analytics.events.last.name, 'notifikasi_dibersihkan');
      expect(analytics.events.last.properties, {'berhasil': false});
    });
  });

  testWidgets('opens the notification history endpoint', (tester) async {
    final api = StubApi();
    api.on('GET', '/api/v1/notifications/',
        json: notificationPage([
          {
            'id': 7,
            'title': 'Jadwal baru',
            'body': 'Ada jadwal baru.',
            'read_at': null
          }
        ]));
    api.on('POST', '/api/v1/notifications/7/read/', json: {});
    api.on('POST', '/api/v1/notifications/clear/', json: {'hidden_count': 1});
    di.registerSingleton<NetworkService>(api.network);
    addTearDown(() => di.unregister<NetworkService>());

    final analytics = FakeAnalyticsClient();
    await tester.pumpWidget(withAnalytics(
        MaterialApp(
            home: Builder(
                builder: (context) => TextButton(
                    onPressed: () => NotificationsPage.open(context),
                    child: const Text('Open')))),
        client: analytics));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    // That the list was opened, and by which way, never what it says.
    expect(analytics.events.first.name, 'notifikasi_dibuka');
    expect(analytics.events.first.properties, {'via': 'lonceng'});

    expect(find.text('Jadwal baru'), findsOneWidget);
    expect(api.requests.first.query, {'page': '1', 'page_size': '20'});
    await tester.tap(find.text('Jadwal baru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bersihkan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bersihkan').last);
    await pumpToast(tester);
    expect(
        api.requests.map((request) => request.path),
        containsAll([
          '/api/v1/notifications/',
          '/api/v1/notifications/7/read/',
          '/api/v1/notifications/clear/',
        ]));
    expect(find.text('Belum ada notifikasi.'), findsOneWidget);
  });
}
