import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/storage/app_file_stores.dart' show appTemporaryDirectory;

/// One decrypted file to hand to the share sheet.
@immutable
class PaperShareFile {
  final Uint8List bytes;
  final String name;
  final String mime;
  const PaperShareFile(this.bytes, {required this.name, required this.mime});
}

/// The system share sheet, behind one seam so tests never touch the plugin
/// (`V3.19d` item 1). Outbound only: nothing here receives a share.
abstract class PaperShare {
  /// Opens the share sheet with [files]; completes when the sheet closes.
  Future<void> share(List<PaperShareFile> files, {required String title});
}

/// The decrypted files are written as temporary copies in the app's own
/// cache, shared, and deleted when the sheet closes (or, after a crash, the
/// next time anything is shared; Delete everything wipes the temp folder).
class _PluginPaperShare implements PaperShare {
  static const String _dirName = 'cove_paper_share';

  @override
  Future<void> share(List<PaperShareFile> files, {required String title}) async {
    final root = Directory('${(await appTemporaryDirectory()).path}/$_dirName');
    // A copy left by an earlier share that never finished.
    if (root.existsSync()) await root.delete(recursive: true);
    final dir = await Directory('${root.path}/${DateTime.now().microsecondsSinceEpoch}').create(recursive: true);
    try {
      final xfiles = <XFile>[];
      for (final f in files) {
        final file = File('${dir.path}/${f.name}');
        await file.writeAsBytes(f.bytes, flush: true);
        xfiles.add(XFile(file.path, mimeType: f.mime, name: f.name));
      }
      await SharePlus.instance.share(ShareParams(files: xfiles, title: title));
    } finally {
      if (dir.existsSync()) await dir.delete(recursive: true);
    }
  }
}

final v3PaperShareProvider = Provider<PaperShare>((ref) => _PluginPaperShare());

// NO-FRAME: the shared files' names.
/// A file name for page [index] of [count] of the paper [paperName]:
/// "Car insurance.pdf", "Car insurance 2.jpg". Characters a file system
/// refuses are dropped.
String paperShareFileName(String paperName, {required int index, required int count, required String mime}) {
  final clean = paperName.replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]'), '').trim();
  final base = clean.isEmpty ? 'Document' : clean;
  final ext = switch (mime) {
    'application/pdf' => 'pdf',
    'image/png' => 'png',
    _ => 'jpg',
  };
  return count > 1 ? '$base ${index + 1}.$ext' : '$base.$ext';
}
