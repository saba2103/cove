import 'dart:io';

import 'package:flutter/foundation.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider/path_provider.dart';

import '../../sync/db/app_database.dart';

/// Resolves the app-private folder that holds encrypted paper pages and mood
/// photos / voice notes (`V3.8a`). Null where there is no such folder (web).
typedef MoreFilesRoot = Future<Directory?> Function();

/// `<app documents>/cove_private`. Never the gallery or downloads.
Future<Directory?> defaultMoreFilesRoot() async {
  if (kIsWeb) return null;
  final docs = await getApplicationDocumentsDirectory();
  return Directory('${docs.path}${Platform.pathSeparator}cove_private');
}

/// `LocalPaperFiles.localPath` and `LocalMoodAttachments.localPath` are
/// relative to [MoreFilesRoot] (for example `papers/<id>.enc`), so a backup
/// restores on a phone whose app folder has a different absolute path.
/// Returns null for an absolute path or one that climbs out of the folder.
String? safeMoreRelativePath(String raw) {
  final p = raw.replaceAll('\\', '/').trim();
  if (p.isEmpty || p.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(p)) {
    return null;
  }
  final parts = p.split('/');
  if (parts.any((s) => s.isEmpty || s == '.' || s == '..')) return null;
  return p;
}

/// Every file path the database points at (paper pages and mood attachments),
/// sorted and without repeats.
Future<List<String>> referencedMoreFilePaths(AppDatabase db) async {
  final rows = await db.customSelect(
    'SELECT local_path AS p FROM local_paper_files '
    'UNION SELECT local_path AS p FROM local_mood_attachments ORDER BY p;',
  ).get();
  return rows.map((r) => r.data['p'].toString()).toList(growable: false);
}

File moreFileAt(Directory root, String relativePath) =>
    File('${root.path}/$relativePath');
