import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/analytics/browse_analytics.dart';

import '../../support/fake_analytics_client.dart';

void main() {
  late FakeAnalyticsClient client;
  late DateTime now;
  var flows = 0;

  BrowseAnalytics browse() => BrowseAnalytics(
        client,
        area: 'riwayat_setoran',
        clock: () => now,
        newFlowId: () => 'alur-${++flows}',
      );

  setUp(() {
    client = FakeAnalyticsClient();
    now = DateTime(2026, 12, 3, 10);
    flows = 0;
  });

  List<String> names() => [for (final event in client.events) event.name];

  test('a first page on screen starts a visit, with a class of how many', () {
    browse().shown(count: 12);

    expect(names(), ['jelajah_dimulai']);
    expect(client.events.single.properties, {
      'alur_id': 'alur-1',
      'area': 'riwayat_setoran',
      'jumlah_hasil_kelas': '6_20',
    });
  });

  test('opening a row says where it was, how long it took and how deep', () {
    final list = browse()..shown(count: 40);
    list.loadedMore(2);
    now = now.add(const Duration(seconds: 7));

    list.opened(position: 14);

    expect(names(),
        ['jelajah_dimulai', 'jelajah_dimuat_lagi', 'jelajah_item_dibuka']);
    expect(client.events[1].properties,
        {'alur_id': 'alur-1', 'area': 'riwayat_setoran', 'halaman_ke': 2});
    expect(client.events.last.properties, {
      'alur_id': 'alur-1',
      'area': 'riwayat_setoran',
      'posisi_hasil_kelas': 'lebih_10',
      'durasi_detik': 7,
      'halaman_ke': 2,
    });
  });

  test('a new first page is a new visit, back on page one', () {
    final list = browse()
      ..shown(count: 40)
      ..loadedMore(3);

    list
      ..shown(count: 0)
      ..opened(position: 1);

    expect(client.events[2].properties['alur_id'], 'alur-2');
    expect(client.events[2].properties['jumlah_hasil_kelas'], '0');
    expect(client.events.last.properties['halaman_ke'], 1);
    expect(client.events.last.properties['posisi_hasil_kelas'], '1');
  });

  test('nothing is said before a first page was seen', () {
    browse()
      ..loadedMore(2)
      ..opened(position: 1);

    expect(client.events, isEmpty);
  });
}
