// V3.19j items 2 and 4: Phase 19 tone, wording and logs (base bc36ebc4,
// the alpha.9 release; everything after it is Phase 19). Pinned in V3.20a:
// the diff runs from the base to 662af4fd (release 3.1.0-alpha.10, the end
// of Phase 19), so Phase 20 strings are read by the Phase 20 test.
// (a) No string added in Phase 19 says "overdue", "kept" (except the exact
//     allowed string), "fixed costs", "went out", "came in" or "The Nest".
// (b) Every new user-facing string is listed in
//     build/reports/V3.19j_wording.md under "Ancy confirms wording", each
//     with its source: a frame, a change-log entry, or PROPOSED.
// (c) Phase 19 adds no log, analytics or crash-report call and no
//     exception that carries a value; the app has no analytics or crash SDK.
// (d) Every PROPOSED string sits in a file that carries a NO-FRAME comment.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _base = 'bc36ebc4'; // release 3.1.0-alpha.9
const _end = '662af4fd'; // release 3.1.0-alpha.10

const _banned = <String>[
  'overdue',
  'kept',
  'fixed costs',
  'went out',
  'came in',
  'the nest',
];

/// The exact strings allowed to say "kept" (rule 1).
const _keptAllowed = <String>{'Every habit kept.'};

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
  r'\b(FirebaseAnalytics|FirebaseCrashlytics|Sentry|logEvent|recordError)\b|'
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

