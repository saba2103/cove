import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/app_file_stores.dart' show appDocumentsDirectory;
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import 'home_photo_focus.dart';
import 'home_photo_image.dart';
import 'home_photo_store.dart';

/// Abstraction over `image_picker` so widget and unit tests can supply a
/// deterministic local [XFile] without touching platform channels.
typedef V3PhotoPickerFn = Future<XFile?> Function();

/// Abstraction over `appDocumentsDirectory` for deterministic tests.
typedef V3DocumentsDirectoryResolver = Future<Directory> Function();

/// Default `image_picker` gallery picker (`ImageSource.gallery`). The picked
/// file is shrunk and stripped by [shrinkHomePhoto] before it is kept.
final v3PhotoPickerProvider = Provider<V3PhotoPickerFn>((ref) {
  return () async {
    final picker = ImagePicker();
    return picker.pickImage(source: ImageSource.gallery, maxWidth: 2000, maxHeight: 2000);
  };
});

/// Picks up to `limit` photos at once from the system gallery (`V3.11e`).
typedef V3MultiPhotoPickerFn = Future<List<XFile>> Function(int limit);

/// Default `image_picker` multi-select, capped at the room left on Home.
final v3MultiPhotoPickerProvider = Provider<V3MultiPhotoPickerFn>((ref) {
  return (limit) => ImagePicker().pickMultiImage(maxWidth: 2000, maxHeight: 2000, limit: limit);
});

/// Default application documents directory resolver.
final v3PhotoDocumentsDirProvider = Provider<V3DocumentsDirectoryResolver>((ref) {
  return appDocumentsDirectory;
});

/// The sealed Home photo store under `<documents>/cove_private/home/`.
final v3HomePhotoStoreProvider = Provider<HomePhotoStore>((ref) {
  final docs = ref.watch(v3PhotoDocumentsDirProvider);
  return HomePhotoStore(
    keyStore: ref.watch(homeKeyStoreProvider),
    root: () async => Directory('${(await docs()).path}${Platform.pathSeparator}cove_private'),
  );
});

/// What a pick past the limit says (`V3.11d`, PROPOSED, NO-FRAME wording).
const String kV3HomePhotoLimitMessage =
    'Home holds up to ${HomePhotoStore.maxPhotos} photos. Remove one to add another.';

/// One Home photo, decrypted, in memory only (`V3.11d`).
@immutable
class V3HomePhoto {
  final String id;
  final int order;
  final DateTime updatedAt;
  final Uint8List bytes;

  /// Where the photo is centred in its crop (`V3.11i`); null is the centre.
  final HomePhotoFocus? focus;

  const V3HomePhoto({
    required this.id,
    required this.order,
    required this.updatedAt,
    required this.bytes,
    this.focus,
  });
}

/// What the Home photo widgets show (`V3.1d`, shared since `V3.10d`,
/// several since `V3.11d`).
@immutable
class V3HomePhotoState {
  /// A plain photo file from before V3.10d that could not be sealed yet (no
  /// home key). Shown as it is.
  final String? localFilePath;

  /// The first photo, decrypted, in memory only.
  final Uint8List? memoryBytes;

  /// Every photo in the order Home shows them (`V3.11d`).
  final List<V3HomePhoto> photos;

  /// Optional in-memory [ImageProvider] override for golden tests.
  final ImageProvider? imageOverride;

  /// Monotonic version counter so replacing a photo invalidates cached providers.
  final int revision;

  /// Photos part-received from the other phone (`V3.11e`).
  final int arriving;

  /// Photos held here whose file will not open (`V3.11e`).
  final List<String> damagedIds;

  const V3HomePhotoState({
    this.localFilePath,
    this.memoryBytes,
    this.photos = const <V3HomePhoto>[],
    this.imageOverride,
    this.revision = 0,
    this.arriving = 0,
    this.damagedIds = const <String>[],
  });

  /// Photos Home holds, counting ones that will not open, for the limit.
  int get heldCount => photos.length + damagedIds.length;

  /// The picture for photo [i]: the golden override, else its bytes.
  ImageProvider imageFor(int i) => imageOverride ?? MemoryImage(photos[i].bytes);

  /// The focus point of photo [i] (`V3.11i`); null is the centre.
  HomePhotoFocus? focusFor(int i) => i < photos.length ? photos[i].focus : null;

  bool get hasPhoto =>
      imageOverride != null ||
      memoryBytes != null ||
      (localFilePath != null && localFilePath!.trim().isNotEmpty);

