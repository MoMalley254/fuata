import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:fuata/domain/models/period_selection.dart';
import 'package:fuata/domain/models/transaction.dart';
import 'package:fuata/domain/models/unit.dart';

MoneyUnit unit(String id, int opening) => MoneyUnit(
  id: id,
  name: id,
  kind: UnitKind.cash,
  currencyCode: 'KES',
  iconEmoji: '💵',
  color: const Color(0xFF000000),
  openingBalanceMinor: opening,
  sortOrder: 0,
  createdAt: DateTime(2026, 1, 1),
);

MoneyTransaction tx(
    String id,
    DateTime at,
    int amount, {
      String unitId = 'cash',
      TxType? type,
      String? who,
      String? cat,
      String? parentId,
      TxStatus status = TxStatus.confirmed,
    }) =>
    MoneyTransaction(
      id: id,
      unitId: unitId,
      type: type ?? (amount < 0 ? TxType.spent : TxType.got),
      amountMinor: amount,
      occurredAt: at,
      createdAt: at,
      counterparty: who,
      categoryId: cat,
      parentId: parentId,
      status: status,
    );

void main() {
  // Mon 2 Nov 2026 .. Sun 8 Nov 2026
  final mon = DateTime(2026, 11, 2);
  final tue = DateTime(2026, 11, 3);
  final sun = DateTime(2026, 11, 8);

  group('PeriodSelection', () {
    test('add and remove days: Mon, +Sun, +Tue, -Mon', () {
      var s = PeriodSelection.day(mon);
      s = s.addDay(sun).addDay(tue).removeDay(mon);
      expect(s.containsDay(mon), isFalse);
      expect(s.containsDay(tue), isTrue);
      expect(s.containsDay(sun), isTrue);
      expect(s.dayCount, 2);
    });

    test('adjacent days merge into one span, gaps make two', () {
      final s = PeriodSelection.day(mon).addDay(tue);
      expect(s.spans, [DateSpan(mon, DateTime(2026, 11, 4))]);
      expect(s.hasGaps, isFalse);
      expect(s.addDay(sun).spans.length, 2);
      expect(s.addDay(sun).hasGaps, isTrue);
    });

    test('time of day is ignored', () {
      final s = PeriodSelection.day(DateTime(2026, 11, 2, 23, 59));
      expect(s.contains(DateTime(2026, 11, 2, 0, 1)), isTrue);
      expect(s.contains(DateTime(2026, 11, 3, 0, 0)), isFalse);
    });

    test('week is Monday to Sunday', () {
      final s = PeriodSelection.span(DateSpan.week(DateTime(2026, 11, 5)));
      expect(s.dayCount, 7);
      expect(s.start, mon);
      expect(s.end, DateTime(2026, 11, 9));
    });

    test('month and year lengths, including a leap year', () {
      expect(PeriodSelection.span(DateSpan.month(DateTime(2026, 2, 10))).dayCount, 28);
      expect(PeriodSelection.span(DateSpan.month(DateTime(2028, 2, 10))).dayCount, 29);
      expect(PeriodSelection.span(DateSpan.year(2026)).dayCount, 365);
      expect(PeriodSelection.span(DateSpan.year(2028)).dayCount, 366);
    });

    test('toggleSpan adds then removes; remove a day out of a month', () {
      final nov = DateSpan.month(DateTime(2026, 11, 1));
      var s = PeriodSelection.empty.toggleSpan(nov);
      expect(s.dayCount, 30);
      s = s.removeDay(DateTime(2026, 11, 15));
      expect(s.containsSpan(nov), isFalse);
      expect(s.hasGaps, isTrue);
      expect(s.toggleSpan(nov).dayCount, 30);
      expect(PeriodSelection.empty.toggleSpan(nov).toggleSpan(nov).isEmpty, isTrue);
    });

    test('month rollover into the next year', () {
      final s = PeriodSelection.day(DateTime(2026, 12, 31)).addDay(DateTime(2027, 1, 1));
      expect(s.spans, [DateSpan(DateTime(2026, 12, 31), DateTime(2027, 1, 2))]);
    });

    test('value equality ignores insertion order', () {
      expect(PeriodSelection.day(mon).addDay(tue), PeriodSelection.day(tue).addDay(mon));
    });
  });

  group('PeriodStats', () {
    final units = [unit('cash', 100000), unit('mpesa', 50000)];

    test('starting and ending amount with opening balances', () {
      final all = [
        tx('a', DateTime(2026, 11, 1, 10), -10000), // before
        tx('b', DateTime(2026, 11, 2, 9), -20000, who: 'Java'), // Mon
        tx('c', DateTime(2026, 11, 3, 18), 5000), // Tue
        tx('d', DateTime(2026, 11, 4, 8), -1000), // after
      ];
      final s = PeriodStats.build(
        all: all,
        units: units,
        selection: PeriodSelection.day(mon).addDay(tue),
      );
      expect(s.startingMinor, 150000 - 10000);
      expect(s.spentMinor, 20000);
      expect(s.gotMinor, 5000);
      expect(s.netMinor, -15000);
      expect(s.endingMinor, 140000 - 15000);
      expect(s.transactionCount, 2);
    });

    test('moved is excluded from spending but moves balance only per unit', () {
      final all = [
        tx('m1', DateTime(2026, 11, 2, 9), -30000, type: TxType.moved),
        tx('m2', DateTime(2026, 11, 2, 9), 30000, type: TxType.moved, unitId: 'mpesa'),
      ];
      final s = PeriodStats.build(
          all: all, units: units, selection: PeriodSelection.day(mon));
      expect(s.spentMinor, 0);
      expect(s.gotMinor, 0);
      expect(s.endingMinor, s.startingMinor); // nets out across units
      expect(s.transactions.length, 2);
    });

    test('pending rows are ignored everywhere', () {
      final all = [
        tx('p', DateTime(2026, 11, 2, 9), -9999, status: TxStatus.pending),
      ];
      final s = PeriodStats.build(
          all: all, units: units, selection: PeriodSelection.day(mon));
      expect(s.spentMinor, 0);
      expect(s.endingMinor, 150000);
      expect(s.transactions, isEmpty);
    });

    test('fee rows join their parent and are not counted separately', () {
      final all = [
        tx('p', DateTime(2026, 11, 2, 9), -10000, who: 'Naivas', cat: 'food'),
        tx('f', DateTime(2026, 11, 2, 9), -50, parentId: 'p'),
      ];
      final s = PeriodStats.build(
          all: all, units: units, selection: PeriodSelection.day(mon));
      expect(s.spentMinor, 10050);
      expect(s.transactionCount, 1);
      expect(s.spentTo.single.label, 'Naivas');
      expect(s.spentTo.single.minor, 10050);
      expect(s.spentTo.single.count, 1);
      expect(s.uncategorisedSpentMinor, 50);
      expect(s.spentByCategory.single.minor, 10000);
    });

    test('categories and units rank biggest first; totals add up', () {
      final all = [
        tx('1', DateTime(2026, 11, 2, 9), -1000, cat: 'a'),
        tx('2', DateTime(2026, 11, 2, 10), -3000, cat: 'b', unitId: 'mpesa'),
        tx('3', DateTime(2026, 11, 2, 11), -500),
      ];
      final s = PeriodStats.build(
          all: all, units: units, selection: PeriodSelection.day(mon));
      expect(s.spentByCategory.map((e) => e.categoryId), ['b', 'a']);
      expect(s.spentByUnit.map((e) => e.unitId), ['mpesa', 'cash']);
      expect(
        s.spentByCategory.fold(0, (a, e) => a + e.minor) + s.uncategorisedSpentMinor,
        s.spentMinor,
      );
      expect(s.unnamedSpentMinor, s.spentMinor);
    });

    test('a gap in the selection leaves gap money out of totals only', () {
      final all = [
        tx('1', DateTime(2026, 11, 2, 9), -1000),
        tx('2', DateTime(2026, 11, 5, 9), -7000), // in the gap
        tx('3', DateTime(2026, 11, 8, 9), -2000),
      ];
      final s = PeriodStats.build(
        all: all,
        units: units,
        selection: PeriodSelection.day(mon).addDay(sun),
      );
      expect(s.spentMinor, 3000);
      expect(s.startingMinor, 150000);
      expect(s.endingMinor, 150000 - 10000); // includes the gap
      expect(s.selection.hasGaps, isTrue);
    });

    test('boundary: midnight belongs to the new day', () {
      final all = [
        tx('1', DateTime(2026, 11, 3, 0, 0), -100),
        tx('2', DateTime(2026, 11, 2, 23, 59), -200),
      ];
      final s = PeriodStats.build(
          all: all, units: units, selection: PeriodSelection.day(mon));
      expect(s.spentMinor, 200);
    });

    test('UTC occurredAt lands on its local day (#109)', () {
      final utc = DateTime.utc(2026, 11, 2, 12).toLocal();
      final s = PeriodStats.build(
        all: [tx('u', DateTime.utc(2026, 11, 2, 12), -100)],
        units: units,
        selection: PeriodSelection.day(utc),
      );
      expect(s.spentMinor, 100);
    });

    test('empty selection gives zeros', () {
      final s = PeriodStats.build(
          all: [tx('1', mon, -1)], units: units, selection: PeriodSelection.empty);
      expect(s.hasActivity, isFalse);
      expect(s.startingMinor, 0);
      expect(s.endingMinor, 0);
    });
  });
}