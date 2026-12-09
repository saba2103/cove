import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;

import '../../sync/db/app_database.dart';
import 'time_format.dart';
import 'time_occurrences.dart';

/// Habit maths (`V3.7b` item 6). Pure: providers pass habits, check-ins and
/// recorded rest days in, with "today" from the injected clock.
///
/// - Day habits (every day, weekdays, weekends, custom days) count a day
///   streak over their due days. Week habits ("3 a week") count a week
///   streak (Monday to Sunday); any N days of the week count.
/// - Today never breaks a streak: it counts once kept. A habit started today
///   starts at 1 only when kept.
/// - One miss is fine: each person has [kRestDaysPerMonth] rest days a month.
///   A past day on which one of their day habits was missed spends one, on
///   its own, in date order, never more than the month allows. A rest day
///   covers every miss that person had that day and counts in the streak.
///   Week habits do not use rest days.
/// - Paused days are neither kept nor missed.

const int kRestDaysPerMonth = 2;

/// "Till it sticks": days kept (not in a row) towards this.
const int kHabitSticksDays = 66;

enum HabitKind { days, timesAWeek }

/// A pause, `[from, until)`. With no [from], the pause runs back to the day
/// after the habit was last kept before [until] (the schema keeps only
/// `pausedUntil`, the day it counts again).
@immutable
class HabitPause {
  final DateTime? from;
  final DateTime until;
  const HabitPause({this.from, required this.until});
}

/// A habit, as plain values.
@immutable
class HabitInput {
  final String id;
  final String name;

  /// The member who made it.
  final String owner;

  /// Kept by both of you ("with Ancy").
  final bool withBoth;
  final HabitKind kind;

  /// Weekdays (1 Mon to 7 Sun) for [HabitKind.days].
  final Set<int> days;

  /// The weekly target for [HabitKind.timesAWeek].
  final int timesAWeek;

  /// Wall minutes it is done at, if set.
  final int? whenMinutes;

  /// Civil date of the first day it counts.
  final DateTime startedOn;

  /// Civil date it stopped (not counted from then).
  final DateTime? stoppedOn;
  final List<HabitPause> pauses;

  const HabitInput({
    required this.id,
    required this.name,
    required this.owner,
    required this.startedOn,
    this.withBoth = false,
    this.kind = HabitKind.days,
    this.days = const <int>{1, 2, 3, 4, 5, 6, 7},
    this.timesAWeek = 0,
    this.whenMinutes,
    this.stoppedOn,
    this.pauses = const <HabitPause>[],
  });

  /// Reads a stored habit. "Times a week" is cadence `times_a_week` with the
  /// count in `targetDaysPerWeek` (confirmed). Every v2 `weekly` and
  /// `weekly:<days>` habit is 1 a week, keeping its days for display (Saba,
  /// 4 Dec 2026). A v2 time in the cadence
  /// (`daily@07:00`) is used when `whenMinutes` is empty. Archived habits
  /// return null.
  static HabitInput? fromRow(LocalHabit h) {
    if (h.isArchived) return null;
    final cadence = h.cadence.trim();
    final target = h.targetDaysPerWeek.abs(); // private v2 rows are negative
    final base = cadence.split('@').first;
    int? at;
    if (cadence.contains('@')) {
      final hm = cadence.split('@')[1].split(':');
      if (hm.length == 2) {
        final hh = int.tryParse(hm[0]);
        final mm = int.tryParse(hm[1]);
        if (hh != null && mm != null) at = hh * 60 + mm;
      }
    }
    final started =
        parseIsoDate(h.startedOn) ?? civilDate(h.createdAt.toLocal());
    final paused = parseIsoDate(h.pausedUntil);
    final stopped = h.stoppedAt == null
        ? null
        : civilDate(h.stoppedAt!.toLocal());
    var kind = HabitKind.days;
    var days = <int>{1, 2, 3, 4, 5, 6, 7};
    final custom = _weekdays(h.customDaysJson);
    var times = target;
    if (base == 'times_a_week') {
      kind = HabitKind.timesAWeek;
    } else if (custom.isNotEmpty) {
      days = custom;
    } else if (base == 'weekly' || base.startsWith('weekly:')) {
      // A v2 weekly habit is 1 a week, as v2 counted it: any tick in the
      // ISO week keeps the streak. It still shows its days (Saba, 4 Dec
      // 2026, second decision).
      kind = HabitKind.timesAWeek;
      times = 1;
      if (base.startsWith('weekly:')) {
        final listed = <int>{
          for (final s in base.split(':')[1].split(','))
            if (int.tryParse(s.trim()) case final int d when d >= 1 && d <= 7)
              d,
        };
        if (listed.isNotEmpty) days = listed;
      }
    } else if (base.startsWith('custom:')) {
      final listed = <int>{
        for (final s in base.split(':')[1].split(','))
          if (int.tryParse(s.trim()) case final int d when d >= 1 && d <= 7) d,
      };
      if (listed.isNotEmpty) days = listed;
    }
    return HabitInput(
      id: h.id,
      name: h.name,
      owner: h.createdBy,
      withBoth: h.withBoth ?? false,
      kind: kind,
      days: days,
      timesAWeek: kind == HabitKind.timesAWeek ? math.max(1, times) : 0,
      whenMinutes: h.whenMinutes ?? at,
      startedOn: started,
      stoppedOn: stopped,
      pauses: [if (paused != null) HabitPause(until: paused)],
    );
  }

