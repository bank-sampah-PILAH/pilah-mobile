import 'package:pilah_mobile/core/analytics/analytics_client.dart';

/// The nasabah pressed Unduh on the previewed report. Whether the device then
/// kept the file is the device's business and is not reported.
void reportDownloaded(AnalyticsClient client) =>
    client.capture('laporan_diunduh', {'format': 'pdf'});
