import 'package:intl/intl.dart';

import '../models/period_selection.dart';

/// Issue #161: a short name for the picked days, shown at the top of
/// Period details.
///
///  - one day            -> "Mon, 2 Nov"
///  - one run of days    -> "2 – 8 Nov", "28 Oct – 3 Nov",
///                          "30 Dec 2026 – 2 Jan 2027"
///  - days with gaps     -> "3 days picked"
///  - nothing picked     -> "No days picked"
///
/// Pure: only reads [selection].
String periodLabel(PeriodSelection selection) {
  if (selection.isEmpty) return 'No days picked';
  if (selection.hasGaps) return '${selection.dayCount} days picked';

  final span = selection.spans.single;
  final first = span.from;
  if (selection.dayCount == 1) return DateFormat('EEE, d MMM').format(first);

  // DateSpan.to is exclusive; build the last day from its parts so a
  // daylight-saving shift can't land it on the wrong date.
  final last = DateTime(span.to.year, span.to.month, span.to.day - 1);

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