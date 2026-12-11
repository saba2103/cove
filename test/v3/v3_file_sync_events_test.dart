// V3.18c: file sync events (file_stored, file_removed, file_received).
import 'dart:convert';
import 'dart:io';

import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _home = 'home_1';
const _saba = 'user_saba';
const _ancy = 'user_ancy';
final _t0 = DateTime.utc(2026, 12, 10, 9);

const _paperFileId = '0b6e1c1e-4a51-4f0e-9a43-6a2b1d9f0c11';
const _moodFileId = '5d2f8a90-1c3b-4e7d-8f61-2a9c0b4e7d33';

StoredFileFacts _paperFacts({
  String fileId = _paperFileId,
  String paperId = 'p1',
  String versionId = 'p1_v1',
  int position = 1,
  bool isCurrent = true,
  DateTime? versionAddedAt,
}) =>
    StoredFileFacts(
      fileId: fileId,
      owner: 'paper',
      parentId: paperId,
      position: position,
      bytes: 412345,
      mime: 'application/pdf',
      addedAt: _t0,
      versionId: versionId,
      versionAddedAt: versionAddedAt ?? _t0,
      versionEndsOn: '2027-11-22',
      isCurrent: isCurrent,
    );

StoredFileFacts _moodFacts({String entryId = 'm1'}) => StoredFileFacts(
      fileId: _moodFileId,
      owner: 'mood',
      parentId: entryId,
      position: 0,
      bytes: 90210,
      mime: 'audio/mp4',
      addedAt: _t0,
      kind: 'voice',
    );

LocalPaper _paper(String id, {String visibility = 'both'}) => LocalPaper(
      id: id,
      homeId: _home,
      folderId: defaultDocFolderId(_home, 'insurance'),
      name: 'Car insurance',
      ownerMemberId: _saba,
      visibility: visibility,
      endsOn: '2027-11-22',
      kind: 'renews',
      remindDaysJson: '[14]',
      detailsJson: '{}',
      createdAt: _t0,
      updatedAt: _t0,
    );

LocalMoodEntry _mood(String id, {bool shared = true}) => LocalMoodEntry(
      id: id,
      homeId: _home,
      memberId: _saba,
      date: '2026-12-09',
      level: 4,
      fine: 70,
      feelingsJson: '["Calm"]',
      line: 'Long day, good evening.',
      isShared: shared,
      createdAt: _t0,
      updatedAt: _t0,
    );

class _Phone {
  _Phone(this.db, this.store, this.engine, this.writer, this.root);
  final AppDatabase db;
  final LocalStateStoreImpl store;
  final SyncEngineImpl engine;
  final MoreWriter writer;
  final Directory root;

  FileTransfers get transfers => FileTransfers(db);

  Future<void> apply(
    String type,
    Map<String, dynamic> payload, {
    DateTime? at,
    String? id,
  }) =>
      store.applyEvent(
        eventId: id,
        homeId: _home,
        eventType: type,
        payload: payload,
        timestamp: at ?? _t0,
        authorId: _saba,
      );

  Future<List<LocalOutboxEvent>> outbox() => (db.select(db.localOutboxEvents)
        ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
      .get();

  /// A version with one file on disk (sealed bytes stand-in) for [paperId].
  Future<File> addPaperFile(
    String paperId, {
    String fileId = _paperFileId,
    String versionId = 'p1_v1',
    bool isCurrent = true,
    DateTime? addedAt,
  }) async {
    await db.into(db.localPaperVersions).insertOnConflictUpdate(
          LocalPaperVersionsCompanion.insert(
            id: versionId,
            paperId: paperId,
            isCurrent: Value(isCurrent),
            addedAt: addedAt ?? _t0,
          ),
        );
    await db.into(db.localPaperFiles).insert(
          LocalPaperFilesCompanion.insert(
            id: fileId,
            versionId: versionId,
            position: 1,
            localPath: 'papers/$fileId.enc',
            bytes: 3,
            mime: 'application/pdf',
          ),
        );
    final f = File('${root.path}/papers/$fileId.enc')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    return f;
  }
}

class _OldStore extends LocalStateStoreImpl {
  _OldStore(super.db);

