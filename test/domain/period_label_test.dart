// Issue #161: the name Period details shows for the picked days.

import 'package:flutter_test/flutter_test.dart';
import 'package:fuata/domain/logic/period_label.dart';
import 'package:fuata/domain/models/period_selection.dart';

void main() {
  test('nothing picked', () {
    expect(periodLabel(PeriodSelection.empty), 'No days picked');
  });

  test('one day', () {
    // 2 Nov 2026 is a Monday.
    expect(periodLabel(PeriodSelection.day(DateTime(2026, 11, 2))), 'Mon, 2 Nov');
  });

  test('a week is a run inside one month', () {
    final week = PeriodSelection.span(DateSpan.week(DateTime(2026, 11, 4)));
    expect(periodLabel(week), '2 – 8 Nov');
  });

  test('a whole month ends on its last day, not the next 1st', () {
    final month = PeriodSelection.span(DateSpan.month(DateTime(2026, 11, 15)));
    expect(periodLabel(month), '1 – 30 Nov');
  });

  test('a run across two months names both', () {
    final run = PeriodSelection.span(
      DateSpan(DateTime(2026, 10, 28), DateTime(2026, 11, 4)),
    );
    expect(periodLabel(run), '28 Oct – 3 Nov');
  });

  test('a run across a new year names both years', () {
    final run = PeriodSelection.span(
      DateSpan(DateTime(2026, 12, 30), DateTime(2027, 1, 3)),
    );
    expect(periodLabel(run), '30 Dec 2026 – 2 Jan 2027');
  });

  test('days with a gap are counted, not ranged', () {
    final gappy = PeriodSelection.day(DateTime(2026, 11, 2))
        .addDay(DateTime(2026, 11, 5));
    expect(periodLabel(gappy), '2 days picked');
  });

  group('spanLabel', () {
    test('a one-day span is the day itself', () {
      expect(
        spanLabel(DateSpan(DateTime(2026, 11, 2), DateTime(2026, 11, 3))),
        'Mon, 2 Nov',
      );
    });

    test('matches periodLabel for a single run', () {
      final week = DateSpan.week(DateTime(2026, 11, 4));
      expect(spanLabel(week), periodLabel(PeriodSelection.span(week)));
    });
  });
}