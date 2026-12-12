import 'package:flutter/foundation.dart' show immutable;

import '../../../sync/db/app_database.dart';
import '../clashes.dart';
import '../free_together.dart' show FreeWindow;
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart' show V3TimePeople;
import '../calendar/calendar_day_data.dart' show CalendarParsed, monthShort;
import '../sheets/time_sheet_data.dart' show routineFrequencyLabel;

// Asks (`V3.7h`): "Ancy asked you", "Ask Ancy" from a clash, and the
// hand-over asks that V3.7j's sheet creates. Pure Dart: providers pass rows in.
//
// One ask kind on the wire (`plan`) covers two cases, told apart by whose plan
// it is about:
// - join: the plan is the asker's own (owner = fromMember). "I'm in" makes it
//   a plan for both.
// - move: the plan is the person asked's own (owner = toMember). "I'm in"
//   moves it to the proposed time.
// Until the person asked says yes, their calendar is never changed.

enum V3AskType { join, move, handover }

const String kAskWaiting = 'waiting';
const String kAskAccepted = 'accepted';
const String kAskDeclined = 'declined';
const String kAskClosed = 'closed';

/// What [ask] asks for, given the plans on this phone.
V3AskType askTypeOf(LocalTimeAsk ask, Map<String, LocalCalendarEvent> plans) {
  if (ask.kind == 'handover') return V3AskType.handover;
  final plan = plans[ask.subjectId];
  return plan != null && plan.owner == ask.toMember
      ? V3AskType.move
      : V3AskType.join;
}

/// The moment an ask stops making sense: the proposed start. A "From now on"
/// hand-over has no time and never goes stale.
DateTime? askStaleAt(LocalTimeAsk ask) => ask.proposedStart;

/// A waiting ask whose time has passed. It closes by itself, with no alarm.
bool askIsStale(LocalTimeAsk ask, DateTime now) {
  if (ask.status != kAskWaiting) return false;
  final at = askStaleAt(ask);
  return at != null && !at.isAfter(now);
}

int _byCreated(LocalTimeAsk a, LocalTimeAsk b) {
  final c = a.createdAt.compareTo(b.createdAt);
  return c != 0 ? c : a.id.compareTo(b.id);
}

/// Asks waiting for [member] to answer, oldest first. Only the first shows.
List<LocalTimeAsk> asksWaitingFor(
  List<LocalTimeAsk> asks,
  String member,
  DateTime now,
) =>
    asks
        .where(
          (a) =>
              a.status == kAskWaiting &&
              a.toMember == member &&
              !askIsStale(a, now),
        )
        .toList()
      ..sort(_byCreated);

/// The waiting ask [member] sent about [subjectId], if any (the plan sheet
/// shows "Waiting for Ancy"; the clash card shows "Asked Ancy to move it.").
LocalTimeAsk? askSentAbout(
  List<LocalTimeAsk> asks,
  String subjectId,
  String member,
  DateTime now,
) {
  for (final a in asks) {
    if (a.subjectId == subjectId &&
        a.fromMember == member &&
        a.status == kAskWaiting &&
        !askIsStale(a, now)) {
      return a;
    }
  }
  return null;
}

/// Waiting asks to close because their time has passed.
List<LocalTimeAsk> staleAsks(List<LocalTimeAsk> asks, DateTime now) =>
    asks.where((a) => askIsStale(a, now)).toList()..sort(_byCreated);

// =============================================================================
// The "ANCY ASKED YOU" card (486:30203)
// =============================================================================

enum V3AskFreeWords { bothFree, busy, none }

@immutable
class V3AskCardData {
  final LocalTimeAsk ask;
  final V3AskType type;

  /// `ANCY ASKED YOU`.
  final String label;

  /// The plan's or routine's name.
  final String title;

  /// `Thu 22 Oct · 8 PM`, or null for a hand-over with no time.
  final String? when;

  final V3AskFreeWords freeWords;

  /// What the person asked has then (`Gym`), for [V3AskFreeWords.busy].
  final String? busyWith;

  /// A move or a hand-over (change 54, 692:42218 and 692:42274): the ask as
  /// one question (`Move Movie night to Sat, 7 PM?`). Null for a join ask,
  /// which keeps 486:30203's name and time.
  final String? question;

  /// The line under [question]; null when there is nothing to say.
  final String? line;

  /// `I’m in`, `Move it`, `Take it`.
  final String yesLabel;

  /// `Not this time`, `Keep Fri`, `Can’t today`.
  final String noLabel;

  /// The toasts after a move or a hand-over is answered (prototype
  /// `askAns`); null for a join ask, which keeps its own.
  final String? yesToast;
  final String? noToast;

