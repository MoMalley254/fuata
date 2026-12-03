// Issue #165: unit tests for period selection, balance-at and compare.
//
// Covers what period_selection_test.dart / compare_test.dart do not:
//   * PeriodStats.balanceAt called directly: opening balances, moved legs,
//     pending, adjustment, fee rows, unit subsets, the half-open instant.
//   * Add/remove day and span selection: idempotence, immutability, ordering,
//     partial removal, degenerate spans.
//   * Month and year spans: continuity of balances across month/year edges,
//     12 months == 1 year, gaps over several months.
//   * Local-day and DST edges (#108/#109). Everything is built with calendar
//     constructors, so the assertions hold in any runner timezone. The DST
//     cases only bite where the zone has DST, so also run:
//       TZ=Africa/Nairobi    flutter test test/domain/period_balance_compare_test.dart
//       TZ=America/New_York  flutter test test/domain/period_balance_compare_test.dart
//       TZ=Pacific/Auckland  flutter test test/domain/period_balance_compare_test.dart
//   * Comparison deltas end to end: PeriodStats -> compareSideTotal ->
//     CompareTotals (difference, percent, rounding, fractions, headline),
//     plus previousStretch for week / month / year / DST weeks.

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:fuata/domain/logic/compare.dart';
import 'package:fuata/domain/logic/summary.dart';
import 'package:fuata/domain/models/period_selection.dart';
import 'package:fuata/domain/models/transaction.dart';
import 'package:fuata/domain/models/unit.dart';

