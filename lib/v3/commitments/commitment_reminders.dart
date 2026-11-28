import 'package:flutter/foundation.dart' show immutable;

import '../../features/notifications/notification_copy.dart';
import '../../sync/db/app_database.dart';
import 'commitment_backfill.dart';
import 'commitment_due_maths.dart';

/// Kind of scheduled commitment reminder (`V3.4i` item 4,
/// `04-states-and-reminders.md` lines 37–38).
enum CommitmentReminderKind {
  /// Advance reminder (`dueDate - remindDaysBefore` at `9:00 AM` local):
  /// `"Car insurance is due tomorrow · ₹3,600"` (or `"in N days"` for `2..7`).
  advance,

  /// Due-day `7:00 PM` (`19:00` local) reminder when still unmarked:
  /// `"Did you pay the rent?"` with `Mark it paid` and `Remind me tonight` actions.
  dueTodayEvening,
}

/// Deterministic notification tag for an advance commitment reminder.
String commitmentAdvanceReminderTag(String subscriptionId, String dueOn) =>
    'cove_commitment_advance_${subscriptionId}_$dueOn';

/// Deterministic notification tag for a due-day 7 PM commitment reminder.
String commitmentDueTodayReminderTag(String subscriptionId, String dueOn) =>
    'cove_commitment_due_${subscriptionId}_$dueOn';

/// Deterministic notification tag for a tonight (`9:00 PM`) missed-payment reminder.
String commitmentTonightReminderTag(String subscriptionId) =>
    'cove_missed_tonight_$subscriptionId';

/// Deterministic 31-bit notification ID derived from [tag].
int commitmentReminderNotificationId(String tag) => tag.hashCode & 0x7fffffff;

/// Planned local reminder for a single `'manual'` ("by-you") bill, subscription,
/// or loan EMI (`V3.4i` item 4).
@immutable
class CommitmentReminderPlan {
  final LocalSubscription subscription;
  final CommitmentKind commitmentKind;
  final CommitmentReminderKind reminderKind;
  final CommitmentWhoPays whoPays;

  /// Canonical `'YYYY-MM-DD'` due date of the commitment cycle.
  final String dueOn;

  /// Local scheduled date-time (`09:00` on `dueDate - daysBefore`, or `19:00` on `dueDate`).
  final DateTime scheduledAt;

  /// `1..7` for [CommitmentReminderKind.advance]; `0` for [CommitmentReminderKind.dueTodayEvening].
  final int daysBefore;

  final NotificationCopy copy;
  final String tag;
  final int notificationId;

  const CommitmentReminderPlan({
    required this.subscription,
    required this.commitmentKind,
    required this.reminderKind,
    required this.whoPays,
    required this.dueOn,
    required this.scheduledAt,
    required this.daysBefore,
    required this.copy,
    required this.tag,
    required this.notificationId,
  });

  Map<String, dynamic> toPayloadMap() => <String, dynamic>{
        'subscription_id': subscription.id,
        'id': subscription.id,
        'name': subscription.name,
        'amount': subscription.amount,
        'due_on': dueOn,
        'reminder_kind': reminderKind.name,
        if (daysBefore > 0) 'days_before': daysBefore,
      };
}

