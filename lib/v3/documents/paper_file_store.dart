import 'dart:io';

import 'package:drift/drift.dart';

import '../../core/utils/uuid_generator.dart';
import '../../sync/db/app_database.dart';
import '../../sync/key_management/home_key_store.dart';
import '../more/more_files.dart';
import 'paper_crypto.dart';

/// Limits for a paper file (Phase 8 decisions, `V3.8g` item 1).
abstract final class PaperFileLimits {
  /// A file may be up to 10 MB.
  static const int maxBytes = 10 * 1024 * 1024;

  /// A photo is shrunk to 2,000 px on its long side as JPEG. The picker does
  /// the shrinking (`ImagePicker.pickImage(maxWidth:, maxHeight:,
  /// imageQuality:)`, as Mood does); the store then checks type and size.
  static const double photoMaxSide = 2000;
  static const int photoQuality = 85;

  static const String jpeg = 'image/jpeg';
  static const String png = 'image/png';
  static const String pdf = 'application/pdf';
}

enum PaperFileRefusal { empty, tooBig, wrongType }

/// A file the store will not take, with the plain line to show.
class PaperFileRefusedException implements Exception {
  final PaperFileRefusal reason;
  const PaperFileRefusedException(this.reason);

  // NO-FRAME: refusal lines for a paper file (V3.8g); flagged in the report.
  String get message => switch (reason) {
        PaperFileRefusal.empty => 'This file is empty.',
        PaperFileRefusal.tooBig => 'A file can be up to 10 MB.',
        PaperFileRefusal.wrongType => 'Add a photo or a PDF.',
      };

  @override
  String toString() => message;
}

/// The phone has no key for the paper's home, so its files cannot be sealed
/// or opened here.
class PaperKeyMissingException implements Exception {
  const PaperKeyMissingException();
}

/// Where a paper file stands on this phone.
enum PaperFileStatus {
  /// The sealed file is here and opens.
  here,

  /// The paper is shared and was added on the other phone: the file stays
  /// there (Phase 8 decision 5).
  onOtherPhone,

  /// The file should be here (this phone owns the paper) but is missing or
  /// failed its check after a restore: "The file did not come back".
  didNotComeBack,

  /// The other person's file is on its way to this phone now (`V3.18f`; the
  /// words are `V3.18i`).
  comingNow,

  /// The other person's file is queued to come here, or will be tried again
  /// (`V3.18f`; the words are `V3.18i`).
  waiting,
}

