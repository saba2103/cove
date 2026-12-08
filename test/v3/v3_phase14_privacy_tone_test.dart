// V3.14j item 4: Phase 14 tone and privacy (base 810705e7, the alpha.4
// release; everything after it is Phase 14).
// (a) No string added in Phase 14 says "overdue", "kept" (except the exact
//     allowed "Every habit kept."), "fixed costs", "went out", "came in" or
//     "The Nest".
// (b) Every new user-facing string (one that was nowhere in lib at the base)
//     is from a frame, the change log or the prototype, or is flagged
//     PROPOSED / NO-FRAME (build/reports/V3.14j_wording.md, "Ancy confirms
//     wording"); the test fails on a new string not listed.
// (c) No name, amount, mood, paper, routine or photo reaches a log,
//     analytics event or crash report from anything new: Phase 14 adds no
//     log call, and its new files log nothing.
//
// The diff runs to the working tree; the next phase pins an end commit.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _base = '810705e7';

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

/// Every fixed piece of a user-facing string added in Phase 14.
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

/// The files Phase 14 added.
List<String> _newFiles() {
  final r = Process.runSync('git', [
    'diff',
    '--name-only',
    '--diff-filter=A',
    _base,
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
  test('(a) no string added in Phase 14 uses a banned word', () {
    final added = _addedLines();
    expect(
      added.length,
      greaterThan(1000),
      reason: 'the Phase 14 diff was read',
    );
    final hits = <String>[
      for (final (file, line) in added)
        for (final s in _literalsOnLine(line))
          for (final w in _banned)
            if (RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(s.toLowerCase()) &&
                s != r'$levelWords Every habit kept.' &&
                // V3.15b: the Habits Together cards (692:41137).
                !(file == 'lib/v3/time/habits/v3_habits_page.dart' &&
                    s == 'every habit kept'))
              '$file "$w" in "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(b) every new user-facing string is listed in V3.14j_wording.md', () {
    final base = _baseLib();
    final pieces = {
      for (final p in _newPieces())
        if (!base.contains(p)) p,
    };
    expect(
      pieces.length,
      greaterThan(60),
      reason: 'the Phase 14 strings were read',
    );
    final missing = [
      for (final p in pieces)
        if (!_wording.contains(p)) p,
    ]..sort();
    expect(
      missing,
      isEmpty,
      reason:
          'add to _wording and build/reports/V3.14j_wording.md:\n'
          '${missing.join('\n')}',
    );
    final report = File('build/reports/V3.14j_wording.md');
    if (report.existsSync()) {
      final text = report.readAsStringSync();
      final notInReport = [
        for (final w in _wording)
          if (!text.contains(w)) w,
      ];
      expect(notInReport, isEmpty, reason: notInReport.join('\n'));
    }
  });

  test('(c) Phase 14 added no log call', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (!line.trimLeft().startsWith('//') &&
            !line.trimLeft().startsWith('*') &&
            _logCall.hasMatch(line))
          '$file: ${line.trim()}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(c) the files Phase 14 added log nothing', () {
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

/// Every new Phase 14 string piece, as listed (with its source) in
/// build/reports/V3.14j_wording.md.
const _wording = <String>{
  // V3.15f (Phase 15): Accounts' hero from the change log (entry 79); Mood
  // in the partner's view from the prototype (wave7.js, `mdHome`, NO-FRAME).
  'KEEP FOR AUTO-DEBITS',
  'hasn’t checked in yet.',
  'It shows here once',
  'saves it.',
  // V3.15d (Phase 15): Money's spends line in a person's view, from the
  // change log (entry 16) and the prototype (wave6.js, the Money override).
  ', the ₹',
  'budget is shared',
  // V3.15c (Phase 15): who pays as tiles, from the change log (entry 15),
  // the prototype (wave6.js) and the V3.15c report (the NO-FRAME line).
  '. You see it too.',
  'Half each, the same for both of you.',
  'It’s on',
  'It’s on you.',
  'Saved with',
  'Saving makes it half each.',
  'Who pays,',
  'Who pays, Both',
  'Who pays, You',
  // V3.15g (Phase 15): Who pays the EMIs, change log entry 29.
  'Who pays the EMIs, a month',
  // V3.15h (Phase 15): who put in what, change log entry 24 (missed by the
  // V3.15h commit; added in V3.15i).
  'All yours.',
  'Cove counts each of you separately from today.',
  'Half each',
  'Set amounts',
  'Type yours.',
  'What you put in',
  'Yours can’t exceed ₹',
  '’s half',
  '’s is the rest.',
  '’s. You see it too.',
  r'\u0000', // a map key in saving_who_put_in.dart, not copy
  // V3.15i (Phase 15): the Who spent pick, change log entry 43 (692:16118).
  '% of your spends',
  '’s spends',
  '’s spends below.',
  'Showing both.',
  'Showing your spends below. Tap the card again for both.',
  'Tap the card again for both.',
  'below. Tap the card again for both.',
  'sees it too.',
  // V3.15b (Phase 15): the view switch on Routines and Habits, from the
  // prototype (wave7.js §4) and frames 692:38905, 692:40878, 692:41137.
  ', with the shared ones',
  'Both of you ·',
  'above for the month and',
  'each streak.',
  'you do together.',
  '· read only',
  // From the change log (entries 27, 34, 44, 47, 49, 52, 57, 59, 61, 63, 67)
  // or the prototype (docs/cove-v2-handoff/03-prototype/src).
  ', as it falls',
  ', in your day',
  ', is at the same time.',
  ', on both phones',
  'Add an account',
  'Any amount',
  'Archive list',
  'Autopay. Cove marks it paid that day.',
  'Back on',
  'Both, half each',
  'By hand',
  'Cancel this plan?',
  'Cancel this subscription',
  'Cancel this subscription?',
  'Card added',
  'Changes count from the next EMI.',
  'Changes count from the next instalment.',
  'Changes count from the next one.',
  'Changes count from today. Past months stay.',
  'Changes this one saving only.',
  'Choose from your phone',
  'Clashes with',
  'Close goal',
  'Cove stays quiet. Add one any time.',
  'Cove stops counting it from next month. Cancel it with',
  'Delete this category',
  'Delete this category?',
  'Delete this list?',
  'Edit category',
  'Edit paper',
  'Either of you can change it with Edit.',
  'Every spend, bill, plan and paper',
  'For spends and bills, for both of you.',
  'Go back to the old Cove?',
  'Grey is something already on that day.',
  'Groceries, Diwali, Goa trip',
  'Half each of what you put in.',
  'How long it takes',
  'Index, the top 50',
  'It leaves both calendars, and',
  'It moves to Stopped habits, and you can start it again.',
  'Its spends move with it.',
  'Keep going',
  'Keep it all',
  'Keep it separate',
  'Last day of the month',
  'Later today',
  'Leave it empty for no budget.',
  'Leave this Cove',
  'Leave this Cove?',
  'Liquid, for the short term',
  'Missed · due',
  'New saving kind',
  'No line this day.',
  'No reminders from next month. Payments already made stay in',
  'Nobody gets reminded anymore. Its history stays.',
  'None added.',
  'Not used in',
  'Nothing leaves it in Cove anymore. Its page stays, read only,',
  'Nothing saved for this day.',
  'Only the name. Cove never connects to your fund house.',
  'Only you see this day.',
  'Or slide',
  'Paid by hand, then ticked.',
  'Pick a day and time',
  'Pick a time',
  'Put in and worth go up by what you bring in',
  'Put in what suits you. Cove won’t nudge.',
  'Rings at',
  'Short months use their last day for 29, 30 and 31.',
  'Small cap, rides higher and lower',
  'Statement on',
  'Stay',
  'Stays in it',
  'Stop habit',
  'Stop routine',
  'Stop sharing with',
  'Stop the',
  'Stop the monthly put-in?',
  'Stop tracking this account?',
  'Swap the file, or change the details.',
  'Swipe a category left to edit or delete it.',
  'The day in a line',
  'The evening before',
  'The file goes too, for both of you. You can’t undo this.',
  'The goal date moves out. Start it again any time.',
  'The streak waits. Rest days aren’t used.',
  'This weekend',
  'Tomorrow, same time',
  'Two weeks on',
  'What you typed goes. Nothing is saved.',
  'What you’ve saved so far stays.',
  'What’s the list for?',
  'Which fund',
  'Who earns it',
  'You already have',
  'You already have plans at',
  'You pay all of it',
  'You stop sharing.',
  'Your Cove stays on',
  'Your changes',
  'Your data stays. You can come back to this one any time.',
  'Your new plan,',
  'can’t change it.',
  'every month on the',
  'for spends and bills',
  'gets told once you pick.',
  'gets told.',
  'now, put in',
  'of next month',
  'row, with its own name',
  'sees the change right away.',
  'under Stopped.',
  'uses it.',
  '· budget ₹',
  '· new',
  // From product/PROMPTS-V3-PHASE14.md (PROPOSED 2 and 3, V3.14f).
  'Delete this routine', 'Edit plan', 'Sign back in with Google.',
  // NO-FRAME / PROPOSED, flagged in the V3.14a to V3.14i reports.
  'ADD A PHOTO',
  'COVERS',
  'Delete this subscription',
  'Edit today',
  'Edit to-do',
  'INSURER',
  'Monthly budget in rupees',
  'NEW SAVING KIND',
  'New fund name',
  'POLICY NUMBER',
  'Rings on',
  'This bill is gone.',
  'This goal is gone.',
  'This income is gone.',
  'This saving is gone.',
  'every year on',
  'nifty 50',
  'pays all of it',
  'small cap',
  '’s phone. Sign back in with Google.',
  // V3.14k (the release: version label, no new words).
  '3.1.0-alpha.5', 'Cove v3.1-alpha.5 (19) · Designed for Two',
};