  bool get isDayHabit => kind == HabitKind.days;

  /// Whether [member] keeps it.
  bool isFor(String member) => owner == member || withBoth;

  /// Whether it is due on civil [day] (day habits; started, not stopped).
  bool isDueOn(DateTime day) =>
      isDayHabit && isActiveOn(day) && days.contains(day.weekday);

  /// Started and not stopped on [day].
  bool isActiveOn(DateTime day) =>
      !day.isBefore(startedOn) &&
      (stoppedOn == null || day.isBefore(stoppedOn!));
}

Set<int> _weekdays(String? json) {
  if (json == null || json.isEmpty) return <int>{};
  try {
    final decoded = jsonDecode(json);
    if (decoded is! List) return <int>{};
    return <int>{
      for (final d in decoded)
        if (int.tryParse(d.toString()) case final int n when n >= 1 && n <= 7)
          n,
    };
  } catch (_) {
    return <int>{};
  }
}

/// Who kept which habit on which date.
@immutable
class HabitKeeps {
  final Map<String, Map<String, Set<String>>> _byHabit;

  const HabitKeeps._(this._byHabit);

  /// `{habitId: {member: [yyyy-MM-dd, ...]}}`.
  factory HabitKeeps.of(Map<String, Map<String, Iterable<String>>> keeps) =>
      HabitKeeps._({
        for (final h in keeps.entries)
          h.key: {for (final m in h.value.entries) m.key: m.value.toSet()},
      });

  /// From check-in rows; `ack:` rows are acknowledgements and are skipped.
  factory HabitKeeps.fromCheckins(Iterable<LocalHabitCheckin> rows) {
    final map = <String, Map<String, Set<String>>>{};
    for (final c in rows) {
      if (c.memberId.startsWith('ack:')) continue;
      map
          .putIfAbsent(c.habitId, () => <String, Set<String>>{})
          .putIfAbsent(c.memberId, () => <String>{})
          .add(c.checkinDate);
    }
    return HabitKeeps._(map);
  }

  bool kept(String habitId, String member, DateTime day) =>
      _byHabit[habitId]?[member]?.contains(isoDate(day)) ?? false;

  /// Kept dates, sorted.
  List<DateTime> dates(String habitId, String member) {
    final out = <DateTime>[
      for (final s in _byHabit[habitId]?[member] ?? const <String>{})
        if (parseIsoDate(s) case final DateTime d) d,
    ]..sort();
    return out;
  }
}

