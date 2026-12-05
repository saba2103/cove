// V3.9e: Mood files sealed at rest, and Delete everything wipes every file
// the app wrote.

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cove/core/storage/app_file_stores.dart';
import 'package:cove/features/backup/backup_files.dart';
import 'package:cove/features/profile/delete_data_dialog.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:cove/v3/more/more_files.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:cove/v3/savings/saving_data.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_backup_remote.dart';

const String _home = 'home_1';
const String _you = 'user_saba';

Uint8List _bytes(int n, int seed, List<int> head) {
  final r = Random(seed);
  return Uint8List.fromList([...head, ...List<int>.generate(n, (_) => r.nextInt(256))]);
}

/// A JPEG and an M4A by their first bytes.
Uint8List _photo([int seed = 1]) => _bytes(3000, seed, const [0xFF, 0xD8, 0xFF, 0xE0]);
Uint8List _voice([int seed = 2]) =>
    _bytes(2000, seed, const [0, 0, 0, 0x20, 0x66, 0x74, 0x79, 0x70]); // ....ftyp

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

class _Phone {
  final AppDatabase db;
  final Directory root;
  final Directory scratch;
  final HomeKeyStore keys;
  _Phone(this.db, this.root, this.scratch, this.keys);

  MoodFileVault vault({Uint8List Function(Uint8List, Uint8List)? sealer}) => MoodFileVault(
        keyStore: keys,
        root: () async => root,
        scratch: () async => scratch,
        sealer: sealer,
      );

  File file(String rel) => moreFileAt(root, rel);

  /// A Mood entry with a plain photo and a plain voice note, as written
  /// before V3.9e.
  Future<(Uint8List, Uint8List)> seedPlain() async {
    await db.into(db.localMoodEntries).insert(LocalMoodEntry(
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
    final photo = _photo(), voice = _voice();
    for (final (rel, bytes) in [('mood/m1/p.jpg', photo), ('mood/m1/v.m4a', voice)]) {
      await file(rel).parent.create(recursive: true);
      await file(rel).writeAsBytes(bytes);
    }
    await db.into(db.localMoodAttachments).insert(
        const LocalMoodAttachment(id: 'p', entryId: 'm1', kind: 'photo', localPath: 'mood/m1/p.jpg'));
    await db.into(db.localMoodAttachments).insert(
        const LocalMoodAttachment(id: 'v', entryId: 'm1', kind: 'voice', localPath: 'mood/m1/v.m4a'));
    return (photo, voice);
  }
}

Future<_Phone> _phone({bool withKey = true, HomeKeyStore? keys}) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  final root = await Directory.systemTemp.createTemp('cove_mood_files_');
  final scratch = await Directory.systemTemp.createTemp('cove_mood_scratch_');
  addTearDown(() async {
    for (final d in [root, scratch]) {
      if (await d.exists()) await d.delete(recursive: true);
    }
  });
  final store = keys ?? HomeKeyStore();
  if (withKey) await store.saveKey(_home, _bytes(28, 7, const [1, 2, 3, 4]));
  return _Phone(db, root, scratch, store);
}

/// path_provider pointed at one temp folder per root.
class _FakePaths extends PathProviderPlatform {
  final Directory base;
  _FakePaths(this.base);

  String _p(String name) {
    final d = Directory('${base.path}/$name')..createSync(recursive: true);
    return d.path;
  }

