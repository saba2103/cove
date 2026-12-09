import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/charts/v3_week_dots.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/sheets/v3_routine_sheet.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/habits/habits_data.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_notifications.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:cove/v3/widgets/v3_widgets.dart' show V3ToastHost;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'time/habits_harness.dart' show FakeHabitWriter, habitRow;
import 'time/time_sheets_harness.dart';

// V3.7m: Time switched on across Home, Money and notifications.

const V3TimePeople _people = V3TimePeople(
  viewerId: V3TimeFixture.youId,
  partnerId: V3TimeFixture.ancyId,
  partnerName: 'Ancy',
);
const V3AvatarPerson _saba = V3AvatarPerson(name: 'Saba');
const V3AvatarPerson _ancy = V3AvatarPerson(name: 'Ancy');
final DateTime _now = V3TimeFixture.now; // Wed 21 Oct 2026, 6:30 PM

LocalCalendarEvent _plan(
  String id,
  String title,
  DateTime start,
  DateTime end, {
  String owner = kOwnerBoth,
  bool allDay = false,
  bool bigDay = false,
  String? recurrence,
}) => LocalCalendarEvent(
  id: id,
  homeId: V3TimeFixture.homeId,
  title: title,
  startTime: start,
  endTime: end,
  isAllDay: allDay,
  isBigDay: bigDay,
  recurrence: recurrence,
  owner: owner,
  createdBy: V3TimeFixture.youId,
  createdAt: DateTime(2026, 10, 1),
);

/// Home's layout reads the database; a stub keeps it on the default layout.
class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}

List<Override> _timeOverrides({
  V3TimeSources? sources,
  List<LocalTimeAsk> asks = const [],
  Stream<List<LocalTimeAsk>>? askStream,
  V3TimePeople people = _people,
  V3HabitWriter? habitWriter,
}) => [
  appDatabaseProvider.overrideWithValue(_StubAppDatabase()),
  v3TimeSourcesProvider.overrideWithValue(
    AsyncValue.data(sources ?? V3TimeFixture.today().toSources()),
  ),
  v3TimePeopleProvider.overrideWithValue(people),
  v3TimeAsksProvider.overrideWith((ref) => askStream ?? Stream.value(asks)),
  if (habitWriter != null) v3HabitWriterProvider.overrideWithValue(habitWriter),
];

