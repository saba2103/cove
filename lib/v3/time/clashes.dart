import 'package:flutter/foundation.dart' show immutable;

import 'free_together.dart';
import 'time_occurrences.dart';

/// Clashes (`V3.7b` item 3), used by Add plan and the Day page.
///
/// A clash is two plans that overlap for the same person, or a plan for both
/// that overlaps either person's plan. A routine never clashes; it only takes
/// free time. All-day plans (big days) never clash.

/// The people in [o] out of [household].
Set<String> peopleIn(String owner, List<String> household) =>
    owner == kOwnerBoth ? household.toSet() : <String>{owner};

/// Two plans that overlap for at least one person.
@immutable
class Clash {
  final TimeOccurrence first;
  final TimeOccurrence second;

  /// Who is double-booked.
  final Set<String> people;

  const Clash({
    required this.first,
    required this.second,
    required this.people,
  });
}

bool _overlaps(TimeOccurrence a, TimeOccurrence b, DateTime ref) =>
    a.startOn(ref) < b.endOn(ref) && b.startOn(ref) < a.endOn(ref);

/// Clashes touching civil [day], first by start. [occurrences] must cover
/// [day] (see [occurrencesForDay]). The Day page shows the first.
List<Clash> clashesOnDay({
  required DateTime day,
  required List<TimeOccurrence> occurrences,
  required List<String> household,
}) {
  final d = civilDate(day);
  final plans =
      occurrences
          .where((o) => o.isPlan && !o.isAllDay && o.spanOn(d) != null)
          .toList()
        ..sort((a, b) => a.startOn(d).compareTo(b.startOn(d)));
  final out = <Clash>[];
  for (var i = 0; i < plans.length; i++) {
    for (var j = i + 1; j < plans.length; j++) {
      final a = plans[i];
      final b = plans[j];
      if (!_overlaps(a, b, d)) continue;
      final shared = peopleIn(
        a.owner,
        household,
      ).intersection(peopleIn(b.owner, household));
      if (shared.isEmpty) continue;
      out.add(Clash(first: a, second: b, people: shared));
    }
  }
  return out;
}

/// A plan being added or moved.
@immutable
class ProposedPlan {
  /// Civil date it starts on.
  final DateTime day;

  /// Wall minutes from [day]'s midnight; [endMinute] may pass 1440.
  final int startMinute;
  final int endMinute;

  /// [kOwnerBoth] or a member id.
  final String owner;

  /// The plan being edited, so it never clashes with itself.
  final String? planId;

  const ProposedPlan({
    required this.day,
    required this.startMinute,
    required this.endMinute,
    this.owner = kOwnerBoth,
    this.planId,
  });

  int get lengthMinutes => endMinute - startMinute;
}

/// What Add plan shows on Save.
@immutable
class ProposedPlanCheck {
  /// Plans it overlaps, by start.
  final List<TimeOccurrence> clashesWith;

  /// Who is busy then: both, you, or Ancy.
  final Set<String> busyPeople;

  /// The nearest free windows that fit it, in date order
  /// (`Fri 23 · 5:30 to 7:30 PM`); "Move it to" takes a window's start.
  final List<FreeWindow> nearestFree;

  const ProposedPlanCheck({
    required this.clashesWith,
    required this.busyPeople,
    required this.nearestFree,
  });

  bool get hasClash => clashesWith.isNotEmpty;
}

/// Checks [proposal] against [plans] and suggests nearby free windows for its
/// people from today (or 3 days before it) to [searchDaysAfter] days after it.
ProposedPlanCheck checkProposedPlan({
  required ProposedPlan proposal,
  required List<PlanInput> plans,
  required List<RoutineInput> routines,
  required List<String> household,
  required DateTime now,
  CoveTimeZone zone = CoveTimeZone.device,
  int searchDaysAfter = 6,
  int maxSuggestions = 4,
}) {
  final day = civilDate(proposal.day);
  final others = plans
      .where((p) => p.id != proposal.planId)
      .toList(growable: false);
  final people = peopleIn(proposal.owner, household);

  final near = occurrencesBetween(
    from: addDays(day, -1),
    toExclusive: addDays(day, 2),
    plans: others,
    zone: zone,
  );
  final clashes = <TimeOccurrence>[];
  final busy = <String>{};
  for (final o in near) {
    if (o.isAllDay) continue;
    if (!(o.startOn(day) < proposal.endMinute &&
        proposal.startMinute < o.endOn(day))) {
      continue;
    }
    final shared = peopleIn(o.owner, household).intersection(people);
    if (shared.isEmpty) continue;
    clashes.add(o);
    busy.addAll(shared);
  }
  if (clashes.isEmpty) {
    return const ProposedPlanCheck(
      clashesWith: <TimeOccurrence>[],
      busyPeople: <String>{},
      nearestFree: <FreeWindow>[],
    );
  }

  final today = civilDate(zone.toWall(now));
  var from = addDays(day, -3);
  if (from.isBefore(today)) from = today;
  final last = addDays(day, searchDaysAfter);
  final days = daysBetween(from, last) + 1;
  final candidates = <FreeWindow>[
    if (days > 0)
      for (final fd in freeDaysBetween(
        now: now,
        from: from,
        days: days,
        plans: others,
        routines: routines,
        members: people,
        zone: zone,
        minMinutes: proposal.lengthMinutes < kFreeTogetherMinMinutes
            ? kFreeTogetherMinMinutes
            : proposal.lengthMinutes,
      ))
        ...fd.windows,
  ];
  int distance(FreeWindow w) =>
      (daysBetween(day, w.day!) * kMinutesPerDay +
              w.displayStartMinutes -
              proposal.startMinute)
          .abs();
  candidates.sort((a, b) => distance(a).compareTo(distance(b)));
  final chosen = candidates.take(maxSuggestions).toList()
    ..sort((a, b) {
      final c = a.day!.compareTo(b.day!);
      return c != 0 ? c : a.rawStartMinutes.compareTo(b.rawStartMinutes);
    });
  return ProposedPlanCheck(
    clashesWith: clashes,
    busyPeople: busy,
    nearestFree: chosen,
  );
}
