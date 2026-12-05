import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;

import '../../sync/db/app_database.dart';
import '../../sync/key_management/home_key_store.dart';
import '../../v3/documents/paper_crypto.dart';
import '../../v3/home/home_photo_store.dart';
import '../../v3/more/more_files.dart';
import 'drive_backup_remote.dart';

// Paper files, mood attachments and the Home photo (`V3.10d`), backed up one by one next to the envelope
// (`V3.8g` item 6, decided by Saba on 4 Dec 2026).
//
// - The envelope carries only a list (`fileList`): relative path, size,
//   SHA-256 of the uploaded bytes, and the name of the Drive copy.
// - A Drive copy is named after its SHA-256 (`cove-file-<sha>`), so it is
//   uploaded once and an unchanged file is never uploaded again. A copy no
//   longer listed is deleted by the next backup.
// - Paper files are already sealed with the home key, so their bytes go up as
//   they are, streamed from disk. Mood photos and voice notes are sealed on
//   the phone too since `V3.9e` and go up the same way. One the migration has
//   not sealed yet is sealed for the upload with the same home file key, with
//   a nonce taken from its content so the same file always gives the same
//   copy. Nothing goes to Drive in clear, and a restore writes every file
//   back sealed.

/// How a listed file was put on Drive.
abstract final class BackupFileForm {
  /// The bytes on the phone, already sealed (paper files).
  static const String raw = 'raw';

  /// Sealed for the backup with the home file key (mood attachments).
  static const String sealed = 'sealed';
}

/// One line of the envelope's file list.
@immutable
class BackupFileEntry {
  final String path;
  final int size;
  final String sha256;
  final String form;

  /// The home whose key sealed a [BackupFileForm.sealed] copy.
  final String? homeId;

  const BackupFileEntry({
    required this.path,
    required this.size,
    required this.sha256,
    this.form = BackupFileForm.raw,
    this.homeId,
  });

  String get driveName => 'cove-file-$sha256';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'path': path,
        'size': size,
        'sha256': sha256,
        'drive': driveName,
        'form': form,
        'home': ?homeId,
      };

  static BackupFileEntry? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final path = raw['path'];
    final size = raw['size'];
    final sha = raw['sha256'];
    if (path is! String || size is! num || sha is! String) return null;
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) return null;
    return BackupFileEntry(
      path: path,
      size: size.toInt(),
      sha256: sha,
      form: raw['form'] == BackupFileForm.sealed ? BackupFileForm.sealed : BackupFileForm.raw,
      homeId: raw['home'] as String?,
    );
  }

  static List<BackupFileEntry> listFrom(Object? raw) => raw is List
      ? raw.map(tryFromJson).whereType<BackupFileEntry>().toList()
      : const <BackupFileEntry>[];
}

@immutable
class BackupFilesUploadResult {
  final int uploaded;
  final int pending;
  const BackupFilesUploadResult({required this.uploaded, required this.pending});
}

@immutable
class BackupFilesRestoreResult {
  final int restored;

  /// Paths that did not come back: missing on Drive or failed their check.
  final List<String> missing;
  const BackupFilesRestoreResult({required this.restored, required this.missing});
}

typedef BackupFilesProgress = void Function(int done, int total);

/// Builds the file list, uploads and prunes Drive copies, and brings files
/// back on restore.
class BackupFiles {
  final AppDatabase db;
  final HomeKeyStore keyStore;
  final MoreFilesRoot filesRoot;

  BackupFiles({required this.db, required this.keyStore, required this.filesRoot});

