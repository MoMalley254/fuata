// Issue #162: the Monday-first month grid the calendar sheet draws.

import 'package:flutter_test/flutter_test.dart';
import 'package:fuata/domain/logic/month_grid.dart';

void main() {
  test('a month starting on Sunday pads six cells before the 1st', () {
    // 1 Nov 2026 is a Sunday.
    final cells = monthGridCells(DateTime(2026, 11, 15));

    expect(cells.length % 7, 0);
    expect(cells.take(6), everyElement(isNull));
    expect(cells[6], DateTime(2026, 11, 1));
    // The 2nd is a Monday, so it opens the second row.
    expect(cells[7], DateTime(2026, 11, 2));
    expect(cells.whereType<DateTime>().length, 30);
    expect(cells.length, 42);
  });

  test('a month starting on Monday needs no leading padding', () {
    // 1 Feb 2027 is a Monday and February 2027 has 28 days.
    final cells = monthGridCells(DateTime(2027, 2, 10));

    expect(cells.first, DateTime(2027, 2, 1));
    expect(cells.length, 28);
    expect(cells.last, DateTime(2027, 2, 28));
  });

  test('leap February has 29 days', () {
    // 1 Feb 2028 is a Tuesday.
    final cells = monthGridCells(DateTime(2028, 2, 1));

    expect(cells.first, isNull);
    expect(cells[1], DateTime(2028, 2, 1));
    expect(cells.whereType<DateTime>().length, 29);
    expect(cells.length, 35);
  });

  test('every day is at local midnight and in order', () {
    final days = monthGridCells(DateTime(2026, 12, 1)).whereType<DateTime>();

    expect(days.length, 31);
    for (final (i, d) in days.indexed) {
      expect(d, DateTime(2026, 12, i + 1));
    }
  });
}