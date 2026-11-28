import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/logic/activity_filters.dart';
import '../../domain/models/category.dart';
import '../../domain/models/transaction.dart';
import '../../domain/models/unit.dart';
import '../../ui/theme/app_colors.dart';
import '../../ui/theme/app_spacing.dart';
import '../../ui/theme/app_typography.dart';
import '../app_chips.dart';

/// Search field plus a button that opens the full filter sheet. The button
/// carries a small badge with the number of active filter groups.
class ActivitySearchBar extends StatelessWidget {
  const ActivitySearchBar({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onOpenFilters,
    required this.activeFilterCount,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onOpenFilters;
  final int activeFilterCount;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hasFilters = activeFilterCount > 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.margin,
        AppSpacing.sm,
        AppSpacing.margin,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                return TextField(
                  controller: controller,
                  onChanged: onChanged,
                  textInputAction: TextInputAction.search,
                  style: AppTypography.bodyMd.copyWith(color: c.onSurface),
                  decoration: InputDecoration(
                    hintText: 'Search name, note, code, amount, date…',
                    hintStyle: AppTypography.bodyMd.copyWith(
                      color: c.onSurfaceTertiary,
                    ),
                    isDense: true,
                    filled: true,
                    fillColor: c.surfaceContainer,
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: c.onSurfaceVariant,
                    ),
                    suffixIcon: value.text.isEmpty
                        ? null
                        : IconButton(
                      tooltip: 'Clear search',
                      icon: Icon(
                        Icons.close_rounded,
                        color: c.onSurfaceVariant,
                      ),
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                      },
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 12,
                    ),
                    border: _border(c.outlineVariant.withValues(alpha: 0.4)),
                    enabledBorder:
                    _border(c.outlineVariant.withValues(alpha: 0.4)),
                    focusedBorder: _border(c.primary.withValues(alpha: 0.6)),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Stack(
            clipBehavior: Clip.none,
            children: [
              Material(
                color: hasFilters
                    ? c.primary.withValues(alpha: 0.15)
                    : c.surfaceContainer,
                shape: CircleBorder(
                  side: BorderSide(
                    color: hasFilters
                        ? c.primary.withValues(alpha: 0.5)
                        : c.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: IconButton(
                  tooltip: 'Filters',
                  icon: Icon(
                    Icons.tune_rounded,
                    color: hasFilters ? c.primary : c.onSurfaceVariant,
                  ),
                  onPressed: onOpenFilters,
                ),
              ),
              if (hasFilters)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    constraints: const BoxConstraints(minWidth: 16),
                    decoration: BoxDecoration(
                      color: c.primary,
                      borderRadius: BorderRadius.circular(AppSpacing.pill),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$activeFilterCount',
                      style: AppTypography.labelSm.copyWith(
                        color: c.onPrimary,
                        height: 1.3,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppSpacing.pill),
    borderSide: BorderSide(color: color),
  );
}

/// The quick chip row: All / Spent / Got / Moved / one per unit. Taps
/// toggle the same sets the filter sheet edits, so the two stay in step.
/// "All" clears the type and unit selections.
class ActivityQuickFilters extends StatelessWidget {
  const ActivityQuickFilters({
    super.key,
    required this.units,
    required this.filters,
    required this.onChanged,
  });

  final List<MoneyUnit> units;
  final ActivityFilters filters;
  final ValueChanged<ActivityFilters> onChanged;

  static const _quickTypes = [TxType.spent, TxType.got, TxType.moved];

  @override
  Widget build(BuildContext context) {
    final noneSelected = filters.types.isEmpty && filters.unitIds.isEmpty;

    final chips = <Widget>[
      AppChoiceChip(
        label: 'All',
        selected: noneSelected,
        onTap: () => onChanged(
          filters.copyWith(types: <TxType>{}, unitIds: <String>{}),
        ),
      ),
      for (final type in _quickTypes)
        AppChoiceChip(
          label: type.label,
          selected: filters.types.contains(type),
          onTap: () => onChanged(
            filters.copyWith(types: _toggle(filters.types, type)),
          ),
        ),
      for (final u in units)
        AppChoiceChip(
          label: '${u.iconEmoji} ${u.name}',
          selected: filters.unitIds.contains(u.id),
          onTap: () => onChanged(
            filters.copyWith(unitIds: _toggle(filters.unitIds, u.id)),
          ),
        ),
    ];

    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.margin,
          vertical: AppSpacing.sm,
        ),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (_, i) => chips[i],
      ),
    );
  }
}

/// Removable chips for the filters the quick row can't show (date,
/// category, source), plus "Clear all". Renders nothing when none are set.
class ActiveFilterChips extends StatelessWidget {
  const ActiveFilterChips({
    super.key,
    required this.filters,
    required this.categories,
    required this.onChanged,
  });

  final ActivityFilters filters;
  final List<Category> categories;
  final ValueChanged<ActivityFilters> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final chips = <Widget>[];

    if (filters.datePreset != DatePreset.any &&
        !(filters.datePreset == DatePreset.custom &&
            filters.customRange == null)) {
      chips.add(
        AppChoiceChip(
          label: '${dateLabel(filters)}  ✕',
          selected: true,
          onTap: () => onChanged(
            filters.copyWith(datePreset: DatePreset.any, customRange: null),
          ),
        ),
      );
    }

    for (final id in filters.categoryIds) {
      final cat = categories.where((x) => x.id == id).firstOrNull;
      final label = id == kNoCategory
          ? 'No category'
          : cat == null
          ? 'Category'
          : '${cat.emoji} ${cat.name}';
      chips.add(
        AppChoiceChip(
          label: '$label  ✕',
          selected: true,
          onTap: () => onChanged(
            filters.copyWith(categoryIds: {...filters.categoryIds}..remove(id)),
          ),
        ),
      );
    }

    for (final s in filters.sources) {
      chips.add(
        AppChoiceChip(
          label: '${s.label}  ✕',
          selected: true,
          onTap: () => onChanged(
            filters.copyWith(sources: {...filters.sources}..remove(s)),
          ),
        ),
      );
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    chips.add(
      TextButton(
        onPressed: () => onChanged(filters.withoutFilters()),
        child: Text(
          'Clear filters',
          style: AppTypography.labelMd.copyWith(color: c.primary),
        ),
      ),
    );

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.margin),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (_, i) => Center(child: chips[i]),
      ),
    );
  }
}

/// "Last 7 days", or "3 Nov – 9 Nov" for a custom range.
String dateLabel(ActivityFilters f) {
  if (f.datePreset == DatePreset.custom && f.customRange != null) {
    final fmt = DateFormat('d MMM');
    final r = f.customRange!;
    final sameDay = r.start.year == r.end.year &&
        r.start.month == r.end.month &&
        r.start.day == r.end.day;
    return sameDay
        ? fmt.format(r.start)
        : '${fmt.format(r.start)} – ${fmt.format(r.end)}';
  }
  return f.datePreset.label;
}

Set<T> _toggle<T>(Set<T> s, T v) =>
    s.contains(v) ? ({...s}..remove(v)) : {...s, v};