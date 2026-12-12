// V3.10i item 4: Phase 10 tone and privacy.
// (a) No string added in Phase 10 says "overdue", "kept" (except the exact
//     allowed "Every habit kept."), "fixed costs", "went out", "came in" or
//     "The Nest".
// (b) No photo, paper, mood, link, token or salary figure reaches a log,
//     analytics event or crash report: Phase 10 added no log call; no log call
//     in lib names one; the Home photo events never make a push; there is no
//     analytics or crash SDK.
// (c) The Privacy page and Delete everything say what is true about the Home
//     photo, and the invite page says what is true about the link.
import 'dart:io';

import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:flutter_test/flutter_test.dart';

import 'v3_13g_log_lines.dart';

/// The Phase 10 prompts commit; everything after it is Phase 10.
const _phase10Base = '71e8c1ef';

/// Later phases' sanctioned log lines (counts only, no names or amounts):
/// the V3.11b hidden-income repair's one quiet line.
const _laterPhaseLogLines = <String>{
  'lib/sync/sync_engine_impl.dart: debugPrint(counts.logLine);',
  // V3.12n: launch frame times, profile builds only, no user data.
  'lib/v3/launch/v3_launch_frame_log.dart: debugPrint(line(++_frame, t));',
};


const _banned = <String>['overdue', 'kept', 'fixed costs', 'went out', 'came in', 'the nest'];

/// The one allowed string with a banned word (V3.8l, Saba decides).
const _allowed = <String>{
  'lib/v3/more/mood/mood_insights.dart|\$levelWords Every habit kept.',
  // V3.20i: the prompt's own "<name> kept it all." (Phase 20 PROPOSED 1),
  // Saba decides (V3.20j).
  'lib/v3/more/profile/v3_delete_ask_pages.dart|\$name kept it all',
  // V3.15b: the Habits Together cards (692:41137), Saba decides.
  'lib/v3/time/habits/v3_habits_page.dart|every habit kept',
};

Iterable<String> _literalsOnLine(String line) sync* {
  final t = line.trimLeft();
  if (t.startsWith('//') || t.startsWith('*') || t.startsWith('/*')) return;
  final c = line.indexOf(RegExp(r'\s//\s'));
  if (c >= 0) line = line.substring(0, c);
  final lit = RegExp('\'((?:[^\'\\\\]|\\\\.)*)\'|"((?:[^"\\\\]|\\\\.)*)"');
  for (final m in lit.allMatches(line)) {
    yield m.group(1) ?? m.group(2) ?? '';
  }
}

List<String> _bannedIn(String s) => [
  for (final w in _banned)
    if (RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(s.toLowerCase())) w,
];

final _logCall = RegExp(
  r'\b(debugPrint|print|developer\.log|log|debugPrintStack)\(|'
  r'\b(Logger|logger|talker|_log)\b\s*[.(]|'
  r'\bconsole\.(log|error|warn|info|debug)\(',
);

