// V3.18h: taking back and deleting files removes the stored copy. Two phones
// (Saba owns, Ancy receives) over the in-memory fake storage; never the live
// project.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cove/features/profile/delete_data_dialog.dart';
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
import 'package:cove/v3/more/mood/mood_data.dart' show moodEntryId;
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _home = '7c1d2e3f-0000-4a00-8b00-00000000aa01';
const String _otherHome = '7c1d2e3f-0000-4a00-8b00-00000000bb02';
const String _you = 'user_saba';
const String _ancy = 'user_ancy';
const String _folder = 'doc_folder:$_home:insurance';
const String _date = '2026-12-10';

Uint8List _pdf(int n, int seed) {
  final r = Random(seed);
  final head = utf8.encode('%PDF-1.7\n');
  return Uint8List.fromList([
    ...head,
    ...List<int>.generate(n - head.length, (_) => r.nextInt(256)),
  ]);
}

PaperUpload _up(int seed) => PaperUpload(_pdf(600, seed));

/// Records every name any phone asks to remove.
class _Storage extends FakeFileSyncStorage {
  final List<String> removed = <String>[];

  @override
  Future<void> remove(List<String> remoteNames) async {
    await super.remove(remoteNames);
    removed.addAll(remoteNames);
  }
}

class _Phone {
  _Phone(this.userId, this.db, this.root, this.keys, this.storage)
      : store = LocalStateStoreImpl(db, moreFilesRoot: () async => root) {
    transfers = FileTransfers(db, clock: () => now);
    files = PaperFileStore(db: db, keyStore: keys, root: () async => root);
    vault = MoodFileVault(keyStore: keys, root: () async => root);
    moodUploads = MoodFileUploads(
      db: db,
      transfers: transfers,
      root: () async => root,
      vault: vault,
      viewerId: () => userId,
    );
    writer = MoreWriter(
      db: db,
      dispatch: _dispatch,
      now: () => now,
      afterMoodSaved: moodUploads.entrySaved,
    );
    repo = PapersRepository(
      db: db,
      writer: writer,
      files: files,
      now: () => now,
      uploads: PaperFileUploads(
        db: db,
        transfers: transfers,
        store: files,
        viewerId: () => userId,
      ),
    );
    service = FileSyncService(
      db: db,
      storage: storage,
      writer: writer,
      filesRoot: () async => root,
      transfers: transfers,
      clock: () => now,
      placer: fileSyncPlacer(
        paper: PaperFileDownloads(db: db, store: files).place,
        mood: MoodFileDownloads(db: db, vault: vault).place,
      ),
    );
  }

  final String userId;
  final AppDatabase db;
  final Directory root;
  final HomeKeyStore keys;
  final _Storage storage;
  final LocalStateStoreImpl store;
  final List<(String, Map<String, dynamic>)> sent = [];
  late final FileTransfers transfers;
  late final PaperFileStore files;
  late final MoodFileVault vault;
  late final MoodFileUploads moodUploads;
  late final MoreWriter writer;
  late final PapersRepository repo;
  late final FileSyncService service;
  DateTime now = DateTime.utc(2026, 12, 10, 9);
  var _seq = 0;
  final Set<int> _relayed = <int>{};

