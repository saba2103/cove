import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/storage/app_file_stores.dart' show appTemporaryDirectory;
import '../../../core/utils/uuid_generator.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/key_management/home_key_store.dart';
import '../../documents/paper_crypto.dart';
import '../more_files.dart';

/// The scratch folder for decrypted playback copies and the recorder's raw
/// file (tests use a temp one).
typedef MoodScratchRoot = Future<Directory?> Function();

/// `<app temp>/cove_mood`. Emptied when the Mood page closes and at app start.
Future<Directory?> defaultMoodScratchRoot() async {
  if (kIsWeb) return null;
  final tmp = await appTemporaryDirectory();
  return Directory('${tmp.path}${Platform.pathSeparator}cove_mood');
}

/// What one migration run did.
@immutable
class MoodMigrationResult {
  final int sealed;
  final int alreadySealed;

  /// Plain files left as they were (no key, or the check failed); the next
  /// run tries again.
  final int failed;
  const MoodMigrationResult({
    required this.sealed,
    required this.alreadySealed,
    required this.failed,
  });
}

/// Mood photos and voice notes, sealed at rest (`V3.9e`) with the paper file
/// key and format (`PaperCrypto`, `CVF1`). Decrypted bytes live in memory, or
/// for the player in a scratch file removed when the page closes and at app
/// start. Nothing goes to the gallery or downloads.
class MoodFileVault {
  final HomeKeyStore keyStore;
  final MoreFilesRoot root;
  final MoodScratchRoot scratch;

  /// Seals for the migration; tests swap it to prove the check.
  @visibleForTesting
  final Uint8List Function(Uint8List key, Uint8List plain) sealer;

  MoodFileVault({
    required this.keyStore,
    MoreFilesRoot? root,
    MoodScratchRoot? scratch,
    Uint8List Function(Uint8List key, Uint8List plain)? sealer,
  }) : root = root ?? defaultMoreFilesRoot,
       scratch = scratch ?? defaultMoodScratchRoot,
       sealer = sealer ?? PaperCrypto.seal;

  /// Smaller files seal and open in place; an isolate costs more than that.
  static const int _inlineLimit = 64 * 1024;

  Future<Uint8List?> _key(String homeId) async {
    final k = await keyStore.getKey(homeId);
    return k == null ? null : PaperCrypto.fileKey(k);
  }

  Future<File?> _file(String rel) async {
    final safe = safeMoreRelativePath(rel);
    final dir = await _safe(root);
    return safe == null || dir == null ? null : moreFileAt(dir, safe);
  }

  /// Seals [bytes] and writes them to [rel]. False (nothing written) when
  /// there is no key for [homeId] or no private folder.
  Future<bool> write({
    required String homeId,
    required String rel,
    required List<int> bytes,
  }) async {
    final key = await _key(homeId);
    final file = await _file(rel);
    if (key == null || file == null) return false;
    final plain = Uint8List.fromList(bytes);
    final sealed = plain.length < _inlineLimit
        ? PaperCrypto.seal(key, plain)
        : await PaperCrypto.sealInBackground(key, plain);
    await file.parent.create(recursive: true);
    final part = File('${file.path}.part');
    await part.writeAsBytes(sealed, flush: true);
    await part.rename(file.path);
    return true;
  }

  /// The plain bytes of [rel], in memory. A file the migration has not
  /// reached yet is still plain and comes back as it is. Null when missing,
  /// damaged or there is no key.
  Future<Uint8List?> read({required String homeId, required String rel}) async {
    final file = await _file(rel);
    if (file == null || !await file.exists()) return null;
    final bytes = await file.readAsBytes();
    if (!PaperCrypto.isSealed(bytes)) return bytes;
    final key = await _key(homeId);
    if (key == null) return null;
    try {
      return bytes.length < _inlineLimit
          ? PaperCrypto.open(key, bytes)
          : await PaperCrypto.openInBackground(key, bytes);
    } on PaperFileDamagedException {
      return null;
    }
  }

  /// Null when there is no folder, or the platform cannot say where it is.
  static Future<Directory?> _safe(Future<Directory?> Function() get) async {
    try {
      return await get();
    } catch (_) {
      return null;
    }
  }

  Future<Directory?> _scratchDir(String name) async {
    final s = await _safe(scratch);
    return s == null ? null : Directory('${s.path}/$name');
  }

  /// A decrypted copy of [rel] for the player, in the playback scratch
  /// folder. Removed by [clearPlayback].
  Future<File?> playbackCopy({
    required String homeId,
    required String rel,
    String extension = 'm4a',
  }) async {
    final plain = await read(homeId: homeId, rel: rel);
    final dir = await _scratchDir('play');
    if (plain == null || dir == null) return null;
    await dir.create(recursive: true);
    final f = File('${dir.path}/${generateCoveUuid()}.$extension');
    await f.writeAsBytes(plain, flush: true);
    return f;
  }

  /// Where the recorder writes its raw file before it is sealed.
  Future<File?> recorderFile(String id) async {
    final dir = await _scratchDir('rec');
    if (dir == null) return null;
    await dir.create(recursive: true);
    return File('${dir.path}/$id.m4a');
  }

  /// Seals the recorder's raw file into [rel] and deletes the raw one.
  Future<bool> keepRecording({
    required File recorded,
    required String homeId,
    required String rel,
  }) async {
    try {
      if (!await recorded.exists()) return false;
      return await write(
        homeId: homeId,
        rel: rel,
        bytes: await recorded.readAsBytes(),
      );
    } finally {
      await _deleteQuietly(recorded);
    }
  }

  Future<void> clearPlayback() async => _deleteDir(await _scratchDir('play'));

  /// Empties the whole scratch folder (app start).
  Future<void> clearScratch() async => _deleteDir(await _safe(scratch));

  /// Seals every plain Mood attachment once. Each sealed copy is written
  /// next to the plain file, read back and opened, and compared before it
  /// replaces the plain one. A file with no key or a failed check stays
  /// plain and is tried again on the next run. Safe to run any number of
  /// times.
  Future<MoodMigrationResult> migrate(AppDatabase db) async {
    var sealed = 0, already = 0, failed = 0;
    final rows = await db
        .customSelect(
          'SELECT a.local_path AS p, e.home_id AS h FROM local_mood_attachments a '
          'JOIN local_mood_entries e ON e.id = a.entry_id;',
        )
        .get();
    for (final r in rows) {
      final file = await _file(r.data['p'].toString());
      if (file == null || !await file.exists()) continue;
      final part = File('${file.path}.part');
      try {
        final plain = await file.readAsBytes();
        if (PaperCrypto.isSealed(plain)) {
          already++;
          continue;
        }
        final key = await _key(r.data['h'].toString());
        if (key == null) {
          failed++;
          continue;
        }
        await part.writeAsBytes(sealer(key, plain), flush: true);
        final back = PaperCrypto.open(key, await part.readAsBytes());
        if (!listEquals(back, plain)) throw const PaperFileDamagedException();
        await part.rename(file.path);
        sealed++;
      } catch (_) {
        await _deleteQuietly(part);
        failed++;
      }
    }
    return MoodMigrationResult(
      sealed: sealed,
      alreadySealed: already,
      failed: failed,
    );
  }

  static Future<void> _deleteQuietly(File f) async {
    try {
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  static Future<void> _deleteDir(Directory? d) async {
    try {
      if (d != null && await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
  }
}
