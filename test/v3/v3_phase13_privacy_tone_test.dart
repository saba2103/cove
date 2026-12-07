// V3.13h item 3: Phase 13 tone and privacy (base 98d58160, release
// 3.1.0-alpha.3; everything after it is Phase 13).
// (a) No string added in Phase 13 says "overdue", "kept" (except the exact
//     allowed "Every habit kept."), "fixed costs", "went out", "came in" or
//     "The Nest".
// (b) Every new user-facing string is from a frame, the change log or the
//     prototype, or is flagged PROPOSED (build/reports/V3.13h_wording.md,
//     "Ancy confirms wording"); the test fails on a new string not listed.
// (c) No name, amount, mood, paper, routine or photo reaches a log,
//     analytics event or crash report from anything new: Phase 13's only log
//     lines are the four V3.13g rewrites (no personal data), the new files log
//     nothing, and the partner-name line of V3.13g stays fixed.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'v3_13g_log_lines.dart';

const _base = '98d58160';

// V3.14a: Phase 13 ends at the alpha.4 release; Phase 14 checks its own
// strings.
const _end = '810705e7';

const _banned = <String>['overdue', 'kept', 'fixed costs', 'went out', 'came in', 'the nest'];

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
    'diff', '--unified=0', '--no-color', _base, _end, '--', 'lib', 'supabase', ':(exclude)*.g.dart',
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

/// Every fixed piece of a user-facing string added in Phase 13.
Set<String> _newPieces() {
  final pieces = <String>{};
  for (final (file, line) in _addedLines()) {
    if (!file.startsWith('lib/v3/') && !file.startsWith('lib/features/')) continue;
    if (file.contains('v3_tokens.dart')) continue;
    if (line.trimLeft().startsWith('import ')) continue;
    for (final s in _literalsOnLine(line)) {
      for (final piece in s.split(RegExp(r'\$\{[^}]*\}|\$\w+'))) {
        final p = piece.trim();
        if (RegExp(r'^[EMdyhHmas ,•:]+$').hasMatch(p)) continue; // DateFormat
        if (RegExp(r'^[a-z0-9_./]+$').hasMatch(p)) continue; // keys, asset names
        if (p.length < 4 || !RegExp('[A-Za-z]').hasMatch(p)) continue;
        if (RegExp(r'[\$\{\}]').hasMatch(p)) continue;
        if (p.contains('?') && !p.endsWith('?')) continue; // code, not copy
        pieces.add(p);
      }
    }
  }
  return pieces;
}

