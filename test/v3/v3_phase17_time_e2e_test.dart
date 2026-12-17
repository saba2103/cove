// V3.17j item 1: Time, end to end.
//
// - The Time tab (the calendar's Day view since V3.17a) on a fresh day one,
//   on a day with plans, routines and habits, on a later day and on a past
//   day, each in Saba's, Ancy's and Together's views.
// - The Week stepped forward and back across a month end and a year end.
// - Every routine and habit opened from the Day view.
// - A plan made with Ask Ancy first on Saba's phone and answered on Ancy's
//   (two viewer ids, user_saba and user_ancy, each phone its own in-memory
//   database, the events passed both ways).
// - Every deep link into Time (Home widgets, notifications, the Routines
//   page, the Habits page) lands where it did before Phase 17
//   (bcc42f68). The old Time page was retired on purpose in V3.17a: links
//   that opened it now open the Day view.
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_time.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/big_days_widget.dart';
import 'package:cove/v3/home/widgets/free_together_widget.dart';
import 'package:cove/v3/home/widgets/habit_widget.dart';
import 'package:cove/v3/home/widgets/next_plan_widget.dart';
import 'package:cove/v3/home/widgets/routines_widget.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/time/add_plan/add_plan_writer.dart';
import 'package:cove/v3/time/add_plan/v3_add_plan_flow.dart';
import 'package:cove/v3/time/asks/ask_data.dart';
import 'package:cove/v3/time/asks/ask_notifications.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/asks/ask_writer.dart';
import 'package:cove/v3/time/asks/v3_ask_card.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart';
import 'package:cove/v3/time/calendar/calendar_timeline.dart';
import 'package:cove/v3/time/calendar/routines_foot.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/habits/v3_habit_form.dart';
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routine_form.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/sheets/time_sheet_writer.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/sheets/v3_routine_sheet.dart';
import 'package:cove/v3/time/time_data.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_notifications.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/time/v3_time_tab.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:cove/v3/widgets/v3_toast.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'time/calendar_day_harness.dart';
import 'time/day_went_harness.dart';
import 'time/habits_harness.dart' show FakeHabitWriter;
import 'time/time_sheets_harness.dart'
    show FakeTickWriter, FakeTimeSheetWriter, TimeSheetLauncher;

Finder _text(String s) => find.textContaining(s, findRichText: true);

/// Wed 21 Oct 2026, 6:30 PM: the fixtures' today.
final DateTime _now = V3TimeFixture.now;

DateTime _utc(int y, int m, int d) => DateTime.utc(y, m, d);

const List<V3CalendarWho> _views = [
  V3CalendarWho.together,
  V3CalendarWho.viewer,
  V3CalendarWho.partner,
];

String _viewName(V3CalendarWho who) => switch (who) {
  V3CalendarWho.together => 'Together',
  V3CalendarWho.viewer => "Saba's view",
  V3CalendarWho.partner => "Ancy's view",
};

// -----------------------------------------------------------------------------
// One phone's Time tab, with the real sheets and pages behind every tap.
// -----------------------------------------------------------------------------

Future<ProviderContainer> _pumpTab(
  WidgetTester tester, {
  required V3TimeSources sources,
  V3CalendarWho who = V3CalendarWho.together,
  DateTime? now,
  Widget? page,
  List<Override> extra = const [],
  Size size = const Size(411, 3000),
}) async {
  final at = now ?? _now;
  SharedPreferences.setMockInitialValues(calendarPrefs());
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  late ProviderContainer container;
  await withClock(Clock.fixed(at), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...calendarDayOverrides(
            who: who,
            now: at,
            sources: AsyncValue.data(sources),
          ),
          v3TimeSheetWriterProvider.overrideWithValue(FakeTimeSheetWriter()),
          v3RoutineTickWriterProvider.overrideWithValue(FakeTickWriter()),
          v3HabitWriterProvider.overrideWithValue(FakeHabitWriter()),
          v3TimeAsksProvider.overrideWith((ref) => Stream.value(const [])),
          ...extra,
        ],
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            return MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(size: size),
                child: V3ToastHost(child: page ?? const V3TimeTab()),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
  return container;
}

Future<void> _tap(
  WidgetTester tester,
  Finder f, {
  DateTime? now,
  bool scroll = true,
}) async {
  await withClock(Clock.fixed(now ?? _now), () async {
    if (scroll) {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
    }
    await tester.tap(f);
    await tester.pumpAndSettle();
  });
}

/// Picks [day] on the week strip (no scrolling: the strip is a pager).
Future<void> _pickDay(WidgetTester tester, DateTime day) => _tap(
  tester,
  find.byKey(V3CalendarDayPage.dayKey(_utc(day.year, day.month, day.day))),
  scroll: false,
);

