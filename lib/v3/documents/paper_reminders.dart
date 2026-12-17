import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable;

import '../../features/notifications/notification_copy.dart';
import '../../features/notifications/notification_models.dart';
import '../../sync/db/app_database.dart';
import 'papers_repository.dart' show paperVisibleTo;

// Paper reminders (`V3.8g` item 5): 30 and 7 days before a paper's date, at
// 9 AM, through the local reminder pipeline. Each phone schedules for the
// papers it can see, so a shared paper reminds both of you (Ancy's phone has
// its details through sync) and a private paper reminds its owner only (it
// exists on no other phone). Planned again whenever a paper changes, so a
// new date or a deleted paper moves or cancels its reminders.

const String kPaperReminderEventType = 'paper_reminder';
const String kPaperReminderTagPrefix = 'paper_reminder_';
const int kPaperReminderHour = 9;
const List<int> kPaperReminderDefaultDays = <int>[30, 7];

/// NO-FRAME: the reminder's words (Phase 8 decisions; flagged in the report).
/// A shared paper's name is in the line; a private paper's never is.
NotificationCopy composePaperReminder({
  required LocalPaper paper,
  required int days,
}) {
  final when = days == 1 ? 'in 1 day' : 'in $days days';
  final shared = paper.visibility == 'both';
  return NotificationCopy(
    title: 'Documents',
    body: shared ? '${paper.name.trim()} runs out $when.' : 'A document runs out $when.',
    groupKey: NotificationModule.home,
    homeId: paper.homeId,
    eventType: kPaperReminderEventType,
  );
}

@immutable
class PaperReminderPlan {
  final String tag;
  final DateTime scheduledAt;
  final NotificationCopy copy;

  const PaperReminderPlan({
    required this.tag,
    required this.scheduledAt,
    required this.copy,
  });

  int get notificationId => tag.hashCode & 0x7fffffff;

  /// The tap opens Documents; no paper detail rides in the payload.
  Map<String, dynamic> get payload => const <String, dynamic>{'open': 'documents'};

  @override
  String toString() => 'PaperReminderPlan($tag, $scheduledAt)';
}

String paperReminderTag(String paperId, int days) =>
    '$kPaperReminderTagPrefix${paperId}_$days';

List<int> paperRemindDays(LocalPaper p) {
  try {
    final v = jsonDecode(p.remindDaysJson);
    if (v is List) {
      return v.whereType<num>().map((n) => n.toInt()).where((d) => d > 0).toSet().toList()
        ..sort((a, b) => b.compareTo(a));
    }
  } on FormatException {
    // fall through
  }
  return kPaperReminderDefaultDays;
}

/// The reminders this phone should hold for [viewerId] after [now].
List<PaperReminderPlan> planPaperReminders({
  required Iterable<LocalPaper> papers,
  required String viewerId,
  required DateTime now,
}) {
  final plans = <PaperReminderPlan>[];
  for (final p in papers) {
    if (!paperVisibleTo(p, viewerId)) continue;
    final ends = p.endsOn == null ? null : DateTime.tryParse(p.endsOn!);
    if (ends == null) continue;
    for (final days in paperRemindDays(p)) {
      final at = DateTime(ends.year, ends.month, ends.day - days, kPaperReminderHour);
      if (!at.isAfter(now)) continue;
      plans.add(PaperReminderPlan(
        tag: paperReminderTag(p.id, days),
        scheduledAt: at,
        copy: composePaperReminder(paper: p, days: days),
      ));
    }
  }
  plans.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
  return plans;
}
