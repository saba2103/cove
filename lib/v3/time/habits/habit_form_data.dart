import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable, setEquals;

import '../../../sync/db/app_database.dart';
import '../habit_maths.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_data.dart' show TimePayloadKeys;
import 'habits_data.dart';

// Add habit and Edit habit (`V3.7l`, Figma 486:32722, 486:32808, 486:32884)
// as plain values: the choices, the lines under them and what is stored.

/// The HOW OFTEN chips.
enum HabitOften {
  everyDay('Every day'),
  weekdays('Weekdays'),
  weekends('Weekends'),
  timesAWeek('Times a week'),
  custom('Custom');

  final String label;
  const HabitOften(this.label);

  /// The day circles a chip turns on (Custom starts on Mon, Wed and Fri, as
  /// the prototype's `hbset`).
  List<int> get presetDays => switch (this) {
    HabitOften.everyDay => const [1, 2, 3, 4, 5, 6, 7],
    HabitOften.weekdays => const [1, 2, 3, 4, 5],
    HabitOften.weekends => const [6, 7],
    HabitOften.custom => const [1, 3, 5],
    HabitOften.timesAWeek => const [],
  };
}

/// The stepper's limits.
const int kHabitTimesMin = 1;
const int kHabitTimesMax = 7;

/// The reminder choices, in minutes before (null is Off, 0 is at the time).
const List<int?> kHabitReminderChoices = [null, 0, 10, 15, 30, 60];

/// A time a When group starts at when a time is first set.
int habitDefaultMinutes(HabitWhen w) => switch (w) {
  HabitWhen.morning => 7 * 60,
  HabitWhen.evening => 19 * 60,
  HabitWhen.night => 22 * 60,
  HabitWhen.anytime => 9 * 60,
};

const List<String> _weekdayShort = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// `Mon, Wed and Fri`.
String weekdayList(Iterable<int> days) {
  final names = [for (final d in days.toList()..sort()) _weekdayShort[d - 1]];
  if (names.isEmpty) return '';
  if (names.length == 1) return names.single;
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
}

/// What the form holds.
@immutable
class HabitFormDraft {
  final String name;
  final HabitOften often;

  /// Weekdays (1 Mon to 7 Sun) for the day choices.
  final List<int> days;

  /// The weekly target for Times a week.
  final int times;
  final HabitWhen when;
  final int? whenMinutes;

  /// Minutes before; 0 at the time; null is Off.
  final int? reminderMinutes;
  final bool withBoth;

  /// The first day it counts; null takes the default ([habitStartOn]).
  final DateTime? startOn;

  const HabitFormDraft({
    this.name = '',
    this.often = HabitOften.weekdays,
    this.days = const [1, 2, 3, 4, 5],
    this.times = 3,
    this.when = HabitWhen.morning,
    this.whenMinutes = 7 * 60,
    this.reminderMinutes = 0,
    this.withBoth = false,
    this.startOn,
  });

  HabitFormDraft copyWith({
    String? name,
    HabitOften? often,
    List<int>? days,
    int? times,
    HabitWhen? when,
    ({int? minutes})? whenMinutes,
    ({int? minutes})? reminder,
    bool? withBoth,
  }) => HabitFormDraft(
    name: name ?? this.name,
    often: often ?? this.often,
    days: days ?? this.days,
    times: times ?? this.times,
    when: when ?? this.when,
    whenMinutes: whenMinutes == null ? this.whenMinutes : whenMinutes.minutes,
    reminderMinutes: reminder == null ? reminderMinutes : reminder.minutes,
    withBoth: withBoth ?? this.withBoth,
    startOn: startOn,
  );

