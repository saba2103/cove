// V3.18d: the file sync storage client and engine, over the in-memory fake.
// Never calls the live Supabase project.
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/more/files/file_sync_service.dart';
import 'package:cove/v3/more/files/file_sync_storage.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:cove/v3/more/more_projection.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _home = '7c1d2e3f-0000-4a00-8b00-00000000aa01';
const _paperId = 'paper_tax';
const _entryId = 'mood_day';
const _fileA = '0b6e1c1e-4a51-4f0e-9a43-6a2b1d9f0c11';
const _fileB = '1c7f2d2f-5b62-4f1f-8b54-7b3c2e0a1d22';
const _voice = '5d2f8a90-1c3b-4e7d-8f61-2a9c0b4e7d33';
const _size = 4242; // a byte count that would stand out in a log

/// Stand-in for a sealed file: `CVF1` and then filler.
Uint8List _sealed(int length, {int seed = 7}) {
  final b = Uint8List(length);
  b.setAll(0, const [0x43, 0x56, 0x46, 0x31]);
  for (var i = 4; i < length; i++) {
    b[i] = (i * seed) & 0xff;
  }
  return b;
}

class _Event {
  _Event(this.type, this.payload);
  final String type;
  final Map<String, dynamic> payload;
}

class _Phone {
  _Phone._(this.db, this.root, this.storage, this.clock);

  static Future<_Phone> make(FakeFileSyncStorage storage, _Clock clock) async {
    final db = AppDatabase(NativeDatabase.memory());
    final root = await Directory.systemTemp.createTemp('cove_file_sync');
    final p = _Phone._(db, root, storage, clock);
    await db.customStatement(
        'INSERT INTO local_papers (id, home_id, folder_id, name, '
        'owner_member_id, visibility, created_at, updated_at) '
        "VALUES (?, ?, 'f_ids', 'Tax', 'saba', 'both', 0, 0)",
        [_paperId, _home]);
    await db.customStatement(
        'INSERT INTO local_mood_entries (id, home_id, member_id, date, level, '
        "fine, is_shared, created_at, updated_at) VALUES (?, ?, 'saba', "
        "'2026-12-09', 4, 70, 1, 0, 0)",
        [_entryId, _home]);
    return p;
  }

  final AppDatabase db;
  final Directory root;
  final FakeFileSyncStorage storage;
  final _Clock clock;
  final List<_Event> sent = <_Event>[];

  late final MoreWriter writer = MoreWriter(
    db: db,
    dispatch: ({required eventType, required payload, homeId}) async =>
        sent.add(_Event(eventType, payload)),
  );
  late final FileTransfers transfers = FileTransfers(db, clock: clock.call);
  late final FileSyncService service = FileSyncService(
    db: db,
    storage: storage,
    writer: writer,
    filesRoot: () async => root,
    transfers: transfers,
    clock: clock.call,
  );

  Future<void> dispose() async {
    await db.close();
    if (await root.exists()) await root.delete(recursive: true);
  }

  Future<Uint8List> addPaperFile(String fileId, int length,
      {int position = 1}) async {
    await db.into(db.localPaperVersions).insertOnConflictUpdate(
          LocalPaperVersionsCompanion.insert(
            id: 'v1',
            paperId: _paperId,
            addedAt: DateTime.utc(2026, 12, 1),
          ),
        );
    final rel = 'papers/$_paperId/$fileId.enc';
    await db.into(db.localPaperFiles).insert(LocalPaperFilesCompanion.insert(
          id: fileId,
          versionId: 'v1',
          position: position,
          localPath: rel,
          bytes: length,
          mime: 'application/pdf',
        ));
    final bytes = _sealed(length, seed: position + 3);
    final f = File('${root.path}/$rel');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes);
    await transfers.enqueueUp(
        fileId: fileId, owner: 'paper', parentId: _paperId, bytes: length);
    return bytes;
  }

  Future<LocalFileTransfer?> row(String id) => transfers.get(id);
}

class _Clock {
  DateTime now = DateTime(2026, 12, 10, 9);
  DateTime call() => now;
}

