// Issue #161: Period details shows totals, where it went, and the
// transactions inside the selected period only, and follows the
// amounts-hidden setting for its own money card.

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fuata/data/mock/mock_repositories.dart';
import 'package:fuata/domain/logic/period_label.dart';
import 'package:fuata/domain/logic/summary.dart';
import 'package:fuata/domain/models/money.dart';
import 'package:fuata/domain/models/period_selection.dart';
import 'package:fuata/domain/models/settings.dart';
import 'package:fuata/domain/models/transaction.dart';
import 'package:fuata/domain/models/unit.dart';
import 'package:fuata/ui/providers/app_providers.dart';
import 'package:fuata/ui/providers/period_providers.dart';
import 'package:fuata/ui/screens/period_details_screen.dart';
import 'package:fuata/ui/theme/app_theme.dart';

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

MoneyTransaction _spent(int minor, DateTime at, {String? to}) =>
    MoneyTransaction(
      id: 't${at.microsecondsSinceEpoch}',
      unitId: 'cash',
      type: TxType.spent,
      amountMinor: -minor,
      counterparty: to,
      occurredAt: at,
      createdAt: at,
      status: TxStatus.confirmed,
    );

PeriodStatsData _data(PeriodSelection selection, {bool withTx = true}) =>
    PeriodStatsData(
      currencyCode: 'KES',
      stats: PeriodStats.build(
        all: withTx
            ? [
          _spent(10000, DateTime(2026, 11, 1, 10), to: 'Kiosk'), // before
          _spent(20000, DateTime(2026, 11, 2, 9), to: 'Naivas'), // inside
          _spent(5000, DateTime(2026, 11, 3, 9), to: 'Matatu'), // after
        ]
            : const [],
        units: [_cash(100000)],
        selection: selection,
      ),
    );

Future<void> _pump(
    WidgetTester tester, {
      required bool hidden,
      required PeriodSelection selection,
      bool withTx = true,
    }) async {
  // Tall enough that the lazy ListView builds every section.
  tester.view.physicalSize = const Size(800, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final settings = MockSettingsRepository();
  await settings.updateSettings(
    AppSettings.defaults.copyWith(amountsHidden: hidden),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(settings),
        periodStatsProvider.overrideWithValue(
          AsyncValue.data(_data(selection, withTx: withTx)),
        ),
        allUnitsProvider.overrideWith((ref) => Stream.value([_cash(100000)])),
        allCategoriesProvider.overrideWith((ref) => Stream.value(const [])),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const PeriodDetailsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the period, its money and only its transactions', (
      tester,
      ) async {
    final selection = PeriodSelection.day(_mon);
    await _pump(tester, hidden: false, selection: selection);

    expect(find.text('Period details'), findsOneWidget);
    // A single day is named "Mon, 2 Nov" in the screen header, and
    // GroupedList heads that day's rows with the same text: two matches.
    expect(find.text(periodLabel(selection)), findsNWidgets(2));
    expect(find.text('Your money'), findsOneWidget);
    // 1,000 - 100 before the period = 900 at the start; 200 spent; 700 after.
    expect(find.text(friendlyMoney(90000, 'KES')), findsOneWidget);
    expect(find.text(friendlyMoney(70000, 'KES')), findsOneWidget);
    expect(find.text('Where it went'), findsOneWidget);
    expect(find.text('Transactions'), findsOneWidget);

    // Inside the period: named in the ranked list and in the day's rows.
    expect(find.text('Naivas'), findsWidgets);
    // Outside it, on either side: nowhere on the screen.
    expect(find.text('Kiosk'), findsNothing);
    expect(find.text('Matatu'), findsNothing);
  });

  testWidgets('the money card follows the amounts-hidden setting', (
      tester,
      ) async {
    await _pump(
      tester,
      hidden: true,
      selection: PeriodSelection.day(_mon),
    );

    expect(find.text(friendlyMoney(90000, 'KES')), findsNothing);
    expect(find.text(friendlyMoney(70000, 'KES')), findsNothing);
    expect(find.text(kHiddenAmountMask), findsWidgets);
    expect(find.text('At the start'), findsOneWidget);
  });

  testWidgets('says so when nothing happened on the picked days', (
      tester,
      ) async {
    await _pump(
      tester,
      hidden: false,
      selection: PeriodSelection.day(_mon),
      withTx: false,
    );

    expect(find.text('Nothing happened on these days.'), findsOneWidget);
    expect(find.text('Your money'), findsNothing);
    expect(find.text('Transactions'), findsNothing);
  });

  testWidgets('explains that After includes the gaps between days', (
      tester,
      ) async {
    final gappy = PeriodSelection.day(_mon).addDay(DateTime(2026, 11, 4));
    await _pump(tester, hidden: false, selection: gappy);

    expect(find.text('2 days picked'), findsOneWidget);
    expect(find.textContaining('days in between'), findsOneWidget);
  });

  testWidgets('has a calendar button that opens the day picker', (
      tester,
      ) async {
    await _pump(tester, hidden: false, selection: PeriodSelection.day(_mon));

    await tester.tap(find.byTooltip('Pick days'));
    await tester.pumpAndSettle();

    // The sheet's own title; the screen's header is not "Pick days".
    expect(find.text('Pick days'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);
  });
}