  @override
  Future<String?> getApplicationDocumentsPath() async => _p('documents');
  @override
  Future<String?> getApplicationSupportPath() async => _p('support');
  @override
  Future<String?> getApplicationCachePath() async => _p('cache');
  @override
  Future<String?> getTemporaryPath() async => _p('temp');
  @override
  Future<String?> getExternalStoragePath() async => _p('external');
  @override
  Future<List<String>?> getExternalCachePaths() async => [_p('external_cache')];
}

class _FixedHome extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('V3.9e Mood files sealed at rest', () {
    test('a photo seals on disk and reads back to the same bytes', () async {
      final p = await _phone();
      final photo = _photo();
      expect(await p.vault().write(homeId: _home, rel: 'mood/m1/a.enc', bytes: photo), isTrue);
      final onDisk = await p.file('mood/m1/a.enc').readAsBytes();
      expect(PaperCrypto.isSealed(onDisk), isTrue);
      expect(onDisk.length, photo.length + PaperCrypto.overhead);
      expect(_contains(onDisk, photo.sublist(0, 64)), isFalse);
      // Same key and format as paper files.
      final key = PaperCrypto.fileKey((await p.keys.getKey(_home))!);
      expect(PaperCrypto.open(key, onDisk), photo);
      expect(await p.vault().read(homeId: _home, rel: 'mood/m1/a.enc'), photo);
      expect(p.root.listSync(recursive: true).where((f) => f.path.endsWith('.part')), isEmpty);
    });

    test('with no key nothing is written', () async {
      final p = await _phone(withKey: false);
      expect(await p.vault().write(homeId: _home, rel: 'mood/m1/a.enc', bytes: _photo()), isFalse);
      expect(p.root.listSync(recursive: true).whereType<File>(), isEmpty);
    });

    test('a corrupt file reads as nothing and is never rewritten', () async {
      final p = await _phone();
      await p.vault().write(homeId: _home, rel: 'mood/m1/a.enc', bytes: _photo());
      final f = p.file('mood/m1/a.enc');
      final bad = await f.readAsBytes();
      bad[bad.length ~/ 2] ^= 0x01;
      await f.writeAsBytes(bad);
      expect(await p.vault().read(homeId: _home, rel: 'mood/m1/a.enc'), isNull);
      // Cut short below the header: also nothing.
      await f.writeAsBytes(bad.sublist(0, 10));
      expect(await p.vault().read(homeId: _home, rel: 'mood/m1/a.enc'), isNotNull,
          reason: 'too short to be sealed, so it is treated as an old plain file');
      await f.writeAsBytes(bad.sublist(0, PaperCrypto.overhead + 3));
      expect(await p.vault().read(homeId: _home, rel: 'mood/m1/a.enc'), isNull);
      expect(await p.vault().read(homeId: _home, rel: 'mood/m1/missing.enc'), isNull);
    });

    test('the migration seals each plain file once; a second run changes nothing', () async {
      final p = await _phone();
      final (photo, voice) = await p.seedPlain();
      final r1 = await p.vault().migrate(p.db);
      expect((r1.sealed, r1.alreadySealed, r1.failed), (2, 0, 0));
      final after1 = {
        for (final rel in ['mood/m1/p.jpg', 'mood/m1/v.m4a']) rel: await p.file(rel).readAsBytes(),
      };
      for (final b in after1.values) {
        expect(PaperCrypto.isSealed(b), isTrue);
      }
      expect(_contains(after1['mood/m1/p.jpg']!, photo.sublist(0, 64)), isFalse);

      final r2 = await p.vault().migrate(p.db);
      expect((r2.sealed, r2.alreadySealed, r2.failed), (0, 2, 0));
      for (final e in after1.entries) {
        expect(await p.file(e.key).readAsBytes(), e.value, reason: 'not sealed twice');
      }
      expect(await p.vault().read(homeId: _home, rel: 'mood/m1/p.jpg'), photo);
      expect(await p.vault().read(homeId: _home, rel: 'mood/m1/v.m4a'), voice);
      expect(p.root.listSync(recursive: true).where((f) => f.path.endsWith('.part')), isEmpty);
    });

    test('a failed check or a missing key leaves the plain file; a later run seals it', () async {
      final keys = HomeKeyStore();
      final p = await _phone(withKey: false, keys: keys);
      final (photo, voice) = await p.seedPlain();

      // No key yet: nothing changes.
      final r1 = await p.vault().migrate(p.db);
      expect((r1.sealed, r1.failed), (0, 2));
      expect(await p.file('mood/m1/p.jpg').readAsBytes(), photo);

      // A sealed copy that does not open back is never put in place.
      await keys.saveKey(_home, _bytes(28, 7, const [1, 2, 3, 4]));
      Uint8List broken(Uint8List key, Uint8List plain) {
        final s = PaperCrypto.seal(key, plain);
        return s..[s.length - 1] ^= 0x01;
      }

      final r2 = await p.vault(sealer: broken).migrate(p.db);
      expect((r2.sealed, r2.failed), (0, 2));
      expect(await p.file('mood/m1/p.jpg').readAsBytes(), photo);
      expect(await p.file('mood/m1/v.m4a').readAsBytes(), voice);
      expect(p.root.listSync(recursive: true).where((f) => f.path.endsWith('.part')), isEmpty);

      final r3 = await p.vault().migrate(p.db);
      expect((r3.sealed, r3.failed), (2, 0));
      expect(await p.vault().read(homeId: _home, rel: 'mood/m1/p.jpg'), photo);
    });

    test('after the migration the photo shows and the voice note plays; the decrypted '
        'copy goes when playback is cleared and at app start', () async {
      final p = await _phone();
      final (photo, voice) = await p.seedPlain();
      await p.vault().migrate(p.db);
      expect(await p.vault().read(homeId: _home, rel: 'mood/m1/p.jpg'), photo);
      final copy = await p.vault().playbackCopy(homeId: _home, rel: 'mood/m1/v.m4a');
      expect(copy, isNotNull);
      expect(copy!.path, startsWith('${p.scratch.path}/play/'));
      expect(await copy.readAsBytes(), voice);
      await p.vault().clearPlayback();
      expect(await copy.exists(), isFalse);

      // A copy left by a crash is removed at the next start.
      final left = await p.vault().playbackCopy(homeId: _home, rel: 'mood/m1/v.m4a');
      final rec = await p.vault().recorderFile('r1');
      await rec!.writeAsBytes(voice);
      await p.vault().clearScratch();
      expect(await left!.exists(), isFalse);
      expect(await rec.exists(), isFalse);
      // The sealed originals stay.
      expect(PaperCrypto.isSealed(await p.file('mood/m1/v.m4a').readAsBytes()), isTrue);
    });

    test('a recording is sealed and its raw file deleted', () async {
      final p = await _phone();
      final rec = await p.vault().recorderFile('r1');
      await rec!.writeAsBytes(_voice());
      expect(await p.vault().keepRecording(recorded: rec, homeId: _home, rel: 'mood/m1/r1.enc'), isTrue);
      expect(await rec.exists(), isFalse);
      expect(PaperCrypto.isSealed(await p.file('mood/m1/r1.enc').readAsBytes()), isTrue);
    });

    test('backup uploads only sealed copies; restore writes them back sealed', () async {
      final p = await _phone();
      final (photo, voice) = await p.seedPlain();
      // One sealed by the migration, one still plain (the copy is sealed for
      // the upload all the same).
      await p.vault().migrate(p.db);
      await p.file('mood/m1/p.jpg').writeAsBytes(photo);

      final files = BackupFiles(db: p.db, keyStore: p.keys, filesRoot: () async => p.root);
      final list = await files.index();
      expect(list, hasLength(2));
      expect(list.singleWhere((e) => e.path == 'mood/m1/v.m4a').form, BackupFileForm.raw);
      expect(list.singleWhere((e) => e.path == 'mood/m1/p.jpg').form, BackupFileForm.sealed);
      final remote = FakeBackupRemote();
      await files.upload(remote, list);
      expect(remote.fileCopies, hasLength(2));
      for (final c in remote.fileCopies.values) {
        expect(PaperCrypto.isSealed(c.$2), isTrue);
        expect(_contains(c.$2, photo.sublist(0, 64)), isFalse);
        expect(_contains(c.$2, voice.sublist(0, 64)), isFalse);
      }

      // A new phone with the same home key.
      final q = await _phone(keys: HomeKeyStore());
      await q.keys.saveKey(_home, (await p.keys.getKey(_home))!);
      final back = await BackupFiles(db: q.db, keyStore: q.keys, filesRoot: () async => q.root)
          .restore(remote, list);
      expect(back.missing, isEmpty);
      expect(back.restored, 2);
      for (final rel in ['mood/m1/p.jpg', 'mood/m1/v.m4a']) {
        expect(PaperCrypto.isSealed(await q.file(rel).readAsBytes()), isTrue, reason: rel);
      }
      expect(await q.vault().read(homeId: _home, rel: 'mood/m1/p.jpg'), photo);
      expect(await q.vault().read(homeId: _home, rel: 'mood/m1/v.m4a'), voice);
      // A second restore finds both already here.
      final again = await BackupFiles(db: q.db, keyStore: q.keys, filesRoot: () async => q.root)
          .restore(remote, list);
      expect(again.restored, 2);
    });
  });