  /// A v22 build: the three kinds match no case, like any kind it does not
  /// know, so they fall through to `default: break;`.
  @override
  Future<Future<void> Function()?> applyEventInTransaction({
    String? eventId,
    required String homeId,
    required String eventType,
    required Map<String, dynamic> payload,
    required DateTime timestamp,
    required String authorId,
  }) =>
      super.applyEventInTransaction(
        eventId: eventId,
        homeId: homeId,
        eventType: MoreEventTypes.fileKinds.contains(eventType)
            ? 'unknown_$eventType'
            : eventType,
        payload: payload,
        timestamp: timestamp,
        authorId: authorId,
      );
}

Future<_Phone> _phone(
  String userId,
  HomeKeyStore keys,
  SodiumCryptoService crypto, {
  NativeDatabase? executor,
  bool old = false,
}) async {
  final db = AppDatabase(executor ?? NativeDatabase.memory());
  final home = await (db.select(db.localHomes)..where((t) => t.id.equals(_home)))
      .getSingleOrNull();
  if (home == null) {
    await db.into(db.localHomes).insert(LocalHomesCompanion.insert(
          id: _home,
          name: 'Our Cove',
          createdAt: _t0,
          createdBy: _saba,
        ));
    await db.ensureDefaultDocFolders(_home);
  }
  final root = await Directory.systemTemp.createTemp('cove_v318c_');
  addTearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });
  final store = old
      ? _OldStore(db)
      : LocalStateStoreImpl(db, moreFilesRoot: () async => root);
  final engine = SyncEngineImpl(
    eventStore: EventStoreImpl(db: db, cryptoService: crypto),
    localStateStore: store,
    encryptionService: crypto,
    keyStore: keys,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => _home,
  );
  final writer = MoreWriter(db: db, dispatch: engine.dispatchLocalEvent);
  return _Phone(db, store, engine, writer, root);
}

