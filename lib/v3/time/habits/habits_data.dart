import '../../pickers/picker_maths.dart' show pickerEveningBefore;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;

import '../../../sync/db/app_database.dart';
import '../habit_maths.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';

// The Habits page and one habit up close (`V3.7k`, Figma 486:32157,
// 486:32418, 486:32590) as plain values, from V3.7b's habit maths. Pure: the
// pages pass rows in and draw this.

const List<String> _monthLong = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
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

const List<String> _weekdayShort = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Days in the habit row's strip (486:32157 "Last 14 days").
const int kHabitRowStripDays = 14;

/// Days in one habit's strip (486:32418 "Last 30 days").
const int kHabitDayStripDays = 30;

/// Weeks in a week habit's bars (486:32590 "Last 10 weeks").
const int kHabitWeekBars = 10;

String monthName(int month) => _monthLong[month - 1];

/// `Wed 21 Oct`.
String formatDayMonth(DateTime d) =>
    '${_weekdayShort[d.weekday - 1]} ${d.day} ${_monthShort[d.month - 1]}';

/// `22 SEP`.
String formatTickDate(DateTime d) =>
    '${d.day} ${_monthShort[d.month - 1].toUpperCase()}';

/// The four groups of the Today list, in order.
enum HabitWhen { morning, evening, night, anytime }

String habitWhenLabel(HabitWhen w) => switch (w) {
  HabitWhen.morning => 'Morning',
  HabitWhen.evening => 'Evening',
  HabitWhen.night => 'Night',
  HabitWhen.anytime => 'Anytime',
};

/// The part of the day a time falls in: before noon morning, before 9 PM
/// evening, later night (the rule [habitWhenOf] reads a v2 time by).
HabitWhen habitWhenAt(int minutes) => minutes < 12 * 60
    ? HabitWhen.morning
    : minutes < 21 * 60
    ? HabitWhen.evening
    : HabitWhen.night;

/// The stored `whenKind`, or one read from a v2 time (before noon morning,
/// before 9 PM evening, later night), or Anytime.
HabitWhen habitWhenOf(LocalHabit h) {
  switch (h.whenKind) {
    case 'morning':
      return HabitWhen.morning;
    case 'evening':
      return HabitWhen.evening;
    case 'night':
      return HabitWhen.night;
    case 'anytime':
      return HabitWhen.anytime;
  }
  final m = HabitInput.fromRow(h)?.whenMinutes;
  if (m == null) return HabitWhen.anytime;
  if (m < 12 * 60) return HabitWhen.morning;
  if (m < 21 * 60) return HabitWhen.evening;
  return HabitWhen.night;
}

/// "Every day", "Weekdays", "Weekends", "3 a week", "Mon, Wed and Fri",
/// "1 a week, Tue and Thu" (a v2 weekly habit with its days).
String habitHowOften(HabitInput h) {
  if (!h.isDayHabit) {
    final n = '${h.timesAWeek} a week';
    return h.days.length < 7 ? '$n, ${_dayNames(h.days)}' : n;
  }
  return _dayNames(h.days);
}

String _dayNames(Set<int> d) {
  if (d.length == 7) return 'Every day';
  if (d.length == 5 && d.containsAll(const [1, 2, 3, 4, 5])) {
    return 'Weekdays';
  }
  if (d.length == 2 && d.containsAll(const [6, 7])) return 'Weekends';
  final names = [for (final n in d.toList()..sort()) _weekdayShort[n - 1]];
  if (names.length == 1) return names.single;
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
}

/// "Morning, 7:00 AM" or "Evening, any time".
String habitWhenLine(HabitWhen when, int? minutes) {
  final label = habitWhenLabel(when);
  if (minutes == null) return '$label, any time';
  return '$label, ${formatClockFull(minutes)}';
}

/// "At 7:00 AM", "Off", "10 min before", "1 hour before".
String habitRemindLine(int? reminderMinutes, int? whenMinutes) {
  if (reminderMinutes == null || whenMinutes == null) return 'Off';
  if (reminderMinutes == 0) return 'At ${formatClockFull(whenMinutes)}';
  if (reminderMinutes == pickerEveningBefore(whenMinutes)) {
    return 'The evening before';
  }
  if (reminderMinutes % 60 == 0) {
    final h = reminderMinutes ~/ 60;
    return '$h ${h == 1 ? 'hour' : 'hours'} before';
  }
  return '$reminderMinutes min before';
}

