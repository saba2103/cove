import 'dart:convert';

import 'package:drift/drift.dart';

import '../../sync/db/app_database.dart';
import 'more_data.dart';

// Applies Cove v3 More events (`V3.8a`, schema v21) to the local database.
// Called from `LocalStateStoreImpl.applyEvent` inside its transaction, and from
// the v21 upgrade catch-up in `SyncEngineImpl`. Never logs anything.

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

int? _intIn(Object? raw, int min, int max) {
  if (raw is! num) return null;
  final v = raw.toInt();
  return (v >= min && v <= max) ? v : null;
}

/// Writes only the v21 list fields from an existing list kind. Returns true
/// when a row was patched. A missing key keeps the stored value; an explicit
/// null estimate clears it.
Future<bool> applyMoreListFieldPatch(
  AppDatabase db, {
  required String eventType,
  required Map<String, dynamic> payload,
}) async {
  if (eventType == 'lists_reordered') {
    final order = payload['order'];
    if (order is! List) return false;
    var patched = false;
    for (var i = 0; i < order.length; i++) {
      final id = order[i]?.toString() ?? '';
      if (id.isEmpty) continue;
      final n = await (db.update(db.localLists)..where((t) => t.id.equals(id)))
          .write(LocalListsCompanion(sortOrder: Value(i)));
      patched = patched || n > 0;
    }
    return patched;
  }

  final id = _text(payload['id']);
  if (id == null || await db.isTombstoned(id)) return false;
  final sortOrder = _intIn(payload[MorePayloadKeys.sortOrder], 0, 1 << 30);
  switch (eventType) {
    case 'list_created':
      if (sortOrder == null) return false;
      return await (db.update(db.localLists)..where((t) => t.id.equals(id)))
              .write(LocalListsCompanion(sortOrder: Value(sortOrder))) >
          0;
    case 'list_item_added':
    case 'list_item_updated':
      Value<int?> estimate = const Value.absent();
      if (payload.containsKey(MorePayloadKeys.estimateMinutes)) {
        final raw = payload[MorePayloadKeys.estimateMinutes];
        if (raw == null) {
          estimate = const Value(null);
        } else {
          final v = _intIn(raw, 1, 24 * 60);
          if (v != null) estimate = Value(v);
        }
      }
      final patch = LocalListItemsCompanion(
        estimateMinutes: estimate,
        sortOrder: sortOrder == null ? const Value.absent() : Value(sortOrder),
      );
      if (!patch.estimateMinutes.present && !patch.sortOrder.present) {
        return false;
      }
      return await (db.update(db.localListItems)
                ..where((t) => t.id.equals(id)))
              .write(patch) >
          0;
  }
  return false;
}

/// Applies one of [MoreEventTypes.all]. Returns false for any other kind.
Future<bool> applyMoreEvent(
  AppDatabase db, {
  required String homeId,
  required String eventType,
  required Map<String, dynamic> payload,
  required DateTime timestamp,
  required String authorId,
}) async {
  switch (eventType) {
    case MoreEventTypes.moodEntrySaved:
      await _applyMoodSaved(db, homeId, payload, timestamp, authorId);
      return true;
    case MoreEventTypes.moodEntryWithdrawn:
      final id = _text(payload['id']);
      if (id == null) return true;
      await db.recordTombstone(
        moodEntryTombstoneId(id),
        'mood_entry',
        deletedAt: timestamp,
      );
      // Only a shared copy is dropped. On the phone that made the entry
      // private, the row is already private (or gone) and stays as it is.
      final shared = await (db.select(db.localMoodEntries)
            ..where((t) => t.id.equals(id) & t.isShared.equals(true)))
          .getSingleOrNull();
      if (shared != null) await _deleteMoodEntryRows(db, id);
      return true;
    case MoreEventTypes.paperSaved:
      await _applyPaperSaved(db, homeId, payload, timestamp, authorId);
      return true;
    case MoreEventTypes.paperWithdrawn:
      final id = _text(payload['id']);
      if (id == null) return true;
      await db.recordTombstone(
        paperTombstoneId(id),
        'paper',
        deletedAt: timestamp,
      );
      // Only a shared, live copy is dropped. On the owner's phone the paper is
      // already just theirs (or soft-deleted) and keeps its files.
      final shared = await (db.select(db.localPapers)
            ..where(
              (t) =>
                  t.id.equals(id) &
                  t.visibility.equals('both') &
                  t.deletedAt.isNull(),
            ))
          .getSingleOrNull();
      if (shared != null) {
        await (db.delete(db.localPapers)..where((t) => t.id.equals(id))).go();
      }
      return true;
  }
  return false;
}

/// Deletes a mood entry with its good things and attachment rows.
Future<void> _deleteMoodEntryRows(AppDatabase db, String id) async {
  await (db.delete(db.localGoodThings)..where((t) => t.entryId.equals(id)))
      .go();
  await (db.delete(db.localMoodAttachments)
        ..where((t) => t.entryId.equals(id)))
      .go();
  await (db.delete(db.localMoodEntries)..where((t) => t.id.equals(id))).go();
}

/// True when an incoming write stamped [at] may land on [id]: no withdrawal
/// from a later second, and no newer local copy. Within the same second the
/// later arrival wins.
Future<bool> _writeAllowed(
  AppDatabase db,
  String tombId,
  DateTime at,
  DateTime? existingUpdatedAt,
) async {
  if (existingUpdatedAt != null && _sec(existingUpdatedAt) > _sec(at)) {
    return false;
  }
  final tomb = await db.getTombstone(tombId);
  if (tomb == null) return true;
  if (_sec(at) < _sec(tomb.deletedAt)) return false;
  await db.clearTombstone(tombId);
  return true;
}

