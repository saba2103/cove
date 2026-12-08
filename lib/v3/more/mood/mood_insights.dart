import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../../sync/db/app_database.dart';
import '../../time/habit_maths.dart';
import 'mood_data.dart';

// Mood insights (`V3.8f`, Figma 486:33348) as plain values: the last 7 days
// of your check-ins and your partner's shared ones. Pure: the page and the
// tests read the same functions. Nothing here is invented: a part with
// nothing true to say is null or empty and the page leaves it out.

/// Under this many check-ins "Mostly" says "Not enough yet".
const int kMoodInsightsMinCheckIns = 3;

/// "Felt most" lists this many feelings.
const int kMoodFeltMostCount = 4;

/// Ticks in a "Felt most" bar: one per possible check-in in 7 days for two.
const int kMoodFeltTicks = 14;

const List<String> _weekdayLong = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// "3 times", "1 time".
String moodTimesLabel(int n) => n == 1 ? '1 time' : '$n times';

/// "14 CHECK-INS", "1 CHECK-IN".
String moodCheckInsLabel(int n) => n == 1 ? '1 CHECK-IN' : '$n CHECK-INS';

/// "Okay and Good": the level that occurs most, or every level tied for most
/// (a tie is never settled silently). Empty with no check-ins.
List<int> moodMostlyLevels(Iterable<int> levels) {
  final counts = List<int>.filled(5, 0);
  for (final l in levels) {
    if (moodHasLevel(l)) counts[l - 1]++;
  }
  final top = counts.reduce((a, b) => a > b ? a : b);
  if (top == 0) return const [];
  return [
    for (var i = 0; i < 5; i++)
      if (counts[i] == top) i + 1,
  ];
}

/// "Good", "Okay and Good" (sentence case after the first word).
String moodMostlyWords(List<int> levels) {
  final names = [for (final l in levels) moodLevelName(l)];
  if (names.isEmpty) return '';
  return joinMoodWords([
    names.first,
    for (final n in names.skip(1)) n.toLowerCase(),
  ]);
}

/// One row of "Felt most".
@immutable
class MoodFelt {
  final String feeling;
  final int times;
  const MoodFelt(this.feeling, this.times);

  @override
  bool operator ==(Object other) =>
      other is MoodFelt && other.feeling == feeling && other.times == times;

  @override
  int get hashCode => Object.hash(feeling, times);
}

/// One row of "Three good things".
@immutable
class MoodGoodRow {
  final String body;
  final bool mine;
  final DateTime day;
  const MoodGoodRow({
    required this.body,
    required this.mine,
    required this.day,
  });

  @override
  bool operator ==(Object other) =>
      other is MoodGoodRow &&
      other.body == body &&
      other.mine == mine &&
      other.day == day;

  @override
  int get hashCode => Object.hash(body, mine, day);
}

/// The "Stands out" card: the best day, and only what the records say.
@immutable
class MoodStandsOut {
  /// "Saturday was your best day."
  final String title;

  /// "Both Great. Every habit kept."
  final String detail;
  const MoodStandsOut(this.title, this.detail);

  @override
  bool operator ==(Object other) =>
      other is MoodStandsOut && other.title == title && other.detail == detail;

  @override
  int get hashCode => Object.hash(title, detail);
}

@immutable
class MoodInsights {
  final MoodWeek week;
  final int checkIns;

  /// Check-ins at Good or Great.
  final int goodOrGreat;

  /// Empty under [kMoodInsightsMinCheckIns] check-ins.
  final List<int> mostly;
  final List<MoodFelt> feltMost;
  final MoodStandsOut? standsOut;
  final List<MoodGoodRow> goodThings;

  /// Every one of your check-ins this week is shared.
  final bool allMineShared;

  const MoodInsights({
    required this.week,
    required this.checkIns,
    required this.goodOrGreat,
    required this.mostly,
    required this.feltMost,
    required this.standsOut,
    required this.goodThings,
    required this.allMineShared,
  });

