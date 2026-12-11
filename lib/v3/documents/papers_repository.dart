import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show immutable;

import '../../core/utils/uuid_generator.dart';
import '../../sync/db/app_database.dart';
import '../more/more_data.dart';
import '../more/more_writer.dart';
import 'paper_file_store.dart';
import 'paper_file_uploads.dart';

// Documents data layer (`V3.8g` item 3). No screens. Every paper write goes
// through `MoreWriter`, so a paper shared with both syncs its details only
// and a paper kept to its owner never leaves this phone. Nothing here logs.
// A shared paper's files are queued for the other phone after its details
// event (`V3.18e`, through [PaperFileUploads]); never waited on.

/// Keys in `LocalPapers.detailsJson`.
abstract final class PaperDetailKeys {
  static const String insurer = 'insurer';

  /// The last four of a policy or card number, never more.
  static const String policyLast4 = 'policyLast4';
  static const String covers = 'covers';
  static const String note = 'note';
}

/// The policy number is kept as its last four digits only (rule 7).
abstract final class PaperLastFour {
  static final RegExp _valid = RegExp(r'^\d{4}$');

  static bool isValid(String v) => _valid.hasMatch(v);

  /// "Ends in 4417" (frame 486:33719).
  static String label(String last4) => 'Ends in $last4';

  /// For the field: digits only, at most four. Anything longer is refused.
  static final List<TextInputFormatter> inputFormatters = <TextInputFormatter>[
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(4),
  ];
}

/// Thrown when details carry more than the last four of a number.
class PaperDetailsRefusedException implements Exception {
  const PaperDetailsRefusedException();
  @override
  String toString() => 'Use the last four digits only.';
}

/// Checks [details] before they are stored: the policy number must be
/// exactly four digits. Returns them as JSON.
String encodePaperDetails(Map<String, dynamic> details) {
  final last4 = details[PaperDetailKeys.policyLast4];
  if (last4 != null && (last4 is! String || !PaperLastFour.isValid(last4))) {
    throw const PaperDetailsRefusedException();
  }
  return jsonEncode(details);
}

/// Reads `detailsJson` safely.
Map<String, dynamic> decodePaperDetails(String raw) {
  try {
    final v = jsonDecode(raw);
    return v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};
  } on FormatException {
    return <String, dynamic>{};
  }
}

/// A new file for a paper: its bytes and whether it is a photo.
@immutable
class PaperUpload {
  final Uint8List bytes;
  final bool photo;
  const PaperUpload(this.bytes, {this.photo = false});
}

/// Whether [viewerId] can see [paper]: a shared paper, or one of their own.
/// A partner's private paper never counts, even if a row were present.
bool paperVisibleTo(LocalPaper paper, String viewerId) =>
    paper.deletedAt == null &&
    (paper.visibility == 'both' || paper.ownerMemberId == viewerId);

/// "4 papers · 1 private": `private` counts the viewer's own private papers.
@immutable
class PaperFolderCount {
  final int papers;
  final int private;
  const PaperFolderCount({required this.papers, required this.private});

  static const PaperFolderCount zero = PaperFolderCount(papers: 0, private: 0);

  @override
  bool operator ==(Object other) =>
      other is PaperFolderCount && other.papers == papers && other.private == private;

  @override
  int get hashCode => Object.hash(papers, private);

  @override
  String toString() => 'PaperFolderCount($papers, $private)';
}

/// Counts per folder id for [viewerId].
Map<String, PaperFolderCount> paperCountsByFolder(
  Iterable<LocalPaper> papers,
  String viewerId,
) {
  final out = <String, PaperFolderCount>{};
  for (final p in papers) {
    if (!paperVisibleTo(p, viewerId)) continue;
    final c = out[p.folderId] ?? PaperFolderCount.zero;
    out[p.folderId] = PaperFolderCount(
      papers: c.papers + 1,
      private: c.private + (p.visibility == 'justOwner' ? 1 : 0),
    );
  }
  return out;
}