  ImageProvider? resolveImageProvider() {
    if (imageOverride != null) return imageOverride;
    if (memoryBytes != null && memoryBytes!.isNotEmpty) {
      return MemoryImage(memoryBytes!);
    }
    final path = localFilePath?.trim();
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    if (!file.existsSync()) return null;
    return FileImage(file);
  }
}

/// A removed photo, so an Undo toast can put it back with the same id and
/// place (as a new change).
@immutable
class RemovedV3HomePhoto {
  final String? id;
  final int? order;
  final String extension;
  final Uint8List bytes;

  const RemovedV3HomePhoto({
    this.id,
    this.order,
    required this.extension,
    required this.bytes,
  });
}

/// What [V3HomePhotoNotifier.addPhotos] did.
@immutable
class V3HomePhotoAddResult {
  final int added;

  /// The picks would pass [HomePhotoStore.maxPhotos]: nothing was added.
  final bool overLimit;

  const V3HomePhotoAddResult({required this.added, this.overLimit = false});

  String? get message => overLimit ? kV3HomePhotoLimitMessage : null;
}

/// The Home photos of the active home, shared by both phones (`V3.10d`,
/// several since `V3.11d`).
///
/// Adding, replacing or removing a photo seals it on this phone and sends
/// `home_photo_set` parts or `home_photo_removed` through the outbox;
/// reordering sends `home_photo_order`. The other phone shows a photo once
/// every part is there. A photo set before V3.10d is sealed in place and not
/// sent until it is changed.
class V3HomePhotoNotifier extends Notifier<V3HomePhotoState> {
  /// Preference key of a photo from before V3.10d (a plain file path).
  static const String prefKeyPrefix = 'v3_home_photo_path_';

  /// Folder of photos from before V3.10d.
  static const String subFolderName = 'v3_home_photos';

  /// Decrypted photos by home, so a rebuild never flashes the empty card.
  static final Map<String, List<V3HomePhoto>> cachedPhotos = <String, List<V3HomePhoto>>{};

  static void resetTestState() {
    cachedPhotos.clear();
  }

  static String prefKeyFor(String homeId) =>
      '$prefKeyPrefix${HomePhotoStore.safeSegment(homeId)}';

  String get _homeId => ref.read(activeHomeIdProvider) ?? 'default';

  HomePhotoStore get _store => ref.read(v3HomePhotoStoreProvider);

  /// The photos in the order Home shows them.
  List<V3HomePhoto> get photos => state.photos;

