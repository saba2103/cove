// The only place in the app that touches Supabase Storage (`V3.18d`). It moves
// sealed bytes for the bucket `cove-files` and nothing else. It never logs a
// name, a size or a byte; every failure leaves as one [FileSyncError] code.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Every way a storage call can fail, and nothing more.
enum FileSyncError { offline, notSignedIn, tooBig, noBucketOrRules, serverBusy, other }

/// The one error that leaves [FileSyncStorage]. Its text is the code only.
class FileSyncStorageException implements Exception {
  const FileSyncStorageException(this.error);
  final FileSyncError error;

  @override
  String toString() => 'FileSyncStorageException(${error.name})';
}

abstract class FileSyncStorage {
  /// The bucket's name. Private; see `20261210000000_v3_file_sync.sql`.
  static const String bucket = 'cove-files';

  /// Whether a person is signed in (no network call).
  bool get isSignedIn;

  /// Stores [sealedBytes] as [remoteName] (`<home_id>/<file_id>`). Never
  /// overwrites; a name that is already there counts as done.
  Future<void> upload(String remoteName, Uint8List sealedBytes);

  Future<Uint8List> download(String remoteName);

  /// Removes stored copies. A name that is not there is not an error.
  Future<void> remove(List<String> remoteNames);

  Future<bool> exists(String remoteName);
}

/// [FileSyncStorage] over `supabase_flutter`.
class SupabaseFileSyncStorage implements FileSyncStorage {
  SupabaseFileSyncStorage(this.client);
  final SupabaseClient client;

  StorageFileApi get _files => client.storage.from(FileSyncStorage.bucket);

  @override
  bool get isSignedIn => client.auth.currentSession != null;

  @override
  Future<void> upload(String remoteName, Uint8List sealedBytes) async {
    try {
      await _guard(() => _files.uploadBinary(
            remoteName,
            sealedBytes,
            fileOptions: const FileOptions(
              upsert: false,
              contentType: 'application/octet-stream',
            ),
          ));
    } on _AlreadyThere {
      return;
    }
  }

  @override
  Future<Uint8List> download(String remoteName) =>
      _guard(() => _files.download(remoteName));

  @override
  Future<void> remove(List<String> remoteNames) async {
    if (remoteNames.isEmpty) return;
    await _guard(() => _files.remove(remoteNames));
  }

  @override
  Future<bool> exists(String remoteName) =>
      _guard(() => _files.exists(remoteName));

  Future<T> _guard<T>(Future<T> Function() call) async {
    if (!isSignedIn) {
      throw const FileSyncStorageException(FileSyncError.notSignedIn);
    }
    try {
      return await call();
    } on StorageException catch (e) {
      if (isDuplicate(e)) throw const _AlreadyThere();
      throw FileSyncStorageException(mapStorageError(e));
    } on SocketException {
      throw const FileSyncStorageException(FileSyncError.offline);
    } on ClientException {
      throw const FileSyncStorageException(FileSyncError.offline);
    } on TimeoutException {
      throw const FileSyncStorageException(FileSyncError.offline);
    } on HandshakeException {
      throw const FileSyncStorageException(FileSyncError.offline);
    } catch (_) {
      throw const FileSyncStorageException(FileSyncError.other);
    }
  }

  /// A second upload of the same name: Storage answers 409 ("Duplicate").
  static bool isDuplicate(StorageException e) =>
      e.statusCode == '409' ||
      (e.error ?? '').toLowerCase() == 'duplicate' ||
      e.message.toLowerCase().contains('already exists');

  static FileSyncError mapStorageError(StorageException e) {
    final code = int.tryParse(e.statusCode ?? '');
    if (code == null) return FileSyncError.other;
    if (code == 401) return FileSyncError.notSignedIn;
    if (code == 413) return FileSyncError.tooBig;
    if (code == 403 || code == 404) return FileSyncError.noBucketOrRules;
    if (code == 400 &&
        e.message.toLowerCase().contains('row-level security')) {
      return FileSyncError.noBucketOrRules;
    }
    if (code == 408 || code == 429 || code >= 500) {
      return FileSyncError.serverBusy;
    }
    return FileSyncError.other;
  }
}

class _AlreadyThere implements Exception {
  const _AlreadyThere();
}

/// In-memory [FileSyncStorage] for tests. Set [offline], [signedIn],
/// [failNext], [timeOutNext], [noSpace] or [delay] to make it misbehave.
class FakeFileSyncStorage implements FileSyncStorage {
  final Map<String, Uint8List> objects = <String, Uint8List>{};

  bool offline = false;
  bool signedIn = true;

  /// The next calls fail with this error, one per call, until empty.
  final List<FileSyncError> failNext = <FileSyncError>[];

  /// The next N calls take [timeout] and then fail as offline.
  int timeOutNext = 0;
  Duration timeout = const Duration(milliseconds: 20);

  /// Total bytes the fake can hold; an upload past it fails as tooBig.
  int? noSpaceAbove;

  /// Every call waits this long first.
  Duration delay = Duration.zero;

  int uploads = 0;
  int downloads = 0;
  int removes = 0;

  /// Bytes [download] returns instead of the stored ones (a tampered object).
  Uint8List? Function(String remoteName)? tamper;

  @override
  bool get isSignedIn => signedIn;

  Future<void> _gate() async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (!signedIn) {
      throw const FileSyncStorageException(FileSyncError.notSignedIn);
    }
    if (offline) throw const FileSyncStorageException(FileSyncError.offline);
    if (timeOutNext > 0) {
      timeOutNext--;
      await Future<void>.delayed(timeout);
      throw const FileSyncStorageException(FileSyncError.offline);
    }
    if (failNext.isNotEmpty) {
      throw FileSyncStorageException(failNext.removeAt(0));
    }
  }

  @override
  Future<void> upload(String remoteName, Uint8List sealedBytes) async {
    await _gate();
    uploads++;
    if (objects.containsKey(remoteName)) return;
    final limit = noSpaceAbove;
    if (limit != null) {
      final used = objects.values.fold<int>(0, (s, b) => s + b.length);
      if (used + sealedBytes.length > limit) {
        throw const FileSyncStorageException(FileSyncError.tooBig);
      }
    }
    objects[remoteName] = Uint8List.fromList(sealedBytes);
  }

  @override
  Future<Uint8List> download(String remoteName) async {
    await _gate();
    downloads++;
    final bytes = objects[remoteName];
    if (bytes == null) {
      throw const FileSyncStorageException(FileSyncError.noBucketOrRules);
    }
    return tamper?.call(remoteName) ?? Uint8List.fromList(bytes);
  }

  @override
  Future<void> remove(List<String> remoteNames) async {
    await _gate();
    removes++;
    remoteNames.forEach(objects.remove);
  }

  @override
  Future<bool> exists(String remoteName) async {
    await _gate();
    return objects.containsKey(remoteName);
  }
}
