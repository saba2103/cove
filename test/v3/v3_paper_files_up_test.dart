// V3.18e: a shared paper's files go to the other phone. Two phones (owner
// and partner) over the in-memory fake storage; never the live project.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_file_uploads.dart';
import 'package:cove/v3/documents/papers_repository.dart';
import 'package:cove/v3/more/files/file_sync_service.dart';
import 'package:cove/v3/more/files/file_sync_storage.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _home = '7c1d2e3f-0000-4a00-8b00-00000000aa01';
const String _you = 'user_saba';
const String _ancy = 'user_ancy';
const String _folder = 'doc_folder:$_home:insurance';

Uint8List _pdf(int n, int seed) {
  final r = Random(seed);
  final head = utf8.encode('%PDF-1.7\n');
  return Uint8List.fromList(
      [...head, ...List<int>.generate(n - head.length, (_) => r.nextInt(256))]);
}

PaperUpload _up(int seed, {int n = 600}) => PaperUpload(_pdf(n, seed));

class _Phone {
  _Phone(this.userId, this.db, this.root, this.keys, this.storage)
      : store = LocalStateStoreImpl(db) {
    writer = MoreWriter(db: db, dispatch: _dispatch, now: () => now);
    files = PaperFileStore(db: db, keyStore: keys, root: () async => root);
    transfers = FileTransfers(db, clock: () => now);
    uploads = PaperFileUploads(
        db: db, transfers: transfers, store: files, viewerId: () => userId);
    repo = PapersRepository(
        db: db, writer: writer, files: files, now: () => now, uploads: uploads);
    service = FileSyncService(
      db: db,
      storage: storage,
      writer: writer,
      filesRoot: () async => root,
      transfers: transfers,
      clock: () => now,
    );
  }

  final String userId;
  final AppDatabase db;
  final Directory root;
  final HomeKeyStore keys;
  final FakeFileSyncStorage storage;
  final LocalStateStoreImpl store;
  final List<(String, Map<String, dynamic>)> sent = [];
  late final MoreWriter writer;
  late final PaperFileStore files;
  late final FileTransfers transfers;
  late final PaperFileUploads uploads;
  late final PapersRepository repo;
  late final FileSyncService service;
  DateTime now = DateTime.utc(2026, 12, 10, 9);
  var _seq = 0;

  Future<void> _dispatch({
    required String eventType,
    required Map<String, dynamic> payload,
    String? homeId,
  }) async {
    sent.add((eventType, payload));
    await store.applyEvent(
      eventId: '$userId-${_seq++}',
      homeId: homeId ?? _home,
      eventType: eventType,
      payload: payload,
      timestamp: now,
      authorId: userId,
    );
  }

  Future<void> relayTo(_Phone to) async {
    for (var i = 0; i < sent.length; i++) {
      final (type, payload) = sent[i];
      await to.store.applyEvent(
        eventId: '$userId-relay-$i',
        homeId: _home,
        eventType: type,
        payload: payload,
        timestamp: now,
        authorId: userId,
      );
    }
  }

  Iterable<Map<String, dynamic>> stored() =>
      sent.where((e) => e.$1 == MoreEventTypes.fileStored).map((e) => e.$2);

  Future<List<LocalFileTransfer>> ups() async =>
      (await db.select(db.localFileTransfers).get())
          .where((r) => r.direction == FileTransferDirection.up)
          .toList();

  Future<List<String>> fileIds(String paperId) async {
    final rows = await db.customSelect(
      'SELECT f.id AS id FROM local_paper_files f JOIN local_paper_versions v '
      'ON v.id = f.version_id WHERE v.paper_id = ? ORDER BY f.position',
      variables: [Variable.withString(paperId)],
    ).get();
    return [for (final r in rows) r.read<String>('id')];
  }

  Future<LocalPaper> add({String visibility = 'both', List<PaperUpload>? files}) =>
      repo.addPaper(
        homeId: _home,
        folderId: _folder,
        name: 'Car insurance',
        ownerMemberId: userId,
        visibility: visibility,
        uploads: files ?? [_up(1), _up(2)],
      );
}

