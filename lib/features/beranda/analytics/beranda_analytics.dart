import 'package:clock/clock.dart';
import 'package:pilah_mobile/core/analytics/analytics_client.dart';

/// Which way in was used to open a screen that has more than one: the address
/// alone cannot tell them apart.
enum NasabahEntryPoint {
  balanceCard('kartu_saldo'),
  seeAll('lihat_semua'),
  scheduleCard('kartu_beranda'),
  navigation('navigasi');

  const NasabahEntryPoint(this.wire);

  /// The fixed name that is sent.
  final String wire;
}

/// A nasabah opened Tabungan (the savings and its history).
void tabunganOpened(AnalyticsClient client, NasabahEntryPoint from) =>
    client.capture('tabungan_dibuka', {'sumber': from.wire});

/// A nasabah opened the schedule calendar.
void jadwalCalendarOpened(AnalyticsClient client, NasabahEntryPoint from) =>
    client.capture('kalender_jadwal_dibuka', {'sumber': from.wire});

/// Times the first load of the nasabah home: the home itself, then the nearest
/// schedule drawn under it. Only the first one is told, because a reload or a
/// return to the app is not a new wait on a blank page.
class HomeLoadTimer {
  HomeLoadTimer(this._client) : _startedAt = clock.now();

  final AnalyticsClient _client;
  final DateTime _startedAt;
  bool _reported = false;

  /// The home request. When it fails there is no schedule to wait for.
  Future<T> home<T>(Future<T> request) async {
    try {
      return await request;
    } catch (_) {
      _report(failedSections: 1);
      rethrow;
    }
  }

  /// The nearest schedule request, the last part to arrive.
  Future<T> schedule<T>(Future<T> request) async {
    var failed = 1;
    try {
      final result = await request;
      failed = 0;
      return result;
    } finally {
      _report(failedSections: failed);
    }
  }

  void _report({required int failedSections}) {
    if (_reported) return;
    _reported = true;
    _client.capture('beranda_dimuat', {
      'durasi_muat_detik': clock.now().difference(_startedAt).inSeconds,
      'jumlah_bagian_gagal': failedSections,
    });
  }
}
