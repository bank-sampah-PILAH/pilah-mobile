import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_flow_layout.dart';
import 'package:pilah_mobile/core/router/app_locations.dart';
import 'package:pilah_mobile/core/router/go.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/layout/content_frame.dart';
import 'package:pilah_mobile/design/widgets/nasabah_page_app_bar.dart';
import 'package:pilah_mobile/features/authentication/application/role_gain.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/authentication/presentation/providers/authentication_provider.dart';
import 'package:pilah_mobile/features/authentication/presentation/pages/login_page.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';
import 'package:pilah_mobile/features/onboarding/presentation/providers/onboarding_provider.dart';
import 'dart:ui';
import 'package:image_picker/image_picker.dart';
import 'package:pilah_mobile/design/widgets/app_tap_target.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_layout.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_exit.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_form_fields.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/titik_lokasi_field.dart';
import 'package:pilah_mobile/features/onboarding/presentation/widgets/onboarding_step_scaffold.dart';

enum RegisterBankSampahMode {
  /// A step of onboarding: the account's first role, with the stepper and a way
  /// out that signs the account out.
  onboarding,

  /// From "Role saya" (PIL-543): a Nasabah who is signed in and onboarded
  /// registers a bank sampah to become a Pengurus too. A page of the app, with
  /// no stepper or exit, that ends on the profile.
  additional,
}

class RegisterBankSampahScreen extends ConsumerStatefulWidget {
  /// True when the user is re-applying after a previous registration was
  /// rejected. Swaps the onboarding stepper for a rejection notice; the form
  /// itself is identical to a first-time registration.
  final bool isRejectedReapplication;

  final RegisterBankSampahMode mode;

  /// Test seam threaded to the map picker (PIL-326); null = the real OSM
  /// layer, so widget tests never fetch tiles.
  final Widget Function()? tileLayerBuilder;

  const RegisterBankSampahScreen({
    super.key,
    this.isRejectedReapplication = false,
    this.mode = RegisterBankSampahMode.onboarding,
    this.tileLayerBuilder,
  });

  static const route = '/register-bank-sampah';

  @override
  ConsumerState<RegisterBankSampahScreen> createState() =>
      _RegisterBankSampahScreenState();
}

