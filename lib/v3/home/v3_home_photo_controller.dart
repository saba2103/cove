import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sync/providers/active_home_provider.dart';

/// Abstraction over `image_picker` so widget and unit tests can supply a
/// deterministic local [XFile] without touching platform channels.
typedef V3PhotoPickerFn = Future<XFile?> Function();

/// Abstraction over `getApplicationDocumentsDirectory` for deterministic tests.
typedef V3DocumentsDirectoryResolver = Future<Directory> Function();

/// Default `image_picker` gallery picker (`ImageSource.gallery`).
final v3PhotoPickerProvider = Provider<V3PhotoPickerFn>((ref) {
  return () async {
    final picker = ImagePicker();
    return picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1400,
      maxHeight: 1400,
      imageQuality: 88,
    );
  };
});

/// Default application documents directory resolver (`path_provider`).
final v3PhotoDocumentsDirProvider = Provider<V3DocumentsDirectoryResolver>((ref) {
  return getApplicationDocumentsDirectory;
});

/// Device-local state for the Home `Photo` widget (`V3.1d`).
///
/// Stored exclusively inside `<ApplicationDocumentsDirectory>/v3_home_photos/`
/// on this device — never synced to the relay and never included in backups.
@immutable
class V3HomePhotoState {
  /// Absolute path to the stored image file in the app's documents directory.
  final String? localFilePath;

  /// Optional in-memory bytes cached from the saved file for instant zero-flash
  /// rendering right after picking, replacing, or hydrating.
  final Uint8List? memoryBytes;

  /// Optional in-memory [ImageProvider] override for golden tests.
  final ImageProvider? imageOverride;

  /// Monotonic version counter so replacing a file invalidates cached providers.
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
/// Undo toast can restore the exact bytes to the documents folder.
@immutable
class RemovedV3HomePhoto {
  final String extension;
  final Uint8List bytes;

  const RemovedV3HomePhoto({
    required this.extension,
    required this.bytes,
  });
}

/// Manages the device-local Home photo for the active home (`V3.1d`).
class V3HomePhotoNotifier extends Notifier<V3HomePhotoState> {
  static const String prefKeyPrefix = 'v3_home_photo_path_';
  static const String subFolderName = 'v3_home_photos';

  /// Synchronous cache populated on writes or preloaded in tests.
  static final Map<String, String> cachedPaths = <String, String>{};

  static void resetTestState() {
    cachedPaths.clear();
  }

  static String _sanitizeSegment(String raw) =>
      raw.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  static String prefKeyFor(String homeId) =>
      '$prefKeyPrefix${_sanitizeSegment(homeId)}';

  @override
  V3HomePhotoState build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = cachedPaths[homeId];
    if (cached != null) {
      return V3HomePhotoState(localFilePath: cached);
    }
    _hydrateFromPrefs(homeId);
    return const V3HomePhotoState();
  }

  Future<void> _hydrateFromPrefs(String homeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(prefKeyFor(homeId));
      if (saved == null || saved.isEmpty) return;
      if (!File(saved).existsSync()) {
        await prefs.remove(prefKeyFor(homeId));
        return;
      }
      cachedPaths[homeId] = saved;
      final currentHome = ref.read(activeHomeIdProvider) ?? 'default';
      if (currentHome == homeId && state.localFilePath != saved) {
        state = V3HomePhotoState(
          localFilePath: saved,
          revision: state.revision + 1,
        );
      }
    } catch (_) {}
  }

  /// Picks a photo via [v3PhotoPickerProvider] and stores it inside the app's
  /// documents folder (`v3_home_photos/`). Returns `true` if a photo was saved.
  Future<bool> pickAndSavePhoto() async {
    final picker = ref.read(v3PhotoPickerProvider);
    final picked = await picker();
    if (picked == null) return false;

    final bytes = await picked.readAsBytes();
    final rawExt = picked.name.contains('.')
        ? picked.name.split('.').last.toLowerCase()
        : 'jpg';
    final ext = (rawExt == 'png' || rawExt == 'webp' || rawExt == 'jpeg')
        ? rawExt
        : 'jpg';

    await savePhotoBytes(bytes, extension: ext);
    return true;
  }

  /// Replaces the existing Home photo via [v3PhotoPickerProvider].
  Future<bool> replacePhoto() => pickAndSavePhoto();

  /// Writes [bytes] directly into `<documents>/v3_home_photos/` for this home,
  /// cleaning up any previous file.
  Future<String> savePhotoBytes(
    Uint8List bytes, {
    String extension = 'jpg',
  }) async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final safeHome = _sanitizeSegment(homeId);
    final docsResolver = ref.read(v3PhotoDocumentsDirProvider);
    final docsDir = await docsResolver();

    final folder = Directory(
      '${docsDir.path}${Platform.pathSeparator}$subFolderName',
    );
    if (!folder.existsSync()) {
      folder.createSync(recursive: true);
    }

    final previousPath = state.localFilePath;
    final nextRevision = state.revision + 1;
    final targetPath =
        '${folder.path}${Platform.pathSeparator}home_photo_${safeHome}_$nextRevision.$extension';
    final targetFile = File(targetPath);
    targetFile.writeAsBytesSync(bytes, flush: true);

    if (previousPath != null &&
        previousPath != targetPath &&
        File(previousPath).existsSync()) {
      try {
        File(previousPath).deleteSync();
      } catch (_) {}
    }

    cachedPaths[homeId] = targetPath;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefKeyFor(homeId), targetPath);
    } catch (_) {}

    PaintingBinding.instance.imageCache.evict(FileImage(targetFile));
    state = V3HomePhotoState(
      localFilePath: targetPath,
      memoryBytes: bytes,
      revision: nextRevision,
    );
    return targetPath;
  }

  /// Removes the current device-local Home photo and returns a snapshot that
  /// [restoreRemovedPhoto] can write back if the user taps Undo.
  Future<RemovedV3HomePhoto?> removePhoto() async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final currentPath = state.localFilePath;
    RemovedV3HomePhoto? backup;

    if (currentPath != null && currentPath.isNotEmpty) {
      final file = File(currentPath);
      if (file.existsSync()) {
        try {
          final bytes = state.memoryBytes ?? file.readAsBytesSync();
          final ext = currentPath.contains('.')
              ? currentPath.split('.').last.toLowerCase()
              : 'jpg';
          backup = RemovedV3HomePhoto(extension: ext, bytes: bytes);
          file.deleteSync();
        } catch (_) {}
      }
      PaintingBinding.instance.imageCache.evict(FileImage(file));
    }

    cachedPaths.remove(homeId);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(prefKeyFor(homeId));
    } catch (_) {}

    state = V3HomePhotoState(revision: state.revision + 1);
    return backup;
  }

  /// Restores a previously removed photo snapshot back to disk.
  Future<void> restoreRemovedPhoto(RemovedV3HomePhoto removed) async {
    await savePhotoBytes(
      removed.bytes,
      extension: removed.extension,
    );
  }
}

final v3HomePhotoProvider =
    NotifierProvider<V3HomePhotoNotifier, V3HomePhotoState>(
  V3HomePhotoNotifier.new,
);
