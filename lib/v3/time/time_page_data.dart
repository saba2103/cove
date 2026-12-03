import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../sync/db/app_database.dart';
import '../charts/v3_free_strip.dart' show V3TimeSlotKind;
import 'free_together.dart';
import 'habit_maths.dart';
import 'time_format.dart';
import 'time_occurrences.dart';

// The Time front page (`V3.7c`, Figma 486:26276) as plain values. Pure: no
// database, no widgets; the providers pass rows in and the page draws this.

/// Strip step in minutes (69 ticks from 6 AM to 11 PM, as the prototype).
const int kTimeStripStepMinutes = 15;

/// How far ahead "Next up" looks for a plan on a later day.
const int kNextUpLookAheadDays = 60;

/// How far ahead the Calendar row names a big day ("Riya's birthday Fri").
const int kBigDayLookAheadDays = 7;

/// The rows a Time page reads.
@immutable
class V3TimeSources {
  final List<LocalCalendarEvent> plans;
  final List<LocalRoutine> routines;
  final List<LocalRoutineEvent> routineEvents;
  final List<LocalRoutineTick> ticks;
  final List<LocalRoutineSkip> skips;
  final List<LocalRoutineOwnerOverride> ownerOverrides;
  final List<LocalHabit> habits;
  final List<LocalHabitCheckin> checkins;
  final List<LocalHabitRestDay> restDays;

  const V3TimeSources({
    this.plans = const [],
    this.routines = const [],
    this.routineEvents = const [],
    this.ticks = const [],
    this.skips = const [],
    this.ownerOverrides = const [],
    this.habits = const [],
    this.checkins = const [],
    this.restDays = const [],
  });
}

/// Who the page is for.
@immutable
class V3TimePeople {
  final String viewerId;
  final String? partnerId;

  /// The partner's display name ("Ancy"); null without a partner.
  final String? partnerName;

  const V3TimePeople({
    required this.viewerId,
    this.partnerId,
    this.partnerName,
  });
}

/// Whose a plan or routine is, as the page words it.
enum V3TimeOwner { viewer, partner, both, other }

V3TimeOwner timeOwnerOf(String owner, V3TimePeople people) {
  if (owner == kOwnerBoth) return V3TimeOwner.both;
  if (owner == people.viewerId) return V3TimeOwner.viewer;
  if (people.partnerId != null && owner == people.partnerId) {
    return V3TimeOwner.partner;
  }
  return V3TimeOwner.other;
}

/// "NEXT UP".
@immutable
class V3NextUp {
  final String planId;
  final String title;

  /// Civil date of the plan.
  final DateTime day;
  final int startMinute;
  final int lengthMinutes;
  final V3TimeOwner owner;

  /// Minutes from now; set only when the plan is today.
  final int? minutesUntil;

  const V3NextUp({
    required this.planId,
    required this.title,
    required this.day,
    required this.startMinute,
    required this.lengthMinutes,
    required this.owner,
    this.minutesUntil,
  });

  bool get isToday => minutesUntil != null;

  /// `7:00` (12-hour, always with minutes).
  String get clock {
    final m = startMinute % kMinutesPerDay;
    final h = (m ~/ 60) % 12 == 0 ? 12 : (m ~/ 60) % 12;
    return '$h:${(m % 60).toString().padLeft(2, '0')}';
  }

  /// `AM` or `PM`.
  String get period => (startMinute % kMinutesPerDay) < 720 ? 'AM' : 'PM';

  /// `In 30 min`, `In 1h 30 min` today; `Fri 23` on a later day.
  String get whenLabel =>
      isToday ? 'In ${formatDuration(minutesUntil!)}' : formatDayShort(day);

  @override
  bool operator ==(Object other) =>
      other is V3NextUp &&
      other.planId == planId &&
      other.day == day &&
      other.startMinute == startMinute &&
      other.lengthMinutes == lengthMinutes &&
      other.owner == owner &&
      other.minutesUntil == minutesUntil &&
      other.title == title;

  @override
  int get hashCode => Object.hash(
    planId,
    day,
    startMinute,
    lengthMinutes,
    owner,
    minutesUntil,
    title,
  );
}

/// One row of "Routines today".
@immutable
class V3RoutineToday {
  final String routineEventId;
  final String title;
  final int startMinute;
  final V3TimeOwner owner;

  const V3RoutineToday({
    required this.routineEventId,
    required this.title,
    required this.startMinute,
    required this.owner,
  });

  @override
  bool operator ==(Object other) =>
      other is V3RoutineToday &&
      other.routineEventId == routineEventId &&
      other.title == title &&
      other.startMinute == startMinute &&
      other.owner == owner;

  @override
  int get hashCode => Object.hash(routineEventId, title, startMinute, owner);
}