void main() {
  test('(a) no string added in Phase 13 uses a banned word', () {
    final added = _addedLines();
    expect(added.length, greaterThan(1000), reason: 'the Phase 13 diff was read');
    final hits = <String>[
      for (final (file, line) in added)
        for (final s in _literalsOnLine(line))
          for (final w in _banned)
            if (RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(s.toLowerCase()) && s != r'$levelWords Every habit kept.')
              '$file "$w" in "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(a) "Others" is gone from the Money split; the category "Others" stays', () {
    expect(File('lib/v3/money/money_maths.dart').readAsStringSync(), isNot(contains("others('Others')")));
    expect(File('lib/v3/money/v3_money_page.dart').readAsStringSync(), isNot(contains("'OTHER'")));
  });

  test('(b) every new user-facing string is listed in V3.13h_wording.md', () {
    final pieces = _newPieces();
    expect(pieces.length, greaterThan(40), reason: 'the Phase 13 strings were read');
    final missing = [
      for (final p in pieces)
        if (!_wording.contains(p)) p,
    ]..sort();
    expect(missing, isEmpty, reason: 'add to _wording and build/reports/V3.13h_wording.md:\n${missing.join('\n')}');
    // The report lists every entry.
    final report = File('build/reports/V3.13h_wording.md');
    if (report.existsSync()) {
      final text = report.readAsStringSync();
      final notInReport = [for (final w in _wording) if (!text.contains(w)) w];
      expect(notInReport, isEmpty, reason: notInReport.join('\n'));
    }
  });

  test('(c) Phase 13 added no log call except the four V3.13g rewrites', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (!line.trimLeft().startsWith('//') && !line.trimLeft().startsWith('*') && _logCall.hasMatch(line))
          '$file: ${line.trim()}',
    ]..removeWhere(kV3_13gRewrittenLogLines.contains);
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(c) the new and changed Phase 13 files log nothing', () {
    for (final p in [
      'lib/v3/widgets/v3_page_header.dart',
      'lib/v3/widgets/v3_back_button.dart',
      'lib/v3/widgets/v3_dropdown_menu.dart',
      'lib/v3/widgets/v3_delete_link.dart',
      'lib/v3/spends/v3_month_menu.dart',
      'lib/v3/add/v3_spend_when_picker_sheet.dart',
      'lib/v3/charts/v3_split_bars.dart',
      'lib/v3/home/widgets/bills_widget.dart',
      'lib/v3/home/widgets/habit_widget.dart',
      'lib/v3/home/widgets/goal_widget.dart',
      'lib/v3/home/widgets/big_days_widget.dart',
      'lib/v3/time/sheets/v3_plan_sheet.dart',
      'lib/v3/spends/v3_spend_sheet.dart', // V3.14c: was v3_spend_detail_page.dart
    ]) {
      expect(_logCalls(File(p).readAsStringSync()).toList(), isEmpty, reason: p);
    }
  });

  test('(c) the partner-name log line of V3.13g stays fixed', () {
    final src = File('lib/features/profile/partner_profile_controller.dart').readAsStringSync();
    for (final call in _logCalls(src)) {
      expect(call, isNot(matches(RegExp(r'\$\{?(name|displayName|partnerName|userId|avatar|photo)', caseSensitive: false))),
          reason: call);
    }
    expect(src, contains('Partner profile updated: cleared a stale cache.'));
  });

  test('(c) no analytics or crash-report SDK', () {
    final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
    for (final sdk in ['firebase_analytics', 'firebase_crashlytics', 'sentry', 'mixpanel', 'amplitude', 'posthog', 'bugsnag', 'datadog']) {
      expect(pubspec.contains(sdk), isFalse, reason: sdk);
    }
  });
}

/// Every new Phase 13 string piece, as listed (with its source) in
/// build/reports/V3.13h_wording.md.
const _wording = <String>{
  // V3.13a (change 26; Figma 692:13703).
  'Spends', 'SPENDS',
  // V3.13b (change 28; Figma 692:18699).
  'Which day?', 'Today', 'Yesterday', 'Done',
  // V3.13c (existing titles and sub-lines moved into V3PageHeader).
  'Back', 'Accounts and cards', 'Add a habit', 'Add a paper', 'Add a routine', 'Add a to-do', 'All loans',
  'Archived', 'Bills', 'Close early', 'Documents', 'Habits', 'Jobs at home. One owner each, from noticing to done.',
  'Last 7 days', 'Last 7 days · with', 'Mood', 'Mood insights', 'One miss is fine',
  'Only what Cove needs. Never your bank login.', 'Routines', 'To-do',
  'Tick what you could pay off. Cove shows what it frees up.', 'Your partner',
  // V3.13d (change 45; Figma 692:18379; screen reader words from the prompt;
  // the close labels are PROPOSED).
  'PICK A MONTH', 'Pick a month', 'Past months open their report.', 'Month,', ', menu',
  'Close month menu', 'Close menu',
  // V3.13e (change 70; existing titles in caps; Habits and Goals NO-FRAME).
  'Next plan', 'Big days', 'Savings', 'Goals',
  // V3.13f (change 46; Figma Delete links; primary icon names).
  'Delete this SIP', 'Delete this account', 'Delete this card', 'Delete this goal', 'Delete this saving',
  'Delete this spend', 'Loan',
  // V3.13g (Figma 692:42161; log lines, never on screen).
  'Waiting for', 'It goes on both calendars once', 'says yes.', 'your partner',
  '[PartnerProfile] Error fetching partner from Supabase home_members:',
  '[PartnerProfile] Partner profile updated: cleared a stale cache.',
  '[UserProfile] Error fetching cloud user:',
  '[UserProfile] Error updating user attributes in Supabase:',
  // V3.13i (the release: version label, no new words).
  '3.1.0-alpha.4', 'Cove v3.1-alpha.4 (18) · Designed for Two',
};
