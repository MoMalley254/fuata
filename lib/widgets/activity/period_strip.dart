import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/logic/summary.dart';
import '../../ui/providers/app_providers.dart';
import '../../ui/providers/period_providers.dart';
import '../../ui/theme/app_colors.dart';
import '../../ui/theme/app_spacing.dart';
import '../../ui/theme/app_typography.dart';

/// Issue #160: a small card at the top of Activity with the money at the
/// start of the selected period, the money after it, and what was spent.
/// "More" opens Period details (#161).
///
/// Follows "Hide amounts in the app" (#81) through [friendlyMoney], so no
/// currency symbol survives while hidden. Draws nothing while loading, on
/// error (Activity already shows its own error card) or with no days
/// selected.
class PeriodStrip extends ConsumerWidget {
  const PeriodStrip({super.key, required this.onMore});

  final VoidCallback onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(periodStatsProvider).value;
    if (data == null || data.stats.selection.isEmpty) {
      return const SizedBox.shrink();
    }
    final hidden = ref.watch(currentSettingsProvider).amountsHidden;
    final c = context.colors;
    final s = data.stats;
    String money(int minor) =>
        friendlyMoney(minor, data.currencyCode, masked: hidden);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.margin,
        AppSpacing.sm,
        AppSpacing.margin,
        0,
      ),
      child: Container(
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
