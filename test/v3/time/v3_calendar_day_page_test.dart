import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/charts/v3_free_strip.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_timeline.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/fill_the_gaps.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calendar_day_harness.dart';
import 'time_page_harness.dart';

final DateTime _now = V3TimeFixture.now;

Future<void> _pump(
  WidgetTester tester, {
  V3CalendarWho who = V3CalendarWho.together,
  V3CalendarShow show = V3CalendarShow.all,
  DateTime? now,
  DateTime? day,
  AsyncValue<V3TimeSources>? sources,
  FakeGapPlanWriter? writer,
  List<GapTodo> todos = const [],
  double textScale = 1,
  ValueChanged<V3ScheduleItem>? onOpenItem,
  ValueChanged<String>? onOpenView,
  ValueChanged<DateTime>? onOpenSpends,
  ValueChanged<String>? onOpenHabit,
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs(show: show));
  tester.view
    ..physicalSize = const Size(411, 2600) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(now ?? _now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: calendarDayOverrides(
          now: now,
          sources: sources,
          writer: writer,
          todos: todos,
          who: who,
        ),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(411, 2600),
              textScaler: TextScaler.linear(textScale),
            ),
            child: V3CalendarDayPage(
              key: UniqueKey(),
              hasBottomNav: false,
              initialDay: day,
              onOpenItem: onOpenItem ?? (_) {},
              onOpenView: onOpenView ?? (_) {},
              onOpenSpends: onOpenSpends ?? (_) {},
              onOpenHabit: onOpenHabit ?? (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Finder _text(String s) => find.textContaining(s, findRichText: true);

LocalCalendarEvent _plan(
  String id,
  String title,
  DateTime start,
  DateTime end, {
  String owner = 'both',
}) => LocalCalendarEvent(
  id: id,
  homeId: V3TimeFixture.homeId,
  title: title,
  startTime: start,
  endTime: end,
  isAllDay: false,
  createdAt: DateTime(2026, 9, 1),
  createdBy: V3TimeFixture.youId,
  owner: owner,
);

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  group('maths', () {
    test('Both: all day, free, schedule and gaps from the fixture', () {
      final d = computeCalendarDay(
        inputs: calendarInputs(),
        day: DateTime.utc(2026, 10, 21),
        now: _now,
        who: V3CalendarWho.together,
      );
      expect(d.subtitle, '21 Oct · today');
      expect(d.bigDay!.sentence, "Riya's birthday is on Friday");
      expect(
        d.allDayHabits.map((h) => h.sentence),
        contains('Cook at home, 0 of 5 this week'),
      );
      expect(d.spent, 5631);
      // 8 to 9 PM and 9:30 to 10:30 PM (dinner skipped, lights out 10:30).
      expect(d.free.totalMinutes, 120);
      expect(d.free.saysFor(together: true), 'free together, in 2 gaps');
      expect(d.free.windowLabel, '6:30 TO 10:30 PM');
      expect(d.free.figure, '2h');
      expect(d.free.tomorrowLine, startsWith('Tomorrow: '));
      expect(d.items.map((i) => i.title), contains('Call with Amma'));
      expect(d.scheduleReadout(), '2 left today');
      expect(d.earlierSummary(), '2 plans, 1 habit done');
      expect(d.gaps.map(gapJobTitle), contains('Pay AC instalment'));
    });

    test('You: your spend, your free time and when Ancy is free', () {
      final d = computeCalendarDay(
        inputs: calendarInputs(),
        day: DateTime.utc(2026, 10, 21),
        now: _now,
        who: V3CalendarWho.viewer,
      );
      expect(d.spent, 3140);
      expect(d.free.saysFor(together: false), startsWith('free, in '));
      expect(d.free.otherLine, startsWith('Ancy is free '));
      expect(
        d.items.map((i) => i.title),
        isNot(contains("Lyla and Cabo's dinner")),
      );
    });

    test('a past day says what it was, with no figure', () {
      final d = computeCalendarDay(
        inputs: calendarInputs(),
        day: DateTime.utc(2026, 10, 20),
        now: _now,
        who: V3CalendarWho.together,
      );
      expect(d.subtitle, '20 Oct · yesterday');
      expect(d.free.isPast, isTrue);
      expect(d.free.pastLine, '3 plans, 1 habit done');
      expect(d.spent, 2250);
      expect(d.gaps, isEmpty);
    });

    test('the week strip marks plans, big days and payments due', () {
      final week = computeWeekStrip(
        inputs: calendarInputs(),
        monday: DateTime.utc(2026, 10, 19),
        today: DateTime.utc(2026, 10, 21),
        who: V3CalendarWho.together,
      );
      expect(week[0].isPast, isTrue);
      expect(week[2].isToday, isTrue);
      expect(week[3].hasPaymentDue, isTrue);
      expect(week[4].hasBigDay, isTrue);
      expect(week[6].hasPaymentDue, isTrue);
    });

    test('hidden-chip lines follow the prototype', () {
      expect(V3CalendarShow.all.hiddenNote, isNull);
      expect(
        const V3CalendarShow(habits: false, routines: false).hiddenNote,
        'Plans only. Tap Habits or Routine to bring them back.',
      );
      expect(
        const V3CalendarShow(routines: false).hiddenNote,
        'Routine hidden. Tap the chip to bring it back.',
      );
      expect(
        const V3CalendarShow(
          plans: false,
          habits: false,
          routines: false,
        ).hiddenNote,
        'Nothing to show. Tap a chip to bring it back.',
      );
      expect(V3CalendarShow.decode('p1h0r0b1').encode(), 'p1h0r0b1');
    });

    test('overlapping cards sit side by side', () {
      const a = V3ScheduleItem(
        kind: V3ScheduleKind.plan,
        id: 'a',
        title: 'Dinner at Riya and Karan’s',
        startMinute: 20 * 60,
        endMinute: 22 * 60,
        owner: V3TimeOwner.both,
      );
      const b = V3ScheduleItem(
        kind: V3ScheduleKind.plan,
        id: 'b',
        title: 'Team dinner',
        startMinute: 20 * 60,
        endMinute: 21 * 60,
        owner: V3TimeOwner.partner,
      );
      const c = V3ScheduleItem(
        kind: V3ScheduleKind.plan,
        id: 'c',
        title: 'Later',
        startMinute: 23 * 60,
        endMinute: 23 * 60 + 30,
        owner: V3TimeOwner.both,
      );
      final out = layoutTimeline([a, b, c], startMinute: 18 * 60);
      final byId = {for (final p in out) p.item.id: p};
      expect(byId['a']!.columns, 2);
      expect(byId['b']!.column, 1);
      expect(byId['c']!.columns, 1);
    });
  });

  group('page', () {
    testWidgets('every section from the fixture (Both)', (tester) async {
      await _pump(tester);
      expect(find.text('Wednesday'), findsOneWidget);
      expect(find.text('21 Oct · today'), findsOneWidget);
      expect(find.bySemanticsLabel('View, Together'), findsOneWidget);
      expect(_text("Riya's birthday is on Friday"), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(V3CalendarDayPage.allDayKey),
          matching: _text('Cook at home, 0 of 5 this week'),
        ),
        findsOneWidget,
      );
      expect(_text('₹5,631 spent today'), findsOneWidget);
      expect(find.text('REST OF TODAY'), findsOneWidget);
      expect(_text('free together, in 2 gaps'), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.freeStripKey), findsOneWidget);
      expect(find.text('Schedule'), findsOneWidget);
      expect(find.text('Fill the gaps'), findsOneWidget);
      expect(_text('2 quick things'), findsOneWidget);
    });

    testWidgets('Saba: the view menu switches the page, not saved (V3.15b)', (
      tester,
    ) async {
      await _pump(tester);
      await tester.tap(find.byKey(V3CalendarDayPage.whoPillKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3CalendarDayPage.whoMenuKey), findsOneWidget);
      expect(find.text('SHOW'), findsNothing);
      expect(find.text('Together'), findsOneWidget);
      await tester.tap(
        find.byKey(V3CalendarDayPage.whoOptionKey(V3CalendarWho.viewer)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3CalendarDayPage.whoMenuKey), findsNothing);
      expect(_text('₹3,140 spent today'), findsOneWidget);
      expect(_text('free, in '), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.otherFreeKey), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('v3_calendar_who_${V3TimeFixture.youId}'), isNull);
    });

    testWidgets('each chip filters the schedule and stays on this phone', (
      tester,
    ) async {
      await _pump(tester);
      Finder card(String id) => find.byKey(V3CalendarTimeline.itemKey(id));
      expect(card('re_lights_out'), findsOneWidget);
      expect(card('h_read'), findsOneWidget);
      expect(card('plan_call_amma'), findsOneWidget);

      await tester.tap(find.byKey(V3CalendarDayPage.chipKey('routines')));
      await tester.pumpAndSettle();
      expect(card('re_lights_out'), findsNothing);
      expect(
        find.text('Routine hidden. Tap the chip to bring it back.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(V3CalendarDayPage.chipKey('habits')));
      await tester.pumpAndSettle();
      expect(card('h_read'), findsNothing);
      expect(
        find.text('Plans only. Tap Habits or Routine to bring them back.'),
        findsOneWidget,
      );
      expect(_text('1 plan left today'), findsOneWidget);

      await tester.tap(find.byKey(V3CalendarDayPage.chipKey('plans')));
      await tester.pumpAndSettle();
      expect(card('plan_call_amma'), findsNothing);

      await tester.ensureVisible(
        find.byKey(V3CalendarDayPage.chipKey('big_days')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3CalendarDayPage.chipKey('big_days')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3CalendarDayPage.bigDayRowKey), findsNothing);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('v3_calendar_show_${V3TimeFixture.youId}'),
        'p0h0r0b0',
      );
    });

    testWidgets('earlier today: closed on today, opens and closes', (
      tester,
    ) async {
      await _pump(tester);
      Finder coffee() => find.byKey(V3CalendarTimeline.itemKey('re_coffee'));
      expect(_text('2 plans, 1 habit done'), findsOneWidget);
      expect(coffee(), findsNothing);
      await tester.tap(find.byKey(V3CalendarDayPage.earlierKey));
      await tester.pumpAndSettle();
      expect(coffee(), findsOneWidget);
      await tester.tap(find.byKey(V3CalendarDayPage.earlierKey));
      await tester.pumpAndSettle();
      expect(coffee(), findsNothing);
    });

    testWidgets('another day shows the whole day with no earlier row', (
      tester,
    ) async {
      await _pump(tester, day: DateTime(2026, 10, 22));
      expect(find.text('Thursday'), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.earlierKey), findsNothing);
      expect(
        find.byKey(V3CalendarTimeline.itemKey('re_coffee')),
        findsOneWidget,
      );
      expect(find.byKey(V3CalendarTimeline.nowLineKey), findsNothing);
    });

    testWidgets('the now line follows the injected clock', (tester) async {
      await _pump(tester);
      final at630 = tester.getTopLeft(
        find.byKey(V3CalendarTimeline.nowLineKey),
      );
      expect(
        find.descendant(
          of: find.byKey(V3CalendarTimeline.nowLineKey),
          matching: find.text('6:30'),
        ),
        findsOneWidget,
      );
      await _pump(tester, now: DateTime(2026, 10, 21, 18, 50));
      final at650 = tester.getTopLeft(
        find.byKey(V3CalendarTimeline.nowLineKey),
      );
      expect(
        find.descendant(
          of: find.byKey(V3CalendarTimeline.nowLineKey),
          matching: find.text('6:50'),
        ),
        findsOneWidget,
      );
      expect(at650.dy - at630.dy, closeTo(kTimelineHourHeight * 20 / 60, 0.5));
    });

    testWidgets('a past day: what the day was, no red, no strip', (
      tester,
    ) async {
      await _pump(tester, day: DateTime(2026, 10, 20));
      // V3.17c: HOW IT WENT in place of the weekday section.
      expect(find.text('TUESDAY'), findsNothing);
      expect(find.byKey(V3CalendarDayPage.wentCardKey), findsOneWidget);
      expect(find.text('HOW IT WENT'), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.freeStripKey), findsNothing);
      expect(find.text('Fill the gaps'), findsNothing);
    });

    testWidgets('a clash: the two plans sit side by side', (tester) async {
      await _pump(tester, day: DateTime(2026, 10, 23));
      final a = tester.getRect(
        find.byKey(V3CalendarTimeline.itemKey('plan_clash_a')),
      );
      final b = tester.getRect(
        find.byKey(V3CalendarTimeline.itemKey('plan_clash_b')),
      );
      expect(a.overlaps(b), isFalse);
      expect(b.left, greaterThan(a.left));
      expect(_text("Riya's birthday is today"), findsOneWidget);
    });

    testWidgets('an empty day and a day with 30 items', (tester) async {
      await _pump(
        tester,
        sources: AsyncValue.data(V3TimeFixture.dayOne().toSources()),
      );
      // V3.17a: with no plans, routines or habits it is Time's day one.
      expect(find.byKey(V3CalendarDayPage.dayOneKey), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.bigDayRowKey), findsNothing);

      final many = [
        for (var i = 0; i < 30; i++)
          _plan(
            'p$i',
            'Plan $i',
            DateTime(2026, 10, 22, 6 + i ~/ 2, (i % 2) * 30),
            DateTime(2026, 10, 22, 7 + i ~/ 2),
            owner: i.isEven ? 'both' : V3TimeFixture.ancyId,
          ),
      ];
      await _pump(
        tester,
        day: DateTime(2026, 10, 22),
        sources: AsyncValue.data(timeSourcesWith(plans: many)),
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3CalendarTimeline.itemKey('p29')), findsOneWidget);
    });

    testWidgets('tapping a date moves the page; swiping moves a week', (
      tester,
    ) async {
      await _pump(tester);
      await tester.tap(
        find.byKey(V3CalendarDayPage.dayKey(DateTime.utc(2026, 10, 24))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Saturday'), findsOneWidget);
      await tester.fling(
        find.byKey(V3CalendarDayPage.weekStripKey),
        const Offset(-220, 0),
        300,
      );
      await tester.pumpAndSettle();
      expect(find.text('31 Oct · in 10 days'), findsOneWidget);
      // A month ahead still lays out.
      for (var i = 0; i < 3; i++) {
        await tester.fling(
          find.byKey(V3CalendarDayPage.weekStripKey),
          const Offset(-220, 0),
          300,
        );
        await tester.pumpAndSettle();
      }
      expect(find.text('Saturday'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Fill the gaps: + writes a plan for the tapper, Undo removes', (
      tester,
    ) async {
      final writer = FakeGapPlanWriter();
      await _pump(tester, writer: writer);
      await tester.tap(find.byKey(V3CalendarDayPage.gapAddKey('bill_ac')));
      await tester.pump();
      expect(writer.added.single.title, 'Pay AC instalment');
      expect(writer.added.single.owner, V3TimeFixture.youId);
      expect(writer.added.single.start.hour, 20);
      expect(
        writer.added.single.end.difference(writer.added.single.start),
        const Duration(minutes: 2),
      );
      expect(_text('Pay AC instalment goes in tonight’s gap'), findsOneWidget);
      expect(_text('1 quick thing'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(writer.removed, ['gap_plan_1']);
      expect(_text('2 quick things'), findsOneWidget);
    });

    group('Fill the gaps to-dos (V3.8d)', () {
      const shelf = GapTodo(
        id: 'todo_shelf',
        title: 'Fix the shelf',
        estimateMinutes: 45,
      );
      List<String> offered(List<GapTodo> todos) => [
        for (final g in computeCalendarDay(
          inputs: calendarInputs(todos: todos),
          day: DateTime.utc(2026, 10, 21),
          now: _now,
          who: V3CalendarWho.together,
        ).gaps)
          g.job.id,
      ];

      test('an open to-do with an estimate is offered in a gap that fits', () {
        expect(offered(const [shelf]), contains('todo_shelf'));
      });
      test('no estimate: not offered', () {
        expect(
          offered(const [GapTodo(id: 'todo_none', title: 'Call the bank')]),
          isNot(contains('todo_none')),
        );
      });
      test('done: not offered', () {
        expect(
          offered(const [
            GapTodo(
              id: 'todo_done',
              title: 'Fix the shelf',
              estimateMinutes: 45,
              isDone: true,
            ),
          ]),
          isNot(contains('todo_done')),
        );
      });
      test('too long for any gap today or tomorrow: not offered', () {
        expect(
          offered(const [
            GapTodo(
              id: 'todo_long',
              title: 'Paint the room',
              estimateMinutes: 600,
            ),
          ]),
          isNot(contains('todo_long')),
        );
      });

      testWidgets('+ makes it a plan for the tapper with Undo; ticking it '
          'later keeps the plan', (tester) async {
        final writer = FakeGapPlanWriter();
        await _pump(tester, writer: writer, todos: const [shelf]);
        await tester.tap(find.byKey(V3CalendarDayPage.gapAddKey('todo_shelf')));
        await tester.pump();
        expect(writer.added.single.title, 'Fix the shelf');
        expect(writer.added.single.owner, V3TimeFixture.youId);
        expect(
          writer.added.single.end.difference(writer.added.single.start),
          const Duration(minutes: 45),
        );
        expect(_text('Fix the shelf goes in tonight’s gap'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(writer.removed, ['gap_plan_1']);

        // Add again, then tick the to-do: it leaves Fill the gaps and the
        // plan is not taken back.
        await tester.tap(find.byKey(V3CalendarDayPage.gapAddKey('todo_shelf')));
        await tester.pumpAndSettle(const Duration(seconds: 6));
        await _pump(
          tester,
          writer: writer,
          todos: const [
            GapTodo(
              id: 'todo_shelf',
              title: 'Fix the shelf',
              estimateMinutes: 45,
              isDone: true,
            ),
          ],
        );
        expect(
          find.byKey(V3CalendarDayPage.gapAddKey('todo_shelf')),
          findsNothing,
        );
        expect(writer.added, hasLength(2));
        expect(writer.removed, ['gap_plan_1']);
      });
    });

    testWidgets('taps open the item, the habit, the spends and Week', (
      tester,
    ) async {
      V3ScheduleItem? item;
      String? view;
      DateTime? spends;
      String? habit;
      await _pump(
        tester,
        onOpenItem: (i) => item = i,
        onOpenView: (v) => view = v,
        onOpenSpends: (d) => spends = d,
        onOpenHabit: (h) => habit = h,
      );
      await tester.tap(
        find.byKey(V3CalendarTimeline.itemKey('plan_call_amma')),
      );
      expect(item?.id, 'plan_call_amma');
      await tester.tap(find.byKey(V3CalendarDayPage.spentRowKey));
      expect(spends, DateTime.utc(2026, 10, 21));
      await tester.tap(find.byKey(V3CalendarDayPage.habitRowKey('h_cook')));
      expect(habit, 'h_cook');
      await tester.tap(find.byKey(V3CalendarDayPage.viewKey('week')));
      expect(view, 'week');
    });

    testWidgets('text at 200% wraps without overflow', (tester) async {
      await _pump(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.byType(V3FreeStrip), findsOneWidget);
    });

    testWidgets('screen reader order: title, who, strip, all day, free, '
        'schedule', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);
      final order = <String>[];
      int at(Finder f) {
        final id = tester.getSemantics(f).id;
        return order.indexOf('$id');
      }

      void visit(SemanticsNode n) {
        order.add('${n.id}');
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
      final title = at(find.text('Wednesday'));
      final who = at(find.byKey(V3CalendarDayPage.whoPillKey));
      final strip = at(
        find.byKey(V3CalendarDayPage.dayKey(DateTime.utc(2026, 10, 21))),
      );
      final allDay = at(find.byKey(V3CalendarDayPage.spentRowKey));
      final free = at(find.byKey(V3CalendarDayPage.freeStripKey));
      final schedule = at(
        find.byKey(V3CalendarTimeline.itemKey('plan_call_amma')),
      );
      expect(
        [title, who, strip, allDay, free, schedule].every((i) => i >= 0),
        isTrue,
      );
      expect(title < who, isTrue);
      expect(who < strip, isTrue);
      expect(strip < allDay, isTrue);
      expect(allDay < free, isTrue);
      expect(free < schedule, isTrue);
      expect(
        tester.getSemantics(
          find.byKey(V3CalendarTimeline.itemKey('plan_call_amma')),
        ),
        matchesSemantics(
          label: 'Plan, Call with Amma, 7 to 8 PM, Both of you',
          isButton: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });
  });
}