  /// The draft of a stored habit.
  factory HabitFormDraft.of(LocalHabit row) {
    final h = HabitInput.fromRow(row);
    final days = (h?.days.toList() ?? <int>[1, 2, 3, 4, 5, 6, 7])..sort();
    HabitOften often;
    if (h != null && !h.isDayHabit) {
      often = HabitOften.timesAWeek;
    } else if (days.length == 7) {
      often = HabitOften.everyDay;
    } else if (setEquals(days.toSet(), {1, 2, 3, 4, 5})) {
      often = HabitOften.weekdays;
    } else if (setEquals(days.toSet(), {6, 7})) {
      often = HabitOften.weekends;
    } else {
      often = HabitOften.custom;
    }
    final at = h?.whenMinutes;
    return HabitFormDraft(
      name: row.name,
      often: often,
      days: often == HabitOften.timesAWeek ? const [1, 2, 3, 4, 5] : days,
      times: h != null && !h.isDayHabit
          ? h.timesAWeek.clamp(kHabitTimesMin, kHabitTimesMax)
          : 3,
      when: habitWhenOf(row),
      whenMinutes: at,
      reminderMinutes: at == null ? null : row.reminderMinutes,
      withBoth: row.withBoth ?? false,
    );
  }

  bool get isWeek => often == HabitOften.timesAWeek;

  /// A tapped chip: its days, and for an untouched When the frames' defaults
  /// (Morning, 7:00 AM, at the time for days; Evening, any time, Off for
  /// Times a week).
  HabitFormDraft withOften(HabitOften o, {required bool whenTouched}) {
    var d = HabitFormDraft(
      name: name,
      often: o,
      days: o == HabitOften.timesAWeek ? days : o.presetDays,
      times: times,
      when: when,
      whenMinutes: whenMinutes,
      reminderMinutes: reminderMinutes,
      withBoth: withBoth,
      startOn: startOn,
    );
    if (!whenTouched) {
      d = o == HabitOften.timesAWeek
          ? d.copyWith(
              when: HabitWhen.evening,
              whenMinutes: (minutes: null),
              reminder: (minutes: null),
            )
          : d.copyWith(
              when: HabitWhen.morning,
              whenMinutes: (minutes: 7 * 60),
              reminder: (minutes: 0),
            );
    }
    return d;
  }

  /// A tapped day circle: all seven is Every day, anything else Custom (the
  /// prototype's `hbday`).
  HabitFormDraft toggleDay(int day) {
    final on = {...days};
    on.contains(day) ? on.remove(day) : on.add(day);
    final sorted = on.toList()..sort();
    return HabitFormDraft(
      name: name,
      often: sorted.length == 7 ? HabitOften.everyDay : HabitOften.custom,
      days: sorted,
      times: times,
      when: when,
      whenMinutes: whenMinutes,
      reminderMinutes: reminderMinutes,
      withBoth: withBoth,
      startOn: startOn,
    );
  }

  /// The stepper, held to 1 to 7.
  HabitFormDraft step(int by) =>
      copyWith(times: (times + by).clamp(kHabitTimesMin, kHabitTimesMax));

  HabitFormDraft startingOn(DateTime? day) => HabitFormDraft(
    name: name,
    often: often,
    days: days,
    times: times,
    when: when,
    whenMinutes: whenMinutes,
    reminderMinutes: reminderMinutes,
    withBoth: withBoth,
    startOn: day,
  );

  /// Custom with no day picked cannot be saved.
  bool get hasDays => isWeek || days.isNotEmpty;

  String get cadence => switch (often) {
    HabitOften.everyDay => 'daily',
    HabitOften.timesAWeek => 'times_a_week',
    _ => 'custom:${days.join(',')}',
  };

  int get target => switch (often) {
    HabitOften.everyDay => 7,
    HabitOften.timesAWeek => times,
    _ => days.length,
  };

  String? get customDaysJson =>
      (often == HabitOften.everyDay || isWeek) ? null : jsonEncode(days);

  /// The `habit_*` fields (v2 and v20) this draft writes.
  Map<String, dynamic> payload() => {
    'name': name.trim(),
    'title': name.trim(),
    'cadence': cadence,
    'target_days_per_week': target,
    'is_private': false,
    TimePayloadKeys.whenKind: when.name,
    TimePayloadKeys.whenMinutes: whenMinutes,
    TimePayloadKeys.habitReminderMinutes: whenMinutes == null
        ? null
        : reminderMinutes,
    TimePayloadKeys.withBoth: withBoth,
    TimePayloadKeys.customDaysJson: customDaysJson,
  };

