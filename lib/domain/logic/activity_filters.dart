import 'package:flutter/material.dart' show DateTimeRange;
import 'package:intl/intl.dart';

import '../models/category.dart';
import '../models/money.dart';
import '../models/transaction.dart';
import '../models/unit.dart';

/// Sentinel used inside [ActivityFilters.categoryIds] for "no category".
const kNoCategory = '__no_category__';

enum DatePreset { any, today, last7, last30, thisMonth, lastMonth, custom }

extension DatePresetLabel on DatePreset {
  String get label => switch (this) {
    DatePreset.any => 'Any time',
    DatePreset.today => 'Today',
    DatePreset.last7 => 'Last 7 days',
    DatePreset.last30 => 'Last 30 days',
    DatePreset.thisMonth => 'This month',
    DatePreset.lastMonth => 'Last month',
    DatePreset.custom => 'Custom range',
  };
}

extension TxTypeLabel on TxType {
  String get label => switch (this) {
    TxType.spent => 'Spent',
    TxType.got => 'Got',
    TxType.moved => 'Moved',
    TxType.adjustment => 'Balance update',
  };
}

extension TxSourceLabel on TxSource {
  String get label => switch (this) {
    TxSource.manual => 'Typed in',
    TxSource.shared => 'Shared message',
    TxSource.notification => 'Caught from notification',
  };
}

/// Everything the Activity screen can narrow by. Within one group
/// (types, units, categories, sources) selections are OR'd; across groups
/// and with the text query they are AND'd. An empty group means "any".
class ActivityFilters {
  const ActivityFilters({
    this.query = '',
    this.types = const {},
    this.unitIds = const {},
    this.categoryIds = const {},
    this.sources = const {},
    this.datePreset = DatePreset.any,
    this.customRange,
  });

  static const empty = ActivityFilters();
  static const _unset = Object();

  final String query;
  final Set<TxType> types;
  final Set<String> unitIds;

  /// Category ids; may contain [kNoCategory] to match uncategorised rows.
  final Set<String> categoryIds;
  final Set<TxSource> sources;
  final DatePreset datePreset;
  final DateTimeRange? customRange;

  bool get hasQuery => query.trim().isNotEmpty;

  /// How many filter groups are narrowing the list (the query not counted).
  int get activeFilterCount =>
      (types.isEmpty ? 0 : 1) +
          (unitIds.isEmpty ? 0 : 1) +
          (categoryIds.isEmpty ? 0 : 1) +
          (sources.isEmpty ? 0 : 1) +
          (datePreset == DatePreset.any ||
              (datePreset == DatePreset.custom && customRange == null)
              ? 0
              : 1);

  bool get isActive => hasQuery || activeFilterCount > 0;

  ActivityFilters copyWith({
    String? query,
    Set<TxType>? types,
    Set<String>? unitIds,
    Set<String>? categoryIds,
    Set<TxSource>? sources,
    DatePreset? datePreset,
    Object? customRange = _unset,
  }) {
    return ActivityFilters(
      query: query ?? this.query,
      types: types ?? this.types,
      unitIds: unitIds ?? this.unitIds,
      categoryIds: categoryIds ?? this.categoryIds,
      sources: sources ?? this.sources,
      datePreset: datePreset ?? this.datePreset,
      customRange: identical(customRange, _unset)
          ? this.customRange
          : customRange as DateTimeRange?,
    );
  }

  /// Same query, every filter cleared.
  ActivityFilters withoutFilters() => ActivityFilters(query: query);

  /// Half-open local-time window [start, end) for the date filter, or null
  /// when no date filter is set.
  ({DateTime start, DateTime end})? dateWindow(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    switch (datePreset) {
      case DatePreset.any:
        return null;
      case DatePreset.today:
        return (start: today, end: DateTime(now.year, now.month, now.day + 1));
      case DatePreset.last7:
        return (
        start: DateTime(now.year, now.month, now.day - 6),
        end: DateTime(now.year, now.month, now.day + 1),
        );
      case DatePreset.last30:
        return (
        start: DateTime(now.year, now.month, now.day - 29),
        end: DateTime(now.year, now.month, now.day + 1),
        );
      case DatePreset.thisMonth:
        return (
        start: DateTime(now.year, now.month, 1),
        end: DateTime(now.year, now.month + 1, 1),
        );
      case DatePreset.lastMonth:
        return (
        start: DateTime(now.year, now.month - 1, 1),
        end: DateTime(now.year, now.month, 1),
        );
      case DatePreset.custom:
        final r = customRange;
        if (r == null) return null;
        return (
        start: DateTime(r.start.year, r.start.month, r.start.day),
        end: DateTime(r.end.year, r.end.month, r.end.day + 1),
        );
    }
  }

