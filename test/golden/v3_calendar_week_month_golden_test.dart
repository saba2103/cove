import 'package:clock/clock.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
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
  V3CalendarWho who = V3CalendarWho.together,
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs());
  await v3ScreenGoldenMatrix(
    tester,
    name,
    page,
    // Tall views so the whole page is in the image (rule 10 compare).
    widths: [Size(320, height), Size(411, height), Size(840, height)],
    textScales: const [1.0],
    overrides: calendarDayOverrides(who: who),
    clock: Clock.fixed(V3TimeFixture.now),
  );
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('2. Week (486:26934)', (tester) async {
    await _matrix(
      tester,
      'v3_calendar_week_both',
      const V3CalendarWeekPage(hasBottomNav: false),
      2200,
    );
  });

  testWidgets('3. Month (486:27237)', (tester) async {
    await _matrix(
      tester,
      'v3_calendar_month_both',
      const V3CalendarMonthPage(hasBottomNav: false),
      1400,
    );
  });

  testWidgets('9. Week, You (486:29282)', (tester) async {
    await _matrix(
      tester,
      'v3_calendar_week_you',
      const V3CalendarWeekPage(hasBottomNav: false),
      2200,
      who: V3CalendarWho.viewer,
    );
  });

  testWidgets('10. Month, You (486:29576)', (tester) async {
    await _matrix(
      tester,
      'v3_calendar_month_you',
      const V3CalendarMonthPage(hasBottomNav: false),
      1400,
      who: V3CalendarWho.viewer,
    );
  });
}
