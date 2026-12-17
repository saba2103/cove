// V3.19j item 5: Phase 19 data safety. Phase 19 adds no migration (schema
// stays v23). A realistic v23 phone (Phase 17's lived-in v22 phone opened once
// by v23, every paper file and Mood attachment sealed on disk where its row
// says, the Phase 18 first-run pass run so the transfers table is filled,
// plus a few rows a 3.1-alpha.9 phone holds: a paper that ran out, one due
// soon, a deleted one, Ancy's card and a stopped account) is copied, then
// opened by this build:
// 1. `user_version` stays 23 and `schemaVersion` is 23; every row of every
//    table and every file's bytes are identical (raw sqlite before and after).
// 2. Home's Documents and Mood widgets show the same figures as at alpha.9.
//    Method: (a) the figures are read from the real providers the widgets
//    watch, on both phones, at every Phase 17 clock and on every Mood day;
//    (b) each figure is checked against an independent oracle written here
//    from the rules as they were at alpha.9 (visibility, the 90-day "Coming
//    up" window, today's own face and the partner's shared face); and (c)
//    the code that computes them (the widget builders, the providers they
//    watch and the rule helpers) is checked to be the same text as at the
//    alpha.9 release commit bc36ebc4, so "before" and "after" run the same
//    code on the same data. Differences from the change log: none on these
//    two widgets (see the list at the end of `main`).
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_file_uploads.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/more_files.dart';
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../helpers/phase12_figures.dart';
import '../helpers/phase17_figures.dart';

const String _alpha9 = 'bc36ebc4'; // release: v3.1-alpha.9, the end of Phase 18

typedef _Dump = Map<String, List<String>>;

_Dump _rawDump(File file) {
  final db = raw.sqlite3.open(file.path);
  try {
    final tables = [
      for (final r in db.select(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name",
      ))
        r['name'] as String,
    ];
    return {
      for (final t in tables)
        t: [
          for (final r in db.select('SELECT * FROM "$t" ORDER BY rowid'))
            jsonEncode(r.values),
        ],
    };
  } finally {
    db.close();
  }
}

String _schemaSql(File file) {
  final db = raw.sqlite3.open(file.path);
  try {
    return db
        .select("SELECT type, name, sql FROM sqlite_master ORDER BY type, name")
        .map((r) => jsonEncode(r.values))
        .join('\n');
  } finally {
    db.close();
  }
}

int _userVersion(File file) {
  final db = raw.sqlite3.open(file.path);
  try {
    return db.select('PRAGMA user_version').first.values.first as int;
  } finally {
    db.close();
  }
}

Map<String, String> _filesUnder(Directory root) => {
      for (final f in root.listSync(recursive: true).whereType<File>())
        f.path.substring(root.path.length + 1): base64.encode(f.readAsBytesSync()),
    };

int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

/// Rows a 3.1-alpha.9 phone holds that the Phase 17 data has not: a paper
/// that ran out, one due in 12 days, a deleted one, Ancy's card and a
/// stopped account.
void _seedAlpha9Extras(File file) {
  final db = raw.sqlite3.open(file.path);
  final t = _sec(DateTime.utc(2026, 11, 1, 9));
  try {
    void paper(String id, String folder, String name, String owner, String vis,
        String? ends, {int? deleted}) {
      db.execute(
        'INSERT INTO local_papers (id, home_id, folder_id, name, owner_member_id, '
        'visibility, ends_on, kind, created_at, updated_at, deleted_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [id, p12Home, folder, name, owner, vis, ends, 'renews', t, t, deleted],
      );
    }

    paper('paper_ran_out', 'fold_1', 'Car insurance', p12Ancy, 'both', '2026-11-20');
    paper('paper_soon', 'fold_0', 'Health insurance', p12Saba, 'both', '2026-12-22');
    paper('paper_gone', 'fold_2', 'Old lease', p12Saba, 'both', '2026-12-15', deleted: t);
    db.execute(
      'INSERT INTO local_accounts (id, home_id, kind, nickname, last4, owner_user_id, '
      'statement_day, due_day, created_at, created_by, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      ['acc_ancy_card', p12Home, 'card', 'Amazon Pay', '7781', p12Ancy, 12, 2, t, p12Ancy, t],
    );
    db.execute(
      'INSERT INTO local_accounts (id, home_id, kind, nickname, last4, owner_user_id, '
      'created_at, created_by, updated_at, closed_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      ['acc_stopped', p12Home, 'bank', 'Old salary', '0042', p12Saba, t, p12Saba, t, t],
    );
  } finally {
    db.close();
  }
}