/// The type of [bytes] read from their first bytes, never from a name.
String? sniffPaperMime(List<int> bytes) {
  bool starts(List<int> sig) {
    if (bytes.length < sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (bytes[i] != sig[i]) return false;
    }
    return true;
  }

  if (starts(const [0xFF, 0xD8, 0xFF])) return PaperFileLimits.jpeg;
  if (starts(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return PaperFileLimits.png;
  }
  if (starts(const [0x25, 0x50, 0x44, 0x46, 0x2D])) return PaperFileLimits.pdf; // %PDF-
  return null;
}

/// Checks a file before it is stored. Returns its type.
String checkPaperFile(List<int> bytes, {required bool photo}) {
  if (bytes.isEmpty) throw const PaperFileRefusedException(PaperFileRefusal.empty);
  if (bytes.length > PaperFileLimits.maxBytes) {
    throw const PaperFileRefusedException(PaperFileRefusal.tooBig);
  }
  final mime = sniffPaperMime(bytes);
  if (mime == null || (photo && mime == PaperFileLimits.pdf)) {
    throw const PaperFileRefusedException(PaperFileRefusal.wrongType);
  }
  return mime;
}

/// Encrypted paper files in the app's private folder (`V3.8g` item 1).
///
/// - Sealed with AES-256-GCM under a key derived from the paper's home key.
/// - Written to `<app documents>/cove_private/papers/<paper>/<file>.enc`
///   (a `.part` file next to it first, then renamed), never to the gallery,
///   downloads or a shared temp folder.
/// - Read back decrypted into memory only.
/// - Bytes are deleted with their paper or version; [wipeAll] empties the
///   whole private folder for "Delete everything".
class PaperFileStore {
  final AppDatabase db;
  final HomeKeyStore keyStore;
  final MoreFilesRoot root;

  PaperFileStore({
    required this.db,
    required this.keyStore,
    MoreFilesRoot? root,
  }) : root = root ?? defaultMoreFilesRoot;

  static String relativePathFor(String paperId, String fileId) =>
      'papers/$paperId/$fileId.enc';

  Future<Directory> _root() async {
    final dir = await root();
    if (dir == null) throw UnsupportedError('No private folder on this platform.');
    return dir;
  }

  Future<Uint8List> _key(String homeId) async {
    final homeKey = await keyStore.getKey(homeId);
    if (homeKey == null) throw const PaperKeyMissingException();
    return PaperCrypto.fileKey(homeKey);
  }

  /// Checks, seals and stores one file of a version, and records its row.
  Future<LocalPaperFile> add({
    required String homeId,
    required String paperId,
    required String versionId,
    required int position,
    required Uint8List bytes,
    bool photo = false,
  }) async {
    final mime = checkPaperFile(bytes, photo: photo);
    final key = await _key(homeId);
    final sealed = await PaperCrypto.sealInBackground(key, bytes);
    final id = generateCoveUuid();
    final rel = relativePathFor(paperId, id);
    final file = moreFileAt(await _root(), rel);
    await file.parent.create(recursive: true);
    final part = File('${file.path}.part');
    await part.writeAsBytes(sealed, flush: true);
    await part.rename(file.path);
    final row = LocalPaperFile(
      id: id,
      versionId: versionId,
      position: position,
      localPath: rel,
      bytes: bytes.length,
      mime: mime,
    );
    await db.into(db.localPaperFiles).insert(row);
    return row;
  }

  /// The decrypted bytes of [file], in memory only. Throws
  /// [PaperFileDamagedException] when the file is missing or was changed.
  Future<Uint8List> read(LocalPaperFile file, {required String homeId}) async {
    final f = await _fileOf(file);
    if (f == null || !await f.exists()) throw const PaperFileDamagedException();
    final key = await _key(homeId);
    return PaperCrypto.openInBackground(key, await f.readAsBytes());
  }

  /// Where [file] stands on this phone for [viewerId].
  Future<PaperFileStatus> status(
    LocalPaperFile file, {
    required LocalPaper paper,
    required String viewerId,
  }) async {
    final f = await _fileOf(file);
    if (f != null && await f.exists()) return PaperFileStatus.here;
    return paper.ownerMemberId == viewerId
        ? PaperFileStatus.didNotComeBack
        : PaperFileStatus.onOtherPhone;
  }

  /// Where the files of [paper] stand when they are not here yet and the
  /// paper is the other person's (`V3.18f`): [PaperFileStatus.comingNow] while
  /// one is downloading, [PaperFileStatus.waiting] while one is queued or
  /// will be tried again, otherwise [PaperFileStatus.onOtherPhone].
  Future<PaperFileStatus> incomingStatus(LocalPaper paper) async {
    final rows = await (db.select(db.localFileTransfers)
          ..where((t) =>
              t.parentId.equals(paper.id) &
              t.owner.equals('paper') &
              t.direction.equals('down')))
        .get();
    if (rows.any((r) => r.state == 'working')) return PaperFileStatus.comingNow;
    if (rows.any((r) => r.state == 'waiting' || r.state == 'failed')) {
      return PaperFileStatus.waiting;
    }
    return PaperFileStatus.onOtherPhone;
  }

  /// True when the sealed file at [relativePath] opens with [homeId]'s key
  /// (`V3.18f`). The opened bytes are dropped at once.
  Future<bool> opens(String relativePath, {required String homeId}) async {
    try {
      final rel = safeMoreRelativePath(relativePath);
      if (rel == null) return false;
      final f = moreFileAt(await _root(), rel);
      await PaperCrypto.openInBackground(await _key(homeId), await f.readAsBytes());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<File?> _fileOf(LocalPaperFile file) async {
    final rel = safeMoreRelativePath(file.localPath);
    if (rel == null) return null;
    final dir = await root();
    return dir == null ? null : moreFileAt(dir, rel);
  }

  /// Deletes the bytes and rows of every file of [versionId].
  Future<void> deleteVersionFiles(String versionId) async {
    final files = await (db.select(db.localPaperFiles)
          ..where((t) => t.versionId.equals(versionId)))
        .get();
    for (final f in files) {
      final file = await _fileOf(f);
      try {
        if (file != null && await file.exists()) await file.delete();
      } catch (_) {}
    }
    await (db.delete(db.localPaperFiles)..where((t) => t.versionId.equals(versionId))).go();
  }

  /// Deletes the bytes and rows of every file and version of [paperId].
  Future<void> deletePaperFiles(String paperId) async {
    final versions = await (db.select(db.localPaperVersions)
          ..where((t) => t.paperId.equals(paperId)))
        .get();
    for (final v in versions) {
      await deleteVersionFiles(v.id);
    }
    await (db.delete(db.localPaperVersions)..where((t) => t.paperId.equals(paperId))).go();
    try {
      final dir = Directory('${(await _root()).path}/papers/$paperId');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  /// Deletes the files and versions of papers that are gone or deleted (for
  /// example a shared paper the other phone deleted, which sync removes
  /// here). Returns how many papers were swept.
  Future<int> sweepOrphans() async {
    final rows = await db.customSelect(
      'SELECT DISTINCT v.paper_id AS id FROM local_paper_versions v '
      'LEFT JOIN local_papers p ON p.id = v.paper_id '
      'WHERE p.id IS NULL OR p.deleted_at IS NOT NULL;',
    ).get();
    for (final r in rows) {
      await deletePaperFiles(r.data['id'].toString());
    }
    return rows.length;
  }

  /// "Delete everything": every paper file and mood attachment on this phone.
  Future<void> wipeAll() => wipeMoreFiles(root);
}

/// Deletes the whole private folder of paper files and mood attachments.
Future<void> wipeMoreFiles(MoreFilesRoot root) async {
  try {
    final dir = await root();
    if (dir != null && await dir.exists()) await dir.delete(recursive: true);
  } catch (_) {}
}
