import 'package:drift/drift.dart' show Value;
import 'package:clock/clock.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/handover/v3_hand_over_sheet.dart';
import 'package:cove/v3/time/sheets/time_sheet_pickers.dart';
import 'package:cove/v3/time/sheets/time_sheet_writer.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/routines/v3_routine_form.dart';
import 'package:cove/v3/time/sheets/v3_routine_sheet.dart';
import 'package:cove/v3/time/time_data.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'time_page_harness.dart';
import 'time_sheets_harness.dart';

const _you = V3TimeFixture.youId;
const _ancy = V3TimeFixture.ancyId;

Finder _text(String s) => find.textContaining(s, findRichText: true);

LocalCalendarEvent _plan(
  String id, {
  String title = 'Call with Amma',
  String owner = 'both',
  bool bigDay = false,
  int? reminder = 15,
}) => LocalCalendarEvent(
  id: id,
  homeId: V3TimeFixture.homeId,
  title: title,
  startTime: DateTime(2026, 10, 21, 19),
  endTime: DateTime(2026, 10, 21, 19, 30),
  isAllDay: false,
  createdAt: DateTime(2026, 10, 1),
  createdBy: _you,
  owner: owner,
  isBigDay: bigDay,
  reminderMinutes: reminder,
);

/// The fixture with its own "Call with Amma" swapped for [plans].
V3TimeSources _with(List<LocalCalendarEvent> plans) => timeSourcesWith(
  plans: [
    for (final p in V3TimeFixture.today().plans)
      if (p.id != 'plan_call_amma') p,
    ...plans,
  ],
);

Future<void> _open(
  WidgetTester tester,
  void Function(BuildContext) open, {
  V3TimeSources? sources,
  FakeTimeSheetWriter? writer,
  FakeTickWriter? tick,
  double textScale = 1,
}) async {
  tester.view
    ..physicalSize = const Size(411, 900) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(kTimePageNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: timeSheetOverrides(
          sources: sources,
          writer: writer,
          tick: tick,
        ),
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: TimeSheetLauncher(open: open),
        ),
      ),
    );
    await tester.tap(find.byKey(TimeSheetLauncher.openKey));
    await tester.pumpAndSettle();
  });
}

Future<void> _openPlan(
  WidgetTester tester, {
  String id = 'p1',
  V3TimeSources? sources,
  FakeTimeSheetWriter? writer,
  double textScale = 1,
}) => _open(
  tester,
  (ctx) => V3PlanSheet.show(ctx, planId: id),
  sources: sources ?? _with([_plan('p1')]),
  writer: writer,
  textScale: textScale,
);

