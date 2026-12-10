// V3.17j item 4: Phase 17 tone and privacy (base bcc42f68, the alpha.7
// release; everything after it is Phase 17).
// (a) No string added in Phase 17 says "overdue", "kept" (except the exact
//     allowed "Every habit kept." and the Phase 15 Habits allowances),
//     "fixed costs", "went out", "came in" or "The Nest".
// (b) Every new user-facing string (one that was nowhere in lib at the base)
//     is from a frame, the change log or the prototype, or is flagged
//     PROPOSED / NO-FRAME (build/reports/V3.17j_wording.md, "Ancy confirms
//     wording"); the test fails on a new string not listed.
// (c) No plan, routine or habit name or photo reaches a log, analytics event
//     or crash report from anything new: Phase 17 adds no log call, its new
//     files log nothing, and there is no analytics or crash SDK. The HOW IT
//     WENT line (it names a habit) stays on screen: only the calendar's data
//     and page files read it, and none of them logs, notifies or syncs.
// (d) Remind Ancy re-sends the ask through the existing encrypted notify
//     path: one `time_ask_created` event through the emit (sealed before it
//     leaves the phone), the plan title only as `subject_title`; the relay's
//     push says "<name> asked you" with no title.
//
// The diff runs from the base to f5473cd8 (release 3.1.0-alpha.8, the end of
// Phase 17), pinned in V3.18c so Phase 18 strings are not read here.
import 'dart:io';

import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/asks/ask_data.dart';
import 'package:cove/v3/time/asks/ask_writer.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/time_data.dart';
import 'package:flutter_test/flutter_test.dart';

const _base = 'bcc42f68'; // release 3.1.0-alpha.7
const _end = 'f5473cd8'; // release 3.1.0-alpha.8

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

/// Every fixed piece of a user-facing string added in Phase 17.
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

/// The files Phase 17 added.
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

List<File> _libDart() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
    .toList();

String _p(File f) => f.path.replaceAll('\\', '/');

/// The only files that may read the HOW IT WENT data (its `slipped` names):
/// the calendar's data and its two pages.
const _wentReaders = <String>{
  'lib/v3/time/calendar/calendar_day_data.dart',
  'lib/v3/time/calendar/calendar_range_data.dart',
  'lib/v3/time/calendar/v3_calendar_day_page.dart',
  'lib/v3/time/calendar/v3_calendar_week_page.dart',
};

