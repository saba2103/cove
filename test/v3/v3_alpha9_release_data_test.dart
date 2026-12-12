// V3.18k item 2: the 3.1.0-alpha.9 real-data check.
// The lived-in v22 phone (`phase17V22File`: Phase 16 and 17's realistic v2 and
// v3 data; no phone database was read), with every paper file and Mood
// attachment sealed on disk where its row says, copied twice: Saba's phone
// keeps only her own files, Ancy's phone only his, as two real phones would
// before Phase 18. Each copy is opened by this build with the real
// `AppDatabase` (v22 to v23, nothing lost), then:
// 1. Documents, a shared paper with files, a "Just you" paper, and Mood on a
//    shared day and a "Just me" day are drawn on both phones (the words on
//    screen are recorded);
// 2. the first-run pass queues the shared files; the screens again: only the
//    V3.18i lines are new;
// 3. both phones send everything through the fake bucket (the SQL rules) and
//    receive the other's: every shared file arrives byte-identical and still
//    sealed, nothing private moves, the bucket ends empty; the screens again:
//    each phone's own pages read exactly as before, and the partner's shared
//    paper and shared day now hold the files ("The file is on <name>'s
//    phone." goes, nothing else changes).
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/core/utils/uuid_generator.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/documents_providers.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/documents/paper_file_downloads.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_file_uploads.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/more/files/file_sync_service.dart';
import 'package:cove/v3/more/files/file_transfer_line.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/more_files.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_day_sheet.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../golden/golden_harness.dart';
import '../helpers/phase12_figures.dart';
import '../helpers/phase17_figures.dart';
import '../helpers/phase18_two_phones.dart';
import 'paper_sheet_harness.dart';

final DateTime _now = DateTime.utc(2026, 12, 10, 12);
// Tall enough that the paper sheet's details fit without scrolling.
const Size _size = Size(393, 1400);
final bool _shots = Platform.environment['COVE_SHOTS'] == '1';

// The same home key `phase12Container` gives the screens.
final Uint8List _homeKey = Uint8List.fromList(List<int>.generate(32, (i) => 90 + i));

// From the realistic data: Saba's shared and "Just you" papers, Ancy's shared
// paper, and the two December days with a file (3 Dec shared, 1 Dec "Just me").
const String _sabaShared = 'paper_2';
const String _sabaJustYou = 'paper_0';
const String _ancyShared = 'paper_1';
final DateTime _sharedDay = DateTime.utc(2026, 12, 3);
final DateTime _justMeDay = DateTime.utc(2026, 12, 1);

/// The V3.18i words: the only new text a screen may show. ("Try again"
/// alone is the paper viewer's own "Can't open this file" action, drawn
/// because the test bytes are not a real picture or PDF.)
const Set<String> _v318iLines = {
  'Sending',
  'On its way',
  "Couldn't send. Try again",
  'Stays on this phone',
};

typedef _Dump = Map<String, List<String>>;

_Dump _rawDump(String path) {
  final db = raw.sqlite3.open(path);
  try {
    final tables = [
      for (final r in db.select(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name",
      ))
        r['name'] as String,
    ];
    return {
      for (final t in tables)
        t: [for (final r in db.select('SELECT * FROM "$t" ORDER BY rowid')) jsonEncode(r.values)],
    };
  } finally {
    db.close();
  }
}

int _userVersion(String path) {
  final db = raw.sqlite3.open(path);
  try {
    return db.select('PRAGMA user_version').first.values.first as int;
  } finally {
    db.close();
  }
}

Map<String, String> _filesUnder(Directory root) => {
      if (root.existsSync())
        for (final f in root.listSync(recursive: true).whereType<File>())
          f.path.substring(root.path.length + 1): base64.encode(f.readAsBytesSync()),
    };

class _Lock implements DeviceLock {
  @override
  Future<bool> hasScreenLock() async => true;
  @override
  Future<bool> authenticate(String reason) async => true;
}

