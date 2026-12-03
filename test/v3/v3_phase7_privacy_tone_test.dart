// V3.7n item 7: Phase 7 (Time) privacy and tone.
// (a) No plan titles, amounts, habit or routine names in logs, crash reports
//     or analytics events.
// (b) Time notifications carry names only as the copy defines; the relay's
//     push for Time carries no title, name or amount.
// (c) No user-facing string added in Phase 7 says "overdue", "went out",
//     "came in", "fixed costs", "lost your streak" or "you broke". No
//     allowlist.
import 'dart:io';

import 'package:cove/features/notifications/notification_copy.dart';
import 'package:flutter_test/flutter_test.dart';

/// The first Phase 7 commit is `a28b193` ("time data, schema v20").
const _phase7Base = 'a28b193^';

const _bannedPhrases = <String>[
  'overdue',
  'went out',
  'came in',
  'fixed costs',
  'lost your streak',
  'you broke',
];

List<File> _dartFiles(String dir) => Directory(dir)
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
    .toList();

String _path(File f) => f.path.replaceAll('\\', '/');

/// Single-line string literals on [line], comments left out.
Iterable<String> _literalsOnLine(String line) sync* {
  final t = line.trimLeft();
  if (t.startsWith('//') || t.startsWith('*') || t.startsWith('/*')) return;
  final c = line.indexOf(RegExp(r'\s//\s'));
  if (c >= 0) line = line.substring(0, c);
  final lit = RegExp(
    '\'((?:[^\'\\\\]|\\\\.)*)\'|"((?:[^"\\\\]|\\\\.)*)"|`((?:[^`\\\\]|\\\\.)*)`',
  );
  for (final m in lit.allMatches(line)) {
    yield m.group(1) ?? m.group(2) ?? m.group(3) ?? '';
  }
}

List<String> _bannedIn(String text) {
  final lower = text.toLowerCase();
  return [
    for (final w in _bannedPhrases)
      if (RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(lower)) w,
  ];
}

/// Every log call in [source] with its full argument text (multi-line).
Iterable<(int, String)> _logCalls(String source) sync* {
  final call = RegExp(r'\b(debugPrint|print|developer\.log|log)\(');
  for (final m in call.allMatches(source)) {
    final lineStart = source.lastIndexOf('\n', m.start) + 1;
    if (source.substring(lineStart, m.start).trimLeft().startsWith('//')) {
      continue;
    }
    var i = m.end;
    var depth = 1;
    while (depth > 0 && i < source.length) {
      if (source[i] == '(') depth++;
      if (source[i] == ')') depth--;
      i++;
    }
    final line = '\n'.allMatches(source.substring(0, m.start)).length + 1;
    yield (line, source.substring(m.start, i));
  }
}