  /// Filters [all] (already restricted to what Activity shows) and returns
  /// the matches, unsorted.
  List<MoneyTransaction> apply(
      List<MoneyTransaction> all,
      ActivitySearchContext ctx, {
        DateTime? now,
      }) {
    if (!isActive) return all;
    final clock = now ?? DateTime.now();
    final window = dateWindow(clock);
    final tokens = _tokens(query);
    final needsAmount = tokens.any(_hasDigit);
    return all.where((t) {
      if (types.isNotEmpty && !types.contains(t.type)) return false;
      if (unitIds.isNotEmpty && !unitIds.contains(t.unitId)) return false;
      if (sources.isNotEmpty && !sources.contains(t.source)) return false;
      if (categoryIds.isNotEmpty) {
        final key = t.categoryId ?? kNoCategory;
        if (!categoryIds.contains(key)) return false;
      }
      if (window != null) {
        final local = t.occurredAt.toLocal();
        if (local.isBefore(window.start) || !local.isBefore(window.end)) {
          return false;
        }
      }
      if (tokens.isNotEmpty && !_matchesTokens(t, tokens, ctx, needsAmount, clock)) {
        return false;
      }
      return true;
    }).toList();
  }

  static final _digit = RegExp(r'\d');
  static bool _hasDigit(String s) => _digit.hasMatch(s);

  static List<String> _tokens(String q) => q
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .toList();

  // Formatters are built once; building a DateFormat per row per keystroke
  // would make typing stutter on a long history.
  static final _dateWords = DateFormat('EEEE EEE d MMMM MMM yyyy');
  static final _dateNumeric = DateFormat('d/M/yyyy yyyy-MM-dd');
  static final _timeOfDay = DateFormat('h:mm a');

  static bool _matchesTokens(
      MoneyTransaction t,
      List<String> tokens,
      ActivitySearchContext ctx,
      bool needsAmount,
      DateTime now,
      ) {
    final unit = ctx.unitById[t.unitId];
    final cat = t.categoryId == null ? null : ctx.categoryById[t.categoryId];

    // Cheap text fields first; the date and amount strings are built only
    // if a token isn't found here.
    final text = [
      t.counterparty,
      t.note,
      t.code,
      t.rawText,
      unit?.name,
      if (cat != null) '${cat.name} ${cat.emoji}',
      if (cat == null) 'uncategorised uncategorized no category',
      _typeWords(t.type),
      _sourceWords(t.source),
    ].whereType<String>().join(' ').toLowerCase();

    String? dateHay;
    String? amountHay;

    String date() => dateHay ??= _dateHay(t, now);
    String amount() => amountHay ??= _amountHay(t, unit, ctx);

    for (final token in tokens) {
      if (text.contains(token)) continue;
      if (date().contains(token)) continue;
      if (needsAmount && _hasDigit(token) && !ctx.amountsHidden) {
        if (amount().contains(token) ||
            amount().contains(token.replaceAll(',', ''))) {
          continue;
        }
      }
      return false;
    }
    return true;
  }

  static String _typeWords(TxType t) => switch (t) {
    TxType.spent => 'spent expense paid',
    TxType.got => 'got received income',
    TxType.moved => 'moved transfer',
    TxType.adjustment => 'balance update adjustment',
  };

  static String _sourceWords(TxSource s) => switch (s) {
    TxSource.manual => 'typed manual',
    TxSource.shared => 'shared message',
    TxSource.notification => 'notification caught auto',
  };

  static String _dateHay(MoneyTransaction t, DateTime now) {
    final local = t.occurredAt.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final rel = day == today
        ? 'today'
        : day == DateTime(now.year, now.month, now.day - 1)
        ? 'yesterday'
        : '';
    return '${_dateWords.format(local)} ${_dateNumeric.format(local)} '
        '${_timeOfDay.format(local)} $rel'
        .toLowerCase();
  }

  static String _amountHay(
      MoneyTransaction t,
      MoneyUnit? unit,
      ActivitySearchContext ctx,
      ) {
    final currency = unit?.currencyCode ?? 'KES';
    final formatted = Money(t.amountMinor.abs(), currency).format();
    final plain = formatted.replaceAll(',', '');
    final whole = plain.endsWith('.00')
        ? plain.substring(0, plain.length - 3)
        : plain;
    return '$formatted $plain $whole ${currency.toLowerCase()}';
  }
}

/// Lookups the matcher needs that aren't on the transaction itself.
class ActivitySearchContext {
  const ActivitySearchContext({
    required this.unitById,
    required this.categoryById,
    this.amountsHidden = false,
  });

  final Map<String, MoneyUnit> unitById;
  final Map<String, Category> categoryById;

  /// When the person hides amounts in the app, searching by amount would
  /// let them probe values they asked not to see, so amounts are skipped.
  final bool amountsHidden;
}