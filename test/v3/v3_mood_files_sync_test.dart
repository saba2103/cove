// V3.18g: Mood photos and voice notes on shared days reach the other phone.
// Two phones (Saba and Ancy) over the in-memory fake storage; never the live
// project.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/files/file_sync_service.dart';
import 'package:cove/v3/more/files/file_sync_storage.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/mood_form.dart';
import 'package:cove/v3/more/mood/v3_mood_day_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

const String _home = '7c1d2e3f-0000-4a00-8b00-00000000aa01';
const String _you = 'user_saba';
const String _ancy = 'user_ancy';
const String _date = '2026-12-10';

Uint8List _bytes(int n, int seed) {
  final r = Random(seed);
  return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
}

class _Phone {
  _Phone(this.userId, this.db, this.root, this.scratch, this.keys, this.storage)
      : store = LocalStateStoreImpl(db) {
    transfers = FileTransfers(db, clock: () => now);
    vault = MoodFileVault(
      keyStore: keys,
      root: () async => root,
      scratch: () async => scratch,
    );
    uploads = MoodFileUploads(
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
      afterMoodSaved: uploads.entrySaved,
    );
    service = FileSyncService(
      db: db,
      storage: storage,
      writer: writer,
      filesRoot: () async => root,
      transfers: transfers,
      clock: () => now,
      placer: fileSyncPlacer(
        paper: (_, _, _) async => FilePlaced.notYet,
        mood: MoodFileDownloads(db: db, vault: vault).place,
      ),
    );
  }

  final String userId;
  final AppDatabase db;
  final Directory root;
  final Directory scratch;
  final HomeKeyStore keys;
  final FakeFileSyncStorage storage;
  final LocalStateStoreImpl store;
  final List<(String, Map<String, dynamic>)> sent = [];
  late final FileTransfers transfers;
  late final MoodFileVault vault;
  late final MoodFileUploads uploads;
  late final MoreWriter writer;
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

  Future<void> relayTo(
    _Phone to, {
    bool Function(String type, Map<String, dynamic> p)? where,
  }) async {
    for (var i = 0; i < sent.length; i++) {
      if (_relayed.contains(i)) continue;
      final e = sent[i];
      if (where != null && !where(e.$1, e.$2)) continue;
      _relayed.add(i);
      await to.store.applyEvent(
        eventId: '$userId-relay-$i',
        homeId: _home,
        eventType: e.$1,
        payload: e.$2,
        timestamp: now,
        authorId: userId,
      );
    }
  }

  Iterable<Map<String, dynamic>> ofKind(String kind) =>
      sent.where((e) => e.$1 == kind).map((e) => e.$2);

