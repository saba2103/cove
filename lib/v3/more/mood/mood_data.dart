import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../../sync/db/app_database.dart';
import '../../view/v3_view.dart';

// Pure maths of the Mood check-in (`V3.8e`, Figma 486:33228). No widgets, no
// database: the page and the tests read the same functions.

/// The five faces, level 1 to 5 (handoff `MoodEntry.level`).
const List<String> kMoodLevelNames = ['Low', 'Meh', 'Okay', 'Good', 'Great'];

/// An entry that has words but no face yet (the line or a good thing was
/// written first). It is never shared and never drawn as a dot.
const int kMoodNoLevel = 0;

/// The feelings chips, in the handoff prototype's order
/// (`03-prototype/src/wave2.js`, `SCREENS.moodDay`). The frame shows the first
/// four and the edge of a fifth.
const List<String> kMoodFeelings = [
  'Calm',
  'Grateful',
  'Motivated',
  'Tired',
  'Loved',
  'Stressed',
  'Anxious',
  'Proud',
];

/// The longest voice note, in seconds.
const int kMoodVoiceMaxSeconds = 60;

/// A photo is shrunk to this long side before it is kept.
const double kMoodPhotoMaxSide = 2000;

bool moodHasLevel(int level) => level >= 1 && level <= 5;

String moodLevelName(int level) =>
    moodHasLevel(level) ? kMoodLevelNames[level - 1] : '';

/// The face for a slider position: 0-19 Low, 20-39 Meh, 40-59 Okay,
/// 60-79 Good, 80-100 Great.
int moodLevelForFine(int fine) => (fine.clamp(0, 100) ~/ 20 + 1).clamp(1, 5);

/// The slider position a face tap sets: the middle of its fifth (Good is 70).
int moodFineForLevel(int level) => level.clamp(1, 5) * 20 - 10;

/// "Good, 70 out of 100", the one screen-reader value of faces and ruler.
String moodControlValue(int level, int fine) => moodHasLevel(level)
    ? '${moodLevelName(level)}, $fine out of 100'
    : 'Not chosen';

/// `2026-10-21`.
String moodDateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime moodDay(DateTime d) => DateTime(d.year, d.month, d.day);

/// The entry id for a person and day. One entry per person per day, so both
/// phones and a restore agree on it.
String moodEntryId(String memberId, String dateKey) =>
    'mood_${memberId}_$dateKey';

List<String> decodeMoodFeelings(String raw) {
  try {
    final v = jsonDecode(raw);
    if (v is! List) return const [];
    return [
      for (final f in v)
        if (f is String) f,
    ];
  } on FormatException {
    return const [];
  }
}

/// Feelings in chip order (unknown words last, as they came).
List<String> orderedMoodFeelings(Iterable<String> picked) {
  final set = picked.toSet();
  return [
    for (final f in kMoodFeelings)
      if (set.contains(f)) f,
    for (final f in picked)
      if (!kMoodFeelings.contains(f)) f,
  ];
}

/// `a`, `a and b`, `a, b and c`.
String joinMoodWords(List<String> words) {
  if (words.isEmpty) return '';
  if (words.length == 1) return words.single;
  return '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';
}

/// "Ancy felt calm and grateful today." Only for an entry the partner shared
/// today; null otherwise. With no feelings it names the face.
String? moodPartnerLine(String partnerName, LocalMoodEntry? entry) {
  if (entry == null || !entry.isShared) return null;
  final feelings = orderedMoodFeelings(decodeMoodFeelings(entry.feelingsJson));
  final words = feelings.isNotEmpty
      ? joinMoodWords([for (final f in feelings) f.toLowerCase()])
      : moodLevelName(entry.level).toLowerCase();
  if (words.isEmpty) return null;
  return '$partnerName felt $words today.';
}

