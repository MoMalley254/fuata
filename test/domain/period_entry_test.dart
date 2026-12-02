// Issue #164: Period details and Compare opened from Summary land on the
// days that Summary view was about.

import 'package:flutter_test/flutter_test.dart';
import 'package:fuata/domain/logic/period_entry.dart';
import 'package:fuata/domain/logic/summary.dart';
import 'package:fuata/domain/models/period_selection.dart';

void main() {
  // Wed 4 Nov 2026
  final now = DateTime(2026, 11, 4, 15, 30);

  test('Day is just today', () {
    expect(
      selectionForSummary(SummaryPeriod.day, now),
      PeriodSelection.day(DateTime(2026, 11, 4)),
    );
  });

  test('Week is Monday to Sunday', () {
    final sel = selectionForSummary(SummaryPeriod.week, now);
    expect(sel.dayCount, 7);
    expect(sel.start, DateTime(2026, 11, 2));
    expect(sel.end, DateTime(2026, 11, 9));
  });

  test('Month is the whole calendar month', () {
    final sel = selectionForSummary(SummaryPeriod.month, now);
    expect(sel.dayCount, 30);
    expect(sel.start, DateTime(2026, 11, 1));
    expect(sel.end, DateTime(2026, 12, 1));
  });
}
