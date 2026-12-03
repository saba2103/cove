import 'package:flutter/foundation.dart' show immutable;

import '../../../sync/db/app_database.dart';
import '../clashes.dart';
import '../free_together.dart';
import '../sheets/time_sheet_data.dart' show encodeWeekdays;
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';

// Words and maths of Add plan (`V3.7g`, 486:29787 to 486:31241).

/// Who a new plan is for. Both is first and the default.
enum AddPlanWho { both, you, partner }

/// The four repeat chips of step 1.
enum AddPlanRepeat {
  once('Once'),
  everyDay('Every day'),
  weekdays('Weekdays'),
  weekly('Weekly');

  final String label;
  const AddPlanRepeat(this.label);
}

/// A new plan's length when a free window is picked (prototype: two hours).
const int kAddPlanDefaultMinutes = 120;

/// "Any day, any time" starts at 7 PM (frame 3 and the prototype).
const int kAddPlanDefaultStart = 19 * 60;

/// The reminder Add plan starts with (frame 2: "1 hour before").
const int kAddPlanDefaultReminder = 60;

/// Days searched for suggested windows, from today.
const int kAddPlanSearchDays = 14;

/// Suggested windows shown on step 2.
const int kAddPlanMaxSuggestions = 4;

/// Step of the time steppers.
const int kAddPlanStep = 15;

/// The stored owner for [who].
String addPlanOwner(AddPlanWho who, V3TimePeople people) => switch (who) {
  AddPlanWho.both => people.partnerId == null ? people.viewerId : kOwnerBoth,
  AddPlanWho.you => people.viewerId,
  AddPlanWho.partner => people.partnerId ?? people.viewerId,
};

/// The member ids the plan is for.
Set<String> addPlanMembers(AddPlanWho who, V3TimePeople people) =>
    peopleIn(addPlanOwner(who, people), addPlanHousehold(people));

List<String> addPlanHousehold(V3TimePeople people) => [
  people.viewerId,
  if (people.partnerId != null) people.partnerId!,
];

/// `both of you`, `you`, `Ancy` (the line under "When?").
String addPlanWhoWords(AddPlanWho who, V3TimePeople people) => switch (who) {
  AddPlanWho.both when people.partnerId != null => 'both of you',
  AddPlanWho.partner when people.partnerName != null => people.partnerName!,
  _ => 'you',
};

/// `YOU'RE BOTH FREE`, `YOU'RE FREE`, `ANCY'S FREE` (shown in caps).
String addPlanFreeLabel(AddPlanWho who, V3TimePeople people) => switch (who) {
  AddPlanWho.both when people.partnerId != null => "You're both free",
  AddPlanWho.partner when people.partnerName != null =>
    "${people.partnerName}'s free",
  _ => "You're free",
};

/// `Coffee with Meera and Arjun · both of you`, or with
/// ` · every week` for a plan that repeats.
String addPlanSubtitle(
  String name,
  AddPlanWho who,
  AddPlanRepeat repeat,
  V3TimePeople people,
) {
  final base = '$name · ${addPlanWhoWords(who, people)}';
  return switch (repeat) {
    AddPlanRepeat.once => base,
    AddPlanRepeat.everyDay => '$base · every day',
    AddPlanRepeat.weekdays => '$base · weekdays',
    AddPlanRepeat.weekly => '$base · every week',
  };
}

/// The weekdays (1 Mon to 7 Sun) a repeat runs; Weekly runs on [weeklyDay].
List<int> addPlanDays(AddPlanRepeat repeat, int weeklyDay) => switch (repeat) {
  AddPlanRepeat.once => const <int>[],
  AddPlanRepeat.everyDay => const [1, 2, 3, 4, 5, 6, 7],
  AddPlanRepeat.weekdays => const [1, 2, 3, 4, 5],
  AddPlanRepeat.weekly => [weeklyDay],
};

const List<String> _weekdayPlural = [
  'Mondays',
  'Tuesdays',
  'Wednesdays',
  'Thursdays',
  'Fridays',
  'Saturdays',
  'Sundays',
];

/// `45 min a week. Shows as a routine on Sundays.` (frame 4); every day and
/// weekdays use the prototype's `Shows as a routine.`
String addPlanWeekLine(AddPlanRepeat repeat, int weeklyDay, int minutes) {
  final days = addPlanDays(repeat, weeklyDay);
  final total = formatDuration(minutes * days.length);
  if (repeat == AddPlanRepeat.weekly) {
    return '$total a week. Shows as a routine on '
        '${_weekdayPlural[weeklyDay - 1]}.';
  }
  return '$total a week. Shows as a routine.';
}

