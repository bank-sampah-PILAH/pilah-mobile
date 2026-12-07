import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/role_switcher.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/my_roles_section.dart';
import 'package:pilah_mobile/core/router/pushed_page_surface.dart';
import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'dart:async';

import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/core/router/app_locations.dart';
import 'package:pilah_mobile/design/constants/form_style.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/widgets/app_back_header.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/map/presentation/pages/map_picker_page.dart';
import 'package:pilah_mobile/features/map/presentation/widgets/location_service.dart';
import 'package:pilah_mobile/features/map/presentation/widgets/mini_lokasi_map.dart';
import 'package:pilah_mobile/features/profile/presentation/pages/profil_nasabah_page.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:pilah_mobile/core/bases/widgets/app_refresh_indicator.dart';
import 'package:pilah_mobile/core/bases/widgets/app_confirm_dialog.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/core/bases/widgets/custom_status_badge.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_consent_provider.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/analytics/presentation/widgets/analytics_consent_card.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/layout/app_page_header.dart';
import 'package:pilah_mobile/design/layout/content_frame.dart';
import 'package:pilah_mobile/design/layout/layout_breakpoint.dart';
import 'package:pilah_mobile/design/layout/navigation_form.dart';
import 'package:pilah_mobile/features/authentication/domain/model/auth.dart';

import 'package:pilah_mobile/features/authentication/presentation/states/authentication_states.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';

import 'package:pilah_mobile/features/authentication/presentation/pages/login_page.dart';
import 'package:pilah_mobile/features/profile/domain/entities/profile_entities.dart';
import 'package:pilah_mobile/features/profile/analytics/profile_analytics.dart';
import 'package:pilah_mobile/features/profile/domain/wa_template_preview.dart';
import 'package:pilah_mobile/features/profile/presentation/providers/profile_provider.dart';
import 'package:pilah_mobile/features/profile/presentation/states/profile_state.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/wa_variable_chips.dart';
import 'package:pilah_mobile/features/profile/presentation/widgets/legal_information.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key, this.isWeb});

  /// Mengganti `kIsWeb`, supaya test dapat memilih bentuk web atau aplikasi.
  final bool? isWeb;

  static const route = AppLocations.profile;

  // Profile state is app-scoped; loading starts in _ProfileView after login.
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      _page(context, ref).heatmapPushed('profil', route: ProfilePage.route);

  Widget _page(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authenticationProvider);
    final role = state is Authenticated ? state.authEntity.role : null;
    if (role == 'nasabah') return ProfilNasabahPage(isWeb: isWeb ?? kIsWeb);
    if (role == 'pengelola') {
      return _ProfileView(isWeb: isWeb ?? kIsWeb);
    }
    return const Scaffold(
      body: SafeArea(
        child: Center(child: Text('Silakan masuk untuk melihat profil Anda.')),
      ),
    );
  }
}

enum _TeamAction { makePrimary, demote, transfer, remove }

class _ProfileView extends ConsumerStatefulWidget {
  const _ProfileView({required this.isWeb});

  final bool isWeb;

  @override
  ConsumerState<_ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends ConsumerState<_ProfileView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _waController = TextEditingController();
  final FocusNode _waFocusNode = FocusNode();
  final TextEditingController _namaBankController = TextEditingController();
  final TextEditingController _alamatBankController = TextEditingController();
  final TextEditingController _hpBankController = TextEditingController();
  final _bankFormKey = GlobalKey<FormState>();
  bool _waSeeded = false;
  bool _bankSeeded = false;
  // Covers the whole save (bank profile then WA template) — see _onSaveSettings.
  bool _isSavingSettings = false;
  // A point picked on the map since the last save. Held here rather than in the
  // cubit: like a form field it belongs to this screen until the user saves.
  Lokasi? _pendingLokasi;
  Timer? _inviteCountdownTimer;
  Timer? _inviteExpiryTimer;
  String? _expiredInviteUrl;

  /// Di browser halaman ini berada di dalam shell dengan rail, bukan didorong
  /// di atasnya, jadi memakai gutter dan judul halaman tab web.
  bool get _webShell =>
      NavigationForm.resolve(
        isWeb: widget.isWeb,
        width: MediaQuery.sizeOf(context).width,
      ) !=
      NavigationForm.bottomBar;

  /// Apakah rail sudah memuat kartu peran berlabel, sehingga halaman ini tidak
  /// perlu mengulanginya.
  ///
  /// Hanya `railExtended`. Rail yang diciutkan memang juga memegang kontrolnya,
  /// tetapi sebagai ikon bertooltip, dan temuan UAT yang melahirkan kartu peran
  /// justru bahwa pengguna tidak menemukan jalan untuk berganti. Jadi di lebar
  /// medium kontrol berlabel di halaman ini tetap digambar; yang dihapus hanya
  /// dua kontrol berlabel sama yang tampil berdampingan di desktop.
  bool get _railShowsRoleCard =>
      NavigationForm.resolve(
        isWeb: widget.isWeb,
        width: MediaQuery.sizeOf(context).width,
      ) ==
      NavigationForm.railExtended;

  double get _gutter => _webShell ? AppSpacing.webGutter : 16;

  // Isi form saat dimuat atau terakhir disimpan; pembanding untuk [_dirty].
  String _baseWa = '';
  String _baseNama = '';
  String _baseAlamat = '';
  String _baseHp = '';

  /// Ada isian yang berbeda dari yang tersimpan, atau logo baru yang dipilih
  /// tetapi belum disimpan.
  bool get _dirty =>
      _waController.text != _baseWa ||
      _namaBankController.text != _baseNama ||
      _alamatBankController.text != _baseAlamat ||
      _hpBankController.text != _baseHp ||
      ref.read(profileProvider).selectedLogoBytes != null;

  void _rebuildOnEdit() {
    if (mounted) setState(() {});
  }

