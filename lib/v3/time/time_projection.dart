import 'dart:convert';

import 'package:drift/drift.dart';

import '../../sync/db/app_database.dart';
import 'time_data.dart';

// Applies Cove v3 Time events (`V3.7a`, schema v20) to the local database.
// Called from `LocalStateStoreImpl.applyEvent` inside its transaction, and from
// the v20 upgrade catch-up in `SyncEngineImpl`.

final RegExp _dateKeyPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

int _sec(DateTime d) => d.toUtc().millisecondsSinceEpoch ~/ 1000;

String? _text(Object? raw) {
  if (raw is! String) return null;
  final t = raw.trim();
  return t.isEmpty ? null : t;
}

String? _dateKey(Object? raw) {
  final t = _text(raw);
  return (t != null && _dateKeyPattern.hasMatch(t)) ? t : null;
}

DateTime? _dateTime(Object? raw) {
  final t = _text(raw);
  return t == null ? null : DateTime.tryParse(t)?.toUtc();
}

/// A non-negative whole number of minutes, or null.
int? _minutes(Object? raw) {
  if (raw is! num) return null;
  final v = raw.toInt();
  return v >= 0 ? v : null;
}

/// A JSON list of weekdays 1..7, sorted and without repeats; null if unreadable.
String? normaliseTimeDaysJson(Object? raw) {
  final t = _text(raw);
  if (t == null) return null;
  try {
    final decoded = jsonDecode(t);
    if (decoded is! List) return null;
    final days = <int>{};
    for (final d in decoded) {
      if (d is! num) return null;
      final n = d.toInt();
      if (n < 1 || n > 7) return null;
      days.add(n);
    }
    if (days.isEmpty) return null;
    return jsonEncode(days.toList()..sort());
  } on FormatException {
    return null;
  }
}

/// Reads a nullable field only when the payload carries its key. A key that is
/// present with null clears the field; a present but invalid value is ignored.
Value<T?> _nullableField<T>(
  Map<String, dynamic> payload,
  String key,
  T? Function(Object?) parse,
) {
  if (!payload.containsKey(key)) return const Value.absent();
  final raw = payload[key];
  if (raw == null) return const Value(null);
  final parsed = parse(raw);
  return parsed == null ? const Value.absent() : Value(parsed);
}

Value<bool> _boolField(Map<String, dynamic> payload, String key) {
  final raw = payload[key];
  return raw is bool ? Value(raw) : const Value.absent();
}

Value<String> _enumField(
  Map<String, dynamic> payload,
  String key,
  Set<String> allowed,
) {
  final t = _text(payload[key]);
  return (t != null && allowed.contains(t)) ? Value(t) : const Value.absent();
}

/// v20 plan fields carried on `calendar_event_*`.
LocalCalendarEventsCompanion timePlanPatch(Map<String, dynamic> payload) =>
    LocalCalendarEventsCompanion(
      isBigDay: _boolField(payload, TimePayloadKeys.isBigDay),
      reminderMinutes: _nullableField(
        payload,
        TimePayloadKeys.planReminderMinutes,
        _minutes,
      ),
      daysJson: _nullableField(
        payload,
        TimePayloadKeys.planDaysJson,
        normaliseTimeDaysJson,
      ),
    );

/// v20 routine fields carried on `routine_event_*`.
LocalRoutineEventsCompanion timeRoutinePatch(Map<String, dynamic> payload) =>
    LocalRoutineEventsCompanion(
      frequency: _enumField(
        payload,
        TimePayloadKeys.frequency,
        TimeValues.routineFrequencies,
      ),
      dayOfMonth: _nullableField(payload, TimePayloadKeys.dayOfMonth, (raw) {
        if (raw is! num) return null;
        final v = raw.toInt();
        return (v >= 1 && v <= 31) ? v : null;
      }),
      reminderMinutes: _nullableField(
        payload,
        TimePayloadKeys.routineReminderMinutes,
        _minutes,
      ),
      reminderBoth: _boolField(payload, TimePayloadKeys.reminderBoth),
      showOnCalendar: _boolField(payload, TimePayloadKeys.showOnCalendar),
      isActive: _boolField(payload, TimePayloadKeys.isActive),
    );

