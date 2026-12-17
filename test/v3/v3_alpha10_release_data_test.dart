// V3.19k item 2: the 3.1.0-alpha.10 real-data check. No phone database was
// read: the realistic v23 phone is V3.19j's (`phase17V22File`, Phase 16 and
// 17's lived-in v2 and v3 data, opened once by v23, plus the alpha.9 rows:
// a paper that ran out, one due soon, a deleted one, Ancy's card, a stopped
// account), with every paper file and Mood attachment sealed on disk where
// its row says and the Phase 18 first-run pass run on Saba's phone. As in
// V3.18k, the Mood rows carry the ids the app writes (`mood_<member>_<date>`)
// and files carry `generateCoveUuid()` ids, as on every real phone; paper
// pages and Mood photos are real PNGs so the viewer draws them.
//
// A copy is opened by this build:
// 1. `user_version` stays 24 (V3.20g's step ran when the fixture was made), `schemaVersion` is 24 (no migration); every row
//    of every table and every file is the same after opening and after
//    looking at every screen below (looking writes nothing).
// 2. Documents (the closed stack, then each folder opened and closed in
//    place), a paper with several files (the sheet and the viewer, page 1 and
//    2 of 2), Accounts & cards in Together, Saba and Ancy, Mood (insights, an
//    old Just me day, an old shared day), To-do and its Archived lists.
// 3. A new Mood day added today: shared by default (decision 48). The only
//    rows it writes are listed; the old days keep their setting.
// 4. A fresh database: every empty page and More's day one.
// The words on each screen go to build/reports/V3.19k_real_data.txt; with
// COVE_SHOTS=1 a PNG of each, 393 wide, goes to build/compare/V3.19k/real_data/.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/core/utils/uuid_generator.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/documents/documents_providers.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_file_uploads.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/paper_share.dart';
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_documents_stack.dart';
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/more_files.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:cove/v3/more/mood/mood_form.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_add_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_day_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_widgets.dart';
import 'package:cove/v3/more/v3_more_page.dart';
import 'package:cove/v3/more/v3_todo_archived_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/more/v3_todo_sheets.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' hide Column, isNotNull, isNull;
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
import 'paper_sheet_harness.dart';
import 'paper_viewer_fakes.dart';
import 'v3_photo_viewer_test.dart' show v3TestPng;

// Thursday 10 Dec 2026, evening: Mood's "today" has no entry yet.
final DateTime _now = DateTime(2026, 12, 10, 20, 30);
const Size _size = Size(393, 1400);
final bool _shots = Platform.environment['COVE_SHOTS'] == '1';

// The key `phase12Container` gives the screens.
final Uint8List _homeKey = Uint8List.fromList(List<int>.generate(32, (i) => 90 + i));

// From the realistic data: Saba's shared paper with two files, and two old
// days (3 Dec shared for both, 1 Dec Just me for both).
const String _paper = 'paper_2';
const String _version = 'ver_2';
final DateTime _sharedDay = DateTime(2026, 12, 3);
final DateTime _justMeDay = DateTime(2026, 12, 1);

final StringBuffer _report = StringBuffer();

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