MoneyUnit _unit(String id, int opening) => MoneyUnit(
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

MoneyTransaction _tx(
  String id,
  DateTime at,
  int amount, {
  String unitId = 'cash',
  TxType? type,
  String? cat,
  String? parentId,
  TxStatus status = TxStatus.confirmed,
}) => MoneyTransaction(
  id: id,
  unitId: unitId,
  type: type ?? (amount < 0 ? TxType.spent : TxType.got),
  amountMinor: amount,
  occurredAt: at,
  createdAt: at,
  categoryId: cat,
  parentId: parentId,
  status: status,
);

PeriodSelection _month(int y, int m) =>
    PeriodSelection.span(DateSpan.month(DateTime(y, m, 15)));

void main() {
  // Mon 2 Nov 2026 .. Sun 8 Nov 2026
  final mon = DateTime(2026, 11, 2);
  final tue = DateTime(2026, 11, 3);
  final sun = DateTime(2026, 11, 8);

  final units = [_unit('cash', 100000), _unit('mpesa', 50000)];

  // -------------------------------------------------------------------------
  group('PeriodStats.balanceAt', () {
    test('no rows: the sum of opening balances; no units: zero', () {
      expect(PeriodStats.balanceAt(units, const [], mon), 150000);
      expect(PeriodStats.balanceAt(const [], const [], mon), 0);
      expect(
        PeriodStats.balanceAt(const [], [_tx('a', mon, -500)], mon.add(const Duration(days: 1))),
        0,
      );
    });

    test('the instant is exclusive: a row exactly at it is not yet counted', () {
      final at = DateTime(2026, 11, 2, 9);
      final rows = [_tx('a', at, -1000)];
      expect(PeriodStats.balanceAt(units, rows, at), 150000);
      expect(
        PeriodStats.balanceAt(units, rows, at.add(const Duration(milliseconds: 1))),
        149000,
      );
    });

    test('moved legs net to zero across both units, per-unit otherwise', () {
      final rows = [
        _tx('m1', DateTime(2026, 11, 2, 9), -30000, type: TxType.moved),
        _tx('m2', DateTime(2026, 11, 2, 9), 30000, type: TxType.moved, unitId: 'mpesa'),
      ];
      final after = DateTime(2026, 11, 3);
      expect(PeriodStats.balanceAt(units, rows, after), 150000);
      expect(PeriodStats.balanceAt([units[0]], rows, after), 70000);
      expect(PeriodStats.balanceAt([units[1]], rows, after), 80000);
    });

    test('an instant between the two moved legs sees only the first', () {
      final rows = [
        _tx('m1', DateTime(2026, 11, 2, 9, 0), -30000, type: TxType.moved),
        _tx('m2', DateTime(2026, 11, 2, 9, 5), 30000, type: TxType.moved, unitId: 'mpesa'),
      ];
      expect(PeriodStats.balanceAt(units, rows, DateTime(2026, 11, 2, 9, 2)), 120000);
    });

    test('pending rows never count; confirming them does', () {
      final at = DateTime(2026, 11, 2, 9);
      final pending = [_tx('p', at, -9999, status: TxStatus.pending)];
      final confirmed = [_tx('p', at, -9999)];
      final after = DateTime(2026, 11, 3);
      expect(PeriodStats.balanceAt(units, pending, after), 150000);
      expect(PeriodStats.balanceAt(units, confirmed, after), 140001);
    });

    test('adjustment rows move the balance (up and down)', () {
      final rows = [
        _tx('a1', DateTime(2026, 11, 2, 9), 700, type: TxType.adjustment),
        _tx('a2', DateTime(2026, 11, 2, 10), -200, type: TxType.adjustment, unitId: 'mpesa'),
      ];
      expect(PeriodStats.balanceAt(units, rows, DateTime(2026, 11, 3)), 150500);
    });

    test('a fee row lowers the balance by amount plus fee', () {
      final rows = [
        _tx('p', DateTime(2026, 11, 2, 9), -10000),
        _tx('f', DateTime(2026, 11, 2, 9), -50, parentId: 'p'),
      ];
      expect(PeriodStats.balanceAt(units, rows, DateTime(2026, 11, 3)), 139950);
    });

    test('only the given units count: their opening and their rows', () {
      final rows = [
        _tx('c', DateTime(2026, 11, 2, 9), -5000),
        _tx('b', DateTime(2026, 11, 2, 9), -7000, unitId: 'bank'),
      ];
      final after = DateTime(2026, 11, 3);
      expect(PeriodStats.balanceAt([units[1]], rows, after), 50000);
      expect(PeriodStats.balanceAt([units[0]], rows, after), 95000);
    });

    test('row order does not matter and the balance can go negative', () {
      final rows = [
        _tx('1', DateTime(2026, 11, 2, 9), -200000),
        _tx('2', DateTime(2026, 11, 2, 10), 1000),
        _tx('3', DateTime(2026, 11, 2, 11), -500),
      ];
      final after = DateTime(2026, 11, 3);
      expect(PeriodStats.balanceAt(units, rows, after), -49500);
      expect(PeriodStats.balanceAt(units, rows.reversed, after), -49500);
    });

    test('instants compare as instants, so UTC rows and local instants agree (#109)', () {
      final rowAt = DateTime.utc(2026, 11, 2, 12);
      final rows = [_tx('u', rowAt, -100)];
      expect(PeriodStats.balanceAt(units, rows, rowAt.toLocal()), 150000);
      expect(
        PeriodStats.balanceAt(units, rows, rowAt.toLocal().add(const Duration(milliseconds: 1))),
        149900,
      );
      expect(PeriodStats.balanceAt(units, rows, rowAt), 150000);
    });

    test('local midnight: 23:59 the day before is in, 00:00 is out', () {
      final rows = [
        _tx('1', DateTime(2026, 11, 2, 23, 59), -100),
        _tx('2', DateTime(2026, 11, 3, 0, 0), -200),
      ];
      expect(PeriodStats.balanceAt(units, rows, DateTime(2026, 11, 3)), 149900);
    });
  });

  // -------------------------------------------------------------------------
  group('PeriodStats balances', () {
    test('ending = starting + net + adjustments; moved nets out across all units', () {
      final all = [
        _tx('a', DateTime(2026, 11, 2, 9), -20000),
        _tx('g', DateTime(2026, 11, 3, 18), 5000, unitId: 'mpesa'),
        _tx('adj', DateTime(2026, 11, 3, 19), 700, type: TxType.adjustment),
        _tx('m1', DateTime(2026, 11, 2, 12), -3000, type: TxType.moved),
        _tx('m2', DateTime(2026, 11, 2, 12), 3000, type: TxType.moved, unitId: 'mpesa'),
      ];
      final s = PeriodStats.build(
        all: all,
        units: units,
        selection: PeriodSelection.day(mon).addDay(tue),
      );
      expect(s.startingMinor, 150000);
      expect(s.spentMinor, 20000);
      expect(s.gotMinor, 5000);
      expect(s.netMinor, -15000);
      expect(s.endingMinor, 150000 - 20000 + 5000 + 700);
      expect(s.transactionCount, 2); // spent + got only
      expect(s.transactions.length, 5); // every confirmed row, all types
    });

    test('one unit on its own: a moved-out leg lowers ending but not spending', () {
      final all = [
        _tx('m1', DateTime(2026, 11, 2, 12), -3000, type: TxType.moved),
        _tx('m2', DateTime(2026, 11, 2, 12), 3000, type: TxType.moved, unitId: 'mpesa'),
      ];
      final s = PeriodStats.build(
        all: all,
        units: [units[0]],
        selection: PeriodSelection.day(mon),
        include: (t) => t.unitId == 'cash',
      );
      expect(s.spentMinor, 0);
      expect(s.startingMinor, 100000);
      expect(s.endingMinor, 97000);
    });

    test('a month ends where the next begins; edge rows land on the right side', () {
      final all = [
        _tx('a', DateTime(2026, 10, 31, 23, 59), -100),
        _tx('b', DateTime(2026, 11, 1, 0, 0), -200),
        _tx('c', DateTime(2026, 11, 30, 23, 59), -400),
        _tx('d', DateTime(2026, 12, 1, 0, 0), -800),
      ];
      PeriodStats st(PeriodSelection s) =>
          PeriodStats.build(all: all, units: units, selection: s);
      final oct = st(_month(2026, 10));
      final nov = st(_month(2026, 11));
      final dec = st(_month(2026, 12));

      expect(oct.spentMinor, 100);
      expect(nov.spentMinor, 600);
      expect(oct.endingMinor, 149900);
      expect(nov.startingMinor, oct.endingMinor);
      expect(nov.endingMinor, 149300);
      expect(dec.startingMinor, nov.endingMinor);
    });

    test('a whole year: Dec 31 23:59 is in, Jan 1 00:00 is out, and vice versa at the start', () {
      final all = [
        _tx('p', DateTime(2025, 12, 31, 23, 59), -25),
        _tx('a', DateTime(2026, 1, 1, 0, 0), -50),
        _tx('b', DateTime(2026, 12, 31, 23, 59), -100),
        _tx('n', DateTime(2027, 1, 1, 0, 0), -200),
      ];
      final s = PeriodStats.build(
        all: all,
        units: units,
        selection: PeriodSelection.span(DateSpan.year(2026)),
      );
      expect(s.spentMinor, 150);
      expect(s.startingMinor, 149975);
      expect(s.endingMinor, 149825);
      expect(s.selection.spans, [DateSpan.year(2026)]);
    });

    test('Jan + Mar with February between: totals skip Feb, ending includes it', () {
      final all = [
        _tx('1', DateTime(2026, 1, 15, 9), -1000),
        _tx('2', DateTime(2026, 2, 10, 9), -5000),
        _tx('3', DateTime(2026, 3, 20, 9), -2000),
      ];
      final sel = _month(2026, 1).addSpan(DateSpan.month(DateTime(2026, 3, 1)));
      final s = PeriodStats.build(all: all, units: units, selection: sel);
      expect(sel.spans.length, 2);
      expect(s.selection.hasGaps, isTrue);
      expect(s.spentMinor, 3000);
      expect(s.startingMinor, 150000);
      expect(s.endingMinor, 142000);
    });
  });

  // -------------------------------------------------------------------------
  group('PeriodSelection add / remove', () {
    test('adding the same day twice, at different times, is one day', () {
      final s = PeriodSelection.day(DateTime(2026, 11, 2, 8))
          .addDay(DateTime(2026, 11, 2, 22))
          .addDay(mon);
      expect(s.dayCount, 1);
    });

    test('removing a day that is not selected changes nothing', () {
      final s = PeriodSelection.day(mon);
      expect(s.removeDay(sun), s);
      expect(PeriodSelection.empty.removeDay(mon), PeriodSelection.empty);
    });

    test('removeDay ignores time of day', () {
      final s = PeriodSelection.day(mon).addDay(tue);
      expect(s.removeDay(DateTime(2026, 11, 2, 23, 59)).containsDay(mon), isFalse);
    });

    test('toggleDay twice gets back to where it started', () {
      final s = PeriodSelection.day(mon);
      expect(s.toggleDay(tue).toggleDay(tue), s);
      expect(s.toggleDay(mon), PeriodSelection.empty);
    });

    test('selections are immutable: every change is a new value', () {
      final base = PeriodSelection.day(mon);
      final added = base.addDay(tue);
      final removed = added.removeDay(mon);
      expect(base.dayCount, 1);
      expect(added.dayCount, 2);
      expect(removed.dayCount, 1);
      expect(base.containsDay(tue), isFalse);
    });

    test('spans come out oldest first whatever the order they were added in', () {
      final s = PeriodSelection.day(DateTime(2027, 1, 2))
          .addDay(DateTime(2026, 12, 30))
          .addDay(DateTime(2026, 12, 31));
      expect(s.spans, [
        DateSpan(DateTime(2026, 12, 30), DateTime(2027, 1, 1)),
        DateSpan(DateTime(2027, 1, 2), DateTime(2027, 1, 3)),
      ]);
      expect(s.start, DateTime(2026, 12, 30));
      expect(s.end, DateTime(2027, 1, 3));
    });

    test('removing the middle day of a week splits it into two spans', () {
      final week = PeriodSelection.span(DateSpan.week(mon));
      final s = week.removeDay(DateTime(2026, 11, 5));
      expect(s.spans, [
        DateSpan(mon, DateTime(2026, 11, 5)),
        DateSpan(DateTime(2026, 11, 6), DateTime(2026, 11, 9)),
      ]);
      expect(s.hasGaps, isTrue);
      expect(s.start, mon);
      expect(s.end, DateTime(2026, 11, 9));
    });

    test('removing the first or last day just shortens the span', () {
      final week = PeriodSelection.span(DateSpan.week(mon));
      expect(week.removeDay(mon).spans, [DateSpan(tue, DateTime(2026, 11, 9))]);
      expect(week.removeDay(sun).spans, [DateSpan(mon, sun)]);
    });

    test('removeSpan takes a week out of a month, leaving two runs', () {
      final nov = PeriodSelection.span(DateSpan.month(DateTime(2026, 11, 1)));
      final s = nov.removeSpan(DateSpan.week(DateTime(2026, 11, 9)));
      expect(s.dayCount, 23);
      expect(s.spans, [
        DateSpan(DateTime(2026, 11, 1), DateTime(2026, 11, 9)),
        DateSpan(DateTime(2026, 11, 16), DateTime(2026, 12, 1)),
      ]);
    });

    test('removing a span that overlaps only partly removes only the overlap', () {
      final s = PeriodSelection.span(DateSpan(mon, DateTime(2026, 11, 5)))
          .removeSpan(DateSpan(tue, DateTime(2026, 11, 20)));
      expect(s.spans, [DateSpan(mon, tue)]);
    });

    test('empty and backwards spans add nothing, remove nothing, and are never "contained"', () {
      final empty = DateSpan(mon, mon);
      final backwards = DateSpan(tue, mon);
      final s = PeriodSelection.day(mon);
      expect(s.addSpan(empty), s);
      expect(s.addSpan(backwards), s);
      expect(s.removeSpan(empty), s);
      expect(s.containsSpan(empty), isFalse);
      expect(s.containsSpan(backwards), isFalse);
      expect(PeriodSelection.span(backwards).isEmpty, isTrue);
    });

    test('toggleSpan on a partly selected week fills it first, then clears it', () {
      final week = DateSpan.week(mon);
      final partial = PeriodSelection.day(mon);
      final full = partial.toggleSpan(week);
      expect(full.dayCount, 7);
      expect(full.toggleSpan(week).isEmpty, isTrue);
    });

    test('empty selection: no start, no end, no gaps, no spans', () {
      expect(PeriodSelection.empty.start, isNull);
      expect(PeriodSelection.empty.end, isNull);
      expect(PeriodSelection.empty.hasGaps, isFalse);
      expect(PeriodSelection.empty.spans, isEmpty);
    });

    test('equal selections hash the same', () {
      final a = PeriodSelection.day(mon).addDay(tue);
      final b = PeriodSelection.day(tue).addDay(mon);
      expect(a.hashCode, b.hashCode);
      expect({a, b}.length, 1);
    });
  });

  // -------------------------------------------------------------------------
  group('DateSpan and month / year spans', () {
    test('contains is half-open on [from, to)', () {
      final s = DateSpan(mon, tue);
      expect(s.contains(mon), isTrue);
      expect(s.contains(DateTime(2026, 11, 2, 23, 59, 59)), isTrue);
      expect(s.contains(tue), isFalse);
      expect(s.contains(DateTime(2026, 11, 1, 23, 59)), isFalse);
    });

    test('equal spans are equal and hash the same', () {
      expect(DateSpan(mon, tue), DateSpan(DateTime(2026, 11, 2), DateTime(2026, 11, 3)));
      expect(DateSpan(mon, tue).hashCode, DateSpan(mon, tue).hashCode);
      expect(DateSpan(mon, tue), isNot(DateSpan(mon, sun)));
    });

    test('every month has the right number of days in 2026 and 2028', () {
      const days2026 = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
      for (var m = 1; m <= 12; m++) {
        expect(_month(2026, m).dayCount, days2026[m - 1], reason: 'month $m, 2026');
      }
      expect(_month(2028, 2).dayCount, 29);
    });

    test('December runs into January 1 of the next year', () {
      final dec = DateSpan.month(DateTime(2026, 12, 31));
      expect(dec.from, DateTime(2026, 12, 1));
      expect(dec.to, DateTime(2027, 1, 1));
    });

    test('twelve months added together are exactly the year', () {
      var s = PeriodSelection.empty;
      for (var m = 1; m <= 12; m++) {
        s = s.addSpan(DateSpan.month(DateTime(2026, m, 1)));
      }
      expect(s.spans, [DateSpan.year(2026)]);
      expect(s, PeriodSelection.span(DateSpan.year(2026)));
      expect(s.dayCount, 365);
    });

    test('the year minus February is two runs', () {
      final s = PeriodSelection.span(DateSpan.year(2026))
          .removeSpan(DateSpan.month(DateTime(2026, 2, 1)));
      expect(s.dayCount, 365 - 28);
      expect(s.spans, [
        DateSpan(DateTime(2026, 1, 1), DateTime(2026, 2, 1)),
        DateSpan(DateTime(2026, 3, 1), DateTime(2027, 1, 1)),
      ]);
    });

    test('a week over a month edge and a week over a year edge', () {
      // Sun 1 Nov 2026 belongs to the week of Mon 26 Oct.
      final a = DateSpan.week(DateTime(2026, 11, 1));
      expect(a, DateSpan(DateTime(2026, 10, 26), DateTime(2026, 11, 2)));

      // Thu 31 Dec 2026: Mon 28 Dec .. Sun 3 Jan.
      final b = PeriodSelection.span(DateSpan.week(DateTime(2026, 12, 31)));
      expect(b.dayCount, 7);
      expect(b.start, DateTime(2026, 12, 28));
      expect(b.end, DateTime(2027, 1, 4));
      expect(b.containsDay(DateTime(2027, 1, 3)), isTrue);
    });
  });

  // -------------------------------------------------------------------------
  group('Local-day and DST edges (#108/#109)', () {
    // US 2026: clocks go forward Sun 8 Mar (23-hour day) and back Sun 1 Nov
    // (25-hour day). Dates are built with the calendar constructor, so none
    // of this depends on a fixed 24-hour step.
    test('dayOf is a local midnight, never UTC, and ignores the time of day', () {
      final d = PeriodSelection.dayOf(DateTime(2026, 3, 8, 23, 59, 59, 999));
      expect(d, DateTime(2026, 3, 8));
      expect(d.isUtc, isFalse);
    });

    test('dayOf of a UTC instant is the local calendar day of that instant', () {
      // Built from local wall-clock time, then handed over as UTC. Holds in
      // any zone: 00:30 local is the evening before in UTC east of Greenwich.
      final utc = DateTime(2026, 11, 2, 0, 30).toUtc();
      expect(PeriodSelection.dayOf(utc), DateTime(2026, 11, 2));
      final late = DateTime(2026, 11, 2, 23, 59).toUtc();
      expect(PeriodSelection.dayOf(late), DateTime(2026, 11, 2));
    });

    test('a selection made from a UTC value matches the same instant in local', () {
      final utc = DateTime.utc(2026, 11, 2, 22, 30);
      expect(PeriodSelection.day(utc), PeriodSelection.day(utc.toLocal()));
      expect(PeriodSelection.day(utc).contains(utc.toLocal()), isTrue);
      expect(PeriodSelection.day(utc.toLocal()).contains(utc), isTrue);
    });

    test('UTC rows near local midnight go to their local day', () {
      final all = [
        _tx('in1', DateTime(2026, 11, 2, 0, 0).toUtc(), -100),
        _tx('in2', DateTime(2026, 11, 2, 23, 59).toUtc(), -200),
        _tx('out', DateTime(2026, 11, 3, 0, 0).toUtc(), -400),
      ];
      final s = PeriodStats.build(
        all: all,
        units: units,
        selection: PeriodSelection.day(mon),
      );
      expect(s.spentMinor, 300);
      expect(s.endingMinor, 150000 - 300); // 'out' is exactly at Tue 00:00, not yet counted
      expect(s.startingMinor, 150000);
    });

    test('fall-back day (25 hours): its last hour stays in the day', () {
      final all = [
        _tx('late', DateTime(2026, 11, 1, 23, 30), -500),
        _tx('next', DateTime(2026, 11, 2, 0, 30), -900),
      ];
      final s = PeriodStats.build(
        all: all,
        units: units,
        selection: PeriodSelection.day(DateTime(2026, 11, 1)),
      );
      expect(s.spentMinor, 500);
      expect(s.endingMinor, 150000 - 500);
    });

    test('spring-forward day (23 hours) does not leak into the next day', () {
      final all = [
        _tx('late', DateTime(2026, 3, 8, 23, 30), -500),
        _tx('next', DateTime(2026, 3, 9, 0, 30), -900),
      ];
      final s = PeriodStats.build(
        all: all,
        units: units,
        selection: PeriodSelection.day(DateTime(2026, 3, 8)),
      );
      expect(s.spentMinor, 500);
      expect(PeriodStats.balanceAt(units, all, DateTime(2026, 3, 9)), 149500);
    });

    test('consecutive days across a DST change merge into one run', () {
      final spring = PeriodSelection.day(DateTime(2026, 3, 8)).addDay(DateTime(2026, 3, 9));
      expect(spring.spans, [DateSpan(DateTime(2026, 3, 8), DateTime(2026, 3, 10))]);

      final fall = PeriodSelection.day(DateTime(2026, 11, 1)).addDay(DateTime(2026, 11, 2));
      expect(fall.spans, [DateSpan(DateTime(2026, 11, 1), DateTime(2026, 11, 3))]);
      expect(fall.hasGaps, isFalse);
    });

    test('months holding a DST change have their full calendar length', () {
      expect(_month(2026, 3).dayCount, 31);
      expect(_month(2026, 3).spans.single.to, DateTime(2026, 4, 1));
      expect(_month(2026, 11).dayCount, 30);
      expect(_month(2026, 11).spans.single.to, DateTime(2026, 12, 1));
      // Southern hemisphere changes (Auckland, Sydney) fall in April and
      // September/October.
      expect(_month(2026, 4).dayCount, 30);
      expect(_month(2026, 9).dayCount, 30);
      expect(_month(2026, 10).dayCount, 31);
    });

    test('weeks holding a DST change are still seven days, Monday to Monday', () {
      final spring = PeriodSelection.span(DateSpan.week(DateTime(2026, 3, 8)));
      expect(spring.dayCount, 7);
      expect(spring.start, DateTime(2026, 3, 2));
      expect(spring.end, DateTime(2026, 3, 9));

      final fall = PeriodSelection.span(DateSpan.week(DateTime(2026, 11, 1)));
      expect(fall.dayCount, 7);
      expect(fall.start, DateTime(2026, 10, 26));
      expect(fall.end, DateTime(2026, 11, 2));
    });

    test('no day of 2026 is skipped or doubled by DST', () {
      final year = PeriodSelection.span(DateSpan.year(2026));
      expect(year.dayCount, 365);
      expect(year.spans.length, 1);
      for (var i = 0; i < 365; i++) {
        expect(
          year.containsDay(DateTime(2026, 1, 1 + i)),
          isTrue,
          reason: 'day ${i + 1} of 2026',
        );
      }
      expect(year.containsDay(DateTime(2025, 12, 31)), isFalse);
      expect(year.containsDay(DateTime(2027, 1, 1)), isFalse);
    });

    test('removing the DST day itself splits the month around it', () {
      final s = _month(2026, 3).removeDay(DateTime(2026, 3, 8));
      expect(s.dayCount, 30);
      expect(s.spans, [
        DateSpan(DateTime(2026, 3, 1), DateTime(2026, 3, 8)),
        DateSpan(DateTime(2026, 3, 9), DateTime(2026, 4, 1)),
      ]);
    });
  });

  // -------------------------------------------------------------------------
  group('Comparison deltas end to end', () {
    // This week Mon 2 - Sun 8 Nov; last week Mon 26 Oct - Sun 1 Nov.
    final thisWeek = PeriodSelection.span(DateSpan.week(mon));
    final lastWeek = PeriodSelection.span(DateSpan.week(DateTime(2026, 10, 26)));
    final cmpUnits = [_unit('cash', 0), _unit('mpesa', 0)];

    final all = [
      _tx('a', DateTime(2026, 11, 2, 9), -30000, cat: 'food'),
      _tx('fee', DateTime(2026, 11, 2, 9), -150, parentId: 'a'),
      _tx('b', DateTime(2026, 11, 3, 9), -10000, cat: 'transport'),
      _tx('c', DateTime(2026, 11, 4, 9), -20000, cat: 'food', unitId: 'mpesa'),
      _tx('mv1', DateTime(2026, 11, 5, 9), -99999, type: TxType.moved),
      _tx('mv2', DateTime(2026, 11, 5, 9), 99999, type: TxType.moved, unitId: 'mpesa'),
      _tx('pend', DateTime(2026, 11, 6, 9), -88888, status: TxStatus.pending),
      _tx('inc', DateTime(2026, 11, 7, 9), 50000),
      _tx('d', DateTime(2026, 10, 27, 9), -20000, cat: 'food'),
      _tx('e', DateTime(2026, 10, 28, 9), -5000),
    ];

    PeriodStats stats(PeriodSelection s) =>
        PeriodStats.build(all: all, units: cmpUnits, selection: s);

    CompareTotals totals(
      CompareMode mode,
      PeriodSelection left,
      PeriodSelection right, {
      String? leftId,
      String? rightId,
    }) => CompareTotals(
      leftMinor: compareSideTotal(stats(left), mode, leftId),
      rightMinor: compareSideTotal(stats(right), mode, rightId),
    );

    test('period mode: moved, pending and income stay out; the fee is in', () {
      expect(compareSideTotal(stats(thisWeek), CompareMode.period, null), 60150);
      expect(compareSideTotal(stats(lastWeek), CompareMode.period, null), 25000);
    });

    test('week over week: difference, percent, bars and wording', () {
      final t = totals(CompareMode.period, lastWeek, thisWeek);
      expect(t.differenceMinor, 35150);
      expect(t.percentChange, 141); // 140.6 rounds up
      expect(t.detail(), 'B is 141% more than A');
      expect(t.headline('KES'), '${friendlyMoney(35150, 'KES')} more');
      expect(t.rightFraction, 1.0);
      expect(t.leftFraction, closeTo(25000 / 60150, 1e-9));
      expect(t.isSame, isFalse);
    });

    test('swapping the sides flips the sign and the wording', () {
      final t = totals(CompareMode.period, thisWeek, lastWeek);
      expect(t.differenceMinor, -35150);
      expect(t.percentChange, -58); // 58.4 rounds to 58
      expect(t.detail(), 'B is 58% less than A');
      expect(t.headline('KES'), '${friendlyMoney(35150, 'KES')} less');
      expect(t.leftFraction, 1.0);
    });

    test('category mode: the fee has no category, so it is not in food', () {
      final t = totals(
        CompareMode.category,
        lastWeek,
        thisWeek,
        leftId: 'food',
        rightId: 'food',
      );
      expect(t.leftMinor, 20000);
      expect(t.rightMinor, 50000);
      expect(t.differenceMinor, 30000);
      expect(t.percentChange, 150);
    });

    test('category mode: nothing last week means a difference but no percent', () {
      final t = totals(
        CompareMode.category,
        lastWeek,
        thisWeek,
        leftId: 'transport',
        rightId: 'transport',
      );
      expect(t.leftMinor, 0);
      expect(t.rightMinor, 10000);
      expect(t.percentChange, isNull);
      expect(t.detail(), isNull);
      expect(t.headline('KES'), '${friendlyMoney(10000, 'KES')} more');
    });

    test('unit mode: the fee follows its row into the unit total', () {
      final t = totals(
        CompareMode.unit,
        lastWeek,
        thisWeek,
        leftId: 'cash',
        rightId: 'cash',
      );
      expect(t.leftMinor, 25000);
      expect(t.rightMinor, 40150);
    });

    test('a category on this week against a different one last week', () {
      final t = totals(
        CompareMode.category,
        lastWeek,
        thisWeek,
        leftId: 'food',
        rightId: 'transport',
      );
      expect(t.differenceMinor, 10000 - 20000);
      expect(t.percentChange, -50);
    });

    test('a gap in a side leaves the gap days out of its total', () {
      final gapped = PeriodSelection.day(mon).addDay(sun); // Mon + Sun only
      expect(compareSideTotal(stats(gapped), CompareMode.period, null), 30150);
    });

    test('Oct vs Nov via previousStretch: month edge rows go the right way', () {
      final rows = [
        _tx('o', DateTime(2026, 10, 31, 23, 59), -1000),
        _tx('n', DateTime(2026, 11, 1, 0, 0), -3000),
      ];
      final nov = _month(2026, 11);
      PeriodStats st(PeriodSelection s) =>
          PeriodStats.build(all: rows, units: cmpUnits, selection: s);
      final t = CompareTotals(
        leftMinor: st(previousStretch(nov)).spentMinor,
        rightMinor: st(nov).spentMinor,
      );
      expect(t.leftMinor, 1000);
      expect(t.rightMinor, 3000);
      expect(t.differenceMinor, 2000);
      expect(t.percentChange, 200);
    });
  });

  // -------------------------------------------------------------------------
  group('CompareTotals rounding and edges', () {
    test('halves round away from zero, in both directions', () {
      expect(const CompareTotals(leftMinor: 200, rightMinor: 205).percentChange, 3);
      expect(const CompareTotals(leftMinor: 200, rightMinor: 195).percentChange, -3);
    });

    test('thirds round to the nearest whole percent', () {
      expect(const CompareTotals(leftMinor: 3, rightMinor: 5).percentChange, 67);
      expect(const CompareTotals(leftMinor: 3, rightMinor: 1).percentChange, -67);
    });

    test('a change under half a percent still reads "more" but has no percent line', () {
      const t = CompareTotals(leftMinor: 1000, rightMinor: 1004);
      expect(t.percentChange, 0);
      expect(t.isSame, isFalse);
      expect(t.detail(), isNull);
      expect(t.headline('KES'), endsWith('more'));
    });

    test('spending nothing on the right is 100% less, with an empty bar', () {
      const t = CompareTotals(leftMinor: 500, rightMinor: 0);
      expect(t.percentChange, -100);
      expect(t.detail(), 'B is 100% less than A');
      expect(t.leftFraction, 1.0);
      expect(t.rightFraction, 0.0);
      expect(t.hasAny, isTrue);
    });

    test('a doubled amount is 100% more; custom labels are used', () {
      const t = CompareTotals(leftMinor: 500, rightMinor: 1000);
      expect(t.percentChange, 100);
      expect(t.detail(left: 'Oct', right: 'Nov'), 'Nov is 100% more than Oct');
    });

    test('a left that is zero or negative never gives a percent', () {
      expect(const CompareTotals(leftMinor: 0, rightMinor: 10).percentChange, isNull);
      expect(const CompareTotals(leftMinor: -5, rightMinor: 10).percentChange, isNull);
    });
  });

  // -------------------------------------------------------------------------
  group('previousStretch edges', () {
    test('a whole year gives the year before', () {
      final y26 = PeriodSelection.span(DateSpan.year(2026));
      expect(previousStretch(y26), PeriodSelection.span(DateSpan.year(2025)));
    });

    test('a leap year gives the 366 days straight before it', () {
      final y28 = PeriodSelection.span(DateSpan.year(2028));
      final before = previousStretch(y28);
      expect(before.dayCount, 366);
      expect(before.spans.single.to, DateTime(2028, 1, 1));
    });

    test('one day gives the day before, across a month and a year edge', () {
      expect(
        previousStretch(PeriodSelection.day(DateTime(2026, 11, 1))),
        PeriodSelection.day(DateTime(2026, 10, 31)),
      );
      expect(
        previousStretch(PeriodSelection.day(DateTime(2027, 1, 1))),
        PeriodSelection.day(DateTime(2026, 12, 31)),
      );
    });

    test('seven days that are not Monday to Sunday are shifted by seven days', () {
      // Wed 4 Nov .. Tue 10 Nov -> Wed 28 Oct .. Tue 3 Nov.
      final run = PeriodSelection.span(
        DateSpan(DateTime(2026, 11, 4), DateTime(2026, 11, 11)),
      );
      expect(
        previousStretch(run),
        PeriodSelection.span(DateSpan(DateTime(2026, 10, 28), DateTime(2026, 11, 4))),
      );
    });

    test('a long month is compared with the short month before it', () {
      final mar = _month(2026, 3);
      final feb = previousStretch(mar);
      expect(feb, _month(2026, 2));
      expect(feb.dayCount, 28);
    });

    test('the week after a DST change gets the week that held it, still seven days', () {
      // US spring forward is Sun 8 Mar 2026.
      final after = PeriodSelection.span(DateSpan.week(DateTime(2026, 3, 9)));
      final before = previousStretch(after);
      expect(before, PeriodSelection.span(DateSpan.week(DateTime(2026, 3, 2))));
      expect(before.dayCount, 7);
      expect(before.end, DateTime(2026, 3, 9));
    });

    test('the week after a fall-back change gets the week that held it', () {
      // US fall back is Sun 1 Nov 2026.
      final after = PeriodSelection.span(DateSpan.week(mon));
      final before = previousStretch(after);
      expect(before.start, DateTime(2026, 10, 26));
      expect(before.end, DateTime(2026, 11, 2));
      expect(before.dayCount, 7);
    });
  });
}