/// The source text of the declaration that starts with [head] in [src].
String _decl(String src, String head) {
  final lines = src.split('\n');
  final i = lines.indexWhere((l) => l.startsWith(head));
  expect(i, isNot(-1), reason: head);
  final out = <String>[];
  final block = lines[i].trimRight().endsWith('{');
  for (var j = i; j < lines.length; j++) {
    out.add(lines[j]);
    if (block ? (j > i && lines[j].startsWith('}')) : lines[j].trimRight().endsWith(';')) {
      break;
    }
  }
  return out.join('\n');
}

String _at(String rev, String path) {
  final r = Process.runSync('git', ['show', '$rev:$path']);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return r.stdout as String;
}

/// The code Home's Documents and Mood widgets read their figures through.
const Map<String, List<String>> _widgetCode = {
  'lib/v3/home/v3_home_more_widgets_data.dart': [
    'class V3MoodWidgetData',
    'V3MoodWidgetData buildMoodWidgetData(',
    'final v3MoodWidgetDataProvider',
    'class V3DocumentsWidgetData',
    'V3DocumentsWidgetData buildDocumentsWidgetData(',
    'final v3DocumentsWidgetDataProvider',
  ],
  'lib/v3/documents/papers_repository.dart': [
    'bool paperVisibleTo(',
    'List<LocalPaper> papersComingUp(',
    'String paperDateKey(',
  ],
  'lib/v3/documents/documents_copy.dart': [
    'int paperDaysLeft(',
    'String paperDateCaps(',
    'String paperDaysCaps(',
  ],
  'lib/v3/documents/documents_providers.dart': ['final v3PaperViewerIdProvider'],
  'lib/v3/more/more_page_providers.dart': [
    'final v3MorePapersProvider',
    'final v3MoreMoodEntriesProvider',
  ],
  'lib/v3/more/mood/mood_providers.dart': [
    'final v3MoodPeopleProvider',
    'final v3MoodEntriesProvider',
  ],
  'lib/v3/more/mood/mood_data.dart': [
    'bool moodHasLevel(',
    'String moodLevelName(',
    'String moodDateKey(',
  ],
};

/// The widget files themselves (layout and words).
const List<String> _widgetFiles = [
  'lib/v3/home/widgets/documents_widget.dart',
  'lib/v3/home/widgets/mood_widget.dart',
];

