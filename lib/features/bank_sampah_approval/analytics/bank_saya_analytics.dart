import 'package:pilah_mobile/core/analytics/analytics_client.dart';

/// Where "Bank sampah saya" was opened from.
enum MyBanksEntryPoint {
  homeCard('kartu_beranda'),
  awaitingApproval('menunggu_verifikasi'),
  lockedNotice('pesan_terkunci'),
  schedule('jadwal');

  const MyBanksEntryPoint(this.wire);

  /// The fixed name that is sent.
  final String wire;
}

/// Where the active bank was changed.
enum ActiveBankSource {
  myBanks('bank_saya'),
  applicationDetail('detail_pengajuan');

  const ActiveBankSource(this.wire);

  /// The fixed name that is sent.
  final String wire;
}

/// Where an application to a bank sampah was started or sent from.
enum ApplicationSource {
  myBanks('bank_saya'),
  awaitingApproval('menunggu_verifikasi');

  const ApplicationSource(this.wire);

  /// The fixed name that is sent.
  final String wire;
}

/// A nasabah opened "Bank sampah saya".
void myBanksOpened(AnalyticsClient client, MyBanksEntryPoint from) =>
    client.capture('bank_saya_dibuka', {'sumber': from.wire});

/// The call button of a bank's contact was pressed. The number is never sent.
void bankContactCalled(AnalyticsClient client) =>
    client.capture('bank_pic_dihubungi', {'sumber': 'detail_bank_saya'});

/// Another bank was made the active one. Which bank is never sent.
void activeBankChanged(AnalyticsClient client, ActiveBankSource from) =>
    client.capture('bank_aktif_diganti', {'sumber': from.wire});

/// The application form was opened.
void bankApplicationStarted(AnalyticsClient client, ApplicationSource from) =>
    client.capture('pengajuan_bank_dimulai', {'sumber': from.wire});

/// The application form closed saying it was sent.
void bankApplicationSent(AnalyticsClient client, ApplicationSource from) =>
    client.capture('pengajuan_bank_dikirim', {'sumber': from.wire});
