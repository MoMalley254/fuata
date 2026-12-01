import 'package:intl/intl.dart';

import '../models/period_selection.dart';

/// Issue #161 / #162: a short name for one run of days.
///
///  - one day        -> "Mon, 2 Nov"
///  - inside a month -> "2 – 8 Nov"
///  - across months  -> "28 Oct – 3 Nov"
///  - across years   -> "30 Dec 2026 – 2 Jan 2027"
///
/// [DateSpan.to] is exclusive; the last day is built from its parts so a
/// daylight-saving shift can't land it on the wrong date.
String spanLabel(DateSpan span) {
  final first = span.from;
  final last = DateTime(span.to.year, span.to.month, span.to.day - 1);

  if (first.year == last.year &&
      first.month == last.month &&
      first.day == last.day) {
    return DateFormat('EEE, d MMM').format(first);
  }
  if (first.year != last.year) {
    final f = DateFormat('d MMM y');
    return '${f.format(first)} – ${f.format(last)}';
  }
  if (first.month != last.month) {
    final f = DateFormat('d MMM');
    return '${f.format(first)} – ${f.format(last)}';
  }
  return '${first.day} – ${DateFormat('d MMM').format(last)}';
}

/// Issue #161: a short name for the picked days, shown at the top of
/// Period details.
///
///  - one run of days -> [spanLabel]
///  - days with gaps  -> "3 days picked"
///  - nothing picked  -> "No days picked"
///
/// Pure: only reads [selection].
String periodLabel(PeriodSelection selection) {
  if (selection.isEmpty) return 'No days picked';
  if (selection.hasGaps) return '${selection.dayCount} days picked';
  return spanLabel(selection.spans.single);
}