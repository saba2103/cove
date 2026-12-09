import 'package:clock/clock.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/calendar_day_harness.dart';
import '../v3/time/week_arrows_harness.dart';
import 'golden_harness.dart';

// V3.17d (entries 54 and 76): this week (692:34010), the week ahead
// (692:41660) and the week gone (692:41749), each with ‹ › on the label row.

Future<void> _matrix(
  WidgetTester tester,
  String name,
  DateTime? day,
  double height,
) async {
  SharedPreferences.setMockInitialValues(calendarPrefs());
  await v3ScreenGoldenMatrix(
    tester,
    name,
    V3CalendarWeekPage(hasBottomNav: false, initialDay: day),
    widths: [Size(320, height), Size(393, height)],
    textScales: const [1.0],
    overrides: calendarDayOverrides(sources: AsyncValue.data(weekSources())),
    clock: Clock.fixed(V3TimeFixture.now),
  );
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('this week (692:34010)', (tester) async {
    await _matrix(tester, 'v3_week_arrows_this', null, 1800);
  });

  testWidgets('next week (692:41660)', (tester) async {
    await _matrix(tester, 'v3_week_arrows_next', kWeekAhead, 1100);
  });

  testWidgets('last week (692:41749)', (tester) async {
    await _matrix(tester, 'v3_week_arrows_last', kWeekGone, 1100);
  });
}
