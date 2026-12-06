import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/features/profile/analytics/profile_analytics.dart';

import '../../../support/fake_analytics_client.dart';

void main() {
  late FakeAnalyticsClient client;

  setUp(() => client = FakeAnalyticsClient());

  test('saved settings name the fields that changed, in a fixed order', () {
    profileSettingsSaved(client, {
      ProfileSettingsField.waTemplate,
      ProfileSettingsField.bankName,
      ProfileSettingsField.phone,
    });

    expect(client.events.single.name, 'profil_pengaturan_disimpan');
    expect(client.events.single.properties, {
      'bidang_diubah': ['nama_bank', 'nomor_hp', 'template_wa'],
    });
  });

  test('every field has its own fixed name', () {
    profileSettingsSaved(client, ProfileSettingsField.values.toSet());

    expect(client.events.single.properties['bidang_diubah'], [
      'nama_bank',
      'alamat',
      'nomor_hp',
      'logo',
      'template_wa',
      'nama',
      'jenis_kelamin',
      'tanggal_lahir',
    ]);
  });

  test('copying the invite link says whether it worked, and nothing more', () {
    inviteLinkCopied(client, success: true);
    inviteLinkCopied(client, success: false);

    expect(
        client.events.map((e) => e.name).toSet(), {'undangan_tautan_disalin'});
    expect(client.events.map((e) => e.properties), [
      {'berhasil': true},
      {'berhasil': false},
    ]);
  });

  test('handing over the role says whether it worked, never to whom', () {
    primaryTransferred(client, success: true);
    primaryTransferred(client, success: false);

    expect(
        client.events.map((e) => e.name).toSet(), {'pengurus_utama_dialihkan'});
    expect(client.events.map((e) => e.properties), [
      {'berhasil': true},
      {'berhasil': false},
    ]);
  });

  test('removing a pengurus says whether it worked, never who', () {
    memberRemoved(client, success: true);
    memberRemoved(client, success: false);

    expect(client.events.map((e) => e.name).toSet(), {'pengurus_dikeluarkan'});
    expect(client.events.map((e) => e.properties), [
      {'berhasil': true},
      {'berhasil': false},
    ]);
  });
}
