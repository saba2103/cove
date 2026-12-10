// Local file transfer state (`V3.18b`, schema v23): where each paper file or
// mood photo / voice note is in its trip between the two phones. Pure Dart
// over Drift; local only (never in an event, never backed up or exported).
import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../sync/db/app_database.dart';

abstract final class FileTransferOwner {
  static const paper = 'paper';
  static const mood = 'mood';
}

abstract final class FileTransferDirection {
  static const up = 'up';
  static const down = 'down';

  /// The sender's stored copy is to be deleted (`V3.18d`). The row's
  /// `factsJson` holds `{"remote_name": ...}`, since its parent may be gone.
  static const remove = 'remove';
}

abstract final class FileTransferState {
  static const waiting = 'waiting';
  static const working = 'working';
  static const failed = 'failed';
  static const done = 'done';
  static const refused = 'refused';
}

class FileTransfers {
  FileTransfers(this.db, {DateTime Function()? clock, this.onQueued})
      : _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final DateTime Function() _clock;

  /// Called after anything is queued, so the engine can start (`V3.18d`).
  final void Function()? onQueued;

  /// Wait after the 1st, 2nd, 3rd, 4th failed try; the last step repeats.
  static const List<Duration> backoff = [
    Duration(seconds: 30),
    Duration(minutes: 2),
    Duration(minutes: 10),
    Duration(hours: 1),
    Duration(hours: 6),
  ];

  /// A 'working' row older than this was cut off (the app closed mid-try)
  /// and is due again.
  static const Duration staleWorking = Duration(minutes: 15);

  static Duration backoffAfter(int tries) =>
      backoff[tries.clamp(1, backoff.length) - 1];

  // Codes such as `too_big` or `badFile` (`V3.18d`); never a sentence.
  static final RegExp _code = RegExp(r'^[a-z][A-Za-z0-9_]{0,31}$');

  /// Only short codes are kept; anything else becomes 'error'.
  static String _safeReason(String reason) =>
      _code.hasMatch(reason) ? reason : 'error';

  $LocalFileTransfersTable get _t => db.localFileTransfers;

  Future<void> enqueueUp({
    required String fileId,
    required String owner,
    required String parentId,
    required int bytes,
  }) =>
      _enqueue(fileId, owner, parentId, FileTransferDirection.up, bytes);

  Future<void> enqueueDown({
    required String fileId,
    required String owner,
    required String parentId,
    required int bytes,
  }) =>
      _enqueue(fileId, owner, parentId, FileTransferDirection.down, bytes);

