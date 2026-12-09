import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;

import '../../charts/v3_free_strip.dart' show V3TimeSlotKind, V3FreeStripMark;
import '../../view/v3_view.dart';
import '../fill_the_gaps.dart';
import '../free_together.dart';
import '../habit_maths.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';

// The Calendar Day page (`V3.7d`, Figma 486:26393, 486:27468, 486:28810,
// 486:30704) as plain values. Pure: the providers pass rows in.

/// Free-strip step on the Day page (486:26489, "5 min lines").
const int kCalendarStripStepMinutes = 5;

/// How far ahead the gift row names a big day ("is on Friday").
const int kCalendarBigDayAheadDays = 6;

/// Where a habit with only a "when" sits on the timeline (no exact time).
const Map<String, int> kHabitWhenAnchors = <String, int>{
  'morning': 7 * 60,
  'afternoon': 13 * 60,
  'evening': 18 * 60,
  'night': 21 * 60,
};

const List<String> _weekdayLong = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const List<String> _monthShort = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `Wednesday`.
String weekdayLong(DateTime day) => _weekdayLong[day.weekday - 1];

/// `Oct`.
String monthShort(int month) => _monthShort[month - 1];

/// Who the calendar shows: the tab's view (`V3.15b`; was its own Both / You /
/// Ancy enum, saved on the phone).
typedef V3CalendarWho = V3View;

/// The Schedule chips (486:26557). Each filter stays on this phone.
@immutable
class V3CalendarShow {
  final bool plans;
  final bool habits;
  final bool routines;
  final bool bigDays;

  const V3CalendarShow({
    this.plans = true,
    this.habits = true,
    this.routines = true,
    this.bigDays = true,
  });

  static const V3CalendarShow all = V3CalendarShow();

  V3CalendarShow copyWith({
    bool? plans,
    bool? habits,
    bool? routines,
    bool? bigDays,
  }) => V3CalendarShow(
    plans: plans ?? this.plans,
    habits: habits ?? this.habits,
    routines: routines ?? this.routines,
    bigDays: bigDays ?? this.bigDays,
  );

  /// `p1h1r1b1`, for the phone's own store.
  String encode() =>
      'p${plans ? 1 : 0}h${habits ? 1 : 0}r${routines ? 1 : 0}b${bigDays ? 1 : 0}';

  static V3CalendarShow decode(String? s) {
    if (s == null || s.length != 8) return all;
    bool at(int i) => s[i] != '0';
    return V3CalendarShow(
      plans: at(1),
      habits: at(3),
      routines: at(5),
      bigDays: at(7),
    );
  }

  /// The line under the timeline when a chip is off (prototype hiddenNote).
  String? get hiddenNote {
    final off = <String>[
      if (!plans) 'Plans',
      if (!habits) 'Habits',
      if (!routines) 'Routine',
    ];
    if (off.isEmpty) return null;
    if (off.length == 3) return 'Nothing to show. Tap a chip to bring it back.';
    if (off.length == 2 && plans) {
      return 'Plans only. Tap Habits or Routine to bring them back.';
    }
    final them = off.length > 1 || off.first != 'Routine' ? 'them' : 'it';
    return '${joinWithAnd(off)} hidden. Tap the chip${off.length > 1 ? 's' : ''} '
        'to bring $them back.';
  }

  @override
  bool operator ==(Object other) =>
      other is V3CalendarShow && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
}

/// One day-to-day spend, as the Day page needs it.
@immutable
class V3CalendarSpend {
  final DateTime day;
  final double amount;
  final bool byViewer;

  const V3CalendarSpend({
    required this.day,
    required this.amount,
    required this.byViewer,
  });
}

/// An unpaid bill or EMI and the day it falls due.
@immutable
class V3CalendarBill {
  final String id;
  final String name;
  final DateTime dueDay;

  /// What falls due, in rupees.
  final double amount;

  /// The phone owner's and the other person's part of [amount] (`V3.15j`,
  /// change log 16: a person's view of a joint bill is their half). Null
  /// counts the whole bill in every view.
  final double? viewerAmount;
  final double? partnerAmount;

  const V3CalendarBill({
    required this.id,
    required this.name,
    required this.dueDay,
    this.amount = 0,
    this.viewerAmount,
    this.partnerAmount,
  });

  /// What [who]'s view counts of this bill; 0 when it is not theirs.
  double amountFor(V3CalendarWho who) => switch (who) {
    V3CalendarWho.together => amount,
    V3CalendarWho.viewer => viewerAmount ?? amount,
    V3CalendarWho.partner => partnerAmount ?? amount,
  };
}

/// Everything the Day page reads.
@immutable
class V3CalendarInputs {
  final V3TimeSources sources;
  final V3TimePeople people;
  final List<V3CalendarBill> bills;
  final List<V3CalendarSpend> spends;

  /// Every to-do in a shown list, for Fill the gaps (`V3.8d`).
  final List<GapTodo> todos;

  const V3CalendarInputs({
    required this.sources,
    required this.people,
    this.bills = const [],
    this.spends = const [],
    this.todos = const [],
  });

