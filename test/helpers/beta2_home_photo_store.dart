// A frozen copy of the Home photo store as it shipped in v3-beta.2 (5c89b52b),
// so V3.11d can test what a beta-2 phone does with the new events. Do not
// update it to match lib/.
// ignore_for_file: unused_element

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import 'package:cove/core/utils/uuid_generator.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/more/more_files.dart';

// The Home photo belongs to the home (`V3.10d`, Saba's finding 8).
//
// - One photo per home, sealed at rest with the home file key (`PaperCrypto`,
//   `CVF1`) under `cove_private/home/<home>/`, so backups carry it like Mood
//   files and Delete everything wipes it with the rest of the folder.
// - The state lives in the file names: `photo_<ms>_<id>.cvf` is the photo,
//   `removed_<ms>_<id>` remembers a removal. The later (updatedAt, id) wins.
// - On the wire the sealed bytes are cut into numbered parts, each one
//   `home_photo_set` event, so a picture never reaches the relay in clear
//   (it is sealed, then the event is encrypted again) and every event stays
//   far under Realtime's 256 KB broadcast limit. Parts wait sealed in
//   `incoming/` until all are here and the seal opens; a part-received
//   photo is never shown.
// - Nothing here logs: no picture, file name or path reaches a log.

/// Relay event kinds (`V3.10d`). A v21 phone has no case for them and moves
/// on (`LocalStateStoreImpl` `default: break;`). Neither notifies.
abstract final class Beta2PhotoEventTypes {
  static const String set = 'home_photo_set';
  static const String removed = 'home_photo_removed';
  static const List<String> all = <String>[set, removed];
}

/// Who wins: the later updatedAt, then the larger id, so both phones agree.
@immutable
class Beta2PhotoStamp implements Comparable<Beta2PhotoStamp> {
  final int updatedAtMs;
  final String id;
  const Beta2PhotoStamp(this.updatedAtMs, this.id);

  /// The stamp of a photo set on this phone before V3.10d: any shared
  /// change wins over it.
  static const Beta2PhotoStamp legacy = Beta2PhotoStamp(0, 'local');

  @override
  int compareTo(Beta2PhotoStamp o) =>
      updatedAtMs != o.updatedAtMs ? updatedAtMs.compareTo(o.updatedAtMs) : id.compareTo(o.id);

  bool isNewerThan(Beta2PhotoStamp? o) => o == null || compareTo(o) > 0;

  String get key => '${updatedAtMs}_$id';

  String get updatedAtIso =>
      DateTime.fromMillisecondsSinceEpoch(updatedAtMs, isUtc: true).toIso8601String();

  @override
  bool operator ==(Object other) =>
      other is Beta2PhotoStamp && other.updatedAtMs == updatedAtMs && other.id == id;

  @override
  int get hashCode => Object.hash(updatedAtMs, id);
}

/// What this phone holds for a home.
@immutable
class Beta2PhotoCurrent {
  final Beta2PhotoStamp stamp;
  final bool removed;
  final File? file;
  const Beta2PhotoCurrent({required this.stamp, required this.removed, this.file});
}

class Beta2HomePhotoStore {
  final HomeKeyStore keyStore;
  final MoreFilesRoot root;

  /// Sealed bytes per event part. 60,000 bytes is 80,000 base64 characters,
  /// about 107 KB once the event is encrypted and wrapped for the relay.
  static const int partBytes = 60000;

  /// Most parts one photo may have (a 1,000 px JPEG is 1 to 3).
  static const int maxParts = 40;

  static const String folder = 'home';
  static const String _photoPrefix = 'photo_';
  static const String _removedPrefix = 'removed_';
  static const String _incoming = 'incoming';

  static final StreamController<String> _changes = StreamController<String>.broadcast();

  /// Home ids whose photo changed on this phone (sent or received).
  static Stream<String> get changes => _changes.stream;

  Beta2HomePhotoStore({required this.keyStore, MoreFilesRoot? root})
      : root = root ?? defaultMoreFilesRoot;

  static String safeSegment(String raw) => raw.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  Future<Directory?> _dir(String homeId) async {
    Directory? base;
    try {
      base = await root();
    } catch (_) {
      return null;
    }
    if (base == null) return null;
    return Directory('${base.path}/$folder/${safeSegment(homeId)}');
  }

  Future<Uint8List?> _key(String homeId) async {
    final k = await keyStore.getKey(homeId);
    return k == null ? null : PaperCrypto.fileKey(k);
  }

