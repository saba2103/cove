// V3.8l items 5 and 6: Phase 8 (More) privacy, tone and the papers lock.
// (a) No mood, paper or export content in logs, crash reports or analytics;
//     no analytics or crash SDK; the relay push for Phase 8 kinds carries
//     ids, the type and the module only.
// (b) The notification list for the notify-partner redeploy, exact bodies.
//     Every wording here is flagged "Ancy confirms wording".
// (c) No Phase 8 string says "overdue", "kept", "fixed costs", "went out",
//     "came in" or "The Nest".
// (d) The papers lock cannot be skipped: no deep link, notification tap,
//     home-screen widget or share-sheet route reaches a Documents page
//     without the gate, and paper files leave only through the unlock.
import 'dart:convert';
import 'dart:io';

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/paper_reminders.dart';
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_folder_page.dart';
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/more/export/v3_export_sheet.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'paper_sheet_harness.dart';

/// The first Phase 8 commit is `6a0bc74` ("schema v21, mood, papers, to-do
/// estimates").
const _phase8Base = '6a0bc74^';

const _bannedPhrases = <String>[
  'overdue',
  'kept',
  'fixed costs',
  'went out',
  'came in',
  'the nest',
];

/// The one Phase 8 string with a banned word, allowed by exact text only:
/// the Mood insights frame's own "Every habit kept." (486:33348), which the
/// Phase 8 decisions quote as the Stands out wording ("every habit kept").
/// Habits, not money; the Phase 6 ratchet allows it too. Saba decides
/// (build/reports/V3.8l_privacy.md). A new hit anywhere else fails.
const _allowedLiterals = <String>{
  // V3.15b: the Habits Together cards (692:41137), Saba decides.
  'lib/v3/time/habits/v3_habits_page.dart|every habit kept',
  'lib/v3/more/mood/mood_insights.dart|\$levelWords Every habit kept.',
};

/// Allowed after Phase 8, outside its folders (so not seen by the folder
/// scan).
const _laterAllowed = <String>{
  'lib/v3/time/habits/v3_habits_page.dart|every habit kept',
};

List<File> _dartFiles(String dir) => Directory(dir)
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
    .toList();

String _path(File f) => f.path.replaceAll('\\', '/');

/// Every Dart file Phase 8 owns.
List<File> _phase8Files() => [
  ..._dartFiles('lib/v3/more'),
  ..._dartFiles('lib/v3/documents'),
  ..._dartFiles('lib/v3/joining'),
  File('lib/v3/widgets/v3_day_one.dart'),
];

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
  final call = RegExp(
    r'\b(debugPrint|print|developer\.log|log|debugPrintStack)\(|'
    r'\b(Logger|logger|talker|_log)\b\s*[.(]',
  );
  for (final m in call.allMatches(source)) {
    final lineStart = source.lastIndexOf('\n', m.start) + 1;
    final before = source.substring(lineStart, m.start).trimLeft();
    if (before.startsWith('//') || before.startsWith('*')) continue;
    var i = m.end;
    if (source[m.end - 1] == '(') {
      var depth = 1;
      while (depth > 0 && i < source.length) {
        if (source[i] == '(') depth++;
        if (source[i] == ')') depth--;
        i++;
      }
    }
    final line = '\n'.allMatches(source.substring(0, m.start)).length + 1;
    yield (line, source.substring(m.start, i));
  }
}

LocalPaper _paper({
  String id = 'paper_car',
  String name = 'Car insurance',
  String visibility = 'both',
  String owner = 'u_saba',
  String? endsOn = '2026-12-22',
  String kind = 'renews',
}) => LocalPaper(
  id: id,
  homeId: 'home_1',
  folderId: 'folder_insurance',
  name: name,
  ownerMemberId: owner,
  visibility: visibility,
  endsOn: endsOn,
  kind: kind,
  remindDaysJson: '[30,7]',
  detailsJson: jsonEncode({'insurer': 'Acko', 'policy_last4': '4417'}),
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

/// A phone lock that never opens (the person cancels the prompt).
class _ClosedLock implements DeviceLock {
  int prompts = 0;
  @override
  Future<bool> hasScreenLock() async => true;
  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return false;
  }
}