  Future<Directory?> _root() async {
    try {
      return await filesRoot();
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // LIST
  // ---------------------------------------------------------------------------

  /// The list for the envelope: every referenced file that is on this phone.
  /// Hashes stream from disk, one file at a time.
  Future<List<BackupFileEntry>> index() async {
    if (db.schemaVersion < 21) return const <BackupFileEntry>[];
    final root = await _root();
    if (root == null) return const <BackupFileEntry>[];
    final moodHomes = await _moodHomes();
    final out = <BackupFileEntry>[];
    for (final p in await referencedMoreFilePaths(db)) {
      final rel = safeMoreRelativePath(p);
      if (rel == null) continue;
      final file = moreFileAt(root, rel);
      if (!await file.exists()) continue;
      if (rel.startsWith('papers/') || await _isSealedOnDisk(file)) {
        out.add(BackupFileEntry(
          path: rel,
          size: await file.length(),
          sha256: await Sha256Sink.ofStream(file.openRead()),
        ));
      } else {
        final homeId = moodHomes[rel];
        final sealed = homeId == null ? null : await _sealForBackup(file, homeId);
        if (sealed == null) continue; // No key here: it cannot leave sealed.
        out.add(BackupFileEntry(
          path: rel,
          size: sealed.length,
          sha256: Sha256Sink.ofBytes(sealed),
          form: BackupFileForm.sealed,
          homeId: homeId,
        ));
      }
    }
    out.addAll(await _homePhotos(root));
    return out;
  }

  /// The Home photos of each home, their order and focus points (`V3.10d`,
  /// `V3.11d`, `V3.11i`), sealed on the phone, so they go up as they are. Removal marks and parts
  /// still coming in stay behind.
  Future<List<BackupFileEntry>> _homePhotos(Directory root) async {
    final dir = Directory('${root.path}/${HomePhotoStore.folder}');
    if (!await dir.exists()) return const <BackupFileEntry>[];
    final out = <BackupFileEntry>[];
    await for (final home in dir.list(followLinks: false)) {
      if (home is! Directory) continue;
      await for (final f in home.list(followLinks: false)) {
        final name = f.uri.pathSegments.last;
        final kept = name.startsWith('photo_') || name.startsWith('order_') || name.startsWith('focus_');
        if (f is! File || !kept || !name.endsWith('.cvf')) continue;
        if (!await _isSealedOnDisk(f)) continue;
        final homeName = home.uri.pathSegments.where((s) => s.isNotEmpty).last;
        out.add(BackupFileEntry(
          path: '${HomePhotoStore.folder}/$homeName/$name',
          size: await f.length(),
          sha256: await Sha256Sink.ofStream(f.openRead()),
        ));
      }
    }
    out.sort((a, b) => a.path.compareTo(b.path));
    return out;
  }

  Future<Map<String, String>> _moodHomes() async {
    final rows = await db.customSelect(
      'SELECT a.local_path AS p, e.home_id AS h FROM local_mood_attachments a '
      'JOIN local_mood_entries e ON e.id = a.entry_id;',
    ).get();
    final out = <String, String>{};
    for (final r in rows) {
      final rel = safeMoreRelativePath(r.data['p'].toString());
      if (rel != null) out[rel] = r.data['h'].toString();
    }
    return out;
  }

  Future<Uint8List?> _fileKey(String homeId) async {
    final k = await keyStore.getKey(homeId);
    return k == null ? null : PaperCrypto.fileKey(k);
  }

  static Future<bool> _isSealedOnDisk(File file) async {
    final head = <int>[];
    await for (final c in file.openRead(0, PaperCrypto.overhead)) {
      head.addAll(c);
    }
    return PaperCrypto.isSealed(head);
  }

  /// The stable backup copy of a Mood file, from its plain bytes (a sealed
  /// file on the phone is opened first). Null with no key or a damaged file.
  Future<Uint8List?> _sealForBackup(File file, String homeId) async {
    final key = await _fileKey(homeId);
    if (key == null) return null;
    var plain = await file.readAsBytes();
    if (PaperCrypto.isSealed(plain)) {
      try {
        plain = PaperCrypto.open(key, plain);
      } on PaperFileDamagedException {
        return null;
      }
    }
    return PaperCrypto.sealStable(key, plain);
  }

  // ---------------------------------------------------------------------------
  // UPLOAD
  // ---------------------------------------------------------------------------

  /// Uploads every listed file that Drive does not have yet, one at a time,
  /// streamed. Stops before the next file
  /// once [shouldStop] says so (the nightly run's time limit); what is left
  /// goes up on the next run.
  Future<BackupFilesUploadResult> upload(
    BackupRemote remote,
    List<BackupFileEntry> entries, {
    bool Function()? shouldStop,
    BackupFilesProgress? onProgress,
  }) async {
    final copies = await remote.listFileCopies();
    final have = {for (final c in copies) c.name};
    final wanted = <String, BackupFileEntry>{};
    for (final e in entries) {
      if (!have.contains(e.driveName)) wanted.putIfAbsent(e.driveName, () => e);
    }
    final todo = wanted.values.toList();
    final root = await _root();
    var done = 0;
    if (todo.isNotEmpty) onProgress?.call(0, todo.length);
    for (final e in todo) {
      if (shouldStop?.call() ?? false) break;
      if (root == null) break;
      final file = moreFileAt(root, e.path);
      if (!await file.exists()) {
        done++;
        continue;
      }
      if (e.form == BackupFileForm.raw) {
        await remote.uploadFileCopy(e.driveName, file.openRead(), e.size);
      } else {
        final sealed = await _sealForBackup(file, e.homeId ?? '');
        if (sealed != null) {
          await remote.uploadFileCopy(e.driveName, Stream<List<int>>.value(sealed), sealed.length);
        }
      }
      done++;
      onProgress?.call(done, todo.length);
    }

    return BackupFilesUploadResult(uploaded: done, pending: todo.length - done);
  }

  /// Deletes every Drive copy no longer in [entries] (a deleted paper or
  /// version). Run after the new envelope is up, so the envelope before it
  /// never points at a copy that is gone while it is still the newest.
  Future<int> pruneCopies(BackupRemote remote, List<BackupFileEntry> entries) async {
    final listed = {for (final e in entries) e.driveName};
    var deleted = 0;
    for (final c in await remote.listFileCopies()) {
      if (listed.contains(c.name)) continue;
      try {
        await remote.delete(c.id);
        deleted++;
      } catch (_) {}
    }
    return deleted;
  }

  // ---------------------------------------------------------------------------
  // RESTORE
  // ---------------------------------------------------------------------------

  /// Brings back every listed file after the envelope. A file already here
  /// with the right SHA-256 is kept, so a stopped restore resumes where it
  /// was. Each download goes to a `.part` file, is checked, then renamed; a
  /// missing or damaged one is listed instead of failing the restore.
  Future<BackupFilesRestoreResult> restore(
    BackupRemote remote,
    List<BackupFileEntry> entries, {
    BackupFilesProgress? onProgress,
  }) async {
    final root = await _root();
    if (root == null || entries.isEmpty) {
      return BackupFilesRestoreResult(restored: 0, missing: [for (final e in entries) e.path]);
    }
    final copies = {for (final c in await remote.listFileCopies()) c.name: c.id};
    final missing = <String>[];
    var restored = 0;
    var done = 0;
    onProgress?.call(0, entries.length);
    for (final e in entries) {
      final rel = safeMoreRelativePath(e.path);
      if (rel == null) {
        missing.add(e.path);
      } else if (await _alreadyHere(root, rel, e)) {
        restored++;
      } else if (copies[e.driveName] case final id?) {
        if (await _download(remote, id, root, rel, e)) {
          restored++;
        } else {
          missing.add(rel);
        }
      } else {
        missing.add(rel);
      }
      done++;
      onProgress?.call(done, entries.length);
    }
    return BackupFilesRestoreResult(restored: restored, missing: missing);
  }

  Future<bool> _alreadyHere(Directory root, String rel, BackupFileEntry e) async {
    final file = moreFileAt(root, rel);
    if (!await file.exists()) return false;
    if (e.form == BackupFileForm.raw) {
      return await file.length() == e.size &&
          await Sha256Sink.ofStream(file.openRead()) == e.sha256;
    }
    final sealed = await _sealForBackup(file, e.homeId ?? '');
    return sealed != null && Sha256Sink.ofBytes(sealed) == e.sha256;
  }

  Future<bool> _download(
    BackupRemote remote,
    String id,
    Directory root,
    String rel,
    BackupFileEntry e,
  ) async {
    final file = moreFileAt(root, rel);
    await file.parent.create(recursive: true);
    final part = File('${file.path}.part');
    try {
      if (e.form == BackupFileForm.raw) {
        final hash = Sha256Sink();
        final sink = part.openWrite();
        try {
          await remote.downloadFileCopy(id, (stream) async {
            await for (final chunk in stream) {
              hash.add(chunk);
              sink.add(chunk);
            }
          });
        } finally {
          await sink.close();
        }
        if (hash.closeHex() != e.sha256) throw const PaperFileDamagedException();
        await part.rename(file.path);
      } else {
        final builder = BytesBuilder(copy: false);
        await remote.downloadFileCopy(id, (stream) async {
          await for (final chunk in stream) {
            builder.add(chunk);
          }
        });
        final sealed = builder.takeBytes();
        if (Sha256Sink.ofBytes(sealed) != e.sha256) throw const PaperFileDamagedException();
        final key = await _fileKey(e.homeId ?? '');
        if (key == null) throw const PaperFileDamagedException();
        // Throws PaperFileDamagedException when it does not open. Kept
        // sealed on the phone (`V3.9e`).
        PaperCrypto.open(key, sealed);
        await part.writeAsBytes(sealed, flush: true);
        await part.rename(file.path);
      }
      return true;
    } on PaperFileDamagedException {
      await _deleteQuietly(part);
      return false;
    } catch (_) {
      // A dropped connection stops the restore; it resumes from here.
      await _deleteQuietly(part);
      rethrow;
    }
  }

  static Future<void> _deleteQuietly(File f) async {
    try {
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