String _k(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The alpha.9 rules, written out independently of the app's code.
Map<String, Object?> _oracle(File file, String viewer, DateTime now) {
  final db = raw.sqlite3.open(file.path);
  try {
    final partner = viewer == p12Saba ? p12Ancy : p12Saba;
    final visible = db.select(
      "SELECT name, ends_on FROM local_papers WHERE deleted_at IS NULL "
      "AND (visibility = 'both' OR owner_member_id = ?)",
      [viewer],
    );
    final cutoff = _k(DateTime(now.year, now.month, now.day + 90));
    final soon = visible
        .where((r) => r['ends_on'] != null && (r['ends_on'] as String).compareTo(cutoff) <= 0)
        .toList()
      ..sort((a, b) {
        final c = (a['ends_on'] as String).compareTo(b['ends_on'] as String);
        return c != 0
            ? c
            : (a['name'] as String).toLowerCase().compareTo((b['name'] as String).toLowerCase());
      });
    int? level(String member, {bool sharedOnly = false}) {
      final rows = db.select(
        'SELECT level FROM local_mood_entries WHERE date = ? AND member_id = ? '
        '${sharedOnly ? 'AND is_shared = 1 ' : ''}AND level BETWEEN 1 AND 5',
        [_k(now), member],
      );
      return rows.isEmpty ? null : rows.first['level'] as int;
    }

    return {
      'papers': visible.length,
      'dueSoon': soon.length,
      'next': soon.isEmpty ? null : soon.first['name'],
      'nextDate': soon.isEmpty ? null : soon.first['ends_on'],
      'myLevel': level(viewer),
      'partnerLevel': level(partner, sharedOnly: true),
    };
  } finally {
    db.close();
  }
}

Future<Map<String, Object?>> _widgets(File file, String viewer, DateTime now) async {
  final db = AppDatabase(NativeDatabase(file));
  final c = await phase12Container(db, now, onAncyPhone: viewer == p12Ancy);
  c.listen(v3DocumentsWidgetDataProvider, (_, _) {});
  c.listen(v3MoodWidgetDataProvider, (_, _) {});
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
  final d = c.read(v3DocumentsWidgetDataProvider)!;
  final m = c.read(v3MoodWidgetDataProvider)!;
  c.dispose();
  await db.close();
  return {
    'papers': d.papers,
    'dueSoon': d.dueSoon,
    'next': d.nextName,
    'nextDate': d.nextDate == null ? null : _k(d.nextDate!),
    'myLevel': m.myLevel,
    'partnerLevel': m.partnerLevel,
    'documentsLine': d.line,
    'documentsLabel': d.label,
    'moodLine': m.line,
    'moodLabel': m.label,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  late Directory root;
  late File v23;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v319j_data_');
    root = Directory('${dir.path}/cove_private')..createSync();
    final v22 = await phase17V22File(dir, 'v22.sqlite');

    // Opened once by the alpha.9 schema (v23), as on a 3.1-alpha.9 phone.
    final first = AppDatabase(NativeDatabase(v22));
    await first.customSelect('SELECT 1;').get();
    expect(first.schemaVersion, 25);
    await first.close();
    expect(_userVersion(v22), 25);
    _seedAlpha9Extras(v22);

    // Every file the rows name is on disk, sealed.
    final keys = HomeKeyStore();
    final homeKey = Uint8List.fromList(List<int>.generate(32, (i) => i * 7 % 256));
    await keys.saveKey(p12Home, homeKey);
    final fileKey = PaperCrypto.fileKey(homeKey);
    final r = Random(19);
    final rdb = raw.sqlite3.open(v22.path);
    final paths = [
      for (final row in rdb.select('SELECT local_path FROM local_paper_files'))
        row['local_path'] as String,
      for (final row in rdb.select('SELECT local_path FROM local_mood_attachments'))
        row['local_path'] as String,
    ];
    rdb.close();
    for (final p in paths) {
      final f = moreFileAt(root, safeMoreRelativePath(p)!);
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(PaperCrypto.seal(
        fileKey,
        List<int>.generate(2000 + r.nextInt(3000), (_) => r.nextInt(256)),
      ));
    }

    // The Phase 18 first-run pass has run on Saba's phone: the transfers
    // table holds her shared files, as on a real alpha.9 phone.
    final db = AppDatabase(NativeDatabase(v22));
    final transfers = FileTransfers(db);
    final prefs = await SharedPreferences.getInstance();
    await PaperFileUploads(
      db: db,
      transfers: transfers,
      store: PaperFileStore(db: db, keyStore: keys, root: () async => root),
      viewerId: () => p12Saba,
    ).queueExistingOnce(prefs: prefs);
    await MoodFileUploads(
      db: db,
      transfers: transfers,
      root: () async => root,
      viewerId: () => p12Saba,
      vault: MoodFileVault(keyStore: keys, root: () async => root),
    ).queueExistingOnce(prefs: prefs);
    await db.close();

    // The copy this build opens.
    v23 = v22.copySync('${dir.path}/v23.sqlite');
  });

  tearDownAll(() => dir.delete(recursive: true));

  test('a realistic v23 phone opens with no migration: every row and every '
      'file where it was', () async {
    expect(_userVersion(v23), 25);
    final before = _rawDump(v23);
    final schemaBefore = _schemaSql(v23);
    final filesBefore = _filesUnder(root);
    // Realistic: the areas Phase 19 touches all hold data.
    expect(before['local_papers'], hasLength(15));
    expect(before['local_doc_folders'], hasLength(8));
    expect(before['local_paper_files'], hasLength(24));
    expect(before['local_mood_entries'], hasLength(90));
    expect(before['local_mood_attachments'], hasLength(56));
    expect(before['local_lists'], hasLength(5));
    expect(before['local_list_items'], hasLength(180));
    expect(before['local_accounts'], hasLength(5));
    expect(before['local_file_transfers'], hasLength(22));
    expect(filesBefore, hasLength(80));

    final db = AppDatabase(NativeDatabase(v23));
    expect(db.schemaVersion, 25, reason: 'Phase 19 adds no migration');
    // Read the tables Phase 19's pages read, through drift.
    expect(await db.select(db.localPapers).get(), hasLength(15));
    expect(await db.select(db.localMoodEntries).get(), hasLength(90));
    expect(await db.select(db.localLists).get(), hasLength(5));
    expect(await db.select(db.localAccounts).get(), hasLength(5));
    await db.close();

    expect(_userVersion(v23), 25);
    expect(_schemaSql(v23), schemaBefore);
    final after = _rawDump(v23);
    expect(after.keys, before.keys);
    for (final t in before.keys) {
      expect(after[t], before[t], reason: t);
    }
    expect(_filesUnder(root), filesBefore);

    File('build/reports/V3.19j_data_tables.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({for (final e in after.entries) e.key: e.value.length}));
  });

  test('the code behind Home\'s Documents and Mood widgets is the same as at '
      'alpha.9', () {
    for (final e in _widgetCode.entries) {
      final then = _at(_alpha9, e.key);
      // V3.21s: "Add a document", not "Add a paper", is the only change.
      final now = File(e.key).readAsStringSync().replaceAll('Add a document', 'Add a paper');
      for (final head in e.value) {
        expect(_decl(now, head), _decl(then, head), reason: '${e.key}: $head');
      }
    }
    for (final f in _widgetFiles) {
      // V3.21g: "documents", not "papers", is the only change allowed.
      final now = File(f)
          .readAsStringSync()
          .replaceAll("'document' : 'documents'", "'paper' : 'papers'")
          .replaceAll('Add a document', 'Add a paper');
      expect(now, _at(_alpha9, f), reason: f);
    }
  });

  test('Home\'s Documents and Mood widgets show the alpha.9 figures on both '
      'phones', () async {
    // Every Phase 17 clock, plus every Mood day in the data at 9 pm, plus a
    // day each side of the 90-day window of the papers due soon.
    final rdb = raw.sqlite3.open(v23.path);
    final moodDays = [
      for (final r in rdb.select('SELECT DISTINCT date FROM local_mood_entries ORDER BY date'))
        DateTime.parse(r['date'] as String).add(const Duration(hours: 21)),
    ];
    rdb.close();
    final clocks = <DateTime>[
      ...p17Clocks,
      ...moodDays,
      DateTime(2026, 8, 21, 9), // 91 days before Car insurance runs out: none due
      DateTime(2026, 8, 22, 9), // 90 days before: due
      DateTime(2027, 1, 2, 9), // paper_0 ran out yesterday (still counted)
    ];
    final report = StringBuffer('when | phone | papers | due soon | next | mine | partner\n');
    var withPartnerFace = 0;
    var withMine = 0;
    var withDue = 0;
    for (final now in clocks) {
      for (final viewer in [p12Saba, p12Ancy]) {
        final got = await _widgets(v23, viewer, now);
        final want = _oracle(v23, viewer, now);
        for (final k in want.keys) {
          expect(got[k], want[k], reason: '$viewer at $now: $k');
        }
        if (got['partnerLevel'] != null) withPartnerFace++;
        if (got['myLevel'] != null) withMine++;
        if ((got['dueSoon'] as int) > 0) withDue++;
        report.writeln('${now.toIso8601String()} | $viewer | ${got['papers']} | '
            '${got['dueSoon']} | ${got['next']} ${got['nextDate']} | '
            '${got['myLevel']} | ${got['partnerLevel']} | '
            '${got['documentsLine']} / ${got['documentsLabel']} | '
            '${got['moodLine']} / ${got['moodLabel']}');
      }
    }
    // The figures exercised every branch: a partner's shared face, a hidden
    // "Just me" day, due papers and none.
    expect(withPartnerFace, greaterThan(0));
    expect(withMine, greaterThan(withPartnerFace));
    expect(withDue, greaterThan(0));
    expect(withDue, lessThan(clocks.length * 2));

    // Fixed points (hand-checked against the data): 10 Dec 2026 at noon.
    final saba = await _widgets(v23, p12Saba, DateTime(2026, 12, 10, 12));
    final ancy = await _widgets(v23, p12Ancy, DateTime(2026, 12, 10, 12));
    // Saba sees the 10 shared papers and her own 2 "Just you" ones; the
    // deleted paper never counts.
    expect(saba['papers'], 12);
    expect(ancy['papers'], 12);
    // Due soon on Saba's phone: Car insurance (ran out 20 Nov), Health
    // insurance (22 Dec) and her own "Just you" Paper 0 (1 Jan); Ancy does
    // not see Saba's private paper.
    expect(saba['dueSoon'], 3);
    expect(saba['next'], 'Car insurance');
    expect(ancy['dueSoon'], 2);
    expect(saba['documentsLabel'], 'Car insurance RAN OUT');
    // 3 Dec is a shared day for both, 1 Dec a "Just me" day for both.
    final shared = await _widgets(v23, p12Saba, DateTime(2026, 12, 3, 21));
    expect([shared['myLevel'], shared['partnerLevel']], [4, 4]);
    final justMe = await _widgets(v23, p12Ancy, DateTime(2026, 12, 1, 21));
    expect([justMe['myLevel'], justMe['partnerLevel']], [2, null]);

    File('build/reports/V3.19j_home_widgets.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(report.toString());
  });

  // Differences the change log asks for on these two widgets: none.
  // - Entry 48 (Mood shared by default) changes new entries only (PROPOSED
  //   1); every saved entry keeps its `is_shared`, which the row check above
  //   proves, so the partner's face shows on exactly the same days.
  // - Entry 03 / V3.19a's "19 papers · 3 due" is the Documents page header
  //   (its own urgent window, `kPaperUrgentDays`); Home's widget keeps the
  //   90-day "Coming up" rule.
  // - V3.19g's "just you" (was "only you") is the Mood page's saved line,
  //   not the widget.
}