  const V3AskCardData({
    required this.ask,
    required this.type,
    required this.label,
    required this.title,
    required this.when,
    required this.freeWords,
    this.busyWith,
    this.question,
    this.line,
    this.yesLabel = 'I’m in',
    this.noLabel = 'Not this time',
    this.yesToast,
    this.noToast,
  });

  /// `You're both free` or `You have Gym then.`; null for none.
  String? get freeLine => switch (freeWords) {
    V3AskFreeWords.bothFree => 'You’re both free',
    V3AskFreeWords.busy => 'You have $busyWith then.',
    V3AskFreeWords.none => null,
  };

  /// What a screen reader says for the card: one sentence, then the two
  /// actions read as buttons.
  String get semantics {
    final who = label.toLowerCase().replaceFirstMapped(
      RegExp(r'^\w'),
      (m) => m[0]!.toUpperCase(),
    );
    final q = question;
    if (q != null) return [who, q, ?line].join(', ');
    return [who, title, ?when, ?freeLine].join(', ');
  }
}

/// `Sat` for a civil date.
String _weekday(DateTime day) => formatDayShort(day).split(' ').first;

/// `Sat, 7 PM` for the instant [at].
String askDayClock(DateTime at, CoveTimeZone zone) {
  final w = zone.toWall(at);
  return '${_weekday(civilDate(w))}, ${formatClock(w.hour * 60 + w.minute)}';
}

/// `Thu 22 Oct` for a civil date.
String formatDayMonth(DateTime day) =>
    '${formatDayShort(day).split(' ').first} ${day.day} ${monthShort(day.month)}';

/// `Thu 22 Oct · 8 PM` for the instant [start].
String askWhenLabel(DateTime start, CoveTimeZone zone) {
  final w = zone.toWall(start);
  return '${formatDayMonth(civilDate(w))} · ${formatClock(w.hour * 60 + w.minute)}';
}

/// The first plan or routine of [member] overlapping `[start, end)`, leaving
/// out [exceptId] (the plan or routine the ask is about). [ownOnly] skips
/// what [member] shares (a plan for both).
TimeOccurrence? busyAt({
  required CalendarParsed parsed,
  required String member,
  required DateTime start,
  required DateTime end,
  required String exceptId,
  required CoveTimeZone zone,
  bool ownOnly = false,
}) {
  final ws = zone.toWall(start);
  final day = civilDate(ws);
  final s = ws.hour * 60 + ws.minute;
  final e = s + end.difference(start).inMinutes;
  final near = occurrencesBetween(
    from: addDays(day, -1),
    toExclusive: addDays(day, 2),
    plans: parsed.plans.where((p) => p.id != exceptId).toList(),
    routines: parsed.routines.where((r) => r.id != exceptId).toList(),
    members: {member},
    zone: zone,
  );
  for (final o in near) {
    if (o.isAllDay) continue;
    if (ownOnly && o.owner != member) continue;
    if (o.startOn(day) < e && s < o.endOn(day)) return o;
  }
  return null;
}