/// Everything the Time page shows.
@immutable
class V3TimePageData {
  final DateTime today;
  final int nowMinute;
  final bool isDayOne;
  final V3NextUp? nextUp;

  /// One slot per [kTimeStripStepMinutes] from 6 AM to 11 PM.
  final List<V3TimeSlotKind> slots;
  final int? nowIndex;
  final FreeDay free;
  final List<V3RoutineToday> routinesLeft;
  final int routinesDoneToday;
  final int plansToday;
  final String? bigDayTitle;
  final DateTime? bigDayDate;
  final int jobsAtHome;
  final int habitsCount;
  final int habitsLeftToday;
  final int habitStreak;

  const V3TimePageData({
    required this.today,
    required this.nowMinute,
    required this.isDayOne,
    required this.nextUp,
    required this.slots,
    required this.nowIndex,
    required this.free,
    required this.routinesLeft,
    required this.routinesDoneToday,
    required this.plansToday,
    required this.bigDayTitle,
    required this.bigDayDate,
    required this.jobsAtHome,
    required this.habitsCount,
    required this.habitsLeftToday,
    required this.habitStreak,
  });

  @override
  bool operator ==(Object other) =>
      other is V3TimePageData &&
      other.today == today &&
      other.nowMinute == nowMinute &&
      other.isDayOne == isDayOne &&
      other.nextUp == nextUp &&
      listEquals(other.slots, slots) &&
      other.nowIndex == nowIndex &&
      listEquals(
        other.free.windows.map((w) => w.rawStartMinutes).toList(),
        free.windows.map((w) => w.rawStartMinutes).toList(),
      ) &&
      listEquals(other.routinesLeft, routinesLeft) &&
      other.routinesDoneToday == routinesDoneToday &&
      other.plansToday == plansToday &&
      other.bigDayTitle == bigDayTitle &&
      other.bigDayDate == bigDayDate &&
      other.jobsAtHome == jobsAtHome &&
      other.habitsCount == habitsCount &&
      other.habitsLeftToday == habitsLeftToday &&
      other.habitStreak == habitStreak;

  @override
  int get hashCode => Object.hash(
    today,
    nowMinute,
    nextUp,
    Object.hashAll(slots),
    Object.hashAll(routinesLeft),
    routinesDoneToday,
    plansToday,
    habitsLeftToday,
    habitStreak,
  );
}

/// The start times named by the free-together sentence (`7:30`, `8:45`).
List<String> freeTogetherTimes(FreeDay free) => [
  for (final w in free.windows) w.formattedStart,
];

/// "Free together at 7:30, 8:45 and 9:30." (the times only; the page sets
/// them in mono). Null with no windows.
String? freeTogetherSentence(List<String> times) {
  if (times.isEmpty) return null;
  return 'Free together at ${joinWithAnd(times)}.';
}

/// `a`, `a and b`, `a, b and c`.
String joinWithAnd(List<String> parts) {
  if (parts.length <= 1) return parts.join();
  return '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';
}

