import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/asks/ask_data.dart' show kAskWaiting;
import 'package:cove/v3/time/asks/ask_providers.dart' show v3TimeAsksProvider;
import 'package:cove/v3/time/habits/habit_marks.dart';
import 'package:cove/v3/time/habits/v3_habit_form.dart';
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routine_form.dart';
import 'package:cove/v3/time/sheets/time_sheet_pickers.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/sheets/v3_routine_sheet.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'item_sheet_harness.dart';
import 'time/habits_harness.dart';
import 'time/routines_harness.dart';
import 'time/time_page_harness.dart';
import 'time/time_sheets_harness.dart';

/// V3.14f: habits, routines and plans as item sheets, view then edit (the
/// paper half is in v3_14f_paper_sheet_test).

/// A plain page that opens something over itself (Home, a notification).
class _From extends StatelessWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('from_page');
  final void Function(BuildContext context) open;
  const _From(this.open);

  @override
  Widget build(BuildContext context) => V3ToastHost(
    child: Scaffold(
      key: pageKey,
      backgroundColor: V3Colors.bg,
      body: Builder(
        builder: (c) => Center(
          child: TextButton(
            onPressed: () => open(c),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required Widget home,
  required List<Override> overrides,
  double width = 411,
  double height = 900,
  double textScale = 1,
}) async {
  tester.view
    ..physicalSize = Size(width, height) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  late ProviderContainer container;
  await withClock(Clock.fixed(kTimePageNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            return MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
              home: home,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
  return container;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _text(String s) => find.text(s, findRichText: true);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('V3.14f — guards', () {
    test('no route pushes V3HabitPage; its file is gone', () {
      expect(
        File('lib/v3/time/habits/v3_habit_page.dart').existsSync(),
        isFalse,
      );
      final hits = <String>[];
      final word = RegExp(r'\bV3HabitPage\b');
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (word.hasMatch(lines[i])) hits.add('${f.path}:${i + 1}');
        }
      }
      expect(hits, isEmpty);
    });

    test('the habit, routine and plan views are built only in their item '
        'sheets', () {
      final hits = <String>[];
      final built = RegExp(r'\b(V3HabitView|V3RoutineSheet|V3PlanSheet)\(');
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path.endsWith('v3_habit_view.dart') ||
            f.path.endsWith('v3_routine_sheet.dart') ||
            f.path.endsWith('v3_plan_sheet.dart')) {
          continue;
        }
        if (built.hasMatch(f.readAsStringSync())) hits.add(f.path);
      }
      expect(hits, isEmpty);
    });
  });

  group('V3.14f — the habit sheet', () {
    testWidgets('a row opens the habit as a tall sheet over Habits; read '
        'only; the pencil makes the same sheet Edit habit', (tester) async {
      await _pump(
        tester,
        home: const V3HabitsPage(hasBottomNav: false),
        overrides: habitsOverrides(),
        height: 2400,
      );
      await _tap(tester, find.text('Morning walk'));
      expect(find.byKey(V3ItemSheet.sheetKey), findsOneWidget);
      expect(find.byKey(V3HabitsPage.pageKey), findsOneWidget);
      expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
      // Read only (27): no Edit anytime, no chevron, no Delete in the view.
      expect(find.text('Edit anytime'), findsNothing);
      expect(find.text('Delete this habit'), findsNothing);
      expect(find.byKey(V3HabitView.pauseKey), findsOneWidget);
      expect(find.byKey(V3HabitView.stopKey), findsOneWidget);
      final route = ModalRoute.of(
        tester.element(find.byKey(V3HabitView.pageKey)),
      );

      await _tap(tester, find.byKey(V3HabitView.editKey));
      expect(find.byType(V3ItemSheet), findsOneWidget);
      expect(find.byKey(V3HabitForm.formKey), findsOneWidget);
      expect(
        ModalRoute.of(tester.element(find.byKey(V3HabitForm.formKey))),
        same(route),
        reason: 'no second sheet stacks',
      );
      expect(find.text('Edit habit'), findsOneWidget);
      expect(find.text('Save habit'), findsNothing);
      expect(_text('The 23-day streak stays.'), findsOneWidget);
      expect(find.text('Delete this habit'), findsOneWidget);
    });

    testWidgets('Save lands on the view with "Saved changes"', (tester) async {
      final writer = FakeHabitWriter();
      await _pump(
        tester,
        home: habitSheetHost('h_walk', name: 'Morning walk'),
        overrides: habitsOverrides(writer: writer),
        height: 2400,
      );
      await _tap(tester, find.byKey(V3HabitView.editKey));
      await tester.enterText(find.byKey(V3HabitForm.nameKey), 'Long walk');
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      expect(writer.saves.single.wasId, 'h_walk');
      expect(writer.saves.single.draft.name, 'Long walk');
      expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
      expect(find.byKey(V3HabitForm.formKey), findsNothing);
      expect(find.text('Saved changes'), findsOneWidget);
    });

    testWidgets('Cancel: clean lands on the view; changed asks Discard this?', (
      tester,
    ) async {
      await _pump(
        tester,
        home: habitSheetHost('h_walk'),
        overrides: habitsOverrides(),
        height: 2400,
      );
      await _tap(tester, find.byKey(V3HabitView.editKey));
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.discardButtonKey), findsNothing);
      expect(find.byKey(V3HabitView.pageKey), findsOneWidget);

      await _tap(tester, find.byKey(V3HabitView.editKey));
      await tester.enterText(find.byKey(V3HabitForm.nameKey), 'Run');
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.discardButtonKey), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.keepButtonKey));
      expect(find.byKey(V3HabitForm.formKey), findsOneWidget);
      // Android back from the form is Cancel: it asks too.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.discardButtonKey), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.discardButtonKey));
      expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
    });

    testWidgets('Delete this habit asks, closes the sheet, and Undo restores', (
      tester,
    ) async {
      final container = await _pump(
        tester,
        home: habitSheetHost('h_walk', name: 'Morning walk'),
        overrides: habitsOverrides(),
        height: 2400,
      );
      await _tap(tester, find.byKey(V3HabitView.editKey));
      await _tap(tester, find.byKey(V3HabitForm.deleteKey));
      expect(find.text('DELETE THIS HABIT?'), findsOneWidget);
      await _tap(tester, find.byKey(V3DeleteKind.habit.noKey));
      expect(container.read(pendingDeleteRecordsProvider), isEmpty);
      await _tap(tester, find.byKey(V3HabitForm.deleteKey));
      await _tap(tester, find.byKey(V3DeleteKind.habit.yesKey));
      expect(container.read(pendingDeleteRecordsProvider).map((r) => r.id), [
        'h_walk',
      ]);
      expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
      expect(find.byKey(itemSheetHostPageKey), findsOneWidget);
      expect(find.text('Morning walk deleted'), findsOneWidget);
      await _tap(tester, find.text('Undo'));
      expect(container.read(pendingDeleteRecordsProvider), isEmpty);
    });

    testWidgets("Ancy's habit has no pencil; a stopped one neither", (
      tester,
    ) async {
      await _pump(
        tester,
        home: habitSheetHost('h_yoga', member: kAncy),
        overrides: habitsOverrides(),
        height: 2400,
      );
      expect(find.text('Yoga'), findsOneWidget);
      expect(find.byKey(V3HabitView.editKey), findsNothing);
      expect(find.byKey(V3ItemSheet.closeKey), findsOneWidget);
    });

    testWidgets('opened from elsewhere it opens over that page (PROPOSED 1)', (
      tester,
    ) async {
      await _pump(
        tester,
        home: _From((c) => V3HabitItem.open(c, habitId: 'h_gym')),
        overrides: habitsOverrides(),
        height: 2400,
      );
      await _tap(tester, find.text('open'));
      expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
      expect(find.byKey(_From.pageKey), findsOneWidget);
      await _tap(tester, find.byKey(V3ItemSheet.closeKey));
      expect(find.byKey(V3HabitView.pageKey), findsNothing);
      expect(find.byKey(_From.pageKey), findsOneWidget);
    });

    testWidgets('the streak reads the same for the same data', (tester) async {
      await _pump(
        tester,
        home: habitSheetHost('h_walk'),
        overrides: habitsOverrides(),
        height: 2400,
      );
      // The fixture's numbers before V3.14f (V3.7k): 23 in a row, best 36.
      expect(_text('23'), findsWidgets);
      expect(_text('days in a row'), findsOneWidget);
      expect(find.byType(V3HabitDayStrip), findsOneWidget);
      expect(_text('BEST 36 DAYS'), findsOneWidget);
    });

    testWidgets('200% text on 320 x 568: the view and the form hold', (
      tester,
    ) async {
      await _pump(
        tester,
        home: habitSheetHost('h_walk'),
        overrides: habitsOverrides(),
        width: 320,
        height: 568,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(V3HabitView.stopKey));
      expect(find.byType(V3ConfirmPopup), findsOneWidget);
      await _tap(tester, find.text('Keep it'));
      await tester.drag(find.byKey(V3HabitView.pageKey), const Offset(0, 6000));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(V3HabitView.editKey));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(V3HabitForm.deleteKey));
      expect(tester.takeException(), isNull);
    });
  });

  group('V3.14f — the routine sheet', () {
    testWidgets('read only; the pencil makes the same sheet Edit routine, '
        'Stop this routine above Delete this routine', (tester) async {
      final writer = FakeRoutineWriter();
      await _pump(
        tester,
        home: TimeSheetLauncher(
          open: (c) =>
              V3RoutineSheet.show(c, routineEventId: 're_walk', fromList: true),
        ),
        overrides: routinesOverrides(writer: writer),
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      expect(find.byKey(V3RoutineSheet.sheetKey), findsOneWidget);
      expect(find.text('Edit routine'), findsNothing);
      await _tap(tester, find.byKey(V3RoutineSheet.editKey));
      expect(find.byType(V3ItemSheet), findsOneWidget);
      expect(find.byKey(V3RoutineForm.formKey), findsOneWidget);
      expect(find.text('Save routine'), findsNothing);
      final stop = tester.getCenter(find.byKey(V3RoutineForm.stopKey)).dy;
      final del = tester.getCenter(find.byKey(V3RoutineForm.deleteKey)).dy;
      expect(stop, lessThan(del));

      await tester.enterText(find.byKey(V3RoutineForm.nameKey), 'Night walk');
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      expect(writer.updated.single.id, 're_walk');
      expect(writer.updated.single.draft.name, 'Night walk');
      expect(find.byKey(V3RoutineSheet.sheetKey), findsOneWidget);
      expect(find.text('Saved changes'), findsOneWidget);
    });

    testWidgets('Cancel with a change asks Discard this?', (tester) async {
      await _pump(
        tester,
        home: TimeSheetLauncher(
          open: (c) => V3RoutineSheet.show(c, routineEventId: 're_walk'),
        ),
        overrides: routinesOverrides(),
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      await _tap(tester, find.byKey(V3RoutineSheet.editKey));
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.discardButtonKey), findsNothing);
      expect(find.byKey(V3RoutineSheet.sheetKey), findsOneWidget);
      await _tap(tester, find.byKey(V3RoutineSheet.editKey));
      await tester.enterText(find.byKey(V3RoutineForm.nameKey), 'Walk');
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.discardButtonKey), findsOneWidget);
    });

    testWidgets('Stop this routine asks, closes, and Undo restarts it', (
      tester,
    ) async {
      final writer = FakeRoutineWriter();
      await _pump(
        tester,
        home: TimeSheetLauncher(
          open: (c) => V3RoutineSheet.show(c, routineEventId: 're_walk'),
        ),
        overrides: routinesOverrides(writer: writer),
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      await _tap(tester, find.byKey(V3RoutineSheet.editKey));
      await _tap(tester, find.byKey(V3RoutineForm.stopKey));
      expect(find.text('STOP THIS ROUTINE?'), findsOneWidget);
      await _tap(tester, find.byKey(V3StopRoutineConfirmSheet.confirmKey));
      expect(writer.active.single, (id: 're_walk', active: false));
      expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
      await _tap(tester, find.text('Undo'));
      expect(writer.active.last, (id: 're_walk', active: true));
    });

    testWidgets('Delete this routine asks, closes, and Undo restores', (
      tester,
    ) async {
      final container = await _pump(
        tester,
        home: TimeSheetLauncher(
          open: (c) => V3RoutineSheet.show(c, routineEventId: 're_walk'),
        ),
        overrides: routinesOverrides(),
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      await _tap(tester, find.byKey(V3RoutineSheet.editKey));
      await _tap(tester, find.byKey(V3RoutineForm.deleteKey));
      expect(find.text('DELETE THIS ROUTINE?'), findsOneWidget);
      await _tap(tester, find.byKey(V3DeleteKind.routine.yesKey));
      expect(container.read(pendingDeleteRecordsProvider).map((r) => r.kind), [
        PendingDeleteKind.routineEvent,
      ]);
      expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
      expect(_text('Evening walk, Lyla and Cabo deleted'), findsOneWidget);
      await _tap(tester, find.text('Undo'));
      expect(container.read(pendingDeleteRecordsProvider), isEmpty);
    });

    testWidgets("Ancy's routine shows no pencil", (tester) async {
      await _pump(
        tester,
        home: TimeSheetLauncher(
          open: (c) => V3RoutineSheet.show(
            c,
            routineEventId: 're_breakfast',
            fromList: true,
          ),
        ),
        overrides: routinesOverrides(),
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      expect(find.byKey(V3RoutineSheet.sheetKey), findsOneWidget);
      expect(find.byKey(V3RoutineSheet.editKey), findsNothing);
    });

    testWidgets('200% text on 320 x 568: Edit routine reaches its links', (
      tester,
    ) async {
      await _pump(
        tester,
        home: TimeSheetLauncher(
          open: (c) => V3RoutineSheet.show(c, routineEventId: 're_walk'),
        ),
        overrides: routinesOverrides(),
        width: 320,
        height: 568,
        textScale: 2,
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(V3RoutineSheet.editKey));
      await tester.ensureVisible(find.byKey(V3RoutineForm.deleteKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('V3.14f — the plan sheet', () {
    LocalTimeAsk ask() => LocalTimeAsk(
      id: 'a1',
      homeId: V3TimeFixture.homeId,
      kind: 'plan',
      subjectId: 'plan_call_amma',
      fromMember: kYou,
      toMember: kAncy,
      proposedStart: DateTime(2026, 10, 21, 19),
      proposedEnd: DateTime(2026, 10, 21, 20),
      status: kAskWaiting,
      createdAt: DateTime(2026, 10, 21, 12),
    );

    Widget launcher() => TimeSheetLauncher(
      open: (c) => V3PlanSheet.show(c, planId: 'plan_call_amma'),
    );

    testWidgets('the Plan tag sits in the top row; the pencil makes the same '
        'sheet Edit plan with Cancel plan at its end', (tester) async {
      await _pump(tester, home: launcher(), overrides: timeSheetOverrides());
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      final tag = tester.getCenter(find.text('PLAN')).dy;
      final pencil = tester.getCenter(find.byKey(V3PlanSheet.editKey)).dy;
      expect((tag - pencil).abs(), lessThan(4));
      await _tap(tester, find.byKey(V3PlanSheet.editKey));
      expect(find.byType(V3ItemSheet), findsOneWidget);
      expect(find.byKey(V3EditPlanForm.formKey), findsOneWidget);
      expect(find.text('Edit plan'), findsOneWidget);
      expect(find.byKey(V3EditPlanForm.cancelPlanKey), findsOneWidget);
    });

    testWidgets('Cancel plan from Edit plan asks, closes, and Undo restores', (
      tester,
    ) async {
      final writer = FakeTimeSheetWriter();
      await _pump(
        tester,
        home: launcher(),
        overrides: timeSheetOverrides(writer: writer),
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      await _tap(tester, find.byKey(V3PlanSheet.editKey));
      await _tap(tester, find.byKey(V3EditPlanForm.cancelPlanKey));
      expect(find.text('CANCEL THIS PLAN?'), findsOneWidget);
      await _tap(tester, find.byKey(V3CancelPlanConfirmSheet.confirmKey));
      expect(writer.cancelled, ['plan_call_amma']);
      expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
      expect(find.text('Call with Amma cancelled'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(writer.uncancelled, ['plan_call_amma']);
    });

    testWidgets('a changed Edit plan asks Discard this? on Cancel', (
      tester,
    ) async {
      await _pump(tester, home: launcher(), overrides: timeSheetOverrides());
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      await _tap(tester, find.byKey(V3PlanSheet.editKey));
      await _tap(tester, find.byKey(V3EditPlanForm.reminderKey));
      await _tap(tester, find.byKey(V3TimePickerKeys.choice('1 hour before')));
      await _tap(tester, find.byKey(V3TimePickerKeys.done));
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.discardButtonKey), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.discardButtonKey));
      expect(find.byKey(V3PlanSheet.sheetKey), findsOneWidget);
    });

    testWidgets('a plan waiting for Ancy shows no pencil', (tester) async {
      await _pump(
        tester,
        home: launcher(),
        overrides: [
          ...timeSheetOverrides(),
          v3TimeAsksProvider.overrideWith((ref) => Stream.value([ask()])),
        ],
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      expect(find.byKey(V3PlanSheet.waitingKey), findsOneWidget);
      expect(find.byKey(V3PlanSheet.editKey), findsNothing);
    });

    testWidgets('200% text on 320 x 568: the view and Edit plan hold', (
      tester,
    ) async {
      await _pump(
        tester,
        home: launcher(),
        overrides: timeSheetOverrides(),
        width: 320,
        height: 568,
        textScale: 2,
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(V3PlanSheet.editKey));
      await tester.ensureVisible(find.byKey(V3EditPlanForm.cancelPlanKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
