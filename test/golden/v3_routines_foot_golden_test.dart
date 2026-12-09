// V3.17e: Routines at the foot of Time (692:33794, 692:33798, 692:33799):
// the start of the day, mid-day and all done, at 393 and 320.
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/routines_foot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../v3/time/calendar_day_harness.dart';
import '../v3/time/routines_foot_harness.dart';
import '../v3/time/time_page_harness.dart';
import 'golden_harness.dart';

const List<Size> _widths = [Size(393, 260), Size(320, 260)];

Future<void> _golden(
  WidgetTester tester,
  String name, {
  required DateTime now,
  Set<String>? done,
}) async {
  final data = computeCalendarDay(
    inputs: calendarInputs(sources: routinesFootSources(done: done)),
    day: DateTime.utc(2026, 10, 21),
    now: now,
    who: V3CalendarWho.together,
  );
  await v3AtomGoldenMatrix(
    tester,
    name,
    () => V3RoutinesFoot(
      stops: data.routineStops,
      nowMinute: data.nowMinute,
      jobsAtHome: data.jobsAtHome,
      viewer: kTimePageHeader.viewer,
      partner: kTimePageHeader.partner,
      partnerName: 'Ancy',
      onAllRoutines: () {},
      onStop: (_) {},
      onAdd: () {},
    ),
    widths: _widths,
    padding: const EdgeInsets.symmetric(horizontal: 20),
  );
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('the start of the day', (tester) async {
    await _golden(
      tester,
      'v3_routines_foot_start',
      now: routinesFootNow(5, 30),
      done: const {},
    );
  });

  testWidgets('mid-day (6:30 PM, opens at next)', (tester) async {
    await _golden(
      tester,
      'v3_routines_foot_midday',
      now: routinesFootNow(18, 30),
    );
  });

  testWidgets('all done', (tester) async {
    await _golden(
      tester,
      'v3_routines_foot_all_done',
      now: routinesFootNow(23),
      done: kRoutinesToday.toSet(),
    );
  });
}
