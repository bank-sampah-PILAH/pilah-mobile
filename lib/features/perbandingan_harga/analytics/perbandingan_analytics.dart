import 'package:pilah_mobile/core/analytics/analytics_client.dart';

/// A price comparison was opened from a bank's detail. Which bank, which kind
/// of waste and the prices stay in the app.
void comparisonOpened(AnalyticsClient client) =>
    client.capture('perbandingan_dibuka', {'sumber': 'detail_bank'});

/// Another bank was added to the comparison, [compared] banks in all.
void comparisonBankAdded(AnalyticsClient client, int compared) =>
    client.capture('perbandingan_bank_ditambah', {'jumlah_dipilih': compared});
