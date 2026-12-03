import 'package:clock/clock.dart';
import 'package:cove/v3/time/routines/routines_data.dart';
import 'package:cove/v3/time/routines/v3_routine_form.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_bought.dart';
import 'package:cove/v3/time/time_bought/time_bought_words.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../v3/time/routines_harness.dart';
import '../v3/time/time_sheets_harness.dart';
import 'golden_harness.dart';

Future<void> _matrix(
  WidgetTester tester,
  String name,
  Widget screen, {
  double height = 852,
  TimeBought timeBought = const TimeBought([]),
}) => v3ScreenGoldenMatrix(
  tester,
  name,
  screen,
  widths: [Size(320, height), Size(411, height), Size(840, height)],
  textScales: const [1.0],
  overrides: routinesOverrides(timeBought: timeBought),
  clock: Clock.fixed(V3TimeFixture.now),
);

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('Routines (486:31291)', (tester) async {
    // Tall so the whole page is in the image (rule 10 compare), with the
    // Time bought block at the foot (V3.7j).
    await _matrix(
      tester,
      'v3_routines',
      const V3RoutinesPage(hasBottomNav: false),
      height: 1900,
      timeBought: timeBoughtFromRows(V3TimeFixture.today().bills),
    );
  });

  testWidgets('New routine, empty', (tester) async {
    await _matrix(
      tester,
      'v3_routine_form_new',
      timeSheetBackdrop(const V3RoutineForm()),
      height: 965,
    );
  });

  testWidgets('New routine, filled (486:31760)', (tester) async {
    await _matrix(
      tester,
      'v3_routine_form_filled',
      timeSheetBackdrop(
        const V3RoutineForm(
          initialDraft: RoutineDraft(
            name: 'Take out the recycling',
            howOften: RoutineHowOften.someDays,
            days: [2, 5],
          ),
        ),
      ),
      height: 965,
    );
  });
}