/// "Coming up": papers whose date is within [days] days or already past,
/// soonest first (`V3.8g` item 3).
List<LocalPaper> papersComingUp(
  Iterable<LocalPaper> papers, {
  required String viewerId,
  required DateTime today,
  int days = 90,
}) {
  final cutoff = paperDateKey(DateTime(today.year, today.month, today.day + days));
  final out = papers
      .where((p) => paperVisibleTo(p, viewerId))
      .where((p) => p.endsOn != null && p.endsOn!.compareTo(cutoff) <= 0)
      .toList()
    ..sort((a, b) {
      final c = a.endsOn!.compareTo(b.endsOn!);
      return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return out;
}

String paperDateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Folders, papers and versions (`V3.8g` item 3).
class PapersRepository {
  final AppDatabase db;
  final MoreWriter writer;
  final PaperFileStore files;
  final DateTime Function() _now;

  /// Called after every paper write (reminders are planned again).
  final Future<void> Function()? onPapersChanged;

  /// Queues a shared paper's files to go up (`V3.18e`). Null on web.
  final PaperFileUploads? uploads;

  PapersRepository({
    required this.db,
    required this.writer,
    required this.files,
    DateTime Function()? now,
    this.onPapersChanged,
    this.uploads,
  }) : _now = now ?? DateTime.now;

  /// Queueing never fails a paper write: a miss is picked up by the next
  /// "make it shared" or left on this phone.
  Future<void> _queue(Future<void> Function(PaperFileUploads u) f) async {
    final u = uploads;
    if (u == null) return;
    try {
      await f(u);
    } catch (_) {}
  }

  Future<void> _changed() async {
    try {
      await onPapersChanged?.call();
    } catch (_) {}
  }

  // --- folders (local to this phone; the eight defaults have fixed ids) ---

  Future<void> renameFolder(String folderId, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    await (db.update(db.localDocFolders)..where((t) => t.id.equals(folderId)))
        .write(LocalDocFoldersCompanion(name: Value(clean)));
  }

  /// Adds a folder at the end, on this phone only (`V3.8h`). Returns its id.
  Future<String> addFolder(String homeId, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('A folder needs a name.');
    final existing = await db.getDocFolders(homeId);
    final next = existing.isEmpty
        ? 0
        : existing.map((f) => f.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final id = generateCoveUuid();
    await db.into(db.localDocFolders).insert(LocalDocFoldersCompanion.insert(
          id: id,
          homeId: homeId,
          name: clean,
          sortOrder: Value(next),
        ));
    return id;
  }

  /// Puts the home's folders in the order of [folderIds].
  Future<void> reorderFolders(String homeId, List<String> folderIds) async {
    await db.transaction(() async {
      for (var i = 0; i < folderIds.length; i++) {
        await (db.update(db.localDocFolders)
              ..where((t) => t.id.equals(folderIds[i]) & t.homeId.equals(homeId)))
            .write(LocalDocFoldersCompanion(sortOrder: Value(i)));
      }
    });
  }

  /// How many papers on this phone are in [folderId] (what Delete moves).
  Future<int> papersInFolder(String homeId, String folderId) async => (await _inFolder(homeId, folderId)).length;

  Future<List<LocalPaper>> _inFolder(String homeId, String folderId) => (db.select(db.localPapers)
        ..where((t) => t.homeId.equals(homeId) & t.folderId.equals(folderId) & t.deletedAt.isNull()))
      .get();

  /// Deletes a folder (`V3.19c`, PROPOSED 5). Its papers on this phone move
  /// to [moveTo] first; the last folder of a home is never deleted. A
  /// default folder is tombstoned so it is not made again. Returns what
  /// puts it all back (the toast's Undo), or null when nothing went.
  Future<Future<void> Function()?> deleteFolder(String homeId, String folderId, {String? moveTo}) async {
    final folders = await db.getDocFolders(homeId);
    final folder = folders.where((f) => f.id == folderId).firstOrNull;
    if (folder == null || folders.length <= 1) return null;
    final inIt = await _inFolder(homeId, folderId);
    if (inIt.isNotEmpty && (moveTo == null || moveTo == folderId || !folders.any((f) => f.id == moveTo))) {
      throw ArgumentError('A folder with papers needs somewhere to move them.');
    }
    for (final p in inIt) {
      await movePaper(p.id, moveTo!);
    }
    await (db.delete(db.localDocFolders)..where((t) => t.id.equals(folderId))).go();
    if (folder.isDefault) await db.recordTombstone(folderId, 'doc_folder');
    return () async {
      await db.into(db.localDocFolders).insertOnConflictUpdate(folder);
      if (folder.isDefault) await db.clearTombstone(folderId);
      for (final p in inIt) {
        await movePaper(p.id, folderId);
      }
    };
  }

  // --- papers ---

  /// Adds a paper with its first version and files. Returns the paper.
  Future<LocalPaper> addPaper({
    required String homeId,
    required String folderId,
    required String name,
    required String ownerMemberId,
    String visibility = 'justOwner',
    String? endsOn,
    String kind = 'ends',
    List<int> remindDays = const <int>[30, 7],
    Map<String, dynamic> details = const <String, dynamic>{},
    List<PaperUpload> uploads = const <PaperUpload>[],
  }) async {
    _checkValues(visibility: visibility, kind: kind);
    final detailsJson = encodePaperDetails(details);
    final now = _now().toUtc();
    final paper = LocalPaper(
      id: generateCoveUuid(),
      homeId: homeId,
      folderId: folderId,
      name: name.trim(),
      ownerMemberId: ownerMemberId,
      visibility: visibility,
      endsOn: endsOn,
      kind: kind,
      remindDaysJson: jsonEncode(remindDays),
      detailsJson: detailsJson,
      createdAt: now,
      updatedAt: now,
    );
    final (_, written) = await _addVersion(paper, endsOn: endsOn, uploads: uploads);
    await writer.savePaper(paper);
    await _queue((u) => u.queueFiles(paper, written));
    await _changed();
    return paper;
  }

  /// Edits a paper's name, date, kind, reminders or details.
  Future<void> editPaper(
    String paperId, {
    String? name,
    String? Function()? endsOn,
    String? kind,
    List<int>? remindDays,
    Map<String, dynamic>? details,
  }) async {
    final p = await _paper(paperId);
    if (p == null) return;
    if (kind != null) _checkValues(visibility: p.visibility, kind: kind);
    final next = p.copyWith(
      name: name?.trim(),
      endsOn: endsOn != null ? Value(endsOn()) : const Value.absent(),
      kind: kind,
      remindDaysJson: remindDays != null ? jsonEncode(remindDays) : null,
      detailsJson: details != null ? encodePaperDetails(details) : null,
    );
    if (endsOn != null) {
      final current = await currentVersion(paperId);
      if (current != null) {
        await (db.update(db.localPaperVersions)..where((t) => t.id.equals(current.id)))
            .write(LocalPaperVersionsCompanion(endsOn: Value(next.endsOn)));
      }
    }
    await writer.savePaper(next);
    await _changed();
  }

  Future<void> movePaper(String paperId, String folderId) async {
    final p = await _paper(paperId);
    if (p == null || p.folderId == folderId) return;
    await writer.savePaper(p.copyWith(folderId: folderId));
    await _changed();
  }

  /// "Who sees it": `both` syncs details; `justOwner` sends a tombstone so the
  /// other phone drops its copy. Only the owner may change it.
  Future<void> setVisibility(String paperId, String visibility, {required String viewerId}) async {
    final p = await _paper(paperId);
    if (p == null || p.visibility == visibility || p.ownerMemberId != viewerId) return;
    _checkValues(visibility: visibility, kind: p.kind);
    final next = p.copyWith(visibility: visibility);
    await writer.savePaper(next);
    // Details first (above), then every file; "Just you" takes back the queue.
    await _queue((u) async => visibility == 'both'
        ? await u.queuePaper(next)
        : await u.unqueuePaper(paperId));
    await _changed();
  }

  /// Deletes a paper and the bytes of every version's files. Its stored
  /// copies go when the withdrawal is applied (`V3.18h`); anything not yet
  /// sent is taken back here.
  Future<void> deletePaper(String paperId) async {
    await writer.deletePaper(paperId);
    await _queue((u) async => u.unqueuePaper(paperId));
    await files.deletePaperFiles(paperId);
    await _changed();
  }

  // --- versions ---

  /// "Add the new policy": the new files and date become the current version;
  /// the old one moves to History.
  Future<LocalPaperVersion> addNewVersion(
    String paperId, {
    String? endsOn,
    List<PaperUpload> uploads = const <PaperUpload>[],
  }) async {
    final p = await _paper(paperId);
    if (p == null) throw StateError('No such paper.');
    final (version, written) = await _addVersion(p, endsOn: endsOn, uploads: uploads);
    final next = p.copyWith(endsOn: Value(endsOn));
    await writer.savePaper(next);
    await _queue((u) => u.queueFiles(next, written));
    await _changed();
    return version;
  }

  /// The one place files are added to a paper; each gets a new id, so a
  /// replaced file or a new version is a new stored object (`V3.18e`).
  Future<(LocalPaperVersion, List<LocalPaperFile>)> _addVersion(
    LocalPaper paper, {
    required String? endsOn,
    required List<PaperUpload> uploads,
  }) async {
    final version = LocalPaperVersion(
      id: generateCoveUuid(),
      paperId: paper.id,
      isCurrent: true,
      addedAt: _now().toUtc(),
      endsOn: endsOn,
    );
    // Check every file before anything is written.
    for (final u in uploads) {
      checkPaperFile(u.bytes, photo: u.photo);
    }
    final written = <LocalPaperFile>[];
    try {
      for (var i = 0; i < uploads.length; i++) {
        written.add(await files.add(
          homeId: paper.homeId,
          paperId: paper.id,
          versionId: version.id,
          position: i + 1,
          bytes: uploads[i].bytes,
          photo: uploads[i].photo,
        ));
      }
    } catch (_) {
      await files.deleteVersionFiles(version.id);
      rethrow;
    }
    await db.transaction(() async {
      await (db.update(db.localPaperVersions)..where((t) => t.paperId.equals(paper.id)))
          .write(const LocalPaperVersionsCompanion(isCurrent: Value(false)));
      await db.into(db.localPaperVersions).insert(version);
    });
    return (version, written);
  }

  /// Deletes one earlier version and its files. The current one stays. On
  /// the owner's phone a shared paper's other phone drops them too, and the
  /// stored copies go (`V3.18h`: `file_removed`, then the removal).
  Future<void> deleteVersion(String versionId) async {
    final v = await (db.select(db.localPaperVersions)..where((t) => t.id.equals(versionId)))
        .getSingleOrNull();
    if (v == null || v.isCurrent) return;
    final paper = await _paper(v.paperId);
    if (paper != null) {
      await _queue((u) => u.versionDeleted(paper, versionId, writer));
    }
    await files.deleteVersionFiles(versionId);
    await (db.delete(db.localPaperVersions)..where((t) => t.id.equals(versionId))).go();
  }

  Future<LocalPaperVersion?> currentVersion(String paperId) =>
      (db.select(db.localPaperVersions)
            ..where((t) => t.paperId.equals(paperId) & t.isCurrent.equals(true))
            ..limit(1))
          .getSingleOrNull();

  /// History: the earlier versions, newest first.
  Future<List<LocalPaperVersion>> history(String paperId) =>
      (db.select(db.localPaperVersions)
            ..where((t) => t.paperId.equals(paperId) & t.isCurrent.equals(false))
            ..orderBy([(t) => OrderingTerm.desc(t.addedAt)]))
          .get();

  Future<List<LocalPaperFile>> filesOf(String versionId) =>
      (db.select(db.localPaperFiles)
            ..where((t) => t.versionId.equals(versionId))
            ..orderBy([(t) => OrderingTerm.asc(t.position)]))
          .get();

  Future<LocalPaper?> _paper(String id) =>
      (db.select(db.localPapers)..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
          .getSingleOrNull();

  static void _checkValues({required String visibility, required String kind}) {
    if (!MoreValues.paperVisibilities.contains(visibility) ||
        !MoreValues.paperKinds.contains(kind)) {
      throw ArgumentError('Unknown paper value.');
    }
  }
}