/// Whether [habit] is paused for [member] on civil [day].
bool isPausedOn(
  HabitInput habit,
  String member,
  DateTime day,
  HabitKeeps keeps,
) {
  for (final p in habit.pauses) {
    if (!day.isBefore(p.until)) continue;
    var from = p.from;
    if (from == null) {
      from = habit.startedOn;
      for (final k in keeps.dates(habit.id, member)) {
        if (k.isBefore(p.until)) from = addDays(k, 1);
      }
    }
    if (!day.isBefore(from!)) return true;
  }
  return false;
}

// ---------------------------------------------------------------------------
// Rest days
// ---------------------------------------------------------------------------

/// The rest days of one person.
@immutable
class RestDays {
  /// Every rest date in effect (`yyyy-MM-dd`).
  final Set<String> dates;

  /// Rest days to write now (spent on their own, not yet recorded).
  final List<DateTime> toRecord;

  const RestDays({required this.dates, required this.toRecord});

  static const RestDays none = RestDays(
    dates: <String>{},
    toRecord: <DateTime>[],
  );

  bool contains(DateTime day) => dates.contains(isoDate(day));

  int usedIn(int year, int month) {
    final prefix =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-';
    return dates.where((d) => d.startsWith(prefix)).length;
  }

  /// "2 rest days left in October."
  int leftIn(int year, int month) =>
      math.max(0, kRestDaysPerMonth - usedIn(year, month));
}

/// Whether [member] missed any due day habit on a past civil [day].
bool missedAnyOn(
  List<HabitInput> habits,
  String member,
  DateTime day,
  HabitKeeps keeps,
) {
  for (final h in habits) {
    if (!h.isFor(member) || !h.isDueOn(day)) continue;
    if (isPausedOn(h, member, day, keeps)) continue;
    if (!keeps.kept(h.id, member, day)) return true;
  }
  return false;
}

/// Spends rest days for [member] up to yesterday: in each month, the first
/// [kRestDaysPerMonth] dates (in date order) among the [recorded] ones and
/// the days with a miss. A miss on the last day of a month spends that
/// month's rest day.
RestDays resolveRestDays({
  required List<HabitInput> habits,
  required String member,
  required HabitKeeps keeps,
  required DateTime today,
  Iterable<String> recorded = const <String>[],
}) {
  final mine = habits.where((h) => h.isDayHabit && h.isFor(member)).toList();
  final candidates = <String>{...recorded};
  final t = civilDate(today);
  if (mine.isNotEmpty) {
    var d = mine
        .map((h) => h.startedOn)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    for (; d.isBefore(t); d = addDays(d, 1)) {
      if (missedAnyOn(mine, member, d, keeps)) candidates.add(isoDate(d));
    }
  }
  final sorted = candidates.toList()..sort();
  final perMonth = <String, int>{};
  final dates = <String>{};
  for (final s in sorted) {
    final month = s.substring(0, 7);
    final used = perMonth[month] ?? 0;
    if (used >= kRestDaysPerMonth) continue;
    perMonth[month] = used + 1;
    dates.add(s);
  }
  final recordedSet = recorded.toSet();
  return RestDays(
    dates: dates,
    toRecord: <DateTime>[
      for (final s in dates)
        if (!recordedSet.contains(s)) parseIsoDate(s)!,
    ],
  );
}

// ---------------------------------------------------------------------------
// Day status and streaks
// ---------------------------------------------------------------------------

enum HabitDayStatus { notDue, paused, kept, rest, missed, pending, future }

/// The status of a day habit for [member] on civil [day].
HabitDayStatus habitDayStatus({
  required HabitInput habit,
  required String member,
  required DateTime day,
  required DateTime today,
  required HabitKeeps keeps,
  RestDays rest = RestDays.none,
}) {
  final d = civilDate(day);
  final t = civilDate(today);
  if (d.isAfter(t)) return HabitDayStatus.future;
  // A tick on a day it is not due still counts as kept (Saba, 4 Dec 2026).
  if (habit.isDayHabit &&
      habit.isActiveOn(d) &&
      keeps.kept(habit.id, member, d)) {
    return HabitDayStatus.kept;
  }
  if (!habit.isDueOn(d)) return HabitDayStatus.notDue;
  if (isPausedOn(habit, member, d, keeps)) return HabitDayStatus.paused;
  if (d == t) return HabitDayStatus.pending;
  if (rest.contains(d)) return HabitDayStatus.rest;
  return HabitDayStatus.missed;
}

