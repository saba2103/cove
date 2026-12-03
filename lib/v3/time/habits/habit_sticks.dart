import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../sync/db/app_database.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../habit_maths.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import 'habits_data.dart';

// "Habit sticks" (`V3.7l` item 4, Figma 486:32958): the day a day habit's
// kept days reach 66. Pure rules here; the page and the card are in
// v3_habit_sticks_page.dart.

/// How long the quiet card waits on Time and Habits for a habit that stuck
/// and was not opened (so habits that passed 66 long ago, before v3, never
/// bring it up).
const int kHabitSticksCardDays = 7;

/// One habit that stuck.
@immutable
class HabitSticksMoment {
  final String habitId;
  final String name;

  /// The day the 66th kept day was.
  final DateTime day;

  /// The partner's name, for a habit done with them.
  final String? partnerName;

  /// Of the 66 days, the ones the partner kept too.
  final int together;

  const HabitSticksMoment({
    required this.habitId,
    required this.name,
    required this.day,
    required this.partnerName,
    required this.together,
  });

  /// `habitId|member`: once per habit and person.
  static String seenKey(String habitId, String member) => '$habitId|$member';

  /// "DAY 66 · WED 28 OCT".
  String get eyebrow =>
      'DAY $kHabitSticksDays · ${formatDayMonth(day).toUpperCase()}';

  /// "Morning walk stuck".
  String get title => '$name stuck';

  /// "66 days kept. It's part of your day now."
  static const String line =
      '$kHabitSticksDays days kept. It’s part of your day now.';

  /// "Ancy kept 58 of them with you." (the frame says "walked", the Morning
  /// walk's own verb; a habit has no verb of its own, so "kept").
  String? get footer => partnerName == null
      ? null
      : '$partnerName kept $together of them with you.';
}

/// When [habit] stuck for [member], or null (week habits never do).
HabitSticksMoment? habitSticksMoment({
  required LocalHabit row,
  required String member,
  required V3TimePeople people,
  required DateTime today,
  required HabitKeeps keeps,
}) {
  final h = HabitInput.fromRow(row);
  if (h == null || !h.isDayHabit || !h.isFor(member)) return null;
  final t = civilDate(today);
  final kept = keeps
      .dates(h.id, member)
      .where((d) => !d.isAfter(t) && h.isDueOn(d))
      .toList();
  if (kept.length < kHabitSticksDays) return null;
  final first66 = kept.sublist(0, kHabitSticksDays);
  final partner = member == people.viewerId
      ? people.partnerId
      : people.viewerId;
  final withPartner = h.withBoth && partner != null;
  final name = member == people.viewerId ? people.partnerName : null;
  return HabitSticksMoment(
    habitId: h.id,
    name: h.name,
    day: first66.last,
    partnerName: withPartner ? (name ?? 'Your partner') : null,
    together: withPartner
        ? first66.where((d) => keeps.kept(h.id, partner, d)).length
        : 0,
  );
}

/// The habit that stuck for [member] and waits as the quiet card: the 66th
/// day within [kHabitSticksCardDays] and not yet opened. The earliest first.
HabitSticksMoment? pendingHabitSticks({
  required V3TimeSources sources,
  required V3TimePeople people,
  required String member,
  required DateTime today,
  required Set<String> seen,
}) {
  final t = civilDate(today);
  final keeps = HabitKeeps.fromCheckins(sources.checkins);
  HabitSticksMoment? best;
  for (final row in sources.habits) {
    if (row.stoppedAt != null) continue;
    if (seen.contains(HabitSticksMoment.seenKey(row.id, member))) continue;
    final m = habitSticksMoment(
      row: row,
      member: member,
      people: people,
      today: t,
      keeps: keeps,
    );
    if (m == null || daysBetween(m.day, t) >= kHabitSticksCardDays) continue;
    if (best == null || m.day.isBefore(best.day)) best = m;
  }
  return best;
}

/// The moment a keep on [today] makes, when it is the 66th: what opens the
/// page right after the tap on the Habits page.
HabitSticksMoment? habitSticksAfterKeep({
  required V3TimeSources sources,
  required V3TimePeople people,
  required LocalHabit row,
  required DateTime today,
}) {
  final t = civilDate(today);
  final member = people.viewerId;
  final keeps = HabitKeeps.fromCheckins([
    ...sources.checkins,
    LocalHabitCheckin(
      id: '${row.id}-${isoDate(t)}-$member',
      homeId: row.homeId,
      habitId: row.id,
      checkinDate: isoDate(t),
      memberId: member,
      createdAt: t,
    ),
  ]);
  final m = habitSticksMoment(
    row: row,
    member: member,
    people: people,
    today: t,
    keeps: keeps,
  );
  return (m != null && m.day == t) ? m : null;
}

// ---------------------------------------------------------------------------
// Opened, kept on this phone
// ---------------------------------------------------------------------------

/// Habit sticks pages already opened on this phone ([HabitSticksMoment.seenKey]).
class V3HabitSticksSeenNotifier extends Notifier<Set<String>> {
  static const String prefKeyPrefix = 'v3_habit_sticks_seen_';
  static final Map<String, Set<String>> _cache = <String, Set<String>>{};

  static void resetTestState() => _cache.clear();

  @override
  Set<String> build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    unawaited(_hydrate(homeId));
    return _cache[homeId] ?? const <String>{};
  }

  Future<void> _hydrate(String homeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('$prefKeyPrefix$homeId');
      final merged = Set<String>.unmodifiable({...?_cache[homeId], ...?saved});
      _cache[homeId] = merged;
      if (ref.mounted && state.length != merged.length) state = merged;
    } catch (_) {}
  }

  Future<void> markSeen(String key) async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final next = Set<String>.unmodifiable({...(_cache[homeId] ?? state), key});
    _cache[homeId] = next;
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('$prefKeyPrefix$homeId', next.toList());
    } catch (_) {}
  }
}

final v3HabitSticksSeenProvider =
    NotifierProvider<V3HabitSticksSeenNotifier, Set<String>>(
      V3HabitSticksSeenNotifier.new,
    );
