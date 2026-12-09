// V3.16j item 5: Phase 16 tone and privacy (base 219079e9, the alpha.6
// release; everything after it is Phase 16).
// (a) No string added in Phase 16 says "overdue", "kept" (except the exact
//     allowed "Every habit kept." and the Phase 15 Habits allowances),
//     "fixed costs", "went out", "came in" or "The Nest".
// (b) Every new user-facing string (one that was nowhere in lib at the base)
//     is from a frame, the change log or the prototype, or is flagged
//     PROPOSED / NO-FRAME (build/reports/V3.16j_wording.md, "Ancy confirms
//     wording"); the test fails on a new string not listed.
// (c) No name, amount, loan rate, balance, card digit or income reaches a
//     log, analytics event or crash report from anything new: Phase 16 adds
//     no log call, its new files log nothing, and there is no analytics or
//     crash SDK.
// (d) No field takes a full card number: Add a card and Edit card refuse
//     more than four digits (the field never cuts them, V3.5b), and so does
//     the data layer.
//
// The diff runs from the base to the working tree; pin an end here when
// Phase 17 starts (as V3.16a pinned the Phase 15 test to 219079e9).
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'account_sheet_harness.dart';

const _base = '219079e9'; // release 3.1.0-alpha.6

const _banned = <String>[
  'overdue',
  'kept',
  'fixed costs',
  'went out',
  'came in',
  'the nest',
];