String _schemaSql(String path) {
  final db = raw.sqlite3.open(path);
  try {
    return db
        .select('SELECT type, name, sql FROM sqlite_master ORDER BY type, name')
        .map((r) => jsonEncode(r.values))
        .join('\n');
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

/// Per table: rows added and rows gone between [a] and [b].
Map<String, (List<String>, List<String>)> _changes(_Dump a, _Dump b) {
  final out = <String, (List<String>, List<String>)>{};
  for (final t in {...a.keys, ...b.keys}) {
    final before = a[t] ?? const <String>[];
    final after = b[t] ?? const <String>[];
    final added = [...after];
    final gone = <String>[];
    for (final r in before) {
      if (!added.remove(r)) gone.add(r);
    }
    if (added.isNotEmpty || gone.isNotEmpty) out[t] = (added, gone);
  }
  return out;
}

int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

/// V3.19j's alpha.9 rows (copied, as that test keeps them private).
void _seedAlpha9Extras(String path) {
  final db = raw.sqlite3.open(path);
  final t = _sec(DateTime.utc(2026, 11, 1, 9));
  try {
    void paper(String id, String folder, String name, String owner, String vis, String? ends,
        {int? deleted}) {
      db.execute(
        'INSERT INTO local_papers (id, home_id, folder_id, name, owner_member_id, '
        'visibility, ends_on, kind, created_at, updated_at, deleted_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [id, p12Home, folder, name, owner, vis, ends, 'renews', t, t, deleted],
      );
    }

    paper('paper_ran_out', 'fold_1', 'Car insurance', p12Ancy, 'both', '2026-11-20');
    paper('paper_soon', 'fold_0', 'Health insurance', p12Saba, 'both', '2026-12-22');
    paper('paper_gone', 'fold_2', 'Old lease', p12Saba, 'both', '2026-12-15', deleted: t);
    db.execute(
      'INSERT INTO local_accounts (id, home_id, kind, nickname, last4, owner_user_id, '
      'statement_day, due_day, created_at, created_by, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      ['acc_ancy_card', p12Home, 'card', 'Amazon Pay', '7781', p12Ancy, 12, 2, t, p12Ancy, t],
    );
    db.execute(
      'INSERT INTO local_accounts (id, home_id, kind, nickname, last4, owner_user_id, '
      'created_at, created_by, updated_at, closed_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      ['acc_stopped', p12Home, 'bank', 'Old salary', '0042', p12Saba, t, p12Saba, t, t],
    );
  } finally {
    db.close();
  }
}

/// The app's ids, as V3.18k gives them (see the header).
void _appIds(String path) {
  final db = raw.sqlite3.open(path);
  try {
    for (final t in ['local_mood_attachments', 'local_good_things']) {
      db.execute("UPDATE $t SET entry_id = (SELECT 'mood_' || e.member_id || '_' || e.date "
          'FROM local_mood_entries e WHERE e.id = $t.entry_id) '
          'WHERE entry_id IN (SELECT id FROM local_mood_entries)');
    }
    db.execute("UPDATE local_mood_entries SET id = 'mood_' || member_id || '_' || date");
    for (final t in ['local_paper_files', 'local_mood_attachments']) {
      for (final row in db.select('SELECT id FROM $t').toList()) {
        db.execute('UPDATE $t SET id = ? WHERE id = ?', [generateCoveUuid(), row['id']]);
      }
    }
  } finally {
    db.close();
  }
}

class _Lock implements DeviceLock {
  @override
  Future<bool> hasScreenLock() async => true;
  @override
  Future<bool> authenticate(String reason) async => true;
}

class _Sink implements LocalNotificationSink {
  @override
  Future<void> show(RenderedNotification notification) async {}
  @override
  Future<void> schedule(RenderedNotification notification, {required DateTime scheduledAt}) async {}
  @override
  Future<void> cancel({required int id, String? tag}) async {}
  @override
  Future<void> cancelAll() async {}
}

class _NoMedia implements V3MoodMedia {
  @override
  Future<List<int>?> photo({required bool camera}) async => null;
  @override
  Future<bool> startRecording(String path) async => false;
  @override
  Future<void> stopRecording() async {}
  @override
  Future<void> play(String path) async {}
  @override
  Future<void> stopPlaying() async {}
  @override
  Future<Duration?> lengthOf(String path) async => null;
  @override
  Stream<void> get playbackDone => const Stream.empty();
}

Future<ProviderContainer> _container(AppDatabase db, Directory root, Directory scratch,
        {DateTime? now}) =>
    phase12Container(db, now ?? _now, extra: [
      deviceLockProvider.overrideWithValue(_Lock()),
      paperLockIsWebProvider.overrideWithValue(false),
      v3PaperFilesRootProvider.overrideWithValue(() async => root),
      v3MoodFilesRootProvider.overrideWithValue(() async => root),
      v3MoodScratchRootProvider.overrideWithValue(() async => scratch),
      v3MoodMediaProvider.overrideWithValue(_NoMedia()),
      v3MoreShowUnshippedProvider.overrideWithValue(true),
      v3PaperPdfPagesProvider.overrideWithValue(FakePaperPdfPages(() => 1)),
      v3PaperShareProvider.overrideWithValue(FakePaperShare()),
      v3PaperPdfRendererProvider.overrideWithValue(null),
      notificationServiceProvider
          .overrideWithValue(NotificationService(appDatabase: db, notificationSink: _Sink())),
    ]);

Future<void> _wait(WidgetTester tester, {int tries = 25}) async {
  for (var i = 0; i < tries; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump(const Duration(milliseconds: 50));
  // The folder strips hit-test through their stack, not their name.
  await tester.tap(f, warnIfMissed: false);
  await _wait(tester);
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (!_shots) return;
  final ro = tester.binding.renderViews.first;
  final layer = ro.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & (ro.size * 2));
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('build/compare/V3.19k/real_data/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// Every piece of text on screen (icon glyphs left out), in tree order.
List<String> _words(WidgetTester tester) {
  final out = <String>[];
  for (final r in tester.widgetList<RichText>(find.byType(RichText))) {
    final t = r.text.toPlainText().trim();
    if (t.isEmpty || t.runes.every((c) => c >= 0xE000 && c <= 0xF8FF)) continue;
    out.add(t.replaceAll('\n', ' '));
  }
  return out;
}

/// Records the screen: its words in the report, a PNG when asked. Returns the
/// words joined, for checks.
Future<String> _record(WidgetTester tester, String name) async {
  final ex = tester.takeException();
  expect(ex, isNull, reason: name);
  final words = _words(tester);
  _report
    ..writeln('== $name ==')
    ..writeln(words.join(' | '))
    ..writeln();
  await _shot(tester, name);
  return words.join(' | ');
}

void _view(WidgetTester tester) {
  tester.view
    ..physicalSize = _size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

Future<void> _open(WidgetTester tester, ProviderContainer c, Widget page) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 1));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: V3ToastHost(autoDismiss: false, child: page),
      ),
    ),
  );
  await _wait(tester);
  if (find.byKey(V3DocumentsLockGate.unlockKey).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(V3DocumentsLockGate.unlockKey));
    await _wait(tester);
  }
}

