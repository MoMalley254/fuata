import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fuata/domain/models/category.dart';
import 'package:fuata/ui/providers/capture_providers.dart';
import 'package:fuata/widgets/provider_error_card.dart';
import 'package:go_router/go_router.dart';

import '../../domain/logic/activity_filters.dart';
import '../../routing/routes.dart';
import '../../widgets/activity/activity_search_bar.dart';
import '../../widgets/activity/empty_activity.dart';
import '../../widgets/activity/grouped_list.dart';
import '../../widgets/activity/period_strip.dart';
import '../../widgets/sheets/activity_filter_sheet.dart';
import '../../widgets/sheets/period_picker_sheet.dart';
import '../providers/app_providers.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  final _searchController = TextEditingController();
  ActivityFilters _filters = ActivityFilters.empty;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _setFilters(ActivityFilters f) => setState(() => _filters = f);

  void _clearAll() {
    _searchController.clear();
    _setFilters(ActivityFilters.empty);
  }

  @override
  Widget build(BuildContext context) {
    final txAsync = ref.watch(transactionsProvider);
    final unitsAsync = ref.watch(allUnitsProvider);
    final inboxCount = ref.watch(reviewInboxCountProvider);
    // Includes archived categories: an old transaction can still point at
    // one, and it should stay findable by name.
    final categories =
        ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final amountsHidden = ref.watch(currentSettingsProvider).amountsHidden;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity'),
        actions: [
          // #162: pick the days the period strip and Period details use.
          IconButton(
            tooltip: 'Pick days',
            icon: const Icon(Icons.calendar_month_rounded),
            onPressed: () => pickPeriodDays(context, ref),
          ),
          IconButton(
            tooltip: 'Summaries',
            icon: const Icon(Icons.insights_rounded),
            onPressed: () => context.push(Routes.summaryPath),
          ),
          IconButton(
            tooltip: 'Caught from my messages',
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.inbox_rounded),
                if (inboxCount > 0)
                  Positioned(
                    top: -6,
                    right: -8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: context.colors.primary,
                        borderRadius: BorderRadius.circular(AppSpacing.pill),
                      ),
                      constraints: const BoxConstraints(minWidth: 16),
                      alignment: Alignment.center,
                      child: Text(
                        inboxCount > 99 ? '99+' : '$inboxCount',
                        style: AppTypography.labelSm.copyWith(
                          color: context.colors.onPrimary,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            onPressed: () => context.push(Routes.inboxPath),
          ),
        ],
      ),
      body: SafeArea(
        child: unitsAsync.when(
          loading: () =>
              const Center(child: CircularProgressIndicator.adaptive()),
          error: (e, st) => ProviderErrorCard(
            headline: "Couldn't load your activity right now",
            error: e,
            onRetry: () => ref.invalidate(allUnitsProvider),
          ),
          data: (units) {
            final unitById = {for (final u in units) u.id: u};
            final ctx = ActivitySearchContext(
              unitById: unitById,
              categoryById: {for (final c in categories) c.id: c},
              amountsHidden: amountsHidden,
            );

            return txAsync.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator.adaptive()),
              error: (e, st) => ProviderErrorCard(
                headline: "Could not load your activity right now",
                error: e,
                onRetry: () => ref.invalidate(transactionsProvider),
              ),
              data: (transactions) {
                // Pending (unconfirmed) captures live in the review inbox
                // (#21/#22), not built yet, so Activity only shows
                // confirmed transactions for now.
                final confirmed = transactions
                    .where((t) => t.isConfirmed)
                    .toList();
                final filtered = _filters.apply(confirmed, ctx)
                  ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

                Widget body;
                if (confirmed.isEmpty) {
                  body = const EmptyActivity();
                } else if (filtered.isEmpty) {
                  body = EmptyActivity(
                    emoji: '🔍',
                    message: 'No transactions match your search.',
                    actionLabel: 'Clear search and filters',
                    onAction: _clearAll,
                  );
                } else {
                  body = NotificationListener<ScrollStartNotification>(
                    // Drop the keyboard as soon as the list is scrolled.
                    onNotification: (_) {
                      FocusManager.instance.primaryFocus?.unfocus();
                      return false;
                    },
                    child: GroupedList(
                      transactions: filtered,
                      unitById: unitById,
                    ),
                  );
                }

                return Column(
                  children: [
                    // #160: start, after and spent for the selected period.
                    // Hidden while there is nothing to summarise yet.
                    if (confirmed.isNotEmpty)
                      PeriodStrip(
                        onMore: () => context.push(Routes.periodDetailsPath),
                      ),
                    ActivitySearchBar(
                      controller: _searchController,
                      activeFilterCount: _filters.activeFilterCount,
                      onChanged: (q) =>
                          _setFilters(_filters.copyWith(query: q)),
                      onOpenFilters: () async {
                        FocusScope.of(context).unfocus();
                        final result = await showActivityFilterSheet(
                          context,
                          initial: _filters,
                          units: units,
                          categories: categories,
                          countFor: (f) => f.apply(confirmed, ctx).length,
                        );
                        if (result != null) _setFilters(result);
                      },
                    ),
                    ActivityQuickFilters(
                      units: units,
                      filters: _filters,
                      onChanged: _setFilters,
                    ),
                    ActiveFilterChips(
                      filters: _filters,
                      categories: categories,
                      onChanged: _setFilters,
                    ),
                    if (_filters.isActive && confirmed.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.margin,
                          AppSpacing.xs,
                          AppSpacing.margin,
                          0,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            filtered.length == 1
                                ? '1 transaction'
                                : '${filtered.length} transactions',
                            style: AppTypography.labelSm.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    Expanded(child: body),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
