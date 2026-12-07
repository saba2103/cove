// V3.12l item 3: Phase 12 tone and privacy.
// (a) No string added in Phase 12 says "overdue", "kept" (except the exact
//     allowed "Every habit kept."), "fixed costs", "went out", "came in" or
//     "The Nest"; the names row never says "infinity".
// (b) Every new user-facing string is from a frame, the change log or the
//     prototype, or is flagged PROPOSED (build/reports/V3.12l_wording.md).
// (c) No name, amount, mood, paper, routine or photo reaches a log,
//     analytics event or crash report from a new widget or from the launch:
//     Phase 12 added no log call, the new files log nothing, and there is no
//     analytics or crash SDK.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'v3_13g_log_lines.dart';

/// Release 3.0.0; everything after it is Phase 12.
const _phase12Base = '1df0810d';

// V3.14a: Phases 12 and 13 end at the alpha.4 release; later phases check
// their own strings.
const _phase12End = '810705e7';

const _banned = <String>['overdue', 'kept', 'fixed costs', 'went out', 'came in', 'the nest'];

/// The one allowed string with a banned word (V3.8l, Saba decides).
const _allowed = <String>{'lib/v3/more/mood/mood_insights.dart|\$levelWords Every habit kept.'};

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

/// Added lines (file, text) in lib and supabase since Phase 12 began.
List<(String, String)> _addedLines() {
  final r = Process.runSync('git', [
    'diff',
    '--unified=0',
    '--no-color',
    _phase12Base,
    _phase12End,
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
  test('(a) no string added in Phase 12 uses a banned word', () {
    final added = _addedLines();
    expect(added.length, greaterThan(3000), reason: 'the Phase 12 diff was read');
    final hits = <String>[
      for (final (file, line) in added)
        for (final s in _literalsOnLine(line))
          if (!_allowed.contains('$file|$s'))
            for (final w in _bannedIn(s)) '$file "$w" in "$s"',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(a) the names row says "and", never "infinity" or the sign', () {
    final added = _addedLines();
    final hits = <String>[
      for (final (file, line) in added)
        for (final s in _literalsOnLine(line))
          if (s.toLowerCase().contains('infinity') || s.contains('\u221e') || s.contains('∞')) '$file: $s',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
    final data = File('lib/v3/home/v3_home_data.dart').readAsStringSync();
    expect(data, contains(r"'${viewer.name} and ${partner!.name}'"));
  });

  test('(b) every new user-facing string is listed in the wording report', () {
    // The list Ancy confirms. Each entry is a fixed piece of a string added in
    // Phase 12; the test fails when a new one appears without being listed.
    final added = _addedLines();
    final fixedPieces = <String>{};
    for (final (file, line) in added) {
      if (!file.startsWith('lib/v3/') && !file.startsWith('lib/features/')) continue;
      if (file.contains('cove_logo.dart') || file.contains('v3_tokens.dart')) continue;
      // V3.12n: a profile-build log line, never on screen.
      if (file.contains('v3_launch_frame_log.dart')) continue;
      for (final s in _literalsOnLine(line)) {
        for (final piece in s.split(RegExp(r'\$\{[^}]*\}|\$\w+'))) {
          final p = piece.trim();
          // V3.13b: a DateFormat pattern ('EEE d MMM') is not wording.
          final isDatePattern = RegExp(r'^[EMdyhHmas ,•:]+$').hasMatch(p);
          if (!isDatePattern && p.length >= 6 && p.contains(' ') && RegExp('[A-Za-z]').hasMatch(p) && !RegExp(r'[\$\{\}?]').hasMatch(p)) {
            fixedPieces.add(p);
          }
        }
      }
    }
    expect(fixedPieces.length, greaterThan(80), reason: 'the Phase 12 strings were read');
    final listed = <String>{for (final p in _wordingListed) p};
    final missing = [
      for (final p in fixedPieces)
        if (!listed.any((l) => l.contains(p) || p.contains(l))) p,
    ];
    expect(missing, isEmpty, reason: 'add these to _wordingListed and V3.12l_wording.md:\n${missing.join('\n')}');
  });

  test('(c) Phase 12 added no log call in lib or supabase', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (!line.trimLeft().startsWith('//') && !line.trimLeft().startsWith('*') && _logCall.hasMatch(line))
          '$file: ${line.trim()}',
    ]
      ..remove('lib/v3/launch/v3_launch_frame_log.dart: debugPrint(line(++_frame, t));')
      ..removeWhere(kV3_13gRewrittenLogLines.contains); // V3.12n: launch frame times, profile builds only, no user data.
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(c) the new widgets, the stack, the launch, the logo, Welcome and day one log nothing', () {
    for (final p in [
      'lib/v3/home/widgets/mood_widget.dart',
      'lib/v3/home/widgets/documents_widget.dart',
      'lib/v3/home/widgets/routines_widget.dart',
      'lib/v3/home/widgets/free_together_widget.dart',
      'lib/v3/home/widgets/home_small_widget.dart',
      'lib/v3/home/widgets/missed_stack.dart',
      'lib/v3/home/widgets/spent_widget.dart',
      'lib/v3/home/widgets/photo_carousel.dart',
      'lib/v3/home/v3_home_more_widgets_data.dart',
      'lib/v3/home/v3_home_time_widgets_data.dart',
      'lib/v3/home/v3_home_missed_stack_data.dart',
      'lib/v3/launch/v3_launch.dart',
      'lib/v3/launch/v3_launch_handoff.dart',
      'lib/v3/brand/cove_logo.dart',
      'lib/v3/joining/v3_welcome_wheel.dart',
      'lib/v3/joining/v3_welcome_screen.dart',
      'lib/v3/widgets/v3_day_one.dart',
      'lib/v3/home/widgets/home_day_one_body.dart',
    ]) {
      expect(_logCalls(File(p).readAsStringSync()).toList(), isEmpty, reason: p);
    }
  });

  test('(c) no log call in lib names a mood, paper, routine, photo, amount or person', () {
    final interp = RegExp(r'\$\{([^}]*)\}|\$(\w+)');
    final sensitive = RegExp(
      r'photo|image|bytes|mood|feeling|level|paper|document|routine|title|name|'
      r'amount|spent|budget|salary|income|paid|payload|path|file|partner|owner',
      caseSensitive: false,
    );
    final leaks = <String>[];
    for (final f in _dartFiles('lib')) {
      for (final call in _logCalls(f.readAsStringSync())) {
        for (final e in interp.allMatches(call)) {
          final expr = (e.group(1) ?? e.group(2))!;
          const known = {'payload.homeId', 'payload.module', 'payload.eventId', 'channelName', 'tableName'};
          if (known.contains(expr)) continue;
          // An enum's name (`reason.name`, `module.name`) is not a person's.
          if (expr.endsWith('.name')) continue;
          // V3.13g removed the partner's name from the poisoned-cache purge
          // line; V3.13h removed its allowance here so it stays removed.
          if (sensitive.hasMatch(expr)) leaks.add('${f.path}: $call');
        }
      }
    }
    expect(leaks, isEmpty, reason: leaks.join('\n'));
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

/// Fixed pieces of every Phase 12 string, as listed in
/// build/reports/V3.12l_wording.md (source in brackets there).
const _wordingListed = <String>[
  // V3.13g: the waiting card, in the words of Plan · waiting for Ancy
  // (692:42161); the fallback is the sheet's existing "your partner".
  'Waiting for',
  'It goes on both calendars once',
  'says yes.',
  'your partner',
  // V3.13g: log lines (not on screen) rewritten without personal data.
  '[PartnerProfile] Partner profile updated: cleared a stale cache.',
  '[PartnerProfile] Error fetching partner from Supabase home_members:',
  '[UserProfile] Error fetching cloud user:',
  '[UserProfile] Error updating user attributes in Supabase:',
  // V3.13f: Delete links in Figma's words (change 46; 692:31273, 692:30486,
  // 692:32764, 692:32826, 692:16804); SIP follows its confirm title.
  'Delete this card',
  'Delete this account',
  'Delete this SIP',
  'Delete this saving',
  'Delete this goal',
  'Delete this spend',
  // V3.13e: existing Home widget titles, now in caps (change 70).
  'Next plan',
  'Big days',
  // V3.13d: the month menu (frame 692:18379 and the prompt's screen-reader
  // words); 'Close menu' / 'Close month menu' are the outside-tap close
  // action for a screen reader, PROPOSED (no frame).
  'PICK A MONTH',
  'Pick a month',
  'Past months open their report.',
  ', menu',
  'Close month menu',
  'Close menu',
  // V3.13c: existing titles and sub-lines that moved into V3PageHeader; no
  // new wording.
  'Accounts and cards',
  'Only what Cove needs. Never your bank login.',
  'All loans',
  'Close early',
  'Tick what you could pay off. Cove shows what it frees up.',
  'Last 7 days · with',
  'Mood insights',
  'Add a to-do',
  'One miss is fine',
  'Your partner',
  'Add a habit',
  'Jobs at home. One owner each, from noticing to done.',
  'Cove v3.1-alpha.4 (18) · Designed for Two',
  'Know what goes out',
  'Add the cards with a statement and the account your auto-debits come from.',
  'Nickname and last 4 only. Cove never connects to your bank.',
  'Add a card',
  'Cove checks each statement with you.',
  'Add a bank account',
  'So EMIs and bills find money waiting.',
  'Papers, safe and findable',
  'IDs, insurance, warranties. Cove reminds you before anything runs out.',
  'Locked with your phone\'s lock.',
  'One saving slipped by.',
  'One bill slipped by.',
  'Sort them today.',
  'Free together',
  'How was today?',
  'Check in tonight',
  'not yet',
  'due soon ·',
  'Nothing here yet',
  'Add a paper',
  'Nothing due soon',
  'due soon.',
  'Nothing set up yet',
  'All done today',
  '0 left today',
  'left today',
  'Add a routine',
  'See all routines',
  'Routines: next,',
  'left today.',
  'Add your plans',
  'Today ·',
  'this week',
  'Cove finds the gaps',
  'Free together: add your plans. Cove finds the gaps.',
  ', the next',
  'Free together:',
  'this week.',
  'Add your income',
  'Salary or freelance. Cove plans around it.',
  'Set a monthly budget',
  'Cove turns it into a daily amount.',
  'Add your first plan',
  'Dinner, a call, a trip.',
  'You add everything yourself. Cove never reads your bank, SMS or email.',
  'Four steps, in any order.',
  'Three steps, in any order.',
  'Missed payment',
  'Missed ₹',
  '. Pay it today, then mark it paid.',
  '. Pay it, then mark it paid.',
  '. Put it in now, or skip this month.',
  'Mark it paid',
  'Mark as paid',
  'Put it in',
  'Skip this month',
  'Remind me tonight',
  'Show next missed payment',
  'Show previous missed payment', // V3.12o, PROPOSED
  'over the budget',
  'budget this month.',
  'Your pay plans the month',
  'A fixed salary or money that varies. Cove plans around both.',
  'Fixed salary, or money that varies.',
  'Add one-time money',
  'Freelance, a bonus or rent. Any day.',
  'Welcome to',
  'A shared diary for the two of you.',
  'Start your shared diary',
  'I have an invite',
  r'Only you two see it.\nCove never reads your bank, SMS or email.',
  'Restore from Google Drive backup',
  'Sign out',
  'Money, made clear',
  'Spends, bills and savings, seen by both of you.',
  'Loan-free, sooner',
  'Watch every EMI shrink, and see the day you’re free.',
  'Time for each other',
  'One shared calendar for plans, chores and habits.',
  'One look at your month',
  'Add your pay and what goes out. Cove shows where it all goes.',
  'Skip any step. Nothing locks.',
  'Add your bills',
  'Rent, the cook, Wi-Fi, Netflix.',
  'Add your loans',
  'The EMI and how many are left.',
  'A face, a few words, three good things. Only you two see this.',
  'Add today’s mood',
  'A face and a few words. It takes a minute.',
  'Nothing to do. Nice.',
  'Lists for groceries, packing or the house. Tick things off together.',
  'Watch it grow',
  'Bring in what you have, then the SIPs that keep it going.',
  'Bring in what you have',
  'Mutual funds, FDs, gold. Totals are enough.',
  'Start a SIP',
  'Cove marks it saved each month.',
  'Set a goal',
  'A trip, a gift, a safety net.',
  'Cove fits the budget to your pay.',
  'Add your first spend',
  'How much, who paid. Done.',
  'START HERE',
  'ALL SET',
  // V3.12p: the Money left widget (Figma 692:12914, prototype home.js).
  'Money left',
  'MONEY LEFT',
  'Payday today',
  'days to payday',
  'Money left, minus',
];