  bool get enough => checkIns >= kMoodInsightsMinCheckIns;

  @override
  bool operator ==(Object other) =>
      other is MoodInsights &&
      other.week == week &&
      other.checkIns == checkIns &&
      other.goodOrGreat == goodOrGreat &&
      listEquals(other.mostly, mostly) &&
      listEquals(other.feltMost, feltMost) &&
      other.standsOut == standsOut &&
      listEquals(other.goodThings, goodThings) &&
      other.allMineShared == allMineShared;

  @override
  int get hashCode => Object.hash(
    week,
    checkIns,
    goodOrGreat,
    Object.hashAll(mostly),
    Object.hashAll(feltMost),
    standsOut,
    Object.hashAll(goodThings),
    allMineShared,
  );
}

/// Whether every due day habit of [member] was kept on [day]. False when
/// nothing was due, so "Every habit kept" is never said about no habits.
typedef MoodHabitsKept = bool Function(String member, DateTime day);

/// From the habit rows: every due day habit kept by [member] on a day.
MoodHabitsKept moodHabitsKeptFrom({
  required List<LocalHabit> habits,
  required List<LocalHabitCheckin> checkins,
  required DateTime today,
}) {
  final inputs = [
    for (final h in habits)
      if (HabitInput.fromRow(h) case final HabitInput hi) hi,
  ];
  final keeps = HabitKeeps.fromCheckins(checkins);
  return (member, day) =>
      habitDayLevel(
        habits: inputs,
        member: member,
        day: day,
        today: today,
        keeps: keeps,
      ) ==
      HabitDayLevel.all;
}

/// Builds Mood insights for the seven days ending [today]. A partner's entry
/// counts only while it is shared; an entry with no face never counts.
/// [bestDayOf] names the person whose best day "Stands out" is (the
/// partner's view, `V3.15f`); null says "your".
MoodInsights buildMoodInsights({
  required List<LocalMoodEntry> entries,
  required List<LocalGoodThing> goodThings,
  required String viewerId,
  required String? partnerId,
  required String partnerName,
  required DateTime today,
  MoodHabitsKept? habitsKept,
  String? bestDayOf,
}) {
  final week = buildMoodWeek(
    entries: entries,
    viewerId: viewerId,
    partnerId: partnerId,
    today: today,
  );
  final keys = {for (final d in week.days) moodDateKey(d): d};
  final counted = <LocalMoodEntry>[
    for (final e in entries)
      if (moodHasLevel(e.level) &&
          keys.containsKey(e.date) &&
          (e.memberId == viewerId ||
              (partnerId != null && e.memberId == partnerId && e.isShared)))
        e,
  ];
  final levels = [for (final e in counted) e.level];
  final checkIns = levels.length;

  // Felt most: count, then chip order on a tie.
  final counts = <String, int>{};
  for (final e in counted) {
    for (final f in decodeMoodFeelings(e.feelingsJson).toSet()) {
      counts[f] = (counts[f] ?? 0) + 1;
    }
  }
  final order = orderedMoodFeelings(counts.keys);
  final felt = [for (final f in order) MoodFelt(f, counts[f]!)]
    ..sort((a, b) {
      final c = b.times.compareTo(a.times);
      return c != 0 ? c : order.indexOf(a.feeling) - order.indexOf(b.feeling);
    });

  return MoodInsights(
    week: week,
    checkIns: checkIns,
    goodOrGreat: levels.where((l) => l >= 4).length,
    mostly: checkIns >= kMoodInsightsMinCheckIns
        ? moodMostlyLevels(levels)
        : const [],
    feltMost: felt.take(kMoodFeltMostCount).toList(),
    standsOut: moodStandsOut(
      week: week,
      viewerId: viewerId,
      partnerId: partnerId,
      partnerName: partnerName,
      habitsKept: habitsKept,
      bestDayOf: bestDayOf,
    ),
    goodThings: _goodRows(counted, goodThings, viewerId, keys),
    allMineShared: counted
        .where((e) => e.memberId == viewerId)
        .every((e) => e.isShared),
  );
}