/// The sub-line under "Mood" in a person's view (`V3.15f`, prototype
/// `mdHome`): "Saba's week"; null in Together (the page keeps the date).
String? moodViewSub(
  V3View view, {
  required String viewerName,
  required String partnerName,
}) => switch (view) {
  V3View.together => null,
  V3View.viewer => "$viewerName's week",
  V3View.partner => "$partnerName's week",
};

/// The words after "Saved ·" and the day view's date (entry 48: "just you").
String moodShareWords({required bool shared, required String partnerName}) =>
    shared ? 'shared with $partnerName' : 'just you';

/// Who sees a day, by the **Just me** switch (`V3.19g`, entry 48; prototype
/// `wave8.js` `MDD.priv`). A new day is shared unless Just me is on.
abstract final class MoodJustMeCopy {
  static const String title = 'Just me';

  /// The switch on; also the line under the sheet's title and the day
  /// view's foot line for a private day.
  static const String on = 'Only you see this day.';

  /// The switch off.
  static String off(String partnerName) =>
      'Off, so $partnerName sees it once you save.';

  /// Under "How was today?" with the switch off (Figma 692:43455).
  static String addLine(String partnerName) =>
      '$partnerName sees it once you save.';

  /// Under Edit's title with the switch off (prototype `SHEETS.addMood`).
  static String editLine(String partnerName) =>
      '$partnerName sees the change right away.';

  /// The toast after Save mood (prototype `ACT.mdSave`).
  static String savedShared(String partnerName) =>
      'Saved. $partnerName can see it now';
  static const String savedJustMe = 'Saved. Only you see it';

  /// The join page's Mood words (V3.20d, PROPOSED 9): the frame says Mood
  /// stays private until shared, which was true before V3.19g; a new day
  /// is shared unless Just me is on.
  // NO-FRAME: the join page's Mood line (PROPOSED 9, Ancy confirms).
  static const String joinLine = 'Mood is shared unless $title is on.';

  /// The photo and voice note lines with the switch on (`V3.18i`).
  static const String staysHere = 'It stays on this phone.';
}

/// The line at the foot of the page.
String moodFootLine({required bool todayShared}) =>
    todayShared ? 'Only you two see this.' : 'Only you see this.';

const List<String> _weekdayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const List<String> _weekdayShort = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

String moodDayLetter(DateTime d) => _weekdayLetters[d.weekday - 1];
String moodDayShort(DateTime d) => _weekdayShort[d.weekday - 1];

/// One dot of "This week": a level, or none.
@immutable
class MoodDot {
  final DateTime day;

  /// 1 to 5, or null when there is nothing to show.
  final int? level;

  const MoodDot(this.day, this.level);

  @override
  bool operator ==(Object other) =>
      other is MoodDot && other.day == day && other.level == level;

  @override
  int get hashCode => Object.hash(day, level);
}

/// "This week" (`V3.8e` item 7): the seven days ending today, your dots and
/// your partner's shared dots, and the word they mostly were.
@immutable
class MoodWeek {
  final List<DateTime> days;
  final List<MoodDot> you;

  /// Empty when there is no partner in the home.
  final List<MoodDot> partner;

  /// The level seen most often across both rows, or null with no dots.
  final int? mostly;

  const MoodWeek({
    required this.days,
    required this.you,
    required this.partner,
    required this.mostly,
  });

  bool get isEmpty =>
      you.every((d) => d.level == null) &&
      partner.every((d) => d.level == null);

  @override
  bool operator ==(Object other) =>
      other is MoodWeek &&
      listEquals(other.days, days) &&
      listEquals(other.you, you) &&
      listEquals(other.partner, partner) &&
      other.mostly == mostly;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(days),
    Object.hashAll(you),
    Object.hashAll(partner),
    mostly,
  );
}

/// The most frequent level; a tie goes to the lower level (the prototype's
/// `indexOf(max)`), so the page never sounds better than the week was.
int? moodMostly(Iterable<int> levels) {
  final counts = List<int>.filled(5, 0);
  for (final l in levels) {
    if (moodHasLevel(l)) counts[l - 1]++;
  }
  var best = -1;
  for (var i = 0; i < 5; i++) {
    if (counts[i] > 0 && (best < 0 || counts[i] > counts[best])) best = i;
  }
  return best < 0 ? null : best + 1;
}

