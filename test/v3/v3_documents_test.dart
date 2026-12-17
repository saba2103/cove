import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/backup/backup_files.dart';
import 'package:cove/features/backup/backup_service.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/backup/drive_backup_remote.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/paper_reminders.dart';
import 'package:cove/v3/documents/papers_repository.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:cove/v3/more/more_files.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_backup_remote.dart';

const String _home = 'home_1';
const String _you = 'user_saba';
const String _ancy = 'user_ancy';
const String _insurance = 'doc_folder:home_1:insurance';
const String _vehicle = 'doc_folder:home_1:vehicle';

Uint8List _random(int n, int seed) {
  final r = Random(seed);
  return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
}

/// A small valid-looking JPEG / PDF (only the first bytes are checked).
Uint8List _jpeg(int n, int seed) =>
    Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, ..._random(n, seed)]);
Uint8List _pdf(int n, int seed) =>
    Uint8List.fromList([...utf8.encode('%PDF-1.7\n'), ..._random(n, seed)]);

bool _contains(List<int> hay, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= hay.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}

/// One phone: its database, files folder, key store and the events its
/// writer sent (applied to itself, as the sync engine does).
class _Phone {
  final String userId;
  final AppDatabase db;
  final LocalStateStoreImpl store;
  final Directory root;
  final HomeKeyStore keys;
  final List<(String, Map<String, dynamic>)> sent = [];
  late final MoreWriter writer;
  late final PaperFileStore files;
  late final PapersRepository repo;
  DateTime now = DateTime.utc(2026, 12, 4, 10);
  var _seq = 0;

  _Phone(this.userId, this.db, this.root, this.keys) : store = LocalStateStoreImpl(db) {
    writer = MoreWriter(db: db, dispatch: _dispatch, now: () => now);
    files = PaperFileStore(db: db, keyStore: keys, root: () async => root);
    repo = PapersRepository(db: db, writer: writer, files: files, now: () => now);
  }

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

  /// Relays every event this phone sent since [from] to [to].
  Future<int> relayTo(_Phone to, {int from = 0}) async {
    for (var i = from; i < sent.length; i++) {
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
    return sent.length;
  }

  Future<List<LocalPaper>> papers() => db.getPapers(_home);
}

Future<_Phone> _phone(String userId, {HomeKeyStore? keys, Uint8List? homeKey}) async {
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
  final root = await Directory.systemTemp.createTemp('cove_docs_');
  addTearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });
  final store = keys ?? HomeKeyStore();
  await store.saveKey(_home, homeKey ?? _random(32, 1));
  return _Phone(userId, db, root, store);
}

class _FakeLock implements DeviceLock {
  bool screenLock;
  bool passes;
  bool throwNotSet = false;
  int prompts = 0;
  _FakeLock({this.screenLock = true, this.passes = true});

  @override
  Future<bool> hasScreenLock() async => screenLock;

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    if (throwNotSet) throw const DeviceLockNotSetException();
    return passes;
  }
}

class _RecordingSink implements LocalNotificationSink {
  final List<({RenderedNotification n, DateTime at})> scheduled = [];
  final List<String?> cancelled = [];

  @override
  Future<void> show(RenderedNotification notification) async {}

  @override
  Future<void> schedule(RenderedNotification notification, {required DateTime scheduledAt}) async {
    scheduled.add((n: notification, at: scheduledAt));
  }

  @override
  Future<void> cancel({required int id, String? tag}) async => cancelled.add(tag);

  @override
  Future<void> cancelAll() async {}
}

/// A Drive stand-in that keeps file copies on disk and only counts them, so
/// the measurement sees the backup's own memory, not the fake's.
class _DiskRemote extends FakeBackupRemote {
  final Directory dir;
  int diskUploads = 0;
  _DiskRemote(this.dir);

  @override
  Future<List<RemoteFileCopy>> listFileCopies() async => [
        for (final f in dir.listSync().whereType<File>())
          RemoteFileCopy(id: f.path, name: f.uri.pathSegments.last, sizeBytes: f.lengthSync()),
      ];

