// V3.15j item 5: Phase 15 tone and privacy (base 526a3721, the alpha.5
// release; everything after it is Phase 15).
// (a) No string added in Phase 15 says "overdue", "kept" (except the exact
//     allowed "Every habit kept."), "fixed costs", "went out", "came in" or
//     "The Nest".
// (b) Every new user-facing string (one that was nowhere in lib at the base)
//     is from a frame, the change log or the prototype, or is flagged
//     PROPOSED / NO-FRAME (build/reports/V3.15j_wording.md, "Ancy confirms
//     wording"); the test fails on a new string not listed.
// (c) No name, amount, mood, paper, routine or photo reaches a log,
//     analytics event or crash report from anything new: Phase 15 adds no
//     log call, and its new files log nothing.
//
// (d) "Just me" mood days never cross into the other person's view: the
//     partner branches of the Mood view read shared entries only (the pages
//     are proved in v3_15f_view_todo_mood_accounts_test.dart).
//
// The diff runs from the base to 219079e9 (release 3.1.0-alpha.6, the end of
// Phase 15), pinned by V3.16a; Phase 16 has its own test (V3.16j).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _base = '526a3721'; // release 3.1.0-alpha.5
const _end = '219079e9'; // release 3.1.0-alpha.6

const _banned = <String>[
  'overdue',
  'kept',
  'fixed costs',
  'went out',
  'came in',
  'the nest',
];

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

final _logCall = RegExp(
  r'\b(debugPrint|print|developer\.log|log|debugPrintStack)\(|'
  r'\b(Logger|logger|talker|_log)\b\s*[.(]|'
  r'\bconsole\.(log|error|warn|info|debug)\(',
);

