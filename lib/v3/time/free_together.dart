import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;

import 'time_format.dart';
import 'time_occurrences.dart';

/// "Free together" (`V3.7b` item 2), the one rule used by Home's headline, the
/// Time page, the Day page and the Week page.
///
/// Free together is the time when none of the people asked about has a plan
/// or a routine that shows on the calendar, from now (or 06:00) to the end of
/// the day, in windows of at least [kFreeTogetherMinMinutes]. A routine owned
/// by one of you blocks that person, so it blocks "together". The day ends
/// when "Lights out" starts if you have that routine, otherwise at 23:00.
/// All-day plans (big days, birthdays) mark the day and do not block time.

/// The one minimum window length (agreed in Phase 1).
const int kFreeTogetherMinMinutes = 30;

/// Free time is counted from 06:00 ...
const int kFreeDayStartMinute = 6 * 60;

/// ... to 23:00 unless "Lights out" starts earlier.
const int kFreeDayEndMinute = 23 * 60;

/// A window's shown start is rounded up to this step.
const int kFreeStartRoundingMinutes = 5;

/// The routine whose start ends the day.
const String kLightsOutTitle = 'Lights out';

/// Half-open busy span `[startMinutes, endMinutes)` in wall minutes from a
/// day's midnight.
@immutable
class BusySpan {
  final int startMinutes;
  final int endMinutes;

  const BusySpan({required this.startMinutes, required this.endMinutes});

  @override
  bool operator ==(Object other) =>
      other is BusySpan &&
      startMinutes == other.startMinutes &&
      endMinutes == other.endMinutes;

  @override
  int get hashCode => Object.hash(startMinutes, endMinutes);
}

/// One free window.
@immutable
class FreeWindow {
  /// Civil date of the window (null when computed without one).
  final DateTime? day;
  final int rawStartMinutes;
  final int rawEndMinutes;

  /// [rawStartMinutes] rounded up to [kFreeStartRoundingMinutes].
  final int displayStartMinutes;

  /// Real minutes, which differ from wall minutes across a daylight-saving
  /// change.
  final int lengthMinutes;

  /// Where the day starts and ends, for labels ("after 7 PM", "all day").
  final int dayStartMinute;
  final int dayEndMinute;

  const FreeWindow({
    this.day,
    required this.rawStartMinutes,
    required this.rawEndMinutes,
    required this.displayStartMinutes,
    int? lengthMinutes,
    this.dayStartMinute = kFreeDayStartMinute,
    this.dayEndMinute = kFreeDayEndMinute,
  }) : lengthMinutes = lengthMinutes ?? rawEndMinutes - rawStartMinutes;

  int get durationMinutes => lengthMinutes;

  /// `7:30`, `6:00` (12-hour, no AM or PM), as the Home headline shows it.
  String get formattedStart {
    final m = displayStartMinutes % 1440;
    final h = (m ~/ 60) % 12 == 0 ? 12 : (m ~/ 60) % 12;
    return '$h:${(m % 60).toString().padLeft(2, '0')}';
  }

  /// `all day`, `after 7 PM` or `5:30 to 7:30 PM`.
  String get timeLabel {
    if (rawStartMinutes <= dayStartMinute && rawEndMinutes >= dayEndMinute) {
      return 'all day';
    }
    if (rawEndMinutes >= dayEndMinute) {
      return 'after ${formatClock(displayStartMinutes)}';
    }
    return formatClockRange(displayStartMinutes, rawEndMinutes);
  }

  /// `Fri 23 · 5:30 to 7:30 PM`.
  String get label =>
      day == null ? timeLabel : '${formatDayShort(day!)} · $timeLabel';
}

/// Free windows between [fromMinute] and [endMinute] not covered by [busy].
List<FreeWindow> freeWindowsBetween({
  required int fromMinute,
  required int endMinute,
  required List<BusySpan> busy,
  int minMinutes = kFreeTogetherMinMinutes,
  DateTime? day,
  CoveTimeZone? zone,
  int dayStartMinute = kFreeDayStartMinute,
}) {
  if (fromMinute >= endMinute) return const <FreeWindow>[];
  final clipped = <BusySpan>[
    for (final b in busy)
      if (b.endMinutes.clamp(fromMinute, endMinute) >
          b.startMinutes.clamp(fromMinute, endMinute))
        BusySpan(
          startMinutes: b.startMinutes.clamp(fromMinute, endMinute),
          endMinutes: b.endMinutes.clamp(fromMinute, endMinute),
        ),
  ]..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

  int realLength(int s, int e) {
    if (day == null || zone == null) return e - s;
    DateTime at(int m) => zone.toInstant(
      DateTime.utc(day.year, day.month, day.day).add(Duration(minutes: m)),
    );
    return at(e).difference(at(s)).inMinutes;
  }

  final windows = <FreeWindow>[];
  void gap(int s, int e) {
    final length = realLength(s, e);
    if (length < minMinutes) return;
    final rounded =
        ((s + kFreeStartRoundingMinutes - 1) ~/ kFreeStartRoundingMinutes) *
        kFreeStartRoundingMinutes;
    windows.add(
      FreeWindow(
        day: day,
        rawStartMinutes: s,
        rawEndMinutes: e,
        displayStartMinutes: rounded,
        lengthMinutes: length,
        dayStartMinute: dayStartMinute,
        dayEndMinute: endMinute,
      ),
    );
  }

  var cursor = fromMinute;
  for (final b in clipped) {
    if (b.startMinutes > cursor) gap(cursor, b.startMinutes);
    cursor = math.max(cursor, b.endMinutes);
  }
  if (cursor < endMinute) gap(cursor, endMinute);
  return windows;
}

/// The free time of one day.
@immutable
class FreeDay {
  final DateTime day;

