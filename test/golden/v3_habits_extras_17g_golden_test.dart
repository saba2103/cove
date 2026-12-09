// V3.17g goldens at 393 and 320: One miss is fine (692:42460), Habits with
// the Stopped list (692:42561), the stick card on Habits (692:42580) and on
// the Day view (692:42597). Edit habit (692:42410) and Edit routine
// (692:42355) are v3_14f_edit_habit and v3_14f_edit_routine.
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/habits/v3_habit_sheets.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../v3/time/calendar_day_harness.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/time_page_harness.dart';
import 'golden_harness.dart';

final DateTime _today = DateTime.utc(2026, 10, 21);

/// Morning walk kept every day from 17 Aug: day 66 is today.
V3TimeSources _sticks() {
  final from = DateTime.utc(2026, 8, 17);
  return V3TimeSources(
    habits: [
      habitRow(
        'h_s',
        'Morning walk',
        whenKind: 'morning',
        whenMinutes: 7 * 60,
        startedOn: isoDate(from),
      ),
    ],
    checkins: <LocalHabitCheckin>[
      for (var d = from; !d.isAfter(_today); d = addDays(d, 1))
        checkin('h_s', d, kYou),
    ],
  );
}

Future<void> _matrix(
  WidgetTester tester,
  String name,
  Widget screen,
  List<Override> overrides, {
  required double height,
}) => v3ScreenGoldenMatrix(
  tester,
  name,
  screen,
  widths: [Size(393, height), Size(320, height)],
  textScales: const [1.0],
  overrides: overrides,
  clock: Clock.fixed(kTimePageNow),
);

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('One miss is fine (692:42460)', (tester) async {
    await _matrix(
      tester,
      'v3_17g_rest_days',
      const V3RestDaysPage(member: kYou),
      habitsOverrides(sources: restSources(missed: {9})),
      height: 900,
    );
  });

  testWidgets('Habits with the Stopped list (692:42561)', (tester) async {
    await _matrix(
      tester,
      'v3_17g_habits_stopped',
      const V3HabitsPage(hasBottomNav: false),
      habitsOverrides(sources: stoppedSources()),
      height: 1800,
    );
  });

  testWidgets('the stick card on Habits (692:42580)', (tester) async {
    await _matrix(
      tester,
      'v3_17g_stick_habits',
      const V3HabitsPage(hasBottomNav: false),
      habitsOverrides(sources: _sticks()),
      height: 900,
    );
  });

  testWidgets('the stick card on the Day view (692:42597)', (tester) async {
    await _matrix(
      tester,
      'v3_17g_stick_day',
      const V3CalendarDayPage(hasBottomNav: false),
      calendarDayOverrides(sources: AsyncValue.data(_sticks())),
      height: 900,
    );
  });
}