/// One phone: its database copy, its private folder and its file sync parts
/// (the app's own classes, wired as `file_sync_providers.dart` does).
class _Phone {
  _Phone(this.userId, this.path, this.root);
  final String userId;
  final String path;
  final Directory root;
  late AppDatabase db;
  late LocalStateStoreImpl store;
  late FileTransfers transfers;
  late MoreWriter writer;
  late PaperFileUploads paperUploads;
  late MoodFileUploads moodUploads;
  late FileSyncService service;
  late ProviderContainer c;
  final List<(String, String, Map<String, dynamic>)> sent = [];
  final Set<String> relayed = <String>{};
  var _seq = 0;

  Future<void> open(P18Bucket bucket) async {
    db = AppDatabase(NativeDatabase(File(path)));
    await db.customSelect('SELECT 1;').get();
    final keys = HomeKeyStore();
    await keys.saveKey(p12Home, _homeKey);
    store = LocalStateStoreImpl(db, moreFilesRoot: () async => root);
    transfers = FileTransfers(db, clock: () => _now);
    final files = PaperFileStore(db: db, keyStore: keys, root: () async => root);
    final vault = MoodFileVault(keyStore: keys, root: () async => root);
    writer = MoreWriter(db: db, dispatch: _dispatch, now: () => _now);
    paperUploads =
        PaperFileUploads(db: db, transfers: transfers, store: files, viewerId: () => userId);
    moodUploads = MoodFileUploads(
      db: db,
      transfers: transfers,
      root: () async => root,
      vault: vault,
      viewerId: () => userId,
    );
    service = FileSyncService(
      db: db,
      storage: P18Door(bucket, userId),
      writer: writer,
      filesRoot: () async => root,
      transfers: transfers,
      clock: () => _now,
      placer: fileSyncPlacer(
        paper: PaperFileDownloads(db: db, store: files).place,
        mood: MoodFileDownloads(db: db, vault: vault).place,
      ),
    );
    c = await phase12Container(
      db,
      _now,
      onAncyPhone: userId == p12Ancy,
      extra: [
        deviceLockProvider.overrideWithValue(_Lock()),
        paperLockIsWebProvider.overrideWithValue(false),
        v3PaperFilesRootProvider.overrideWithValue(() async => root),
        v3MoodFilesRootProvider.overrideWithValue(() async => root),
        v3FileTransfersShownProvider.overrideWithValue(true),
      ],
    );
  }

  Future<void> _dispatch({
    required String eventType,
    required Map<String, dynamic> payload,
    String? homeId,
  }) async {
    final id = '$userId-k-${_seq++}';
    sent.add((id, eventType, payload));
    await store.applyEvent(
      eventId: id,
      homeId: homeId ?? p12Home,
      eventType: eventType,
      payload: payload,
      timestamp: _now,
      authorId: userId,
    );
  }

  Future<void> relayTo(_Phone to) async {
    for (final e in sent.where((e) => !relayed.contains(e.$1)).toList()) {
      relayed.add(e.$1);
      await to.store.applyEvent(
        eventId: e.$1,
        homeId: p12Home,
        eventType: e.$2,
        payload: e.$3,
        timestamp: _now,
        authorId: userId,
      );
    }
  }

  Future<void> close() async {
    c.dispose();
    await db.close();
  }
}

/// Strips [phone]'s copy down to what that phone would hold before Phase 18:
/// the other person's paper files and versions and Mood attachments are not
/// on it (papers' files and Mood files never travelled).
void _onlyOwnFiles(String path, Directory root, String owner) {
  final db = raw.sqlite3.open(path);
  try {
    final rels = [
      for (final r in db.select(
        'SELECT f.local_path FROM local_paper_files f JOIN local_paper_versions v '
        'ON v.id = f.version_id JOIN local_papers p ON p.id = v.paper_id '
        'WHERE p.owner_member_id <> ?',
        [owner],
      ))
        r['local_path'] as String,
      for (final r in db.select(
        'SELECT a.local_path FROM local_mood_attachments a JOIN local_mood_entries e '
        'ON e.id = a.entry_id WHERE e.member_id <> ?',
        [owner],
      ))
        r['local_path'] as String,
    ];
    db.execute(
      'DELETE FROM local_paper_files WHERE version_id IN (SELECT v.id FROM '
      'local_paper_versions v JOIN local_papers p ON p.id = v.paper_id '
      'WHERE p.owner_member_id <> ?)',
      [owner],
    );
    db.execute(
      'DELETE FROM local_paper_versions WHERE paper_id IN (SELECT id FROM '
      'local_papers WHERE owner_member_id <> ?)',
      [owner],
    );
    db.execute(
      'DELETE FROM local_mood_attachments WHERE entry_id IN (SELECT id FROM '
      'local_mood_entries WHERE member_id <> ?)',
      [owner],
    );
    for (final rel in rels) {
      final f = moreFileAt(root, safeMoreRelativePath(rel)!);
      if (f.existsSync()) f.deleteSync();
    }
  } finally {
    db.close();
  }
}