  static Beta2PhotoStamp? _parse(String name, String prefix, String suffix) {
    if (!name.startsWith(prefix) || !name.endsWith(suffix)) return null;
    final body = name.substring(prefix.length, name.length - suffix.length);
    final cut = body.indexOf('_');
    if (cut <= 0) return null;
    final ms = int.tryParse(body.substring(0, cut));
    final id = body.substring(cut + 1);
    if (ms == null || id.isEmpty) return null;
    return Beta2PhotoStamp(ms, id);
  }

  /// The newest photo or removal for [homeId]; older leftovers are deleted.
  Future<Beta2PhotoCurrent?> current(String homeId) async {
    final dir = await _dir(homeId);
    if (dir == null || !await dir.exists()) return null;
    final all = <(Beta2PhotoCurrent, FileSystemEntity)>[];
    await for (final e in dir.list(followLinks: false)) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      final photo = _parse(name, _photoPrefix, '.cvf');
      final gone = _parse(name, _removedPrefix, '');
      if (photo != null) {
        all.add((Beta2PhotoCurrent(stamp: photo, removed: false, file: e), e));
      } else if (gone != null) {
        all.add((Beta2PhotoCurrent(stamp: gone, removed: true), e));
      }
    }
    if (all.isEmpty) return null;
    all.sort((a, b) => b.$1.stamp.compareTo(a.$1.stamp));
    for (final old in all.skip(1)) {
      await _deleteQuietly(old.$2);
    }
    return all.first.$1;
  }

  /// The plain JPEG of the current photo, in memory. Null with no photo, no
  /// key, or a damaged file.
  Future<Uint8List?> readBytes(String homeId) async {
    final cur = await current(homeId);
    final file = cur?.file;
    if (file == null || !await file.exists()) return null;
    final key = await _key(homeId);
    if (key == null) return null;
    try {
      return PaperCrypto.open(key, await file.readAsBytes());
    } on PaperFileDamagedException {
      return null;
    }
  }

  /// Seals [jpeg] as the new photo of [homeId]. Returns the stamp and the
  /// sealed bytes to send, or null with no key or folder.
  Future<(Beta2PhotoStamp, Uint8List)?> saveLocal(
    String homeId,
    Uint8List jpeg, {
    Beta2PhotoStamp? stamp,
  }) async {
    final key = await _key(homeId);
    if (key == null) return null;
    final s = stamp ?? await _nextStamp(homeId);
    final sealed = PaperCrypto.seal(key, jpeg);
    if (!await _install(homeId, s, sealed)) return null;
    return (s, sealed);
  }

  /// Removes the photo of [homeId] on this phone and returns the stamp to
  /// send.
  Future<Beta2PhotoStamp?> removeLocal(String homeId) async {
    final s = await _nextStamp(homeId);
    return await _installRemoved(homeId, s) ? s : null;
  }

  /// A change made here always comes after what this phone holds, even in
  /// the same millisecond or with the clock set back.
  Future<Beta2PhotoStamp> _nextStamp(String homeId) async {
    final now = clock.now().toUtc().millisecondsSinceEpoch;
    final held = (await current(homeId))?.stamp.updatedAtMs ?? 0;
    return Beta2PhotoStamp(now > held ? now : held + 1, generateCoveUuid());
  }

  Future<bool> _install(String homeId, Beta2PhotoStamp s, Uint8List sealed) async {
    final dir = await _dir(homeId);
    if (dir == null) return false;
    await dir.create(recursive: true);
    final target = File('${dir.path}/$_photoPrefix${s.key}.cvf');
    final part = File('${target.path}.part');
    await part.writeAsBytes(sealed, flush: true);
    await part.rename(target.path);
    await current(homeId); // Drops what it replaced.
    await _clearIncoming(dir, upTo: s);
    _changes.add(homeId);
    return true;
  }

  Future<bool> _installRemoved(String homeId, Beta2PhotoStamp s) async {
    final dir = await _dir(homeId);
    if (dir == null) return false;
    await dir.create(recursive: true);
    await File('${dir.path}/$_removedPrefix${s.key}').writeAsBytes(const <int>[], flush: true);
    await current(homeId);
    await _clearIncoming(dir, upTo: s);
    _changes.add(homeId);
    return true;
  }

  Future<void> _clearIncoming(Directory dir, {required Beta2PhotoStamp upTo}) async {
    final inc = Directory('${dir.path}/$_incoming');
    if (!await inc.exists()) return;
    await for (final e in inc.list(followLinks: false)) {
      final s = _parse(e.uri.pathSegments.last, '', '');
      if (s == null || !s.isNewerThan(upTo)) await _deleteQuietly(e);
    }
  }

  // ---------------------------------------------------------------------------
  // WIRE
  // ---------------------------------------------------------------------------

  /// The `home_photo_set` payloads for one photo: numbered parts of the
  /// sealed bytes.
  static List<Map<String, dynamic>> setPayloads(Beta2PhotoStamp s, Uint8List sealed) {
    final parts = (sealed.length + partBytes - 1) ~/ partBytes;
    return [
      for (var i = 0; i < parts; i++)
        <String, dynamic>{
          'photo_id': s.id,
          'updated_at': s.updatedAtIso,
          'part': i,
          'parts': parts,
          'data': base64Encode(Uint8List.sublistView(
            sealed,
            i * partBytes,
            (i + 1) * partBytes > sealed.length ? sealed.length : (i + 1) * partBytes,
          )),
        },
    ];
  }

  static Map<String, dynamic> removedPayload(Beta2PhotoStamp s) =>
      <String, dynamic>{'photo_id': s.id, 'updated_at': s.updatedAtIso};

  static Beta2PhotoStamp? _stampOf(Map<String, dynamic> p) {
    final id = p['photo_id'];
    final at = DateTime.tryParse(p['updated_at']?.toString() ?? '');
    if (id is! String || id.isEmpty || at == null || id.contains('/')) return null;
    return Beta2PhotoStamp(at.toUtc().millisecondsSinceEpoch, safeSegment(id));
  }

  /// Applies one received event. Stale events are ignored; a photo shows only
  /// once all its parts are here and the seal opens. True when this phone's
  /// photo changed.
  Future<bool> applyInbound({
    required String homeId,
    required String eventType,
    required Map<String, dynamic> payload,
  }) async {
    final s = _stampOf(payload);
    if (s == null) return false;
    final cur = await current(homeId);
    if (!s.isNewerThan(cur?.stamp)) return false;
    if (eventType == Beta2PhotoEventTypes.removed) {
      return _installRemoved(homeId, s);
    }
    if (eventType != Beta2PhotoEventTypes.set) return false;

    final part = payload['part'];
    final parts = payload['parts'];
    final data = payload['data'];
    if (part is! int || parts is! int || data is! String) return false;
    if (parts < 1 || parts > maxParts || part < 0 || part >= parts) return false;
    final Uint8List bytes;
    try {
      bytes = base64Decode(data);
    } on FormatException {
      return false;
    }
    final dir = await _dir(homeId);
    if (dir == null) return false;
    final inc = Directory('${dir.path}/$_incoming/${s.key}');
    await inc.create(recursive: true);
    final piece = File('${inc.path}/$part.of$parts');
    final tmp = File('${piece.path}.part');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(piece.path);

    final pieces = <File>[];
    for (var i = 0; i < parts; i++) {
      final f = File('${inc.path}/$i.of$parts');
      if (!await f.exists()) return false; // Not all here yet.
      pieces.add(f);
    }
    final builder = BytesBuilder(copy: false);
    for (final f in pieces) {
      builder.add(await f.readAsBytes());
    }
    final sealed = builder.takeBytes();
    final key = await _key(homeId);
    if (key == null) return false;
    try {
      PaperCrypto.open(key, sealed);
    } on PaperFileDamagedException {
      await _deleteQuietly(inc);
      return false;
    }
    // A newer change may have landed while the parts came in.
    if (!s.isNewerThan((await current(homeId))?.stamp)) {
      await _deleteQuietly(inc);
      return false;
    }
    return _install(homeId, s, sealed);
  }

  // ---------------------------------------------------------------------------
  // BEFORE V3.10d
  // ---------------------------------------------------------------------------

  /// Seals a photo set on this phone before V3.10d (a plain file under
  /// `v3_home_photos/`) with the legacy stamp, so any shared change wins over
  /// it, then deletes the plain file. Nothing is sent. True when moved.
  Future<bool> adoptLegacy(String homeId, File plain) async {
    if (!await plain.exists()) return false;
    if (await current(homeId) != null) {
      await _deleteQuietly(plain);
      return false;
    }
    final saved = await saveLocal(homeId, await plain.readAsBytes(), stamp: Beta2PhotoStamp.legacy);
    if (saved == null) return false;
    await _deleteQuietly(plain);
    return true;
  }

  static Future<void> _deleteQuietly(FileSystemEntity e) async {
    try {
      if (await e.exists()) await e.delete(recursive: true);
    } catch (_) {}
  }
}