/// What the habit's circle shows today.
enum HabitCircle { kept, ring, empty }

/// One tick of a strip.
enum HabitTick { kept, rest, missed, open, off }

HabitTick _tickOf(HabitDayStatus s) => switch (s) {
  HabitDayStatus.kept => HabitTick.kept,
  HabitDayStatus.rest => HabitTick.rest,
  HabitDayStatus.missed => HabitTick.missed,
  HabitDayStatus.pending => HabitTick.open,
  _ => HabitTick.off,
};

/// Tick of a week habit on [day]: kept or not.
HabitTick _weekHabitTick(
  HabitInput h,
  String member,
  DateTime day,
  DateTime today,
  HabitKeeps keeps,
) {
  if (keeps.kept(h.id, member, day)) return HabitTick.kept;
  if (day == today) return HabitTick.open;
  return HabitTick.off;
}

List<HabitTick> _strip(
  HabitInput h,
  String member,
  DateTime today,
  HabitKeeps keeps,
  RestDays rest,
  int days,
) => <HabitTick>[
  for (var i = days - 1; i >= 0; i--)
    h.isDayHabit
        ? _tickOf(
            habitDayStatus(
              habit: h,
              member: member,
              day: addDays(today, -i),
              today: today,
              keeps: keeps,
              rest: rest,
            ),
          )
        : _weekHabitTick(h, member, addDays(today, -i), today, keeps),
];

/// One row of the Today list.
@immutable
class HabitRow {
  final String id;
  final String name;
  final HabitWhen when;
  final int? whenMinutes;

  /// "Every day · with Ancy", "3 a week".
  final String line;
  final HabitCircle circle;

  /// Sessions this week and the target, for the ring.
  final int done;
  final int target;
  final List<HabitTick> strip;
  final int streak;
  final bool isWeek;
  final bool paused;

  /// Civil date it counts again, while paused.
  final DateTime? pausedUntil;
  final bool keptToday;

  const HabitRow({
    required this.id,
    required this.name,
    required this.when,
    required this.whenMinutes,
    required this.line,
    required this.circle,
    required this.done,
    required this.target,
    required this.strip,
    required this.streak,
    required this.isWeek,
    required this.paused,
    required this.pausedUntil,
    required this.keptToday,
  });

  /// "23 day streak".
  String get streakUnit => isWeek ? 'week streak' : 'day streak';
}

/// A month of the grid.
@immutable
class HabitMonth {
  final int year;
  final int month;
  final List<HabitDayLevel> levels;

  /// The share of each day's habits done (null: ahead, or nothing due).
  final List<double?> shares;

  /// Index of today in [levels], or -1.
  final int todayIndex;
  final bool canGoBack;
  final bool canGoForward;

  const HabitMonth({
    required this.year,
    required this.month,
    required this.levels,
    this.shares = const [],
    required this.todayIndex,
    required this.canGoBack,
    required this.canGoForward,
  });

  /// Monday-first blank tiles before day 1.
  int get leadingBlanks => DateTime.utc(year, month).weekday - 1;

  /// Days on which every habit was kept, out of days with something due,
  /// up to today ("17 of 21 days all kept").
  int get allKept => levels.where((l) => l == HabitDayLevel.all).length;
  int get counted => levels
      .where((l) => l != HabitDayLevel.noHabits && l != HabitDayLevel.future)
      .length;
  int get restDays => levels.where((l) => l == HabitDayLevel.rest).length;
}

/// The Habits page for one person.
@immutable
class HabitsPageData {
  final DateTime today;
  final String member;
  final int habitCount;
  final HabitStreak streak;
  final HabitMonth month;
  final bool hasDayHabits;

  /// Day habits still open today, by time.
  final List<HabitInput> left;
  final int restDaysLeft;
  final List<(HabitWhen, List<HabitRow>)> groups;

  /// The quiet Stopped list at the foot (692:42561).
  final List<StoppedHabit> stopped;

  const HabitsPageData({
    required this.today,
    required this.member,
    required this.habitCount,
    required this.streak,
    required this.month,
    required this.hasDayHabits,
    required this.left,
    required this.restDaysLeft,
    required this.groups,
    required this.stopped,
  });

  bool get isEmpty => habitCount == 0 && stopped.isEmpty;
}

/// Habits of [member]: theirs and the ones done together.
List<(LocalHabit, HabitInput)> _habitsOf(V3TimeSources s, String member) => [
  for (final h in s.habits)
    if (HabitInput.fromRow(h) case final HabitInput hi when hi.isFor(member))
      (h, hi),
];

