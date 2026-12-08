import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:pilah_mobile/core/client/network_service.dart';
import 'package:pilah_mobile/core/constants/endpoints.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';

abstract class OnboardingRemoteDataSource {
  Future<OnboardingResult> completeProfile(CompleteProfileRequest request);
  Future<OnboardingResult> registerBankSampah(
      RegisterBankSampahRequest request);
  Future<String> previewInvite(String token);
  Future<OnboardingResult> acceptInvite(String token);
  Future<List<BankSampahDirectoryEntity>> listBankSampahDirectory();
  Future<OnboardingResult> registerNasabah(RegisterNasabahRequest request);
  Future<List<NasabahMembershipEntity>> listMyMemberships();
}

@LazySingleton(as: OnboardingRemoteDataSource)
class OnboardingRemoteDataSourceImpl implements OnboardingRemoteDataSource {
  final NetworkService networkService;

  OnboardingRemoteDataSourceImpl(this.networkService);

  @override
  Future<OnboardingResult> completeProfile(
      CompleteProfileRequest request) async {
    final response = await networkService.put(
      Endpoints.onboardingProfile,
      data: request.toJson(),
    );
    final json = response.data as Map<String, dynamic>;
    return OnboardingResult(nextStep: json['next_step']?.toString());
  }

  @override
  Future<OnboardingResult> registerBankSampah(
      RegisterBankSampahRequest request) async {
    final formData = FormData.fromMap({
      'nama': request.nama,
      'alamat': request.alamat,
      if (request.kota != null && request.kota!.trim().isNotEmpty)
        'kota': request.kota!.trim(),
      'no_hp_pic': request.noHpPic,
      if (request.lokasi != null)
        'latitude': request.lokasi!.latitude.toStringAsFixed(6),
      if (request.lokasi != null)
        'longitude': request.lokasi!.longitude.toStringAsFixed(6),
      if (request.lokasi != null) 'koordinat_sumber': request.lokasi!.sumber,
      'foto_kegiatan': MultipartFile.fromBytes(
        request.fotoKegiatanBytes,
        filename: request.fotoKegiatanFilename,
      ),
    });

    final response = await networkService.postMultipart(
      Endpoints.onboardingBankSampah,
      formData: formData,
    );
    final json = response.data as Map<String, dynamic>;
    return OnboardingResult(nextStep: json['next_step']?.toString());
  }

  @override
  Future<String> previewInvite(String token) async {
    final response = await networkService.post(
      Endpoints.invitesPreview,
      data: {'token': token},
      authenticated: false,
    );
    if (response.data case {'bank_sampah_nama': final String name}
        when name.trim().isNotEmpty) {
      return name.trim();
    }
    throw const FormatException('Nama bank sampah tidak tersedia.');
  }

  @override
  Future<OnboardingResult> acceptInvite(String token) async {
    // Returns the joined bank sampah alongside `next_step`.
    //
    // `outcome`/`message` are read as well because not every refusal is an
    // error status: an account that already belongs to *this* invite's bank
    // sampah comes back as 200 with `{"outcome": "already_member", "message":
    // "Anda sudah terdaftar pada bank sampah ini"}`, which looks like a
    // successful join to anything that only keeps `next_step`. A stale/expired
    // token, or an account already on a *different* bank sampah, still comes
    // back as 400 {"error": ...}.
    final response = await networkService.post(
      Endpoints.invitesAccept,
      data: {'token': token},
    );
    final json = response.data as Map<String, dynamic>;
    return OnboardingResult(
      nextStep: json['next_step']?.toString(),
      outcome: json['outcome']?.toString(),
      message: (json['message'] ?? json['detail'])?.toString(),
      // The body is the joined bank sampah serialised, so `nama` is the bank's.
      // Only safe to read here: the profile endpoint returns a `nama` too, and
      // that one is the user's.
      bankSampahNama: (json['nama'] ?? json['bank_sampah_nama'])?.toString(),
    );
  }

  @override
  Future<List<BankSampahDirectoryEntity>> listBankSampahDirectory() async {
    // The directory is paginated (PIL-308): {count, previous, next, results}.
    // Every page is read, because the picker must offer the bank on page 2+
    // too. A bare list is still accepted so tests can stub either shape.
    final items = <BankSampahDirectoryEntity>[];
    String? path = Endpoints.bankSampahDirectory;
    Map<String, dynamic>? query;
    while (path != null) {
      final response = await networkService.get(path, queryParams: query);
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        items.addAll(_mapDirectoryRows(data));
        break;
      }
      items.addAll(_mapDirectoryRows(data['results']));
      final next = data['next'];
      if (next is! String || next.isEmpty) break;
      final uri = Uri.parse(next);
      path = uri.path;
      query = uri.queryParameters.isEmpty ? null : {...uri.queryParameters};
    }
    return items;
  }

  List<BankSampahDirectoryEntity> _mapDirectoryRows(Object? rows) => [
        for (final item in rows as List<dynamic>? ?? const [])
          BankSampahDirectoryEntity.fromJson(item as Map<String, dynamic>),
      ];

  @override
  Future<OnboardingResult> registerNasabah(
      RegisterNasabahRequest request) async {
    final response = await networkService.post(
      Endpoints.onboardingNasabah,
      data: request.toJson(),
    );
    final json = response.data as Map<String, dynamic>;
    return OnboardingResult(nextStep: json['next_step']?.toString());
  }

  @override
  Future<List<NasabahMembershipEntity>> listMyMemberships() async {
    final response = await networkService.get(Endpoints.nasabahMe);
    final list = response.data as List<dynamic>;
    return list
        .map((item) =>
            NasabahMembershipEntity.fromJson(item as Map<String, dynamic>))
        .toList();
  }
}
