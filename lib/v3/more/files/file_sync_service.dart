// The file sync engine (`V3.18d`): works the due rows of `LocalFileTransfers`
// through [FileSyncStorage]. It moves sealed bytes and never opens them.
// Nothing is logged: the outcome lives in the row's state and reason code.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show BooleanExpressionOperators, OrderingTerm;
import 'package:flutter/foundation.dart';

import '../../../sync/db/app_database.dart';
import '../../documents/paper_crypto.dart';
import '../more_data.dart';
import '../more_files.dart';
import '../more_writer.dart';
import 'file_sync_storage.dart';
import 'file_transfers.dart';

/// What a [FilePlacer] did with a downloaded file.
enum FilePlaced {
  /// The rows exist; the file is here.
  placed,

  /// The parent is not on this phone yet: the row stays 'waiting'.
  notYet,

  /// The parent was withdrawn or deleted, or the file removed: the row and
  /// the bytes go.
  dropped,

  /// The bytes do not open with the home key: deleted, failed `badFile`.
  badFile,
}

/// Places a downloaded file (V3.18f for papers, V3.18g for mood): the sealed
/// bytes are already at [relativePath]. For anything but
/// [FilePlaced.placed] the engine deletes the bytes.
typedef FilePlacer = Future<FilePlaced> Function(
  LocalFileTransfer row,
  StoredFileFacts facts,
  String relativePath,
);

class FileSyncService {
  FileSyncService({
    required this.db,
    required this.storage,
    required this.writer,
    required this.filesRoot,
    FileTransfers? transfers,
    this.placer,
    DateTime Function()? clock,
    int parallel = 2,
    this.retryTimers = false,
    this.writeBytes = _writeBytes,
  })  : transfers = transfers ?? FileTransfers(db, clock: clock),
        _clock = clock ?? DateTime.now,
        parallel = parallel.clamp(1, 2);

  final AppDatabase db;
  final FileSyncStorage storage;
  final MoreWriter writer;
  final MoreFilesRoot filesRoot;
  final FileTransfers transfers;
  final FilePlacer? placer;
  final DateTime Function() _clock;

  /// Transfers at the same time (1 or 2).
  final int parallel;

  /// While the app is open: run again when a stop for being offline or a
  /// backoff is over. Off in tests and in the background task.
  final bool retryTimers;

  /// Writes the bytes of a temp file (a test makes it run out of room).
  final Future<void> Function(File file, Uint8List bytes) writeBytes;

  /// A sealed file above this never uploads (10 MB plus the seal).
  static const int maxSealedBytes = MorePayloadCodec.maxStoredBytes;

  /// PROPOSED 3: stored copies the partner has not confirmed, per home.
  static const int homeCeilingBytes = 300 * 1024 * 1024;

  /// How soon to look again after a run stopped for being offline.
  static const Duration offlineRetry = Duration(minutes: 1);

  Future<void>? _running;
  bool _again = false;
  Timer? _timer;
  bool _stopped = false;
  final Map<String, int> _inFlightUp = <String, int>{};

  /// Works every due row. Never more than one run at a time: a call while a
  /// run is going joins it (and makes it look once more at the end).
  Future<void> run() {
    final current = _running;
    if (current != null) {
      _again = true;
      return current;
    }
    final f = _loop().whenComplete(() => _running = null);
    _running = f;
    return f;
  }

  /// Stops the retry timer (the app is going away).
  void dispose() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _loop() async {
    _timer?.cancel();
    do {
      _again = false;
      _stopped = false;
      await _pass();
    } while (_again && !_stopped);
    if (retryTimers) await _scheduleNext();
  }

  Future<void> _pass() async {
    if (!storage.isSignedIn) {
      _stopped = true;
      return;
    }
    final queue = await transfers.due(_clock());
    if (queue.isEmpty) return;
    Future<void> worker() async {
      while (queue.isNotEmpty && !_stopped) {
        await _one(queue.removeAt(0));
      }
    }

    await Future.wait([for (var i = 0; i < parallel; i++) worker()]);
  }

  Future<void> _one(LocalFileTransfer row) async {
    final before = row.state == FileTransferState.working
        ? FileTransferState.waiting
        : row.state;
    try {
      switch (row.direction) {
        case FileTransferDirection.up:
          await _upload(row, before);
        case FileTransferDirection.down:
          await _download(row, before);
        case FileTransferDirection.remove:
          await _remove(row);
      }
    } on FileSyncStorageException catch (e) {
      if (e.error == FileSyncError.offline ||
          e.error == FileSyncError.notSignedIn) {
        // Not this file's fault: no try is counted and the run stops.
        _stopped = true;
        await transfers.markPaused(row.fileId, before);
        return;
      }
      await transfers.markFailed(row.fileId, _code(e.error));
    } catch (_) {
      await transfers.markFailed(row.fileId, 'error');
    } finally {
      _inFlightUp.remove(row.fileId);
    }
  }

