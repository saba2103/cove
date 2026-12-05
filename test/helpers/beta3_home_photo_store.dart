// A frozen copy of the Home photo store as it shipped in v3-beta.3 (6cf939dd),
// so V3.11i can test what a beta-3 phone does with a focus point it does not
// know. Do not update it to match lib/.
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

// The Home photos belong to the home (`V3.10d`, several since `V3.11d`).
//
// - Up to [Beta3HomePhotoStore.maxPhotos] photos per home, each sealed at rest
//   with the home file key (`PaperCrypto`, `CVF1`) under
//   `cove_private/home/<home>/`, so backups carry them like Mood files and
//   Delete everything wipes them with the rest of the folder.
// - The state lives in the file names, one record per photo id:
//   `photo_<ms>_<id>.o<order>.cvf` is a photo, `removed_<ms>_<id>` remembers
//   a removal. Per id the later updatedAt wins; a removal wins a tie. The
//   order of the home is `order_<ms>_<rid>.cvf`, a sealed list of ids; the
//   later (updatedAt, rid) wins. A V3.10d file (`photo_<ms>_<id>.cvf`, no
//   order) reads as order 0, so the photo held at upgrade is the first.
// - Shown order: a photo's place in the order list, or its own order when
//   the list does not name it; ties by updatedAt, then id. So two photos
//   added at once on both phones show on both, by updatedAt.
// - On the wire the sealed bytes are cut into numbered parts, each one
//   `home_photo_set` event, so a picture never reaches the relay in clear
//   (it is sealed, then the event is encrypted again) and every event stays
//   far under Realtime's 256 KB broadcast limit. Parts wait sealed in
//   `incoming/` until all are here and the seal opens; a part-received
//   photo is never shown.
// - Nothing here logs: no picture, file name or path reaches a log.

/// Relay event kinds (`V3.10d`, `order` since `V3.11d`). A v21 phone has no
/// case for them and moves on (`LocalStateStoreImpl` `default: break;`). A
/// beta-2 phone keeps whichever photo changed last. None notifies.
abstract final class Beta3PhotoEventTypes {
  static const String set = 'home_photo_set';
  static const String removed = 'home_photo_removed';
  static const String order = 'home_photo_order';
  static const List<String> all = <String>[set, removed, order];
}

/// Who wins: the later updatedAt, then the larger id, so both phones agree.
/// For a photo, [id] is the photo id; for the order list, a random id.
@immutable
class Beta3PhotoStamp implements Comparable<Beta3PhotoStamp> {
  final int updatedAtMs;
  final String id;
  const Beta3PhotoStamp(this.updatedAtMs, this.id);

  /// The stamp of a photo set on this phone before V3.10d.
  static const Beta3PhotoStamp legacy = Beta3PhotoStamp(0, 'local');

  @override
  int compareTo(Beta3PhotoStamp o) =>
      updatedAtMs != o.updatedAtMs ? updatedAtMs.compareTo(o.updatedAtMs) : id.compareTo(o.id);

  bool isNewerThan(Beta3PhotoStamp? o) => o == null || compareTo(o) > 0;

  String get key => '${updatedAtMs}_$id';

  String get updatedAtIso =>
      DateTime.fromMillisecondsSinceEpoch(updatedAtMs, isUtc: true).toIso8601String();

  @override
  bool operator ==(Object other) =>
      other is Beta3PhotoStamp && other.updatedAtMs == updatedAtMs && other.id == id;

  @override
  int get hashCode => Object.hash(updatedAtMs, id);
}

/// What this phone holds for one photo id: the photo, or its removal.
@immutable
class Beta3PhotoCurrent {
  final Beta3PhotoStamp stamp;
  final bool removed;
  final File? file;
  final int order;
  const Beta3PhotoCurrent({required this.stamp, required this.removed, this.file, this.order = 0});

  String get id => stamp.id;

  /// Later updatedAt wins; in the same millisecond a removal wins.
  bool beats(Beta3PhotoCurrent? o) =>
      o == null ||
      stamp.updatedAtMs > o.stamp.updatedAtMs ||
      (stamp.updatedAtMs == o.stamp.updatedAtMs && removed && !o.removed);
}

/// The order list of a home.
@immutable
class Beta3PhotoOrder {
  final Beta3PhotoStamp stamp;
  final List<String> ids;
  const Beta3PhotoOrder(this.stamp, this.ids);
}

class Beta3HomePhotoStore {
  final HomeKeyStore keyStore;
  final MoreFilesRoot root;

