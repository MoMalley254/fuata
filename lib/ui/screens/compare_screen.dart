import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/logic/compare.dart';
import '../../domain/logic/period_label.dart';
import '../../domain/logic/summary.dart';
import '../../domain/models/category.dart';
import '../../domain/models/unit.dart';
import '../../widgets/app_chips.dart';
import '../../widgets/provider_error_card.dart';
import '../../widgets/sheets/compare_entity_sheet.dart';
import '../../widgets/sheets/period_picker_sheet.dart';
import '../../widgets/summary/summary_card.dart';
import '../providers/app_providers.dart';
import '../providers/compare_providers.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Issue #163: put two things side by side and see what was spent on each
/// and how far apart they are.
///
///  - Periods    : days vs days
///  - Categories : one category vs another
///  - Units      : one unit vs another
///
/// Every side's days are picked with the calendar from #162
/// ([showPeriodPickerSheet]). Spending only, counted the same way as
/// Period details, and the amounts follow "Hide amounts in the app" (#81).
class CompareScreen extends ConsumerWidget {
  const CompareScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(compareStateProvider);
    final notifier = ref.read(compareStateProvider.notifier);
    final dataAsync = ref.watch(compareDataProvider);

    // Every category and unit, archived included, so a side that points
    // at one that has since been put away still reads properly.
    final categories =
        ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final units = ref.watch(allUnitsProvider).value ?? const <MoneyUnit>[];
    final pickableCategories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    final pickableUnits = ref.watch(unitsProvider).value ?? const <MoneyUnit>[];

    final catById = {for (final c in categories) c.id: c};
    final unitById = {for (final u in units) u.id: u};

    ({String emoji, String name})? entityOf(CompareSide side) {
      final id = side.entityId;
      if (id == null) return null;
      switch (state.mode) {
        case CompareMode.period:
          return null;
        case CompareMode.category:
          final cat = catById[id];
          if (cat == null) return (emoji: '🏷️', name: 'Unknown');
          return (
            emoji: cat.emoji,
            name: cat.archived ? '${cat.name} (archived)' : cat.name,
          );
        case CompareMode.unit:
          final unit = unitById[id];
          if (unit == null) return (emoji: '📦', name: 'Unknown');
          return (emoji: unit.iconEmoji, name: unit.displayName);
      }
    }

    Future<void> pickDays(bool left) async {
      final side = left ? state.left : state.right;
      final picked = await showPeriodPickerSheet(
        context,
        initial: side.selection,
      );
      if (picked != null) {
        notifier.setSelection(left: left, selection: picked);
      }
    }

    Future<void> pickEntity(bool left) async {
      final side = left ? state.left : state.right;
      final isCategory = state.mode == CompareMode.category;
      final options = isCategory
          ? [
              for (final c in pickableCategories)
                CompareOption(id: c.id, emoji: c.emoji, name: c.name),
            ]
          : [
              for (final u in pickableUnits)
                CompareOption(id: u.id, emoji: u.iconEmoji, name: u.name),
            ];
      final id = await showCompareEntitySheet(
        context,
        title: isCategory ? 'Pick a category' : 'Pick a unit',
        options: options,
        selectedId: side.entityId,
      );
      if (id != null) notifier.setEntity(left: left, id: id);
    }

    final c = context.colors;

    return Scaffold(
      appBar: AppBar(title: const Text('Compare')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.margin,
            AppSpacing.sm,
            AppSpacing.margin,
            AppSpacing.xl,
          ),
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final m in CompareMode.values)
                  AppChoiceChip(
                    label: m.label,
                    selected: state.mode == m,
                    onTap: () => notifier.setMode(m),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _SideCard(
                    letter: 'A',
                    color: c.primary,
                    mode: state.mode,
                    side: state.left,
                    entity: entityOf(state.left),
                    onPickDays: () => pickDays(true),
                    onPickEntity: () => pickEntity(true),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _SideCard(
                    letter: 'B',
                    color: c.secondary,
                    mode: state.mode,
                    side: state.right,
                    entity: entityOf(state.right),
                    onPickDays: () => pickDays(false),
                    onPickEntity: () => pickEntity(false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (!state.isReady)
              _Hint(mode: state.mode, state: state)
            else
              dataAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: Center(child: CircularProgressIndicator.adaptive()),
                ),
                error: (e, st) => ProviderErrorCard(
                  headline: "Couldn't load these figures",
                  error: e,
                  onRetry: () {
                    ref.invalidate(unitsProvider);
                    ref.invalidate(transactionsProvider);
                  },
                ),
                data: (data) => _Result(
                  data: data,
                  leftLabel: _shortLabel(state.mode, state.left, entityOf),
                  rightLabel: _shortLabel(state.mode, state.right, entityOf),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The name under a bar: the days for a period, the thing otherwise.
  static String _shortLabel(
    CompareMode mode,
    CompareSide side,
    ({String emoji, String name})? Function(CompareSide) entityOf,
  ) {
    if (mode == CompareMode.period) return periodLabel(side.selection);
    final e = entityOf(side);
    return e == null ? '' : '${e.emoji} ${e.name}';
  }
}

/// One side's pickers: the category or unit (when the mode has one) and
/// the days. Its letter and colour match its bar.
class _SideCard extends StatelessWidget {
  const _SideCard({
    required this.letter,
    required this.color,
    required this.mode,
    required this.side,
    required this.entity,
    required this.onPickDays,
    required this.onPickEntity,
  });

  final String letter;
  final Color color;
  final CompareMode mode;
  final CompareSide side;
  final ({String emoji, String name})? entity;
  final VoidCallback onPickDays;
  final VoidCallback onPickEntity;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppSpacing.unitTileRadius),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                letter,
                style: AppTypography.labelLg.copyWith(color: c.onSurface),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (mode != CompareMode.period) ...[
            _PickerButton(
              semanticLabel: 'Side $letter ${mode.noun}',
              leading: entity == null
                  ? Icon(
                      mode == CompareMode.category
                          ? Icons.label_outline_rounded
                          : Icons.account_balance_wallet_outlined,
                      size: 18,
                      color: c.onSurfaceVariant,
                    )
                  : Text(entity!.emoji, style: const TextStyle(fontSize: 16)),
              text: entity?.name ?? 'Pick a ${mode.noun}',
              emphasised: entity != null,
              onTap: onPickEntity,
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          _PickerButton(
            semanticLabel: 'Side $letter days',
            leading: Icon(
              Icons.calendar_month_rounded,
              size: 18,
              color: c.onSurfaceVariant,
            ),
            text: side.selection.isEmpty
                ? 'Pick days'
                : periodLabel(side.selection),
            emphasised: side.selection.isNotEmpty,
            onTap: onPickDays,
          ),
        ],
      ),
    );
  }
}

class _PickerButton extends StatelessWidget {
  const _PickerButton({
    required this.semanticLabel,
    required this.leading,
    required this.text,
    required this.emphasised,
    required this.onTap,
  });

