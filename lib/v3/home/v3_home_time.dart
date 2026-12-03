import 'package:flutter/foundation.dart' show immutable;

import '../../sync/db/app_database.dart';
import '../charts/v3_week_dots.dart';
import '../time/habit_maths.dart';
import '../time/habits/habits_data.dart' show habitHowOften;
import '../time/time_occurrences.dart';
import '../time/time_page_data.dart';
import '../widgets/v3_avatar_stack.dart';
import 'v3_home_data.dart';

// Home reads Time (`V3.7m`): the Next plan, Habit and Big days widgets and
// the headline's busy spans come from the same rows and maths as the Time
// pages (`V3.7b`). Pure: the providers pass rows in.

/// How far ahead the Big days widget looks (a yearly big day always fits).
const int kHomeBigDaysLookAheadDays = 366;

/// [owner] ([kOwnerBoth] or a member id) as the people Home draws.
List<V3AvatarPerson> homeTimeOwnerPeople(
  String owner,
  V3TimePeople people, {
  required V3AvatarPerson viewer,
  required V3AvatarPerson? partner,
}) => resolveV3OwnerPeople(
  rawOwner: owner,
  currentUserId: people.viewerId,
  partnerUserId: people.partnerId,
  viewer: viewer,
  partner: partner,
);

/// Plans and routines of both people on civil [day], from the v3 rows: skips,
/// "Just tonight" owners and repeats count. Rows in [hiddenPlanIds] and
/// [hiddenRoutineEventIds] (waiting on an Undo) are left out.
List<TimeOccurrence> homeTimeOccurrencesOn({
  required V3TimeSources sources,
  required DateTime day,
  required CoveTimeZone zone,
  bool includeRoutines = true,
  Set<String> hiddenPlanIds = const <String>{},
  Set<String> hiddenRoutineEventIds = const <String>{},
}) {
  final parents = {for (final r in sources.routines) r.id: r};
  return occurrencesForDay(
    day: day,
    zone: zone,
    plans: [
      for (final p in sources.plans)
        if (!hiddenPlanIds.contains(p.id)) PlanInput.fromRow(p),
    ],
    routines: includeRoutines
        ? [
            for (final e in sources.routineEvents)
              if ((e.isActive ?? true) && !hiddenRoutineEventIds.contains(e.id))
                RoutineInput.fromRows(
                  e,
                  parent: parents[e.routineId],
                  skips: sources.skips,
                  overrides: sources.ownerOverrides,
                ),
          ]
        : const <RoutineInput>[],
  );
}

/// The Next plan widget's plan: the next timed plan today, else one under
/// way, else today's first all-day plan. [wallNow] is the home's wall clock.
V3PlanItem? homeNextPlanToday({
  required V3TimeSources sources,
  required V3TimePeople people,
  required DateTime wallNow,
  required CoveTimeZone zone,
  required V3AvatarPerson viewer,
  required V3AvatarPerson? partner,
  Set<String> hiddenPlanIds = const <String>{},
}) {
  final today = civilDate(wallNow);
  final nowMinute = wallNow.hour * 60 + wallNow.minute;
  final todays = homeTimeOccurrencesOn(
    sources: sources,
    day: today,
    zone: zone,
    includeRoutines: false,
    hiddenPlanIds: hiddenPlanIds,
  ).where((o) => o.isPlan && o.day == today).toList();
  int byStart(TimeOccurrence a, TimeOccurrence b) =>
      a.startMinute.compareTo(b.startMinute);
  final upcoming =
      todays.where((o) => !o.isAllDay && o.startMinute >= nowMinute).toList()
        ..sort(byStart);
  final ongoing =
      todays
          .where(
            (o) =>
                !o.isAllDay &&
                o.startMinute < nowMinute &&
                o.endMinute > nowMinute,
          )
          .toList()
        ..sort(byStart);
  final allDay = todays.where((o) => o.isAllDay).toList();
  final o = upcoming.firstOrNull ?? ongoing.firstOrNull ?? allDay.firstOrNull;
  if (o == null) return null;
  final midnight = DateTime(today.year, today.month, today.day);
  return V3PlanItem(
    id: o.sourceId,
    title: o.title,
    startTime: midnight.add(Duration(minutes: o.startMinute)),
    endTime: o.isAllDay ? null : midnight.add(Duration(minutes: o.endMinute)),
    isAllDay: o.isAllDay,
    people: homeTimeOwnerPeople(
      o.owner,
      people,
      viewer: viewer,
      partner: partner,
    ),
  );
}

/// The Big days widget (Figma 486:11485): the next big day from today.
@immutable
class V3BigDaysWidgetData {
  final String planId;
  final String title;

  /// Civil date of the big day.
  final DateTime day;

  /// Whole days from today (0 is today).
  final int daysAway;

  const V3BigDaysWidgetData({
    required this.planId,
    required this.title,
    required this.day,
    required this.daysAway,
  });