/// The first day on or after [from] that one of [days] falls on.
DateTime firstRunDay(DateTime from, List<int> days) {
  final d = civilDate(from);
  for (var i = 0; i < 7; i++) {
    final c = addDays(d, i);
    if (days.contains(c.weekday)) return c;
  }
  return d;
}

/// The chosen time of a once plan: its civil day and wall minutes from that
/// day's midnight ([endMinute] passes 1440 over midnight).
@immutable
class AddPlanSlot {
  final DateTime day;
  final int startMinute;
  final int endMinute;

  const AddPlanSlot({
    required this.day,
    required this.startMinute,
    required this.endMinute,
  });

  int get lengthMinutes => endMinute - startMinute;

  /// An end at or before the start is refused.
  bool get isValid => endMinute > startMinute;

  AddPlanSlot copyWith({DateTime? day, int? startMinute, int? endMinute}) =>
      AddPlanSlot(
        day: day ?? this.day,
        startMinute: startMinute ?? this.startMinute,
        endMinute: endMinute ?? this.endMinute,
      );

  /// The slot a free window gives: its start, two hours or to its end.
  factory AddPlanSlot.ofWindow(FreeWindow w, {int? length}) {
    final start = w.displayStartMinutes;
    final want = start + (length ?? kAddPlanDefaultMinutes);
    return AddPlanSlot(
      day: w.day!,
      startMinute: start,
      endMinute: length != null || want <= w.rawEndMinutes
          ? want
          : w.rawEndMinutes,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AddPlanSlot &&
      other.day == day &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute;

  @override
  int get hashCode => Object.hash(day, startMinute, endMinute);
}

/// `4 to 6 PM`.
String addPlanTimeLabel(int start, int end) => formatClockRange(start, end);

/// `Tue 27 Oct, 7:00 PM` (Pick a day, Starts).
String addPlanStartsLabel(DateTime day, int minute) =>
    '${formatDayShort(day)} ${_month[day.month - 1]}, ${formatClockFull(minute)}';

/// `9:00 PM`, or `Wed 28 Oct, 1:00 AM` when it ends on a later day.
String addPlanEndsLabel(DateTime day, int endMinute) {
  if (endMinute <= kMinutesPerDay) return formatClockFull(endMinute);
  final d = addDays(day, endMinute ~/ kMinutesPerDay);
  return addPlanStartsLabel(d, endMinute % kMinutesPerDay);
}

/// `October 2026`.
String addPlanMonthLabel(DateTime month) =>
    '${_monthLong[month.month - 1]} ${month.year}';

const List<String> _month = [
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
const List<String> _monthLong = [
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

/// Up to four suggested windows for [members]: the longest window of each
/// day from today, in date order.
List<FreeWindow> addPlanSuggestions({
  required DateTime now,
  required List<PlanInput> plans,
  required List<RoutineInput> routines,
  required Set<String> members,
  required CoveTimeZone zone,
}) {
  final days = freeDaysBetween(
    now: now,
    from: civilDate(zone.toWall(now)),
    days: kAddPlanSearchDays,
    plans: plans,
    routines: routines,
    members: members,
    zone: zone,
  );
  final out = <FreeWindow>[];
  for (final d in days) {
    if (d.windows.isEmpty) continue;
    var best = d.windows.first;
    for (final w in d.windows) {
      if (w.lengthMinutes > best.lengthMinutes) best = w;
    }
    out.add(best);
    if (out.length == kAddPlanMaxSuggestions) break;
  }
  return out;
}

/// Days of [month] on which [members] have a free window (the green dots).
Set<DateTime> addPlanFreeDays({
  required DateTime now,
  required DateTime month,
  required List<PlanInput> plans,
  required List<RoutineInput> routines,
  required Set<String> members,
  required CoveTimeZone zone,
}) {
  final first = DateTime.utc(month.year, month.month);
  return {
    for (final d in freeDaysBetween(
      now: now,
      from: first,
      days: daysInMonth(month.year, month.month),
      plans: plans,
      routines: routines,
      members: members,
      zone: zone,
    ))
      if (d.windows.isNotEmpty) d.day,
  };
}

/// What else the plan's people have during [slot] (plans and routines), first
/// by start; drives the burnt line on Pick a day.
TimeOccurrence? addPlanBusyWith({
  required AddPlanSlot slot,
  required List<PlanInput> plans,
  required List<RoutineInput> routines,
  required Set<String> members,
  required CoveTimeZone zone,
}) {
  final near = occurrencesBetween(
    from: addDays(slot.day, -1),
    toExclusive: addDays(slot.day, 2),
    plans: plans,
    routines: routines,
    zone: zone,
  );
  for (final o in near) {
    if (o.isAllDay || !o.involvesAny(members)) continue;
    if (o.startOn(slot.day) < slot.endMinute &&
        slot.startMinute < o.endOn(slot.day)) {
      return o;
    }
  }
  return null;
}

/// `Ancy has Gym till 7:30 PM. You can still add it.`
String addPlanBusyLine(TimeOccurrence o, V3TimePeople people) {
  final who = switch (timeOwnerOf(o.owner, people)) {
    V3TimeOwner.both =>
      people.partnerId == null ? 'You have' : 'You both have',
    V3TimeOwner.viewer => 'You have',
    _ => '${people.partnerName ?? 'Your partner'} has',
  };
  return '$who ${o.title} till ${formatClock(o.endMinute)}. '
      'You can still add it.';
}

/// `You're both busy then.`, `You're busy then.`, `Ancy is busy then.`
String addPlanBusyTitle(Set<String> busy, V3TimePeople people) {
  final you = busy.contains(people.viewerId);
  final partner = people.partnerId != null && busy.contains(people.partnerId);
  if (you && partner) return "You're both busy then.";
  if (partner) return '${people.partnerName ?? 'Your partner'} is busy then.';
  return "You're busy then.";
}

/// `Fri 23 at 8 PM is Dinner at Riya and Karan's.`
String addPlanOverlapLine(TimeOccurrence o) =>
    '${formatDayShort(o.day)} at ${formatClock(o.startMinute)} is ${o.title}.';

/// `Move it to 5:30 PM`, or `Move it to Sat 24` on another day (prototype).
String addPlanMoveLabel(FreeWindow w, DateTime planDay) =>
    civilDate(w.day!) == civilDate(planDay)
    ? 'Move it to ${formatClock(w.displayStartMinutes)}'
    : 'Move it to ${formatDayShort(w.day!)}';

/// The draft of the whole flow.
@immutable
class AddPlanDraft {
  final String name;
  final AddPlanWho who;
  final AddPlanRepeat repeat;
  final bool bigDay;
  final AddPlanSlot slot;
  final int weeklyDay;
  final int? reminderMinutes;

  const AddPlanDraft({
    required this.name,
    required this.who,
    required this.repeat,
    required this.bigDay,
    required this.slot,
    required this.weeklyDay,
    required this.reminderMinutes,
  });
}

/// The row a draft saves (shared by default; v20 fields included).
LocalCalendarEvent addPlanRow({
  required AddPlanDraft draft,
  required String id,
  required String homeId,
  required V3TimePeople people,
  required CoveTimeZone zone,
  required DateTime createdAt,
}) {
  final days = addPlanDays(draft.repeat, draft.weeklyDay);
  final day = draft.repeat == AddPlanRepeat.once
      ? draft.slot.day
      : firstRunDay(draft.slot.day, days);
  final start = zone.toInstant(
    DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).add(Duration(minutes: draft.slot.startMinute)),
  );
  final end = start.add(Duration(minutes: draft.slot.lengthMinutes));
  return LocalCalendarEvent(
    id: id,
    homeId: homeId,
    title: draft.name.trim(),
    startTime: start,
    endTime: end,
    isAllDay: false,
    createdAt: createdAt,
    createdBy: people.viewerId,
    recurrence: switch (draft.repeat) {
      AddPlanRepeat.once => null,
      AddPlanRepeat.everyDay => 'daily',
      _ => 'weekly',
    },
    owner: addPlanOwner(draft.who, people),
    isBigDay: draft.bigDay,
    reminderMinutes: draft.reminderMinutes,
    daysJson:
        draft.repeat == AddPlanRepeat.weekdays ||
            draft.repeat == AddPlanRepeat.weekly
        ? encodeWeekdays(days)
        : null,
  );
}

/// The proposal [checkProposedPlan] checks for a once plan.
ProposedPlan addPlanProposal(AddPlanDraft draft, V3TimePeople people) =>
    ProposedPlan(
      day: draft.slot.day,
      startMinute: draft.slot.startMinute,
      endMinute: draft.slot.endMinute,
      owner: addPlanOwner(draft.who, people),
    );