Future<void> _openRoutine(
  WidgetTester tester, {
  String id = 're_walk',
  bool fromList = false,
  FakeTimeSheetWriter? writer,
  FakeTickWriter? tick,
  double textScale = 1,
}) => _open(
  tester,
  (ctx) => V3RoutineSheet.show(ctx, routineEventId: id, fromList: fromList),
  writer: writer,
  tick: tick,
  textScale: textScale,
);

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  group('Plan sheet (486:28588)', () {
    testWidgets('shows the tag, the title, the four rows and the buttons', (
      tester,
    ) async {
      await _openPlan(tester);
      expect(find.text('PLAN'), findsOneWidget);
      expect(find.text('Call with Amma'), findsOneWidget);
      expect(_text('7:00 to 7:30 PM'), findsOneWidget);
      expect(_text('Once'), findsOneWidget);
      expect(find.text('Both of you'), findsOneWidget);
      expect(_text('15 min before'), findsOneWidget);
      expect(find.text('Move it'), findsOneWidget);
      expect(find.text('Cancel plan'), findsOneWidget);
      expect(find.text('BIG DAY'), findsNothing);
    });

    testWidgets('the view is read only: a row opens nothing (V3.14f)', (
      tester,
    ) async {
      await _openPlan(tester);
      await _tap(tester, V3PlanSheet.timeRowKey);
      expect(find.byKey(V3TimePickerKeys.done), findsNothing);
    });

    testWidgets('Edit plan: every row opens its own picker with the '
        'shared-change line', (tester) async {
      await _openPlan(tester);
      await _tap(tester, V3PlanSheet.editKey);
      for (final (key, title) in [
        (V3EditPlanForm.timeKey, 'Time'),
        (V3EditPlanForm.repeatsKey, 'Repeats'),
        (V3EditPlanForm.whoKey, 'Who'),
        (V3EditPlanForm.reminderKey, 'Reminder'),
      ]) {
        await _tap(tester, key);
        expect(
          find.byKey(V3TimePickerKeys.done),
          findsOneWidget,
          reason: title,
        );
        expect(find.text('Ancy will see this change'), findsOneWidget);
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        expect(find.byKey(V3TimePickerKeys.done), findsNothing);
      }
    });

    testWidgets('Edit plan: a picked reminder saves once on Save, back on '
        'the view with a toast', (tester) async {
      final writer = FakeTimeSheetWriter();
      await _openPlan(tester, writer: writer);
      await _tap(tester, V3PlanSheet.editKey);
      await _tap(tester, V3EditPlanForm.reminderKey);
      await _tap(tester, V3TimePickerKeys.choice('1 hour before'));
      await _tap(tester, V3TimePickerKeys.done);
      expect(writer.plans, isEmpty, reason: 'nothing written before Save');
      await _tap(tester, V3ItemSheet.saveKey);
      expect(writer.plans.single.reminderMinutes, 60);
      expect(writer.plans.single.id, 'p1');
      expect(find.text('Saved changes'), findsOneWidget);
      expect(find.byKey(V3PlanSheet.sheetKey), findsOneWidget);
      expect(find.byKey(V3EditPlanForm.formKey), findsNothing);
    });

    testWidgets('Edit plan: Repeats and Who save their choice', (tester) async {
      final writer = FakeTimeSheetWriter();
      await _openPlan(tester, writer: writer);
      await _tap(tester, V3PlanSheet.editKey);
      await _tap(tester, V3EditPlanForm.repeatsKey);
      await _tap(tester, V3TimePickerKeys.choice('Weekdays'));
      await _tap(tester, V3TimePickerKeys.done);
      await _tap(tester, V3EditPlanForm.whoKey);
      await _tap(tester, V3TimePickerKeys.choice('You'));
      await _tap(tester, V3TimePickerKeys.done);
      await _tap(tester, V3ItemSheet.saveKey);
      expect(writer.plans.single.recurrence, 'weekly');
      expect(writer.plans.single.daysJson, '[1,2,3,4,5]');
      expect(writer.plans.single.owner, _you);
    });

    testWidgets('Move it keeps the length and moves the start', (tester) async {
      final writer = FakeTimeSheetWriter();
      await _openPlan(tester, writer: writer);
      await _tap(tester, V3PlanSheet.moveKey);
      expect(find.text('Move it'), findsWidgets);
      expect(find.byKey(V3TimePickerKeys.later('end')), findsNothing);
      await _tap(tester, V3TimePickerKeys.later('start'));
      await _tap(tester, V3TimePickerKeys.later('start'));
      await _tap(tester, V3TimePickerKeys.done);
      final saved = writer.plans.single;
      expect(
        saved.startTime.isAtSameMomentAs(DateTime(2026, 10, 21, 19, 30)),
        isTrue,
      );
      expect(
        saved.endTime.isAtSameMomentAs(DateTime(2026, 10, 21, 20)),
        isTrue,
      );
    });

    testWidgets('Cancel plan asks once, then cancels with a 5-second Undo', (
      tester,
    ) async {
      final writer = FakeTimeSheetWriter();
      await _openPlan(tester, writer: writer);
      await _tap(tester, V3PlanSheet.cancelKey);
      // A centred pop-up now (V3.14a), not a sheet.
      expect(find.byType(V3ConfirmPopup), findsOneWidget);
      expect(find.byType(V3Sheet), findsOneWidget, reason: 'the plan sheet');
      expect(find.text('CANCEL THIS PLAN?'), findsOneWidget);
      expect(find.text('Call with Amma'), findsWidgets);
      await _tap(tester, V3CancelPlanConfirmSheet.keepKey);
      expect(writer.cancelled, isEmpty);
      expect(find.byKey(V3PlanSheet.sheetKey), findsOneWidget);

      await _tap(tester, V3PlanSheet.cancelKey);
      await _tap(tester, V3CancelPlanConfirmSheet.confirmKey);
      expect(writer.cancelled, ['p1']);
      expect(find.byKey(V3PlanSheet.sheetKey), findsNothing);
      expect(find.text('Call with Amma cancelled'), findsOneWidget);
      // Past the usual 3.2 s, the Undo is still there.
      await tester.pump(const Duration(milliseconds: 4000));
      expect(find.text('Undo'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(writer.uncancelled, ['p1']);
    });

    testWidgets('Cancel plan pop-up: the name, and Ancy gets told', (
      tester,
    ) async {
      await _openPlan(tester);
      await _tap(tester, V3PlanSheet.cancelKey);
      expect(
        find.text('It leaves both calendars, and Ancy gets told.'),
        findsOneWidget,
      );
      expect(find.text('Cancel plan'), findsWidgets);
      expect(find.text('Keep it'), findsOneWidget);
      // The dim keeps it.
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
      expect(find.byType(V3ConfirmPopup), findsNothing);
      expect(find.byKey(V3PlanSheet.sheetKey), findsOneWidget);
    });

    testWidgets('Cancel plan pop-up: a plan of yours alone has no line', (
      tester,
    ) async {
      await _openPlan(tester, sources: _with([_plan('p1', owner: _you)]));
      await _tap(tester, V3PlanSheet.cancelKey);
      expect(find.byType(V3ConfirmPopup), findsOneWidget);
      expect(find.textContaining('gets told'), findsNothing);
    });

    testWidgets('the Undo of Cancel plan runs out after 5 seconds', (
      tester,
    ) async {
      final writer = FakeTimeSheetWriter();
      await _openPlan(tester, writer: writer);
      await _tap(tester, V3PlanSheet.cancelKey);
      await _tap(tester, V3CancelPlanConfirmSheet.confirmKey);
      await tester.pump(const Duration(milliseconds: 5200));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('free-time line: a plan for both', (tester) async {
      await _openPlan(tester);
      // 6:30 PM now; without the plan both are free from 6:55 (Ancy's pets'
      // dinner) to 9 PM (the walk, Ancy's tonight).
      expect(
        _text('Cancel it and you both get 2h 5 min free tonight.'),
        findsOneWidget,
      );
    });

    testWidgets('free-time line: a plan for you alone says "you get"', (
      tester,
    ) async {
      await _openPlan(tester, sources: _with([_plan('p1', owner: _you)]));
      // You are free from now (6:30) to Lights out at 10:30.
      expect(_text('Cancel it and you get 4h free tonight.'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
    });

    testWidgets('your own plan saves without the shared-change line', (
      tester,
    ) async {
      await _openPlan(tester, sources: _with([_plan('p1', owner: _you)]));
      await _tap(tester, V3PlanSheet.editKey);
      await _tap(tester, V3EditPlanForm.timeKey);
      expect(find.byKey(V3TimePickerKeys.done), findsOneWidget);
      expect(find.byKey(V3TimePickerKeys.sharedNote), findsNothing);
    });

    testWidgets("Ancy's own plan is read only for you", (tester) async {
      await _openPlan(tester, sources: _with([_plan('p1', owner: _ancy)]));
      expect(find.text('Ancy'), findsOneWidget);
      expect(find.byKey(V3PlanSheet.moveKey), findsNothing);
      expect(find.byKey(V3PlanSheet.cancelKey), findsNothing);
      expect(find.byKey(V3PlanSheet.freeLineKey), findsNothing);
      expect(find.byKey(V3PlanSheet.editKey), findsNothing);
      await tester.tap(find.byKey(V3PlanSheet.timeRowKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3TimePickerKeys.done), findsNothing);
    });

    testWidgets('a big day shows its label', (tester) async {
      await _openPlan(tester, sources: _with([_plan('p1', bigDay: true)]));
      expect(find.text('BIG DAY'), findsOneWidget);
    });

    testWidgets('screen reader names come in reading order', (tester) async {
      final handle = tester.ensureSemantics();
      await _openPlan(tester);
      final labels = [
        'Time, 7:00 to 7:30 PM',
        'Repeats, Once',
        'Who, Both of you',
        'Reminder, 15 min before',
        'Move it',
        'Cancel plan',
      ];
      var lastTop = -1.0;
      for (final l in labels) {
        final f = find.bySemanticsLabel(l);
        expect(f, findsOneWidget, reason: l);
        final node = tester.getSemantics(f);
        // The rows are read only now (V3.14f); the buttons stay buttons.
        if (l == 'Move it' || l == 'Cancel plan') {
          expect(node.flagsCollection.isButton, isTrue, reason: l);
        }
        final top = tester.getCenter(f).dy;
        expect(top, greaterThanOrEqualTo(lastTop), reason: l);
        lastTop = top;
      }
      handle.dispose();
    });

    testWidgets('text at 200% lays out without overflow', (tester) async {
      await _openPlan(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('Cancel plan'), findsOneWidget);
    });
  });

  group('Routine sheet from the calendar (486:28637)', () {
    testWidgets('shows the load line, the rows, the switch and the buttons', (
      tester,
    ) async {
      await _openRoutine(tester);
      expect(find.text('ROUTINE'), findsOneWidget);
      expect(find.text('Evening walk, Lyla and Cabo'), findsOneWidget);
      expect(_text('30 min a day · 3h 30 min a week'), findsOneWidget);
      expect(_text('9:00 to 9:30 PM'), findsOneWidget);
      expect(find.text('M'), findsOneWidget);
      expect(find.text('W'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(_text('10 min before'), findsOneWidget);
      expect(find.text('Show on calendar'), findsOneWidget);
      expect(find.text('Skip tonight'), findsOneWidget);
      expect(find.text('Ask Ancy'), findsOneWidget);
      // Without the walk, both are free from 8 PM (Call with Amma ends) to
      // Lights out at 10:30.
      expect(
        _text('Skip it and you both get 2h 30 min free tonight.'),
        findsOneWidget,
      );
    });

    testWidgets('the rows are read only (V3.14f); the switch still saves', (
      tester,
    ) async {
      final writer = FakeTimeSheetWriter();
      await _openRoutine(tester, writer: writer);
      for (final key in [
        V3RoutineSheet.timeRowKey,
        V3RoutineSheet.repeatsRowKey,
        V3RoutineSheet.whoRowKey,
        V3RoutineSheet.reminderRowKey,
      ]) {
        await _tap(tester, key);
        expect(find.byKey(V3TimePickerKeys.done), findsNothing);
      }
      await _tap(tester, V3RoutineSheet.showRowKey);
      expect(writer.routines.single.routine.showOnCalendar, isFalse);
    });

    testWidgets('the pencil turns the same sheet into Edit routine', (
      tester,
    ) async {
      await _openRoutine(tester);
      await _tap(tester, V3RoutineSheet.editKey);
      expect(find.byType(V3ItemSheet), findsOneWidget);
      expect(find.byKey(V3RoutineForm.formKey), findsOneWidget);
      expect(find.text('Edit routine'), findsOneWidget);
    });

    testWidgets('Skip tonight writes a skipped date with Undo', (tester) async {
      final writer = FakeTimeSheetWriter();
      await _openRoutine(tester, writer: writer);
      await _tap(tester, V3RoutineSheet.skipKey);
      expect(writer.skips.single, (
        id: 're_walk',
        date: '2026-10-21',
        by: _you,
      ));
      expect(find.text('Skipped for tonight'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(writer.unskips.single, (id: 're_walk', date: '2026-10-21'));
    });

    testWidgets('Ask Ancy opens Hand it over', (tester) async {
      await _openRoutine(tester, writer: FakeTimeSheetWriter());
      await _tap(tester, V3RoutineSheet.askKey);
      expect(find.byKey(V3HandOverSheet.sheetKey), findsOneWidget);
      expect(find.text('Can you take this?'), findsOneWidget);
    });

    testWidgets("Ancy's routine is read only and has no buttons", (
      tester,
    ) async {
      await _openRoutine(tester, id: 're_pets_dinner');
      expect(find.text('Ancy'), findsOneWidget);
      expect(find.byKey(V3RoutineSheet.skipKey), findsNothing);
      expect(find.byKey(V3RoutineSheet.askKey), findsNothing);
      expect(find.byKey(V3RoutineSheet.editKey), findsNothing);
      await tester.tap(find.byKey(V3RoutineSheet.timeRowKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3TimePickerKeys.done), findsNothing);
    });

    testWidgets('text at 200% lays out without overflow', (tester) async {
      await _openRoutine(tester, textScale: 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('screen reader names come in reading order', (tester) async {
      final handle = tester.ensureSemantics();
      await _openRoutine(tester);
      var lastTop = -1.0;
      for (final l in [
        'Time, 9:00 to 9:30 PM',
        'Repeats, Mon, Tue, Wed, Thu, Fri, Sat, Sun',
        'Who, You',
        'Reminder, 10 min before',
        'Show on calendar, On',
        'Skip tonight',
        'Ask Ancy',
      ]) {
        final f = find.bySemanticsLabel(l);
        expect(f, findsOneWidget, reason: l);
        final top = tester.getCenter(f).dy;
        expect(top, greaterThanOrEqualTo(lastTop), reason: l);
        lastTop = top;
      }
      handle.dispose();
    });
  });

  group('Routine sheet from the Routines list (486:31426)', () {
    testWidgets('yours: owner line, days, Remind me and the three actions', (
      tester,
    ) async {
      await _openRoutine(tester, fromList: true);
      expect(find.text('ROUTINE · YOURS'), findsOneWidget);
      expect(_text('Every day · 9:00 PM · 30 min'), findsOneWidget);
      expect(find.text('Yours, from noticing to done.'), findsOneWidget);
      expect(
        find.text("Only you get the reminder. Ancy sees it's handled."),
        findsOneWidget,
      );
      expect(find.text('Remind me'), findsOneWidget);
      expect(find.text('Done for today'), findsOneWidget);
      expect(find.text('Can you take this?'), findsOneWidget);
      // Edit routine is the pencil now (V3.14f).
      expect(find.byKey(V3RoutineSheet.editKey), findsOneWidget);
    });

    testWidgets('Done for today ticks, with Undo', (tester) async {
      final tick = FakeTickWriter();
      await _openRoutine(tester, fromList: true, tick: tick);
      await _tap(tester, V3RoutineSheet.doneKey);
      expect(tick.ticked, ['re_walk|2026-10-21|$_you']);
      expect(find.text('Evening walk, Lyla and Cabo, done'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(tick.unticked, hasLength(1));
    });

    testWidgets('Can you take this? opens Hand it over', (tester) async {
      String? handed;
      await _open(
        tester,
        (ctx) => V3RoutineSheet.show(
          ctx,
          routineEventId: 're_walk',
          fromList: true,
          onHandOver: (_, id) => handed = id,
        ),
      );
      await _tap(tester, V3RoutineSheet.askKey);
      expect(handed, 're_walk');
    });

    testWidgets('the pencil opens Edit routine in the same sheet', (
      tester,
    ) async {
      await _openRoutine(tester, fromList: true);
      await _tap(tester, V3RoutineSheet.editKey);
      expect(find.byType(V3ItemSheet), findsOneWidget);
      expect(find.byKey(V3RoutineForm.formKey), findsOneWidget);
    });

    testWidgets("Ancy's: says whose it is, no hand-over, no edit", (
      tester,
    ) async {
      await _openRoutine(tester, id: 're_breakfast', fromList: true);
      expect(find.text("ROUTINE · ANCY'S"), findsOneWidget);
      expect(find.text("Ancy's, from noticing to done."), findsOneWidget);
      expect(
        find.text("Ancy gets the reminder. You see it's handled."),
        findsOneWidget,
      );
      expect(find.text('Done for today'), findsOneWidget);
      expect(find.byKey(V3RoutineSheet.askKey), findsNothing);
      expect(find.byKey(V3RoutineSheet.editKey), findsNothing);
    });

    testWidgets('text at 200% lays out without overflow', (tester) async {
      await _openRoutine(tester, fromList: true, textScale: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('Outbox payloads', () {
    test('a plan edit carries the v20 fields on calendar_event_updated', () {
      final p = _plan('p1', bigDay: true, reminder: 15);
      final payload = planPayload(p);
      expect(payload['id'], 'p1');
      expect(payload['owner'], 'both');
      expect(payload[TimePayloadKeys.isBigDay], isTrue);
      expect(payload[TimePayloadKeys.planReminderMinutes], 15);
    });

    test('a routine edit carries the v20 fields on routine_event_updated', () {
      final r = V3TimeFixture.today().routineEvents.firstWhere(
        (e) => e.id == 're_walk',
      );
      final payload = routinePayload(
        r.copyWith(showOnCalendar: const Value(false)),
      );
      expect(payload['routine_id'], 'r_re_walk');
      expect(payload[TimePayloadKeys.showOnCalendar], isFalse);
      expect(payload[TimePayloadKeys.routineReminderMinutes], 10);
    });
  });
}