void main() {
  test('(a) no string added in Phase 19 uses a banned word', () {
    final added = _addedLines();
    expect(added.length, greaterThan(1000), reason: 'the Phase 19 diff was read');
    final hits = <String>[
      for (final (file, line) in added)
        for (final s in _literalsOnLine(line))
          for (final w in _banned)
            if (RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(s.toLowerCase()) &&
                !_keptAllowed.contains(s))
              '$file "$w" in "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(b) every new user-facing string is listed in V3.19j_wording.md', () {
    final base = _baseLib();
    final pieces = {
      for (final p in _newPieces())
        if (!base.contains(p)) p,
    };
    expect(pieces, isNotEmpty, reason: 'the Phase 19 strings were read');
    final missing = [
      for (final p in pieces)
        if (!_wording.containsKey(p) && !_notCopy.contains(p)) p,
    ]..sort();
    expect(missing, isEmpty,
        reason: 'add to _wording and build/reports/V3.19j_wording.md:\n'
            '${missing.join('\n')}');
    for (final MapEntry(key: w, value: source) in _wording.entries) {
      expect(
        _banned.any((b) => RegExp('\\b${RegExp.escape(b)}\\b').hasMatch(w.toLowerCase())),
        isFalse,
        reason: w,
      );
      expect(
        RegExp(r'Frames? 692:|[Cc]hange log entry|PROPOSED').hasMatch(source),
        isTrue,
        reason: 'every string names its source: $w',
      );
    }
    final report = File('build/reports/V3.19j_wording.md');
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

  group('(c) logs, analytics, crash reports and errors', () {
    test('Phase 19 added no log, analytics or crash-report call', () {
      final hits = <String>[
        for (final (file, line) in _addedLines())
          if (!line.trimLeft().startsWith('//') &&
              !line.trimLeft().startsWith('*') &&
              _logCall.hasMatch(line))
            '$file: ${line.trim()}',
      ];
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('no file Phase 19 added logs anything', () {
      final r = Process.runSync('git', [
        'diff', '--name-only', '--diff-filter=A', _base, _end, '--', 'lib',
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

    test('no exception added in Phase 19 carries a value in its message', () {
      final hits = <String>[
        for (final (file, line) in _addedLines())
          if (RegExp(r'(Exception|Error)\([^)]*\$').hasMatch(line) &&
              !line.trimLeft().startsWith('//'))
            '$file: ${line.trim()}',
      ];
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  });

  test('(d) every PROPOSED string sits in a file with a NO-FRAME comment', () {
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

/// Every new or changed user-facing string of Phase 19 (V3.19a to i), and
/// its source. Each is in build/reports/V3.19j_wording.md under "Ancy
/// confirms wording".
const _wording = <String, String>{
  '· Ran out on':
      "PROPOSED, NO-FRAME (the old folder page's words)",
  'Your papers are locked':
      'Frame 692:46619',
  'Unlock with your phone’s lock to see them.':
      'Frame 692:46619',
  'Not locked':
      'Frame 692:46691',
  'Set a screen lock first':
      'Frame 692:46691',
  'Your phone has no lock, so anyone holding it could open your papers.':
      'Frame 692:46691',
  'Set one in your phone’s settings, then come back.':
      'Frame 692:46691',
  'Open settings':
      'Frame 692:46691',
  '+ Add a folder':
      'Frame 692:46528',
  '1 folder':
      'Frame 692:46528',
  'Drag to reorder. A folder with papers asks where they go before it’s deleted.':
      'Frame 692:46528',
  'Delete this folder?':
      'PROPOSED 5, NO-FRAME (from Delete this category)',
  'Nothing in it.':
      'PROPOSED 5, NO-FRAME',
  'The last folder stays':
      'PROPOSED 5, NO-FRAME',
  'RAN OUT ON':
      'Frame 692:46763',
  'This policy has ended.':
      'Frame 692:46763',
  'Add the new one so Cove reminds you next year.':
      'Frame 692:46763',
  '’s phone is online.':
      'Frame 692:46763',
  'Earlier versions':
      'Frame 692:46904',
  'The new one goes on top. This one moves to Earlier versions.':
      'Frame 692:46904',
  'Renew it, then add the new policy here. The old one moves to Earlier versions.':
      'PROPOSED, NO-FRAME',
  'Its earlier version goes too.':
      'PROPOSED, NO-FRAME',
  'earlier versions go too.':
      'PROPOSED, NO-FRAME',
  '+ Add a page':
      'Frame 692:46463',
  'pages, in this order. Drag to change it.':
      'Frame 692:46463',
  'One page.':
      'PROPOSED, NO-FRAME',
  'Pages,':
      'PROPOSED, NO-FRAME',
  'Accounts & cards':
      'Change log entry 79',
  'Nothing leaves this account on its own. Pick it when you add a bill,':
      'Frame 692:45081',
  'an EMI or a SIP, and it shows up here.':
      'Frame 692:45081',
  'PASSBOOK':
      'Frame 692:44630',
  'A/c no.':
      'Frame 692:44630',
  'Salary account':
      'Frame 692:44630; the Salary/Savings rule is PROPOSED',
  'Savings account':
      'Frame 692:44630; the Salary/Savings rule is PROPOSED',
  'THIS CYCLE':
      'Frame 692:44630',
  'STATEMENT · PAY BY':
      'Frame 692:44630',
  ', pay by':
      'PROPOSED, NO-FRAME',
  '. This cycle':
      'PROPOSED, NO-FRAME',
  'How it felt':
      'Frame 692:43455',
  'Pause the voice note':
      'PROPOSED, NO-FRAME',
  'Pick a face first':
      "PROPOSED, NO-FRAME (the prototype's toast)",
  'Play the voice note':
      'PROPOSED, NO-FRAME',
  'Recording stopped':
      'PROPOSED, NO-FRAME',
  'Save mood':
      'Frame 692:43455',
  'Stop recording':
      'PROPOSED, NO-FRAME',
  'Tap stop when you’re done. Up to 60 seconds.':
      'Frame 692:43555 (60 seconds where the frame says 2 minutes)',
  'Tap × to take it off. The photo shows on the day, for both of':
      'Frame 692:46319',
  'Voice note saved. Play it, or tap × to record again.':
      'Frame 692:43684',
  'A face, a few words, three good things. It takes a minute.':
      'Frame 692:43034',
  'Delete today’s mood':
      'Change log entry 55',
  'Delete today’s mood?':
      'PROPOSED, NO-FRAME',
  'Double tap to share it with':
      'PROPOSED, NO-FRAME',
  'Mood deleted':
      'PROPOSED, NO-FRAME',
  'NOT ENOUGH YET':
      'Frame 692:46342',
  'One more check-in and Cove shows how your week feels.':
      'PROPOSED, NO-FRAME',
  'One photo a day. It stays on this phone.':
      'PROPOSED, NO-FRAME (V3.18i words)',
  'One photo a day. Only you two see it.':
      'Frame 692:46306',
  'Saved ·':
      'Frame 692:43242',
  'THIS WEEK, MOSTLY':
      'Frame 692:43034',
  'The line and your good things go too.':
      'PROPOSED, NO-FRAME',
  'The line, the voice note and your good things go too.':
      'PROPOSED, NO-FRAME',
  'can change this.':
      'PROPOSED, NO-FRAME',
  'checked in:':
      'Frame 692:43034',
  'more check-ins and Cove shows how your week feels.':
      'Frame 692:46342',
  'won’t see it anymore.':
      'PROPOSED, NO-FRAME',
  '· Insights start after':
      'Frame 692:46342',
  '· this week':
      'Frame 692:43034',
  '’s, read only':
      'PROPOSED, NO-FRAME',
  'Off, so':
      'Frame 692:43455, change log entry 48',
  'sees it once you save.':
      'Frame 692:43455, change log entry 48',
  'can see it now':
      'Change log entry 48 (prototype `ACT.mdSave`)',
  'Saved. Only you see it':
      'Change log entry 48 (prototype `ACT.mdSave`)',
  'Tap × to take it off.':
      'PROPOSED, NO-FRAME (V3.18i words)',
  'Tap × to take it off. The photo shows on the day, for both':
      'Frame 692:46319',
  '12 done · archived 15 Nov 2025':
      'Frame 692:46215',
  'Archived lists keep everything on them. Bring one back any time.':
      'Frame 692:46215',
  'Both of you see it and can add to it.':
      'Frames 692:46154, 692:46171',
  'Bring back':
      'Frame 692:46215',
  'Delete list, destructive':
      'PROPOSED, NO-FRAME',
  'Diwali 2025':
      'Frame 692:46241, change log entry 68',
  'HOW IT SHOWS':
      'Frame 692:46241, change log entry 68',
  'Its 1 open to-do goes':
      'Frame 692:46201',
  'Its to-dos go':
      'PROPOSED, NO-FRAME',
  'Nothing archived yet':
      'Frame 692:46241',
  'See your lists':
      'Frame 692:46241',
  'That list already exists':
      'PROPOSED, NO-FRAME (from Edit category)',
  'archived. Find it under Archived lists':
      'Change log entry 55 (prototype `ACT.dvArchive`)',
  'everything on it, and comes back any time.':
      'Frame 692:46241',
  'open to-dos go':
      'Frame 692:46201',
  'Add a card or an account':
      'Frame 692:46500',
  'Add your first paper':
      'Frame 692:46500',
  'Every day · 23-day streak':
      'Change log entry 68',
  "Every day · 6:35 PM · Ancy's":
      'Change log entry 68',
  'Nothing on the list yet':
      'Frame 692:46500',
  'Start with one small thing you want to do every day. Cove counts the streak.':
      'Change log entry 68',
  "The jobs that come round, like the recycling or the dogs' dinner. One owner each, so nothing falls through.":
      'Change log entry 68',
};

/// New literals that never reach the screen.
const _notCopy = <String>{
  'Ag 0', // V3.19a: the text a folder tab is measured with, never shown.
  'A folder with papers needs somewhere to move them.', // V3.19c: an ArgumentError.
  // V3.19k: the release label, a version number rather than wording for Ancy.
  '3.1.0-alpha.10',
  'Cove v3.1-alpha.10 (24) · Designed for Two',
};