/// Decrypts [from]'s outbox as the relay carries it and applies each event
/// on [to], in order, skipping ids in [done].
Future<List<(String, Map<String, dynamic>)>> _relay(
  _Phone from,
  _Phone to,
  SodiumCryptoService crypto,
  Uint8List key, [
  Set<String>? done,
]) async {
  final out = <(String, Map<String, dynamic>)>[];
  for (final row in await from.outbox()) {
    if (done != null && !done.add(row.id)) continue;
    final payload = jsonDecode(await crypto.decrypt(
      payload: crypto.deserializeFromTransportString(row.encryptedPayload),
      homeKey: key,
    )) as Map<String, dynamic>;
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

Future<Map<String, List<String>>> _dump(AppDatabase db,
    {Set<String> skip = const {}, bool ignoreAppliedAt = false}) async {
  final out = <String, List<String>>{};
  for (final t in db.allTables) {
    final name = t.actualTableName;
    if (skip.contains(name)) continue;
    final rows = await db.customSelect('SELECT * FROM "$name"').get();
    out[name] = [
      for (final r in rows)
        jsonEncode(ignoreAppliedAt && name == 'local_applied_events'
            ? ({...r.data}..remove('applied_at'))
            : r.data),
    ]..sort();
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late SodiumCryptoService crypto;
  late Uint8List key;
  late HomeKeyStore keys;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    crypto = SodiumCryptoService();
    key = crypto.generateHomeKey();
    keys = HomeKeyStore();
    await keys.saveKey(_home, key);
  });

  group('V3.18c payloads', () {
    test('every payload round-trips through the codec', () {
      for (final f in [_paperFacts(), _moodFacts()]) {
        final wire = MorePayloadCodec.encodeFileStored(_home, f);
        expect(wire['remote_name'], '$_home/${f.fileId}');
        final back = MorePayloadCodec.decodeFileStored(
          jsonDecode(jsonEncode(wire)) as Map<String, dynamic>,
          homeId: _home,
        )!;
        expect(MorePayloadCodec.encodeFileStored(_home, back), wire);
      }
      expect(MorePayloadCodec.encodeFileStored(_home, _paperFacts()).keys.toSet(), {
        'file_id', 'owner', 'parent_id', 'position', 'bytes', 'mime', //
        'remote_name', 'added_at', 'version_id', 'version_added_at',
        'version_ends_on', 'is_current',
      });
      expect(MorePayloadCodec.encodeFileStored(_home, _moodFacts()).keys.toSet(), {
        'file_id', 'owner', 'parent_id', 'position', 'bytes', 'mime', //
        'remote_name', 'added_at', 'kind',
      });
      expect(MorePayloadCodec.encodeFileRemoved('f1'), {'file_id': 'f1'});
      expect(MorePayloadCodec.encodeFileRemoved('f1', versionId: 'v1'),
          {'file_id': 'f1', 'version_id': 'v1'});
      expect(MorePayloadCodec.encodeFileReceived('f1'), {'file_id': 'f1'});
      expect(MorePayloadCodec.fileIdOf(MorePayloadCodec.encodeFileReceived('f1')),
          'f1');
    });

    test('an out-of-shape file_stored is refused; an unknown field is dropped',
        () {
      final good = MorePayloadCodec.encodeFileStored(_home, _paperFacts());
      Map<String, dynamic> with_(String k, Object? v) =>
          Map<String, dynamic>.of(good)..[k] = v;
      for (final bad in [
        with_('remote_name', 'other_home/$_paperFileId'),
        with_('remote_name', '../$_paperFileId'),
        with_('file_id', '../../etc/passwd'),
        with_('owner', 'photo'),
        with_('bytes', 0),
        with_('bytes', MorePayloadCodec.maxStoredBytes + 1),
        with_('mime', 'Not a mime'),
        with_('version_id', null),
        with_('version_ends_on', 'soon'),
        with_('added_at', null),
        Map<String, dynamic>.of(MorePayloadCodec.encodeFileStored(_home, _moodFacts()))
          ..['kind'] = 'video',
      ]) {
        expect(MorePayloadCodec.decodeFileStored(bad, homeId: _home), isNull,
            reason: '$bad');
      }
      final extra = with_('file_name', 'Policy scan.pdf')..['note'] = 'x';
      final back = MorePayloadCodec.decodeFileStored(extra, homeId: _home)!;
      expect(MorePayloadCodec.encodeFileStored(_home, back), good);
    });

    test('no payload carries a path or a name', () async {
      final saba = await _phone(_saba, keys, crypto);
      addTearDown(saba.db.close);
      await saba.writer.savePaper(_paper('p1'));
      await saba.addPaperFile('p1');
      await saba.writer.saveMoodEntry(_mood('m1'));
      await saba.db.into(saba.db.localMoodAttachments).insert(
            LocalMoodAttachmentsCompanion.insert(
              id: _moodFileId,
              entryId: 'm1',
              kind: 'voice',
              localPath: 'mood/$_moodFileId.m4a.enc',
            ),
          );
      final before = (await saba.outbox()).length;
      expect(await saba.writer.fileStored(_paperFacts()), isTrue);
      expect(await saba.writer.fileStored(_moodFacts()), isTrue);
      expect(
          await saba.writer.fileReceived(
              owner: 'paper', parentId: 'p1', fileId: _paperFileId),
          isTrue);
      expect(
          await saba.writer.fileRemoved(
              owner: 'paper',
              parentId: 'p1',
              fileId: _paperFileId,
              versionId: 'p1_v1'),
          isTrue);
      final rows = (await saba.outbox()).skip(before).toList();
      expect(rows.map((r) => r.eventType).toList(), [
        'file_stored',
        'file_stored',
        'file_received',
        'file_removed',
      ]);
      for (final r in rows) {
        final plain = await crypto.decrypt(
          payload: crypto.deserializeFromTransportString(r.encryptedPayload),
          homeKey: key,
        );
        final p = jsonDecode(plain) as Map<String, dynamic>;
        final withoutRemote = jsonEncode(Map.of(p)..remove('remote_name'));
        for (final banned in [
          'papers/',
          'mood/',
          '.enc',
          '.m4a',
          'Car insurance',
          'Long day',
          saba.root.path,
          'file_name',
          'path',
        ]) {
          expect(withoutRemote.contains(banned), isFalse,
              reason: '${r.eventType} has "$banned"');
        }
        if (p.containsKey('remote_name')) {
          expect(p['remote_name'], '$_home/${p['file_id']}');
        }
      }
    });
  });

  group('V3.18c writer', () {
    test('a file event for a private or deleted paper, a "Just me" entry or '
        'an unknown parent writes nothing', () async {
      final saba = await _phone(_saba, keys, crypto);
      addTearDown(saba.db.close);
      await saba.writer.savePaper(_paper('p1', visibility: 'justOwner'));
      await saba.writer.saveMoodEntry(_mood('m1', shared: false));
      await saba.writer.savePaper(_paper('p2'));
      await saba.writer.deletePaper('p2');
      final before = (await saba.outbox()).length;

      expect(await saba.writer.fileStored(_paperFacts()), isFalse);
      expect(await saba.writer.fileStored(_paperFacts(paperId: 'p2')), isFalse);
      expect(await saba.writer.fileStored(_paperFacts(paperId: 'nope')), isFalse);
      expect(await saba.writer.fileStored(_moodFacts()), isFalse);
      expect(
          await saba.writer.fileRemoved(
              owner: 'paper', parentId: 'p1', fileId: _paperFileId),
          isFalse);
      expect(
          await saba.writer.fileReceived(
              owner: 'mood', parentId: 'm1', fileId: _moodFileId),
          isFalse);
      expect((await saba.outbox()).length, before);
    });

    test('each call is one outbox event', () async {
      final saba = await _phone(_saba, keys, crypto);
      addTearDown(saba.db.close);
      await saba.writer.savePaper(_paper('p1'));
      final before = (await saba.outbox()).length;
      await saba.writer.fileStored(_paperFacts());
      expect((await saba.outbox()).length, before + 1);
      await saba.writer.fileReceived(
          owner: 'paper', parentId: 'p1', fileId: _paperFileId);
      expect((await saba.outbox()).length, before + 2);
      await saba.writer.fileRemoved(
          owner: 'paper', parentId: 'p1', fileId: _paperFileId);
      expect((await saba.outbox()).length, before + 3);
    });
  });

  group('V3.18c projection', () {
    test('file_stored makes a waiting down row with the facts; the sender '
        'gets none; nothing is downloaded', () async {
      final saba = await _phone(_saba, keys, crypto);
      final ancy = await _phone(_ancy, keys, crypto);
      addTearDown(saba.db.close);
      addTearDown(ancy.db.close);
      await saba.writer.savePaper(_paper('p1'));
      await saba.addPaperFile('p1');
      await saba.writer.fileStored(_paperFacts());
      await _relay(saba, ancy, crypto, key);

      expect(await saba.db.select(saba.db.localFileTransfers).get(), isEmpty,
          reason: 'the sender has the file');
      final row = (await ancy.transfers.get(_paperFileId))!;
      expect(row.direction, 'down');
      expect(row.state, 'waiting');
      expect(row.owner, 'paper');
      expect(row.parentId, 'p1');
      expect(row.bytes, 412345);
      final facts = MorePayloadCodec.decodeFileStored(
        jsonDecode(row.factsJson!) as Map<String, dynamic>,
        homeId: _home,
      )!;
      expect(facts.versionId, 'p1_v1');
      expect(facts.versionEndsOn, '2027-11-22');
      expect(facts.isCurrent, isTrue);
      expect(await ancy.db.select(ancy.db.localPaperFiles).get(), isEmpty);
      expect(ancy.root.listSync(), isEmpty);
      expect(await ancy.db.select(ancy.db.localActivityEvents).get(), isEmpty);
    });

    test('order: a file before its paper waits and is there when the paper '
        'arrives', () async {
      final ancy = await _phone(_ancy, keys, crypto);
      addTearDown(ancy.db.close);
      await ancy.apply('file_stored',
          MorePayloadCodec.encodeFileStored(_home, _paperFacts()));
      await ancy.apply('file_stored',
          MorePayloadCodec.encodeFileStored(_home, _moodFacts()));
      expect(await ancy.db.getPapers(_home), isEmpty);
      expect((await ancy.transfers.get(_paperFileId))!.state, 'waiting');
      expect((await ancy.transfers.get(_moodFileId))!.parentId, 'm1');

      await ancy.apply('paper_saved', MorePayloadCodec.encodePaper(_paper('p1')),
          at: _t0.add(const Duration(seconds: 5)));
      expect(await ancy.db.getPapers(_home), hasLength(1));
      expect(await ancy.transfers.forParent('p1'), hasLength(1));
    });

    test('order: file_removed before file_stored leaves a marker and the '
        'later file_stored is ignored', () async {
      final ancy = await _phone(_ancy, keys, crypto);
      addTearDown(ancy.db.close);
      await ancy.apply('paper_saved', MorePayloadCodec.encodePaper(_paper('p1')));
      await ancy.apply('file_removed',
          MorePayloadCodec.encodeFileRemoved(_paperFileId),
          at: _t0.add(const Duration(seconds: 10)));
      expect(await ancy.db.isTombstoned(fileTombstoneId(_paperFileId)), isTrue);
      await ancy.apply('file_stored',
          MorePayloadCodec.encodeFileStored(_home, _paperFacts()));
      expect(await ancy.db.select(ancy.db.localFileTransfers).get(), isEmpty);
    });

    test('order: a withdrawn paper or entry drops its waiting files, and a '
        'late file_stored for it is ignored', () async {
      final ancy = await _phone(_ancy, keys, crypto);
      addTearDown(ancy.db.close);
      await ancy.apply('paper_saved', MorePayloadCodec.encodePaper(_paper('p1')));
      await ancy.apply('mood_entry_saved',
          MorePayloadCodec.encodeMoodEntry(_mood('m1'), const []));
      await ancy.apply('file_stored',
          MorePayloadCodec.encodeFileStored(_home, _paperFacts()));
      await ancy.apply('file_stored',
          MorePayloadCodec.encodeFileStored(_home, _moodFacts()));
      expect(await ancy.db.select(ancy.db.localFileTransfers).get(), hasLength(2));

      final later = _t0.add(const Duration(minutes: 1));
      await ancy.apply('paper_withdrawn', MorePayloadCodec.encodeWithdrawn('p1'),
          at: later);
      await ancy.apply('mood_entry_withdrawn',
          MorePayloadCodec.encodeWithdrawn('m1'),
          at: later);
      expect(await ancy.db.select(ancy.db.localFileTransfers).get(), isEmpty);

      // A file event stamped before the withdrawal, arriving after it.
      await ancy.apply(
          'file_stored',
          MorePayloadCodec.encodeFileStored(
              _home, _paperFacts(fileId: 'ffff0000-0000-4000-8000-000000000001')));
      await ancy.apply('file_stored',
          MorePayloadCodec.encodeFileStored(_home, _moodFacts()));
      expect(await ancy.db.select(ancy.db.localFileTransfers).get(), isEmpty);
    });

    test('a deleted paper here ignores file_stored', () async {
      final saba = await _phone(_saba, keys, crypto);
      addTearDown(saba.db.close);
      await saba.writer.savePaper(_paper('p1'));
      await saba.writer.deletePaper('p1');
      await saba.apply('file_stored',
          MorePayloadCodec.encodeFileStored(_home, _paperFacts()),
          at: DateTime.now().toUtc().add(const Duration(minutes: 1)));
      expect(await saba.db.select(saba.db.localFileTransfers).get(), isEmpty);
    });

    test('file_removed drops the down row, the file row, the bytes and the '
        'emptied version; the newest version left becomes current', () async {
      final ancy = await _phone(_ancy, keys, crypto);
      addTearDown(ancy.db.close);
      await ancy.apply('paper_saved', MorePayloadCodec.encodePaper(_paper('p1')));
      const oldFile = 'aaaa0000-0000-4000-8000-000000000001';
      await ancy.addPaperFile('p1',
          fileId: oldFile,
          versionId: 'p1_v0',
          isCurrent: false,
          addedAt: _t0.subtract(const Duration(days: 365)));
      final bytes = await ancy.addPaperFile('p1');
      await ancy.transfers.enqueueDown(
          fileId: _paperFileId, owner: 'paper', parentId: 'p1', bytes: 3);
      await ancy.transfers.markDone(_paperFileId);

      await ancy.apply('file_removed',
          MorePayloadCodec.encodeFileRemoved(_paperFileId, versionId: 'p1_v1'));

      expect(bytes.existsSync(), isFalse);
      expect(await ancy.transfers.get(_paperFileId), isNull);
      final files = await ancy.db.select(ancy.db.localPaperFiles).get();
      expect(files.map((f) => f.id), [oldFile]);
      final versions = await ancy.db.select(ancy.db.localPaperVersions).get();
      expect(versions.map((v) => (v.id, v.isCurrent)), [('p1_v0', true)]);
    });

    test('file_removed drops a mood attachment and its bytes', () async {
      final ancy = await _phone(_ancy, keys, crypto);
      addTearDown(ancy.db.close);
      await ancy.apply('mood_entry_saved',
          MorePayloadCodec.encodeMoodEntry(_mood('m1'), const []));
      await ancy.db.into(ancy.db.localMoodAttachments).insert(
            LocalMoodAttachmentsCompanion.insert(
              id: _moodFileId,
              entryId: 'm1',
              kind: 'voice',
              localPath: 'mood/$_moodFileId.enc',
            ),
          );
      final f = File('${ancy.root.path}/mood/$_moodFileId.enc')
        ..createSync(recursive: true)
        ..writeAsBytesSync([9]);
      await ancy.apply(
          'file_removed', MorePayloadCodec.encodeFileRemoved(_moodFileId));
      expect(f.existsSync(), isFalse);
      expect(await ancy.db.select(ancy.db.localMoodAttachments).get(), isEmpty);
      expect(await ancy.db.getMoodEntries(_home), hasLength(1));
    });

    test('file_removed never touches a paper that is just its owner\'s, and '
        'the sender keeps its up row', () async {
      final saba = await _phone(_saba, keys, crypto);
      addTearDown(saba.db.close);
      await saba.writer.savePaper(_paper('p1', visibility: 'justOwner'));
      final bytes = await saba.addPaperFile('p1');
      await saba.transfers.enqueueUp(
          fileId: _paperFileId, owner: 'paper', parentId: 'p1', bytes: 3);
      await saba.apply(
          'file_removed', MorePayloadCodec.encodeFileRemoved(_paperFileId));
      expect(bytes.existsSync(), isTrue);
      expect(await saba.db.select(saba.db.localPaperFiles).get(), hasLength(1));
      expect((await saba.transfers.get(_paperFileId))!.direction, 'up');
    });

    test('file_received marks the sender\'s up row once', () async {
      final saba = await _phone(_saba, keys, crypto);
      addTearDown(saba.db.close);
      await saba.transfers.enqueueUp(
          fileId: _paperFileId, owner: 'paper', parentId: 'p1', bytes: 3);
      await saba.transfers.markDone(_paperFileId);
      await saba.apply(
          'file_received', MorePayloadCodec.encodeFileReceived(_paperFileId));
      final first = (await saba.transfers.get(_paperFileId))!.receivedAt;
      expect(first, isNotNull);
      await saba.apply(
          'file_received', MorePayloadCodec.encodeFileReceived(_paperFileId),
          at: _t0.add(const Duration(hours: 1)));
      expect((await saba.transfers.get(_paperFileId))!.receivedAt, first);

      // A 'down' row is never marked.
      await saba.transfers.enqueueDown(
          fileId: _moodFileId, owner: 'mood', parentId: 'm1', bytes: 3);
      await saba.apply(
          'file_received', MorePayloadCodec.encodeFileReceived(_moodFileId));
      expect((await saba.transfers.get(_moodFileId))!.receivedAt, isNull);
    });

    test('replay after a restart gives the same state', () async {
      final dir = await Directory.systemTemp.createTemp('cove_v318c_db_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/cove.sqlite');
      final events = <(String, Map<String, dynamic>, DateTime)>[
        ('file_stored', MorePayloadCodec.encodeFileStored(_home, _paperFacts()), _t0),
        ('paper_saved', MorePayloadCodec.encodePaper(_paper('p1')), _t0),
        ('file_stored', MorePayloadCodec.encodeFileStored(_home, _moodFacts()), _t0),
        ('file_removed', MorePayloadCodec.encodeFileRemoved(_moodFileId),
            _t0.add(const Duration(seconds: 3))),
        ('mood_entry_saved', MorePayloadCodec.encodeMoodEntry(_mood('m1'), const []),
            _t0),
        ('file_received',
            MorePayloadCodec.encodeFileReceived('cccc0000-0000-4000-8000-000000000001'),
            _t0),
      ];
      Future<void> run(_Phone p) async {
        var i = 0;
        for (final (type, payload, at) in events) {
          await p.apply(type, payload, at: at, id: 'ev_${i++}');
        }
      }

      final first = await _phone(_ancy, keys, crypto,
          executor: NativeDatabase(file));
      await run(first);
      // `applied_at` is the wall clock of the apply, so a replay that lands
      // in the next second differs there only (V3.19j: was flaky).
      final before = await _dump(first.db, ignoreAppliedAt: true);
      await first.db.close();

      final again = await _phone(_ancy, keys, crypto,
          executor: NativeDatabase(file));
      addTearDown(again.db.close);
      await run(again);
      expect(await _dump(again.db, ignoreAppliedAt: true), before);
      expect((await again.transfers.get(_paperFileId))!.state, 'waiting');
      expect(await again.transfers.get(_moodFileId), isNull);
    });
  });

  group('V3.18c older phones and silence', () {
    test('a v22 phone ignores all three kinds like any unknown kind: no row '
        'of its data changes', () async {
      final saba = await _phone(_saba, keys, crypto);
      final old = await _phone(_ancy, keys, crypto, old: true);
      addTearDown(saba.db.close);
      addTearDown(old.db.close);
      await saba.writer.savePaper(_paper('p1'));
      await saba.writer.saveMoodEntry(_mood('m1'));
      final seen = <String>{};
      await _relay(saba, old, crypto, key, seen);
      await old.transfers.enqueueUp(
          fileId: 'dddd0000-0000-4000-8000-000000000001',
          owner: 'paper',
          parentId: 'p1',
          bytes: 3);
      const skip = {'local_applied_events', 'local_activity_events'};
      final before = await _dump(old.db, skip: skip);

      await saba.addPaperFile('p1');
      await saba.writer.fileStored(_paperFacts());
      await saba.writer.fileStored(_moodFacts());
      await saba.writer.fileReceived(
          owner: 'paper', parentId: 'p1', fileId: 'dddd0000-0000-4000-8000-000000000001');
      await saba.writer.fileRemoved(
          owner: 'paper', parentId: 'p1', fileId: _paperFileId);
      final relayed = await _relay(saba, old, crypto, key, seen);
      expect(relayed.map((e) => e.$1).toSet(), MoreEventTypes.fileKinds.toSet());

      expect(await _dump(old.db, skip: skip), before);
      expect(await old.db.select(old.db.localAppliedEvents).get(),
          hasLength(seen.length),
          reason: 'recorded as seen, like any kind a phone does not know');
    });

    test('the three kinds are silent in the app and in notify-partner', () {
      for (final t in MoreEventTypes.fileKinds) {
        expect(MoreEventTypes.all, contains(t));
        expect(NotificationPipeline.unconditionallySilentEventTypes, contains(t));
      }
      final ts =
          File('supabase/functions/notify-partner/index.ts').readAsStringSync();
      final start = ts.indexOf('export const SILENT_SYNC_EVENTS');
      final silent = ts.substring(start, ts.indexOf(']);', start));
      for (final t in MoreEventTypes.fileKinds) {
        expect(silent, contains('"$t"'));
        expect(ts.contains('case "$t"'), isFalse);
      }
    });

    test('the kinds are never named in a log line', () {
      for (final t in MoreEventTypes.fileKinds) {
        expect(SyncEngineImpl.loggableEventType(t), 'private');
      }
    });
  });
}