  String get entryId => moodEntryId(userId, _date);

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
      if (!_relayed.add(i)) continue;
      await to.store.applyEvent(
        eventId: '$userId-relay-$i',
        homeId: _home,
        eventType: sent[i].$1,
        payload: sent[i].$2,
        timestamp: now,
        authorId: userId,
      );
    }
  }

  List<String> kinds() => [for (final e in sent) e.$1];

  Iterable<String> removedIds() => sent
      .where((e) => e.$1 == MoreEventTypes.fileRemoved)
      .map((e) => e.$2['file_id'] as String);

  Future<LocalPaper> addPaper({String visibility = 'both'}) => repo.addPaper(
        homeId: _home,
        folderId: _folder,
        name: 'Car insurance',
        ownerMemberId: userId,
        visibility: visibility,
        endsOn: '2027-06-01',
        uploads: [_up(1), _up(2)],
      );

  Future<List<LocalPaperFile>> filesOf(String paperId) async {
    final rows = await db.customSelect(
      'SELECT f.* FROM local_paper_files f JOIN local_paper_versions v '
      'ON v.id = f.version_id WHERE v.paper_id = ? ORDER BY f.position',
      variables: [Variable.withString(paperId)],
      readsFrom: {db.localPaperFiles, db.localPaperVersions},
    ).get();
    return [for (final r in rows) db.localPaperFiles.map(r.data)];
  }

  Future<List<LocalPaperVersion>> versionsOf(String paperId) =>
      (db.select(db.localPaperVersions)..where((t) => t.paperId.equals(paperId)))
          .get();

  List<String> onDisk(String folder) {
    final dir = Directory('${root.path}/$folder');
    if (!dir.existsSync()) return const [];
    return [
      for (final e in dir.listSync(recursive: true))
        if (e is File) e.path.substring(root.path.length + 1),
    ]..sort();
  }

  Future<List<LocalFileTransfer>> rows() =>
      db.select(db.localFileTransfers).get();

  Future<void> saveMood({required bool shared}) => writer.saveMoodEntry(
        LocalMoodEntry(
          id: entryId,
          homeId: _home,
          memberId: userId,
          date: _date,
          level: 4,
          fine: 70,
          feelingsJson: '["Calm"]',
          line: null,
          isShared: shared,
          createdAt: now,
          updatedAt: now,
        ),
      );

  /// Adds a sealed attachment as the Mood page does: write, row, queue.
  Future<String> attach(String kind, int seed) async {
    final id = '${kind}_${_seq++}';
    final rel = 'mood/$entryId/$id.enc';
    expect(
      await vault.write(homeId: _home, rel: rel, bytes: _pdf(800, seed)),
      isTrue,
    );
    await db.into(db.localMoodAttachments).insert(
          LocalMoodAttachment(id: id, entryId: entryId, kind: kind, localPath: rel),
        );
    await moodUploads.queueEntry(entryId);
    return id;
  }
}