/// The card for [ask], or null when its plan or routine is not on this phone.
/// [now] tells a hand-over for tonight from one for another day.
V3AskCardData? computeAskCard({
  required LocalTimeAsk ask,
  required List<LocalCalendarEvent> plans,
  required List<LocalRoutineEvent> routineEvents,
  required CalendarParsed parsed,
  required V3TimePeople people,
  required CoveTimeZone zone,
  DateTime? now,
}) {
  final byId = {for (final p in plans) p.id: p};
  final type = askTypeOf(ask, byId);
  String? title;
  if (type == V3AskType.handover) {
    for (final r in routineEvents) {
      if (r.id == ask.subjectId) title = r.title;
    }
  } else {
    title = byId[ask.subjectId]?.title;
  }
  if (title == null) return null;
  final name = ask.fromMember == people.partnerId
      ? (people.partnerName ?? 'Your partner')
      : 'Your partner';

  final start = ask.proposedStart;
  final end = ask.proposedEnd ?? start;
  var words = V3AskFreeWords.none;
  String? busyWith;
  if (start != null && end != null) {
    final mine = busyAt(
      parsed: parsed,
      member: ask.toMember,
      start: start,
      end: end,
      exceptId: ask.subjectId,
      zone: zone,
    );
    if (mine != null) {
      words = V3AskFreeWords.busy;
      busyWith = mine.title;
    } else if (busyAt(
          parsed: parsed,
          member: ask.fromMember,
          start: start,
          end: end,
          exceptId: ask.subjectId,
          zone: zone,
        ) ==
        null) {
      words = V3AskFreeWords.bothFree;
    }
  }
  String? when = start == null ? null : askWhenLabel(start, zone);
  if (when == null && type == V3AskType.handover) {
    // "From now on" (V3.7j): no one date, so when it runs (`Every day · 9 PM`).
    for (final r in parsed.routines) {
      if (r.id == ask.subjectId) {
        when = '${routineFrequencyLabel(r)} · ${formatClock(r.startMinute)}';
      }
    }
  }
  final freeLine = switch (words) {
    V3AskFreeWords.bothFree => 'You’re both free',
    V3AskFreeWords.busy => 'You have $busyWith then.',
    V3AskFreeWords.none => null,
  };
  String? question;
  String? line;
  var yes = 'I’m in';
  var no = 'Not this time';
  String? yesToast;
  String? noToast;
  if (type == V3AskType.move && start != null) {
    // A move (692:42218): "Move Movie night to Sat, 7 PM?", Move it /
    // Keep Fri, and why: what of the asker's sits on the plan now.
    final p = byId[ask.subjectId]!;
    final was = _weekday(civilDate(zone.toWall(p.startTime)));
    question = 'Move $title to ${askDayClock(start, zone)}?';
    yes = 'Move it';
    no = 'Keep $was';
    yesToast = 'Moved to ${askDayClock(start, zone)}. $name gets told';
    // NO-FRAME: the prototype's "Kept on Fri" uses a banned word.
    noToast = '$title stays on $was. $name gets told';
    final theirs = busyAt(
      parsed: parsed,
      member: ask.fromMember,
      start: p.startTime,
      end: p.endTime,
      exceptId: p.id,
      zone: zone,
      ownOnly: true,
    );
    line = theirs == null
        ? freeLine
        : 'It clashes with $name’s ${theirs.title} on $was.';
  } else if (type == V3AskType.handover) {
    // A hand-over (692:42274): "Take Lyla and Cabo's dinner tonight?",
    // Take it / Can't today (PROPOSED 6).
    // NO-FRAME: Can't today's answer on the asker's phone.
    yes = 'Take it';
    no = 'Can’t today';
    noToast = 'Told $name you can’t today';
    // NO-FRAME: on a night other than tonight, and from now on.
    yesToast = 'It’s yours. $name gets told';
    if (start == null) {
      // NO-FRAME: a "From now on" hand-over.
      question = 'Take $title from now on?';
      line = when;
    } else {
      final w = zone.toWall(start);
      final day = civilDate(w);
      final today = now == null ? null : civilDate(zone.toWall(now));
      // NO-FRAME: a hand-over for a night other than tonight.
      question = day == today
          ? 'Take $title tonight?'
          : 'Take $title on ${formatDayMonth(day)}?';
      if (day == today) yesToast = 'It’s yours tonight. $name gets told';
      line = 'It’s at ${formatClock(w.hour * 60 + w.minute)}.';
    }
  }
  return V3AskCardData(
    ask: ask,
    type: type,
    label: '${name.toUpperCase()} ASKED YOU',
    title: title,
    when: when,
    freeWords: words,
    busyWith: busyWith,
    question: question,
    line: line,
    yesLabel: yes,
    noLabel: no,
    yesToast: yesToast,
    noToast: noToast,
  );
}

// =============================================================================
// The clash card (486:31062)
// =============================================================================

enum V3ClashKind {
  /// A plan you are in overlaps one of your partner's own plans.
  partner,

  /// Two of your own plans (yours or for both) overlap.
  own,
}

/// "Keep both" for one pair of plans at their current times. Moving either
/// plan gives a new key, so the choice is forgotten.
String keepBothKey(TimeOccurrence a, TimeOccurrence b) {
  String part(TimeOccurrence o) =>
      '${o.sourceId}@${isoDate(o.day)}T${o.startMinute}-${o.endMinute}';
  final parts = [part(a), part(b)]..sort();
  return parts.join('|');
}

@immutable
class V3ClashCardData {
  final V3ClashKind kind;
  final TimeOccurrence first;
  final TimeOccurrence second;

  /// Wall minute the clash starts at, on the day shown.
  final int minute;

  /// For [V3ClashKind.partner]: the partner's own plan (the one to move).
  final TimeOccurrence? theirs;

  /// For [V3ClashKind.partner]: the plan you are in.
  final TimeOccurrence? ours;

  /// The waiting "move it" ask already sent, if any.
  final LocalTimeAsk? asked;

  /// How many clashes the day has that are not kept.
  final int count;

  final String keepKey;

  const V3ClashCardData({
    required this.kind,
    required this.first,
    required this.second,
    required this.minute,
    required this.keepKey,
    required this.count,
    this.theirs,
    this.ours,
    this.asked,
  });

  /// `CLASH AT 8 PM`.
  String get label => 'CLASH AT ${formatClock(minute)}';

