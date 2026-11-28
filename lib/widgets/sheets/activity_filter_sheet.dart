import 'package:flutter/material.dart';

import '../../domain/logic/activity_filters.dart';
import '../../domain/models/category.dart';
import '../../domain/models/transaction.dart';
import '../../domain/models/unit.dart';
import '../../ui/theme/app_colors.dart';
import '../../ui/theme/app_spacing.dart';
import '../../ui/theme/app_typography.dart';
import '../activity/activity_search_bar.dart' show dateLabel;
import '../app_chips.dart';

/// Opens the filter sheet. Resolves to the new filters when the person
/// taps the apply button, or null if they dismiss it.
Future<ActivityFilters?> showActivityFilterSheet(
    BuildContext context, {
      required ActivityFilters initial,
      required List<MoneyUnit> units,
      required List<Category> categories,
      required int Function(ActivityFilters) countFor,
    }) {
  return showModalBottomSheet<ActivityFilters>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ActivityFilterSheet(
      initial: initial,
      units: units,
      categories: categories,
      countFor: countFor,
    ),
  );
}

class ActivityFilterSheet extends StatefulWidget {
  const ActivityFilterSheet({
    super.key,
    required this.initial,
    required this.units,
    required this.categories,
    required this.countFor,
  });

  final ActivityFilters initial;
  final List<MoneyUnit> units;
  final List<Category> categories;

  /// How many rows the draft would show, so the apply button can say so.
  final int Function(ActivityFilters) countFor;

  @override
  State<ActivityFilterSheet> createState() => _ActivityFilterSheetState();
}

class _ActivityFilterSheetState extends State<ActivityFilterSheet> {
  late ActivityFilters _draft = widget.initial;

  static const _presets = [
    DatePreset.any,
    DatePreset.today,
    DatePreset.last7,
    DatePreset.last30,
    DatePreset.thisMonth,
    DatePreset.lastMonth,
  ];

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _draft.customRange,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _draft = _draft.copyWith(
        datePreset: DatePreset.custom,
        customRange: picked,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    final count = widget.countFor(_draft);
    final hasAnyFilter = _draft.activeFilterCount > 0;

    // Archived categories stay selectable only if the person already
    // used them, so old transactions can still be found.
    final categories = widget.categories
        .where((x) => !x.archived || _draft.categoryIds.contains(x.id))
        .toList();

    return SafeArea(
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpacing.cardRadiusHero),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: c.outlineVariant,
                  borderRadius: BorderRadius.circular(AppSpacing.pill),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Filters',
                    style: AppTypography.headlineSm.copyWith(
                      color: c.onSurface,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: hasAnyFilter
                      ? () => setState(() => _draft = _draft.withoutFilters())
                      : null,
                  child: const Text('Reset'),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Section(
                      title: 'Date',
                      children: [
                        for (final p in _presets)
                          AppChoiceChip(
                            label: p.label,
                            selected: _draft.datePreset == p,
                            onTap: () => setState(() {
                              _draft = _draft.copyWith(
                                datePreset: p,
                                customRange: null,
                              );
                            }),
                          ),
                        AppChoiceChip(
                          label: _draft.datePreset == DatePreset.custom &&
                              _draft.customRange != null
                              ? dateLabel(_draft)
                              : 'Custom range…',
                          selected: _draft.datePreset == DatePreset.custom &&
                              _draft.customRange != null,
                          leading: Icon(
                            Icons.calendar_month_rounded,
                            size: 16,
                            color: c.onSurfaceVariant,
                          ),
                          onTap: _pickRange,
                        ),
                      ],
                    ),
                    _Section(
                      title: 'Type',
                      children: [
                        for (final t in TxType.values)
                          AppChoiceChip(
                            label: t.label,
                            selected: _draft.types.contains(t),
                            onTap: () => setState(() {
                              _draft = _draft.copyWith(
                                types: _toggle(_draft.types, t),
                              );
                            }),
                          ),
                      ],
                    ),
                    if (widget.units.isNotEmpty)
                      _Section(
                        title: 'Money',
                        children: [
                          for (final u in widget.units)
                            AppChoiceChip(
                              label: '${u.iconEmoji} ${u.displayName}',
                              selected: _draft.unitIds.contains(u.id),
                              onTap: () => setState(() {
                                _draft = _draft.copyWith(
                                  unitIds: _toggle(_draft.unitIds, u.id),
                                );
                              }),
                            ),
                        ],
                      ),
                    _Section(
                      title: 'Category',
                      children: [
                        for (final cat in categories)
                          AppChoiceChip(
                            label: '${cat.emoji} ${cat.name}',
                            selected: _draft.categoryIds.contains(cat.id),
                            onTap: () => setState(() {
                              _draft = _draft.copyWith(
                                categoryIds: _toggle(
                                  _draft.categoryIds,
                                  cat.id,
                                ),
                              );
                            }),
                          ),
                        AppChoiceChip(
                          label: 'No category',
                          selected: _draft.categoryIds.contains(kNoCategory),
                          onTap: () => setState(() {
                            _draft = _draft.copyWith(
                              categoryIds: _toggle(
                                _draft.categoryIds,
                                kNoCategory,
                              ),
                            );
                          }),
                        ),
                      ],
                    ),
                    _Section(
                      title: 'Added via',
                      children: [
                        for (final s in TxSource.values)
                          AppChoiceChip(
                            label: s.label,
                            selected: _draft.sources.contains(s),
                            onTap: () => setState(() {
                              _draft = _draft.copyWith(
                                sources: _toggle(_draft.sources, s),
                              );
                            }),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(_draft),
                child: Text(
                  count == 1 ? 'Show 1 result' : 'Show $count results',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTypography.labelMd.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: children,
          ),
        ],
      ),
    );
  }
}

Set<T> _toggle<T>(Set<T> s, T v) =>
    s.contains(v) ? ({...s}..remove(v)) : {...s, v};