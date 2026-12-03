import 'package:injectable/injectable.dart';
import 'package:pilah_mobile/core/client/network_service.dart';
import 'package:pilah_mobile/core/constants/endpoints.dart';
import 'package:pilah_mobile/features/cari_bank/domain/entities/cari_bank_entities.dart';
import 'package:pilah_mobile/features/onboarding/domain/entities/onboarding_entities.dart';

/// One page of the directory, per the backend's StandardPagination envelope.
typedef CariBankPage = ({
  List<BankSampahDirectoryEntity> items,
  bool hasMore,
  int totalCount,
});

typedef CariBankLocation = ({
  double? latitude,
  double? longitude,
  double? radiusKm
});

abstract class CariBankRemoteDataSource {
  Future<CariBankPage> search({
    String q,
    String kota,
    int page,
    CariBankLocation? location,
    String? sort,
    bool includeInactive = false,
  });
  Future<BankSampahDetailEntity> detail(String id);
}

@LazySingleton(as: CariBankRemoteDataSource)
class CariBankRemoteDataSourceImpl implements CariBankRemoteDataSource {
  final NetworkService networkService;

  CariBankRemoteDataSourceImpl(this.networkService);

  @override
  Future<CariBankPage> search({
    String q = '',
    String kota = '',
    int page = 1,
    CariBankLocation? location,
    String? sort,
    bool includeInactive = false,
  }) async {
    final response = await networkService.get(
      Endpoints.bankSampahDirectory,
      queryParams: {
        'page': '$page',
        if (q.trim().isNotEmpty) 'q': q.trim(),
        if (kota.trim().isNotEmpty) 'kota': kota.trim(),
        // PIL-314: the trio travels together (backend is all-or-nothing).
        if (location?.latitude != null) 'latitude': '${location!.latitude}',
        if (location?.longitude != null) 'longitude': '${location!.longitude}',
        if (location?.radiusKm != null) 'radius_km': '${location!.radiusKm}',
        if (location?.radiusKm != null) 'include_nearby': 'true',
        if (location?.radiusKm != null) 'page_size': '40',
        if (sort != null && sort.isNotEmpty) 'sort': sort,
        if (includeInactive) 'include_inactive': 'true',
      },
    );
    final envelope = response.data as Map<String, dynamic>;
    final results = envelope['results'] as List<dynamic>? ?? const [];
    return (
      items: results
          .map((item) =>
              BankSampahDirectoryEntity.fromJson(item as Map<String, dynamic>))
          .toList(),
      hasMore: envelope['next'] != null,
      totalCount: (envelope['count'] as int?) ?? results.length,
    );
  }

  @override
  Future<BankSampahDetailEntity> detail(String id) async {
    final response = await networkService.get(
      '${Endpoints.bankSampahDirectory}/$id',
      queryParams: {'include_inactive': 'true'},
    );
    final json = response.data as Map<String, dynamic>;
    return BankSampahDetailEntity.fromJson(json);
  }
}