  /// The settings that differ from what was last saved, by their fixed names.
  Set<ProfileSettingsField> get _changedFields => {
        if (_namaBankController.text != _baseNama)
          ProfileSettingsField.bankName,
        if (_alamatBankController.text != _baseAlamat)
          ProfileSettingsField.address,
        if (_hpBankController.text != _baseHp) ProfileSettingsField.phone,
        if (ref.read(profileProvider).selectedLogoBytes != null)
          ProfileSettingsField.logo,
        if (_waController.text != _baseWa) ProfileSettingsField.waTemplate,
      };

  void _markSaved() {
    _baseWa = _waController.text;
    _baseNama = _namaBankController.text;
    _baseAlamat = _alamatBankController.text;
    _baseHp = _hpBankController.text;
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      setState(() {});
    });

    // Seed cached state before refreshing so revisits keep their form values.
    _seed(ref.read(profileProvider));
    _scheduleInviteExpiry(ref.read(profileProvider).invite);
    _inviteCountdownTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) {
        if (mounted) setState(() {});
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(profileProvider.notifier)
            .load(silent: true, syncSession: true);
      }
    });
    for (final c in [
      _waController,
      _namaBankController,
      _alamatBankController,
      _hpBankController,
    ]) {
      c.addListener(_rebuildOnEdit);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _waController.dispose();
    _waFocusNode.dispose();
    _namaBankController.dispose();
    _alamatBankController.dispose();
    _hpBankController.dispose();
    _inviteCountdownTimer?.cancel();
    _inviteExpiryTimer?.cancel();
    super.dispose();
  }

  // ── Helpers ─────────────────────────────────────────────────────────

  String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'NA';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  String _roleLabel(String? role) {
    switch (role) {
      case 'superadmin':
        return 'Superadmin';
      case 'pengelola':
      default:
        return 'Pengurus';
    }
  }

  Color _avatarColorFor(String seed) {
    const palette = AppColors.avatarFills;
    if (seed.isEmpty) return palette.first;
    return palette[seed.hashCode.abs() % palette.length];
  }

  /// Returns to login once authentication reports sign-out. Clearing app-
  /// scoped state is handled centrally in [App], so it happens on
  /// every logout path rather than only the one that passes through this page.
  void _onLoggedOut(BuildContext context, AuthenticationStates state) {
    if (state is! Unauthenticated) return;
    context.go(LoginPage.route);
  }

  /// Copies the loaded profile into the form controllers, once per field.
  ///
  /// Seeding the WA field is what makes saving safe: [_onSaveSettings] writes
  /// whatever the field holds, so a field left empty over a stored template
  /// would blank it on a save the user made purely for the bank details.
  void _seed(ProfileState state) {
    if (!_waSeeded && state.waTemplate != null) {
      _waController.text = state.waTemplate!.template;
      _baseWa = _waController.text;
      _waSeeded = true;
    }
    if (!_bankSeeded && state.bankSampah != null) {
      final bank = state.bankSampah!;
      _namaBankController.text = bank.nama;
      _alamatBankController.text = bank.alamat;
      _hpBankController.text = bank.noHpPic;
      _baseNama = _namaBankController.text;
      _baseAlamat = _alamatBankController.text;
      _baseHp = _hpBankController.text;
      _bankSeeded = true;
    }
  }

  /// Inserts [variable] (e.g. `{Nama}`) into the WA template at the current
  /// cursor position, replacing any active selection. When the field has never
  /// been focused the selection is invalid, so the variable is appended to the
  /// end instead. Afterwards the cursor sits just past the inserted text and the
  /// field keeps focus, so consecutive chip taps stack predictably and the live
  /// preview (listening on the controller) refreshes immediately.
  void _insertVariable(String variable) {
    final text = _waController.text;
    final selection = _waController.selection;
    final int start = selection.isValid ? selection.start : text.length;
    final int end = selection.isValid ? selection.end : text.length;

    final newText = text.replaceRange(start, end, variable);
    _waController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + variable.length),
    );
    _waFocusNode.requestFocus();
  }

  void _snack(String message, {bool error = false}) {
    if (error) {
      AppNotification.showError(context, title: 'Gagal', message: message);
    } else {
      AppNotification.showSuccess(context, title: 'Berhasil', message: message);
    }
  }

  Future<void> _onSaveSettings() async {
    if (!(_bankFormKey.currentState?.validate() ?? false)) return;
    final cubit = ref.read(profileProvider.notifier);
    final changed = _changedFields;
    final analytics = ref.read(analyticsClientProvider);

    // One flag for the whole save rather than the provider's `isSavingTemplate`,
    // which only covers the template write: the bank profile is saved first, and
    // the button has to read "Menyimpan..." for that leg too.
    setState(() => _isSavingSettings = true);

    final bankErr = await cubit.updateBankSampah(
      nama: _namaBankController.text.trim(),
      alamat: _alamatBankController.text.trim(),
      noHpPic: _hpBankController.text.trim(),
      lokasi: _pendingLokasi,
    );
    if (!mounted) return;
    if (bankErr != null) {
      setState(() => _isSavingSettings = false);
      _snack(bankErr.displayMessage, error: true);
      return;
    }
    // The save is in; the coordinate row falls back to the stored entity.
    _pendingLokasi = null;

    // Writes whatever the field shows, which is the point of a WYSIWYG editor —
    // an emptied field is a deliberate "drop my custom template", and the
    // transaksi notification falls back to the default when it reads back blank.
    // This is only safe because the controller is seeded from the stored
    // template on mount as well as on provider updates (see [_seed]); a
    // field that silently stayed empty would blank the template on a save the
    // user made purely for the bank fields.
    final waErr = await cubit.saveWaTemplate(_waController.text.trim());
    if (!mounted) return;
    if (waErr == null) {
      profileSettingsSaved(analytics, changed);
      _markSaved();
    }
    setState(() => _isSavingSettings = false);
    _snack(
      waErr == null ? 'Pengaturan berhasil disimpan' : waErr.displayMessage,
      error: waErr != null,
    );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Keluar dari akun?',
      message: 'Anda perlu masuk kembali untuk mengakses akun ini.',
      confirmLabel: 'Ya, Keluar',
      destructive: true,
    );
    if (confirmed && mounted) {
      ref.read(authenticationProvider.notifier).logout();
    }
  }

  Future<void> _onCopyInvite(TeamInvite invite) async {
    final state = ref.read(profileProvider);
    if (state.inviteError != null) {
      inviteLinkCopied(ref.read(analyticsClientProvider), success: false);
      _snack(state.inviteError!, error: true);
      return;
    }
    if (!invite.isValid || _expiredInviteUrl == invite.url) {
      inviteLinkCopied(ref.read(analyticsClientProvider), success: false);
      _snack('Link undangan sudah kedaluwarsa. Buat link baru untuk dibagikan.',
          error: true);
      return;
    }
    await Clipboard.setData(ClipboardData(text: invite.url!));
    if (!mounted) return;
    inviteLinkCopied(ref.read(analyticsClientProvider), success: true);
    _snack('Link undangan disalin ke clipboard!');
  }

  String _displayName(TeamMember member) =>
      member.nama.isNotEmpty ? member.nama : member.email;

  Future<void> _onMakePrimary(TeamMember member) async {
    final name = _displayName(member);
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Jadikan $name Pengurus Utama?',
      message: '$name dapat mengelola pengurus dan undangan. Anda tetap '
          'menjadi Pengurus Utama.',
      confirmLabel: 'Ya, Jadikan',
    );
    if (!confirmed || !mounted) return;

    final error =
        await ref.read(profileProvider.notifier).promotePrimary(member.id);
    if (!mounted) return;
    if (error != null) {
      _snack(error.displayMessage, error: true);
      return;
    }
    _snack('$name menjadi Pengurus Utama');
  }

  Future<void> _onDemotePrimary(TeamMember member) async {
    final name = _displayName(member);
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Ubah $name menjadi Pengurus?',
      message: '$name tidak lagi dapat mengelola pengurus atau undangan, '
          'tetapi tetap menjadi anggota tim bank sampah ini.',
      confirmLabel: 'Ya, Ubah',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final error =
        await ref.read(profileProvider.notifier).demotePrimary(member.id);
    if (!mounted) return;
    if (error != null) {
      _snack(error.displayMessage, error: true);
      return;
    }
    _snack('$name menjadi Pengurus');
  }

  Future<void> _onTransferPrimary(TeamMember member) async {
    final name = _displayName(member);
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Serahkan jabatan kepada $name?',
      message: 'Anda akan menjadi pengurus biasa dan tidak bisa lagi membuat '
          'tautan undangan atau mengelola pengurus lain. Pengurus Utama '
          'dapat menunjuk Anda kembali.',
      confirmLabel: 'Ya, Serahkan',
    );
    if (!confirmed || !mounted) return;

    final error =
        await ref.read(profileProvider.notifier).transferPrimary(member.id);
    if (!mounted) return;
    primaryTransferred(ref.read(analyticsClientProvider),
        success: error == null);
    if (error != null) {
      _snack(error.displayMessage, error: true);
      return;
    }
    _snack('Jabatan Pengurus Utama dialihkan ke $name');
  }

  Future<void> _onRemoveMember(TeamMember member) async {
    final name = _displayName(member);
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Keluarkan $name dari tim?',
      message: '$name tidak bisa lagi mengakses bank sampah ini. Riwayat '
          'setoran yang ia catat tetap ada. Mereka baru bisa bergabung '
          'kembali lewat tautan undangan.',
      confirmLabel: 'Ya, Keluarkan',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final error =
        await ref.read(profileProvider.notifier).removeMember(member.id);
    if (!mounted) return;
    memberRemoved(ref.read(analyticsClientProvider), success: error == null);
    if (error != null) {
      _snack(error.displayMessage, error: true);
      return;
    }
    _snack('$name dikeluarkan dari tim');
  }

  Future<void> _onCreateInvite(TeamInvite? currentInvite) async {
    if (currentInvite != null) {
      final confirmed = await showAppConfirmDialog(
        context,
        title: 'Ganti link undangan?',
        message: 'Link baru akan langsung membatalkan link undangan lama yang '
            'mungkin masih dibagikan. Lanjutkan?',
        confirmLabel: 'Ganti Link',
      );
      if (!confirmed || !mounted) return;
    }

    final error = await ref.read(profileProvider.notifier).createInvite();
    if (!mounted) return;
    if (error != null) {
      _snack(error.displayMessage, error: true);
      return;
    }
    final created = ref.read(profileProvider).invite;
    if (created?.isValid == true) {
      _snack('Link undangan baru berhasil dibuat');
    }
  }

  void _scheduleInviteExpiry(TeamInvite? invite) {
    _inviteExpiryTimer?.cancel();
    _expiredInviteUrl = null;
    final expiresAt = invite?.expiresAt;
    final url = invite?.url;
    if (expiresAt == null || url == null) return;
    final delay = expiresAt.difference(DateTime.now());
    _inviteExpiryTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
      if (mounted) setState(() => _expiredInviteUrl = url);
    });
  }

  String _remainingInviteTime(DateTime expiresAt) {
    final remaining = expiresAt.difference(DateTime.now());
    if (remaining.isNegative || remaining.inSeconds == 0) return 'Kedaluwarsa';
    if (remaining.inHours >= 24) {
      return 'Tersisa ${(remaining.inHours + 23) ~/ 24} hari';
    }
    if (remaining.inHours > 0) {
      return 'Tersisa ${(remaining.inMinutes + 59) ~/ 60} jam';
    }
    return 'Tersisa ${((remaining.inSeconds + 59) ~/ 60).clamp(1, 59)} menit';
  }

  Widget _buildInviteActions(ProfileState state) {
    final bankStatus = state.bankSampah?.status.toLowerCase();
    if (bankStatus != 'active') {
      return Text(
        bankStatus == 'pending'
            ? 'Undangan tersedia setelah bank sampah disetujui.'
            : 'Undangan hanya tersedia untuk bank sampah yang aktif.',
        style: AppTextStyle.small.copyWith(color: Colors.white),
      );
    }

    if (state.isLoadingInvite) {
      return Text('Memuat link undangan…',
          style: AppTextStyle.small.copyWith(color: Colors.white));
    }
    if (state.inviteError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(state.inviteError!,
              style: AppTextStyle.small.copyWith(color: Colors.white)),
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: 'Coba Lagi',
            variant: AppButtonVariant.outlinedOnDark,
            onPressed: () => ref
                .read(profileProvider.notifier)
                .load(silent: true, syncSession: true),
          ),
        ],
      );
    }

    final invite = state.invite;
    if (invite == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Belum ada link undangan.',
              style: AppTextStyle.small.copyWith(color: Colors.white)),
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: 'Buat Link Undangan',
            variant: AppButtonVariant.outlinedOnDark,
            isLoading: state.isCreatingInvite,
            onPressed:
                state.isCreatingInvite ? null : () => _onCreateInvite(null),
          ),
        ],
      );
    }

    return _buildStoredInviteActions(state, invite);
  }

  Widget _buildStoredInviteActions(ProfileState state, TeamInvite invite) {
    final valid = invite.isValid && _expiredInviteUrl != invite.url;
    final expiresAt = invite.expiresAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          valid
              ? 'Link undangan aktif'
              : 'Link undangan sudah kedaluwarsa. Buat link baru untuk membagikan undangan.',
          style: AppTextStyle.small.copyWith(color: Colors.white),
        ),
        if (valid && invite.url != null) ...[
          const SizedBox(height: AppSpacing.sm),
          SelectableText(invite.url!,
              style: AppTextStyle.small.copyWith(color: Colors.white)),
          if (expiresAt != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${_remainingInviteTime(expiresAt)} · Berlaku sampai ${DateFormat('dd/MM/yyyy HH:mm').format(expiresAt.toLocal())}',
              style: AppTextStyle.small.copyWith(color: Colors.white),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
        ],
        Row(
          children: [
            if (valid && invite.url != null) ...[
              Expanded(
                child: AppButton(
                  label: 'Salin Link Undangan',
                  variant: AppButtonVariant.tonal,
                  icon: Icons.copy,
                  onPressed: () => _onCopyInvite(invite),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
            Expanded(
              child: AppButton(
                label: 'Buat Link Baru',
                variant:
                    valid ? AppButtonVariant.neutral : AppButtonVariant.tonal,
                isLoading: state.isCreatingInvite,
                onPressed: state.isCreatingInvite
                    ? null
                    : () => _onCreateInvite(valid ? invite : null),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Build ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    ref.listen(profileProvider, (_, next) {
      _seed(next);
      _scheduleInviteExpiry(next.invite);
    });
    ref.listen(authenticationProvider, (_, state) {
      _onLoggedOut(context, state);
    });
    final profileState = ref.watch(profileProvider);
    final authState = ref.watch(authenticationProvider);
    final auth = authState is Authenticated ? authState.authEntity : null;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        // The tabs scroll across the whole body, so their scrollbar is at the
        // window edge; the frame keeps the content to a readable column.
        child: ContentFrame(
          child: Column(
            children: [
              // Di browser rail di kiri adalah jalan keluarnya, jadi tidak ada
              // tombol kembali; judulnya mengikuti halaman tab web lain.
              ContentInset(
                child: _webShell
                    ? const Padding(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.webGutter,
                          AppSpacing.webTop,
                          AppSpacing.webGutter,
                          AppSpacing.md,
                        ),
                        child: AppPageHeader(title: 'Profil & Pengaturan'),
                      )
                    : AppBackHeader(
                        title: 'Profil & Pengaturan',
                        onBack: () => context.canPop()
                            ? context.pop()
                            : context.go(AppLocations.dashboard),
                      ),
              ),

              // Tab Bar
              ContentInset(
                child: Container(
                  margin: EdgeInsets.symmetric(horizontal: _gutter),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppColors.border, width: 1),
                    ),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    // Di web tab rata kiri selebar isinya, bukan dibagi rata
                    // ke seluruh lebar halaman.
                    isScrollable: _webShell,
                    tabAlignment:
                        _webShell ? TabAlignment.start : TabAlignment.fill,
                    labelColor: AppColors.greenDark,
                    unselectedLabelColor: AppColors.grey200,
                    labelStyle: AppTextStyle.small.copyWith(
                      fontWeight: AppFontWeight.bold,
                      fontSize: AppFontSize.md,
                    ),
                    unselectedLabelStyle: AppTextStyle.small.copyWith(
                      fontWeight: AppFontWeight.regular,
                      fontSize: AppFontSize.md,
                    ),
                    indicatorColor: AppColors.greenDark,
                    indicatorWeight: 3,
                    tabs: const [
                      Tab(child: FixedText('Pengaturan Umum')),
                      Tab(child: FixedText('Manajemen Tim')),
                    ],
                  ),
                ),
              ),

              // Tab Views
              Expanded(
                child: _buildTabBody(profileState, auth),
              ),

              // Bar bawah: hanya Simpan, dan hanya di tab Pengaturan Umum.
              if (_tabController.index == 0 &&
                  profileState.status == ProfileStatus.loaded)
                ContentInset(child: _buildActionBar()),
            ],
          ),
        ),
      ),
    );
  }

  /// Bar bawah berisi Simpan saja, dan hanya ada bila ada yang berubah. Di web
  /// ia rata kanan selebar isinya; di aplikasi selebar layar, dengan petunjuk di
  /// atasnya. Keluar ada di paling bawah isi halaman.
  Widget _buildActionBar() {
    final dirty = _dirty;
    // Tidak ada bar sama sekali sampai ada yang berubah; ia muncul bersama
    // petunjuknya dan hilang lagi setelah tersimpan.
    if (!dirty && !_isSavingSettings) return const SizedBox.shrink();
    final showHint = dirty && !_isSavingSettings;
    final save = AppButton(
      label: _isSavingSettings ? 'Menyimpan...' : 'Simpan Pengaturan',
      icon: Icons.save_outlined,
      expand: !_webShell,
      leading: _isSavingSettings
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2,
              ),
            )
          : null,
      onPressed: _isSavingSettings ? null : _onSaveSettings,
    );
    final hint = Text(
      'Perubahan belum disimpan',
      style: AppTextStyle.small.copyWith(color: AppColors.warning),
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: _gutter,
        vertical: AppSpacing.md,
      ),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: _webShell
          ? Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (showHint) ...[hint, const SizedBox(width: AppSpacing.lg)],
                save,
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showHint) ...[hint, const SizedBox(height: AppSpacing.sm)],
                save,
              ],
            ),
    );
  }

  Widget _buildTabBody(ProfileState state, AuthEntity? auth) {
    if (state.status == ProfileStatus.loading ||
        state.status == ProfileStatus.initial) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.greenDark));
    }
    if (state.status == ProfileStatus.error) {
      return _buildError(state.error);
    }
    return TabBarView(
      controller: _tabController,
      children: [
        _buildPengaturanUmumTab(state, auth),
        _buildManajemenTimTab(state, auth),
      ],
    );
  }

  Widget _buildError(String? message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off, color: AppColors.grey200, size: 48),
            const SizedBox(height: 16),
            Text(
              message ?? 'Gagal memuat data profil',
              textAlign: TextAlign.center,
              style: AppTextStyle.small.copyWith(color: AppColors.grey100),
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Coba Lagi',
              variant: AppButtonVariant.outlined,
              expand: false,
              onPressed: () =>
                  ref.read(profileProvider.notifier).load(syncSession: true),
            ),
          ],
        ),
      ),
    );
  }

  // ── Tab 1: Pengaturan Umum ──────────────────────────────────────────

  /// Kartu akun berisi identitas. Web sempit menaruh Keluar di bawah identitas;
  /// desktop menaruhnya di samping, dan aplikasi tetap menaruhnya di bawah.
  Widget _buildAccountCard(String name, AuthEntity? auth, String? logoUrl) {
    final email = auth?.email.trim() ?? '';
    return LayoutBuilder(
      builder: (context, constraints) {
        final compactWeb = _webShell &&
            constraints.maxWidth < LayoutBreakpoint.expandedMinWidth;
        final identity = Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: AppColors.greenLight,
              foregroundImage: (logoUrl?.isNotEmpty ?? false)
                  ? NetworkImage(logoUrl!)
                  : null,
              onForegroundImageError:
                  (logoUrl?.isNotEmpty ?? false) ? (_, __) {} : null,
              child: Text(
                _initials(name),
                style: AppTextStyle.title1.copyWith(color: AppColors.greenDark),
              ),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.title1.copyWith(color: AppColors.black),
                  ),
                  if (email.isNotEmpty)
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          AppTextStyle.small.copyWith(color: AppColors.grey100),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  CustomStatusBadge(statusText: _roleLabel(auth?.role)),
                ],
              ),
            ),
          ],
        );
        final logoutButton = AppButton(
          label: 'Keluar dari Aplikasi',
          variant: AppButtonVariant.destructiveOutlined,
          size: AppButtonSize.compact,
          icon: Icons.logout,
          expand: false,
          onPressed: _confirmLogout,
        );

        return Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.border),
          ),
          child: RoleSwitcher.isAvailableFor(auth)
              ? _buildRoleAccountContent(identity, constraints.maxWidth)
              : _buildSingleRoleAccountContent(
                  identity, logoutButton, compactWeb),
        );
      },
    );
  }

  /// Kontrol di bawah blok identitas: ganti peran dan keluar, atau keluar
  /// saja.
  ///
  /// Rail lebar sudah memegang kartu peran, jadi di desktop halaman ini tidak
  /// menggambar "Ganti ke ..." untuk kedua kalinya di sebelahnya.
  Widget _roleActions(Widget logout, double width) {
    if (_railShowsRoleCard) return logout;
    if (width >= LayoutBreakpoint.mediumMinWidth) {
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Expanded(child: ConnectedRoleSwitcher()),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: logout),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const ConnectedRoleSwitcher(),
      const SizedBox(height: AppSpacing.md),
      logout,
    ]);
  }

  Widget _buildRoleAccountContent(Widget identity, double width) {
    final logout = _buildLogoutButton();
    final actions = _roleActions(logout, width);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      identity,
      const SizedBox(height: AppSpacing.lg),
      actions,
    ]);
  }

  Widget _buildSingleRoleAccountContent(
      Widget identity, Widget logoutButton, bool compactWeb) {
    return compactWeb
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              identity,
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: logoutButton,
              ),
            ],
          )
        : Row(
            children: [
              Expanded(child: identity),
              if (_webShell) ...[
                const SizedBox(width: AppSpacing.lg),
                logoutButton,
              ],
            ],
          );
  }

  /// Keluar di aplikasi, di paling bawah isi halaman: aksi akun yang jarang
  /// dipakai, jauh dari Simpan supaya tidak tertekan tanpa sengaja.
  Widget _buildLogoutButton() => AppButton(
        label: 'Keluar dari Aplikasi',
        variant: AppButtonVariant.destructiveOutlined,
        icon: Icons.logout,
        onPressed: _confirmLogout,
      );

  /// Jarak kiri dan kanan isi tab: gutter web, atau 24 di desktop non-web dan
  /// 16 di bawahnya.
  double _sideGutter(bool isDesktop) {
    if (_webShell) return _gutter;
    return isDesktop ? 24.0 : 16.0;
  }

  Widget _buildPengaturanUmumTab(ProfileState state, AuthEntity? auth) {
    final name =
        (auth?.name.trim().isNotEmpty ?? false) ? auth!.name : 'Pengguna';
    final accountCard =
        _buildAccountCard(name, auth, state.bankSampah?.fotoLogo);
    final bankProfile = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('PROFIL BANK SAMPAH'),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.border),
          ),
          child: Form(
            key: _bankFormKey,
            child: Column(
              children: [
                _buildLogoPicker(state),
                const SizedBox(height: 24),
                _buildEditableField(
                  label: 'NAMA BANK SAMPAH',
                  controller: _namaBankController,
                  validator: _validateNamaBank,
                ),
                const SizedBox(height: 16),
                _buildEditableField(
                  label: 'ALAMAT BANK SAMPAH',
                  controller: _alamatBankController,
                  maxLines: 2,
                  validator: _validateAlamatBank,
                ),
                const SizedBox(height: 16),
                _buildEditableField(
                  label: 'NOMOR HP PENANGGUNG JAWAB',
                  controller: _hpBankController,
                  keyboardType: TextInputType.phone,
                  prefixIcon: Icons.phone,
                  iconColor: AppColors.inkSoft,
                  validator: _validateNomorHpPic,
                ),
                const SizedBox(height: 24),
                _buildLokasiRow(state),
              ],
            ),
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop =
            constraints.maxWidth >= LayoutBreakpoint.expandedMinWidth;
        final whatsappTemplate = _buildWhatsappTemplate(state);

        return AppRefreshIndicator(
          onRefresh: () => ref
              .read(profileProvider.notifier)
              .load(silent: true, syncSession: true),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: ContentFrame.insetOf(context).add(EdgeInsets.fromLTRB(
                _sideGutter(isDesktop), 16, _sideGutter(isDesktop), 24)),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: LayoutBreakpoint.contentMaxWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    accountCard,
                    if (MyRolesSection.appliesTo(auth)) ...[
                      const SizedBox(height: AppSpacing.md),
                      const MyRolesSection(),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    const LegalInformationButton(),
                    const SizedBox(height: 32),
                    if (isDesktop)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: bankProfile),
                          const SizedBox(width: 24),
                          Expanded(flex: 2, child: whatsappTemplate),
                        ],
                      )
                    else ...[
                      bankProfile,
                      const SizedBox(height: 32),
                      whatsappTemplate,
                    ],
                    // Only where it applies, so a hidden card leaves no gap.
                    if (ref.watch(analyticsToggleVisibleProvider)) ...[
                      const SizedBox(height: 32),
                      const AnalyticsConsentCard(),
                    ],
                    if (!_webShell && !RoleSwitcher.isAvailableFor(auth)) ...[
                      const SizedBox(height: 32),
                      _buildLogoutButton(),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// The bank's map location (PIL-326): what is saved on the record, plus the
  /// control that opens the picker.
  ///
  /// A picked-but-unsaved point wins over the stored one — same rule as
  /// [_buildLogoPicker], so "what will this be" answers immediately. Saving
  /// applies it (see [_onSaveSettings]) and the row falls back to the entity.
  Widget _buildLokasiRow(ProfileState state) {
    final pending = _pendingLokasi;
    final stored = state.bankSampah?.lokasi;
    final lokasi = pending ?? stored;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'LOKASI DI PETA',
          style: AppTextStyle.extraSmall.copyWith(
            color: AppColors.grey100,
            fontWeight: AppFontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 8),
        // Mini-map (Marketplace-style): a small real map with the pin on it;
        // tapping anywhere opens the full picker. Coordinates live in the
        // picker, not on this form.
        GestureDetector(
          key: const Key('pilih_lokasi_peta'),
          onTap: _openMapPicker,
          // The map's own recognizers never lose a tap to the wrapper in the
          // arena; IgnorePointer routes every touch straight to this onTap.
          child: IgnorePointer(
            child: lokasi == null
                ? Container(
                    height: 140,
                    decoration: BoxDecoration(
                      color: AppColors.grey100,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.grey100),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.map_outlined,
                          size: 28,
                          color: AppColors.greenDark,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Belum diatur — ketuk untuk memilih di peta',
                          style: AppTextStyle.extraSmall.copyWith(
                            color: AppColors.grey100,
                          ),
                        ),
                      ],
                    ),
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: MiniLokasiMap(
                      titik: LatLng(lokasi.latitude, lokasi.longitude),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        // Explicit Edit button — some platform channel plumbing inside the
        // map keeps winning the gesture arena, so the tap goes to a button.
        SizedBox(
          width: double.infinity,
          child: AppButton(
            key: const Key('edit_lokasi_peta'),
            label: pending != null ? 'Edit lokasi belum disimpan' : 'Edit',
            variant: AppButtonVariant.outlined,
            size: AppButtonSize.compact,
            trailingIcon: Icons.edit_location_alt_outlined,
            onPressed: _openMapPicker,
          ),
        ),
        if (pending != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Tekan Simpan Pengaturan untuk menerapkan lokasi.',
              style: AppTextStyle.extraSmall.copyWith(color: AppColors.grey100),
            ),
          ),
      ],
    );
  }

  /// Opens the picker seeded from the point that will currently be saved, so
  /// opening it to tweak a pending pick does not start from the default center.
  Future<void> _openMapPicker() async {
    final bank = ref.read(profileProvider).bankSampah?.lokasi;
    final initial = _pendingLokasi ?? bank;
    final picked = await Navigator.of(context, rootNavigator: true)
        .push<({double latitude, double longitude, double radiusKm})>(
      MaterialPageRoute(
        builder: heatmapPanel(
            'pilih-titik-peta',
            (_) => MapPickerPage(
                  initialCenter: initial == null
                      ? null
                      : LatLng(initial.latitude, initial.longitude),
                )),
      ),
    );
    if (picked != null && mounted) {
      // The picker always returns the cari-bank trio; a stored bank
      // coordinate is just the pair.
      setState(
        () => _pendingLokasi =
            (latitude: picked.latitude, longitude: picked.longitude),
      );
    }
  }

  String? _validateNamaBank(String? value) =>
      value == null || value.trim().length < 3
          ? 'Nama minimal 3 karakter'
          : null;

  String? _validateAlamatBank(String? value) =>
      value == null || value.trim().length < 10
          ? 'Alamat wajib diisi (minimal 10 karakter)'
          : null;

  String? _validateNomorHpPic(String? value) =>
      value == null || value.trim().isEmpty ? 'Nomor HP wajib diisi' : null;

  /// The bank sampah logo, and the control for replacing it.
  ///
  /// Tapping anywhere on the circle opens the gallery. The camera badge is the
  /// only thing saying so — an avatar that happens to be tappable reads as
  /// decoration, and the logo was a static icon before this, so nobody has a
  /// reason to try. It is painted, not pressed: the badge is small enough that
  /// making it the target would shrink a comfortable 88px circle down to 28.
  ///
  /// A picked file wins over the stored logo. Between choosing an image and
  /// saving, the local file *is* the answer to "what will this logo be", and
  /// showing the old one until save would read as a pick that did not register.
  Widget _buildLogoPicker(ProfileState state) {
    return Center(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () async {
                try {
                  await ref.read(profileProvider.notifier).pickLogo();
                } catch (_) {
                  if (!mounted) return;
                  AppNotification.showError(context,
                      title: 'Gagal',
                      message: 'Foto tidak dapat dibaca. Silakan coba lagi.');
                }
              },
              child: Container(
                width: _logoDiameter,
                height: _logoDiameter,
                decoration: BoxDecoration(
                  color: AppColors.greenLight.withValues(alpha: 0.3),
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.greenLight, width: 2),
                ),
                child: ClipOval(child: _buildLogoContent(state)),
              ),
            ),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.greenDark,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(
                  Icons.photo_camera_rounded,
                  color: Colors.white,
                  size: 14,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Fills the circle with the most current logo available, falling back until
  /// something can be drawn.
  Widget _buildLogoContent(ProfileState state) {
    final bytes = state.selectedLogoBytes;
    if (bytes != null) {
      return Image.memory(
        bytes,
        width: _logoDiameter,
        height: _logoDiameter,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _logoPlaceholder,
      );
    }

    final url = state.bankSampah?.fotoLogo;
    if (url != null && url.isNotEmpty) {
      return Image.network(
        url,
        width: _logoDiameter,
        height: _logoDiameter,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : _logoPlaceholder,
        // A logo that is set but unreachable falls back to the same placeholder
        // as no logo at all. The distinction matters to a superadmin reviewing
        // evidence, which is why showProofImageDialog keeps the two apart; here
        // it is the user's own logo on their own settings page, and a broken
        // glyph in the middle of a form is only noise.
        errorBuilder: (_, __, ___) => _logoPlaceholder,
      );
    }

    return _logoPlaceholder;
  }

  static const double _logoDiameter = 88;

  static const Widget _logoPlaceholder = Center(
    child: Icon(Icons.home_outlined, color: AppColors.greenDark, size: 40),
  );

  // ── Tab 2: Manajemen Tim ────────────────────────────────────────────

  Widget _buildManajemenTimTab(ProfileState state, AuthEntity? auth) {
    final team = state.team;

    // Only the Pengelola Utama (owner) may invite. Their own roster row is the
    // one flagged both `is_current_user` and `is_primary_pengelola`; invited
    // (secondary) pengelola have `is_primary_pengelola == false`. This mirrors
    // the backend, which restricts the invite endpoint to the primary pengelola
    // (a non-owner tapping the card would only get a 403). If the team roster
    // failed to load it is empty, so the card fails closed (hidden) rather than
    // showing an action that cannot succeed.
    final isPengelolaUtama = team.any((m) => m.isCurrentUser && m.isPrimary);

    return AppRefreshIndicator(
      onRefresh: () => ref
          .read(profileProvider.notifier)
          .load(silent: true, syncSession: true),
      // A Builder, so the inset comes from the frame below the page body.
      child: Builder(
        builder: (context) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: ContentFrame.insetOf(context)
              .add(const EdgeInsets.fromLTRB(16, 20, 16, 24)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Invite controls are primary-only; other Pengurus are told who
              // manages invitations without making an invitation request.
              _buildInviteManagerNotice(state, isPengelolaUtama),
              if (isPengelolaUtama) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.greenDark,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Undang Pengurus Baru',
                        style: AppTextStyle.title1.copyWith(
                          color: Colors.white,
                          fontWeight: AppFontWeight.bold,
                          fontSize: AppFontSize.lg,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Undang pengurus lain untuk bergabung ke bank sampah Anda.',
                        style: AppTextStyle.small.copyWith(
                          color: Colors.white.withValues(alpha: 0.8),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _buildInviteActions(state),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
              ],

              // Section Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _sectionTitle('PENGELOLA TERGABUNG'),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.greenLight,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Text(
                      '${team.length} aktif',
                      style: AppTextStyle.extraSmall.copyWith(
                        color: AppColors.greenDark,
                        fontWeight: AppFontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Member List Card
              if (team.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    'Belum ada pengurus lain yang tergabung.',
                    textAlign: TextAlign.center,
                    style:
                        AppTextStyle.small.copyWith(color: AppColors.grey100),
                  ),
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.black.withValues(alpha: 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      for (int i = 0; i < team.length; i++) ...[
                        if (i > 0)
                          const Divider(
                              color: AppColors.fill,
                              height: 1,
                              thickness: 1,
                              indent: 16,
                              endIndent: 16),
                        _buildMemberRow(
                          team[i],
                          canManage: isPengelolaUtama && !team[i].isCurrentUser,
                          busy: state.isChangingTeam,
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInviteManagerNotice(ProfileState state, bool isPengelolaUtama) {
    if (isPengelolaUtama ||
        state.bankSampah?.status.toLowerCase() != 'active') {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Text(
        'Link undangan dibuat oleh Pengurus Utama.',
        style: AppTextStyle.small,
      ),
    );
  }

  Widget _buildMemberRow(
    TeamMember member, {
    required bool canManage,
    required bool busy,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: _avatarColorFor(member.nama),
            child: Text(
              _initials(member.nama),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: AppFontWeight.bold,
                fontSize: AppFontSize.md,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    member.nama.isNotEmpty ? member.nama : member.email,
                    style: AppTextStyle.small.copyWith(
                      color: AppColors.black,
                      fontWeight: AppFontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (member.isCurrentUser) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.greenDark,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      'Anda',
                      style: AppTextStyle.extraSmall.copyWith(
                        color: Colors.white,
                        fontWeight: AppFontWeight.bold,
                        fontSize: AppFontSize.xs,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.greenLight,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Text(
              member.isPrimary ? 'Pengurus Utama' : 'Pengurus',
              style: AppTextStyle.extraSmall.copyWith(
                color: AppColors.greenDark,
                fontWeight: AppFontWeight.bold,
              ),
            ),
          ),
          if (canManage)
            PopupMenuButton<_TeamAction>(
              key: ValueKey('team-menu-${member.id}'),
              tooltip: 'Aksi untuk ${_displayName(member)}',
              icon: const Icon(Icons.more_vert, color: AppColors.inkSoft),
              enabled: !busy,
              onSelected: (action) => switch (action) {
                _TeamAction.makePrimary => _onMakePrimary(member),
                _TeamAction.demote => _onDemotePrimary(member),
                _TeamAction.transfer => _onTransferPrimary(member),
                _TeamAction.remove => _onRemoveMember(member),
              },
              itemBuilder: (_) => [
                if (!member.isPrimary) ...[
                  const PopupMenuItem(
                    value: _TeamAction.makePrimary,
                    child: Text('Jadikan Pengurus Utama'),
                  ),
                ] else
                  const PopupMenuItem(
                    value: _TeamAction.demote,
                    child: Text('Jadikan Pengurus'),
                  ),
                const PopupMenuItem(
                  value: _TeamAction.transfer,
                  child: Text('Serahkan jabatan'),
                ),
                const PopupMenuItem(
                  value: _TeamAction.remove,
                  child: Text(
                    'Keluarkan',
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  // ── Shared Helpers ──────────────────────────────────────────────────

  Widget _sectionTitle(String label) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: AppColors.greenDark,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
        ),
        const SizedBox(width: 8),
        FixedText(label,
            style: AppTextStyle.extraSmall.copyWith(
              color: AppColors.grey100,
              fontWeight: AppFontWeight.bold,
              letterSpacing: 1.0,
            )),
      ],
    );
  }

  Widget _buildEditableField({
    required String label,
    required TextEditingController controller,
    String? Function(String?)? validator,
    IconData? prefixIcon,
    Color? iconColor,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FixedText(label,
            style: AppTextStyle.extraSmall.copyWith(
              color: AppColors.grey100,
              fontWeight: AppFontWeight.bold,
              letterSpacing: 0.5,
            )),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          validator: validator,
          maxLines: maxLines,
          keyboardType: keyboardType,
          style: AppTextStyle.small.copyWith(color: AppColors.black),
          decoration: appInputDecoration(
            prefixIcon: prefixIcon != null
                ? Icon(prefixIcon, color: iconColor, size: 20)
                : null,
          ),
        ),
      ],
    );
  }

  Widget _buildWhatsappTemplate(ProfileState state) {
    final variables = state.waTemplate?.variables ??
        const ['{Nama}', '{Total}', '{Saldo}', '{Tanggal}', '{daftar_item}'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('TEMPLATE NOTIFIKASI WA'),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Alert Info Bar
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.greenLight.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.chat_bubble_outline,
                        color: AppColors.greenDark, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Pesan otomatis dikirim setelah transaksi',
                        style: AppTextStyle.small.copyWith(
                          color: AppColors.greenDark,
                          fontWeight: AppFontWeight.semibold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'ISI PESAN',
                style: AppTextStyle.extraSmall.copyWith(
                  color: AppColors.grey100,
                  fontWeight: AppFontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _waController,
                focusNode: _waFocusNode,
                minLines: 3,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                decoration: appInputDecoration(),
                style: AppTextStyle.small.copyWith(color: AppColors.black),
              ),
              const SizedBox(height: 24),
              Text(
                'Gunakan variabel berikut agar sistem mengisi otomatis:',
                style: AppTextStyle.small.copyWith(color: AppColors.grey100),
              ),
              const SizedBox(height: 12),
              WaVariableChips(
                variables: variables,
                onInsert: _insertVariable,
              ),
              // Live preview: rebuilds only this block (not the page) on every
              // keystroke or chip insert, so the cursor never jumps and fast
              // typing stays smooth.
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _waController,
                builder: (context, value, _) {
                  final rendered = renderWaPreview(value.text);
                  if (rendered.trim().isEmpty) return const SizedBox.shrink();
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 24),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.greenLight.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PREVIEW PESAN',
                          style: AppTextStyle.extraSmall.copyWith(
                            color: AppColors.grey100,
                            fontWeight: AppFontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          rendered,
                          // No maxLines / overflow: the preview wraps and grows
                          // freely inside the scrollable tab.
                          softWrap: true,
                          style: AppTextStyle.small
                              .copyWith(color: AppColors.black, height: 1.5),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
