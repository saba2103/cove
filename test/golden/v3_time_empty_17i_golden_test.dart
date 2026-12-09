import 'package:clock/clock.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/calendar_day_harness.dart';
import '../v3/time/day_went_harness.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/routines_harness.dart';
import '../v3/time/v3_time_empty_17i_test.dart'
    show emptyWeekSources, failingPlansOverrides;
import 'golden_harness.dart';

// V3.17i (entry 54): the six empty and error lines (692:42650 to 692:42748)
// and Ancy's view sub-lines (692:41837, 692:41916, 692:41989).

const List<Size> _sizes = [Size(320, 1200), Size(393, 1200)];

Future<void> _matrix(
  WidgetTester tester,
  String name,
  Widget page, {
  List<Override>? overrides,
  V3TimeSources? sources,
  V3View who = V3View.together,
  List<Override> extra = const [],
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs());
  await v3ScreenGoldenMatrix(
    tester,
    name,
    page,
    widths: _sizes,
    textScales: const [1.0],
    overrides:
        overrides ??
        [
          ...calendarDayOverrides(
            who: who,
            sources: sources == null ? null : AsyncValue.data(sources),
            bills: const [],
          ),
          ...extra,
        ],
    clock: Clock.fixed(V3TimeFixture.now),
  );
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('an empty day (692:42650)', (tester) async {
    await _matrix(
      tester,
      'v3_time_empty_day',
      V3CalendarDayPage(hasBottomNav: false, initialDay: kLaterDay),
      sources: emptyWeekSources(),
    );
  });

  testWidgets('an empty week (692:42666)', (tester) async {
    await _matrix(
      tester,
      'v3_time_empty_week',
      V3CalendarWeekPage(
        hasBottomNav: false,
        initialDay: DateTime.utc(2026, 10, 28),
      ),
      sources: emptyWeekSources(),
    );
  });

  testWidgets('an empty month (692:42682)', (tester) async {
    await _matrix(
      tester,
      'v3_time_empty_month',
      V3CalendarMonthPage(
        hasBottomNav: false,
        initialDay: DateTime.utc(2026, 12, 9),
      ),
      sources: emptyWeekSources(),
    );
  });

  testWidgets('Routines, empty (692:42698)', (tester) async {
    final base = wentSources();
    await _matrix(
      tester,
      'v3_time_empty_routines',
      const V3RoutinesPage(hasBottomNav: false),
      overrides: [
        ...routinesOverrides(
          sources: V3TimeSources(
            routines: base.routines,
            routineEvents: [
              base.routineEvents.first.copyWith(
                owner: const Value(V3TimeFixture.youId),
              ),
            ],
          ),
        ),
        calendarViewOverride(V3View.partner),
      ],
    );
  });

  testWidgets('Habits, empty (692:42723)', (tester) async {
    await _matrix(
      tester,
      'v3_time_empty_habits',
      const V3HabitsPage(hasBottomNav: false, initialWho: V3View.partner),
      overrides: habitsOverrides(
        sources: V3TimeSources(
          habits: [habitRow('a', 'Stretch', startedOn: '2026-10-01')],
        ),
      ),
    );
  });

  testWidgets("Couldn't load (692:42748)", (tester) async {
    await _matrix(
      tester,
      'v3_time_couldnt_load',
      V3CalendarDayPage(
        hasBottomNav: false,
        initialDay: DateTime.utc(2026, 10, 21),
      ),
      extra: failingPlansOverrides(<int>[]),
    );
  });

  for (final (name, page) in [
    ('day', V3CalendarDayPage(hasBottomNav: false) as Widget),
    ('week', const V3CalendarWeekPage(hasBottomNav: false)),
    ('month', const V3CalendarMonthPage(hasBottomNav: false)),
  ]) {
    testWidgets("Ancy's $name", (tester) async {
      await _matrix(tester, 'v3_time_ancys_$name', page, who: V3View.partner);
    });
  }
}
