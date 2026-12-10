// V3.18f: a shared paper's files arrive on the other phone. Two phones (owner
// and partner) over the in-memory fake storage; never the live project.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_file_downloads.dart';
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
  return Uint8List.fromList([
    ...head,
    ...List<int>.generate(n - head.length, (_) => r.nextInt(256)),
  ]);
}

PaperUpload _up(int seed, {int n = 600}) => PaperUpload(_pdf(n, seed));

class _Phone {
  _Phone(
    this.userId,
    this.db,
    this.root,
    this.keys,
    this.storage, {
    Future<void> Function(File, Uint8List)? writeBytes,
  }) : store = LocalStateStoreImpl(db, moreFilesRoot: () async => root) {
    writer = MoreWriter(db: db, dispatch: _dispatch, now: () => now);
    files = PaperFileStore(db: db, keyStore: keys, root: () async => root);
    transfers = FileTransfers(db, clock: () => now);
    uploads = PaperFileUploads(
      db: db,
      transfers: transfers,
      store: files,
      viewerId: () => userId,
    );
    repo = PapersRepository(
      db: db,
      writer: writer,
      files: files,
      now: () => now,
      uploads: uploads,
    );
    service = FileSyncService(
      db: db,
      storage: storage,
      writer: writer,
      filesRoot: () async => root,
      transfers: transfers,
      clock: () => now,
      placer: PaperFileDownloads(db: db, store: files).place,
      writeBytes: writeBytes ?? _plainWrite,
    );
  }

  static Future<void> _plainWrite(File f, Uint8List b) =>
      f.writeAsBytes(b, flush: true);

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
  final Set<int> _relayed = <int>{};
  var _replays = 0;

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

  Future<void> _apply(_Phone to, (String, Map<String, dynamic>) e, String id) =>
      to.store.applyEvent(
        eventId: id,
        homeId: _home,
        eventType: e.$1,
        payload: e.$2,
        timestamp: now,
        authorId: userId,
      );

  /// Sends the events [to] has not had yet, or only those [where] picks
  /// (the others stay for a later relay).
  Future<void> relayTo(
    _Phone to, {
    bool Function(String type, Map<String, dynamic> p)? where,
  }) async {
    for (var i = 0; i < sent.length; i++) {
      if (_relayed.contains(i)) continue;
      final e = sent[i];
      if (where != null && !where(e.$1, e.$2)) continue;
      _relayed.add(i);
      await _apply(to, e, '$userId-relay-$i');
    }
  }

  /// Applies the whole log again, as a replay after a restart or an older
  /// build catching up does.
  Future<void> replayAllTo(_Phone to) async {
    _replays++;
    for (var i = 0; i < sent.length; i++) {
      await _apply(to, sent[i], '$userId-replay$_replays-$i');
    }
  }

  Iterable<Map<String, dynamic>> ofKind(String kind) =>
      sent.where((e) => e.$1 == kind).map((e) => e.$2);

  Future<List<LocalPaperFile>> filesOf(String paperId) async {
    final rows = await db
        .customSelect(
          'SELECT f.* FROM local_paper_files f JOIN local_paper_versions v '
          'ON v.id = f.version_id WHERE v.paper_id = ? '
          'ORDER BY v.added_at, f.position',
          variables: [Variable.withString(paperId)],
          readsFrom: {db.localPaperFiles, db.localPaperVersions},
        )
        .get();
    return [for (final r in rows) db.localPaperFiles.map(r.data)];
  }

  Future<List<LocalPaperVersion>> versionsOf(String paperId) =>
      (db.select(db.localPaperVersions)
            ..where((t) => t.paperId.equals(paperId))
            ..orderBy([(t) => OrderingTerm(expression: t.addedAt)]))
          .get();

  Uint8List disk(LocalPaperFile f) =>
      File('${root.path}/${f.localPath}').readAsBytesSync();

  List<String> filesOnDisk() {
    final dir = Directory('${root.path}/papers');
    if (!dir.existsSync()) return const [];
    return [
      for (final e in dir.listSync(recursive: true))
        if (e is File) e.path.substring(root.path.length + 1),
    ]..sort();
  }

  Future<LocalFileTransfer?> row(String fileId) => transfers.get(fileId);

  Future<LocalPaper> add({List<PaperUpload>? files}) => repo.addPaper(
    homeId: _home,
    folderId: _folder,
    name: 'Car insurance',
    ownerMemberId: userId,
    visibility: 'both',
    endsOn: '2027-06-01',
    uploads: files ?? [_up(1), _up(2)],
  );
}

