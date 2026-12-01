import '../models/period_selection.dart';
import 'summary.dart';

/// Issue #163. Pure Dart: no Flutter, no I/O.
///
/// Compare puts two sides next to each other and looks at what was spent
/// on each. What a "side" is depends on the mode:
///
///  - [CompareMode.period]   : two sets of days
///  - [CompareMode.category] : two categories (each over its own days)
///  - [CompareMode.unit]     : two units (each over its own days)
///
/// Every side always has its own [PeriodSelection], picked with the same
/// calendar as Activity and Period details (#162).
enum CompareMode { period, category, unit }

extension CompareModeWords on CompareMode {
  String get label => switch (this) {
    CompareMode.period => 'Periods',
    CompareMode.category => 'Categories',
    CompareMode.unit => 'Units',
  };

  /// "Pick a category", used on the side's picker button.
  String get noun => switch (this) {
    CompareMode.period => 'days',
    CompareMode.category => 'category',
    CompareMode.unit => 'unit',
  };
}

/// What one side of the comparison is asking about.
class CompareSide {
  final PeriodSelection selection;

  /// Category id or unit id. Always null in [CompareMode.period].
  final String? entityId;

  const CompareSide({required this.selection, this.entityId});

  static const _unset = Object();

  CompareSide copyWith({
    PeriodSelection? selection,
    Object? entityId = _unset,
  }) => CompareSide(
    selection: selection ?? this.selection,
    entityId: identical(entityId, _unset)
        ? this.entityId
        : entityId as String?,
  );

  /// True when there is enough picked to work out a total.
  bool isReady(CompareMode mode) =>
      selection.isNotEmpty && (mode == CompareMode.period || entityId != null);
}

/// What one side spent, taken from the same [PeriodStats] that Period
/// details shows, so the two screens can never disagree.
int compareSideTotal(PeriodStats stats, CompareMode mode, String? entityId) {
  switch (mode) {
    case CompareMode.period:
      return stats.spentMinor;
    case CompareMode.category:
      if (entityId == null) return 0;
      return stats.spentByCategory
          .where((s) => s.categoryId == entityId)
          .fold(0, (sum, s) => sum + s.minor);
    case CompareMode.unit:
      if (entityId == null) return 0;
      return stats.spentByUnit
          .where((s) => s.unitId == entityId)
          .fold(0, (sum, s) => sum + s.minor);
  }
}

/// The two totals and what lies between them. Difference is always
/// right minus left, so "B is more than A" is a positive number.
class CompareTotals {
  final int leftMinor;
  final int rightMinor;
  const CompareTotals({required this.leftMinor, required this.rightMinor});

  int get differenceMinor => rightMinor - leftMinor;
  bool get isSame => differenceMinor == 0;
  bool get hasAny => leftMinor > 0 || rightMinor > 0;

  /// Whole-number percent change from left to right, or null when left
  /// is zero (a percentage of nothing says nothing).
  int? get percentChange =>
      leftMinor <= 0 ? null : (differenceMinor * 100 / leftMinor).round();

  int get _max => leftMinor > rightMinor ? leftMinor : rightMinor;

  /// 0..1, relative to the taller bar. Both 0 when nothing was spent.
  double get leftFraction => _max <= 0 ? 0 : leftMinor / _max;
  double get rightFraction => _max <= 0 ? 0 : rightMinor / _max;

  /// "KSh 2,000 more" / "KSh 2,000 less" / "No difference". Plain words,
  /// no guilt (ui-design-brief.md 7.11).
  String headline(String currencyCode, {bool masked = false}) {
    if (isSame) return 'No difference';
    final amount = friendlyMoney(
      differenceMinor.abs(),
      currencyCode,
      masked: masked,
    );
    return '$amount ${differenceMinor > 0 ? 'more' : 'less'}';
  }

  /// "B is 25% more than A", or null when there is no sensible percent.
  String? detail({String left = 'A', String right = 'B'}) {
    final pct = percentChange;
    if (pct == null || pct == 0) return null;
    return '$right is ${pct.abs()}% ${pct > 0 ? 'more' : 'less'} than $left';
  }
}

/// A sensible "other side" for a period: the stretch just before it, the
/// same size. A whole week gives the week before, a whole month the month
/// before, anything else the same number of days straight before.
/// Selections with gaps are returned as they are (no honest "before").
PeriodSelection previousStretch(PeriodSelection s) {
  if (s.isEmpty || s.hasGaps) return s;
  final span = s.spans.single;
  final from = span.from;

  if (span == DateSpan.week(from)) {
    return PeriodSelection.span(
      DateSpan.week(DateTime(from.year, from.month, from.day - 7)),
    );
  }
  if (span == DateSpan.month(from)) {
    return PeriodSelection.span(
      DateSpan.month(DateTime(from.year, from.month - 1)),
    );
  }
  return PeriodSelection.span(
    DateSpan(DateTime(from.year, from.month, from.day - s.dayCount), from),
  );
}