/// Added lines (file, text) in lib and supabase since Phase 10 began.
List<(String, String)> _addedLines() {
  final r = Process.runSync('git', [
    'diff',
    '--unified=0',
    '--no-color',
    _phase10Base,
    '--',
    'lib',
    'supabase',
    ':(exclude)*.g.dart',
  ]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  final out = <(String, String)>[];
  var file = '';
  for (final l in (r.stdout as String).split('\n')) {
    if (l.startsWith('+++ ')) {
      file = l.substring(4).replaceFirst('b/', '');
    } else if (l.startsWith('+')) {
      out.add((file, l.substring(1)));
    }
  }
  return out;
}

List<File> _dartFiles(String dir) => Directory(dir)
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
    .toList();

/// Every log call in [src], with its arguments.
Iterable<String> _logCalls(String src) sync* {
  for (final m in _logCall.allMatches(src)) {
    final lineStart = src.lastIndexOf('\n', m.start) + 1;
    final before = src.substring(lineStart, m.start).trimLeft();
    if (before.startsWith('//') || before.startsWith('*')) continue;
    var i = m.end;
    if (src[m.end - 1] == '(') {
      var depth = 1;
      while (depth > 0 && i < src.length) {
        if (src[i] == '(') depth++;
        if (src[i] == ')') depth--;
        i++;
      }
    }
    yield src.substring(m.start, i);
  }
}

void main() {
  test('(a) no string added in Phase 10 uses a banned word', () {
    final added = _addedLines();
    expect(added.length, greaterThan(1000), reason: 'the Phase 10 diff was read');
    final hits = <String>[
      for (final (file, line) in added)
        for (final s in _literalsOnLine(line))
          if (!_allowed.contains('$file|$s'))
            for (final w in _bannedIn(s)) '$file "$w" in "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(b) Phase 10 added no log call, in the app or the server', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (!line.trimLeft().startsWith('//') && !line.trimLeft().startsWith('*') && _logCall.hasMatch(line))
          '$file: ${line.trim()}',
    ]
      ..removeWhere(_laterPhaseLogLines.contains)
      ..removeWhere(kV3_13gRewrittenLogLines.contains);
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(b) no log call in lib names a photo, paper, mood, link, token or '
      'salary figure', () {
    final interp = RegExp(r'\$\{([^}]*)\}|\$(\w+)');
    final sensitive = RegExp(
      r'token|link|invite|photo|image|jpeg|bytes|sealed|cipher|plain|secret|'
      r'paper|policy|mood|feeling|voice|attachment|journal|note|'
      r'salary|income|amount|paid|payload|path|file',
      caseSensitive: false,
    );
    final leaks = <String>[];
    for (final f in _dartFiles('lib')) {
      for (final call in _logCalls(f.readAsStringSync())) {
        for (final e in interp.allMatches(call)) {
          final expr = (e.group(1) ?? e.group(2))!;
          // Ids of a notification payload or a home: no content.
          if (const {'payload.homeId', 'payload.module', 'payload.eventId'}.contains(expr)) continue;
          if (sensitive.hasMatch(expr)) leaks.add('${f.path}: $call');
        }
      }
    }
    expect(leaks, isEmpty, reason: leaks.join('\n'));
  });

  test('(b) a Home photo change never makes a push', () {
    final fn = File('supabase/functions/notify-partner/index.ts').readAsStringSync();
    final silent = fn.substring(fn.indexOf('SILENT_SYNC_EVENTS'), fn.indexOf(']);', fn.indexOf('SILENT_SYNC_EVENTS')));
    expect(silent, contains('"home_photo_set"'));
    expect(silent, contains('"home_photo_removed"'));
    // The invite link never goes through the push function.
    expect(fn.toLowerCase().contains('invite_link'), isFalse);
  });

  test('(b) no analytics or crash-report SDK', () {
    final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
    for (final sdk in [
      'firebase_analytics',
      'firebase_crashlytics',
      'sentry',
      'mixpanel',
      'amplitude',
      'posthog',
      'bugsnag',
      'datadog',
    ]) {
      expect(pubspec.contains(sdk), isFalse, reason: sdk);
    }
  });

  test('(c) Privacy: the Home photo is shared with the partner, nothing says it stays on the phone', () {
    expect(V3PrivacyCopy.sharedLines, contains(V3PrivacyCopy.sharedHomePhoto));
    expect(V3PrivacyCopy.sharedHomePhoto, 'The photos of you two on Home');
    for (final l in [...V3PrivacyCopy.privateLines, ...V3PrivacyCopy.neverLines]) {
      expect(l.toLowerCase().contains('home'), isFalse, reason: l);
    }
  });

  test('(c) Delete everything names the Home photo and says the other phone keeps it', () {
    final src = File('lib/v3/more/profile/v3_profile_sheets.dart').readAsStringSync();
    final sheet = src.substring(src.indexOf('class _V3DeleteEverythingSheetState'));
    expect(sheet, contains("'This wipes what Cove keeps on this phone: your records, the Home '"));
    // V3.11d: plural, the home has several photos.
    expect(sheet, contains("'photos, papers and their files"));
    expect(sheet, contains('keeps the home, its history and the Home photos.'));
    expect(sheet, contains("'the Home photos.'"));
  });

  test('(c) the invite page says how long the link works and that it works once', () {
    final src = File('lib/v3/joining/v3_invite_screen.dart').readAsStringSync();
    // V3.20b (692:47890): way 02's one line says it.
    expect(src, contains('Works once, for 7 days.'));
  });
}