  /// `Ancy has Team dinner then.` / `Asked Ancy to move it.` /
  /// `You have two plans at 8 PM.`
  String title(String partnerName) => switch (kind) {
    V3ClashKind.own => 'You have two plans at ${formatClock(minute)}.',
    V3ClashKind.partner when asked != null => 'Asked $partnerName to move it.',
    V3ClashKind.partner => '$partnerName has ${theirs!.title} then.',
  };

  /// The line under the title; null for your own clash.
  /// Names the partner, never he or she (change 11).
  String? body(String partnerName) => switch (kind) {
    V3ClashKind.own => null,
    V3ClashKind.partner when asked != null =>
      'Cove tells you when $partnerName does.',
    V3ClashKind.partner =>
      'Same time as ${ours!.title}. Ask $partnerName to move it, or keep both.',
  };
}

/// The first clash of civil [day] to show, or null. [occurrences] are the
/// day's occurrences for who is shown; [kept] holds "Keep both" keys.
V3ClashCardData? computeClashCard({
  required DateTime day,
  required List<TimeOccurrence> occurrences,
  required V3TimePeople people,
  required Set<String> kept,
  required List<LocalTimeAsk> asks,
  required DateTime now,
}) {
  final household = [people.viewerId, ?people.partnerId];
  final d = civilDate(day);
  final shown = <V3ClashCardData>[];
  for (final c in clashesOnDay(
    day: d,
    occurrences: occurrences,
    household: household,
  )) {
    final key = keepBothKey(c.first, c.second);
    if (kept.contains(key)) continue;
    final minute = c.second.startOn(d).clamp(0, kMinutesPerDay - 1);
    if (c.people.contains(people.viewerId)) {
      shown.add(
        V3ClashCardData(
          kind: V3ClashKind.own,
          first: c.first,
          second: c.second,
          minute: minute,
          keepKey: key,
          count: 0,
        ),
      );
      continue;
    }
    final partner = people.partnerId;
    if (partner == null) continue;
    TimeOccurrence? theirs;
    TimeOccurrence? ours;
    if (c.first.owner == partner && c.second.involves(people.viewerId)) {
      theirs = c.first;
      ours = c.second;
    } else if (c.second.owner == partner && c.first.involves(people.viewerId)) {
      theirs = c.second;
      ours = c.first;
    }
    if (theirs == null) continue;
    shown.add(
      V3ClashCardData(
        kind: V3ClashKind.partner,
        first: c.first,
        second: c.second,
        minute: minute,
        keepKey: key,
        count: 0,
        theirs: theirs,
        ours: ours,
        asked: askSentAbout(asks, theirs.sourceId, people.viewerId, now),
      ),
    );
  }
  if (shown.isEmpty) return null;
  final f = shown.first;
  return V3ClashCardData(
    kind: f.kind,
    first: f.first,
    second: f.second,
    minute: f.minute,
    keepKey: f.keepKey,
    count: shown.length,
    theirs: f.theirs,
    ours: f.ours,
    asked: f.asked,
  );
}

/// `1 clash`, `2 clashes`.
String clashCountLabel(int n) => '$n ${n == 1 ? 'clash' : 'clashes'}';

/// The nearest free window for [plan] (an occurrence of [owner]'s own plan),
/// as instants, or null when none fits in the next week.
({DateTime start, DateTime end})? nearestMoveFor({
  required TimeOccurrence plan,
  required String owner,
  required CalendarParsed parsed,
  required V3TimePeople people,
  required DateTime now,
  required CoveTimeZone zone,
}) {
  final check = checkProposedPlan(
    proposal: ProposedPlan(
      day: plan.day,
      startMinute: plan.startMinute,
      endMinute: plan.endMinute,
      owner: owner,
      planId: plan.sourceId,
    ),
    // Check against everyone's plans: the move must also clear the clash.
    plans: parsed.plans,
    routines: parsed.routines,
    household: [people.viewerId, ?people.partnerId],
    now: now,
    zone: zone,
    maxSuggestions: 8,
  );
  if (check.nearestFree.isEmpty) return null;
  // Inside a window, the slot closest to the plan's own time: the end of a
  // window before it, the start of a window after it.
  final len = plan.lengthMinutes;
  int slotStart(FreeWindow x) {
    final at = daysBetween(plan.day, x.day!) * kMinutesPerDay;
    final latest = at + x.rawEndMinutes - len;
    final earliest = at + x.displayStartMinutes;
    return plan.startMinute.clamp(
      earliest,
      latest < earliest ? earliest : latest,
    );
  }

  int dist(FreeWindow x) => (slotStart(x) - plan.startMinute).abs();
  final w = check.nearestFree.reduce((a, b) => dist(a) <= dist(b) ? a : b);
  final minute = slotStart(w);
  final wall = plan.day.add(Duration(minutes: minute));
  final start = zone.toInstant(wall);
  return (start: start, end: start.add(Duration(minutes: len)));
}
