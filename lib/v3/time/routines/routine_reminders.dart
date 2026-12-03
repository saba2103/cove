import 'package:flutter/foundation.dart' show immutable;

import '../../../sync/db/app_database.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';

// Which routine reminders this phone schedules (`V3.7i` item 6). Pure: the
// notification service schedules what this returns.

/// How far ahead the next reminder is looked for (a monthly job's next day).
const int kRoutineReminderLookAheadDays = 35;

String routineReminderTag(String routineEventId) =>
    'routine_reminder:$routineEventId';

/// One reminder to schedule.
@immutable
class RoutineReminderPlan {
  final String routineEventId;
  final String title;

  /// The instant the reminder fires.
  final DateTime at;
  final int minutesBefore;

  /// `9 PM`, for the words.
  final String startLabel;

  const RoutineReminderPlan({
    required this.routineEventId,
    required this.title,
    required this.at,
    required this.minutesBefore,
    required this.startLabel,
  });

  String get tag => routineReminderTag(routineEventId);
}

/// Whether [member] gets the reminder of a job owned by [owner] that day:
/// the owner does (both of you for a Together job), and with "Both" the other
/// person does too.
bool routineRemindsMember({
  required String owner,
  required String member,
  required bool reminderBoth,
}) => reminderBoth || owner == kOwnerBoth || owner == member;

/// The next reminder of each active routine with a reminder that [people]'s
/// viewer gets, after [now]. A skipped day or a day already ticked is passed
/// over; a "Just tonight" handover moves that day's reminder to the new owner.
List<RoutineReminderPlan> planRoutineReminders({
  required V3TimeSources sources,
  required V3TimePeople people,
  required DateTime now,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  final parents = {for (final r in sources.routines) r.id: r};
  final today = civilDate(zone.toWall(now));
  final ticked = <String>{
    for (final t in sources.ticks) '${t.routineEventId}|${t.date}',
  };
  final out = <RoutineReminderPlan>[];
  for (final e in sources.routineEvents) {
    final before = e.reminderMinutes;
    if (before == null || !(e.isActive ?? true)) continue;
    final r = RoutineInput.fromRows(
      e,
      parent: parents[e.routineId],
      skips: sources.skips,
      overrides: sources.ownerOverrides,
    );
    for (var i = 0; i <= kRoutineReminderLookAheadDays; i++) {
      final day = addDays(today, i);
      final key = isoDate(day);
      if (!routineRunsOn(r, day) || r.skippedDates.contains(key)) continue;
      if (ticked.contains('${e.id}|$key')) continue;
      final owner = r.ownerOverrides[key] ?? r.owner;
      if (!routineRemindsMember(
        owner: owner,
        member: people.viewerId,
        reminderBoth: e.reminderBoth ?? false,
      )) {
        continue;
      }
      final start = zone.toInstant(day.add(Duration(minutes: r.startMinute)));
      final at = start.subtract(Duration(minutes: before));
      if (!at.isAfter(now)) continue;
      out.add(
        RoutineReminderPlan(
          routineEventId: e.id,
          title: e.title,
          at: at,
          minutesBefore: before,
          startLabel: formatClock(r.startMinute),
        ),
      );
      break;
    }
  }
  return out;
}

/// Every routine job id (to cancel the ones with nothing to schedule).
Iterable<String> allRoutineEventIds(List<LocalRoutineEvent> events) =>
    events.map((e) => e.id);
