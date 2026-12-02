import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';

/// How the notification list was reached.
enum NotificationsEntryPoint {
  bell('lonceng'),
  push('push');

  const NotificationsEntryPoint(this.wire);

  /// The fixed name that is sent.
  final String wire;
}

/// Notes that the notification list was opened from [context]. What the
/// notifications say is never sent. Where there is no provider scope above
/// [context] (a preview, a bare widget test) nothing is noted.
void notificationsOpened(BuildContext context, NotificationsEntryPoint via) {
  if (context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() ==
      null) {
    return;
  }
  ProviderScope.containerOf(context, listen: false)
      .read(analyticsClientProvider)
      .capture('notifikasi_dibuka', {'via': via.wire});
}