/// v20 habit fields carried on `habit_*`.
LocalHabitsCompanion timeHabitPatch(Map<String, dynamic> payload) =>
    LocalHabitsCompanion(
      whenKind: _enumField(
        payload,
        TimePayloadKeys.whenKind,
        TimeValues.habitWhenKinds,
      ),
      whenMinutes: _nullableField(payload, TimePayloadKeys.whenMinutes, (raw) {
        final v = _minutes(raw);
        return (v != null && v < 24 * 60) ? v : null;
      }),
      reminderMinutes: _nullableField(
        payload,
        TimePayloadKeys.habitReminderMinutes,
        _minutes,
      ),
      withBoth: _boolField(payload, TimePayloadKeys.withBoth),
      customDaysJson: _nullableField(
        payload,
        TimePayloadKeys.customDaysJson,
        normaliseTimeDaysJson,
      ),
      startedOn: _nullableField(payload, TimePayloadKeys.startedOn, _dateKey),
      pausedUntil:
          _nullableField(payload, TimePayloadKeys.pausedUntil, _dateKey),
      stoppedAt: _nullableField(payload, TimePayloadKeys.stoppedAt, _dateTime),
    );

/// v20 bill field carried on `subscription_*`.
LocalSubscriptionsCompanion timeBillPatch(Map<String, dynamic> payload) =>
    LocalSubscriptionsCompanion(
      timeBoughtMinutesPerMonth: _nullableField(
        payload,
        TimePayloadKeys.timeBoughtMinutesPerMonth,
        _minutes,
      ),
    );

/// Writes only the v20 fields of an existing record from an extended v2 kind
/// (used by the v20 upgrade catch-up). Returns true when a row was patched.
Future<bool> applyTimeFieldPatch(
  AppDatabase db, {
  required String eventType,
  required Map<String, dynamic> payload,
}) async {
  final id = _text(payload['id']);
  if (id == null || await db.isTombstoned(id)) return false;
  switch (eventType) {
    case 'calendar_event_added':
    case 'calendar_event_updated':
      final patch = timePlanPatch(payload);
      if (!_hasAny([patch.isBigDay, patch.reminderMinutes, patch.daysJson])) {
        return false;
      }
      return await (db.update(db.localCalendarEvents)
                ..where((t) => t.id.equals(id)))
              .write(patch) >
          0;
    case 'routine_event_created':
    case 'routine_event_updated':
      final patch = timeRoutinePatch(payload);
      if (!_hasAny([
        patch.frequency,
        patch.dayOfMonth,
        patch.reminderMinutes,
        patch.reminderBoth,
        patch.showOnCalendar,
        patch.isActive,
      ])) {
        return false;
      }
      return await (db.update(db.localRoutineEvents)
                ..where((t) => t.id.equals(id)))
              .write(patch) >
          0;
    case 'habit_created':
    case 'habit_updated':
      final patch = timeHabitPatch(payload);
      if (!_hasAny([
        patch.whenKind,
        patch.whenMinutes,
        patch.reminderMinutes,
        patch.withBoth,
        patch.customDaysJson,
        patch.startedOn,
        patch.pausedUntil,
        patch.stoppedAt,
      ])) {
        return false;
      }
      return await (db.update(db.localHabits)..where((t) => t.id.equals(id)))
              .write(patch) >
          0;
    case 'subscription_added':
    case 'subscription_updated':
      final patch = timeBillPatch(payload);
      if (!patch.timeBoughtMinutesPerMonth.present) return false;
      return await (db.update(db.localSubscriptions)
                ..where((t) => t.id.equals(id)))
              .write(patch) >
          0;
  }
  return false;
}

bool _hasAny(List<Value<Object?>> values) => values.any((v) => v.present);

/// Removes the per-day routine rows that belong to a deleted routine event.
Future<void> deleteRoutineDayRows(AppDatabase db, String routineEventId) async {
  await (db.delete(db.localRoutineTicks)
        ..where((t) => t.routineEventId.equals(routineEventId)))
      .go();
  await (db.delete(db.localRoutineSkips)
        ..where((t) => t.routineEventId.equals(routineEventId)))
      .go();
  await (db.delete(db.localRoutineOwnerOverrides)
        ..where((t) => t.routineEventId.equals(routineEventId)))
      .go();
}

