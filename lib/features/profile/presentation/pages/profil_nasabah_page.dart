import 'package:pilah_mobile/core/analytics/analytics_client.dart';
import 'package:pilah_mobile/features/profile/analytics/profile_analytics.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/my_roles_section.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/role_switcher.dart';
import 'package:pilah_mobile/core/bases/widgets/app_confirm_dialog.dart';
import 'package:pilah_mobile/core/bases/widgets/app_refresh_indicator.dart';
import 'package:pilah_mobile/design/constants/form_style.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_consent_provider.dart';
import 'package:pilah_mobile/features/analytics/presentation/widgets/analytics_consent_card.dart';
import 'package:pilah_mobile/features/beranda/data/nasabah_repository.dart';
import 'package:pilah_mobile/features/beranda/presentation/widgets/nasabah_resource.dart';
import 'package:pilah_mobile/services/di.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/layout/app_page_header.dart';
import 'package:pilah_mobile/design/layout/content_frame.dart';
import 'package:pilah_mobile/design/layout/layout_breakpoint.dart';
import 'package:pilah_mobile/design/layout/navigation_form.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/web_content_surface.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/widgets/app_date_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pilah_mobile/design/constants/nasabah_style.dart';
import 'package:pilah_mobile/design/widgets/nasabah_page_app_bar.dart';
import 'package:pilah_mobile/design/widgets/nasabah_card.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';

import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/legal_information.dart';

import 'package:pilah_mobile/design/widgets/app_tap_target.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

/// Shows the nasabah's own profile and lets them edit the fields the backend
/// allows (nama, no_hp, jenis_kelamin, tanggal_lahir, alamat). Email, role and
/// id are always read-only.
class ProfilNasabahPage extends ConsumerWidget {
  const ProfilNasabahPage({super.key, this.isWeb = kIsWeb});

  final bool isWeb;

  Future<void> _logout(BuildContext context) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Keluar dari akun?',
      message: 'Anda perlu masuk kembali untuk mengakses akun ini.',
      confirmLabel: 'Ya, Keluar',
      destructive: true,
    );
    if (confirmed && context.mounted) {
      ProviderScope.containerOf(context, listen: false)
          .read(authenticationProvider.notifier)
          .logout();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authenticationProvider);
    final auth = state is Authenticated ? state.authEntity : null;
    final webHeader =
        isWeb && context.layoutBreakpoint != LayoutBreakpoint.compact;
    return Scaffold(
      backgroundColor:
          WebContentSurface.pageColor(context, phone: NasabahStyle.background),
      appBar: webHeader ? null : const NasabahPageAppBar(title: 'Profil'),
      body: SafeArea(
          child: _ProfilNasabahBody(
              auth: auth,
              onLogout: () => _logout(context),
              isWeb: isWeb,
              webHeader: webHeader)),
    );
  }
}

/// Owns the reload handle across rebuilds so a pull can reach the
/// [NasabahResource] below without the page itself managing a request.
class _ProfilNasabahBody extends StatefulWidget {
  const _ProfilNasabahBody(
      {required this.auth,
      required this.onLogout,
      required this.isWeb,
      required this.webHeader});
  final AuthEntity? auth;
  final VoidCallback onLogout;
  final bool isWeb;
  final bool webHeader;
  @override
  State<_ProfilNasabahBody> createState() => _ProfilNasabahBodyState();
}

class _ProfilNasabahBodyState extends State<_ProfilNasabahBody> {
  Future<void> Function()? _reload;

