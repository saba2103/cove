// V3.9i item 5: Phase 9 tone and privacy.
// (a) No string added since Phase 9 began says "overdue", "kept" (except the
//     exact allowed "Every habit kept."), "fixed costs", "went out", "came in"
//     or "The Nest".
// (b) No mood, paper or export content reaches a log, analytics event or
//     crash report: Phase 9 added no log call, and no log call in the files
//     it changed for privacy (Mood files, the file stores, Delete everything,
//     the backup) interpolates a mood, paper, file or export field.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'v3_13g_log_lines.dart';

/// The Phase 9 prompts commit; everything after it is Phase 9.
const _phase9Base = 'c63d028';

/// Later phases' sanctioned log lines (counts only, no names or amounts):
/// the V3.11b hidden-income repair's one quiet line.
const _laterPhaseLogLines = <String>{
  'lib/sync/sync_engine_impl.dart: debugPrint(counts.logLine);',
  // V3.12n: launch frame times, profile builds only, no user data.
  'lib/v3/launch/v3_launch_frame_log.dart: debugPrint(line(++_frame, t));',
};


const _banned = <String>[
  'overdue',
  'kept',
  'fixed costs',
  'went out',
  'came in',
  'the nest',
];

/// The one allowed string with a banned word (V3.8l, Saba decides).
const _allowed = <String>{
  // V3.15b: the Habits Together cards (692:41137), Saba decides.
  'lib/v3/time/habits/v3_habits_page.dart|every habit kept',
  'lib/v3/more/mood/mood_insights.dart|\$levelWords Every habit kept.',
  // V3.20i: the prompt's own "<name> kept it all." (Phase 20 PROPOSED 1),
  // Saba decides (V3.20j).
  'lib/v3/more/profile/v3_delete_ask_pages.dart|\$name kept it all',
};

Iterable<String> _literalsOnLine(String line) sync* {
  final t = line.trimLeft();
  if (t.startsWith('//') || t.startsWith('*') || t.startsWith('/*')) return;
  final c = line.indexOf(RegExp(r'\s//\s'));
  if (c >= 0) line = line.substring(0, c);
  final lit = RegExp(
    '\'((?:[^\'\\\\]|\\\\.)*)\'|"((?:[^"\\\\]|\\\\.)*)"',
  );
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
  r'\b(Logger|logger|talker|_log)\b\s*[.(]',
);

/// Added lines (file, text) in lib and supabase since Phase 9 began.
List<(String, String)> _addedLines() {
  final r = Process.runSync('git', [
    'diff',
    '--unified=0',
    '--no-color',
    _phase9Base,
    '--',
    'lib',
    'supabase/functions',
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

void main() {
  test('(a) no string added in Phase 9 uses a banned word', () {
    final added = _addedLines();
    expect(added.length, greaterThan(1000), reason: 'the Phase 9 diff was read');
    final hits = <String>[
      for (final (file, line) in added)
        for (final s in _literalsOnLine(line))
          if (!_allowed.contains('$file|$s'))
            for (final w in _bannedIn(s)) '$file "$w" in "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(b) Phase 9 added no log call', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (!line.trimLeft().startsWith('//') &&
            !line.trimLeft().startsWith('*') &&
            _logCall.hasMatch(line))
          '$file: ${line.trim()}',
    ]
      ..removeWhere(_laterPhaseLogLines.contains)
      ..removeWhere(kV3_13gRewrittenLogLines.contains);
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(b) no log call in the Phase 9 privacy code names a mood, paper, '
      'file or export field', () {
    final files = <File>{
      ..._dartFiles('lib/v3/more/mood'),
      ..._dartFiles('lib/v3/documents'),
      ..._dartFiles('lib/v3/more/export'),
      ..._dartFiles('lib/v3/more/profile'),
      ..._dartFiles('lib/features/backup'),
      File('lib/core/storage/app_file_stores.dart'),
      File('lib/features/profile/delete_data_dialog.dart'),
      // V3.10f: the full-screen photo.
      File('lib/v3/widgets/v3_photo_viewer.dart'),
    };
    final interp = RegExp(r'\$\{([^}]*)\}|\$(\w+)');
    final sensitive = RegExp(
      r'mood|feeling|good|attachment|photo|voice|entry|paper|policy|detail|'
      r'notes|bytes|cipher|plain|path|file|folder|csv|zip|export|text|body|'
      r'title|name',
      caseSensitive: false,
    );
    final leaks = <String>[];
    for (final f in files.where((f) => f.existsSync())) {
      final src = f.readAsStringSync();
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
        final call = src.substring(m.start, i);
        for (final e in interp.allMatches(call)) {
          final expr = (e.group(1) ?? e.group(2))!;
          // `.name` on an enum (the backup outcome) is a fixed word.
          if (RegExp(r'^result\.outcome\.name$').hasMatch(expr)) continue;
          if (sensitive.hasMatch(expr)) leaks.add('${f.path}: $call');
        }
      }
    }
    expect(leaks, isEmpty, reason: leaks.join('\n'));
  });

  test('(b) no analytics or crash-report SDK was added', () {
    final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
    for (final sdk in [
      'firebase_analytics',
      'firebase_crashlytics',
      'sentry',
      'mixpanel',
      'amplitude',
      'posthog',
      'bugsnag',
    ]) {
      expect(pubspec.contains(sdk), isFalse, reason: sdk);
    }
  });
}
