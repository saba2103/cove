// V3.17b: calendar type sizes (events 14, month dates 16, week dates 17) at
// 393 and 320, and the Day view at 200 percent text.
import 'package:clock/clock.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/calendar_day_harness.dart';
import 'golden_harness.dart';

Future<void> _matrix(
  WidgetTester tester,
  String name,
  Widget page,
  double height, {
  List<double> textScales = const [1.0],
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs());
  await v3ScreenGoldenMatrix(
    tester,
    name,
    page,
    widths: [Size(320, height), Size(393, height)],
    textScales: textScales,
    overrides: calendarDayOverrides(),
    clock: Clock.fixed(V3TimeFixture.now),
  );
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('Day at 14 / 17 (692:33260)', (tester) async {
    await _matrix(
      tester,
      'v3_calendar_sizes_day',
      const V3CalendarDayPage(hasBottomNav: false),
      2600,
    );
  });

  testWidgets('Day at 200 percent text', (tester) async {
    await _matrix(
      tester,
      'v3_calendar_sizes_day',
      const V3CalendarDayPage(hasBottomNav: false),
      4400,
      textScales: const [2.0],
    );
  });

  testWidgets('Week at 14 (692:34010)', (tester) async {
    await _matrix(
      tester,
      'v3_calendar_sizes_week',
      const V3CalendarWeekPage(hasBottomNav: false),
      2200,
    );
  });

  testWidgets('Month at 16 (692:34319)', (tester) async {
    await _matrix(
      tester,
      'v3_calendar_sizes_month',
      const V3CalendarMonthPage(hasBottomNav: false),
      1400,
    );
  });

  testWidgets('Month at 200 percent text, 320 wide', (tester) async {
    await _matrix(
      tester,
      'v3_calendar_sizes_month',
      const V3CalendarMonthPage(hasBottomNav: false),
      2600,
      textScales: const [2.0],
    );
  });
}