RestDays _restOf(
  V3TimeSources s,
  List<HabitInput> habits,
  String member,
  HabitKeeps keeps,
  DateTime today,
) => resolveRestDays(
  habits: habits,
  member: member,
  keeps: keeps,
  today: today,
  recorded: [
    for (final r in s.restDays)
      if (r.memberId == member) r.date,
  ],
);

bool _isStopped(HabitInput h, DateTime today) =>
    h.stoppedOn != null && !today.isBefore(h.stoppedOn!);

String _withLine(HabitInput h, V3TimePeople people, String member) {
  if (!h.withBoth) return '';
  final other = member == people.viewerId ? people.partnerName : 'you';
  if (other == null) return '';
  return ' · with $other';
}

HabitRow _row(
  LocalHabit row,
  HabitInput h,
  String member,
  V3TimePeople people,
  DateTime today,
  HabitKeeps keeps,
  RestDays rest,
) {
  final keptToday = keeps.kept(h.id, member, today);
  final paused = isPausedOn(h, member, today, keeps) && !keptToday;
  final streak = habitStreak(
    habit: h,
    member: member,
    today: today,
    keeps: keeps,
    rest: rest,
  ).current;
  var done = 0;
  var circle = keptToday ? HabitCircle.kept : HabitCircle.empty;
  if (!h.isDayHabit) {
    done = sessionsInWeek(h, member, weekStartOf(today), today, keeps);
    circle = keptToday || done >= h.timesAWeek
        ? HabitCircle.kept
        : HabitCircle.ring;
  }
  return HabitRow(
    id: h.id,
    name: h.name,
    when: habitWhenOf(row),
    whenMinutes: h.whenMinutes,
    line: '${habitHowOften(h)}${_withLine(h, people, member)}',
    circle: circle,
    done: done,
    target: h.timesAWeek,
    strip: _strip(h, member, today, keeps, rest, kHabitRowStripDays),
    streak: streak,
    isWeek: !h.isDayHabit,
    paused: paused,
    pausedUntil: paused ? parseIsoDate(row.pausedUntil) : null,
    keptToday: keptToday,
  );
}

HabitMonth _habitMonth(
  List<HabitInput> inputs,
  String member,
  DateTime t,
  HabitKeeps keeps,
  RestDays rest,
  int y,
  int m,
) {
  final earliest = inputs.isEmpty
      ? t
      : inputs.map((h) => h.startedOn).reduce((a, b) => a.isBefore(b) ? a : b);
  return HabitMonth(
    year: y,
    month: m,
    levels: monthGrid(
      habits: inputs,
      member: member,
      year: y,
      month: m,
      today: t,
      keeps: keeps,
      rest: rest,
    ),
    shares: [
      for (var day = 1; day <= daysInMonth(y, m); day++)
        habitDayShare(
          habits: inputs,
          member: member,
          day: DateTime.utc(y, m, day),
          today: t,
          keeps: keeps,
        ),
    ],
    todayIndex: (y == t.year && m == t.month) ? t.day - 1 : -1,
    canGoBack: (y * 12 + m) > (earliest.year * 12 + earliest.month),
    canGoForward: (y * 12 + m) < (t.year * 12 + t.month),
  );
}

/// Only the Habits page's month grid, on [year] and [month]: the same as
/// `computeHabitsPage(...).month`, for the grid's arrows, which change
/// nothing else on the page (V3.7n item 6).
HabitMonth computeHabitsMonth({
  required V3TimeSources sources,
  required String member,
  required DateTime today,
  required int year,
  required int month,
}) {
  final t = civilDate(today);
  final keeps = HabitKeeps.fromCheckins(sources.checkins);
  final inputs = [for (final (_, h) in _habitsOf(sources, member)) h];
  final rest = _restOf(sources, inputs, member, keeps, t);
  return _habitMonth(inputs, member, t, keeps, rest, year, month);
}

