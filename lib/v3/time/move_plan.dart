// Move a plan (V3.14i; change 61, Figma `692:46070`, prototype `P3.move`):
// where each way puts the plan and who is free then, read from the
// calendars. Nothing here writes; the plan moves only when a row is picked.

import '../pickers/picker_maths.dart';
import '../pickers/v3_choice_pickers.dart';
import 'clashes.dart';
import 'time_occurrences.dart';
import 'time_page_data.dart' show V3TimePeople;

/// The words for who is free at a slot: `Both free`, or who has what then
/// (`Ancy has Call with Amma`).
({bool free, String who}) movePlanWho({
  required Set<String> busy,
  required String title,
  required String owner,
  required V3TimePeople people,
}) {
  if (busy.isEmpty) {
    // NO-FRAME: a plan for one person reads "Free".
    return (free: true, who: owner == kOwnerBoth ? 'Both free' : 'Free');
  }
  final partner = people.partnerId;
  final you = busy.contains(people.viewerId);
  final them = partner != null && busy.contains(partner);
  // NO-FRAME: "You have …" and "You both have …" follow the frame's
  // "Ancy has Call with Amma".
  final who = you && them
      ? 'You both have $title'
      : you
      ? 'You have $title'
      : '${people.partnerName ?? 'Ancy'} has $title';
  return (free: false, who: who);
}

/// Later today, Tomorrow same time and This weekend for a plan of [owner]
/// on [day] from [start] for [length] minutes, each with who is free.
List<V3MoveOption> movePlanOptions({
  required String planId,
  required String owner,
  required DateTime day,
  required int start,
  required int length,
  required List<PlanInput> plans,
  List<RoutineInput> routines = const [],
  required V3TimePeople people,
  required DateTime now,
  CoveTimeZone zone = CoveTimeZone.device,
}) {
  final household = [people.viewerId, ?people.partnerId];
  return [
    for (final m in PickerMove.values)
      if (pickerMoveSlot(m, day, start, length) case final slot?)
        _option(
          m,
          slot.day,
          slot.start,
          length: length,
          planId: planId,
          owner: owner,
          plans: plans,
          routines: routines,
          people: people,
          household: household,
          now: now,
          zone: zone,
        ),
  ];
}

V3MoveOption _option(
  PickerMove m,
  DateTime day,
  int start, {
  required int length,
  required String planId,
  required String owner,
  required List<PlanInput> plans,
  required List<RoutineInput> routines,
  required V3TimePeople people,
  required List<String> household,
  required DateTime now,
  required CoveTimeZone zone,
}) {
  final check = checkProposedPlan(
    proposal: ProposedPlan(
      day: day,
      startMinute: start,
      endMinute: start + length,
      owner: owner,
      planId: planId,
    ),
    plans: plans,
    routines: routines,
    household: household,
    now: now,
    zone: zone,
    maxSuggestions: 0,
  );
  final w = movePlanWho(
    busy: check.busyPeople,
    title: check.clashesWith.isEmpty ? '' : check.clashesWith.first.title,
    owner: owner,
    people: people,
  );
  return V3MoveOption(
    move: m,
    day: day,
    start: start,
    who: w.who,
    free: w.free,
  );
}
