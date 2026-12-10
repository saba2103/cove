// A shared paper's files arrive on the other phone (`V3.18f`). The engine
// (`V3.18d`) downloads the sealed bytes and writes them where the app keeps
// paper files; this places them: the version and file rows, in one
// transaction. The bytes stay sealed on disk, as every other paper file.
import 'dart:math' show max;

import 'package:drift/drift.dart';

import '../../sync/db/app_database.dart';
import '../more/files/file_sync_service.dart';
import '../more/files/file_transfers.dart';
import '../more/more_data.dart';
import 'paper_crypto.dart';
import 'paper_file_store.dart';

class PaperFileDownloads {
  PaperFileDownloads({required this.db, required this.store});

  final AppDatabase db;
  final PaperFileStore store;

  /// The engine's [FilePlacer] for papers. A mood file is `V3.18g`'s, so it
  /// waits here.
  Future<FilePlaced> place(
    LocalFileTransfer row,
    StoredFileFacts facts,
    String relativePath,
  ) async {
    if (row.owner != FileTransferOwner.paper || facts.versionId == null) {
      return FilePlaced.notYet;
    }
    final paper = await _paper(facts.parentId);
    if (paper == null) return _missing(facts.parentId);
    // Wrong key or tampered: not kept, and the paper keeps working.
    if (!await store.opens(relativePath, homeId: paper.homeId)) {
      return FilePlaced.badFile;
    }
    return db.transaction(() async {
      // Looked at again: a withdrawal, delete or removal may have come in
      // while the bytes were on the way.
      final p = await _paper(facts.parentId);
      if (p == null) return _missing(facts.parentId);
      final still =
          await (db.select(db.localFileTransfers)..where(
                (t) =>
                    t.fileId.equals(row.fileId) &
                    t.direction.equals(FileTransferDirection.down),
              ))
              .getSingleOrNull();
      if (p.deletedAt != null ||
          p.visibility != 'both' ||
          still == null ||
          await db.isTombstoned(fileTombstoneId(facts.fileId))) {
        return FilePlaced.dropped;
      }
      final versionId = facts.versionId!;
      await db
          .into(db.localPaperVersions)
          .insert(
            LocalPaperVersionsCompanion.insert(
              id: versionId,
              paperId: p.id,
              isCurrent: const Value(false),
              addedAt: facts.versionAddedAt ?? facts.addedAt,
              endsOn: Value(facts.versionEndsOn),
            ),
            mode: InsertMode.insertOrIgnore,
          );
      await db
          .into(db.localPaperFiles)
          .insert(
            LocalPaperFile(
              id: facts.fileId,
              versionId: versionId,
              position: facts.position,
              localPath: relativePath,
              // The event carries the sealed size; the row keeps the plain
              // size, as on the sender's phone.
              bytes: max(0, facts.bytes - PaperCrypto.overhead),
              mime: facts.mime,
            ),
            mode: InsertMode.insertOrIgnore,
          );
      await markCurrentVersion(db, p.id);
      return FilePlaced.placed;
    });
  }

  /// A paper that is not here: withdrawn (its file goes) or not come yet.
  Future<FilePlaced> _missing(String paperId) async =>
      await db.isTombstoned(paperTombstoneId(paperId))
      ? FilePlaced.dropped
      : FilePlaced.notYet;

  Future<LocalPaper?> _paper(String id) => (db.select(
    db.localPapers,
  )..where((t) => t.id.equals(id))).getSingleOrNull();
}

/// Which version is current on the partner's phone (`V3.18f`): the one with
/// the latest `addedAt` among the versions this phone has for the paper
/// (ties: the larger id, as `_tidyVersion` does). The event's `is_current`
/// is a hint only: versions arrive in any order, so an old version arriving
/// after a new one never takes over, and a newer one always does.
Future<void> markCurrentVersion(AppDatabase db, String paperId) async {
  final newest =
      await (db.select(db.localPaperVersions)
            ..where((t) => t.paperId.equals(paperId))
            ..orderBy([
              (t) => OrderingTerm.desc(t.addedAt),
              (t) => OrderingTerm.desc(t.id),
            ])
            ..limit(1))
          .getSingleOrNull();
  if (newest == null) return;
  await (db.update(db.localPaperVersions)
        ..where((t) => t.paperId.equals(paperId)))
      .write(const LocalPaperVersionsCompanion(isCurrent: Value(false)));
  await (db.update(db.localPaperVersions)..where((t) => t.id.equals(newest.id)))
      .write(const LocalPaperVersionsCompanion(isCurrent: Value(true)));
}
