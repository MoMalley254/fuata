import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/period_selection.dart';
import 'app_providers.dart';

/// Issue #160: the days the person has picked, shared by the Activity
/// strip now and by Period details (#161) and the calendar picker (#162)
/// next. Starts as the current week (Monday start, same rule as Summary).
///
/// Pure state: nothing is stored, so a restart goes back to this week.
class PeriodSelectionNotifier extends Notifier<PeriodSelection> {
  @override
  PeriodSelection build() =>
      PeriodSelection.span(DateSpan.week(DateTime.now()));

  void set(PeriodSelection selection) => state = selection;
}

final periodSelectionProvider =
    NotifierProvider<PeriodSelectionNotifier, PeriodSelection>(
      PeriodSelectionNotifier.new,
    );

/// [PeriodStats] for the selection plus the currency it is in.
class PeriodStatsData {
  final PeriodStats stats;
  final String currencyCode;
  const PeriodStatsData({required this.stats, required this.currencyCode});
}

/// [PeriodStatsData] for any selection, not just the picked one (#164: a
/// strip for every day in the Activity list).
///
/// Same currency rule as [summaryProvider]: the first unit's currency is
/// the one shown, and money on a unit in a *known* different currency is
/// left out rather than added in as if it were the same money.
final periodStatsForProvider =
    Provider.family<AsyncValue<PeriodStatsData>, PeriodSelection>((
      ref,
      selection,
    ) {
  // The week rolls over at midnight even when no transaction changes.
  ref.watch(midnightTickProvider);
  final unitsAsync = ref.watch(unitsProvider);
  final txAsync = ref.watch(transactionsProvider);

  if (unitsAsync.isLoading || txAsync.isLoading) {
    return const AsyncValue.loading();
  }
  final error = unitsAsync.error ?? txAsync.error;
  if (error != null) return AsyncValue.error(error, StackTrace.current);

  final units = unitsAsync.value ?? [];
  final currency = units.isNotEmpty ? units.first.currencyCode : 'KES';
  final currencyByUnit = {for (final u in units) u.id: u.currencyCode};

  final stats = PeriodStats.build(
    all: txAsync.value ?? [],
    units: units.where((u) => u.currencyCode == currency),
    selection: selection,
    include: (t) {
      final unitCurrency = currencyByUnit[t.unitId];
      return unitCurrency == null || unitCurrency == currency;
    },
  );
  return AsyncValue.data(
    PeriodStatsData(stats: stats, currencyCode: currency),
  );
});

/// [PeriodStatsData] for the days the person has picked.
final periodStatsProvider = Provider<AsyncValue<PeriodStatsData>>(
  (ref) => ref.watch(periodStatsForProvider(ref.watch(periodSelectionProvider))),
);