Future<_Phone> _phone(String userId, FakeFileSyncStorage storage) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await db.into(db.localHomes).insert(LocalHomesCompanion.insert(
        id: _home,
        name: 'Our Cove',
        createdAt: DateTime.utc(2026, 1, 1),
        createdBy: _you,
      ));
  await db.ensureDefaultDocFolders(_home);
  final root = await Directory.systemTemp.createTemp('cove_paper_up_');
  addTearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });
  final keys = HomeKeyStore();
  await keys.saveKey(_home, Uint8List.fromList(List<int>.filled(32, 7)));
  return _Phone(userId, db, root, keys, storage);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late FakeFileSyncStorage storage;
  late _Phone owner;
  late _Phone partner;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    storage = FakeFileSyncStorage();
    owner = await _phone(_you, storage);
    partner = await _phone(_ancy, storage);
  });

  test('a shared paper with two files: both queued, uploaded, two file_stored',
      () async {
    final p = await owner.add();
    final ids = await owner.fileIds(p.id);
    expect((await owner.ups()).map((r) => r.fileId), unorderedEquals(ids));
    // The details event went before anything about files.
    expect(owner.sent.first.$1, MoreEventTypes.paperSaved);

    await owner.service.run();

    expect(storage.uploads, 2);
    expect(storage.objects.keys, unorderedEquals(ids.map((i) => '$_home/$i')));
    final stored = owner.stored().toList();
    expect(stored.map((e) => e['file_id']), unorderedEquals(ids));
    for (final e in stored) {
      expect(e['owner'], 'paper');
      expect(e['parent_id'], p.id);
      expect(e['version_id'], isA<String>());
      expect(e['is_current'], true);
    }
    // The sealed bytes went, unchanged.
    for (final id in ids) {
      final disk = File('${owner.root.path}/papers/${p.id}/$id.enc').readAsBytesSync();
      expect(storage.objects['$_home/$id'], disk);
    }
  });

  test('a "Just you" paper queues nothing; made shared later, its files go',
      () async {
    final p = await owner.add(visibility: 'justOwner');
    expect(await owner.ups(), isEmpty);
    await owner.service.run();
    expect(storage.uploads, 0);

    await owner.repo.setVisibility(p.id, 'both', viewerId: _you);
    final kinds = owner.sent.map((e) => e.$1).toList();
    expect(kinds, [MoreEventTypes.paperSaved]);
    expect(await owner.ups(), hasLength(2));
    await owner.service.run();
    expect(storage.uploads, 2);
    expect(owner.stored(), hasLength(2));
    expect(owner.sent.first.$1, MoreEventTypes.paperSaved);
  });

  test('made "Just you" again: nothing new goes, nothing stays queued',
      () async {
    final p = await owner.add();
    await owner.service.run();
    expect(storage.uploads, 2);

    // A new version is queued, then the paper is taken back before it goes.
    await owner.repo.addNewVersion(p.id, endsOn: '2027-12-01', uploads: [_up(9)]);
    expect((await owner.ups()).where((r) => r.storedAt == null), hasLength(1));
    await owner.repo.setVisibility(p.id, 'justOwner', viewerId: _you);
    expect((await owner.ups()).where((r) => r.storedAt == null), isEmpty);

    // V3.18h: the copies stored before are queued for removal, then go.
    expect((await owner.ups()).where((r) => r.storedAt != null), isEmpty);
    await owner.service.run();
    expect(storage.uploads, 2);
    expect(owner.stored(), hasLength(2));
    expect(storage.objects, isEmpty);

    // A version added while "Just you" queues nothing either.
    await owner.repo.addNewVersion(p.id, endsOn: '2028-12-01', uploads: [_up(10)]);
    expect((await owner.ups()).where((r) => r.storedAt == null), isEmpty);
  });

  test('a new version queues only its new files, current first, new ids',
      () async {
    final p = await owner.add();
    await owner.service.run();
    final before = (await owner.fileIds(p.id)).toSet();

    await owner.repo.addNewVersion(p.id,
        endsOn: '2027-12-01', uploads: [_up(1), _up(3)]); // same bytes as before
    final now = (await owner.fileIds(p.id)).toSet().difference(before);
    expect(now, hasLength(2));
    final waiting =
        (await owner.ups()).where((r) => r.state == FileTransferState.waiting);
    expect(waiting.map((r) => r.fileId).toSet(), now);

    await owner.service.run();
    expect(storage.uploads, 4);
    final latest = owner.stored().skip(2).toList();
    expect(latest.map((e) => e['file_id']).toSet(), now);
    expect(latest.every((e) => e['is_current'] == true), isTrue);
    expect(storage.objects, hasLength(4)); // a new id is a new stored object

    // A details-only edit touches no file.
    await owner.repo.editPaper(p.id, name: 'Car insurance 2027');
    expect(owner.stored(), hasLength(4));
    expect((await owner.ups()).where((r) => r.state != FileTransferState.done),
        isEmpty);
  });

  test('made shared: all versions go, current version first', () async {
    final p = await owner.add(visibility: 'justOwner', files: [_up(1)]);
    owner.now = owner.now.add(const Duration(days: 1));
    await owner.repo.addNewVersion(p.id, endsOn: '2027-12-01', uploads: [_up(2), _up(3)]);
    final cur = (await owner.repo.currentVersion(p.id))!;
    final curIds = (await owner.repo.filesOf(cur.id)).map((f) => f.id).toList();

    await owner.repo.setVisibility(p.id, 'both', viewerId: _you);
    final due = await owner.transfers.due(owner.now);
    expect(due.map((r) => r.fileId).take(2).toList(), curIds);
    expect(due, hasLength(3));

    await owner.service.run();
    final stored = owner.stored().toList();
    expect(stored.map((e) => e['is_current']), [true, true, false]);
  });

  test('the existing-files pass runs once; missing files skipped', () async {
    // Papers shared before the update: no uploads hook yet.
    final old = PapersRepository(
        db: owner.db, writer: owner.writer, files: owner.files, now: () => owner.now);
    final a = await old.addPaper(
        homeId: _home, folderId: _folder, name: 'Tax', ownerMemberId: _you,
        visibility: 'both', uploads: [_up(1), _up(2)]);
    await old.addPaper(
        homeId: _home, folderId: _folder, name: 'Will', ownerMemberId: _you,
        uploads: [_up(3)]); // "Just you"
    final gone = await old.addPaper(
        homeId: _home, folderId: _folder, name: 'Old', ownerMemberId: _you,
        visibility: 'both', uploads: [_up(4)]);
    await old.deletePaper(gone.id);
    final ids = await owner.fileIds(a.id);
    // One file did not come back after a restore.
    File('${owner.root.path}/papers/${a.id}/${ids[1]}.enc').deleteSync();
    expect(await owner.ups(), isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(await owner.uploads.queueExistingOnce(prefs: prefs), isTrue);
    expect((await owner.ups()).map((r) => r.fileId), [ids[0]]);
    expect(prefs.getBool(PaperFileUploads.existingPassKey), isTrue);

    await owner.service.run();
    expect(storage.uploads, 1);
    await owner.transfers.clearAll();

    expect(await owner.uploads.queueExistingOnce(prefs: prefs), isFalse);
    expect(await owner.ups(), isEmpty);
  });

  test('the partner never uploads', () async {
    final p = await owner.add();
    await owner.service.run();
    await owner.relayTo(partner);
    expect(await partner.db.getPapers(_home), hasLength(1));

    // Not on the partner's add, version, sharing or first-run paths.
    expect(await partner.uploads.queueExistingOnce(
        prefs: await SharedPreferences.getInstance()), isTrue);
    final shared = (await partner.db.getPapers(_home)).single;
    expect(await partner.uploads.queuePaper(shared), 0);
    await partner.repo.addNewVersion(p.id, endsOn: '2027-12-01', uploads: [_up(5)]);
    await partner.repo.setVisibility(p.id, 'justOwner', viewerId: _ancy);
    await partner.repo.setVisibility(p.id, 'both', viewerId: _ancy);
    expect(await partner.ups(), isEmpty);

    final before = storage.uploads;
    await partner.service.run();
    expect(storage.uploads, before);
    expect(partner.stored(), isEmpty);
  });

  test('a 10 MB file goes; a 10 MB plus one file is refused', () async {
    const max = PaperFileLimits.maxBytes;
    final p = await owner.add(files: [_up(1, n: max)]);
    await owner.service.run();
    expect(storage.uploads, 1);
    expect(owner.stored(), hasLength(1));

    // The store refuses it when added ...
    await expectLater(
        owner.repo.addNewVersion(p.id, uploads: [_up(2, n: max + 1)]),
        throwsA(isA<PaperFileRefusedException>()));
    // ... and a file over the limit from before is 'refused', never sent.
    final v = (await owner.repo.currentVersion(p.id))!;
    await owner.db.into(owner.db.localPaperFiles).insert(LocalPaperFilesCompanion.insert(
          id: 'f0a1b2c3-0000-4000-8000-000000000001',
          versionId: v.id,
          position: 2,
          localPath: 'papers/${p.id}/big.enc',
          bytes: max + 1,
          mime: 'application/pdf',
        ));
    await owner.uploads.queuePaper((await owner.db.getPapers(_home)).single);
    final big = await owner.transfers.get('f0a1b2c3-0000-4000-8000-000000000001');
    expect(big!.state, FileTransferState.refused);
    expect(await owner.transfers.due(owner.now), isEmpty);
    await owner.service.run();
    expect(storage.uploads, 1);
  });
}
