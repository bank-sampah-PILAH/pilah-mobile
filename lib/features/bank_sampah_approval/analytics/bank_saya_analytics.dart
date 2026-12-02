import 'package:clock/clock.dart';
import 'package:pilah_mobile/core/analytics/analytics_client.dart';
import 'package:pilah_mobile/core/analytics/form_abandonment.dart';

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

/// The application form itself, from opening to being sent or left. Which bank
/// was chosen is never sent, only whether one had been.
class ApplicationFormTracking {
  ApplicationFormTracking(this._client) : _openedAt = clock.now() {
    _abandonment.opened();
  }

  final AnalyticsClient _client;
  final DateTime _openedAt;
  bool _bankChosen = false;
  late final _abandonment = FormAbandonment(() => _send(
      'pengajuan_bank_dibatalkan',
      {'langkah_terakhir': _bankChosen ? 'sudah_pilih' : 'belum_pilih'}));

  /// Send was pressed with no bank chosen.
  void noBankChosen() =>
      _send('pengajuan_bank_gagal', {'alasan': 'bank_belum_dipilih'});

  void sending() => _abandonment.sending();

  void sent() => _abandonment.saved();

  void refused() {
    _send('pengajuan_bank_gagal', {'alasan': 'ditolak_server'});
    _abandonment.sendFailed();
  }

  void closed({required bool bankChosen}) {
    _bankChosen = bankChosen;
    _abandonment.closed();
  }

  void _send(String event, Map<String, Object?> properties) =>
      _client.capture(event, {
        'durasi_detik': clock.now().difference(_openedAt).inSeconds,
        ...properties,
      });
}
