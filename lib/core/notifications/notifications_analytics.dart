import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pilah_mobile/core/analytics/analytics_client.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';

/// How the notification list was reached.
enum NotificationsEntryPoint {
  bell('lonceng'),
  push('push');

  const NotificationsEntryPoint(this.wire);

  /// The fixed name that is sent.
  final String wire;
}

/// The analytics client above [context], or null where there is no provider
/// scope (a preview, a bare widget test).
AnalyticsClient? notificationsClient(BuildContext context) =>
    context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() == null
        ? null
        : ProviderScope.containerOf(context, listen: false)
            .read(analyticsClientProvider);

/// Notes that the notification list was opened from [context]. What the
/// notifications say is never sent.
void notificationsOpened(BuildContext context, NotificationsEntryPoint via) =>
    notificationsClient(context)
        ?.capture('notifikasi_dibuka', {'via': via.wire});

/// Hiding every notification was tried.
void notificationsCleared(AnalyticsClient? client, {required bool success}) =>
    client?.capture('notifikasi_dibersihkan', {'berhasil': success});
