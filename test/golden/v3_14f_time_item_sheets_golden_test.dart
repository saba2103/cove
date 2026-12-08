import 'package:clock/clock.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/sheets/v3_routine_sheet.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../v3/time/habits_harness.dart';
import '../v3/time/time_page_harness.dart';
import '../v3/time/time_sheets_harness.dart';
import 'golden_harness.dart';

/// V3.14f goldens at 393 and 320: the Habit view (692:40063 Morning walk) and
/// Edit habit (692:42410), the Routine view (692:39034 Evening walk, yours)
/// and Edit routine (692:42355), the Plan view (692:35666 Call with Amma) and
/// Edit plan (NO-FRAME).
void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  const widths = [Size(393, 852), Size(320, 568)];
  const behind = ColoredBox(color: V3Colors.bg);

  Future<void> sheet(
    WidgetTester tester,
    String name,
    V3ItemPage page,
    List<Override> overrides, {
    Key? pencil,
  }) => v3ScreenGoldenMatrix(
    tester,
    name,
    V3ToastHost(
      child: V3ItemSheetPreview(background: behind, page: page),
    ),
    widths: widths,
    textScales: const [1.0],
    overrides: overrides,
    clock: Clock.fixed(kTimePageNow),
    onCapture: (t, path, _, _) async {
      // A photo avatar's NetworkImage fails to its initial in tests; let the
      // error land so the first width does not catch it blank.
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      if (pencil != null) {
        await t.tap(find.byKey(pencil));
        await t.pumpAndSettle();
      }
      await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
      await t.pumpWidget(const SizedBox());
    },
  );

  V3ItemPage walk() => V3HabitItem.page('h_walk', name: 'Morning walk');
  V3ItemPage routine() => V3RoutineItem.page(
    're_walk',
    name: 'Evening walk, Lyla and Cabo',
    fromList: true,
  );
  V3ItemPage plan() =>
      V3PlanSheetItem.page('plan_call_amma', name: 'Call with Amma');

  testWidgets('Habit view, Morning walk', (tester) async {
    await sheet(tester, 'v3_14f_habit_view', walk(), habitsOverrides());
  });

  testWidgets('Edit habit, Morning walk', (tester) async {
    await sheet(
      tester,
      'v3_14f_edit_habit',
      walk(),
      habitsOverrides(),
      pencil: V3HabitView.editKey,
    );
  });

  testWidgets('Routine view, Evening walk (yours)', (tester) async {
    await sheet(tester, 'v3_14f_routine_view', routine(), timeSheetOverrides());
  });

  testWidgets('Edit routine, Evening walk', (tester) async {
    await sheet(
      tester,
      'v3_14f_edit_routine',
      routine(),
      timeSheetOverrides(),
      pencil: V3RoutineSheet.editKey,
    );
  });

  testWidgets('Plan view, Call with Amma', (tester) async {
    await sheet(tester, 'v3_14f_plan_view', plan(), timeSheetOverrides());
  });

  testWidgets('Edit plan, Call with Amma', (tester) async {
    await sheet(
      tester,
      'v3_14f_edit_plan',
      plan(),
      timeSheetOverrides(),
      pencil: V3PlanSheet.editKey,
    );
  });
}