/// A streak: the current run, the day or week it started, and the best.
@immutable
class HabitStreak {
  final int current;

  /// First day (or Monday of the first week) of [current]; null at 0.
  final DateTime? since;
  final int best;

  const HabitStreak({required this.current, this.since, required this.best});

  /// "Your best yet" when the current run is the best and above 0.
  bool get isBest => current > 0 && current >= best;
}

int _counts(HabitDayStatus s) => switch (s) {
  HabitDayStatus.kept || HabitDayStatus.rest => 1,
  HabitDayStatus.missed => -1,
  _ => 0,
};

/// Day streak of a day habit ("23 days in a row, since Tue 29 Sep").
HabitStreak dayStreak({
  required HabitInput habit,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
  RestDays rest = RestDays.none,
}) {
  final t = civilDate(today);
  HabitDayStatus at(DateTime d) => habitDayStatus(
    habit: habit,
    member: member,
    day: d,
    today: t,
    keeps: keeps,
    rest: rest,
  );
  var best = 0;
  var run = 0;
  var current = 0;
  DateTime? since;
  DateTime? runStart;
  for (var d = habit.startedOn; !d.isAfter(t); d = addDays(d, 1)) {
    final c = _counts(at(d));
    if (c > 0) {
      runStart ??= d;
      run++;
    } else if (c < 0) {
      run = 0;
      runStart = null;
    }
    best = math.max(best, run);
  }
  current = run;
  since = current > 0 ? runStart : null;
  return HabitStreak(current: current, since: since, best: best);
}

/// One week's state for a week habit.
enum HabitWeekStatus { met, missed, inProgress, skipped, notStarted }

/// Sessions for [member] in the week starting [monday], up to [today].
int sessionsInWeek(
  HabitInput habit,
  String member,
  DateTime monday,
  DateTime today,
  HabitKeeps keeps,
) {
  var n = 0;
  for (var i = 0; i < 7; i++) {
    final d = addDays(monday, i);
    if (d.isAfter(today)) break;
    if (habit.isActiveOn(d) && keeps.kept(habit.id, member, d)) n++;
  }
  return n;
}

