import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show immutable;

import '../../sync/db/app_database.dart';
import '../commitments/commitment_fixtures.dart';
import 'time_page_data.dart' show V3TimeSources;

/// Deterministic Time data for Phase 7 (`V3.7a` item 9), shaped like the
/// frames: Calendar Day (486:26393), Routines (486:31291), Habits (486:32157),
/// the add-habit frames (486:32722, 486:32808, 486:32884) and Cook with time
/// bought (486:31978).
///
/// PLACEHOLDER: every name, time, date and figure here comes from the frames,
/// which hold placeholder data (decision 11). They describe the kind of record,
/// not real values. Records the frames do not name ("Plan with Ancy", "Weekly
/// call", "Morning stand-up", "Tuesday and Thursday class", "Stretch on
/// weekends") are placeholder fixture names, not copy.
@immutable
class V3TimeFixture {
  static const String homeId = V3CommitmentFixture.homeId;
  static const String youId = V3CommitmentFixture.viewerUserId;
  static const String ancyId = V3CommitmentFixture.partnerUserId;

  /// "Today" in the frames: Wednesday 21 October 2026, 6:30 PM (placeholder).
  static final DateTime now = DateTime(2026, 10, 21, 18, 30);

  final List<LocalCalendarEvent> plans;
  final List<LocalRoutine> routines;
  final List<LocalRoutineEvent> routineEvents;
  final List<LocalHabit> habits;
  final List<LocalHabitCheckin> checkins;
  final List<LocalTimeAsk> asks;
  final List<LocalRoutineTick> ticks;
  final List<LocalRoutineSkip> skips;
  final List<LocalRoutineOwnerOverride> ownerOverrides;
  final List<LocalHabitRestDay> restDays;
  final List<LocalSubscription> bills;

  const V3TimeFixture({
    required this.plans,
    required this.routines,
    required this.routineEvents,
    required this.habits,
    required this.checkins,
    required this.asks,
    required this.ticks,
    required this.skips,
    required this.ownerOverrides,
    required this.restDays,
    required this.bills,
  });

  /// Day one: nothing yet.
  factory V3TimeFixture.dayOne() => const V3TimeFixture(
        plans: [],
        routines: [],
        routineEvents: [],
        habits: [],
        checkins: [],
        asks: [],
        ticks: [],
        skips: [],
        ownerOverrides: [],
        restDays: [],
        bills: [],
      );

