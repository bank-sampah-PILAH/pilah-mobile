import 'package:pilah_mobile/core/analytics/analytics_client.dart';
import 'package:pilah_mobile/core/analytics/flow_id.dart';
import 'package:pilah_mobile/core/analytics/result_classes.dart';

/// The events of looking through a list that grows page by page: the first page
/// coming on screen, further pages being asked for, and a row being opened.
///
/// One visit is one `alur_id`, started by every first page. A visit in which
/// nothing was opened is told by that id having no `jelajah_item_dibuka`, so
/// nothing has to be sent when the list is left. Searching a list is a separate
/// thing, said by `SearchAnalytics`.
class BrowseAnalytics {
  BrowseAnalytics(
    this._client, {
    required this.area,
    DateTime Function() clock = DateTime.now,
    String Function() newFlowId = newFlowId,
  })  : _clock = clock,
        _newFlowId = newFlowId;

  /// Which list, by a fixed name (`riwayat_setoran`, `cari_bank`).
  final String area;

  final AnalyticsClient _client;
  final DateTime Function() _clock;
  final String Function() _newFlowId;

  String? _flowId;
  late DateTime _shownAt;
  int _page = 1;

  /// A first page is on screen, with [count] rows in all that are known of.
  void shown({required int count}) {
    _flowId = _newFlowId();
    _shownAt = _clock();
    _page = 1;
    _send('jelajah_dimulai', {'jumlah_hasil_kelas': resultCountClass(count)});
  }

  /// Page [page] was added to the list.
  void loadedMore(int page) {
    _page = page;
    _send('jelajah_dimuat_lagi', {'halaman_ke': page});
  }

  /// The row at [position], counting from 1, was opened.
  void opened({required int position}) {
    if (_flowId == null) return;
    _send('jelajah_item_dibuka', {
      'posisi_hasil_kelas': resultPositionClass(position),
      'durasi_detik': _clock().difference(_shownAt).inSeconds,
      'halaman_ke': _page,
    });
  }

  void _send(String event, Map<String, Object?> properties) {
    final flowId = _flowId;
    if (flowId == null) return;
    _client.capture(event, {'alur_id': flowId, 'area': area, ...properties});
  }
}