/// The status of a week habit in the week starting [monday].
HabitWeekStatus habitWeekStatus({
  required HabitInput habit,
  required String member,
  required DateTime monday,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  final t = civilDate(today);
  final firstWeek = weekStartOf(habit.startedOn);
  if (monday.isBefore(firstWeek) || monday.isAfter(t)) {
    return HabitWeekStatus.notStarted;
  }
  if (sessionsInWeek(habit, member, monday, t, keeps) >= habit.timesAWeek) {
    return HabitWeekStatus.met;
  }
  if (monday == weekStartOf(t)) return HabitWeekStatus.inProgress;
  // The week it started in is never a miss (a habit made mid-week).
  if (monday == firstWeek) return HabitWeekStatus.skipped;
  for (var i = 0; i < 7; i++) {
    if (isPausedOn(habit, member, addDays(monday, i), keeps)) {
      return HabitWeekStatus.skipped;
    }
  }
  if (habit.stoppedOn != null &&
      !monday.isBefore(weekStartOf(habit.stoppedOn!))) {
    return HabitWeekStatus.skipped;
  }
  return HabitWeekStatus.missed;
}

/// Week streak of a week habit ("6 weeks in a row, since Mon 7 Sep").
HabitStreak weekStreak({
  required HabitInput habit,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  final t = civilDate(today);
  var best = 0;
  var run = 0;
  DateTime? runStart;
  for (var w = weekStartOf(habit.startedOn); !w.isAfter(t); w = addDays(w, 7)) {
    final s = habitWeekStatus(
      habit: habit,
      member: member,
      monday: w,
      today: t,
      keeps: keeps,
    );
    if (s == HabitWeekStatus.met) {
      runStart ??= w;
      run++;
    } else if (s == HabitWeekStatus.missed) {
      run = 0;
      runStart = null;
    }
    best = math.max(best, run);
  }
  return HabitStreak(
    current: run,
    since: run > 0 ? runStart : null,
    best: best,
  );
}

/// The streak for either kind.
HabitStreak habitStreak({
  required HabitInput habit,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
  RestDays rest = RestDays.none,
}) => habit.isDayHabit
    ? dayStreak(
        habit: habit,
        member: member,
        today: today,
        keeps: keeps,
        rest: rest,
      )
    : weekStreak(habit: habit, member: member, today: today, keeps: keeps);

// ---------------------------------------------------------------------------
// Counts
// ---------------------------------------------------------------------------

/// "21 of 21 so far".
@immutable
class KeptCount {
  final int kept;
  final int outOf;
  const KeptCount(this.kept, this.outOf);

  @override
  bool operator ==(Object other) =>
      other is KeptCount && other.kept == kept && other.outOf == outOf;
  @override
  int get hashCode => Object.hash(kept, outOf);
  @override
  String toString() {
    final done = kept;
    return '$done of $outOf';
  }
}

/// Due days from [from] to [today] that count "so far": every past due day
/// that was not paused, and today once kept.
List<DateTime> _countedDays(
  HabitInput habit,
  String member,
  DateTime from,
  DateTime today,
  HabitKeeps keeps,
) {
  final t = civilDate(today);
  var d = from.isBefore(habit.startedOn) ? habit.startedOn : from;
  final out = <DateTime>[];
  for (; !d.isAfter(t); d = addDays(d, 1)) {
    if (!habit.isDueOn(d) || isPausedOn(habit, member, d, keeps)) continue;
    if (d == t && !keeps.kept(habit.id, member, d)) continue;
    out.add(d);
  }
  return out;
}

/// Kept this month so far ("Kept in October 21 of 21") for a day habit.
KeptCount keptThisMonth({
  required HabitInput habit,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  final t = civilDate(today);
  final days = _countedDays(
    habit,
    member,
    DateTime.utc(t.year, t.month),
    t,
    keeps,
  );
  return KeptCount(
    days.where((d) => keeps.kept(habit.id, member, d)).length,
    days.length,
  );
}

/// Days this month you both kept it ("With Ancy 18 of 21 days together"),
/// out of the same days as [keptThisMonth].
KeptCount keptTogetherThisMonth({
  required HabitInput habit,
  required String member,
  required String partner,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  final t = civilDate(today);
  final days = _countedDays(
    habit,
    member,
    DateTime.utc(t.year, t.month),
    t,
    keeps,
  );
  return KeptCount(
    days
        .where(
          (d) =>
              keeps.kept(habit.id, member, d) &&
              keeps.kept(habit.id, partner, d),
        )
        .length,
    days.length,
  );
}

/// "Till it sticks": days kept towards [kHabitSticksDays].
@immutable
class HabitSticks {
  final int kept;
  const HabitSticks(this.kept);

  int get target => kHabitSticksDays;
  int get counted => math.min(kept, kHabitSticksDays);

  /// "7 days to go".
  int get toGo => math.max(0, kHabitSticksDays - kept);
  bool get hasStuck => kept >= kHabitSticksDays;
}

/// The 66-day count for a day habit; null for week habits.
HabitSticks? habitSticks({
  required HabitInput habit,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  if (!habit.isDayHabit) return null;
  final t = civilDate(today);
  final kept = keeps
      .dates(habit.id, member)
      .where((d) => !d.isAfter(t) && habit.isDueOn(d))
      .length;
  return HabitSticks(kept);
}

/// Whether "Habit sticks" shows today: kept today made it exactly 66.
bool habitSticksToday({
  required HabitInput habit,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  final s = habitSticks(
    habit: habit,
    member: member,
    today: today,
    keeps: keeps,
  );
  return s != null &&
      s.kept == kHabitSticksDays &&
      keeps.kept(habit.id, member, civilDate(today));
}

/// Sessions of a week habit in [today]'s month ("8 sessions").
int sessionsThisMonth({
  required HabitInput habit,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  final t = civilDate(today);
  return keeps
      .dates(habit.id, member)
      .where(
        (d) =>
            d.year == t.year &&
            d.month == t.month &&
            !d.isAfter(t) &&
            habit.isActiveOn(d),
      )
      .length;
}

/// Sessions in the last [weeks] weeks including this one ("27 sessions in all").
int sessionsInLastWeeks({
  required HabitInput habit,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
  int weeks = 10,
}) {
  final t = civilDate(today);
  final from = addDays(weekStartOf(t), -7 * (weeks - 1));
  return keeps
      .dates(habit.id, member)
      .where((d) => !d.isBefore(from) && !d.isAfter(t) && habit.isActiveOn(d))
      .length;
}

/// Sessions still needed this week ("1 more by Sun"); 0 once met.
int sessionsLeftThisWeek({
  required HabitInput habit,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  final t = civilDate(today);
  final done = sessionsInWeek(habit, member, weekStartOf(t), t, keeps);
  return math.max(0, habit.timesAWeek - done);
}

/// This week's seven dots, Monday to Sunday. For a week habit a dot is kept
/// or not ([HabitDayStatus.notDue] when not kept on a past day).
List<HabitDayStatus> weekDots({
  required HabitInput habit,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
  RestDays rest = RestDays.none,
}) {
  final t = civilDate(today);
  final monday = weekStartOf(t);
  return <HabitDayStatus>[
    for (var i = 0; i < 7; i++)
      if (habit.isDayHabit)
        habitDayStatus(
          habit: habit,
          member: member,
          day: addDays(monday, i),
          today: t,
          keeps: keeps,
          rest: rest,
        )
      else
        _weekHabitDot(habit, member, addDays(monday, i), t, keeps),
  ];
}

HabitDayStatus _weekHabitDot(
  HabitInput habit,
  String member,
  DateTime d,
  DateTime t,
  HabitKeeps keeps,
) {
  if (d.isAfter(t)) return HabitDayStatus.future;
  if (!habit.isActiveOn(d)) return HabitDayStatus.notDue;
  if (keeps.kept(habit.id, member, d)) return HabitDayStatus.kept;
  if (d == t) return HabitDayStatus.pending;
  return HabitDayStatus.notDue;
}

/// "3 of 3 so far" for this week's dots of a day habit.
KeptCount keptThisWeek({
  required HabitInput habit,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  final t = civilDate(today);
  final days = _countedDays(habit, member, weekStartOf(t), t, keeps);
  return KeptCount(
    days.where((d) => keeps.kept(habit.id, member, d)).length,
    days.length,
  );
}

// ---------------------------------------------------------------------------
// Every habit kept
// ---------------------------------------------------------------------------

/// A day for one person across all their day habits.
enum HabitDayLevel { none, some, most, all, rest, noHabits, future }

/// How much of [member]'s due day habits were kept on [day].
/// Most is at least half; some is less than half but more than none.
HabitDayLevel habitDayLevel({
  required List<HabitInput> habits,
  required String member,
  required DateTime day,
  required DateTime today,
  required HabitKeeps keeps,
  RestDays rest = RestDays.none,
}) {
  final d = civilDate(day);
  final t = civilDate(today);
  if (d.isAfter(t)) return HabitDayLevel.future;
  var due = 0;
  var kept = 0;
  for (final h in habits) {
    if (!h.isFor(member) || !h.isDueOn(d)) continue;
    if (isPausedOn(h, member, d, keeps)) continue;
    due++;
    if (keeps.kept(h.id, member, d)) kept++;
  }
  if (due == 0) return HabitDayLevel.noHabits;
  if (kept == due) return HabitDayLevel.all;
  if (d != t && rest.contains(d)) return HabitDayLevel.rest;
  if (kept == 0) return HabitDayLevel.none;
  return kept * 2 >= due ? HabitDayLevel.most : HabitDayLevel.some;
}

/// The share of [member]'s habits done on [day], 0 to 1, for the month's
/// tint (entry 73): due day habits, plus a weekly-target habit only on a day
/// it was done. Null for a day ahead or a day with nothing due.
double? habitDayShare({
  required List<HabitInput> habits,
  required String member,
  required DateTime day,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  final d = civilDate(day);
  if (d.isAfter(civilDate(today))) return null;
  var due = 0;
  var kept = 0;
  for (final h in habits) {
    if (!h.isFor(member)) continue;
    if (h.isDayHabit) {
      if (!h.isDueOn(d) || isPausedOn(h, member, d, keeps)) continue;
      due++;
      if (keeps.kept(h.id, member, d)) kept++;
    } else if (h.isActiveOn(d) && keeps.kept(h.id, member, d)) {
      due++;
      kept++;
    }
  }
  return due == 0 ? null : kept / due;
}

/// The month tint's opacity: 0.85 times the day's share (entry 73).
double habitShareOpacity(double share) => 0.85 * share.clamp(0.0, 1.0);

/// The month grid for [year] and [month], day 1 first.
List<HabitDayLevel> monthGrid({
  required List<HabitInput> habits,
  required String member,
  required int year,
  required int month,
  required DateTime today,
  required HabitKeeps keeps,
  RestDays rest = RestDays.none,
}) => <HabitDayLevel>[
  for (var day = 1; day <= daysInMonth(year, month); day++)
    habitDayLevel(
      habits: habits,
      member: member,
      day: DateTime.utc(year, month, day),
      today: today,
      keeps: keeps,
      rest: rest,
    ),
];

/// "17 days in a row, every habit kept": days on which every due day habit
/// was kept (or a rest day covered it). Days with nothing due are skipped;
/// today counts once everything due is kept.
HabitStreak everyHabitStreak({
  required List<HabitInput> habits,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
  RestDays rest = RestDays.none,
}) {
  final mine = habits.where((h) => h.isDayHabit && h.isFor(member)).toList();
  if (mine.isEmpty) return const HabitStreak(current: 0, best: 0);
  final t = civilDate(today);
  var d = mine.map((h) => h.startedOn).reduce((a, b) => a.isBefore(b) ? a : b);
  var best = 0;
  var run = 0;
  DateTime? runStart;
  for (; !d.isAfter(t); d = addDays(d, 1)) {
    final level = habitDayLevel(
      habits: mine,
      member: member,
      day: d,
      today: t,
      keeps: keeps,
      rest: rest,
    );
    final counts = level == HabitDayLevel.all || level == HabitDayLevel.rest;
    final breaks = !counts && level != HabitDayLevel.noHabits && d != t;
    if (counts) {
      runStart ??= d;
      run++;
    } else if (breaks) {
      run = 0;
      runStart = null;
    }
    best = math.max(best, run);
  }
  return HabitStreak(
    current: run,
    since: run > 0 ? runStart : null,
    best: best,
  );
}

/// Day habits still to keep today, by time (untimed last).
List<HabitInput> habitsLeftToday({
  required List<HabitInput> habits,
  required String member,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  final t = civilDate(today);
  final left =
      habits
          .where(
            (h) =>
                h.isFor(member) &&
                h.isDueOn(t) &&
                !isPausedOn(h, member, t, keeps) &&
                !keeps.kept(h.id, member, t),
          )
          .toList()
        ..sort((a, b) {
          final c = (a.whenMinutes ?? 1 << 20).compareTo(
            b.whenMinutes ?? 1 << 20,
          );
          return c != 0 ? c : a.name.compareTo(b.name);
        });
  return left;
}

/// `1 left: Read before bed at 10 PM keeps it going.` when exactly one is
/// left; null otherwise. Without a time: `1 left: Read before bed keeps it
/// going.` (no frame; flagged in the V3.7b report).
String? oneLeftLine(List<HabitInput> left) {
  if (left.length != 1) return null;
  final h = left.single;
  final at = h.whenMinutes == null ? '' : ' at ${formatClock(h.whenMinutes!)}';
  return '1 left: ${h.name}$at keeps it going.';
}
