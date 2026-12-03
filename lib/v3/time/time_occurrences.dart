import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable;

import '../../sync/db/app_database.dart';

/// Pure expansion of plans and routines into occurrences (`V3.7b` item 1).
///
/// No database calls: providers read rows and pass [PlanInput] and
/// [RoutineInput] values in. Dates are civil dates held as UTC midnights
/// ([civilDate]); times inside a day are wall-clock minutes from that
/// midnight. An injected [CoveTimeZone] turns stored instants into wall time,
/// so daylight-saving changes are testable on any machine.

const int kMinutesPerDay = 1440;

/// Owner value for a plan or routine that is for both of you.
const String kOwnerBoth = 'both';

// ---------------------------------------------------------------------------
// Civil dates
// ---------------------------------------------------------------------------

/// The civil date of [d] (its own year, month and day) as a UTC midnight.
DateTime civilDate(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// [day] moved by [days] civil days (no daylight-saving drift).
DateTime addDays(DateTime day, int days) =>
    DateTime.utc(day.year, day.month, day.day + days);

/// Whole civil days from [a] to [b].
int daysBetween(DateTime a, DateTime b) =>
    civilDate(b).difference(civilDate(a)).inDays;

/// Days in [month] of [year] (28 to 31).
int daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

/// Monday of the week holding [day].
DateTime weekStartOf(DateTime day) => addDays(civilDate(day), 1 - day.weekday);

/// `yyyy-MM-dd` for [d].
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Parses `yyyy-MM-dd` (or a longer ISO string) into a civil date.
DateTime? parseIsoDate(String? s) {
  if (s == null || s.length < 10) return null;
  final parsed = DateTime.tryParse(s.substring(0, 10));
  return parsed == null ? null : civilDate(parsed);
}

// ---------------------------------------------------------------------------
// Time zone
// ---------------------------------------------------------------------------

/// The zone that turns instants into wall-clock time. Injected so tests can
/// use a zone with daylight saving.
abstract class CoveTimeZone {
  const CoveTimeZone();

  /// A zone with one fixed offset from UTC.
  const factory CoveTimeZone.fixed(Duration offset) = _FixedZone;

  /// The phone's own zone.
  static const CoveTimeZone device = _DeviceZone();

  /// Offset from UTC in force at [instant].
  Duration offsetAt(DateTime instant);

  /// Wall-clock time of [instant], as a UTC-flagged value with the wall fields.
  DateTime toWall(DateTime instant) {
    final utc = instant.toUtc();
    return utc.add(offsetAt(utc));
  }

  /// The instant for wall time [wall] (its fields are read as wall time).
  ///
  /// A wall time inside a spring-forward gap resolves to the moment after the
  /// gap (02:30 becomes 03:30). A repeated wall time in a fall-back hour
  /// resolves to its second occurrence.
  DateTime toInstant(DateTime wall) {
    final naive = DateTime.utc(
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
      wall.second,
    );
    var guess = naive.subtract(offsetAt(naive));
    guess = naive.subtract(offsetAt(guess));
    return guess;
  }
}

class _FixedZone extends CoveTimeZone {
  final Duration offset;
  const _FixedZone(this.offset);
  @override
  Duration offsetAt(DateTime instant) => offset;
}

class _DeviceZone extends CoveTimeZone {
  const _DeviceZone();
  @override
  Duration offsetAt(DateTime instant) => instant.toLocal().timeZoneOffset;
}

// ---------------------------------------------------------------------------
// Inputs
// ---------------------------------------------------------------------------

/// How a plan repeats. Weekdays and custom days are [weekly] with [PlanInput.days].
enum PlanRepeat { once, daily, weekly, everyTwoWeeks, monthly, yearly }

/// A plan, as plain values.
@immutable
class PlanInput {
  final String id;
  final String title;

  /// Stored instants of the first occurrence.
  final DateTime start;
  final DateTime end;

  /// [kOwnerBoth] or a member id.
  final String owner;
  final bool isAllDay;
  final bool isBigDay;
  final PlanRepeat repeat;

  /// Weekdays (1 Mon to 7 Sun) for [PlanRepeat.weekly]; empty means the
  /// weekday of [start].
  final List<int> days;

  const PlanInput({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.owner = kOwnerBoth,
    this.isAllDay = false,
    this.isBigDay = false,
    this.repeat = PlanRepeat.once,
    this.days = const <int>[],
  });

  factory PlanInput.fromRow(LocalCalendarEvent e) => PlanInput(
    id: e.id,
    title: e.title,
    start: e.startTime,
    end: e.endTime,
    owner: _ownerOf(e.owner),
    isAllDay: e.isAllDay,
    isBigDay: e.isBigDay ?? false,
    repeat: planRepeatOf(e.recurrence),
    days: parseWeekdays(e.daysJson),
  );
}

/// Maps the stored `recurrence` to a [PlanRepeat]. Unknown values repeat
/// weekly, as the v2 calendar does.
PlanRepeat planRepeatOf(String? recurrence) {
  final r = recurrence?.toLowerCase().trim();
  if (r == null || r.isEmpty || r == 'none' || r == 'once') {
    return PlanRepeat.once;
  }
  switch (r) {
    case 'daily':
      return PlanRepeat.daily;
    case 'biweekly':
    case 'bi-weekly':
      return PlanRepeat.everyTwoWeeks;
    case 'monthly':
      return PlanRepeat.monthly;
    case 'yearly':
    case 'annual':
      return PlanRepeat.yearly;
    default:
      return PlanRepeat.weekly;
  }
}

/// How often a routine runs.
enum RoutineFrequency { daily, days, weekly, monthly }

/// A routine job, as plain values. Times are wall-clock minutes; an end
/// before the start crosses midnight.
@immutable
class RoutineInput {
  final String id;
  final String title;
  final int startMinute;
  final int endMinute;

  /// [kOwnerBoth] (Together) or a member id.
  final String owner;
  final RoutineFrequency frequency;

  /// Weekdays (1 Mon to 7 Sun) for [RoutineFrequency.days] and
  /// [RoutineFrequency.weekly].
  final List<int> days;

  /// Day of the month (1 to 31) for [RoutineFrequency.monthly].
  final int? dayOfMonth;
  final bool showOnCalendar;
  final bool isActive;

  /// `yyyy-MM-dd` dates skipped ("Skip tonight").
  final Set<String> skippedDates;

  /// `yyyy-MM-dd` to the member who owns it that day only ("Just tonight").
  final Map<String, String> ownerOverrides;

  const RoutineInput({
    required this.id,
    required this.title,
    required this.startMinute,
    required this.endMinute,
    this.owner = kOwnerBoth,
    this.frequency = RoutineFrequency.daily,
    this.days = const <int>[],
    this.dayOfMonth,
    this.showOnCalendar = true,
    this.isActive = true,
    this.skippedDates = const <String>{},
    this.ownerOverrides = const <String, String>{},
  });

  /// Builds one routine from its rows. [parent] gives the weekdays; a missing
  /// v20 frequency is read from them (7 days daily, 1 weekly, else days).
  factory RoutineInput.fromRows(
    LocalRoutineEvent ev, {
    LocalRoutine? parent,
    Iterable<LocalRoutineSkip> skips = const <LocalRoutineSkip>[],
    Iterable<LocalRoutineOwnerOverride> overrides =
        const <LocalRoutineOwnerOverride>[],
  }) {
    final days = parseWeekdays(parent?.daysJson);
    return RoutineInput(
      id: ev.id,
      title: ev.title,
      startMinute: ev.startMinutes,
      endMinute: ev.endMinutes,
      owner: _ownerOf(ev.owner),
      frequency: routineFrequencyOf(ev.frequency, days),
      days: days,
      dayOfMonth: ev.dayOfMonth,
      showOnCalendar: ev.showOnCalendar ?? true,
      isActive: ev.isActive ?? true,
      skippedDates: {
        for (final s in skips)
          if (s.routineEventId == ev.id) s.date,
      },
      ownerOverrides: {
        for (final o in overrides)
          if (o.routineEventId == ev.id) o.date: o.memberId,
      },
    );
  }
}

/// Maps a stored frequency; null falls back to the weekdays.
RoutineFrequency routineFrequencyOf(String? frequency, List<int> days) {
  switch (frequency) {
    case 'daily':
      return RoutineFrequency.daily;
    case 'days':
      return RoutineFrequency.days;
    case 'weekly':
      return RoutineFrequency.weekly;
    case 'monthly':
      return RoutineFrequency.monthly;
  }
  if (days.length == 7) return RoutineFrequency.daily;
  if (days.length == 1) return RoutineFrequency.weekly;
  return RoutineFrequency.days;
}

/// Reads a JSON list of weekdays (1 to 7); anything unreadable is empty.
List<int> parseWeekdays(String? json) {
  if (json == null || json.trim().isEmpty) return const <int>[];
  try {
    final decoded = jsonDecode(json);
    if (decoded is! List) return const <int>[];
    final days = <int>{
      for (final d in decoded)
        if (int.tryParse(d.toString()) case final int n when n >= 1 && n <= 7)
          n,
    }.toList()..sort();
    return days;
  } catch (_) {
    return const <int>[];
  }
}

String _ownerOf(String? owner) =>
    owner == null || owner.isEmpty ? kOwnerBoth : owner;

// ---------------------------------------------------------------------------
// Occurrences
// ---------------------------------------------------------------------------

enum TimeSourceKind { plan, routine }

/// One plan or routine on one day.
@immutable
class TimeOccurrence {
  final TimeSourceKind kind;
  final String sourceId;
  final String title;

  /// Civil date the occurrence starts on.
  final DateTime day;

  /// Wall minutes from [day]'s midnight. [endMinute] passes 1440 when the
  /// occurrence crosses midnight.
  final int startMinute;
  final int endMinute;

  /// [kOwnerBoth] or a member id (after any "Just tonight" override).
  final String owner;
  final bool isAllDay;
  final bool isBigDay;

  const TimeOccurrence({
    required this.kind,
    required this.sourceId,
    required this.title,
    required this.day,
    required this.startMinute,
    required this.endMinute,
    required this.owner,
    this.isAllDay = false,
    this.isBigDay = false,
  });

  bool get isPlan => kind == TimeSourceKind.plan;
  bool get isRoutine => kind == TimeSourceKind.routine;

  /// Wall-clock length in minutes.
  int get lengthMinutes => endMinute - startMinute;

  /// Whether [member] is in it (a plan or routine for both includes everyone).
  bool involves(String member) => owner == kOwnerBoth || owner == member;

  /// Whether it involves any of [members]; null means everyone.
  bool involvesAny(Set<String>? members) =>
      members == null || owner == kOwnerBoth || members.contains(owner);

  /// Minutes relative to [otherDay]'s midnight (negative before it).
  int startOn(DateTime otherDay) =>
      daysBetween(otherDay, day) * kMinutesPerDay + startMinute;
  int endOn(DateTime otherDay) =>
      daysBetween(otherDay, day) * kMinutesPerDay + endMinute;

  /// The part of it inside [otherDay], clipped to `0..1440`, or null.
  (int, int)? spanOn(DateTime otherDay) {
    final s = startOn(otherDay).clamp(0, kMinutesPerDay);
    final e = endOn(otherDay).clamp(0, kMinutesPerDay);
    return e > s ? (s, e) : null;
  }

  @override
  bool operator ==(Object other) =>
      other is TimeOccurrence &&
      other.kind == kind &&
      other.sourceId == sourceId &&
      other.day == day &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute &&
      other.owner == owner;

  @override
  int get hashCode =>
      Object.hash(kind, sourceId, day, startMinute, endMinute, owner);

  @override
  String toString() =>
      'TimeOccurrence($title ${isoDate(day)} $startMinute-$endMinute $owner)';
}

/// Whether [plan] has an occurrence starting on civil [day].
bool planOccursOn(PlanInput plan, DateTime day, CoveTimeZone zone) {
  final first = civilDate(zone.toWall(plan.start));
  final d = civilDate(day);
  if (d.isBefore(first)) return false;
  switch (plan.repeat) {
    case PlanRepeat.once:
      return d == first;
    case PlanRepeat.daily:
      return true;
    case PlanRepeat.weekly:
      final days = plan.days.isEmpty ? <int>[first.weekday] : plan.days;
      return days.contains(d.weekday);
    case PlanRepeat.everyTwoWeeks:
      return daysBetween(first, d) % 14 == 0;
    case PlanRepeat.monthly:
      return d.day == _clampDay(first.day, d.year, d.month);
    case PlanRepeat.yearly:
      // A 29 Feb big day shows on 28 Feb in a year without one.
      return d.month == first.month &&
          d.day == _clampDay(first.day, d.year, d.month);
  }
}

/// Whether [routine] runs on civil [day] (ignoring skips).
///
/// A monthly routine "on the 31st" (or 29th, 30th) runs on the last day of a
/// shorter month: 30 Apr, 28 Feb, 29 Feb in a leap year.
bool routineRunsOn(RoutineInput routine, DateTime day) {
  if (!routine.isActive) return false;
  switch (routine.frequency) {
    case RoutineFrequency.daily:
      return true;
    case RoutineFrequency.days:
    case RoutineFrequency.weekly:
      return routine.days.contains(day.weekday);
    case RoutineFrequency.monthly:
      final dom = routine.dayOfMonth;
      if (dom == null) return false;
      return day.day == _clampDay(dom, day.year, day.month);
  }
}

int _clampDay(int day, int year, int month) {
  final last = daysInMonth(year, month);
  return day > last ? last : day;
}

TimeOccurrence? _planOn(PlanInput plan, DateTime day, CoveTimeZone zone) {
  if (!planOccursOn(plan, day, zone)) return null;
  final wallStart = zone.toWall(plan.start);
  final wallEnd = zone.toWall(plan.end);
  if (plan.isAllDay) {
    var spanDays = daysBetween(wallStart, wallEnd);
    final endsAtMidnight =
        wallEnd.hour == 0 && wallEnd.minute == 0 && wallEnd.second == 0;
    if (!endsAtMidnight) spanDays += 1;
    if (spanDays < 1) spanDays = 1;
    return TimeOccurrence(
      kind: TimeSourceKind.plan,
      sourceId: plan.id,
      title: plan.title,
      day: day,
      startMinute: 0,
      endMinute: spanDays * kMinutesPerDay,
      owner: plan.owner,
      isAllDay: true,
      isBigDay: plan.isBigDay,
    );
  }
  // Keep the wall start time each day; keep the elapsed length, so a plan
  // across a daylight-saving change ends at the right wall time.
  final elapsed = plan.end.difference(plan.start);
  final startInstant = zone.toInstant(
    DateTime.utc(
      day.year,
      day.month,
      day.day,
      wallStart.hour,
      wallStart.minute,
    ),
  );
  final endInstant = startInstant.add(elapsed);
  final s = zone.toWall(startInstant).difference(day).inMinutes;
  final endSeconds = zone.toWall(endInstant).difference(day).inSeconds;
  final e = (endSeconds + 59) ~/ 60;
  if (e <= s) return null;
  return TimeOccurrence(
    kind: TimeSourceKind.plan,
    sourceId: plan.id,
    title: plan.title,
    day: day,
    startMinute: s,
    endMinute: e,
    owner: plan.owner,
    isBigDay: plan.isBigDay,
  );
}

TimeOccurrence? _routineOn(RoutineInput r, DateTime day) {
  if (!r.showOnCalendar || !routineRunsOn(r, day)) return null;
  final key = isoDate(day);
  if (r.skippedDates.contains(key)) return null;
  final s = r.startMinute.clamp(0, kMinutesPerDay);
  var e = r.endMinute.clamp(0, kMinutesPerDay);
  if (e < s) e += kMinutesPerDay; // crosses midnight
  if (e == s) return null;
  return TimeOccurrence(
    kind: TimeSourceKind.routine,
    sourceId: r.id,
    title: r.title,
    day: day,
    startMinute: s,
    endMinute: e,
    owner: r.ownerOverrides[key] ?? r.owner,
  );
}

/// Every occurrence that overlaps the civil days `[from, toExclusive)`,
/// including ones that started earlier and run into it (a plan crossing
/// midnight, a long all-day plan), for [members] (null means both of you).
/// Sorted by start.
List<TimeOccurrence> occurrencesBetween({
  required DateTime from,
  required DateTime toExclusive,
  List<PlanInput> plans = const <PlanInput>[],
  List<RoutineInput> routines = const <RoutineInput>[],
  Set<String>? members,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  final start = civilDate(from);
  final end = civilDate(toExclusive);
  if (!end.isAfter(start)) return const <TimeOccurrence>[];
  // Look back far enough for long all-day plans to reach in.
  var lookBack = 1;
  for (final p in plans) {
    if (p.isAllDay) {
      final span = daysBetween(zone.toWall(p.start), zone.toWall(p.end)) + 1;
      if (span > lookBack) lookBack = span;
    }
  }
  final out = <TimeOccurrence>[];
  final rangeEndMinute = daysBetween(start, end) * kMinutesPerDay;
  for (var d = addDays(start, -lookBack); d.isBefore(end); d = addDays(d, 1)) {
    for (final p in plans) {
      final o = _planOn(p, d, zone);
      if (o != null) out.add(o);
    }
    for (final r in routines) {
      final o = _routineOn(r, d);
      if (o != null) out.add(o);
    }
  }
  out.retainWhere(
    (o) =>
        o.involvesAny(members) &&
        o.endOn(start) > 0 &&
        o.startOn(start) < rangeEndMinute,
  );
  out.sort((a, b) {
    final c = a.startOn(start).compareTo(b.startOn(start));
    return c != 0 ? c : a.title.compareTo(b.title);
  });
  return out;
}

/// Occurrences touching civil [day].
List<TimeOccurrence> occurrencesForDay({
  required DateTime day,
  List<PlanInput> plans = const <PlanInput>[],
  List<RoutineInput> routines = const <RoutineInput>[],
  Set<String>? members,
  CoveTimeZone zone = CoveTimeZone.device,
}) => occurrencesBetween(
  from: day,
  toExclusive: addDays(civilDate(day), 1),
  plans: plans,
  routines: routines,
  members: members,
  zone: zone,
);

/// Occurrences in the Monday-to-Sunday week holding [day].
List<TimeOccurrence> occurrencesForWeek({
  required DateTime day,
  List<PlanInput> plans = const <PlanInput>[],
  List<RoutineInput> routines = const <RoutineInput>[],
  Set<String>? members,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  final monday = weekStartOf(day);
  return occurrencesBetween(
    from: monday,
    toExclusive: addDays(monday, 7),
    plans: plans,
    routines: routines,
    members: members,
    zone: zone,
  );
}

/// Occurrences in [month] of [year] (28 to 31 days).
List<TimeOccurrence> occurrencesForMonth({
  required int year,
  required int month,
  List<PlanInput> plans = const <PlanInput>[],
  List<RoutineInput> routines = const <RoutineInput>[],
  Set<String>? members,
  CoveTimeZone zone = CoveTimeZone.device,
}) => occurrencesBetween(
  from: DateTime.utc(year, month),
  toExclusive: DateTime.utc(year, month + 1),
  plans: plans,
  routines: routines,
  members: members,
  zone: zone,
);
