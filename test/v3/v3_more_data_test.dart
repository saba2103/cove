import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:cove/v3/more/more_files.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';

const String _home = 'home_1';
const String _home2 = 'home_2';
const String _you = 'user_saba';
const String _ancy = 'user_ancy';

const List<String> _v21Tables = <String>[
  'local_mood_entries',
  'local_good_things',
  'local_mood_attachments',
  'local_doc_folders',
  'local_papers',
  'local_paper_versions',
  'local_paper_files',
];

const List<String> _v2Tables = <String>[
  'local_homes',
  'local_lists',
  'local_list_items',
];

int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

/// Real v2 shapes: two homes; lists made out of order (one archived, one
/// with a single item, one empty); items open, done, owned, due, with notes.
void _seedV2Lists(dynamic raw) {
  for (final (id, name) in [(_home, 'Our Cove'), (_home2, 'Old flat')]) {
    raw.execute(
      'INSERT INTO local_homes (id, name, created_at, created_by) VALUES (?, ?, ?, ?)',
      [id, name, _sec(DateTime(2026, 1, 1)), _you],
    );
  }
  void list(String id, String home, String name, DateTime created,
      {bool archived = false}) {
    raw.execute(
      'INSERT INTO local_lists (id, home_id, name, is_archived, created_at, created_by) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      [id, home, name, archived ? 1 : 0, _sec(created), _you],
    );
  }

  // Ids sort differently from creation order on purpose.
  list('l_b', _home, 'Grocery', DateTime(2026, 3, 1));
  list('l_a', _home, 'Travel', DateTime(2026, 5, 1));
  list('l_c', _home, 'Planning', DateTime(2026, 2, 1), archived: true);
  list('l_z', _home2, 'Moving', DateTime(2026, 4, 1));

  void item(String id, String listId, String title, DateTime created,
      {bool done = false, String? owner, String? notes, DateTime? due}) {
    raw.execute(
      'INSERT INTO local_list_items (id, home_id, list_id, title, notes, due_date, '
      'is_completed, completed_at, completed_by, created_at, created_by, owner) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        id,
        listId == 'l_z' ? _home2 : _home,
        listId,
        title,
        notes,
        due == null ? null : _sec(due),
        done ? 1 : 0,
        done ? _sec(created.add(const Duration(days: 1))) : null,
        done ? _ancy : null,
        _sec(created),
        _you,
        owner,
      ],
    );
  }

  item('i_3', 'l_b', 'Milk', DateTime(2026, 3, 3));
  item('i_1', 'l_b', 'Atta', DateTime(2026, 3, 1), owner: _ancy);
  item('i_2', 'l_b', 'Eggs', DateTime(2026, 3, 2), done: true);
  item('i_9', 'l_a', 'Tickets', DateTime(2026, 5, 2),
      notes: 'Window seats', due: DateTime(2026, 6, 1), owner: 'both');
  item('i_8', 'l_c', 'Budget', DateTime(2026, 2, 2), done: true);
  item('i_7', 'l_c', 'Movers', DateTime(2026, 2, 1));
}

Future<Map<String, List<Map<String, Object?>>>> _dump(
  GeneratedDatabase db,
  Iterable<String> tables,
) async {
  final out = <String, List<Map<String, Object?>>>{};
  for (final t in tables) {
    final hasId = (await db.customSelect("PRAGMA table_info('$t');").get())
        .any((r) => r.data['name'] == 'id');
    final rows = await db
        .customSelect('SELECT * FROM "$t" ORDER BY ${hasId ? 'id' : 'rowid'};')
        .get();
    out[t] = rows.map((r) => Map<String, Object?>.from(r.data)).toList();
  }
  return out;
}

Future<Map<String, List<Map<String, Object?>>>> _dumpAll(AppDatabase db) =>
    _dump(db, db.allTables.map((t) => t.actualTableName));

Future<void> _expectV21Values(AppDatabase db) async {
  final lists = {for (final l in await db.select(db.localLists).get()) l.id: l};
  // Home 1 by createdAt: Planning (Feb), Grocery (Mar), Travel (May).
  expect(lists['l_c']!.sortOrder, 0);
  expect(lists['l_b']!.sortOrder, 1);
  expect(lists['l_a']!.sortOrder, 2);
  expect(lists['l_z']!.sortOrder, 0);
  final items = {
    for (final i in await db.select(db.localListItems).get()) i.id: i,
  };
  expect(items['i_1']!.sortOrder, 0);
  expect(items['i_2']!.sortOrder, 1);
  expect(items['i_3']!.sortOrder, 2);
  expect(items['i_9']!.sortOrder, 0);
  expect(items['i_7']!.sortOrder, 0);
  expect(items['i_8']!.sortOrder, 1);
  for (final i in items.values) {
    expect(i.estimateMinutes, isNull);
  }
  for (final home in [_home, _home2]) {
    final folders = await db.getDocFolders(home);
    expect(folders.map((f) => f.name).toList(), [
      'IDs',
      'Insurance',
      'Education',
      'Medical',
      'Work',
      'Home',
      'Vehicle',
      'Warranties',
    ]);
    expect(folders.every((f) => f.isDefault), isTrue);
    expect(folders.map((f) => f.sortOrder).toList(), [0, 1, 2, 3, 4, 5, 6, 7]);
  }
  for (final t in _v21Tables.where((t) => t != 'local_doc_folders')) {
    final rows = await db.customSelect('SELECT * FROM "$t";').get();
    expect(rows, isEmpty, reason: t);
  }
}

class _Phone {
  final AppDatabase db;
  final LocalStateStoreImpl store;
  final SyncEngineImpl engine;
  final MoreWriter writer;
  _Phone(this.db, this.store, this.engine, this.writer);

  Future<void> send(String type, Map<String, dynamic> payload) =>
      engine.dispatchLocalEvent(eventType: type, payload: payload, homeId: _home);

