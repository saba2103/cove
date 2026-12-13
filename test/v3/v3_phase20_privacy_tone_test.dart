// V3.20j item 4: Phase 20 tone, wording and logs (base 662af4fd, the
// alpha.10 release; everything after it is Phase 20). Pinned in V3.21a:
// the diff runs from the base to 289bd87a (release 3.1.0-alpha.11, the end
// of Phase 20), so Phase 21 strings are read by the Phase 21 test.
// (a) No string added in Phase 20 says "overdue", "kept" (except the exact
//     allowed strings), "fixed costs", "went out", "came in", "The Nest",
//     "Nest", "laptop" or "cove.app/pair"; no phone-number field is added;
//     no new string calls the partner he, she, her or his.
// (b) Every new user-facing string is listed in
//     build/reports/V3.20j_wording.md under "Ancy confirms wording", each
//     with its source: a frame, a change-log entry, or PROPOSED.
// (c) Phase 20 adds no log, analytics or crash-report call and no
//     exception that carries a value; the app has no analytics or crash SDK.
// (d) Every PROPOSED string sits in a file that carries a NO-FRAME comment.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _base = '662af4fd'; // release 3.1.0-alpha.10
const _end = '289bd87a'; // release 3.1.0-alpha.11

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

/// The exact strings allowed to say "kept" (rule 1): the Mood insights
/// frame's own words, and V3.20i's "`<name>` kept it all" (the prompt's own
/// words, PROPOSED 1, allowed by exact file in the Phase 6 and Phase 8
/// tests; Saba decides).
const _keptAllowed = <String>{'Every habit kept.', r'$name kept it all'};

/// Words that name the partner by gender (rule: "your partner" or the name).
final _pronoun = RegExp(r'\b(he|she|her|his|him|hers)\b', caseSensitive: false);

