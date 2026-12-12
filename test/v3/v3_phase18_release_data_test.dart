// V3.18j item 5: Phase 18 data safety. A copy of the realistic v22 phone
// (Phase 17's, `test/helpers/phase17_figures.dart`, with every paper file and
// Mood attachment sealed on disk where its row says) upgrades to v23 with
// nothing lost: every row of every table and every file is where it was, and
// the new transfers table is empty. Then the first-run pass (PROPOSED 2)
// queues exactly the viewer's shared papers' files and shared days'
// attachments, never a "Just you" paper or a "Just me" day, and runs once.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_file_uploads.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/more_files.dart';
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../helpers/phase12_figures.dart';
import '../helpers/phase17_figures.dart';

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

/// What the pass should queue on [viewer]'s phone, read straight from SQL.
Future<Map<String, int>> _expected(AppDatabase db, String viewer) async {
  Future<int> n(String sql) async => (await db
          .customSelect(sql, variables: [Variable.withString(viewer)])
          .getSingle())
      .read<int>('n');
  return {
    'papers shared': await n(
        "SELECT COUNT(*) AS n FROM local_papers WHERE visibility = 'both' "
        'AND deleted_at IS NULL AND owner_member_id = ?'),
    'files queued': await n(
        'SELECT COUNT(*) AS n FROM local_paper_files f JOIN local_paper_versions v '
        'ON v.id = f.version_id JOIN local_papers p ON p.id = v.paper_id '
        "WHERE p.visibility = 'both' AND p.deleted_at IS NULL AND p.owner_member_id = ?"),
    'entries shared': await n(
        'SELECT COUNT(*) AS n FROM local_mood_entries WHERE is_shared = 1 AND member_id = ?'),
    'attachments queued': await n(
        'SELECT COUNT(*) AS n FROM local_mood_attachments a JOIN local_mood_entries e '
        'ON e.id = a.entry_id WHERE e.is_shared = 1 AND e.member_id = ?'),
    'attachments skipped as Just me': await n(
        'SELECT COUNT(*) AS n FROM local_mood_attachments a JOIN local_mood_entries e '
        'ON e.id = a.entry_id WHERE e.is_shared = 0 AND e.member_id = ?'),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  late Directory root;
  late File v22;
  late HomeKeyStore keys;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v318j_data_');
    addTearDown(() => dir.delete(recursive: true));
    root = Directory('${dir.path}/cove_private')..createSync();
    v22 = await phase17V22File(dir, 'v22.sqlite');
    keys = HomeKeyStore();
    final homeKey = Uint8List.fromList(List<int>.generate(32, (i) => i * 7 % 256));
    await keys.saveKey(p12Home, homeKey);

    // Every file the rows name is on disk, sealed, as on a 3.1-alpha.8 phone.
    final fileKey = PaperCrypto.fileKey(homeKey);
    final r = Random(18);
    final db = raw.sqlite3.open(v22.path);
    final paths = [
      for (final row in db.select('SELECT local_path FROM local_paper_files'))
        row['local_path'] as String,
      for (final row in db.select('SELECT local_path FROM local_mood_attachments'))
        row['local_path'] as String,
    ];
    db.close();
    for (final p in paths) {
      final rel = safeMoreRelativePath(p);
      expect(rel, isNotNull, reason: p);
      final f = moreFileAt(root, rel!);
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(PaperCrypto.seal(
        fileKey,
        List<int>.generate(2000 + r.nextInt(3000), (_) => r.nextInt(256)),
      ));
    }
  });

  test('v22 upgrades to v23: every row and every file where it was, the '
      'transfers table empty', () async {
    expect(_userVersion(v22), 22);
    final before = _rawDump(v22);
    final filesBefore = _filesUnder(root);
    expect(before, isNot(contains('local_file_transfers')));
    expect(before['local_papers'], hasLength(greaterThanOrEqualTo(12)));
    expect(before['local_paper_files'], hasLength(greaterThanOrEqualTo(24)));
    expect(before['local_mood_attachments'], hasLength(greaterThanOrEqualTo(50)));

    final db = AppDatabase(NativeDatabase(v22));
    await db.customSelect('SELECT 1;').get();
    expect(db.schemaVersion, 24);
    expect(await db.select(db.localFileTransfers).get(), isEmpty);
    await db.close();

    expect(_userVersion(v22), 24);
    final after = _rawDump(v22);
    expect(after.keys.toSet().difference(before.keys.toSet()), {'local_file_transfers', 'local_unshared_entries'});
    for (final t in before.keys) {
      expect(after[t], before[t], reason: t);
    }
    expect(_filesUnder(root), filesBefore);
  });

  for (final viewer in [p12Saba, p12Ancy]) {
    test('the first-run pass on $viewer\'s phone queues the right files, once',
        () async {
      final db = AppDatabase(NativeDatabase(v22));
      addTearDown(db.close);
      final transfers = FileTransfers(db);
      final paperPass = PaperFileUploads(
        db: db,
        transfers: transfers,
        store: PaperFileStore(db: db, keyStore: keys, root: () async => root),
        viewerId: () => viewer,
      );
      final moodPass = MoodFileUploads(
        db: db,
        transfers: transfers,
        root: () async => root,
        viewerId: () => viewer,
        vault: MoodFileVault(keyStore: keys, root: () async => root),
      );
      final expected = await _expected(db, viewer);
      final rowsBefore = _rawDump(v22)..remove('local_file_transfers');
      final filesBefore = _filesUnder(root);
      final prefs = await SharedPreferences.getInstance();

      expect(await paperPass.queueExistingOnce(prefs: prefs), isTrue);
      expect(await moodPass.queueExistingOnce(prefs: prefs), isTrue);
      final rows = await db.select(db.localFileTransfers).get();
      final paperRows = rows.where((r) => r.owner == FileTransferOwner.paper);
      final moodRows = rows.where((r) => r.owner == FileTransferOwner.mood);
      final got = {
        'papers shared': paperRows.map((r) => r.parentId).toSet().length,
        'files queued': paperRows.length,
        'entries shared': expected['entries shared']!,
        'attachments queued': moodRows.length,
        'attachments skipped as Just me': expected['attachments skipped as Just me']!,
      };
      expect(got, expected);
      expect(moodRows.map((r) => r.parentId).toSet(), hasLength(expected['entries shared']!),
          reason: 'every shared day here has a photo');
      // The realistic phone's figures (reported in V3.18j.md).
      expect(got, {
        'papers shared': 4,
        'files queued': 8,
        'entries shared': 12,
        'attachments queued': 14,
        'attachments skipped as Just me': 14,
      });
      expect(rows.every((r) => r.direction == FileTransferDirection.up), isTrue);
      expect(rows.every((r) => r.state == FileTransferState.waiting), isTrue);

      // Never a "Just you" paper, another person's paper, or a "Just me" day.
      for (final r in paperRows) {
        final p = await (db.select(db.localPapers)..where((t) => t.id.equals(r.parentId)))
            .getSingle();
        expect(p.visibility, 'both');
        expect(p.ownerMemberId, viewer);
      }
      for (final r in moodRows) {
        final e = await (db.select(db.localMoodEntries)
              ..where((t) => t.id.equals(r.parentId)))
            .getSingle();
        expect(e.isShared, isTrue);
        expect(e.memberId, viewer);
      }

      // Once: a second start adds nothing.
      expect(await paperPass.queueExistingOnce(prefs: prefs), isFalse);
      expect(await moodPass.queueExistingOnce(prefs: prefs), isFalse);
      expect(await db.select(db.localFileTransfers).get(), hasLength(rows.length));

      // The pass changed no other row and no file.
      final rowsAfter = _rawDump(v22)..remove('local_file_transfers');
      expect(rowsAfter, rowsBefore);
      expect(_filesUnder(root), filesBefore);

      File('build/reports/V3.18j_counts_$viewer.json')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(jsonEncode(got));
    });
  }
}
