import 'package:clock/clock.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/calendar_day_harness.dart';
import 'golden_harness.dart';

Future<void> _matrix(
  WidgetTester tester,
  String name, {
  V3CalendarWho who = V3CalendarWho.together,
  V3CalendarShow show = V3CalendarShow.all,
  bool openEarlier = false,
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs(show: show));
  await v3ScreenGoldenMatrix(
    tester,
    name,
    V3CalendarDayPage(
      hasBottomNav: false,
      initialEarlierOpen: openEarlier ? true : null,
    ),
    // Tall views so the whole page is in the image (rule 10 compare).
    widths: const [Size(320, 2600), Size(411, 2600), Size(840, 2600)],
    textScales: const [1.0],
    overrides: calendarDayOverrides(who: who),
    clock: Clock.fixed(V3TimeFixture.now),
  );
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('1. Day, Both (486:26393)', (tester) async {
    await _matrix(tester, 'v3_calendar_day_both');
  });

  testWidgets('8. Day, You (486:28810)', (tester) async {
    await _matrix(tester, 'v3_calendar_day_you', who: V3CalendarWho.viewer);
  });

  testWidgets('17. Day, Plans only (486:30704)', (tester) async {
    await _matrix(
      tester,
      'v3_calendar_day_plans_only',
      show: const V3CalendarShow(habits: false, routines: false),
    );
  });

  testWidgets('4. Day, earlier today open (486:27468)', (tester) async {
    await _matrix(tester, 'v3_calendar_day_earlier_open', openEarlier: true);
  });
}