/// The Habits page for [member], with the grid on [year] and [month]
/// (defaults to today's month).
HabitsPageData computeHabitsPage({
  required V3TimeSources sources,
  required V3TimePeople people,
  required String member,
  required DateTime today,
  int? year,
  int? month,
}) {
  final t = civilDate(today);
  final keeps = HabitKeeps.fromCheckins(sources.checkins);
  final all = _habitsOf(sources, member);
  final inputs = [for (final (_, h) in all) h];
  final rest = _restOf(sources, inputs, member, keeps, t);
  final active = [
    for (final p in all)
      if (!_isStopped(p.$2, t)) p,
  ];
  final activeInputs = [for (final (_, h) in active) h];

  final rows = [
    for (final (r, h) in active) _row(r, h, member, people, t, keeps, rest),
  ];
  final groups = <(HabitWhen, List<HabitRow>)>[
    for (final w in HabitWhen.values)
      if (rows.where((r) => r.when == w).toList() case final List<HabitRow> l
          when l.isNotEmpty)
        (
          w,
          l..sort((a, b) {
            final c = (a.whenMinutes ?? 1 << 20).compareTo(
              b.whenMinutes ?? 1 << 20,
            );
            return c != 0 ? c : a.name.compareTo(b.name);
          }),
        ),
  ];

  return HabitsPageData(
    today: t,
    member: member,
    habitCount: active.length,
    streak: everyHabitStreak(
      habits: inputs,
      member: member,
      today: t,
      keeps: keeps,
      rest: rest,
    ),
    month: _habitMonth(
      inputs,
      member,
      t,
      keeps,
      rest,
      year ?? t.year,
      month ?? t.month,
    ),
    hasDayHabits: activeInputs.any((h) => h.isDayHabit),
    left: habitsLeftToday(
      habits: activeInputs,
      member: member,
      today: t,
      keeps: keeps,
    ),
    restDaysLeft: rest.leftIn(t.year, t.month),
    groups: groups,
    stopped: [
      for (final (_, h) in all)
        if (_isStopped(h, t))
          StoppedHabit(
            id: h.id,
            name: h.name,
            stoppedOn: h.stoppedOn!,
            best: habitStreak(
              habit: h,
              member: member,
              today: t,
              keeps: keeps,
              rest: rest,
            ).best,
            isWeek: !h.isDayHabit,
          ),
    ]..sort((a, b) => b.stoppedOn.compareTo(a.stoppedOn)),
  );
}

/// `2 Oct`.
String formatDayMonthShort(DateTime d) =>
    '${d.day} ${_monthShort[d.month - 1]}';

/// One habit in the Stopped list at the foot of Habits (692:42561).
@immutable
class StoppedHabit {
  final String id;
  final String name;
  final DateTime stoppedOn;

  /// The best run it had, in days (weeks for a week habit).
  final int best;
  final bool isWeek;

  const StoppedHabit({
    required this.id,
    required this.name,
    required this.stoppedOn,
    required this.best,
    required this.isWeek,
  });

  /// "Stopped 2 Oct · best 41 days".
  String get line {
    final unit = isWeek ? 'week' : 'day';
    return 'Stopped ${formatDayMonthShort(stoppedOn)} · best $best '
        '$unit${best == 1 ? '' : 's'}';
  }
}

// ---------------------------------------------------------------------------
// One miss is fine (692:42460): the month of rest days
// ---------------------------------------------------------------------------

/// A day of the rest-days month.
enum RestDayCell { kept, rest, missed, open }

/// A rest day used this month: the day, the habits missed, and the streak
/// it kept.
@immutable
class RestDayUse {
  final DateTime day;
  final List<String> missed;

  /// The every-habit streak the rest day held.
  final int streak;

  const RestDayUse({
    required this.day,
    required this.missed,
    required this.streak,
  });

  /// "Gym, missed. The streak stayed at 6."
  String get line {
    final names = missed.length <= 1
        ? missed.join()
        : '${missed.sublist(0, missed.length - 1).join(', ')} and '
              '${missed.last}';
    return '$names, missed. The streak stayed at $streak.';
  }
}

@immutable
class RestDaysPageData {
  final int year;
  final int month;

  /// Day 1 first.
  final List<RestDayCell> cells;

  /// Index of today in [cells].
  final int todayIndex;
  final List<RestDayUse> used;

  /// The first miss this month with no rest day left: the streak ended.
  final DateTime? endedOn;

  const RestDaysPageData({
    required this.year,
    required this.month,
    required this.cells,
    required this.todayIndex,
    required this.used,
    required this.endedOn,
  });

  /// Monday-first blank tiles before day 1.
  int get leadingBlanks => DateTime.utc(year, month).weekday - 1;
  int get left => math.max(0, kRestDaysPerMonth - used.length);
  String get monthWord => monthName(month);

