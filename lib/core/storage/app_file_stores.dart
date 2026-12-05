import 'dart:io';

import 'package:flutter/foundation.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider/path_provider.dart' as pp;
import 'package:shared_preferences/shared_preferences.dart';

// Every folder Cove writes to on the phone, in one place (`V3.9e`). Code that
// needs a folder asks here, never path_provider directly, so Delete
// everything can wipe all of them. `test/v3/v3_file_privacy_test.dart` fails
// when lib asks path_provider for a folder anywhere else.

/// The folder roots the app writes into.
enum AppFileRoot { documents, support, cache, temp, external, externalCache }

typedef AppFileRoots = Future<Map<AppFileRoot, Directory>> Function();

/// The app's documents folder (the database, `cove_private/` with the Home
/// photo, papers and Mood files).
Future<Directory> appDocumentsDirectory() => pp.getApplicationDocumentsDirectory();

/// The app's temp folder (Mood playback and recorder scratch files).
Future<Directory> appTemporaryDirectory() => pp.getTemporaryDirectory();

/// Every root that exists on this platform. None on the web.
Future<Map<AppFileRoot, Directory>> defaultAppFileRoots() async {
  if (kIsWeb) return const {};
  final out = <AppFileRoot, Directory>{};
  Future<void> add(AppFileRoot r, Future<Directory?> Function() get) async {
    try {
      final d = await get();
      if (d != null) out[r] = d;
    } catch (_) {}
  }

  await add(AppFileRoot.documents, pp.getApplicationDocumentsDirectory);
  await add(AppFileRoot.support, pp.getApplicationSupportDirectory);
  await add(AppFileRoot.cache, pp.getApplicationCacheDirectory);
  await add(AppFileRoot.temp, pp.getTemporaryDirectory);
  // Android only; elsewhere these throw and are skipped.
  await add(AppFileRoot.external, pp.getExternalStorageDirectory);
  await add(AppFileRoot.externalCache,
      () async => (await pp.getExternalCacheDirectories())?.firstOrNull);
  return out;
}

/// One place inside a root where the app (or a plugin it calls) writes.
@immutable
class AppFileStore {
  final String name;
  final AppFileRoot root;

  /// Folder inside [root]; empty for files written straight into it.
  final String folder;
  const AppFileStore(this.name, this.root, this.folder);
}

/// Every file store, for the report and the wipe test. Delete everything
/// empties whole roots, so a store added here is covered by construction.
const List<AppFileStore> kAppFileStores = [
  AppFileStore('database', AppFileRoot.documents, ''),
  AppFileStore('paper files', AppFileRoot.documents, 'cove_private/papers'),
  AppFileStore('Mood attachments', AppFileRoot.documents, 'cove_private/mood'),
  AppFileStore('Home photos', AppFileRoot.documents, 'cove_private/home'),
  AppFileStore('Home photos before V3.10d', AppFileRoot.documents, 'v3_home_photos'),
  AppFileStore('goal photos', AppFileRoot.documents, 'v3_goal_photos'),
  AppFileStore('Mood playback', AppFileRoot.temp, 'cove_mood/play'),
  AppFileStore('Mood recorder', AppFileRoot.temp, 'cove_mood/rec'),
  AppFileStore('photo picker copies', AppFileRoot.cache, 'image_picker'),
  AppFileStore('file picker copies', AppFileRoot.cache, 'file_picker'),
  AppFileStore('plugin support files', AppFileRoot.support, ''),
  AppFileStore('external files', AppFileRoot.external, ''),
  AppFileStore('external cache', AppFileRoot.externalCache, ''),
];

/// The open database and its journal files. Delete everything empties its
/// tables in place instead of deleting the file under the open connection.
bool isDatabaseFile(String name) => name.startsWith('cove_db.sqlite');

/// Deletes everything inside every root, except the database files.
Future<void> wipeAppFiles(AppFileRoots roots) async {
  Map<AppFileRoot, Directory> map;
  try {
    map = await roots();
  } catch (_) {
    return;
  }
  for (final e in map.entries) {
    try {
      if (!await e.value.exists()) continue;
      final children = await e.value.list(followLinks: false).toList();
      for (final c in children) {
        final name = c.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (e.key == AppFileRoot.documents && isDatabaseFile(name)) continue;
        try {
          await c.delete(recursive: true);
        } catch (_) {}
      }
    } catch (_) {}
  }
}

/// Preference keys that point at photo files on this phone.
const List<String> kPhotoPrefPrefixes = ['v3_home_photo_path_', 'v3_goal_photo_path_'];

/// Deletes every Home and goal photo the preferences point at, wherever it
/// is, and the keys themselves.
Future<void> wipePhotoPrefs([SharedPreferences? prefsOverride]) async {
  try {
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().toList()) {
      if (!kPhotoPrefPrefixes.any(k.startsWith)) continue;
      final path = prefs.getString(k);
      if (path != null && path.isNotEmpty) {
        try {
          final f = File(path);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      await prefs.remove(k);
    }
  } catch (_) {}
}
