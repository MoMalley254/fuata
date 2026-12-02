import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/logic/compare.dart';
import '../../domain/models/period_selection.dart';
import 'app_providers.dart';

/// Issue #163: what the Compare screen is comparing.
class CompareState {
  final CompareMode mode;
  final CompareSide left;
  final CompareSide right;
  const CompareState({
    required this.mode,
    required this.left,
    required this.right,
  });

  bool get isReady => left.isReady(mode) && right.isReady(mode);

  CompareState copyWith({
    CompareMode? mode,
    CompareSide? left,
    CompareSide? right,
  }) => CompareState(
    mode: mode ?? this.mode,
    left: left ?? this.left,
    right: right ?? this.right,
  );
}

/// Pure state, like [periodSelectionProvider]: nothing is stored, so a
/// restart goes back to "this week vs the week before". It is its own
/// state on purpose; picking days here must not change the Activity strip.
class CompareNotifier extends Notifier<CompareState> {
  @override
  CompareState build() {
    final week = PeriodSelection.span(DateSpan.week(DateTime.now()));
    return CompareState(
      mode: CompareMode.period,
      left: CompareSide(selection: previousStretch(week)),
      right: CompareSide(selection: week),
    );
  }

  /// Issue #164: open Compare on [days] against the stretch just before
  /// them (a day strip, the period strip, a Summary view).
  void start(PeriodSelection days) {
    state = CompareState(
      mode: CompareMode.period,
      left: CompareSide(selection: previousStretch(days)),
      right: CompareSide(selection: days),
    );
  }

  /// Switching mode clears the picked categories/units (a category id
  /// means nothing as a unit). Days are kept sensible: leaving "periods",
  /// both sides share the left side's days so only the thing differs;
  /// coming back, two identical sides become "days vs the days before".
  void setMode(CompareMode mode) {
    final s = state;
    if (mode == s.mode) return;

    var left = s.left.copyWith(entityId: null);
    var right = s.right.copyWith(entityId: null);

    if (mode == CompareMode.period) {
      if (left.selection == right.selection) {
        left = left.copyWith(selection: previousStretch(right.selection));
      }
    } else if (s.mode == CompareMode.period) {
      right = right.copyWith(selection: left.selection);
    }
    state = CompareState(mode: mode, left: left, right: right);
  }

  void setSelection({required bool left, required PeriodSelection selection}) {
    state = left
        ? state.copyWith(left: state.left.copyWith(selection: selection))
        : state.copyWith(right: state.right.copyWith(selection: selection));
  }

  void setEntity({required bool left, required String id}) {
    state = left
        ? state.copyWith(left: state.left.copyWith(entityId: id))
        : state.copyWith(right: state.right.copyWith(entityId: id));
  }
}

final compareStateProvider = NotifierProvider<CompareNotifier, CompareState>(
  CompareNotifier.new,
);

/// The figures for both sides plus the currency they are in.
class CompareData {
  final CompareState state;
  final CompareTotals totals;
  final String currencyCode;
  const CompareData({
    required this.state,
    required this.totals,
    required this.currencyCode,
  });
}

/// Same currency rule as [periodStatsProvider]: the first unit's currency
/// is the one shown, and money on a unit in a *known* different currency
/// is left out rather than added in as if it were the same money. Totals
/// come from [PeriodStats], so they match Period details exactly.
final compareDataProvider = Provider<AsyncValue<CompareData>>((ref) {
  // Week and month ranges roll over at midnight even with no new rows.
  ref.watch(midnightTickProvider);
  final state = ref.watch(compareStateProvider);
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
  final all = txAsync.value ?? [];
  final sameCurrency = units.where((u) => u.currencyCode == currency);

  int totalFor(CompareSide side) {
    if (!side.isReady(state.mode)) return 0;
    final stats = PeriodStats.build(
      all: all,
      units: sameCurrency,
      selection: side.selection,
      include: (t) {
        final unitCurrency = currencyByUnit[t.unitId];
        return unitCurrency == null || unitCurrency == currency;
      },
    );
    return compareSideTotal(stats, state.mode, side.entityId);
  }

  return AsyncValue.data(
    CompareData(
      state: state,
      currencyCode: currency,
      totals: CompareTotals(
        leftMinor: totalFor(state.left),
        rightMinor: totalFor(state.right),
      ),
    ),
  );
});