  /// The members a who choice covers (null: both of you).
  Set<String>? membersFor(V3CalendarWho who) => switch (who) {
    V3CalendarWho.together => null,
    V3CalendarWho.viewer => {people.viewerId},
    V3CalendarWho.partner =>
      people.partnerId == null ? {people.viewerId} : {people.partnerId!},
  };
}

/// Inputs parsed once: plans, routines and habits as plain values.
class CalendarParsed {
  final List<PlanInput> plans;
  final List<RoutineInput> routines;
  final List<HabitInput> habits;
  final Map<String, String?> whenKinds;
  final HabitKeeps keeps;

  /// The parse of [s], worked out once per sources value: the rows only
  /// change when the database does, and the day, week strip, month, agenda
  /// and clash maths all read the same parse (V3.7n item 6).
  static CalendarParsed of(V3TimeSources s) => _parsed[s] ??= CalendarParsed(s);
  static final Expando<CalendarParsed> _parsed = Expando<CalendarParsed>();

  CalendarParsed(V3TimeSources s)
    : plans = [for (final p in s.plans) PlanInput.fromRow(p)],
      routines = _routines(s),
      habits = [
        for (final h in s.habits)
          if (HabitInput.fromRow(h) case final HabitInput hi) hi,
      ],
      whenKinds = {for (final h in s.habits) h.id: h.whenKind},
      keeps = HabitKeeps.fromCheckins(s.checkins);

  static List<RoutineInput> _routines(V3TimeSources s) {
    final parents = {for (final r in s.routines) r.id: r};
    return [
      for (final e in s.routineEvents)
        if (e.isActive ?? true)
          RoutineInput.fromRows(
            e,
            parent: parents[e.routineId],
            skips: s.skips,
            overrides: s.ownerOverrides,
          ),
    ];
  }
}

// =============================================================================
// Week strip
// =============================================================================

/// One day in the week strip (486:26414).
@immutable
class V3WeekStripDay {
  final DateTime day;
  final bool isToday;
  final bool isPast;
  final bool hasPlan;
  final bool hasBigDay;
  final bool hasPaymentDue;

  const V3WeekStripDay({
    required this.day,
    required this.isToday,
    required this.isPast,
    required this.hasPlan,
    required this.hasBigDay,
    required this.hasPaymentDue,
  });

  /// "Wednesday 21 October, today. Plan, big day, payment due."
  String semanticsFor({required bool selected}) {
    final marks = <String>[
      if (hasPlan) isPast ? 'plans that are over' : 'plans',
      if (hasBigDay) 'a big day',
      if (hasPaymentDue && !isPast) 'a payment due',
    ];
    final when = isToday ? ', today' : '';
    final what = marks.isEmpty ? '' : '. ${joinWithAnd(marks)}';
    return '${weekdayLong(day)} ${day.day} ${_monthShort[day.month - 1]}'
        '$when$what${selected ? ', selected' : ''}';
  }

  @override
  bool operator ==(Object other) =>
      other is V3WeekStripDay &&
      other.day == day &&
      other.isToday == isToday &&
      other.isPast == isPast &&
      other.hasPlan == hasPlan &&
      other.hasBigDay == hasBigDay &&
      other.hasPaymentDue == hasPaymentDue;

  @override
  int get hashCode =>
      Object.hash(day, isToday, isPast, hasPlan, hasBigDay, hasPaymentDue);
}

/// The seven days of the week starting [monday], with their dots.
List<V3WeekStripDay> computeWeekStrip({
  required V3CalendarInputs inputs,
  required DateTime monday,
  required DateTime today,
  required V3CalendarWho who,
  CoveTimeZone zone = CoveTimeZone.device,
}) => computeStripDays(
  inputs: inputs,
  from: monday,
  days: 7,
  today: today,
  who: who,
  zone: zone,
);

/// [days] days from [from] with their dots (the week strip, the month grid).
List<V3WeekStripDay> computeStripDays({
  required V3CalendarInputs inputs,
  required DateTime from,
  required int days,
  required DateTime today,
  required V3CalendarWho who,
  CoveTimeZone zone = CoveTimeZone.device,
  CalendarParsed? parsed,
}) {
  final plans = (parsed ?? CalendarParsed.of(inputs.sources)).plans;
  final start = civilDate(from);
  final occurrences = occurrencesBetween(
    from: start,
    toExclusive: addDays(start, days),
    plans: plans,
    members: inputs.membersFor(who),
    zone: zone,
  );
  final byDay = <DateTime, List<TimeOccurrence>>{};
  for (final o in occurrences) {
    (byDay[o.day] ??= <TimeOccurrence>[]).add(o);
  }
  final dueDays = {
    for (final b in inputs.bills)
      if (b.amountFor(who) > 0) civilDate(b.dueDay),
  };
  return [
    for (var i = 0; i < days; i++)
      () {
        final d = addDays(start, i);
        final on = byDay[d] ?? const <TimeOccurrence>[];
        return V3WeekStripDay(
          day: d,
          isToday: d == today,
          isPast: d.isBefore(today),
          hasPlan: on.any((o) => !o.isBigDay),
          hasBigDay: on.any((o) => o.isBigDay),
          hasPaymentDue: dueDays.contains(d),
        );
      }(),
  ];
}

