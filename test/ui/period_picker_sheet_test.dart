// Issue #162: the calendar sheet. Tap days to add or remove them, or pick
// a whole week, month or year; chips show what is selected; nothing is
// applied until the apply button.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fuata/domain/models/period_selection.dart';
import 'package:fuata/ui/theme/app_theme.dart';
import 'package:fuata/widgets/sheets/period_picker_sheet.dart';

// 2 Nov 2026 is a Monday; "today" is two days later so November is the
// current month and the next-month arrow has nowhere to go.
final _mon = DateTime(2026, 11, 2);
final _today = DateTime(2026, 11, 4);

PeriodSelection? _result;
bool _closed = false;

Future<void> _open(
    WidgetTester tester, {
      required PeriodSelection initial,
    }) async {
  _result = null;
  _closed = false;
  // Tall enough that nothing in the sheet needs scrolling.
  tester.view.physicalSize = const Size(800, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                _result = await showPeriodPickerSheet(
                  context,
                  initial: initial,
                  today: _today,
                );
                _closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

FilledButton _apply(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byType(FilledButton));

void main() {
  testWidgets('opens on the selection: its month, a chip, a count', (
      tester,
      ) async {
    await _open(tester, initial: PeriodSelection.day(_mon));

    expect(find.text('Pick days'), findsOneWidget);
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text('Mon, 2 Nov'), findsOneWidget); // the chip
    expect(find.text('Show 1 day'), findsOneWidget);
  });

  testWidgets('Mon, add Sun, add Tue, remove Mon', (tester) async {
    await _open(tester, initial: PeriodSelection.day(_mon));

    await tester.tap(find.text('1')); // Sunday
    await tester.tap(find.text('3')); // Tuesday
    await tester.tap(find.text('2')); // Monday again: removes it
    await tester.pumpAndSettle();

    expect(find.text('Sun, 1 Nov'), findsOneWidget);
    expect(find.text('Tue, 3 Nov'), findsOneWidget);
    expect(find.text('Mon, 2 Nov'), findsNothing);
    expect(find.text('Show 2 days'), findsOneWidget);

    await tester.tap(find.text('Show 2 days'));
    await tester.pumpAndSettle();

    expect(_closed, isTrue);
    expect(
      _result,
      PeriodSelection.day(DateTime(2026, 11, 1)).addDay(DateTime(2026, 11, 3)),
    );
  });

  testWidgets('tapping a chip removes that run of days', (tester) async {
    await _open(
      tester,
      initial: PeriodSelection.day(DateTime(2026, 11, 1)).addDay(
        DateTime(2026, 11, 3),
      ),
    );

    await tester.tap(find.text('Sun, 1 Nov'));
    await tester.pumpAndSettle();

    expect(find.text('Sun, 1 Nov'), findsNothing);
    expect(find.text('Tue, 3 Nov'), findsOneWidget);
    expect(find.text('Show 1 day'), findsOneWidget);
  });

  testWidgets('a whole week is picked and unpicked from its chip', (
      tester,
      ) async {
    await _open(tester, initial: PeriodSelection.day(_mon));

    await tester.tap(find.text('Week 2 – 8 Nov'));
    await tester.pumpAndSettle();
    expect(find.text('Show 7 days'), findsOneWidget);

    await tester.tap(find.text('Week 2 – 8 Nov'));
    await tester.pumpAndSettle();
    expect(_apply(tester).onPressed, isNull);
    expect(find.text('Pick some days'), findsOneWidget);
    expect(find.text('Tap days to add them.'), findsOneWidget);
  });

  testWidgets('a whole month and a whole year', (tester) async {
    await _open(tester, initial: PeriodSelection.day(_mon));

    await tester.tap(find.text('Month Nov 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Show 30 days'), findsOneWidget);

    await tester.tap(find.text('Year 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Show 365 days'), findsOneWidget);
  });

  testWidgets('Clear empties the draft and disables apply', (tester) async {
    await _open(tester, initial: PeriodSelection.day(_mon));

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    expect(_apply(tester).onPressed, isNull);
    expect(find.text('Tap days to add them.'), findsOneWidget);
  });

  testWidgets('cannot go past the current month, can go back', (tester) async {
    await _open(tester, initial: PeriodSelection.day(_mon));

    IconButton next() => tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
    );
    expect(next().onPressed, isNull);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();

    expect(find.text('October 2026'), findsOneWidget);
    expect(next().onPressed, isNotNull);
  });

  testWidgets('dismissing without applying leaves the selection alone', (
      tester,
      ) async {
    await _open(tester, initial: PeriodSelection.day(_mon));

    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();
    // Tap the scrim above the sheet to dismiss it.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(_closed, isTrue);
    expect(_result, isNull);
  });
}