Future<_Phone> _phone(
  String userId,
  FakeFileSyncStorage storage, {
  int keyByte = 7,
  Future<void> Function(File, Uint8List)? writeBytes,
}) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await db
      .into(db.localHomes)
      .insert(
        LocalHomesCompanion.insert(
          id: _home,
          name: 'Our Cove',
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: _you,
        ),
      );
  await db.ensureDefaultDocFolders(_home);
  final root = await Directory.systemTemp.createTemp('cove_paper_down_');
  addTearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });
  final keys = HomeKeyStore();
  if (keyByte >= 0) {
    await keys.saveKey(
      _home,
      Uint8List.fromList(List<int>.filled(32, keyByte)),
    );
  }
  return _Phone(userId, db, root, keys, storage, writeBytes: writeBytes);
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

  /// Owner adds a shared paper, uploads, and relays everything to partner.
  Future<LocalPaper> sharedPaper({List<PaperUpload>? files}) async {
    final p = await owner.add(files: files);
    await owner.service.run();
    await owner.relayTo(partner);
    return p;
  }

  test('two files on phone A arrive on phone B: byte-identical, same version, '
      'same order', () async {
    final p = await sharedPaper();
    final paper = (await partner.db.getPapers(_home)).single;
    expect(await partner.files.incomingStatus(paper), PaperFileStatus.waiting);

    await partner.service.run();

    final mine = await owner.filesOf(p.id);
    final theirs = await partner.filesOf(p.id);
    expect(theirs.map((f) => f.id), mine.map((f) => f.id));
    expect(theirs.map((f) => f.position), mine.map((f) => f.position));
    for (var i = 0; i < mine.length; i++) {
      expect(theirs[i].versionId, mine[i].versionId);
      expect(theirs[i].bytes, mine[i].bytes);
      expect(theirs[i].mime, mine[i].mime);
      expect(
        theirs[i].localPath,
        PaperFileStore.relativePathFor(p.id, mine[i].id),
      );
      // Sealed all the way: the same sealed bytes as the sender's.
      expect(partner.disk(theirs[i]), owner.disk(mine[i]));
      expect(partner.disk(theirs[i]), storage.objects['$_home/${mine[i].id}']);
      // Opens like every other file, with the same key.
      expect(
        await partner.files.status(theirs[i], paper: paper, viewerId: _ancy),
        PaperFileStatus.here,
      );
      expect(
        await partner.files.read(theirs[i], homeId: _home),
        await owner.files.read(mine[i], homeId: _home),
      );
    }
    final ov = (await owner.versionsOf(p.id)).single;
    final pv = (await partner.versionsOf(p.id)).single;
    expect(pv.id, ov.id);
    expect(pv.addedAt, ov.addedAt);
    expect(pv.endsOn, ov.endsOn);
    expect(pv.isCurrent, isTrue);

    // Each row is done and `file_received` went for each file.
    for (final f in mine) {
      expect((await partner.row(f.id))!.state, FileTransferState.done);
    }
    expect(
      partner.ofKind(MoreEventTypes.fileReceived).map((e) => e['file_id']),
      unorderedEquals(mine.map((f) => f.id)),
    );
    // And the sender learns it.
    await partner.relayTo(owner);
    for (final f in mine) {
      expect((await owner.row(f.id))!.receivedAt, isNotNull);
    }
    // The partner never sends it back.
    expect(
      (await partner.db.select(partner.db.localFileTransfers).get()).where(
        (r) => r.direction == FileTransferDirection.up,
      ),
      isEmpty,
    );
  });

  test('status: waiting, coming now, then here', () async {
    final p = await sharedPaper(files: [_up(1)]);
    final paper = (await partner.db.getPapers(_home)).single;
    final id = (await owner.filesOf(p.id)).single.id;
    expect(await partner.files.incomingStatus(paper), PaperFileStatus.waiting);
    await partner.transfers.markWorking(id);
    expect(
      await partner.files.incomingStatus(paper),
      PaperFileStatus.comingNow,
    );
    await partner.transfers.markPaused(id, FileTransferState.waiting);
    await partner.service.run();
    final f = (await partner.filesOf(p.id)).single;
    expect(
      await partner.files.status(f, paper: paper, viewerId: _ancy),
      PaperFileStatus.here,
    );
    // Nothing queued: what a paper with no transfer shows, as before.
    await partner.transfers.clearAll();
    expect(
      await partner.files.incomingStatus(paper),
      PaperFileStatus.onOtherPhone,
    );
  });

  group('which version is current', () {
    test('a newer version arriving later becomes current', () async {
      final p = await sharedPaper(files: [_up(1)]);
      await partner.service.run();
      owner.now = owner.now.add(const Duration(days: 30));
      await owner.repo.addNewVersion(
        p.id,
        endsOn: '2028-06-01',
        uploads: [_up(2)],
      );
      await owner.service.run();
      await owner.relayTo(partner);
      await partner.service.run();

      final ov = await owner.versionsOf(p.id);
      final pv = await partner.versionsOf(p.id);
      expect(pv.map((v) => v.id), ov.map((v) => v.id));
      expect(pv.map((v) => v.isCurrent), [false, true]);
      expect(pv.last.endsOn, '2028-06-01');
    });

    test('an old version arriving after a new one does not take over, '
        'whatever its is_current hint says', () async {
      // v1 uploads while current (hint true), v2 afterwards.
      final p = await owner.add(files: [_up(1)]);
      await owner.service.run();
      owner.now = owner.now.add(const Duration(days: 30));
      await owner.repo.addNewVersion(
        p.id,
        endsOn: '2028-06-01',
        uploads: [_up(2)],
      );
      await owner.service.run();
      final stored = owner.ofKind(MoreEventTypes.fileStored).toList();
      expect(stored.map((e) => e['is_current']), [true, true]);
      final v1File = stored.first['file_id'];
      final v2 = stored.last['version_id'];

      // The paper and v2 come first; v1's file is held back.
      await owner.relayTo(
        partner,
        where: (t, e) =>
            !(t == MoreEventTypes.fileStored && e['file_id'] == v1File),
      );
      await partner.service.run();
      expect((await partner.versionsOf(p.id)).single.id, v2);

      // v1 arrives late, out of order.
      await owner.relayTo(partner);
      await partner.service.run();
      final pv = await partner.versionsOf(p.id);
      expect(pv, hasLength(2));
      expect(pv.firstWhere((v) => v.isCurrent).id, v2);
      expect(pv.where((v) => v.isCurrent), hasLength(1));
    });

    test('the rule: latest added-at wins, ties to the larger id', () async {
      final p = await sharedPaper(files: [_up(1)]);
      await partner.service.run();
      final at = DateTime.utc(2027, 1, 1);
      for (final id in ['v-b', 'v-a', 'v-c']) {
        await partner.db
            .into(partner.db.localPaperVersions)
            .insert(
              LocalPaperVersionsCompanion.insert(
                id: id,
                paperId: p.id,
                addedAt: id == 'v-a'
                    ? at
                    : at.subtract(const Duration(days: 1)),
              ),
            );
      }
      await markCurrentVersion(partner.db, p.id);
      expect(
        (await partner.versionsOf(
          p.id,
        )).where((v) => v.isCurrent).map((v) => v.id),
        ['v-a'],
      );
      await partner.db
          .into(partner.db.localPaperVersions)
          .insert(
            LocalPaperVersionsCompanion.insert(
              id: 'v-z',
              paperId: p.id,
              addedAt: at,
            ),
          );
      await markCurrentVersion(partner.db, p.id);
      expect(
        (await partner.versionsOf(
          p.id,
        )).where((v) => v.isCurrent).map((v) => v.id),
        ['v-z'],
      );
    });
  });

  test(
    'the files come before the paper: they wait, then arrive with it',
    () async {
      final p = await owner.add();
      await owner.service.run();
      var kicks = 0;
      partner.store.onFileEvent = () => kicks++;

      await owner.relayTo(
        partner,
        where: (t, _) => t == MoreEventTypes.fileStored,
      );
      await partner.service.run();
      expect(storage.downloads, 0, reason: 'nothing to place them in yet');
      final ids = (await owner.filesOf(p.id)).map((f) => f.id);
      for (final id in ids) {
        expect((await partner.row(id))!.state, FileTransferState.waiting);
        expect((await partner.row(id))!.tries, 0);
      }
      expect(partner.filesOnDisk(), isEmpty);

      final before = kicks;
      await owner.relayTo(partner); // paper_saved
      expect(
        kicks,
        greaterThan(before),
        reason: 'paper_saved starts the engine',
      );
      await partner.service.run();
      expect((await partner.filesOf(p.id)).map((f) => f.id), ids);
    },
  );

  test(
    'the paper is withdrawn mid-transfer: the transfer and bytes go',
    () async {
      final p = await sharedPaper();
      storage.delay = const Duration(milliseconds: 60);
      final run = partner.service.run();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await owner.repo.deletePaper(p.id);
      expect(owner.ofKind(MoreEventTypes.paperWithdrawn), hasLength(1));
      await owner.relayTo(partner);
      await run;

      expect(await partner.db.getPapers(_home), isEmpty);
      expect(await partner.filesOf(p.id), isEmpty);
      expect(await partner.versionsOf(p.id), isEmpty);
      expect(await partner.transfers.forParent(p.id), isEmpty);
      expect(partner.filesOnDisk(), isEmpty);
      expect(partner.ofKind(MoreEventTypes.fileReceived), isEmpty);
    },
  );

  test('a paper deleted here drops its waiting files', () async {
    final p = await sharedPaper(files: [_up(1)]);
    await (partner.db.update(partner.db.localPapers)
          ..where((t) => t.id.equals(p.id)))
        .write(LocalPapersCompanion(deletedAt: Value(partner.now)));
    await partner.service.run();
    expect(await partner.transfers.forParent(p.id), isEmpty);
    expect(partner.filesOnDisk(), isEmpty);
  });

  test(
    'withdrawn after arriving: the files are swept with the paper',
    () async {
      final p = await sharedPaper();
      await partner.service.run();
      expect(partner.filesOnDisk(), hasLength(2));
      await owner.repo.deletePaper(p.id);
      await owner.relayTo(partner);
      // V3.18h: the withdrawal itself takes the bytes and rows.
      expect(partner.filesOnDisk(), isEmpty);
      expect(await partner.versionsOf(p.id), isEmpty);
      await partner.files.sweepOrphans();
      expect(partner.filesOnDisk(), isEmpty);
      expect(await partner.filesOf(p.id), isEmpty);
    },
  );

  for (final (name, make) in [
    ('a tampered object', () async => _phone(_ancy, storage)),
    (
      'a file that does not open with this phone\'s key',
      () async => _phone(_ancy, storage, keyByte: 9),
    ),
  ]) {
    test(
      '$name is deleted and fails as badFile; the paper keeps working',
      () async {
        partner = await make();
        final p = await sharedPaper(files: [_up(1)]);
        final id = (await owner.filesOf(p.id)).single.id;
        if (name.startsWith('a tampered')) {
          storage.tamper = (n) {
            // Same size, still looks sealed, but a byte of the body changed.
            final b = Uint8List.fromList(storage.objects[n]!);
            b[b.length - 5] ^= 0xFF;
            return b;
          };
        }
        await partner.service.run();
        final r = (await partner.row(id))!;
        expect(r.state, FileTransferState.failed);
        expect(r.reason, 'badFile');
        expect(partner.filesOnDisk(), isEmpty);
        expect(await partner.filesOf(p.id), isEmpty);
        expect(await partner.versionsOf(p.id), isEmpty);
        expect(partner.ofKind(MoreEventTypes.fileReceived), isEmpty);
        // The paper is still there and still editable.
        expect(
          (await partner.db.getPapers(_home)).single.name,
          'Car insurance',
        );
        expect(storage.objects, contains('$_home/$id'), reason: 'not received');
      },
    );
  }

  test('no room: failed noRoom and nothing partial on disk', () async {
    partner = await _phone(
      _ancy,
      storage,
      writeBytes: (f, b) async {
        await f.writeAsBytes(b.sublist(0, b.length ~/ 2), flush: true);
        throw FileSystemException(
          'write failed',
          f.path,
          const OSError('No space left on device', 28),
        );
      },
    );
    final p = await sharedPaper(files: [_up(1)]);
    final id = (await owner.filesOf(p.id)).single.id;
    await partner.service.run();
    final r = (await partner.row(id))!;
    expect(r.state, FileTransferState.failed);
    expect(r.reason, 'noRoom');
    expect(r.tries, 1);
    expect(partner.filesOnDisk(), isEmpty, reason: 'no .part, no .enc');
    expect(await partner.filesOf(p.id), isEmpty);
    expect(partner.ofKind(MoreEventTypes.fileReceived), isEmpty);
  });

  test('the same event twice places the file once', () async {
    final p = await sharedPaper(files: [_up(1)]);
    await partner.service.run();
    await owner.replayAllTo(partner);
    await partner.service.run();
    expect(storage.downloads, 1);
    expect(await partner.filesOf(p.id), hasLength(1));
    expect(await partner.versionsOf(p.id), hasLength(1));
    expect(partner.ofKind(MoreEventTypes.fileReceived), hasLength(1));
  });

  test('a replay of the whole log leaves the same files', () async {
    final p = await sharedPaper();
    owner.now = owner.now.add(const Duration(days: 30));
    await owner.repo.addNewVersion(
      p.id,
      endsOn: '2028-06-01',
      uploads: [_up(3)],
    );
    await owner.service.run();
    await owner.relayTo(partner);
    await partner.service.run();
    final files = await partner.filesOf(p.id);
    final versions = await partner.versionsOf(p.id);
    final disk = partner.filesOnDisk();
    final bytes = [for (final f in files) partner.disk(f)];
    final downloads = storage.downloads;
    expect(files, hasLength(3));

    // After the stored copies are gone (received), a full replay.
    await partner.relayTo(owner);
    storage.objects.clear();
    await owner.replayAllTo(partner);
    await partner.service.run();

    expect(await partner.filesOf(p.id), files);
    expect(await partner.versionsOf(p.id), versions);
    expect(partner.filesOnDisk(), disk);
    expect([for (final f in files) partner.disk(f)], bytes);
    expect(storage.downloads, downloads);
    expect(await partner.transfers.due(partner.now), isEmpty);
  });
}