  /// Where counting started (now, rounded up to the minute, or 06:00).
  final int fromMinute;

  /// Lights out start, or 23:00.
  final int dayEndMinute;
  final List<FreeWindow> windows;

  const FreeDay({
    required this.day,
    required this.fromMinute,
    required this.dayEndMinute,
    required this.windows,
  });

  int get totalMinutes =>
      windows.fold<int>(0, (sum, w) => sum + w.lengthMinutes);

  bool get isEmpty => windows.isEmpty;

  /// Start of the first window, or null.
  int? get firstStartMinute =>
      windows.isEmpty ? null : windows.first.displayStartMinutes;
}

/// Today and tomorrow, as the Time pages and Home show them.
@immutable
class FreeTogether {
  final FreeDay today;
  final FreeDay tomorrow;

  const FreeTogether({required this.today, required this.tomorrow});

  /// `3h 30 min free after 7 PM` for tomorrow, or null with no free time.
  String? get tomorrowLine => freeAfterLine(tomorrow);
}

/// `3h 30 min free after 7 PM` for [day], or null with no free time.
String? freeAfterLine(FreeDay day) {
  final first = day.firstStartMinute;
  if (first == null) return null;
  return '${formatDuration(day.totalMinutes)} free after ${formatClock(first)}';
}

/// Start of "Lights out" on [day] for any of [members], or null.
int? lightsOutStartOn(
  DateTime day,
  List<TimeOccurrence> occurrences, {
  Set<String>? members,
}) {
  int? best;
  for (final o in occurrences) {
    if (!o.isRoutine || !o.involvesAny(members)) continue;
    if (o.title.trim().toLowerCase() != kLightsOutTitle.toLowerCase()) {
      continue;
    }
    final s = o.startOn(day);
    if (s < 0 || s >= 1440) continue;
    if (best == null || s < best) best = s;
  }
  return best;
}

/// Busy spans on [day] from [occurrences] for [members] (null: everyone).
List<BusySpan> busySpansOn(
  DateTime day,
  List<TimeOccurrence> occurrences, {
  Set<String>? members,
}) => <BusySpan>[
  for (final o in occurrences)
    if (!o.isAllDay && o.involvesAny(members))
      if (o.spanOn(day) case (final int s, final int e))
        BusySpan(startMinutes: s, endMinutes: e),
];

/// The wall minute [now] is at, rounded up to the next whole minute.
int minuteCeilOf(DateTime wallNow) {
  final sub =
      wallNow.second > 0 || wallNow.millisecond > 0 || wallNow.microsecond > 0;
  return wallNow.hour * 60 + wallNow.minute + (sub ? 1 : 0);
}

/// Free time on civil [day] for [members] (null: both of you), counted from
/// [wallNow] when [day] is today, from 06:00 on a later day, and nothing on
/// an earlier day. [occurrences] must cover [day] (see [occurrencesForDay]).
FreeDay freeDayFor({
  required DateTime day,
  required DateTime wallNow,
  required List<TimeOccurrence> occurrences,
  Set<String>? members,
  CoveTimeZone? zone,
  int minMinutes = kFreeTogetherMinMinutes,
}) {
  final d = civilDate(day);
  final today = civilDate(wallNow);
  final end =
      lightsOutStartOn(d, occurrences, members: members) ?? kFreeDayEndMinute;
  final int from;
  if (d.isBefore(today)) {
    from = end;
  } else if (d == today) {
    from = math.max(kFreeDayStartMinute, minuteCeilOf(wallNow));
  } else {
    from = kFreeDayStartMinute;
  }
  return FreeDay(
    day: d,
    fromMinute: from,
    dayEndMinute: end,
    windows: freeWindowsBetween(
      fromMinute: from,
      endMinute: end,
      busy: busySpansOn(d, occurrences, members: members),
      minMinutes: minMinutes,
      day: d,
      zone: zone,
    ),
  );
}

/// Free together today and tomorrow, straight from plans and routines.
FreeTogether computeFreeTogether({
  required DateTime now,
  List<PlanInput> plans = const <PlanInput>[],
  List<RoutineInput> routines = const <RoutineInput>[],
  Set<String>? members,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  final wallNow = zone.toWall(now);
  final today = civilDate(wallNow);
  final occurrences = occurrencesBetween(
    from: today,
    toExclusive: addDays(today, 2),
    plans: plans,
    routines: routines,
    zone: zone,
  );
  return FreeTogether(
    today: freeDayFor(
      day: today,
      wallNow: wallNow,
      occurrences: occurrences,
      members: members,
      zone: zone,
    ),
    tomorrow: freeDayFor(
      day: addDays(today, 1),
      wallNow: wallNow,
      occurrences: occurrences,
      members: members,
      zone: zone,
    ),
  );
}

/// Free windows for each day in `[from, from + days)`.
List<FreeDay> freeDaysBetween({
  required DateTime now,
  required DateTime from,
  required int days,
  List<PlanInput> plans = const <PlanInput>[],
  List<RoutineInput> routines = const <RoutineInput>[],
  Set<String>? members,
  CoveTimeZone zone = CoveTimeZone.device,
  int minMinutes = kFreeTogetherMinMinutes,
}) {
  final wallNow = zone.toWall(now);
  final start = civilDate(from);
  final occurrences = occurrencesBetween(
    from: start,
    toExclusive: addDays(start, days),
    plans: plans,
    routines: routines,
    zone: zone,
  );
  return <FreeDay>[
    for (var i = 0; i < days; i++)
      freeDayFor(
        day: addDays(start, i),
        wallNow: wallNow,
        occurrences: occurrences,
        members: members,
        zone: zone,
        minMinutes: minMinutes,
      ),
  ];
}
