// Issue #160: the Activity period strip shows start, after and spent for
// the selected period, opens Period details from "More", and hides every
// amount while "Hide amounts in the app" is on.

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fuata/data/mock/mock_repositories.dart';
import 'package:fuata/domain/logic/summary.dart';
import 'package:fuata/domain/models/money.dart';
import 'package:fuata/domain/models/period_selection.dart';
import 'package:fuata/domain/models/settings.dart';
import 'package:fuata/domain/models/transaction.dart';
import 'package:fuata/domain/models/unit.dart';
import 'package:fuata/ui/providers/app_providers.dart';
import 'package:fuata/ui/providers/period_providers.dart';
import 'package:fuata/ui/theme/app_theme.dart';
import 'package:fuata/widgets/activity/period_strip.dart';

final _mon = DateTime(2026, 11, 2);

MoneyUnit _cash(int opening) => MoneyUnit(
  id: 'cash',
  name: 'Cash',
  kind: UnitKind.cash,
  currencyCode: 'KES',
  iconEmoji: '💵',
  color: const Color(0xFF000000),
  openingBalanceMinor: opening,
  sortOrder: 0,
  createdAt: DateTime(2026, 1, 1),
);

MoneyTransaction _spent(int minor, DateTime at) => MoneyTransaction(
  id: 't${at.microsecondsSinceEpoch}',
  unitId: 'cash',
  type: TxType.spent,
  amountMinor: -minor,
  occurredAt: at,
  createdAt: at,
  status: TxStatus.confirmed,
);

PeriodStatsData _data(PeriodSelection selection) => PeriodStatsData(
  currencyCode: 'KES',
  stats: PeriodStats.build(
    all: [
      _spent(10000, DateTime(2026, 11, 1, 10)), // before the period
      _spent(20000, DateTime(2026, 11, 2, 9)), // Monday, inside
    ],
    units: [_cash(100000)],
    selection: selection,
  ),
);

Future<void> _pump(
    WidgetTester tester, {
      required bool hidden,
      required PeriodSelection selection,
      VoidCallback? onMore,
    }) async {
  final settings = MockSettingsRepository();
  await settings.updateSettings(
    AppSettings.defaults.copyWith(amountsHidden: hidden),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(settings),
        periodStatsProvider.overrideWithValue(
          AsyncValue.data(_data(selection)),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: PeriodStrip(onMore: onMore ?? () {})),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows starting, after and spent for the period', (tester) async {
    await _pump(tester, hidden: false, selection: PeriodSelection.day(_mon));

    expect(find.text('Starting'), findsOneWidget);
    expect(find.text('After'), findsOneWidget);
    expect(find.text('Spent'), findsOneWidget);
    // 1,000 - 100 before the period = 900 at the start; 200 spent; 700 after.
    // Built with the app's own formatter: the symbol comes from intl's
    // en_US data ("KES"), so it must not be hardcoded here.
    expect(find.text(friendlyMoney(90000, 'KES')), findsOneWidget);
    expect(find.text(friendlyMoney(20000, 'KES')), findsOneWidget);
    expect(find.text(friendlyMoney(70000, 'KES')), findsOneWidget);
  });

  testWidgets('no amount survives while amounts are hidden', (tester) async {
    await _pump(tester, hidden: true, selection: PeriodSelection.day(_mon));

    final symbol = currencySymbol('KES').trim();
    expect(find.textContaining(symbol), findsNothing);
    expect(find.textContaining('900'), findsNothing);
    expect(find.textContaining('200'), findsNothing);
    expect(find.textContaining('700'), findsNothing);
    expect(find.text(kHiddenAmountMask), findsNWidgets(3));
    // The labels are not amounts and stay.
    expect(find.text('Spent'), findsOneWidget);
  });

  testWidgets('More calls onMore', (tester) async {
    var taps = 0;
    await _pump(
      tester,
      hidden: false,
      selection: PeriodSelection.day(_mon),
      onMore: () => taps++,
    );

    await tester.tap(find.text('More'));
    expect(taps, 1);
  });

  testWidgets('draws nothing when no days are selected', (tester) async {
    await _pump(tester, hidden: false, selection: PeriodSelection.empty);

    expect(find.text('Starting'), findsNothing);
    expect(find.text('More'), findsNothing);
  });
}