/// Closes whatever is on top of the tab (a sheet or a pushed page).
Future<void> _back(WidgetTester tester) async {
  await withClock(Clock.fixed(_now), () async {
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
  });
}

V3CalendarDayData _dayData(ProviderContainer c, DateTime day) => c
    .read(v3CalendarDayDataProvider(_utc(day.year, day.month, day.day)))
    .value!;

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  // ===========================================================================
  // 1. The Time tab on four kinds of day, in three views.
  // ===========================================================================
  group('the Time tab on four kinds of day, in three views', () {
    for (final who in _views) {
      final name = _viewName(who);
      final partner = who == V3CalendarWho.partner;

      testWidgets('day one, $name: the empty day and the three starters', (
        tester,
      ) async {
        await _pumpTab(
          tester,
          sources: V3TimeFixture.dayOne().toSources(),
          who: who,
        );
        expect(find.byType(V3CalendarDayPage), findsOneWidget);
        expect(find.byKey(V3CalendarDayPage.dayOneKey), findsOneWidget);
        expect(find.text('Nothing planned'), findsOneWidget);
        expect(_text('Add a plan'), findsWidgets);
        expect(_text('Set up routines'), findsOneWidget);
        expect(_text('Start a habit'), findsOneWidget);
        expect(find.byKey(V3CalendarDayPage.habitsTodayKey), findsNothing);
        expect(find.byKey(V3CalendarDayPage.weekStripKey), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('today with plans, routines and habits, $name', (
        tester,
      ) async {
        final c = await _pumpTab(
          tester,
          sources: V3TimeFixture.today().toSources(),
          who: who,
        );
        final d = _dayData(c, _now);
        expect(d.isToday, isTrue);
        expect(d.who, who);
        expect(
          find.text(partner ? "Ancy's day · 21 Oct" : '21 Oct · today'),
          findsOneWidget,
        );
        // The shared plan shows in every view.
        expect(
          find.byKey(V3CalendarTimeline.itemKey('plan_call_amma')),
          findsOneWidget,
        );
        expect(find.byKey(V3CalendarTimeline.nowLineKey), findsOneWidget);
        // Habits today and the Routines line, one row and one stop each.
        expect(d.habitsToday, isNotEmpty);
        expect(find.byKey(V3CalendarDayPage.habitsTodayKey), findsOneWidget);
        for (final h in d.habitsToday) {
          expect(
            find.byKey(V3CalendarDayPage.habitTodayRowKey(h.habitId)),
            findsOneWidget,
          );
        }
        expect(find.byKey(V3CalendarDayPage.routinesFootKey), findsOneWidget);
        for (final s in d.routineStops) {
          expect(
            find.byKey(V3RoutinesFoot.stopKey(s.routineEventId)),
            findsOneWidget,
          );
        }
        expect(find.byKey(V3CalendarDayPage.dayOneKey), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a later day (Sat 24 Oct) from the strip, $name', (
        tester,
      ) async {
        final c = await _pumpTab(tester, sources: wentFrameSources(), who: who);
        await _pickDay(tester, kLaterDay);
        final d = _dayData(c, kLaterDay);
        expect(d.isLater, isTrue);
        expect(find.byKey(V3CalendarDayPage.laterCardKey), findsOneWidget);
        expect(
          find.text(who == V3CalendarWho.together ? 'FREE TOGETHER' : 'FREE'),
          findsOneWidget,
        );
        expect(find.byKey(V3CalendarTimeline.nowLineKey), findsNothing);
        expect(find.byKey(V3CalendarDayPage.wentCardKey), findsNothing);
        // Habits today and the Routines line are today's only.
        expect(find.byKey(V3CalendarDayPage.habitsTodayKey), findsNothing);
        expect(find.byKey(V3CalendarDayPage.routinesFootKey), findsNothing);
        if (partner) {
          expect(find.text("Ancy's day · 24 Oct"), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('a past day (Mon 19 Oct) from the strip, $name', (
        tester,
      ) async {
        final c = await _pumpTab(tester, sources: wentFrameSources(), who: who);
        await _pickDay(tester, kPastDay);
        final w = _dayData(c, kPastDay).went!;
        expect(find.text('HOW IT WENT'), findsOneWidget);
        expect(find.byKey(V3CalendarDayPage.wentCardKey), findsOneWidget);
        expect(_text('of ${w.total} done'), findsOneWidget);
        expect(_text(w.line), findsOneWidget);
        switch (who) {
          case V3CalendarWho.together:
            expect((w.done, w.total), (9, 10));
            expect(_text('Gym was the one that slipped.'), findsOneWidget);
          case V3CalendarWho.viewer:
            expect((w.done, w.total), (7, 8));
            expect(_text('Gym was the one that slipped.'), findsOneWidget);
          case V3CalendarWho.partner:
            expect((w.done, w.total), (5, 5));
            expect(
              _text('Habits 1 of 1 · routines 4 of 4. All of it done.'),
              findsOneWidget,
            );
        }
        expect(find.byKey(V3CalendarTimeline.nowLineKey), findsNothing);
        expect(find.byKey(V3CalendarDayPage.laterCardKey), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    test('Saba and Ancy add up to Together on the past day', () {
      V3DayWent went(V3CalendarWho who) => computeCalendarDay(
        inputs: calendarInputs(sources: wentFrameSources()),
        day: _utc(2026, 10, 19),
        now: _now,
        who: who,
      ).went!;
      final both = went(V3CalendarWho.together);
      final saba = went(V3CalendarWho.viewer);
      final ancy = went(V3CalendarWho.partner);
      // Shared routines count once in Together and once in each own view.
      expect(both.habits, saba.habits + ancy.habits);
      expect(both.plans, saba.plans + ancy.plans);
      expect(both.routines, 4);
    });

    test('Saba and Ancy routines today together make Together', () {
      final ids = {
        for (final who in _views)
          who: computeCalendarDay(
            inputs: calendarInputs(),
            day: _utc(2026, 10, 21),
            now: _now,
            who: who,
          ).routineStops.map((s) => s.routineEventId).toSet(),
      };
      expect(
        ids[V3CalendarWho.viewer]!.union(ids[V3CalendarWho.partner]!),
        ids[V3CalendarWho.together],
      );
    });

    testWidgets('the view switch inside the tab walks all four days', (
      tester,
    ) async {
      final c = await _pumpTab(tester, sources: wentFrameSources());
      for (final who in _views) {
        c.read(v3ViewProvider.notifier).pick(who);
        await tester.pumpAndSettle();
        for (final day in [kPastDay, _now, kLaterDay]) {
          await _pickDay(tester, day);
          expect(find.byType(V3CalendarDayPage), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    });
  });

  // ===========================================================================
  // 2. The Week, across a month end and a year end.
  // ===========================================================================
  group('the Week steps across a month end and a year end', () {
    Future<void> week(
      WidgetTester tester, {
      required DateTime now,
      required V3CalendarWho who,
    }) async {
      await _pumpTab(
        tester,
        sources: V3TimeFixture.today().toSources(),
        who: who,
        now: now,
      );
      await _tap(
        tester,
        find.byKey(V3CalendarDayPage.viewKey('week')),
        now: now,
      );
      expect(find.byType(V3CalendarWeekPage), findsOneWidget);
    }

    Future<void> step(WidgetTester tester, Key key, DateTime now) =>
        _tap(tester, find.byKey(key), now: now);

    void expectWeek(String title, String sub, String label) {
      expect(find.text(title), findsOneWidget, reason: title);
      expect(_text(sub), findsWidgets, reason: sub);
      expect(find.text(label), findsOneWidget, reason: label);
    }

    for (final who in _views) {
      final name = _viewName(who);
      testWidgets('October into November and back, $name', (tester) async {
        await week(tester, now: _now, who: who);
        expectWeek('This week', '19 to 25 Oct', 'REST OF THE WEEK');
        await step(tester, V3CalendarWeekPage.nextKey, _now);
        expectWeek('Next week', '26 Oct to 1 Nov', 'THE WEEK AHEAD');
        await step(tester, V3CalendarWeekPage.nextKey, _now);
        expectWeek('Week of 2 Nov', '2 Nov to 8 Nov', 'THE WEEK AHEAD');
        await step(tester, V3CalendarWeekPage.prevKey, _now);
        await step(tester, V3CalendarWeekPage.prevKey, _now);
        expectWeek('This week', '19 to 25 Oct', 'REST OF THE WEEK');
        await step(tester, V3CalendarWeekPage.prevKey, _now);
        expectWeek('Last week', '12 Oct to 18 Oct', 'THE WEEK GONE');
        await step(tester, V3CalendarWeekPage.prevKey, _now);
        expectWeek('Week of 5 Oct', '5 Oct to 11 Oct', 'THE WEEK GONE');
        expect(tester.takeException(), isNull);
      });

      testWidgets('December into January and back, $name', (tester) async {
        final dec = DateTime(2026, 12, 23, 18, 30);
        await week(tester, now: dec, who: who);
        expectWeek('This week', '21 to 27 Dec', 'REST OF THE WEEK');
        await step(tester, V3CalendarWeekPage.nextKey, dec);
        expectWeek('Next week', '28 Dec to 3 Jan', 'THE WEEK AHEAD');
        expect(
          find.byKey(V3CalendarWeekPage.dayRowKey(_utc(2027, 1, 1))),
          findsOneWidget,
        );
        await step(tester, V3CalendarWeekPage.nextKey, dec);
        expectWeek('Week of 4 Jan', '4 Jan to 10 Jan', 'THE WEEK AHEAD');
        await step(tester, V3CalendarWeekPage.prevKey, dec);
        expectWeek('Next week', '28 Dec to 3 Jan', 'THE WEEK AHEAD');
        await step(tester, V3CalendarWeekPage.prevKey, dec);
        await step(tester, V3CalendarWeekPage.prevKey, dec);
        expectWeek('Last week', '14 Dec to 20 Dec', 'THE WEEK GONE');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a new year looks back across it (6 Jan 2027)', (tester) async {
      final jan = DateTime(2027, 1, 6, 9);
      await week(tester, now: jan, who: V3CalendarWho.together);
      expectWeek('This week', '4 to 10 Jan', 'REST OF THE WEEK');
      await step(tester, V3CalendarWeekPage.prevKey, jan);
      expectWeek('Last week', '28 Dec to 3 Jan', 'THE WEEK GONE');
      await step(tester, V3CalendarWeekPage.prevKey, jan);
      expectWeek('Week of 21 Dec', '21 Dec to 27 Dec', 'THE WEEK GONE');
      expect(tester.takeException(), isNull);
    });
  });

  // ===========================================================================
  // 3. Every routine and habit, opened from the Day view.
  // ===========================================================================
  group('every routine and habit opens from the Day view', () {
    for (final who in _views) {
      final name = _viewName(who);
      testWidgets('the Routines line, Habits today and the schedule, $name', (
        tester,
      ) async {
        final c = await _pumpTab(
          tester,
          sources: V3TimeFixture.today().toSources(),
          who: who,
        );
        final d = _dayData(c, _now);
        // Every stop on the Routines line: the routine's own sheet.
        expect(d.routineStops, isNotEmpty);
        for (final s in d.routineStops) {
          await _tap(
            tester,
            find.byKey(V3RoutinesFoot.stopKey(s.routineEventId)),
          );
          expect(
            find.byKey(V3RoutineSheet.sheetKey),
            findsOneWidget,
            reason: s.title,
          );
          expect(_text(s.title), findsWidgets);
          await _back(tester);
          expect(find.byKey(V3RoutineSheet.sheetKey), findsNothing);
        }
        // Every habit in Habits today: the habit's page.
        for (final h in d.habitsToday) {
          await _tap(
            tester,
            find.byKey(V3CalendarDayPage.habitTodayRowKey(h.habitId)),
          );
          expect(
            find.byKey(V3HabitView.pageKey),
            findsOneWidget,
            reason: h.name,
          );
          expect(_text(h.name), findsWidgets);
          await _back(tester);
          expect(find.byKey(V3HabitView.pageKey), findsNothing);
        }
        // Every routine and habit in the schedule, earlier ones too.
        if (find.byKey(V3CalendarDayPage.earlierKey).evaluate().isNotEmpty) {
          await _tap(tester, find.byKey(V3CalendarDayPage.earlierKey));
        }
        final opened = <V3ScheduleKind>{};
        for (final i in d.items) {
          if (i.kind == V3ScheduleKind.plan) continue;
          opened.add(i.kind);
          final f = find.byKey(V3CalendarTimeline.itemKey(i.id));
          expect(f, findsOneWidget, reason: i.title);
          await _tap(tester, f);
          expect(
            find.byKey(
              i.kind == V3ScheduleKind.routine
                  ? V3RoutineSheet.sheetKey
                  : V3HabitView.pageKey,
            ),
            findsOneWidget,
            reason: i.title,
          );
          await _back(tester);
        }
        expect(opened, contains(V3ScheduleKind.routine));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('All routines opens Routines; Tracker opens Habits', (
      tester,
    ) async {
      await _pumpTab(tester, sources: V3TimeFixture.today().toSources());
      await _tap(tester, find.byKey(V3RoutinesFoot.allRoutinesKey));
      expect(find.byType(V3RoutinesPage), findsOneWidget);
      await _back(tester);
      await _tap(tester, find.byKey(V3CalendarDayPage.trackerKey));
      expect(find.byType(V3HabitsPage), findsOneWidget);
      await _back(tester);
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
    });
  });

  // ===========================================================================
  // 4. Ask Ancy first on Saba's phone, answered on Ancy's.
  // ===========================================================================
  group('Ask Ancy first, between two phones', () {
    late _Phone saba;
    late _Phone ancy;
    setUp(() {
      saba = _Phone(_sabaId);
      ancy = _Phone(_ancyId);
    });
    tearDown(() async {
      await saba.db.close();
      await ancy.db.close();
    });

    /// Saba makes "Dinner at Riya's" for both on Sat 24 Oct with Ask Ancy
    /// first on, through Add plan; the events go to Ancy's phone.
    Future<(LocalCalendarEvent, LocalTimeAsk)> askFromSaba(
      WidgetTester tester,
    ) async {
      await _pumpPhone(
        tester,
        saba,
        TimeSheetLauncher(
          open: (ctx) => V3AddPlanFlow.show(ctx, day: kLaterDay),
        ),
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      await tester.enterText(find.byKey(V3AddPlanFlow.nameKey), _planTitle);
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(V3AddPlanFlow.nextKey));
      expect(find.text('Ask Ancy first'), findsOneWidget);
      await _tap(tester, find.byKey(V3AddPlanFlow.askFirstKey));
      await _tap(tester, find.byKey(V3AddPlanFlow.askKey));
      expect(find.text('Asked Ancy'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));

      final plan = (await saba.plans()).single;
      final ask = (await saba.asks()).single;
      expect(plan.title, _planTitle);
      expect(plan.owner, _sabaId, reason: "not on Ancy's calendar till yes");
      expect(civilDate(plan.startTime), _utc(2026, 10, 24));
      expect(ask.status, kAskWaiting);
      expect((ask.fromMember, ask.toMember), (_sabaId, _ancyId));
      expect(ask.subjectId, plan.id);
      await saba.relayTo(ancy);
      return (plan, ask);
    }

    /// Ancy taps the ask's notification: the Day page on the ask's day.
    Future<void> ancyOpensTheAsk(WidgetTester tester) async {
      final created = saba.sent.lastWhere(
        (e) => e.type == TimeEventTypes.askCreated,
      );
      final day = timeAskNotificationDay(created.payload, CoveTimeZone.device);
      expect(day, _utc(2026, 10, 24));
      await _pumpPhone(
        tester,
        ancy,
        TimeSheetLauncher(open: (ctx) => openTimeAskNotification(ctx, day)),
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
      expect(find.text('Saturday'), findsOneWidget);
      expect(find.byKey(V3AskCard.cardKey), findsOneWidget);
      expect(find.text('SABA ASKED YOU'), findsOneWidget);
      expect(_text(_planTitle), findsWidgets);
    }

    testWidgets("Saba's phone waits; Ancy says I'm in; both have it", (
      tester,
    ) async {
      final (plan, ask) = await askFromSaba(tester);
      // Saba's plan sheet: Waiting for Ancy.
      await _pumpPhone(tester, saba, V3PlanSheet(planId: plan.id));
      expect(find.byKey(V3PlanSheet.waitingKey), findsOneWidget);
      expect(_text('Waiting for Ancy'), findsOneWidget);
      // Ancy's phone has the ask and the plan, still Saba's own.
      expect((await ancy.ask(ask.id))!.status, kAskWaiting);
      expect((await ancy.plan(plan.id))!.owner, _sabaId);
      // Only the person asked is told, and the words name the plan.
      final created = saba.sent.lastWhere(
        (e) => e.type == TimeEventTypes.askCreated,
      );
      expect(created.payload[kAskSubjectTitleKey], _planTitle);

      await ancyOpensTheAsk(tester);
      await _tap(tester, find.byKey(V3AskCard.yesKey));
      expect(find.byKey(V3AskCard.cardKey), findsNothing);
      await tester.pump(const Duration(seconds: 4));
      await ancy.relayTo(saba);

      for (final p in [saba, ancy]) {
        expect((await p.ask(ask.id))!.status, kAskAccepted, reason: p.userId);
        expect((await p.plan(plan.id))!.owner, kOwnerBoth, reason: p.userId);
      }
      // On both calendars now, in every view of either phone.
      for (final p in [saba, ancy]) {
        for (final who in _views) {
          final d = computeCalendarDay(
            inputs: V3CalendarInputs(
              sources: await p.sources(),
              people: p.people,
            ),
            day: _utc(2026, 10, 24),
            now: _now,
            who: who,
          );
          expect(
            d.items.any((i) => i.id == plan.id),
            isTrue,
            reason: '${p.userId} ${who.name}',
          );
        }
      }
      // Saba's sheet stops waiting.
      await _pumpPhone(tester, saba, V3PlanSheet(planId: plan.id));
      expect(find.byKey(V3PlanSheet.waitingKey), findsNothing);
      // Ancy's Day page has no card left.
      await _pumpPhone(
        tester,
        ancy,
        V3CalendarDayPage(hasBottomNav: false, initialDay: kLaterDay),
      );
      expect(find.byKey(V3AskCard.cardKey), findsNothing);
      expect(find.byKey(V3CalendarTimeline.itemKey(plan.id)), findsOneWidget);
    });

    testWidgets('Ancy says Not this time: the plan stays Saba\'s own', (
      tester,
    ) async {
      final (plan, ask) = await askFromSaba(tester);
      await ancyOpensTheAsk(tester);
      await _tap(tester, find.byKey(V3AskCard.noKey));
      expect(find.byKey(V3AskCard.cardKey), findsNothing);
      await tester.pump(const Duration(seconds: 4));
      await ancy.relayTo(saba);
      for (final p in [saba, ancy]) {
        expect((await p.ask(ask.id))!.status, kAskDeclined, reason: p.userId);
        expect((await p.plan(plan.id))!.owner, _sabaId, reason: p.userId);
      }
      await _pumpPhone(tester, saba, V3PlanSheet(planId: plan.id));
      expect(find.byKey(V3PlanSheet.waitingKey), findsNothing);
      // In Ancy's own view on her phone the plan is not hers.
      final own = computeCalendarDay(
        inputs: V3CalendarInputs(
          sources: await ancy.sources(),
          people: ancy.people,
        ),
        day: _utc(2026, 10, 24),
        now: _now,
        who: V3CalendarWho.viewer,
      );
      expect(own.items.any((i) => i.id == plan.id), isFalse);
    });
  });

  // ===========================================================================
  // 5. Deep links land where they did before Phase 17.
  // ===========================================================================
  group('deep links land where they did before Phase 17', () {
    late AppDatabase db;
    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      await V3TimeFixture.today().seed(db);
    });
    tearDown(() => db.close());

    Future<void> home(WidgetTester tester, Widget widget) async {
      await _pumpTab(
        tester,
        sources: V3TimeFixture.today().toSources(),
        page: Scaffold(body: ListView(children: [widget])),
        extra: [
          appDatabaseProvider.overrideWithValue(db),
          v3ShellProvider.overrideWith(_V3On.new),
        ],
      );
    }

    testWidgets('Home, Next plan: the Day page on the plan\'s day', (
      tester,
    ) async {
      await home(
        tester,
        V3NextPlanWidget(
          data: V3NextPlanWidgetData(
            now: _now,
            nextPlan: V3PlanItem(
              id: 'plan_riya',
              title: 'Dinner at Riya\'s',
              startTime: DateTime(2026, 10, 24, 20),
              people: const [],
            ),
          ),
        ),
      );
      await _tap(tester, find.byKey(V3NextPlanWidget.cardKey));
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
      expect(find.text('Saturday'), findsOneWidget);
    });

    testWidgets('Home, Free together: the Day page, today', (tester) async {
      await home(
        tester,
        const V3FreeTogetherWidget(
          data: V3FreeTogetherWidgetData(
            hasCalendar: true,
            windowsToday: [120],
            startMinute: 13 * 60,
            endMinute: 15 * 60,
            weekMinutes: 600,
          ),
        ),
      );
      await _tap(tester, find.byKey(V3FreeTogetherWidget.cardKey));
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
      expect(find.text('21 Oct · today'), findsOneWidget);
    });

    testWidgets('Home, Big days: the Month page', (tester) async {
      await home(
        tester,
        V3BigDaysWidget(
          data: V3BigDaysWidgetData(
            planId: 'plan_riya_birthday',
            title: "Riya's birthday",
            day: DateTime(2026, 10, 23),
            daysAway: 2,
          ),
        ),
      );
      await _tap(tester, find.byKey(V3BigDaysWidget.cardKey));
      expect(find.byType(V3CalendarMonthPage), findsOneWidget);
    });

    testWidgets('Home, Routines: the Routines page', (tester) async {
      await home(
        tester,
        const V3RoutinesWidget(
          data: V3RoutinesWidgetData(
            hasRoutines: true,
            left: 2,
            doneToday: 1,
            nextTitle: 'Evening walk',
            nextStartMinute: 19 * 60,
          ),
        ),
      );
      await _tap(tester, find.byKey(V3RoutinesWidget.cardKey));
      expect(find.byType(V3RoutinesPage), findsOneWidget);
    });

    testWidgets('Home, Habit: the Habits page', (tester) async {
      const walk = V3HabitOptionItem(
        id: 'h_walk',
        name: 'Morning walk',
        streak: 3,
        isDoneToday: false,
        isDueToday: true,
      );
      await home(
        tester,
        V3HabitWidget(
          data: V3HabitWidgetData(
            now: _now,
            habits: const [walk],
            selectedHabit: walk,
          ),
        ),
      );
      await _tap(tester, find.byKey(V3HabitWidget.cardKey));
      expect(find.byType(V3HabitsPage), findsOneWidget);
    });

    Future<void> notify(
      WidgetTester tester,
      V3TimeNotificationTarget target,
      String? id,
    ) async {
      await _pumpTab(
        tester,
        sources: V3TimeFixture.today().toSources(),
        page: TimeSheetLauncher(
          open: (ctx) =>
              openV3TimeNotification(ctx, db, target: target, id: id),
        ),
        extra: [appDatabaseProvider.overrideWithValue(db)],
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
    }

    testWidgets('notification, a plan: its sheet', (tester) async {
      await notify(tester, V3TimeNotificationTarget.plan, 'plan_call_amma');
      expect(find.byType(V3PlanSheet), findsOneWidget);
      expect(_text('Call with Amma'), findsWidgets);
    });

    testWidgets('notification, a plan that is gone: nothing opens', (
      tester,
    ) async {
      await notify(tester, V3TimeNotificationTarget.plan, 'plan_gone');
      expect(find.byType(V3PlanSheet), findsNothing);
    });

    testWidgets('notification, a routine: its sheet', (tester) async {
      await notify(tester, V3TimeNotificationTarget.routine, 're_walk');
      expect(find.byType(V3RoutineSheet), findsOneWidget);
    });

    testWidgets('notification, a routine that is gone: Routines', (
      tester,
    ) async {
      await notify(tester, V3TimeNotificationTarget.routine, 're_gone');
      expect(find.byType(V3RoutinesPage), findsOneWidget);
    });

    testWidgets('notification, a habit: its page', (tester) async {
      await notify(tester, V3TimeNotificationTarget.habit, 'h_walk');
      expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
    });

    testWidgets('notification, a habit with no id: Habits', (tester) async {
      await notify(tester, V3TimeNotificationTarget.habit, null);
      expect(find.byType(V3HabitsPage), findsOneWidget);
    });

    testWidgets('notification, an ask: the Day page on its day', (
      tester,
    ) async {
      final day = timeAskNotificationDay({
        'proposed_start': DateTime(2026, 10, 23, 20).toUtc().toIso8601String(),
      }, CoveTimeZone.device);
      await _pumpTab(
        tester,
        sources: V3TimeFixture.today().toSources(),
        page: TimeSheetLauncher(
          open: (ctx) => openTimeAskNotification(ctx, day),
        ),
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
      expect(find.text('Friday'), findsOneWidget);
    });

    testWidgets('the Routines page: a row opens its sheet, + the form', (
      tester,
    ) async {
      final c = await _pumpTab(
        tester,
        sources: V3TimeFixture.today().toSources(),
        extra: [appDatabaseProvider.overrideWithValue(db)],
      );
      await _tap(tester, find.byKey(V3RoutinesFoot.allRoutinesKey));
      expect(find.byType(V3RoutinesPage), findsOneWidget);
      final stop = _dayData(c, _now).routineStops.first.routineEventId;
      await _tap(tester, find.byKey(V3RoutinesPage.rowKey(stop)));
      expect(find.byKey(V3RoutineSheet.sheetKey), findsOneWidget);
      await _back(tester);
      await _tap(tester, find.byKey(V3RoutinesPage.addKey));
      expect(find.byKey(V3RoutineForm.formKey), findsOneWidget);
      await _back(tester);
      await _back(tester);
      expect(find.byType(V3RoutinesPage), findsNothing);
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
    });

    testWidgets('the Habits page: a row opens its page, + the form', (
      tester,
    ) async {
      final c = await _pumpTab(
        tester,
        sources: V3TimeFixture.today().toSources(),
        extra: [appDatabaseProvider.overrideWithValue(db)],
      );
      await _tap(tester, find.byKey(V3CalendarDayPage.trackerKey));
      expect(find.byType(V3HabitsPage), findsOneWidget);
      final habit = _dayData(c, _now).habitsToday.first;
      final row = find.byKey(V3HabitsPage.rowKey(habit.habitId));
      await _tap(tester, row.first);
      expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
      await _back(tester);
      await _tap(tester, find.byKey(V3HabitsPage.addKey));
      expect(find.byKey(V3HabitForm.formKey), findsOneWidget);
      await _back(tester);
      await _back(tester);
      expect(find.byType(V3HabitsPage), findsNothing);
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
    });

    testWidgets('the Time tab itself: the Day view where the old page was', (
      tester,
    ) async {
      // bcc42f68's shell returned V3TimePage (Next up, the day strip,
      // Routines today, the three doors); V3.17a retired it on purpose and
      // the shell returns V3TimeTab, which opens on today's Day view.
      await _pumpTab(tester, sources: V3TimeFixture.today().toSources());
      expect(find.byType(V3TimeTab), findsOneWidget);
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
      expect(find.text('21 Oct · today'), findsOneWidget);
      expect(find.bySemanticsLabel('Back'), findsNothing);
    });
  });
}

// -----------------------------------------------------------------------------
// Two phones (Saba's and Ancy's), each its own database; events relayed.
// -----------------------------------------------------------------------------

const String _sabaId = 'user_saba';
const String _ancyId = 'user_ancy';
const String _homeId = 'home_1';
const String _planTitle = "Dinner at Riya's";

class _V3On extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

class _Phone {
  final String userId;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  late final LocalStateStoreImpl store = LocalStateStoreImpl(db);
  final List<({String type, Map<String, dynamic> payload, DateTime at})> sent =
      [];
  int _relayed = 0;
  static int _tick = 0;

  _Phone(this.userId);

  String get other => userId == _sabaId ? _ancyId : _sabaId;

  V3TimePeople get people => V3TimePeople(
    viewerId: userId,
    partnerId: other,
    partnerName: userId == _sabaId ? 'Ancy' : 'Saba',
  );

  V3HomeHeaderData get header => V3HomeHeaderData(
    viewer: V3AvatarPerson(name: userId == _sabaId ? 'Saba' : 'Ancy'),
    partner: V3AvatarPerson(name: userId == _sabaId ? 'Ancy' : 'Saba'),
    currentUserId: userId,
    partnerUserId: other,
  );

  /// The phone's own write path: applied here, queued for the other phone.
  Future<void> emit({
    required String eventType,
    required Map<String, dynamic> payload,
    String? targetHomeId,
  }) async {
    final at = DateTime.utc(2026, 10, 21, 13).add(Duration(seconds: _tick++));
    sent.add((type: eventType, payload: payload, at: at));
    await store.applyEvent(
      homeId: _homeId,
      eventType: eventType,
      payload: payload,
      timestamp: at,
      authorId: userId,
    );
  }

  /// Replays what this phone sent since the last relay on [to].
  Future<void> relayTo(_Phone to) async {
    for (final e in sent.skip(_relayed)) {
      await to.store.applyEvent(
        homeId: _homeId,
        eventType: e.type,
        payload: e.payload,
        timestamp: e.at,
        authorId: userId,
      );
    }
    _relayed = sent.length;
  }

  late final V3AskWriter asker = V3AskWriter(
    homeId: () => _homeId,
    now: () => _now,
    emit: emit,
  );

  Future<List<LocalCalendarEvent>> plans() =>
      db.select(db.localCalendarEvents).get();
  Future<LocalCalendarEvent?> plan(String id) => (db.select(
    db.localCalendarEvents,
  )..where((t) => t.id.equals(id))).getSingleOrNull();
  Future<List<LocalTimeAsk>> asks() => db.select(db.localTimeAsks).get();
  Future<LocalTimeAsk?> ask(String id) => db.getTimeAskById(id);

  Future<V3TimeSources> sources() async => V3TimeSources(
    plans: await plans(),
    routines: await db.select(db.localRoutines).get(),
    routineEvents: await db.select(db.localRoutineEvents).get(),
    ticks: await db.select(db.localRoutineTicks).get(),
    skips: await db.select(db.localRoutineSkips).get(),
    ownerOverrides: await db.select(db.localRoutineOwnerOverrides).get(),
    habits: await db.select(db.localHabits).get(),
    checkins: await db.select(db.localHabitCheckins).get(),
    restDays: await db.select(db.localHabitRestDays).get(),
  );
}

/// Add plan's writer on [p]: the same event the app's writer sends.
class _PhonePlanWriter implements V3AddPlanWriter {
  final _Phone p;
  int _n = 0;
  _PhonePlanWriter(this.p);

  @override
  String homeId() => _homeId;

  @override
  String newId() => 'plan_${p.userId}_${_n++}';

  @override
  Future<void> addPlan(
    LocalCalendarEvent plan, {
    required bool remindHere,
    required int startWallMinute,
  }) => p.emit(
    eventType: 'calendar_event_added',
    payload: {...planPayload(plan), 'created_by': plan.createdBy},
    targetHomeId: plan.homeId,
  );
}

/// [child] on [p]'s phone, reading what is in its database now.
Future<void> _pumpPhone(WidgetTester tester, _Phone p, Widget child) async {
  final sources = await tester.runAsync(p.sources);
  final asks = await tester.runAsync(p.asks);
  SharedPreferences.setMockInitialValues(calendarPrefs());
  tester.view
    ..physicalSize = const Size(411, 1400) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(_now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          calendarViewOverride(V3CalendarWho.together),
          v3TimeSourcesProvider.overrideWithValue(AsyncValue.data(sources!)),
          v3TimePeopleProvider.overrideWithValue(p.people),
          v3HomeHeaderProvider.overrideWithValue(p.header),
          homeClockNowProvider.overrideWithValue(_now),
          v3CalendarBillsProvider.overrideWithValue(const []),
          v3CalendarSpendsProvider.overrideWithValue(const []),
          v3GapPlanWriterProvider.overrideWithValue(FakeGapPlanWriter()),
          v3CalendarGapTodosProvider.overrideWithValue(const []),
          v3TimeAsksProvider.overrideWith((ref) => Stream.value(asks!)),
          v3AskWriterProvider.overrideWithValue(p.asker),
          v3AddPlanWriterProvider.overrideWithValue(_PhonePlanWriter(p)),
          v3TimeSheetWriterProvider.overrideWithValue(FakeTimeSheetWriter()),
          v3RoutineTickWriterProvider.overrideWithValue(FakeTickWriter()),
          v3HabitWriterProvider.overrideWithValue(FakeHabitWriter()),
        ],
        child: MaterialApp(
          home: V3ToastHost(child: Scaffold(body: child)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}
