import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/logic/month_grid.dart';
import '../../domain/logic/period_label.dart';
import '../../domain/models/period_selection.dart';
import '../../ui/providers/period_providers.dart';
import '../../ui/theme/app_colors.dart';
import '../../ui/theme/app_spacing.dart';
import '../../ui/theme/app_typography.dart';
import '../app_chips.dart';

/// Issue #162: opens the calendar sheet. Resolves to the new selection when
/// the person taps the apply button, or null if they dismiss it.
///
/// [today] exists so tests don't depend on the real date.
Future<PeriodSelection?> showPeriodPickerSheet(
    BuildContext context, {
      required PeriodSelection initial,
      DateTime? today,
    }) {
  return showModalBottomSheet<PeriodSelection>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => PeriodPickerSheet(initial: initial, today: today),
  );
}

/// The calendar button's whole job: open the sheet on the current
/// selection and store what comes back. Shared by Activity and Period
/// details so both change the same selection.
Future<void> pickPeriodDays(BuildContext context, WidgetRef ref) async {
  final picked = await showPeriodPickerSheet(
    context,
    initial: ref.read(periodSelectionProvider),
  );
  if (picked != null) {
    ref.read(periodSelectionProvider.notifier).set(picked);
  }
}

/// Tap days to add or remove them (Mon, add Sun, add Tue, remove Mon), or
/// pick a whole week, month or year. Chips show what is selected and a tap
/// on one removes that run of days. Nothing is stored until the apply
/// button, so dismissing the sheet leaves the selection as it was.
class PeriodPickerSheet extends StatefulWidget {
  const PeriodPickerSheet({super.key, required this.initial, this.today});

  final PeriodSelection initial;
  final DateTime? today;

  @override
  State<PeriodPickerSheet> createState() => _PeriodPickerSheetState();
}

class _PeriodPickerSheetState extends State<PeriodPickerSheet> {
  static const _firstYear = 2000;
  static const _weekdayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  late PeriodSelection _draft = widget.initial;
  late final DateTime _today = PeriodSelection.dayOf(
    widget.today ?? DateTime.now(),
  );

  /// The month on screen (its first day).
  late DateTime _month = _monthOf(widget.initial.start ?? _today);

  /// The day "Week" refers to: the one last tapped, else where we opened.
  late DateTime _focus = widget.initial.start ?? _today;

  static DateTime _monthOf(DateTime d) => DateTime(d.year, d.month);

  bool get _canGoPrev => _month.year > _firstYear || _month.month > 1;
  bool get _canGoNext => _month.isBefore(_monthOf(_today));

  void _shift(int months) {
    final next = DateTime(_month.year, _month.month + months);
    setState(() {
      _month = next;
      _focus = (next.year == _today.year && next.month == _today.month)
          ? _today
          : next;
    });
  }

  void _tapDay(DateTime day) => setState(() {
    _draft = _draft.toggleDay(day);
    _focus = day;
  });

  void _toggleSpan(DateSpan span) =>
      setState(() => _draft = _draft.toggleSpan(span));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    final days = _draft.dayCount;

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
                    'Pick days',
                    style: AppTypography.headlineSm.copyWith(
                      color: c.onSurface,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _draft.isEmpty
                      ? null
                      : () => setState(() => _draft = PeriodSelection.empty),
                  child: const Text('Clear'),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _monthHeader(c),
                    _weekdayRow(c),
                    _grid(c),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Or pick a whole',
                      style: AppTypography.labelMd.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _wholeChips(),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Selected',
                      style: AppTypography.labelMd.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _selectedChips(c),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _draft.isEmpty
                    ? null
                    : () => Navigator.of(context).pop(_draft),
                child: Text(
                  _draft.isEmpty
                      ? 'Pick some days'
                      : 'Show $days ${days == 1 ? 'day' : 'days'}',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _monthHeader(AppColors c) => Row(
    children: [
      IconButton(
        tooltip: 'Previous month',
        icon: const Icon(Icons.chevron_left_rounded),
        onPressed: _canGoPrev ? () => _shift(-1) : null,
      ),
      Expanded(
        child: Center(
          child: Text(
            DateFormat('MMMM y').format(_month),
            style: AppTypography.labelLg.copyWith(color: c.onSurface),
          ),
        ),
      ),
      IconButton(
        tooltip: 'Next month',
        icon: const Icon(Icons.chevron_right_rounded),
        onPressed: _canGoNext ? () => _shift(1) : null,
      ),
    ],
  );

  Widget _weekdayRow(AppColors c) => ExcludeSemantics(
    child: Row(
      children: [
        for (final letter in _weekdayLetters)
          Expanded(
            child: Center(
              child: Text(
                letter,
                style: AppTypography.labelSm.copyWith(
                  color: c.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _grid(AppColors c) {
    final cells = monthGridCells(_month);
    return Column(
      children: [
        for (var r = 0; r < cells.length; r += 7)
          Row(
            children: [
              for (final day in cells.sublist(r, r + 7))
                Expanded(
                  child: day == null
                      ? const SizedBox(height: AppSpacing.minTouch - 4)
                      : _dayCell(c, day),
                ),
            ],
          ),
      ],
    );
  }

  Widget _dayCell(AppColors c, DateTime day) {
    final selected = _draft.containsDay(day);
    final isToday = day == _today;
    return Semantics(
      button: true,
      selected: selected,
      label: DateFormat('EEEE, d MMMM').format(day),
      excludeSemantics: true,
      onTap: () => _tapDay(day),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _tapDay(day),
        child: SizedBox(
          height: AppSpacing.minTouch - 4,
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? c.primary : null,
                border: isToday && !selected
                    ? Border.all(color: c.primary)
                    : null,
              ),
              child: Text(
                '${day.day}',
                style: AppTypography.labelLg.copyWith(
                  color: selected ? c.onPrimary : c.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Week (of the last tapped day), month and year (of the month on
  /// screen). Each says which days it would toggle.
  Widget _wholeChips() {
    final week = DateSpan.week(_focus);
    final month = DateSpan.month(_month);
    final year = DateSpan.year(_month.year);
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        AppChoiceChip(
          label: 'Week ${spanLabel(week)}',
          selected: _draft.containsSpan(week),
          onTap: () => _toggleSpan(week),
        ),
        AppChoiceChip(
          label: 'Month ${DateFormat('MMM y').format(_month)}',
          selected: _draft.containsSpan(month),
          onTap: () => _toggleSpan(month),
        ),
        AppChoiceChip(
          label: 'Year ${_month.year}',
          selected: _draft.containsSpan(year),
          onTap: () => _toggleSpan(year),
        ),
      ],
    );
  }

  Widget _selectedChips(AppColors c) {
    if (_draft.isEmpty) {
      return Text(
        'Tap days to add them.',
        style: AppTypography.labelMd.copyWith(color: c.onSurfaceTertiary),
      );
    }
    // Many separate days can make many chips; let that area scroll rather
    // than push the apply button off the sheet.
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 112),
      child: SingleChildScrollView(
        child: Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final span in _draft.spans)
              AppChoiceChip(
                label: spanLabel(span),
                selected: true,
                leading: Icon(Icons.close_rounded, size: 16, color: c.primary),
                onTap: () =>
                    setState(() => _draft = _draft.removeSpan(span)),
              ),
          ],
        ),
      ),
    );
  }
}