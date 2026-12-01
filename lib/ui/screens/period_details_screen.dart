import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/logic/period_label.dart';
import '../../domain/logic/summary.dart';
import '../../domain/models/period_selection.dart';
import '../../domain/models/unit.dart';
import '../../widgets/activity/grouped_list.dart';
import '../../widgets/provider_error_card.dart';
import '../../widgets/sheets/period_picker_sheet.dart';
import '../../widgets/summary/category_split_card.dart';
import '../../widgets/summary/ranked_list_card.dart';
import '../../widgets/summary/spent_got_card.dart';
import '../../widgets/summary/summary_card.dart';
import '../../widgets/summary/unit_split_card.dart';
import '../providers/app_providers.dart';
import '../providers/period_providers.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Issue #161: everything about the selected period and nothing outside
/// it: your money at the start and after, spent and got, where it went and
/// came from, categories, units, and the transactions inside the days.
///
/// Reads the same selection as the Activity strip (#160), so "More" lands
/// here with the same days. Reuses the Summary cards and [GroupedList];
/// follows the amounts-hidden setting through them.
class PeriodDetailsScreen extends ConsumerWidget {
  const PeriodDetailsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(periodStatsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Period details'),
        actions: [
          // #162: change the days from here too; the screen follows.
          IconButton(
            tooltip: 'Pick days',
            icon: const Icon(Icons.calendar_month_rounded),
            onPressed: () => pickPeriodDays(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        child: statsAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator.adaptive(),
          ),
          error: (e, st) => ListView(
            padding: const EdgeInsets.all(AppSpacing.margin),
            children: [
              ProviderErrorCard(
                headline: "Couldn't load these days",
                error: e,
                onRetry: () {
                  ref.invalidate(unitsProvider);
                  ref.invalidate(transactionsProvider);
                },
              ),
            ],
          ),
          data: (data) => _Body(data: data),
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.data});

  final PeriodStatsData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = data.stats;
    final cc = data.currencyCode;
    final hidden = ref.watch(currentSettingsProvider).amountsHidden;
    // Every unit, archived included, so an old transaction still shows
    // the unit it belongs to instead of "Unknown".
    final units = ref.watch(allUnitsProvider).value ?? const <MoneyUnit>[];
    final unitById = {for (final u in units) u.id: u};

    const gap = SizedBox(height: AppSpacing.md);
    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.margin),
      child: child,
    );

    return ListView(
      padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xl),
      children: [
        pad(_Header(selection: s.selection)),
        gap,
        if (s.transactions.isEmpty)
          pad(
            SummaryCard(
              child: Row(
                children: [
                  const Text('🌤️', style: TextStyle(fontSize: 28)),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      s.selection.isEmpty
                          ? 'No days are picked.'
                          : 'Nothing happened on these days.',
                      style: AppTypography.bodyLg.copyWith(
                        color: c.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else ...[
          pad(
            _MoneyCard(
              startingMinor: s.startingMinor,
              endingMinor: s.endingMinor,
              currencyCode: cc,
              hidden: hidden,
            ),
          ),
          if (s.hasActivity) ...[
            gap,
            pad(
              SpentGotCard(
                spentMinor: s.spentMinor,
                gotMinor: s.gotMinor,
                currencyCode: cc,
              ),
            ),
            gap,
            pad(
              RankedListCard(
                title: 'Where it went',
                items: s.spentTo,
                currencyCode: cc,
                emptyText: 'Nothing you spent has a name on it yet.',
              ),
            ),
            gap,
            pad(
              RankedListCard(
                title: 'Where it came from',
                items: s.gotFrom,
                currencyCode: cc,
                emptyText: 'Nothing came in on these days with a name on it.',
              ),
            ),
            if (s.spentByUnit.length > 1) ...[
              gap,
              pad(
                UnitSplitCard(
                  shares: s.spentByUnit,
                  unitById: unitById,
                  totalMinor: s.spentMinor,
                  currencyCode: cc,
                ),
              ),
            ],
            if (s.spentByCategory.isNotEmpty) ...[
              gap,
              pad(
                CategorySplitCard(
                  shares: s.spentByCategory,
                  allCategories:
                  ref.watch(allCategoriesProvider).value ?? const [],
                  currencyCode: cc,
                ),
              ),
            ],
          ],
          const SizedBox(height: AppSpacing.lg),
          pad(
            Text(
              'Transactions',
              style: AppTypography.labelLg.copyWith(color: c.onSurface),
            ),
          ),
          // GroupedList brings its own horizontal padding and day headers,
          // so it goes in unpadded. It only ever sees this period's rows.
          GroupedList(transactions: s.transactions, unitById: unitById),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.selection});

  final PeriodSelection selection;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final days = selection.dayCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          periodLabel(selection),
          style: AppTypography.bodyLg.copyWith(
            color: c.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (days > 1 && !selection.hasGaps)
          Text(
            '$days days',
            style: AppTypography.labelSm.copyWith(color: c.onSurfaceVariant),
          ),
        if (selection.hasGaps) ...[
          const SizedBox(height: AppSpacing.xxs),
          // PeriodStats.endingMinor includes the gaps; say so rather than
          // let "After" look like it only counts the picked days.
          Text(
            'Spending only counts the days you picked. “After” also '
                'includes the days in between.',
            style: AppTypography.labelSm.copyWith(color: c.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

class _MoneyCard extends StatelessWidget {
  const _MoneyCard({
    required this.startingMinor,
    required this.endingMinor,
    required this.currencyCode,
    required this.hidden,
  });

  final int startingMinor;
  final int endingMinor;
  final String currencyCode;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    String money(int minor) =>
        friendlyMoney(minor, currencyCode, masked: hidden);

    Widget figure(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.labelSm.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xxs),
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

    return SummaryCard(
      title: 'Your money',
      child: Row(
        children: [
          figure('At the start', money(startingMinor)),
          figure('After', money(endingMinor)),
        ],
      ),
    );
  }
}