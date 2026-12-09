import 'package:clock/clock.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/calendar_day_harness.dart';
import '../v3/time/day_went_harness.dart';
import 'golden_harness.dart';

// V3.17c (entry 54): a later day (692:41536) and a past day (692:41599).

Future<void> _matrix(
  WidgetTester tester,
  String name,
  DateTime day, {
  V3TimeSources? sources,
  V3CalendarWho who = V3CalendarWho.together,
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs());
  await v3ScreenGoldenMatrix(
    tester,
    name,
    V3CalendarDayPage(hasBottomNav: false, initialDay: day),
    widths: const [Size(320, 1600), Size(393, 1600)],
    textScales: const [1.0],
    overrides: calendarDayOverrides(
      who: who,
      sources: sources == null ? null : AsyncValue.data(sources),
    ),
    clock: Clock.fixed(V3TimeFixture.now),
  );
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('a later day, Together (692:41536)', (tester) async {
    await _matrix(tester, 'v3_day_later_together', kLaterDay);
  });

  testWidgets('a past day, Together (692:41599)', (tester) async {
    await _matrix(
      tester,
      'v3_day_past_together',
      kPastDay,
      sources: wentFrameSources(),
    );
  });

  testWidgets('a past day, Ancy’s view', (tester) async {
    await _matrix(
      tester,
      'v3_day_past_ancy',
      kPastDay,
      sources: wentFrameSources(),
      who: V3CalendarWho.partner,
    );
  });
}
