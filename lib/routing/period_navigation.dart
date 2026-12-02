import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/models/period_selection.dart';
import '../ui/providers/compare_providers.dart';
import '../ui/providers/period_providers.dart';
import 'routes.dart';

/// Issue #164: the ways in to Period details and Compare, in one place so
/// every entry point behaves the same.

/// Opens Period details. With [days], those days become the selection
/// first (a day strip, or a Summary view); without, it opens on whatever
/// is already selected.
void openPeriodDetails(
  BuildContext context,
  WidgetRef ref, {
  PeriodSelection? days,
}) {
  if (days != null) {
    ref.read(periodSelectionProvider.notifier).set(days);
  }
  context.push(Routes.periodDetailsPath);
}

/// Opens Compare. With [start], Compare is set to "those days against the
/// stretch just before them"; without, it opens as the person left it.
void openCompare(
  BuildContext context,
  WidgetRef ref, {
  PeriodSelection? start,
}) {
  if (start != null) {
    ref.read(compareStateProvider.notifier).start(start);
  }
  context.push(Routes.comparePath);
}