  @override
  Widget build(BuildContext context) {
    final auth = widget.auth;
    final content = AppRefreshIndicator(
      onRefresh: () => _reload?.call() ?? Future<void>.value(),
      child: Builder(
          builder: (context) => ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: ContentFrame.insetOf(context).add(widget.webHeader
                      ? const EdgeInsets.fromLTRB(
                          AppSpacing.webGutter,
                          AppSpacing.webTop,
                          AppSpacing.webGutter,
                          AppSpacing.xl)
                      : const EdgeInsets.all(AppSpacing.lg)),
                  children: [
                    if (widget.webHeader) ...[
                      const AppPageHeader(title: 'Profil'),
                      const SizedBox(height: AppSpacing.xl),
                    ],
                    if (auth?.role != 'nasabah')
                      Text('Silakan masuk untuk melihat profil Anda.',
                          style: NasabahStyle.text(15))
                    else
                      NasabahResource<NasabahIdentity>(
                        key: ValueKey((auth!.id, auth.email)),
                        load: () => di<NasabahRepository>().profile(),
                        registerReload: (reload) => _reload = reload,
                        builder: (context, identity) => _ProfileBody(
                            key: ObjectKey(identity),
                            identity: identity,
                            isWeb: widget.isWeb,
                            onLogout: widget.onLogout),
                      ),
                  ])),
    );
    return widget.isWeb
        ? ContentFrame(maxWidth: NasabahStyle.maxWidth, child: content)
        : Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: NasabahStyle.maxWidth),
              child: content,
            ));
  }
}

class _IdentityCard extends ConsumerWidget {
  const _IdentityCard({required this.name, required this.isWeb});
  final String name;
  final bool isWeb;

  /// Rail lebar sudah memuat kartu peran, jadi kartu identitas ini tidak
  /// mengulang "Ganti ke ...". Hanya `railExtended`: rail yang diciutkan
  /// memegang kontrolnya sebagai ikon bertooltip, dan di lebar itu kontrol
  /// berlabel di halaman ini masih satu-satunya yang menyebut tujuannya.
  bool _railShowsRoleCard(BuildContext context) =>
      NavigationForm.resolve(
        isWeb: isWeb,
        width: MediaQuery.sizeOf(context).width,
      ) ==
      NavigationForm.railExtended;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authenticationProvider);
    final auth = state is Authenticated ? state.authEntity : null;
    return NasabahCard(
        padding: 24,
        radius: 24,
        child: Column(children: [
          CircleAvatar(
              radius: 36,
              backgroundColor: NasabahStyle.emeraldLight,
              child: Text(
                  name.isEmpty ? 'N' : name.characters.first.toUpperCase(),
                  style: NasabahStyle.text(28,
                      weight: AppFontWeight.bold,
                      color: NasabahStyle.emeraldDark))),
          const SizedBox(height: 16),
          Text(name.isEmpty ? 'Nama belum tersedia' : name,
              textAlign: TextAlign.center,
              style: NasabahStyle.text(20, weight: AppFontWeight.bold)),
          const SizedBox(height: 12),
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                  color: NasabahStyle.emeraldLight,
                  borderRadius: BorderRadius.circular(AppRadius.sm)),
              child: Text('Nasabah',
                  style: NasabahStyle.text(13,
                      weight: AppFontWeight.semibold,
                      color: NasabahStyle.emeraldDark))),
          if (RoleSwitcher.isAvailableFor(auth) &&
              !_railShowsRoleCard(context)) ...[
            const SizedBox(height: AppSpacing.lg),
            const ConnectedRoleSwitcher(),
          ],
        ]));
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.email});
  final String email;
  @override
  Widget build(BuildContext context) => NasabahCard(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.mail_outline, color: NasabahStyle.emerald),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('EMAIL',
              style: NasabahStyle.text(11,
                  weight: AppFontWeight.semibold,
                  color: NasabahStyle.labelMuted)),
          const SizedBox(height: 4),
          Text(email.isEmpty ? 'Email belum tersedia' : email,
              style: NasabahStyle.text(15)),
        ])),
      ]));
}

class _LogoutCard extends StatelessWidget {
  const _LogoutCard({required this.onLogout});
  final VoidCallback onLogout;
  @override
  Widget build(BuildContext context) => NasabahCard(
      padding: 20,
      radius: 20,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                  color: NasabahStyle.emeraldLight, shape: BoxShape.circle),
              child: const Icon(Icons.logout,
                  color: NasabahStyle.emeraldDark, size: 20)),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Keluar dari Akun',
                    style:
                        NasabahStyle.text(15, weight: AppFontWeight.semibold)),
                const SizedBox(height: 4),
                Text('Anda perlu masuk kembali untuk mengakses akun ini.',
                    style: NasabahStyle.text(13, color: NasabahStyle.muted)),
              ])),
        ]),
        const SizedBox(height: 16),
        AppButton(
          label: 'Keluar',
          variant: AppButtonVariant.neutral,
          onPressed: onLogout,
        ),
      ]));
}

