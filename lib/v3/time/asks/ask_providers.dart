import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../sync/db/app_database.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../calendar/calendar_day_data.dart';
import '../calendar/calendar_providers.dart';
import '../time_occurrences.dart';
import '../time_page_providers.dart';
import 'ask_data.dart';

/// Every ask of the active home (`LocalTimeAsks`).
final v3TimeAsksProvider = StreamProvider<List<LocalTimeAsk>>((ref) {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null || homeId.isEmpty) return Stream.value(const []);
  final db = ref.watch(appDatabaseProvider);
  return (db.select(
    db.localTimeAsks,
  )..where((t) => t.homeId.equals(homeId))).watch();
});

/// "Keep both" choices, kept on this phone per person (never synced). Each
/// key names a pair of plans at their times (see [keepBothKey]).
class V3KeepBothNotifier extends Notifier<Set<String>> {
  static const String prefsPrefix = 'v3_calendar_keep_both_';

  String _key() => '$prefsPrefix${ref.read(v3TimePeopleProvider).viewerId}';

  @override
  Set<String> build() {
    ref.watch(v3TimePeopleProvider.select((p) => p.viewerId));
    _hydrate();
    return const <String>{};
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_key());
      if (raw != null) state = {...state, ...raw};
    } catch (_) {}
  }

  Future<void> keep(String key) async {
    state = {...state, key};
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key(), state.toList()..sort());
    } catch (_) {}
  }

  Future<void> forget(String key) async {
    state = {...state}..remove(key);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key(), state.toList()..sort());
    } catch (_) {}
  }
}

final v3KeepBothProvider = NotifierProvider<V3KeepBothNotifier, Set<String>>(
  V3KeepBothNotifier.new,
);

/// The waiting asks of the home and the ones to close, from the clock.
final v3AsksNowProvider = Provider<List<LocalTimeAsk>>(
  (ref) => ref.watch(v3TimeAsksProvider).value ?? const <LocalTimeAsk>[],
);

/// The "ANCY ASKED YOU" cards waiting for you, oldest first. Only the first
/// shows; with two asks waiting the second shows after the first is answered.
final v3AskCardsProvider = Provider<List<V3AskCardData>>((ref) {
  final asks = ref.watch(v3AsksNowProvider);
  if (asks.isEmpty) return const [];
  final sources = ref.watch(v3TimeSourcesProvider).value;
  if (sources == null) return const [];
  final people = ref.watch(v3TimePeopleProvider);
  final n = calendarNow(ref);
  final parsed = CalendarParsed.of(sources);
  return [
    for (final a in asksWaitingFor(asks, people.viewerId, n.instant))
      ?computeAskCard(
        ask: a,
        plans: sources.plans,
        routineEvents: sources.routineEvents,
        parsed: parsed,
        people: people,
        zone: n.zone,
        now: n.instant,
      ),
  ];
});

/// The clash card of civil [day] for who is shown, or null.
final v3ClashCardProvider = Provider.family<V3ClashCardData?, DateTime>((
  ref,
  day,
) {
  final inputs = ref.watch(v3CalendarInputsProvider).value;
  if (inputs == null) return null;
  final who = ref.watch(v3CalendarWhoProvider);
  final show = ref.watch(v3CalendarShowProvider);
  if (!show.plans) return null;
  final n = calendarNow(ref);
  final parsed = CalendarParsed.of(inputs.sources);
  final d = civilDate(day);
  final occurrences = occurrencesForDay(
    day: d,
    plans: parsed.plans,
    routines: parsed.routines,
    members: inputs.membersFor(who),
    zone: n.zone,
  );
  return computeClashCard(
    day: d,
    occurrences: occurrences,
    people: inputs.people,
    kept: ref.watch(v3KeepBothProvider),
    asks: ref.watch(v3AsksNowProvider),
    now: n.instant,
  );
});

/// Now and the home's zone, for widgets.
final v3AskClockProvider = Provider<({DateTime instant, CoveTimeZone zone})>(
  calendarNow,
);

/// When this phone last sent Remind Ancy for each ask (PROPOSED 5), kept on
/// this phone only (never synced): at most one reminder an hour per ask.
abstract final class V3AskReminders {
  static const String prefsPrefix = 'v3_ask_reminded_';
  static const Duration gap = Duration(hours: 1);

  /// Whether a reminder for [askId] may go at [now].
  static Future<bool> mayRemind(String askId, DateTime now) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final at = prefs.getInt('$prefsPrefix$askId');
      if (at == null) return true;
      return !now.toUtc().isBefore(
        DateTime.fromMillisecondsSinceEpoch(at, isUtc: true).add(gap),
      );
    } catch (_) {
      return true;
    }
  }

  static Future<void> mark(String askId, DateTime now) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        '$prefsPrefix$askId',
        now.toUtc().millisecondsSinceEpoch,
      );
    } catch (_) {}
  }
}