Future<_Phone> _phone(String userId, _Storage storage) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await db.into(db.localHomes).insert(
        LocalHomesCompanion.insert(
          id: _home,
          name: 'Our Cove',
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: _you,
        ),
      );
  await db.ensureDefaultDocFolders(_home);
  final root = await Directory.systemTemp.createTemp('cove_take_back_');
  addTearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });
  final keys = HomeKeyStore();
  await keys.saveKey(_home, Uint8List.fromList(List<int>.filled(32, 7)));
  return _Phone(userId, db, root, keys, storage);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late _Storage storage;
  late _Phone saba;
  late _Phone ancy;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    storage = _Storage();
    saba = await _phone(_you, storage);
    ancy = await _phone(_ancy, storage);
  });

  tearDown(() {
    // No call ever removed a name outside this home's folder.
    for (final name in storage.removed) {
      expect(name, startsWith('$_home/'));
      expect(name.split('/'), hasLength(2));
    }
  });

  /// Saba adds a shared paper, uploads it and relays to Ancy.
  Future<LocalPaper> sharedPaper() async {
    final p = await saba.addPaper();
    await saba.service.run();
    await saba.relayTo(ancy);
    expect(storage.objects, hasLength(2));
    return p;
  }

  group('"Just you" on a paper', () {
    test('before the partner has it: file_removed for each stored copy, the '
        'copies go, the partner drops the paper with its files', () async {
      final p = await sharedPaper();
      final ids = (await saba.filesOf(p.id)).map((f) => f.id).toList();

      await saba.repo.setVisibility(p.id, 'justOwner', viewerId: _you);
      // file_removed goes while the paper is still shared, then the
      // withdrawal.
      expect(saba.removedIds(), unorderedEquals(ids));
      expect(saba.kinds().last, MoreEventTypes.paperWithdrawn);
      await saba.service.run();
      expect(storage.objects, isEmpty);
      expect(await saba.rows(), isEmpty);
      // Saba keeps the paper and its files.
      expect(await saba.filesOf(p.id), hasLength(2));
      expect(saba.onDisk('papers'), hasLength(2));

      await saba.relayTo(ancy);
      await ancy.service.run();
      expect(await ancy.db.getPapers(_home), isEmpty);
      expect(await ancy.filesOf(p.id), isEmpty);
      expect(await ancy.rows(), isEmpty);
      expect(ancy.onDisk('papers'), isEmpty);
    });

    test('after the partner already has the file: the received copy is gone '
        'from the server, and from her phone with the paper', () async {
      final p = await sharedPaper();
      await ancy.service.run();
      expect(ancy.onDisk('papers'), hasLength(2));
      await ancy.relayTo(saba); // file_received
      await saba.service.run();
      // Item 4: the stored copies go; each row stays 'done' as the record.
      expect(storage.objects, isEmpty);
      for (final r in await saba.rows()) {
        expect(r.state, FileTransferState.done);
        expect(r.receivedAt, isNotNull);
        expect(r.storedAt, isNull);
      }

      await saba.repo.setVisibility(p.id, 'justOwner', viewerId: _you);
      // Nothing stored and unconfirmed, so no file_removed.
      expect(saba.removedIds(), isEmpty);
      await saba.service.run();
      expect(await saba.rows(), isEmpty);

      await saba.relayTo(ancy);
      expect(await ancy.db.getPapers(_home), isEmpty);
      expect(await ancy.filesOf(p.id), isEmpty);
      expect(await ancy.versionsOf(p.id), isEmpty);
      expect(ancy.onDisk('papers'), isEmpty);
    });

    test('shared again later: the files go up again and arrive', () async {
      final p = await sharedPaper();
      await saba.repo.setVisibility(p.id, 'justOwner', viewerId: _you);
      await saba.service.run();
      await saba.relayTo(ancy);

      saba.now = saba.now.add(const Duration(minutes: 5));
      await saba.repo.setVisibility(p.id, 'both', viewerId: _you);
      await saba.service.run();
      expect(storage.objects, hasLength(2));
      await saba.relayTo(ancy);
      await ancy.service.run();
      expect(await ancy.filesOf(p.id), hasLength(2));
      expect(ancy.onDisk('papers'), hasLength(2));
    });

    test('offline: the removal waits and runs when back online', () async {
      await sharedPaper();
      final p = (await saba.db.getPapers(_home)).single;
      storage.offline = true;
      await saba.repo.setVisibility(p.id, 'justOwner', viewerId: _you);
      await saba.service.run();
      expect(storage.objects, hasLength(2));
      expect(
        (await saba.rows()).map((r) => r.direction).toSet(),
        {FileTransferDirection.remove},
      );
      storage.offline = false;
      await saba.service.run();
      expect(storage.objects, isEmpty);
      expect(await saba.rows(), isEmpty);
    });
  });

  group('"Just me" and deleting a mood entry', () {
    Future<List<String>> sharedDay() async {
      await saba.saveMood(shared: true);
      final ids = [await saba.attach('photo', 3), await saba.attach('voice', 4)];
      await saba.service.run();
      await saba.relayTo(ancy);
      await ancy.service.run();
      expect(ancy.onDisk('mood'), hasLength(2));
      expect(storage.objects, hasLength(2));
      return ids;
    }

    test('"Just me": stored copies removed, her copies go with the entry',
        () async {
      final ids = await sharedDay();
      await saba.saveMood(shared: false);
      expect(saba.removedIds(), unorderedEquals(ids));
      await saba.service.run();
      expect(storage.objects, isEmpty);
      expect(await saba.rows(), isEmpty);
      expect(saba.onDisk('mood'), hasLength(2)); // still Saba's

      await saba.relayTo(ancy);
      expect(
        await ancy.db.select(ancy.db.localMoodAttachments).get(),
        isEmpty,
      );
      expect(ancy.onDisk('mood'), isEmpty);
    });

    test('a deleted entry: the same', () async {
      await sharedDay();
      await saba.writer.deleteMoodEntry(saba.entryId);
      await saba.service.run();
      expect(storage.objects, isEmpty);
      await saba.relayTo(ancy);
      expect(ancy.onDisk('mood'), isEmpty);
      expect(await ancy.db.select(ancy.db.localMoodEntries).get(), isEmpty);
    });

    test('a removed attachment: file_removed, then the stored copy goes',
        () async {
      final ids = await sharedDay();
      final photo = (await saba.db.select(saba.db.localMoodAttachments).get())
          .firstWhere((a) => a.id == ids.first);
      await (saba.db.delete(saba.db.localMoodAttachments)
            ..where((t) => t.id.equals(photo.id)))
          .go();
      await saba.moodUploads.attachmentRemoved(photo, saba.writer);
      expect(saba.removedIds(), [photo.id]);
      await saba.service.run();
      expect(storage.objects.keys, ['$_home/${ids.last}']);

      await saba.relayTo(ancy);
      final left = await ancy.db.select(ancy.db.localMoodAttachments).get();
      expect(left.map((a) => a.id), [ids.last]);
      expect(ancy.onDisk('mood'), hasLength(1));
    });
  });

  group('deleting a paper or a version', () {
    test('a deleted paper: the stored copies and her copy go', () async {
      final p = await sharedPaper();
      await ancy.service.run();
      await saba.repo.deletePaper(p.id);
      await saba.service.run();
      expect(storage.objects, isEmpty);
      expect(await saba.rows(), isEmpty);
      expect(saba.onDisk('papers'), isEmpty);

      await saba.relayTo(ancy);
      expect(ancy.onDisk('papers'), isEmpty);
      expect(await ancy.versionsOf(p.id), isEmpty);
    });

    test('a deleted version: file_removed with the version, its stored copy '
        'goes, the partner drops that version only', () async {
      final p = await sharedPaper();
      final old = (await saba.versionsOf(p.id)).single;
      final oldIds = (await saba.filesOf(p.id)).map((f) => f.id).toSet();
      saba.now = saba.now.add(const Duration(minutes: 1));
      await saba.repo.addNewVersion(p.id, endsOn: '2028-06-01', uploads: [_up(5)]);
      await saba.service.run();
      await saba.relayTo(ancy);
      await ancy.service.run();
      expect(await ancy.versionsOf(p.id), hasLength(2));
      expect(storage.objects, hasLength(3));

      await saba.repo.deleteVersion(old.id);
      final removed = saba.sent
          .where((e) => e.$1 == MoreEventTypes.fileRemoved)
          .map((e) => e.$2)
          .toList();
      expect(removed.map((e) => e['file_id']).toSet(), oldIds);
      expect(removed.every((e) => e['version_id'] == old.id), isTrue);
      await saba.service.run();
      expect(storage.objects, hasLength(1));
      expect(saba.onDisk('papers'), hasLength(1));

      await saba.relayTo(ancy);
      final theirs = await ancy.versionsOf(p.id);
      expect(theirs.map((v) => v.id), isNot(contains(old.id)));
      expect(theirs, hasLength(1));
      expect(ancy.onDisk('papers'), hasLength(1));
    });

    test('the partner deleting a version only deletes her copy', () async {
      final p = await sharedPaper();
      await ancy.service.run();
      saba.now = saba.now.add(const Duration(minutes: 1));
      await saba.repo.addNewVersion(p.id, endsOn: '2028-06-01', uploads: [_up(5)]);
      await saba.service.run();
      await saba.relayTo(ancy);
      await ancy.service.run();
      final old = (await ancy.versionsOf(p.id)).firstWhere((v) => !v.isCurrent);
      await ancy.repo.deleteVersion(old.id);
      expect(ancy.removedIds(), isEmpty);
      await ancy.relayTo(saba);
      expect(await saba.versionsOf(p.id), hasLength(2));
    });
  });

  group('Leave and Delete everything', () {
    test('Leave online: every unconfirmed stored copy goes, the transfers '
        'clear, no event is written; her files stay', () async {
      await sharedPaper();
      await ancy.service.run(); // she has them, not yet confirmed to Saba
      await saba.saveMood(shared: true);
      await saba.attach('photo', 3);
      await saba.service.run();
      expect(storage.objects, hasLength(3));
      final before = saba.sent.length;

      final r = await saba.service.deleteAllStoredForHome(_home);
      expect(r.removed, 3);
      expect(r.unreachable, 0);
      expect(r.allReached, isTrue);
      expect(storage.objects, isEmpty);
      expect(await saba.rows(), isEmpty);
      expect(saba.sent, hasLength(before));
      // Files already on the other phone stay there.
      expect(ancy.onDisk('papers'), hasLength(2));
    });

    test('Leave offline: the removal stays queued and runs when back online '
        'while still signed in', () async {
      await sharedPaper();
      storage.offline = true;
      final r = await saba.service.deleteAllStoredForHome(_home);
      expect(r.removed, 0);
      expect(r.unreachable, 2);
      expect(r.allReached, isFalse);
      expect(storage.objects, hasLength(2));
      expect(
        (await saba.rows()).map((r) => r.direction).toSet(),
        {FileTransferDirection.remove},
      );

      storage.offline = false;
      await saba.service.run();
      expect(storage.objects, isEmpty);
      expect(await saba.rows(), isEmpty);
    });

    test('Leave signed out: nothing is reached, and the result says so',
        () async {
      await sharedPaper();
      storage.signedIn = false;
      final r = await saba.service.deleteAllStoredForHome(_home);
      expect(r.unreachable, 2);
      await saba.service.run(); // still signed out: nothing happens
      expect(storage.objects, hasLength(2));
      expect(storage.removes, 0);
    });

    test('Delete everything with one unreachable removal: the rest go, the '
        'wipe still happens and the result counts it', () async {
      await sharedPaper();
      storage.failNext.add(FileSyncError.serverBusy);
      final r = await deleteAllStoredFiles(saba.db, saba.service);
      expect(r.removed, 1);
      expect(r.unreachable, 1);
      expect(storage.objects, hasLength(1));

      await wipeThisPhoneData(saba.db, () async => saba.root);
      expect(await saba.rows(), isEmpty);
      expect(await saba.db.getPapers(_home), isEmpty);
    });

    test('deleteAllStoredForHome for another home touches nothing here',
        () async {
      await sharedPaper();
      final r = await saba.service.deleteAllStoredForHome(_otherHome);
      expect(r.removed, 0);
      expect(r.unreachable, 0);
      expect(storage.objects, hasLength(2));
      expect(storage.removes, 0);
      expect(await saba.rows(), hasLength(2));
    });
  });

  group('the startup pass', () {
    test('removes this phone\'s copies whose parent is gone or private, or '
        'whose file was deleted', () async {
      final p = await sharedPaper();
      await saba.saveMood(shared: true);
      final photo = await saba.attach('photo', 3);
      await saba.service.run();
      expect(storage.objects, hasLength(3));

      // The app closed before anything was told: a paper made private by a
      // write that skipped the writer, and an attachment row gone.
      await (saba.db.update(saba.db.localPapers)
            ..where((t) => t.id.equals(p.id)))
          .write(const LocalPapersCompanion(visibility: Value('justOwner')));
      await (saba.db.delete(saba.db.localMoodAttachments)
            ..where((t) => t.id.equals(photo)))
          .go();

      expect(await saba.service.sweepUnwanted(), 3);
      // The deleted attachment's day is still shared: the other phone is told.
      expect(saba.removedIds(), [photo]);
      await saba.service.run();
      expect(storage.objects, isEmpty);
    });

    test('never touches an object this phone did not upload', () async {
      // Ancy's shared day reaches Saba: Saba holds a 'down' row and Ancy's
      // object is on the server.
      await ancy.saveMood(shared: true);
      await ancy.attach('photo', 6);
      await ancy.service.run();
      await ancy.relayTo(saba);
      expect(storage.objects, hasLength(1));
      // Another member's object in the same home, unknown to Saba.
      storage.objects['$_home/aaaa0000-0000-4000-8000-000000000009'] =
          Uint8List(4);
      // Ancy's entry is gone from Saba's phone before anything came.
      await (saba.db.delete(saba.db.localMoodEntries)).go();

      expect(await saba.service.sweepUnwanted(), 0);
      await saba.service.run();
      expect(storage.removes, 0);
      expect(storage.objects, hasLength(2));
    });

    test('a queued removal with a name that is not the file\'s own is '
        'dropped without a call', () async {
      await saba.transfers.enqueueRemove(
        fileId: 'f1',
        owner: FileTransferOwner.paper,
        parentId: 'p1',
        remoteName: '$_otherHome/f2',
      );
      await saba.transfers.enqueueRemove(
        fileId: 'f3',
        owner: FileTransferOwner.paper,
        parentId: 'p1',
        remoteName: '../$_home/f3',
      );
      await saba.service.run();
      expect(storage.removes, 0);
      expect(await saba.rows(), isEmpty);
    });
  });

  test('isOwnName: only <home id>/<file id>, in the home when given', () {
    expect(FileSyncService.isOwnName('$_home/f1', 'f1'), isTrue);
    expect(FileSyncService.isOwnName('$_home/f1', 'f1', homeId: _home), isTrue);
    expect(
      FileSyncService.isOwnName('$_home/f1', 'f1', homeId: _otherHome),
      isFalse,
    );
    expect(FileSyncService.isOwnName('$_home/f2', 'f1'), isFalse);
    expect(FileSyncService.isOwnName('$_home/x/f1', 'f1'), isFalse);
    expect(FileSyncService.isOwnName('/f1', 'f1'), isFalse);
  });

  test('kKeepStoredCopyAfterReceipt is off (PROPOSED 1)', () {
    expect(kKeepStoredCopyAfterReceipt, isFalse);
  });
}