  group('V3.9e Delete everything wipes every file', () {
    late Directory base;
    late PathProviderPlatform before;

    setUp(() async {
      base = await Directory.systemTemp.createTemp('cove_wipe_');
      before = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _FakePaths(base);
    });

    tearDown(() async {
      PathProviderPlatform.instance = before;
      if (await base.exists()) await base.delete(recursive: true);
    });

    test('every root the app writes to is listed and found', () async {
      final roots = await defaultAppFileRoots();
      expect(roots.keys.toSet(), AppFileRoot.values.toSet());
      for (final s in kAppFileStores) {
        expect(roots.containsKey(s.root), isTrue, reason: s.name);
      }
    });

    test('one file in each store, then Delete everything: every folder is empty, '
        'Home and goal photos gone', () async {
      final roots = await defaultAppFileRoots();
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final keys = HomeKeyStore();
      await keys.saveKey(_home, _bytes(28, 7, const [1, 2, 3, 4]));

      // 1. One file in every listed store.
      for (final s in kAppFileStores) {
        final dir = Directory('${roots[s.root]!.path}/${s.folder}');
        await dir.create(recursive: true);
        await File('${dir.path}/${s.folder.isEmpty ? 'cove_db.sqlite' : 'fixture.bin'}')
            .writeAsBytes(const [1]);
        if (s.folder.isEmpty) await File('${dir.path}/stray.bin').writeAsBytes(const [1]);
      }

      // 2. And through the app's own code, with its default folders.
      final papers = PaperFileStore(db: db, keyStore: keys);
      await db.into(db.localHomes).insert(LocalHomesCompanion.insert(
          id: _home, name: 'Our Cove', createdAt: DateTime.utc(2026, 1, 1), createdBy: _you));
      await papers.add(
          homeId: _home, paperId: 'p1', versionId: 'v1', position: 0,
          bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2D, 1, 2, 3]));
      final vault = MoodFileVault(keyStore: keys);
      await vault.write(homeId: _home, rel: 'mood/m1/a.enc', bytes: _photo());
      final played = await vault.playbackCopy(homeId: _home, rel: 'mood/m1/a.enc');
      final rec = await vault.recorderFile('r1');
      await rec!.writeAsBytes(_voice());

      final container = ProviderContainer(overrides: [
        activeHomeIdProvider.overrideWith(_FixedHome.new),
      ]);
      addTearDown(container.dispose);
      final homePhoto = await container
          .read(v3HomePhotoProvider.notifier)
          .savePhotoBytes(_photo(3)) as String;
      final goalPhoto = File('${roots[AppFileRoot.documents]!.path}/v3_goal_photos/g1.jpg');
      await goalPhoto.writeAsBytes(_photo(4));
      await SavingGoalPhotoStore.setPhotoPath(homeId: _home, goalId: 'g1', localPath: goalPhoto.path);
      // A goal photo the picker left in its cache.
      final goalCache = File('${roots[AppFileRoot.cache]!.path}/image_picker/g2.jpg');
      await goalCache.writeAsBytes(_photo(5));
      await SavingGoalPhotoStore.setPhotoPath(homeId: _home, goalId: 'g2', localPath: goalCache.path);

      for (final f in [File(homePhoto), goalPhoto, goalCache, played!, rec]) {
        expect(await f.exists(), isTrue, reason: f.path);
      }

      // 3. Delete everything.
      await wipeThisPhoneData(db, defaultMoreFilesRoot);

      for (final e in roots.entries) {
        final left = e.value
            .listSync(recursive: true)
            .whereType<File>()
            .map((f) => f.uri.pathSegments.last)
            .where((n) => !(e.key == AppFileRoot.documents && isDatabaseFile(n)))
            .toList();
        expect(left, isEmpty, reason: '${e.key.name} still has $left');
        expect(e.value.listSync().whereType<Directory>(), isEmpty, reason: e.key.name);
      }
      // Only the open, emptied database is left in documents.
      expect(roots[AppFileRoot.documents]!.listSync().map((f) => f.uri.pathSegments.last),
          ['cove_db.sqlite']);
      expect(await File(homePhoto).exists(), isFalse);
      expect(await goalPhoto.exists(), isFalse);
      expect(await goalCache.exists(), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().where((k) => kPhotoPrefPrefixes.any(k.startsWith)), isEmpty);
      expect(await SavingGoalPhotoStore.getAllPhotoPathsForHome(homeId: _home), isEmpty);
      expect(V3HomePhotoNotifier.cachedPhotos, isEmpty);
      expect(await db.select(db.localMoodAttachments).get(), isEmpty);
    });

    test('no code asks path_provider for a folder outside the list', () {
      final asks = RegExp(r'\bget[A-Za-z]*(Directory|Directories)\s*\(|Directory\.systemTemp|'
          r"package:path_provider/");
      final offenders = <String>[];
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart')) continue;
        if (f.path.endsWith('core/storage/app_file_stores.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final l = lines[i].trimLeft();
          if (l.startsWith('//')) continue;
          if (asks.hasMatch(l)) offenders.add('${f.path}:${i + 1}: $l');
        }
      }
      expect(offenders, isEmpty,
          reason: 'Add the folder to lib/core/storage/app_file_stores.dart so Delete '
              'everything wipes it.');
    });
  });
}
