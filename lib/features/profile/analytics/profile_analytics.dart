import 'package:clock/clock.dart';
import 'package:pilah_mobile/core/analytics/analytics_client.dart';
import 'package:pilah_mobile/core/analytics/form_abandonment.dart';

/// A part of the profile settings that the one Simpan button can save.
enum ProfileSettingsField {
  bankName('nama_bank'),
  address('alamat'),
  phone('nomor_hp'),
  logo('logo'),
  waTemplate('template_wa'),
  name('nama'),
  gender('jenis_kelamin'),
  birthDate('tanggal_lahir');

  const ProfileSettingsField(this.wire);

  /// The fixed name that is sent.
  final String wire;
}

/// The profile settings were saved. Only the names of the fields that changed
/// are sent, in a fixed order: the names, addresses, phone numbers, dates and
/// the WhatsApp template's text stay in the app.
void profileSettingsSaved(
  AnalyticsClient client,
  Set<ProfileSettingsField> changed,
) =>
    client.capture('profil_pengaturan_disimpan', {
      'bidang_diubah': [
        for (final field in ProfileSettingsField.values)
          if (changed.contains(field)) field.wire,
      ],
    });

/// The Pengurus Utama role was handed to another pengurus. Only whether it
/// worked is sent, never who the role went to.
void primaryTransferred(AnalyticsClient client, {required bool success}) =>
    client.capture('pengurus_utama_dialihkan', {'berhasil': success});

/// A pengurus was removed from the bank sampah. Only whether it worked is sent,
/// never who was removed.
void memberRemoved(AnalyticsClient client, {required bool success}) =>
    client.capture('pengurus_dikeluarkan', {'berhasil': success});

/// Copying the invite link was tried. It says whether it worked, and the link
/// itself is never sent.
void inviteLinkCopied(AnalyticsClient client, {required bool success}) =>
    client.capture('undangan_tautan_disalin', {'berhasil': success});

/// One try at editing the nasabah's own profile, from Ubah to a save or a way
/// out. What was typed is never sent: only how long it took, how many parts had
/// changed, and the server's status when it refused. A save that landed is told
/// by [profileSettingsSaved].
class ProfileEditTracking {
  ProfileEditTracking(this._client) : _startedAt = clock.now() {
    _abandonment.opened();
    _client.capture('profil_ubah_dimulai');
  }

  final AnalyticsClient _client;
  final DateTime _startedAt;
  int _changed = 0;
  late final _abandonment = FormAbandonment(() =>
      _send('profil_ubah_dibatalkan', {'jumlah_bidang_diubah': _changed}));

  void sending() => _abandonment.sending();

  void saved() => _abandonment.saved();

  /// The save failed; [status] is null when no answer came back.
  void sendFailed(int? status) {
    _send('profil_ubah_gagal', {'http_status': status});
    _abandonment.sendFailed();
  }

  /// The form was left with [changed] parts differing from what is saved.
  void closed({required int changed}) {
    _changed = changed;
    _abandonment.closed();
  }

  void _send(String event, Map<String, Object?> properties) =>
      _client.capture(event, {
        'durasi_detik': clock.now().difference(_startedAt).inSeconds,
        ...properties,
      });
}
