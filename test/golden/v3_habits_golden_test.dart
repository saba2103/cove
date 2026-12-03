import 'package:clock/clock.dart';
import 'package:cove/v3/time/habits/habit_form_data.dart';
import 'package:cove/v3/time/habits/habit_sticks.dart';
import 'package:cove/v3/time/habits/v3_habit_form.dart';
import 'package:cove/v3/time/habits/v3_habit_page.dart';
import 'package:cove/v3/time/habits/v3_habit_sticks_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../v3/time/habits_harness.dart';
import '../v3/time/time_page_harness.dart';
import '../v3/time/time_sheets_harness.dart';
import 'golden_harness.dart';

Future<void> _matrix(
  WidgetTester tester,
  String name,
  Widget screen, {
  required double height,
}) => v3ScreenGoldenMatrix(
  tester,
  name,
  screen,
  widths: [Size(320, height), Size(411, height), Size(840, height)],
  textScales: const [1.0],
  overrides: habitsOverrides(),
  clock: Clock.fixed(kTimePageNow),
);

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  // Tall so each whole page is in the image (rule 10 compare).
  testWidgets('Habits (486:32157)', (tester) async {
    await _matrix(
      tester,
      'v3_habits',
      const V3HabitsPage(hasBottomNav: false),
      height: 1474,
    );
  });

  testWidgets('Habit, Morning walk (486:32418)', (tester) async {
    await _matrix(
      tester,
      'v3_habit_morning_walk',
      const V3HabitPage(habitId: 'h_walk', hasBottomNav: false),
      height: 1341,
    );
  });

  testWidgets('Habit, Gym (486:32590)', (tester) async {
    await _matrix(
      tester,
      'v3_habit_gym',
      const V3HabitPage(habitId: 'h_gym', hasBottomNav: false),
      height: 1177,
    );
  });

  const stretch = HabitFormDraft(name: 'Stretch');

  testWidgets('Add habit, Weekdays (486:32722)', (tester) async {
    await _matrix(
      tester,
      'v3_add_habit_weekdays',
      timeSheetBackdrop(const V3HabitForm(initialDraft: stretch)),
      height: 852,
    );
  });

  testWidgets('Add habit, Custom days (486:32808)', (tester) async {
    await _matrix(
      tester,
      'v3_add_habit_custom_days',
      timeSheetBackdrop(
        V3HabitForm(
          initialDraft: stretch.withOften(
            HabitOften.custom,
            whenTouched: false,
          ),
        ),
      ),
      height: 852,
    );
  });

  testWidgets('Add habit, Times a week (486:32884)', (tester) async {
    await _matrix(
      tester,
      'v3_add_habit_times_a_week',
      timeSheetBackdrop(
        V3HabitForm(
          initialDraft: const HabitFormDraft(
            name: 'Gym',
          ).withOften(HabitOften.timesAWeek, whenTouched: false),
        ),
      ),
      height: 852,
    );
  });

  testWidgets('Celebration, Habit sticks (486:32958)', (tester) async {
    await _matrix(
      tester,
      'v3_habit_sticks',
      V3HabitSticksPage(
        moment: HabitSticksMoment(
          habitId: 'h_walk',
          name: 'Morning walk',
          day: DateTime.utc(2026, 10, 21),
          partnerName: 'Ancy',
          together: 58,
        ),
        hasBottomNav: false,
      ),
      height: 852,
    );
  });
}