  /// "1 of 2 used".
  String get usedLine => '${used.length} of $kRestDaysPerMonth used';

  /// "1 left in October." The frame's "1 left in October. A second miss
  /// this month ends the streak." does not add up with two rest days a
  /// month, so the second sentence shows only once none is left.
  // PROPOSED: the none-left and ended sentences (flagged in V3.17g).
  String get footLine {
    if (endedOn != null) {
      return '0 left in $monthWord. A miss ended the streak on '
          '${formatDayMonth(endedOn!)}.';
    }
    if (left == 0) {
      return '0 left in $monthWord. A miss this month ends the streak.';
    }
    return '$left left in $monthWord.';
  }
}

/// One miss is fine for [member], on today's month.
RestDaysPageData computeRestDaysPage({
  required V3TimeSources sources,
  required String member,
  required DateTime today,
}) {
  final t = civilDate(today);
  final keeps = HabitKeeps.fromCheckins(sources.checkins);
  final inputs = [
    for (final (_, h) in _habitsOf(sources, member))
      if (h.isDayHabit) h,
  ];
  final rest = _restOf(sources, inputs, member, keeps, t);
  final levels = monthGrid(
    habits: inputs,
    member: member,
    year: t.year,
    month: t.month,
    today: t,
    keeps: keeps,
    rest: rest,
  );
  final cells = <RestDayCell>[];
  final used = <RestDayUse>[];
  DateTime? endedOn;
  for (var i = 0; i < levels.length; i++) {
    final day = DateTime.utc(t.year, t.month, i + 1);
    final cell = switch (levels[i]) {
      HabitDayLevel.all => RestDayCell.kept,
      HabitDayLevel.rest => RestDayCell.rest,
      HabitDayLevel.noHabits || HabitDayLevel.future => RestDayCell.open,
      _ => day == t ? RestDayCell.open : RestDayCell.missed,
    };
    cells.add(cell);
    if (cell == RestDayCell.missed) endedOn ??= day;
    if (cell == RestDayCell.rest) {
      used.add(
        RestDayUse(
          day: day,
          missed: [
            for (final h in inputs)
              if (h.isFor(member) &&
                  h.isDueOn(day) &&
                  !isPausedOn(h, member, day, keeps) &&
                  !keeps.kept(h.id, member, day))
                h.name,
          ],
          streak: everyHabitStreak(
            habits: inputs,
            member: member,
            today: day,
            keeps: keeps,
            rest: rest,
          ).current,
        ),
      );
    }
  }
  return RestDaysPageData(
    year: t.year,
    month: t.month,
    cells: cells,
    todayIndex: t.day - 1,
    used: used,
    endedOn: endedOn,
  );
}

/// "1 left: Read before bed at 10 PM keeps it going." (one left, V3.7b), the
/// prototype's "2 left: Morning walk, Read before bed keeps it going." for
/// more, and "All done today. The streak goes on." when nothing is left.
String? habitsLeftLine(List<HabitInput> left, {required bool anyDue}) {
  if (left.isEmpty) {
    return anyDue ? 'All done today. The streak goes on.' : null;
  }
  return oneLeftLine(left) ??
      '${left.length} left: ${left.map((h) => h.name).join(', ')} keeps it going.';
}

/// "2 rest days left in October. The streak stays."
String restDaysLine(int left, int month) {
  final name = monthName(month);
  if (left <= 0) return 'No rest days left in $name.';
  return '$left rest ${left == 1 ? 'day' : 'days'} left in $name. '
      'The streak stays.';
}

// ---------------------------------------------------------------------------
// One habit
// ---------------------------------------------------------------------------

/// One week of a week habit's bars.
enum HabitWeekBar { met, missed, current, before }

@immutable
class HabitWeekBarData {
  final HabitWeekBar kind;

  /// Share of the target, 0 to 1.
  final double share;
  const HabitWeekBarData(this.kind, this.share);
}

/// A day of "This week".
enum HabitWeekDay { done, rest, today, open, missed, off }

/// One habit up close.
@immutable
class HabitDetailData {
  final LocalHabit row;
  final HabitInput habit;
  final String member;
  final DateTime today;
  final HabitStreak streak;
  final bool isWeek;

  /// Day habits: the last [kHabitDayStripDays] days.
  final List<HabitTick> dayStrip;
  final DateTime stripFrom;

  /// Week habits: the last [kHabitWeekBars] weeks, oldest first.
  final List<HabitWeekBarData> weekBars;
  final DateTime barsFrom;