void main() {
  late FakeFileSyncStorage storage;
  late _Clock clock;
  late _Phone a;
  late List<String> logs;
  late DebugPrintCallback savedPrint;

  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() async {
    storage = FakeFileSyncStorage();
    clock = _Clock();
    a = await _Phone.make(storage, clock);
    logs = <String>[];
    savedPrint = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
  });

  tearDown(() async {
    debugPrint = savedPrint;
    await a.dispose();
  });

  test('upload then download: byte-identical, file_stored then file_received',
      () async {
    final bytes = await a.addPaperFile(_fileA, _size);
    await a.service.run();

    expect(storage.objects['$_home/$_fileA'], bytes);
    final up = await a.row(_fileA);
    expect(up!.state, FileTransferState.done);
    expect(up.storedAt, isNotNull);
    expect(a.sent.single.type, MoreEventTypes.fileStored);
    final payload = a.sent.single.payload;
    expect(payload['bytes'], _size);
    expect(payload['remote_name'], '$_home/$_fileA');

    // The other phone applies the event and downloads.
    final b = await _Phone.make(storage, clock);
    addTearDown(b.dispose);
    await b.db.transaction(() => applyMoreFileEvent(b.db,
        homeId: _home,
        eventType: MoreEventTypes.fileStored,
        payload: payload,
        timestamp: DateTime.utc(2026, 12, 10, 9)));
    expect((await b.row(_fileA))!.direction, FileTransferDirection.down);
    await b.service.run();

    final placed = File('${b.root.path}/papers/$_paperId/$_fileA.enc');
    expect(await placed.readAsBytes(), bytes);
    expect((await b.row(_fileA))!.state, FileTransferState.done);
    expect(b.sent.single.type, MoreEventTypes.fileReceived);
    expect(b.sent.single.payload, {'file_id': _fileA});
    expect(Directory('${b.root.path}/papers/$_paperId').listSync(),
        hasLength(1), reason: 'no temp file left');
  });

  test('a mood voice note goes up with its kind', () async {
    await a.db.into(a.db.localMoodAttachments).insert(LocalMoodAttachment(
        id: _voice,
        entryId: _entryId,
        kind: 'voice',
        localPath: 'mood/$_entryId/$_voice.enc'));
    final f = File('${a.root.path}/mood/$_entryId/$_voice.enc');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(_sealed(900));
    await a.transfers.enqueueUp(
        fileId: _voice, owner: 'mood', parentId: _entryId, bytes: 900);
    await a.service.run();
    expect(storage.objects.containsKey('$_home/$_voice'), isTrue);
    final p = a.sent.single.payload;
    expect(p['kind'], 'voice');
    expect(p['owner'], 'mood');
    expect(p['bytes'], 900);
  });

  test('offline or signed out stops the run and does not burn a try',
      () async {
    await a.addPaperFile(_fileA, _size);
    await a.addPaperFile(_fileB, _size, position: 2);
    storage.offline = true;
    await a.service.run();
    for (final id in [_fileA, _fileB]) {
      final r = (await a.row(id))!;
      expect(r.state, FileTransferState.waiting);
      expect(r.tries, 0);
    }
    expect(storage.uploads, 0);

    storage.offline = false;
    storage.signedIn = false;
    await a.service.run();
    expect((await a.row(_fileA))!.tries, 0);

    // A time-out counts as offline too.
    storage.signedIn = true;
    storage.timeOutNext = 1;
    await a.service.run();
    // The two files go up in parallel workers, so either may meet the
    // time-out first (under load, B can): no try is burnt and that one waits.
    final rows = [(await a.row(_fileA))!, (await a.row(_fileB))!];
    expect(rows.map((r) => r.tries), [0, 0]);
    expect(rows.map((r) => r.state), contains(FileTransferState.waiting));

    await a.service.run();
    expect(storage.objects, hasLength(2));
  });

  test('a failure backs off: 30 s, then 2 min', () async {
    await a.addPaperFile(_fileA, _size);
    storage.failNext.addAll([FileSyncError.serverBusy, FileSyncError.other]);
    await a.service.run();
    var r = (await a.row(_fileA))!;
    expect(r.state, FileTransferState.failed);
    expect(r.tries, 1);
    expect(r.reason, 'server_busy');
    expect(r.nextTryAt, clock.now.add(const Duration(seconds: 30)));

    await a.service.run(); // not due yet
    expect(storage.failNext, hasLength(1));

    clock.now = clock.now.add(const Duration(seconds: 31));
    await a.service.run();
    r = (await a.row(_fileA))!;
    expect(r.tries, 2);
    expect(r.nextTryAt, clock.now.add(const Duration(minutes: 2)));

    clock.now = clock.now.add(const Duration(minutes: 3));
    await a.service.run();
    expect((await a.row(_fileA))!.state, FileTransferState.done);
  });

  test('a sealed file over 11 MB is refused and never uploaded', () async {
    await a.addPaperFile(_fileA, FileSyncService.maxSealedBytes + 1);
    await a.service.run();
    final r = (await a.row(_fileA))!;
    expect(r.state, FileTransferState.refused);
    expect(storage.uploads, 0);
    await a.service.run();
    expect(storage.uploads, 0);
    expect(a.sent, isEmpty);
    expect(
        File('${a.root.path}/papers/$_paperId/$_fileA.enc').existsSync(),
        isTrue,
        reason: 'it stays on this phone');
  });

  test('exactly 11 MB goes', () async {
    await a.addPaperFile(_fileA, FileSyncService.maxSealedBytes);
    await a.service.run();
    expect((await a.row(_fileA))!.state, FileTransferState.done);
  });

  test('the 300 MB ceiling holds an upload, file_received releases it',
      () async {
    // A stored copy the partner has not confirmed, just under the ceiling.
    await a.transfers.enqueueUp(
        fileId: _fileB,
        owner: 'paper',
        parentId: _paperId,
        bytes: FileSyncService.homeCeilingBytes - 1000);
    await a.transfers.markDone(_fileB);
    await a.addPaperFile(_fileA, _size);

    await a.service.run();
    final held = (await a.row(_fileA))!;
    expect(held.state, FileTransferState.waiting);
    expect(held.tries, 0);
    expect(storage.uploads, 0);

    await a.db.transaction(() => applyMoreFileEvent(a.db,
        homeId: _home,
        eventType: MoreEventTypes.fileReceived,
        payload: {'file_id': _fileB},
        timestamp: DateTime.utc(2026, 12, 10, 10)));
    await a.service.run();
    expect((await a.row(_fileA))!.state, FileTransferState.done);
    expect(storage.uploads, 1);
  });

  group('a bad download is dropped', () {
    late _Phone b;
    late Map<String, dynamic> payload;

    setUp(() async {
      await a.addPaperFile(_fileA, _size);
      await a.service.run();
      payload = a.sent.single.payload;
      b = await _Phone.make(storage, clock);
      await b.db.transaction(() => applyMoreFileEvent(b.db,
          homeId: _home,
          eventType: MoreEventTypes.fileStored,
          payload: payload,
          timestamp: DateTime.utc(2026, 12, 10, 9)));
    });
    tearDown(() => b.dispose());

    for (final (name, bad) in [
      ('wrong size', () => _sealed(_size - 1)),
      ('not sealed', () => Uint8List(_size)),
    ]) {
      test(name, () async {
        storage.tamper = (_) => bad();
        await b.service.run();
        final r = (await b.row(_fileA))!;
        expect(r.state, FileTransferState.failed);
        expect(r.reason, 'badFile');
        expect(r.tries, 1);
        expect(Directory('${b.root.path}/papers').existsSync(), isFalse,
            reason: 'the bad bytes are not kept');
        expect(b.sent, isEmpty);
      });
    }
  });

  test('two run() calls at once do one run', () async {
    await a.addPaperFile(_fileA, _size);
    storage.delay = const Duration(milliseconds: 40);
    final first = a.service.run();
    final second = a.service.run();
    expect(identical(first, second), isTrue);
    await Future.wait([first, second]);
    expect(storage.uploads, 1);
    expect(a.sent, hasLength(1));
  });

  test('two files at most at the same time', () async {
    for (var i = 0; i < 4; i++) {
      await a.addPaperFile('2d8e3f30-6c73-4a20-9c65-8c4d3f1b2e3$i', _size,
          position: i + 1);
    }
    var inFlight = 0;
    var peak = 0;
    final slow = _CountingStorage(storage, onEnter: () {
      inFlight++;
      peak = inFlight > peak ? inFlight : peak;
    }, onLeave: () => inFlight--);
    final s = FileSyncService(
      db: a.db,
      storage: slow,
      writer: a.writer,
      filesRoot: () async => a.root,
      transfers: a.transfers,
      clock: clock.call,
      parallel: 5,
    );
    await s.run();
    expect(peak, 2);
    expect(storage.objects, hasLength(4));
  });

  test('a removal is best effort and retried with the same backoff',
      () async {
    await a.addPaperFile(_fileA, _size);
    await a.service.run();
    await a.transfers.enqueueRemove(
        fileId: _fileA,
        owner: 'paper',
        parentId: _paperId,
        remoteName: '$_home/$_fileA');

    storage.offline = true;
    await a.service.run();
    expect((await a.row(_fileA))!.tries, 0);

    storage.offline = false;
    storage.failNext.add(FileSyncError.serverBusy);
    await a.service.run();
    final r = (await a.row(_fileA))!;
    expect(r.direction, FileTransferDirection.remove);
    expect(r.nextTryAt, clock.now.add(const Duration(seconds: 30)));

    clock.now = clock.now.add(const Duration(minutes: 1));
    await a.service.run();
    expect(storage.objects, isEmpty);
    expect(await a.row(_fileA), isNull);
  });

  test('a paper that went private before its upload is dropped', () async {
    await a.addPaperFile(_fileA, _size);
    await a.db.customStatement(
        "UPDATE local_papers SET visibility = 'justOwner' WHERE id = ?",
        [_paperId]);
    await a.service.run();
    expect(storage.uploads, 0);
    expect(await a.row(_fileA), isNull);
    expect(a.sent, isEmpty);
  });

  test('no log line or error text carries a file id, name or byte count',
      () async {
    await a.addPaperFile(_fileA, _size);
    await a.addPaperFile(_fileB, FileSyncService.maxSealedBytes + 1,
        position: 2);
    storage.offline = true;
    await a.service.run();
    storage.offline = false;
    storage.failNext.add(FileSyncError.noBucketOrRules);
    await a.service.run();
    clock.now = clock.now.add(const Duration(minutes: 1));
    await a.service.run();
    storage.tamper = (_) => Uint8List(3);
    final b = await _Phone.make(storage, clock);
    addTearDown(b.dispose);
    await b.db.transaction(() => applyMoreFileEvent(b.db,
        homeId: _home,
        eventType: MoreEventTypes.fileStored,
        payload: a.sent.first.payload,
        timestamp: DateTime.utc(2026, 12, 10, 9)));
    await b.service.run();

    expect(logs, isEmpty, reason: 'the engine logs nothing at all');
    final errors = [
      for (final e in FileSyncError.values) FileSyncStorageException(e),
    ].map((e) => e.toString());
    final rows = await a.db.select(a.db.localFileTransfers).get();
    final texts = [
      ...logs,
      ...errors,
      ...rows.map((r) => r.reason ?? ''),
    ];
    for (final t in texts) {
      for (final secret in [
        _fileA,
        _fileB,
        _paperId,
        _home,
        '$_size',
        '${FileSyncService.maxSealedBytes + 1}',
        '.enc',
        'Tax',
      ]) {
        expect(t.contains(secret), isFalse, reason: 'leaked in "$t"');
      }
    }
  });

  group('SupabaseFileSyncStorage (no network)', () {
    test('maps Storage errors to the small set', () {
      FileSyncError map(String code, [String msg = 'x']) =>
          SupabaseFileSyncStorage.mapStorageError(
              StorageException(msg, statusCode: code));
      expect(map('401'), FileSyncError.notSignedIn);
      expect(map('413'), FileSyncError.tooBig);
      expect(map('403'), FileSyncError.noBucketOrRules);
      expect(map('404'), FileSyncError.noBucketOrRules);
      expect(map('400', 'new row violates row-level security policy'),
          FileSyncError.noBucketOrRules);
      expect(map('429'), FileSyncError.serverBusy);
      expect(map('503'), FileSyncError.serverBusy);
      expect(map('418'), FileSyncError.other);
      expect(map('nope'), FileSyncError.other);
    });

    test('a second upload of the same name counts as done', () {
      expect(
          SupabaseFileSyncStorage.isDuplicate(const StorageException(
              'The resource already exists',
              statusCode: '409',
              error: 'Duplicate')),
          isTrue);
      expect(
          SupabaseFileSyncStorage.isDuplicate(
              const StorageException('x', statusCode: '500')),
          isFalse);
    });

    test('signed out: refuses before any network call', () async {
      final client = SupabaseClient('http://127.0.0.1:9', 'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false));
      addTearDown(client.dispose);
      final s = SupabaseFileSyncStorage(client);
      expect(s.isSignedIn, isFalse);
      await expectLater(
          s.upload('$_home/$_fileA', _sealed(10)),
          throwsA(isA<FileSyncStorageException>().having(
              (e) => e.error, 'error', FileSyncError.notSignedIn)));
    });
  });
}

/// Wraps the fake to count how many calls are in flight.
class _CountingStorage implements FileSyncStorage {
  _CountingStorage(this.inner, {required this.onEnter, required this.onLeave});
  final FakeFileSyncStorage inner;
  final void Function() onEnter;
  final void Function() onLeave;

  Future<T> _wrap<T>(Future<T> Function() f) async {
    onEnter();
    try {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return await f();
    } finally {
      onLeave();
    }
  }

  @override
  bool get isSignedIn => inner.isSignedIn;
  @override
  Future<void> upload(String n, Uint8List b) => _wrap(() => inner.upload(n, b));
  @override
  Future<Uint8List> download(String n) => _wrap(() => inner.download(n));
  @override
  Future<void> remove(List<String> n) => _wrap(() => inner.remove(n));
  @override
  Future<bool> exists(String n) => _wrap(() => inner.exists(n));
}