/// Applies one of [TimeEventTypes.all]. Returns false for any other kind.
Future<bool> applyTimeEvent(
  AppDatabase db, {
  required String homeId,
  required String eventType,
  required Map<String, dynamic> payload,
  required DateTime timestamp,
  required String authorId,
}) async {
  switch (eventType) {
    case TimeEventTypes.askCreated:
    case TimeEventTypes.askAnswered:
    case TimeEventTypes.askClosed:
      await _applyAskUpsert(db, homeId, payload, timestamp);
      return true;
    case TimeEventTypes.askDeleted:
      final id = _text(payload['id']);
      if (id == null) return true;
      await db.recordTombstone(
        timeAskTombstoneId(id),
        'time_ask',
        deletedAt: timestamp,
      );
      await (db.delete(db.localTimeAsks)..where((t) => t.id.equals(id))).go();
      return true;

    case TimeEventTypes.routineTickSet:
    case TimeEventTypes.routineTickCleared:
      final eventId = _text(payload['routine_event_id']);
      final date = _dateKey(payload['date']);
      final member = _text(payload['member_id']) ?? authorId;
      if (eventId == null || date == null) return true;
      final tombId = routineTickTombstoneId(eventId, date, member);
      final existing = await (db.select(db.localRoutineTicks)
            ..where(
              (t) =>
                  t.routineEventId.equals(eventId) &
                  t.date.equals(date) &
                  t.memberId.equals(member),
            ))
          .getSingleOrNull();
      if (eventType == TimeEventTypes.routineTickSet) {
        final doneAt = _dateTime(payload['done_at']) ?? timestamp.toUtc();
        if (!await _setAllowed(db, eventId, tombId, doneAt)) return true;
        await db.into(db.localRoutineTicks).insertOnConflictUpdate(
              LocalRoutineTicksCompanion.insert(
                homeId: homeId,
                routineEventId: eventId,
                date: date,
                memberId: member,
                doneAt: doneAt,
              ),
            );
      } else {
        if (existing != null && _sec(existing.doneAt) > _sec(timestamp)) {
          return true;
        }
        await (db.delete(db.localRoutineTicks)
              ..where(
                (t) =>
                    t.routineEventId.equals(eventId) &
                    t.date.equals(date) &
                    t.memberId.equals(member),
              ))
            .go();
        await db.recordTombstone(tombId, 'routine_tick', deletedAt: timestamp);
      }
      return true;

    case TimeEventTypes.routineSkipSet:
    case TimeEventTypes.routineSkipCleared:
      final eventId = _text(payload['routine_event_id']);
      final date = _dateKey(payload['date']);
      if (eventId == null || date == null) return true;
      final tombId = routineSkipTombstoneId(eventId, date);
      final existing = await (db.select(db.localRoutineSkips)
            ..where(
              (t) => t.routineEventId.equals(eventId) & t.date.equals(date),
            ))
          .getSingleOrNull();
      if (eventType == TimeEventTypes.routineSkipSet) {
        final at = _dateTime(payload['skipped_at']) ?? timestamp.toUtc();
        if (!await _setAllowed(db, eventId, tombId, at)) return true;
        await db.into(db.localRoutineSkips).insertOnConflictUpdate(
              LocalRoutineSkipsCompanion.insert(
                homeId: homeId,
                routineEventId: eventId,
                date: date,
                skippedBy: _text(payload['skipped_by']) ?? authorId,
                skippedAt: at,
              ),
            );
      } else {
        if (existing != null && _sec(existing.skippedAt) > _sec(timestamp)) {
          return true;
        }
        await (db.delete(db.localRoutineSkips)
              ..where(
                (t) => t.routineEventId.equals(eventId) & t.date.equals(date),
              ))
            .go();
        await db.recordTombstone(tombId, 'routine_skip', deletedAt: timestamp);
      }
      return true;

    case TimeEventTypes.routineOwnerOverrideSet:
    case TimeEventTypes.routineOwnerOverrideCleared:
      final eventId = _text(payload['routine_event_id']);
      final date = _dateKey(payload['date']);
      if (eventId == null || date == null) return true;
      final tombId = routineOwnerOverrideTombstoneId(eventId, date);
      final existing = await (db.select(db.localRoutineOwnerOverrides)
            ..where(
              (t) => t.routineEventId.equals(eventId) & t.date.equals(date),
            ))
          .getSingleOrNull();
      if (eventType == TimeEventTypes.routineOwnerOverrideSet) {
        final member = _text(payload['member_id']);
        if (member == null) return true;
        final at = _dateTime(payload['set_at']) ?? timestamp.toUtc();
        if (!await _setAllowed(db, eventId, tombId, at)) return true;
        await db.into(db.localRoutineOwnerOverrides).insertOnConflictUpdate(
              LocalRoutineOwnerOverridesCompanion.insert(
                homeId: homeId,
                routineEventId: eventId,
                date: date,
                memberId: member,
                setAt: at,
              ),
            );
      } else {
        if (existing != null && _sec(existing.setAt) > _sec(timestamp)) {
          return true;
        }
        await (db.delete(db.localRoutineOwnerOverrides)
              ..where(
                (t) => t.routineEventId.equals(eventId) & t.date.equals(date),
              ))
            .go();
        await db.recordTombstone(
          tombId,
          'routine_owner_override',
          deletedAt: timestamp,
        );
      }
      return true;

    case TimeEventTypes.habitRestDayUsed:
    case TimeEventTypes.habitRestDayCleared:
      final member = _text(payload['member_id']) ?? authorId;
      final date = _dateKey(payload['date']);
      if (date == null) return true;
      final tombId = habitRestDayTombstoneId(homeId, member, date);
      final existing = await (db.select(db.localHabitRestDays)
            ..where(
              (t) =>
                  t.homeId.equals(homeId) &
                  t.memberId.equals(member) &
                  t.date.equals(date),
            ))
          .getSingleOrNull();
      if (eventType == TimeEventTypes.habitRestDayUsed) {
        final at = _dateTime(payload['used_at']) ?? timestamp.toUtc();
        final tomb = await db.getTombstone(tombId);
        if (tomb != null) {
          if (_sec(at) < _sec(tomb.deletedAt)) return true;
          await db.clearTombstone(tombId);
        }
        await db.into(db.localHabitRestDays).insertOnConflictUpdate(
              LocalHabitRestDaysCompanion.insert(
                homeId: homeId,
                habitId: Value(_text(payload['habit_id'])),
                memberId: member,
                date: date,
                usedAt: at,
              ),
            );
      } else {
        if (existing != null && _sec(existing.usedAt) > _sec(timestamp)) {
          return true;
        }
        await (db.delete(db.localHabitRestDays)
              ..where(
                (t) =>
                    t.homeId.equals(homeId) &
                    t.memberId.equals(member) &
                    t.date.equals(date),
              ))
            .go();
        await db.recordTombstone(
          tombId,
          'habit_rest_day',
          deletedAt: timestamp,
        );
      }
      return true;
  }
  return false;
}

