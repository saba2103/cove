// V3.17b: calendar type sizes (changes 31, 38, 75), read from the rendered
// text: events 14, routines 13, month dates 16, week-strip dates 17.
import 'package:clock/clock.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calendar_day_harness.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs());
  const size = Size(393, 2600);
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

RenderParagraph _para(WidgetTester tester, Finder f) =>
    tester.renderObject<RenderParagraph>(f.first);

TextStyle _style(WidgetTester tester, Finder f) =>
    _para(tester, f).text.style!;

/// The size on screen: the style's size through the paragraph's scaler.
double _shown(WidgetTester tester, Finder f) {
  final p = _para(tester, f);
  return p.textScaler.scale(p.text.style!.fontSize!);
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  final today = DateTime.utc(2026, 10, 21);
  final fri = DateTime.utc(2026, 10, 23);

  testWidgets('Day: plan 14 SemiBold, habit 14 Medium, routine 13, '
      'week-strip date 17', (tester) async {
    await _pump(tester, const V3CalendarDayPage(hasBottomNav: false));

    final plan = _style(tester, find.text('Call with Amma'));
    expect(plan.fontSize, 14);
    expect(plan.fontWeight, FontWeight.w600);
    expect(plan.fontFamily, V3Text.uiFamily);

    final habit = _style(tester, find.text('Read before bed'));
    expect(habit.fontSize, 14);
    expect(habit.fontWeight, FontWeight.w500);

    final routine = _style(tester, find.text('Lights out'));
    expect(routine.fontSize, 13);
    expect(routine.fontWeight, FontWeight.w500);

    final date = _style(
      tester,
      find.descendant(
        of: find.byKey(V3CalendarDayPage.dayKey(today)),
        matching: find.text('21'),
      ),
    );
    expect(date.fontSize, 17);
    expect(date.fontFamily, V3Text.monoFamily);
    final letter = _style(
      tester,
      find.descendant(
        of: find.byKey(V3CalendarDayPage.dayKey(today)),
        matching: find.text('W'),
      ),
    );
    expect(letter.fontSize, 12);
  });

  testWidgets('Week: birthday and plan titles 14 SemiBold', (tester) async {
    await _pump(tester, const V3CalendarWeekPage(hasBottomNav: false));
    final birthday = _style(tester, find.text("Riya's birthday"));
    expect(birthday.fontSize, 14);
    expect(birthday.fontWeight, FontWeight.w600);
    final plan = _style(tester, find.text('Call with Amma'));
    expect(plan.fontSize, 14);
    expect(plan.fontWeight, FontWeight.w600);
  });

  testWidgets('Month: dates mono 16, the selected day 14 events', (
    tester,
  ) async {
    await _pump(tester, const V3CalendarMonthPage(hasBottomNav: false));
    final date = _style(
      tester,
      find.descendant(
        of: find.byKey(V3CalendarMonthPage.cellKey(fri)),
        matching: find.text('23'),
      ),
    );
    expect(date.fontSize, 16);
    expect(date.fontFamily, V3Text.monoFamily);

    await tester.tap(find.byKey(V3CalendarMonthPage.cellKey(fri)));
    await tester.pumpAndSettle();
    expect(_style(tester, find.text("Riya's birthday")).fontSize, 14);
  });

  testWidgets('sizes follow the text-scale setting (200 percent)', (
    tester,
  ) async {
    await _pump(
      tester,
      const V3CalendarDayPage(hasBottomNav: false),
      textScale: 2,
    );
    expect(_shown(tester, find.text('Call with Amma')), 28);
    expect(_shown(tester, find.text('Lights out')), 26);
    expect(tester.takeException(), isNull);
  });
}