  /// Most photos a home holds (`V3.11d`, PROPOSED). At about 110 KB sealed
  /// each, 12 is about 1.3 MB on each phone and about 24 relay events.
  static const int maxPhotos = 12;

  /// Sealed bytes per event part. 60,000 bytes is 80,000 base64 characters,
  /// about 107 KB once the event is encrypted and wrapped for the relay.
  static const int partBytes = 60000;

  /// Most parts one photo may have (a 1,000 px JPEG is 1 to 3).
  static const int maxParts = 40;

  /// Most ids an order list may carry (removed ones linger in it).
  static const int maxOrderIds = 200;

  static const String folder = 'home';
  static const String _incoming = 'incoming';

  static final RegExp _photoName = RegExp(r'^photo_(\d+)_([A-Za-z0-9_-]+?)(?:\.o(\d+))?\.cvf$');
  static final RegExp _removedName = RegExp(r'^removed_(\d+)_([A-Za-z0-9_-]+)$');
  static final RegExp _orderName = RegExp(r'^order_(\d+)_([A-Za-z0-9_-]+)\.cvf$');
  static final RegExp _incomingName = RegExp(r'^(\d+)_([A-Za-z0-9_-]+)$');

  static final StreamController<String> _changes = StreamController<String>.broadcast();

  /// Home ids whose photos changed on this phone (sent or received).
  static Stream<String> get changes => _changes.stream;

  Beta3HomePhotoStore({required this.keyStore, MoreFilesRoot? root})
      : root = root ?? defaultMoreFilesRoot;

  /// A folder's own name (its `uri` ends in a slash, so the last path
  /// segment of the uri is empty).
  static String _lastSegment(FileSystemEntity e) =>
      e.uri.pathSegments.lastWhere((p) => p.isNotEmpty, orElse: () => '');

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

  // ---------------------------------------------------------------------------
  // READ
  // ---------------------------------------------------------------------------

