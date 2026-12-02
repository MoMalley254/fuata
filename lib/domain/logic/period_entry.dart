import '../models/period_selection.dart';
import 'summary.dart';

/// Issue #164. Pure Dart.
///
/// The days a Summary view (Day / Week / Month) is about, so "Period
/// details" and "Compare" opened from Summary land on the same days the
/// person was just looking at. Same ranges as [PeriodSummary.build].
PeriodSelection selectionForSummary(SummaryPeriod period, DateTime now) {
  switch (period) {
    case SummaryPeriod.day:
      return PeriodSelection.day(now);
    case SummaryPeriod.week:
      return PeriodSelection.span(DateSpan.week(now));
    case SummaryPeriod.month:
      return PeriodSelection.span(DateSpan.month(now));
  }
}
