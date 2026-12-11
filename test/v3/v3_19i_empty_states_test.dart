// V3.19i: Routines and Habits empty pages built like day one (change 68) at
// 200 percent on 320 x 568: the page scrolls, the action stays reachable, the
// ghost row is hidden from screen readers and the headline is read before
// the line.
import 'package:clock/clock.dart';
import 'package:cove/v3/time/habits/v3_habit_form.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routine_form.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';
import 'time/habits_harness.dart';
import 'time/routines_harness.dart';
import 'time/time_page_harness.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget home,
  List<Override> overrides,
) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = const Size(320, 568) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(kTimePageNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MaterialApp(
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

void main() {
  final cases = [
    (
      'Routines',
      () => const V3RoutinesPage(hasBottomNav: false),
      () => routinesOverrides(sources: const V3TimeSources()),
      'No routines yet',
      "The jobs that come round, like the recycling or the dogs' dinner. One owner each, so nothing falls through.",
      V3RoutinesPage.emptyAddKey,
      V3RoutineForm.formKey,
    ),
    (
      'Habits',
      () => const V3HabitsPage(hasBottomNav: false),
      () => habitsOverrides(sources: const V3TimeSources()),
      'No habits yet',
      'Start with one small thing you want to do every day. Cove counts the streak.',
      V3HabitsPage.emptyAddKey,
      V3HabitForm.formKey,
    ),
  ];

  for (final (name, page, overrides, headline, line, addKey, formKey)
      in cases) {
    testWidgets('$name empty at 200% on 320 x 568', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, page(), overrides());
      expect(tester.takeException(), isNull);

      // The ghost is decoration: nothing of it reaches the screen reader.
      expect(find.bySemanticsLabel(RegExp('HOW IT SHOWS')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(V3EmptyPage.ghostKey),
          matching: find.byType(Text),
        ),
        findsWidgets,
      );
      final ghostSemantics = tester.getSemantics(
        find.byKey(V3EmptyPage.ghostKey),
      );
      expect(ghostSemantics.label, isNot(contains('Every day')));

      // Headline before the line.
      final h = tester.getTopLeft(find.text(headline)).dy;
      final l = tester.getTopLeft(find.textContaining(line.split('.').first));
      expect(h, lessThan(l.dy));

      // The page scrolls to the action, which opens the form.
      await tester.scrollUntilVisible(
        find.byKey(addKey),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(addKey));
      await tester.pumpAndSettle();
      expect(find.byKey(formKey), findsOneWidget);
      semantics.dispose();
    });
  }
}