class _OpenLock implements DeviceLock {
  @override
  Future<bool> hasScreenLock() async => true;
  @override
  Future<bool> authenticate(String reason) async => true;
}

void main() {
  // ===========================================================================
  // (a) Logs, crash reports, analytics, the relay push
  // ===========================================================================
  group('(a) no mood, paper or export content in logs, crash reports or '
      'analytics', () {
    test('the Phase 8 folders make no log call at all', () {
      final hits = <String>[];
      for (final f in _phase8Files()) {
        for (final (line, c) in _logCalls(f.readAsStringSync())) {
          hits.add('${_path(f)}:$line $c');
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('no log call in the shared code Phase 8 changed interpolates a mood, '
        'paper or export field', () {
      // Every lib file outside the Phase 8 folders that Phase 8 changed
      // (git diff 6a0bc74^ -- lib), plus the notification folder.
      final files = <File>{
        ..._dartFiles('lib/features/notifications'),
        ..._dartFiles('lib/features/backup'),
        ..._dartFiles('lib/sync'),
        File('lib/features/app_shell.dart'),
        File('lib/features/auth/auth_gate.dart'),
        File('lib/features/home/create_home_screen.dart'),
        File('lib/features/home/home_controller.dart'),
        File('lib/features/lists/list_controller.dart'),
        File('lib/features/profile/delete_data_dialog.dart'),
        File('lib/features/profile/edit_profile_dialog.dart'),
      };
      final interp = RegExp(r'\$\{([^}]*)\}|\$(\w+)');
      final sensitive = RegExp(
        r'level|fine\b|feeling|good|attachment|mood|entry|paper|policy|'
        r'insurer|covers|detail|notes|bytes|cipher|plain|path|folder|'
        r'version|csv|zip|export|row|\bline\b|text|body|title|'
        r'(paper|folder|file|item|list|display)Name|^name$|\.name$',
        caseSensitive: false,
      );
      // `.name` on an enum (module, outcome, reason) is a fixed word.
      final enumName = RegExp(r'^(module|reason|result\.outcome)\.name$');
      final leaks = <String>[];
      for (final f in files.where((f) => f.existsSync())) {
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

    test('paper reminder scheduling logs a fixed line only', () {
      final src = File(
        'lib/features/notifications/notification_service.dart',
      ).readAsStringSync();
      expect(
        src,
        contains(
          "debugPrint('[NotificationService] A paper reminder was not "
          "scheduled')",
        ),
      );
      expect(
        src,
        contains("debugPrint('[NotificationService] Mood reminder not "
            "scheduled')"),
      );
    });

    test('no analytics or crash-report SDK ships, and no event logging or '
        'remote error hook exists', () {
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
        'instabug',
        'newrelic',
        'logger:',
        'talker',
      ]) {
        expect(pubspec.contains(sdk), isFalse, reason: sdk);
      }
      final call = RegExp(
        r'\b(logEvent|trackEvent|recordError|recordFlutterError|setCustomKey|'
        r'captureException|captureMessage)\(|FirebaseAnalytics|Crashlytics|'
        r'Sentry',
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

    test('Cove sends nothing from an export: no network call in the export '
        'code', () {
      final net = RegExp(
        r'package:http|package:supabase|Supabase|\.functions\.|HttpClient|'
        r'\.from\(|dispatch\(',
      );
      final hits = <String>[];
      for (final f in _dartFiles('lib/v3/more/export')) {
        for (final (i, l) in f.readAsLinesSync().indexed) {
          if (l.trimLeft().startsWith('//')) continue;
          if (net.hasMatch(l)) hits.add('${_path(f)}:${i + 1} $l');
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  });

  group('(a) the relay push for Phase 8 kinds carries ids, type and module '
      'only', () {
    final ts = File(
      'supabase/functions/notify-partner/index.ts',
    ).readAsStringSync();
    const phase8Kinds = [
      'mood_entry_saved',
      'mood_entry_withdrawn',
      'paper_saved',
      'paper_withdrawn',
    ];

    test('every Phase 8 kind is a silent sync on the relay, with no push '
        'line of its own', () {
      final start = ts.indexOf('export const SILENT_SYNC_EVENTS');
      final silent = ts.substring(start, ts.indexOf(']);', start));
      for (final type in phase8Kinds) {
        expect(silent.contains('"$type"'), isTrue, reason: type);
        expect(ts.contains('case "$type"'), isFalse, reason: type);
      }
    });

    test('the data-only push carries home_id, event_id, event_type and '
        'module only', () {
      final start = ts.indexOf('export function buildDataOnlyMessage');
      final end = ts.indexOf('export function buildLegacyMessage');
      final fn = ts.substring(start, end);
      final data = RegExp(r'data:\s*\{([^}]*)\}').firstMatch(fn)!.group(1)!;
      final keys = RegExp(
        r'(\w+):',
      ).allMatches(data).map((m) => m.group(1)).toSet();
      expect(keys, {'home_id', 'event_id', 'event_type', 'module'});
    });

    test('this phone stays silent for Phase 8 kinds too, even through a relay '
        'that predates the redeploy', () {
      for (final type in phase8Kinds) {
        expect(
          NotificationPipeline.unconditionallySilentEventTypes,
          contains(type),
          reason: type,
        );
        final copy = composeNotification(
          DecryptedEvent(
            id: 'e1',
            homeId: 'home_1',
            eventType: type,
            actorId: 'u_ancy',
            payload: const {
              'id': 'x',
              'name': 'Car insurance',
              'level': 4,
              'line': 'A long walk',
              'feelings': ['calm'],
            },
          ),
          NotificationContext(
            partnerName: 'Ancy',
            homeName: 'Our home',
            currencySymbol: '₹',
            today: DateTime(2026, 12, 4),
            viewerUserId: 'u_saba',
          ),
        );
        expect(copy, isNull, reason: type);
      }
    });
  });

  // ===========================================================================
  // (b) The notification list, exact bodies. Ancy confirms wording.
  // ===========================================================================
  group('(b) Phase 8 notifications: exact bodies (Ancy confirms wording)', () {
    test('paper runs out, shared: "<name> runs out in 30 days." and "... in '
        '7 days.", title "Documents"', () {
      final p = _paper();
      final n30 = composePaperReminder(paper: p, days: 30);
      final n7 = composePaperReminder(paper: p, days: 7);
      expect(n30.title, 'Documents');
      expect(n30.body, 'Car insurance runs out in 30 days.');
      expect(n7.body, 'Car insurance runs out in 7 days.');
      expect(n30.eventType, 'paper_reminder');
      expect(n30.groupKey, NotificationModule.home);
      // A paper that ends (not renews) says the same.
      expect(
        composePaperReminder(paper: _paper(kind: 'ends'), days: 30).body,
        'Car insurance runs out in 30 days.',
      );
      // Spaces around the name are dropped.
      expect(
        composePaperReminder(paper: _paper(name: '  Car insurance '), days: 7)
            .body,
        'Car insurance runs out in 7 days.',
      );
    });

    test('paper runs out, private: "A paper runs out in 30 days." and "... '
        'in 7 days.", never the name', () {
      final p = _paper(visibility: 'justOwner');
      final n30 = composePaperReminder(paper: p, days: 30);
      final n7 = composePaperReminder(paper: p, days: 7);
      expect(n30.title, 'Documents');
      expect(n30.body, 'A document runs out in 30 days.'); // V3.21s
      expect(n7.body, 'A document runs out in 7 days.');
      for (final n in [n30, n7]) {
        expect('${n.title} ${n.body}'.contains('Car'), isFalse);
        expect('${n.title} ${n.body}'.contains('4417'), isFalse);
      }
    });

    test('who gets a paper reminder: both of you for a shared paper, the '
        'owner only for a private one; 9 AM, 30 and 7 days before', () {
      final shared = _paper();
      final private = _paper(id: 'paper_will', visibility: 'justOwner');
      final now = DateTime(2026, 11, 1);
      List<PaperReminderPlan> plans(String viewer) => planPaperReminders(
        papers: [shared, private],
        viewerId: viewer,
        now: now,
      );
      final saba = plans('u_saba');
      final ancy = plans('u_ancy');
      expect(saba.map((p) => p.tag), [
        'paper_reminder_paper_car_30',
        'paper_reminder_paper_will_30',
        'paper_reminder_paper_car_7',
        'paper_reminder_paper_will_7',
      ]);
      expect(ancy.map((p) => p.tag), [
        'paper_reminder_paper_car_30',
        'paper_reminder_paper_car_7',
      ]);
      expect(saba.first.scheduledAt, DateTime(2026, 11, 22, 9));
      expect(saba[2].scheduledAt, DateTime(2026, 12, 15, 9));
      // The tap payload carries no paper detail, not even its id.
      for (final p in [...saba, ...ancy]) {
        expect(p.payload, const {'open': 'documents'});
      }
    });

    test('the mood reminder: title "End of day", body "How was today?", '
        'never anything from an entry', () {
      final n = composeMoodReminder(homeId: 'home_1');
      expect(n.title, 'End of day');
      expect(n.body, 'How was today?');
      expect(n.eventType, 'mood_reminder');
      // Its tap payload is fixed in the service.
      final src = File(
        'lib/features/notifications/notification_service.dart',
      ).readAsStringSync();
      expect(src, contains("payload: const <String, dynamic>{'open': 'mood'}"));
    });

    test('to-do notifications are the existing shared-list ones (Phase 8 '
        'adds none): "Ancy added Milk", "Ancy ticked off Milk — two left"', () {
      final ctx = NotificationContext(
        partnerName: 'Ancy',
        homeName: 'Our home',
        currencySymbol: '₹',
        today: DateTime(2026, 12, 4),
        viewerUserId: 'u_saba',
        untickedItemsLeft: 2,
      );
      NotificationCopy? compose(String type, Map<String, dynamic> p) =>
          composeNotification(
            DecryptedEvent(
              id: 'e1',
              homeId: 'home_1',
              eventType: type,
              actorId: 'u_ancy',
              payload: p,
            ),
            ctx,
          );
      final added = compose('list_item_added', {
        'title': 'Milk',
        'list_name': 'Groceries',
        'list_id': 'l1',
        'estimate_minutes': 5,
      })!;
      expect(added.title, 'Groceries');
      expect(added.body, 'Ancy added Milk');
      final ticked = compose('list_item_toggled', {
        'title': 'Milk',
        'list_name': 'Groceries',
        'list_id': 'l1',
        'is_completed': true,
      })!;
      expect(ticked.body, 'Ancy ticked off Milk — two left');
      // An estimate never shows in the words.
      expect('${added.body}${ticked.body}'.contains('min'), isFalse);
      // Unticked, edited (the estimate) and reordered stay silent.
      expect(
        compose('list_item_toggled', {'title': 'Milk', 'is_completed': false}),
        isNull,
      );
      for (final type in [
        'list_item_updated',
        'lists_reordered',
        'list_items_reordered',
      ]) {
        expect(compose(type, {'title': 'Milk'}), isNull, reason: type);
      }
    });

    test('the relay\'s legacy line for an added to-do names the actor only', () {
      final ts = File(
        'supabase/functions/notify-partner/index.ts',
      ).readAsStringSync();
      final lines = ts.split('\n');
      final i = lines.indexWhere((l) => l.contains('case "list_item_added"'));
      final next = lines[i + 1];
      expect(
        next,
        contains(
          r'body: `${actorName} added an item to your shared lists${homeContext}`',
        ),
      );
    });
  });

  // ===========================================================================
  // (c) Tone: no banned phrase in a Phase 8 string
  // ===========================================================================
  group('(c) no Phase 8 string says overdue, kept, fixed costs, went out, came '
      'in or The Nest', () {
    test('every string in the Phase 8 folders', () {
      final hits = <String>[];
      final allowedSeen = <String>{};
      for (final f in _phase8Files()) {
        for (final (i, l) in f.readAsLinesSync().indexed) {
          for (final s in _literalsOnLine(l)) {
            if (_allowedLiterals.contains('${_path(f)}|$s')) {
              allowedSeen.add('${_path(f)}|$s');
              continue;
            }
            for (final w in _bannedIn(s)) {
              hits.add('${_path(f)}:${i + 1} "$w" in "$s"');
            }
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
      // The allowance goes when the string goes.
      expect(allowedSeen, _allowedLiterals.difference(_laterAllowed));
    });

    test('"The Nest" appears in lib/v3 only in comments', () {
      final hits = <String>[];
      for (final f in _dartFiles('lib/v3')) {
        for (final (i, l) in f.readAsLinesSync().indexed) {
          for (final s in _literalsOnLine(l)) {
            if (s.toLowerCase().contains('the nest')) {
              hits.add('${_path(f)}:${i + 1} "$s"');
            }
          }
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('every string added to lib and notify-partner since Phase 8 began', () {
      final r = Process.runSync('git', [
        'diff',
        '--unified=0',
        '--no-color',
        _phase8Base,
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
          file = l.substring(4).replaceFirst('b/', '');
          continue;
        }
        if (!l.startsWith('+')) continue;
        added++;
        for (final s in _literalsOnLine(l.substring(1))) {
          if (_allowedLiterals.contains('$file|$s')) continue;
          for (final w in _bannedIn(s)) {
            hits.add('$file "$w" in "$s"');
          }
        }
      }
      expect(added, greaterThan(1000), reason: 'the Phase 8 diff was read');
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('the Phase 8 notification copy, as composed', () {
      final all = [
        composePaperReminder(paper: _paper(), days: 30),
        composePaperReminder(paper: _paper(visibility: 'justOwner'), days: 7),
        composeMoodReminder(),
      ];
      for (final n in all) {
        expect(_bannedIn('${n.title}\n${n.body}'), isEmpty, reason: n.body);
        expect('${n.title}${n.body}'.contains('₹'), isFalse);
      }
    });
  });

  // ===========================================================================
  // (d) The papers lock cannot be skipped
  // ===========================================================================
  group('(d) the papers lock: every entry point goes through the gate', () {
    const documentsWidgets = [
      'V3DocumentsPage',
      'V3FolderPage',
      'V3PaperView',
      'V3PaperItem',
      'V3PaperViewerPage',
      'V3AddPaperSheet',
    ];

    test('no deep-link, router or share-intent package ships', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final pkg in [
        'go_router',
        'auto_route',
        'beamer',
        // V3.10h: app_links is allowed for the invite link only; the next
        // test checks it can reach nothing but the join.
        'uni_links',
        'receive_sharing_intent',
        'share_handler',
        'flutter_sharing_intent',
        'quick_actions',
        'firebase_dynamic_links',
      ]) {
        expect(
          RegExp('^\\s+$pkg:', multiLine: true).hasMatch(pubspec),
          isFalse,
          reason: pkg,
        );
      }
    });

    test('V3.19d: share_plus only sends out, from the file viewer\'s Share', () {
      // It is outbound (the system share sheet); nothing receives a share.
      final users = [
        for (final f in _dartFiles('lib'))
          if (f.readAsStringSync().contains('package:share_plus/')) _path(f),
      ];
      expect(users, ['lib/v3/documents/paper_share.dart']);
      final src = File('lib/v3/documents/paper_share.dart').readAsStringSync();
      // The temporary copy goes when the sheet closes.
      expect(src, contains('finally {'));
      expect(src, contains('delete(recursive: true)'));
      for (final inbound in ['getInitial', 'ReceiveSharingIntent', 'getMediaStream']) {
        expect(src.contains(inbound), isFalse, reason: inbound);
      }
      final android = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(android.contains('android.intent.action.SEND'), isFalse, reason: 'Cove takes no shares in');
    });

    test('V3.10h: the only link into the app is the invite, and it can only '
        'open the join (never Documents or Mood)', () {
      final users = [
        for (final f in _dartFiles('lib'))
          if (f.readAsStringSync().contains('package:app_links/')) _path(f),
      ];
      expect(users, ['lib/v3/joining/invite_link_inbox.dart']);
      final inbox = File(
        'lib/v3/joining/invite_link_inbox.dart',
      ).readAsStringSync();
      // The inbox only keeps a join token; it opens no page itself.
      expect(inbox.contains('InviteLink.tokenFrom'), isTrue);
      expect(inbox.contains('Navigator'), isFalse);
      for (final w in [...documentsWidgets, 'Mood', 'Paper']) {
        expect(inbox.contains(w), isFalse, reason: w);
      }
      // The router pushes only the join or the "already in a home" page.
      final gate = File('lib/features/auth/auth_gate.dart').readAsStringSync();
      final router = gate.substring(gate.indexOf('class InviteLinkRouter'));
      final pushed = RegExp(r'\b(V3\w+Screen|V3\w+Page)\(')
          .allMatches(router)
          .map((m) => m.group(1))
          .toSet();
      expect(pushed, {'V3JoinScreen', 'V3InviteAlreadyHomeScreen'});
    });

    test('the app has no named routes: nothing opens a page by a link', () {
      final hits = <String>[];
      final named = RegExp(
        r'onGenerateRoute|onGenerateInitialRoutes|initialRoute:|\broutes:|'
        r'pushNamed|pushReplacementNamed|popAndPushNamed|restorablePushNamed|'
        r'MaterialApp\.router|routerConfig',
      );
      for (final f in _dartFiles('lib')) {
        for (final (i, l) in f.readAsLinesSync().indexed) {
          if (l.trimLeft().startsWith('//')) continue;
          if (named.hasMatch(l)) hits.add('${_path(f)}:${i + 1} $l');
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
      // The web preview switch in main.dart has no Documents preview.
      final main = File('lib/main.dart').readAsStringSync();
      for (final w in [...documentsWidgets, 'documents', 'paper', 'mood']) {
        expect(
          RegExp("case '$w'", caseSensitive: false).hasMatch(main),
          isFalse,
          reason: w,
        );
      }
    });

    test('AndroidManifest: no share target and no link into the app except '
        'the sign-in callback', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      // What can open the app; <queries> (text selection) is not an entry.
      final xml = manifest.substring(
        manifest.indexOf('<application'),
        manifest.indexOf('</application>'),
      );
      expect(xml.contains('android.intent.action.SEND'), isFalse);
      expect(xml.contains('android.intent.action.SEND_MULTIPLE'), isFalse);
      expect(xml.contains('android:mimeType'), isFalse);
      expect(xml.contains('android.intent.action.EDIT'), isFalse);
      expect(xml.contains('android.intent.action.PICK'), isFalse);
      expect(xml.contains('android.app.shortcuts'), isFalse);
      final schemes = RegExp(
        r'android:scheme="([^"]+)"',
      ).allMatches(xml).map((m) => m.group(1)).toSet();
      // V3.10h: cove://join is the invite link (the join only).
      expect(schemes, {'io.supabase.cove', 'cove'});
      final hosts = RegExp(
        r'android:host="([^"]+)"',
      ).allMatches(xml).map((m) => m.group(1)).toSet();
      expect(hosts, {'login-callback', 'join'});
      final actions = RegExp(
        r'<action android:name="([^"]+)"',
      ).allMatches(xml).map((m) => m.group(1)).toSet();
      expect(actions, {
        'android.intent.action.MAIN',
        'android.intent.action.VIEW',
        'FLUTTER_NOTIFICATION_CLICK',
        'es.antonborri.home_widget.action.LAUNCH',
        'android.appwidget.action.APPWIDGET_UPDATE',
        'android.appwidget.action.APPWIDGET_CONFIGURE',
        'es.antonborri.home_widget.action.BACKGROUND',
        // V3.21i: system broadcasts to a receiver that is not exported (the
        // scheduled-reminder boot receiver); no other app can send them.
        'android.intent.action.BOOT_COMPLETED',
        'android.intent.action.MY_PACKAGE_REPLACED',
        'android.intent.action.QUICKBOOT_POWERON',
        'com.htc.intent.action.QUICKBOOT_POWERON',
      });
      expect(
        RegExp(
          r'<receiver\s+android:exported="false"\s+android:name="com\.dexterous[^"]*ScheduledNotificationBootReceiver"',
        ).hasMatch(xml),
        isTrue,
      );
      // The sign-in callback goes to Supabase auth, never to a page.
      final authHits = <String>[];
      for (final f in _dartFiles('lib')) {
        final s = f.readAsStringSync();
        if (s.contains('login-callback')) authHits.add(_path(f));
      }
      expect(authHits, ['lib/features/auth/auth_controller.dart']);
    });

    test('home-screen widgets: no widget links to Documents, and the in-app '
        'handler knows no Documents target', () {
      final uris = <String>[];
      for (final f in Directory('android/app/src/main/kotlin')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.kt'))) {
        uris.addAll(
          RegExp(r'cove://widget/(\w+)')
              .allMatches(f.readAsStringSync())
              .map((m) => m.group(1)!),
        );
      }
      expect(uris.toSet(), {'slip', 'tick', 'ledger', 'resize', 'arc', 'sheet'});
      final shell = File('lib/features/app_shell.dart').readAsStringSync();
      final start = shell.indexOf('void _handleWidgetLaunchUri');
      final end = shell.indexOf('@override', start);
      final handler = shell.substring(start, end);
      final cases = RegExp(
        r"case '(\w+)':",
      ).allMatches(handler).map((m) => m.group(1)).toSet();
      expect(cases, {'arc', 'slip', 'sheet', 'ledger'});
      for (final w in [...documentsWidgets, 'documents', 'paper']) {
        expect(
          handler.toLowerCase().contains(w.toLowerCase()),
          isFalse,
          reason: w,
        );
      }
    });

    test('a paper reminder tap lands on Home, never on a Documents page', () {
      final copy = composePaperReminder(paper: _paper(), days: 30);
      expect(copy.groupKey, NotificationModule.home);
      final shell = File('lib/features/app_shell.dart').readAsStringSync();
      String body(String sig) {
        final s = shell.indexOf(sig);
        expect(s, greaterThanOrEqualTo(0), reason: sig);
        return shell.substring(s, shell.indexOf('\n  }\n', s));
      }

      final toModule = body('void _navigateToModule(');
      expect(toModule, contains('case NotificationModule.home:'));
      expect(toModule, contains("_handleSeatTap('home')"));
      final toPayload = body('void _navigateToPayload(');
      final dispatcher = File(
        'lib/features/notifications/notification_detail_dispatcher.dart',
      ).readAsStringSync();
      for (final src in [toModule, toPayload, dispatcher]) {
        for (final w in [...documentsWidgets, 'paper_reminder', 'documents']) {
          expect(src.contains(w), isFalse, reason: w);
        }
      }
    });

    test('only the More page, the Privacy page and the Home Documents widget '
        '(V3.12i) open Documents, through '
        'V3DocumentsPage.push; the folder, paper and viewer open only from '
        'inside Documents', () {
      final hits = <String>[];
      final ref = RegExp('\\b(${documentsWidgets.join('|')})\\b');
      for (final f in _dartFiles('lib')) {
        final p = _path(f);
        if (p.startsWith('lib/v3/documents/')) continue;
        for (final (i, l) in f.readAsLinesSync().indexed) {
          if (l.trimLeft().startsWith('//')) continue;
          if (l.trimLeft().startsWith('import ')) continue;
          for (final m in ref.allMatches(l)) {
            hits.add('$p:${i + 1} ${m.group(1)}');
          }
        }
      }
      final summary = hits
          .map((h) => '${h.split(':').first} ${h.split(' ').last}')
          .toSet();
      expect(summary, {
        'lib/v3/more/v3_more_page.dart V3DocumentsPage',
        'lib/v3/more/profile/v3_profile_pages.dart V3DocumentsPage',
        'lib/v3/home/widgets/documents_widget.dart V3DocumentsPage',
      }, reason: hits.join('\n'));
      for (final f in [
        'lib/v3/more/v3_more_page.dart',
        'lib/v3/more/profile/v3_profile_pages.dart',
        'lib/v3/home/widgets/documents_widget.dart',
      ]) {
        final src = File(f).readAsStringSync();
        expect(src.contains('V3DocumentsPage('), isFalse, reason: f);
        expect(src, contains('V3DocumentsPage.push('));
      }
    });

    test('every Documents page and the Add a paper sheet build behind '
        'V3DocumentsLockGate; paper bytes are read only behind it and by the '
        'export', () {
      for (final f in [
        'lib/v3/documents/v3_documents_page.dart',
        'lib/v3/documents/v3_paper_view.dart',
        'lib/v3/documents/v3_add_paper_sheet.dart',
      ]) {
        expect(
          File(f).readAsStringSync(),
          contains('V3DocumentsLockGate('),
          reason: f,
        );
      }
      // V3.19b: the folder deep link is the Documents page (and its gate).
      expect(
        File('lib/v3/documents/v3_folder_page.dart').readAsStringSync(),
        contains('=> V3DocumentsPage('),
      );
      // The paper page and its viewer each have a gate.
      expect(
        'V3DocumentsLockGate('
            .allMatches(
              File('lib/v3/documents/v3_paper_view.dart').readAsStringSync(),
            )
            .length,
        2,
      );
      final readers = <String>[
        for (final f in _dartFiles('lib'))
          if (!_path(f).endsWith('documents_providers.dart') &&
              f.readAsStringSync().contains('v3PaperFileStoreProvider'))
            _path(f),
      ];
      expect(readers.toSet(), {
        'lib/v3/documents/v3_paper_view.dart',
        'lib/v3/more/export/v3_export_sheet.dart',
      });
      // The export puts paper files in only when the lock is open.
      final sheet = File(
        'lib/v3/more/export/v3_export_sheet.dart',
      ).readAsStringSync();
      expect(
        sheet,
        // V3.20f: picking Papers is what asks for the files.
        contains(
          '_kinds.contains(ExportKind.papers) &&\n'
          '      ref.read(paperLockProvider) == PaperLockState.unlocked',
        ),
      );
    });

    // A page opened directly (as a deep link or a stray push would) shows
    // the gate and nothing of the papers while the lock stays shut.
    Future<_ClosedLock> pumpDirect(WidgetTester tester, Widget page) async {
      final lock = _ClosedLock();
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deviceLockProvider.overrideWithValue(lock),
            paperLockIsWebProvider.overrideWithValue(false),
            homeClockNowProvider.overrideWithValue(DateTime(2026, 12, 4)),
          ],
          child: MaterialApp(
            theme: CoveTheme.lightTheme,
            home: V3ToastHost(child: page),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return lock;
    }

    for (final (name, page, key) in <(String, Widget, Key)>[
      (
        'Documents',
        const V3DocumentsPage(hasBottomNav: false),
        V3DocumentsPage.pageKey,
      ),
      (
        'a folder',
        const V3FolderPage(folderId: 'folder_insurance', hasBottomNav: false),
        V3FolderPage.pageKey,
      ),
      (
        'a paper',
        paperSheetPreview('paper_car'),
        V3PaperView.pageKey,
      ),
      (
        'the viewer',
        const V3PaperViewerPage(versionId: 'v1', homeId: 'home_1', title: 'Car insurance'),
        V3PaperViewerPage.pageKey,
      ),
    ]) {
      testWidgets('$name opened directly asks for the lock and shows only '
          'the gate', (tester) async {
        final lock = await pumpDirect(tester, page);
        expect(lock.prompts, greaterThan(0));
        expect(find.byKey(V3DocumentsLockGate.gateKey), findsOneWidget);
        expect(find.byKey(key), findsNothing);
        expect(find.text(PaperLockCopy.lockedTitle), findsOneWidget);
      });
    }

    testWidgets('an unlock made in Export for the paper files ends with the '
        'sheet, so Documents asks again', (tester) async {
      final container = ProviderContainer(
        overrides: [
          deviceLockProvider.overrideWithValue(_OpenLock()),
          paperLockIsWebProvider.overrideWithValue(false),
          homeClockNowProvider.overrideWithValue(DateTime(2026, 12, 4)),
          v3ExportBuilderProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);
      await tester.binding.setSurfaceSize(const Size(393, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: CoveTheme.lightTheme,
            home: V3ToastHost(
              autoDismiss: false,
              child: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () => V3ExportSheet.show(context),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(container.read(paperLockProvider), PaperLockState.locked);
      await tester.ensureVisible(find.byKey(V3ExportSheet.filesKey));
      await tester.tap(find.byKey(V3ExportSheet.filesKey));
      await tester.pumpAndSettle();
      expect(find.text(ExportCopy.filesWarning), findsOneWidget);
      expect(container.read(paperLockProvider), PaperLockState.unlocked);
      Navigator.of(tester.element(find.byKey(V3ExportSheet.sheetKey))).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(V3ExportSheet.sheetKey), findsNothing);
      expect(container.read(paperLockProvider), PaperLockState.locked);
    });
  });
}