List<(String, String)> _addedLines() {
  final r = Process.runSync('git', [
    'diff',
    '--unified=0',
    '--no-color',
    _base,
    _end,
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

/// Every line of lib at the base, joined: a piece found here is not new
/// copy, only moved.
String _baseLib() {
  final r = Process.runSync('git', [
    'grep',
    '-I',
    '-h',
    '',
    _base,
    '--',
    'lib',
  ]);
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

/// Every fixed piece of a user-facing string added in Phase 15.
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

/// The files Phase 15 added.
List<String> _newFiles() {
  final r = Process.runSync('git', [
    'diff',
    '--name-only',
    '--diff-filter=A',
    _base,
    _end,
    '--',
    'lib',
  ]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return (r.stdout as String)
      .split('\n')
      .where((l) => l.endsWith('.dart'))
      .toList();
}

void main() {
  test('(a) no string added in Phase 15 uses a banned word', () {
    final added = _addedLines();
    expect(
      added.length,
      greaterThan(1000),
      reason: 'the Phase 15 diff was read',
    );
    final hits = <String>[
      for (final (file, line) in added)
        for (final s in _literalsOnLine(line))
          for (final w in _banned)
            if (RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(s.toLowerCase()) &&
                s != r'$levelWords Every habit kept.' &&
                // V3.15b: the Habits Together cards (692:41137), allowed by
                // exact string (Saba to confirm, V3.15b report).
                !(file == 'lib/v3/time/habits/v3_habits_page.dart' &&
                    const {
                      'every habit kept',
                      r'$unit in a row, every habit kept.',
                    }.contains(s)))
              '$file "$w" in "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(b) every new user-facing string is listed in V3.15j_wording.md', () {
    final base = _baseLib();
    final pieces = {
      for (final p in _newPieces())
        if (!base.contains(p)) p,
    };
    expect(
      pieces.length,
      greaterThan(30),
      reason: 'the Phase 15 strings were read',
    );
    final missing = [
      for (final p in pieces)
        if (!_wording.contains(p)) p,
    ]..sort();
    expect(
      missing,
      isEmpty,
      reason:
          'add to _wording and build/reports/V3.15j_wording.md:\n'
          '${missing.join('\n')}',
    );
    final report = File('build/reports/V3.15j_wording.md');
    if (report.existsSync()) {
      final text = report.readAsStringSync();
      final notInReport = [
        for (final w in _wording)
          if (!text.contains(w)) w,
      ];
      expect(notInReport, isEmpty, reason: notInReport.join('\n'));
    }
  });

  test('(c) Phase 15 added no log call', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (!line.trimLeft().startsWith('//') &&
            !line.trimLeft().startsWith('*') &&
            _logCall.hasMatch(line))
          '$file: ${line.trim()}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(c) the files Phase 15 added log nothing', () {
    final files = _newFiles();
    expect(files, isNotEmpty);
    for (final p in files) {
      if (!File(p).existsSync()) continue;
      expect(
        _logCalls(File(p).readAsStringSync()).toList(),
        isEmpty,
        reason: p,
      );
    }
  });

  test('(d) a "Just me" mood day never crosses into the other view', () {
    // Every place the Mood view reads the other person's entries filters on
    // isShared; the pages themselves are proved in V3.15f's tests.
    final providers = File(
      'lib/v3/more/mood/mood_providers.dart',
    ).readAsStringSync();
    expect(
      providers,
      contains('e.memberId == people.partnerId && e.isShared'),
      reason: 'the partner view of Mood insights reads shared entries only',
    );
    final data = File('lib/v3/more/mood/mood_data.dart').readAsStringSync();
    expect(
      data,
      contains('e.memberId == partnerId && e.isShared'),
      reason: 'the week row of the other person reads shared entries only',
    );
    expect(
      data,
      contains('if (entry == null || !entry.isShared) return null;'),
      reason: "the other person's day line is shared only",
    );
  });

  test('(c) no analytics or crash-report SDK', () {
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
}

/// Every new Phase 15 string piece, as listed (with its source) in
/// build/reports/V3.15j_wording.md.
const _wording = <String>{
  // V3.15b: the view switch on Routines and Habits, from the prototype
  // (wave7.js §4) and frames 692:38905, 692:40878, 692:41137.
  ', with the shared ones',
  'Both of you ·',
  'above for the month and',
  'each streak.',
  '· read only',
  // V3.15b NO-FRAME: the data-driven Habits Together line.
  'you do together.',
  // V3.15c: who pays as tiles, change log entry 15 and wave6.js.
  '. You see it too.',
  'Half each, the same for both of you.',
  'It’s on',
  'It’s on you.',
  'sees it too.',
  // V3.15c PROPOSED / NO-FRAME: the legacy split line and the row speech.
  'Saved with',
  'Saving makes it half each.',
  'Who pays,',
  'Who pays, Both',
  'Who pays, You',
  // V3.15d: Money's spends line in a person's view, change log entry 16
  // and wave6.js (the Money override).
  ', the ₹',
  'budget is shared',
  // V3.15f: Accounts' hero, change log entry 79.
  'KEEP FOR AUTO-DEBITS',
  // V3.15f NO-FRAME: Mood in the partner's view (wave7.js `mdHome`).
  'hasn’t checked in yet.',
  'It shows here once',
  'saves it.',
  // V3.15g: Who pays the EMIs, change log entry 29 (692:20507).
  'Who pays the EMIs, a month',
  // V3.15h: who put in what, change log entry 24 and wave6.js.
  'All yours.',
  'Cove counts each of you separately from today.',
  'Type yours.',
  'What you put in',
  '’s half',
  '’s is the rest.',
  '’s. You see it too.',
  // V3.15h PROPOSED / NO-FRAME: the refusal line.
  'Yours can’t exceed ₹',
  r'\u0000', // a map key in saving_who_put_in.dart, not copy
  // V3.15i: the Who spent pick, change log entry 43 (692:16118).
  '’s spends',
  '’s spends below.',
  'below. Tap the card again for both.',
  'Tap the card again for both.',
  // V3.15i NO-FRAME: your own card, the header and the announcement.
  '% of your spends',
  'Showing your spends below. Tap the card again for both.',
  'Showing both.',
  // V3.15k (the release: version label, no new words).
  '3.1.0-alpha.6', 'Cove v3.1-alpha.6 (20) · Designed for Two',
};