  Future<int> outboxCount() async =>
      (await db.select(db.localOutboxEvents).get()).length;
  Future<int> appliedCount() async =>
      (await db.select(db.localAppliedEvents).get()).length;
  Future<int> activityCount() async =>
      (await db.select(db.localActivityEvents).get()).length;
}

Future<_Phone> _phone({
  required String userId,
  required HomeKeyStore keys,
  required SodiumCryptoService crypto,
}) async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.into(db.localHomes).insert(
        LocalHomesCompanion.insert(
          id: _home,
          name: 'Our Cove',
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: _you,
        ),
      );
  await db.ensureDefaultDocFolders(_home);
  final store = LocalStateStoreImpl(db);
  final engine = SyncEngineImpl(
    eventStore: EventStoreImpl(db: db, cryptoService: crypto),
    localStateStore: store,
    encryptionService: crypto,
    keyStore: keys,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => _home,
  );
  final writer = MoreWriter(db: db, dispatch: engine.dispatchLocalEvent);
  return _Phone(db, store, engine, writer);
}

/// Relays phone [from]'s outbox (encrypted, as the relay carries it) to [to],
/// skipping events already relayed. Returns the decrypted payloads relayed.
Future<List<(String, Map<String, dynamic>)>> _relay(
  _Phone from,
  _Phone to,
  SodiumCryptoService crypto,
  Uint8List key,
  Set<String> done,
) async {
  final out = <(String, Map<String, dynamic>)>[];
  final outbox = await (from.db.select(from.db.localOutboxEvents)
        ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
      .get();
  for (final row in outbox) {
    if (!done.add(row.id)) continue;
    final plain = await crypto.decrypt(
      payload: crypto.deserializeFromTransportString(row.encryptedPayload),
      homeKey: key,
    );
    final payload = jsonDecode(plain) as Map<String, dynamic>;
    out.add((row.eventType, payload));
    await to.store.applyEvent(
      eventId: row.id,
      homeId: row.homeId,
      eventType: row.eventType,
      payload: payload,
      timestamp: row.createdAt,
      authorId: row.actorId,
    );
  }
  return out;
}

LocalMoodEntry _mood(
  String id, {
  String member = _you,
  String date = '2026-10-21',
  int level = 4,
  bool shared = false,
  String? line = 'Long day, good evening.',
}) =>
    LocalMoodEntry(
      id: id,
      homeId: _home,
      memberId: member,
      date: date,
      level: level,
      fine: 70,
      feelingsJson: jsonEncode(['Calm', 'Grateful']),
      line: line,
      isShared: shared,
      createdAt: DateTime.utc(2026, 10, 21, 15),
      updatedAt: DateTime.utc(2026, 10, 21, 15),
    );

LocalPaper _paper(
  String id, {
  String visibility = 'both',
  String owner = _you,
}) =>
    LocalPaper(
      id: id,
      homeId: _home,
      folderId: defaultDocFolderId(_home, 'insurance'),
      name: 'Car insurance',
      ownerMemberId: owner,
      visibility: visibility,
      endsOn: '2026-11-22',
      kind: 'renews',
      remindDaysJson: '[14]',
      detailsJson: jsonEncode({
        'insurer': 'ACKO',
        'policyLast4': '4417',
        'covers': 'Hyundai i20',
      }),
      createdAt: DateTime.utc(2025, 12, 2),
      updatedAt: DateTime.utc(2025, 12, 2),
    );

/// Adds a version with one file row to a paper on [db] (local only).
Future<void> _addFile(AppDatabase db, String paperId, String path) async {
  await db.into(db.localPaperVersions).insert(
        LocalPaperVersionsCompanion.insert(
          id: '${paperId}_v1',
          paperId: paperId,
          addedAt: DateTime.utc(2025, 12, 2),
        ),
      );
  await db.into(db.localPaperFiles).insert(
        LocalPaperFilesCompanion.insert(
          id: '${paperId}_v1_p1',
          versionId: '${paperId}_v1',
          position: 1,
          localPath: path,
          bytes: 3,
          mime: 'application/pdf',
        ),
      );
}

/// Runs [body] and returns every `debugPrint` line it wrote.
Future<List<String>> _captureLogs(Future<void> Function() body) async {
  final lines = <String>[];
  final original = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) lines.add(message);
  };
  try {
    await body();
  } finally {
    debugPrint = original;
  }
  return lines;
}

class _AppDatabaseAtV20 extends AppDatabase {
  _AppDatabaseAtV20(super.executor);

  @override
  int get schemaVersion => 20;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => super
      .allTables
      .where((t) => !_v21Tables.contains(t.actualTableName));

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
}