void main() {
  test('(a) no string added in Phase 17 uses a banned word', () {
    final added = _addedLines();
    expect(
      added.length,
      greaterThan(1000),
      reason: 'the Phase 17 diff was read',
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

  test('(b) every new user-facing string is listed in V3.17j_wording.md', () {
    final base = _baseLib();
    final pieces = {
      for (final p in _newPieces())
        if (!base.contains(p)) p,
    };
    expect(
      pieces.length,
      greaterThan(50),
      reason: 'the Phase 17 strings were read',
    );
    final missing = [
      for (final p in pieces)
        if (!_wording.contains(p)) p,
    ]..sort();
    expect(
      missing,
      isEmpty,
      reason:
          'add to _wording and build/reports/V3.17j_wording.md:\n'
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
    final report = File('build/reports/V3.17j_wording.md');
    if (report.existsSync()) {
      final text = report.readAsStringSync();
      expect(text, contains('Ancy confirms wording'));
      final notInReport = [
        for (final w in _wording)
          if (!text.contains(w.replaceAll(r"\'", "'"))) w,
      ];
      expect(notInReport, isEmpty, reason: notInReport.join('\n'));
    }
  });

  test('(c) Phase 17 added no log, analytics or crash-report call', () {
    final hits = <String>[
      for (final (file, line) in _addedLines())
        if (!line.trimLeft().startsWith('//') &&
            !line.trimLeft().startsWith('*') &&
            _logCall.hasMatch(line))
          '$file: ${line.trim()}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('(c) the files Phase 17 added log nothing', () {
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

  group('(c) HOW IT WENT names a habit on screen only', () {
    test('the line names the one that slipped', () {
      const went = V3DayWent(habits: 4, habitsDone: 3, slipped: ['Gym']);
      expect(went.line, 'Habits 3 of 4. Gym was the one that slipped.');
    });

    test('only the calendar data and pages read it', () {
      final readers = <String>{
        for (final f in _libDart())
          if (RegExp(
            r'\bV3DayWent\b|was the one that slipped|\.went\b',
          ).hasMatch(f.readAsStringSync()))
            _p(f),
      };
      expect(readers, isNotEmpty);
      expect(readers.difference(_wentReaders), isEmpty);
    });

    test('none of those files logs, notifies, syncs or writes a widget', () {
      final leak = RegExp(
        r'notification|coveEmitAction|\bemit\(|dispatchLocalEvent|'
        r'home_widget|HomeWidget|SharedPreferences|supabase|http',
        caseSensitive: false,
      );
      for (final p in _wentReaders) {
        final src = File(p).readAsStringSync();
        expect(_logCalls(src).toList(), isEmpty, reason: p);
        final code = src
            .split('\n')
            .where((l) {
              final t = l.trimLeft();
              return !t.startsWith('//') && !t.startsWith('*');
            })
            .join('\n');
        expect(
          leak.allMatches(code).map((m) => m.group(0)).toList(),
          isEmpty,
          reason: p,
        );
      }
    });
  });

  group('(d) Remind Ancy goes through the existing encrypted notify path', () {
    final created = DateTime.utc(2026, 10, 21, 12);
    final start = DateTime(2026, 10, 22, 20).toUtc();
    final ask = LocalTimeAsk(
      id: 'ask-1',
      homeId: 'home-1',
      kind: 'plan',
      subjectId: 'plan-1',
      fromMember: 'u_saba',
      toMember: 'u_ancy',
      proposedStart: start,
      proposedEnd: start.add(const Duration(hours: 2)),
      status: kAskWaiting,
      createdAt: created,
    );

    test('one time_ask_created event, the plan title only as '
        'subject_title', () async {
      final sent = <(String, Map<String, dynamic>, String?)>[];
      final writer = V3AskWriter(
        homeId: () => 'home-1',
        now: () => DateTime.utc(2026, 10, 21, 13),
        emit:
            ({
              required String eventType,
              required Map<String, dynamic> payload,
              String? targetHomeId,
            }) async => sent.add((eventType, payload, targetHomeId)),
      );
      await writer.remind(ask, title: 'Movie night at home');
      expect(sent, hasLength(1));
      final (type, payload, home) = sent.single;
      expect(type, TimeEventTypes.askCreated);
      expect(type, 'time_ask_created');
      expect(home, 'home-1');
      // The ask unchanged (same id, still waiting) plus the title; nothing
      // else names the plan.
      expect(payload, {
        ...TimePayloadCodec.encodeAsk(ask),
        kAskSubjectTitleKey: 'Movie night at home',
      });
      expect(payload['id'] ?? payload['ask_id'], 'ask-1');
      final named = [
        for (final e in payload.entries)
          if ('${e.value}'.contains('Movie night')) e.key,
      ];
      expect(named, [kAskSubjectTitleKey]);

      // Ancy's phone words it from the decrypted payload, exactly as the
      // first ask.
      final n = composeTimeAskNotification(
        eventType: type,
        payload: payload,
        partnerName: 'Saba',
        viewerUserId: 'u_ancy',
        homeName: 'Our home',
      )!;
      expect(n.body, startsWith('Saba asked you: Movie night at home, '));
      // And not to the asker.
      expect(
        composeTimeAskNotification(
          eventType: type,
          payload: payload,
          partnerName: 'Ancy',
          viewerUserId: 'u_saba',
        ),
        isNull,
      );
    });

    test('an answered ask is never re-sent', () async {
      final sent = <String>[];
      final writer = V3AskWriter(
        homeId: () => 'home-1',
        emit:
            ({
              required String eventType,
              required Map<String, dynamic> payload,
              String? targetHomeId,
            }) async => sent.add(eventType),
      );
      await writer.remind(
        ask.copyWith(status: kAskAccepted),
        title: 'Movie night at home',
      );
      expect(sent, isEmpty);
    });

    test('the writer emits through the sealed sync path only', () {
      final writer = File(
        'lib/v3/time/asks/ask_writer.dart',
      ).readAsStringSync();
      expect(writer, contains('ref.read(coveEmitActionProvider)('));
      expect(_logCalls(writer).toList(), isEmpty);
      final sheet = File(
        'lib/v3/time/sheets/v3_plan_sheet.dart',
      ).readAsStringSync();
      expect(
        sheet,
        contains('ref.read(v3AskWriterProvider).remind(ask, title: title)'),
      );
      expect(_logCalls(sheet).toList(), isEmpty);
      // coveEmitActionProvider hands the payload to the engine, which seals
      // it (AEAD) before it is stored or sent.
      final providers = File(
        'lib/sync/providers/cove_sync_providers.dart',
      ).readAsStringSync();
      expect(providers, contains('engine.dispatchLocalEvent('));
      final engine = File('lib/sync/sync_engine_impl.dart').readAsStringSync();
      final dispatch = engine.substring(
        engine.indexOf('Future<void> dispatchLocalEvent'),
      );
      expect(
        dispatch.substring(0, dispatch.indexOf('\n  }\n')),
        contains('encryptionService.encrypt('),
      );
      // The reminder's clock stays on this phone.
      final providersAsk = File(
        'lib/v3/time/asks/ask_providers.dart',
      ).readAsStringSync();
      expect(providersAsk, contains("'v3_ask_reminded_'"));
    });

    test('the relay push for an ask carries no title', () {
      final lines = File(
        'supabase/functions/notify-partner/index.ts',
      ).readAsStringSync().split('\n');
      final i = lines.indexWhere((l) => l.contains('case "time_ask_created"'));
      expect(i, greaterThan(0));
      expect(lines[i + 1], contains(r'body: `${actorName} asked you`'));
      final vars = RegExp(
        r'\$\{(\w+)\}',
      ).allMatches(lines[i + 1]).map((m) => m.group(1)).toSet();
      expect(vars, {'actorName'});
    });
  });
}

/// Every new Phase 17 string piece, as listed (with its source) in
/// build/reports/V3.17j_wording.md.
const _wording = <String>{
  // V3.17a: the empty day (frame 692:42650, change log 54) and Habits today
  // (PROPOSED 1, NO-FRAME, prototype wave2.js).
  'A free day for both of you. Add a plan to keep it that way, or not.',
  'Habits today',
  'TRACKER',
  // V3.17c: a later day and a past day (change log 54, 692:41579,
  // 692:41642); "All of it done." and "No free time…" PROPOSED / NO-FRAME.
  'How it went',
  'How it went:',
  'was the one that slipped.',
  'All of it done.',
  'Nothing planned for both of you yet. Add a plan to keep it.',
  'No free time together.',
  'No free time.',
  // V3.17d: the week ahead and the week gone (change log 54 and 76,
  // 692:41660, 692:41692, 692:41749).
  'How the week went',
  'How the week went:',
  'The week ahead',
  'The week gone',
  'evenings are',
  'open for both of you.',
  // V3.17e: Routines at the foot of Time (692:33794, 692:42698).
  'All routines',
  'No routines yet',
  "Add the jobs that come round, like the recycling or the dogs' dinner. Pick who owns each.",
  // V3.17f: the month read aloud (entry 73; prototype time.js aria-label).
  'days all done',
  'none done',
  '% done',
  // V3.17g: One miss is fine (692:42460), Stopped (692:42561), the stick
  // card (692:42580); the "0 left" foot lines PROPOSED.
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
  // V3.17h: asking Ancy (change log 54, 692:42114, 692:42161, 692:42274,
  // prototype wave9.js); NO-FRAME / PROPOSED ones flagged in the report.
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
  // V3.17i: empty and error lines (change log 54, 692:42650, 692:42666,
  // 692:42682, 692:42698, 692:42723, 692:42748); the one-person forms
  // ("A free day for you.", "No plans yet for Ancy.") PROPOSED.
  'A free day for',
  '. Add a plan to keep it that way, or not.',
  'An empty week',
  'No plans yet for',
  '. Routines and habits still show on each day.',
  'No plans in',
  "Birthdays and bills show up here on their own once they're in.",
  "Couldn't load",
  'Yours are here. Pull down to try again.',
  'None yet',
  'Start with one small thing you want to do every day.',
  // V3.17k (the release: version label, no new words).
  '3.1.0-alpha.8', 'Cove v3.1-alpha.8 (22) · Designed for Two',
};
