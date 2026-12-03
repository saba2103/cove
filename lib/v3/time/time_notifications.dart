import 'package:flutter/widgets.dart';

import '../../sync/db/app_database.dart';
import 'habits/v3_habit_page.dart';
import 'habits/v3_habits_page.dart';
import 'routines/v3_routines_page.dart';
import 'sheets/v3_plan_sheet.dart';
import 'sheets/v3_routine_sheet.dart';

// Notification taps into Time (`V3.7m`). The shell has already switched to
// the Time tab; this opens what the notification is about: a plan reminder
// (or a partner's plan) opens the plan sheet, a routine reminder the routine
// sheet, a habit reminder the habit's page. Asks and answers open the Day
// page (`ask_notifications.dart`). A record that is gone leaves the Time tab
// (plans) or opens its list (routines, habits).

/// What a Time notification opens.
enum V3TimeNotificationTarget { plan, routine, habit }

/// The target of a notification in [isHabits] (the Habits module) or the
/// Calendar module with [eventType].
V3TimeNotificationTarget timeNotificationTarget({
  required bool isHabits,
  required String? eventType,
}) {
  if (isHabits) return V3TimeNotificationTarget.habit;
  if (eventType != null && eventType.startsWith('routine_')) {
    return V3TimeNotificationTarget.routine;
  }
  return V3TimeNotificationTarget.plan;
}

/// The record id a Time notification carries, from its payload keys.
String? timeNotificationRecordId(
  V3TimeNotificationTarget target,
  Map<String, dynamic>? raw,
) {
  String? read(String key) {
    final v = raw?[key];
    return v is String && v.trim().isNotEmpty ? v.trim() : null;
  }

  return switch (target) {
    V3TimeNotificationTarget.plan =>
      read('plan_id') ?? read('id') ?? read('event_id'),
    V3TimeNotificationTarget.routine => read('routine_event_id') ?? read('id'),
    V3TimeNotificationTarget.habit => read('habit_id') ?? read('id'),
  };
}

/// Opens the v3 page or sheet for [target] and [id] (see the file comment).
Future<void> openV3TimeNotification(
  BuildContext context,
  AppDatabase db, {
  required V3TimeNotificationTarget target,
  required String? id,
}) async {
  switch (target) {
    case V3TimeNotificationTarget.plan:
      if (id == null) return;
      final plan = await (db.select(
        db.localCalendarEvents,
      )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (plan == null || !context.mounted) return;
      await V3PlanSheet.show(context, planId: id);
    case V3TimeNotificationTarget.routine:
      final routine = id == null
          ? null
          : await (db.select(
              db.localRoutineEvents,
            )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (!context.mounted) return;
      if (routine == null) {
        await V3RoutinesPage.push(context);
        return;
      }
      await V3RoutineSheet.show(context, routineEventId: routine.id);
    case V3TimeNotificationTarget.habit:
      final habit = id == null
          ? null
          : await (db.select(
              db.localHabits,
            )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (!context.mounted) return;
      if (habit == null) {
        await V3HabitsPage.push(context);
        return;
      }
      await V3HabitPage.push(context, habitId: habit.id);
  }
}
