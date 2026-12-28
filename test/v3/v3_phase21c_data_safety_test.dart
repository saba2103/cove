// V3.21ac item 4: data safety for Phase 21c (schema stays v25).
// 1. A copy of a realistic v25 phone (the V3.21k v24 phone, `phase21V24File`,
//    which this build opens at v25) opens on this build with nothing lost:
//    every row of every table, the schema and every file the same; a second
//    open changes nothing.
// 2. Backup and restore round-trip: export, seal (fast KDF), open, restore
//    onto a fresh phone with a fresh key store; every backed-up table equal
//    row for row, the key equal, and a second export equal to the first.
// 3. Export (CSV, zip with and without document files, PDF) is unchanged
//    against alpha.13 (3c5f4e5c): `test/helpers/phase21c_export_capture.dart`
//    was run, unchanged, in a temporary detached worktree of 3c5f4e5c and
//    wrote `test/v3/fixtures/phase21c_export_alpha13.json`; the same capture
//    runs here on this build. The one intended Phase 21c change (V3.21y: a
//    document whose name is empty or unsafe is "Document", not "Paper", in
//    the zip) cannot show in that fixture (every name there is safe) and is
//    checked on its own.
//
// To rewrite the fixture: `git worktree add --detach /tmp/cove_alpha13
// 3c5f4e5c`, `flutter pub get --offline` there, copy `.dart_tool/
// native_assets.yaml` (pdfium) and the capture helper in, add a test that
// writes `{'commit', 'now', 'capture', 'export'}` as test 3 reads them, run
// it, copy the JSON here, then `git worktree remove --force /tmp/cove_alpha13`.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../helpers/phase12_figures.dart' show p12Home, p12Saba;
import '../helpers/phase21c_export_capture.dart';
import 'v3_phase21_release_data_test.dart' show phase21V24File;

final StringBuffer _report = StringBuffer();

Map<String, List<String>> _rawDump(File file) {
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
            jsonEncode(r.values.map((v) => v is List<int> ? base64.encode(v) : v).toList()),
        ],
    };
  } finally {
    db.close();
  }
}

