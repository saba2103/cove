// Mood photos and voice notes on shared days reach the other phone (`V3.18g`,
// plan decision 14). Up: the author's phone queues the sealed attachments of
// a shared entry; the engine (`V3.18d`) uploads them and writes
// `file_stored`. Down: [MoodFileDownloads.place] puts the received file where
// the app keeps its own. A "Just me" entry never queues anything. Nothing is
// decrypted here, and nothing is logged.
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../sync/db/app_database.dart';
import '../../documents/paper_crypto.dart';
import '../files/file_sync_service.dart';
import '../files/file_transfers.dart';
import '../more_data.dart';
import '../more_files.dart';
import '../more_writer.dart';
import 'mood_files.dart';

/// PROPOSED 2: the attachments on entries already shared before this update
/// go up once. False keeps them on this phone.
const bool kUploadExistingMoodFiles = true;

/// A mood entry's attachments in their order (`file_stored.position`): the
/// photo first, then the voice note.
Future<List<LocalMoodAttachment>> moodAttachmentsInOrder(
  AppDatabase db,
  String entryId,
) =>
    (db.select(db.localMoodAttachments)
          ..where((t) => t.entryId.equals(entryId))
          ..orderBy([
            (t) => OrderingTerm(expression: t.kind),
            (t) => OrderingTerm(expression: t.id),
          ]))
        .get();

class MoodFileUploads {
  MoodFileUploads({
    required this.db,
    required this.transfers,
    required this.root,
    required this.viewerId,
    this.vault,
  });

  final AppDatabase db;
  final FileTransfers transfers;
  final MoreFilesRoot root;

  /// The person using this phone. Only the author's phone uploads, so a
  /// received file never bounces back.
  final String Function() viewerId;

  /// Seals plain files left from before `V3.9e` ahead of the existing pass.
  final MoodFileVault? vault;

  /// Settings flag: the existing pass ran (PROPOSED 2).
  static const String existingPassKey = 'cove_v3_18g_shared_mood_files_queued';

  /// After every save of an entry: shared queues its attachments, "Just me"
  /// takes back anything not yet stored (stored copies are `V3.18h`'s).
  Future<void> entrySaved(LocalMoodEntry entry) async {
    if (entry.memberId != viewerId()) return;
    if (entry.isShared) {
      await queueEntry(entry.id);
    } else {
      await transfers.unqueueUp(entry.id);
    }
  }

  /// `V3.18h`: the author removed or replaced [a]. On a shared day the other
  /// phone drops its copy (`file_removed`), and this phone's stored copy is
  /// queued for removal.
  Future<void> attachmentRemoved(
    LocalMoodAttachment a,
    MoreWriter writer,
  ) async {
    final entry = await (db.select(
      db.localMoodEntries,
    )..where((t) => t.id.equals(a.entryId))).getSingleOrNull();
    if (entry == null || entry.memberId != viewerId()) return;
    await writer.fileRemoved(
      owner: FileTransferOwner.mood,
      parentId: a.entryId,
      fileId: a.id,
    );
    await transfers.takeBack(a.id, homeId: entry.homeId);
  }

  /// Queues every attachment of [entryId] when it is the viewer's and
  /// shared. Returns how many were queued (refused ones included).
  Future<int> queueEntry(String entryId) async {
    final entry = await (db.select(
      db.localMoodEntries,
    )..where((t) => t.id.equals(entryId))).getSingleOrNull();
    if (entry == null || !entry.isShared || entry.memberId != viewerId()) {
      return 0;
    }
    final dir = await root();
    if (dir == null) return 0; // web: no files
    var n = 0;
    for (final a in await moodAttachmentsInOrder(db, entryId)) {
      final bytes = await _sealedSize(dir, a.localPath);
      if (bytes == null) continue; // missing, or not sealed yet
      if (bytes > FileSyncService.maxSealedBytes) {
        await transfers.enqueueRefused(
          fileId: a.id,
          owner: FileTransferOwner.mood,
          parentId: entryId,
          bytes: bytes,
        );
      } else {
        await transfers.enqueueUp(
          fileId: a.id,
          owner: FileTransferOwner.mood,
          parentId: entryId,
          bytes: bytes,
        );
      }
      n++;
    }
    return n;
  }

  /// PROPOSED 2: once after the update, queues the attachments of the
  /// viewer's shared entries. "Just me" entries are never looked at. Not
  /// marked done while a shared file is still plain (no key yet), so it runs
  /// again next start. Returns false when it had already run or is off.
  Future<bool> queueExistingOnce({SharedPreferences? prefs}) async {
    if (!kUploadExistingMoodFiles) return false;
    final p = prefs ?? await SharedPreferences.getInstance();
    if (p.getBool(existingPassKey) ?? false) return false;
    try {
      await vault?.migrate(db);
    } catch (_) {}
    final entries =
        await (db.select(db.localMoodEntries)..where(
              (t) => t.isShared.equals(true) & t.memberId.equals(viewerId()),
            ))
            .get();
    final dir = await root();
    if (dir == null) return false;
    var plainLeft = false;
    for (final e in entries) {
      for (final a in await moodAttachmentsInOrder(db, e.id)) {
        final rel = safeMoreRelativePath(a.localPath);
        final f = rel == null ? null : moreFileAt(dir, rel);
        if (f != null &&
            await f.exists() &&
            await _sealedSize(dir, a.localPath) == null) {
          plainLeft = true;
        }
      }
      await queueEntry(e.id);
    }
    if (plainLeft) return true;
    await p.setBool(existingPassKey, true);
    return true;
  }