  @override
  Future<void> uploadFileCopy(String name, Stream<List<int>> bytes, int length) async {
    final sink = File('${dir.path}/$name').openWrite();
    await sink.addStream(bytes);
    await sink.close();
    diskUploads++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  // ---------------------------------------------------------------------------
  group('V3.8g encryption', () {
    test('a file seals and opens back to the same bytes', () {
      final key = PaperCrypto.fileKey(_random(32, 1));
      final plain = _pdf(5000, 2);
      final sealed = PaperCrypto.seal(key, plain);
      expect(sealed.length, plain.length + PaperCrypto.overhead);
      expect(_contains(sealed, plain.sublist(0, 64)), isFalse);
      expect(PaperCrypto.open(key, sealed), plain);
    });

    test('a tampered, cut short or wrongly keyed file is refused', () {
      final key = PaperCrypto.fileKey(_random(32, 1));
      final sealed = PaperCrypto.seal(key, _pdf(2000, 3));
      for (final at in [0, 5, 20, sealed.length ~/ 2, sealed.length - 1]) {
        final bad = Uint8List.fromList(sealed)..[at] ^= 0x01;
        expect(() => PaperCrypto.open(key, bad), throwsA(isA<PaperFileDamagedException>()),
            reason: 'byte $at');
      }
      expect(() => PaperCrypto.open(key, Uint8List.sublistView(sealed, 0, sealed.length - 3)),
          throwsA(isA<PaperFileDamagedException>()));
      expect(() => PaperCrypto.open(PaperCrypto.fileKey(_random(32, 9)), sealed),
          throwsA(isA<PaperFileDamagedException>()));
    });

    test('the file key is derived from the home key, never the home key itself', () {
      final home = _random(32, 1);
      final key = PaperCrypto.fileKey(home);
      expect(key, isNot(home));
      expect(PaperCrypto.fileKey(home), key);
    });

    test('a stable seal gives the same bytes for the same file', () {
      final key = PaperCrypto.fileKey(_random(32, 1));
      final a = PaperCrypto.sealStable(key, _jpeg(800, 4));
      expect(PaperCrypto.sealStable(key, _jpeg(800, 4)), a);
      expect(PaperCrypto.sealStable(key, _jpeg(800, 5)), isNot(a));
      expect(PaperCrypto.open(key, a), _jpeg(800, 4));
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8g file store', () {
    test('a paper file is stored sealed in the private folder and read back '
        'into memory; a tampered file on disk is refused', () async {
      final p = await _phone(_you);
      final plain = _pdf(20000, 7);
      final row = await p.files.add(
        homeId: _home,
        paperId: 'paper_1',
        versionId: 'v_1',
        position: 1,
        bytes: plain,
      );
      expect(row.localPath, startsWith('papers/paper_1/'));
      expect(row.mime, PaperFileLimits.pdf);
      expect(row.bytes, plain.length);
      final onDisk = await moreFileAt(p.root, row.localPath).readAsBytes();
      expect(_contains(onDisk, plain.sublist(0, 64)), isFalse);
      expect(await p.files.read(row, homeId: _home), plain);
      // Nothing left behind but the sealed file.
      final all = p.root.listSync(recursive: true).whereType<File>().toList();
      expect(all.map((f) => f.path), [moreFileAt(p.root, row.localPath).path]);

      onDisk[onDisk.length ~/ 2] ^= 0xFF;
      await moreFileAt(p.root, row.localPath).writeAsBytes(onDisk);
      await expectLater(p.files.read(row, homeId: _home), throwsA(isA<PaperFileDamagedException>()));
    });

    test('size and type limits: up to 10 MB, a photo or a PDF, said plainly', () async {
      expect(checkPaperFile(_jpeg(100, 1), photo: true), PaperFileLimits.jpeg);
      expect(
        checkPaperFile(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1]), photo: true),
        PaperFileLimits.png,
      );
      expect(checkPaperFile(_pdf(100, 1), photo: false), PaperFileLimits.pdf);
      final atLimit = Uint8List(PaperFileLimits.maxBytes)..setAll(0, utf8.encode('%PDF-'));
      expect(checkPaperFile(atLimit, photo: false), PaperFileLimits.pdf);

      PaperFileRefusal refusal(Uint8List b, {bool photo = false}) {
        try {
          checkPaperFile(b, photo: photo);
        } on PaperFileRefusedException catch (e) {
          return e.reason;
        }
        fail('not refused');
      }

      final over = Uint8List(PaperFileLimits.maxBytes + 1)..setAll(0, utf8.encode('%PDF-'));
      expect(refusal(over), PaperFileRefusal.tooBig);
      expect(const PaperFileRefusedException(PaperFileRefusal.tooBig).message, 'A file can be up to 10 MB.');
      expect(refusal(Uint8List.fromList(utf8.encode('hello.pdf'))), PaperFileRefusal.wrongType);
      expect(refusal(_pdf(10, 1), photo: true), PaperFileRefusal.wrongType);
      expect(refusal(Uint8List(0)), PaperFileRefusal.empty);

      final p = await _phone(_you);
      await expectLater(
        p.files.add(homeId: _home, paperId: 'x', versionId: 'v', position: 1, bytes: over),
        throwsA(isA<PaperFileRefusedException>()),
      );
      expect(await p.db.select(p.db.localPaperFiles).get(), isEmpty);
      expect(p.root.listSync(recursive: true).whereType<File>(), isEmpty);
    });

    test('no key for the home: nothing is stored', () async {
      final p = await _phone(_you);
      await expectLater(
        p.files.add(homeId: 'other_home', paperId: 'x', versionId: 'v', position: 1, bytes: _pdf(10, 1)),
        throwsA(isA<PaperKeyMissingException>()),
      );
    });

    test('deleting a paper or a version deletes its bytes; wipe empties the folder', () async {
      final p = await _phone(_you);
      final paper = await p.repo.addPaper(
        homeId: _home,
        folderId: _insurance,
        name: 'Car insurance',
        ownerMemberId: _you,
        endsOn: '2027-01-10',
        uploads: [PaperUpload(_pdf(500, 1)), PaperUpload(_jpeg(500, 2), photo: true)],
      );
      final v1 = await p.repo.currentVersion(paper.id);
      final firstFiles = await p.repo.filesOf(v1!.id);
      expect(firstFiles, hasLength(2));
      await p.repo.addNewVersion(paper.id, endsOn: '2028-01-10', uploads: [PaperUpload(_pdf(400, 3))]);
      await p.repo.deleteVersion(v1.id);
      for (final f in firstFiles) {
        expect(await moreFileAt(p.root, f.localPath).exists(), isFalse);
      }
      expect(await p.repo.history(paper.id), isEmpty);

      await p.repo.deletePaper(paper.id);
      expect(await p.db.select(p.db.localPaperFiles).get(), isEmpty);
      expect(await p.db.select(p.db.localPaperVersions).get(), isEmpty);
      expect(p.root.listSync(recursive: true).whereType<File>(), isEmpty);

      await p.repo.addPaper(
        homeId: _home,
        folderId: _insurance,
        name: 'Health',
        ownerMemberId: _you,
        uploads: [PaperUpload(_pdf(100, 4))],
      );
      final mood = moreFileAt(p.root, 'mood/e1/a.jpg');
      await mood.parent.create(recursive: true);
      await mood.writeAsBytes(_jpeg(10, 1));
      await p.files.wipeAll();
      expect(await p.root.exists(), isFalse);
    });

    test('files of a paper the other phone removed are swept', () async {
      final p = await _phone(_you);
      final paper = await p.repo.addPaper(
        homeId: _home,
        folderId: _insurance,
        name: 'Car insurance',
        ownerMemberId: _you,
        visibility: 'both',
        uploads: [PaperUpload(_pdf(100, 1))],
      );
      await (p.db.delete(p.db.localPapers)..where((t) => t.id.equals(paper.id))).go();
      expect(await p.files.sweepOrphans(), 1);
      expect(await p.db.select(p.db.localPaperFiles).get(), isEmpty);
      expect(p.root.listSync(recursive: true).whereType<File>(), isEmpty);
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8g phone lock', () {
    late DateTime clockNow;

    ProviderContainer container(_FakeLock lock, {bool web = false}) {
      final c = ProviderContainer(overrides: [
        deviceLockProvider.overrideWithValue(lock),
        paperLockIsWebProvider.overrideWithValue(web),
        paperLockClockProvider.overrideWithValue(() => clockNow),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    setUp(() => clockNow = DateTime(2026, 12, 4, 10));

    test('the web build never offers Documents', () async {
      final c = container(_FakeLock(), web: true);
      expect(c.read(paperLockProvider), PaperLockState.web);
      expect(await c.read(paperLockProvider.notifier).unlock(), isFalse);
      expect(PaperLockCopy.web, 'Available in the Cove Android app');
    });

    test('no screen lock: says so, and Documents does not open', () async {
      final lock = _FakeLock(screenLock: false);
      final c = container(lock);
      c.read(paperLockProvider);
      await settle();
      expect(c.read(paperLockProvider), PaperLockState.noScreenLock);
      expect(c.read(v3DocumentsAccessProvider), V3DocumentsAccess.noScreenLock);
      expect(PaperLockCopy.noScreenLock, 'Set a screen lock on this phone to keep documents safe.');
    });

    test('locked, then unlocked by the biometric or PIN; a failed prompt stays locked', () async {
      final lock = _FakeLock(passes: false);
      final c = container(lock);
      expect(c.read(paperLockProvider), PaperLockState.checking);
      await settle();
      expect(c.read(paperLockProvider), PaperLockState.locked);
      expect(c.read(v3DocumentsAccessProvider), V3DocumentsAccess.available);
      expect(await c.read(paperLockProvider.notifier).unlock(), isFalse);
      expect(c.read(paperLockProvider), PaperLockState.locked);
      lock.passes = true;
      expect(await c.read(paperLockProvider.notifier).unlock(), isTrue);
      expect(c.read(paperLockProvider), PaperLockState.unlocked);
      expect(lock.prompts, 2);
      // Already open: no second prompt.
      expect(await c.read(paperLockProvider.notifier).unlock(), isTrue);
      expect(lock.prompts, 2);
    });

    test('the prompt finds no screen lock', () async {
      final lock = _FakeLock()..throwNotSet = true;
      final c = container(lock);
      c.read(paperLockProvider);
      await settle();
      expect(await c.read(paperLockProvider.notifier).unlock(), isFalse);
      expect(c.read(paperLockProvider), PaperLockState.noScreenLock);
    });

    test('relocks 2 minutes after the app leaves the foreground, not before', () async {
      final c = container(_FakeLock());
      c.read(paperLockProvider);
      await settle();
      final gate = c.read(paperLockProvider.notifier);
      await gate.unlock();

      gate.leftForeground();
      clockNow = clockNow.add(const Duration(minutes: 1, seconds: 59));
      gate.returnedToForeground();
      await settle();
      expect(c.read(paperLockProvider), PaperLockState.unlocked);

      gate.leftForeground();
      clockNow = clockNow.add(const Duration(minutes: 2));
      gate.returnedToForeground();
      await settle();
      expect(c.read(paperLockProvider), PaperLockState.locked);
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8g repositories', () {
    test('folders rename and reorder on this phone', () async {
      final p = await _phone(_you);
      await p.repo.renameFolder(_insurance, '  Policies ');
      final folders = await p.db.getDocFolders(_home);
      final ids = folders.map((f) => f.id).toList();
      expect(folders.firstWhere((f) => f.id == _insurance).name, 'Policies');
      final reversed = ids.reversed.toList();
      await p.repo.reorderFolders(_home, reversed);
      expect((await p.db.getDocFolders(_home)).map((f) => f.id).toList(), reversed);
      expect(p.sent, isEmpty);
    });

    test('add, edit, move and delete a paper', () async {
      final p = await _phone(_you);
      final paper = await p.repo.addPaper(
        homeId: _home,
        folderId: _insurance,
        name: 'Car insurance',
        ownerMemberId: _you,
        endsOn: '2027-01-10',
        kind: 'renews',
        details: {PaperDetailKeys.insurer: 'ACKO', PaperDetailKeys.policyLast4: '4417'},
        uploads: [PaperUpload(_pdf(100, 1))],
      );
      var row = (await p.papers()).single;
      expect(row.name, 'Car insurance');
      expect(decodePaperDetails(row.detailsJson)[PaperDetailKeys.policyLast4], '4417');
      expect((await p.repo.currentVersion(paper.id))!.endsOn, '2027-01-10');

      await p.repo.editPaper(paper.id, name: 'Car', endsOn: () => '2027-02-01', remindDays: [30]);
      row = (await p.papers()).single;
      expect(row.name, 'Car');
      expect(row.endsOn, '2027-02-01');
      expect(row.remindDaysJson, '[30]');
      expect((await p.repo.currentVersion(paper.id))!.endsOn, '2027-02-01');

      await p.repo.movePaper(paper.id, _vehicle);
      expect((await p.papers()).single.folderId, _vehicle);

      await p.repo.deletePaper(paper.id);
      expect(await p.papers(), isEmpty);
    });

    test('every paper write asks for the reminders to be planned again', () async {
      final p = await _phone(_you);
      var calls = 0;
      final repo = PapersRepository(db: p.db, writer: p.writer, files: p.files, onPapersChanged: () async => calls++);
      final paper = await repo.addPaper(homeId: _home, folderId: _insurance, name: 'Car', ownerMemberId: _you);
      await repo.editPaper(paper.id, endsOn: () => '2027-01-01');
      await repo.addNewVersion(paper.id, endsOn: '2028-01-01');
      await repo.movePaper(paper.id, _vehicle);
      await repo.setVisibility(paper.id, 'both', viewerId: _you);
      await repo.deletePaper(paper.id);
      expect(calls, 6);
    });

    test('"Add the new policy" makes the new version current and keeps the old in History', () async {
      final p = await _phone(_you);
      final paper = await p.repo.addPaper(
        homeId: _home,
        folderId: _insurance,
        name: 'Car insurance',
        ownerMemberId: _you,
        endsOn: '2026-12-20',
        uploads: [PaperUpload(_pdf(100, 1))],
      );
      final old = await p.repo.currentVersion(paper.id);
      p.now = p.now.add(const Duration(days: 1));
      final fresh = await p.repo.addNewVersion(paper.id, endsOn: '2027-12-20', uploads: [PaperUpload(_pdf(200, 2))]);
      expect((await p.repo.currentVersion(paper.id))!.id, fresh.id);
      expect((await p.repo.history(paper.id)).map((v) => v.id), [old!.id]);
      expect((await p.papers()).single.endsOn, '2027-12-20');
      expect(await p.repo.filesOf(old.id), hasLength(1));
      expect(await p.repo.filesOf(fresh.id), hasLength(1));
      // The current version cannot be deleted from History.
      await p.repo.deleteVersion(fresh.id);
      expect(await p.repo.currentVersion(paper.id), isNotNull);
    });

    test('the policy number is kept as its last four only; the field refuses more', () async {
      final p = await _phone(_you);
      for (final bad in ['12345', '44170000123', 'ab12', '441', 4417]) {
        await expectLater(
          p.repo.addPaper(
            homeId: _home,
            folderId: _insurance,
            name: 'Car',
            ownerMemberId: _you,
            details: {PaperDetailKeys.policyLast4: bad},
          ),
          throwsA(isA<PaperDetailsRefusedException>()),
          reason: '$bad',
        );
      }
      expect(await p.papers(), isEmpty);
      expect(PaperLastFour.label('4417'), 'Ends in 4417');

      TextEditingValue type(String text) {
        var v = TextEditingValue.empty;
        for (final f in PaperLastFour.inputFormatters) {
          v = f.formatEditUpdate(v, TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length)));
          text = v.text;
        }
        return v;
      }

      expect(type('4417').text, '4417');
      expect(type('44170000123').text, '4417');
      expect(type('ab4-4 17').text, '4417');
    });

    test('a number longer than four arriving from the other phone is dropped', () async {
      final ancy = await _phone(_ancy);
      await ancy.store.applyEvent(
        eventId: 'e1',
        homeId: _home,
        eventType: MoreEventTypes.paperSaved,
        payload: {
          'id': 'p1',
          'folder_id': _insurance,
          'name': 'Car',
          'owner_member_id': _you,
          'visibility': 'both',
          'kind': 'ends',
          'remind_days': [30, 7],
          'details': {'insurer': 'ACKO', 'policyLast4': '1234567890'},
          'created_at': '2026-12-01T00:00:00Z',
          'updated_at': '2026-12-01T00:00:00Z',
        },
        timestamp: DateTime.utc(2026, 12, 1),
        authorId: _you,
      );
      final details = decodePaperDetails((await ancy.papers()).single.detailsJson);
      expect(details, {'insurer': 'ACKO'});
    });

    test('Coming up: within 90 days or past, soonest first', () async {
      final today = DateTime(2026, 12, 4);
      LocalPaper paper(String id, String? ends, {String owner = _you, String vis = 'both'}) => LocalPaper(
            id: id,
            homeId: _home,
            folderId: _insurance,
            name: id,
            ownerMemberId: owner,
            visibility: vis,
            endsOn: ends,
            kind: 'ends',
            remindDaysJson: '[30,7]',
            detailsJson: '{}',
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          );
      final papers = [
        paper('in91', '2027-03-05'),
        paper('in5', '2026-12-09'),
        paper('none', null),
        paper('past', '2026-11-24'),
        paper('in90', '2027-03-04'),
        paper('ancyPrivate', '2026-12-05', owner: _ancy, vis: 'justOwner'),
        paper('minePrivate', '2026-12-30', vis: 'justOwner'),
        paper('in89', '2027-03-03'),
      ];
      expect(
        papersComingUp(papers, viewerId: _you, today: today).map((p) => p.id),
        ['past', 'in5', 'minePrivate', 'in89', 'in90'],
      );
    });

    test('counts per folder: private papers count for their owner only; '
        "Ancy's phone never counts yours", () async {
      final you = await _phone(_you);
      final ancy = await _phone(_ancy);
      for (final (name, vis) in [('Car', 'both'), ('Health', 'both'), ('Life', 'both'), ('Term', 'justOwner')]) {
        await you.repo.addPaper(homeId: _home, folderId: _insurance, name: name, ownerMemberId: _you, visibility: vis);
      }
      await ancy.repo.addPaper(homeId: _home, folderId: _insurance, name: 'Hers', ownerMemberId: _ancy, visibility: 'justOwner');
      await you.relayTo(ancy);
      await ancy.relayTo(you);

      expect(paperCountsByFolder(await you.papers(), _you)[_insurance],
          const PaperFolderCount(papers: 4, private: 1));
      expect(paperCountsByFolder(await ancy.papers(), _ancy)[_insurance],
          const PaperFolderCount(papers: 4, private: 1));
      // Even if a partner's private row were on this phone, it never counts.
      final all = [...await you.papers(), ...(await ancy.papers()).where((p) => p.name == 'Hers')];
      expect(paperCountsByFolder(all, _you)[_insurance], const PaperFolderCount(papers: 4, private: 1));
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8g sync', () {
    test('a shared paper syncs its details only; switching it to private sends '
        'a tombstone; a private paper and every file send nothing', () async {
      final you = await _phone(_you);
      final ancy = await _phone(_ancy);

      final private = await you.repo.addPaper(
        homeId: _home,
        folderId: _insurance,
        name: 'Term plan',
        ownerMemberId: _you,
        uploads: [PaperUpload(_pdf(100, 1))],
      );
      await you.repo.editPaper(private.id, endsOn: () => '2027-01-01');
      await you.repo.addNewVersion(private.id, endsOn: '2028-01-01', uploads: [PaperUpload(_pdf(100, 2))]);
      expect(you.sent, isEmpty);

      final shared = await you.repo.addPaper(
        homeId: _home,
        folderId: _insurance,
        name: 'Car insurance',
        ownerMemberId: _you,
        visibility: 'both',
        endsOn: '2026-12-22',
        details: {PaperDetailKeys.policyLast4: '4417'},
        uploads: [PaperUpload(_pdf(100, 3))],
      );
      await you.repo.addNewVersion(shared.id, endsOn: '2027-12-22', uploads: [PaperUpload(_pdf(100, 4))]);
      expect(you.sent.map((e) => e.$1), [MoreEventTypes.paperSaved, MoreEventTypes.paperSaved]);
      final paths = (await you.db.select(you.db.localPaperFiles).get()).map((f) => f.localPath);
      for (final (_, payload) in you.sent) {
        final text = jsonEncode(payload);
        expect(payload.keys, isNot(contains('files')));
        expect(payload.keys, isNot(contains('versions')));
        for (final path in paths) {
          expect(text, isNot(contains(path)));
        }
        expect(text, isNot(contains('.enc')));
      }

      await you.relayTo(ancy);
      final onAncy = (await ancy.papers()).single;
      expect(onAncy.name, 'Car insurance');
      expect(onAncy.endsOn, '2027-12-22');
      expect(await ancy.db.select(ancy.db.localPaperFiles).get(), isEmpty);
      expect(await ancy.db.select(ancy.db.localPaperVersions).get(), isEmpty);

      final before = you.sent.length;
      await you.repo.setVisibility(shared.id, 'justOwner', viewerId: _you);
      expect(you.sent.sublist(before).map((e) => e.$1), [MoreEventTypes.paperWithdrawn]);
      expect(you.sent.last.$2, {'id': shared.id});
      await you.relayTo(ancy, from: before);
      expect(await ancy.papers(), isEmpty);
      expect((await you.papers()).map((p) => p.name), containsAll(['Term plan', 'Car insurance']));
      expect(await you.repo.filesOf((await you.repo.currentVersion(shared.id))!.id), hasLength(1));
    });

    test("only the owner changes who sees a paper", () async {
      final you = await _phone(_you);
      final ancy = await _phone(_ancy);
      final shared = await you.repo.addPaper(
          homeId: _home, folderId: _insurance, name: 'Car', ownerMemberId: _you, visibility: 'both');
      await you.relayTo(ancy);
      await ancy.repo.setVisibility(shared.id, 'justOwner', viewerId: _ancy);
      expect(ancy.sent, isEmpty);
      expect((await ancy.papers()).single.visibility, 'both');
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8g reminders', () {
    LocalPaper paper({
      String id = 'p1',
      String name = 'Car insurance',
      String vis = 'both',
      String owner = _you,
      String? ends = '2027-02-10',
    }) =>
        LocalPaper(
          id: id,
          homeId: _home,
          folderId: _insurance,
          name: name,
          ownerMemberId: owner,
          visibility: vis,
          endsOn: ends,
          kind: 'renews',
          remindDaysJson: '[30,7]',
          detailsJson: '{}',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );

    final now = DateTime(2026, 12, 4, 10);

    test('30 and 7 days before at 9 AM; a shared paper is named, a private one is not', () {
      final plans = planPaperReminders(
        papers: [paper(), paper(id: 'p2', name: 'Term plan', vis: 'justOwner')],
        viewerId: _you,
        now: now,
      );
      expect(plans.map((p) => (p.tag, p.scheduledAt)), [
        ('paper_reminder_p1_30', DateTime(2027, 1, 11, 9)),
        ('paper_reminder_p2_30', DateTime(2027, 1, 11, 9)),
        ('paper_reminder_p1_7', DateTime(2027, 2, 3, 9)),
        ('paper_reminder_p2_7', DateTime(2027, 2, 3, 9)),
      ]);
      expect(plans[0].copy.body, 'Car insurance runs out in 30 days.');
      expect(plans[2].copy.body, 'Car insurance runs out in 7 days.');
      expect(plans[1].copy.body, 'A document runs out in 30 days.');
      expect(plans[3].copy.body, 'A document runs out in 7 days.');
      for (final p in plans) {
        expect(p.copy.title, 'Documents');
        expect(p.payload, {'open': 'documents'});
      }
      expect(plans.where((p) => p.tag.contains('p2')).any((p) => p.copy.body.contains('Term')), isFalse);
    });

    test('to the right people: both phones for a shared paper, the owner only for a private one', () {
      final papers = [paper(), paper(id: 'p2', vis: 'justOwner', owner: _you)];
      expect(planPaperReminders(papers: papers, viewerId: _ancy, now: now).map((p) => p.tag),
          ['paper_reminder_p1_30', 'paper_reminder_p1_7']);
      expect(planPaperReminders(papers: papers, viewerId: _you, now: now), hasLength(4));
    });

    test('a reminder already past is not planned; no date, no reminder', () {
      final plans = planPaperReminders(
        papers: [paper(ends: '2026-12-20'), paper(id: 'p3', ends: null)],
        viewerId: _you,
        now: now,
      );
      expect(plans.map((p) => p.tag), ['paper_reminder_p1_7']);
    });

    test('scheduled, moved when the date changes, cancelled when the paper is deleted', () async {
      final sink = _RecordingSink();
      final service = NotificationService(notificationSink: sink);
      addTearDown(service.dispose);
      final p = await _phone(_you);
      final car = await p.repo.addPaper(
        homeId: _home,
        folderId: _insurance,
        name: 'Car insurance',
        ownerMemberId: _you,
        visibility: 'both',
        endsOn: '2027-02-10',
      );
      Future<List<String>> sync() async =>
          service.syncPaperReminders(planPaperReminders(papers: await p.papers(), viewerId: _you, now: now));

      expect(await sync(), ['paper_reminder_${car.id}_30', 'paper_reminder_${car.id}_7']);
      expect(sink.scheduled.map((s) => s.at), [DateTime(2027, 1, 11, 9), DateTime(2027, 2, 3, 9)]);
      expect(sink.scheduled.first.n.body, 'Car insurance runs out in 30 days.');

      sink.scheduled.clear();
      await p.repo.editPaper(car.id, endsOn: () => '2026-12-20');
      expect(await sync(), ['paper_reminder_${car.id}_7']);
      expect(sink.scheduled.map((s) => s.at), [DateTime(2026, 12, 13, 9)]);
      expect(sink.cancelled, ['paper_reminder_${car.id}_30']);

      sink.cancelled.clear();
      await p.repo.deletePaper(car.id);
      expect(await sync(), isEmpty);
      expect(sink.cancelled, ['paper_reminder_${car.id}_7']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(NotificationService.paperReminderTagsKey), isEmpty);
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8g backup with files', () {
    final kek = _random(32, 77);
    final kdf = BackupKdfParams.generate(memoryKiB: 8, iterations: 1);
    var tick = 0;

    Future<void> storeKek() async {
      const storage = FlutterSecureStorage();
      await storage.write(key: BackupKeys.kek, value: base64Encode(kek));
      await storage.write(key: BackupKeys.kdf, value: jsonEncode(kdf.toJson()));
      await storage.write(key: BackupKeys.connected, value: 'true');
    }

    BackupService service(_Phone p, FakeBackupRemote remote, {DateTime Function()? elapsed}) => BackupService(
          snapshot: BackupSnapshotService(db: p.db, keyStore: p.keys, filesRoot: () async => p.root),
          remote: remote,
          storage: const FlutterSecureStorage(),
          clock: () => DateTime.utc(2026, 12, 4, 2, 0, tick++),
          elapsedClock: elapsed,
        );

    Future<Map<String, dynamic>> newestPayload(FakeBackupRemote remote) async {
      final newest = (await remote.list()).first;
      return BackupCrypto.openWithKey(BackupEnvelope.fromBytes(await remote.download(newest.id)), kek);
    }

    /// Three papers (one with two pages) and one mood photo.
    Future<_Phone> seeded() async {
      final p = await _phone(_you);
      await storeKek();
      await p.repo.addPaper(
          homeId: _home, folderId: _insurance, name: 'Car insurance', ownerMemberId: _you,
          visibility: 'both', uploads: [PaperUpload(_pdf(3000, 1)), PaperUpload(_jpeg(2000, 2), photo: true)]);
      await p.repo.addPaper(
          homeId: _home, folderId: _insurance, name: 'Health', ownerMemberId: _you,
          uploads: [PaperUpload(_pdf(4000, 3))]);
      await p.repo.addPaper(
          homeId: _home, folderId: _vehicle, name: 'PUC', ownerMemberId: _you,
          uploads: [PaperUpload(_pdf(1000, 4))]);
      await p.db.into(p.db.localMoodEntries).insert(LocalMoodEntry(
            id: 'm1',
            homeId: _home,
            memberId: _you,
            date: '2026-12-03',
            level: 4,
            fine: 70,
            feelingsJson: '[]',
            isShared: false,
            createdAt: DateTime.utc(2026, 12, 3),
            updatedAt: DateTime.utc(2026, 12, 3),
          ));
      final photo = moreFileAt(p.root, 'mood/m1/a1.jpg');
      await photo.parent.create(recursive: true);
      await photo.writeAsBytes(_jpeg(1500, 9));
      await p.db.into(p.db.localMoodAttachments).insert(
          const LocalMoodAttachment(id: 'a1', entryId: 'm1', kind: 'photo', localPath: 'mood/m1/a1.jpg'));
      return p;
    }

    test('first backup: each file goes up once as its own Drive file; the envelope lists them', () async {
      final p = await seeded();
      final remote = FakeBackupRemote();
      final progress = <(int, int)>[];
      final result = await service(p, remote).run(automatic: false, onFileProgress: (d, t) => progress.add((d, t)));
      expect(result.outcome, BackupRunOutcome.uploaded);
      expect(result.filesUploaded, 5);
      expect(remote.fileCopyUploads, 5);
      expect((await remote.list()), hasLength(1));
      expect(progress.first, (0, 5));
      expect(progress.last, (5, 5));

      final payload = await newestPayload(remote);
      expect(payload.containsKey('files'), isFalse);
      final list = BackupSnapshotService.fileListIn(payload);
      expect(list, hasLength(5));
      for (final e in list) {
        final copy = remote.fileCopies.values.singleWhere((c) => c.$1 == e.driveName);
        expect(copy.$2.length, e.size);
        expect(Sha256Sink.ofBytes(copy.$2), e.sha256);
        expect(e.driveName, 'cove-file-${e.sha256}');
      }
      // The mood photo is sealed before it leaves; no copy is in clear.
      final mood = list.singleWhere((e) => e.path.startsWith('mood/'));
      expect(mood.form, BackupFileForm.sealed);
      final plainPhoto = await moreFileAt(p.root, 'mood/m1/a1.jpg').readAsBytes();
      for (final c in remote.fileCopies.values) {
        expect(_contains(c.$2, plainPhoto.sublist(0, 64)), isFalse);
        expect(utf8.decode(c.$2.sublist(0, 4)), 'CVF1');
      }
      expect(DriveBackupState(activity: DriveBackupActivity.backingUp, fileProgress: (done: 12, total: 40))
          .fileProgressLine, 'Backing up documents, 12 of 40');
    });

    test('a second backup uploads nothing', () async {
      final p = await seeded();
      final remote = FakeBackupRemote();
      await service(p, remote).run(automatic: false);
      final r2 = await service(p, remote).run(automatic: false);
      expect(r2.filesUploaded, 0);
      expect(remote.fileCopyUploads, 5);
      expect(remote.fileCopies, hasLength(5));
      // The nightly run with nothing changed does not even build an envelope.
      await const FlutterSecureStorage().delete(key: BackupKeys.lastAt);
      final r3 = await service(p, remote).run(automatic: true);
      expect(r3.outcome, BackupRunOutcome.skippedUnchanged);
      expect(remote.fileCopyUploads, 5);
    });

    test('one paper deleted: its Drive copy goes on the next backup, the rest stay', () async {
      final p = await seeded();
      final remote = FakeBackupRemote();
      await service(p, remote).run(automatic: false);
      final health = (await p.papers()).singleWhere((x) => x.name == 'Health');
      await p.repo.deletePaper(health.id);
      final r = await service(p, remote).run(automatic: false);
      expect(r.filesUploaded, 0);
      expect(remote.fileCopyUploads, 5);
      expect(remote.fileCopies, hasLength(4));
      final listed = BackupSnapshotService.fileListIn(await newestPayload(remote)).map((e) => e.driveName).toSet();
      expect(remote.fileCopies.values.map((c) => c.$1).toSet(), listed);
    });

    test('the nightly run stops cleanly at its time limit and finishes on the next run', () async {
      final p = await seeded();
      final remote = FakeBackupRemote();
      var minutes = 0;
      final start = DateTime(2026, 12, 4, 2);
      // Each look at the clock is 2 minutes later: the 7-minute budget stops
      // the run after a few files.
      DateTime elapsed() => start.add(Duration(minutes: 2 * minutes++));
      final r1 = await service(p, remote, elapsed: elapsed).run(automatic: true);
      expect(r1.outcome, BackupRunOutcome.partial);
      expect(r1.filesPending, greaterThan(0));
      expect(remote.fileCopyUploads, 5 - r1.filesPending);
      expect(await remote.list(), hasLength(1), reason: 'the records are backed up anyway');
      expect(await const FlutterSecureStorage().read(key: BackupKeys.filesPending), '${r1.filesPending}');

      // The next run is not skipped as recent, and finishes.
      final r2 = await service(p, remote).run(automatic: true);
      expect(r2.outcome, BackupRunOutcome.uploaded);
      expect(remote.fileCopyUploads, 5);
      expect(await const FlutterSecureStorage().read(key: BackupKeys.filesPending), isNull);
    });

    test('restore onto a phone with no key yet: files come back after the envelope, '
        'checked; a damaged one is listed instead of failing; it resumes', () async {
      final p = await seeded();
      final remote = FakeBackupRemote();
      await service(p, remote).run(automatic: false);
      final payload = await newestPayload(remote);
      final list = BackupSnapshotService.fileListIn(payload);
      final health = (await p.papers()).singleWhere((x) => x.name == 'Health');
      final healthFile = (await p.repo.filesOf((await p.repo.currentVersion(health.id))!.id)).single;
      remote.damageFileCopy(list.singleWhere((e) => e.path == healthFile.localPath).driveName);

      // A new phone: no home key, nothing in secure storage.
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      final newKeys = HomeKeyStore();
      expect(await newKeys.getKey(_home), isNull);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final root = await Directory.systemTemp.createTemp('cove_docs_restore_');
      addTearDown(() => root.delete(recursive: true));
      final snapshot = BackupSnapshotService(db: db, keyStore: newKeys, filesRoot: () async => root);
      await snapshot.restore(payload);
      expect(await newKeys.getKey(_home), isNotNull, reason: 'the envelope carries the home key');

      // The connection drops after two files; the restore stops and resumes.
      remote.failFileCopyDownloadsAfter = 2;
      await expectLater(snapshot.files.restore(remote, list), throwsA(isA<SocketException>()));
      remote.failFileCopyDownloadsAfter = null;
      final downloadsBefore = remote.fileCopyDownloads;
      final progress = <(int, int)>[];
      final result = await snapshot.files.restore(remote, list, onProgress: (d, t) => progress.add((d, t)));
      // Entry order follows random ids: when the damaged file was one of the
      // first two downloads, only one good file came back before the drop.
      final damagedIndex = list.indexWhere((e) => e.path == healthFile.localPath);
      final keptBack = damagedIndex < 2 ? 1 : 2;
      expect(remote.fileCopyDownloads - downloadsBefore, list.length - keptBack,
          reason: 'the files already back are kept');
      expect(result.missing, [healthFile.localPath]);
      expect(result.restored, 4);
      expect(progress.last, (5, 5));
      expect(root.listSync(recursive: true).where((f) => f.path.endsWith('.part')), isEmpty);

      final store = PaperFileStore(db: db, keyStore: newKeys, root: () async => root);
      final restoredPapers = await db.getPapers(_home);
      for (final paper in restoredPapers) {
        final version = await (db.select(db.localPaperVersions)
              ..where((t) => t.paperId.equals(paper.id) & t.isCurrent.equals(true)))
            .getSingle();
        for (final f in await (db.select(db.localPaperFiles)..where((t) => t.versionId.equals(version.id))).get()) {
          final status = await store.status(f, paper: paper, viewerId: _you);
          if (f.localPath == healthFile.localPath) {
            expect(status, PaperFileStatus.didNotComeBack);
          } else {
            expect(status, PaperFileStatus.here);
            expect(await store.read(f, homeId: _home), await p.files.read(f, homeId: _home));
          }
        }
      }
      // V3.9e: the Mood photo comes back sealed and opens to the original.
      final back = await moreFileAt(root, 'mood/m1/a1.jpg').readAsBytes();
      expect(PaperCrypto.isSealed(back), isTrue);
      expect(PaperCrypto.open(PaperCrypto.fileKey((await newKeys.getKey(_home))!), back),
          await moreFileAt(p.root, 'mood/m1/a1.jpg').readAsBytes());
      // On Ancy's phone a shared paper's file is on the other phone.
      final car = restoredPapers.singleWhere((x) => x.name == 'Car insurance');
      final carFile = (await db.select(db.localPaperFiles).get()).first;
      expect(await store.status(carFile.copyWith(localPath: 'papers/none/x.enc'), paper: car, viewerId: _ancy),
          PaperFileStatus.onOtherPhone);
    });

    test('an old v21 envelope with the files inline still restores', () async {
      final p = await seeded();
      final payload = await BackupSnapshotService(db: p.db, keyStore: p.keys, filesRoot: () async => p.root).export();
      final inline = <String, String>{};
      for (final path in await referencedMoreFilePaths(p.db)) {
        inline[path] = base64Encode(await moreFileAt(p.root, path).readAsBytes());
      }
      payload
        ..remove('fileList')
        ..['payloadVersion'] = 1
        ..['files'] = inline;
      final sealed = BackupCrypto.seal(payload: payload, kek: kek, kdf: kdf, schemaVersion: 21, appVersion: 'v3-alpha.8');
      final opened = BackupCrypto.openWithKey(BackupEnvelope.fromBytes(sealed), kek);
      expect(BackupSnapshotService.fileListIn(opened), isEmpty);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final root = await Directory.systemTemp.createTemp('cove_docs_inline_');
      addTearDown(() => root.delete(recursive: true));
      await BackupSnapshotService(db: db, keyStore: HomeKeyStore(), filesRoot: () async => root).restore(opened);
      final restoredKey = PaperCrypto.fileKey((await HomeKeyStore().getKey(_home))!);
      for (final path in inline.keys) {
        final back = await moreFileAt(root, path).readAsBytes();
        if (path.startsWith('mood/')) {
          // V3.9e: an inline Mood file is sealed as it comes back.
          expect(PaperCrypto.isSealed(back), isTrue, reason: path);
          expect(PaperCrypto.open(restoredKey, back), base64Decode(inline[path]!), reason: path);
        } else {
          expect(back, base64Decode(inline[path]!), reason: path);
        }
      }
      final store = PaperFileStore(db: db, keyStore: HomeKeyStore(), root: () async => root);
      final f = (await db.select(db.localPaperFiles).get()).first;
      expect(await store.read(f, homeId: _home), isNotEmpty);
    });

    test(
      'measure: 50 documents of 3 MB (set COVE_MEASURE_BACKUP=1)',
      () async {
        Future<Map<String, Object>> measure(int papers) async {
          final p = await _phone(_you);
          await storeKek();
          const size = 3 * 1024 * 1024;
          for (var i = 0; i < papers; i++) {
            final rel = 'papers/m$i/f$i.enc';
            final f = moreFileAt(p.root, rel);
            await f.parent.create(recursive: true);
            // Sealed files are incompressible, like random bytes.
            await f.writeAsBytes(_random(size, i));
            await p.db.into(p.db.localPapers).insert(LocalPaper(
                  id: 'm$i', homeId: _home, folderId: _insurance, name: 'Paper $i', ownerMemberId: _you,
                  visibility: 'justOwner', kind: 'ends', remindDaysJson: '[30,7]', detailsJson: '{}',
                  createdAt: DateTime.utc(2026), updatedAt: DateTime.utc(2026)));
            await p.db.into(p.db.localPaperVersions)
                .insert(LocalPaperVersion(id: 'v$i', paperId: 'm$i', isCurrent: true, addedAt: DateTime.utc(2026)));
            await p.db.into(p.db.localPaperFiles).insert(LocalPaperFile(
                id: 'f$i', versionId: 'v$i', position: 1, localPath: rel, bytes: size, mime: 'application/pdf'));
          }
          final dir = await Directory.systemTemp.createTemp('cove_drive_');
          addTearDown(() => dir.delete(recursive: true));
          final remote = _DiskRemote(dir);
          final base = ProcessInfo.currentRss;
          var peak = base;
          final sampler = Timer.periodic(const Duration(milliseconds: 5), (_) {
            final now = ProcessInfo.currentRss;
            if (now > peak) peak = now;
          });
          final sw = Stopwatch()..start();
          final r1 = await service(p, remote).run(automatic: false);
          sw.stop();
          sampler.cancel();
          final envelope = (await remote.list()).first.sizeBytes;
          final uploads1 = remote.diskUploads;
          await service(p, remote).run(automatic: false);
          final driveFiles = dir.listSync().whereType<File>().fold<int>(0, (a, f) => a + f.lengthSync());
          return {
            'papers': papers,
            'envelope bytes': envelope,
            'file uploads first run': uploads1,
            'file uploads second run': remote.diskUploads - uploads1,
            'outcome': r1.outcome.name,
            'peak rss growth MB': (peak - base) / (1024 * 1024),
            'drive file bytes': driveFiles,
            'first run ms': sw.elapsedMilliseconds,
          };
        }

        final ten = await measure(10);
        final fifty = await measure(50);
        final report = [
          for (final m in [ten, fifty]) m.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
        ].join('\n---\n');
        final out = File('build/reports/V3.8g_backup_size.txt');
        await out.parent.create(recursive: true);
        await out.writeAsString('$report\n');
        // ignore: avoid_print
        print(report);
        expect(fifty['envelope bytes'] as int, lessThan(1024 * 1024));
        expect(fifty['file uploads first run'], 50);
        expect(fifty['file uploads second run'], 0);
      },
      skip: Platform.environment['COVE_MEASURE_BACKUP'] == null,
      timeout: const Timeout(Duration(minutes: 20)),
    );
  });

  // ---------------------------------------------------------------------------
  group('V3.8g privacy', () {
    test('no paper field reaches a logger (grep over lib/)', () {
      final logCall = RegExp(
        r'(debugPrint|print|log|developer\.log|logger\.\w+|logEvent|recordError|Crashlytics|Sentry\w*)\s*\(',
      );
      final paperField = RegExp(
        r'\$\{?[\w.]*(paper|Paper|policy|Policy|last4|Last4|detailsJson|details|endsOn|localPath|upload|mime)',
      );
      final offenders = <String>[];
      final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
      for (final file in files) {
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (!logCall.hasMatch(lines[i])) continue;
          // A log call may span a few lines.
          final call = lines.skip(i).take(4).join(' ');
          if (paperField.hasMatch(call)) offenders.add('${file.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
      expect(offenders, isEmpty);

      // The Documents layer itself has no log call at all.
      for (final f in Directory('lib/v3/documents').listSync().whereType<File>()) {
        expect(logCall.hasMatch(f.readAsStringSync().replaceAll(RegExp(r'//.*'), '')), isFalse, reason: f.path);
      }
      // No analytics or crash reporter is linked; adding one must revisit this.
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final pkg in ['firebase_analytics', 'firebase_crashlytics', 'sentry', 'amplitude', 'mixpanel']) {
        expect(pubspec, isNot(contains(pkg)), reason: pkg);
      }
    });

    test('adding, editing, renewing, reminding, backing up and deleting a paper '
        'prints no paper name, number or content', () async {
      final printed = <String>[];
      final previous = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => printed.add(m ?? '');
      addTearDown(() => debugPrint = previous);

      final p = await _phone(_you);
      await storeKekForPrivacy();
      final content = _pdf(500, 42);
      final paper = await p.repo.addPaper(
        homeId: _home,
        folderId: _insurance,
        name: 'Zebra policy',
        ownerMemberId: _you,
        endsOn: '2027-02-10',
        details: {PaperDetailKeys.policyLast4: '9137', PaperDetailKeys.insurer: 'Quokka'},
        uploads: [PaperUpload(content)],
      );
      await p.repo.editPaper(paper.id, endsOn: () => '2027-03-10');
      await p.repo.addNewVersion(paper.id, endsOn: '2028-03-10', uploads: [PaperUpload(_pdf(300, 43))]);
      final service = NotificationService(notificationSink: _RecordingSink());
      addTearDown(service.dispose);
      await service.syncPaperReminders(planPaperReminders(
          papers: await p.papers(), viewerId: _you, now: DateTime(2026, 12, 4)));
      final remote = FakeBackupRemote();
      await BackupService(
        snapshot: BackupSnapshotService(db: p.db, keyStore: p.keys, filesRoot: () async => p.root),
        remote: remote,
        storage: const FlutterSecureStorage(),
      ).run(automatic: false);
      await p.repo.deletePaper(paper.id);

      final all = printed.join('\n');
      for (final secret in ['Zebra', '9137', 'Quokka', base64Encode(content.sublist(0, 30))]) {
        expect(all, isNot(contains(secret)), reason: secret);
      }
      final envelope = utf8.decode(await remote.download((await remote.list()).first.id), allowMalformed: true);
      expect(envelope, isNot(contains('Zebra')));
    });
  });
}

Future<void> storeKekForPrivacy() async {
  const storage = FlutterSecureStorage();
  await storage.write(key: BackupKeys.kek, value: base64Encode(_random(32, 5)));
  await storage.write(
    key: BackupKeys.kdf,
    value: jsonEncode(BackupKdfParams.generate(memoryKiB: 8, iterations: 1).toJson()),
  );
}