List<String> _schema(File file) {
  final db = raw.sqlite3.open(file.path);
  try {
    return [
      for (final r in db.select('SELECT type, name, tbl_name, sql FROM sqlite_master ORDER BY type, name'))
        jsonEncode(r.values),
    ];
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
    f.path.substring(root.path.length): base64.encode(f.readAsBytesSync()),
};

int _rows(Map<String, List<String>> dump) =>
    dump.values.fold(0, (n, rows) => n + rows.length);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  late Directory root;
  late File v25;
  late Map<String, List<String>> v25Rows;
  late List<String> v25Schema;
  late Map<String, String> v25Files;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v321ac_data_');
    root = Directory('${dir.path}/cove_private')..createSync();
    v25 = await phase21V24File(dir, root, 'v25.sqlite');
    expect(_userVersion(v25), 25, reason: 'this build opened it at v25');
    v25Rows = _rawDump(v25);
    v25Schema = _schema(v25);
    v25Files = _filesUnder(root);
  });

  tearDownAll(() async {
    File('build/reports/V3.21ac_real_data.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('V3.21ac data safety (realistic v25 phone, '
          'this build vs alpha.13 3c5f4e5c)\n\n$_report');
    await dir.delete(recursive: true);
  });

  test('1. a realistic v25 phone opens on this build: nothing lost, schema '
      'stays v25, a second open changes nothing', () async {
    // Realistic: every area holds data.
    expect(v25Rows['local_expenses']!.length, greaterThan(400));
    expect(v25Rows['local_saving_entries'], isNotEmpty);
    expect(v25Rows['local_habit_checkins'], isNotEmpty);
    expect(v25Rows['local_papers'], hasLength(15));
    expect(v25Rows['local_paper_files'], hasLength(24));
    expect(v25Rows['local_mood_entries'], hasLength(90));
    expect(v25Rows['local_mood_attachments'], hasLength(56));
    expect(v25Rows['local_accounts'], hasLength(5));
    expect(v25Rows['local_activity_events']!.length, greaterThanOrEqualTo(90));
    expect(v25Files, hasLength(80));

    final copy = v25.copySync('${dir.path}/open.sqlite');
    final db = AppDatabase(NativeDatabase(copy));
    expect(db.schemaVersion, 25, reason: 'Phase 21c adds no column or table');
    expect(await db.select(db.localExpenses).get(),
        hasLength(v25Rows['local_expenses']!.length));
    expect(await db.select(db.localPapers).get(), hasLength(15));
    await db.close();
    expect(_userVersion(copy), 25);
    expect(_schema(copy), v25Schema);
    expect(_rawDump(copy), v25Rows);
    expect(_filesUnder(root), v25Files);

    final again = AppDatabase(NativeDatabase(copy));
    await again.customSelect('SELECT 1;').get();
    await again.close();
    expect(_userVersion(copy), 25);
    expect(_schema(copy), v25Schema);
    expect(_rawDump(copy), v25Rows);
    expect(_filesUnder(root), v25Files);
    _report
      ..writeln('== 1. v25 opens on this build ==')
      ..writeln('user_version 25 before and after; ${v25Rows.length} tables, '
          '${_rows(v25Rows)} rows, schema (${v25Schema.length} objects) and '
          '${v25Files.length} files identical; second open changes nothing')
      ..writeln();
  });

  test('2. Backup and restore round-trip onto a fresh phone', () async {
    final copy = v25.copySync('${dir.path}/backup_src.sqlite');
    final srcKeys = HomeKeyStore();
    await srcKeys.saveKey(p12Home, phase21cHomeKey());
    final src = AppDatabase(NativeDatabase(copy));
    final srcService = BackupSnapshotService(
      db: src,
      keyStore: srcKeys,
      filesRoot: () async => root,
    );
    final payload = await srcService.export();
    await src.close();
    expect(payload['schemaVersion'], 25);
    expect((payload['homeKeys'] as Map).keys, [p12Home]);

    final kdf = BackupKdfParams(
      salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
      memoryKiB: 64,
      iterations: 1,
      parallelism: 1,
    );
    const passphrase = 'correct-horse-battery-staple';
    final sealed = BackupCrypto.seal(
      payload: payload,
      kek: await BackupCrypto.deriveKey(passphrase, kdf),
      kdf: kdf,
      schemaVersion: AppDatabase.currentSchemaVersion,
      appVersion: '3.1.0-alpha.14+28',
    );
    final opened = await BackupCrypto.open(envelopeBytes: sealed, passphrase: passphrase);
    expect(opened.envelope.schemaVersion, 25);

    // A fresh phone: empty key store, empty database.
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final dstFile = File('${dir.path}/restored.sqlite');
    final dst = AppDatabase(NativeDatabase(dstFile));
    final dstKeys = HomeKeyStore();
    expect(await dstKeys.getAllHomeIds(), isEmpty);
    final dstService = BackupSnapshotService(
      db: dst,
      keyStore: dstKeys,
      filesRoot: () async => root,
    );
    await dstService.restore(opened.payload);
    expect(await dstKeys.getKey(p12Home), phase21cHomeKey());
    final second = await dstService.export();
    await dst.close();

    // The payload has no generated timestamp. Everything but the tables is
    // equal as it is.
    for (final k in payload.keys.where((k) => k != 'tables')) {
      expect(jsonEncode(second[k]), jsonEncode(payload[k]), reason: k);
    }
    // Tables: row for row, column for column. The only values allowed to
    // differ are the v20 back-fills every restore runs (V3.7a, unchanged
    // since alpha.13; v3_phase10_release_data_test accepts the same): an
    // empty routine-event frequency is filled from its routine's days (and
    // that event is shown on the calendar), an empty habit start date is
    // filled. Filled, never overwritten: nothing is lost.
    final a = (payload['tables'] as Map).cast<String, dynamic>();
    final b = (second['tables'] as Map).cast<String, dynamic>();
    expect(b.keys, a.keys);
    var rows = 0;
    final filled = <String, int>{};
    for (final t in a.keys) {
      final before = (a[t] as List).cast<Map>();
      final after = (b[t] as List).cast<Map>();
      expect(after.length, before.length, reason: t);
      rows += before.length;
      for (var i = 0; i < before.length; i++) {
        final x = before[i];
        final y = after[i];
        // Column order differs (a migrated table vs a fresh one); names not.
        expect(y.keys.toSet(), x.keys.toSet(), reason: '$t[$i]');
        for (final c in x.keys) {
          if (jsonEncode(x[c]) == jsonEncode(y[c])) continue;
          final backfill =
              (t == 'local_routine_events' &&
                  (c == 'frequency' ||
                      (c == 'show_on_calendar' && x['frequency'] == null)) &&
                  (c != 'frequency' || x[c] == null)) ||
              (t == 'local_habits' && c == 'started_on' && x[c] == null);
          expect(backfill, isTrue,
              reason: '$t[$i].$c: ${x[c]} -> ${y[c]} (not a v20 back-fill)');
          filled['$t.$c'] = (filled['$t.$c'] ?? 0) + 1;
        }
      }
    }
    final source = _rawDump(copy);
    final restored = _rawDump(dstFile);
    for (final t in AppDatabase.notBackedUpTables) {
      expect(restored[t], isEmpty, reason: '$t is never backed up');
    }
    final skipped = AppDatabase.notBackedUpTables
        .map((t) => '$t (${source[t]!.length} rows on the source)')
        .join(', ');
    _report
      ..writeln('== 2. Backup and restore ==')
      ..writeln('${a.length} tables, $rows rows restored row for row; the '
          'home key, preferences and the file list equal. Values that differ: '
          'only the v20 back-fills of empty values (${jsonEncode(filled)}); '
          'nothing lost. Not backed up by design (V3.18b): $skipped')
      ..writeln();
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('3. Export in CSV and PDF is unchanged against alpha.13', () async {
    final fixture = jsonDecode(
      File('test/v3/fixtures/phase21c_export_alpha13.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(fixture['commit'], '3c5f4e5c');
    expect(
      fixture['capture'],
      File('test/helpers/phase21c_export_capture.dart').readAsStringSync(),
      reason: 'the fixture was written by this capture, unchanged',
    );
    final copy = v25.copySync('${dir.path}/export.sqlite');
    final now = DateTime.parse(fixture['now'] as String);
    final here = await phase21cExportCapture(copy, root, now);
    final before = fixture['export'] as Map<String, dynamic>;
    expect(here.keys, before.keys);
    for (final k in before.keys) {
      expect(jsonEncode(here[k]), jsonEncode(before[k]), reason: k);
    }
    expect(_rawDump(copy), v25Rows, reason: 'Export writes nothing');

    final every = before['everything'] as Map<String, dynamic>;
    final rows = every['csvRows'] as Map<String, dynamic>;
    expect(rows['spends.csv'], greaterThan(400));
    final pdf = every['pdf'] as Map<String, dynamic>;
    final files = (every['zipWithFiles'] as Map)['entries'] as Map;
    _report
      ..writeln('== 3. Export against alpha.13 ==')
      ..writeln('three ranges (this month, this year, everything): CSV text, '
          'README with and without files, zip entries and their sha256 '
          '(without files and with ${files.length} entries with files), PDF '
          'name and text page by page, the single-CSV file: all equal. '
          'Everything: CSV rows ${jsonEncode(rows)}; PDF ${pdf['pages']} pages')
      ..writeln();
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('3b. the one intended change: an unsafe document name is "Document" '
      'in the zip (V3.21y), never "Paper"', () async {
    final copy = v25.copySync('${dir.path}/unsafe.sqlite');
    final rdb = raw.sqlite3.open(copy.path);
    final id = rdb.select(
      "SELECT p.id FROM local_papers p WHERE p.owner_member_id = '$p12Saba' "
      'AND EXISTS (SELECT 1 FROM local_paper_versions v WHERE v.paper_id = p.id '
      'AND v.is_current = 1) ORDER BY p.id LIMIT 1',
    ).first['id'] as String;
    rdb.execute("UPDATE local_papers SET name = '..' WHERE id = ?", [id]);
    rdb.close();

    final keys = HomeKeyStore();
    await keys.saveKey(p12Home, phase21cHomeKey());
    final db = AppDatabase(NativeDatabase(copy));
    final zip = await CoveExportBuilder(
      db: db,
      homeId: p12Home,
      viewerId: p12Saba,
      now: DateTime(2026, 12, 28, 10),
      files: PaperFileStore(db: db, keyStore: keys, root: () async => root),
      pack: (e) async => packZip(e),
    ).make(ExportRange.everything, ExportKind.values.toSet(), includePaperFiles: true);
    await db.close();
    final names = [
      for (final f in ZipDecoder().decodeBytes(Uint8List.fromList(zip!.bytes)).files)
        if (f.isFile) f.name,
    ];
    expect(names.where((n) => RegExp(r'^paper_files/[^/]+/Document/').hasMatch(n)), isNotEmpty);
    expect(names.where((n) => RegExp(r'^paper_files/[^/]+/Paper/').hasMatch(n)), isEmpty);
    _report
      ..writeln('== 3b. The intended change ==')
      ..writeln('a document named ".." is "Document" in the zip (was "Paper" '
          'in alpha.13); excluded from "unchanged" above')
      ..writeln();
  }, timeout: const Timeout(Duration(minutes: 2)));
}
