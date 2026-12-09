// V3.17a: the Time tab is the calendar's Day view. Today (Together and
// Saba's view) and day one (NO-FRAME), at 393 and 320 wide.
import 'package:clock/clock.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/v3_time_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/calendar_day_harness.dart';
import '../v3/time/time_page_harness.dart';
import 'golden_harness.dart';

const List<Size> _widths = [Size(393, 2600), Size(320, 2800)];

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(calendarPrefs());
  });

  testWidgets('Time tab, today, Together (692:33260)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_time_tab_together',
      const V3TimeTab(),
      widths: _widths,
      textScales: const [1.0],
      overrides: calendarDayOverrides(),
      clock: Clock.fixed(kTimePageNow),
    );
  });

  testWidgets("Time tab, today, Saba's view (692:35861)", (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_time_tab_saba',
      const V3TimeTab(),
      widths: _widths,
      textScales: const [1.0],
      overrides: calendarDayOverrides(who: V3CalendarWho.viewer),
      clock: Clock.fixed(kTimePageNow),
    );
  });

  testWidgets('Time tab, day one (NO-FRAME, from 692:42650)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_time_tab_day_one',
      const V3TimeTab(),
      widths: const [Size(393, 852), Size(320, 568)],
      overrides: calendarDayOverrides(
        sources: AsyncValue.data(V3TimeFixture.dayOne().toSources()),
      ),
      clock: Clock.fixed(kTimePageNow),
    );
  });
}
