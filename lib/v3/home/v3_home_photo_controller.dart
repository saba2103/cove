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

/// What the Home `Photo` widget shows (`V3.1d`, shared since `V3.10d`).
@immutable
class V3HomePhotoState {
  /// A plain photo file from before V3.10d that could not be sealed yet (no
  /// home key). Shown as it is.
  final String? localFilePath;

  /// The decrypted photo, in memory only.
  final Uint8List? memoryBytes;

  /// Optional in-memory [ImageProvider] override for golden tests.
  final ImageProvider? imageOverride;

  /// Monotonic version counter so replacing a photo invalidates cached providers.
  final int revision;

  const V3HomePhotoState({
    this.localFilePath,
    this.memoryBytes,
    this.imageOverride,
    this.revision = 0,
  });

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

/// Removed-photo snapshot returned by [V3HomePhotoNotifier.removePhoto] so an
/// Undo toast can put the same picture back (as a new change).
@immutable
class RemovedV3HomePhoto {
  final String extension;
  final Uint8List bytes;

  const RemovedV3HomePhoto({
    required this.extension,
    required this.bytes,
  });
}

/// The Home photo of the active home, shared by both phones (`V3.10d`).
///
/// Setting, replacing or removing it seals the picture on this phone and
/// sends `home_photo_set` parts or `home_photo_removed` through the outbox;
/// the other phone shows it once every part is there. A photo set before
/// V3.10d is sealed in place and not sent until it is changed.
class V3HomePhotoNotifier extends Notifier<V3HomePhotoState> {
  /// Preference key of a photo from before V3.10d (a plain file path).
  static const String prefKeyPrefix = 'v3_home_photo_path_';

  /// Folder of photos from before V3.10d.
  static const String subFolderName = 'v3_home_photos';

  /// Decrypted photos by home, so a rebuild never flashes the empty card.
  static final Map<String, Uint8List> cachedBytes = <String, Uint8List>{};

  static void resetTestState() {
    cachedBytes.clear();
  }

  static String prefKeyFor(String homeId) =>
      '$prefKeyPrefix${HomePhotoStore.safeSegment(homeId)}';

  String get _homeId => ref.read(activeHomeIdProvider) ?? 'default';

  @override
  V3HomePhotoState build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final sub = HomePhotoStore.changes.where((h) => h == homeId).listen((_) => _load(homeId));
    ref.onDispose(sub.cancel);
    unawaited(_load(homeId));
    final cached = cachedBytes[homeId];
    return cached == null ? const V3HomePhotoState() : V3HomePhotoState(memoryBytes: cached);
  }

  Future<void> _load(String homeId) async {
    try {
      final store = ref.read(v3HomePhotoStoreProvider);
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
      final bytes = await store.readBytes(homeId);
      if (!ref.mounted || _homeId != homeId) return;
      if (bytes == null) {
        cachedBytes.remove(homeId);
      } else {
        cachedBytes[homeId] = bytes;
      }
      if (bytes == null && legacyPath == null && !state.hasPhoto) return;
      state = V3HomePhotoState(
        memoryBytes: bytes,
        localFilePath: bytes == null ? legacyPath : null,
        revision: state.revision + 1,
      );
    } catch (_) {}
  }

  /// Picks a photo, shrinks it, strips its metadata and sets it for the
  /// home. Returns `true` if a photo was saved.
  Future<bool> pickAndSavePhoto() async {
    final picker = ref.read(v3PhotoPickerProvider);
    final picked = await picker();
    if (picked == null) return false;
    final jpeg = await shrinkHomePhoto(await picked.readAsBytes());
    if (jpeg == null) return false;
    return await savePhotoBytes(jpeg) != null;
  }

  /// Replaces the Home photo via [v3PhotoPickerProvider].
  Future<bool> replacePhoto() => pickAndSavePhoto();

  /// Sets [bytes] (an already shrunk JPEG) as the Home photo: sealed on this
  /// phone, sent to the other. Returns the sealed file's path, or null when
  /// there is no home key here.
  Future<String?> savePhotoBytes(
    Uint8List bytes, {
    String extension = 'jpg',
  }) async {
    final homeId = _homeId;
    final store = ref.read(v3HomePhotoStoreProvider);
    final saved = await store.saveLocal(homeId, bytes);
    if (saved == null) return null;
    final (stamp, sealed) = saved;
    await _dropLegacy(homeId);
    cachedBytes[homeId] = bytes;
    if (ref.mounted) {
      state = V3HomePhotoState(memoryBytes: bytes, revision: state.revision + 1);
    }
    for (final p in HomePhotoStore.setPayloads(stamp, sealed)) {
      await _send(HomePhotoEventTypes.set, p, homeId);
    }
    return (await store.current(homeId))?.file?.path;
  }

  /// Removes the Home photo on both phones and returns a snapshot that
  /// [restoreRemovedPhoto] can set again if the user taps Undo.
  Future<RemovedV3HomePhoto?> removePhoto() async {
    final homeId = _homeId;
    final store = ref.read(v3HomePhotoStoreProvider);
    final bytes = state.memoryBytes ?? await store.readBytes(homeId);
    final stamp = await store.removeLocal(homeId);
    await _dropLegacy(homeId);
    cachedBytes.remove(homeId);
    if (ref.mounted) state = V3HomePhotoState(revision: state.revision + 1);
    if (stamp != null) {
      await _send(HomePhotoEventTypes.removed, HomePhotoStore.removedPayload(stamp), homeId);
    }
    return bytes == null ? null : RemovedV3HomePhoto(extension: 'jpg', bytes: bytes);
  }

  /// Sets a removed photo again (Undo).
  Future<void> restoreRemovedPhoto(RemovedV3HomePhoto removed) async {
    await savePhotoBytes(removed.bytes, extension: removed.extension);
  }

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
