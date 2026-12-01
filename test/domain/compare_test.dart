// Issue #163: Compare puts two sides next to each other. These tests cover
// the pure part: side totals per mode, difference and percent, bar
// fractions, wording, and the "stretch before" default for a period.

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:fuata/domain/logic/compare.dart';
import 'package:fuata/domain/logic/summary.dart';
import 'package:fuata/domain/models/period_selection.dart';
import 'package:fuata/domain/models/transaction.dart';
import 'package:fuata/domain/models/unit.dart';

MoneyUnit _unit(String id) => MoneyUnit(
  id: id,
  name: id,
  kind: UnitKind.cash,
  currencyCode: 'KES',
  iconEmoji: '💵',
  color: const Color(0xFF000000),
  openingBalanceMinor: 0,
  sortOrder: 0,
  createdAt: DateTime(2026, 1, 1),
);

MoneyTransaction _spent(
  String id,
  DateTime at,
  int minor, {
  String unitId = 'cash',
  String? cat,
}) => MoneyTransaction(
  id: id,
  unitId: unitId,
  type: TxType.spent,
  amountMinor: -minor,
  occurredAt: at,
  createdAt: at,
  categoryId: cat,
);

void main() {
  // Mon 2 Nov 2026 .. Sun 8 Nov 2026; the week before is 26 Oct .. 1 Nov.
  final thisWeek = PeriodSelection.span(DateSpan.week(DateTime(2026, 11, 2)));
  final lastWeek = PeriodSelection.span(DateSpan.week(DateTime(2026, 10, 26)));

  final all = [
    _spent('a', DateTime(2026, 11, 2, 9), 30000, cat: 'food'),
    _spent('b', DateTime(2026, 11, 3, 9), 10000, cat: 'transport'),
    _spent('c', DateTime(2026, 11, 4, 9), 20000, cat: 'food', unitId: 'mpesa'),
    _spent('d', DateTime(2026, 10, 27, 9), 20000, cat: 'food'),
    _spent('e', DateTime(2026, 10, 28, 9), 5000),
  ];
  final units = [_unit('cash'), _unit('mpesa')];

  PeriodStats stats(PeriodSelection s) =>
      PeriodStats.build(all: all, units: units, selection: s);

  group('compareSideTotal', () {
    test('period mode is everything spent on those days', () {
      expect(compareSideTotal(stats(thisWeek), CompareMode.period, null), 60000);
      expect(compareSideTotal(stats(lastWeek), CompareMode.period, null), 25000);
    });

    test('category mode is one category over those days', () {
      final s = stats(thisWeek);
      expect(compareSideTotal(s, CompareMode.category, 'food'), 50000);
      expect(compareSideTotal(s, CompareMode.category, 'transport'), 10000);
      expect(compareSideTotal(s, CompareMode.category, 'rent'), 0);
    });

    test('unit mode is one unit over those days', () {
      final s = stats(thisWeek);
      expect(compareSideTotal(s, CompareMode.unit, 'cash'), 40000);
      expect(compareSideTotal(s, CompareMode.unit, 'mpesa'), 20000);
    });

    test('no entity picked counts as zero', () {
      final s = stats(thisWeek);
      expect(compareSideTotal(s, CompareMode.category, null), 0);
      expect(compareSideTotal(s, CompareMode.unit, null), 0);
    });
  });

  group('CompareTotals', () {
    test('difference is right minus left', () {
      const t = CompareTotals(leftMinor: 20000, rightMinor: 25000);
      expect(t.differenceMinor, 5000);
      expect(t.percentChange, 25);
      expect(t.headline('KES'), '${friendlyMoney(5000, 'KES')} more');
      expect(t.detail(), 'B is 25% more than A');
    });

    test('less reads as less', () {
      const t = CompareTotals(leftMinor: 40000, rightMinor: 30000);
      expect(t.differenceMinor, -10000);
      expect(t.percentChange, -25);
      expect(t.headline('KES'), '${friendlyMoney(10000, 'KES')} less');
      expect(t.detail(), 'B is 25% less than A');
    });

    test('equal sides have no difference and no percent line', () {
      const t = CompareTotals(leftMinor: 100, rightMinor: 100);
      expect(t.isSame, isTrue);
      expect(t.headline('KES'), 'No difference');
      expect(t.detail(), isNull);
    });

    test('nothing on the left means no percent', () {
      const t = CompareTotals(leftMinor: 0, rightMinor: 500);
      expect(t.percentChange, isNull);
      expect(t.detail(), isNull);
      expect(t.differenceMinor, 500);
    });

    test('bars are relative to the taller one', () {
      const t = CompareTotals(leftMinor: 25000, rightMinor: 50000);
      expect(t.leftFraction, 0.5);
      expect(t.rightFraction, 1.0);
    });

    test('nothing spent: no bars, nothing to show', () {
      const t = CompareTotals(leftMinor: 0, rightMinor: 0);
      expect(t.hasAny, isFalse);
      expect(t.leftFraction, 0);
      expect(t.rightFraction, 0);
    });

    test('hidden amounts never leak the figure in the headline', () {
      const t = CompareTotals(leftMinor: 20000, rightMinor: 25000);
      final text = t.headline('KES', masked: true);
      expect(text, '${friendlyMoney(5000, 'KES', masked: true)} more');
      expect(text, isNot(contains('50')));
    });
  });

  group('CompareSide.isReady', () {
    test('period mode needs days only', () {
      expect(CompareSide(selection: thisWeek).isReady(CompareMode.period), isTrue);
      expect(
        const CompareSide(selection: PeriodSelection.empty)
            .isReady(CompareMode.period),
        isFalse,
      );
    });

    test('category and unit mode need days and a pick', () {
      final bare = CompareSide(selection: thisWeek);
      expect(bare.isReady(CompareMode.category), isFalse);
      expect(bare.isReady(CompareMode.unit), isFalse);
      expect(
        bare.copyWith(entityId: 'food').isReady(CompareMode.category),
        isTrue,
      );
    });

    test('copyWith can clear the pick', () {
      final side = CompareSide(selection: thisWeek, entityId: 'food');
      expect(side.copyWith(entityId: null).entityId, isNull);
      expect(side.copyWith().entityId, 'food');
    });
  });

  group('previousStretch', () {
    test('a whole week gives the week before', () {
      expect(previousStretch(thisWeek), lastWeek);
    });

    test('a whole month gives the month before', () {
      final nov = PeriodSelection.span(DateSpan.month(DateTime(2026, 11, 10)));
      final oct = PeriodSelection.span(DateSpan.month(DateTime(2026, 10, 10)));
      expect(previousStretch(nov), oct);
    });

    test('a month in January gives December of the year before', () {
      final jan = PeriodSelection.span(DateSpan.month(DateTime(2027, 1, 5)));
      final dec = PeriodSelection.span(DateSpan.month(DateTime(2026, 12, 5)));
      expect(previousStretch(jan), dec);
    });

    test('other runs give the same number of days straight before', () {
      // Wed 4 - Fri 6 Nov (3 days) -> Sun 1 - Tue 3 Nov.
      final run = PeriodSelection.span(
        DateSpan(DateTime(2026, 11, 4), DateTime(2026, 11, 7)),
      );
      final before = PeriodSelection.span(
        DateSpan(DateTime(2026, 11, 1), DateTime(2026, 11, 4)),
      );
      expect(previousStretch(run), before);
    });

    test('empty and gapped selections are left as they are', () {
      expect(previousStretch(PeriodSelection.empty), PeriodSelection.empty);
      final gapped = PeriodSelection.day(DateTime(2026, 11, 2))
          .addDay(DateTime(2026, 11, 5));
      expect(previousStretch(gapped), gapped);
    });
  });
}
