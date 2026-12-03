import 'package:flutter/foundation.dart' show immutable;

import 'free_together.dart';
import 'time_occurrences.dart';

/// Fill the gaps (`V3.7b` item 4): small jobs matched to free windows.
///
/// Candidates: a bill or EMI due soon (2 minutes), a routine job that is due
/// and not yet done (its "takes"), and an open to-do with a time estimate
/// (`V3.8d`: the To-do lists feed it).

/// Minutes a bill or EMI takes to pay.
const int kFillGapsBillMinutes = 2;

/// A bill is "due soon" from this many days before its due date.
const int kFillGapsBillDueWithinDays = 3;

enum GapJobKind { bill, routine, todo }

/// A job that could fill a gap.
@immutable
class GapJob {
  final GapJobKind kind;
  final String id;
  final String title;
  final int minutes;

  const GapJob({
    required this.kind,
    required this.id,
    required this.title,
    required this.minutes,
  });
}

/// An unpaid bill or EMI, as plain values.
@immutable
class GapBill {
  final String id;
  final String name;
  final DateTime dueDate;
  final bool isPaid;

  const GapBill({
    required this.id,
    required this.name,
    required this.dueDate,
    this.isPaid = false,
  });
}

/// A to-do and its estimate (`V3.8d`); only open ones with one are offered.
@immutable
class GapTodo {
  final String id;
  final String title;
  final int? estimateMinutes;
  final bool isDone;

  const GapTodo({
    required this.id,
    required this.title,
    this.estimateMinutes,
    this.isDone = false,
  });
}

/// A job placed in a window.
@immutable
class GapMatch {
  final GapJob job;
  final FreeWindow window;

  /// True when it only fits tomorrow.
  final bool isTomorrow;

  const GapMatch({
    required this.job,
    required this.window,
    required this.isTomorrow,
  });
}

/// The candidate jobs for [member] on [today] (civil date).
///
/// - Bills unpaid and due by [kFillGapsBillDueWithinDays] days from today
///   (overdue included).
/// - Today's routine occurrences for [member] whose start has passed and that
///   nobody has ticked ([tickedRoutineIds]).
/// - Open to-dos with an estimate.
List<GapJob> fillTheGapsCandidates({
  required DateTime today,
  required int nowMinute,
  required String member,
  List<GapBill> bills = const <GapBill>[],
  List<TimeOccurrence> todaysOccurrences = const <TimeOccurrence>[],
  Set<String> tickedRoutineIds = const <String>{},
  List<GapTodo> todos = const <GapTodo>[],
}) {
  final d = civilDate(today);
  final horizon = addDays(d, kFillGapsBillDueWithinDays);
  return <GapJob>[
    for (final b in bills)
      if (!b.isPaid && !civilDate(b.dueDate).isAfter(horizon))
        GapJob(
          kind: GapJobKind.bill,
          id: b.id,
          title: b.name,
          minutes: kFillGapsBillMinutes,
        ),
    for (final o in todaysOccurrences)
      if (o.isRoutine &&
          o.day == d &&
          o.involves(member) &&
          o.startMinute <= nowMinute &&
          !tickedRoutineIds.contains(o.sourceId))
        GapJob(
          kind: GapJobKind.routine,
          id: o.sourceId,
          title: o.title,
          minutes: o.lengthMinutes,
        ),
    for (final t in todos)
      if (!t.isDone && (t.estimateMinutes ?? 0) > 0)
        GapJob(
          kind: GapJobKind.todo,
          id: t.id,
          title: t.title,
          minutes: t.estimateMinutes!,
        ),
  ];
}

/// Each job in the first window that fits it today, else tomorrow, shortest
/// job first. Jobs that fit neither day are left out.
List<GapMatch> fillTheGaps({
  required List<GapJob> jobs,
  required FreeTogether free,
}) {
  final sorted = [...jobs]
    ..sort((a, b) {
      final c = a.minutes.compareTo(b.minutes);
      return c != 0 ? c : a.title.compareTo(b.title);
    });
  final out = <GapMatch>[];
  for (final job in sorted) {
    FreeWindow? fit(FreeDay day) {
      for (final w in day.windows) {
        if (w.lengthMinutes >= job.minutes) return w;
      }
      return null;
    }

    final today = fit(free.today);
    if (today != null) {
      out.add(GapMatch(job: job, window: today, isTomorrow: false));
      continue;
    }
    final tomorrow = fit(free.tomorrow);
    if (tomorrow != null) {
      out.add(GapMatch(job: job, window: tomorrow, isTomorrow: true));
    }
  }
  return out;
}
