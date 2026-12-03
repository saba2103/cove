import 'package:clock/clock.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../v3/time/time_sheets_harness.dart';
import 'golden_harness.dart';

Future<void> _matrix(WidgetTester tester, String name, Widget sheet) =>
    v3ScreenGoldenMatrix(
      tester,
      name,
      timeSheetBackdrop(sheet),
      widths: const [Size(320, 852), Size(411, 852), Size(840, 852)],
      textScales: const [1.0],
      overrides: timeSheetOverrides(),
      clock: Clock.fixed(V3TimeFixture.now),
    );

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('Calendar 5, Plan sheet (486:28588)', (tester) async {
    await _matrix(tester, 'v3_plan_sheet', planSheetFor('plan_call_amma'));
  });

  testWidgets('Calendar 6, Routine sheet (486:28637)', (tester) async {
    await _matrix(tester, 'v3_routine_sheet', routineSheetFor('re_walk'));
  });

  testWidgets('Routine sheet, Evening walk, yours (486:31426)', (tester) async {
    await _matrix(
      tester,
      'v3_routine_sheet_yours',
      routineSheetFor('re_walk', fromList: true),
    );
  });
}
