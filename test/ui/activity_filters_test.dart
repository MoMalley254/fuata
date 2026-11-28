import 'dart:ui';

import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:fuata/domain/logic/activity_filters.dart';
import 'package:fuata/domain/models/category.dart';
import 'package:fuata/domain/models/transaction.dart';
import 'package:fuata/domain/models/unit.dart';

void main() {
  final now = DateTime(2026, 11, 28, 12);

  final cash = MoneyUnit(
    id: 'u_cash',
    name: 'Cash',
    kind: UnitKind.cash,
    currencyCode: 'KES',
    iconEmoji: '💵',
    color: const Color(0xFF000000),
    openingBalanceMinor: 0,
    sortOrder: 0,
    createdAt: now,
  );
  final mpesa = MoneyUnit(
    id: 'u_mpesa',
    name: 'M-Pesa',
    kind: UnitKind.mobileMoney,
    currencyCode: 'KES',
    iconEmoji: '📱',
    color: const Color(0xFF000000),
    openingBalanceMinor: 0,
    sortOrder: 1,
    createdAt: now,
  );

  MoneyTransaction tx(
    String id, {
    String unit = 'u_cash',
    TxType type = TxType.spent,
    int minor = -100000,
    String? who,
    String? cat,
    String? note,
    String? code,
    DateTime? at,
    TxSource source = TxSource.manual,
  }) =>
      MoneyTransaction(
        id: id,
        unitId: unit,
        type: type,
        amountMinor: minor,
        counterparty: who,
        categoryId: cat,
        note: note,
        code: code,
        occurredAt: at ?? now,
        createdAt: now,
        source: source,
      );

  final ctx = ActivitySearchContext(
    unitById: {cash.id: cash, mpesa.id: mpesa},
    categoryById: {for (final c in defaultCategories) c.id: c},
  );

  final all = [
    tx('1', who: 'Naivas', cat: 'cat_food', minor: -125050, note: 'weekly shop'),
    tx('2', unit: 'u_mpesa', who: 'Kenya Power', cat: 'cat_bills', code: 'SK12ABC'),
    tx('3', type: TxType.got, minor: 500000, who: 'Salary', unit: 'u_mpesa'),
    tx('4', who: 'Matatu', cat: 'cat_transport', at: DateTime(2026, 10, 3, 8)),
  ];

  List<String> ids(ActivityFilters f) =>
      f.apply(all, ctx, now: now).map((t) => t.id).toList();

  group('search', () {
    test('matches counterparty, note, code, category, unit', () {
      expect(ids(const ActivityFilters(query: 'naivas')), ['1']);
      expect(ids(const ActivityFilters(query: 'weekly')), ['1']);
      expect(ids(const ActivityFilters(query: 'sk12')), ['2']);
      expect(ids(const ActivityFilters(query: 'bills')), ['2']);
      expect(ids(const ActivityFilters(query: 'm-pesa')), ['2', '3']);
    });

    test('all words must match', () {
      expect(ids(const ActivityFilters(query: 'm-pesa salary')), ['3']);
      expect(ids(const ActivityFilters(query: 'naivas salary')), isEmpty);
    });

    test('matches amounts with or without commas', () {
      expect(ids(const ActivityFilters(query: '1,250.50')), ['1']);
      expect(ids(const ActivityFilters(query: '1250.50')), ['1']);
      expect(ids(const ActivityFilters(query: '5000')), ['3']);
    });

    test('skips amounts when they are hidden', () {
      final hidden = ActivitySearchContext(
        unitById: ctx.unitById,
        categoryById: ctx.categoryById,
        amountsHidden: true,
      );
      const f = ActivityFilters(query: '5000');
      expect(f.apply(all, hidden, now: now), isEmpty);
    });

    test('matches month and weekday names', () {
      expect(ids(const ActivityFilters(query: 'october')), ['4']);
      expect(ids(const ActivityFilters(query: 'today')), ['1', '2', '3']);
    });

    test('matches uncategorised', () {
      expect(ids(const ActivityFilters(query: 'uncategorised')), ['3']);
    });
  });

  group('filters', () {
    test('type, unit and category narrow the list', () {
      expect(ids(const ActivityFilters(types: {TxType.got})), ['3']);
      expect(ids(const ActivityFilters(unitIds: {'u_mpesa'})), ['2', '3']);
      expect(ids(const ActivityFilters(categoryIds: {'cat_food', 'cat_bills'})),
          ['1', '2']);
      expect(ids(const ActivityFilters(categoryIds: {kNoCategory})), ['3']);
    });

    test('groups combine with AND, values within a group with OR', () {
      const f = ActivityFilters(
        types: {TxType.spent},
        unitIds: {'u_mpesa'},
      );
      expect(ids(f), ['2']);
    });

    test('date presets', () {
      expect(ids(const ActivityFilters(datePreset: DatePreset.today)),
          ['1', '2', '3']);
      expect(ids(const ActivityFilters(datePreset: DatePreset.lastMonth)),
          ['4']);
      expect(ids(const ActivityFilters(datePreset: DatePreset.thisMonth)),
          ['1', '2', '3']);
    });

    test('custom range is inclusive of both end days', () {
      final f = ActivityFilters(
        datePreset: DatePreset.custom,
        customRange: DateTimeRange(
          start: DateTime(2026, 10, 3),
          end: DateTime(2026, 10, 3),
        ),
      );
      expect(ids(f), ['4']);
    });

    test('activeFilterCount ignores the query', () {
      expect(const ActivityFilters(query: 'x').activeFilterCount, 0);
      expect(
        const ActivityFilters(
          types: {TxType.got},
          datePreset: DatePreset.today,
        ).activeFilterCount,
        2,
      );
    });
  });
}