  final String semanticLabel;
  final Widget leading;
  final String text;
  final bool emphasised;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: '$semanticLabel: $text',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(AppSpacing.sm + AppSpacing.xs),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppSpacing.sm + AppSpacing.xs),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                children: [
                  leading,
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.labelMd.copyWith(
                        color: emphasised ? c.onSurface : c.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown until each side has what it needs.
class _Hint extends StatelessWidget {
  const _Hint({required this.mode, required this.state});

  final CompareMode mode;
  final CompareState state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final needsDays = state.left.selection.isEmpty || state.right.selection.isEmpty;
    final text = needsDays
        ? 'Pick some days for each side to compare them.'
        : 'Pick a ${mode.noun} for each side to compare them.';
    return SummaryCard(
      child: Row(
        children: [
          const Text('⚖️', style: TextStyle(fontSize: 28)),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              text,
              style: AppTypography.bodyLg.copyWith(color: c.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}

class _Result extends ConsumerWidget {
  const _Result({
    required this.data,
    required this.leftLabel,
    required this.rightLabel,
  });

  final CompareData data;
  final String leftLabel;
  final String rightLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final hidden = ref.watch(currentSettingsProvider).amountsHidden;
    final t = data.totals;
    String money(int minor) =>
        friendlyMoney(minor, data.currencyCode, masked: hidden);

    if (!t.hasAny) {
      return SummaryCard(
        child: Row(
          children: [
            const Text('🌤️', style: TextStyle(fontSize: 28)),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'Nothing was spent on either side.',
                style: AppTypography.bodyLg.copyWith(color: c.onSurface),
              ),
            ),
          ],
        ),
      );
    }

    final detail = t.detail();

    return SummaryCard(
      title: 'Spent',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The two bars; the figures are written out as well, so colour
          // is never the only signal.
          Semantics(
            container: true,
            label:
                'A, $leftLabel: ${money(t.leftMinor)}. '
                'B, $rightLabel: ${money(t.rightMinor)}.',
            excludeSemantics: true,
            child: SizedBox(
              height: 220,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Bar(
                      fraction: t.leftFraction,
                      color: c.primary,
                      amount: money(t.leftMinor),
                      label: leftLabel,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _Bar(
                      fraction: t.rightFraction,
                      color: c.secondary,
                      amount: money(t.rightMinor),
                      label: rightLabel,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Divider(height: 1, color: c.outlineVariant.withValues(alpha: 0.5)),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Difference',
            style: AppTypography.labelSm.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            t.isSame
                ? t.headline(data.currencyCode, masked: hidden)
                : 'B is ${t.headline(data.currencyCode, masked: hidden)} than A',
            style: AppTypography.headlineSm.copyWith(color: c.onSurface),
          ),
          if (detail != null)
            Text(
              detail,
              style: AppTypography.bodyMd.copyWith(color: c.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}

/// One bar: the amount on top, the bar itself, its name underneath.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.fraction,
    required this.color,
    required this.amount,
    required this.label,
  });

  final double fraction;
  final Color color;
  final String amount;
  final String label;

  static const _amountHeight = 24.0;
  static const _minBar = 4.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final room = math.max(
                0.0,
                box.maxHeight - _amountHeight - AppSpacing.xs,
              );
              final barHeight = fraction <= 0
                  ? 0.0
                  : math.max(_minBar, room * fraction);
              return Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: _amountHeight,
                    // Large amounts shrink instead of wrapping.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        amount,
                        maxLines: 1,
                        style: AppTypography.labelLg.copyWith(
                          color: c.onSurface,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: Container(
                      height: barHeight,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(AppSpacing.sm),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Container(height: 1, color: c.outlineVariant),
        const SizedBox(height: AppSpacing.xs),
        Text(
          label,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.labelSm.copyWith(color: c.onSurfaceVariant),
        ),
      ],
    );
  }
}