/// A day as V3.19f opens it: your day and, under it, your partner's.
Widget _moodDay(DateTime day) => Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            V3MoodDayView(day: day),
            V3MoodDayView(day: day, mine: false),
          ],
        ),
      ),
    );

Future<Map<String, bool>> _sharedFlags(AppDatabase db, List<String> ids) async {
  final rows = await (db.select(db.localMoodEntries)..where((t) => t.id.isIn(ids))).get();
  return {for (final r in rows) r.id: r.isShared};
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
  });

  tearDownAll(() {
    File('build/reports/V3.19k_real_data.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('V3.19k real-data check: the words on each screen\n'
          '(realistic v23 phone opened by this build at $_now, Saba\'s phone; '
          'then a fresh database)\n\n$_report');
  });

  testWidgets('alpha.10 on a copy of the realistic v23 phone: no migration, '
      'nothing lost, every Phase 19 screen draws the old data', (tester) async {
    _view(tester);
    await loadV3GoldenAssets(tester);

    late Directory dir;
    late Directory root;
    late Directory scratch;
    late String copy;
    late _Dump dumpBefore;
    late String schemaBefore;
    late Map<String, String> filesBefore;
    late AppDatabase db;
    late ProviderContainer c;

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('cove_v319k_');
      root = Directory('${dir.path}/cove_private')..createSync();
      scratch = Directory('${dir.path}/scratch')..createSync();
      final v22 = await phase17V22File(dir, 'v22.sqlite');
      // Opened once by the alpha.9 schema (v23), as on a 3.1-alpha.9 phone.
      final first = AppDatabase(NativeDatabase(v22));
      await first.customSelect('SELECT 1;').get();
      await first.close();
      expect(_userVersion(v22.path), 25);
      _seedAlpha9Extras(v22.path);
      _appIds(v22.path);

      // Every file the rows name, sealed on disk.
      final fileKey = PaperCrypto.fileKey(_homeKey);
      final rdb = raw.sqlite3.open(v22.path);
      final rows = [
        for (final r in rdb.select('SELECT local_path, position FROM local_paper_files'))
          (r['local_path'] as String, 'photo', r['position'] as int),
        for (final r in rdb.select('SELECT local_path, kind FROM local_mood_attachments'))
          (r['local_path'] as String, r['kind'] as String, 0),
      ];
      rdb.close();
      final rnd = Random(19);
      for (final (rel, kind, pos) in rows) {
        final f = moreFileAt(root, safeMoreRelativePath(rel)!);
        f.parent.createSync(recursive: true);
        final plain = kind == 'voice'
            ? List<int>.generate(3000, (_) => rnd.nextInt(256))
            : v3TestPng(400, 300, shade: 60 + pos * 40);
        f.writeAsBytesSync(PaperCrypto.seal(fileKey, plain));
      }

      // The Phase 18 first-run pass on Saba's phone.
      final keys = HomeKeyStore();
      await keys.saveKey(p12Home, _homeKey);
      final pass = AppDatabase(NativeDatabase(v22));
      final transfers = FileTransfers(pass);
      final prefs = await SharedPreferences.getInstance();
      await PaperFileUploads(
        db: pass,
        transfers: transfers,
        store: PaperFileStore(db: pass, keyStore: keys, root: () async => root),
        viewerId: () => p12Saba,
      ).queueExistingOnce(prefs: prefs);
      await MoodFileUploads(
        db: pass,
        transfers: transfers,
        root: () async => root,
        viewerId: () => p12Saba,
        vault: MoodFileVault(keyStore: keys, root: () async => root),
      ).queueExistingOnce(prefs: prefs);
      await pass.close();

      // The copy this build opens.
      copy = '${dir.path}/v23.sqlite';
      v22.copySync(copy);
      expect(_userVersion(copy), 25);
      dumpBefore = _rawDump(copy);
      schemaBefore = _schemaSql(copy);
      filesBefore = _filesUnder(root);

      db = AppDatabase(NativeDatabase(File(copy)));
      await db.customSelect('SELECT 1;').get();
      c = await _container(db, root, scratch);
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        c.dispose();
        await db.close();
        await dir.delete(recursive: true);
      });
    });

    // The fixture, as a v23 phone holds it.
    expect(dumpBefore['local_papers'], hasLength(15));
    expect(dumpBefore['local_doc_folders'], hasLength(8));
    expect(dumpBefore['local_paper_versions'], hasLength(12));
    expect(dumpBefore['local_paper_files'], hasLength(24));
    expect(dumpBefore['local_mood_entries'], hasLength(90));
    expect(dumpBefore['local_mood_attachments'], hasLength(56));
    expect(dumpBefore['local_lists'], hasLength(5));
    expect(dumpBefore['local_list_items'], hasLength(180));
    expect(dumpBefore['local_accounts'], hasLength(5));
    expect(dumpBefore['local_file_transfers'], hasLength(22));
    expect(filesBefore, hasLength(80));
    _report.writeln('Fixture: ${{
      for (final e in dumpBefore.entries)
        if (e.value.isNotEmpty) e.key: e.value.length,
    }}; ${filesBefore.length} sealed files on disk.\n');

    // 1. Opened: no migration, nothing changed.
    expect(db.schemaVersion, 25, reason: 'Phase 19 adds no migration');
    await tester.runAsync(() async {
      expect(_userVersion(copy), 25);
      expect(_schemaSql(copy), schemaBefore);
      expect(_changes(dumpBefore, _rawDump(copy)), isEmpty);
      expect(_filesUnder(root), filesBefore);
    });

    final sharedId = moodEntryId(p12Saba, '2026-12-03');
    final justMeId = moodEntryId(p12Saba, '2026-12-01');
    final ancyShared = moodEntryId(p12Ancy, '2026-12-03');
    final ancyJustMe = moodEntryId(p12Ancy, '2026-12-01');
    final oldFlags = (await tester.runAsync(
      () => _sharedFlags(db, [sharedId, justMeId, ancyShared, ancyJustMe]),
    ))!;
    expect(oldFlags, {sharedId: true, justMeId: false, ancyShared: true, ancyJustMe: false});

    await withClock(Clock.fixed(_now), () async {
      // 2a. Documents: the closed stack, then every folder in place.
      await _open(tester, c, const V3DocumentsPage(hasBottomNav: false));
      expect(find.byKey(V3DocStack.stackKey), findsOneWidget);
      final closed = await _record(tester, 'documents_closed');
      expect(RegExp(r'\d+ documents · \d+ due').hasMatch(closed), isTrue, reason: closed);
      final folders = (await tester.runAsync(() => db.getDocFolders(p12Home)))!;
      expect(folders, hasLength(8));
      for (final f in folders) {
        expect(find.byKey(V3DocStack.folderKey(f.id)), findsOneWidget, reason: f.name);
      }
      for (final f in folders) {
        await _tap(tester, find.byKey(V3DocStack.nameKey(f.id)));
        expect(find.byKey(V3DocStack.addPaperKey), findsOneWidget, reason: '${f.name} open');
        for (final o in folders.where((o) => o.id != f.id)) {
          expect(find.byKey(V3DocStack.folderKey(o.id)), findsNothing, reason: o.name);
        }
        await _record(tester, 'documents_open_${f.name.toLowerCase()}');
        await _tap(tester, find.byKey(V3DocumentsPage.backKey));
        expect(find.byKey(V3DocStack.addPaperKey), findsNothing, reason: '${f.name} closed');
        for (final o in folders) {
          expect(find.byKey(V3DocStack.folderKey(o.id)), findsOneWidget, reason: o.name);
        }
        expect(find.byType(V3DocumentsPage), findsOneWidget);
      }

      // 2b. A paper with several files: its sheet, then the viewer.
      await _open(tester, c, paperSheetPreview(_paper));
      final sheet = await _record(tester, 'paper_2_sheet');
      expect(sheet, contains('Paper 2'));
      await _open(tester, c, const V3PaperViewerPage(versionId: _version, homeId: p12Home, title: 'Paper 2'));
      for (var i = 0; i < 20 && find.byKey(V3PaperViewerPage.pagesKey).evaluate().isEmpty; i++) {
        await _wait(tester, tries: 3);
      }
      String counter() => tester.widget<V3InlineMonoText>(find.byKey(V3PaperViewerPage.counterKey)).text;
      expect(find.byKey(V3PaperViewerPage.imageKey(0)), findsOneWidget);
      expect(counter(), 'Page 1 of 2');
      await _record(tester, 'paper_2_viewer_page_1');
      await tester.fling(find.byKey(V3PaperViewerPage.pagesKey), const Offset(-300, 0), 1000);
      await _wait(tester);
      expect(counter(), 'Page 2 of 2');
      await _record(tester, 'paper_2_viewer_page_2');

      // 2c. Accounts & cards in each view.
      await _open(tester, c, const V3AccountsAndCardsPage(hasBottomNav: false));
      final together = await _record(tester, 'accounts_together');
      final views = <String, String>{};
      for (final (view, name) in [
        (V3View.viewer, 'saba'),
        (V3View.partner, 'ancy'),
        (V3View.together, 'together_again'),
      ]) {
        await _tap(tester, find.byKey(V3ViewKeys.pill));
        await _tap(tester, find.byKey(V3ViewKeys.row(view)));
        views[name] = await _record(tester, 'accounts_$name');
      }
      expect(views['together_again'], together);
      // Saba's: HDFC ··4321, Amex ··4323. Ancy's: SBI ··4322, Amazon Pay ··7781.
      for (final n in ['4321', '4323', '4322', '7781']) {
        expect(together, contains(n));
      }
      for (final n in ['4321', '4323']) {
        expect(views['saba'], contains(n));
        expect(views['ancy'], isNot(contains(n)));
      }
      for (final n in ['4322', '7781']) {
        expect(views['ancy'], contains(n));
        expect(views['saba'], isNot(contains(n)));
      }
      expect(RegExp(r'\d{8,}').hasMatch(together), isFalse, reason: 'no long numbers');

      // 2d. Mood: on 10 Dec nobody has checked in this week (the data ends
      // 3 Dec), so it opens on Not enough yet (PROPOSED 3 counts the week);
      // on 3 Dec it opens on the insights. Then an old Just me day and an old
      // shared day.
      await _open(tester, c, const V3MoodPage(hasBottomNav: false));
      expect(find.byKey(V3MoodPage.dayOneKey), findsNothing);
      expect(find.byKey(V3MoodPage.notEnoughKey), findsOneWidget);
      await _record(tester, 'mood_10dec_not_enough_this_week');
      final c3 = (await tester.runAsync(
        () => _container(db, root, scratch, now: DateTime(2026, 12, 3, 21)),
      ))!;
      await withClock(Clock.fixed(DateTime(2026, 12, 3, 21)), () async {
        await _open(tester, c3, const V3MoodPage(hasBottomNav: false));
        expect(find.byKey(V3MoodPage.notEnoughKey), findsNothing);
        expect(find.byKey(V3MoodPage.weekKey), findsOneWidget);
        await _record(tester, 'mood_3dec_insights');
        await tester.pumpWidget(const SizedBox());
        await _wait(tester, tries: 3);
      });
      c3.dispose();
      await _open(tester, c, _moodDay(_justMeDay));
      final justMe = await _record(tester, 'mood_old_just_me_day');
      expect(justMe, contains('just you'));
      expect(justMe, isNot(contains('Ancy’s, read only')), reason: 'her Just me day stays hers');
      await _open(tester, c, _moodDay(_sharedDay));
      final shared = await _record(tester, 'mood_old_shared_day');
      expect(shared, contains('shared with Ancy'));
      expect(shared, contains('Ancy’s, read only'));

      // 2e. To-do and its Archived lists (through the list menu).
      await _open(tester, c, const V3TodoPage(hasBottomNav: false));
      expect(find.byKey(V3TodoPage.dayOneKey), findsNothing);
      final todo = await _record(tester, 'todo');
      expect(todo, isNot(contains('Wedding')), reason: 'the archived list is not a chip');
      await _tap(tester, find.byKey(V3TodoPage.listMenuKey));
      await _tap(tester, find.byKey(V3TodoListMenuSheet.actionKey(V3TodoListAction.archived)));
      expect(find.byKey(V3TodoArchivedPage.pageKey), findsOneWidget);
      final archived = await _record(tester, 'todo_archived_lists');
      expect(archived, contains('Wedding'));
    });
    await tester.pumpWidget(const SizedBox());
    await _wait(tester, tries: 5);

    // Looking wrote nothing: every row and every file as it was.
    await tester.runAsync(() async {
      expect(_userVersion(copy), 25);
      expect(_schemaSql(copy), schemaBefore);
      final changes = _changes(dumpBefore, _rawDump(copy));
      expect(changes, isEmpty, reason: '$changes');
      expect(_filesUnder(root), filesBefore);
    });
    _report.writeln('Nothing lost: after opening and after every screen above, '
        'user_version 24, the schema, all ${dumpBefore.length} tables row for row and all '
        '${filesBefore.length} files byte for byte are as before.\n');

    // 3. A new day, added today: shared by default.
    late _Dump beforeAdd;
    await tester.runAsync(() async => beforeAdd = _rawDump(copy));
    await withClock(Clock.fixed(_now), () async {
      await _open(tester, c, const V3MoodPage(hasBottomNav: false));
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      expect(tester.widget<Text>(find.byKey(V3MoodJustMeRow.lineKey)).data,
          'Off, so Ancy sees it once you save.');
      await _record(tester, 'mood_add_today');
      await _tap(tester, find.byKey(V3MoodAddSheet.saveKey));
      await _wait(tester);
      final saved = await _record(tester, 'mood_after_save');
      expect(saved, contains('Saved. Ancy can see it now'));
      await _open(tester, c, _moodDay(DateTime(2026, 12, 10)));
      final today = await _record(tester, 'mood_new_day');
      expect(today, contains('shared with Ancy'));
    });
    await tester.pumpWidget(const SizedBox());
    await _wait(tester, tries: 5);

    final todayId = moodEntryId(p12Saba, '2026-12-10');
    final flags = (await tester.runAsync(
      () => _sharedFlags(db, [sharedId, justMeId, ancyShared, ancyJustMe, todayId]),
    ))!;
    expect(flags, {...oldFlags, todayId: true});
    late Map<String, (List<String>, List<String>)> added;
    await tester.runAsync(() async {
      added = _changes(beforeAdd, _rawDump(copy));
      expect(_filesUnder(root), filesBefore, reason: 'no file for a day without one');
    });
    // The writes Add today makes, and only these: the new entry, and the
    // sync bookkeeping of its one `mood_entry_saved` event. No row is changed
    // or removed.
    for (final e in added.entries) {
      expect(e.value.$2, isEmpty, reason: '${e.key}: nothing changed or removed');
    }
    expect(added['local_mood_entries']!.$1, hasLength(1));
    expect(added['local_mood_entries']!.$1.single, contains(todayId));
    expect(
      added.keys.toSet().difference(
          {'local_mood_entries', 'local_outbox_events', 'local_applied_events', 'local_events'}),
      isEmpty,
      reason: '${added.keys}',
    );
    _report.writeln('Add today wrote: ${{
      for (final e in added.entries) e.key: '+${e.value.$1.length} -${e.value.$2.length}',
    }}. Old days kept their setting: $flags.\n');
  });

  // 4. A fresh database: every empty page and More's day one.
  final pages = <String, (Widget Function(), Finder Function())>{
    'empty_todo': (() => const V3TodoPage(hasBottomNav: false), () => find.byKey(V3TodoPage.dayOneKey)),
    'empty_mood': (() => const V3MoodPage(hasBottomNav: false), () => find.byKey(V3MoodPage.dayOneKey)),
    'empty_documents': (
      () => const V3DocumentsPage(hasBottomNav: false),
      () => find.byKey(V3DocumentsPage.dayOneKey),
    ),
    'empty_archived_lists': (() => const V3TodoArchivedPage(), () => find.byKey(V3TodoArchivedPage.emptyKey)),
    'empty_accounts': (
      () => const V3AccountsAndCardsPage(hasBottomNav: false),
      () => find.byKey(V3AccountsAndCardsPage.dayOneBodyKey),
    ),
    'empty_routines': (() => const V3RoutinesPage(hasBottomNav: false), () => find.byType(V3EmptyPage)),
    'empty_habits': (() => const V3HabitsPage(hasBottomNav: false), () => find.byType(V3EmptyPage)),
    'more_day_one': (() => const V3MorePage(), () => find.text('Add your first document')),
  };
  for (final e in pages.entries) {
    testWidgets('a fresh database: ${e.key}', (tester) async {
      _view(tester);
      await loadV3GoldenAssets(tester);
      late AppDatabase db;
      late ProviderContainer c;
      late Directory dir;
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp('cove_v319k_fresh_');
        db = AppDatabase(NativeDatabase.memory());
        await db.into(db.localHomes).insert(LocalHome(
              id: p12Home,
              name: 'Our home',
              currency: 'INR',
              createdAt: _now,
              createdBy: p12Saba,
            ));
        c = await _container(db, dir, dir);
      });
      addTearDown(() async {
        await tester.runAsync(() async {
          c.dispose();
          await db.close();
          await dir.delete(recursive: true);
        });
      });
      await withClock(Clock.fixed(_now), () async {
        await _open(tester, c, e.value.$1());
        expect(e.value.$2(), findsOneWidget, reason: e.key);
        final words = await _record(tester, e.key);
        if (e.key == 'more_day_one') {
          for (final line in [
            'Nothing on the list yet',
            'Check in tonight',
            'Add your first document',
            'Add a card or an account',
          ]) {
            expect(words, contains(line));
          }
        }
      });
      await tester.pumpWidget(const SizedBox());
      await _wait(tester, tries: 3);
    });
  }
}
