import 'package:clock/clock.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add_picker_sheet.dart';
import 'package:cove/v3/add/v3_add_sheet_frame.dart';
import 'package:cove/v3/time/add_plan/add_plan_data.dart';
import 'package:cove/v3/time/add_plan/v3_add_plan_flow.dart';
import 'package:cove/v3/time/add_plan/v3_own_clash_popup.dart';
import 'package:cove/v3/time/add_plan/v3_pick_a_day_sheet.dart';
import 'package:cove/v3/time/sheets/time_sheet_widgets.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../picker_test_helpers.dart';
import 'add_plan_harness.dart';
import 'time_page_harness.dart';

const _you = V3TimeFixture.youId;
const _ancy = V3TimeFixture.ancyId;
const _people = kTimePagePeople;

Finder _text(String s) => find.textContaining(s, findRichText: true);

/// The fixture plus a plan for both that fills Fri 23 (no free window then).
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
      createdBy: _you,
      owner: 'both',
    ),
  ],
);

final _fri = DateTime(2026, 10, 23);

void main() {
  group('Step 1, What (486:29787)', () {
    testWidgets('shows name, who, repeats, big day, the line and Next', (
      tester,
    ) async {
      await openAddPlan(tester);
      expect(find.text('New plan'), findsOneWidget);
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text("What's the plan?"), findsOneWidget);
      expect(find.text('NAME'), findsOneWidget);
      expect(find.text('WHO'), findsOneWidget);
      expect(find.text('REPEATS'), findsOneWidget);
      for (final l in ['Both of you', 'You', 'Ancy']) {
        expect(find.text(l), findsOneWidget);
      }
      for (final l in ['Once', 'Every day', 'Weekdays', 'Weekly']) {
        expect(find.text(l), findsOneWidget);
      }
      expect(find.text('Big day'), findsOneWidget);
      expect(
        find.text(
          'Repeats show as a routine. Big days stand out on your month.',
        ),
        findsOneWidget,
      );
      expect(find.text('Next'), findsOneWidget);
      // Both is first and picked.
      final both = tester.getTopLeft(
        find.byKey(V3AddPlanFlow.whoKey(AddPlanWho.both)),
      );
      final you = tester.getTopLeft(
        find.byKey(V3AddPlanFlow.whoKey(AddPlanWho.you)),
      );
      expect(both.dx, lessThan(you.dx));
    });

    testWidgets('Next without a name says so and stays', (tester) async {
      await openAddPlan(tester);
      await tapKey(tester, V3AddPlanFlow.nextKey);
      expect(find.text('Name the plan first'), findsOneWidget);
      expect(find.text("What's the plan?"), findsOneWidget);
    });

    testWidgets('back on step 1 closes the sheet', (tester) async {
      await openAddPlan(tester);
      await tapKey(tester, V3AddSheetFrame.backButtonKey);
      expect(find.byKey(V3AddPlanFlow.flowKey), findsNothing);
    });

    testWidgets('back on step 1 with a name asks "Discard this?"', (
      tester,
    ) async {
      await openAddPlan(tester);
      await tester.enterText(find.byKey(V3AddPlanFlow.nameKey), 'Coffee');
      await tapKey(tester, V3AddSheetFrame.backButtonKey);
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
    });

    testWidgets('back on step 2 goes back to step 1 and keeps the choices', (
      tester,
    ) async {
      await openAddPlan(tester);
      await tapKey(tester, V3AddPlanFlow.whoKey(AddPlanWho.you));
      await nameAndNext(tester);
      expect(find.text('When?'), findsOneWidget);
      expect(find.text('2/2'), findsOneWidget);
      await tapKey(tester, V3AddSheetFrame.backButtonKey);
      expect(find.text("What's the plan?"), findsOneWidget);
      expect(find.byKey(V3AddPlanFlow.flowKey), findsOneWidget);
      await tapKey(tester, V3AddPlanFlow.nextKey);
      expect(_text('Coffee with Meera and Arjun · you'), findsOneWidget);
    });
  });

  group('Step 2, once (486:29844)', () {
    testWidgets('shows the free windows, Any day, Time, Remind me, Save', (
      tester,
    ) async {
      await openAddPlan(tester);
      await nameAndNext(tester);
      expect(
        _text('Coffee with Meera and Arjun · both of you'),
        findsOneWidget,
      );
      expect(find.text("YOU'RE BOTH FREE"), findsOneWidget);
      for (final l in [
        'Wed 21 · 8 to 9 PM',
        'Thu 22 · 10:15 AM to 6:35 PM',
        'Fri 23 · 10:15 AM to 6:35 PM',
        'Sat 24 · 10:30 AM to 6:35 PM',
      ]) {
        expect(_text(l), findsOneWidget);
      }
      expect(find.byKey(V3AddPlanFlow.windowKey(4)), findsNothing);
      expect(_text('Any day, any time'), findsOneWidget);
      expect(_text('Time'), findsWidgets);
      expect(_text('8 to 9 PM'), findsWidgets);
      expect(_text('1 hour before'), findsOneWidget);
      expect(find.text('Save plan'), findsOneWidget);
    });

    testWidgets('free windows for You and for Ancy', (tester) async {
      await openAddPlan(tester);
      await tapKey(tester, V3AddPlanFlow.whoKey(AddPlanWho.you));
      await nameAndNext(tester);
      expect(find.text("YOU'RE FREE"), findsOneWidget);
      expect(_text('Wed 21 · after 8 PM'), findsOneWidget);
      expect(_text('Sat 24 · 6:30 AM to 8 PM'), findsOneWidget);
      expect(find.byKey(V3AddPlanFlow.noteKey), findsNothing);

      await tapKey(tester, V3AddSheetFrame.backButtonKey);
      await tapKey(tester, V3AddPlanFlow.whoKey(AddPlanWho.partner));
      await tapKey(tester, V3AddPlanFlow.nextKey);
      expect(find.text("ANCY'S FREE"), findsOneWidget);
      expect(_text('Thu 22 · 9:45 AM to 6:35 PM'), findsOneWidget);
      expect(find.text('Ancy will see it.'), findsOneWidget);
    });

    testWidgets('picking a window and saving writes the plan', (tester) async {
      final writer = FakeAddPlanWriter();
      await openAddPlan(tester, writer: writer);
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.windowKey(1));
      expect(_text('10:15 AM to 12:15 PM'), findsOneWidget);
      await tapKey(tester, V3AddPlanFlow.saveKey);
      expect(writer.rows, hasLength(1));
      final p = writer.rows.single;
      expect(p.title, 'Coffee with Meera and Arjun');
      expect(p.startTime.toLocal(), DateTime(2026, 10, 22, 10, 15));
      expect(p.endTime.toLocal(), DateTime(2026, 10, 22, 12, 15));
      expect(p.owner, 'both');
      expect(p.recurrence, isNull);
      expect(p.daysJson, isNull);
      expect(p.isBigDay, isFalse);
      expect(p.reminderMinutes, 60);
      expect(p.homeId, V3TimeFixture.homeId);
      expect(p.createdBy, _you);
      expect(writer.remindHere.single, isTrue);
      expect(find.byKey(V3AddPlanFlow.flowKey), findsNothing);
      expect(
        find.text('Coffee with Meera and Arjun is on the calendar'),
        findsOneWidget,
      );
    });

    testWidgets('a plan for Ancy alone is hers and is not reminded here', (
      tester,
    ) async {
      final writer = FakeAddPlanWriter();
      await openAddPlan(tester, writer: writer);
      await tapKey(tester, V3AddPlanFlow.whoKey(AddPlanWho.partner));
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.windowKey(1));
      await tapKey(tester, V3AddPlanFlow.saveKey);
      expect(writer.rows.single.owner, _ancy);
      expect(writer.remindHere.single, isFalse);
    });

    testWidgets('a big day saves its flag', (tester) async {
      final writer = FakeAddPlanWriter();
      await openAddPlan(tester, writer: writer);
      await tapKey(tester, V3AddPlanFlow.bigDayKey);
      expect(tester.widget<V3TimeSwitch>(find.byType(V3TimeSwitch)).on, isTrue);
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.windowKey(1));
      await tapKey(tester, V3AddPlanFlow.saveKey);
      expect(writer.rows.single.isBigDay, isTrue);
    });

    testWidgets('the reminder offers the six choices and saves the pick', (
      tester,
    ) async {
      final writer = FakeAddPlanWriter();
      await openAddPlan(tester, writer: writer);
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.remindKey);
      expect(find.text('REMIND ME'), findsOneWidget);
      for (final l in [
        'At the time',
        '5 min before',
        '10 min before',
        '15 min before',
        '30 min before',
        '1 h before',
        'The evening before',
        'No reminder',
      ]) {
        expect(find.byKey(V3PickerRows.rowKey(l)), findsOneWidget);
      }
      await tapKey(tester, V3PickerRows.rowKey('No reminder'));
      expect(_text('None'), findsOneWidget);
      await tapKey(tester, V3AddPlanFlow.windowKey(1));
      await tapKey(tester, V3AddPlanFlow.saveKey);
      expect(writer.rows.single.reminderMinutes, isNull);
    });

    testWidgets('the Time row moves the time and leaves the windows', (
      tester,
    ) async {
      final writer = FakeAddPlanWriter();
      await openAddPlan(tester, writer: writer);
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.windowKey(1));
      await tapKey(tester, V3AddPlanFlow.timeKey);
      await slideTimePicker(tester, 15);
      await tapTimePickerDone(tester);
      expect(_text('Thu 22 · 10:30 AM to 12:30 PM'), findsOneWidget);
      await tapKey(tester, V3AddPlanFlow.saveKey);
      expect(
        writer.rows.single.startTime.toLocal(),
        DateTime(2026, 10, 22, 10, 30),
      );
    });
  });

  group('Pick a day (486:29895)', () {
    testWidgets('shows the month, green dots, Starts, Ends and Done', (
      tester,
    ) async {
      await openAddPlan(tester);
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.anyDayKey);
      expect(find.text('Pick a day'), findsOneWidget);
      expect(_text('October 2026'), findsOneWidget);
      expect(find.text("Green dot: you're both free."), findsOneWidget);
      expect(find.text('Starts'), findsOneWidget);
      expect(find.text('Ends'), findsOneWidget);
      expect(_text('Wed 21 Oct, 8:00 PM'), findsOneWidget);
      expect(_text('9:00 PM'), findsWidgets);
      // Past days cannot be picked; today and later can.
      final past = tester.getSemantics(
        find.byKey(V3PickADaySheet.dayKey(DateTime.utc(2026, 10, 20))),
      );
      expect(past, isSemantics(hasEnabledState: true, isEnabled: false));
      final fri = tester.getSemantics(
        find.byKey(V3PickADaySheet.dayKey(DateTime.utc(2026, 10, 23))),
      );
      expect(fri.label, contains("You're both free"));
    });

    testWidgets('a picked day and time come back to step 2', (tester) async {
      final writer = FakeAddPlanWriter();
      await openAddPlan(tester, writer: writer);
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.anyDayKey);
      await tapKey(tester, V3PickADaySheet.dayKey(DateTime.utc(2026, 10, 27)));
      expect(_text('Tue 27 Oct, 8:00 PM'), findsOneWidget);
      await tapKey(tester, V3PickADaySheet.doneKey);
      expect(_text('Tue 27 · 8 to 9 PM'), findsOneWidget);
      await tapKey(tester, V3AddPlanFlow.saveKey);
      expect(
        writer.rows.single.startTime.toLocal(),
        DateTime(2026, 10, 27, 20),
      );
    });

    testWidgets('says when someone is busy, and still lets you add it', (
      tester,
    ) async {
      await openAddPlan(tester);
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.anyDayKey);
      await tapKey(tester, V3PickADaySheet.dayKey(DateTime.utc(2026, 10, 23)));
      expect(
        _text('You both have Plan with Ancy till 9 PM. You can still add it.'),
        findsOneWidget,
      );
      await tapKey(tester, V3PickADaySheet.doneKey);
      expect(find.text('Pick a day'), findsNothing);
    });

    testWidgets('a plan over midnight ends on the next day', (tester) async {
      final writer = FakeAddPlanWriter();
      await openAddPlan(tester, writer: writer);
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.anyDayKey);
      await tapKey(tester, V3PickADaySheet.dayKey(DateTime.utc(2026, 10, 27)));
      await tapKey(tester, V3PickADaySheet.endsKey);
      // An end at or before the start is the next morning (V3.14h): 9 PM
      // back to 1 AM on the ruler.
      await slideTimePicker(tester, -20 * 60);
      expect(timePickerShows(tester), '1:00 AM');
      await tapTimePickerDone(tester);
      expect(_text('Wed 28 Oct, 1:00 AM'), findsOneWidget);
      await tapKey(tester, V3PickADaySheet.doneKey);
      await tapKey(tester, V3AddPlanFlow.saveKey);
      final p = writer.rows.single;
      expect(p.startTime.toLocal(), DateTime(2026, 10, 27, 20));
      expect(p.endTime.toLocal(), DateTime(2026, 10, 28, 1));
    });

    testWidgets('works with the keyboard', (tester) async {
      await openAddPlan(tester);
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.anyDayKey);
      final cell = find.descendant(
        of: find.byKey(V3PickADaySheet.dayKey(DateTime.utc(2026, 10, 29))),
        matching: find.byType(InkResponse),
      );
      Focus.of(
        tester.element(
          find.descendant(of: cell, matching: find.byType(Container)).first,
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_text('Thu 29 Oct, 8:00 PM'), findsOneWidget);
    });

    testWidgets('at 200% text nothing overflows', (tester) async {
      await openAddPlan(tester, textScale: 2);
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.anyDayKey);
      expect(find.text('Pick a day'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Step 2, repeats (486:30093)', () {
    testWidgets('Weekly asks for the day and saves it', (tester) async {
      final writer = FakeAddPlanWriter();
      await openAddPlan(tester, writer: writer);
      await tapKey(tester, V3AddPlanFlow.whoKey(AddPlanWho.you));
      await tapKey(tester, V3AddPlanFlow.repeatKey(AddPlanRepeat.weekly));
      await nameAndNext(tester, name: 'Clean the bathroom');
      expect(_text('Clean the bathroom · you · every week'), findsOneWidget);
      expect(find.text('On'), findsOneWidget);
      await tapKey(tester, V3DayCircles.dayKey(7));
      expect(
        _text('2h a week. Shows as a routine on Sundays.'),
        findsOneWidget,
      );
      await tapKey(tester, V3AddPlanFlow.saveKey);
      final p = writer.rows.single;
      expect(p.recurrence, 'weekly');
      expect(p.daysJson, '[7]');
      expect(p.owner, _you);
      expect(p.startTime.toLocal().weekday, DateTime.sunday);
      expect(p.startTime.toLocal(), DateTime(2026, 10, 25, 20));
    });

    testWidgets('Weekdays fixes Monday to Friday', (tester) async {
      final writer = FakeAddPlanWriter();
      await openAddPlan(tester, writer: writer);
      await tapKey(tester, V3AddPlanFlow.repeatKey(AddPlanRepeat.weekdays));
      await nameAndNext(tester, name: 'Stand-up');
      expect(find.byKey(V3DayCircles.dayKey(1)), findsNothing);
      expect(_text('5h a week. Shows as a routine.'), findsOneWidget);
      await tapKey(tester, V3AddPlanFlow.saveKey);
      expect(writer.rows.single.recurrence, 'weekly');
      expect(writer.rows.single.daysJson, '[1,2,3,4,5]');
      expect(
        writer.rows.single.startTime.toLocal(),
        DateTime(2026, 10, 21, 20),
      );
    });

    testWidgets('Every day stores daily', (tester) async {
      final writer = FakeAddPlanWriter();
      await openAddPlan(tester, writer: writer);
      await tapKey(tester, V3AddPlanFlow.repeatKey(AddPlanRepeat.everyDay));
      await nameAndNext(tester, name: 'Walk');
      expect(_text('Walk · both of you · every day'), findsOneWidget);
      await tapKey(tester, V3AddPlanFlow.saveKey);
      expect(writer.rows.single.recurrence, 'daily');
      expect(writer.rows.single.daysJson, isNull);
    });
  });

  group('Clash (486:31241)', () {
    Future<void> toClash(WidgetTester tester, FakeAddPlanWriter writer) async {
      await openAddPlan(
        tester,
        writer: writer,
        sources: _busyFriday(),
        day: _fri,
      );
      await nameAndNext(tester);
      // No free window on Fri 23, so it starts at 7 PM there.
      expect(_text('Fri 23 · 7 to 9 PM'), findsOneWidget);
      await tapKey(tester, V3AddPlanFlow.saveKey);
    }

    testWidgets('Save shows who is busy, what and the windows nearby', (
      tester,
    ) async {
      final writer = FakeAddPlanWriter();
      await toClash(tester, writer);
      expect(writer.rows, isEmpty);
      expect(find.text("You're both busy then."), findsOneWidget);
      expect(
        _text("Fri 23 at 6 AM is Dinner at Riya and Karan's."),
        findsOneWidget,
      );
      expect(find.text("YOU'RE BOTH FREE"), findsOneWidget);
      expect(find.byKey(V3AddPlanFlow.altKey(0)), findsOneWidget);
      expect(find.byKey(V3AddPlanFlow.moveKey), findsOneWidget);
      expect(find.text('Add it anyway'), findsOneWidget);
    });

    testWidgets('Move it takes the picked window', (tester) async {
      final writer = FakeAddPlanWriter();
      await toClash(tester, writer);
      await tapKey(tester, V3AddPlanFlow.altKey(1));
      await tapKey(tester, V3AddPlanFlow.moveKey);
      final p = writer.rows.single;
      expect(p.endTime.difference(p.startTime), const Duration(hours: 2));
      expect(p.startTime.toLocal().day, isNot(23));
    });

    testWidgets('Add it anyway saves it as it is', (tester) async {
      final writer = FakeAddPlanWriter();
      await toClash(tester, writer);
      await tapKey(tester, V3AddPlanFlow.anywayKey);
      final p = writer.rows.single;
      expect(p.startTime.toLocal(), DateTime(2026, 10, 23, 19));
      expect(p.endTime.toLocal(), DateTime(2026, 10, 23, 21));
    });

    testWidgets('back from the clash goes to When', (tester) async {
      await toClash(tester, FakeAddPlanWriter());
      await tapKey(tester, V3AddSheetFrame.backButtonKey);
      expect(find.text('When?'), findsOneWidget);
    });

    test('the busy title for both, you and Ancy', () {
      expect(
        addPlanBusyTitle({_you, _ancy}, _people),
        "You're both busy then.",
      );
      expect(addPlanBusyTitle({_you}, _people), "You're busy then.");
      expect(addPlanBusyTitle({_ancy}, _people), 'Ancy is busy then.');
    });
  });

  group('Your own clash, a pop-up (692:42189, V3.14a)', () {
    Future<void> toOwnClash(
      WidgetTester tester,
      FakeAddPlanWriter writer,
    ) async {
      await openAddPlan(
        tester,
        writer: writer,
        sources: _busyFriday(),
        day: _fri,
      );
      await tapKey(tester, V3AddPlanFlow.whoKey(AddPlanWho.you));
      await nameAndNext(tester, name: 'Movie night');
      await tapKey(tester, V3AddPlanFlow.saveKey);
    }

    testWidgets('Save on your own plans opens the pop-up over When', (
      tester,
    ) async {
      final writer = FakeAddPlanWriter();
      await toOwnClash(tester, writer);
      expect(writer.rows, isEmpty);
      expect(find.byKey(V3OwnClashPopup.popupKey), findsOneWidget);
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.text('CLASH'), findsOneWidget);
      expect(_text('You already have plans at 6 AM'), findsOneWidget);
      expect(
        _text(
          "Dinner at Riya and Karan's, Fri 23 Oct · 6 AM. Your new plan, "
          'Movie night, is at the same time.',
        ),
        findsOneWidget,
      );
      expect(find.text('Movie night · new'), findsOneWidget);
      expect(find.text('Move one'), findsOneWidget);
      expect(find.text('Keep both'), findsOneWidget);
      // The step is not used for your own clash.
      expect(find.text('Add it anyway'), findsNothing);
    });

    testWidgets('Move one opens Move it to; a way picked saves it there', (
      tester,
    ) async {
      final writer = FakeAddPlanWriter();
      await toOwnClash(tester, writer);
      await tapKey(tester, V3OwnClashPopup.moveKey);
      expect(find.byKey(V3OwnClashPopup.popupKey), findsNothing);
      expect(find.text('MOVE IT TO'), findsOneWidget);
      expect(find.text('Tomorrow, same time'), findsOneWidget);
      expect(writer.rows, isEmpty);
      await withClock(Clock.fixed(kTimePageNow), () async {
        await tester.tap(find.text('Tomorrow, same time'));
        await tester.pumpAndSettle();
      });
      final p = writer.rows.single;
      expect(p.title, 'Movie night');
      expect(p.startTime.toLocal(), DateTime(2026, 10, 24, 19));
    });

    testWidgets('Move one, then closing the picker, stays on When', (
      tester,
    ) async {
      final writer = FakeAddPlanWriter();
      await toOwnClash(tester, writer);
      await tapKey(tester, V3OwnClashPopup.moveKey);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('When?'), findsOneWidget);
      expect(writer.rows, isEmpty);
    });

    testWidgets('the dashed plan reads "new"', (tester) async {
      final handle = tester.ensureSemantics();
      await toOwnClash(tester, FakeAddPlanWriter());
      expect(find.bySemanticsLabel('Movie night, new, 7 PM'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Keep both saves it as it is', (tester) async {
      final writer = FakeAddPlanWriter();
      await toOwnClash(tester, writer);
      await tapKey(tester, V3OwnClashPopup.keepKey);
      final p = writer.rows.single;
      expect(p.title, 'Movie night');
      expect(p.startTime.toLocal(), DateTime(2026, 10, 23, 19));
      expect(find.byKey(V3AddPlanFlow.flowKey), findsNothing);
    });

    testWidgets('opened on the clash step, it opens at When with the pop-up', (
      tester,
    ) async {
      await openAddPlan(
        tester,
        sources: _busyFriday(),
        open: (ctx) => V3Sheet.show<void>(
          context: ctx,
          builder: (_) => V3AddPlanFlow(
            initialName: 'Movie night',
            initialWho: AddPlanWho.you,
            initialStep: V3AddPlanStep.clash,
            initialDay: _fri,
          ),
        ),
      );
      expect(find.text('When?'), findsOneWidget);
      expect(find.byKey(V3OwnClashPopup.popupKey), findsOneWidget);
    });
  });

  group('Discard this? (V3.14a)', () {
    testWidgets('a tap inside, then back, asks; Keep editing stays', (
      tester,
    ) async {
      await openAddPlan(tester);
      await tapKey(tester, V3AddPlanFlow.whoKey(AddPlanWho.you));
      await tapKey(tester, V3AddSheetFrame.backButtonKey);
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      expect(find.text('Keep editing'), findsOneWidget);
      await tapKey(tester, V3DiscardPopup.keepButtonKey);
      expect(find.byKey(V3AddPlanFlow.flowKey), findsOneWidget);
      await tapKey(tester, V3AddSheetFrame.backButtonKey);
      await tapKey(tester, V3DiscardPopup.discardButtonKey);
      expect(find.byKey(V3AddPlanFlow.flowKey), findsNothing);
    });

    testWidgets('a tap on the dim of an untouched form closes it', (
      tester,
    ) async {
      await openAddPlan(tester);
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(find.byKey(V3AddPlanFlow.flowKey), findsNothing);
    });
  });

  group('From the Add picker', () {
    testWidgets('the Plan tile opens Add plan, not the v2 flow', (
      tester,
    ) async {
      await openAddPlan(
        tester,
        open: (ctx) => V3AddFlow.show(ctx, initialType: V3AddType.plan),
      );
      expect(find.byKey(V3AddPlanFlow.flowKey), findsOneWidget);
    });

    testWidgets('opening Add from the Day page pre-fills the selected day', (
      tester,
    ) async {
      final writer = FakeAddPlanWriter();
      await openAddPlan(
        tester,
        writer: writer,
        open: (ctx) => V3AddFlow.show(
          ctx,
          initialType: V3AddType.plan,
          anchor: DateTime(2026, 10, 24, 9),
        ),
      );
      await nameAndNext(tester);
      await tapKey(tester, V3AddPlanFlow.saveKey);
      expect(writer.rows.single.startTime.toLocal().day, 24);
    });
  });

  group('Maths', () {
    test('a plan over midnight keeps its length into the next day', () {
      final row = addPlanRow(
        draft: AddPlanDraft(
          name: ' Late show ',
          who: AddPlanWho.both,
          repeat: AddPlanRepeat.once,
          bigDay: false,
          slot: AddPlanSlot(
            day: DateTime.utc(2026, 10, 30),
            startMinute: 23 * 60,
            endMinute: 25 * 60,
          ),
          weeklyDay: 5,
          reminderMinutes: 15,
        ),
        id: 'x',
        homeId: 'h',
        people: _people,
        zone: CoveTimeZone.device,
        createdAt: DateTime.utc(2026),
      );
      expect(row.title, 'Late show');
      expect(row.startTime.toLocal(), DateTime(2026, 10, 30, 23));
      expect(row.endTime.toLocal(), DateTime(2026, 10, 31, 1));
      expect(row.reminderMinutes, 15);
    });

    test('the end before the start is not a valid slot', () {
      final s = AddPlanSlot(
        day: DateTime.utc(2026, 10, 30),
        startMinute: 600,
        endMinute: 540,
      );
      expect(s.isValid, isFalse);
    });

    test('the week line', () {
      expect(
        addPlanWeekLine(AddPlanRepeat.weekly, 7, 45),
        '45 min a week. Shows as a routine on Sundays.',
      );
      expect(
        addPlanWeekLine(AddPlanRepeat.weekdays, 1, 30),
        '2h 30 min a week. Shows as a routine.',
      );
    });

    test('the free label for each who', () {
      expect(addPlanFreeLabel(AddPlanWho.both, _people), "You're both free");
      expect(addPlanFreeLabel(AddPlanWho.you, _people), "You're free");
      expect(addPlanFreeLabel(AddPlanWho.partner, _people), "Ancy's free");
    });
  });

  group('Accessibility', () {
    testWidgets('every step fits at 200% text', (tester) async {
      await openAddPlan(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      await nameAndNext(tester);
      expect(tester.takeException(), isNull);
      await tapKey(tester, V3AddSheetFrame.backButtonKey);
      await tapKey(tester, V3AddPlanFlow.repeatKey(AddPlanRepeat.weekly));
      await tapKey(tester, V3AddPlanFlow.nextKey);
      expect(find.text('On'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the screen reader reads step 1 top to bottom', (tester) async {
      final handle = tester.ensureSemantics();
      await openAddPlan(tester);
      final order = <String>[];
      void visit(SemanticsNode n) {
        if (n.label.isNotEmpty) order.add(n.label);
        for (final c in n.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        )) {
          visit(c);
        }
      }

      visit(
        tester
            .binding
            .renderViews
            .first
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!,
      );
      printOnFailure(order.join(' | '));
      int at(String l) => order.indexWhere((s) => s.contains(l));
      final seq = [
        'Back',
        "What's the plan?",
        'Name',
        'Both of you',
        'Once',
        'Big day',
        'Repeats show as a routine',
        'Next',
      ];
      for (var i = 0; i < seq.length; i++) {
        expect(at(seq[i]), greaterThanOrEqualTo(0), reason: seq[i]);
        if (i > 0) expect(at(seq[i]), greaterThan(at(seq[i - 1])));
      }
      handle.dispose();
    });

    testWidgets('the windows are radios with their state', (tester) async {
      final handle = tester.ensureSemantics();
      await openAddPlan(tester);
      await nameAndNext(tester);
      final first = tester.getSemantics(find.byKey(V3AddPlanFlow.windowKey(0)));
      expect(first, isSemantics(isChecked: true));
      expect(first.label, 'Wed 21 · 8 to 9 PM');
      handle.dispose();
    });
  });
}