/// Builds "This week" from the entries on this phone. A partner's entry
/// counts only while it is shared; a private one shows as "Not shared".
MoodWeek buildMoodWeek({
  required List<LocalMoodEntry> entries,
  required String viewerId,
  required String? partnerId,
  required DateTime today,
}) {
  final end = moodDay(today);
  final days = [
    for (var i = 6; i >= 0; i--) DateTime(end.year, end.month, end.day - i),
  ];
  final mine = <String, int>{};
  final theirs = <String, int>{};
  for (final e in entries) {
    if (!moodHasLevel(e.level)) continue;
    if (e.memberId == viewerId) {
      mine[e.date] = e.level;
    } else if (partnerId != null && e.memberId == partnerId && e.isShared) {
      theirs[e.date] = e.level;
    }
  }
  final you = [for (final d in days) MoodDot(d, mine[moodDateKey(d)])];
  final partner = partnerId == null
      ? const <MoodDot>[]
      : [for (final d in days) MoodDot(d, theirs[moodDateKey(d)])];
  return MoodWeek(
    days: days,
    you: you,
    partner: partner,
    mostly: moodMostly([
      for (final d in [...you, ...partner])
        if (d.level != null) d.level!,
    ]),
  );
}

/// What a person can write on one day's entry, held by the page between
/// saves. [level] is [kMoodNoLevel] until a face is chosen.
@immutable
class MoodDraft {
  final int level;
  final int fine;
  final List<String> feelings;
  final String line;
  final List<String> goodThings;
  final bool shared;

  const MoodDraft({
    this.level = kMoodNoLevel,
    this.fine = 0,
    this.feelings = const [],
    this.line = '',
    this.goodThings = const ['', '', ''],
    this.shared = false,
  });

  factory MoodDraft.fromEntry(LocalMoodEntry e, List<LocalGoodThing> goods) {
    final g = ['', '', ''];
    for (final t in goods) {
      if (t.position >= 1 && t.position <= 3) g[t.position - 1] = t.body;
    }
    return MoodDraft(
      level: e.level,
      fine: e.fine,
      feelings: decodeMoodFeelings(e.feelingsJson),
      line: e.line ?? '',
      goodThings: g,
      shared: e.isShared,
    );
  }

  bool get hasLevel => moodHasLevel(level);

  /// Anything written at all (so there is something to save).
  bool get isBlank =>
      !hasLevel &&
      feelings.isEmpty &&
      line.trim().isEmpty &&
      goodThings.every((g) => g.trim().isEmpty);

  MoodDraft copyWith({
    int? level,
    int? fine,
    List<String>? feelings,
    String? line,
    List<String>? goodThings,
    bool? shared,
  }) => MoodDraft(
    level: level ?? this.level,
    fine: fine ?? this.fine,
    feelings: feelings ?? this.feelings,
    line: line ?? this.line,
    goodThings: goodThings ?? this.goodThings,
    shared: shared ?? this.shared,
  );

  /// The row to save for [memberId] on [dateKey]. A draft with no face is
  /// always private: a shared entry needs a level.
  LocalMoodEntry toEntry({
    required String homeId,
    required String memberId,
    required String dateKey,
    required DateTime createdAt,
    required DateTime now,
  }) => LocalMoodEntry(
    id: moodEntryId(memberId, dateKey),
    homeId: homeId,
    memberId: memberId,
    date: dateKey,
    level: level,
    fine: hasLevel ? fine : 0,
    feelingsJson: jsonEncode(orderedMoodFeelings(feelings)),
    line: line.trim().isEmpty ? null : line,
    isShared: shared && hasLevel,
    createdAt: createdAt,
    updatedAt: now,
  );
}
