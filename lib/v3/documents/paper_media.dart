import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'paper_file_store.dart' show PaperFileLimits;

/// A page picked for a paper: its bytes, whether it is a photo, and the
/// picked file's name (for the suggested paper name).
@immutable
class PaperPick {
  final Uint8List bytes;
  final bool photo;
  final String? fileName;
  const PaperPick(this.bytes, {required this.photo, this.fileName});
}

/// The camera and the file picker, behind one seam so tests never touch
/// the plugins (`V3.8h` item 4).
abstract class PaperMedia {
  /// A photo from the camera, shrunk to 2,000 px on its long side as JPEG.
  Future<PaperPick?> takePhoto();

  /// A PDF or an image from the phone's files.
  Future<PaperPick?> pickFile();
}

class _PluginPaperMedia implements PaperMedia {
  @override
  Future<PaperPick?> takePhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: PaperFileLimits.photoMaxSide,
      maxHeight: PaperFileLimits.photoMaxSide,
      imageQuality: PaperFileLimits.photoQuality,
      requestFullMetadata: false,
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    // The picker's copy sits in the app's cache; only the sealed one stays.
    try {
      await File(picked.path).delete();
    } catch (_) {}
    return PaperPick(bytes, photo: true);
  }

  @override
  Future<PaperPick?> pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      withData: true,
    );
    final file = result?.files.singleOrNull;
    final bytes = file?.bytes;
    // The picker copies the file into the app's cache; clear it at once.
    try {
      await FilePicker.platform.clearTemporaryFiles();
    } catch (_) {}
    if (file == null || bytes == null) return null;
    return PaperPick(bytes, photo: false, fileName: file.name);
  }
}

final v3PaperMediaProvider = Provider<PaperMedia>((ref) => _PluginPaperMedia());