  // Stats.
  final KeptCount? keptThisMonth;
  final KeptCount? keptTogether;
  final int sessionsThisMonth;
  final bool everyWeekOnPlan;
  final int sessionsLast10Weeks;

  final HabitSticks? sticks;

  /// "3 of 3 so far", "1 more by Sun", "Done for the week".
  final String weekReadout;
  final List<HabitWeekDay> week;

  final String howOften;
  final String when;
  final String remind;
  final String withWho;
  final String started;

  final bool paused;
  final DateTime? pausedUntil;
  final bool stopped;

  const HabitDetailData({
    required this.row,
    required this.habit,
    required this.member,
    required this.today,
    required this.streak,
    required this.isWeek,
    required this.dayStrip,
    required this.stripFrom,
    required this.weekBars,
    required this.barsFrom,
    required this.keptThisMonth,
    required this.keptTogether,
    required this.sessionsThisMonth,
    required this.everyWeekOnPlan,
    required this.sessionsLast10Weeks,
    required this.sticks,
    required this.weekReadout,
    required this.week,
    required this.howOften,
    required this.when,
    required this.remind,
    required this.withWho,
    required this.started,
    required this.paused,
    required this.pausedUntil,
    required this.stopped,
  });

  String get monthName => _monthLong[today.month - 1];
}

/// [habitId] for [member], or null when it is gone.
HabitDetailData? computeHabitDetail({
  required V3TimeSources sources,
  required V3TimePeople people,
  required String habitId,
  required String member,
  required DateTime today,
}) {
  final t = civilDate(today);
  LocalHabit? row;
  for (final h in sources.habits) {
    if (h.id == habitId) row = h;
  }
  if (row == null) return null;
  final habit = HabitInput.fromRow(row);
  if (habit == null) return null;
  final keeps = HabitKeeps.fromCheckins(sources.checkins);
  final mine = [for (final (_, h) in _habitsOf(sources, member)) h];
  final rest = _restOf(sources, mine, member, keeps, t);
  final streak = habitStreak(
    habit: habit,
    member: member,
    today: t,
    keeps: keeps,
    rest: rest,
  );
  final isWeek = !habit.isDayHabit;
  final partner = member == people.viewerId
      ? people.partnerId
      : people.viewerId;

  // Week bars.
  final thisMonday = weekStartOf(t);
  final barsFrom = addDays(thisMonday, -7 * (kHabitWeekBars - 1));
  final bars = <HabitWeekBarData>[];
  var everyWeek = true;
  if (isWeek) {
    for (var i = 0; i < kHabitWeekBars; i++) {
      final monday = addDays(barsFrom, 7 * i);
      final n = sessionsInWeek(habit, member, monday, t, keeps);
      final share = math.min(1.0, n / math.max(1, habit.timesAWeek));
      final status = habitWeekStatus(
        habit: habit,
        member: member,
        monday: monday,
        today: t,
        keeps: keeps,
      );
      bars.add(
        HabitWeekBarData(switch (status) {
          HabitWeekStatus.notStarted => HabitWeekBar.before,
          HabitWeekStatus.inProgress => HabitWeekBar.current,
          HabitWeekStatus.met => HabitWeekBar.met,
          HabitWeekStatus.missed => HabitWeekBar.missed,
          HabitWeekStatus.skipped => HabitWeekBar.before,
        }, share),
      );
    }
    // "On plan every week" in this month: every finished week that overlaps
    // the month was met.
    for (
      var monday = weekStartOf(DateTime.utc(t.year, t.month));
      monday.isBefore(thisMonday);
      monday = addDays(monday, 7)
    ) {
      final s = habitWeekStatus(
        habit: habit,
        member: member,
        monday: monday,
        today: t,
        keeps: keeps,
      );
      if (s == HabitWeekStatus.missed) everyWeek = false;
    }
  }

  // This week.
  final week = <HabitWeekDay>[];
  for (var i = 0; i < 7; i++) {
    final d = addDays(thisMonday, i);
    final kept = keeps.kept(habit.id, member, d);
    if (kept) {
      week.add(HabitWeekDay.done);
    } else if (d == t) {
      week.add(HabitWeekDay.today);
    } else if (d.isAfter(t)) {
      week.add(HabitWeekDay.open);
    } else if (!isWeek) {
      final s = habitDayStatus(
        habit: habit,
        member: member,
        day: d,
        today: t,
        keeps: keeps,
        rest: rest,
      );
      week.add(switch (s) {
        HabitDayStatus.rest => HabitWeekDay.rest,
        HabitDayStatus.missed => HabitWeekDay.missed,
        _ => HabitWeekDay.off,
      });
    } else {
      week.add(HabitWeekDay.off);
    }
  }
  String weekReadout;
  if (isWeek) {
    final left = sessionsLeftThisWeek(
      habit: habit,
      member: member,
      today: t,
      keeps: keeps,
    );
    weekReadout = left == 0 ? 'Done for the week' : '$left more by Sun';
  } else {
    final k = keptThisWeek(
      habit: habit,
      member: member,
      today: t,
      keeps: keeps,
    );
    weekReadout = '$k so far';
  }

  final keptToday = keeps.kept(habit.id, member, t);
  final paused = isPausedOn(habit, member, t, keeps) && !keptToday;
  final withName = member == people.viewerId ? people.partnerName : 'You';

  return HabitDetailData(
    row: row,
    habit: habit,
    member: member,
    today: t,
    streak: streak,
    isWeek: isWeek,
    dayStrip: isWeek
        ? const []
        : _strip(habit, member, t, keeps, rest, kHabitDayStripDays),
    stripFrom: addDays(t, -(kHabitDayStripDays - 1)),
    weekBars: bars,
    barsFrom: barsFrom,
    keptThisMonth: isWeek
        ? null
        : keptThisMonth(habit: habit, member: member, today: t, keeps: keeps),
    keptTogether: (isWeek || !habit.withBoth || partner == null)
        ? null
        : keptTogetherThisMonth(
            habit: habit,
            member: member,
            partner: partner,
            today: t,
            keeps: keeps,
          ),
    sessionsThisMonth: isWeek
        ? sessionsThisMonth(
            habit: habit,
            member: member,
            today: t,
            keeps: keeps,
          )
        : 0,
    everyWeekOnPlan: everyWeek,
    sessionsLast10Weeks: isWeek
        ? sessionsInLastWeeks(
            habit: habit,
            member: member,
            today: t,
            keeps: keeps,
            weeks: kHabitWeekBars,
          )
        : 0,
    sticks: habitSticks(habit: habit, member: member, today: t, keeps: keeps),
    weekReadout: weekReadout,
    week: week,
    howOften: habitHowOften(habit),
    when: habitWhenLine(habitWhenOf(row), habit.whenMinutes),
    remind: habitRemindLine(row.reminderMinutes, habit.whenMinutes),
    withWho: habit.withBoth && withName != null ? withName : 'Just you',
    started: formatDayMonth(habit.startedOn),
    paused: paused,
    pausedUntil: paused ? parseIsoDate(row.pausedUntil) : null,
    stopped: _isStopped(habit, t),
  );
}