/// Builds the page from rows. [now] is an instant; [zone] maps it to the wall.
V3TimePageData computeTimePage({
  required V3TimeSources sources,
  required V3TimePeople people,
  required DateTime now,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  final wallNow = zone.toWall(now);
  final today = civilDate(wallNow);
  final nowMinute = wallNow.hour * 60 + wallNow.minute;

  final plans = [for (final p in sources.plans) PlanInput.fromRow(p)];
  final parents = {for (final r in sources.routines) r.id: r};
  final activeEvents = sources.routineEvents
      .where((e) => e.isActive ?? true)
      .toList(growable: false);
  final routines = [
    for (final e in activeEvents)
      RoutineInput.fromRows(
        e,
        parent: parents[e.routineId],
        skips: sources.skips,
        overrides: sources.ownerOverrides,
      ),
  ];
  final habits = [
    for (final h in sources.habits)
      if (HabitInput.fromRow(h) case final HabitInput hi) hi,
  ];

  final occurrences = occurrencesBetween(
    from: today,
    toExclusive: addDays(today, 1),
    plans: plans,
    routines: routines,
    zone: zone,
  );
  final todays = occurrences.where((o) => o.day == today).toList();

  // Next up: the next timed plan today, else the first on a later day.
  V3NextUp? nextUp;
  final laterToday =
      todays
          .where((o) => o.isPlan && !o.isAllDay && o.startMinute > nowMinute)
          .toList()
        ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  if (laterToday.isNotEmpty) {
    final o = laterToday.first;
    nextUp = V3NextUp(
      planId: o.sourceId,
      title: o.title,
      day: today,
      startMinute: o.startMinute,
      lengthMinutes: o.lengthMinutes,
      owner: timeOwnerOf(o.owner, people),
      minutesUntil: o.startMinute - nowMinute,
    );
  } else if (plans.isNotEmpty) {
    final ahead =
        occurrencesBetween(
          from: addDays(today, 1),
          toExclusive: addDays(today, kNextUpLookAheadDays + 1),
          plans: plans,
          zone: zone,
        ).where((o) => o.isPlan && !o.isAllDay).toList()..sort((a, b) {
          final c = a.day.compareTo(b.day);
          return c != 0 ? c : a.startMinute.compareTo(b.startMinute);
        });
    if (ahead.isNotEmpty) {
      final o = ahead.first;
      nextUp = V3NextUp(
        planId: o.sourceId,
        title: o.title,
        day: o.day,
        startMinute: o.startMinute,
        lengthMinutes: o.lengthMinutes,
        owner: timeOwnerOf(o.owner, people),
      );
    }
  }

  // Free together today (both of you).
  final free = freeDayFor(
    day: today,
    wallNow: wallNow,
    occurrences: occurrences,
    zone: zone,
  );

  // The strip.
  final slots = <V3TimeSlotKind>[];
  for (
    var m = kFreeDayStartMinute;
    m <= kFreeDayEndMinute;
    m += kTimeStripStepMinutes
  ) {
    bool covers(TimeOccurrence o) {
      if (o.isAllDay) return false;
      final span = o.spanOn(today);
      return span != null && m >= span.$1 && m < span.$2;
    }

    if (todays.any((o) => o.isPlan && covers(o))) {
      slots.add(V3TimeSlotKind.plan);
    } else if (occurrences.any((o) => o.isRoutine && covers(o))) {
      slots.add(V3TimeSlotKind.routine);
    } else if (free.windows.any(
      (w) => m >= w.rawStartMinutes && m < w.rawEndMinutes,
    )) {
      slots.add(V3TimeSlotKind.freeTogether);
    } else {
      slots.add(V3TimeSlotKind.quiet);
    }
  }
  int? nowIndex;
  if (nowMinute >= kFreeDayStartMinute && nowMinute <= kFreeDayEndMinute) {
    nowIndex = ((nowMinute - kFreeDayStartMinute) / kTimeStripStepMinutes)
        .round()
        .clamp(0, slots.length - 1);
  }

  // Routines today.
  final todayKey = isoDate(today);
  final ticked = {
    for (final t in sources.ticks)
      if (t.date == todayKey) t.routineEventId,
  };
  final routinesToday = todays.where((o) => o.isRoutine).toList()
    ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  final left = [
    for (final o in routinesToday)
      if (!ticked.contains(o.sourceId))
        V3RoutineToday(
          routineEventId: o.sourceId,
          title: o.title,
          startMinute: o.startMinute,
          owner: timeOwnerOf(o.owner, people),
        ),
  ];
  final doneToday = routinesToday
      .where((o) => ticked.contains(o.sourceId))
      .length;

  // Calendar row.
  final plansToday = todays.where((o) => o.isPlan).length;
  final bigDays = occurrencesBetween(
    from: addDays(today, 1),
    toExclusive: addDays(today, kBigDayLookAheadDays),
    plans: plans.where((p) => p.isBigDay).toList(),
    zone: zone,
  )..sort((a, b) => a.day.compareTo(b.day));

  // Habits row.
  final keeps = HabitKeeps.fromCheckins(sources.checkins);
  final mine = habits.where((h) => h.isFor(people.viewerId)).toList();
  final rest = resolveRestDays(
    habits: mine,
    member: people.viewerId,
    keeps: keeps,
    today: today,
    recorded: [
      for (final r in sources.restDays)
        if (r.memberId == people.viewerId) r.date,
    ],
  );
  final habitsLeft = habitsLeftToday(
    habits: mine,
    member: people.viewerId,
    today: today,
    keeps: keeps,
  );
  final streak = everyHabitStreak(
    habits: mine,
    member: people.viewerId,
    today: today,
    keeps: keeps,
    rest: rest,
  );

  return V3TimePageData(
    today: today,
    nowMinute: nowMinute,
    isDayOne: sources.plans.isEmpty && activeEvents.isEmpty && habits.isEmpty,
    nextUp: nextUp,
    slots: slots,
    nowIndex: nowIndex,
    free: free,
    routinesLeft: left,
    routinesDoneToday: doneToday,
    plansToday: plansToday,
    bigDayTitle: bigDays.isEmpty ? null : bigDays.first.title,
    bigDayDate: bigDays.isEmpty ? null : bigDays.first.day,
    jobsAtHome: activeEvents.length,
    habitsCount: mine.length,
    habitsLeftToday: habitsLeft.length,
    habitStreak: streak.current,
  );
}