  /// "Today", "Tomorrow", "in 18 days" (prototype `charts.js` bigDaysWidget).
  String get countLabel => switch (daysAway) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => 'in $daysAway days',
  };

  @override
  bool operator ==(Object other) =>
      other is V3BigDaysWidgetData &&
      other.planId == planId &&
      other.title == title &&
      other.day == day &&
      other.daysAway == daysAway;

  @override
  int get hashCode => Object.hash(planId, title, day, daysAway);
}

/// The next big day (birthdays included) from civil [today], or null.
V3BigDaysWidgetData? homeNextBigDay({
  required V3TimeSources sources,
  required DateTime today,
  required CoveTimeZone zone,
  Set<String> hiddenPlanIds = const <String>{},
}) {
  final t = civilDate(today);
  final bigDays = [
    for (final p in sources.plans)
      if ((p.isBigDay ?? false) && !hiddenPlanIds.contains(p.id))
        PlanInput.fromRow(p),
  ];
  if (bigDays.isEmpty) return null;
  final next =
      occurrencesBetween(
        from: t,
        toExclusive: addDays(t, kHomeBigDaysLookAheadDays),
        plans: bigDays,
        zone: zone,
      ).where((o) => !o.day.isBefore(t)).toList()..sort((a, b) {
        final c = a.day.compareTo(b.day);
        return c != 0 ? c : a.startMinute.compareTo(b.startMinute);
      });
  final o = next.firstOrNull;
  if (o == null) return null;
  return V3BigDaysWidgetData(
    planId: o.sourceId,
    title: o.title,
    day: o.day,
    daysAway: daysBetween(t, o.day),
  );
}

V3WeekDotState _dot(HabitDayStatus s) => switch (s) {
  HabitDayStatus.kept => V3WeekDotState.ticked,
  HabitDayStatus.pending => V3WeekDotState.today,
  _ => V3WeekDotState.empty,
};

/// Home's Habit widget and its "Show the streak for" sheet from the habit
/// maths (`V3.7b`), for the person on this phone: their habits and the ones
/// kept with them, not stopped. Streaks, rest days and pauses match the
/// Habits page.
V3HabitWidgetData computeV3HabitWidgetDataFromTime({
  required V3TimeSources sources,
  required V3TimePeople people,
  required DateTime wallNow,
  String? preferredHabitId,
  Set<String> hiddenHabitIds = const <String>{},
}) {
  final today = civilDate(wallNow);
  final member = people.viewerId;
  final keeps = HabitKeeps.fromCheckins(sources.checkins);
  final rows = <(LocalHabit, HabitInput)>[
    for (final h in sources.habits)
      if (!hiddenHabitIds.contains(h.id))
        if (HabitInput.fromRow(h) case final HabitInput hi
            when hi.isFor(member) &&
                (hi.stoppedOn == null || today.isBefore(hi.stoppedOn!)))
          (h, hi),
  ];
  final inputs = [for (final (_, h) in rows) h];
  final rest = resolveRestDays(
    habits: inputs,
    member: member,
    keeps: keeps,
    today: today,
    recorded: [
      for (final r in sources.restDays)
        if (r.memberId == member) r.date,
    ],
  );

  final items = <V3HabitOptionItem>[];
  final dots = <String, List<V3WeekDotState>>{};
  for (final (row, h) in rows) {
    final kept = keeps.kept(h.id, member, today);
    final paused = isPausedOn(h, member, today, keeps) && !kept;
    final int? perWeek = h.isDayHabit
        ? (h.days.length < 7 ? h.days.length : null)
        : h.timesAWeek;
    items.add(
      V3HabitOptionItem(
        id: h.id,
        name: h.name,
        streak: habitStreak(
          habit: h,
          member: member,
          today: today,
          keeps: keeps,
          rest: rest,
        ).current,
        isDoneToday: kept,
        isDueToday:
            !paused && (h.isDayHabit ? h.isDueOn(today) : h.isActiveOn(today)),
        isWeekly: !h.isDayHabit,
        targetPerWeek: perWeek,
        frequencyLabel: habitHowOften(h),
        canCheckIn: !paused,
        localHabit: row,
      ),
    );
    dots[h.id] = [
      for (final s in weekDots(
        habit: h,
        member: member,
        today: today,
        keeps: keeps,
        rest: rest,
      ))
        _dot(s),
    ];
  }

  if (items.isEmpty) {
    return V3HabitWidgetData(
      now: wallNow,
      weekStates: [
        for (var i = 0; i < 7; i++)
          i == today.weekday - 1 ? V3WeekDotState.today : V3WeekDotState.empty,
      ],
    );
  }

  V3HabitOptionItem? selected;
  if (preferredHabitId != null && preferredHabitId.isNotEmpty) {
    selected = items.where((i) => i.id == preferredHabitId).firstOrNull;
  }
  selected ??= items.where((i) => i.isDueToday && !i.isDoneToday).firstOrNull;
  selected ??= items.where((i) => i.isDueToday).firstOrNull;
  selected ??= items.first;

  return V3HabitWidgetData(
    now: wallNow,
    habits: items,
    selectedHabit: selected,
    weekStates: dots[selected.id]!,
  );
}