  /// Idempotent: a file already queued keeps its one row as it is.
  Future<void> _enqueue(String fileId, String owner, String parentId,
      String direction, int bytes) async {
    assert(owner == FileTransferOwner.paper || owner == FileTransferOwner.mood);
    await db.into(_t).insert(
          LocalFileTransfersCompanion.insert(
            fileId: fileId,
            owner: owner,
            parentId: parentId,
            direction: direction,
            bytes: bytes,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    onQueued?.call();
  }

  /// A file over the size limit (`V3.18e`): one 'refused' row, never tried,
  /// and the engine is not woken. Idempotent like [enqueueUp].
  Future<void> enqueueRefused({
    required String fileId,
    required String owner,
    required String parentId,
    required int bytes,
  }) =>
      db.into(_t).insert(
            LocalFileTransfersCompanion.insert(
              fileId: fileId,
              owner: owner,
              parentId: parentId,
              direction: FileTransferDirection.up,
              bytes: bytes,
              state: const Value(FileTransferState.refused),
              reason: const Value('too_big'),
            ),
            mode: InsertMode.insertOrIgnore,
          );

  /// Takes back the 'up' rows of [parentId] that have no stored copy yet
  /// (`V3.18e`: a paper made "Just you"). Stored copies stay for `V3.18h`.
  Future<int> unqueueUp(String parentId) => (db.delete(_t)
        ..where((r) =>
            r.parentId.equals(parentId) &
            r.direction.equals(FileTransferDirection.up) &
            r.storedAt.isNull()))
      .go();

  /// Queues the deletion of a stored copy (`V3.18d`). Becomes the file's one
  /// row, whatever it was, with a fresh count of tries.
  Future<void> enqueueRemove({
    required String fileId,
    required String owner,
    required String parentId,
    required String remoteName,
  }) async {
    await db.into(_t).insertOnConflictUpdate(
          LocalFileTransfersCompanion.insert(
            fileId: fileId,
            owner: owner,
            parentId: parentId,
            direction: FileTransferDirection.remove,
            bytes: 0,
            state: const Value(FileTransferState.waiting),
            tries: const Value(0),
            nextTryAt: const Value(null),
            reason: const Value(null),
            factsJson: Value(jsonEncode({'remote_name': remoteName})),
          ),
        );
    onQueued?.call();
  }

  /// The stored name of a 'remove' row, or null.
  static String? remoteNameOf(LocalFileTransfer row) {
    final raw = row.factsJson;
    if (raw == null) return null;
    try {
      final v = (jsonDecode(raw) as Map<String, dynamic>)['remote_name'];
      return v is String ? v : null;
    } catch (_) {
      return null;
    }
  }

  /// Puts a 'working' row back as it was, without counting a try (offline,
  /// not signed in, or held by the ceiling).
  Future<void> markPaused(String fileId, String state) => _update(
        fileId,
        LocalFileTransfersCompanion(state: Value(state)),
      );

  Future<int> drop(String fileId) =>
      (db.delete(_t)..where((r) => r.fileId.equals(fileId))).go();

  Future<LocalFileTransfer?> get(String fileId) =>
      (db.select(_t)..where((r) => r.fileId.equals(fileId))).getSingleOrNull();

  Future<void> markWorking(String fileId) => _update(
        fileId,
        LocalFileTransfersCompanion(
          state: const Value(FileTransferState.working),
          lastTryAt: Value(_clock()),
        ),
      );

  /// Done: for 'up' the stored copy now exists, so [LocalFileTransfer.storedAt]
  /// is set.
  Future<void> markDone(String fileId) async {
    final row = await get(fileId);
    if (row == null) return;
    final now = _clock();
    await _update(
      fileId,
      LocalFileTransfersCompanion(
        state: const Value(FileTransferState.done),
        nextTryAt: const Value(null),
        reason: const Value(null),
        storedAt: row.direction == FileTransferDirection.up
            ? Value(now)
            : const Value.absent(),
      ),
    );
  }

  /// One more failed try; due again after the next [backoff] step.
  Future<void> markFailed(String fileId, String reason) async {
    final row = await get(fileId);
    if (row == null) return;
    final now = _clock();
    final tries = row.tries + 1;
    await _update(
      fileId,
      LocalFileTransfersCompanion(
        state: const Value(FileTransferState.failed),
        tries: Value(tries),
        lastTryAt: Value(now),
        nextTryAt: Value(now.add(backoffAfter(tries))),
        reason: Value(_safeReason(reason)),
      ),
    );
  }

  /// Over the size limit: never tried again.
  Future<void> markRefused(String fileId, {String reason = 'too_big'}) =>
      _update(
        fileId,
        LocalFileTransfersCompanion(
          state: const Value(FileTransferState.refused),
          nextTryAt: const Value(null),
          reason: Value(_safeReason(reason)),
        ),
      );

  /// Waiting or failed rows whose time has come, plus 'working' rows cut off
  /// by the app closing. Oldest first: by due time, then in the order they
  /// were queued (`V3.18e`: a paper's current version goes first).
  Future<List<LocalFileTransfer>> due(DateTime now) {
    final stale = now.subtract(staleWorking);
    return (db.select(_t)
          ..where((r) =>
              (r.state.isIn(
                      [FileTransferState.waiting, FileTransferState.failed]) &
                  (r.nextTryAt.isNull() |
                      r.nextTryAt.isSmallerOrEqualValue(now))) |
              (r.state.equals(FileTransferState.working) &
                  (r.lastTryAt.isNull() |
                      r.lastTryAt.isSmallerOrEqualValue(stale))))
          ..orderBy([
            (r) => OrderingTerm(
                expression: r.nextTryAt, nulls: NullsOrder.first),
            (r) => OrderingTerm(expression: r.rowId),
          ]))
        .get();
  }

  Future<List<LocalFileTransfer>> forParent(String parentId) =>
      (db.select(_t)
            ..where((r) => r.parentId.equals(parentId))
            ..orderBy([(r) => OrderingTerm(expression: r.fileId)]))
          .get();

  /// Bytes of this home's stored copies the partner has not confirmed yet:
  /// 'up' rows with a stored copy and no `receivedAt`. Rows not yet uploaded
  /// are left out, so the ceiling never blocks itself.
  Future<int> outstandingBytes(String homeId) async {
    final row = await db.customSelect(
      'SELECT COALESCE(SUM(t.bytes), 0) AS total FROM local_file_transfers t '
      "WHERE t.direction = 'up' AND t.stored_at IS NOT NULL "
      'AND t.received_at IS NULL AND ('
      "(t.owner = 'paper' AND t.parent_id IN "
      '(SELECT id FROM local_papers WHERE home_id = ?1)) OR '
      "(t.owner = 'mood' AND t.parent_id IN "
      '(SELECT id FROM local_mood_entries WHERE home_id = ?1)))',
      variables: [Variable.withString(homeId)],
      readsFrom: {_t, db.localPapers, db.localMoodEntries},
    ).getSingle();
    return row.read<int>('total');
  }

  Future<int> removeForParent(String parentId) =>
      (db.delete(_t)..where((r) => r.parentId.equals(parentId))).go();

  Future<int> clearAll() => db.delete(_t).go();

  Future<void> _update(String fileId, LocalFileTransfersCompanion c) =>
      (db.update(_t)..where((r) => r.fileId.equals(fileId))).write(c);
}
