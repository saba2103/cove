// V3.18j items 3 and 6: Phase 18 privacy, logs and wording (base f5473cd8,
// the alpha.8 release; everything after it is Phase 18). Open-ended: the
// diff runs from the base to the working tree until V3.18k pins it.
// (a) No string added in Phase 18 says "overdue", "kept" (except the exact
//     allowed strings), "fixed costs", "went out", "came in" or "The Nest".
// (b) Every new user-facing string is listed in
//     build/reports/V3.18j_wording.md under "Ancy confirms wording".
// (c) No file id, file name, path, size or byte reaches a log, analytics
//     event, crash report or exception message from anything new: Phase 18
//     adds no log call, its files log nothing, the storage client lets only
//     the small error enum out, and the reasons kept are short codes.
// (d) Nothing new is written outside `cove_private` and the transfers
//     table (plus the two "existing pass ran" flags the prompts ask for);
//     the table is in no backup and no export.
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/more/files/file_sync_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show StorageException;

const _base = 'f5473cd8'; // release 3.1.0-alpha.8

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

/// The files Phase 18 added or changed in lib (not generated).
List<String> _touchedFiles({bool addedOnly = false}) {
  final r = Process.runSync('git', [
    'diff',
    '--name-only',
    if (addedOnly) '--diff-filter=A',
    _base,
    '--',
    'lib',
  ]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return (r.stdout as String)
      .split('\n')
      .where((l) => l.endsWith('.dart') && !l.endsWith('.g.dart'))
      .toList();
}

/// The file sync code: everything that moves, places or removes a file.
const _fileSync = <String>[
  'lib/v3/more/files/file_sync_background.dart',
  'lib/v3/more/files/file_sync_providers.dart',
  'lib/v3/more/files/file_sync_service.dart',
  'lib/v3/more/files/file_sync_storage.dart',
  'lib/v3/more/files/file_transfer_line.dart',
  'lib/v3/more/files/file_transfers.dart',
  'lib/v3/documents/paper_file_downloads.dart',
  'lib/v3/documents/paper_file_uploads.dart',
  'lib/v3/more/mood/mood_file_sync.dart',
];

String _code(String src) => src
    .split('\n')
    .where((l) {
      final t = l.trimLeft();
      return !t.startsWith('//') && !t.startsWith('*');
    })
    .join('\n');

void main() {
  test('(a) no string added in Phase 18 uses a banned word', () {
    final added = _addedLines();
    expect(added.length, greaterThan(1000), reason: 'the Phase 18 diff was read');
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

  test('(b) every new user-facing string is listed in V3.18j_wording.md', () {
    final base = _baseLib();
    final pieces = {
      for (final p in _newPieces())
        if (!base.contains(p)) p,
    };
    expect(pieces, isNotEmpty, reason: 'the Phase 18 strings were read');
    final missing = [
      for (final p in pieces)
        if (!_wording.contains(p) && !_notCopy.contains(p)) p,
    ]..sort();
    expect(missing, isEmpty,
        reason: 'add to _wording and build/reports/V3.18j_wording.md:\n'
            '${missing.join('\n')}');
    for (final w in _wording) {
      expect(
        _banned.any((b) => RegExp('\\b${RegExp.escape(b)}\\b').hasMatch(w.toLowerCase())),
        isFalse,
        reason: w,
      );
    }
    final report = File('build/reports/V3.18j_wording.md');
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

  group('(c) no file id, name, path, size or byte in a log or an error', () {
    test('Phase 18 added no log, analytics or crash-report call', () {
      final hits = <String>[
        for (final (file, line) in _addedLines())
          if (!line.trimLeft().startsWith('//') &&
              !line.trimLeft().startsWith('*') &&
              _logCall.hasMatch(line))
            '$file: ${line.trim()}',
      ];
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('the file sync code logs nothing', () {
      for (final p in [..._fileSync, ..._touchedFiles(addedOnly: true)]) {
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

    test('no exception added in Phase 18 carries a value in its message', () {
      final hits = <String>[
        for (final (file, line) in _addedLines())
          if (RegExp(r'(Exception|Error)\([^)]*\$')
                  .hasMatch(line.replaceAll(r'${error.name}', '')) &&
              !line.trimLeft().startsWith('//'))
            '$file: ${line.trim()}',
      ];
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('the storage client throws only the small enum', () {
      final src = _code(File('lib/v3/more/files/file_sync_storage.dart').readAsStringSync());
      final throws = RegExp(r'throw\s+([^;]+);').allMatches(src).map((m) => m.group(1)!.trim());
      expect(throws, isNotEmpty);
      for (final t in throws) {
        expect(
          RegExp(r'^(const )?(FileSyncStorageException\((FileSyncError\.\w+|mapStorageError\(e\)|failNext\.removeAt\(0\))\)|_AlreadyThere\(\))$')
              .hasMatch(t),
          isTrue,
          reason: t,
        );
      }
      expect(FileSyncError.values.map((e) => e.name), [
        'offline',
        'notSignedIn',
        'tooBig',
        'noBucketOrRules',
        'serverBusy',
        'other',
      ]);
      for (final e in FileSyncError.values) {
        expect(FileSyncStorageException(e).toString(), 'FileSyncStorageException(${e.name})');
      }
      // A server error that names the object still leaves as the code only.
      final named = StorageException(
        'Object 7c1d/aaaa0000-0000-4000-8000-000000000001 not found',
        statusCode: '404',
      );
      final mapped = FileSyncStorageException(SupabaseFileSyncStorage.mapStorageError(named));
      expect(mapped.toString(), 'FileSyncStorageException(noBucketOrRules)');
    });

    test('the engine keeps short codes as reasons, never text', () {
      final src = _code(File('lib/v3/more/files/file_sync_service.dart').readAsStringSync());
      final calls = RegExp(r'markFailed\((.*)\);$', multiLine: true).allMatches(src).toList();
      expect(calls, hasLength(5));
      for (final m in RegExp(r'markFailed\(row\.fileId,\s*(.+)\);$', multiLine: true).allMatches(src)) {
        final arg = m.group(1)!.trim();
        expect(
          RegExp(r"^('[a-zA-Z_]+'|_code\(e\.error\)|isNoRoom\(e\) \? 'noRoom' : 'error')$").hasMatch(arg),
          isTrue,
          reason: arg,
        );
      }
    });

    test('the background task and the app start swallow errors silently', () {
      final bg = _code(File('lib/v3/more/files/file_sync_background.dart').readAsStringSync());
      expect(bg, contains('} catch (_) {'));
      expect(_logCalls(bg), isEmpty);
    });
  });

  group('(d) what is written, and where', () {
    test('the file sync code writes files only under the private root', () {
      final write = RegExp(
        r'writeAsBytes|writeAsString|openWrite|\.rename\(|\.copy\(|'
        r'getApplicationDocumentsDirectory|getTemporaryDirectory|'
        r'getApplicationSupportDirectory|getExternalStorageDirectory|'
        r'Directory\.systemTemp',
      );
      final allowed = <String, int>{
        // `_writeAtomically`: the temp file and its rename, both next to the
        // target, which is `moreFileAt(root, safeMoreRelativePath(rel))`.
        'lib/v3/more/files/file_sync_service.dart': 2,
      };
      for (final p in _fileSync) {
        final src = _code(File(p).readAsStringSync());
        final n = write.allMatches(src).length;
        expect(n, allowed[p] ?? 0, reason: p);
      }
      final engine = File('lib/v3/more/files/file_sync_service.dart').readAsStringSync();
      expect(engine, contains('final safe = safeMoreRelativePath(rel);'));
      expect(engine, contains('final target = moreFileAt(root, safe);'));
      expect(engine, contains("final tmp = File('\${target.path}.part');"));
    });

    test('the database writes of the file sync code touch only the transfers '
        'table and the file rows it places', () {
      final writes = RegExp(r'db\.(into|update|delete)\(\s*(?:db\.)?(\w+)\)');
      const allowed = {
        '_t',
        'localFileTransfers',
        'localPaperFiles',
        'localPaperVersions',
        'localMoodAttachments',
      };
      final seen = <String>{};
      for (final p in _fileSync) {
        for (final m in writes.allMatches(_code(File(p).readAsStringSync()))) {
          seen.add(m.group(2)!);
          expect(allowed, contains(m.group(2)), reason: '$p: ${m.group(0)}');
        }
      }
      expect(seen, contains('_t'));
      expect(
        RegExp(r'customStatement|customUpdate|customInsert').hasMatch(
          _fileSync.map((p) => _code(File(p).readAsStringSync())).join('\n'),
        ),
        isFalse,
      );
    });

    test('the only settings written are the two "existing pass ran" flags', () {
      final prefs = RegExp(r'\.set(Bool|String|Int|Double|StringList)\(\s*([^,]+),');
      final keys = <String>{
        for (final p in _fileSync)
          for (final m in prefs.allMatches(_code(File(p).readAsStringSync()))) m.group(2)!.trim(),
      };
      expect(keys, {'existingPassKey'});
      expect(
        File('lib/v3/documents/paper_file_uploads.dart').readAsStringSync(),
        contains("existingPassKey = 'cove_v3_18e_shared_paper_files_queued'"),
      );
      expect(
        File('lib/v3/more/mood/mood_file_sync.dart').readAsStringSync(),
        contains("existingPassKey = 'cove_v3_18g_shared_mood_files_queued'"),
      );
    });

    test('the transfers table is in no backup and no export', () {
      expect(AppDatabase.notBackedUpTables, {'local_file_transfers'});
      final backup = File('lib/features/backup/backup_snapshot_service.dart').readAsStringSync();
      expect(
        RegExp(r'notBackedUpTables\.contains\(name\)').allMatches(backup),
        hasLength(2),
        reason: 'skipped on export, emptied and never filled on restore',
      );
      final export = File('lib/v3/more/export/cove_export.dart').readAsStringSync();
      expect(export, isNot(contains('localFileTransfers')));
      expect(export, isNot(contains('local_file_transfers')));
      expect(export, isNot(contains('allTables')));
      // The Drive backup's files are the sealed files under the private
      // root; it never reads the table either.
      for (final f in Directory('lib/features/backup').listSync().whereType<File>()) {
        final src = f.readAsStringSync();
        expect(src.contains('localFileTransfers'), isFalse, reason: f.path);
      }
    });
  });
}

/// Every new or changed user-facing string of Phase 18 (V3.18i), each in
/// build/reports/V3.18j_wording.md under "Ancy confirms wording".
const _wording = <String>{
  // V3.18i, file transfer lines (PROPOSED, NO-FRAME).
  'Sending',
  "Couldn't send.",
  'Stays on this phone',
  // V3.18i, Mood privacy lines on a shared day (PROPOSED, NO-FRAME).
  'Only the two of you can see it.',
  'Up to 60 seconds. Only the two of you can hear it.',
  // V3.18i, Privacy page (PROPOSED, NO-FRAME).
  'Papers marked Both of you: the name, folder, dates, reminder and files',
  'Paper files on papers marked Just you',
  'Mood photos and voice notes on days only you see',
  // V3.18i, Delete everything and Leave (PROPOSED, NO-FRAME).
  'Some files could not be removed from the server while you were offline.',
  // V3.19b, an open folder's paper that has run out ("Ran out on" as the
  // old folder page had it; NO-FRAME).
  '· Ran out on',
  // V3.19c, Locked (692:46619) and No screen lock (692:46691).
  'Your papers are locked',
  'Unlock with your phone’s lock to see them.',
  'Not locked',
  'Set a screen lock first',
  'Your phone has no lock, so anyone holding it could open your papers.',
  'Set one in your phone’s settings, then come back.',
  'Open settings',
  // V3.19c, Edit folders (692:46528); the delete pop-up is NO-FRAME
  // (PROPOSED 5).
  '+ Add a folder',
  '1 folder',
  'Drag to reorder. A folder with papers asks where they go before it’s deleted.',
  'Delete this folder?',
  'Nothing in it.',
  'The last folder stays',
  // V3.19c, ran out, the file on the other phone (692:46763) and earlier
  // versions (692:46904).
  'RAN OUT ON',
  'This policy has ended.',
  'Add the new one so Cove reminds you next year.',
  '’s phone is online.',
  'Earlier versions',
  'The new one goes on top. This one moves to Earlier versions.',
  // V3.19c, History renamed Earlier versions (NO-FRAME lines).
  'Renew it, then add the new policy here. The old one moves to Earlier versions.',
  'Its earlier version goes too.',
  'earlier versions go too.',
  // V3.19d, Add a paper › Pages (692:46463); "One page." is PROPOSED.
  '+ Add a page',
  'pages, in this order. Drag to change it.',
  'One page.',
  'Pages,',
  // V3.19e, the product name (change 79) and an account with no
  // auto-debits (692:45081, the frame's words).
  'Accounts & cards',
  'Nothing leaves this account on its own. Pick it when you add a bill,',
  'an EMI or a SIP, and it shows up here.',
  // V3.19e, the passbooks and card faces (692:44630); the type follows
  // Pays from's Salary/Savings rule (PROPOSED). ", pay by" and
  // ". This cycle" are screen-reader only.
  'PASSBOOK',
  'A/c no.',
  'Salary account',
  'Savings account',
  'THIS CYCLE',
  'STATEMENT · PAY BY',
  ', pay by',
  '. This cycle',
  // V3.19f, Mood opens on insights; add today, delete, not enough yet.
  'How it felt',
  'Pause the voice note',
  'Pick a face first',
  'Play the voice note',
  'Recording stopped',
  'Save mood',
  'Stop recording',
  'Tap stop when you’re done. Up to 60 seconds.',
  'Tap × to take it off. The photo shows on the day, for both of',
  'Voice note saved. Play it, or tap × to record again.',
  'A face, a few words, three good things. It takes a minute.',
  'Delete today’s mood',
  'Delete today’s mood?',
  'Double tap to share it with',
  'Mood deleted',
  'NOT ENOUGH YET',
  'One more check-in and Cove shows how your week feels.',
  'One photo a day. It stays on this phone.',
  'One photo a day. Only you two see it.',
  'Saved ·',
  'THIS WEEK, MOSTLY',
  'The line and your good things go too.',
  'The line, the voice note and your good things go too.',
  'can change this.',
  'checked in:',
  'more check-ins and Cove shows how your week feels.',
  'won’t see it anymore.',
  '· Insights start after',
  '· this week',
  '’s, read only',
  // V3.19g, Mood shared by default with Just me (entry 48; the Just me
  // photo and voice lines are NO-FRAME, PROPOSED).
  'Off, so',
  'sees it once you save.',
  'can see it now',
  'Saved. Only you see it',
  'Tap × to take it off.',
  'Tap × to take it off. The photo shows on the day, for both',
  // V3.19h, To-do lists (entries 55 and 68; "That list already exists",
  // "Its to-dos go" and "Delete list, destructive" are PROPOSED).
  '12 done · archived 15 Nov 2025',
  'Archived lists keep everything on them. Bring one back any time.',
  'Both of you see it and can add to it.',
  'Bring back',
  'Delete list, destructive',
  'Diwali 2025',
  'HOW IT SHOWS',
  'Its 1 open to-do goes',
  'Its to-dos go',
  'Nothing archived yet',
  'See your lists',
  'That list already exists',
  'archived. Find it under Archived lists',
  'everything on it, and comes back any time.',
  'open to-dos go',
  // V3.19i, empty pages (entry 68) and More's day one (entry 55, 692:46500).
  'Add a card or an account',
  'Add your first paper',
  'Every day · 23-day streak',
  "Every day · 6:35 PM · Ancy's",
  'Nothing on the list yet',
  'Start with one small thing you want to do every day. Cove counts the streak.',
  "The jobs that come round, like the recycling or the dogs' dinner. One owner each, so nothing falls through.",
  // V3.18k, the release label only.
  '3.1.0-alpha.9',
  'Cove v3.1-alpha.9 (23) · Designed for Two',
};

/// New literals that never reach the screen: SQL, codes, the bucket name
/// and the exception's own text (the code only).
const _notCopy = <String>{
  'Ag 0', // V3.19a: the text a folder tab is measured with, never shown.
  'A folder with papers needs somewhere to move them.', // V3.19c: an ArgumentError.
  "(t.owner = 'mood' AND t.parent_id IN",
  "(t.owner = 'paper' AND t.parent_id IN",
  'AND t.received_at IS NULL AND (',
  'SELECT COALESCE(SUM(t.bytes), 0) AS total FROM local_file_transfers t',
  "WHERE t.direction = 'up' AND t.stored_at IS NOT NULL",
  'FileSyncStorageException(',
  'bad path',
  'badFile',
  'cove-files',
  'noRoom',
  'row-level security',
};
