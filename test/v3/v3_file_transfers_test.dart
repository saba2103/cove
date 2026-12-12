// V3.18b: local file transfer state (schema v23).
import 'dart:convert';
import 'dart:io';

import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../drift/generated/schema.dart';

const _home = 'home_files';
const _other = 'home_other';
final _t0 = DateTime(2026, 12, 10, 9); // local: Drift reads times back as local

Future<void> _seedParents(AppDatabase db) async {
  for (final (home, paper, entry) in [
    (_home, 'paper_1', 'mood_1'),
    (_other, 'paper_9', 'mood_9'),
  ]) {
    await db.customStatement(
        'INSERT INTO local_papers (id, home_id, folder_id, name, '
        'owner_member_id, visibility, created_at, updated_at) '
        "VALUES (?, ?, 'f_ids', 'Passport', 'saba', 'both', 0, 0)",
        [paper, home]);
    await db.customStatement(
        'INSERT INTO local_mood_entries (id, home_id, member_id, date, level, '
        "fine, is_shared, created_at, updated_at) VALUES (?, ?, 'saba', "
        "'2026-12-09', 4, 70, 1, 0, 0)",
        [entry, home]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues(<String, String>{}));

  group('V3.18b — upgrade from v22', () {
    test('a lived-in v22 copy upgrades: nothing lost, counts equal, the new '
        'table empty', () async {
      final dir = await Directory.systemTemp.createTemp('cove_v318b_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/cove.sqlite');

      final schema = await SchemaVerifier(GeneratedHelper()).schemaAt(22);
      final raw = schema.rawDatabase as dynamic;
      void ins(String sql, [List<Object?> a = const []]) => raw.execute(sql, a);
      ins("INSERT INTO local_homes (id, name, created_at, created_by) VALUES "
          "('$_home', 'Our Cove', 1764547200, 'saba')");
      ins("INSERT INTO local_doc_folders (id, home_id, name, sort_order, "
          "is_default) VALUES ('f_ids', '$_home', 'IDs', 0, 1)");
      ins("INSERT INTO local_papers (id, home_id, folder_id, name, "
          "owner_member_id, visibility, ends_on, created_at, updated_at) "
          "VALUES ('paper_1', '$_home', 'f_ids', 'Passport', 'saba', 'both', "
          "'2031-04-01', 1764547200, 1764547200)");
      ins("INSERT INTO local_paper_versions (id, paper_id, is_current, "
          "added_at) VALUES ('ver_1', 'paper_1', 1, 1764547200)");
      for (var i = 1; i <= 2; i++) {
        ins("INSERT INTO local_paper_files (id, version_id, position, "
            "local_path, bytes, mime) VALUES ('pf_$i', 'ver_1', $i, "
            "'papers/pf_$i.enc', ${i * 412345}, 'image/jpeg')");
      }
      ins("INSERT INTO local_mood_entries (id, home_id, member_id, date, "
          "level, fine, line, is_shared, created_at, updated_at) VALUES "
          "('mood_1', '$_home', 'ancy', '2026-12-09', 4, 72, 'Good walk', 1, "
          "1764547200, 1764547200)");
      ins("INSERT INTO local_mood_attachments (id, entry_id, kind, "
          "local_path) VALUES ('ma_1', 'mood_1', 'voice', 'mood/ma_1.enc')");
      for (var i = 0; i < 25; i++) {
        ins("INSERT INTO local_expenses (id, home_id, title, amount, currency, "
            "paid_by, expense_date, category, created_at) VALUES ('e_$i', "
            "'$_home', 'Groceries', ${1200 + i * 37.5}, 'INR', 'saba', "
            "${1764547200 + i * 86400}, 'Food', 1764547200)");
      }
      ins("INSERT INTO local_outbox_events (id, home_id, actor_id, "
          "event_type, payload_json, encrypted_payload, created_at) VALUES "
          "('ev_1', '$_home', 'saba', 'paper_saved', '{}', 'xx', 1764547200)");
      raw.execute("VACUUM INTO '${file.path}';");

      final v22Tables = [
        for (final r in raw.select(
            "SELECT name FROM sqlite_master WHERE type='table' AND name "
            "LIKE 'local_%' ORDER BY name") as Iterable)
          (r as Map)['name'] as String,
      ];
      final before = <String, List<String>>{
        for (final t in v22Tables)
          t: [
            for (final r in raw.select('SELECT * FROM "$t"') as Iterable)
              jsonEncode((r as Map).values.toList()),
          ]..sort(),
      };
      raw.close();
      expect(v22Tables, isNot(contains('local_file_transfers')));

      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final ver = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(ver.read<int>('user_version'), 24);
      expect(db.schemaVersion, 24);

      for (final t in v22Tables) {
        final rows = await db.customSelect('SELECT * FROM "$t"').get();
        final after = [
          for (final r in rows) jsonEncode(r.data.values.toList()),
        ]..sort();
        expect(after, before[t], reason: t);
      }
      expect(before['local_expenses'], hasLength(25));
      expect(await db.select(db.localFileTransfers).get(), isEmpty);
      // V3.18c added `facts_json` inside v23 (no v24).
      final cols = await db
          .customSelect("PRAGMA table_info('local_file_transfers');")
          .get();
      expect(cols.map((r) => r.data['name']), contains('facts_json'));

      final idx = await db.customSelect(
          "SELECT name FROM sqlite_master WHERE type='index' AND "
          "tbl_name='local_file_transfers' AND name LIKE 'idx_%'").get();
      expect(idx.map((r) => r.data['name']).toSet(), {
        'idx_local_file_transfers_state_next',
        'idx_local_file_transfers_parent',
      });
    });

    test('the v22 to v23 step matches the v23 snapshot', () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      final connection = await verifier.startAt(22);
      final db = AppDatabase(connection);
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 23);
    });
  });

  group('V3.18b — never backed up, never exported', () {
    test('a backup leaves the table out; a restore empties it so the new '
        'phone starts again from the files on disk', () async {
      expect(AppDatabase.notBackedUpTables, {'local_file_transfers'});
      final src = AppDatabase(NativeDatabase.memory());
      final dst = AppDatabase(NativeDatabase.memory());
      addTearDown(() async {
        await src.close();
        await dst.close();
      });
      await _seedParents(src);
      await FileTransfers(src).enqueueUp(
          fileId: 'pf_1',
          owner: FileTransferOwner.paper,
          parentId: 'paper_1',
          bytes: 100);
      final payload =
          await BackupSnapshotService(db: src, keyStore: HomeKeyStore())
              .export();
      final tables = payload['tables'] as Map<String, dynamic>;
      expect(tables, isNot(contains('local_file_transfers')));
      expect(tables, contains('local_papers'));

      // The new phone had a stale row; even a payload that carries rows
      // (hand-made) restores to an empty table.
      final dstFiles = FileTransfers(dst);
      await dstFiles.enqueueDown(
          fileId: 'old',
          owner: FileTransferOwner.mood,
          parentId: 'mood_x',
          bytes: 5);
      final crafted = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;
      (crafted['tables'] as Map)['local_file_transfers'] = [
        {
          'file_id': 'pf_1',
          'owner': 'paper',
          'parent_id': 'paper_1',
          'direction': 'up',
          'state': 'done',
          'bytes': 100,
          'tries': 0,
        },
      ];
      await BackupSnapshotService(db: dst, keyStore: HomeKeyStore())
          .restore(crafted);
      expect(await dst.select(dst.localFileTransfers).get(), isEmpty);
      expect(await dst.select(dst.localPapers).get(), hasLength(2));
    });
  });

  group('V3.18b — FileTransfers', () {
    late AppDatabase db;
    late DateTime now;
    late FileTransfers ft;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      now = _t0;
      ft = FileTransfers(db, clock: () => now);
      await _seedParents(db);
    });
    tearDown(() => db.close());

    Future<void> up(String id, {String parent = 'paper_1', int bytes = 100}) =>
        ft.enqueueUp(
            fileId: id,
            owner: parent.startsWith('paper')
                ? FileTransferOwner.paper
                : FileTransferOwner.mood,
            parentId: parent,
            bytes: bytes);

    test('enqueueUp and enqueueDown make waiting rows; twice is one row',
        () async {
      await up('a');
      await up('a', bytes: 999);
      await ft.enqueueDown(
          fileId: 'b',
          owner: FileTransferOwner.mood,
          parentId: 'mood_1',
          bytes: 50);
      await ft.enqueueDown(
          fileId: 'b',
          owner: FileTransferOwner.mood,
          parentId: 'mood_1',
          bytes: 50);
      final rows = await db.select(db.localFileTransfers).get();
      expect(rows, hasLength(2));
      final a = rows.firstWhere((r) => r.fileId == 'a');
      expect((a.direction, a.state, a.bytes, a.tries, a.owner),
          ('up', 'waiting', 100, 0, 'paper'));
      final b = rows.firstWhere((r) => r.fileId == 'b');
      expect((b.direction, b.state, b.parentId), ('down', 'waiting', 'mood_1'));

      // Enqueueing again after it is done does not reset it.
      await ft.markDone('a');
      await up('a');
      expect((await ft.get('a'))!.state, 'done');
    });

    test('markWorking stamps the try; markDone sets storedAt for up only',
        () async {
      await up('a');
      await ft.enqueueDown(
          fileId: 'b',
          owner: FileTransferOwner.paper,
          parentId: 'paper_1',
          bytes: 9);
      await ft.markWorking('a');
      var a = (await ft.get('a'))!;
      expect((a.state, a.lastTryAt, a.tries), ('working', _t0, 0));
      now = _t0.add(const Duration(seconds: 4));
      await ft.markDone('a');
      await ft.markDone('b');
      a = (await ft.get('a'))!;
      expect((a.state, a.storedAt, a.receivedAt, a.nextTryAt),
          ('done', now, null, null));
      final b = (await ft.get('b'))!;
      expect((b.state, b.storedAt), ('done', null));
    });

    test('markFailed backs off 30 s, 2 min, 10 min, 1 h, then 6 h and stays',
        () async {
      await up('a');
      const steps = [
        Duration(seconds: 30),
        Duration(minutes: 2),
        Duration(minutes: 10),
        Duration(hours: 1),
        Duration(hours: 6),
        Duration(hours: 6),
        Duration(hours: 6),
      ];
      for (var i = 0; i < steps.length; i++) {
        await ft.markWorking('a');
        await ft.markFailed('a', 'network');
        final a = (await ft.get('a'))!;
        expect(a.tries, i + 1);
        expect(a.state, 'failed');
        expect(a.reason, 'network');
        expect(a.nextTryAt, now.add(steps[i]), reason: 'try ${i + 1}');
        expect(await ft.due(now), isEmpty);
        expect(await ft.due(now.add(steps[i])), hasLength(1));
        now = now.add(steps[i]);
      }
    });

    test('reason keeps short codes only, never user text', () async {
      await up('a');
      await ft.markFailed('a', "Couldn't upload Passport.jpg");
      expect((await ft.get('a'))!.reason, 'error');
      await ft.markFailed('a', 'http_503');
      expect((await ft.get('a'))!.reason, 'http_503');
      await ft.markFailed('a', 'badFile');
      expect((await ft.get('a'))!.reason, 'badFile');
    });

    test('markRefused is never due', () async {
      await up('big', bytes: 11 * 1024 * 1024);
      await ft.markFailed('big', 'network');
      await ft.markRefused('big');
      final r = (await ft.get('big'))!;
      expect((r.state, r.reason, r.nextTryAt), ('refused', 'too_big', null));
      expect(await ft.due(now.add(const Duration(days: 365))), isEmpty);
    });

    test('due: waiting and failed in time, cut-off working rows, oldest first',
        () async {
      await up('w1');
      await up('f1');
      await up('d1');
      await up('k1');
      await up('k2');
      await ft.markFailed('f1', 'network'); // due at +30 s
      await ft.markDone('d1');
      await ft.markWorking('k1'); // working since _t0
      now = _t0.add(const Duration(minutes: 10));
      await ft.markWorking('k2'); // working since +10 min

      expect((await ft.due(_t0)).map((r) => r.fileId), ['w1']);
      expect((await ft.due(_t0.add(const Duration(seconds: 30))))
          .map((r) => r.fileId), ['w1', 'f1']);
      // At +15 min k1 was cut off (the app closed); k2 is still running.
      expect((await ft.due(_t0.add(const Duration(minutes: 15))))
          .map((r) => r.fileId), ['w1', 'k1', 'f1']);
    });

    test('forParent and removeForParent', () async {
      await up('a');
      await up('b');
      await up('c', parent: 'mood_1');
      expect((await ft.forParent('paper_1')).map((r) => r.fileId), ['a', 'b']);
      expect(await ft.removeForParent('paper_1'), 2);
      expect(await ft.forParent('paper_1'), isEmpty);
      expect((await ft.forParent('mood_1')).map((r) => r.fileId), ['c']);
    });

    test('outstandingBytes: stored up rows of this home not yet received',
        () async {
      expect(await ft.outstandingBytes(_home), 0);
      await up('p1', bytes: 1000);
      await up('p2', bytes: 300);
      await up('m1', parent: 'mood_1', bytes: 40);
      await up('x1', parent: 'paper_9', bytes: 7000); // the other home
      await up('w1', bytes: 5); // not stored yet
      await ft.enqueueDown(
          fileId: 'd1',
          owner: FileTransferOwner.paper,
          parentId: 'paper_1',
          bytes: 900);
      for (final id in ['p1', 'p2', 'm1', 'x1', 'd1']) {
        await ft.markDone(id);
      }
      expect(await ft.outstandingBytes(_home), 1340);
      expect(await ft.outstandingBytes(_other), 7000);

      // The partner confirms p1 (V3.18c writes this): it no longer counts.
      await (db.update(db.localFileTransfers)
            ..where((r) => r.fileId.equals('p1')))
          .write(LocalFileTransfersCompanion(receivedAt: Value(now)));
      expect(await ft.outstandingBytes(_home), 340);
    });

    test('clearAll empties the table', () async {
      await up('a');
      await up('b', parent: 'mood_1');
      expect(await ft.clearAll(), 2);
      expect(await db.select(db.localFileTransfers).get(), isEmpty);
    });

    test('only the projection (V3.18c), the engine (V3.18d), papers (V3.18f) and mood (V3.18g) read the table',
        () async {
      final hits = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path.endsWith('.g.dart') ||
            f.path.endsWith('file_transfers.dart') ||
            f.path.endsWith('more_projection.dart') ||
            f.path.endsWith('file_sync_service.dart') ||
            f.path.endsWith('file_sync_providers.dart') ||
            // V3.18f: the paper placer and the incoming status.
            f.path.endsWith('paper_file_downloads.dart') ||
            f.path.endsWith('paper_file_store.dart') ||
            // V3.18g: the mood placer re-checks its 'down' row.
            f.path.endsWith('mood_file_sync.dart') ||
            // V3.18h: file_removed before a withdrawal, and the homes with
            // queued removals before Delete everything.
            f.path.endsWith('more_writer.dart') ||
            f.path.endsWith('delete_data_dialog.dart') ||
            // V3.18i: the transfer line watches a parent's rows.
            f.path.endsWith('file_transfer_line.dart') ||
            f.path.endsWith('app_database.dart')) {
          continue;
        }
        final s = f.readAsStringSync();
        if (s.contains('localFileTransfers') ||
            s.contains('FileTransfers(') ||
            s.contains('local_file_transfers')) {
          hits.add(f.path);
        }
      }
      expect(hits, isEmpty);
    });
  });
}
