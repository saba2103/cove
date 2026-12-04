// V3.9j item 2: the beta.1 real-data check. A copy of a lived-in v21 phone
// (the v20 home from V3.8m upgraded as a phone would be, plus bills, papers
// and Mood entries whose photos and voice notes were written plain before
// V3.9e) runs the Mood file migration: no row changes, every paper still
// opens, every photo shows and every voice note plays.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/more/more_files.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../drift/generated/schema.dart';
import 'v3_phase8_release_data_test.dart' show seedV20Home;

const String _home = 'home_1';
const String _you = 'user_saba';
const String _ancy = 'user_ancy';

Uint8List _bytes(int n, int seed, List<int> head) {
  final r = Random(seed);
  return Uint8List.fromList(
      [...head, ...List<int>.generate(n, (_) => r.nextInt(256))]);
}

Uint8List _jpeg(int seed) => _bytes(4000 + seed, seed, const [0xFF, 0xD8, 0xFF, 0xE0]);
Uint8List _m4a(int seed) =>
    _bytes(3000 + seed, seed, const [0, 0, 0, 0x20, 0x66, 0x74, 0x79, 0x70]);
Uint8List _png(int seed) =>
    _bytes(2000 + seed, seed, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

Future<Map<String, List<Map<String, Object?>>>> _dump(AppDatabase db) async {
  final tables = [
    for (final r in await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' "
          "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name;",
        )
        .get())
      r.read<String>('name'),
  ];
  return {
    for (final t in tables)
      t: (await db.customSelect('SELECT * FROM "$t" ORDER BY rowid;').get())
          .map((r) => r.data)
          .toList(),
  };
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() => FlutterSecureStorage.setMockInitialValues(<String, String>{}));

  test('a lived-in v21 copy: the Mood file migration loses nothing, every '
      'photo shows, every voice note plays, every paper opens', () async {
    final dir = await Directory.systemTemp.createTemp('cove_v39j_real_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/cove_db.sqlite');
    final root = Directory('${dir.path}/private')..createSync();
    final scratch = Directory('${dir.path}/scratch')..createSync();

    // The v20 phone (lists, spends, habits, plans, routines), copied to a
    // file and opened once by the app (v20 to v21).
    final schema = await SchemaVerifier(GeneratedHelper()).schemaAt(20);
    final raw = schema.rawDatabase as dynamic;
    seedV20Home(raw);
    raw.execute("VACUUM INTO '${file.path}';");
    raw.close();

    final keys = HomeKeyStore();
    await keys.saveKey(_home, _bytes(28, 7, const [1, 2, 3, 4]));

    var db = AppDatabase(NativeDatabase(file));
    expect(db.schemaVersion, 21);

    // Bills, as v2 wrote them.
    for (var i = 0; i < 6; i++) {
      await db.into(db.localSubscriptions).insert(LocalSubscriptionsCompanion.insert(
            id: 'bill_$i',
            homeId: _home,
            name: ['Rent', 'Power', 'Internet', 'Phone', 'Gym', 'Music'][i],
            amount: 500.0 + i * 1250,
            nextBillingDate: DateTime.utc(2026, 12, 5 + i),
            createdAt: DateTime.utc(2026, 3, 1 + i),
            currency: const Value('INR'),
            kind: const Value('bill'),
          ));
    }

    // Papers with sealed files (V3.8g).
    await db.ensureDefaultDocFolders(_home);
    final folder = (await db.select(db.localDocFolders).get()).first.id;
    final papers = PaperFileStore(db: db, keyStore: keys, root: () async => root);
    final paperBytes = <String, Uint8List>{};
    for (var i = 0; i < 4; i++) {
      await db.into(db.localPapers).insert(LocalPapersCompanion.insert(
            id: 'paper_$i',
            homeId: _home,
            folderId: folder,
            name: 'Paper $i',
            ownerMemberId: i.isEven ? _you : _ancy,
            visibility: Value(i.isEven ? 'justOwner' : 'both'),
            createdAt: DateTime.utc(2026, 11, 1 + i),
            updatedAt: DateTime.utc(2026, 11, 1 + i),
          ));
      await db.into(db.localPaperVersions).insert(LocalPaperVersionsCompanion.insert(
            id: 'ver_$i',
            paperId: 'paper_$i',
            addedAt: DateTime.utc(2026, 11, 1 + i),
          ));
      for (var p = 0; p < 2; p++) {
        final bytes = i.isEven ? _png(i * 10 + p) : _jpeg(i * 10 + p);
        final row = await papers.add(
            homeId: _home, paperId: 'paper_$i', versionId: 'ver_$i', position: p, bytes: bytes);
        paperBytes[row.id] = bytes;
      }
    }

    // Mood entries from before V3.9e: photos and voice notes written plain.
    final plain = <String, Uint8List>{};
    for (var d = 0; d < 20; d++) {
      final id = 'mood_$d';
      final date = DateTime.utc(2026, 11, 10 + d);
      await db.into(db.localMoodEntries).insert(LocalMoodEntry(
            id: id,
            homeId: _home,
            memberId: d.isEven ? _you : _ancy,
            date: date.toIso8601String().substring(0, 10),
            level: 1 + d % 5,
            fine: 40 + d,
            feelingsJson: '["calm"]',
            line: 'Day $d',
            isShared: d % 3 == 0,
            createdAt: date,
            updatedAt: date,
          ));
      final files = <(String, String, Uint8List)>[
        if (d % 2 == 0) ('p$d', 'photo', _jpeg(100 + d)),
        if (d % 3 == 0) ('v$d', 'voice', _m4a(200 + d)),
      ];
      for (final (aid, kind, bytes) in files) {
        final rel = 'mood/$id/$aid.${kind == 'photo' ? 'jpg' : 'm4a'}';
        final f = moreFileAt(root, rel);
        await f.parent.create(recursive: true);
        await f.writeAsBytes(bytes);
        await db.into(db.localMoodAttachments).insert(
            LocalMoodAttachment(id: aid, entryId: id, kind: kind, localPath: rel));
        plain[rel] = bytes;
      }
    }
    expect(plain.length, greaterThanOrEqualTo(15));
    final before = await _dump(db);
    final rows = before.values.fold<int>(0, (n, t) => n + t.length);
    expect(rows, greaterThan(600));
    await db.close();

    // A fresh start on the copy: the app opens it and runs the migration.
    db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final vault =
        MoodFileVault(keyStore: keys, root: () async => root, scratch: () async => scratch);
    final r = await vault.migrate(db);
    expect((r.sealed, r.alreadySealed, r.failed), (plain.length, 0, 0));

    // Nothing lost: every row of every table is as it was.
    expect(await _dump(db), equals(before));

    // Every Mood file is sealed on disk and reads back to the same bytes;
    // every voice note gives the player a playable copy.
    for (final e in plain.entries) {
      final onDisk = await moreFileAt(root, e.key).readAsBytes();
      expect(PaperCrypto.isSealed(onDisk), isTrue, reason: e.key);
      expect(await vault.read(homeId: _home, rel: e.key), e.value, reason: e.key);
      if (e.key.endsWith('.m4a')) {
        final copy = await vault.playbackCopy(homeId: _home, rel: e.key);
        expect(await copy!.readAsBytes(), e.value, reason: e.key);
      }
    }
    await vault.clearPlayback();

    // Papers were not touched and still open.
    for (final f in await db.select(db.localPaperFiles).get()) {
      expect(await papers.read(f, homeId: _home), paperBytes[f.id]);
    }

    // A second start changes nothing.
    final r2 = await vault.migrate(db);
    expect((r2.sealed, r2.alreadySealed, r2.failed), (0, plain.length, 0));
    expect(await _dump(db), equals(before));
    expect(root.listSync(recursive: true).where((f) => f.path.endsWith('.part')), isEmpty);
  });
}
