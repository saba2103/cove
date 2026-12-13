import '../../pickers/picker_maths.dart' show pickerEveningBefore;
import 'dart:convert';

import '../../../sync/db/app_database.dart';
import '../../bills/bill_sheet_helpers.dart' show formatBillOrdinal;
import '../calendar/calendar_day_data.dart' show CalendarParsed;
import '../free_together.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../../view/partner_words.dart';

// Words and maths of the plan and routine sheets (`V3.7f`).

const List<String> kWeekdayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const List<String> _weekdayShort = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];
const List<String> _weekdayPlural = [
  'Mondays',
  'Tuesdays',
  'Wednesdays',
  'Thursdays',
  'Fridays',
  'Saturdays',
  'Sundays',
];

/// `15 min before`, `1 hour before`, `1 day before`, `None`; `The evening
/// before` when [start] is given and the reminder lands on 8 PM the day
/// before (V3.14h).
String formatTimeReminder(int? minutes, {int? start}) {
  if (minutes == null) return 'None';
  if (start != null && minutes == pickerEveningBefore(start)) {
    return 'The evening before';
  }
  // NO-FRAME: a reminder at the start time (v2 data) has no frame wording.
  if (minutes == 0) return 'At the time';
  if (minutes % 1440 == 0) {
    final d = minutes ~/ 1440;
    return '$d ${d == 1 ? 'day' : 'days'} before';
  }
  if (minutes % 60 == 0) {
    final h = minutes ~/ 60;
    return '$h ${h == 1 ? 'hour' : 'hours'} before';
  }
  return '$minutes min before';
}

/// "Both of you", "You", "Ancy".
String timeWhoLabel(V3TimeOwner owner, V3TimePeople people) => switch (owner) {
  V3TimeOwner.both => people.partnerId == null ? 'You' : 'Both of you',
  V3TimeOwner.viewer => 'You',
  V3TimeOwner.partner || V3TimeOwner.other => people.partnerName ?? 'You',
};

/// The plan's repeat, as the Add plan chips name it.
String planRepeatLabel(PlanRepeat repeat, List<int> days) => switch (repeat) {
  PlanRepeat.once => 'Once',
  PlanRepeat.daily => 'Every day',
  PlanRepeat.weekly when _isWeekdays(days) => 'Weekdays',
  PlanRepeat.weekly when days.length > 1 => weekdayList(days),
  PlanRepeat.weekly => 'Weekly',
  // NO-FRAME: v2's "every two weeks" has no Add plan chip.
  PlanRepeat.everyTwoWeeks => 'Every 2 weeks',
  PlanRepeat.monthly => 'Monthly',
  PlanRepeat.yearly => 'Yearly',
};

bool _isWeekdays(List<int> days) =>
    days.length == 5 && days.every((d) => d >= 1 && d <= 5);

/// The plan repeat choices of the Repeats picker, and what each stores.
enum PlanRepeatChoice {
  once('Once', null, null),
  everyDay('Every day', 'daily', null),
  weekdays('Weekdays', 'weekly', '[1,2,3,4,5]'),
  weekly('Weekly', 'weekly', null),
  monthly('Monthly', 'monthly', null),
  yearly('Yearly', 'yearly', null);

  final String label;
  final String? recurrence;
  final String? daysJson;
  const PlanRepeatChoice(this.label, this.recurrence, this.daysJson);

  static PlanRepeatChoice? of(LocalCalendarEvent e) {
    final repeat = planRepeatOf(e.recurrence);
    final days = parseWeekdays(e.daysJson);
    return switch (repeat) {
      PlanRepeat.once => once,
      PlanRepeat.daily => everyDay,
      PlanRepeat.weekly when _isWeekdays(days) => weekdays,
      PlanRepeat.weekly when days.length <= 1 => weekly,
      PlanRepeat.monthly => monthly,
      PlanRepeat.yearly => yearly,
      _ => null,
    };
  }
}

/// `Mon, Wed, Fri`.
String weekdayList(List<int> days) =>
    [for (final d in days) _weekdayShort[d - 1]].join(', ');

/// `Every day`, `Mon, Wed, Fri`, `Saturdays`, `On the 1st` (V3.7i rows).
String routineFrequencyLabel(RoutineInput r) => switch (r.frequency) {
  RoutineFrequency.daily => 'Every day',
  RoutineFrequency.days when r.days.length == 7 => 'Every day',
  RoutineFrequency.days => weekdayList(r.days),
  RoutineFrequency.weekly when r.days.length == 1 =>
    _weekdayPlural[r.days.single - 1],
  RoutineFrequency.weekly => weekdayList(r.days),
  RoutineFrequency.monthly => 'On the ${formatBillOrdinal(r.dayOfMonth ?? 1)}',
};

/// Minutes the routine takes.
int routineTakes(RoutineInput r) {
  final len = r.endMinute - r.startMinute;
  return len > 0 ? len : len + kMinutesPerDay;
}