const _profileNotFilled = 'Belum diisi';
const _maleGenderApiValue = 'laki-laki';
const _maleGenderLabel = 'Laki-laki';

String _jenisKelaminLabel(String value) => switch (value) {
      _maleGenderApiValue => _maleGenderLabel,
      'perempuan' => 'Perempuan',
      _ => _profileNotFilled,
    };

/// Owns the nasabah's editable fields locally so a save reflects instantly —
/// [NasabahResource] only knows how to re-run its GET, not merge a PATCH
/// result back into the tree above it.
class _ProfileBody extends StatefulWidget {
  const _ProfileBody(
      {super.key,
      required this.identity,
      required this.isWeb,
      required this.onLogout});
  final NasabahIdentity identity;
  final bool isWeb;
  final VoidCallback onLogout;
  @override
  State<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends State<_ProfileBody> {
  late NasabahIdentity _identity = widget.identity;
  bool _editing = false;
  bool _saving = false;
  String? _error;
  late final _namaCtrl = TextEditingController(text: _identity.name);
  late final _noHpCtrl = TextEditingController(text: _identity.noHp);
  late final _alamatCtrl = TextEditingController(text: _identity.alamat);
  late String _jenisKelamin = _identity.jenisKelamin;
  DateTime? _tanggalLahir;
  ProfileEditTracking? _tracking;

  @override
  void initState() {
    super.initState();
    _tanggalLahir = _identity.tanggalLahir;
  }

  @override
  void dispose() {
    _noteClosed();
    _namaCtrl.dispose();
    _noHpCtrl.dispose();
    _alamatCtrl.dispose();
    super.dispose();
  }

  void _resetFields() {
    _namaCtrl.text = _identity.name;
    _noHpCtrl.text = _identity.noHp;
    _alamatCtrl.text = _identity.alamat;
    _jenisKelamin = _identity.jenisKelamin;
    _tanggalLahir = _identity.tanggalLahir;
  }

  AnalyticsClient get _analytics =>
      ProviderScope.containerOf(context, listen: false)
          .read(analyticsClientProvider);

  /// Told while the fields still hold what was typed. Nothing is noted when no
  /// edit is open, or when the one that was has been saved.
  void _noteClosed() => _tracking?.closed(
      changed: _changedFields(_namaCtrl.text.trim(), _noHpCtrl.text.trim(),
              _alamatCtrl.text.trim())
          .length);

  void _startEdit() {
    _tracking = ProfileEditTracking(_analytics);
    setState(() {
      _resetFields();
      _editing = true;
      _error = null;
    });
  }

  void _cancel() {
    _noteClosed();
    setState(() {
      _resetFields();
      _editing = false;
      _error = null;
    });
  }

  bool _sameDate(DateTime? a, DateTime? b) =>
      a == null && b == null ||
      (a != null &&
          b != null &&
          a.year == b.year &&
          a.month == b.month &&
          a.day == b.day);

  Future<void> _pickTanggalLahir() async {
    final now = DateTime.now();
    final picked = await showAppDatePicker(
      context: context,
      initialDate: _tanggalLahir ?? DateTime(now.year - 20),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (!mounted) return;
    if (picked != null) setState(() => _tanggalLahir = picked);
  }

  /// Which parts of the profile differ from what is saved, by name only.
  Set<ProfileSettingsField> _changedFields(
          String nama, String noHp, String alamat) =>
      {
        if (nama != _identity.name) ProfileSettingsField.name,
        if (noHp != _identity.noHp) ProfileSettingsField.phone,
        if (alamat != _identity.alamat) ProfileSettingsField.address,
        if (_jenisKelamin != _identity.jenisKelamin)
          ProfileSettingsField.gender,
        if (!_sameDate(_tanggalLahir, _identity.tanggalLahir))
          ProfileSettingsField.birthDate,
      };

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final nama = _namaCtrl.text.trim();
    final noHp = _noHpCtrl.text.trim();
    final alamat = _alamatCtrl.text.trim();
    final changed = _changedFields(nama, noHp, alamat);
    final analytics = _analytics;
    final tracking = _tracking;
    tracking?.sending();
    try {
      final updated = await di<NasabahRepository>().updateProfile(
        nama: nama != _identity.name ? nama : null,
        noHp: noHp != _identity.noHp ? noHp : null,
        jenisKelamin:
            _jenisKelamin != _identity.jenisKelamin ? _jenisKelamin : null,
        tanggalLahir: _sameDate(_tanggalLahir, _identity.tanggalLahir)
            ? null
            : _tanggalLahir,
        alamat: alamat != _identity.alamat ? alamat : null,
      );
      tracking?.saved();
      if (changed.isNotEmpty) profileSettingsSaved(analytics, changed);
      if (!mounted) return;
      setState(() {
        _identity = updated;
        _editing = false;
        _saving = false;
      });
      _resetFields();
    } on NasabahApiException catch (e) {
      tracking?.sendFailed(e.statusCode);
      _showSaveError(e.message);
    } catch (_) {
      tracking?.sendFailed(null);
      _showSaveError(
          'Perubahan gagal disimpan. Periksa koneksi dan coba lagi.');
    }
  }

  void _showSaveError(String message) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _IdentityCard(name: _identity.name.trim(), isWeb: widget.isWeb),
          const SizedBox(height: 24),
          Text('Informasi Akun',
              style: NasabahStyle.text(17, weight: AppFontWeight.semibold)),
          const SizedBox(height: 12),
          _AccountCard(email: _identity.email.trim()),
          const SizedBox(height: 12),
          const LegalInformationButton(),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Informasi Pribadi',
                  style: NasabahStyle.text(17, weight: AppFontWeight.semibold)),
              if (!_editing)
                IconButton(
                    tooltip: 'Ubah profil',
                    onPressed: _startEdit,
                    icon: const Icon(Icons.edit_outlined,
                        color: NasabahStyle.emerald)),
            ],
          ),
          const SizedBox(height: 12),
          _editing
              ? _ProfileEditForm(
                  namaCtrl: _namaCtrl,
                  noHpCtrl: _noHpCtrl,
                  alamatCtrl: _alamatCtrl,
                  jenisKelamin: _jenisKelamin,
                  tanggalLahir: _tanggalLahir,
                  saving: _saving,
                  error: _error,
                  onJenisKelamin: (v) => setState(() => _jenisKelamin = v),
                  onPickTanggalLahir: _pickTanggalLahir,
                  onCancel: _saving ? null : _cancel,
                  onSave: _saving ? null : _save,
                )
              : _ProfileDetailsCard(identity: _identity),
          const SizedBox(height: 24),
          const MyRolesSection(),
          // Only where it applies, so a hidden card leaves no gap.
          Consumer(
              builder: (context, ref, _) =>
                  ref.watch(analyticsToggleVisibleProvider)
                      ? const Padding(
                          padding: EdgeInsets.only(top: 24),
                          child: AnalyticsConsentCard())
                      : const SizedBox.shrink()),
          const SizedBox(height: 24),
          _LogoutCard(onLogout: widget.onLogout),
        ],
      );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(
      {required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: NasabahStyle.emerald),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: NasabahStyle.text(11,
                  weight: AppFontWeight.semibold,
                  color: NasabahStyle.labelMuted)),
          const SizedBox(height: 4),
          Text(value, style: NasabahStyle.text(15)),
        ])),
      ]);
}