Future<void> _applyMoodSaved(
  AppDatabase db,
  String homeId,
  Map<String, dynamic> payload,
  DateTime timestamp,
  String authorId,
) async {
  final id = _text(payload['id']);
  final date = _dateKey(payload['date']);
  final level =
      _intIn(payload['level'], MoreValues.minLevel, MoreValues.maxLevel);
  final fine = _intIn(payload['fine'], 0, MoreValues.maxFine);
  if (id == null || date == null || level == null || fine == null) return;
  final member = _text(payload['member_id']) ?? authorId;
  final updatedAt = _dateTime(payload['updated_at']) ?? timestamp.toUtc();

  final existing = await (db.select(db.localMoodEntries)
        ..where((t) => t.id.equals(id)))
      .getSingleOrNull();
  if (!await _writeAllowed(
    db,
    moodEntryTombstoneId(id),
    updatedAt,
    existing?.updatedAt,
  )) {
    return;
  }

  // One entry per person per date: a different entry for the same day gives
  // way to the newer one.
  final sameDay = await (db.select(db.localMoodEntries)
        ..where(
          (t) =>
              t.homeId.equals(homeId) &
              t.memberId.equals(member) &
              t.date.equals(date) &
              t.id.equals(id).not(),
        ))
      .get();
  for (final other in sameDay) {
    if (_sec(other.updatedAt) > _sec(updatedAt)) return;
  }
  for (final other in sameDay) {
    await _deleteMoodEntryRows(db, other.id);
  }

  final feelings = payload['feelings'];
  final words = <String>[
    if (feelings is List)
      for (final f in feelings)
        if (_text(f) != null) _text(f)!,
  ];

  await db.into(db.localMoodEntries).insertOnConflictUpdate(
        LocalMoodEntriesCompanion.insert(
          id: id,
          homeId: homeId,
          memberId: member,
          date: date,
          level: level,
          fine: fine,
          feelingsJson: Value(jsonEncode(words)),
          line: Value(_text(payload['line'])),
          isShared: const Value(true),
          createdAt: existing?.createdAt ??
              _dateTime(payload['created_at']) ??
              timestamp.toUtc(),
          updatedAt: updatedAt,
        ),
      );

  await (db.delete(db.localGoodThings)..where((t) => t.entryId.equals(id)))
      .go();
  final goods = payload['good_things'];
  if (goods is List) {
    for (final g in goods) {
      if (g is! Map) continue;
      final position = _intIn(g['position'], 1, MoreValues.goodThingCount);
      final body = _text(g['text']);
      if (position == null || body == null) continue;
      await db.into(db.localGoodThings).insertOnConflictUpdate(
            LocalGoodThingsCompanion.insert(
              id: goodThingId(id, position),
              entryId: id,
              position: position,
              body: body,
            ),
          );
    }
  }
}

Future<void> _applyPaperSaved(
  AppDatabase db,
  String homeId,
  Map<String, dynamic> payload,
  DateTime timestamp,
  String authorId,
) async {
  final id = _text(payload['id']);
  final folderId = _text(payload['folder_id']);
  final name = _text(payload['name']);
  final visibility = _text(payload['visibility']);
  // Only a paper shared with both ever travels; anything else is ignored.
  if (id == null || folderId == null || name == null || visibility != 'both') {
    return;
  }
  final kind = _text(payload['kind']) ?? 'ends';
  if (!MoreValues.paperKinds.contains(kind)) return;
  final updatedAt = _dateTime(payload['updated_at']) ?? timestamp.toUtc();

  final existing = await (db.select(db.localPapers)
        ..where((t) => t.id.equals(id)))
      .getSingleOrNull();
  if (existing?.deletedAt != null) return;
  if (!await _writeAllowed(
    db,
    paperTombstoneId(id),
    updatedAt,
    existing?.updatedAt,
  )) {
    return;
  }

  final remind = payload['remind_days'];
  final days = <int>{
    if (remind is List)
      for (final d in remind)
        if (_intIn(d, 0, 366) != null) _intIn(d, 0, 366)!,
  }.toList()
    ..sort((a, b) => b.compareTo(a));
  // Only the last four of a number is ever kept (`V3.8g` item 7): anything
  // else in that key is dropped on arrival.
  final details = <String, dynamic>{
    if (payload['details'] is Map) ...(payload['details'] as Map).cast<String, dynamic>(),
  };
  final last4 = details['policyLast4'];
  if (last4 != null && (last4 is! String || !RegExp(r'^\d{4}$').hasMatch(last4))) {
    details.remove('policyLast4');
  }

  await db.into(db.localPapers).insertOnConflictUpdate(
        LocalPapersCompanion.insert(
          id: id,
          homeId: homeId,
          folderId: folderId,
          name: name,
          ownerMemberId: _text(payload['owner_member_id']) ?? authorId,
          visibility: const Value('both'),
          endsOn: Value(_dateKey(payload['ends_on'])),
          kind: Value(kind),
          remindDaysJson: Value(jsonEncode(days)),
          detailsJson: Value(jsonEncode(details)),
          createdAt: existing?.createdAt ??
              _dateTime(payload['created_at']) ??
              timestamp.toUtc(),
          updatedAt: updatedAt,
        ),
      );
}
