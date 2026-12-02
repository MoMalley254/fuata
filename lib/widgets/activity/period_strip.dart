import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/logic/summary.dart';
import '../../domain/models/period_selection.dart';
import '../../routing/period_navigation.dart';
import '../../ui/providers/app_providers.dart';
import '../../ui/providers/period_providers.dart';
import '../../ui/theme/app_colors.dart';
import '../../ui/theme/app_spacing.dart';
import '../../ui/theme/app_typography.dart';

/// Issue #160: a small card at the top of Activity with the money at the
/// start of the selected period, the money after it, and what was spent.
/// "More" opens Period details (#161); the compare button (#164) opens
/// Compare with this period against the one before.
///
/// Follows "Hide amounts in the app" (#81) through [friendlyMoney], so no
/// currency symbol survives while hidden. Draws nothing while loading, on
/// error (Activity already shows its own error card) or with no days
/// selected.
class PeriodStrip extends ConsumerWidget {
  const PeriodStrip({super.key, required this.onMore, this.onCompare});

  final VoidCallback onMore;

  /// When null the compare button is not drawn.
  final VoidCallback? onCompare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(periodStatsProvider).value;
    if (data == null || data.stats.selection.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.margin,
        AppSpacing.sm,
        AppSpacing.margin,
        0,
      ),
      child: PeriodStripCard(data: data, onMore: onMore, onCompare: onCompare),
    );
  }
}

/// Issue #164: the same strip for one calendar day, shown before that
/// day's transactions in the Activity list. "More" selects the day and
/// opens Period details; the compare button opens Compare with the day
/// against the day before.
class DayStrip extends ConsumerWidget {
  const DayStrip({super.key, required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = PeriodSelection.day(day);
    final data = ref.watch(periodStatsForProvider(selection)).value;
    if (data == null || data.stats.selection.isEmpty) {
      return const SizedBox.shrink();
    }
    return PeriodStripCard(
      data: data,
      onMore: () => openPeriodDetails(context, ref, days: selection),
      onCompare: () => openCompare(context, ref, start: selection),
    );
  }
}

/// The card itself, without outer padding so the Activity strip and the
/// per-day strips can each sit where they need to.
class PeriodStripCard extends ConsumerWidget {
  const PeriodStripCard({
    super.key,
    required this.data,
    required this.onMore,
    this.onCompare,
  });

  final PeriodStatsData data;
  final VoidCallback onMore;
  final VoidCallback? onCompare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(currentSettingsProvider).amountsHidden;
    final c = context.colors;
    final s = data.stats;
    String money(int minor) =>
        friendlyMoney(minor, data.currencyCode, masked: hidden);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(
        left: AppSpacing.md,
        top: AppSpacing.sm,
        bottom: AppSpacing.sm,
        right: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppSpacing.unitTileRadius),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          _Figure(label: 'Starting', value: money(s.startingMinor)),
          _Figure(label: 'After', value: money(s.endingMinor)),
          _Figure(label: 'Spent', value: money(s.spentMinor)),
          if (onCompare != null)
            IconButton(
              tooltip: 'Compare',
              icon: const Icon(Icons.compare_arrows_rounded),
              onPressed: onCompare,
            ),
          TextButton(
            onPressed: onMore,
            style: TextButton.styleFrom(
              minimumSize: const Size(AppSpacing.minTouch, AppSpacing.minTouch),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            ),
            child: const Text('More'),
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.labelSm.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xxs),
          // Large balances shrink instead of wrapping or overflowing.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: AppTypography.labelLg.copyWith(color: c.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}