/// A field that takes or shows a phone number (decision 2).
final _phoneField = RegExp(
  r'TextInputType\.phone|phone number|your number|with your number|'
  r'AutofillHints\.telephoneNumber',
  caseSensitive: false,
);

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
  test('(a) no string added in Phase 20 uses a banned word', () {
    final added = _addedLines();
    expect(added.length, greaterThan(1000), reason: 'the Phase 20 diff was read');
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

  test('(a) "kept" is allowed only as the exact strings', () {
    // V3.21g: the page now says "<name> said no."; this diff is pinned to
    // the alpha.11 release, so the Phase 20 line stays allowed here only.
    final src =
        File('lib/v3/more/profile/v3_delete_ask_pages.dart').readAsStringSync();
    expect(src, isNot(contains('kept it all')));
    final kept = [
      for (final (file, line) in _addedLines())
        for (final s in _literalsOnLine(line))
          if (RegExp(r'\bkept\b').hasMatch(s.toLowerCase())) '$file|$s',
    ];
    expect(kept, [
      'lib/v3/more/profile/v3_delete_ask_pages.dart|\$name kept it all',
    ]);
  });

  test('(a) Phase 20 adds no phone-number field', () {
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

  test('(b) every new user-facing string is listed in V3.20j_wording.md', () {
    final base = _baseLib();
    final pieces = {
      for (final p in _newPieces())
        if (!base.contains(p)) p,
    };
    expect(pieces, isNotEmpty, reason: 'the Phase 20 strings were read');
    final missing = [
      for (final p in pieces)
        if (!_wording.containsKey(p) && !_notCopy.contains(p)) p,
    ]..sort();
    expect(missing, isEmpty,
        reason: 'add to _wording and build/reports/V3.20j_wording.md:\n'
            '${missing.join('\n')}');
    for (final MapEntry(key: w, value: source) in _wording.entries) {
      expect(
        _banned.any((b) => RegExp('\\b${RegExp.escape(b)}\\b').hasMatch(w.toLowerCase())) &&
            !_keptAllowed.any((k) => k.contains(w)),
        isFalse,
        reason: w,
      );
      expect(_pronoun.hasMatch(w), isFalse, reason: w);
      expect(
        RegExp(r'Frames? 692:|[Cc]hange log entr|PROPOSED').hasMatch(source),
        isTrue,
        reason: 'every string names its source: $w',
      );
    }
    final report = File('build/reports/V3.20j_wording.md');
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
    test('Phase 20 added no log, analytics or crash-report call', () {
      final hits = <String>[
        for (final (file, line) in _addedLines())
          if (!line.trimLeft().startsWith('//') &&
              !line.trimLeft().startsWith('*') &&
              _logCall.hasMatch(line))
            '$file: ${line.trim()}',
      ];
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('no file Phase 20 added logs anything', () {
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

    test('no exception added in Phase 20 carries a value in its message', () {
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
      // V3.21g replaced these two (Saba, 13 Dec 2026).
      if (const {'kept it all', 'Too many tries. Try again in a minute.'}
          .contains(w)) {
        continue;
      }
      final files = _filesWith(w);
      expect(files, isNotEmpty, reason: 'still in lib: $w');
      if (!files.any((f) => File(f).readAsStringSync().contains('NO-FRAME'))) {
        bare.add('$w (${files.join(', ')})');
      }
    }
    expect(bare, isEmpty, reason: bare.join('\n'));
  });
}

/// Every new or changed user-facing string of Phase 20 (V3.20a to i), and
/// its source. Each is in build/reports/V3.20j_wording.md under "Ancy
/// confirms wording".
const _wording = <String, String>{
  'About you':
      'Frame 692:47831, change log entry 05',
  'Your partner sees your name and photo.':
      'Frame 692:47831, change log entry 13',
  'Or Cove shows your initial,':
      'Frame 692:47831, change log entry 05',
  'YOUR NAME':
      'Frame 692:47831',
  'Change photo':
      'Frame 692:13442, change log entry 37 (About you: NO-FRAME reuse, V3.20a)',
  'YOUR PARTNER':
      'Frame 692:47890, change log entry 13',
  'Cove works best with both of you. Two ways in.':
      'Frame 692:47890, change log entry 11',
  'Your partner scans the QR, or types the 6 digits on their phone.':
      'Frame 692:47890, change log entry 50',
  'A new code every 10 seconds.':
      'Frame 692:47890, change log entries 42, 58',
  'Your partner taps it and joins from anywhere. Works once, for 7 days.':
      'Frame 692:47890, change log entry 60',
  'Copy the link':
      'Frame 692:47890, change log entry 13 (prototype wave4.js)',
  'Link copied':
      'Change log entry 11 (prototype wave4.js toast)',
  'The link was opened. When your partner asks to join, the two words show here.':
      'PROPOSED, NO-FRAME (V3.10h words, name taken out, V3.20b)',
  'New code in':
      "PROPOSED 3, NO-FRAME (the prompt's words, V3.20c)",
  'Check these two words match on both phones.':
      'Change log entry 56',
  'is joining':
      'Change log entry 56',
  'If they don’t match, tap Not them. Nobody joins.':
      'Change log entry 56 (prototype wave9.js batch 6)',
  'JOIN YOUR PARTNER':
      'Frame 692:47939, change log entry 42 (prototype wave7.js §9)',
  'Type the code':
      'Frames 692:47939, 692:47462, change log entry 42',
  'It’s on your partner’s phone, under the QR. It changes every 10 seconds.':
      'Frame 692:47939, change log entry 42 (prototype wave7.js §9)',
  'Too many tries. Try again in a minute.':
      'PROPOSED 3, NO-FRAME (V3.20c)',
  'Join once you’re back online. Your invite link works for 7 days.':
      'PROPOSED 9, NO-FRAME (frame 692:47462 says "Your code stays the same for 7 days")',
  'Type the code instead. It’s under the QR on your partner’s phone.':
      'PROPOSED 9, NO-FRAME (frame 692:47462 names the inviter)',
  'Mood is shared unless':
      'PROPOSED 9, NO-FRAME (frame says Mood stays private until shared; V3.20d)',
  'On Cove, both of you':
      'Frame 692:47575, change log entry 13',
  'On Cove':
      'Change log entry 41',
  'On Cove with':
      'Frame 692:13188, change log entry 41',
  'Notifications, devices, backup, about':
      'Frame 692:13188, change log entry 56',
  'Removes the key and access to this Cove on this phone':
      'PROPOSED, NO-FRAME (V3.20e, change 41 takes out the home name)',
  'Your profile, privacy, reminders':
      'PROPOSED (V3.20e prompt words; with a partner, change log entry 41)',
  'sees your name and photo.':
      'Frame 692:13442, change log entry 37',
  'BIRTHDAY':
      'Frame 692:13442, change log entry 37',
  'Birthday.':
      'Frame 692:13442, change log entry 37',
  'Add your birthday':
      'PROPOSED, NO-FRAME (V3.20e)',
  'a week before your birthday.':
      'Frame 692:13442, change log entry 37',
  'Five areas, on or off':
      'Frame 692:47062, change log entry 56',
  "Your partner's phone, or another of yours":
      'Change log entry 58',
  'What changed, and who changed it':
      'Frame 692:47062, change log entry 56',
  'Google Drive · backed up':
      'Frame 692:47062, change log entry 56',
  'Google Drive · not backed up yet':
      'PROPOSED, NO-FRAME (V3.20f)',
  'Only the two of you see this. It keeps 90 days.':
      'Frame 692:47105, change log entry 56',
  'paired a new phone':
      'Change log entry 58',
  'joined Cove':
      'PROPOSED, NO-FRAME (V3.20f; was "joined the Home")',
  'Evening mood':
      'Frame 692:47195, change log entry 56',
  'a gentle nudge':
      'Frame 692:47195, change log entry 56 (prototype wave9.js)',
  'Two days before':
      'Frame 692:47195, change log entry 56',
  'One hour before':
      'Frame 692:47195, change log entry 56',
  'Quiet till':
      'Frame 692:47195, change log entry 56 ("Till"), beside the existing "Quiet from"',
  'Nothing buzzes in quiet hours, except a bill due that day.':
      'Frame 692:47195, change log entry 56',
  'Five areas':
      'Frame 692:47252, change log entry 56',
  'Spends, bills, budgets':
      'Frame 692:47252, change log entry 56',
  'New plans, moves, clashes':
      'Frame 692:47252, change log entry 56',
  'Your jobs for the day':
      'Frame 692:47252, change log entry 56',
  'Streaks and rest days':
      'Frame 692:47252, change log entry 56',
  'Papers about to run out':
      'Frame 692:47252, change log entry 56',
  'BACKED UP':
      'Frame 692:47298, change log entry 56',
  'Only Cove can read it.':
      'Frame 692:47298, change log entry 56',
  'Google Drive is not connected yet.':
      'PROPOSED, NO-FRAME (V3.20f)',
  'Back up every night':
      'Frame 692:47298, change log entry 56',
  'While your phone charges':
      'Frame 692:47298, change log entry 56',
  "Restoring replaces what's on this phone with the backup.":
      'Frame 692:47298, change log entry 56 (prototype wave9.js)',
  'Terms':
      'Frame 692:47332, change log entry 56',
  'Privacy policy':
      'Frame 692:47332, change log entry 56',
  'The old Cove stays here for the first weeks after the update.':
      'Frame 692:47332, change log entry 56 (prototype wave9.js)',
  'Terms and privacy policy':
      'PROPOSED, NO-FRAME (V3.20f; no terms text exists)',
  'What goes in?':
      'Frame 692:47382, change log entry 56',
  'Papers export as a ZIP with their files.':
      'Frame 692:47382, change log entry 56 (prototype wave9.js)',
  '1 Jan':
      'PROPOSED, NO-FRAME (V3.20f Dates picker)',
  'Your file is ready':
      'Frame 692:47418, change log entry 56',
  'Couldn’t make the file':
      'Frame 692:47434, change log entry 56',
  'Something went wrong on our side. Nothing was shared.':
      'Frame 692:47434, change log entry 56',
  'Nothing in these dates':
      'Frame 692:47448, change log entry 56',
  'Pick wider dates, or other things to put in.':
      'Frame 692:47448, change log entry 56',
  'Change dates':
      'Frame 692:47448, change log entry 56',
  'Your spends':
      'Frame 692:47146, change log entry 56',
  'Your savings':
      'Frame 692:47146, change log entry 56',
  'Your habits':
      'Frame 692:47146, change log entry 56',
  'Every spend you add':
      'Frame 692:47146, change log entry 56',
  'What you put in and what it’s worth':
      'Frame 692:47146, change log entry 56',
  'Each day has a Just me switch':
      'Frame 692:47146, change log entries 48, 56',
  'Streaks and today’s ticks':
      'Frame 692:47146, change log entry 56',
  'has the same switches for':
      'Frame 692:47146, change log entry 56',
  '’s things.':
      'Frame 692:47146, change log entry 56',
  'New spends stay on this phone. Together totals leave them out.':
      'PROPOSED 4/5, NO-FRAME (V3.20g)',
  'New savings stay on this phone. Together totals leave them out.':
      'PROPOSED 4/5, NO-FRAME (V3.20g)',
  'Some of what you add stays on this phone.':
      'PROPOSED, NO-FRAME (V3.20g)',
  'New days start shared. Each day has a Just me switch.':
      'PROPOSED 6, NO-FRAME (V3.20h)',
  'New days start as Just me.':
      'PROPOSED 6, NO-FRAME (V3.20h)',
  'Habits for both of you keep syncing.':
      'PROPOSED, NO-FRAME (V3.20h)',
  'isn’t sharing':
      'PROPOSED 4, NO-FRAME (V3.20h)',
  '. Together leaves them out.':
      'PROPOSED 4, NO-FRAME (V3.20h)',
  'For both of you, on both phones.':
      'Frame 692:13524, change log entry 49; the line with a partner is PROPOSED 1',
  'has to say yes first.':
      'PROPOSED 1, NO-FRAME (V3.20i)',
  'This can’t be undone.':
      'Frame 692:13524, change log entry 49',
  'Nothing is deleted until':
      'PROPOSED 1, NO-FRAME (V3.20i)',
  'says yes on their phone.':
      'PROPOSED 1, NO-FRAME (V3.20i)',
  '’s phone may need the latest Cove.':
      'PROPOSED 1, NO-FRAME (V3.20i)',
  'Delete only on this phone':
      'PROPOSED 1, NO-FRAME (V3.20i)',
  'Delete only on this phone?':
      'PROPOSED 1, NO-FRAME (V3.20i)',
  'kept it all':
      'PROPOSED 1, NO-FRAME (V3.20i; uses the banned "kept", allowed only as this exact string; Saba decides)',
  'Nothing was deleted.':
      'PROPOSED 1, NO-FRAME (V3.20i)',
  'asked to delete everything for both of you.':
      'PROPOSED 1, NO-FRAME (V3.20i)',
  'Couldn’t reach Cove. Try again.':
      'PROPOSED, NO-FRAME (V3.20i)',
  'said yes. Everything is deleted, on both phones.':
      'PROPOSED, NO-FRAME (V3.20i done page)',
  'asked to delete everything.':
      'PROPOSED 7, NO-FRAME (V3.20i)',
};

/// New literals that never reach the screen.
const _notCopy = <String>{
  // V3.20k: the release label, a version number rather than wording for Ancy.
  '3.1.0-alpha.11',
  'Cove v3.1-alpha.11 (25) · Designed for Two',
};