class _ProfileDetailsCard extends StatelessWidget {
  const _ProfileDetailsCard({required this.identity});
  final NasabahIdentity identity;
  @override
  Widget build(BuildContext context) => NasabahCard(
        child: Column(children: [
          _DetailRow(
              icon: Icons.phone_iphone_outlined,
              label: 'NOMOR HP',
              value: identity.noHp.isEmpty ? _profileNotFilled : identity.noHp),
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1, color: NasabahStyle.line)),
          _DetailRow(
              icon: Icons.wc_outlined,
              label: 'JENIS KELAMIN',
              value: _jenisKelaminLabel(identity.jenisKelamin)),
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1, color: NasabahStyle.line)),
          _DetailRow(
              icon: Icons.cake_outlined,
              label: 'TANGGAL LAHIR',
              value: identity.tanggalLahir == null
                  ? _profileNotFilled
                  : nasabahDate(identity.tanggalLahir!)),
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1, color: NasabahStyle.line)),
          _DetailRow(
              icon: Icons.location_on_outlined,
              label: 'ALAMAT',
              value: identity.alamat.isEmpty
                  ? _profileNotFilled
                  : identity.alamat),
        ]),
      );
}

class _ProfileEditForm extends StatelessWidget {
  const _ProfileEditForm({
    required this.namaCtrl,
    required this.noHpCtrl,
    required this.alamatCtrl,
    required this.jenisKelamin,
    required this.tanggalLahir,
    required this.saving,
    required this.error,
    required this.onJenisKelamin,
    required this.onPickTanggalLahir,
    required this.onCancel,
    required this.onSave,
  });
  final TextEditingController namaCtrl, noHpCtrl, alamatCtrl;
  final String jenisKelamin;
  final DateTime? tanggalLahir;
  final bool saving;
  final String? error;
  final ValueChanged<String> onJenisKelamin;
  final VoidCallback onPickTanggalLahir;
  final VoidCallback? onCancel;
  final VoidCallback? onSave;