/// The best day of the seven: the highest mean level of that day's dots. Said
/// only when one day is best on its own, at Good or better, and at least two
/// days have check-ins (a best day needs another to be better than).
MoodStandsOut? moodStandsOut({
  required MoodWeek week,
  required String viewerId,
  required String? partnerId,
  required String partnerName,
  MoodHabitsKept? habitsKept,
  String? bestDayOf,
}) {
  final scores = <int, double>{};
  for (var i = 0; i < week.days.length; i++) {
    final dots = [
      week.you[i].level,
      if (week.partner.isNotEmpty) week.partner[i].level,
    ].whereType<int>().toList();
    if (dots.isEmpty) continue;
    scores[i] = dots.reduce((a, b) => a + b) / dots.length;
  }
  if (scores.length < 2) return null;
  final best = scores.values.reduce((a, b) => a > b ? a : b);
  final bestDays = [
    for (final e in scores.entries)
      if (e.value == best) e.key,
  ];
  if (bestDays.length != 1 || best < 4) return null;
  final i = bestDays.single;
  final day = week.days[i];
  final mine = week.you[i].level;
  final theirs = week.partner.isEmpty ? null : week.partner[i].level;

  final String levelWords;
  if (mine != null && theirs != null) {
    levelWords = mine == theirs
        ? 'Both ${moodLevelName(mine)}.'
        : 'You ${moodLevelName(mine)}, $partnerName ${moodLevelName(theirs)}.';
  } else if (mine != null) {
    levelWords = partnerId == null
        ? '${moodLevelName(mine)}.'
        : 'You ${moodLevelName(mine)}.';
  } else {
    levelWords = '$partnerName ${moodLevelName(theirs!)}.';
  }

  final members = [if (mine != null) viewerId, if (theirs != null) ?partnerId];
  final kept = habitsKept != null && members.every((m) => habitsKept(m, day));
  // NO-FRAME: "<day> was Ancy's best day." in the partner's view.
  // PROPOSED (V3.15f): the partner's view names whose best day it was.
  final whose = bestDayOf == null ? 'your' : "$bestDayOf's";
  return MoodStandsOut(
    '${_weekdayLong[day.weekday - 1]} was $whose best day.',
    kept ? '$levelWords Every habit kept.' : levelWords,
  );
}

/// Up to three good things: the newest of each person first, then the next
/// newest of anyone; shown oldest first, as in the frame.
List<MoodGoodRow> _goodRows(
  List<LocalMoodEntry> counted,
  List<LocalGoodThing> goods,
  String viewerId,
  Map<String, DateTime> keys,
) {
  final byEntry = {for (final e in counted) e.id: e};
  final all =
      <(MoodGoodRow, int)>[
        for (final g in goods)
          if (byEntry[g.entryId] case final LocalMoodEntry e
              when g.body.trim().isNotEmpty)
            (
              MoodGoodRow(
                body: g.body.trim(),
                mine: e.memberId == viewerId,
                day: keys[e.date]!,
              ),
              g.position,
            ),
      ]..sort((a, b) {
        final c = b.$1.day.compareTo(a.$1.day);
        return c != 0 ? c : a.$2.compareTo(b.$2);
      });
  final rows = all.map((r) => r.$1).toList();
  final firstMine = rows.indexWhere((r) => r.mine);
  final firstTheirs = rows.indexWhere((r) => !r.mine);
  final picked = <int>{
    if (firstMine >= 0) firstMine,
    if (firstTheirs >= 0) firstTheirs,
  };
  for (var i = 0; i < rows.length && picked.length < 3; i++) {
    picked.add(i);
  }
  return [
    for (var i = rows.length - 1; i >= 0; i--)
      if (picked.contains(i)) rows[i],
  ];
}