  Future<void> _upload(LocalFileTransfer row, String before) async {
    final source = await _localSource(row);
    if (source == null) {
      // The parent is private, deleted, or the file is gone: nothing to send.
      await transfers.drop(row.fileId);
      return;
    }
    final (homeId, facts0, file) = source;
    final length = await file.length();
    if (length > maxSealedBytes) {
      await transfers.markRefused(row.fileId);
      return;
    }
    final waiting = await transfers.outstandingBytes(homeId) +
        _inFlightUp.values.fold<int>(0, (s, b) => s + b);
    if (waiting + length > homeCeilingBytes) {
      // Held, not failed: picked up when `file_received` brings it down.
      if (row.state == FileTransferState.working) {
        await transfers.markPaused(row.fileId, before);
      }
      return;
    }
    _inFlightUp[row.fileId] = length;
    await transfers.markWorking(row.fileId);
    final bytes = await file.readAsBytes();
    if (!PaperCrypto.isSealed(bytes)) {
      await transfers.markRefused(row.fileId, reason: 'not_sealed');
      return;
    }
    final facts = facts0.withBytes(bytes.length);
    final remoteName = facts.remoteName(homeId);
    await storage.upload(remoteName, bytes);
    await transfers.markDone(row.fileId);
    final sent = await writer.fileStored(facts);
    if (!sent) {
      // The parent went private while the bytes were on the way.
      await transfers.enqueueRemove(
        fileId: row.fileId,
        owner: row.owner,
        parentId: row.parentId,
        remoteName: remoteName,
      );
    }
  }

  Future<void> _download(LocalFileTransfer row, String before) async {
    final raw = row.factsJson;
    final homeId = await _homeOfParent(row);
    final facts = raw == null || homeId == null
        ? null
        : MorePayloadCodec.decodeFileStored(
            _decodeJson(raw),
            homeId: homeId,
          );
    if (facts == null || homeId == null) {
      // The parent is not on this phone yet: wait for it (V3.18c's rule).
      if (row.state == FileTransferState.working) {
        await transfers.markPaused(row.fileId, before);
      }
      return;
    }
    final root = await filesRoot();
    if (root == null) return; // web: no files
    await transfers.markWorking(row.fileId);
    final bytes = await storage.download(facts.remoteName(homeId));
    if (bytes.length != facts.bytes || !PaperCrypto.isSealed(bytes)) {
      await transfers.markFailed(row.fileId, 'badFile');
      return;
    }
    final rel = downloadPathFor(facts);
    try {
      await _writeAtomically(root, rel, bytes, writeBytes);
    } on FileSystemException catch (e) {
      // Nothing partial is left: the temp file is gone.
      await transfers.markFailed(row.fileId, isNoRoom(e) ? 'noRoom' : 'error');
      return;
    }
    final place = placer;
    final placed = place == null ? FilePlaced.placed : await place(row, facts, rel);
    if (placed != FilePlaced.placed) await _deleteQuietly(root, rel);
    switch (placed) {
      case FilePlaced.placed:
        break;
      case FilePlaced.notYet:
        await transfers.markPaused(row.fileId, FileTransferState.waiting);
        return;
      case FilePlaced.dropped:
        await transfers.drop(row.fileId);
        return;
      case FilePlaced.badFile:
        await transfers.markFailed(row.fileId, 'badFile');
        return;
    }
    await transfers.markDone(row.fileId);
    await writer.fileReceived(
      owner: row.owner,
      parentId: row.parentId,
      fileId: row.fileId,
    );
  }

  /// The phone is out of room (ENOSPC on Android, iOS and macOS; disk full
  /// on Windows).
  static bool isNoRoom(FileSystemException e) {
    final code = e.osError?.errorCode;
    return code == 28 || code == 112 || code == 39;
  }

