import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/nasabah/analytics/nasabah_analytics.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/nasabah/domain/entities/nasabah_entity.dart';
import 'package:pilah_mobile/features/nasabah/presentation/providers/nasabah_provider.dart';
import 'package:pilah_mobile/features/nasabah/presentation/states/nasabah_state.dart';
import 'package:pilah_mobile/features/nasabah/presentation/widgets/nasabah_form_fields.dart';

class TambahNasabahBottomSheet extends ConsumerStatefulWidget {
  const TambahNasabahBottomSheet({
    super.key,
    this.source = 'halaman_nasabah',
  });

  /// Where the form was opened from, for usage analytics.
  final String source;

  @override
  ConsumerState<TambahNasabahBottomSheet> createState() =>
      _TambahNasabahBottomSheetState();
}

/// Field keys the backend may report a duplicate-phone validation error under.
/// The live API uses `no_hp`; the others are accepted defensively so a rename
/// on the backend degrades to a still-inline error rather than a global one.
const _phoneErrorKeys = ['no_hp', 'no_whatsapp', 'phone'];

class _TambahNasabahBottomSheetState
    extends ConsumerState<TambahNasabahBottomSheet> {
  final _formKey = GlobalKey<FormState>();

  final _namaController = TextEditingController();
  final _idNasabahController = TextEditingController();
  final _emailController = TextEditingController();
  final _tanggalLahirController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _alamatController = TextEditingController();

  late final NasabahAddAnalytics _analytics;
  String? _jenisKelamin;
  bool _isSaving = false;
  // Duplicate-ID errors are surfaced via a full-width AppNotification: the ID
  // field is half-width, so inline errorText truncates to "...". This flag only
  // drives a red border on the field; the message itself lives in the toast.
  bool _kodeHasError = false;
  String? _serverPhoneError;
  String? _serverEmailError;

  @override
  void initState() {
    super.initState();
    _analytics = NasabahAddAnalytics(ref.read(analyticsClientProvider))
      ..opened(widget.source);
  }

  @override
  void dispose() {
    _analytics.closed();
    _namaController.dispose();
    _idNasabahController.dispose();
    _emailController.dispose();
    _tanggalLahirController.dispose();
    _whatsappController.dispose();
    _alamatController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() =>
      pickNasabahBirthDate(context, _tanggalLahirController);

  @override
  Widget build(BuildContext context) {
    return NasabahFormSheet(
      title: 'Tambah Nasabah',
      formKey: _formKey,
      fields: [
        NasabahNameField(controller: _namaController),
        NasabahFieldPair(
          left: NasabahIdField(
            controller: _idNasabahController,
            hintText: 'NAS-0900',
            hasError: _kodeHasError,
            // Clear the red border as soon as the ID is edited.
            onChanged: () {
              if (_kodeHasError) setState(() => _kodeHasError = false);
            },
            // Kosong sekarang sah: server menomori otomatis dari ID terbesar
            // bank sampah ini (UAT 2026-11, increment NAS-001 -> NAS-002).
            // Hanya bila diisi, duplikasi dicek di server (422 -> toast).
            validator: null,
          ),
          right: NasabahGenderField(
            value: _jenisKelamin,
            onChanged: (jenis) => setState(() => _jenisKelamin = jenis),
          ),
        ),
        // The Google account email, used to sync the nasabah record when they
        // log in later (PIL-154).
        NasabahEmailField(
          controller: _emailController,
          serverError: () => _serverEmailError,
          // Clear the backend duplicate error as soon as the email is edited,
          // mirroring the phone field.
          onChanged: () {
            if (_serverEmailError != null) {
              setState(() => _serverEmailError = null);
            }
          },
        ),
        NasabahBirthDateField(
          controller: _tanggalLahirController,
          onTap: _selectDate,
          onClear: _tanggalLahirController.clear,
        ),
        NasabahPhoneField(
          controller: _whatsappController,
          serverError: () => _serverPhoneError,
          // Clear the backend duplicate error as soon as the number is edited,
          // so the inline red text disappears while typing.
          onChanged: () {
            if (_serverPhoneError != null) {
              setState(() => _serverPhoneError = null);
            }
          },
        ),
        NasabahAddressField(
          controller: _alamatController,
          validator: _alamatError,
        ),
      ],
      button: AppButton(
        label: 'Simpan Nasabah',
        isLoading: _isSaving,
        onPressed: _handleSimpan,
      ),
    ).heatmapLabel('tambah-nasabah');
  }

  static String? _alamatError(String? value) {
    final alamat = value?.trim() ?? '';
    if (alamat.isEmpty) return 'Bagian ini wajib diisi.';
    if (alamat.runes.length < 10) return 'Alamat minimal 10 karakter.';
    return null;
  }

  /// The names of the fields the form refused, by the same rules it showed the
  /// errors with, so a field cannot be refused without being named. Only names,
  /// never what was typed.
  List<String> _invalidFields() => [
        if (NasabahNameField.errorFor(_namaController.text) != null) 'nama',
        if (NasabahGenderField.errorFor(_jenisKelamin) != null) 'jenis_kelamin',
        if (NasabahEmailField.errorFor(
                _emailController.text, _serverEmailError) !=
            null)
          'email',
        if (NasabahPhoneField.errorFor(
                _whatsappController.text, _serverPhoneError) !=
            null)
          'no_hp',
        if (_alamatError(_alamatController.text) != null) 'alamat',
      ];

  Future<void> _handleSimpan() async {
    _analytics.submitTapped();
    if (!(_formKey.currentState?.validate() ?? false)) {
      _analytics.rejected(_invalidFields());
      return;
    }

    final notifier = ref.read(nasabahProvider.notifier);
    final state = ref.read(nasabahProvider);
    final kode = _idNasabahController.text.trim();

    // Uniqueness check hanya bila pengurus mengisi manual: kosong berarti
    // server menomori otomatis dan tidak mungkin duplikat. Duplikat manual
    // juga diverifikasi ulang oleh backend (422 -> toast di bawah).
    if (state is NasabahLoaded && kode.isNotEmpty) {
      final list = state.nasabahList;
      final isDuplicate = list
          .any((e) => e.idNasabah.trim().toLowerCase() == kode.toLowerCase());
      if (isDuplicate) {
        setState(() => _kodeHasError = true);
        AppNotification.showError(
          context,
          title: 'ID Nasabah Sudah Digunakan',
          message:
              'ID Nasabah "$kode" sudah digunakan. Silakan gunakan ID lain.',
        );
        return;
      }
    }

    setState(() => _isSaving = true);
    _analytics.sending();
    final request = NasabahRequest(
      kode: kode,
      nama: _namaController.text.trim(),
      email: _emailController.text.trim(),
      jenisKelamin: _jenisKelamin ?? 'Laki-laki',
      tanggalLahir: _tanggalLahirController.text.trim(),
      noHp: '+62${_whatsappController.text.trim()}',
      alamat: _alamatController.text.trim(),
    );

    final error = await notifier.addNasabah(request);
    // A save is counted even when the sheet was closed meanwhile: it happened.
    // The check below only guards what is drawn.
    if (error == null) {
      _analytics.saved();
    } else {
      _analytics.sendFailed();
    }
    if (!mounted) return;
    setState(() => _isSaving = false);

    if (error == null) {
      context.pop();
      AppNotification.showSuccess(
        context,
        title: 'Berhasil',
        message: 'Nasabah baru berhasil ditambahkan.',
      );
      return;
    }

    // Backend validation (HTTP 422). The duplicate-ID (`kode`) error goes to a
    // notification with a red border — the field is too narrow for inline text.
    // The phone field is full-width, so its error stays inline and readable.
    // Anything we can't attribute to a field escalates to the global snackbar.
    final kodeError = error.fieldError(['kode']);
    final phoneError = error.fieldError(_phoneErrorKeys);
    final emailError = error.fieldError(['email']);

    if (kodeError != null) {
      setState(() => _kodeHasError = true);
      AppNotification.showError(
        context,
        title: 'ID Nasabah Sudah Digunakan',
        message: kodeError,
      );
      return;
    }

    if (emailError != null) {
      // Full-width field: inline error like the phone field.
      setState(() => _serverEmailError = emailError);
      _formKey.currentState?.validate();
      return;
    }

    if (phoneError != null) {
      setState(() => _serverPhoneError = phoneError);
      _formKey.currentState?.validate();
      return;
    }

    AppNotification.showError(
      context,
      title: 'Gagal Menyimpan',
      message: error.displayMessage,
    );
  }
}