// =============================================================================
// The day
// =============================================================================

/// The gift row (486:26453).
@immutable
class V3CalendarBigDay {
  final String planId;
  final String title;
  final DateTime day;
  final bool isOnSelectedDay;

  const V3CalendarBigDay({
    required this.planId,
    required this.title,
    required this.day,
    required this.isOnSelectedDay,
  });

  /// "Riya's birthday is on Friday", "Riya's birthday is today".
  String get sentence =>
      isOnSelectedDay ? '$title is today' : '$title is on ${weekdayLong(day)}';
}

/// A habit in "All day": a week target ring or an untimed day habit.
@immutable
class V3CalendarAllDayHabit {
  final String habitId;
  final String name;

  /// Week habits: sessions so far of [target]; null for a day habit.
  final int? done;
  final int? target;
  final bool keptOnDay;

  const V3CalendarAllDayHabit({
    required this.habitId,
    required this.name,
    this.done,
    this.target,
    required this.keptOnDay,
  });

  /// "Cook at home, 2 of 5 this week" or the name.
  String get sentence =>
      target == null ? name : '$name, $done of $target this week';
}

/// A stop on the Routines line at the foot of today (`V3.17e`, entries 71
/// and 76): one of today's routines.
@immutable
class V3RoutineStop {
  final String routineEventId;
  final String title;
  final int startMinute;
  final V3TimeOwner owner;
  final bool done;

  const V3RoutineStop({
    required this.routineEventId,
    required this.title,
    required this.startMinute,
    required this.owner,
    required this.done,
  });

  @override
  bool operator ==(Object other) =>
      other is V3RoutineStop &&
      other.routineEventId == routineEventId &&
      other.title == title &&
      other.startMinute == startMinute &&
      other.owner == owner &&
      other.done == done;

  @override
  int get hashCode =>
      Object.hash(routineEventId, title, startMinute, owner, done);
}

/// How a stop on the Routines line looks.
enum V3RoutineStopState { done, next, later }

/// The index of the next stop: the first not done at or after [nowMinute]
/// (prototype `timeRoutinesDoor`); null when none is left after now.
int? routineNextIndex(List<V3RoutineStop> stops, int nowMinute) {
  for (var i = 0; i < stops.length; i++) {
    if (!stops[i].done && stops[i].startMinute >= nowMinute) return i;
  }
  return null;
}

/// Each stop's state for [nowMinute].
List<V3RoutineStopState> routineStopStates(
  List<V3RoutineStop> stops,
  int nowMinute,
) {
  final next = routineNextIndex(stops, nowMinute);
  return [
    for (var i = 0; i < stops.length; i++)
      stops[i].done
          ? V3RoutineStopState.done
          : i == next
          ? V3RoutineStopState.next
          : V3RoutineStopState.later,
  ];
}

/// The ticks are `good` before the stop at this index (the one after the
/// last done routine) and `ghost` from it on (entry 76). 0 when none is done.
int routineTickSplit(List<V3RoutineStop> stops) {
  final last = stops.lastIndexWhere((s) => s.done);
  return last + 1;
}

/// The line's opening scroll offset: the next routine (or + New routine
/// when none is next) second from the left, clamped to what can scroll.
double routineLineOpeningOffset({
  required List<V3RoutineStop> stops,
  required int nowMinute,
  required double step,
  required double contentWidth,
  required double viewportWidth,
}) {
  final target = routineNextIndex(stops, nowMinute) ?? stops.length;
  final max = math.max(0.0, contentWidth - viewportWidth);
  return ((target - 1) * step).clamp(0.0, max);
}

/// A non-big all-day plan.
@immutable
class V3CalendarAllDayPlan {
  final String planId;
  final String title;

  const V3CalendarAllDayPlan({required this.planId, required this.title});
}

enum V3ScheduleKind { plan, routine, habit }

/// How a habit row's circle looks.
enum V3HabitMark { kept, ring, empty }

/// One card on the timeline.
@immutable
class V3ScheduleItem {
  final V3ScheduleKind kind;
  final String id;
  final String title;
  final int startMinute;

  /// Equal to [startMinute] for a habit (a moment, not a span).
  final int endMinute;
  final V3TimeOwner owner;
  final V3HabitMark habitMark;
  final int ringDone;
  final int ringTarget;

  const V3ScheduleItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.startMinute,
    required this.endMinute,
    required this.owner,
    this.habitMark = V3HabitMark.empty,
    this.ringDone = 0,
    this.ringTarget = 0,
  });

  bool get isPlan => kind == V3ScheduleKind.plan;
  bool get isRoutine => kind == V3ScheduleKind.routine;
  bool get isHabit => kind == V3ScheduleKind.habit;

  @override
  bool operator ==(Object other) =>
      other is V3ScheduleItem &&
      other.kind == kind &&
      other.id == id &&
      other.title == title &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute &&
      other.owner == owner &&
      other.habitMark == habitMark &&
      other.ringDone == ringDone &&
      other.ringTarget == ringTarget;

  @override
  int get hashCode => Object.hash(
    kind,
    id,
    title,
    startMinute,
    endMinute,
    owner,
    habitMark,
    ringDone,
    ringTarget,
  );
}

