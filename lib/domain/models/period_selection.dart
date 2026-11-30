import 'package:fuata/domain/models/transaction.dart';
import 'package:fuata/domain/models/unit.dart';

import '../logic/ledger.dart';
import '../logic/summary.dart';

/// Issue #159. Pure Dart.
///
/// A half-open run of whole local days: [from, to).
class DateSpan {
  final DateTime from;
  final DateTime to;
  const DateSpan(this.from, this.to);

  /// Monday-start week containing [day] (same rule as [Ledger.weekRange]).
  factory DateSpan.week(DateTime day) {
    final (f, t) = Ledger.weekRange(day);
    return DateSpan(f, t);
  }

  /// Calendar month containing [day].
  factory DateSpan.month(DateTime day) {
    final (f, t) = Ledger.monthRange(day);
    return DateSpan(f, t);
  }

  /// Whole calendar year.
  factory DateSpan.year(int year) =>
      DateSpan(DateTime(year, 1, 1), DateTime(year + 1, 1, 1));

  bool contains(DateTime t) => !t.isBefore(from) && t.isBefore(to);

  @override
  bool operator ==(Object other) => other is DateSpan && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => 'DateSpan($from, $to)';
}

/// The days the person has picked on the calendar. Immutable: every
/// change returns a new selection, so "Monday, add Sunday, add Tuesday,
/// remove Monday" is four calls. Days are local calendar days (#108/#109).
class PeriodSelection {
  final Set<DateTime> _days;
  const PeriodSelection._(this._days);

  static const PeriodSelection empty = PeriodSelection._({});

  /// Midnight, local, of the day [t] falls on.
  static DateTime dayOf(DateTime t) {
    final l = t.toLocal();
    return DateTime(l.year, l.month, l.day);
  }

  factory PeriodSelection.day(DateTime d) => empty.addDay(d);

  factory PeriodSelection.span(DateSpan s) => empty.addSpan(s);

  bool get isEmpty => _days.isEmpty;
  bool get isNotEmpty => _days.isNotEmpty;
  int get dayCount => _days.length;

  bool containsDay(DateTime d) => _days.contains(dayOf(d));

  /// True when [t] falls on a selected day.
  bool contains(DateTime t) => _days.contains(dayOf(t));

  PeriodSelection _with(Set<DateTime> days) =>
      PeriodSelection._(Set.unmodifiable(days));

  PeriodSelection addDay(DateTime d) => _with({..._days, dayOf(d)});

  PeriodSelection removeDay(DateTime d) =>
      _with({..._days}..remove(dayOf(d)));

  PeriodSelection toggleDay(DateTime d) =>
      containsDay(d) ? removeDay(d) : addDay(d);

  static Iterable<DateTime> _daysIn(DateSpan s) sync* {
    final end = dayOf(s.to);
    var d = dayOf(s.from);
    while (d.isBefore(end)) {
      yield d;
      // Calendar arithmetic, not +24h: DST days are 23 or 25 hours.
      d = DateTime(d.year, d.month, d.day + 1);
    }
  }

  PeriodSelection addSpan(DateSpan s) => _with({..._days, ..._daysIn(s)});

  PeriodSelection removeSpan(DateSpan s) =>
      _with({..._days}..removeAll(_daysIn(s).toList()));

  /// True when every day of [s] is selected (drives the add/remove toggle
  /// on a week, month or year shortcut).
  bool containsSpan(DateSpan s) {
    final days = _daysIn(s).toList();
    return days.isNotEmpty && days.every(_days.contains);
  }

  PeriodSelection toggleSpan(DateSpan s) =>
      containsSpan(s) ? removeSpan(s) : addSpan(s);

  /// Selected days merged into contiguous [from, to) runs, oldest first.
  List<DateSpan> get spans {
    final sorted = _days.toList()..sort();
    final out = <DateSpan>[];
    DateTime? runStart;
    DateTime? prev;
    for (final d in sorted) {
      if (prev == null) {
        runStart = d;
      } else if (d != DateTime(prev.year, prev.month, prev.day + 1)) {
        out.add(DateSpan(runStart!, DateTime(prev.year, prev.month, prev.day + 1)));
        runStart = d;
      }
      prev = d;
    }
    if (prev != null) {
      out.add(DateSpan(runStart!, DateTime(prev.year, prev.month, prev.day + 1)));
    }
    return out;
  }

  /// More than one run, so "amount after" is not simply start + net.
  bool get hasGaps => spans.length > 1;

  DateTime? get start => spans.isEmpty ? null : spans.first.from;
  DateTime? get end => spans.isEmpty ? null : spans.last.to;

  @override
  bool operator ==(Object other) =>
      other is PeriodSelection &&
          other._days.length == _days.length &&
          other._days.containsAll(_days);

  @override
  int get hashCode => Object.hashAllUnordered(_days);
}

/// Totals for one [PeriodSelection]. Spending/income rules are the same
/// as [PeriodSummary]: confirmed `spent`/`got` only, `moved` and
/// `adjustment` never count, fee rows belong to their parent.
class PeriodStats {
  final PeriodSelection selection;

  /// Money across the given units at the start of the first selected day.
  final int startingMinor;

  /// Money across the given units at the end of the last selected day.
  /// With gaps in the selection this includes what happened in the gaps.
  final int endingMinor;

  final int spentMinor;
  final int gotMinor;
  final int transactionCount;

