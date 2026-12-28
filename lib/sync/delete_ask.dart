import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:shared_preferences/shared_preferences.dart';

import 'db/app_database.dart';

// Delete everything with a partner (`V3.20i`, decision 6, PROPOSED 1): this
// phone asks, the other phone says yes or no, nothing is wiped before yes.
// The three events carry ids and a yes or no, nothing else, and are never
// named in a log line, the activity log or a crash report.

/// The three event kinds.
abstract final class DeleteAskEvents {
  /// The ask: `{ask_id, asker_id, asked_at}` (`asked_at` from `V3.21z`,
  /// milliseconds since the epoch, UTC). The one that notifies (PROPOSED 7).
  static const String asked = 'home_delete_asked';

  /// The answer: `{ask_id, yes}`. Silent.
  static const String answered = 'home_delete_answered';

  /// The asker took it back: `{ask_id}`. Silent.
  static const String cancelled = 'home_delete_cancelled';

  static const Set<String> all = {asked, answered, cancelled};
}

/// One ask to delete everything.
class DeleteAsk {
  final String id;
  final String askerId;
  final DateTime at;

  const DeleteAsk({required this.id, required this.askerId, required this.at});

  /// An ask lives this long, then both phones forget it.
  static const Duration lifetime = Duration(days: 7);

  /// After this the waiting page says the other phone may be older.
  static const Duration olderPhoneAfter = Duration(hours: 1);

  bool isExpiredAt(DateTime now) => !now.isBefore(at.add(lifetime));

  /// The time an arriving ask was made (`V3.21z`): its `asked_at` when that
  /// is an integer (more than a day ahead of [now] counts as [now]); without
  /// one (an alpha.13 phone) the relay's [relayAt] (PROPOSED 5).
  static DateTime askedAt(
    Map<String, dynamic> payload, {
    required DateTime relayAt,
    required DateTime now,
  }) {
    final ms = payload['asked_at'];
    if (ms is! int) return relayAt.toUtc();
    final t = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    return t.isAfter(now.add(const Duration(days: 1))) ? now.toUtc() : t;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'asker': askerId,
    'at': at.toUtc().millisecondsSinceEpoch,
  };

  static DeleteAsk? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'];
    final asker = j['asker'];
    final at = j['at'];
    if (id is! String || asker is! String || at is! int) return null;
    return DeleteAsk(
      id: id,
      askerId: asker,
      at: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DeleteAsk &&
      other.id == id &&
      other.askerId == askerId &&
      other.at == at;

  @override
  int get hashCode => Object.hash(id, askerId, at);
}

/// Where this phone's own ask stands.
enum DeleteAskAnswer { waiting, yes, no }

/// What this phone knows: its own ask ([mine]) and its answer, the other
/// phone's ask ([theirs]), and the ask it is saying yes to ([answeringId]).
class DeleteAskState {
  final DeleteAsk? mine;
  final DeleteAskAnswer answer;
  final DeleteAsk? theirs;
  final String? answeringId;

  /// The message that must be on the relay before this phone wipes (the yes,
  /// or the asker's own ask) is there; a resumed wipe does not send again.
  final bool relayed;

  /// The yes came from the other phone's own ask (both asked at once), not
  /// from its answer: it may not have read this phone's ask yet, so the
  /// home's rows on the server must stay for it (`V3.21ac`).
  final bool bothAsked;

  const DeleteAskState({
    this.mine,
    this.answer = DeleteAskAnswer.waiting,
    this.theirs,
    this.answeringId,
    this.relayed = false,
    this.bothAsked = false,
  });

  static const DeleteAskState none = DeleteAskState();

  bool get isEmpty => mine == null && theirs == null && answeringId == null;

  @override
  bool operator ==(Object other) =>
      other is DeleteAskState &&
      other.mine == mine &&
      other.answer == answer &&
      other.theirs == theirs &&
      other.answeringId == answeringId &&
      other.relayed == relayed &&
      other.bothAsked == bothAsked;