// ---------------------------------------------------------------------------
// Together (`V3.15b`, change 36): both streak cards and today's habits for
// both of you.
// ---------------------------------------------------------------------------

/// One person's streak card in Together.
@immutable
class HabitsTogetherCard {
  final String member;
  final String name;
  final int streak;

  /// Day habits still open today.
  final int left;

  const HabitsTogetherCard({
    required this.member,
    required this.name,
    required this.streak,
    required this.left,
  });
}

/// One habit in Together: whose it is, and each person's mark today (null
/// when the habit is not theirs).
@immutable
class HabitTogetherRow {
  final String id;
  final String name;
  final HabitWhen when;

  /// "Every day · together", "3 a week · Saba".
  final String line;

  /// The person to open it as: the viewer when it is theirs.
  final String openAs;
  final bool? viewerDone;
  final bool? partnerDone;

  const HabitTogetherRow({
    required this.id,
    required this.name,
    required this.when,
    required this.line,
    required this.openAs,
    required this.viewerDone,
    required this.partnerDone,
  });
}

@immutable
class HabitsTogetherData {
  final DateTime today;
  final HabitsTogetherCard viewer;
  final HabitsTogetherCard partner;

  /// Habits either of you has today (not stopped).
  final int habitCount;

  /// "3 you do together. Morning walk is at 23 days for both."; null when
  /// you share none.
  final String? sharedLine;
  final List<(HabitWhen, List<HabitTogetherRow>)> groups;

  const HabitsTogetherData({
    required this.today,
    required this.viewer,
    required this.partner,
    required this.habitCount,
    required this.sharedLine,
    required this.groups,
  });
}

