// V3.10f item 4: the photo previews (Mood full screen, a paper's preview)
// keep pictures, file names and text out of logs, analytics and crash
// reports, and write nothing decrypted to disk.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _files = [
  'lib/v3/widgets/v3_photo_viewer.dart',
  'lib/v3/documents/v3_paper_page.dart',
  'lib/v3/documents/documents_copy.dart',
  'lib/v3/more/mood/v3_mood_page.dart',
];

/// Code only: comments and doc comments dropped.
List<String> _code(String path) => [
      for (final l in File(path).readAsLinesSync())
        if (!l.trimLeft().startsWith('//')) l,
    ];

void main() {
  test('no log, print or report call in the preview code', () {
    final call = RegExp(
      r'\b(debugPrint|print|developer\.log|log|debugPrintStack|reportError|recordError|logEvent|captureException)\(|'
      r'\b(Logger|logger|talker|_log|FirebaseCrashlytics|FirebaseAnalytics|Sentry)\b\s*[.(]',
    );
    final hits = <String>[
      for (final f in _files)
        for (final l in _code(f))
          if (call.hasMatch(l)) '$f: ${l.trim()}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('the viewer and the preview write nothing to disk and cannot share', () {
    final disk = RegExp(
      r'\bFile\(|writeAsBytes|writeAsString|getTemporaryDirectory|getApplicationDocumentsDirectory|'
      r'appTemporaryDirectory|playbackCopy|\bShare\.|share_plus|Clipboard|ImageGallerySaver|saveImage',
    );
    final hits = <String>[
      for (final f in ['lib/v3/widgets/v3_photo_viewer.dart', 'lib/v3/documents/v3_paper_page.dart'])
        for (final l in _code(f))
          if (disk.hasMatch(l)) '$f: ${l.trim()}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('image errors are caught on screen, never passed on to a reporter', () {
    final viewer = File('lib/v3/widgets/v3_photo_viewer.dart').readAsStringSync();
    final page = File('lib/v3/documents/v3_paper_page.dart').readAsStringSync();
    // Every Image in the new code has an errorBuilder, so Flutter does not
    // report a decode error (which could name the source) to FlutterError.
    expect(RegExp(r'\bImage\(').allMatches(viewer).length, RegExp('errorBuilder:').allMatches(viewer).length);
    final previewStart = page.indexOf('class _PreviewPage');
    final preview = page.substring(previewStart, page.indexOf('abstract class PaperPdfRenderer'));
    expect(RegExp(r'\bImage\(').allMatches(preview).length, RegExp('errorBuilder:').allMatches(preview).length);
  });

  test('no analytics or crash-report SDK was added', () {
    final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
    for (final sdk in ['firebase_analytics', 'firebase_crashlytics', 'sentry', 'mixpanel', 'amplitude', 'posthog', 'bugsnag']) {
      expect(pubspec.contains(sdk), isFalse, reason: sdk);
    }
  });
}