  @override
  int get hashCode =>
      Object.hash(mine, answer, theirs, answeringId, relayed, bothAsked);
}

/// The ask state, kept on this phone only (shared preferences). Every read
/// drops an ask older than [DeleteAsk.lifetime].
class DeleteAskStore {
  /// This phone's store.
  static final DeleteAskStore shared = DeleteAskStore();

  /// Key prefix (tests give each phone its own).
  final String prefix;

  DeleteAskStore({this.prefix = 'cove_v3_delete_ask'});

  String get _mineKey => '${prefix}_mine';
  String get _answerKey => '${prefix}_answer';
  String get _theirsKey => '${prefix}_theirs';
  String get _answeringKey => '${prefix}_answering';
  String get _relayedKey => '${prefix}_relayed';
  String get _bothKey => '${prefix}_both';

  static final StreamController<void> _changes =
      StreamController<void>.broadcast();

  /// Fires after anything in any store changes.
  static Stream<void> get changes => _changes.stream;

  Future<SharedPreferences> _p(SharedPreferences? prefs) async =>
      prefs ?? await SharedPreferences.getInstance();

  DeleteAsk? _read(SharedPreferences p, String key) {
    final raw = p.getString(key);
    if (raw == null) return null;
    try {
      return DeleteAsk.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<DeleteAskState> load([SharedPreferences? prefs]) async {
    try {
      final p = await _p(prefs);
      final now = clock.now();
      var mine = _read(p, _mineKey);
      var theirs = _read(p, _theirsKey);
      var changed = false;
      if (mine != null && mine.isExpiredAt(now)) {
        await p.remove(_mineKey);
        await p.remove(_answerKey);
        await p.remove(_bothKey);
        mine = null;
        changed = true;
      }
      if (theirs != null && theirs.isExpiredAt(now)) {
        await p.remove(_theirsKey);
        theirs = null;
        changed = true;
      }
      var answering = p.getString(_answeringKey);
      if (answering != null && theirs?.id != answering) {
        await p.remove(_answeringKey);
        answering = null;
        changed = true;
      }
      if (changed) _changes.add(null);
      final answer = DeleteAskAnswer.values.firstWhere(
        (a) => a.name == p.getString(_answerKey),
        orElse: () => DeleteAskAnswer.waiting,
      );
      return DeleteAskState(
        mine: mine,
        answer: mine == null ? DeleteAskAnswer.waiting : answer,
        theirs: theirs,
        answeringId: answering,
        relayed: p.getBool(_relayedKey) ?? false,
        bothAsked: mine != null && (p.getBool(_bothKey) ?? false),
      );
    } catch (_) {
      return DeleteAskState.none;
    }
  }

  Future<void> saveMine(DeleteAsk ask, [SharedPreferences? p]) async {
    final prefs = await _p(p);
    await prefs.setString(_mineKey, jsonEncode(ask.toJson()));
    await prefs.setString(_answerKey, DeleteAskAnswer.waiting.name);
    await prefs.remove(_bothKey);
    _changes.add(null);
  }

  Future<void> setAnswer(DeleteAskAnswer answer, [SharedPreferences? p]) async {
    final prefs = await _p(p);
    await prefs.setString(_answerKey, answer.name);
    _changes.add(null);
  }

  Future<void> clearMine([SharedPreferences? p]) async {
    final prefs = await _p(p);
    await prefs.remove(_mineKey);
    await prefs.remove(_answerKey);
    await prefs.remove(_relayedKey);
    await prefs.remove(_bothKey);
    _changes.add(null);
  }

  Future<void> saveTheirs(DeleteAsk ask, [SharedPreferences? p]) async {
    final prefs = await _p(p);
    await prefs.setString(_theirsKey, jsonEncode(ask.toJson()));
    _changes.add(null);
  }

  Future<void> clearTheirs([SharedPreferences? p]) async {
    final prefs = await _p(p);
    await prefs.remove(_theirsKey);
    await prefs.remove(_answeringKey);
    await prefs.remove(_relayedKey);
    _changes.add(null);
  }

  Future<void> markAnswering(String askId, [SharedPreferences? p]) async {
    final prefs = await _p(p);
    await prefs.setString(_answeringKey, askId);
    _changes.add(null);
  }

  Future<void> clearAnswering([SharedPreferences? p]) async {
    final prefs = await _p(p);
    await prefs.remove(_answeringKey);
    await prefs.remove(_relayedKey);
    _changes.add(null);
  }

  /// The message the wipe waits for is on the relay.
  Future<void> markRelayed([SharedPreferences? p]) async {
    final prefs = await _p(p);
    await prefs.setBool(_relayedKey, true);
  }

  /// Forgets everything (the last step of a wipe, before sign out).
  Future<void> clearAll([SharedPreferences? p]) async {
    try {
      final prefs = await _p(p);
      for (final k in [
        _mineKey,
        _answerKey,
        _theirsKey,
        _answeringKey,
        _relayedKey,
        _bothKey,
      ]) {
        await prefs.remove(k);
      }
      _changes.add(null);
    } catch (_) {}
  }

  /// Applies one of the three events (inbound, or this phone's own as it
  /// writes it). This phone's own ask is saved before it is sent, so its own
  /// events change nothing here.
  Future<void> apply({
    required String eventType,
    required Map<String, dynamic> payload,
    required String authorId,
    required DateTime at,
    SharedPreferences? prefs,
  }) async {
    try {
      final askId = payload['ask_id'];
      if (askId is! String || askId.isEmpty) return;
      final p = await _p(prefs);
      final state = await load(p);
      switch (eventType) {
        case DeleteAskEvents.asked:
          if (state.mine?.id == askId || state.theirs?.id == askId) return;
          final asker = payload['asker_id'];
          final now = clock.now();
          final ask = DeleteAsk(
            id: askId,
            askerId: asker is String && asker.isNotEmpty ? asker : authorId,
            at: DeleteAsk.askedAt(payload, relayAt: at, now: now),
          );
          // V3.21z: 7 days old or more: no confirm, nothing kept, no answer.
          if (ask.isExpiredAt(now)) return;
          final mine = state.mine;
          if (mine != null && state.answer == DeleteAskAnswer.waiting) {
            // PROPOSED 8: both asked, so both said yes. The earlier ask
            // stands; the later one needs no confirm.
            await p.setBool(_bothKey, true);
            await setAnswer(DeleteAskAnswer.yes, p);
            return;
          }
          await saveTheirs(ask, p);
        case DeleteAskEvents.answered:
          final mine = state.mine;
          if (mine == null || mine.id != askId || authorId == mine.askerId) {
            return;
          }
          if (state.answer != DeleteAskAnswer.waiting) return;
          final yes = payload['yes'] == true;
          await setAnswer(yes ? DeleteAskAnswer.yes : DeleteAskAnswer.no, p);
        case DeleteAskEvents.cancelled:
          if (state.theirs?.id == askId && state.answeringId != askId) {
            await clearTheirs(p);
          }
      }
    } catch (_) {}
  }
}

/// Takes every ask still waiting in the outbox out once it is 7 days old
/// (`V3.21z`), so it is never sent late. Its time is its `asked_at`, else
/// the time it was queued. Returns how many were taken out.
Future<int> dropExpiredDeleteAsks(AppDatabase db, {DateTime? now}) async {
  final at = (now ?? clock.now()).toUtc();
  final rows = await (db.select(db.localOutboxEvents)..where(
        (t) =>
            t.eventType.equals(DeleteAskEvents.asked) &
            t.syncStatus.equals('savedLocally'),
      ))
      .get();
  var dropped = 0;
  for (final r in rows) {
    Map<String, dynamic> payload = const {};
    try {
      final p = jsonDecode(r.payloadJson);
      if (p is Map<String, dynamic>) payload = p;
    } catch (_) {}
    final asked = DeleteAsk(
      id: '',
      askerId: '',
      at: DeleteAsk.askedAt(payload, relayAt: r.createdAt, now: at),
    );
    if (!asked.isExpiredAt(at)) continue;
    dropped += await (db.delete(db.localOutboxEvents)..where(
          (t) => t.id.equals(r.id) & t.syncStatus.equals('savedLocally'),
        ))
        .go();
  }
  return dropped;
}