  /// The newest record per photo id, and the newest order list. Older
  /// leftovers are deleted.
  Future<(Map<String, Beta3PhotoCurrent>, Beta3PhotoOrder?)> _scan(String homeId) async {
    final dir = await _dir(homeId);
    final records = <String, Beta3PhotoCurrent>{};
    if (dir == null || !await dir.exists()) return (records, null);
    final stale = <FileSystemEntity>[];
    final files = <String, FileSystemEntity>{};
    (Beta3PhotoStamp, File)? order;
    await for (final e in dir.list(followLinks: false)) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      Beta3PhotoCurrent? rec;
      final p = _photoName.firstMatch(name);
      final r = _removedName.firstMatch(name);
      final o = _orderName.firstMatch(name);
      if (p != null) {
        rec = Beta3PhotoCurrent(
          stamp: Beta3PhotoStamp(int.parse(p[1]!), p[2]!),
          removed: false,
          file: e,
          order: int.tryParse(p[3] ?? '') ?? 0,
        );
      } else if (r != null) {
        rec = Beta3PhotoCurrent(stamp: Beta3PhotoStamp(int.parse(r[1]!), r[2]!), removed: true);
      } else if (o != null) {
        final s = Beta3PhotoStamp(int.parse(o[1]!), o[2]!);
        if (order == null || s.isNewerThan(order.$1)) {
          if (order != null) stale.add(order.$2);
          order = (s, e);
        } else {
          stale.add(e);
        }
        continue;
      }
      if (rec == null) continue;
      final held = records[rec.id];
      if (rec.beats(held)) {
        if (held != null) stale.add(files[held.id]!);
        records[rec.id] = rec;
        files[rec.id] = e;
      } else {
        stale.add(e);
      }
    }
    for (final e in stale) {
      await _deleteQuietly(e);
    }
    Beta3PhotoOrder? list;
    if (order != null) list = Beta3PhotoOrder(order.$1, await _readOrder(homeId, order.$2));
    return (records, list);
  }

  Future<List<String>> _readOrder(String homeId, File f) async {
    final key = await _key(homeId);
    if (key == null) return const <String>[];
    try {
      final raw = jsonDecode(utf8.decode(PaperCrypto.open(key, await f.readAsBytes())));
      return _cleanIds(raw) ?? const <String>[];
    } catch (_) {
      return const <String>[];
    }
  }

  static List<String>? _cleanIds(Object? raw) {
    if (raw is! List || raw.length > maxOrderIds) return null;
    final out = <String>[];
    for (final v in raw) {
      if (v is! String || v.isEmpty || v.contains('/')) return null;
      final id = safeSegment(v);
      if (!out.contains(id)) out.add(id);
    }
    return out;
  }

  static List<Beta3PhotoCurrent> _ordered(Iterable<Beta3PhotoCurrent> live, Beta3PhotoOrder? o) {
    final place = <String, int>{
      for (final (i, id) in (o?.ids ?? const <String>[]).indexed) id: i,
    };
    int at(Beta3PhotoCurrent c) => place[c.id] ?? c.order;
    return live.toList()
      ..sort((a, b) {
        final p = at(a).compareTo(at(b));
        if (p != 0) return p;
        final t = a.stamp.updatedAtMs.compareTo(b.stamp.updatedAtMs);
        return t != 0 ? t : a.id.compareTo(b.id);
      });
  }

  /// The photos of [homeId] in the order Home shows them.
  Future<List<Beta3PhotoCurrent>> photos(String homeId) async {
    final (records, order) = await _scan(homeId);
    return _ordered(records.values.where((r) => !r.removed), order);
  }

  /// The first photo Home shows, or null with none.
  Future<Beta3PhotoCurrent?> current(String homeId) async {
    final all = await photos(homeId);
    return all.isEmpty ? null : all.first;
  }

  /// The record for one photo id (a photo or its removal).
  Future<Beta3PhotoCurrent?> record(String homeId, String id) async =>
      (await _scan(homeId)).$1[safeSegment(id)];

  /// The order list this phone holds.
  Future<Beta3PhotoOrder?> order(String homeId) async => (await _scan(homeId)).$2;

  Future<bool> _hasAnyRecord(String homeId) async => (await _scan(homeId)).$1.isNotEmpty;

  /// The plain JPEG of the first photo (or of [id]), in memory. Null with no
  /// photo, no key, or a damaged file.
  Future<Uint8List?> readBytes(String homeId, {String? id}) async {
    final cur = id == null ? await current(homeId) : await record(homeId, id);
    final key = await _key(homeId);
    if (cur?.file == null || key == null) return null;
    return _open(key, cur!.file!);
  }

  /// Every photo, opened, in the order Home shows them. A damaged file is
  /// left out.
  Future<List<(Beta3PhotoCurrent, Uint8List)>> readAll(String homeId) async =>
      (await readAllDetailed(homeId)).opened;

  /// [readAll], plus the ids of photos whose file will not open (`V3.11e`:
  /// the gallery shows them so they can be removed).
  Future<({List<(Beta3PhotoCurrent, Uint8List)> opened, List<String> damaged})> readAllDetailed(
    String homeId,
  ) async {
    final key = await _key(homeId);
    if (key == null) return (opened: const <(Beta3PhotoCurrent, Uint8List)>[], damaged: const <String>[]);
    final out = <(Beta3PhotoCurrent, Uint8List)>[];
    final damaged = <String>[];
    for (final p in await photos(homeId)) {
      final bytes = await _open(key, p.file!);
      if (bytes != null) {
        out.add((p, bytes));
      } else {
        damaged.add(p.id);
      }
    }
    return (opened: out, damaged: damaged);
  }

  /// How many photos are part-received from the other phone and newer than
  /// what this phone holds for them (`V3.11e`: "still arriving").
  Future<int> arrivingCount(String homeId) async {
    final dir = await _dir(homeId);
    if (dir == null) return 0;
    final inc = Directory('${dir.path}/$_incoming');
    if (!await inc.exists()) return 0;
    final records = (await _scan(homeId)).$1;
    final ids = <String>{};
    await for (final e in inc.list(followLinks: false)) {
      if (e is! Directory) continue;
      final m = _incomingName.firstMatch(_lastSegment(e));
      if (m == null) continue;
      final s = Beta3PhotoStamp(int.parse(m[1]!), m[2]!);
      if (Beta3PhotoCurrent(stamp: s, removed: false).beats(records[s.id])) ids.add(s.id);
    }
    return ids.length;
  }

  static Future<Uint8List?> _open(Uint8List key, File f) async {
    try {
      if (!await f.exists()) return null;
      return PaperCrypto.open(key, await f.readAsBytes());
    } on PaperFileDamagedException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  /// The order a new photo takes: after every photo shown now.
  Future<int> nextOrder(String homeId) async {
    final (records, list) = await _scan(homeId);
    final place = <String, int>{
      for (final (i, id) in (list?.ids ?? const <String>[]).indexed) id: i,
    };
    var next = 0;
    for (final r in records.values.where((r) => !r.removed)) {
      final at = place[r.id] ?? r.order;
      if (at >= next) next = at + 1;
    }
    return next;
  }

  // ---------------------------------------------------------------------------
  // WRITE (this phone)
  // ---------------------------------------------------------------------------

  /// Seals [jpeg] as photo [id] (a new photo when null) of [homeId]. Returns
  /// the stamp and the sealed bytes to send, or null with no key or folder.
  /// [order] defaults to the photo's own order, or after the others.
  Future<(Beta3PhotoStamp, Uint8List)?> saveLocal(
    String homeId,
    Uint8List jpeg, {
    String? id,
    int? order,
    Beta3PhotoStamp? stamp,
  }) async {
    final key = await _key(homeId);
    if (key == null) return null;
    final photoId = id == null ? null : safeSegment(id);
    final held = photoId == null ? null : await record(homeId, photoId);
    final s = stamp ?? await _nextStamp(homeId, photoId ?? generateCoveUuid());
    final o = order ?? (held != null && !held.removed ? held.order : await nextOrder(homeId));
    final sealed = PaperCrypto.seal(key, jpeg);
    if (!await _install(homeId, s, sealed, o)) return null;
    return (s, sealed);
  }

  /// Removes photo [id] (the first one when null) on this phone and returns
  /// the stamp to send. Null when there is nothing to remove.
  Future<Beta3PhotoStamp?> removeLocal(String homeId, {String? id}) async {
    final photoId = id == null ? (await current(homeId))?.id : safeSegment(id);
    if (photoId == null) return null;
    final s = await _nextStamp(homeId, photoId);
    return await _installRemoved(homeId, s) ? s : null;
  }

  /// Keeps [ids] as the order of [homeId] and returns the stamp to send.
  Future<Beta3PhotoStamp?> saveOrderLocal(String homeId, List<String> ids) async {
    final clean = _cleanIds(ids);
    if (clean == null) return null;
    final now = clock.now().toUtc().millisecondsSinceEpoch;
    final held = (await order(homeId))?.stamp.updatedAtMs ?? 0;
    final s = Beta3PhotoStamp(now > held ? now : held + 1, generateCoveUuid());
    return await _installOrder(homeId, s, clean) ? s : null;
  }

  /// A change made here always comes after what this phone holds for the
  /// photo, even in the same millisecond or with the clock set back.
  Future<Beta3PhotoStamp> _nextStamp(String homeId, String id) async {
    final now = clock.now().toUtc().millisecondsSinceEpoch;
    final held = (await record(homeId, id))?.stamp.updatedAtMs ?? 0;
    return Beta3PhotoStamp(now > held ? now : held + 1, id);
  }

  Future<bool> _install(String homeId, Beta3PhotoStamp s, Uint8List sealed, int order) async {
    final dir = await _dir(homeId);
    if (dir == null) return false;
    await dir.create(recursive: true);
    final target = File('${dir.path}/photo_${s.key}.o$order.cvf');
    final part = File('${target.path}.part');
    await part.writeAsBytes(sealed, flush: true);
    await part.rename(target.path);
    await _scan(homeId); // Drops what it replaced.
    await _clearIncoming(dir, upTo: s);
    _changes.add(homeId);
    return true;
  }

  Future<bool> _installRemoved(String homeId, Beta3PhotoStamp s) async {
    final dir = await _dir(homeId);
    if (dir == null) return false;
    await dir.create(recursive: true);
    await File('${dir.path}/removed_${s.key}').writeAsBytes(const <int>[], flush: true);
    await _scan(homeId);
    await _clearIncoming(dir, upTo: s);
    _changes.add(homeId);
    return true;
  }

  Future<bool> _installOrder(String homeId, Beta3PhotoStamp s, List<String> ids) async {
    final key = await _key(homeId);
    final dir = await _dir(homeId);
    if (key == null || dir == null) return false;
    await dir.create(recursive: true);
    final target = File('${dir.path}/order_${s.key}.cvf');
    final part = File('${target.path}.part');
    await part.writeAsBytes(PaperCrypto.seal(key, utf8.encode(jsonEncode(ids))), flush: true);
    await part.rename(target.path);
    await _scan(homeId);
    _changes.add(homeId);
    return true;
  }

  /// Drops parts still coming in for the same photo at or before [upTo].
  Future<void> _clearIncoming(Directory dir, {required Beta3PhotoStamp upTo}) async {
    final inc = Directory('${dir.path}/$_incoming');
    if (!await inc.exists()) return;
    await for (final e in inc.list(followLinks: false)) {
      final m = _incomingName.firstMatch(_lastSegment(e));
      if (m == null) {
        await _deleteQuietly(e);
      } else if (m[2] == upTo.id && int.parse(m[1]!) <= upTo.updatedAtMs) {
        await _deleteQuietly(e);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // WIRE
  // ---------------------------------------------------------------------------

  /// The `home_photo_set` payloads for one photo: numbered parts of the
  /// sealed bytes, each with the photo id, its order and updatedAt.
  static List<Map<String, dynamic>> setPayloads(Beta3PhotoStamp s, Uint8List sealed, {int order = 0}) {
    final parts = (sealed.length + partBytes - 1) ~/ partBytes;
    return [
      for (var i = 0; i < parts; i++)
        <String, dynamic>{
          'photo_id': s.id,
          'order': order,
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

  static Map<String, dynamic> removedPayload(Beta3PhotoStamp s) =>
      <String, dynamic>{'photo_id': s.id, 'updated_at': s.updatedAtIso};

  /// The `home_photo_order` payload: the whole ordered id list.
  static Map<String, dynamic> orderPayload(Beta3PhotoStamp s, List<String> ids) =>
      <String, dynamic>{'order_id': s.id, 'photo_ids': ids, 'updated_at': s.updatedAtIso};

  static Beta3PhotoStamp? _stampOf(Map<String, dynamic> p, String idField) {
    final id = p[idField];
    final at = DateTime.tryParse(p['updated_at']?.toString() ?? '');
    if (id is! String || id.isEmpty || at == null || id.contains('/')) return null;
    return Beta3PhotoStamp(at.toUtc().millisecondsSinceEpoch, safeSegment(id));
  }

  /// Applies one received event. Stale events are ignored; a photo shows only
  /// once all its parts are here and the seal opens. True when this phone's
  /// photos changed.
  Future<bool> applyInbound({
    required String homeId,
    required String eventType,
    required Map<String, dynamic> payload,
  }) async {
    if (eventType == Beta3PhotoEventTypes.order) {
      final s = _stampOf(payload, 'order_id');
      final ids = _cleanIds(payload['photo_ids']);
      if (s == null || ids == null) return false;
      if (!s.isNewerThan((await order(homeId))?.stamp)) return false;
      return _installOrder(homeId, s, ids);
    }
    final s = _stampOf(payload, 'photo_id');
    if (s == null) return false;
    final removal = eventType == Beta3PhotoEventTypes.removed;
    if (!removal && eventType != Beta3PhotoEventTypes.set) return false;
    final incoming = Beta3PhotoCurrent(stamp: s, removed: removal);
    if (!incoming.beats(await record(homeId, s.id))) return false;
    if (removal) return _installRemoved(homeId, s);

    final part = payload['part'];
    final parts = payload['parts'];
    final data = payload['data'];
    final rawOrder = payload['order'];
    final place = rawOrder is int && rawOrder >= 0 && rawOrder < 10000 ? rawOrder : 0;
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
    final firstPart = !await inc.exists();
    await inc.create(recursive: true);
    final piece = File('${inc.path}/$part.of$parts');
    final tmp = File('${piece.path}.part');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(piece.path);

    final pieces = <File>[];
    for (var i = 0; i < parts; i++) {
      final f = File('${inc.path}/$i.of$parts');
      if (!await f.exists()) {
        // Not all here yet. The first part tells the gallery one is coming.
        if (firstPart) _changes.add(homeId);
        return false;
      }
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
    // A newer change to this photo may have landed while the parts came in.
    if (!incoming.beats(await record(homeId, s.id))) {
      await _deleteQuietly(inc);
      return false;
    }
    return _install(homeId, s, sealed, place);
  }

  // ---------------------------------------------------------------------------
  // BEFORE V3.10d
  // ---------------------------------------------------------------------------

  /// Seals a photo set on this phone before V3.10d (a plain file under
  /// `v3_home_photos/`) with the legacy stamp, then deletes the plain file.
  /// Nothing is sent. True when moved.
  Future<bool> adoptLegacy(String homeId, File plain) async {
    if (!await plain.exists()) return false;
    if (await _hasAnyRecord(homeId)) {
      await _deleteQuietly(plain);
      return false;
    }
    final saved = await saveLocal(homeId, await plain.readAsBytes(),
        stamp: Beta3PhotoStamp.legacy, order: 0);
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
