import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/add_plan/add_plan_data.dart';
import 'package:cove/v3/time/add_plan/v3_add_plan_flow.dart';
import 'package:cove/v3/time/add_plan/v3_pick_a_day_sheet.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../v3/time/add_plan_harness.dart';
import '../v3/time/time_page_harness.dart';
import '../v3/time/time_sheets_harness.dart';
import 'golden_harness.dart';

Future<void> _matrix(
  WidgetTester tester,
  String name,
  Widget sheet, {
  V3TimeSources? sources,
}) => v3ScreenGoldenMatrix(
  tester,
  name,
  timeSheetBackdrop(sheet),
  widths: const [Size(320, 852), Size(411, 852), Size(840, 852)],
  textScales: const [1.0],
  overrides: addPlanOverrides(sources: sources),
  clock: Clock.fixed(V3TimeFixture.now),
);

const _name = 'Coffee with Meera and Arjun';

/// The fixture plus a plan for both that fills Fri 23 (the clash frame).
V3TimeSources _busyFriday() => timeSourcesWith(
  plans: [
    ...V3TimeFixture.today().plans,
    LocalCalendarEvent(
      id: 'plan_dinner',
      homeId: V3TimeFixture.homeId,
      title: "Dinner at Riya and Karan's",
      startTime: DateTime(2026, 10, 23, 6),
      endTime: DateTime(2026, 10, 23, 23),
      isAllDay: false,
      createdAt: DateTime(2026, 10, 1),
      createdBy: V3TimeFixture.youId,
      owner: 'both',
    ),
  ],
);

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('Add plan, 1 What (486:29787)', (tester) async {
    await _matrix(
      tester,
      'v3_add_plan_what',
      const V3AddPlanFlow(initialName: _name),
    );
  });

  testWidgets('Add plan, 2 When, once (486:29844)', (tester) async {
    await _matrix(
      tester,
      'v3_add_plan_when_once',
      const V3AddPlanFlow(
        initialName: _name,
        initialStep: V3AddPlanStep.when,
      ),
    );
  });

  testWidgets('Add plan, 4 When, repeats (486:30093)', (tester) async {
    await _matrix(
      tester,
      'v3_add_plan_when_repeats',
      V3AddPlanFlow(
        initialName: 'Clean the bathroom',
        initialStep: V3AddPlanStep.when,
        initialWho: AddPlanWho.you,
        initialRepeat: AddPlanRepeat.weekly,
        initialDay: DateTime(2026, 10, 25),
      ),
    );
  });

  testWidgets('Add plan, 3 Pick a day (486:29895)', (tester) async {
    await _matrix(
      tester,
      'v3_add_plan_pick_a_day',
      V3PickADaySheet(
        initial: AddPlanSlot(
          day: DateTime.utc(2026, 10, 23),
          startMinute: 19 * 60,
          endMinute: 21 * 60,
        ),
        who: AddPlanWho.both,
      ),
    );
  });

  testWidgets('Add plan, Clash (486:31241)', (tester) async {
    await _matrix(
      tester,
      'v3_add_plan_clash',
      V3AddPlanFlow(
        initialName: _name,
        initialStep: V3AddPlanStep.clash,
        initialDay: DateTime(2026, 10, 23),
      ),
      sources: _busyFriday(),
    );
  });
}