/// [sources] without the habits and ticks that never left this phone
/// (`V3.20h`): what the other phone can see, so Together agrees on both.
V3TimeSources habitSourcesWithoutUnshared(
  V3TimeSources sources,
  Set<String> unshared,
) {
  if (unshared.isEmpty) return sources;
  return V3TimeSources(
    plans: sources.plans,
    routines: sources.routines,
    routineEvents: sources.routineEvents,
    ticks: sources.ticks,
    skips: sources.skips,
    ownerOverrides: sources.ownerOverrides,
    habits: [
      for (final h in sources.habits)
        if (!unshared.contains(h.id)) h,
    ],
    checkins: [
      for (final c in sources.checkins)
        if (!unshared.contains(c.id) && !unshared.contains(c.habitId)) c,
    ],
    restDays: [
      for (final r in sources.restDays)
        if (!unshared.contains(r.habitId)) r,
    ],
  );
}

/// The Together view of Habits for the viewer and [partnerId].
HabitsTogetherData computeHabitsTogether({
  required V3TimeSources sources,
  required V3TimePeople people,
  required String partnerId,
  required String viewerName,
  required String partnerName,
  required DateTime today,
}) {
  final t = civilDate(today);
  final mine = computeHabitsPage(
    sources: sources,
    people: people,
    member: people.viewerId,
    today: t,
  );
  final hers = computeHabitsPage(
    sources: sources,
    people: people,
    member: partnerId,
    today: t,
  );
  HabitRow? find(HabitsPageData d, String id) {
    for (final (_, rows) in d.groups) {
      for (final r in rows) {
        if (r.id == id) return r;
      }
    }
    return null;
  }

  final rows = <HabitTogetherRow>[];
  final shared = <(String, int)>[];
  final seen = <String>{};
  for (final (_, list) in [...mine.groups, ...hers.groups]) {
    for (final r in list) {
      if (!seen.add(r.id)) continue;
      final a = find(mine, r.id);
      final b = find(hers, r.id);
      final input = [
        for (final h in sources.habits)
          if (h.id == r.id) HabitInput.fromRow(h),
      ].firstOrNull;
      final often = input == null ? r.line : habitHowOften(input);
      final whose = a != null && b != null
          ? 'together'
          : (a != null ? viewerName : partnerName);
      if (a != null && b != null && !a.isWeek) {
        shared.add((r.name, a.streak < b.streak ? a.streak : b.streak));
      } else if (a != null && b != null) {
        shared.add((r.name, -1));
      }
      rows.add(
        HabitTogetherRow(
          id: r.id,
          name: r.name,
          when: r.when,
          line: '$often · $whose',
          openAs: a != null ? people.viewerId : partnerId,
          viewerDone: a == null ? null : a.circle == HabitCircle.kept,
          partnerDone: b == null ? null : b.circle == HabitCircle.kept,
        ),
      );
    }
  }
  int order(HabitTogetherRow x) {
    final r = find(mine, x.id) ?? find(hers, x.id);
    return r?.whenMinutes ?? 1 << 20;
  }

  final groups = <(HabitWhen, List<HabitTogetherRow>)>[
    for (final w in HabitWhen.values)
      if (rows.where((r) => r.when == w).toList()
          case final List<HabitTogetherRow> l when l.isNotEmpty)
        (
          w,
          l..sort((a, b) {
            final c = order(a).compareTo(order(b));
            return c != 0 ? c : a.name.compareTo(b.name);
          }),
        ),
  ];

  String? sharedLine;
  if (shared.isNotEmpty) {
    final lead = [
      for (final s in shared)
        if (s.$2 >= 0) s,
    ].firstOrNull;
    // NO-FRAME: the Together line is counted from the real habits (V3.15b).
    final head = '${shared.length} you do together.';
    sharedLine = lead == null
        ? head
        : '$head ${lead.$1} is at ${lead.$2} '
              '${lead.$2 == 1 ? 'day' : 'days'} for both.';
  }

  return HabitsTogetherData(
    today: t,
    viewer: HabitsTogetherCard(
      member: people.viewerId,
      name: viewerName,
      streak: mine.streak.current,
      left: mine.left.length,
    ),
    partner: HabitsTogetherCard(
      member: partnerId,
      name: partnerName,
      streak: hers.streak.current,
      left: hers.left.length,
    ),
    habitCount: rows.length,
    sharedLine: sharedLine,
    groups: groups,
  );
}