/// "REST OF TODAY" (486:26479), or what a past day was.
@immutable
class V3CalendarFree {
  /// A past day: [pastLine] replaces the figure and the strip.
  final bool isPast;
  final String? pastLine;

  final FreeDay? day;

  /// `Tomorrow: 3h 30 min free after 7 PM`.
  final String? tomorrowLine;

  /// "Ancy is free 8:45 to 10 PM" when one person is shown.
  final String? otherLine;
  final List<V3TimeSlotKind> slots;
  final int? nowIndex;
  final List<V3FreeStripMark> marks;

  /// A plan for both of you on the day (a later day's FREE TOGETHER card
  /// says "Nothing planned for both of you yet" without one).
  final bool sharedPlanOnDay;

  const V3CalendarFree({
    required this.isPast,
    this.pastLine,
    this.day,
    this.tomorrowLine,
    this.otherLine,
    this.slots = const [],
    this.nowIndex,
    this.marks = const [],
    this.sharedPlanOnDay = false,
  });

  /// The longest free window, the one a later day's card names.
  FreeWindow? get longest {
    final ws = day?.windows ?? const <FreeWindow>[];
    if (ws.isEmpty) return null;
    return ws.reduce((a, b) => b.lengthMinutes > a.lengthMinutes ? b : a);
  }

  /// `7 to 10 PM · 3 h` (entry 54, a later day); null with no free window.
  String? get laterLine {
    final w = longest;
    if (w == null) return null;
    return '${formatClockRange(w.displayStartMinutes, w.rawEndMinutes)}'
        ' · ${formatHoursSpaced(w.rawEndMinutes - w.displayStartMinutes)}';
  }

  int get totalMinutes => day?.totalMinutes ?? 0;
  int get gaps => day?.windows.length ?? 0;
  bool get hasFree => gaps > 0;

  /// `6:30 TO 10:30 PM`.
  String? get windowLabel {
    final d = day;
    if (d == null || d.fromMinute >= d.dayEndMinute) return null;
    return formatClockRange(d.fromMinute, d.dayEndMinute).toUpperCase();
  }

  /// The big figure: `1h`, `1h 30`, `45 min` (prototype 72px figure).
  String get figure {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h == 0) return '$m min';
    return m == 0 ? '${h}h' : '${h}h $m';
  }

  /// "free together, in 3 short gaps"; "free, in 1 gap" for one person.
  String saysFor({required bool together}) {
    final short =
        day != null && day!.windows.every((w) => w.lengthMinutes < 60);
    final n = gaps;
    final what = '${short ? 'short ' : ''}${n == 1 ? 'gap' : 'gaps'}';
    return 'free${together ? ' together' : ''}, in $n $what';
  }
}