  static Future<void> _deleteQuietly(Directory root, String rel) async {
    try {
      final f = moreFileAt(root, rel);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  static Future<void> _writeBytes(File file, Uint8List bytes) =>
      file.writeAsBytes(bytes, flush: true);

  Future<void> _remove(LocalFileTransfer row) async {
    final name = FileTransfers.remoteNameOf(row);
    if (name == null) {
      await transfers.drop(row.fileId);
      return;
    }
    await transfers.markWorking(row.fileId);
    await storage.remove([name]);
    await transfers.drop(row.fileId);
  }

  /// Where a downloaded file goes, by the app's existing path rules (a paper
  /// file as `PaperFileStore.relativePathFor`).
  static String downloadPathFor(StoredFileFacts f) =>
      f.owner == FileTransferOwner.paper
          ? 'papers/${f.parentId}/${f.fileId}.enc'
          : 'mood/${f.parentId}/${f.fileId}.enc';

  /// Writes to a temp file in the same folder and renames, so nothing
  /// partial is left. Bad bytes never reach here.
  static Future<void> _writeAtomically(
    Directory root,
    String rel,
    Uint8List bytes,
    Future<void> Function(File, Uint8List) writeBytes,
  ) async {
    final safe = safeMoreRelativePath(rel);
    if (safe == null) throw const FileSystemException('bad path');
    final target = moreFileAt(root, safe);
    await target.parent.create(recursive: true);
    final tmp = File('${target.path}.part');
    try {
      await writeBytes(tmp, bytes);
      await tmp.rename(target.path);
    } catch (_) {
      if (await tmp.exists()) await tmp.delete();
      rethrow;
    }
  }

  /// The home, facts and sealed file of an 'up' row, or null when its parent
  /// is not shared any more or the file is missing.
  Future<(String, StoredFileFacts, File)?> _localSource(
    LocalFileTransfer row,
  ) async {
    final homeId = await _homeOfParent(row, sharedOnly: true);
    final root = await filesRoot();
    if (homeId == null || root == null) return null;
    final StoredFileFacts facts;
    final String path;
    if (row.owner == FileTransferOwner.paper) {
      final file = await (db.select(db.localPaperFiles)
            ..where((t) => t.id.equals(row.fileId)))
          .getSingleOrNull();
      if (file == null) return null;
      final version = await (db.select(db.localPaperVersions)
            ..where((t) => t.id.equals(file.versionId)))
          .getSingleOrNull();
      if (version == null) return null;
      path = file.localPath;
      facts = StoredFileFacts(
        fileId: file.id,
        owner: FileTransferOwner.paper,
        parentId: row.parentId,
        position: file.position,
        bytes: file.bytes,
        mime: file.mime,
        addedAt: version.addedAt,
        versionId: version.id,
        versionAddedAt: version.addedAt,
        versionEndsOn: version.endsOn,
        isCurrent: version.isCurrent,
      );
    } else {
      final all = await (db.select(db.localMoodAttachments)
            ..where((t) => t.entryId.equals(row.parentId))
            // The attachment's order (`V3.18g`): the photo, then the voice
            // note (as `moodAttachmentsInOrder`).
            ..orderBy([
              (t) => OrderingTerm(expression: t.kind),
              (t) => OrderingTerm(expression: t.id),
            ]))
          .get();
      final i = all.indexWhere((a) => a.id == row.fileId);
      if (i < 0) return null;
      final a = all[i];
      path = a.localPath;
      facts = StoredFileFacts(
        fileId: a.id,
        owner: FileTransferOwner.mood,
        parentId: row.parentId,
        position: i,
        bytes: 1,
        mime: a.kind == 'voice' ? 'audio/mp4' : 'image/jpeg',
        addedAt: _clock().toUtc(),
        kind: a.kind,
      );
    }
    final rel = safeMoreRelativePath(path);
    if (rel == null) return null;
    final file = moreFileAt(root, rel);
    if (!await file.exists()) return null;
    return (homeId, facts, file);
  }

  /// The home of the row's paper or mood entry. With [sharedOnly], null
  /// unless the paper is with both (not deleted) or the entry is shared.
  Future<String?> _homeOfParent(
    LocalFileTransfer row, {
    bool sharedOnly = false,
  }) async {
    if (row.owner == FileTransferOwner.paper) {
      final p = await (db.select(db.localPapers)
            ..where((t) => t.id.equals(row.parentId)))
          .getSingleOrNull();
      if (p == null) return null;
      if (sharedOnly && (p.visibility != 'both' || p.deletedAt != null)) {
        return null;
      }
      return p.homeId;
    }
    final e = await (db.select(db.localMoodEntries)
          ..where((t) => t.id.equals(row.parentId)))
        .getSingleOrNull();
    if (e == null) return null;
    if (sharedOnly && !e.isShared) return null;
    return e.homeId;
  }

  Future<void> _scheduleNext() async {
    Duration? wait;
    if (_stopped) {
      wait = offlineRetry;
    } else {
      final rows = await (db.select(db.localFileTransfers)
            ..where((t) =>
                t.state.equals(FileTransferState.failed) &
                t.nextTryAt.isNotNull())
            ..orderBy([(t) => OrderingTerm(expression: t.nextTryAt)])
            ..limit(1))
          .get();
      if (rows.isNotEmpty) {
        final d = rows.first.nextTryAt!.difference(_clock());
        wait = d.isNegative ? Duration.zero : d;
      }
    }
    if (wait == null) return;
    _timer = Timer(wait, () => unawaited(run()));
  }

  static String _code(FileSyncError e) => switch (e) {
        FileSyncError.offline => 'offline',
        FileSyncError.notSignedIn => 'not_signed_in',
        FileSyncError.tooBig => 'too_big',
        FileSyncError.noBucketOrRules => 'no_bucket_or_rules',
        FileSyncError.serverBusy => 'server_busy',
        FileSyncError.other => 'other',
      };

  static Map<String, dynamic> _decodeJson(String raw) {
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return const <String, dynamic>{};
    }
  }

}

extension on StoredFileFacts {
  StoredFileFacts withBytes(int bytes) => StoredFileFacts(
        fileId: fileId,
        owner: owner,
        parentId: parentId,
        position: position,
        bytes: bytes,
        mime: mime,
        addedAt: addedAt,
        versionId: versionId,
        versionAddedAt: versionAddedAt,
        versionEndsOn: versionEndsOn,
        isCurrent: isCurrent,
        kind: kind,
      );
}