void main() {
  // ===========================================================================
  // (a) Logs, crash reports, analytics
  // ===========================================================================
  group('(a) no Time data in logs, crash reports or analytics', () {
    test('lib/v3/time and the Home Time files log nothing', () {
      final files = [
        ..._dartFiles('lib/v3/time'),
        File('lib/v3/home/v3_home_time.dart'),
        File('lib/v3/home/widgets/big_days_widget.dart'),
      ];
      final hits = <String>[];
      for (final f in files) {
        for (final (line, c) in _logCalls(f.readAsStringSync())) {
          hits.add('${_path(f)}:$line $c');
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('no log call in the Phase 7 code paths interpolates a title, name, '
        'amount, body or label', () {
      // Every directory Phase 7 changed in lib (git diff a28b193^..HEAD).
      final files = [
        ..._dartFiles('lib/v3'),
        ..._dartFiles('lib/features/notifications'),
        ..._dartFiles('lib/features/add'),
        ..._dartFiles('lib/features/backup'),
        ..._dartFiles('lib/sync'),
        File('lib/features/app_shell.dart'),
        File('lib/core/widgets/cove_toast.dart'),
      ];
      final interp = RegExp(r'\$\{([^}]*)\}|\$(\w+)');
      final sensitive = RegExp(
        r'title|subject|habit|routine|amount|paise|body|label|'
        r'(plan|event|item|target)Name|^name$|\.name$',
        caseSensitive: false,
      );
      // `.name` on an enum (module, outcome, reason) is a fixed word.
      final enumName = RegExp(r'^(module|reason|result\.outcome)\.name$');
      final leaks = <String>[];
      for (final f in files) {
        for (final (line, c) in _logCalls(f.readAsStringSync())) {
          for (final m in interp.allMatches(c)) {
            final e = (m.group(1) ?? m.group(2))!.trim();
            if (enumName.hasMatch(e)) continue;
            if (sensitive.hasMatch(e)) leaks.add('${_path(f)}:$line \$$e');
          }
        }
      }
      expect(leaks, isEmpty, reason: leaks.join('\n'));
    });

    test('no analytics or crash-report SDK ships, and no event logging call '
        'exists', () {
      final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
      for (final sdk in [
        'firebase_analytics',
        'firebase_crashlytics',
        'sentry',
        'mixpanel',
        'amplitude',
        'posthog',
        'datadog',
        'bugsnag',
        'appsflyer',
        'segment_analytics',
      ]) {
        expect(pubspec.contains(sdk), isFalse, reason: sdk);
      }
      final call = RegExp(
        r'\b(logEvent|trackEvent|recordError|setCustomKey|captureException|'
        r'captureMessage)\(|FirebaseAnalytics|Crashlytics',
      );
      final hits = <String>[];
      for (final f in _dartFiles('lib')) {
        for (final (i, l) in f.readAsLinesSync().indexed) {
          if (l.trimLeft().startsWith('//')) continue;
          if (call.hasMatch(l)) hits.add('${_path(f)}:${i + 1}');
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  });

  // ===========================================================================
  // (b) Notifications carry names only as the copy defines
  // ===========================================================================
  group('(b) Time notifications: exact bodies', () {
    // Thu 22 Oct 2026, 8 PM on this machine's clock (the composer shows the
    // proposed start in local time).
    final thu8pm = DateTime(2026, 10, 22, 20).toUtc().toIso8601String();
    final thu730pm = DateTime(2026, 10, 22, 19, 30).toUtc().toIso8601String();

    test(
      'ask: "Ancy asked you: <plan>, Thu 8 PM", to the person asked only',
      () {
        final n = composeTimeAskNotification(
          eventType: 'time_ask_created',
          payload: {
            'subject_title': 'Movie night at home',
            'status': 'waiting',
            'from_member': 'u_ancy',
            'to_member': 'u_saba',
            'proposed_start': thu8pm,
          },
          partnerName: 'Ancy',
          viewerUserId: 'u_saba',
          homeName: 'Our home',
        )!;
        expect(n.body, 'Ancy asked you: Movie night at home, Thu 8 PM');
        expect(n.title, 'Our home');
        expect(n.eventType, 'time_ask_created');

        // A routine hand-over is the same kind of ask, with the routine's name.
        expect(
          composeTimeAskNotification(
            eventType: 'time_ask_created',
            payload: {
              'subject_title': 'Bins out',
              'to_member': 'u_saba',
              'proposed_start': thu730pm,
            },
            partnerName: 'Ancy',
            viewerUserId: 'u_saba',
          )!.body,
          'Ancy asked you: Bins out, Thu 7:30 PM',
        );
        // No time: no trailing clause.
        expect(
          composeTimeAskNotification(
            eventType: 'time_ask_created',
            payload: {'subject_title': 'Movie night at home'},
            partnerName: 'Ancy',
          )!.body,
          'Ancy asked you: Movie night at home',
        );
        // The asker's own phone shows nothing; no name, nothing.
        expect(
          composeTimeAskNotification(
            eventType: 'time_ask_created',
            payload: {
              'subject_title': 'Movie night at home',
              'from_member': 'u_saba',
              'to_member': 'u_ancy',
            },
            partnerName: 'Ancy',
            viewerUserId: 'u_saba',
          ),
          isNull,
        );
        expect(
          composeTimeAskNotification(
            eventType: 'time_ask_created',
            payload: const {},
            partnerName: 'Ancy',
          ),
          isNull,
        );
      },
    );

    test('answers: "Ancy said yes to <plan>" and "Ancy can’t this time" (no '
        'name, no reason), to the asker only; closed asks stay silent', () {
      Map<String, dynamic> p(String status) => {
        'subject_title': 'Movie night at home',
        'status': status,
        'from_member': 'u_saba',
        'to_member': 'u_ancy',
      };
      expect(
        composeTimeAskNotification(
          eventType: 'time_ask_answered',
          payload: p('accepted'),
          partnerName: 'Ancy',
          viewerUserId: 'u_saba',
        )!.body,
        'Ancy said yes to Movie night at home',
      );
      final no = composeTimeAskNotification(
        eventType: 'time_ask_answered',
        payload: p('declined'),
        partnerName: 'Ancy',
        viewerUserId: 'u_saba',
      )!;
      expect(no.body, 'Ancy can’t this time');
      expect(no.body.contains('Movie night'), isFalse);
      // Not for the person who answered.
      expect(
        composeTimeAskNotification(
          eventType: 'time_ask_answered',
          payload: p('accepted'),
          partnerName: 'Saba',
          viewerUserId: 'u_ancy',
        ),
        isNull,
      );
      for (final type in ['time_ask_closed', 'time_ask_deleted']) {
        expect(
          composeTimeAskNotification(
            eventType: type,
            payload: p('waiting'),
            partnerName: 'Ancy',
          ),
          isNull,
          reason: type,
        );
      }
      expect(
        composeTimeAskNotification(
          eventType: 'time_ask_answered',
          payload: p('waiting'),
          partnerName: 'Ancy',
        ),
        isNull,
      );
    });

    test('plan reminder: "<plan> in 10 minutes / in 1 hour / in 2 hours / '
        'tomorrow at 4 PM"', () {
      String body(int m) => composePlanReminder(
        title: 'Coffee with Meera',
        minutesBefore: m,
        startLabel: '4 PM',
      ).body;
      expect(body(10), 'Coffee with Meera in 10 minutes');
      expect(body(60), 'Coffee with Meera in 1 hour');
      expect(body(120), 'Coffee with Meera in 2 hours');
      expect(body(1440), 'Coffee with Meera tomorrow at 4 PM');
      final n = composePlanReminder(
        title: '  Coffee with Meera ',
        minutesBefore: 10,
        startLabel: '4 PM',
      );
      expect(n.title, 'Coffee with Meera');
      expect(n.eventType, 'plan_reminder');
      expect(
        composePlanReminder(
          title: ' ',
          minutesBefore: 10,
          startLabel: '4 PM',
        ).body,
        'Plan in 10 minutes',
      );
    });

    test('routine reminder: "Evening walk in 10 minutes", or its name at the '
        'time', () {
      final n = composeRoutineReminder(
        title: 'Evening walk',
        minutesBefore: 10,
        startLabel: '6 PM',
      );
      expect(n.title, 'Evening walk');
      expect(n.body, 'Evening walk in 10 minutes');
      expect(n.eventType, 'routine_reminder');
      expect(
        composeRoutineReminder(
          title: 'Evening walk',
          minutesBefore: 0,
          startLabel: '6 PM',
        ).body,
        'Evening walk',
      );
      expect(
        composeRoutineReminder(
          title: '',
          minutesBefore: 60,
          startLabel: '6 PM',
        ).body,
        'Routine in 1 hour',
      );
    });

    test(
      'habit reminder: "Morning walk at 7:00 AM", or "... in 10 minutes"',
      () {
        final n = composeHabitReminder(
          title: 'Morning walk',
          minutesBefore: 0,
          startLabel: '7:00 AM',
        );
        expect(n.title, 'Morning walk');
        expect(n.body, 'Morning walk at 7:00 AM');
        expect(n.eventType, 'habit_reminder');
        expect(
          composeHabitReminder(
            title: 'Morning walk',
            minutesBefore: 10,
            startLabel: '7:00 AM',
          ).body,
          'Morning walk in 10 minutes',
        );
      },
    );

    test('no Time notification carries money', () {
      final all = [
        composePlanReminder(
          title: 'Dinner',
          minutesBefore: 10,
          startLabel: '8 PM',
        ),
        composeRoutineReminder(
          title: 'Cook',
          minutesBefore: 10,
          startLabel: '8 PM',
        ),
        composeHabitReminder(
          title: 'Walk',
          minutesBefore: 0,
          startLabel: '7:00 AM',
        ),
        composeTimeAskNotification(
          eventType: 'time_ask_created',
          payload: {'subject_title': 'Dinner'},
          partnerName: 'Ancy',
        )!,
      ];
      for (final n in all) {
        expect('${n.title} ${n.body}'.contains('₹'), isFalse, reason: n.body);
      }
    });
  });

  group('(b) relay push for Time carries no title, name or amount', () {
    final ts = File(
      'supabase/functions/notify-partner/index.ts',
    ).readAsStringSync();

    test('legacy lines for asks are blind: actor name only', () {
      for (final (type, body) in [
        ('time_ask_created', r'body: `${actorName} asked you`'),
        ('time_ask_answered', r'body: `${actorName} answered your ask`'),
      ]) {
        final line = ts
            .split('\n')
            .firstWhere((l) => l.contains('case "$type"'));
        final next = ts.split('\n')[ts.split('\n').indexOf(line) + 1];
        expect(next, contains(body), reason: type);
        expect(next.contains('₹'), isFalse);
        final vars = RegExp(
          r'\$\{(\w+)\}',
        ).allMatches(next).map((m) => m.group(1)).toSet();
        expect(vars, {'actorName'}, reason: type);
      }
    });

    test('data-only push carries ids, the event type and the module only', () {
      final start = ts.indexOf('export function buildDataOnlyMessage');
      final end = ts.indexOf('export function buildLegacyMessage');
      final fn = ts.substring(start, end);
      final data = RegExp(r'data:\s*\{([^}]*)\}').firstMatch(fn)!.group(1)!;
      final keys = RegExp(
        r'(\w+):',
      ).allMatches(data).map((m) => m.group(1)).toSet();
      expect(keys, {'home_id', 'event_id', 'event_type', 'module'});
    });

    test('every other Phase 7 event kind is a silent sync', () {
      final silentStart = ts.indexOf('export const SILENT_SYNC_EVENTS');
      final silent = ts.substring(silentStart, ts.indexOf(']);', silentStart));
      for (final type in [
        'time_ask_closed',
        'time_ask_deleted',
        'routine_tick_set',
        'routine_tick_cleared',
        'routine_skip_set',
        'routine_skip_cleared',
        'routine_owner_override_set',
        'routine_owner_override_cleared',
        'habit_rest_day_used',
        'habit_rest_day_cleared',
      ]) {
        expect(silent.contains('"$type"'), isTrue, reason: type);
      }
      expect(silent.contains('"time_ask_created"'), isFalse);
      expect(silent.contains('"time_ask_answered"'), isFalse);
    });
  });

  // ===========================================================================
  // (c) Tone: no banned phrase in any Phase 7 string. No allowlist.
  // ===========================================================================
  group('(c) no Phase 7 string says overdue, went out, came in, fixed costs, '
      'lost your streak or you broke', () {
    test('every string in lib/v3/time and the Home Time files', () {
      final hits = <String>[];
      for (final f in [
        ..._dartFiles('lib/v3/time'),
        File('lib/v3/home/v3_home_time.dart'),
        File('lib/v3/home/widgets/big_days_widget.dart'),
      ]) {
        for (final (i, l) in f.readAsLinesSync().indexed) {
          for (final s in _literalsOnLine(l)) {
            for (final w in _bannedIn(s)) {
              hits.add('${_path(f)}:${i + 1} "$w" in "$s"');
            }
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test(
      'every string added to lib and notify-partner since Phase 7 began',
      () {
        final r = Process.runSync('git', [
          'diff',
          '--unified=0',
          '--no-color',
          _phase7Base,
          '--',
          'lib',
          'supabase/functions',
          ':(exclude)*.g.dart',
        ]);
        expect(r.exitCode, 0, reason: '${r.stderr}');
        final hits = <String>[];
        var file = '';
        var added = 0;
        for (final l in (r.stdout as String).split('\n')) {
          if (l.startsWith('+++ ')) {
            file = l.substring(4);
            continue;
          }
          if (!l.startsWith('+')) continue;
          added++;
          for (final s in _literalsOnLine(l.substring(1))) {
            for (final w in _bannedIn(s)) {
              hits.add('$file "$w" in "$s"');
            }
          }
        }
        expect(added, greaterThan(1000), reason: 'the Phase 7 diff was read');
        expect(hits, isEmpty, reason: hits.join('\n'));
      },
    );

    test('the Time notification copy, as composed', () {
      final bodies = [
        composePlanReminder(
          title: 'Dinner',
          minutesBefore: 10,
          startLabel: '8 PM',
        ),
        composePlanReminder(
          title: 'Dinner',
          minutesBefore: 1440,
          startLabel: '8 PM',
        ),
        composeRoutineReminder(
          title: 'Cook',
          minutesBefore: 0,
          startLabel: '8 PM',
        ),
        composeHabitReminder(
          title: 'Walk',
          minutesBefore: 0,
          startLabel: '7 AM',
        ),
        for (final (type, status) in [
          ('time_ask_created', 'waiting'),
          ('time_ask_answered', 'accepted'),
          ('time_ask_answered', 'declined'),
        ])
          composeTimeAskNotification(
            eventType: type,
            payload: {'subject_title': 'Dinner', 'status': status},
            partnerName: 'Ancy',
          )!,
      ];
      for (final n in bodies) {
        expect(_bannedIn('${n.title}\n${n.body}'), isEmpty, reason: n.body);
      }
    });
  });
}
