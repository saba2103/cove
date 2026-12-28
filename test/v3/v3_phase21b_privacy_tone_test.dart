// V3.21t item 6: Phase 21b tone, wording and logs (base 9a4f75d7, the
// alpha.12 release; everything after it is Phase 21b). The diff runs from the
// base to the working tree; the next phase's first prompt pins its end to the
// alpha.13 release commit.
// (a) No string added in Phase 21b says "overdue", "kept", "fixed costs",
//     "went out", "came in", "The Nest", "Nest", "laptop" or
//     "cove.app/pair"; no phone-number field is added; no new string calls
//     the partner he, she, her or his.
// (b) "Papers" is in no visible string of v3, no string Phase 21b added
//     says "paper" (the whole of lib/ is checked by
//     v3_phase6_hardening_test.dart, V3.21s), and no v3 string shows
//     "Partner" as a name (the placeholder is only compared against).
// (c) Every new user-facing string is listed in
//     build/reports/V3.21t_wording.md under "Ancy confirms wording", each
//     with its source: a frame, the change log, or PROPOSED.
// (d) Phase 21b adds no log, analytics or crash-report call and no
//     exception that carries a value; the app has no analytics or crash SDK.
// (e) Every PROPOSED string sits in a file that carries a NO-FRAME comment.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _base = '9a4f75d7'; // release 3.1.0-alpha.12

const _banned = <String>[
  'overdue',
  'kept',
  'fixed costs',
  'went out',
  'came in',
  'the nest',
  'nest',
  'laptop',
  'cove.app/pair',
];

/// Words that name the partner by gender (rule: "your partner" or the name).
final _pronoun = RegExp(r'\b(he|she|her|his|him|hers)\b', caseSensitive: false);

/// A field that takes or shows a phone number (decision 2).
final _phoneField = RegExp(
  r'TextInputType\.phone|phone number|your number|with your number|'
  r'AutofillHints\.telephoneNumber',
  caseSensitive: false,
);

final _literal = RegExp('\'((?:[^\'\\\\]|\\\\.)*)\'|"((?:[^"\\\\]|\\\\.)*)"');

Iterable<String> _literalsOnLine(String line) sync* {
  final t = line.trimLeft();
  if (t.startsWith('//') || t.startsWith('*') || t.startsWith('/*')) return;
  final c = line.indexOf(RegExp(r'\s//\s'));
  if (c >= 0) line = line.substring(0, c);
  for (final m in _literal.allMatches(line)) {
    yield m.group(1) ?? m.group(2) ?? '';
  }
}

final _logCall = RegExp(
  r'\b(debugPrint|print|developer\.log|log|debugPrintStack)\(|'
  r'\b(Logger|logger|talker|_log)\b\s*[.(]|'
  r'\b(FirebaseAnalytics|FirebaseCrashlytics|Sentry|logEvent|recordError)\b|'
  r'\bconsole\.(log|error|warn|info|debug)\(',
);

List<(String, String)>? _added;