class _RegisterBankSampahScreenState
    extends ConsumerState<RegisterBankSampahScreen> {
  final _formKey = GlobalKey<FormState>();

  final _namaController = TextEditingController();
  final _alamatController = TextEditingController();
  final _phoneController = TextEditingController();
  bool _isLoading = false;
  XFile? _selectedImage;
  Uint8List? _selectedImageBytes;

  /// The coordinate section's answer, optional (PIL-326): skipping it leaves
  /// the bank without coordinates, the same as a legacy bank.
  TitikLokasiBank? _lokasi;

  final ImagePicker _picker = ImagePicker();

  bool get _isAdditional => widget.mode == RegisterBankSampahMode.additional;

  @override
  void dispose() {
    _namaController.dispose();
    _alamatController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    // Covers the photo too: it is a FormField, so a missing one fails here and
    // is reported inline on the picker, exactly like the text fields. No
    // separate notification — that is what made the photo feel different.
    if (!validateOnboardingForm(_formKey)) return;

    final image = _selectedImage;
    final bytes = _selectedImageBytes;
    if (image == null || bytes == null) return;

    setState(() => _isLoading = true);

    final request = RegisterBankSampahRequest(
      nama: _namaController.text.trim(),
      alamat: _alamatController.text.trim(),
      noHpPic: _phoneController.text.trim(),
      fotoKegiatanBytes: bytes,
      fotoKegiatanFilename: image.name,
      lokasi: _lokasi,
    );

    // Sends the banked profile first when the user came through step one, and
    // only the registration otherwise. Either way a failure leaves them here
    // with the form intact, and the profile half is not re-sent on retry.
    final (:result, :error) =
        await ref.read(onboardingProvider.notifier).submitRegistration(request);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (error != null) {
      _showError(error.displayMessage);
      return;
    }

    if (_isAdditional) return _finishAdditional();

    // Bank sampah now linked to the user; refresh the cached session so the
    // header reflects the new bank name.
    ref.read(authenticationProvider.notifier).refreshUser();

    // Registration submitted → backend sets status to pending review.
    if (result?.nextStep == 'dashboard') {
      context.go('/dashboard');
    } else {
      context.go('/pending-approval');
    }
  }

  /// A Nasabah's registration was accepted. The session stays the Nasabah one,
  /// whatever `next_step` says, so the pending screen (which only offers a
  /// logout) is not the place to go: reload the account to see the Pengurus
  /// role the server added, and show it on the profile.
  Future<void> _finishAdditional() async {
    final container = ProviderScope.containerOf(context, listen: false);
    final gained = await reloadOwnedRoles(container);
    if (!mounted) return;
    context.go(AppLocations.profile);
    const detail = 'Pendaftaran bank sampahmu menunggu peninjauan Admin PILAH.';
    if (gained.isNotEmpty) {
      showRoleGain(gained, detail: detail);
      return;
    }
    AppNotification.afterNavigation(
      (context) => AppNotification.showSuccess(
        context,
        title: 'Pendaftaran Terkirim',
        message: detail,
      ),
    );
  }

  void _showError(String message) {
    AppNotification.showError(context, title: 'Gagal', message: message);
  }

  /// Picks the activity photo and reports it to [field], so the inline error
  /// clears the moment a photo is chosen rather than lingering until the next
  /// submit.
  Future<void> _pickImage(FormFieldState<XFile> field) async {
    try {
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 50,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() {
        _selectedImage = image;
        _selectedImageBytes = bytes;
      });
      field.didChange(image);
    } catch (_) {
      if (mounted) _showError('Foto tidak dapat dibaca. Silakan coba lagi.');
    }
  }

  /// The coordinate section owns its own state and lookups (PIL-326); this
  /// screen only keeps the answer for the submit.
  Widget _buildLokasiField() => TitikLokasiField(
        alamat: () => _alamatController.text,
        initial: _lokasi,
        tileLayerBuilder: widget.tileLayerBuilder,
        onChanged: (titik) => setState(() => _lokasi = titik),
      );

  Widget _buildRejectionBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.dangerLight, // red-50
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.dangerLight), // red-200
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: AppColors.danger, size: 22),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pendaftaran Ditolak',
                  style: TextStyle(
                    color: AppColors.danger,
                    fontWeight: AppFontWeight.bold,
                    fontSize: AppFontSize.md,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Pendaftaran sebelumnya ditolak. Mohon periksa kembali data '
                  'Anda dan daftar ulang.',
                  style: TextStyle(
                    color: AppColors.danger,
                    fontSize: AppFontSize.sm,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      _isAdditional ? _additionalPage(context) : _onboardingStep(context);

  /// PIL-543: a page of the app, reached from "Role saya". Back (the app bar's
  /// and the system's) simply returns there; there is no stepper and no
  /// "Keluar", because the account is not mid-onboarding.
  Widget _additionalPage(BuildContext context) {
    return Scaffold(
      appBar: NasabahPageAppBar(
        title: 'Daftarkan Bank Sampah',
        showBack: true,
        onBack: () => Go.backToProfile(context),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ContentFrame.insetOf(context)
              .add(const EdgeInsets.all(AppSpacing.lg)),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._formFields(),
                const SizedBox(height: AppSpacing.xl),
                _submitButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _submitButton() => AppButton(
        label: 'Ajukan Pendaftaran',
        trailingIcon: Icons.arrow_forward,
        isLoading: _isLoading,
        onPressed: _onSubmit,
      );

  /// The form itself, identical in onboarding and from "Role saya".
  List<Widget> _formFields() => [
        Text('Informasi bank sampah', style: AppTextStyle.title1),
        const SizedBox(height: 8),
        Text('Semua kolom bertanda * wajib diisi.',
            style: AppTextStyle.small.copyWith(color: AppColors.grey100)),
        const SizedBox(height: 24),
        OnboardingFieldPair(
          first:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            OnboardingNameField(
              controller: _namaController,
              label: 'NAMA BANK SAMPAH',
              hintText: 'Contoh: Bank Sampah Mekar Jaya',
            ),
            OnboardingAddressField(
              controller: _alamatController,
              isOptional: false,
            ),
            OnboardingPhoneField(
              controller: _phoneController,
              label: 'NOMOR TELEPON PENANGGUNG JAWAB',
              requiredMessage: 'Nomor Telepon wajib diisi',
            ),
          ]),
          // Field 4: Foto Kegiatan
          //
          // A FormField rather than a bare picker so the photo is
          // validated by _formKey.currentState.validate() alongside
          // the text fields. Submitting an empty form therefore
          // turns this box red and prints its own inline error, the
          // same as every other required field, instead of the
          // photo alone failing via a separate notification.
          second: OnboardingFormField(
            label: 'FOTO KEGIATAN',
            description: 'Upload foto kegiatan penimbangan sampah yang valid',
            child: FormField<XFile>(
              initialValue: _selectedImage,
              // Without this the validator only re-runs on the next
              // submit, so the box would stay red even after the
              // user picked a photo. onUserInteraction keeps it
              // quiet until they touch the field, then clears the
              // error the moment they fix it.
              autovalidateMode: AutovalidateMode.onUserInteraction,
              validator: (file) =>
                  file == null ? 'Foto kegiatan wajib diunggah' : null,
              builder: (field) {
                // The same colour Material gives a TextFormField's
                // error, so the two read as one form.
                final errorColor = Theme.of(field.context).colorScheme.error;
                final placeholderColor =
                    field.hasError ? errorColor : AppColors.grey200;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () => _pickImage(field),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      child: _selectedImage != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              child: Stack(
                                children: [
                                  Image.memory(
                                    _selectedImageBytes!,
                                    width: double.infinity,
                                    height: 150,
                                    fit: BoxFit.cover,
                                  ),
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    child: AppTapTarget(
                                      label: 'Hapus foto',
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.xl),
                                      onTap: () {
                                        setState(() {
                                          _selectedImage = null;
                                          _selectedImageBytes = null;
                                        });
                                        field.didChange(null);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: const BoxDecoration(
                                          color: AppColors.grey100,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.close,
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : CustomPaint(
                              painter: _DashedRectPainter(
                                  color: placeholderColor,
                                  strokeWidth: 1.5,
                                  gap: 5.0,
                                  radius: 12.0),
                              child: Container(
                                width: double.infinity,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 32),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.image_outlined,
                                        color: AppColors.greenDark, size: 32),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'Pilih foto',
                                      style: TextStyle(
                                        color: AppColors.black,
                                        fontWeight: AppFontWeight.semibold,
                                        fontSize: AppFontSize.md,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'JPG / PNG · Maks. 5 MB',
                                      style: AppTextStyle.small
                                          .copyWith(color: AppColors.grey100),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                    if (field.hasError) ...[
                      const SizedBox(height: 8),
                      Text(
                        field.errorText!,
                        style: TextStyle(
                          color: errorColor,
                          fontSize: AppFontSize.sm,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
        _buildLokasiField(),
        Text('Pengajuan akan ditinjau oleh Admin PILAH.',
            style: AppTextStyle.small.copyWith(color: AppColors.grey200)),
      ];

  Widget _onboardingStep(BuildContext context) {
    return OnboardingStepScaffold(
      title: 'Daftarkan Bank Sampah',
      subtitle:
          'Lengkapi informasi bank sampah dan unggah foto kegiatan untuk ditinjau Admin PILAH.',
      onExit: () => confirmExitOnboarding(context),
      onUnauthenticated: () => context.go(LoginPage.route),
      progress: widget.isRejectedReapplication
          ? const SizedBox.shrink()
          : const OnboardingProgress(currentStep: 2),
      notice: widget.isRejectedReapplication ? _buildRejectionBanner() : null,
      formKey: _formKey,
      formFields: _formFields(),
      actions: OnboardingActions(
        secondary: AppButton(
          label: 'Kembali',
          variant: AppButtonVariant.neutral,
          onPressed: _isLoading
              ? null
              : () => handleOnboardingStepPop(
                    context,
                    didPop: false,
                    isWizardStep: true,
                  ),
        ),
        primary: _submitButton(),
      ),
    );
  }
}

class _DashedRectPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double gap;
  final double radius;

  _DashedRectPainter({
    required this.color,
    required this.strokeWidth,
    required this.gap,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    Paint dashedPaint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    Path path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width, size.height),
          Radius.circular(radius)));

    Path dashPath = Path();

    double dashWidth = gap;
    double dashSpace = gap;
    double distance = 0.0;

    for (PathMetric pathMetric in path.computeMetrics()) {
      while (distance < pathMetric.length) {
        dashPath.addPath(
          pathMetric.extractPath(distance, distance + dashWidth),
          Offset.zero,
        );
        distance += dashWidth;
        distance += dashSpace;
      }
      distance = 0.0;
    }

    canvas.drawPath(dashPath, dashedPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}
