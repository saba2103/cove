import 'package:drift/drift.dart';

import '../../sync/db/app_database.dart';
import 'more_data.dart';

/// Sends one event through the encrypted outbox (normally
/// `SyncEngine.dispatchLocalEvent`, which also applies it locally).
typedef MoreDispatch = Future<void> Function({
  required String eventType,
  required Map<String, dynamic> payload,
  String? homeId,
});

/// The only way Mood and Documents rows are written (`V3.8a` item 4).
///
/// A shared mood entry or a paper shared with both goes through [dispatch]
/// (outbox, then the projection writes it here too). A private one is written
/// straight to the database: no outbox row, no applied event, no activity row
/// and no log line. Turning a shared one private, or deleting it, writes the
/// private state first and then sends one `*_withdrawn` event with the id
/// only, so the other phone drops its copy.
class MoreWriter {
  final AppDatabase db;
  final MoreDispatch dispatch;
  final DateTime Function() _now;

  /// Runs after every mood entry save (`V3.18g`: queues or takes back its
  /// attachments). Never fails the save.
  final Future<void> Function(LocalMoodEntry saved)? afterMoodSaved;

  MoreWriter({
    required this.db,
    required this.dispatch,
    DateTime Function()? now,
    this.afterMoodSaved,
  }) : _now = now ?? DateTime.now;

  /// Saves [entry] (its `updatedAt` is stamped now) with up to three good
  /// things (position 1..3, empty text skipped).
  Future<void> saveMoodEntry(
    LocalMoodEntry entry, {
    List<String> goodThings = const <String>[],
  }) async {
    final stamped = entry.copyWith(updatedAt: _now().toUtc());
    final goods = <LocalGoodThing>[
      for (var i = 0; i < goodThings.length && i < MoreValues.goodThingCount; i++)
        if (goodThings[i].trim().isNotEmpty)
          LocalGoodThing(
            id: goodThingId(entry.id, i + 1),
            entryId: entry.id,
            position: i + 1,
            body: goodThings[i].trim(),
          ),
    ];
    final before = await _moodEntry(entry.id);

    if (stamped.isShared) {
      await dispatch(
        eventType: MoreEventTypes.moodEntrySaved,
        payload: MorePayloadCodec.encodeMoodEntry(stamped, goods),
        homeId: entry.homeId,
      );
      await _afterMood(stamped);
      return;
    }

    await db.transaction(() async {
      await db.into(db.localMoodEntries).insertOnConflictUpdate(stamped);
      await (db.delete(db.localGoodThings)
            ..where((t) => t.entryId.equals(entry.id)))
          .go();
      for (final g in goods) {
        await db.into(db.localGoodThings).insert(g);
      }
    });
    if (before?.isShared == true) {
      await _storedFilesGone('mood', entry.id, entry.homeId);
      await _withdrawMood(entry);
    }
    await _afterMood(stamped);
  }

  Future<void> _afterMood(LocalMoodEntry saved) async {
    try {
      await afterMoodSaved?.call(saved);
    } catch (_) {}
  }

  /// Deletes a mood entry with its good things and attachment rows.
  Future<void> deleteMoodEntry(String id) async {
    final before = await _moodEntry(id);
    if (before == null) return;
    await db.transaction(() async {
      await (db.delete(db.localGoodThings)..where((t) => t.entryId.equals(id)))
          .go();
      await (db.delete(db.localMoodAttachments)
            ..where((t) => t.entryId.equals(id)))
          .go();
      await (db.delete(db.localMoodEntries)..where((t) => t.id.equals(id)))
          .go();
    });
    if (before.isShared) {
      await _storedFilesGone('mood', id, before.homeId);
      await _withdrawMood(before);
    }
  }

  /// Saves [paper] (its `updatedAt` is stamped now). Files and versions are
  /// never part of this event (they travel apart, `V3.18e`).
  Future<void> savePaper(LocalPaper paper) async {
    final stamped = paper.copyWith(updatedAt: _now().toUtc());
    final before = await _paper(paper.id);

    if (stamped.visibility == 'both' && stamped.deletedAt == null) {
      await dispatch(
        eventType: MoreEventTypes.paperSaved,
        payload: MorePayloadCodec.encodePaper(stamped),
        homeId: paper.homeId,
      );
      return;
    }

    final withdraw = before != null &&
        before.visibility == 'both' &&
        before.deletedAt == null;
    await db.into(db.localPapers).insertOnConflictUpdate(stamped);
    if (withdraw) {
      await _storedFilesGone('paper', paper.id, paper.homeId);
      await _withdrawPaper(paper);
    }
  }