/// `3 h`, `2 h 30 min`, `45 min` (entry 54's "7 to 10 PM · 3 h").
String formatHoursSpaced(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

const List<String> _countWords = <String>[
  'Two',
  'Three',
  'Four',
  'Five',
  'Six',
  'Seven',
  'Eight',
  'Nine',
  'Ten',
];

/// HOW IT WENT on a past day (entry 54): what was due and what got done,
/// for the people in the view. Never a score or a percentage.
@immutable
class V3DayWent {
  final int plans;
  final int plansDone;
  final int habits;
  final int habitsDone;
  final int routines;
  final int routinesDone;

  /// Names of what did not get done, in the order the day had them.
  final List<String> slipped;

  const V3DayWent({
    this.plans = 0,
    this.plansDone = 0,
    this.habits = 0,
    this.habitsDone = 0,
    this.routines = 0,
    this.routinesDone = 0,
    this.slipped = const <String>[],
  });

  int get done => plansDone + habitsDone + routinesDone;
  int get total => plans + habits + routines;
  bool get isEmpty => total == 0;

  /// `of 7 done`.
  String get ofLine => 'of $total done';

  /// `Plans 3 of 3 · habits 23 of 28 · routines 15 of 15.` (the week gone,
  /// 692:41749); empty with nothing due.
  String get counts {
    final parts = <String>[
      if (plans > 0) 'plans $plansDone of $plans',
      if (habits > 0) 'habits $habitsDone of $habits',
      if (routines > 0) 'routines $routinesDone of $routines',
    ];
    final c = parts.join(' · ');
    return c.isEmpty ? '' : '${c[0].toUpperCase()}${c.substring(1)}.';
  }

  /// `Habits 3 of 4 · routines 3 of 3. Gym was the one that slipped.`
  String get line {
    final head = counts.isEmpty ? '' : '$counts ';
    final String tail;
    if (slipped.isEmpty) {
      // NO-FRAME (PROPOSED): nothing slipped.
      tail = 'All of it done.';
    } else if (slipped.length == 1) {
      tail = '${slipped.single} was the one that slipped.';
    } else {
      // NO-FRAME (PROPOSED): two or more slipped.
      final n = slipped.length;
      tail =
          '${n - 2 < _countWords.length ? _countWords[n - 2] : '$n'} slipped.';
    }
    return '$head$tail';
  }

  /// The card as one sentence for a screen reader.
  String get sentence => 'How it went: $done $ofLine. $line';

  @override
  bool operator ==(Object other) =>
      other is V3DayWent &&
      other.plans == plans &&
      other.plansDone == plansDone &&
      other.habits == habits &&
      other.habitsDone == habitsDone &&
      other.routines == routines &&
      other.routinesDone == routinesDone &&
      other.slipped.join('\u0000') == slipped.join('\u0000');

  @override
  int get hashCode => Object.hash(
    plans,
    plansDone,
    habits,
    habitsDone,
    routines,
    routinesDone,
    Object.hashAll(slipped),
  );
}

/// Everything the Day page shows for one day.
@immutable
class V3CalendarDayData {
  final DateTime day;
  final DateTime today;
  final int nowMinute;
  final V3CalendarWho who;
  final V3CalendarShow show;
  final V3CalendarBigDay? bigDay;
  final List<V3CalendarAllDayPlan> allDayPlans;
  final List<V3CalendarAllDayHabit> allDayHabits;

  /// Every habit of the day in the view, timed or not, whatever the
  /// Schedule chips say ("Habits today", `V3.17a`).
  final List<V3CalendarAllDayHabit> habitsToday;

  /// Spent on the day; null when there is nothing to say.
  final double? spent;
  final V3CalendarFree free;

  /// Every visible timed item of the day, by start.
  final List<V3ScheduleItem> items;

  /// Plans in the whole day (all filters), for the empty line.
  final bool dayHasAnything;
  final List<GapMatch> gaps;

  /// HOW IT WENT on a past day; null on today and later days.
  final V3DayWent? went;

  /// Today's routines in the view, by time (`V3.17e`); empty on other days.
  final List<V3RoutineStop> routineStops;

  /// Every active job at home, whatever the view ("11 jobs at home").
  final int jobsAtHome;

  const V3CalendarDayData({
    required this.day,
    required this.today,
    required this.nowMinute,
    required this.who,
    required this.show,
    required this.bigDay,
    required this.allDayPlans,
    required this.allDayHabits,
    this.habitsToday = const <V3CalendarAllDayHabit>[],
    required this.spent,
    required this.free,
    required this.items,
    required this.dayHasAnything,
    required this.gaps,
    this.went,
    this.routineStops = const <V3RoutineStop>[],
    this.jobsAtHome = 0,
  });

  bool get isToday => day == today;

  /// Today's routines not yet done in the view.
  int get routinesLeftToday => routineStops.where((s) => !s.done).length;

  /// A day after today: no Now line, a FREE TOGETHER card (entry 54).
  bool get isLater => day.isAfter(today);

  /// Day habits not yet kept (the prototype's count: a week habit is never
  /// "left" on one day).
  int get habitsLeftToday =>
      habitsToday.where((h) => h.target == null && !h.keptOnDay).length;

  bool get isPast => day.isBefore(today);

  /// `21 Oct · today`.
  String get subtitle => calendarDaySubtitle(day, today);

  /// The minute "Earlier today" folds below (the hour now is in).
  int get earlierBoundary => (nowMinute ~/ 60) * 60;

  List<V3ScheduleItem> get earlierItems => isToday
      ? items.where((i) => i.startMinute < earlierBoundary).toList()
      : const [];

  /// "3 plans, 2 habits done", "3 plans", "2 habits done".
  String earlierSummary() {
    final early = earlierItems;
    final plans = early.where((i) => i.isPlan).length;
    final habits = early
        .where((i) => i.isHabit && i.habitMark == V3HabitMark.kept)
        .length;
    final parts = <String>[
      if (show.plans && plans > 0) '$plans ${plans == 1 ? 'plan' : 'plans'}',
      if (show.habits && habits > 0)
        '$habits ${habits == 1 ? 'habit' : 'habits'} done',
    ];
    return parts.join(', ');
  }

  /// "3 left today", "1 plan left today"; "4 plans" on another day.
  String scheduleReadout() {
    if (!isToday) {
      final n = items.where((i) => i.isPlan).length;
      return '$n ${n == 1 ? 'plan' : 'plans'}';
    }
    final left = items.where(
      (i) =>
          !i.isRoutine &&
          i.startMinute >= nowMinute &&
          i.habitMark != V3HabitMark.kept,
    );
    if (!show.habits && !show.routines) {
      final n = left.length;
      return '$n ${n == 1 ? 'plan' : 'plans'} left today';
    }
    return '${left.length} left today';
  }
}

/// `21 Oct · today`, `22 Oct · tomorrow`, `19 Oct · 2 days ago`
/// (prototype calAny).
String calendarDaySubtitle(DateTime day, DateTime today) {
  final diff = daysBetween(today, day);
  final rel = switch (diff) {
    0 => 'today',
    1 => 'tomorrow',
    -1 => 'yesterday',
    < 0 => '${-diff} days ago',
    _ => 'in $diff days',
  };
  return '${day.day} ${_monthShort[day.month - 1]} · $rel';
}

/// Wall minute of a habit on the timeline, or null when it has no time.
int? habitMinute(HabitInput h, String? whenKind) =>
    h.whenMinutes ?? kHabitWhenAnchors[whenKind];

/// Builds the Day page for civil [day].
V3CalendarDayData computeCalendarDay({
  required V3CalendarInputs inputs,
  required DateTime day,
  required DateTime now,
  required V3CalendarWho who,
  V3CalendarShow show = V3CalendarShow.all,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  final parsed = CalendarParsed.of(inputs.sources);
  final people = inputs.people;
  final members = inputs.membersFor(who);
  final wallNow = zone.toWall(now);
  final today = civilDate(wallNow);
  final nowMinute = wallNow.hour * 60 + wallNow.minute;
  final d = civilDate(day);

  final occurrences = occurrencesBetween(
    from: d,
    toExclusive: addDays(d, 2),
    plans: parsed.plans,
    routines: parsed.routines,
    members: members,
    zone: zone,
  );
  final onDay = occurrences.where((o) => o.spanOn(d) != null).toList();

  // --- All day ---------------------------------------------------------------
  V3CalendarBigDay? bigDay;
  if (show.bigDays) {
    final ahead =
        occurrencesBetween(
            from: d,
            toExclusive: addDays(d, kCalendarBigDayAheadDays + 1),
            plans: parsed.plans.where((p) => p.isBigDay).toList(),
            members: members,
            zone: zone,
          ).where((o) => !o.day.isBefore(d)).toList()
          ..sort((a, b) => a.day.compareTo(b.day));
    if (ahead.isNotEmpty) {
      final o = ahead.first;
      bigDay = V3CalendarBigDay(
        planId: o.sourceId,
        title: o.title,
        day: o.day,
        isOnSelectedDay: o.day == d,
      );
    }
  }
  final allDayPlans = [
    if (show.plans)
      for (final o in onDay)
        if (o.isPlan && o.isAllDay && !o.isBigDay)
          V3CalendarAllDayPlan(planId: o.sourceId, title: o.title),
  ];

  String memberFor(HabitInput h) {
    switch (who) {
      case V3CalendarWho.viewer:
        return people.viewerId;
      case V3CalendarWho.partner:
        return people.partnerId ?? people.viewerId;
      case V3CalendarWho.together:
        return h.isFor(people.viewerId)
            ? people.viewerId
            : (people.partnerId ?? people.viewerId);
    }
  }

  bool shownHabit(HabitInput h) => switch (who) {
    V3CalendarWho.together =>
      h.isFor(people.viewerId) ||
          (people.partnerId != null && h.isFor(people.partnerId!)),
    _ => h.isFor(memberFor(h)),
  };

  V3TimeOwner habitOwner(HabitInput h) =>
      h.withBoth ? V3TimeOwner.both : timeOwnerOf(h.owner, people);

  final allDayHabits = <V3CalendarAllDayHabit>[];
  final habitsToday = <V3CalendarAllDayHabit>[];
  final habitItems = <V3ScheduleItem>[];
  final monday = weekStartOf(d);
  for (final h in parsed.habits) {
    if (!shownHabit(h) || !h.isActiveOn(d)) continue;
    final member = memberFor(h);
    if (isPausedOn(h, member, d, parsed.keeps)) continue;
    final kept = parsed.keeps.kept(h.id, member, d);
    final minute = habitMinute(h, parsed.whenKinds[h.id]);
    if (h.isDayHabit) {
      if (!h.isDueOn(d)) continue;
      habitsToday.add(
        V3CalendarAllDayHabit(habitId: h.id, name: h.name, keptOnDay: kept),
      );
      if (minute == null) {
        allDayHabits.add(
          V3CalendarAllDayHabit(habitId: h.id, name: h.name, keptOnDay: kept),
        );
      } else {
        habitItems.add(
          V3ScheduleItem(
            kind: V3ScheduleKind.habit,
            id: h.id,
            title: h.name,
            startMinute: minute,
            endMinute: minute,
            owner: habitOwner(h),
            habitMark: kept ? V3HabitMark.kept : V3HabitMark.empty,
          ),
        );
      }
      continue;
    }
    final done = sessionsInWeek(h, member, monday, d, parsed.keeps);
    habitsToday.add(
      V3CalendarAllDayHabit(
        habitId: h.id,
        name: h.name,
        done: math.min(done, h.timesAWeek),
        target: h.timesAWeek,
        keptOnDay: kept,
      ),
    );
    if (h.withBoth || minute == null) {
      allDayHabits.add(
        V3CalendarAllDayHabit(
          habitId: h.id,
          name: h.name,
          done: math.min(done, h.timesAWeek),
          target: h.timesAWeek,
          keptOnDay: kept,
        ),
      );
    } else {
      habitItems.add(
        V3ScheduleItem(
          kind: V3ScheduleKind.habit,
          id: h.id,
          title: h.name,
          startMinute: minute,
          endMinute: minute,
          owner: habitOwner(h),
          habitMark: kept ? V3HabitMark.kept : V3HabitMark.ring,
          ringDone: math.min(done, h.timesAWeek),
          ringTarget: h.timesAWeek,
        ),
      );
    }
  }

  double? spent;
  if (!d.isAfter(today)) {
    final total = inputs.spends
        .where(
          (s) =>
              civilDate(s.day) == d &&
              switch (who) {
                V3CalendarWho.together => true,
                V3CalendarWho.viewer => s.byViewer,
                V3CalendarWho.partner => !s.byViewer,
              },
        )
        .fold<double>(0, (sum, s) => sum + s.amount);
    if (total > 0) spent = total;
  }

  // --- Schedule ----------------------------------------------------------------
  final timed = <V3ScheduleItem>[
    for (final o in onDay)
      if (!o.isAllDay && o.day == d)
        V3ScheduleItem(
          kind: o.isPlan ? V3ScheduleKind.plan : V3ScheduleKind.routine,
          id: o.sourceId,
          title: o.title,
          startMinute: o.startMinute,
          endMinute: math.min(o.endMinute, kMinutesPerDay),
          owner: timeOwnerOf(o.owner, people),
        ),
    ...habitItems,
  ];
  int order(V3ScheduleKind k) => switch (k) {
    V3ScheduleKind.habit => 0,
    V3ScheduleKind.routine => 1,
    V3ScheduleKind.plan => 2,
  };
  timed.sort((a, b) {
    final c = a.startMinute.compareTo(b.startMinute);
    if (c != 0) return c;
    final k = order(a.kind).compareTo(order(b.kind));
    return k != 0 ? k : a.title.compareTo(b.title);
  });
  final visible = [
    for (final i in timed)
      if ((i.isPlan && show.plans) ||
          (i.isRoutine && show.routines) ||
          (i.isHabit && show.habits))
        i,
  ];

  // --- Free ------------------------------------------------------------------
  final V3CalendarFree free;
  if (d.isBefore(today)) {
    final plans = timed.where((i) => i.isPlan).length;
    final habits = timed
        .where((i) => i.isHabit && i.habitMark == V3HabitMark.kept)
        .length;
    final parts = <String>[
      if (plans > 0) '$plans ${plans == 1 ? 'plan' : 'plans'}',
      if (habits > 0) '$habits ${habits == 1 ? 'habit' : 'habits'} done',
    ];
    free = V3CalendarFree(
      isPast: true,
      pastLine: parts.isEmpty ? 'Nothing was planned.' : parts.join(', '),
    );
  } else {
    FreeDay freeFor(DateTime x, Set<String>? m) => freeDayFor(
      day: x,
      wallNow: wallNow,
      occurrences: occurrences,
      members: m,
      zone: zone,
    );
    final fd = freeFor(d, members);
    final tomorrow = freeFor(addDays(d, 1), members);
    final slots = <V3TimeSlotKind>[];
    final marks = <V3FreeStripMark>[];
    final span = fd.dayEndMinute - fd.fromMinute;
    if (span > 0) {
      // A whole day (a later day, or early in the morning) at 5-minute ticks
      // packs ~200 lines into the strip and they merge into blocks; use
      // 15 minutes, as the Time page does, once the span passes 6 hours.
      final step = span > 6 * 60
          ? kCalendarStripStepMinutes * 3
          : kCalendarStripStepMinutes;
      for (var m = fd.fromMinute; m <= fd.dayEndMinute; m += step) {
        final isFree = fd.windows.any(
          (w) => m >= w.rawStartMinutes && m < w.rawEndMinutes,
        );
        slots.add(isFree ? V3TimeSlotKind.freeTogether : V3TimeSlotKind.busy);
      }
      // Every hour on a short span; every third hour on a long one, so the
      // labels do not crowd (and drop) at 393.
      final every = span > 8 * 60 ? 3 : 1;
      final hours = [
        for (
          var h = fd.fromMinute ~/ 60 + 1;
          h * 60 < fd.dayEndMinute;
          h += every
        )
          h,
      ];
      for (var i = 0; i < hours.length; i++) {
        final h = hours[i];
        marks.add((
          fraction: (h * 60 - fd.fromMinute) / span,
          label: formatClock(h * 60, withPeriod: i == hours.length - 1),
        ));
      }
    }

    String? otherLine;
    if (who != V3CalendarWho.together && people.partnerId != null) {
      final otherId = who == V3CalendarWho.viewer
          ? people.partnerId!
          : people.viewerId;
      final other = freeFor(d, {otherId});
      if (other.windows.isNotEmpty) {
        final times = joinWithAnd([for (final w in other.windows) w.timeLabel]);
        otherLine = who == V3CalendarWho.viewer
            ? '${people.partnerName ?? 'Your partner'} is free $times'
            : 'You’re free $times';
      }
    }
    final after = freeAfterLine(tomorrow);
    free = V3CalendarFree(
      isPast: false,
      day: fd,
      tomorrowLine: after == null ? null : 'Tomorrow: $after',
      otherLine: otherLine,
      slots: slots,
      nowIndex: d == today && slots.isNotEmpty ? 0 : null,
      marks: marks,
      sharedPlanOnDay: onDay.any(
        (o) =>
            o.isPlan &&
            !o.isBigDay &&
            timeOwnerOf(o.owner, people) == V3TimeOwner.both,
      ),
    );
  }

  // --- How it went (a past day, entry 54) -----------------------------------
  V3DayWent? went;
  if (d.isBefore(today)) {
    final planIds = {
      for (final o in onDay)
        if (o.isPlan && !o.isBigDay) o.sourceId,
    };
    final dayKey = isoDate(d);
    final ticked = {
      for (final t in inputs.sources.ticks)
        if (t.date == dayKey) t.routineEventId,
    };
    final routineOcc = onDay.where((o) => o.isRoutine && o.day == d).toList()
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    // A week habit is never due on one day (the habitsLeftToday rule).
    final dayHabits = habitsToday.where((h) => h.target == null).toList();
    final slipped = <({int minute, String name})>[
      for (final h in dayHabits)
        if (!h.keptOnDay)
          (
            minute:
                habitItems
                    .where((i) => i.id == h.habitId)
                    .firstOrNull
                    ?.startMinute ??
                kMinutesPerDay,
            name: h.name,
          ),
      for (final o in routineOcc)
        if (!ticked.contains(o.sourceId))
          (minute: o.startMinute, name: o.title),
    ]..sort((a, b) => a.minute.compareTo(b.minute));
    went = V3DayWent(
      // A plan on a day gone by happened: plans have no done mark.
      plans: planIds.length,
      plansDone: planIds.length,
      habits: dayHabits.length,
      habitsDone: dayHabits.where((h) => h.keptOnDay).length,
      routines: routineOcc.length,
      routinesDone: routineOcc.where((o) => ticked.contains(o.sourceId)).length,
      slipped: [for (final x in slipped) x.name],
    );
  }

  // --- Fill the gaps ---------------------------------------------------------
  var gaps = const <GapMatch>[];
  if (d == today && free.day != null) {
    final ticked = {
      for (final t in inputs.sources.ticks)
        if (t.date == isoDate(d)) t.routineEventId,
    };
    final jobs = fillTheGapsCandidates(
      today: d,
      nowMinute: nowMinute,
      member: people.viewerId,
      bills: [
        for (final b in inputs.bills)
          GapBill(id: b.id, name: b.name, dueDate: b.dueDay),
      ],
      todaysOccurrences: occurrencesBetween(
        from: d,
        toExclusive: addDays(d, 1),
        routines: parsed.routines,
        zone: zone,
      ),
      tickedRoutineIds: ticked,
      todos: inputs.todos,
    );
    gaps = fillTheGaps(
      jobs: jobs,
      free: FreeTogether(
        today: free.day!,
        tomorrow: freeDayFor(
          day: addDays(d, 1),
          wallNow: wallNow,
          occurrences: occurrences,
          members: members,
          zone: zone,
        ),
      ),
    );
  }

  // --- Routines at the foot of today (V3.17e) ------------------------------
  final routineStops = <V3RoutineStop>[];
  if (d == today) {
    final ticked = {
      for (final t in inputs.sources.ticks)
        if (t.date == isoDate(d)) t.routineEventId,
    };
    for (final o in onDay) {
      if (!o.isRoutine || o.day != d) continue;
      routineStops.add(
        V3RoutineStop(
          routineEventId: o.sourceId,
          title: o.title,
          startMinute: o.startMinute,
          owner: timeOwnerOf(o.owner, people),
          done: ticked.contains(o.sourceId),
        ),
      );
    }
    routineStops.sort((a, b) {
      final c = a.startMinute.compareTo(b.startMinute);
      return c != 0 ? c : a.title.compareTo(b.title);
    });
  }

  return V3CalendarDayData(
    day: d,
    today: today,
    nowMinute: nowMinute,
    who: who,
    show: show,
    bigDay: bigDay,
    allDayPlans: allDayPlans,
    allDayHabits: allDayHabits,
    habitsToday: habitsToday,
    spent: spent,
    free: free,
    items: visible,
    dayHasAnything: timed.isNotEmpty,
    gaps: gaps,
    went: went,
    routineStops: routineStops,
    jobsAtHome: inputs.sources.routineEvents
        .where((e) => e.isActive ?? true)
        .length,
  );
}

/// What a Fill the gaps row says: "Pay AC instalment", "Book the gas
/// cylinder, tomorrow".
String gapJobTitle(GapMatch m) {
  final base = m.job.kind == GapJobKind.bill
      ? 'Pay ${m.job.title}'
      : m.job.title;
  return m.isTomorrow ? '$base, tomorrow' : base;
}
