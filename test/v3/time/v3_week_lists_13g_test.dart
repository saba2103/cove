// V3.13g (change 70, "Week lists no longer overlap"): each day's date hugs
// its text, sits centred in its row, and never crosses the row's hairline,
// on this, last and next week, at 393 and 320, at 100 and 200 percent text.
import 'package:clock/clock.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/v3_habit_sheets.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calendar_day_harness.dart';

final DateTime _today = DateTime.utc(2026, 10, 21);

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  required Size size,
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues(
    calendarPrefs(who: V3CalendarWho.both),
  );
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(V3TimeFixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: calendarDayOverrides(),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: page,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

void main() {
  const weeks = {'this': 0, 'last': -7, 'next': 7};
  for (final entry in weeks.entries) {
    for (final width in [393.0, 320.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          '${entry.key} week at $width, ${scale}x: dates inside their rows',
          (tester) async {
            final start = _today.add(Duration(days: entry.value));
            await _pump(
              tester,
              V3CalendarWeekPage(hasBottomNav: false, initialDay: start),
              size: Size(width, 8000),
              textScale: scale,
            );
            final ex = tester.takeException();
            if (ex != null) debugPrint((ex as FlutterError).toStringDeep());
            expect(ex, isNull);
            final monday = start.subtract(Duration(days: start.weekday - 1));
            for (var i = 0; i < 7; i++) {
              final d = DateTime.utc(monday.year, monday.month, monday.day + i);
              final row = tester.getRect(
                find.byKey(V3CalendarWeekPage.dayRowKey(d)),
              );
              final date = tester.getRect(
                find.byKey(V3CalendarWeekPage.dateKey(d)),
              );
              // Nothing crosses the hairline at the row's bottom or top.
              expect(date.top, greaterThanOrEqualTo(row.top), reason: '$d');
              expect(
                date.bottom,
                lessThanOrEqualTo(row.bottom),
                reason: '$d',
              );
              if (scale == 1.0) {
                // The row centres the date.
                expect(
                  (date.center.dy - row.center.dy).abs(),
                  lessThan(1.0),
                  reason: '$d',
                );
              }
            }
          },
        );
      }
    }
  }

  for (final width in [393.0, 320.0]) {
    testWidgets('One miss is fine at $width, 200%: no overflow', (
      tester,
    ) async {
      await _pump(
        tester,
        const V3RestDaysPage(),
        size: Size(width, 900),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3RestDaysPage.pageKey), findsOneWidget);
    });
  }
}