List<(String, String)> _addedLines() {
  if (_added != null) return _added!;
  final r = Process.runSync('git', [
    'diff',
    '--unified=0',
    '--no-color',
    _base,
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
  return _added = out;
}

String _baseLib() {
  final r = Process.runSync('git', ['grep', '-I', '-h', '', _base, '--', 'lib']);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return r.stdout as String;
}

Iterable<String> _logCalls(String src) sync* {
  for (final m in _logCall.allMatches(src)) {
    final lineStart = src.lastIndexOf('\n', m.start) + 1;
    final before = src.substring(lineStart, m.start).trimLeft();
    if (before.startsWith('//') || before.startsWith('*')) continue;
    yield src.substring(m.start, (m.end + 80).clamp(0, src.length));
  }
}

Set<String> _newPieces() {
  final pieces = <String>{};
  for (final (file, line) in _addedLines()) {
    if (!file.startsWith('lib/v3/') && !file.startsWith('lib/features/')) {
      continue;
    }
    if (file.contains('v3_tokens.dart')) continue;
    if (line.trimLeft().startsWith('import ')) continue;
    for (final s in _literalsOnLine(line)) {
      for (final piece in s.split(RegExp(r'\$\{[^}]*\}|\$\w+'))) {
        final p = piece.trim();
        if (RegExp(r'^[EMdyhHmas ,•:]+$').hasMatch(p)) continue; // DateFormat
        if (RegExp(r'^[a-z0-9_./]+$').hasMatch(p)) continue; // keys, assets
        if (p.length < 4 || !RegExp('[A-Za-z]').hasMatch(p)) continue;
        if (RegExp(r'[\$\{\}]').hasMatch(p)) continue;
        if (p.contains('?') && !p.endsWith('?')) continue; // code, not copy
        pieces.add(p);
      }
    }
  }
  return pieces;
}

/// Each lib file that contains [piece] as a literal.
List<String> _filesWith(String piece) {
  final r = Process.runSync('git', ['grep', '-l', '-F', piece, '--', 'lib']);
  return (r.stdout as String).split('\n').where((l) => l.endsWith('.dart')).toList();
}

/// Every v3 Dart file, with its string literals (comments skipped).
Iterable<(String, String)> _v3Literals() sync* {
  for (final f in Directory('lib/v3').listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart') || f.path.endsWith('.g.dart')) {
      continue;
    }
    for (final line in f.readAsLinesSync()) {
      for (final s in _literalsOnLine(line)) {
        yield (f.path, s);
      }
    }
  }
}

void main() {
  test('(a) no string added in Phase 21b uses a banned word', () {
    final added = _addedLines();
    expect(added.length, greaterThan(500), reason: 'the Phase 21b diff was read');
    final hits = <String>[
      for (final (file, line) in added)
        for (final s in _literalsOnLine(line))
          for (final w in _banned)
            if (RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(s.toLowerCase()))
              '$file "$w" in "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(a) "kept": no exception remains (the delete-ask page says "said no")', () {
    final src =
        File('lib/v3/more/profile/v3_delete_ask_pages.dart').readAsStringSync();
    expect(src, isNot(contains('kept it all')));
    expect(src, contains("'\$name said no.'"));
    expect(src, contains("'Nothing was deleted.'"));
  });

  test('(a) Phase 21b adds no phone-number field', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (file.startsWith('lib/') &&
            !line.trimLeft().startsWith('//') &&
            !line.trimLeft().startsWith('*') &&
            _phoneField.hasMatch(line))
          '$file: ${line.trim()}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(a) no new string calls the partner he, she, her or his', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (file.startsWith('lib/') || file.startsWith('supabase/'))
          for (final s in _literalsOnLine(line))
            if (_pronoun.hasMatch(s)) '$file: "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(b) "Papers" is in no visible v3 string', () {
    final hits = [
      for (final (file, s) in _v3Literals())
        if (RegExp(r'\bPapers\b').hasMatch(s)) '$file: "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(b) "Partner" is never shown as a name in v3', () {
    // The stored placeholder may be compared against ('Partner'), never
    // shown: every bare 'Partner' literal sits in a comparison.
    final hits = <String>[];
    for (final f in Directory('lib/v3').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      for (final line in f.readAsLinesSync()) {
        final t = line.trimLeft();
        if (t.startsWith('//') || t.startsWith('*')) continue;
        for (final m in _literal.allMatches(line)) {
          final s = m.group(1) ?? m.group(2) ?? '';
          if (!RegExp(r'^Partner\b').hasMatch(s)) continue;
          final compared = RegExp(r"[!=]=\s*'Partner'|'Partner'\s*[!=]=")
              .hasMatch(line);
          if (!compared) hits.add('${f.path}: ${line.trim()}');
        }
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(b) no string added in Phase 21b says paper or papers', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (file.startsWith('lib/'))
          for (final s in _literalsOnLine(line)
              .map((s) => s.replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), '')))
            if (RegExp(r'\bpapers?\b', caseSensitive: false).hasMatch(s) &&
                !RegExp(r"^[a-z0-9_:/.\-]+$").hasMatch(s))
              '$file: "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(c) every new user-facing string is listed in V3.21t_wording.md', () {
    final base = _baseLib();
    final pieces = {
      for (final p in _newPieces())
        if (!base.contains(p)) p,
    };
    expect(pieces, isNotEmpty, reason: 'the Phase 21b strings were read');
    final missing = [
      for (final p in pieces)
        if (!_wording.containsKey(p) && !_notCopy.contains(p)) p,
    ]..sort();
    expect(missing, isEmpty,
        reason: 'add to _wording and build/reports/V3.21t_wording.md:\n'
            '${missing.join('\n')}');
    for (final MapEntry(key: w, value: source) in _wording.entries) {
      expect(
        _banned.any((b) => RegExp('\\b${RegExp.escape(b)}\\b').hasMatch(w.toLowerCase())),
        isFalse,
        reason: w,
      );
      expect(_pronoun.hasMatch(w), isFalse, reason: w);
      expect(
        RegExp(r'Frames? 6\d\d:|[Cc]hange log|PROPOSED|Saba').hasMatch(source),
        isTrue,
        reason: 'every string names its source: $w',
      );
    }
    final report = File('build/reports/V3.21t_wording.md');
    if (report.existsSync()) {
      final text = report.readAsStringSync();
      expect(text, contains('Ancy confirms wording'));
      final notInReport = [
        for (final w in _wording.keys)
          if (!text.contains(w)) w,
      ];
      expect(notInReport, isEmpty, reason: notInReport.join('\n'));
    }
  });

  group('(d) logs, analytics, crash reports and errors', () {
    test('Phase 21b added no log, analytics or crash-report call', () {
      final hits = <String>[
        for (final (file, line) in _addedLines())
          if (!line.trimLeft().startsWith('//') &&
              !line.trimLeft().startsWith('*') &&
              _logCall.hasMatch(line))
            '$file: ${line.trim()}',
      ];
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('no file Phase 21b added logs anything', () {
      final r = Process.runSync('git', [
        'diff', '--name-only', '--diff-filter=A', _base, '--', 'lib',
      ]);
      final added = (r.stdout as String)
          .split('\n')
          .where((l) => l.endsWith('.dart') && !l.endsWith('.g.dart'));
      for (final p in added) {
        expect(_logCalls(File(p).readAsStringSync()).toList(), isEmpty, reason: p);
      }
    });

    test('no analytics or crash-report SDK', () {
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

    test('no exception added in Phase 21b carries a value in its message', () {
      final hits = <String>[
        for (final (file, line) in _addedLines())
          if (RegExp(r'(Exception|Error)\([^)]*\$').hasMatch(line) &&
              !line.trimLeft().startsWith('//'))
            '$file: ${line.trim()}',
      ];
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  });

  test('(e) every PROPOSED string sits in a file with a NO-FRAME comment', () {
    final bare = <String>[];
    for (final MapEntry(key: w, value: source) in _wording.entries) {
      if (!source.startsWith('PROPOSED')) continue;
      final files = _filesWith(w);
      expect(files, isNotEmpty, reason: 'still in lib: $w');
      if (!files.any((f) => File(f).readAsStringSync().contains('NO-FRAME'))) {
        bare.add('$w (${files.join(', ')})');
      }
    }
    expect(bare, isEmpty, reason: bare.join('\n'));
  });
}

/// Every new or changed user-facing string of Phase 21b (V3.21m to s), and
/// its source. Each is in build/reports/V3.21t_wording.md under "Ancy
/// confirms wording".
const _wording = <String, String>{
  'A document runs out':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'Add a document':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'Add your first document':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'Current account':
      'PROPOSED 4, NO-FRAME (V3.21q, the passbook top row for the Current '
      'Type chip; the frames show Savings account and Salary account)',
  'Delete this document':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'Delete this document?':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'Edit document':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'Every spend, bill, plan and document':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'Files on documents marked Just you':
      'Saba\'s decision 28 Dec 2026 (V3.21y; the V3.21s line without its first word)',
  'For the home':
      'change log 53, frame "Edit account": the NOTE hint (V3.21r)',
  'Free together until':
      'PROPOSED 3, Saba\'s decision 28 Dec 2026 (V3.21y): the morning headline inside a window, "Free together until 7:40 AM."',
  'Free until':
      'PROPOSED 3, Saba\'s decision 28 Dec 2026 (V3.21y): the evening headline inside a window, "Free until 5 PM."',
  'Joint, both of you':
      'change log 09, prototype SCREENS.bank: a joint account\'s page line '
      '(V3.21r)',
  'Locked with your phone\'s lock. You pick who sees each document.':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'Name the document first':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'New document':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'Salary lands here':
      'change log 09, prototype ACCTS: demo data in the V3.21r fixture only',
  'Save document':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'Some encrypted leftovers may remain on Cove’s server.':
      'PROPOSED 4, Saba\'s decision 28 Dec 2026 (V3.21ab, NO-FRAME): the done '
      'page when the server could not be cleaned',
  'You pick who sees each document':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
  'You pick who sees each document.':
      'Saba\'s decision 17 Dec 2026: document in the singular (V3.21s; the earlier words with that one word changed)',
};

/// New literals that are not copy (keys, ids, file names, semantics ids).
const _notCopy = <String>{
  'Document number', // V3.21s: the perf fixture's names, never on a real screen.
  // V3.21u: the release's version label.
  '3.1.0-alpha.13',
  'Cove v3.1-alpha.13 (27) · Designed for Two',
};
