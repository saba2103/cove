import 'dart:convert';

import 'package:drift/drift.dart';

import '../../sync/db/app_database.dart';
import 'files/file_transfers.dart';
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

/// Applies one of [MoreEventTypes.all] except the file kinds (see
/// [applyMoreFileEvent]). Returns false for any other kind. A withdrawal
/// adds the relative paths of the files it dropped to [filesGone], for the
/// caller to delete once the transaction commits (`V3.18h`).
Future<bool> applyMoreEvent(
  AppDatabase db, {
  required String homeId,
  required String eventType,
  required Map<String, dynamic> payload,
  required DateTime timestamp,
  required String authorId,
  List<String>? filesGone,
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
      if (shared != null) {
        final attachments = await (db.select(db.localMoodAttachments)
              ..where((t) => t.entryId.equals(id)))
            .get();
        filesGone?.addAll(attachments.map((a) => a.localPath));
        await _deleteMoodEntryRows(db, id);
      }
      await _takeBackTransfers(db, homeId, id, timestamp);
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
        // `V3.18h`: the files and versions go with it (bytes after commit).
        final versions = await (db.select(db.localPaperVersions)
              ..where((t) => t.paperId.equals(id)))
            .get();
        for (final v in versions) {
          final files = await (db.select(db.localPaperFiles)
                ..where((t) => t.versionId.equals(v.id)))
              .get();
          filesGone?.addAll(files.map((f) => f.localPath));
          await (db.delete(db.localPaperFiles)
                ..where((t) => t.versionId.equals(v.id)))
              .go();
        }
        await (db.delete(db.localPaperVersions)
              ..where((t) => t.paperId.equals(id)))
            .go();
        await (db.delete(db.localPapers)..where((t) => t.id.equals(id))).go();
      }
      await _takeBackTransfers(db, homeId, id, timestamp);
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

/// A withdrawn paper or entry takes its incoming files with it. On the
/// phone that stored copies of its files (`V3.18h`), each copy stored before
/// the withdrawal is queued for removal, and the record of a copy already
/// received and removed goes. A row stored after it (shared again) stays.
Future<void> _takeBackTransfers(
  AppDatabase db,
  String homeId,
  String parentId,
  DateTime timestamp,
) async {
  await (db.delete(db.localFileTransfers)
        ..where((t) =>
            t.parentId.equals(parentId) &
            t.direction.equals(FileTransferDirection.down)))
      .go();
  final ups = await (db.select(db.localFileTransfers)
        ..where((t) =>
            t.parentId.equals(parentId) &
            t.direction.equals(FileTransferDirection.up)))
      .get();
  for (final r in ups) {
    final stored = r.storedAt;
    if (stored == null) {
      if (r.receivedAt != null) {
        await (db.delete(db.localFileTransfers)
              ..where((t) => t.fileId.equals(r.fileId)))
            .go();
      }
      continue;
    }
    if (_sec(stored) > _sec(timestamp)) continue;
    await db.into(db.localFileTransfers).insertOnConflictUpdate(
          LocalFileTransfersCompanion.insert(
            fileId: r.fileId,
            owner: r.owner,
            parentId: r.parentId,
            direction: FileTransferDirection.remove,
            bytes: 0,
            state: const Value(FileTransferState.waiting),
            tries: const Value(0),
            nextTryAt: const Value(null),
            reason: const Value(null),
            factsJson: Value(r.factsJson ??
                jsonEncode({'remote_name': '$homeId/${r.fileId}'})),
          ),
        );
  }
}

// File events (`V3.18c`). Nothing here downloads, uploads or names a file.
//
// The order rule, since a file event can arrive before what it belongs to:
// 1. `file_stored` always leaves a 'down' row 'waiting', even when this phone
//    does not have the paper or entry yet; V3.18f places it once it arrives.
// 2. `file_removed` leaves the marker `file:<id>`: a later `file_stored` for
//    that file is ignored, whichever order the two arrived in.
// 3. A parent withdrawn after the event (its tombstone is newer) or deleted
//    here ignores `file_stored`; a withdrawal drops the parent's 'down' rows.

/// Applies one of [MoreEventTypes.fileKinds]. Returns the relative paths of
/// files to delete once the transaction commits (only `file_removed` has
/// any); empty for anything else.
Future<List<String>> applyMoreFileEvent(
  AppDatabase db, {
  required String homeId,
  required String eventType,
  required Map<String, dynamic> payload,
  required DateTime timestamp,
}) async {
  switch (eventType) {
    case MoreEventTypes.fileStored:
      await _applyFileStored(db, homeId, payload, timestamp);
      return const <String>[];
    case MoreEventTypes.fileRemoved:
      return _applyFileRemoved(db, payload, timestamp);
    case MoreEventTypes.fileReceived:
      final id = MorePayloadCodec.fileIdOf(payload);
      if (id == null) return const <String>[];
      await (db.update(db.localFileTransfers)
            ..where((t) =>
                t.fileId.equals(id) &
                t.direction.equals(FileTransferDirection.up) &
                t.receivedAt.isNull()))
          .write(LocalFileTransfersCompanion(
        receivedAt: Value(timestamp.toUtc()),
      ));
      return const <String>[];
  }
  return const <String>[];
}

Future<void> _applyFileStored(
  AppDatabase db,
  String homeId,
  Map<String, dynamic> payload,
  DateTime timestamp,
) async {
  final f = MorePayloadCodec.decodeFileStored(payload, homeId: homeId);
  if (f == null) return;
  // A `file_removed` marker stops a `file_stored` from before it, whichever
  // order they came in; one from a later second (the paper or entry shared
  // again, `V3.18h`) clears it.
  final fileTomb = await db.getTombstone(fileTombstoneId(f.fileId));
  if (fileTomb != null) {
    if (_sec(timestamp) <= _sec(fileTomb.deletedAt)) return;
    await db.clearTombstone(fileTombstoneId(f.fileId));
  }

  // This phone already has the file (the sender's own copy, or one placed
  // already) or already has a row for it: nothing to fetch.
  final have = f.owner == FileTransferOwner.paper
      ? await (db.select(db.localPaperFiles)
            ..where((t) => t.id.equals(f.fileId)))
          .getSingleOrNull()
      : await (db.select(db.localMoodAttachments)
            ..where((t) => t.id.equals(f.fileId)))
          .getSingleOrNull();
  if (have != null) return;
  final row = await (db.select(db.localFileTransfers)
        ..where((t) => t.fileId.equals(f.fileId)))
      .getSingleOrNull();
  if (row != null) return;

  final String tombId;
  if (f.owner == FileTransferOwner.paper) {
    final paper = await (db.select(db.localPapers)
          ..where((t) => t.id.equals(f.parentId)))
        .getSingleOrNull();
    if (paper != null &&
        (paper.deletedAt != null || paper.visibility != 'both')) {
      return;
    }
    tombId = paperTombstoneId(f.parentId);
  } else {
    final entry = await (db.select(db.localMoodEntries)
          ..where((t) => t.id.equals(f.parentId)))
        .getSingleOrNull();
    if (entry != null && !entry.isShared) return;
    tombId = moodEntryTombstoneId(f.parentId);
  }
  final tomb = await db.getTombstone(tombId);
  if (tomb != null && _sec(timestamp) < _sec(tomb.deletedAt)) return;

  await db.into(db.localFileTransfers).insert(
        LocalFileTransfersCompanion.insert(
          fileId: f.fileId,
          owner: f.owner,
          parentId: f.parentId,
          direction: FileTransferDirection.down,
          bytes: f.bytes,
          factsJson: Value(
            jsonEncode(MorePayloadCodec.encodeFileStored(homeId, f)),
          ),
        ),
        mode: InsertMode.insertOrIgnore,
      );
}

Future<List<String>> _applyFileRemoved(
  AppDatabase db,
  Map<String, dynamic> payload,
  DateTime timestamp,
) async {
  final id = MorePayloadCodec.fileIdOf(payload);
  if (id == null) return const <String>[];
  await db.recordTombstone(fileTombstoneId(id), 'file', deletedAt: timestamp);

  final paperFile = await (db.select(db.localPaperFiles)
        ..where((t) => t.id.equals(id)))
      .getSingleOrNull();
  final versionId =
      paperFile?.versionId ?? MorePayloadCodec.versionIdOf(payload);
  final version = versionId == null
      ? null
      : await (db.select(db.localPaperVersions)
            ..where((t) => t.id.equals(versionId)))
          .getSingleOrNull();
  final attachment = await (db.select(db.localMoodAttachments)
        ..where((t) => t.id.equals(id)))
      .getSingleOrNull();

  // Only a shared copy is dropped, as with `*_withdrawn`: a paper that is
  // just its owner's, or a "Just me" entry, keeps its files here.
  if (version != null) {
    final paper = await (db.select(db.localPapers)
          ..where((t) => t.id.equals(version.paperId)))
        .getSingleOrNull();
    if (paper != null && paper.visibility != 'both') return const <String>[];
  }
  if (attachment != null) {
    final entry = await (db.select(db.localMoodEntries)
          ..where((t) => t.id.equals(attachment.entryId)))
        .getSingleOrNull();
    if (entry != null && !entry.isShared) return const <String>[];
  }

  // The sender keeps its 'up' row: it still has a stored copy to delete.
  await (db.delete(db.localFileTransfers)
        ..where((t) =>
            t.fileId.equals(id) &
            t.direction.equals(FileTransferDirection.down)))
      .go();
  final paths = <String>[
    if (paperFile != null) paperFile.localPath,
    if (attachment != null) attachment.localPath,
  ];
  if (paperFile != null) {
    await (db.delete(db.localPaperFiles)..where((t) => t.id.equals(id))).go();
  }
  if (attachment != null) {
    await (db.delete(db.localMoodAttachments)..where((t) => t.id.equals(id)))
        .go();
  }
  if (version != null) await _tidyVersion(db, version);
  return paths;
}

/// Deletes [version] when it has no files left; if it was current, the
/// newest remaining version of its paper becomes current.
Future<void> _tidyVersion(AppDatabase db, LocalPaperVersion version) async {
  final left = await (db.select(db.localPaperFiles)
        ..where((t) => t.versionId.equals(version.id)))
      .get();
  if (left.isNotEmpty) return;
  await (db.delete(db.localPaperVersions)
        ..where((t) => t.id.equals(version.id)))
      .go();
  if (!version.isCurrent) return;
  final newest = await (db.select(db.localPaperVersions)
        ..where((t) => t.paperId.equals(version.paperId))
        ..orderBy([
          (t) => OrderingTerm.desc(t.addedAt),
          (t) => OrderingTerm.desc(t.id),
        ])
        ..limit(1))
      .getSingleOrNull();
  if (newest != null) {
    await (db.update(db.localPaperVersions)
          ..where((t) => t.id.equals(newest.id)))
        .write(const LocalPaperVersionsCompanion(isCurrent: Value(true)));
  }
}
