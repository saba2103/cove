import 'package:flutter/foundation.dart' show immutable;
import 'package:shared_preferences/shared_preferences.dart';

import 'db/app_database.dart';

// The privacy switches (`V3.20g`, decision 8, PROPOSED 4 and 5): what this
// phone stops sending. A switch is a preference on this phone only. Off means
// a new spend or savings put-in that is yours is saved here, marked unshared
// (`LocalUnsharedEntries`, schema v24) and never written to the outbox; its
// later edits and its delete stay here too. Nothing already shared changes.

/// The four switches on Privacy.
enum ShareKind {
  spends,
  savings,
  mood,
  habits;

  /// The kind's name in a `share_setting_changed` event.
  String get wire => name;

  static ShareKind? fromWire(Object? raw) {
    for (final k in values) {
      if (k.name == raw) return k;
    }
    return null;
  }
}

/// This phone's four switches. Every switch starts on (today's behaviour).
@immutable
class ShareSwitches {
  static String keyFor(ShareKind kind) => 'cove_v3_share_${kind.name}';

  final bool spends;
  final bool savings;
  final bool mood;
  final bool habits;

  const ShareSwitches({
    this.spends = true,
    this.savings = true,
    this.mood = true,
    this.habits = true,
  });

  bool isOn(ShareKind kind) => switch (kind) {
    ShareKind.spends => spends,
    ShareKind.savings => savings,
    ShareKind.mood => mood,
    ShareKind.habits => habits,
  };

  bool get anyOff => !(spends && savings && mood && habits);

  ShareSwitches withKind(ShareKind kind, bool on) => ShareSwitches(
    spends: kind == ShareKind.spends ? on : spends,
    savings: kind == ShareKind.savings ? on : savings,
    mood: kind == ShareKind.mood ? on : mood,
    habits: kind == ShareKind.habits ? on : habits,
  );

  static Future<ShareSwitches> load([SharedPreferences? prefs]) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      bool read(ShareKind k) => p.getBool(keyFor(k)) ?? true;
      return ShareSwitches(
        spends: read(ShareKind.spends),
        savings: read(ShareKind.savings),
        mood: read(ShareKind.mood),
        habits: read(ShareKind.habits),
      );
    } catch (_) {
      return const ShareSwitches();
    }
  }

  Future<void> save([SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    for (final k in ShareKind.values) {
      await p.setBool(keyFor(k), isOn(k));
    }
    if (anyOff) await markMayHaveUnshared(p);
  }

  /// Set once a switch was ever off on this phone (or a restore brought
  /// unshared entries): only then does Together read the unshared marks.
  static const String mayHaveUnsharedKey = 'cove_v3_share_may_have_unshared';

  static Future<bool> mayHaveUnshared([SharedPreferences? prefs]) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      return p.getBool(mayHaveUnsharedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markMayHaveUnshared([SharedPreferences? prefs]) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      await p.setBool(mayHaveUnsharedKey, true);
    } catch (_) {}
  }

  @override
  bool operator ==(Object other) =>
      other is ShareSwitches &&
      other.spends == spends &&
      other.savings == savings &&
      other.mood == mood &&
      other.habits == habits;

  @override
  int get hashCode => Object.hash(spends, savings, mood, habits);
}

/// The partner's four switches as their `share_setting_changed` events told
/// this phone (kept here only, for V3.20h's notes). A kind never told is
/// absent: an older phone sends nothing, so there is no note.
class PartnerShareStates {
  static String _key(String memberId, ShareKind kind) =>
      'cove_v3_member_share_${memberId}_${kind.name}';
  static String _atKey(String memberId, ShareKind kind) =>
      '${_key(memberId, kind)}_at';

  /// What [memberId]'s phone said, by kind.
  static Future<Map<ShareKind, bool>> load(
    String memberId, [
    SharedPreferences? prefs,
  ]) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      return {
        for (final k in ShareKind.values)
          if (p.getBool(_key(memberId, k)) != null)
            k: p.getBool(_key(memberId, k))!,
      };
    } catch (_) {
      return const {};
    }
  }

  /// Records one change; an older change arriving late never overwrites a
  /// newer one.
  static Future<void> record(
    String memberId,
    ShareKind kind,
    bool on,
    DateTime at, [
    SharedPreferences? prefs,
  ]) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      final ms = at.toUtc().millisecondsSinceEpoch;
      final last = p.getInt(_atKey(memberId, kind));
      if (last != null && last > ms) return;
      await p.setBool(_key(memberId, kind), on);
      await p.setInt(_atKey(memberId, kind), ms);
    } catch (_) {}
  }
}

/// Decides, inside the write transaction and before the record is applied,
/// whether an event stays on this phone.
class ShareGate {
  /// The small silent event a switch change writes: `{kind, on}` only.
  static const String settingChangedEvent = 'share_setting_changed';

  static const Set<String> _spendEvents = {
    'expense_logged',
    'expense_updated',
    'expense_deleted',
  };
  static const Set<String> _savingEvents = {
    'saving_entry_upserted',
    'saving_entry_deleted',
  };

  /// The switch that governs [eventType], or null (money, plans and the
  /// rest are never held back).
  static ShareKind? kindOf(String eventType) {
    if (_spendEvents.contains(eventType)) return ShareKind.spends;
    if (_savingEvents.contains(eventType)) return ShareKind.savings;
    return null;
  }

  /// True when the event must not reach the outbox. Marks a new entry of
  /// yours made with its switch off. An entry already marked stays here for
  /// every later edit and its delete, whatever the switch says now.
  static Future<bool> withhold(
    AppDatabase db, {
    required String homeId,
    required ShareKind kind,
    required String eventType,
    required Map<String, dynamic> payload,
    required String actorId,
    required ShareSwitches switches,
  }) async {
    final id = payload['id'];
    if (id is! String || id.isEmpty) return false;
    if (await db.isUnsharedEntry(id)) return true;
    if (switches.isOn(kind)) return false;
    if (eventType.endsWith('_deleted')) return false;
    // A restore of something that was shared and deleted stays shared.
    if (await db.isTombstoned(id)) return false;
    switch (kind) {
      case ShareKind.spends:
        if (await db.getExpenseById(id) != null) return false;
        final paidBy = payload['paid_by'];
        if (paidBy is String && paidBy.isNotEmpty && paidBy != actorId) {
          return false;
        }
      case ShareKind.savings:
        final existing = await (db.select(
          db.localSavingEntries,
        )..where((t) => t.id.equals(id))).getSingleOrNull();
        if (existing != null) return false;
        if (payload['source'] != 'one_time') return false;
        final who = payload['put_in_by'];
        if (who != 'you' && who != 'ancy') return false;
        final home = await (db.select(
          db.localHomes,
        )..where((t) => t.id.equals(homeId))).getSingleOrNull();
        final viewerIsCreator = home == null || home.createdBy == actorId;
        if ((who == 'you') != viewerIsCreator) return false;
      case ShareKind.mood:
      case ShareKind.habits:
        return false;
    }
    await db.markUnsharedEntry(id: id, homeId: homeId, kind: kind.wire);
    return true;
  }
}