Future<void> _wait(WidgetTester tester, {int tries = 30}) async {
  for (var i = 0; i < tries; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (!_shots) return;
  final ro = tester.binding.renderViews.first;
  final layer = ro.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & (ro.size * 2));
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('build/compare/V3.18k/real_data/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// Every piece of text on screen (icon glyphs left out), as a multiset.
List<String> _words(WidgetTester tester) {
  final out = <String>[];
  for (final r in tester.widgetList<RichText>(find.byType(RichText))) {
    final t = r.text.toPlainText().trim();
    if (t.isEmpty || t.runes.every((c) => c >= 0xE000 && c <= 0xF8FF)) continue;
    out.add(t);
  }
  return out..sort();
}

final GlobalKey<NavigatorState> _nav = GlobalKey<NavigatorState>();

Future<List<String>> _look(WidgetTester tester, _Phone p, String name, Widget page) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: p.c,
      child: MaterialApp(
        navigatorKey: _nav,
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        home: const V3ToastHost(autoDismiss: false, child: Scaffold(body: SizedBox.expand())),
      ),
    ),
  );
  _nav.currentState!
      .push(MaterialPageRoute<void>(builder: (_) => V3ToastHost(autoDismiss: false, child: page)));
  await _wait(tester);
  if (find.byKey(V3DocumentsLockGate.unlockKey).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(V3DocumentsLockGate.unlockKey));
    await _wait(tester);
  }
  final ex = tester.takeException();
  if (ex != null) { await _shot(tester, "ERR_$name"); debugPrint("EXC $name $ex"); }
  expect(ex, isNull, reason: name);
  final words = _words(tester);
  await _shot(tester, name);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 1));
  return words;
}

/// A day as `V3.19f` opens it: your day and, under it, your partner's.
Widget _moodDay(DateTime day) => Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            V3MoodDayView(day: DateTime(day.year, day.month, day.day)),
            V3MoodDayView(day: DateTime(day.year, day.month, day.day), mine: false),
          ],
        ),
      ),
    );

Map<String, Widget> _screens() => {
      'documents': const V3DocumentsPage(hasBottomNav: false),
      'saba_shared_paper': paperSheetPreview(_sabaShared),
      'saba_just_you_paper': paperSheetPreview(_sabaJustYou),
      'ancy_shared_paper': paperSheetPreview(_ancyShared),
      'mood_shared_day': _moodDay(_sharedDay),
      'mood_just_me_day': _moodDay(_justMeDay),
    };

Future<Map<String, List<String>>> _lookAll(WidgetTester tester, _Phone p, String stage) async {
  final out = <String, List<String>>{};
  await withClock(Clock.fixed(_now), () async {
    for (final e in _screens().entries) {
      out[e.key] = await _look(tester, p, '${p.userId}_${stage}_${e.key}', e.value);
    }
  });
  return out;
}

