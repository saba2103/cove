// V3.18j: the two-phone file sync harness shared by
// `test/v3/v3_phase18_files_e2e_test.dart` and
// `test/performance/v3_phase18_perf_test.dart`: two databases, two viewer
// ids, two file roots, one in-memory bucket that applies the rules of
// `20261210000000_v3_file_sync.sql` (names `<home id>/<lowercase uuid>`, only
// members of that home, 11 MB, no overwrite, no update). Never the live
// project.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cove/core/utils/uuid_generator.dart';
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
import 'package:flutter_test/flutter_test.dart';

const String p18Home = '7c1d2e3f-0000-4a00-8b00-00000000aa01';
const String p18Saba = 'user_saba';
const String p18Ancy = 'user_ancy';
const String p18Folder = 'doc_folder:$p18Home:insurance';
const String p18Date = '2026-12-10';

/// The name rule of the SQL policies, copied from the migration.
final RegExp p18SqlName = RegExp(
  r'^[A-Za-z0-9_-]{1,128}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);
const int p18SqlSizeLimit = 11534336;

Uint8List p18Bytes(int n, int seed, List<int> head) {
  final r = Random(seed);
  return Uint8List.fromList([
    ...head,
    ...List<int>.generate(n - head.length, (_) => r.nextInt(256)),
  ]);
}

Uint8List p18Pdf(int n, int seed) => p18Bytes(n, seed, utf8.encode('%PDF-1.7\n'));
Uint8List p18Jpeg(int n, int seed) => p18Bytes(n, seed, const [0xFF, 0xD8, 0xFF, 0xE0]);
Uint8List p18M4a(int n, int seed) =>
    p18Bytes(n, seed, const [0, 0, 0, 0x20, 0x66, 0x74, 0x79, 0x70, 0x4D, 0x34, 0x41]);

bool p18Contains(List<int> hay, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= hay.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}

/// The bucket as the SQL rules see it, shared by both phones.
class P18Bucket {
  final FakeFileSyncStorage objects = FakeFileSyncStorage();
  final Map<String, Set<String>> members = {
    p18Home: {p18Saba, p18Ancy},
  };
  final Map<String, String> uploader = <String, String>{};
  final List<String> refused = <String>[];
  final List<String> removed = <String>[];
  int inFlight = 0;
  int maxInFlight = 0;

  /// Every call waits this long (the network).
  Duration delay = Duration.zero;

  Map<String, Uint8List> get stored => objects.objects;
}

/// One phone's signed-in client to [P18Bucket]. Refuses what the SQL rules
/// refuse; a remove of a name the rules hide removes nothing, as Storage.
class P18Door implements FileSyncStorage {
  P18Door(this.bucket, this.userId);
  final P18Bucket bucket;
  final String userId;
  bool offline = false;

  bool _allowed(String name) =>
      p18SqlName.hasMatch(name) &&
      (bucket.members[name.split('/').first]?.contains(userId) ?? false);

  Future<T> _call<T>(Future<T> Function() f) async {
    if (offline) throw const FileSyncStorageException(FileSyncError.offline);
    bucket.inFlight++;
    bucket.maxInFlight = max(bucket.maxInFlight, bucket.inFlight);
    try {
      if (bucket.delay > Duration.zero) {
        await Future<void>.delayed(bucket.delay);
      }
      return await f();
    } finally {
      bucket.inFlight--;
    }
  }

  @override
  bool get isSignedIn => bucket.objects.signedIn;

  @override
  Future<void> upload(String remoteName, Uint8List sealedBytes) => _call(() async {
        if (!_allowed(remoteName)) {
          bucket.refused.add(remoteName);
          throw const FileSyncStorageException(FileSyncError.noBucketOrRules);
        }
        if (sealedBytes.length > p18SqlSizeLimit) {
          throw const FileSyncStorageException(FileSyncError.tooBig);
        }
        final before = bucket.stored[remoteName];
        await bucket.objects.upload(remoteName, sealedBytes);
        // No update rule: what is stored never changes.
        if (before != null) expect(bucket.stored[remoteName], before);
        bucket.uploader[remoteName] ??= userId;
      });

  @override
  Future<Uint8List> download(String remoteName) => _call(() async {
        if (!_allowed(remoteName)) {
          bucket.refused.add(remoteName);
          throw const FileSyncStorageException(FileSyncError.noBucketOrRules);
        }
        return bucket.objects.download(remoteName);
      });

  @override
  Future<void> remove(List<String> remoteNames) => _call(() async {
        final ok = remoteNames.where(_allowed).toList();
        bucket.refused.addAll(remoteNames.where((n) => !_allowed(n)));
        await bucket.objects.remove(ok);
        bucket.removed.addAll(ok);
        ok.forEach(bucket.uploader.remove);
      });

  @override
  Future<bool> exists(String remoteName) =>
      _call(() async => _allowed(remoteName) && await bucket.objects.exists(remoteName));
}

/// A phone on the build before Phase 18: the three file kinds match no case.
class P18OldStore extends LocalStateStoreImpl {
  P18OldStore(super.db, {super.moreFilesRoot});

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

class P18Phone {
  P18Phone(this.userId, this.db, this.root, this.keys, this.door, {bool old = false})
      : store = old
            ? P18OldStore(db, moreFilesRoot: () async => root)
            : LocalStateStoreImpl(db, moreFilesRoot: () async => root) {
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
    paperUploads = PaperFileUploads(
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
      uploads: paperUploads,
    );
    service = FileSyncService(
      db: db,
      storage: door,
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
  final P18Door door;
  final LocalStateStoreImpl store;
  final List<(String, String, Map<String, dynamic>)> sent = [];
  late final FileTransfers transfers;
  late final PaperFileStore files;
  late final MoodFileVault vault;
  late final MoodFileUploads moodUploads;
  late final PaperFileUploads paperUploads;
  late final MoreWriter writer;
  late final PapersRepository repo;
  late final FileSyncService service;
  DateTime now = DateTime.utc(2026, 12, 10, 9);
  var _seq = 0;
  final Set<String> _relayed = <String>{};

  String get entryId => moodEntryId(userId, p18Date);

  Future<void> _dispatch({
    required String eventType,
    required Map<String, dynamic> payload,
    String? homeId,
  }) async {
    final id = '$userId-${_seq++}';
    sent.add((id, eventType, payload));
    await store.applyEvent(
      eventId: id,
      homeId: homeId ?? p18Home,
      eventType: eventType,
      payload: payload,
      timestamp: now,
      authorId: userId,
    );
  }

  /// Delivers the events [to] has not had yet. [reversed] delivers them in
  /// the wrong order; [twice] delivers each one again, under the same id and
  /// under a new one.
  Future<void> relayTo(P18Phone to, {bool reversed = false, bool twice = false}) async {
    final batch = [
      for (final e in sent)
        if (!_relayed.contains(e.$1)) e,
    ];
    final order = reversed ? batch.reversed.toList() : batch;
    for (final e in order) {
      _relayed.add(e.$1);
      for (final id in twice ? [e.$1, e.$1, '${e.$1}-again'] : [e.$1]) {
        await to.store.applyEvent(
          eventId: id,
          homeId: p18Home,
          eventType: e.$2,
          payload: e.$3,
          timestamp: now,
          authorId: userId,
        );
      }
    }
  }

  List<String> kinds() => [for (final e in sent) e.$2];

  Future<LocalPaper> addPaper({String visibility = 'both', List<PaperUpload>? uploads}) =>
      repo.addPaper(
        homeId: p18Home,
        folderId: p18Folder,
        name: 'Car insurance',
        ownerMemberId: userId,
        visibility: visibility,
        endsOn: '2027-06-01',
        uploads: uploads ?? [PaperUpload(p18Pdf(900, 1)), PaperUpload(p18Pdf(700, 2))],
      );

  Future<List<LocalPaperFile>> filesOf(String paperId) async {
    final rows = await db.customSelect(
      'SELECT f.* FROM local_paper_files f JOIN local_paper_versions v '
      'ON v.id = f.version_id WHERE v.paper_id = ? ORDER BY v.added_at, f.position',
      variables: [Variable.withString(paperId)],
      readsFrom: {db.localPaperFiles, db.localPaperVersions},
    ).get();
    return [for (final r in rows) db.localPaperFiles.map(r.data)];
  }

  Future<List<LocalPaperVersion>> versionsOf(String paperId) =>
      (db.select(db.localPaperVersions)..where((t) => t.paperId.equals(paperId))).get();

  Future<List<LocalMoodAttachment>> attachments() =>
      db.select(db.localMoodAttachments).get();

  List<String> onDisk(String folder) {
    final dir = Directory('${root.path}/$folder');
    if (!dir.existsSync()) return const [];
    return [
      for (final e in dir.listSync(recursive: true))
        if (e is File) e.path.substring(root.path.length + 1),
    ]..sort();
  }

  Uint8List bytesAt(String rel) => File('${root.path}/$rel').readAsBytesSync();

  Future<List<LocalFileTransfer>> rows() => db.select(db.localFileTransfers).get();

  Future<void> saveMood({required bool shared}) => writer.saveMoodEntry(
        LocalMoodEntry(
          id: entryId,
          homeId: p18Home,
          memberId: userId,
          date: p18Date,
          level: 4,
          fine: 70,
          feelingsJson: '["Calm"]',
          line: null,
          isShared: shared,
          createdAt: now,
          updatedAt: now,
        ),
      );

  /// Adds a sealed attachment as the Mood page does: a new uuid, write, row,
  /// queue.
  Future<String> attach(String kind, Uint8List plain) async {
    final id = generateCoveUuid();
    final rel = 'mood/$entryId/$id.enc';
    expect(await vault.write(homeId: p18Home, rel: rel, bytes: plain), isTrue);
    await db.into(db.localMoodAttachments).insert(
          LocalMoodAttachment(id: id, entryId: entryId, kind: kind, localPath: rel),
        );
    await moodUploads.queueEntry(entryId);
    return id;
  }
}

Future<P18Phone> p18Phone(
  String userId,
  P18Bucket bucket, {
  bool old = false,
  NativeDatabase? executor,
  Directory? root,
  Uint8List? key,
}) async {
  final db = AppDatabase(executor ?? NativeDatabase.memory());
  addTearDown(db.close);
  final home = await (db.select(db.localHomes)..where((t) => t.id.equals(p18Home)))
      .getSingleOrNull();
  if (home == null) {
    await db.into(db.localHomes).insert(
          LocalHomesCompanion.insert(
            id: p18Home,
            name: 'Our Cove',
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: p18Saba,
          ),
        );
    await db.ensureDefaultDocFolders(p18Home);
  }
  final dir = root ?? await Directory.systemTemp.createTemp('cove_v318j_');
  if (root == null) {
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
  }
  final keys = HomeKeyStore();
  await keys.saveKey(p18Home, key ?? Uint8List.fromList(List<int>.filled(32, 7)));
  return P18Phone(userId, db, dir, keys, P18Door(bucket, userId), old: old);
}

/// Item 1's closing check: every object still in the bucket is one that a
/// phone of this home still wants, that is a file its uploader still shares
/// and the partner has not confirmed yet.
Future<void> p18ExpectNothingUnwanted(P18Bucket bucket, List<P18Phone> phones) async {
  for (final name in bucket.stored.keys) {
    expect(p18SqlName.hasMatch(name), isTrue, reason: name);
    final by = phones.firstWhere((p) => p.userId == bucket.uploader[name]);
    final fileId = name.split('/').last;
    final row = await by.transfers.get(fileId);
    expect(row, isNotNull, reason: 'no phone wants $name');
    expect(row!.direction, FileTransferDirection.up, reason: name);
    expect(row.storedAt, isNotNull, reason: name);
    expect(row.receivedAt, isNull, reason: '$name was received');
    final paper = await (by.db.select(by.db.localPapers)
          ..where((t) => t.id.equals(row.parentId)))
        .getSingleOrNull();
    final entry = await (by.db.select(by.db.localMoodEntries)
          ..where((t) => t.id.equals(row.parentId)))
        .getSingleOrNull();
    final shared = (paper != null && paper.visibility == 'both' && paper.deletedAt == null) ||
        (entry != null && entry.isShared);
    expect(shared, isTrue, reason: '$name belongs to something private or gone');
  }
  expect(bucket.refused, isEmpty, reason: 'a call broke the SQL rules');
}

/// Stores the bytes, then never answers (the app was killed mid-call).
class P18HangAfterStore implements FileSyncStorage {
  P18HangAfterStore(this.inner, this.hang);
  final P18Door inner;
  final Completer<void> hang;
  final Completer<void> stored = Completer<void>();

  @override
  bool get isSignedIn => inner.isSignedIn;

  @override
  Future<void> upload(String remoteName, Uint8List sealedBytes) async {
    await inner.upload(remoteName, sealedBytes);
    if (!stored.isCompleted) stored.complete();
    await hang.future;
  }

  @override
  Future<Uint8List> download(String remoteName) => inner.download(remoteName);

  @override
  Future<void> remove(List<String> remoteNames) => inner.remove(remoteNames);

  @override
  Future<bool> exists(String remoteName) => inner.exists(remoteName);
}