  @override
  bool operator ==(Object other) =>
      other is HabitFormDraft &&
      other.name == name &&
      other.often == often &&
      _listEq(other.days, days) &&
      other.times == times &&
      other.when == when &&
      other.whenMinutes == whenMinutes &&
      other.reminderMinutes == reminderMinutes &&
      other.withBoth == withBoth &&
      other.startOn == startOn;

  @override
  int get hashCode => Object.hash(
    name,
    often,
    Object.hashAll(days),
    times,
    when,
    whenMinutes,
    reminderMinutes,
    withBoth,
    startOn,
  );
}

bool _listEq(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// "Tap any day to make your own.", "Mon, Wed and Fri. Tap a day to change
/// it.", "Any 3 days count. The streak is by the week."
String habitOftenLine(HabitFormDraft d) {
  if (d.isWeek) {
    final days = d.times == 1 ? '1 day counts' : '${d.times} days count';
    return 'Any $days. The streak is by the week.';
  }
  if (d.often == HabitOften.custom) {
    final list = weekdayList(d.days);
    return list.isEmpty
        ? 'Tap a day to change it.'
        : '$list. Tap a day to change it.';
  }
  return 'Tap any day to make your own.';
}

/// The Monday after [today] ("Start the next one on Monday?").
DateTime nextMonday(DateTime today) =>
    addDays(weekStartOf(civilDate(today)), 7);

/// The first day a new habit counts: the draft's own, else tomorrow for a
/// day habit, and for Times a week this week when enough days are left for
/// its target, otherwise next Monday.
DateTime habitStartOn(HabitFormDraft d, DateTime today) {
  final t = civilDate(today);
  if (d.startOn != null) return civilDate(d.startOn!);
  if (!d.isWeek) return addDays(t, 1);
  final left = 8 - t.weekday; // today to Sunday
  return left >= d.times ? t : nextMonday(t);
}

/// "Starts Fri 23 Oct, with your morning habits." or "Starts this week. 3 to
/// go by Sun 25 Oct." Null for Custom with no day.
String? habitStartLine(HabitFormDraft d, DateTime today) {
  final t = civilDate(today);
  final start = habitStartOn(d, t);
  if (d.isWeek) {
    final sunday = addDays(weekStartOf(start), 6);
    final when = weekStartOf(start) == weekStartOf(t)
        ? 'this week'
        : formatDayMonth(start);
    return 'Starts $when. ${d.times} to go by ${formatDayMonth(sunday)}.';
  }
  if (d.days.isEmpty) return null;
  var first = start;
  while (!d.days.contains(first.weekday)) {
    first = addDays(first, 1);
  }
  final group = switch (d.when) {
    HabitWhen.anytime => '',
    final w => ', with your ${habitWhenLabel(w).toLowerCase()} habits',
  };
  return 'Starts ${formatDayMonth(first)}$group.';
}

/// The toast after Save habit: "Stretch starts tomorrow", "Gym starts this
/// week", "Stretch starts Mon 26 Oct"; "Stretch saved" after an edit.
String habitSavedToast(
  HabitFormDraft d,
  DateTime today, {
  required bool editing,
}) {
  final name = d.name.trim();
  if (editing) return '$name saved';
  final t = civilDate(today);
  final start = habitStartOn(d, t);
  if (start == addDays(t, 1)) return '$name starts tomorrow';
  if (d.isWeek && weekStartOf(start) == weekStartOf(t)) {
    return '$name starts this week';
  }
  return '$name starts ${formatDayMonth(start)}';
}

/// "With Ancy".
String habitWithLabel(V3TimePeople people) =>
    'With ${people.partnerName ?? 'your partner'}';

/// "Morning, 7:00 AM" or "Evening, any time".
String habitFormWhenLine(HabitFormDraft d) =>
    habitWhenLine(d.when, d.whenMinutes);

/// "At 7:00 AM", "Off", "10 min before".
String habitFormRemindLine(HabitFormDraft d) =>
    habitRemindLine(d.reminderMinutes, d.whenMinutes);

/// `7:00 AM`.
String habitClock(int minutes) => formatClockFull(minutes);
