// A shared paper's files go up (`V3.18e`, plan decision 5). Queues 'up'
// transfers for the files of a paper shared with both, on its owner's phone
// only; the engine (`V3.18d`) uploads them and writes `file_stored`. Nothing
// here waits for the network or fails because of it. Nothing is logged.
import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sync/db/app_database.dart';
import '../more/files/file_transfers.dart';
import 'paper_file_store.dart';

class PaperFileUploads {
  PaperFileUploads({
    required this.db,
    required this.transfers,
    required this.store,
    required this.viewerId,
  });

  final AppDatabase db;
  final FileTransfers transfers;
  final PaperFileStore store;

  /// The person using this phone. Only the owner's phone uploads a paper's
  /// files, so a downloaded copy never bounces back.
  final String Function() viewerId;

  /// Settings flag: the files of papers shared before this update were
  /// queued once (PROPOSED 2).
  static const String existingPassKey = 'cove_v3_18e_shared_paper_files_queued';

  bool _uploads(LocalPaper p) =>
      p.visibility == 'both' && p.deletedAt == null && p.ownerMemberId == viewerId();

  /// Queues [files] of [paper] (new ones just stored). Does nothing for a
  /// "Just you" paper or a paper this phone does not own.
  Future<void> queueFiles(LocalPaper paper, Iterable<LocalPaperFile> files) async {
    if (!_uploads(paper)) return;
    for (final f in files) {
      await _queue(paper, f);
    }
  }

  /// Queues every file of [paper]: the current version first, then History
  /// newest first, each in its order. Returns how many were queued.
  Future<int> queuePaper(LocalPaper paper, {bool skipMissing = false}) async {
    if (!_uploads(paper)) return 0;
    final versions = await (db.select(db.localPaperVersions)
          ..where((t) => t.paperId.equals(paper.id))
          ..orderBy([
            (t) => OrderingTerm.desc(t.isCurrent),
            (t) => OrderingTerm.desc(t.addedAt),
          ]))
        .get();
    var n = 0;
    for (final v in versions) {
      final files = await (db.select(db.localPaperFiles)
            ..where((t) => t.versionId.equals(v.id))
            ..orderBy([(t) => OrderingTerm.asc(t.position)]))
          .get();
      for (final f in files) {
        if (skipMissing &&
            await store.status(f, paper: paper, viewerId: viewerId()) !=
                PaperFileStatus.here) {
          continue; // didNotComeBack: skipped, not an error
        }
        await _queue(paper, f);
        n++;
      }
    }
    return n;
  }

  /// A paper made "Just you": nothing of it stays queued. Copies already
  /// stored are removed by `V3.18h`.
  Future<void> unqueuePaper(String paperId) => transfers.unqueueUp(paperId);

  /// PROPOSED 2: once after the update, queues every file of every paper
  /// already shared with both that this phone owns. Returns false when it
  /// had already run.
  Future<bool> queueExistingOnce({SharedPreferences? prefs}) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (p.getBool(existingPassKey) ?? false) return false;
    final papers = await (db.select(db.localPapers)
          ..where((t) => t.visibility.equals('both') & t.deletedAt.isNull()))
        .get();
    for (final paper in papers) {
      await queuePaper(paper, skipMissing: true);
    }
    await p.setBool(existingPassKey, true);
    return true;
  }

  Future<void> _queue(LocalPaper paper, LocalPaperFile f) =>
      f.bytes > PaperFileLimits.maxBytes
          ? transfers.enqueueRefused(
              fileId: f.id, owner: FileTransferOwner.paper, parentId: paper.id, bytes: f.bytes)
          : transfers.enqueueUp(
              fileId: f.id, owner: FileTransferOwner.paper, parentId: paper.id, bytes: f.bytes);
}