Future<void> _pumpHome(
  WidgetTester tester, {
  V3SavingsFixture? fixture,
  List<Override> time = const [],
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = const Size(393, 2400)
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final f = fixture ?? V3SavingsFixtures.today();
  await withClock(Clock.fixed(f.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...f.providerOverrides(), ...time],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          home: const V3ToastHost(child: V3Home()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Finder _text(String s) => find.textContaining(s, findRichText: true);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('V3.7m item 1: Home reads the Time maths', () {
    test('Next plan: the next timed plan today, from the Time rows', () {
      final p = homeNextPlanToday(
        sources: V3TimeFixture.today().toSources(),
        people: _people,
        wallNow: _now,
        zone: CoveTimeZone.device,
        viewer: _saba,
        partner: _ancy,
      );
      expect(p?.title, 'Call with Amma');
      expect(p?.startTime, DateTime(2026, 10, 21, 19));
      expect(p?.people, hasLength(2)); // for both of you
    });

    test('Next plan: under way, then all day, then none', () {
      final day = DateTime(2026, 10, 21);
      V3PlanItem? next(List<LocalCalendarEvent> plans) => homeNextPlanToday(
        sources: V3TimeSources(plans: plans),
        people: _people,
        wallNow: _now,
        zone: CoveTimeZone.device,
        viewer: _saba,
        partner: _ancy,
      );
      final ongoing = _plan(
        'p_on',
        'Dinner out',
        day.add(const Duration(hours: 18)),
        day.add(const Duration(hours: 20)),
        owner: V3TimeFixture.youId,
      );
      final allDay = _plan(
        'p_all',
        'Holiday',
        day,
        day.add(const Duration(days: 1)),
        allDay: true,
      );
      final over = _plan(
        'p_over',
        'Lunch',
        day.add(const Duration(hours: 13)),
        day.add(const Duration(hours: 14)),
      );
      expect(next([over, ongoing, allDay])?.title, 'Dinner out');
      expect(next([over, ongoing, allDay])?.people, hasLength(1));
      expect(next([over, allDay])?.isAllDay, isTrue);
      expect(next([over]), isNull);
      expect(next(const []), isNull);
    });

    test('Big days: the next one, counted as Today, Tomorrow, in N days', () {
      final day = DateTime(2026, 10, 21);
      V3BigDaysWidgetData? at(int offset) => homeNextBigDay(
        sources: V3TimeSources(
          plans: [
            _plan(
              'b',
              'Diwali',
              day.add(Duration(days: offset)),
              day.add(Duration(days: offset + 1)),
              allDay: true,
              bigDay: true,
            ),
            _plan(
              'n',
              'Not big',
              day,
              day.add(const Duration(hours: 1)),
            ),
          ],
        ),
        today: _now,
        zone: CoveTimeZone.device,
      );
      expect(at(0)?.countLabel, 'Today');
      expect(at(1)?.countLabel, 'Tomorrow');
      expect(at(18)?.countLabel, 'in 18 days');
      expect(at(-1), isNull); // passed
      expect(
        homeNextBigDay(
          sources: V3TimeFixture.today().toSources(),
          today: _now,
          zone: CoveTimeZone.device,
        )?.title,
        "Riya's birthday",
      );
      expect(
        homeNextBigDay(
          sources: const V3TimeSources(),
          today: _now,
          zone: CoveTimeZone.device,
        ),
        isNull,
      );
    });

    test('Habit widget and the streak sheet use the Habits page streaks', () {
      final s = V3TimeFixture.today().toSources();
      final w = computeV3HabitWidgetDataFromTime(
        sources: s,
        people: _people,
        wallNow: _now,
      );
      final page = computeHabitsPage(
        sources: s,
        people: _people,
        member: V3TimeFixture.youId,
        today: civilDate(_now),
      );
      final rows = {
        for (final g in page.groups)
          for (final r in g.$2) r.id: r,
      };
      expect(w.habits.map((h) => h.id).toSet(), rows.keys.toSet());
      for (final h in w.habits) {
        expect(h.streak, rows[h.id]!.streak, reason: h.name);
        expect(h.isDoneToday, rows[h.id]!.keptToday, reason: h.name);
        expect(h.isWeekly, rows[h.id]!.isWeek, reason: h.name);
      }
      // Morning walk: kept today, so its dot today is ticked.
      final walk = computeV3HabitWidgetDataFromTime(
        sources: s,
        people: _people,
        wallNow: _now,
        preferredHabitId: 'h_walk',
      );
      expect(walk.selectedHabit?.name, 'Morning walk');
      expect(walk.weekStates[_now.weekday - 1], V3WeekDotState.ticked);
    });

    test('a stopped habit and a partner-only habit stay off Home', () {
      final rows = [
        habitRow('h_mine', 'Walk', startedOn: '2026-10-01'),
        habitRow(
          'h_stopped',
          'Run',
          startedOn: '2026-10-01',
          stoppedAt: DateTime(2026, 10, 10, 9),
        ),
        habitRow(
          'h_hers',
          'Yoga',
          startedOn: '2026-10-01',
          createdBy: V3TimeFixture.ancyId,
        ),
      ];
      final w = computeV3HabitWidgetDataFromTime(
        sources: V3TimeSources(habits: rows),
        people: _people,
        wallNow: _now,
      );
      expect(w.habits.map((h) => h.name), ['Walk']);
    });

    test('the headline counts free time from the Time rows when given', () {
      final signals = HomeSignals.fromRecords(
        now: _now,
        userName: 'Saba',
        timeOccurrencesToday: const <TimeOccurrence>[],
        calendarEvents: [
          _plan(
            'p_late',
            'Movie',
            DateTime(2026, 10, 21, 19),
            DateTime(2026, 10, 21, 22),
          ),
        ],
      );
      // The v2 plan list is ignored: the evening is free.
      expect(signals.busyIntervalsToday, isEmpty);
    });
  });

  group('V3.7m item 2: notification targets', () {
    test('plan, routine and habit reminders map to their records', () {
      expect(
        timeNotificationTarget(isHabits: false, eventType: 'plan_reminder'),
        V3TimeNotificationTarget.plan,
      );
      expect(
        timeNotificationTarget(isHabits: false, eventType: 'routine_reminder'),
        V3TimeNotificationTarget.routine,
      );
      expect(
        timeNotificationTarget(isHabits: true, eventType: 'habit_reminder'),
        V3TimeNotificationTarget.habit,
      );
      expect(
        timeNotificationRecordId(V3TimeNotificationTarget.plan, {
          'plan_id': 'p1',
        }),
        'p1',
      );
      expect(
        timeNotificationRecordId(V3TimeNotificationTarget.plan, {'id': 'e1'}),
        'e1',
      );
      expect(
        timeNotificationRecordId(V3TimeNotificationTarget.routine, {
          'routine_event_id': 're1',
        }),
        're1',
      );
      expect(
        timeNotificationRecordId(V3TimeNotificationTarget.habit, {
          'habit_id': 'h1',
        }),
        'h1',
      );
      expect(
        timeNotificationRecordId(V3TimeNotificationTarget.habit, null),
        isNull,
      );
    });
  });

  group('V3.7m item 1: Home with and without Time data', () {
    testWidgets('with Time data: Next plan, Habit and Big days read it', (
      tester,
    ) async {
      await _pumpHome(tester, time: _timeOverrides());
      expect(_text('Call with Amma'), findsOneWidget);
      expect(find.byKey(V3BigDaysWidget.cardKey), findsOneWidget);
      expect(_text("RIYA'S BIRTHDAY"), findsOneWidget);
      expect(_text('Fri · in '), findsOneWidget);
      expect(find.byKey(V3HabitWidget.cardKey), findsOneWidget);
      // No ask is waiting: no Time card.
      expect(find.byKey(V3HomeStateCardSlot.timeAskSlotKey), findsNothing);
    });

    testWidgets('without Time data: quiet Next plan, no Big days', (
      tester,
    ) async {
      await _pumpHome(
        tester,
        time: _timeOverrides(sources: const V3TimeSources()),
      );
      expect(_text('Nothing planned yet.'), findsOneWidget);
      expect(find.byKey(V3BigDaysWidget.cardKey), findsNothing);
      expect(find.byKey(V3HomeStateCardSlot.timeAskSlotKey), findsNothing);
      expect(find.byKey(V3HomeStateCardSlot.timeClashSlotKey), findsNothing);
    });

    testWidgets('a waiting ask shows as the Home state card', (tester) async {
      await _pumpHome(
        tester,
        time: _timeOverrides(asks: V3TimeFixture.today().asks),
      );
      expect(find.byKey(V3HomeStateCardSlot.timeAskSlotKey), findsOneWidget);
      expect(_text('ANCY ASKED YOU'), findsOneWidget);
    });

    testWidgets('rule 5 order: a missed payment comes before a waiting ask', (
      tester,
    ) async {
      await _pumpHome(
        tester,
        fixture: V3SavingsFixtures.missedPayment(),
        time: _timeOverrides(asks: V3TimeFixture.today().asks),
      );
      expect(find.byKey(V3HomeStateCardSlot.timeAskSlotKey), findsNothing);
    });

    testWidgets('the Habit widget keeps through the Habits page writer', (
      tester,
    ) async {
      final writer = FakeHabitWriter();
      await _pumpHome(tester, time: _timeOverrides(habitWriter: writer));
      await withClock(Clock.fixed(_now), () async {
        await tester.ensureVisible(find.byKey(V3HabitWidget.flameButtonKey));
        await tester.tap(find.byKey(V3HabitWidget.flameButtonKey));
        await tester.pumpAndSettle();
      });
      // Gym is selected (due, not kept yet): kept for today.
      expect(writer.keeps, ['h_gym|2026-10-21|true']);
    });
  });

  group('V3.7m item 2: Home entry points', () {
    testWidgets('the Next plan row opens the Day page', (tester) async {
      await _pumpHome(tester, time: _timeOverrides());
      await withClock(Clock.fixed(_now), () async {
        await tester.tap(find.byKey(V3NextPlanWidget.cardKey));
        await tester.pumpAndSettle();
      });
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
    });

    testWidgets('Big days opens the Month page', (tester) async {
      await _pumpHome(tester, time: _timeOverrides());
      await withClock(Clock.fixed(_now), () async {
        await tester.ensureVisible(find.byKey(V3BigDaysWidget.cardKey));
        await tester.tap(find.byKey(V3BigDaysWidget.cardKey));
        await tester.pumpAndSettle();
      });
      expect(find.byType(V3CalendarMonthPage), findsOneWidget);
    });
  });

  group('V3.7m item 2: notification taps open the v3 page or sheet', () {
    Future<void> tap(
      WidgetTester tester,
      V3TimeNotificationTarget target,
      String? id,
    ) async {
      tester.view
        ..physicalSize = const Size(411, 1400) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await V3TimeFixture.today().seed(db);
      await withClock(Clock.fixed(_now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...timeSheetOverrides(),
              appDatabaseProvider.overrideWithValue(db),
              v3HabitWriterProvider.overrideWithValue(FakeHabitWriter()),
              v3TimeAsksProvider.overrideWith((ref) => Stream.value(const [])),
            ],
            child: MaterialApp(
              home: TimeSheetLauncher(
                open: (ctx) => openV3TimeNotification(
                  ctx,
                  db,
                  target: target,
                  id: id,
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(TimeSheetLauncher.openKey));
        await tester.pumpAndSettle();
      });
    }

    testWidgets('a plan reminder opens the plan sheet', (tester) async {
      await tap(tester, V3TimeNotificationTarget.plan, 'plan_call_amma');
      expect(find.byType(V3PlanSheet), findsOneWidget);
      expect(_text('Call with Amma'), findsWidgets);
    });

    testWidgets('a plan that is gone opens nothing over the Time tab', (
      tester,
    ) async {
      await tap(tester, V3TimeNotificationTarget.plan, 'plan_gone');
      expect(find.byType(V3PlanSheet), findsNothing);
    });

    testWidgets('a routine reminder opens the routine sheet', (tester) async {
      await tap(tester, V3TimeNotificationTarget.routine, 're_walk');
      expect(find.byType(V3RoutineSheet), findsOneWidget);
    });

    testWidgets('a routine that is gone opens Routines', (tester) async {
      await tap(tester, V3TimeNotificationTarget.routine, 're_gone');
      expect(find.byType(V3RoutinesPage), findsOneWidget);
    });

    testWidgets('a habit reminder opens the habit page', (tester) async {
      await tap(tester, V3TimeNotificationTarget.habit, 'h_walk');
      expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
    });

    testWidgets('a habit with no id opens Habits', (tester) async {
      await tap(tester, V3TimeNotificationTarget.habit, null);
      expect(find.byType(V3HabitsPage), findsOneWidget);
    });
  });

  group('V3.17h Home: the ask card till you answer (692:42330)', () {
    final waiting = V3TimeFixture.today().asks.firstWhere(
      (a) => a.status == 'waiting',
    );

    testWidgets('above the widgets; gone once answered on the other phone', (
      tester,
    ) async {
      final asks = StreamController<List<LocalTimeAsk>>.broadcast();
      addTearDown(asks.close);
      await _pumpHome(tester, time: _timeOverrides(askStream: asks.stream));
      asks.add([waiting]);
      await tester.pumpAndSettle();
      expect(find.byKey(V3HomeStateCardSlot.timeAskSlotKey), findsOneWidget);
      expect(_text('ANCY ASKED YOU'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(V3HomeStateCardSlot.timeAskSlotKey)).dy <
            tester.getTopLeft(find.byKey(V3HabitWidget.cardKey)).dy,
        isTrue,
      );
      // Answered on the other phone: the sync brings the answer here.
      asks.add([waiting.copyWith(status: 'accepted')]);
      await tester.pumpAndSettle();
      expect(find.byKey(V3HomeStateCardSlot.timeAskSlotKey), findsNothing);
    });

    testWidgets('the phone that asked shows no card (two viewer ids)', (
      tester,
    ) async {
      await _pumpHome(
        tester,
        time: _timeOverrides(
          asks: [waiting],
          people: const V3TimePeople(
            viewerId: V3TimeFixture.ancyId,
            partnerId: V3TimeFixture.youId,
            partnerName: 'Saba',
          ),
        ),
      );
      expect(find.byKey(V3HomeStateCardSlot.timeAskSlotKey), findsNothing);
    });
  });
}
