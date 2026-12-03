import 'package:clock/clock.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/v3_add_todo_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/time_sheets_harness.dart';
import 'golden_harness.dart';
import 'v3_todo_page_golden_test.dart' show todoGoldenOverrides;

/// Add a to-do (`V3.8d`): one golden a frame at 393 and 320.
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  final cases = <String, Widget>{
    // 486:33171
    'v3_add_todo_general': const V3AddTodoSheet(
      initialListId: 'list_general',
      initialText: 'Buy Lyla and Cabo’s food',
    ),
    // 486:33197
    'v3_add_todo_a_list': const V3AddTodoSheet(
      initialListId: 'list_groceries',
      initialText: 'Lyla and Cabo’s food',
    ),
  };
  for (final e in cases.entries) {
    testWidgets(e.key, (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        e.key,
        timeSheetBackdrop(
          Align(alignment: Alignment.bottomCenter, child: e.value),
        ),
        widths: const [Size(393, 852), Size(320, 700)],
        textScales: const [1.0, 2.0],
        overrides: todoGoldenOverrides(V3MoreFixture.today()),
        clock: Clock.fixed(V3MoreFixture.now),
      );
    });
  }
}
