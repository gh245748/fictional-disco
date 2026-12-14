import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../services/local_notifications.dart';
import 'providers.dart';
import 'router.dart';

/// Opens what a tapped notification leads to. A review reminder builds a
/// stack with somewhere to go back to: Sınav, then the yanlış defteri on
/// top (Bugün when exam mode is off, since the notebook is hidden then).
/// Anything else, the timer's, replaces the stack with Odak, as before.
Future<void> openNotificationRoute(
  ProviderContainer container,
  String route,
) async {
  final router = container.read(routerProvider);
  if (route != reviewsRoute) {
    router.go(route);
    return;
  }
  var enabled = false;
  try {
    // The settings may still be loading right after a cold start.
    enabled =
        (await container.read(examSettingsProvider.future))?.enabled ?? false;
  } on Object {
    // Treated as off: Bugün is always a safe place to land.
  }
  openReviewRoute(router, examEnabled: enabled);
}

/// The routing decision for a review tap, given the exam mode.
void openReviewRoute(GoRouter router, {required bool examEnabled}) {
  if (!examEnabled) {
    router.go('/bugun');
    return;
  }
  router.go('/sinav');
  // The push completes only when the page is popped; nothing waits for it.
  unawaited(router.push<void>(reviewsRoute));
}
