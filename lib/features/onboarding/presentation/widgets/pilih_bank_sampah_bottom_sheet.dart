import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/design/layout/dialog_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/bases/widgets/bottom_sheet_header.dart';
import 'package:pilah_mobile/core/bases/widgets/custom_status_badge.dart';
import 'package:pilah_mobile/core/bases/widgets/custom_search_field.dart';
import 'package:pilah_mobile/features/cari_bank/presentation/pages/bandingkan_bank_page.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/constants/text_style.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';
import 'package:pilah_mobile/features/onboarding/presentation/providers/onboarding_provider.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

/// Lets a calon nasabah pick a bank sampah to apply to (PIL-204), searching
/// the list [OnboardingNotifier.loadBankSampahDirectory] fetches on open.
class PilihBankSampahBottomSheet extends ConsumerStatefulWidget {
  /// Banks the account already has a membership with, by id, each with the
  /// label shown in place of its address (PIL-539). They stay in the list,
  /// so the nasabah sees why they cannot apply again, but cannot be picked.
  final Map<String, String> joinedBanks;

  const PilihBankSampahBottomSheet({super.key, this.joinedBanks = const {}});

  @override
  ConsumerState<PilihBankSampahBottomSheet> createState() =>
      _PilihBankSampahBottomSheetState();
}

enum _LoadState { loading, error, loaded }

class _PilihBankSampahBottomSheetState
    extends ConsumerState<PilihBankSampahBottomSheet> {
  String _searchQuery = '';
  final _searchController = TextEditingController();

  _LoadState _loadState = _LoadState.loading;
  String? _errorMessage;
  List<BankSampahDirectoryEntity> _banks = const [];
  String? _comparisonMessage;

  Future<void> _compare() async {
    final eligible = _banks
        .where((bank) => !widget.joinedBanks.containsKey(bank.id))
        .toList();
    final selected = await Navigator.of(context, rootNavigator: true)
        .push<BankSampahDirectoryEntity>(MaterialPageRoute(
      builder: heatmapPanel(
        'bandingkan-bank-sampah',
        (_) => BandingkanBankPage(eligibleBanks: eligible),
      ),
    ));
    if (!mounted || selected == null) return;
    setState(() => _loadState = _LoadState.loading);
    final (:result, :error) =
        await ref.read(onboardingProvider.notifier).loadBankSampahDirectory();
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _loadState = _LoadState.error;
        _errorMessage = error.displayMessage;
      });
      return;
    }
    final banks = result ?? const <BankSampahDirectoryEntity>[];
    final matches = banks.where((bank) =>
        bank.id == selected.id && !widget.joinedBanks.containsKey(bank.id));
    if (matches.isNotEmpty) {
      Navigator.of(context).pop(matches.first);
      return;
    }
    setState(() {
      _banks = banks;
      _loadState = _LoadState.loaded;
      _comparisonMessage =
          'Bank tersebut tidak lagi tersedia. Silakan pilih bank lain.';
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadState = _LoadState.loading);
    final (:result, :error) =
        await ref.read(onboardingProvider.notifier).loadBankSampahDirectory();
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _loadState = _LoadState.error;
        _errorMessage = error.displayMessage;
      });
      return;
    }
    setState(() {
      _loadState = _LoadState.loaded;
      _banks = result ?? const [];
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: DialogSurface.keyboardInset(context),
      ),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.85,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const BottomSheetHeader(title: 'Pilih Bank Sampah'),
            CustomSearchField(
              hintText: 'Cari nama bank sampah...',
              controller: _searchController,
              onChanged: (value) => setState(() => _searchQuery = value),
            ),
            const SizedBox(height: 16),
            if (_loadState == _LoadState.loaded) ...[
              AppButton(
                label: 'Bandingkan Bank Sampah',
                variant: AppButtonVariant.outlined,
                size: AppButtonSize.compact,
                expand: false,
                onPressed: _banks
                            .where((bank) =>
                                !widget.joinedBanks.containsKey(bank.id))
                            .length >=
                        2
                    ? _compare
                    : null,
                icon: Icons.compare_arrows,
              ),
              if (_banks
                      .where((bank) => !widget.joinedBanks.containsKey(bank.id))
                      .length <
                  2)
                const Text(
                    'Perbandingan membutuhkan setidaknya dua bank yang tersedia. Periksa daftar bank atau coba lagi nanti.',
                    style: TextStyle(color: AppColors.inkSoft)),
              if (_comparisonMessage != null)
                Text(_comparisonMessage!,
                    style: const TextStyle(color: AppColors.inkSoft)),
              const SizedBox(height: 12),
            ],
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    ).heatmapLabel('pilih-bank-sampah');
  }

  Widget _buildBody() {
    switch (_loadState) {
      case _LoadState.loading:
        return const Center(
          child: SizedBox(
            height: 24,
            width: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      case _LoadState.error:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _errorMessage ?? 'Gagal memuat daftar bank sampah.',
                textAlign: TextAlign.center,
                style: AppTextStyle.small.copyWith(color: AppColors.grey100),
              ),
              const SizedBox(height: 12),
              TextButton(onPressed: _load, child: const Text('Coba Lagi')),
            ],
          ),
        );
      case _LoadState.loaded:
        return _buildList();
    }
  }

  Widget _buildList() {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = query.isEmpty
        ? _banks
        : _banks
            .where(
              (bank) =>
                  bank.nama.toLowerCase().contains(query) ||
                  bank.kota.toLowerCase().contains(query),
            )
            .toList();

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          query.isEmpty
              ? 'Belum ada bank sampah yang tersedia.'
              : 'Bank sampah tidak ditemukan.',
          style: AppTextStyle.small.copyWith(color: AppColors.grey100),
        ),
      );
    }

    return ListView.builder(
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final bank = filtered[index];
        final joinedLabel = widget.joinedBanks[bank.id];
        return InkWell(
          // A bank already joined is shown but not offered again.
          onTap: joinedLabel == null ? () => context.pop(bank) : null,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12.0),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.greenDark.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  alignment: Alignment.center,
                  child:
                      const Icon(Icons.recycling, color: AppColors.greenDark),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bank.nama,
                        style: AppTextStyle.title1.copyWith(
                          color: joinedLabel == null
                              ? AppColors.black
                              : AppColors.grey100,
                          fontWeight: AppFontWeight.bold,
                          fontSize: AppFontSize.lg,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (joinedLabel != null)
                        CustomStatusBadge(
                          statusText: joinedLabel,
                          backgroundColor: AppColors.fill,
                          textColor: AppColors.inkSoft,
                        )
                      else
                        Text(
                          [bank.kota, bank.alamat]
                              .where((part) => part.trim().isNotEmpty)
                              .join(' · '),
                          style: AppTextStyle.small.copyWith(
                            color: AppColors.grey100,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