  /// The full household on Wed 21 Oct 2026 (placeholder figures).
  factory V3TimeFixture.today() {
    final created = DateTime(2026, 9, 1, 9);

    LocalCalendarEvent plan(
      String id,
      String title,
      DateTime start,
      DateTime end, {
      String owner = 'both',
      bool allDay = false,
      String? recurrence,
      String? daysJson,
      bool bigDay = false,
      int? reminder,
    }) =>
        LocalCalendarEvent(
          id: id,
          homeId: homeId,
          title: title,
          startTime: start,
          endTime: end,
          isAllDay: allDay,
          createdAt: created,
          createdBy: youId,
          recurrence: recurrence,
          owner: owner,
          isBigDay: bigDay,
          reminderMinutes: reminder,
          daysJson: daysJson,
        );

    final plans = <LocalCalendarEvent>[
      // Once, for both, with a reminder 10 minutes before.
      plan(
        'plan_call_amma',
        'Call with Amma',
        DateTime(2026, 10, 21, 19),
        DateTime(2026, 10, 21, 20),
        reminder: 10,
      ),
      // A birthday: a big day, all day, every year.
      plan(
        'plan_riya_birthday',
        "Riya's birthday",
        DateTime(2026, 10, 23),
        DateTime(2026, 10, 23, 23, 59),
        allDay: true,
        recurrence: 'yearly',
        bigDay: true,
      ),
      // Fri 23 clash (486:30961): two plans for you that overlap.
      plan(
        'plan_clash_a',
        'Plan with Ancy',
        DateTime(2026, 10, 23, 19),
        DateTime(2026, 10, 23, 21),
      ),
      plan(
        'plan_clash_b',
        'Weekly call',
        DateTime(2026, 10, 23, 20),
        DateTime(2026, 10, 23, 20, 30),
        owner: youId,
        recurrence: 'weekly',
      ),
      // Every day.
      plan(
        'plan_every_day',
        'Morning stand-up',
        DateTime(2026, 10, 19, 9, 30),
        DateTime(2026, 10, 19, 9, 45),
        owner: ancyId,
        recurrence: 'daily',
      ),
      // Weekdays: 'weekly' with Mon to Fri.
      plan(
        'plan_weekdays',
        'Morning stand-up',
        DateTime(2026, 10, 19, 10),
        DateTime(2026, 10, 19, 10, 15),
        owner: youId,
        recurrence: 'weekly',
        daysJson: '[1,2,3,4,5]',
      ),
      // A custom set of weekdays.
      plan(
        'plan_custom_days',
        'Tuesday and Thursday class',
        DateTime(2026, 10, 20, 7),
        DateTime(2026, 10, 20, 8),
        owner: ancyId,
        recurrence: 'weekly',
        daysJson: '[2,4]',
      ),
    ];

    // Routines (486:31291). One parent routine per job, so each job keeps its
    // own days. Owners: Yours 4, Ancy's 4, Together 3.
    final routines = <LocalRoutine>[];
    final routineEvents = <LocalRoutineEvent>[];
    void routine(
      String id,
      String title,
      int start,
      int takes,
      String owner,
      String frequency,
      String daysJson, {
      int? dayOfMonth,
      int? reminder,
      bool reminderBoth = false,
    }) {
      routines.add(
        LocalRoutine(
          id: 'r_$id',
          homeId: homeId,
          name: title,
          daysJson: daysJson,
          createdAt: created,
        ),
      );
      routineEvents.add(
        LocalRoutineEvent(
          id: id,
          routineId: 'r_$id',
          homeId: homeId,
          title: title,
          startMinutes: start,
          endMinutes: start + takes,
          createdAt: created,
          owner: owner,
          frequency: frequency,
          dayOfMonth: dayOfMonth,
          reminderMinutes: reminder,
          reminderBoth: reminderBoth,
          showOnCalendar: true,
          isActive: true,
        ),
      );
    }

    const everyDay = '[1,2,3,4,5,6,7]';
    routine('re_coffee', 'Coffee together', 6 * 60, 30, 'both', 'daily',
        everyDay,
        reminder: 0, reminderBoth: true);
    routine('re_breakfast', "Lyla and Cabo's breakfast", 7 * 60, 15, ancyId,
        'daily', everyDay);
    routine('re_plants', 'Water the plants', 7 * 60 + 30, 20, youId, 'days',
        '[1,3,5]');
    routine('re_pets_dinner', "Lyla and Cabo's dinner", 18 * 60 + 35, 20,
        ancyId, 'daily', everyDay);
    routine('re_dinner', 'Dinner', 20 * 60, 45, 'both', 'daily', everyDay);
    routine('re_walk', 'Evening walk, Lyla and Cabo', 21 * 60, 30, youId,
        'daily', everyDay,
        reminder: 10);
    routine('re_lights_out', 'Lights out', 22 * 60 + 30, 30, 'both', 'daily',
        everyDay);
    routine('re_bedsheets', 'Change the bedsheets', 10 * 60, 30, ancyId,
        'weekly', '[6]');
    routine('re_meals', "Plan the week's meals", 18 * 60, 20, youId, 'weekly',
        '[7]');
    // Monthly: the parent keeps no weekdays, so a v2 phone never shows it.
    routine('re_gas', 'Book the gas cylinder', 10 * 60, 5, youId, 'monthly',
        '[]',
        dayOfMonth: 1);
    routine('re_purifier', 'Service the water purifier', 11 * 60, 15, ancyId,
        'monthly', '[]',
        dayOfMonth: 15);

    // Habits (486:32157 plus the add-habit frames), one of each schedule and
    // each "when". `cadence` keeps the v2 encoding so v2 screens still read it.
    LocalHabit habit(
      String id,
      String name,
      String cadence,
      int targetDays,
      String whenKind, {
      int? whenMinutes,
      int? reminder,
      bool withBoth = false,
      String? customDaysJson,
      String createdBy = youId,
    }) =>
        LocalHabit(
          id: id,
          homeId: homeId,
          name: name,
          cadence: cadence,
          targetDaysPerWeek: targetDays,
          isArchived: false,
          createdAt: created,
          createdBy: createdBy,
          whenKind: whenKind,
          whenMinutes: whenMinutes,
          reminderMinutes: reminder,
          withBoth: withBoth,
          customDaysJson: customDaysJson,
          startedOn: '2026-09-01',
        );

    final habits = <LocalHabit>[
      habit('h_walk', 'Morning walk', 'daily@07:00', 7, 'morning',
          whenMinutes: 7 * 60, reminder: 0, withBoth: true),
      // "Times a week": cadence 'times_a_week' with the count in
      // targetDaysPerWeek (proposed encoding; V3.7b confirms).
      habit('h_gym', 'Gym', 'times_a_week', 3, 'evening'),
      habit('h_cook', 'Cook at home', 'times_a_week', 5, 'evening',
          withBoth: true),
      habit('h_read', 'Read before bed', 'daily@22:00', 7, 'night',
          whenMinutes: 22 * 60, withBoth: true),
      habit('h_stretch', 'Stretch', 'custom:1,3,5@07:00', 3, 'morning',
          whenMinutes: 7 * 60, reminder: 0, customDaysJson: '[1,3,5]'),
      habit('h_weekdays', 'Morning stand-up', 'custom:1,2,3,4,5', 5,
          'anytime',
          customDaysJson: '[1,2,3,4,5]', createdBy: ancyId),
      habit('h_weekends', 'Stretch on weekends', 'custom:6,7', 2, 'anytime',
          customDaysJson: '[6,7]', createdBy: ancyId),
    ];

    final checkins = <LocalHabitCheckin>[
      for (var day = 1; day <= 21; day++)
        LocalHabitCheckin(
          id: 'h_walk-2026-10-${_two(day)}-$youId',
          homeId: homeId,
          habitId: 'h_walk',
          checkinDate: '2026-10-${_two(day)}',
          memberId: youId,
          createdAt: DateTime(2026, 10, day, 7, 30),
        ),
      // An acknowledgement row: kept exactly as v2 writes it.
      LocalHabitCheckin(
        id: 'h_walk-2026-10-21-$youId-ack-$ancyId',
        homeId: homeId,
        habitId: 'h_walk',
        checkinDate: '2026-10-21',
        memberId: 'ack:$ancyId',
        createdAt: DateTime(2026, 10, 21, 8),
      ),
    ];

    final asks = <LocalTimeAsk>[
      // "Ancy asked you" (486:30144): waiting.
      LocalTimeAsk(
        id: 'ask_plan_waiting',
        homeId: homeId,
        kind: 'plan',
        subjectId: 'plan_clash_a',
        fromMember: ancyId,
        toMember: youId,
        proposedStart: DateTime(2026, 10, 23, 19),
        proposedEnd: DateTime(2026, 10, 23, 21),
        status: 'waiting',
        createdAt: DateTime(2026, 10, 21, 12),
      ),
      // "Can you take this?" (486:31602), just tonight, accepted.
      LocalTimeAsk(
        id: 'ask_handover_tonight',
        homeId: homeId,
        kind: 'handover',
        subjectId: 're_walk',
        fromMember: youId,
        toMember: ancyId,
        scope: 'tonight',
        proposedStart: DateTime(2026, 10, 21, 21),
        proposedEnd: DateTime(2026, 10, 21, 21, 30),
        status: 'accepted',
        createdAt: DateTime(2026, 10, 21, 17),
        answeredAt: DateTime(2026, 10, 21, 17, 20),
      ),
      // From now on, declined.
      LocalTimeAsk(
        id: 'ask_handover_from_now_on',
        homeId: homeId,
        kind: 'handover',
        subjectId: 're_meals',
        fromMember: youId,
        toMember: ancyId,
        scope: 'fromNowOn',
        status: 'declined',
        createdAt: DateTime(2026, 10, 18, 10),
        answeredAt: DateTime(2026, 10, 18, 11),
      ),
      // Stale: its time passed while waiting, so it closed by itself.
      LocalTimeAsk(
        id: 'ask_plan_closed',
        homeId: homeId,
        kind: 'plan',
        subjectId: 'plan_call_amma',
        fromMember: youId,
        toMember: ancyId,
        proposedStart: DateTime(2026, 10, 20, 19),
        proposedEnd: DateTime(2026, 10, 20, 20),
        status: 'closed',
        createdAt: DateTime(2026, 10, 19, 9),
        answeredAt: DateTime(2026, 10, 20, 20),
      ),
    ];

    final ticks = <LocalRoutineTick>[
      LocalRoutineTick(
        homeId: homeId,
        routineEventId: 're_coffee',
        date: '2026-10-21',
        memberId: youId,
        doneAt: DateTime(2026, 10, 21, 6, 25),
      ),
      LocalRoutineTick(
        homeId: homeId,
        routineEventId: 're_breakfast',
        date: '2026-10-21',
        memberId: ancyId,
        doneAt: DateTime(2026, 10, 21, 7, 10),
      ),
    ];

    final skips = <LocalRoutineSkip>[
      LocalRoutineSkip(
        homeId: homeId,
        routineEventId: 're_dinner',
        date: '2026-10-21',
        skippedBy: youId,
        skippedAt: DateTime(2026, 10, 21, 17),
      ),
    ];

    final ownerOverrides = <LocalRoutineOwnerOverride>[
      // "Just tonight": tonight's walk is Ancy's (the accepted handover).
      LocalRoutineOwnerOverride(
        homeId: homeId,
        routineEventId: 're_walk',
        date: '2026-10-21',
        memberId: ancyId,
        setAt: DateTime(2026, 10, 21, 17, 20),
      ),
    ];

    final restDays = <LocalHabitRestDay>[
      // One of two October rest days spent ("2 rest days left" is placeholder).
      LocalHabitRestDay(
        homeId: homeId,
        habitId: 'h_read',
        memberId: youId,
        date: '2026-10-08',
        usedAt: DateTime(2026, 10, 9, 0, 5),
      ),
    ];

    // Cook and House help with time bought: about 22 and 18 hours a month.
    final bills = V3CommitmentFixtures.today()
        .subscriptions
        .where((s) => s.id == 'u8' || s.id == 'u9')
        .map(
          (s) => s.copyWith(
            timeBoughtMinutesPerMonth: Value(s.id == 'u9' ? 22 * 60 : 18 * 60),
          ),
        )
        .toList(growable: false);

    return V3TimeFixture(
      plans: plans,
      routines: routines,
      routineEvents: routineEvents,
      habits: habits,
      checkins: checkins,
      asks: asks,
      ticks: ticks,
      skips: skips,
      ownerOverrides: ownerOverrides,
      restDays: restDays,
      bills: bills,
    );
  }

  /// The rows the Time page reads (`V3.7c`).
  V3TimeSources toSources() => V3TimeSources(
        plans: plans,
        routines: routines,
        routineEvents: routineEvents,
        ticks: ticks,
        skips: skips,
        ownerOverrides: ownerOverrides,
        habits: habits,
        checkins: checkins,
        restDays: restDays,
      );

  /// Writes every record into [db] (a test helper; the home row is not added).
  Future<void> seed(AppDatabase db) => db.batch((b) {
        b.insertAll(db.localCalendarEvents, plans);
        b.insertAll(db.localRoutines, routines);
        b.insertAll(db.localRoutineEvents, routineEvents);
        b.insertAll(db.localHabits, habits);
        b.insertAll(db.localHabitCheckins, checkins);
        b.insertAll(db.localTimeAsks, asks);
        b.insertAll(db.localRoutineTicks, ticks);
        b.insertAll(db.localRoutineSkips, skips);
        b.insertAll(db.localRoutineOwnerOverrides, ownerOverrides);
        b.insertAll(db.localHabitRestDays, restDays);
        b.insertAll(db.localSubscriptions, bills);
      });
}

String _two(int n) => n.toString().padLeft(2, '0');