  /// Saves today's entry, shared or "Just me", as the Mood page does.
  Future<void> save({required bool shared}) => writer.saveMoodEntry(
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
  Future<String> attach(String kind, List<int> plain, {String? id}) async {
    final fileId = id ?? '${kind}_${_seq++}';
    final rel = 'mood/$entryId/$fileId.enc';
    expect(await vault.write(homeId: _home, rel: rel, bytes: plain), isTrue);
    await db.into(db.localMoodAttachments).insert(
          LocalMoodAttachment(
            id: fileId,
            entryId: entryId,
            kind: kind,
            localPath: rel,
          ),
        );
    await uploads.queueEntry(entryId);
    return fileId;
  }

  Future<List<LocalMoodAttachment>> attachmentsOf(String entryId) =>
      moodAttachmentsInOrder(db, entryId);

  Uint8List disk(LocalMoodAttachment a) =>
      File('${root.path}/${a.localPath}').readAsBytesSync();

  List<String> moodFilesOnDisk() {
    final dir = Directory('${root.path}/mood');
    if (!dir.existsSync()) return const [];
    return [
      for (final e in dir.listSync(recursive: true))
        if (e is File) e.path.substring(root.path.length + 1),
    ]..sort();
  }

  List<String> scratchFiles() => !scratch.existsSync()
      ? const []
      : [
          for (final e in scratch.listSync(recursive: true))
            if (e is File) e.path,
        ];

  Future<LocalFileTransfer?> row(String fileId) => transfers.get(fileId);
}

Future<_Phone> _phone(String userId, FakeFileSyncStorage storage) async {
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
  final root = await Directory.systemTemp.createTemp('cove_mood_sync_');
  final scratch = await Directory.systemTemp.createTemp('cove_mood_scr_');
  addTearDown(() async {
    for (final d in [root, scratch]) {
      if (await d.exists()) await d.delete(recursive: true);
    }
  });
  final keys = HomeKeyStore();
  await keys.saveKey(_home, Uint8List.fromList(List<int>.filled(32, 7)));
  return _Phone(userId, db, root, scratch, keys, storage);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late FakeFileSyncStorage storage;
  late _Phone saba;
  late _Phone ancy;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    storage = FakeFileSyncStorage();
    saba = await _phone(_you, storage);
    ancy = await _phone(_ancy, storage);
  });

  final photo = _bytes(3000, 1);
  final voice = _bytes(5000, 2);

  test('a shared entry with a photo and a voice note arrives on the other '
      'phone, sealed, and plays', () async {
    await saba.save(shared: true);
    final p = await saba.attach('photo', photo);
    final v = await saba.attach('voice', voice);
    expect((await saba.row(p))!.direction, FileTransferDirection.up);
    expect((await saba.row(v))!.state, FileTransferState.waiting);

    await saba.service.run();
    expect(storage.uploads, 2);
    final stored = saba.ofKind(MoreEventTypes.fileStored).toList();
    expect(stored, hasLength(2));
    for (final e in stored) {
      expect(e['owner'], 'mood');
      expect(e['parent_id'], saba.entryId);
      expect(e.keys, isNot(contains('path')));
    }
    expect(
      {for (final e in stored) e['kind']: e['position']},
      {'photo': 0, 'voice': 1},
    );

    await saba.relayTo(ancy);
    await ancy.service.run();

    final mine = await saba.attachmentsOf(saba.entryId);
    final theirs = await ancy.attachmentsOf(saba.entryId);
    expect(theirs.map((a) => a.id), mine.map((a) => a.id));
    expect(theirs.map((a) => a.kind), ['photo', 'voice']);
    for (var i = 0; i < mine.length; i++) {
      expect(theirs[i].localPath, 'mood/${saba.entryId}/${mine[i].id}.enc');
      // Sealed all the way: byte-identical to the sender's sealed file.
      expect(ancy.disk(theirs[i]), saba.disk(mine[i]));
      expect(PaperCrypto.isSealed(ancy.disk(theirs[i])), isTrue);
    }
    expect(
      await ancy.vault.read(homeId: _home, rel: theirs[0].localPath),
      photo,
    );

    // Plays through the same playback copy as a local one, then clears.
    final copy = await ancy.vault
        .playbackCopy(homeId: _home, rel: theirs[1].localPath);
    expect(copy!.readAsBytesSync(), voice);
    await ancy.vault.clearPlayback();
    expect(ancy.scratchFiles(), isEmpty);

    // `file_received` goes back and the sender learns it.
    expect(
      ancy.ofKind(MoreEventTypes.fileReceived).map((e) => e['file_id']),
      unorderedEquals([p, v]),
    );
    await ancy.relayTo(saba);
    expect((await saba.row(p))!.receivedAt, isNotNull);
    expect((await saba.row(v))!.receivedAt, isNotNull);
  });

  test('a "Just me" entry uploads nothing', () async {
    await saba.save(shared: false);
    await saba.attach('photo', photo);
    await saba.attach('voice', voice);
    await saba.service.run();
    expect(await saba.transfers.forParent(saba.entryId), isEmpty);
    expect(storage.uploads, 0);
    expect(storage.objects, isEmpty);
    expect(saba.sent, isEmpty);
  });

  test('sharing later uploads then; "Just me" again before it went takes it '
      'back', () async {
    await saba.save(shared: false);
    final p = await saba.attach('photo', photo);
    expect(await saba.transfers.forParent(saba.entryId), isEmpty);

    await saba.save(shared: true);
    expect((await saba.row(p))!.state, FileTransferState.waiting);

    await saba.save(shared: false);
    expect(await saba.transfers.forParent(saba.entryId), isEmpty);

    await saba.save(shared: true);
    await saba.service.run();
    expect(storage.objects.keys, ['$_home/$p']);
    expect(saba.ofKind(MoreEventTypes.fileStored), hasLength(1));
  });

  test('a photo over the sealed limit is refused and stays here', () async {
    await saba.save(shared: true);
    final big = _bytes(FileSyncService.maxSealedBytes, 9);
    final p = await saba.attach('photo', big);
    expect((await saba.row(p))!.state, FileTransferState.refused);
    await saba.service.run();
    expect(storage.uploads, 0);
    expect(await saba.attachmentsOf(saba.entryId), hasLength(1));
  });

  test('the existing-files pass runs once and skips "Just me"', () async {
    final prefs = await SharedPreferences.getInstance();
    // Before the update: a shared day and a "Just me" day, each with files,
    // and one file still plain (the V3.9e migration seals it first).
    Future<void> entry(String date, bool shared) =>
        saba.db.into(saba.db.localMoodEntries).insert(LocalMoodEntry(
              id: moodEntryId(_you, date),
              homeId: _home,
              memberId: _you,
              date: date,
              level: 3,
              fine: 50,
              feelingsJson: '[]',
              line: null,
              isShared: shared,
              createdAt: saba.now,
              updatedAt: saba.now,
            ));
    Future<void> file(String date, String id, String kind,
        {bool plain = false}) async {
      final rel = 'mood/${moodEntryId(_you, date)}/$id.enc';
      if (plain) {
        final f = File('${saba.root.path}/$rel')..createSync(recursive: true);
        f.writeAsBytesSync(photo);
      } else {
        await saba.vault.write(homeId: _home, rel: rel, bytes: voice);
      }
      await saba.db.into(saba.db.localMoodAttachments).insert(
            LocalMoodAttachment(
              id: id,
              entryId: moodEntryId(_you, date),
              kind: kind,
              localPath: rel,
            ),
          );
    }

    await entry('2026-11-01', true);
    await file('2026-11-01', 'old_photo', 'photo', plain: true);
    await file('2026-11-01', 'old_voice', 'voice');
    await entry('2026-11-02', false);
    await file('2026-11-02', 'private_photo', 'photo');
    // Ancy's shared day on Saba's phone: never Saba's to upload.
    await saba.db.into(saba.db.localMoodEntries).insert(LocalMoodEntry(
          id: moodEntryId(_ancy, '2026-11-01'),
          homeId: _home,
          memberId: _ancy,
          date: '2026-11-01',
          level: 3,
          fine: 50,
          feelingsJson: '[]',
          line: null,
          isShared: true,
          createdAt: saba.now,
          updatedAt: saba.now,
        ));
    await saba.db.into(saba.db.localMoodAttachments).insert(
          LocalMoodAttachment(
            id: 'ancy_photo',
            entryId: moodEntryId(_ancy, '2026-11-01'),
            kind: 'photo',
            localPath: 'mood/x/ancy_photo.enc',
          ),
        );

    expect(await saba.uploads.queueExistingOnce(prefs: prefs), isTrue);
    final rows = await saba.db.select(saba.db.localFileTransfers).get();
    expect(rows.map((r) => r.fileId), unorderedEquals(['old_photo', 'old_voice']));
    expect(prefs.getBool(MoodFileUploads.existingPassKey), isTrue);

    await saba.db.delete(saba.db.localFileTransfers).go();
    expect(await saba.uploads.queueExistingOnce(prefs: prefs), isFalse);
    expect(await saba.db.select(saba.db.localFileTransfers).get(), isEmpty);
  });

  test('a file that comes before its entry waits for it', () async {
    await saba.save(shared: true);
    final p = await saba.attach('photo', photo);
    await saba.service.run();
    await saba.relayTo(
      ancy,
      where: (t, _) => t == MoreEventTypes.fileStored,
    );
    await ancy.service.run();
    expect((await ancy.row(p))!.state, FileTransferState.waiting);
    expect(ancy.moodFilesOnDisk(), isEmpty);

    await saba.relayTo(ancy);
    await ancy.service.run();
    expect((await ancy.attachmentsOf(saba.entryId)).single.id, p);
  });

  test('withdrawing an entry mid-transfer drops it', () async {
    await saba.save(shared: true);
    final p = await saba.attach('photo', photo);
    await saba.service.run();
    await saba.relayTo(ancy);

    // The download is on the way when "Just me" arrives.
    storage.delay = const Duration(milliseconds: 60);
    final running = ancy.service.run();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await saba.save(shared: false);
    await saba.relayTo(ancy);
    await running;

    expect(await ancy.attachmentsOf(saba.entryId), isEmpty);
    expect(await ancy.row(p), isNull);
    expect(ancy.moodFilesOnDisk(), isEmpty);
    expect(ancy.ofKind(MoreEventTypes.fileReceived), isEmpty);
  });

  test('a withdrawn entry drops a file that had not started', () async {
    await saba.save(shared: true);
    final p = await saba.attach('voice', voice);
    await saba.service.run();
    await saba.relayTo(ancy);
    await saba.save(shared: false);
    await saba.relayTo(ancy);
    await ancy.service.run();
    expect(await ancy.row(p), isNull);
    expect(ancy.moodFilesOnDisk(), isEmpty);
    expect(storage.downloads, 0);
  });

  test('only the author uploads: a received file never goes back up',
      () async {
    await saba.save(shared: true);
    await saba.attach('photo', photo);
    await saba.service.run();
    await saba.relayTo(ancy);
    await ancy.service.run();
    expect(await ancy.uploads.queueEntry(saba.entryId), 0);
    expect(
      (await ancy.db.select(ancy.db.localFileTransfers).get())
          .where((r) => r.direction == FileTransferDirection.up),
      isEmpty,
    );
  });

  test('a newer photo takes the place of the one it replaced', () async {
    await saba.save(shared: true);
    await saba.attach('photo', photo, id: 'p1');
    await saba.service.run();
    await saba.relayTo(ancy);
    await ancy.service.run();
    await saba.attach('photo', _bytes(2000, 5), id: 'p2');
    await saba.service.run();
    await saba.relayTo(ancy);
    await ancy.service.run();
    final theirs = await ancy.attachmentsOf(saba.entryId);
    expect(theirs.map((a) => a.id), ['p2']);
    expect(ancy.moodFilesOnDisk(), ['mood/${saba.entryId}/p2.enc']);
  });

  group('her files in your view', () {
    const fxHome = V3MoreFixture.homeId;
    const fxYou = V3MoreFixture.youId;
    const fxAncy = V3MoreFixture.ancyId;

    testWidgets('read only, plays, and leaves nothing decrypted', (
      tester,
    ) async {
      late AppDatabase db;
      late Directory files;
      late Directory scratch;
      final keys = HomeKeyStore();
      final media = _Media();
      final ancyEntry = moodEntryId(fxAncy, '2026-10-21');
      await tester.runAsync(() async {
        db = AppDatabase(NativeDatabase.memory());
        await V3MoreFixture.today().insertInto(db);
        files = Directory.systemTemp.createTempSync('cove_mood_view_');
        scratch = Directory.systemTemp.createTempSync('cove_mood_view_s_');
        await keys.saveKey(
          fxHome,
          Uint8List.fromList(List<int>.generate(32, (i) => i)),
        );
        final vault = MoodFileVault(
          keyStore: keys,
          root: () async => files,
          scratch: () async => scratch,
        );
        // As placed by a download: sealed, with the app's own path rule.
        for (final (id, kind, bytes) in [
          ('ancy_photo', 'photo', photo),
          ('ancy_voice', 'voice', voice),
        ]) {
          final rel = 'mood/$ancyEntry/$id.enc';
          await vault.write(homeId: fxHome, rel: rel, bytes: bytes);
          await db.into(db.localMoodAttachments).insert(LocalMoodAttachment(
                id: id,
                entryId: ancyEntry,
                kind: kind,
                localPath: rel,
              ));
        }
      });
      addTearDown(() async {
        await tester.runAsync(() async {
          await db.close();
          for (final d in [files, scratch]) {
            if (d.existsSync()) d.deleteSync(recursive: true);
          }
        });
      });

      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 1400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            activeHomeIdProvider.overrideWith(_FixedHomeId.new),
            authProvider.overrideWith(_FixedAuth.new),
            v3HomeHeaderProvider.overrideWithValue(
              const V3HomeHeaderData(
                viewer: V3AvatarPerson(name: 'Saba'),
                partner: V3AvatarPerson(name: 'Ancy'),
                currentUserId: fxYou,
                partnerUserId: fxAncy,
              ),
            ),
            homeClockNowProvider.overrideWithValue(V3MoreFixture.now),
            v3MoreShowUnshippedProvider.overrideWithValue(true),
            v3MoodMediaProvider.overrideWithValue(media),
            v3MoodFilesRootProvider.overrideWithValue(() async => files),
            v3MoodScratchRootProvider.overrideWithValue(() async => scratch),
            homeKeyStoreProvider.overrideWithValue(keys),
            v3ViewProvider.overrideWith(() => V3ViewController(V3View.partner)),
          ],
          child: MaterialApp(
            theme: CoveTheme.lightTheme,
            home: const V3ToastHost(
              autoDismiss: false,
              child: V3MoodPage(hasBottomNav: false),
            ),
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pumpAndSettle();
        }
      }

      await settle();
      expect(find.byKey(V3MoodPage.partnerViewKey), findsOneWidget);
      // V3.19f: her day opens as a read-only sheet, files and all.
      await tester.tap(find.byKey(V3MoodPage.partnerRowKey));
      await settle();
      expect(find.byKey(V3MoodDayView.photoKey), findsOneWidget);
      expect(find.byKey(V3MoodDayView.voiceKey), findsOneWidget);
      // Read only: only the author removes or replaces it.
      expect(find.byKey(V3MoodForm.removePhotoKey), findsNothing);
      expect(find.byKey(V3MoodVoiceNote.deleteKey), findsNothing);
      expect(find.byKey(V3MoodDaySheet.editKey), findsNothing);

      await tester.ensureVisible(find.byKey(V3MoodVoiceNote.playKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3MoodVoiceNote.playKey));
      await tester.pumpAndSettle();
      for (var i = 0; i < 10 && media.played.isEmpty; i++) {
        await settle();
      }
      expect(media.played, hasLength(1));
      expect(media.played.single, startsWith(scratch.path));
      expect(media.playedBytes.single, voice);

      media.done.add(null);
      await settle();
      final left = await tester.runAsync(() async => [
            for (final e in scratch.listSync(recursive: true))
              if (e is File) e.path,
          ]);
      expect(left, isEmpty);
      // The received files on disk are still sealed.
      for (final e in Directory('${files.path}/mood').listSync(recursive: true)) {
        if (e is File) expect(PaperCrypto.isSealed(e.readAsBytesSync()), isTrue);
      }
      await tester.pumpWidget(const SizedBox());
      await settle();
    });
  });
}

class _FixedHomeId extends ActiveHomeNotifier {
  @override
  String? build() => V3MoreFixture.homeId;
}

class _FixedAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData<CoveUser?>(
        CoveUser(id: V3MoreFixture.youId, email: 'you@example.com'),
      );
}

class _Media implements V3MoodMedia {
  @override
  Future<Duration?> lengthOf(String path) async => const Duration(seconds: 3);

  final played = <String>[];
  final playedBytes = <List<int>>[];
  final done = StreamController<void>.broadcast();

  @override
  Future<List<int>?> photo({required bool camera}) async => null;

  @override
  Future<bool> startRecording(String path) async => false;

  @override
  Future<void> stopRecording() async {}

  @override
  Future<void> play(String path) async {
    played.add(path);
    playedBytes.add(File(path).readAsBytesSync());
  }

  @override
  Future<void> stopPlaying() async {}

  @override
  Stream<void> get playbackDone => done.stream;
}