/// A set event writes unless its routine event was deleted (and not made
/// again) or a clear from a later second already happened. Within the same
/// second the later arrival wins, so a quick tick, untick, tick ends ticked.
Future<bool> _setAllowed(
  AppDatabase db,
  String routineEventId,
  String tombId,
  DateTime at,
) async {
  if (await db.isTombstoned(routineEventId)) {
    final row = await (db.select(db.localRoutineEvents)
          ..where((t) => t.id.equals(routineEventId)))
        .getSingleOrNull();
    if (row == null) return false;
  }
  final tomb = await db.getTombstone(tombId);
  if (tomb == null) return true;
  if (_sec(at) < _sec(tomb.deletedAt)) return false;
  await db.clearTombstone(tombId);
  return true;
}

Future<void> _applyAskUpsert(
  AppDatabase db,
  String homeId,
  Map<String, dynamic> payload,
  DateTime timestamp,
) async {
  final id = _text(payload['id']);
  if (id == null || await db.isTombstoned(timeAskTombstoneId(id))) return;
  final kind = _text(payload['kind']);
  final status = _text(payload['status']) ?? 'waiting';
  final scope = _text(payload['scope']);
  final subjectId = _text(payload['subject_id']);
  final fromMember = _text(payload['from_member']);
  final toMember = _text(payload['to_member']);
  if (kind == null ||
      !TimeValues.askKinds.contains(kind) ||
      !TimeValues.askStatuses.contains(status) ||
      (scope != null && !TimeValues.askScopes.contains(scope)) ||
      subjectId == null ||
      fromMember == null ||
      toMember == null) {
    return;
  }
  // Once an ask is answered or closed it never changes again, so a late or
  // replayed event cannot reopen it.
  final existing = await db.getTimeAskById(id);
  if (existing != null && existing.status != 'waiting') return;

  await db.into(db.localTimeAsks).insertOnConflictUpdate(
        LocalTimeAsksCompanion.insert(
          id: id,
          homeId: homeId,
          kind: kind,
          subjectId: subjectId,
          fromMember: fromMember,
          toMember: toMember,
          scope: Value(scope),
          proposedStart: Value(_dateTime(payload['proposed_start'])),
          proposedEnd: Value(_dateTime(payload['proposed_end'])),
          status: Value(status),
          createdAt: existing?.createdAt ??
              _dateTime(payload['created_at']) ??
              timestamp.toUtc(),
          answeredAt: Value(
            status == 'waiting' ? null : _dateTime(payload['answered_at']),
          ),
        ),
      );
}
