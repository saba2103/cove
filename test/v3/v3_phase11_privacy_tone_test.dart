// V3.11g item 3: Phase 11 tone and privacy.
// (a) No string added in Phase 11 says "overdue", "kept" (except the exact
//     allowed "Every habit kept."), "fixed costs", "went out", "came in" or
//     "The Nest".
// (b) No photo, paper, file name, salary figure or income name reaches a log,
//     analytics event or crash report: Phase 11 added one log line (the
//     income repair's counts) and it carries counts only; the Home photo
//     events never make a push; there is no analytics or crash SDK.
// (c) The Privacy page and Delete everything say what is true about several
//     Home photos and papers.
import 'dart:io';

import 'package:cove/v3/income/income_repair.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:flutter_test/flutter_test.dart';

import 'v3_13g_log_lines.dart';

/// The Phase 11 prompts commit; everything after it is Phase 11.
const _phase11Base = '7f6e5d03';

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
    _phase11Base,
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
  test('(a) no string added in Phase 11 uses a banned word', () {
    final added = _addedLines();
    expect(added.length, greaterThan(1000), reason: 'the Phase 11 diff was read');
    final hits = <String>[
      for (final (file, line) in added)
        for (final s in _literalsOnLine(line))
          if (!_allowed.contains('$file|$s'))
            for (final w in _bannedIn(s)) '$file "$w" in "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(b) Phase 11 added exactly one log call: the income repair counts', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (!line.trimLeft().startsWith('//') && !line.trimLeft().startsWith('*') && _logCall.hasMatch(line))
          '$file: ${line.trim()}',
    ]
      ..remove('lib/v3/launch/v3_launch_frame_log.dart: debugPrint(line(++_frame, t));')
      ..removeWhere(kV3_13gRewrittenLogLines.contains); // V3.12n, profile only
    expect(hits, ['lib/sync/sync_engine_impl.dart: debugPrint(counts.logLine);']);
  });

  test('(b) the income repair log line carries counts only', () {
    const counts = IncomeRepairCounts(checked: 7, hidden: 1, repaired: 1, noHistory: 0);
    expect(counts.logLine, '[IncomeRepair] v3.11b checked=7 hidden=1 repaired=1 no_history=0');
    final src = File('lib/v3/income/income_repair.dart').readAsStringSync();
    final line = src.substring(src.indexOf('String get logLine'), src.indexOf(';', src.indexOf('String get logLine')));
    for (final m in RegExp(r'\$(\w+)').allMatches(line)) {
      expect(const {'checked', 'hidden', 'repaired', 'noHistory'}, contains(m.group(1)));
    }
  });

  test('(b) no log call in lib names a photo, paper, file, salary figure or income name', () {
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
          if (const {'payload.homeId', 'payload.module', 'payload.eventId', 'channelName'}.contains(expr)) continue;
          if (sensitive.hasMatch(expr)) leaks.add('${f.path}: $call');
        }
      }
    }
    expect(leaks, isEmpty, reason: leaks.join('\n'));
  });

  test('(b) the Phase 11 photo, paper and income code logs nothing', () {
    for (final p in [
      'lib/v3/home/home_photo_store.dart',
      'lib/v3/home/v3_home_photo_controller.dart',
      'lib/v3/home/v3_home_photos_page.dart',
      'lib/v3/home/widgets/photo_carousel.dart',
      'lib/v3/widgets/v3_photo_loading.dart',
      'lib/v3/widgets/v3_secure_screen.dart',
      'lib/v3/documents/v3_paper_view.dart',
      'lib/v3/income/income_repair.dart',
      'lib/v3/income/income_data.dart',
      'lib/v3/income/v3_income_sheets.dart',
      'lib/v3/home/home_today.dart',
    ]) {
      expect(_logCalls(File(p).readAsStringSync()).toList(), isEmpty, reason: p);
    }
  });

  test('(b) Home photo changes, order included, never make a push', () {
    final fn = File('supabase/functions/notify-partner/index.ts').readAsStringSync();
    final silent = fn.substring(fn.indexOf('SILENT_SYNC_EVENTS'), fn.indexOf(']);', fn.indexOf('SILENT_SYNC_EVENTS')));
    for (final e in ['"home_photo_set"', '"home_photo_removed"', '"home_photo_order"']) {
      expect(silent, contains(e));
    }
  });

  test('(b) no analytics or crash-report SDK', () {
    final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
    for (final sdk in [
      'firebase_analytics', 'firebase_crashlytics', 'sentry', 'mixpanel',
      'amplitude', 'posthog', 'bugsnag', 'datadog',
    ]) {
      expect(pubspec.contains(sdk), isFalse, reason: sdk);
    }
  });

  test('(c) Privacy: the Home photos are shared (plural); paper files never leave the phone', () {
    expect(V3PrivacyCopy.sharedLines, contains(V3PrivacyCopy.sharedHomePhoto));
    expect(V3PrivacyCopy.sharedHomePhoto, 'The photos of you two on Home');
    expect(V3PrivacyCopy.neverLines, contains(V3PrivacyCopy.neverPaperFiles));
    for (final l in [...V3PrivacyCopy.privateLines, ...V3PrivacyCopy.neverLines]) {
      expect(l.toLowerCase().contains('home'), isFalse, reason: l);
    }
    // Nothing on the page promises more than the screenshot block does.
    for (final l in [...V3PrivacyCopy.sharedLines, ...V3PrivacyCopy.privateLines, ...V3PrivacyCopy.neverLines]) {
      expect(l.toLowerCase().contains('screenshot'), isFalse, reason: l);
    }
  });

  test('(c) Delete everything names the Home photos in the plural', () {
    final src = File('lib/v3/more/profile/v3_profile_sheets.dart').readAsStringSync();
    final sheet = src.substring(src.indexOf('class _V3DeleteEverythingSheetState'));
    expect(sheet, contains("'photos, papers and their files"));
    expect(sheet, contains('keeps the home, its history and the Home photos.'));
    expect(sheet.contains('the Home photo.'), isFalse);
  });

  test('(c) the About screen says nothing about Home photos or papers', () {
    final src = File('lib/features/home/about_cove_screen.dart').readAsStringSync().toLowerCase();
    expect(src.contains('photo'), isFalse);
    expect(src.contains('paper'), isFalse);
  });
}