Uint8List _bytes(int n, int seed) {
  final r = Random(seed);
  return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  final verifier = SchemaVerifier(GeneratedHelper());

  group('V3.8a schema v21 migration', () {
    test('schema is v21 with 46 tables and a v21 snapshot', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      expect(db.schemaVersion, 21);
      expect(db.allTables.length, 46);
      expect(File('drift_schemas/drift_schema_v21.json').existsSync(), isTrue);
      expect(GeneratedHelper.versions, contains(21));
    });

    for (var from = 12; from <= 20; from++) {
      test('SchemaVerifier validates v$from -> v21', () async {
        final db = AppDatabase(await verifier.startAt(from));
        addTearDown(db.close);
        await verifier.migrateAndValidate(
          db,
          21,
          options: const ValidationOptions(validateDropped: true),
        );
      });

      test(
          'v$from database with real v2 lists and items -> v21 keeps every row, '
          'runs the order back-fills and the default folders, and a second run '
          'of the v21 step changes nothing', () async {
        final tempDir = await Directory.systemTemp.createTemp('cove_v21_');
        addTearDown(() => tempDir.delete(recursive: true));
        final file = File('${tempDir.path}/cove_db.sqlite');

        final schema = await verifier.schemaAt(from);
        _seedV2Lists(schema.rawDatabase);
        final before = <String, List<Map<String, Object?>>>{};
        for (final t in _v2Tables) {
          final rows = schema.rawDatabase
              .select('SELECT * FROM "$t" ORDER BY id;') as Iterable;
          before[t] = [
            for (final r in rows) Map<String, Object?>.from(r as Map),
          ];
        }
        schema.rawDatabase.execute("VACUUM INTO '${file.path}';");
        schema.rawDatabase.close();

        final db = AppDatabase(NativeDatabase(file));
        final version =
            await db.customSelect('PRAGMA user_version;').getSingle();
        expect(version.read<int>('user_version'), 21);
        final after = await _dump(db, _v2Tables);
        for (final t in _v2Tables) {
          expect(after[t], hasLength(before[t]!.length), reason: t);
          for (var i = 0; i < before[t]!.length; i++) {
            final kept = {
              for (final k in before[t]![i].keys) k: after[t]![i][k],
            };
            expect(kept, equals(before[t]![i]), reason: '$t row $i');
          }
        }
        await _expectV21Values(db);
        final firstRun = await _dumpAll(db);
        await db.customStatement('PRAGMA user_version = 20;');
        await db.close();

        final again = AppDatabase(NativeDatabase(file));
        addTearDown(again.close);
        expect(
          (await again.customSelect('PRAGMA user_version;').getSingle())
              .read<int>('user_version'),
          21,
        );
        expect(await _dumpAll(again), equals(firstRun));
      });
    }

    test('a v20 phone with real v2 lists and items upgrades without losing a row',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('cove_v20_lists_');
      addTearDown(() => tempDir.delete(recursive: true));
      final file = File('${tempDir.path}/cove_db.sqlite');
      final schema = await verifier.schemaAt(20);
      _seedV2Lists(schema.rawDatabase);
      // Plus a bulk list of 200 items, as a long-lived grocery list.
      for (var i = 0; i < 200; i++) {
        schema.rawDatabase.execute(
          'INSERT INTO local_list_items (id, home_id, list_id, title, is_completed, created_at, created_by) '
          'VALUES (?, ?, ?, ?, ?, ?, ?)',
          [
            'bulk_${i.toString().padLeft(3, '0')}',
            _home,
            'l_b',
            'Item $i',
            i.isEven ? 1 : 0,
            _sec(DateTime(2026, 6, 1).add(Duration(minutes: 200 - i))),
            _ancy,
          ],
        );
      }
      final allTables = (schema.rawDatabase.select(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%';",
      ) as Iterable)
          .map((r) => (r as Map)['name'] as String)
          .toList();
      final before = <String, List<Map<String, Object?>>>{};
      for (final t in allTables) {
        before[t] = [
          for (final r
              in schema.rawDatabase.select('SELECT * FROM "$t" ORDER BY rowid;')
                  as Iterable)
            Map<String, Object?>.from(r as Map),
        ];
      }
      schema.rawDatabase.execute("VACUUM INTO '${file.path}';");
      schema.rawDatabase.close();

      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      for (final t in allTables) {
        final rows = (await db
                .customSelect('SELECT * FROM "$t" ORDER BY rowid;')
                .get())
            .map((r) => r.data)
            .toList();
        expect(rows, hasLength(before[t]!.length), reason: t);
        for (var i = 0; i < rows.length; i++) {
          final kept = {for (final k in before[t]![i].keys) k: rows[i][k]};
          expect(kept, equals(before[t]![i]), reason: '$t row $i');
        }
      }
      // Bulk items are numbered by createdAt: bulk_199 is the oldest.
      final grocery = await (db.select(db.localListItems)
            ..where((t) => t.listId.equals('l_b'))
            ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
          .get();
      expect(grocery, hasLength(203));
      expect(grocery.map((i) => i.sortOrder).toSet(), hasLength(203));
      expect(grocery.first.id, 'i_1');
      expect(grocery.last.id, 'bulk_000');
    });
  });

  group('V3.8a back-fills and default folders', () {
    test('list order: a group already ordered is left alone; idempotent',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      Future<void> addList(String id, int day, {int? order}) =>
          db.into(db.localLists).insert(
                LocalListsCompanion.insert(
                  id: id,
                  homeId: _home,
                  name: id,
                  createdAt: DateTime.utc(2026, 1, day),
                  createdBy: _you,
                  sortOrder: Value(order),
                ),
              );
      await addList('b', 2);
      await addList('a', 3);
      await addList('c', 1);
      await db.backfillListSortOrderV21();
      Future<Map<String, int?>> orders() async => {
            for (final l in await db.select(db.localLists).get())
              l.id: l.sortOrder,
          };
      expect(await orders(), {'c': 0, 'b': 1, 'a': 2});

      // A person reorders; the back-fill never undoes it.
      await (db.update(db.localLists)..where((t) => t.id.equals('a')))
          .write(const LocalListsCompanion(sortOrder: Value(0)));
      await (db.update(db.localLists)..where((t) => t.id.equals('c')))
          .write(const LocalListsCompanion(sortOrder: Value(2)));
      final reordered = await orders();
      await db.backfillListSortOrderV21();
      await db.backfillListSortOrderV21();
      expect(await orders(), reordered);
    });

    test('the eight default folders are made once per home, twice is a no-op, '
        'and a removed default is not made again', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      for (final id in [_home, _home2]) {
        await db.into(db.localHomes).insert(
              LocalHomesCompanion.insert(
                id: id,
                name: id,
                createdAt: DateTime.utc(2026, 1, 1),
                createdBy: _you,
              ),
            );
      }
      await db.ensureDefaultDocFoldersForAllHomes();
      final first = await _dump(db, ['local_doc_folders']);
      await db.ensureDefaultDocFolders(_home);
      await db.ensureDefaultDocFoldersForAllHomes();
      expect(await _dump(db, ['local_doc_folders']), equals(first));
      expect(first['local_doc_folders'], hasLength(16));
      expect(
        (await db.getDocFolders(_home)).first.id,
        'doc_folder:$_home:ids',
      );

      // Renamed defaults keep their name.
      final work = defaultDocFolderId(_home, 'work');
      await (db.update(db.localDocFolders)..where((t) => t.id.equals(work)))
          .write(const LocalDocFoldersCompanion(name: Value('Office')));
      await db.ensureDefaultDocFolders(_home);
      expect(
        (await db.getDocFolders(_home)).firstWhere((f) => f.id == work).name,
        'Office',
      );

      // A removed default stays removed.
      final vehicle = defaultDocFolderId(_home, 'vehicle');
      await db.recordTombstone(vehicle, 'doc_folder');
      await (db.delete(db.localDocFolders)..where((t) => t.id.equals(vehicle)))
          .go();
      await db.ensureDefaultDocFolders(_home);
      expect(await db.getDocFolders(_home), hasLength(7));
    });

    test('a new home gets its folders when its home_created event lands',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await LocalStateStoreImpl(db).applyEvent(
        eventId: 'e1',
        homeId: 'home_new',
        eventType: 'home_created',
        payload: const {'id': 'home_new', 'name': 'New home'},
        timestamp: DateTime.utc(2026, 12, 1),
        authorId: _you,
      );
      expect(await db.getDocFolders('home_new'), hasLength(8));
    });
  });

  group('V3.8a outbox and applied-event round trips', () {
    late SodiumCryptoService crypto;
    late Uint8List key;
    late _Phone saba;
    late _Phone ancy;
    final relayed = <String>{};

    setUp(() async {
      relayed.clear();
      crypto = SodiumCryptoService();
      key = crypto.generateHomeKey();
      final keys = HomeKeyStore();
      await keys.saveKey(_home, key);
      saba = await _phone(userId: _you, keys: keys, crypto: crypto);
      ancy = await _phone(userId: _ancy, keys: keys, crypto: crypto);
    });

    tearDown(() async {
      await saba.db.close();
      await ancy.db.close();
    });

    Future<List<(String, Map<String, dynamic>)>> sync() =>
        _relay(saba, ancy, crypto, key, relayed);

    test('a private mood entry produces no outbox row, no applied event, no '
        'activity row and no log line; its attachment never leaves', () async {
      final lines = await _captureLogs(() async {
        await saba.writer.saveMoodEntry(
          _mood('m1'),
          goodThings: ['Walk after dinner', '', 'Cooked at home'],
        );
        await saba.db.into(saba.db.localMoodAttachments).insert(
              LocalMoodAttachmentsCompanion.insert(
                id: 'att1',
                entryId: 'm1',
                kind: 'voice',
                localPath: 'mood/att1.enc',
              ),
            );
        await saba.writer.saveMoodEntry(_mood('m1', level: 5));
        await saba.writer.deleteMoodEntry('m1');
        await saba.writer.saveMoodEntry(_mood('m2', date: '2026-10-20'));
      });
      expect(lines, isEmpty);
      expect(await saba.outboxCount(), 0);
      expect(await saba.appliedCount(), 0);
      expect(await saba.activityCount(), 0);
      expect(
        await saba.db.select(saba.db.localDeletedTombstones).get(),
        isEmpty,
        reason: 'a private entry never writes a tombstone',
      );
      final m2 = (await saba.db.getMoodEntries(_home)).single;
      expect(m2.id, 'm2');
      expect(m2.isShared, isFalse);
      expect(await sync(), isEmpty);
      expect(await ancy.db.getMoodEntries(_home), isEmpty);
    });

    test('a private paper produces no outbox row and no log line', () async {
      final lines = await _captureLogs(() async {
        await saba.writer.savePaper(_paper('p1', visibility: 'justOwner'));
        await _addFile(saba.db, 'p1', 'papers/p1.enc');
        await saba.writer.savePaper(
          _paper('p1', visibility: 'justOwner').copyWith(name: 'Bike'),
        );
        await saba.writer.deletePaper('p1');
      });
      expect(lines, isEmpty);
      expect(await saba.outboxCount(), 0);
      expect(await saba.appliedCount(), 0);
      expect(await saba.activityCount(), 0);
      expect(await sync(), isEmpty);
      expect(await ancy.db.select(ancy.db.localPapers).get(), isEmpty);
    });

    test('a shared mood entry syncs face, slider, feelings, line and good '
        'things, never the attachment; making it private drops it on the '
        'other phone and keeps it here', () async {
      await saba.db.into(saba.db.localMoodEntries).insert(_mood('m1'));
      await saba.db.into(saba.db.localMoodAttachments).insert(
            LocalMoodAttachmentsCompanion.insert(
              id: 'att1',
              entryId: 'm1',
              kind: 'photo',
              localPath: 'mood/att1.enc',
            ),
          );
      await saba.writer.saveMoodEntry(
        _mood('m1', shared: true),
        goodThings: ['Walk after dinner', 'Cooked at home'],
      );
      final sent = await sync();
      expect(sent.map((e) => e.$1), [MoreEventTypes.moodEntrySaved]);
      final payload = sent.single.$2;
      expect(payload['level'], 4);
      expect(payload['fine'], 70);
      expect(payload['feelings'], ['Calm', 'Grateful']);
      expect(payload['line'], 'Long day, good evening.');
      expect(payload['good_things'], hasLength(2));
      final wire = jsonEncode(payload);
      expect(wire, isNot(contains('att1')));
      expect(wire, isNot(contains('.enc')));
      expect(wire, isNot(contains('photo')));

      final onAncy = (await ancy.db.getMoodEntries(_home)).single;
      expect(onAncy.isShared, isTrue);
      expect(onAncy.memberId, _you);
      expect(onAncy.line, 'Long day, good evening.');
      expect(
        (await ancy.db.getGoodThings('m1')).map((g) => g.body).toList(),
        ['Walk after dinner', 'Cooked at home'],
      );
      expect(await ancy.db.select(ancy.db.localMoodAttachments).get(), isEmpty);
      expect(await ancy.appliedCount(), 1);
      expect(await ancy.activityCount(), 0, reason: 'mood is silent');
      // The shared path still has the attachment row on Saba's phone.
      expect(await saba.db.select(saba.db.localMoodAttachments).get(),
          hasLength(1));

      // Only you again.
      await saba.writer.saveMoodEntry(
        _mood('m1', shared: false),
        goodThings: ['Walk after dinner', 'Cooked at home'],
      );
      final withdrawn = await sync();
      expect(withdrawn.map((e) => e.$1), [MoreEventTypes.moodEntryWithdrawn]);
      expect(withdrawn.single.$2, {'id': 'm1'});
      expect(await ancy.db.getMoodEntries(_home), isEmpty);
      expect(await ancy.db.getGoodThings('m1'), isEmpty);
      final mine = (await saba.db.getMoodEntries(_home)).single;
      expect(mine.isShared, isFalse);
      expect(await saba.db.getGoodThings('m1'), hasLength(2));
      expect(await saba.db.select(saba.db.localMoodAttachments).get(),
          hasLength(1));

      // A late copy of the old shared event cannot bring it back.
      final outbox = await (saba.db.select(saba.db.localOutboxEvents)
            ..where((t) => t.eventType.equals(MoreEventTypes.moodEntrySaved)))
          .getSingle();
      final old = jsonDecode(
        await crypto.decrypt(
          payload:
              crypto.deserializeFromTransportString(outbox.encryptedPayload),
          homeKey: key,
        ),
      ) as Map<String, dynamic>;
      old['updated_at'] = DateTime.utc(2020).toIso8601String();
      await ancy.store.applyEvent(
        eventId: 'late',
        homeId: _home,
        eventType: MoreEventTypes.moodEntrySaved,
        payload: old,
        timestamp: DateTime.utc(2020),
        authorId: _you,
      );
      expect(await ancy.db.getMoodEntries(_home), isEmpty);

      // Sharing again lands again.
      await saba.writer.saveMoodEntry(_mood('m1', shared: true, level: 5));
      await sync();
      expect((await ancy.db.getMoodEntries(_home)).single.level, 5);

      // Deleting a shared entry drops it there too.
      await saba.writer.deleteMoodEntry('m1');
      await sync();
      expect(await ancy.db.getMoodEntries(_home), isEmpty);
      expect(await saba.db.getMoodEntries(_home), isEmpty);
    });

    test('a shared mood entry is never named in a log line', () async {
      expect(SyncEngineImpl.loggableEventType('mood_entry_saved'), 'private');
      expect(SyncEngineImpl.loggableEventType('paper_saved'), 'private');
      expect(SyncEngineImpl.loggableEventType('list_item_added'),
          'list_item_added');
      final lines = await _captureLogs(() async {
        await saba.writer.saveMoodEntry(_mood('m1', shared: true));
        await saba.writer.savePaper(_paper('p1'));
        await sync();
      });
      for (final l in lines) {
        expect(l, isNot(contains('mood')));
        expect(l, isNot(contains('paper')));
        expect(l, isNot(contains('Long day')));
      }
    });

    test('one entry per person per date: a newer entry for the same day wins',
        () async {
      await saba.writer.saveMoodEntry(_mood('m_old', shared: true));
      await sync();
      await saba.db.customStatement('DELETE FROM local_mood_entries;');
      await saba.writer.saveMoodEntry(_mood('m_new', shared: true, level: 2));
      await sync();
      final rows = await ancy.db.getMoodEntries(_home);
      expect(rows.single.id, 'm_new');
      expect(rows.single.level, 2);
    });

    test('a paper shared with both syncs details only; making it just yours '
        'or deleting it drops it on the other phone', () async {
      await saba.writer.savePaper(_paper('p1'));
      await _addFile(saba.db, 'p1', 'papers/p1_v1_p1.enc');
      final sent = await sync();
      expect(sent.map((e) => e.$1), [MoreEventTypes.paperSaved]);
      final payload = sent.single.$2;
      expect(payload['name'], 'Car insurance');
      expect(payload['visibility'], 'both');
      expect(payload['ends_on'], '2026-11-22');
      expect(payload['kind'], 'renews');
      expect(payload['remind_days'], [14]);
      expect(payload['details'], {
        'insurer': 'ACKO',
        'policyLast4': '4417',
        'covers': 'Hyundai i20',
      });
      final wire = jsonEncode(payload);
      expect(wire, isNot(contains('.enc')));
      expect(wire, isNot(contains('_v1')));

      final there = (await ancy.db.getPapers(_home)).single;
      expect(there.ownerMemberId, _you);
      expect(there.folderId, defaultDocFolderId(_home, 'insurance'));
      expect(await ancy.db.select(ancy.db.localPaperVersions).get(), isEmpty);
      expect(await ancy.db.select(ancy.db.localPaperFiles).get(), isEmpty);
      expect(await ancy.appliedCount(), 1);
      expect(await ancy.activityCount(), 0, reason: 'papers are silent');

      await saba.writer.savePaper(
        (await saba.db.getPapers(_home)).single.copyWith(visibility: 'justOwner'),
      );
      final withdrawn = await sync();
      expect(withdrawn.map((e) => e.$1), [MoreEventTypes.paperWithdrawn]);
      expect(withdrawn.single.$2, {'id': 'p1'});
      expect(await ancy.db.getPapers(_home), isEmpty);
      expect((await saba.db.getPapers(_home)).single.visibility, 'justOwner');
      expect(await saba.db.select(saba.db.localPaperFiles).get(), hasLength(1));

      // Back to both, then delete.
      await saba.writer.savePaper(
        (await saba.db.getPapers(_home)).single.copyWith(visibility: 'both'),
      );
      await sync();
      expect(await ancy.db.getPapers(_home), hasLength(1));
      await saba.writer.deletePaper('p1');
      expect((await sync()).map((e) => e.$1), [MoreEventTypes.paperWithdrawn]);
      expect(await ancy.db.select(ancy.db.localPapers).get(), isEmpty);
      final soft = await saba.db.select(saba.db.localPapers).getSingle();
      expect(soft.deletedAt, isNotNull);
    });

    test('a paper event marked anything but both is ignored on arrival',
        () async {
      await ancy.store.applyEvent(
        eventId: 'forged',
        homeId: _home,
        eventType: MoreEventTypes.paperSaved,
        payload: MorePayloadCodec.encodePaper(
          _paper('p9', visibility: 'justOwner'),
        ),
        timestamp: DateTime.utc(2026, 10, 21),
        authorId: _you,
      );
      expect(await ancy.db.select(ancy.db.localPapers).get(), isEmpty);
    });

    test('to-do estimates and order travel on the list kinds like today',
        () async {
      await saba.send('list_created', {
        'id': 'l1',
        'name': 'General',
        MorePayloadKeys.sortOrder: 2,
      });
      await saba.send('list_item_added', {
        'id': 't1',
        'list_id': 'l1',
        'title': 'Gas cylinder',
        'owner': _you,
        MorePayloadKeys.estimateMinutes: 5,
        MorePayloadKeys.sortOrder: 3,
      });
      await saba.send('list_item_added', {
        'id': 't2',
        'list_id': 'l1',
        'title': 'Return the parcel',
      });
      await sync();
      Future<LocalListItem> item(_Phone p, String id) =>
          (p.db.select(p.db.localListItems)..where((t) => t.id.equals(id)))
              .getSingle();
      for (final p in [saba, ancy]) {
        expect((await item(p, 't1')).estimateMinutes, 5);
        expect((await item(p, 't1')).sortOrder, 3);
        expect((await item(p, 't2')).estimateMinutes, isNull);
        expect((await p.db.select(p.db.localLists).getSingle()).sortOrder, 2);
      }

      // A v2 phone's edit without the keys keeps them.
      await saba.send('list_item_updated', {'id': 't1', 'title': 'Gas'});
      await sync();
      expect((await item(ancy, 't1')).estimateMinutes, 5);
      expect((await item(ancy, 't1')).title, 'Gas');
      // An explicit null clears the estimate.
      await saba.send('list_item_updated', {
        'id': 't1',
        MorePayloadKeys.estimateMinutes: null,
      });
      await sync();
      expect((await item(ancy, 't1')).estimateMinutes, isNull);
      expect((await item(ancy, 't1')).sortOrder, 3);

      await saba.send('list_created', {'id': 'l2', 'name': 'Groceries'});
      await saba.send('lists_reordered', {
        'order': ['l2', 'l1'],
      });
      await sync();
      final lists = {
        for (final l in await ancy.db.select(ancy.db.localLists).get())
          l.id: l.sortOrder,
      };
      expect(lists, {'l2': 0, 'l1': 1});
    });

    test('a v20 phone that ignored the More events catches up once after '
        'upgrading', () async {
      await saba.send('list_created', {'id': 'l1', 'name': 'General'});
      await saba.send('list_item_added', {
        'id': 't1',
        'list_id': 'l1',
        'title': 'Gas cylinder',
        MorePayloadKeys.estimateMinutes: 15,
      });
      await saba.writer.saveMoodEntry(_mood('m1', shared: true));
      await saba.writer.savePaper(_paper('p1'));

      final outbox = await (saba.db.select(saba.db.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      final remote = <Map<String, dynamic>>[];
      for (final row in outbox) {
        final plain = jsonDecode(
          await crypto.decrypt(
            payload:
                crypto.deserializeFromTransportString(row.encryptedPayload),
            homeKey: key,
          ),
        ) as Map<String, dynamic>;
        // What a v20 phone kept: the list and the item without its estimate.
        if (row.eventType.startsWith('list')) {
          await ancy.store.applyEvent(
            eventId: row.id,
            homeId: _home,
            eventType: row.eventType,
            payload: Map.of(plain)..remove(MorePayloadKeys.estimateMinutes),
            timestamp: row.createdAt,
            authorId: row.actorId,
          );
        }
        remote.add({
          'id': row.id,
          'home_id': row.homeId,
          'actor_id': row.actorId,
          'event_type': row.eventType,
          'encrypted_payload': row.encryptedPayload,
          'created_at': row.createdAt.toIso8601String(),
        });
      }
      expect(
        (await ancy.db.select(ancy.db.localListItems).getSingle())
            .estimateMinutes,
        isNull,
      );

      final keysAncy = HomeKeyStore();
      await keysAncy.saveKey(_home, key);
      final engine = SyncEngineImpl(
        eventStore: EventStoreImpl(db: ancy.db, cryptoService: crypto),
        localStateStore: ancy.store,
        encryptionService: crypto,
        keyStore: keysAncy,
        getCurrentUserId: () => _ancy,
        getActiveHomeId: () => _home,
        fetchRemoteV21MoreEvents: (_) async => remote,
      );
      expect(await engine.reconcileUnprojectedV21MoreEvents(homeId: _home), 3);
      expect(await engine.reconcileUnprojectedV21MoreEvents(homeId: _home), 0,
          reason: 'runs once');
      expect(
        (await ancy.db.select(ancy.db.localListItems).getSingle())
            .estimateMinutes,
        15,
      );
      expect(await ancy.db.getMoodEntries(_home), hasLength(1));
      expect(await ancy.db.getPapers(_home), hasLength(1));
    });
  });

  group('V3.8a backup', () {
    late Directory sourceRoot;
    late Directory targetRoot;

    setUp(() async {
      sourceRoot = await Directory.systemTemp.createTemp('cove_more_src_');
      targetRoot = await Directory.systemTemp.createTemp('cove_more_dst_');
    });

    tearDown(() async {
      await sourceRoot.delete(recursive: true);
      await targetRoot.delete(recursive: true);
    });

    test('every new table and the encrypted files survive backup and restore '
        'inside the sealed envelope; a v21 backup is refused by a v20 build',
        () async {
      final source = AppDatabase(NativeDatabase.memory());
      addTearDown(source.close);
      await source.into(source.localHomes).insert(
            LocalHomesCompanion.insert(
              id: V3MoreFixture.homeId,
              name: 'Our Cove',
              createdAt: DateTime.utc(2026, 1, 1),
              createdBy: V3MoreFixture.youId,
            ),
          );
      final fixture = V3MoreFixture.today();
      await fixture.insertInto(source);
      final paths = await referencedMoreFilePaths(source);
      expect(paths, hasLength(fixture.paperFiles.length + 1));
      for (var i = 0; i < paths.length; i++) {
        final f = moreFileAt(sourceRoot, paths[i]);
        await f.parent.create(recursive: true);
        await f.writeAsBytes(_bytes(1000 + i, i));
      }
      final keys = HomeKeyStore();
      await keys.saveKey(V3MoreFixture.homeId, _bytes(32, 99));

      final payload = await BackupSnapshotService(
        db: source,
        keyStore: keys,
        filesRoot: () async => sourceRoot,
      ).export();
      expect(payload['schemaVersion'], 21);
      for (final t in _v21Tables) {
        expect((payload['tables'] as Map)[t], isNotEmpty, reason: t);
      }
      expect((payload['files'] as Map).keys.toList(), paths);

      // Through the real envelope.
      final kdf = BackupKdfParams.generate(memoryKiB: 8, iterations: 1);
      final kek = _bytes(32, 7);
      final sealed = BackupCrypto.seal(
        payload: payload,
        kek: kek,
        kdf: kdf,
        schemaVersion: 21,
        appVersion: 'test',
      );
      expect(utf8.decode(sealed, allowMalformed: true),
          isNot(contains('Car insurance')));
      final opened =
          BackupCrypto.openWithKey(BackupEnvelope.fromBytes(sealed), kek);

      final target = AppDatabase(NativeDatabase.memory());
      addTearDown(target.close);
      await BackupSnapshotService(
        db: target,
        keyStore: HomeKeyStore(),
        filesRoot: () async => targetRoot,
      ).restore(opened);
      expect(await _dumpAll(target), equals(await _dumpAll(source)));
      for (final p in paths) {
        expect(
          await moreFileAt(targetRoot, p).readAsBytes(),
          await moreFileAt(sourceRoot, p).readAsBytes(),
          reason: p,
        );
      }

      final v20 = _AppDatabaseAtV20(
        (await verifier.schemaAt(20)).newConnection(),
      );
      addTearDown(v20.close);
      await expectLater(
        BackupSnapshotService(db: v20, keyStore: HomeKeyStore())
            .restore(payload),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('a path that climbs out of the private folder is never written',
        () async {
      expect(safeMoreRelativePath('papers/a.enc'), 'papers/a.enc');
      expect(safeMoreRelativePath('/etc/passwd'), isNull);
      expect(safeMoreRelativePath('../x'), isNull);
      expect(safeMoreRelativePath('papers/../../x'), isNull);
      expect(safeMoreRelativePath(r'C:\x'), isNull);
      final target = AppDatabase(NativeDatabase.memory());
      addTearDown(target.close);
      final escape = File('${targetRoot.parent.path}/cove_escape_test.enc');
      await BackupSnapshotService(
        db: target,
        keyStore: HomeKeyStore(),
        filesRoot: () async => targetRoot,
      ).restore({
        'schemaVersion': 21,
        'tables': <String, dynamic>{},
        'files': {'../cove_escape_test.enc': base64Encode([1, 2, 3])},
      });
      expect(escape.existsSync(), isFalse);
    });

    test('a v20 backup restores on v21 with the order back-fill and folders',
        () async {
      final schema = await verifier.schemaAt(20);
      _seedV2Lists(schema.rawDatabase);
      final v20 = _AppDatabaseAtV20(schema.newConnection());
      addTearDown(v20.close);
      final payload = await BackupSnapshotService(
        db: v20,
        keyStore: HomeKeyStore(),
        filesRoot: () async => sourceRoot,
      ).export();
      expect(payload['schemaVersion'], 20);
      expect(payload['files'], isEmpty);

      final target = AppDatabase(NativeDatabase.memory());
      addTearDown(target.close);
      await BackupSnapshotService(db: target, keyStore: HomeKeyStore())
          .restore(payload);
      await _expectV21Values(target);
    });

    test(
      'size growth with 50 papers of 3 MB each (set COVE_MEASURE_BACKUP=1)',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        await db.into(db.localHomes).insert(
              LocalHomesCompanion.insert(
                id: V3MoreFixture.homeId,
                name: 'Our Cove',
                createdAt: DateTime.utc(2026, 1, 1),
                createdBy: V3MoreFixture.youId,
              ),
            );
        final kdf = BackupKdfParams.generate(memoryKiB: 8, iterations: 1);
        final kek = _bytes(32, 7);
        final keys = HomeKeyStore();
        final service = BackupSnapshotService(
          db: db,
          keyStore: keys,
          filesRoot: () async => sourceRoot,
        );
        Future<(int, Duration)> sealOnce() async {
          final sw = Stopwatch()..start();
          final payload = await service.export();
          final bytes = BackupCrypto.seal(
            payload: payload,
            kek: kek,
            kdf: kdf,
            schemaVersion: 21,
            appVersion: 'measure',
          );
          sw.stop();
          return (bytes.length, sw.elapsed);
        }

        final (baseline, _) = await sealOnce();
        final rssBefore = ProcessInfo.currentRss;
        const papers = 50;
        const size = 3 * 1024 * 1024;
        for (var i = 0; i < papers; i++) {
          final path = 'papers/m$i.enc';
          await moreFileAt(sourceRoot, path).parent.create(recursive: true);
          // Encrypted files are incompressible, like random bytes.
          await moreFileAt(sourceRoot, path).writeAsBytes(_bytes(size, i));
          await db.into(db.localPaperFiles).insert(
                LocalPaperFilesCompanion.insert(
                  id: 'f$i',
                  versionId: 'v$i',
                  position: 1,
                  localPath: path,
                  bytes: size,
                  mime: 'application/pdf',
                ),
              );
        }
        final (withFiles, took) = await sealOnce();
        final report = [
          'baseline envelope bytes: $baseline',
          'files: $papers x $size = ${papers * size}',
          'envelope bytes with files: $withFiles',
          'growth bytes: ${withFiles - baseline}',
          'growth ratio to file bytes: '
              '${((withFiles - baseline) / (papers * size)).toStringAsFixed(3)}',
          'export + seal took ms: ${took.inMilliseconds}',
          'rss before MB: ${rssBefore ~/ (1024 * 1024)}',
          'peak rss MB: ${ProcessInfo.maxRss ~/ (1024 * 1024)}',
        ].join('\n');
        final out = File('build/reports/V3.8a_backup_size.txt');
        await out.parent.create(recursive: true);
        await out.writeAsString('$report\n');
        // ignore: avoid_print
        print(report);
        expect(withFiles, greaterThan(papers * size));
      },
      skip: Platform.environment['COVE_MEASURE_BACKUP'] == null,
      timeout: const Timeout(Duration(minutes: 20)),
    );
  });

  group('V3.8a fixture', () {
    test('covers estimates, owners, done items, a week of mood for two with '
        'shared and private days, eight folders, every visibility and kind, '
        'expired and soon-expiring papers', () async {
      final f = V3MoreFixture.today();
      expect(f.lists.map((l) => l.name), ['General', 'Groceries', 'Goa packing']);
      expect(f.items.where((i) => i.estimateMinutes != null), isNotEmpty);
      expect(f.items.where((i) => i.owner != null), isNotEmpty);
      expect(f.items.where((i) => i.owner == null), isNotEmpty);
      expect(f.items.where((i) => i.isCompleted), isNotEmpty);
      final goa = f.items.where((i) => i.listId == 'list_goa');
      expect(goa.where((i) => i.isCompleted), hasLength(2));
      expect(goa, hasLength(4));

      expect(f.moodEntries, hasLength(14));
      for (final m in [V3MoreFixture.youId, V3MoreFixture.ancyId]) {
        final mine = f.moodEntries.where((e) => e.memberId == m);
        expect(mine.map((e) => e.date).toSet(), hasLength(7));
        expect(mine.where((e) => e.isShared), isNotEmpty);
        expect(mine.where((e) => !e.isShared), isNotEmpty);
      }
      for (final e in f.moodEntries) {
        expect(e.level, inInclusiveRange(1, 5));
        expect(e.fine, inInclusiveRange(0, 100));
      }
      expect(f.moodAttachments.single.localPath, isNot(startsWith('/')));

      expect(f.folders.map((x) => x.name), [
        'IDs',
        'Insurance',
        'Education',
        'Medical',
        'Work',
        'Home',
        'Vehicle',
        'Warranties',
      ]);
      expect(f.papers, hasLength(19));
      final counts = <String, int>{};
      final private = <String, int>{};
      for (final p in f.papers) {
        counts[p.folderId] = (counts[p.folderId] ?? 0) + 1;
        if (p.visibility == 'justOwner') {
          private[p.folderId] = (private[p.folderId] ?? 0) + 1;
        }
      }
      String id(String k) => defaultDocFolderId(V3MoreFixture.homeId, k);
      expect(counts, {
        id('ids'): 4,
        id('insurance'): 3,
        id('education'): 2,
        id('medical'): 3,
        id('work'): 1,
        id('home'): 2,
        id('vehicle'): 2,
        id('warranties'): 2,
      });
      expect(private.values.fold<int>(0, (a, b) => a + b), 5);
      for (final v in MoreValues.paperVisibilities) {
        expect(f.papers.where((p) => p.visibility == v), isNotEmpty);
      }
      for (final k in MoreValues.paperKinds) {
        expect(f.papers.where((p) => p.kind == k), isNotEmpty);
      }
      final today = formatTimeDateKey(V3MoreFixture.now);
      final soon = formatTimeDateKey(
        V3MoreFixture.now.add(const Duration(days: 60)),
      );
      expect(
        f.papers.where((p) => p.endsOn != null && p.endsOn!.compareTo(today) < 0),
        isNotEmpty,
        reason: 'expired',
      );
      expect(
        f.papers.where(
          (p) =>
              p.endsOn != null &&
              p.endsOn!.compareTo(today) >= 0 &&
              p.endsOn!.compareTo(soon) <= 0,
        ),
        hasLength(2),
        reason: 'car insurance and the fridge',
      );
      expect(V3MoreFixture.dayOne().papers, isEmpty);
      expect(V3MoreFixture.dayOne().folders, hasLength(8));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await f.insertInto(db);
      expect(await db.getPapers(V3MoreFixture.homeId), hasLength(19));
    });
  });
}
