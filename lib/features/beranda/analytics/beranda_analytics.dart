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