/// The exact strings allowed to say "kept" (rule 1 and the Phase 15 test).
const _keptAllowed = <String>{
  'Every habit kept.',
  r'$levelWords Every habit kept.',
  'every habit kept',
  r'$unit in a row, every habit kept.',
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

/// Every fixed piece of a user-facing string added in Phase 16.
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

/// The files Phase 16 added.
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

Future<void> _pump(WidgetTester tester, Widget home) async {
  await loadV3GoldenAssets(tester);
  const size = Size(393, 1200);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: V3AccountFixtures.today().providerOverrides(),
      child: MediaQuery(
        data: const MediaQueryData(size: size, disableAnimations: true),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(child: home),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Types [digits] into LAST 4 and reads whether Save can be tapped.
Future<bool> _saveOnWith(WidgetTester tester, String digits) async {
  await tester.enterText(find.byKey(V3AccountSheet.last4InputKey), digits);
  await tester.pump();
  final field = tester.widget<EditableText>(
    find.descendant(
      of: find.byKey(V3AccountSheet.last4InputKey),
      matching: find.byType(EditableText),
    ),
  );
  // Never cut: the field keeps what was typed, so the refusal is visible.
  expect(field.controller.text, digits);
  return tester
          .widget<V3Button>(find.byKey(V3AccountSheet.saveButtonKey))
          .onPressed !=
      null;
}

void main() {
  test('(a) no string added in Phase 16 uses a banned word', () {
    final added = _addedLines();
    expect(
      added.length,
      greaterThan(1000),
      reason: 'the Phase 16 diff was read',
    );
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

  test('(b) every new user-facing string is listed in V3.16j_wording.md', () {
    final base = _baseLib();
    final pieces = {
      for (final p in _newPieces())
        if (!base.contains(p)) p,
    };
    expect(
      pieces.length,
      greaterThan(50),
      reason: 'the Phase 16 strings were read',
    );
    final missing = [
      for (final p in pieces)
        if (!_wording.contains(p)) p,
    ]..sort();
    expect(
      missing,
      isEmpty,
      reason:
          'add to _wording and build/reports/V3.16j_wording.md:\n'
          '${missing.join('\n')}',
    );
    for (final w in _wording) {
      expect(
        _banned.any(
          (b) => RegExp('\\b${RegExp.escape(b)}\\b').hasMatch(w.toLowerCase()),
        ),
        isFalse,
        reason: w,
      );
    }
    final report = File('build/reports/V3.16j_wording.md');
    if (report.existsSync()) {
      final text = report.readAsStringSync();
      expect(text, contains('Ancy confirms wording'));
      final notInReport = [
        for (final w in _wording)
          if (!text.contains(w)) w,
      ];
      expect(notInReport, isEmpty, reason: notInReport.join('\n'));
    }
  });

  test('(c) Phase 16 added no log, analytics or crash-report call', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (!line.trimLeft().startsWith('//') &&
            !line.trimLeft().startsWith('*') &&
            _logCall.hasMatch(line))
          '$file: ${line.trim()}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(c) the files Phase 16 added log nothing', () {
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

  group('(d) no field takes a full card number', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test('the data layer stores four digits or nothing', () {
      expect(validateAccountLast4('3390'), '3390');
      for (final bad in ['4111111111111111', '41111', '4111 1111', '33a0']) {
        expect(() => validateAccountLast4(bad), throwsArgumentError);
      }
    });

    testWidgets('Add a card refuses more than four digits', (tester) async {
      final fixture = V3AccountFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await _pump(
          tester,
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  key: const ValueKey<String>('go'),
                  onPressed: () => openAddAccount(context),
                  child: const Text('go'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey<String>('go')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('A card'));
        await tester.pumpAndSettle();
        expect(find.text('Add a card'), findsOneWidget);
        await tester.enterText(
          find.byKey(V3AccountSheet.nicknameInputKey),
          'Amazon Pay ICICI',
        );
        expect(await _saveOnWith(tester, '4111111111111111'), isFalse);
        expect(await _saveOnWith(tester, '41111'), isFalse);
        expect(await _saveOnWith(tester, '3390'), isTrue);
      });
    });

    testWidgets('Edit card refuses more than four digits', (tester) async {
      final fixture = V3AccountFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await _pump(tester, cardSheetHost(V3AccountFixture.cardRegaliaId));
        await tester.tap(find.byKey(V3CardView.editButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('Edit card'), findsOneWidget);
        // Inside the item sheet the bar's Save replaces the button: a tap
        // with too many digits keeps the form open and says why.
        Future<void> tapSave(String digits) async {
          await tester.enterText(
            find.byKey(V3AccountSheet.last4InputKey),
            digits,
          );
          await tester.pump();
          await tester.tap(find.byKey(V3ItemSheet.saveKey));
          await tester.pumpAndSettle();
        }

        for (final digits in ['4111111111111111', '41111']) {
          await tapSave(digits);
          expect(find.byKey(V3AccountSheet.last4InputKey), findsOneWidget);
          expect(find.byKey(V3AccountSheet.last4ErrorKey), findsOneWidget);
          expect(find.text('Edit card'), findsOneWidget);
        }
        await tester.enterText(
          find.byKey(V3AccountSheet.last4InputKey),
          '1234',
        );
        await tester.pump();
        expect(find.byKey(V3AccountSheet.last4ErrorKey), findsNothing);
      });
    });
  });
}

/// Every new Phase 16 string piece, as listed (with its source) in
/// build/reports/V3.16j_wording.md.
const _wording = <String>{
  // V3.16a / V3.16b / V3.16f: Skip this month (change log 21, wave1.js).
  'Skipped in',
  // V3.16a / V3.16b PROPOSED / NO-FRAME: the list Undo toast and its speech.
  'is back in',
  'Undo skip,',
  // V3.16b PROPOSED / NO-FRAME: the loan's quiet line.
  'The last EMI moves out a month.',
  // V3.16c: Get loan-free sooner, change log 17 and 66, wave1.js / wave11.js.
  'Get loan-free sooner',
  'When a loan ends, put its EMI into the next one. Same',
  'Pay a little more each month and it ends sooner.',
  'first, the least left (',
  'It ends in',
  ', then its EMI rolls into the next.',
  'a month: the last EMI still lands in',
  // V3.16d: the new spend, change log 20, frames 692:18504 / 692:19155,
  // wave6.js.
  'WHAT WAS IT?',
  'What was it?',
  'Anything to remember',
  'Pick one',
  'The number is how many times you used it this month.',
  'Picked from “',
  '” last time. Tap to change.',
  'Picked from the name. Tap to change.',
  'Picked for this time of day. Tap to change.',
  'lab test', // a CAT_WORDS keyword (wave6.js), never shown
  // V3.16d PROPOSED: screen reader only.
  'More categories',
  // V3.16e: savings, frames 692:32263, 692:32904, 692:33044, 692:33117,
  // wave8.js / wave9.js / money.js.
  '. You put in',
  'GOAL · OPTIONAL',
  'Grows at a fixed yearly rate',
  'Cove works out what it’s worth each month.',
  'Off: you update what it’s worth yourself.',
  'RATE A YEAR',
  'Add kind',
  'Every put-in since you started. Tap one to change it.',
  '1 put-in',
  'Close it, or keep putting in for a bigger one.',
  'monoStand', 'monoPutIn', // token names (v3_type.dart), not copy
  // V3.16f: income, change log 69 and 77, frames 692:14603, 692:15084,
  // 692:15205, 692:32535, wave1.js / wave9.js / spends.js.
  'UNPLANNED',
  'Unplanned ·',
  'Planned ·',
  'Of the salaries, this has no plan yet. Plan it before it',
  'Plan it before it blends into the month. Savings first?',
  'Every rupee of the salaries has a job.',
  'OVER BY',
  'over by ₹',
  'The plan is',
  'Trim a part, or let a SIP skip',
  '. Nothing moves till',
  '. Nothing moves till you',
  'Skip a SIP',
  'Trim the budget',
  'How do you get paid?',
  'Same amount, same day, every month',
  'Cove plans the month around it.',
  'It varies',
  'Freelance, business or gigs',
  'Freelance, a bonus or rent. Add it when it comes in, or when you',
  'expect it.',
  'EXPECTED ON',
  'In a week',
  'In 2 weeks',
  'It counts once it lands. Till then, Money shows the date.',
  // V3.16f PROPOSED: the swap for the banned "came in" (692:32570).
  'more than the pay.',
  // V3.16f PROPOSED / NO-FRAME: the Skip a SIP pick's line.
  'It skips',
  // V3.16f / V3.16g PROPOSED: screen reader only (sheet barriers).
  'Close How do you get paid',
  'Close Plan it',
  // V3.16g: accounts and cards, change log 53, frames 692:32584 to
  // 692:32876, wave9.js.
  'An account',
  'New card',
  'New account',
  'Kotak',
  'Link EMIs',
  'Link EMIs to',
  'EMIs that ride on a card bill show on its statement check.',
  'Pick the ones on ··',
  'Stopped tracking on',
  'STOPPED · READ ONLY',
  'What left it, till then',
  'Nothing is added here anymore. History stays so your months',
  'still add up.',
  'Track it again',
  // V3.16h: category budget track, change log 77, spends.js.
  '· about ₹',
  '% of the budget',
  'Over the budget',
  // V3.16i: Close early and search, change log 53 / 69 / 77, wave9.js /
  // wave11.js.
  'INTEREST YOU SKIP',
  'Interest you skip:',
  'Rates are what you added on each loan.',
  'It frees the money each month.',
  'Closing now pays what\\\'s left on the loan, not the interest still',
  'to come.',
  ': no interest to save there.',
  'These are no-cost EMIs, so closing them saves no interest.',
  'Nothing matches “',
  'Try a shop name or a category, or clear the filters.',
  'Clear search and filters',
  'Nothing with these filters',
  // V3.16i PROPOSED / NO-FRAME: the no-rate clause.
  'no rate added: Cove counts no interest there.',
  // V3.16k (the release: version label, no new words).
  '3.1.0-alpha.7', 'Cove v3.1-alpha.7 (21) · Designed for Two',
  // V3.17a: the empty day (frame 692:42650) and Habits today (PROPOSED,
  // NO-FRAME, prototype wave2.js).
  'A free day for both of you. Add a plan to keep it that way, or not.',
  'Habits today',
  'TRACKER',
  // V3.17c: a later day and a past day (change log 54, 692:41579,
  // 692:41642); PROPOSED / NO-FRAME words flagged in the V3.17c report.
  'How it went',
  'How it went:',
  'was the one that slipped.',
  'All of it done.',
  'Nothing planned for both of you yet. Add a plan to keep it.',
  'No free time together.',
  'No free time.',
  // V3.17d: the week ahead and the week gone (change log 54 and 76,
  // 692:41660, 692:41749); PROPOSED / NO-FRAME words flagged in the V3.17d
  // report.
  'How the week went',
  'How the week went:',
  'The week ahead',
  'The week gone',
  'evenings are',
  'open for both of you.',
  // V3.17e: Routines at the foot of Time (frame 692:33794, 692:42698).
  'All routines',
  'No routines yet',
  "Add the jobs that come round, like the recycling or the dogs' dinner. Pick who owns each.",
  // V3.17f: the month read aloud ("12 of 21 days all done", entry 73;
  // each day as the prototype's aria-label, time.js).
  'days all done',
  'none done',
  '% done',
  // V3.17g: One miss is fine (692:42460), the Stopped list (692:42561), the
  // stick card (692:42580); PROPOSED words flagged in the V3.17g report.
  'Miss a day and Cove uses a rest day, so the streak stays. Two a month,',
  'and they don\u2019t carry over.',
  ', missed. The streak stayed at',
  '0 left in',
  '. A miss this month ends the streak.',
  '. A miss ended the streak on',
  '· best',
  'Start again',
  'Started again. Day 1 is today',
  'IT STUCK',
  'It stuck.',
  'It\u2019s part of your day now. Cove stops nudging you about it.',
  // V3.17h: asking Ancy (change 54); NO-FRAME words flagged in the V3.17h
  // report.
  ', new,',
  '. Try again in an hour',
  'Already nudged',
  'Nudged',
  '1 hour ago',
  'hours ago',
  'min ago',
  'Cancel the ask',
  'Can\u2019t today',
  'It clashes with',
  'It shows as Waiting for',
  'Off: it goes on both calendars now.',
  'It\u2019s at',
  'It\u2019s yours tonight.',
  'It\u2019s yours.',
  'Take it',
  'Told',
  'you can\u2019t today',
  'from now on?',
  'tonight?',
  // V3.17i: empty lines on Time (change log 54, frames 692:42666, 692:42698, 692:42723).
  'An empty week',
  'None yet',
  'Start with one small thing you want to do every day.',
};
