// Generates the app, notification and web icons from the loop
// (06-changes-after-handoff/04-logo/cove-app-icon.svg: a white loop on burnt,
// the loop 70% of the icon's width, centred). No SVG renderer is installed,
// so it draws the same path data on a Flutter test canvas.
//
// Re-run from the repo root:  flutter test tool/gen_app_icon.dart
// The file list lives in lib/v3/brand/cove_app_icon_specs.dart.
import 'dart:io';

import 'package:cove/v3/brand/cove_app_icon_specs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('write the Cove icon files', () async {
    for (final file in kCoveIconFiles) {
      final bytes = await renderCoveIconPng(file);
      File(file.path)
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);
    }
  });
}