  /// Soft-deletes a paper (`deletedAt`); its files stay until cleaned up.
  Future<void> deletePaper(String id) async {
    final before = await _paper(id);
    if (before == null || before.deletedAt != null) return;
    final now = _now().toUtc();
    await (db.update(db.localPapers)..where((t) => t.id.equals(id))).write(
      LocalPapersCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    if (before.visibility == 'both') {
      await _storedFilesGone('paper', id, before.homeId);
      await _withdrawPaper(before);
    }
  }

  /// Tells the other phone a sealed copy of a file is stored (`V3.18c`).
  /// Sends one event, and only while the parent is shared (a paper with both,
  /// a shared mood entry). Returns false, and sends nothing, when the parent
  /// is private, deleted or not on this phone.
  Future<bool> fileStored(StoredFileFacts facts) async {
    final homeId = await _sharedParentHome(facts.owner, facts.parentId);
    if (homeId == null) return false;
    await dispatch(
      eventType: MoreEventTypes.fileStored,
      payload: MorePayloadCodec.encodeFileStored(homeId, facts),
      homeId: homeId,
    );
    return true;
  }

  /// Tells the other phone to drop a file (and, with [versionId], that the
  /// version is now empty). Same rule as [fileStored].
  Future<bool> fileRemoved({
    required String owner,
    required String parentId,
    required String fileId,
    String? versionId,
  }) async {
    final homeId = await _sharedParentHome(owner, parentId);
    if (homeId == null) return false;
    await dispatch(
      eventType: MoreEventTypes.fileRemoved,
      payload: MorePayloadCodec.encodeFileRemoved(fileId, versionId: versionId),
      homeId: homeId,
    );
    return true;
  }

  /// Written by the phone that downloaded and stored [fileId]. Same rule as
  /// [fileStored].
  Future<bool> fileReceived({
    required String owner,
    required String parentId,
    required String fileId,
  }) async {
    final homeId = await _sharedParentHome(owner, parentId);
    if (homeId == null) return false;
    await dispatch(
      eventType: MoreEventTypes.fileReceived,
      payload: MorePayloadCodec.encodeFileReceived(fileId),
      homeId: homeId,
    );
    return true;
  }

  /// The home of a shared parent, or null when it is private, deleted or
  /// missing.
  Future<String?> _sharedParentHome(String owner, String parentId) async {
    if (owner == 'paper') {
      final p = await _paper(parentId);
      return (p != null && p.visibility == 'both' && p.deletedAt == null)
          ? p.homeId
          : null;
    }
    if (owner == 'mood') {
      final e = await _moodEntry(parentId);
      return (e != null && e.isShared) ? e.homeId : null;
    }
    return null;
  }

  /// `V3.18h`: a parent was just taken back or deleted here. Before its
  /// `*_withdrawn`, one `file_removed` (the file id only, like the
  /// withdrawal) for each file this phone has stored and the other phone
  /// has not confirmed. It is sent after the private write, so on this phone
  /// it finds the parent private and keeps the files. Files the other phone
  /// has confirmed go with the withdrawal; the stored copies are removed
  /// when the withdrawal is applied here.
  Future<void> _storedFilesGone(
    String owner,
    String parentId,
    String homeId,
  ) async {
    final rows = await (db.select(db.localFileTransfers)
          ..where((t) =>
              t.parentId.equals(parentId) &
              t.owner.equals(owner) &
              t.direction.equals('up') &
              t.storedAt.isNotNull() &
              t.receivedAt.isNull()))
        .get();
    for (final r in rows) {
      await dispatch(
        eventType: MoreEventTypes.fileRemoved,
        payload: MorePayloadCodec.encodeFileRemoved(r.fileId),
        homeId: homeId,
      );
    }
  }

  Future<void> _withdrawMood(LocalMoodEntry entry) => dispatch(
        eventType: MoreEventTypes.moodEntryWithdrawn,
        payload: MorePayloadCodec.encodeWithdrawn(entry.id),
        homeId: entry.homeId,
      );

  Future<void> _withdrawPaper(LocalPaper paper) => dispatch(
        eventType: MoreEventTypes.paperWithdrawn,
        payload: MorePayloadCodec.encodeWithdrawn(paper.id),
        homeId: paper.homeId,
      );

  Future<LocalMoodEntry?> _moodEntry(String id) =>
      (db.select(db.localMoodEntries)..where((t) => t.id.equals(id)))
          .getSingleOrNull();

  Future<LocalPaper?> _paper(String id) =>
      (db.select(db.localPapers)..where((t) => t.id.equals(id)))
          .getSingleOrNull();
}

