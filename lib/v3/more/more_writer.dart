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

  MoreWriter({
    required this.db,
    required this.dispatch,
    DateTime Function()? now,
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
      await _withdrawMood(entry);
    }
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
    if (before.isShared) await _withdrawMood(before);
  }

  /// Saves [paper] (its `updatedAt` is stamped now). Files and versions are
  /// never part of this; they stay on this phone.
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

    await db.into(db.localPapers).insertOnConflictUpdate(stamped);
    if (before != null && before.visibility == 'both' && before.deletedAt == null) {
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
    if (before.visibility == 'both') await _withdrawPaper(before);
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