/// Words in [after] that are not in [before], and the other way round.
(List<String>, List<String>) _diff(List<String> before, List<String> after) {
  final added = [...after];
  final gone = <String>[];
  for (final w in before) {
    if (!added.remove(w)) gone.add(w);
  }
  return (added, gone);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('alpha.9 on two copies of the realistic v22 phone: nothing lost, '
      'every shared file arrives, the screens change only by V3.18i', (tester) async {
    tester.view
      ..physicalSize = _size * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);

    final bucket = P18Bucket();
    bucket.members[p12Home] = {p12Saba, p12Ancy};
    late _Phone saba;
    late _Phone ancy;
    late Directory dir;
    final dumpsBefore = <String, _Dump>{};
    final filesBefore = <String, Map<String, String>>{};

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('cove_v318k_');
      final v22 = await phase17V22File(dir, 'v22.sqlite');
      final r = Random(18);
      final fileKey = PaperCrypto.fileKey(_homeKey);
      final db = raw.sqlite3.open(v22.path);
      // The fixture's mood ids are `mood_<member>_<n>`; the app finds a day's
      // entry by `moodEntryId` (`mood_<member>_<date>`), as every real phone
      // writes it. Give the rows the app's ids so the Mood page finds their
      // photos and voice notes.
      for (final t in ['local_mood_attachments', 'local_good_things']) {
        db.execute('UPDATE $t SET entry_id = (SELECT \'mood_\' || e.member_id || \'_\' || e.date '
            'FROM local_mood_entries e WHERE e.id = $t.entry_id) '
            'WHERE entry_id IN (SELECT id FROM local_mood_entries)');
      }
      db.execute("UPDATE local_mood_entries SET id = 'mood_' || member_id || '_' || date");
      // The fixture's file ids (`pf_2_0`, `ph_user_saba_4`) are not what the
      // app writes: every paper file and attachment the app has ever made has
      // a `generateCoveUuid()` id, which the bucket's name rule needs.
      for (final t in ['local_paper_files', 'local_mood_attachments']) {
        for (final row in db.select('SELECT id FROM $t').toList()) {
          db.execute('UPDATE $t SET id = ? WHERE id = ?', [generateCoveUuid(), row['id']]);
        }
      }
      final rows = [
        for (final row in db.select('SELECT local_path, mime FROM local_paper_files'))
          (row['local_path'] as String, row['mime'] as String?),
        for (final row in db.select('SELECT local_path FROM local_mood_attachments'))
          (row['local_path'] as String, null),
      ];
      db.close();
      for (final who in [p12Saba, p12Ancy]) {
        final root = Directory('${dir.path}/$who/cove_private')..createSync(recursive: true);
        for (final (rel, mime) in rows) {
          final f = moreFileAt(root, safeMoreRelativePath(rel)!);
          f.parent.createSync(recursive: true);
          // A real JPEG head where the row says image, so the view can draw it.
          final head = mime == 'application/pdf' ? utf8.encode('%PDF-1.7\n') : <int>[0xFF, 0xD8, 0xFF];
          final seed = rel.hashCode;
          f.writeAsBytesSync(PaperCrypto.seal(fileKey, [
            ...head,
            ...List<int>.generate(2000 + Random(seed).nextInt(3000), (_) => r.nextInt(256)),
          ]));
        }
        final path = '${dir.path}/$who.sqlite';
        v22.copySync(path);
        _onlyOwnFiles(path, root, who);
        expect(_userVersion(path), 22);
        dumpsBefore[who] = _rawDump(path);
        filesBefore[who] = _filesUnder(root);
      }
      saba = _Phone(p12Saba, '${dir.path}/$p12Saba.sqlite', Directory('${dir.path}/$p12Saba/cove_private'));
      ancy = _Phone(p12Ancy, '${dir.path}/$p12Ancy.sqlite', Directory('${dir.path}/$p12Ancy/cove_private'));
      await saba.open(bucket);
      await ancy.open(bucket);
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        await saba.close();
        await ancy.close();
        await dir.delete(recursive: true);
      });
    });

    // Nothing lost: v23, every row of every table as it was, the new table
    // empty, every file where it was.
    await tester.runAsync(() async {
      for (final p in [saba, ancy]) {
        expect(_userVersion(p.path), 24);
        final after = _rawDump(p.path);
        expect(after.keys.toSet().difference(dumpsBefore[p.userId]!.keys.toSet()),
            {'local_file_transfers', 'local_unshared_entries'});
        expect(after['local_file_transfers'], isEmpty);
        for (final t in dumpsBefore[p.userId]!.keys) {
          expect(after[t], dumpsBefore[p.userId]![t], reason: '${p.userId} $t');
        }
        expect(_filesUnder(p.root), filesBefore[p.userId]);
      }
    });

    // 1. The screens as the update opens them.
    final first = {
      for (final p in [saba, ancy]) p.userId: await _lookAll(tester, p, '1_opened'),
    };
    for (final p in [saba, ancy]) {
      for (final e in first[p.userId]!.entries) {
        expect(e.value.toSet().intersection(_v318iLines), isEmpty,
            reason: '${p.userId} ${e.key}: no line before anything is queued');
      }
    }
    // Ancy's shared paper on Saba's phone: the file is on his phone.
    expect(first[p12Saba]!['ancy_shared_paper']!.join('|'), contains('Ancy’s phone'));

    // 2. The first-run pass.
    await tester.runAsync(() async {
      final prefs = await SharedPreferences.getInstance();
      for (final p in [saba, ancy]) {
        expect(await p.paperUploads.queueExistingOnce(prefs: prefs), isTrue);
        expect(await p.moodUploads.queueExistingOnce(prefs: prefs), isTrue);
        await prefs.clear();
        final rows = await p.db.select(p.db.localFileTransfers).get();
        expect(rows.where((r) => r.owner == FileTransferOwner.paper), hasLength(8));
        expect(rows.where((r) => r.owner == FileTransferOwner.mood), hasLength(14));
        expect(rows.map((r) => r.parentId), isNot(contains(_sabaJustYou)));
      }
    });
    final queued = {
      for (final p in [saba, ancy]) p.userId: await _lookAll(tester, p, '2_queued'),
    };
    for (final p in [saba, ancy]) {
      for (final k in first[p.userId]!.keys) {
        final (added, gone) = _diff(first[p.userId]![k]!, queued[p.userId]![k]!);
        expect(gone, isEmpty, reason: '${p.userId} $k');
        expect(added.toSet().difference(_v318iLines), isEmpty, reason: '${p.userId} $k: $added');
      }
    }
    expect(queued[p12Saba]!['saba_shared_paper'], contains('Sending'));
    expect(queued[p12Saba]!['mood_shared_day'], contains('Sending'));
    expect(queued[p12Saba]!['saba_just_you_paper'], first[p12Saba]!['saba_just_you_paper']);
    expect(queued[p12Saba]!['mood_just_me_day'], first[p12Saba]!['mood_just_me_day']);

    // 3. Send everything, receive it on the other copy, confirm.
    await tester.runAsync(() async {
      Future<void> round() async {
        await saba.service.run();
        await ancy.service.run();
        await saba.relayTo(ancy);
        await ancy.relayTo(saba);
      }

      for (var i = 0; i < 4; i++) {
        await round();
      }
      expect(bucket.stored, isEmpty, reason: 'every stored copy removed once received');
      expect(bucket.refused, isEmpty);
      for (final p in [saba, ancy]) {
        final rows = await p.db.select(p.db.localFileTransfers).get();
        expect(rows.where((r) => r.state != FileTransferState.done), isEmpty, reason: p.userId);
        expect(rows.where((r) => r.direction == FileTransferDirection.up && r.receivedAt == null),
            isEmpty);
      }
      // Every shared file of the other phone is here, byte-identical and
      // sealed; nothing private came; this phone's own files are untouched.
      for (final (me, other) in [(saba, ancy), (ancy, saba)]) {
        final mine = _filesUnder(me.root);
        for (final e in filesBefore[me.userId]!.entries) {
          expect(mine[e.key], e.value, reason: '${me.userId} own ${e.key}');
        }
        final theirShared = await other.db.customSelect(
          "SELECT f.id FROM local_paper_files f JOIN local_paper_versions v ON v.id = f.version_id "
          "JOIN local_papers p ON p.id = v.paper_id WHERE p.visibility = 'both' "
          'AND p.owner_member_id = ? UNION SELECT a.id FROM local_mood_attachments a '
          'JOIN local_mood_entries e ON e.id = a.entry_id WHERE e.is_shared = 1 AND e.member_id = ?',
          variables: [Variable.withString(other.userId), Variable.withString(other.userId)],
        ).get();
        expect(theirShared, hasLength(22));
        for (final row in theirShared) {
          final id = row.read<String>('id');
          final there = await other.transfers.get(id);
          expect(there!.receivedAt, isNotNull);
          final hereRel = await _relOf(me.db, id);
          final thereRel = await _relOf(other.db, id);
          expect(hereRel, isNotNull, reason: '${me.userId} has $id');
          final bytes = moreFileAt(me.root, safeMoreRelativePath(hereRel!)!).readAsBytesSync();
          expect(PaperCrypto.isSealed(bytes), isTrue);
          expect(bytes,
              moreFileAt(other.root, safeMoreRelativePath(thereRel!)!).readAsBytesSync());
        }
        // Nothing from a "Just you" paper or a "Just me" day.
        final privateHere = await me.db.customSelect(
          "SELECT COUNT(*) AS n FROM local_paper_files f JOIN local_paper_versions v ON v.id = f.version_id "
          "JOIN local_papers p ON p.id = v.paper_id WHERE p.visibility = 'justOwner' AND p.owner_member_id = ?",
          variables: [Variable.withString(other.userId)],
        ).getSingle();
        expect(privateHere.read<int>('n'), 0);
        final privateMood = await me.db.customSelect(
          'SELECT COUNT(*) AS n FROM local_mood_attachments a JOIN local_mood_entries e '
          'ON e.id = a.entry_id WHERE e.is_shared = 0 AND e.member_id = ?',
          variables: [Variable.withString(other.userId)],
        ).getSingle();
        expect(privateMood.read<int>('n'), 0);
      }
      // No other row changed but the files that arrived and the transfer
      // record (the details tables are as they were).
      for (final p in [saba, ancy]) {
        final after = _rawDump(p.path);
        for (final t in dumpsBefore[p.userId]!.keys) {
          if (const {
            'local_paper_files',
            'local_paper_versions',
            'local_mood_attachments',
            'local_outbox_events',
            'local_applied_events',
            'local_deleted_tombstones',
          }.contains(t)) {
            continue;
          }
          expect(after[t], dumpsBefore[p.userId]![t], reason: '${p.userId} $t');
        }
      }
    });

    final arrived = {
      for (final p in [saba, ancy]) p.userId: await _lookAll(tester, p, '3_arrived'),
    };
    final report = StringBuffer('V3.18k real-data screens (words added / gone vs. opened)\n');
    for (final p in [saba, ancy]) {
      for (final k in first[p.userId]!.keys) {
        final (added, gone) = _diff(first[p.userId]![k]!, arrived[p.userId]![k]!);
        report.writeln('${p.userId} $k: +$added -$gone');
        final partnerFiles = (p == saba && k == 'ancy_shared_paper') ||
            (p == ancy && k == 'saba_shared_paper') ||
            k == 'mood_shared_day';
        if (!partnerFiles) {
          expect(added, isEmpty, reason: '${p.userId} $k');
          expect(gone, isEmpty, reason: '${p.userId} $k');
        } else {
          // The file came: "The file is on <name>'s phone." may go; nothing
          // else on screen changes, and no transfer line stays.
          expect(added.toSet().intersection(_v318iLines), isEmpty, reason: '${p.userId} $k');
          for (final g in gone) {
            expect(g, contains('’s phone'), reason: '${p.userId} $k: $g');
          }
        }
      }
    }
    expect(arrived[p12Saba]!['ancy_shared_paper']!.join('|'), isNot(contains('Ancy’s phone')));
    File('build/reports/V3.18k_real_data.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(report.toString());
  });
}

Future<String?> _relOf(AppDatabase db, String id) async {
  final f = await (db.select(db.localPaperFiles)..where((t) => t.id.equals(id))).getSingleOrNull();
  if (f != null) return f.localPath;
  final a = await (db.select(db.localMoodAttachments)..where((t) => t.id.equals(id)))
      .getSingleOrNull();
  return a?.localPath;
}
