import 'package:clock/clock.dart';
import 'package:cove/v3/time/habits/v3_habit_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../v3/time/habits_harness.dart';
import '../v3/time/time_page_harness.dart';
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
}