  /// The size of a sealed file on disk; null when missing or still plain.
  static Future<int?> _sealedSize(Directory dir, String path) async {
    final rel = safeMoreRelativePath(path);
    if (rel == null) return null;
    final f = moreFileAt(dir, rel);
    try {
      if (!await f.exists()) return null;
      final head = await f
          .openRead(0, PaperCrypto.overhead)
          .fold<List<int>>(<int>[], (a, b) => a..addAll(b));
      if (!PaperCrypto.isSealed(head)) return null;
      return await f.length();
    } catch (_) {
      return null;
    }
  }
}

class MoodFileDownloads {
  MoodFileDownloads({required this.db, required this.vault});

  final AppDatabase db;
  final MoodFileVault vault;

  /// The engine's [FilePlacer] for mood files. The sealed bytes are already
  /// at [relativePath] (`mood/<entry id>/<file id>.enc`, the app's own rule)
  /// and stay sealed; this adds the attachment row.
  Future<FilePlaced> place(
    LocalFileTransfer row,
    StoredFileFacts facts,
    String relativePath,
  ) async {
    final kind = facts.kind;
    if (row.owner != FileTransferOwner.mood ||
        kind == null ||
        !MoreValues.attachmentKinds.contains(kind)) {
      return FilePlaced.dropped;
    }
    final entry = await _entry(facts.parentId);
    if (entry == null) return _missing(facts.parentId);
    // Wrong key or tampered: not kept. `read` opens it in memory only.
    final Directory? file;
    try {
      file = await vault.root();
    } catch (_) {
      return FilePlaced.notYet;
    }
    final rel = safeMoreRelativePath(relativePath);
    if (file == null || rel == null) return FilePlaced.badFile;
    final sealed = await moreFileAt(file, rel).readAsBytes();
    if (!PaperCrypto.isSealed(sealed) ||
        await vault.read(homeId: entry.homeId, rel: relativePath) == null) {
      return FilePlaced.badFile;
    }
    final replaced = <String>[];
    final placed = await db.transaction(() async {
      // Looked at again: a withdrawal or removal may have come in while the
      // bytes were on the way.
      final e = await _entry(facts.parentId);
      if (e == null) return _missing(facts.parentId);
      final still =
          await (db.select(db.localFileTransfers)..where(
                (t) =>
                    t.fileId.equals(row.fileId) &
                    t.direction.equals(FileTransferDirection.down),
              ))
              .getSingleOrNull();
      if (!e.isShared ||
          still == null ||
          await db.isTombstoned(fileTombstoneId(facts.fileId))) {
        return FilePlaced.dropped;
      }
      // One photo and one voice note per entry, as on the author's phone:
      // the newer file takes the place of the one it replaced.
      final old =
          await (db.select(db.localMoodAttachments)..where(
                (t) =>
                    t.entryId.equals(e.id) &
                    t.kind.equals(kind) &
                    t.id.equals(facts.fileId).not(),
              ))
              .get();
      for (final o in old) {
        replaced.add(o.localPath);
        await (db.delete(
          db.localMoodAttachments,
        )..where((t) => t.id.equals(o.id))).go();
      }
      await db
          .into(db.localMoodAttachments)
          .insert(
            LocalMoodAttachment(
              id: facts.fileId,
              entryId: e.id,
              kind: kind,
              localPath: relativePath,
            ),
            mode: InsertMode.insertOrIgnore,
          );
      return FilePlaced.placed;
    });
    for (final p in replaced) {
      final r = safeMoreRelativePath(p);
      if (r == null) continue;
      try {
        final f = moreFileAt(file, r);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    return placed;
  }

  /// An entry that is not here: withdrawn (its file goes) or not come yet.
  Future<FilePlaced> _missing(String entryId) async =>
      await db.isTombstoned(moodEntryTombstoneId(entryId))
      ? FilePlaced.dropped
      : FilePlaced.notYet;

  Future<LocalMoodEntry?> _entry(String id) => (db.select(
    db.localMoodEntries,
  )..where((t) => t.id.equals(id))).getSingleOrNull();
}

/// The engine's placer for both owners: papers (`V3.18f`) and mood
/// (`V3.18g`).
FilePlacer fileSyncPlacer({
  required FilePlacer paper,
  required FilePlacer mood,
}) =>
    (row, facts, rel) => row.owner == FileTransferOwner.mood
    ? mood(row, facts, rel)
    : paper(row, facts, rel);
