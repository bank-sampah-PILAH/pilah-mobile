import 'package:equatable/equatable.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';

abstract class CariBankState extends Equatable {
  const CariBankState();

  @override
  List<Object?> get props => [];
}

class CariBankInitial extends CariBankState {
  const CariBankInitial();
}

/// Halaman pertama sedang dimuat — daftar belum punya apa pun untuk tampil.
class CariBankLoading extends CariBankState {
  const CariBankLoading();
}

class CariBankError extends CariBankState {
  final String message;

  const CariBankError(this.message);

  @override
  List<Object?> get props => [message];
}

class CariBankLoaded extends CariBankState {
  final List<BankSampahDirectoryEntity> items;

  /// Masih ada halaman berikutnya di server (envelope `next`).
  final bool hasMore;

  /// Halaman berikutnya sedang diambil; dipakai untuk pemuat di ujung daftar.
  final bool isLoadingMore;

  /// Jumlah seluruh bank yang cocok di server, bukan yang sudah dimuat.
  final int totalCount;

  /// Kata kunci yang sedang aktif (PIL-308), untuk label hasil kosong.
  final String searchQuery;

  /// Radius aktif mode lokasi (PIL-314); null = mode kata kunci biasa.
  final double? dalamRadiusKm;

  /// Halaman berikutnya gagal dimuat; daftar yang sudah ada tetap tampil dan
  /// baris retry di ujung daftar memakai pesan ini.
  final String? loadMoreError;

  /// Which first page these rows grew from: it goes up with every one that
  /// lands, so a reload can be told from a page added.
  final int muatan;

  /// How many pages are in [items].
  final int halaman;

  const CariBankLoaded({
    required this.items,
    required this.hasMore,
    required this.isLoadingMore,
    required this.totalCount,
    required this.searchQuery,
    this.dalamRadiusKm,
    this.loadMoreError,
    this.muatan = 0,
    this.halaman = 1,
  });

  @override
  List<Object?> get props => [
        items,
        hasMore,
        isLoadingMore,
        totalCount,
        searchQuery,
        dalamRadiusKm,
        loadMoreError,
        muatan,
        halaman,
      ];
}