  final List<CategoryTotal> spentByCategory;
  final List<UnitTotal> spentByUnit;
  final List<RankedTotal> spentTo;
  final List<RankedTotal> gotFrom;

  /// Spending with no counterparty.
  final int unnamedSpentMinor;

  /// Spending with no category.
  final int uncategorisedSpentMinor;

  /// Every confirmed transaction on a selected day (all types), newest first.
  final List<MoneyTransaction> transactions;

  const PeriodStats({
    required this.selection,
    required this.startingMinor,
    required this.endingMinor,
    required this.spentMinor,
    required this.gotMinor,
    required this.transactionCount,
    required this.spentByCategory,
    required this.spentByUnit,
    required this.spentTo,
    required this.gotFrom,
    required this.unnamedSpentMinor,
    required this.uncategorisedSpentMinor,
    required this.transactions,
  });

  int get netMinor => gotMinor - spentMinor;
  bool get hasActivity => transactionCount > 0;

  /// Confirmed balance across [units] just before [instant]: opening
  /// balances plus every confirmed signed amount strictly before it.
  /// Same derivation as [Ledger.balanceOf] (ADR-004), never stored.
  static int balanceAt(
      Iterable<MoneyUnit> units,
      Iterable<MoneyTransaction> all,
      DateTime instant,
      ) {
    final ids = {for (final u in units) u.id};
    var total = 0;
    for (final u in units) {
      total += u.openingBalanceMinor;
    }
    for (final t in all) {
      if (!t.isConfirmed || !ids.contains(t.unitId)) continue;
      if (t.occurredAt.isBefore(instant)) total += t.amountMinor;
    }
    return total;
  }

  static PeriodStats build({
    required Iterable<MoneyTransaction> all,
    required Iterable<MoneyUnit> units,
    required PeriodSelection selection,
    bool Function(MoneyTransaction)? include,
  }) {
    final list = all.where((t) => include?.call(t) ?? true).toList();
    final spans = selection.spans;

    final byId = {for (final t in list) t.id: t};
    final spentTo = <String, _Acc>{};
    final gotFrom = <String, _Acc>{};
    final unitSpent = <String, int>{};
    final categorySpent = <String, int>{};
    final inside = <MoneyTransaction>[];
    var spent = 0, got = 0, unnamed = 0, uncategorised = 0, count = 0;

    for (final t in list) {
      if (!t.isConfirmed || !selection.contains(t.occurredAt)) continue;
      inside.add(t);
      if (!t.countsAsSpending && !t.countsAsIncome) continue;

      final isFee = t.parentId != null;
      if (!isFee) count++;
      final name = _nameOf(t, byId);

      if (t.countsAsSpending) {
        final amount = -t.amountMinor;
        spent += amount;
        unitSpent[t.unitId] = (unitSpent[t.unitId] ?? 0) + amount;
        if (name == null) {
          unnamed += amount;
        } else {
          spentTo
              .putIfAbsent(name.toLowerCase(), () => _Acc(name))
              .add(amount, isFee);
        }
        final cat = t.categoryId;
        if (cat == null) {
          uncategorised += amount;
        } else {
          categorySpent[cat] = (categorySpent[cat] ?? 0) + amount;
        }
      } else {
        got += t.amountMinor;
        if (name != null) {
          gotFrom
              .putIfAbsent(name.toLowerCase(), () => _Acc(name))
              .add(t.amountMinor, isFee);
        }
      }
    }

    inside.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

    return PeriodStats(
      selection: selection,
      startingMinor:
      spans.isEmpty ? 0 : balanceAt(units, list, spans.first.from),
      endingMinor: spans.isEmpty ? 0 : balanceAt(units, list, spans.last.to),
      spentMinor: spent,
      gotMinor: got,
      transactionCount: count,
      spentByCategory: [
        for (final e in categorySpent.entries)
          CategoryTotal(categoryId: e.key, minor: e.value),
      ]..sort((a, b) {
        final c = b.minor.compareTo(a.minor);
        return c != 0 ? c : a.categoryId.compareTo(b.categoryId);
      }),
      spentByUnit: [
        for (final e in unitSpent.entries)
          UnitTotal(unitId: e.key, minor: e.value),
      ]..sort((a, b) {
        final c = b.minor.compareTo(a.minor);
        return c != 0 ? c : a.unitId.compareTo(b.unitId);
      }),
      spentTo: _ranked(spentTo),
      gotFrom: _ranked(gotFrom),
      unnamedSpentMinor: unnamed,
      uncategorisedSpentMinor: uncategorised,
      transactions: inside,
    );
  }

  static String? _nameOf(MoneyTransaction t, Map<String, MoneyTransaction> byId) {
    final own = t.counterparty?.trim();
    if (own != null && own.isNotEmpty) return own;
    final parent = byId[t.parentId]?.counterparty?.trim();
    return (parent != null && parent.isNotEmpty) ? parent : null;
  }

  static List<RankedTotal> _ranked(Map<String, _Acc> accs) {
    final out = [
      for (final a in accs.values)
        RankedTotal(label: a.label, minor: a.minor, count: a.count),
    ];
    out.sort((a, b) {
      final c = b.minor.compareTo(a.minor);
      return c != 0 ? c : a.label.toLowerCase().compareTo(b.label.toLowerCase());
    });
    return out;
  }
}

class _Acc {
  final String label;
  int minor = 0;
  int count = 0;
  _Acc(this.label);
  void add(int amount, bool isFee) {
    minor += amount;
    if (!isFee) count++;
  }
}
