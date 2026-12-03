import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/notifications/notification_controller.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../home/home_headline.dart'
    show homeClockNowProvider, homeTimeZoneOffsetProvider;
import '../habit_maths.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_page_providers.dart';

// Which habit reminders this phone schedules (`V3.7l` item 3). Pure: the
// notification service schedules what this returns. Each person gets their
// own: a habit done with Ancy reminds both phones, and a keep on one phone
// does not quiet the other's.

/// How far ahead the next reminder is looked for.
const int kHabitReminderLookAheadDays = 8;

String habitReminderTag(String habitId) => 'habit_reminder:$habitId';

@immutable
class HabitReminderPlan {
  final String habitId;
  final String title;
  final DateTime at;
  final int minutesBefore;

  /// `7:00 AM`, for the words.
  final String startLabel;

  const HabitReminderPlan({
    required this.habitId,
    required this.title,
    required this.at,
    required this.minutesBefore,
    required this.startLabel,
  });

  String get tag => habitReminderTag(habitId);
}

/// The next reminder of each of [people]'s viewer's habits with a time and a
/// reminder, after [now]: on a due day not yet kept (day habits), or on a
/// day of a week whose target is not yet met (Times a week). Paused and
/// stopped habits are passed over.
List<HabitReminderPlan> planHabitReminders({
  required V3TimeSources sources,
  required V3TimePeople people,
  required DateTime now,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  final me = people.viewerId;
  final today = civilDate(zone.toWall(now));
  final keeps = HabitKeeps.fromCheckins(sources.checkins);
  final out = <HabitReminderPlan>[];
  for (final row in sources.habits) {
    final before = row.reminderMinutes;
    final h = HabitInput.fromRow(row);
    if (before == null || h == null || h.whenMinutes == null) continue;
    if (!h.isFor(me)) continue;
    for (var i = 0; i <= kHabitReminderLookAheadDays; i++) {
      final day = addDays(today, i);
      if (!h.isActiveOn(day)) continue;
      if (isPausedOn(h, me, day, keeps)) continue;
      if (keeps.kept(h.id, me, day)) continue;
      if (h.isDayHabit) {
        if (!h.isDueOn(day)) continue;
      } else if (sessionsInWeek(h, me, weekStartOf(day), today, keeps) >=
          h.timesAWeek) {
        continue;
      }
      final start = zone.toInstant(day.add(Duration(minutes: h.whenMinutes!)));
      final at = start.subtract(Duration(minutes: before));
      if (!at.isAfter(now)) continue;
      out.add(
        HabitReminderPlan(
          habitId: h.id,
          title: h.name,
          at: at,
          minutesBefore: before,
          startLabel: formatClockFull(h.whenMinutes!),
        ),
      );
      break;
    }
  }
  return out;
}

/// Every habit id (to cancel the ones with nothing to schedule).
Iterable<String> allHabitIds(List<LocalHabit> habits) =>
    habits.map((h) => h.id);

/// Keeps this phone's habit reminders in step with the records. Called on
/// app resume, after Save habit and when the Habits page sees a change.
/// Safe no-op without a home, the rows or the service.
Future<void> syncActiveHomeHabitReminders(WidgetRef ref) async {
  try {
    final homeId = ref.read(activeHomeIdProvider);
    final sources = ref.read(v3TimeSourcesProvider).value;
    if (homeId == null || homeId.isEmpty || sources == null) return;
    final wall = ref.read(homeClockNowProvider);
    final offset = ref.read(homeTimeZoneOffsetProvider);
    await ref
        .read(notificationServiceProvider)
        .syncHabitReminders(
          plans: planHabitReminders(
            sources: sources,
            people: ref.read(v3TimePeopleProvider),
            now: offset == null ? wall : wall.subtract(offset),
            zone: offset == null
                ? CoveTimeZone.device
                : CoveTimeZone.fixed(offset),
          ),
          allHabitIds: allHabitIds(sources.habits),
          homeId: homeId,
        );
  } catch (_) {}
}
