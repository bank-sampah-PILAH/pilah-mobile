/// How the panel that is open (the drawer, a sheet, a dialog) shows in the
/// address of the page: `/#/dashboard?surface=drawer`.
///
/// posthog-js files every tap under the address the page has at that moment,
/// and PostHog's toolbar asks for the heatmap of the address it sees. Putting
/// the panel in the address therefore gives each panel a heatmap of its own,
/// with nothing else to wire up. The app keeps its routes in the part after
/// the `#`, so that is where the name goes.
const _param = 'surface';

final _plainLabel = RegExp(r'^[a-z]+(-[a-z]+)*$');

/// Whether [name] is a plain lowercase label such as `detail-nasabah`: words
/// joined by hyphens, with no digits, which is how a copy or a state (`detail-2`)
/// gets into a name. Anything else could carry a person's data, so it is never
/// put in an address.
bool isHeatmapSurfaceName(String name) => _plainLabel.hasMatch(name);

/// The panel named in [url], or null when there is none or its name is not a
/// plain label.
String? heatmapSurfaceOf(String url) {
  final hash = _hashOf(url);
  if (hash == null) return null;
  for (final pair in hash.query) {
    if (pair.startsWith('$_param=')) {
      final name = pair.substring(_param.length + 1);
      return isHeatmapSurfaceName(name) ? name : null;
    }
  }
  return null;
}

/// [url] with its panel set to [name], or with no panel when [name] is null or
/// not a plain label. The rest of the query stays. An address that has no
/// route in its hash comes back as it is.
String withHeatmapSurface(String url, String? name) {
  final hash = _hashOf(url);
  if (hash == null) return url;
  final query = [
    for (final pair in hash.query)
      if (!pair.startsWith('$_param=')) pair,
    if (name != null && isHeatmapSurfaceName(name)) '$_param=$name',
  ];
  final head = url.substring(0, hash.start);
  return query.isEmpty
      ? '$head${hash.path}'
      : '$head${hash.path}?${query.join('&')}';
}

/// The hash of [url] split into where it starts, its path and its query pairs;
/// null unless it holds a route (`#/...`).
({int start, String path, List<String> query})? _hashOf(String url) {
  final mark = url.indexOf('#');
  if (mark < 0) return null;
  final hash = url.substring(mark + 1);
  if (!hash.startsWith('/')) return null;
  final split = hash.indexOf('?');
  final path = split < 0 ? hash : hash.substring(0, split);
  final query = split < 0
      ? <String>[]
      : hash
          .substring(split + 1)
          .split('&')
          .where((p) => p.isNotEmpty)
          .toList();
  return (start: mark + 1, path: path, query: query);
}