/// `30 min a day · 3h 30 min a week` (486:28728).
String routineLoadLine(RoutineInput r) {
  final takes = routineTakes(r);
  switch (r.frequency) {
    case RoutineFrequency.daily:
      return '${formatDuration(takes)} a day · '
          '${formatDuration(takes * 7)} a week';
    case RoutineFrequency.days:
      final n = r.days.isEmpty ? 7 : r.days.length;
      return '${formatDuration(takes)} a day · '
          '${formatDuration(takes * n)} a week';
    // NO-FRAME: the weekly and monthly forms of this line have no frame.
    case RoutineFrequency.weekly:
      return '${formatDuration(takes)} a week';
    case RoutineFrequency.monthly:
      return '${formatDuration(takes)} a month';
  }
}

/// `Every day · 9:00 PM · 30 min` (486:31426).
String routineSummaryLine(RoutineInput r) =>
    '${routineFrequencyLabel(r)} · ${formatClockFull(r.startMinute)} · '
    '${formatDuration(routineTakes(r))}';

/// The days a routine runs, 1 Mon to 7 Sun (every day for a daily routine).
List<int> routineRunDays(RoutineInput r) => switch (r.frequency) {
  RoutineFrequency.daily => const [1, 2, 3, 4, 5, 6, 7],
  RoutineFrequency.monthly => const <int>[],
  _ => r.days,
};

/// The frequency stored for a set of weekdays picked in the Repeats picker.
String routineFrequencyForDays(List<int> days, RoutineFrequency was) {
  if (days.length == 7) return 'daily';
  if (days.length == 1 && was == RoutineFrequency.weekly) return 'weekly';
  return 'days';
}

String encodeWeekdays(List<int> days) => jsonEncode([...days]..sort());

/// `ROUTINE · YOURS`, `ROUTINE · ANCY'S`, `ROUTINE · TOGETHER`.
String routineOwnerCaps(V3TimeOwner owner, V3TimePeople people) =>
    'Routine · ${switch (owner) {
      V3TimeOwner.viewer => 'Yours',
      V3TimeOwner.both => 'Together',
      _ => "${people.partnerName ?? kYourPartner}'s",
    }}';

/// The owner line under the title (prototype `routineSheet`).
(String, String) routineOwnerLines(V3TimeOwner owner, V3TimePeople people) {
  final p = people.partnerName ?? 'Your partner';
  return switch (owner) {
    V3TimeOwner.viewer => (
      'Yours, from noticing to done.',
      people.partnerName == null
          ? 'Only you get the reminder.'
          : "Only you get the reminder. $p sees it's handled.",
    ),
    V3TimeOwner.both => (
      'You do this one together.',
      'Both of you get the reminder.',
    ),
    _ => (
      "$p's, from noticing to done.",
      "$p gets the reminder. You see it's handled.",
    ),
  };
}

/// Who may change a plan or routine: either of you for a shared one, only
/// its person for one person's.
bool canChange(V3TimeOwner owner) =>
    owner == V3TimeOwner.both || owner == V3TimeOwner.viewer;

/// Free time a plan or routine gives back today if it goes, for [members]
/// (null: both of you): the length of the free window that would hold it.
/// Null when it is not today, not this evening (the line says "tonight"), or
/// no window of the agreed minimum would open.
int? freeGainedTonight({
  required CalendarParsed parsed,
  required TimeSourceKind kind,
  required String sourceId,
  required DateTime instant,
  required CoveTimeZone zone,
  Set<String>? members,
}) {
  final wallNow = zone.toWall(instant);
  final today = civilDate(wallNow);
  final all = occurrencesForDay(
    day: today,
    plans: parsed.plans,
    routines: parsed.routines,
    zone: zone,
  );
  TimeOccurrence? item;
  for (final o in all) {
    if (o.kind == kind && o.sourceId == sourceId && !o.isAllDay) item = o;
  }
  if (item == null || item.startMinute < kTonightFromMinute) return null;
  if (item.endMinute <= minuteCeilOf(wallNow)) return null;
  final without = [
    for (final o in all)
      if (!(o.kind == kind && o.sourceId == sourceId)) o,
  ];
  final free = freeDayFor(
    day: today,
    wallNow: wallNow,
    occurrences: without,
    members: members,
    zone: zone,
  );
  for (final w in free.windows) {
    if (w.rawStartMinutes < item.endMinute &&
        w.rawEndMinutes > item.startMinute) {
      return w.lengthMinutes;
    }
  }
  return null;
}

/// "Tonight" starts at 5 PM for the free-time line.
const int kTonightFromMinute = 17 * 60;

/// `Cancel it and you both get 1h 30 min free tonight.`
String freeTonightLine({
  required String verb,
  required bool both,
  required int minutes,
}) =>
    '$verb it and you ${both ? 'both get' : 'get'} '
    '${formatDuration(minutes)} free tonight.';