  @override
  V3HomePhotoState build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final sub = HomePhotoStore.changes.where((h) => h == homeId).listen((_) => _load(homeId));
    ref.onDispose(sub.cancel);
    unawaited(_load(homeId));
    final cached = cachedPhotos[homeId];
    return cached == null || cached.isEmpty
        ? const V3HomePhotoState()
        : V3HomePhotoState(memoryBytes: cached.first.bytes, photos: cached);
  }

  static List<V3HomePhoto> _toPhotos(List<(HomePhotoCurrent, Uint8List)> all) => [
        for (final (p, bytes) in all)
          V3HomePhoto(
            id: p.id,
            order: p.order,
            updatedAt: DateTime.fromMillisecondsSinceEpoch(p.stamp.updatedAtMs, isUtc: true),
            bytes: bytes,
            focus: p.focus,
          ),
      ];

  /// Reads can overlap (a change event and a direct refresh); only the
  /// latest one is shown.
  int _readSeq = 0;

  Future<void> _load(String homeId) async {
    final seq = ++_readSeq;
    try {
      final store = _store;
      String? legacyPath;
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(prefKeyFor(homeId));
      if (saved != null && saved.isNotEmpty) {
        final plain = File(saved);
        if (!plain.existsSync() || await store.adoptLegacy(homeId, plain) ||
            await store.current(homeId) != null) {
          await prefs.remove(prefKeyFor(homeId));
        } else {
          legacyPath = saved; // No key yet: shown as before.
        }
      }
      final read = await store.readAllDetailed(homeId);
      final arriving = await store.arrivingCount(homeId);
      if (!ref.mounted || _homeId != homeId || seq != _readSeq) return;
      _show(homeId, _toPhotos(read.opened),
          legacyPath: legacyPath, arriving: arriving, damaged: read.damaged);
    } catch (_) {}
  }

  void _show(
    String homeId,
    List<V3HomePhoto> list, {
    String? legacyPath,
    int arriving = 0,
    List<String> damaged = const <String>[],
  }) {
    if (list.isEmpty) {
      cachedPhotos.remove(homeId);
    } else {
      cachedPhotos[homeId] = list;
    }
    if (!ref.mounted) return;
    if (list.isEmpty &&
        legacyPath == null &&
        !state.hasPhoto &&
        arriving == state.arriving &&
        damaged.isEmpty &&
        state.damagedIds.isEmpty) {
      return;
    }
    state = V3HomePhotoState(
      memoryBytes: list.isEmpty ? null : list.first.bytes,
      photos: list,
      localFilePath: list.isEmpty ? legacyPath : null,
      revision: state.revision + 1,
      arriving: arriving,
      damagedIds: damaged,
    );
  }

  Future<void> _refresh(String homeId) async {
    final seq = ++_readSeq;
    final read = await _store.readAllDetailed(homeId);
    final arriving = await _store.arrivingCount(homeId);
    if (seq == _readSeq) _show(homeId, _toPhotos(read.opened), arriving: arriving, damaged: read.damaged);
  }

  /// Opens the system picker for as many photos as Home has room for and
  /// adds them (`V3.11e`). Null when nothing was picked.
  Future<V3HomePhotoAddResult?> pickAndAddPhotos() async {
    final room = HomePhotoStore.maxPhotos - (await _store.photos(_homeId)).length;
    if (room <= 0) return const V3HomePhotoAddResult(added: 0, overLimit: true);
    final picks = await ref.read(v3MultiPhotoPickerProvider)(room);
    if (picks.isEmpty) return null;
    return addPhotos(picks);
  }

  /// Adds [picks] after the photos Home has: each shrunk, stripped, sealed
  /// and sent. When they would pass [HomePhotoStore.maxPhotos], nothing is
  /// added and the result says so.
  Future<V3HomePhotoAddResult> addPhotos(List<XFile> picks) async {
    if (!await _roomFor(picks.length)) {
      return const V3HomePhotoAddResult(added: 0, overLimit: true);
    }
    final jpegs = <Uint8List>[];
    for (final p in picks) {
      final jpeg = await shrinkHomePhoto(await p.readAsBytes());
      if (jpeg != null) jpegs.add(jpeg);
    }
    return addPhotoBytes(jpegs);
  }

  /// [addPhotos] for already shrunk JPEGs.
  Future<V3HomePhotoAddResult> addPhotoBytes(List<Uint8List> jpegs) async {
    if (!await _roomFor(jpegs.length)) {
      return const V3HomePhotoAddResult(added: 0, overLimit: true);
    }
    final homeId = _homeId;
    var added = 0;
    for (final jpeg in jpegs) {
      if (await _set(homeId, jpeg) != null) added++;
    }
    if (added > 0) await _refresh(homeId);
    return V3HomePhotoAddResult(added: added);
  }

  Future<bool> _roomFor(int count) async =>
      (await _store.photos(_homeId)).length + count <= HomePhotoStore.maxPhotos;

  /// Seals and sends one photo; a new one when [id] is null.
  Future<HomePhotoStamp?> _set(String homeId, Uint8List jpeg, {String? id, int? order}) async {
    final store = _store;
    final saved = await store.saveLocal(homeId, jpeg, id: id, order: order);
    if (saved == null) return null;
    final (stamp, sealed) = saved;
    await _dropLegacy(homeId);
    final o = (await store.record(homeId, stamp.id))?.order ?? 0;
    for (final p in HomePhotoStore.setPayloads(stamp, sealed, order: o)) {
      await _send(HomePhotoEventTypes.set, p, homeId);
    }
    return stamp;
  }

  /// Removes photo [id] on both phones and returns what [restore] puts back.
  Future<RemovedV3HomePhoto?> remove(String id) async {
    final homeId = _homeId;
    final store = _store;
    final held = await store.record(homeId, id);
    if (held == null || held.removed) return null;
    final bytes = await store.readBytes(homeId, id: id);
    final stamp = await store.removeLocal(homeId, id: id);
    await _dropLegacy(homeId);
    if (stamp != null) {
      await _send(HomePhotoEventTypes.removed, HomePhotoStore.removedPayload(stamp), homeId);
    }
    await _refresh(homeId);
    return bytes == null
        ? null
        : RemovedV3HomePhoto(id: held.id, order: held.order, extension: 'jpg', bytes: bytes);
  }

  /// Puts a removed photo back, with its id and place (Undo).
  Future<void> restore(RemovedV3HomePhoto removed) async {
    final homeId = _homeId;
    await _set(homeId, removed.bytes, id: removed.id, order: removed.order);
    await _refresh(homeId);
  }

  /// Keeps [ids] as the order of the photos on both phones.
  Future<void> reorder(List<String> ids) async {
    final homeId = _homeId;
    final stamp = await _store.saveOrderLocal(homeId, ids);
    if (stamp == null) return;
    await _send(
      HomePhotoEventTypes.order,
      HomePhotoStore.orderPayload(stamp, ids.map(HomePhotoStore.safeSegment).toList()),
      homeId,
    );
    await _refresh(homeId);
  }

  /// Keeps [focus] for photo [id] on both phones (`V3.11i`) and returns the
  /// focus it had, for Undo. Null when the photo is not here.
  Future<HomePhotoFocus?> setFocus(String id, HomePhotoFocus focus) async {
    final homeId = _homeId;
    final store = _store;
    final before = (await store.focusRecord(homeId, id))?.$2 ?? HomePhotoFocus.centre;
    final stamp = await store.saveFocusLocal(homeId, id, focus);
    if (stamp == null) return null;
    await _send(HomePhotoEventTypes.order, HomePhotoStore.focusPayload(stamp, focus), homeId);
    await _refresh(homeId);
    return before;
  }

  // ---------------------------------------------------------------------------
  // The single-photo widget (until V3.11e): it works on the first photo.
  // ---------------------------------------------------------------------------

  /// Picks a photo, shrinks it, strips its metadata and sets it as the first
  /// Home photo. Returns `true` if a photo was saved.
  Future<bool> pickAndSavePhoto() async {
    final picker = ref.read(v3PhotoPickerProvider);
    final picked = await picker();
    if (picked == null) return false;
    final jpeg = await shrinkHomePhoto(await picked.readAsBytes());
    if (jpeg == null) return false;
    return await savePhotoBytes(jpeg) != null;
  }

  /// Replaces the first Home photo via [v3PhotoPickerProvider].
  Future<bool> replacePhoto() => pickAndSavePhoto();

  /// Sets [bytes] (an already shrunk JPEG) as the first Home photo, replacing
  /// it if there is one: sealed on this phone, sent to the other. Returns the
  /// sealed file's path, or null when there is no home key here.
  Future<String?> savePhotoBytes(
    Uint8List bytes, {
    String extension = 'jpg',
  }) async {
    final homeId = _homeId;
    final first = await _store.current(homeId);
    final stamp = await _set(homeId, bytes, id: first?.id);
    if (stamp == null) return null;
    await _refresh(homeId);
    return (await _store.record(homeId, stamp.id))?.file?.path;
  }

  /// Removes the first Home photo on both phones and returns a snapshot that
  /// [restoreRemovedPhoto] can set again if the user taps Undo.
  Future<RemovedV3HomePhoto?> removePhoto() async {
    final homeId = _homeId;
    final first = await _store.current(homeId);
    if (first != null) return remove(first.id);
    await _dropLegacy(homeId);
    _show(homeId, const <V3HomePhoto>[]);
    return null;
  }

  /// Sets a removed photo again (Undo).
  Future<void> restoreRemovedPhoto(RemovedV3HomePhoto removed) => restore(removed);

  Future<void> _dropLegacy(String homeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final path = prefs.getString(prefKeyFor(homeId));
      if (path != null && path.isNotEmpty && File(path).existsSync()) {
        File(path).deleteSync();
      }
      await prefs.remove(prefKeyFor(homeId));
    } catch (_) {}
  }

  /// Outbox; a phone with no relay or home key keeps the photo to itself.
  Future<void> _send(String type, Map<String, dynamic> payload, String homeId) async {
    try {
      await ref.read(coveEmitActionProvider)(
        eventType: type,
        payload: payload,
        targetHomeId: homeId,
      );
    } catch (_) {}
  }
}

final v3HomePhotoProvider =
    NotifierProvider<V3HomePhotoNotifier, V3HomePhotoState>(
  V3HomePhotoNotifier.new,
);

/// The ordered Home photos, for the carousel and the gallery (`V3.11e`).
final v3HomePhotosProvider = Provider<List<V3HomePhoto>>(
  (ref) => ref.watch(v3HomePhotoProvider.select((s) => s.photos)),
);