/// Evaluates calm commitment reminders for [viewerRole] (`V3.4i` item 4,
/// `04-states-and-reminders.md` lines 36–39):
/// - **Who gets it**: only the payer (`you` gets `you` + `both`; `ancy` gets
///   `ancy` + `both`). Partner-only commitments are excluded.
/// - **Auto items**: `'auto'` bills, subscriptions, and auto-debit loans NEVER
///   receive advance or 7 PM due-day reminders.
/// - **Savings commitments**: excluded (`resolveEffectiveCommitmentKind == null`).
/// - **Paid / skipped cycles**: excluded (`allDueFromToday` contains only unpaid,
///   unskipped cycles).
/// - **Settings gating**: returns empty when [remindersEnabled] is `false` or
///   [commitmentsNotificationsMuted] is `true`.
/// - **Per-record `remindDaysBefore`**:
///   - `null` -> defaults to `1` (`"due tomorrow"`).
///   - `0` -> `"On the day"` (no advance reminder; still gets the 7 PM due-day
///     reminder if unmarked).
///   - `1..7` -> schedules advance reminder `daysBefore` days before `dueDate` at
///     [kCommitmentAdvanceReminderHour] (`9:00 AM`).
List<CommitmentReminderPlan> evaluateCommitmentRemindersForViewer({
  required Iterable<LocalSubscription> subscriptions,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  required DateTime now,
  required CommitmentWhoPays viewerRole,
  bool remindersEnabled = true,
  bool commitmentsNotificationsMuted = false,
  bool onlyFutureFromNow = false,
  String homeName = 'Home',
  String currencySymbol = '₹',
  Duration? timeZoneOffset,
  String? homeCreatorId,
  int horizonDays = 62,
}) {
  if (!remindersEnabled || commitmentsNotificationsMuted) {
    return const <CommitmentReminderPlan>[];
  }

  final snapshot = evaluateCommitmentsDueAndMissed(
    subscriptions: subscriptions,
    payments: payments,
    now: now,
    timeZoneOffset: timeZoneOffset,
    viewerRole: viewerRole,
    onlyMissedWhenPayableByViewer: false,
    homeCreatorId: homeCreatorId,
  );

  final today = snapshot.today;
  final zonedNow =
      (timeZoneOffset != null && now.isUtc) ? now.add(timeZoneOffset) : now;

  final plans = <CommitmentReminderPlan>[];
  for (final item in snapshot.allDueFromToday) {
    if (item.markedHow != CommitmentMarkedHow.manual) continue;
    if (item.daysFromToday < 0 || item.daysFromToday > horizonDays) continue;

    final sub = item.subscription;
    final daysBefore = (sub.remindDaysBefore ?? 1).clamp(0, 7);

    // 1. Advance reminder (`dueDate - daysBefore` @ 09:00 AM).
    if (daysBefore > 0) {
      final advanceDate = DateTime(
        item.dueDate.year,
        item.dueDate.month,
        item.dueDate.day - daysBefore,
      );
      if (!advanceDate.isBefore(today)) {
        final advanceAt = DateTime(
          advanceDate.year,
          advanceDate.month,
          advanceDate.day,
          kCommitmentAdvanceReminderHour,
        );
        if (!onlyFutureFromNow || !advanceAt.isBefore(zonedNow)) {
          final copy = composeCommitmentAdvanceReminder(
            name: sub.name,
            amount: item.amount,
            daysBefore: daysBefore,
            currencySymbol: currencySymbol,
            homeName: homeName,
            homeId: sub.homeId,
            subscriptionId: sub.id,
            dueOn: item.dueOn,
          );
          if (copy != null) {
            final tag = commitmentAdvanceReminderTag(sub.id, item.dueOn);
            plans.add(
              CommitmentReminderPlan(
                subscription: sub,
                commitmentKind: item.kind,
                reminderKind: CommitmentReminderKind.advance,
                whoPays: item.whoPays,
                dueOn: item.dueOn,
                scheduledAt: advanceAt,
                daysBefore: daysBefore,
                copy: copy,
                tag: tag,
                notificationId: commitmentReminderNotificationId(tag),
              ),
            );
          }
        }
      }
    }

    // 2. Due-day evening reminder (`dueDate` @ 19:00 / 7:00 PM) while unmarked.
    final dueEveningAt = DateTime(
      item.dueDate.year,
      item.dueDate.month,
      item.dueDate.day,
      kCommitmentDueDayEveningReminderHour,
    );
    if (!onlyFutureFromNow || !dueEveningAt.isBefore(zonedNow)) {
      final copy = composeCommitmentDueTodayEveningReminder(
        name: sub.name,
        homeName: homeName,
        homeId: sub.homeId,
        subscriptionId: sub.id,
        dueOn: item.dueOn,
      );
      final tag = commitmentDueTodayReminderTag(sub.id, item.dueOn);
      plans.add(
        CommitmentReminderPlan(
          subscription: sub,
          commitmentKind: item.kind,
          reminderKind: CommitmentReminderKind.dueTodayEvening,
          whoPays: item.whoPays,
          dueOn: item.dueOn,
          scheduledAt: dueEveningAt,
          daysBefore: 0,
          copy: copy,
          tag: tag,
          notificationId: commitmentReminderNotificationId(tag),
        ),
      );
    }
  }

  plans.sort((a, b) {
    final cmp = a.scheduledAt.compareTo(b.scheduledAt);
    if (cmp != 0) return cmp;
    return a.tag.compareTo(b.tag);
  });
  return List<CommitmentReminderPlan>.unmodifiable(plans);
}