  Widget _fieldLabel(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(text,
          style: NasabahStyle.text(11,
              weight: AppFontWeight.semibold, color: NasabahStyle.labelMuted)));

  Widget _genderOption(String value, String label) {
    final selected = jenisKelamin == value;
    return Expanded(
      child: AppTapTarget(
        onTap: () => onJenisKelamin(value),
        selected: selected,
        inGroup: true,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
              color: selected ? NasabahStyle.emerald : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                  color: selected ? NasabahStyle.emerald : NasabahStyle.line)),
          child: Text(label,
              style: NasabahStyle.text(14,
                  weight: AppFontWeight.semibold,
                  color: selected ? Colors.white : NasabahStyle.ink)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => NasabahCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _fieldLabel('NAMA LENGKAP'),
          TextField(
              controller: namaCtrl,
              style: NasabahStyle.text(15),
              cursorColor: NasabahStyle.emerald,
              decoration: appInputDecoration()),
          const SizedBox(height: 16),
          _fieldLabel('NOMOR HP'),
          TextField(
              controller: noHpCtrl,
              keyboardType: TextInputType.phone,
              style: NasabahStyle.text(15),
              cursorColor: NasabahStyle.emerald,
              decoration: appInputDecoration()),
          const SizedBox(height: 16),
          _fieldLabel('JENIS KELAMIN'),
          Row(children: [
            _genderOption(_maleGenderApiValue, _maleGenderLabel),
            const SizedBox(width: 12),
            _genderOption('perempuan', 'Perempuan'),
          ]),
          const SizedBox(height: 16),
          _fieldLabel('TANGGAL LAHIR'),
          InkWell(
            onTap: onPickTanggalLahir,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              decoration: BoxDecoration(
                  border: Border.all(color: NasabahStyle.line),
                  borderRadius:
                      BorderRadius.circular(NasabahStyle.inputRadius)),
              child: Row(children: [
                const Icon(Icons.calendar_today_outlined,
                    size: 18, color: NasabahStyle.emerald),
                const SizedBox(width: 8),
                Text(
                    tanggalLahir == null
                        ? 'Pilih tanggal lahir'
                        : nasabahDate(tanggalLahir!),
                    style: NasabahStyle.text(15)),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          _fieldLabel('ALAMAT'),
          TextField(
              controller: alamatCtrl,
              maxLines: 3,
              style: NasabahStyle.text(15),
              cursorColor: NasabahStyle.emerald,
              decoration: appInputDecoration()),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error!, style: NasabahStyle.text(13, color: AppColors.danger)),
          ],
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
                child: AppButton(
              label: 'Batal',
              variant: AppButtonVariant.neutral,
              onPressed: onCancel,
            )),
            const SizedBox(width: 12),
            Expanded(
                child: AppButton(
              label: saving ? 'Menyimpan...' : 'Simpan Perubahan',
              onPressed: onSave,
            )),
          ]),
        ]),
      );
}
