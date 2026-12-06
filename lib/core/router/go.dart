import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pilah_mobile/core/router/app_locations.dart';

class Go {
  static String getLocation(BuildContext context) {
    return GoRouterState.of(context).uri.toString();
  }

  /// Back from a page opened out of the profile: pop when it was pushed, else go
  /// to the profile. A refreshed browser tab opens such a page with no history
  /// behind it, where a plain back does nothing.
  static void backToProfile(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppLocations.profile);
    }
  }
}
