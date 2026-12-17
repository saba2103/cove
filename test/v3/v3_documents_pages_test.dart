import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/documents/documents_copy.dart';
import 'package:cove/v3/documents/documents_providers.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/paper_media.dart';
import 'package:cove/v3/documents/paper_share.dart';
import 'package:cove/v3/documents/papers_repository.dart';
import 'package:cove/v3/documents/v3_add_paper_sheet.dart';
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_documents_stack.dart';
import 'package:cove/v3/documents/v3_edit_folders_page.dart';
import 'package:cove/v3/documents/v3_folder_page.dart';
import 'package:cove/v3/documents/v3_paper_item_sheet.dart';
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/mood/mood_providers.dart' show v3MoodWriterProvider;
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_photo_viewer.dart';
import 'package:cove/v3/widgets/v3_secure_screen.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show DebugSemanticsDumpOrder, SemanticsNode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart' show loadV3GoldenAssets;
import 'paper_sheet_harness.dart';
import 'paper_viewer_fakes.dart';
import 'v3_photo_viewer_test.dart' show v3TestPng;

const String _home = V3MoreFixture.homeId;
const String _you = V3MoreFixture.youId;
const String _ancy = V3MoreFixture.ancyId;
const String _insurance = 'doc_folder:$_home:insurance';

Uint8List _bytes(int n, int seed) {
  final r = Random(seed);
  return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
}

Uint8List _jpeg(int seed) => Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, ..._bytes(2000, seed)]);
Uint8List _pdf(int seed) => Uint8List.fromList([...utf8.encode('%PDF-1.7\n'), ..._bytes(3000, seed)]);

class _Auth extends AuthNotifier {
  final String id;
  _Auth(this.id);
  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(CoveUser(id: id, email: '$id@example.com'));
}

class _HomeId extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _Lock implements DeviceLock {
  bool screenLock = true;
  bool passes = true;
  int prompts = 0;
  _Lock();

  @override
  Future<bool> hasScreenLock() async => screenLock;

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return passes;
  }
}

class _Settings implements PhoneSettings {
  int opened = 0;
  @override
  Future<void> openSecurity() async => opened++;
}

class _Media implements PaperMedia {
  final List<PaperPick> photos = [];
  final List<PaperPick> files = [];
  @override
  Future<PaperPick?> takePhoto() async => photos.isEmpty ? null : photos.removeAt(0);
  @override
  Future<PaperPick?> pickFile() async => files.isEmpty ? null : files.removeAt(0);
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

/// One phone: an in-memory database with the fixture, a private files folder,
/// a home key, and an outbox of what its writer sent.
class _Phone {
  final String viewer;
  final AppDatabase db;
  final Directory files;
  final HomeKeyStore keys;
  final lock = _Lock();
  final media = _Media();
  final sent = <(String, Map<String, dynamic>)>[];
  DateTime now = V3MoreFixture.now;
  bool web = false;

  /// No PDF renderer unless a test injects one (pdfium is not in tests).
  PaperPdfRenderer? pdfRenderer;

  /// How many pages each PDF has in the viewer (V3.19d).
  int pdfPageCount = 1;

  /// What the share sheet was handed (V3.19d).
  final share = FakePaperShare();

  _Phone(this.viewer, this.db, this.files, this.keys);

  static Future<_Phone> create(WidgetTester tester, {String viewer = _you, V3MoreFixture? fixture, HomeKeyStore? keys}) async {
    late _Phone phone;
    await tester.runAsync(() async {
      final db = AppDatabase(NativeDatabase.memory());
      await (fixture ?? V3MoreFixture.today()).insertInto(db);
      final dir = await Directory.systemTemp.createTemp('cove_docs_pages_');
      final store = keys ?? HomeKeyStore();
      if (keys == null) await store.saveKey(_home, _bytes(32, 7));
      phone = _Phone(viewer, db, dir, store);
    });
    addTearDown(() async {
      await phone.db.close();
      if (phone.files.existsSync()) phone.files.deleteSync(recursive: true);
    });
    return phone;
  }

  Future<void> _dispatch({required String eventType, required Map<String, dynamic> payload, String? homeId}) async {
    sent.add((eventType, payload));
    await LocalStateStoreImpl(db).applyEvent(
      homeId: homeId ?? _home,
      eventType: eventType,
      payload: payload,
      timestamp: DateTime.now().toUtc(),
      authorId: viewer,
    );
  }

  /// Applies every event sent since [from] on [to] (the relay).
  Future<int> relayTo(_Phone to, {int from = 0}) async {
    for (var i = from; i < sent.length; i++) {
      await LocalStateStoreImpl(to.db).applyEvent(
        homeId: _home,
        eventType: sent[i].$1,
        payload: sent[i].$2,
        timestamp: DateTime.now().toUtc(),
        authorId: viewer,
      );
    }
    return sent.length;
  }

  List<Override> get overrides {
    final you = viewer == _you;
    return [
      appDatabaseProvider.overrideWithValue(db),
      activeHomeIdProvider.overrideWith(_HomeId.new),
      authProvider.overrideWith(() => _Auth(viewer)),
      v3HomeHeaderProvider.overrideWithValue(
        V3HomeHeaderData(
          viewer: V3AvatarPerson(name: you ? 'Saba' : 'Ancy'),
          partner: V3AvatarPerson(name: you ? 'Ancy' : 'Saba'),
          currentUserId: viewer,
          partnerUserId: you ? _ancy : _you,
        ),
      ),
      homeClockNowProvider.overrideWithValue(now),
      v3MoodWriterProvider.overrideWithValue(MoreWriter(db: db, dispatch: _dispatch)),
      v3PaperFilesRootProvider.overrideWithValue(() async => files),
      homeKeyStoreProvider.overrideWithValue(keys),
      deviceLockProvider.overrideWithValue(lock),
      paperLockIsWebProvider.overrideWithValue(web),
      v3PaperMediaProvider.overrideWithValue(media),
      v3PaperPdfPagesProvider.overrideWithValue(FakePaperPdfPages(() => pdfPageCount)),
      v3PaperShareProvider.overrideWithValue(share),
      v3PaperPdfRendererProvider.overrideWithValue(pdfRenderer),
      notificationServiceProvider.overrideWithValue(NotificationService(appDatabase: db, notificationSink: _Sink())),
    ];
  }

  Future<List<LocalPaper>> papers() => db.getPapers(_home);

  /// Sealed files on disk under papers/.
  List<File> sealedFiles() {
    final dir = Directory('${files.path}/papers');
    if (!dir.existsSync()) return const [];
    return dir.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.enc')).toList();
  }
}

Future<void> _pump(
  WidgetTester tester,
  _Phone phone,
  Widget page, {
  Size size = const Size(393, 852),
  double textScale = 1,
  List<Override> extra = const [],
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // A fresh scope each time (overrides cannot change on a live one).
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...phone.overrides, ...extra],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: CoveTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: true),
          child: child!,
        ),
        home: V3ToastHost(autoDismiss: false, child: page),
      ),
    ),
  );
  await _settle(tester);
}

/// Lets drift streams, file writes and the sealing isolate land.
Future<void> _settle(WidgetTester tester, {int rounds = 10}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, Finder f, {int rounds = 10}) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await _settle(tester, rounds: rounds);
}

/// Waits (up to ~3 s) for [done].
Future<void> _until(WidgetTester tester, Future<bool> Function() done) async {
  for (var i = 0; i < 60; i++) {
    final ok = await tester.runAsync(done) ?? false;
    if (ok) break;
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }
  await tester.pumpAndSettle();
}

PapersRepository _repo(_Phone phone) => PapersRepository(
      db: phone.db,
      writer: MoreWriter(db: phone.db, dispatch: phone._dispatch),
      files: PaperFileStore(db: phone.db, keyStore: phone.keys, root: () async => phone.files),
    );

/// Drags folder [id]'s ⋮⋮ handle down by [rows] rows.
Future<void> _drag(WidgetTester tester, String id, int rows) async {
  final handle = find.byKey(V3EditFoldersPage.handleKey(id));
  final row = tester.getSize(find.byKey(V3EditFoldersPage.rowKey(id)));
  final g = await tester.startGesture(tester.getCenter(handle));
  await tester.pump(const Duration(milliseconds: 50));
  for (var i = 0; i < 20; i++) {
    await g.moveBy(Offset(0, row.height * (rows + 0.2) / 20));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await _settle(tester);
}

/// Types [name] over folder [id]'s name and presses done.
Future<void> _rename(WidgetTester tester, String id, String name) async {
  await tester.enterText(find.byKey(V3EditFoldersPage.nameKey(id)), name);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await _settle(tester);
}

Future<LocalPaper> _addWithFiles(WidgetTester tester, _Phone phone, {String visibility = 'justOwner', int pages = 2}) async {
  late LocalPaper paper;
  await tester.runAsync(() async {
    final repo = PapersRepository(
      db: phone.db,
      writer: MoreWriter(db: phone.db, dispatch: phone._dispatch),
      files: PaperFileStore(db: phone.db, keyStore: phone.keys, root: () async => phone.files),
    );
    paper = await repo.addPaper(
      homeId: _home,
      folderId: _insurance,
      name: 'Bike insurance',
      ownerMemberId: phone.viewer,
      visibility: visibility,
      endsOn: '2026-11-10',
      kind: 'renews',
      uploads: [for (var i = 0; i < pages; i++) PaperUpload(_pdf(i))],
    );
  });
  return paper;
}

/// A photo paper of [pages] real PNG pages (V3.10f).
Future<LocalPaper> _addPhotos(WidgetTester tester, _Phone phone, {int pages = 1, String visibility = 'justOwner'}) async {
  late LocalPaper paper;
  await tester.runAsync(() async {
    final repo = PapersRepository(
      db: phone.db,
      writer: MoreWriter(db: phone.db, dispatch: phone._dispatch),
      files: PaperFileStore(db: phone.db, keyStore: phone.keys, root: () async => phone.files),
    );
    paper = await repo.addPaper(
      homeId: _home,
      folderId: _insurance,
      name: 'Bike papers',
      ownerMemberId: phone.viewer,
      visibility: visibility,
      endsOn: '2026-11-10',
      kind: 'renews',
      uploads: [for (var i = 0; i < pages; i++) PaperUpload(v3TestPng(400, 300, shade: 60 + i * 10), photo: true)],
    );
  });
  return paper;
}

/// A fake PDF renderer: a grey first page and a page count.
class _FakePdf extends PaperPdfRenderer {
  final int pages;
  const _FakePdf(this.pages);
  @override
  Widget firstPage(Uint8List bytes, String id, Widget Function(Widget? page, int? pageCount) builder) =>
      builder(const ColoredBox(color: Colors.white, child: SizedBox.expand()), pages);
}

/// A widget test that unmounts the page at the end, so drift's stream timers
/// close inside the test.
void _tw(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  // ---------------------------------------------------------------------------
  group('V3.8h the lock gate', () {
    final pages = <String, Widget>{
      'Documents': const V3DocumentsPage(hasBottomNav: false),
      'a folder': const V3FolderPage(folderId: _insurance, hasBottomNav: false),
      'a paper': paperSheetPreview('paper_car_insurance'),
      'the viewer': const V3PaperViewerPage(versionId: 'paper_car_insurance_v1', homeId: _home, title: 'Car insurance'),
    };
    for (final e in pages.entries) {
      _tw('${e.key} shows nothing until the lock opens', (tester) async {
        final phone = await _Phone.create(tester);
        phone.lock.passes = false;
        await _pump(tester, phone, e.value);
        expect(phone.lock.prompts, 1, reason: 'the prompt runs first');
        expect(find.byKey(V3DocumentsLockGate.gateKey), findsOneWidget);
        expect(find.text('Car insurance'), findsNothing);
        expect(find.textContaining('Insurance'), findsNothing);
        expect(find.textContaining('Page 1'), findsNothing);

        phone.lock.passes = true;
        await _tap(tester, find.byKey(V3DocumentsLockGate.unlockKey));
        expect(find.byKey(V3DocumentsLockGate.gateKey), findsNothing);
      });
    }

    _tw('no screen lock and the web build say so and open nothing', (tester) async {
      final phone = await _Phone.create(tester);
      phone.lock.screenLock = false;
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      expect(find.text(PaperLockCopy.noLockTitle), findsOneWidget);
      expect(find.byKey(V3DocumentsLockGate.unlockKey), findsNothing);
      expect(phone.lock.prompts, 0);

      phone.web = true;
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      expect(find.text(PaperLockCopy.web), findsOneWidget);
      expect(find.text('Coming up'), findsNothing);
    });

    _tw('leaving Documents locks it again', (tester) async {
      final phone = await _Phone.create(tester);
      final opener = Builder(
        builder: (context) => TextButton(
          onPressed: () => V3DocumentsPage.push(context),
          child: const Text('Open'),
        ),
      );
      await _pump(tester, phone, opener);
      await _tap(tester, find.text('Open'));
      expect(find.byKey(V3DocStack.stackKey), findsOneWidget);
      expect(phone.lock.prompts, 1);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await _settle(tester);
      await _tap(tester, find.text('Open'));
      expect(phone.lock.prompts, 2);
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8h Documents page', () {
    _tw('counts are real and per person', (tester) async {
      final saba = await _Phone.create(tester);
      await _pump(tester, saba, const V3DocumentsPage(hasBottomNav: false));
      // 19 documents in the fixture; Ancy's 2 private ones never count for Saba.
      // Due (30 days or past): the laptop and the PUC.
      expect(find.text('17 documents · 2 due'), findsOneWidget);
      expect(find.byKey(V3DocumentsPage.folderRowKey('doc_folder:$_home:ids')), findsOneWidget);
      expect(find.byKey(V3DocStack.lockKey('doc_folder:$_home:ids')), findsOneWidget);
      expect(find.byKey(V3DocStack.lockKey('doc_folder:$_home:home')), findsNothing);
      expect(find.text(kDocumentsFootLine), findsOneWidget);
      // The dates show on the tabs only ("Coming up" is gone).
      expect(find.text('Coming up'), findsNothing);
      expect(find.text('14 Oct'), findsOneWidget);
      expect(find.text('22 Nov'), findsNothing, reason: '32 days away');

      final ancy = await _Phone.create(tester, viewer: _ancy);
      await _pump(tester, ancy, const V3DocumentsPage(hasBottomNav: false));
      // Saba's 3 private papers never count for Ancy.
      expect(find.text('16 documents · 2 due'), findsOneWidget);
    });

    _tw('a folder opens its page; it is one button with its words', (tester) async {
      final phone = await _Phone.create(tester);
      final handle = tester.ensureSemantics();
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      expect(
        tester.getSemantics(find.descendant(
          of: find.byKey(V3DocStack.folderKey('doc_folder:$_home:vehicle')),
          matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.button == true),
        )),
        matchesSemantics(
          label: 'Vehicle, 2 documents, next due 14 Oct',
          isButton: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
      // V3.19b: the folder opens in place, no page is pushed.
      await _tap(tester, find.byKey(V3DocStack.nameKey(_insurance)));
      expect(find.byKey(V3DocStack.paperRowKey('paper_car_insurance')), findsOneWidget);
      expect(find.byType(V3DocumentsPage), findsOneWidget);
      expect(find.byType(V3FolderPage), findsNothing);
    });

    _tw('V3.19i: one paper makes day one vanish', (tester) async {
      final phone = await _Phone.create(tester, fixture: V3MoreFixture.today());
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      expect(find.byKey(V3DocumentsPage.dayOneKey), findsNothing);
    });

    _tw('day one when the viewer has no papers', (tester) async {
      final phone = await _Phone.create(tester, fixture: V3MoreFixture.dayOne());
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      expect(find.byKey(V3DocumentsPage.dayOneKey), findsOneWidget);
      expect(find.text('Documents, safe and findable'), findsOneWidget);
      await _tap(tester, find.byKey(V3DocumentsPage.dayOneAddKey));
      expect(find.byKey(V3AddPaperSheet.sheetKey), findsOneWidget);
      // V3.19d: the header's paper is icon1/document (change 65); still no
      // illustration in the sheet.
      final sheet = find.byKey(V3AddPaperSheet.sheetKey);
      expect(find.descendant(of: sheet, matching: find.byType(V3Illustration)), findsNothing);
      expect(
        find.descendant(
          of: sheet,
          matching: find.byWidgetPredicate(
            (w) => w is V3PrimaryIcon && w.icon == V3PrimaryIconKey.document && w.size == V3Size.primaryIcon,
          ),
        ),
        findsOneWidget,
      );
    });

    _tw('Edit folders: rename, reorder, add (V3.19c: a page)', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      await _tap(tester, find.byKey(V3DocumentsPage.editFoldersKey));
      expect(find.byKey(V3EditFoldersPage.pageKey), findsOneWidget);
      expect(find.text('8 folders'), findsOneWidget);
      await _drag(tester, 'doc_folder:$_home:ids', 1);
      var folders = (await tester.runAsync(() => phone.db.getDocFolders(_home)))!;
      expect(folders.take(2).map((f) => f.name), ['Insurance', 'IDs']);
      await _rename(tester, _insurance, 'Policies');

      await _tap(tester, find.byKey(V3EditFoldersPage.addKey));
      await tester.enterText(find.byKey(V3PaperTextSheet.fieldKey), 'Pets');
      await _tap(tester, find.byKey(V3PaperTextSheet.saveKey));

      folders = (await tester.runAsync(() => phone.db.getDocFolders(_home)))!;
      expect(folders.map((f) => f.name), ['Policies', 'IDs', 'Education', 'Medical', 'Work', 'Home', 'Vehicle', 'Warranties', 'Pets']);
      expect(find.text('9 folders'), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8h a folder (V3.19b: open in place)', () {
    _tw('rows say who sees it and the date; Add a document picks the folder', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, const V3FolderPage(folderId: _insurance, hasBottomNav: false));
      expect(find.text('3 documents'), findsOneWidget);
      expect(find.text('Both of you · Renews 22 Nov 2026'), findsOneWidget);
      expect(find.text('Just you · Ends 30 Jun 2051'), findsOneWidget);
      // The folder's lock shows by its count (a "Just you" paper in it).
      expect(find.byKey(V3DocStack.lockKey(_insurance)), findsOneWidget);

      await _tap(tester, find.byKey(V3FolderPage.addKey));
      final chip = tester.widget<V3Chip>(find.byKey(V3AddPaperSheet.folderKey(_insurance)));
      expect(chip.selected, isTrue);
    });

    // V3.19b: the open folder is one sheet on the Documents page (its body
    // grows around the rows), so its rows are built with it.
    _tw('a folder of 100 documents opens and scrolls to the end', (tester) async {
      final phone = await _Phone.create(tester, fixture: V3MoreFixture.dayOne());
      await tester.runAsync(() async {
        final t = DateTime.utc(2026, 1, 1);
        await phone.db.batch((b) {
          b.insertAll(phone.db.localPapers, [
            for (var i = 0; i < 100; i++)
              LocalPapersCompanion.insert(
                id: 'p$i',
                homeId: _home,
                folderId: _insurance,
                name: 'Paper ${i.toString().padLeft(3, '0')}',
                ownerMemberId: _you,
                createdAt: t.add(Duration(minutes: i)),
                updatedAt: t,
              ),
          ]);
        });
      });
      await _pump(tester, phone, const V3FolderPage(folderId: _insurance, hasBottomNav: false));
      // The header's count and the folder's.
      expect(find.text('100 documents'), findsNWidgets(2));
      await tester.scrollUntilVisible(find.byKey(V3FolderPage.addKey), 600, scrollable: find.byType(Scrollable).first);
      expect(find.byKey(V3FolderPage.paperRowKey('p99')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8h a paper', () {
    _tw('the frame: file card, date block, details', (tester) async {
      final phone = await _Phone.create(tester);
      final handle = tester.ensureSemantics();
      await _pump(tester, phone, paperSheetPreview('paper_car_insurance'));
      expect(find.text('Insurance · added by you, 2 Dec 2025'), findsOneWidget);
      expect(find.byKey(V3PaperView.fileCardKey), findsOneWidget);
      expect(find.text('Policy PDF'), findsOneWidget);
      expect(find.text('3 pages · 704\u00A0KB'), findsOneWidget);
      expect(find.text('IN 32 DAYS'), findsOneWidget);
      expect(find.text('Ends in 4417'), findsOneWidget);
      expect(find.text('Hyundai i20'), findsOneWidget);
      expect(find.text('22 Nov 2026'), findsOneWidget);
      expect(find.text('2 weeks before'), findsOneWidget);
      expect(find.text('Both of you'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(V3PaperView.dateBlockKey)).label,
        'Renews 22 Nov 2026, in 32 days',
      );
      // 32 days: graphite; it turns burnt at 30 or fewer.
      final days = tester.widget<RichText>(find.descendant(of: find.byKey(V3PaperView.daysKey), matching: find.byType(RichText)));
      expect(days.text.toPlainText(), 'IN 32 DAYS');
      handle.dispose();
    });

    _tw('IN N DAYS turns burnt at 30 days or fewer', (tester) async {
      final phone = await _Phone.create(tester);
      phone.now = DateTime(2026, 10, 23, 9); // 30 days before 22 Nov
      await _pump(tester, phone, paperSheetPreview('paper_car_insurance'));
      final rich = tester.widget<RichText>(find.descendant(of: find.byKey(V3PaperView.daysKey), matching: find.byType(RichText)));
      final colours = <Color?>[];
      rich.text.visitChildren((s) {
        colours.add(s.style?.color);
        return true;
      });
      expect(colours.whereType<Color>(), everyElement(V3Colors.burnt));
    });

    _tw('Edit document changes the details (V3.14f)', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, paperSheetPreview('paper_car_insurance'));

      await _tap(tester, find.byKey(V3PaperView.editKey));
      expect(find.text('Edit document'), findsOneWidget);
      await tester.enterText(find.byKey(V3AddPaperSheet.insurerKey), 'Digit');
      await tester.enterText(find.byKey(V3AddPaperSheet.policyKey), '');
      await tester.enterText(find.byKey(V3AddPaperSheet.policyKey), '12345678');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byKey(V3AddPaperSheet.policyKey)).controller!.text,
        '1234',
        reason: 'the field takes four digits at most',
      );
      await _tap(tester, find.byKey(V3AddPaperSheet.remindKey));
      await _tap(tester, find.byKey(V3PaperChoiceSheet.optionKey(0)));
      await _tap(tester, find.byKey(V3AddPaperSheet.folderKey('doc_folder:$_home:vehicle')));
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));

      expect(find.text('Saved changes'), findsOneWidget);
      expect(find.byKey(V3PaperView.pageKey), findsOneWidget, reason: 'Save lands on the view');
      expect(find.text('Digit'), findsOneWidget);
      expect(find.text('Ends in 1234'), findsOneWidget);
      expect(find.text('30 and 7 days before'), findsOneWidget);

      final p = (await tester.runAsync(phone.papers))!.firstWhere((p) => p.id == 'paper_car_insurance');
      expect(decodePaperDetails(p.detailsJson)['insurer'], 'Digit');
      expect(decodePaperDetails(p.detailsJson)['policyLast4'], '1234');
      expect(p.folderId, 'doc_folder:$_home:vehicle');
    });

    _tw('renewing makes a new version and keeps History', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addWithFiles(tester, phone);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      expect(find.byKey(V3PaperView.historyKey), findsNothing);
      expect(find.textContaining(RegExp(r'^PDF · 2 pages')), findsNothing); // in the Insurance folder
      expect(find.textContaining('2 pages · '), findsOneWidget);

      phone.media.files.add(PaperPick(_pdf(9), photo: false, fileName: 'bike_2027.pdf'));
      await _tap(tester, find.byKey(V3PaperView.renewKey));
      expect(find.text('Add the new policy'), findsWidgets);
      await _tap(tester, find.byKey(V3AddPaperSheet.fileKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.nextKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.saveKey));
      await _until(tester, () async => find.byKey(V3AddPaperSheet.sheetKey).evaluate().isEmpty);

      expect(find.byKey(V3PaperView.historyKey), findsOneWidget);
      expect(find.textContaining(RegExp('^\\d+\u00A0KB\$')), findsOneWidget, reason: 'the current version has one file');
      final versions = (await tester.runAsync(
        () => (phone.db.select(phone.db.localPaperVersions)..where((t) => t.paperId.equals(paper.id))).get(),
      ))!;
      expect(versions.where((v) => v.isCurrent), hasLength(1));
      expect(versions, hasLength(2));
      expect(find.textContaining('Until 10 Nov 2026'), findsOneWidget);
    });

    _tw('Tap to open shows the pages from memory', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addWithFiles(tester, phone);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      await _tap(tester, find.byKey(V3PaperView.fileCardKey));
      await _until(tester, () async => find.byKey(V3PaperViewerPage.pdfKey(0)).evaluate().isNotEmpty);
      expect(find.text('Page 1 of 2'), findsOneWidget);
      expect(find.text('PDF ${_pdf(0).length}'), findsOneWidget);
    });

    _tw('delete says what goes and removes the bytes', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addWithFiles(tester, phone);
      expect(phone.sealedFiles(), hasLength(2));
      await _pump(tester, phone, paperSheetPreview(paper.id));
      await _tap(tester, find.byKey(V3PaperView.editKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.deleteKey));
      expect(find.byType(V3ConfirmPopup), findsOneWidget);
      expect(find.text('DELETE THIS DOCUMENT?'), findsOneWidget);
      expect(find.text('Bike insurance'), findsWidgets);
      expect(find.textContaining('its 2 pages go from this phone'), findsOneWidget);
      expect(find.textContaining('This cannot be undone.'), findsOneWidget);
      await _tap(tester, find.byKey(V3DeletePaperSheet.deleteKey));
      await _until(tester, () async => phone.sealedFiles().isEmpty && (await phone.papers()).every((p) => p.id != paper.id));
      expect(phone.sealedFiles(), isEmpty);
      expect((await tester.runAsync(phone.papers))!.where((p) => p.id == paper.id), isEmpty);
      final files = (await tester.runAsync(() => phone.db.select(phone.db.localPaperFiles).get()))!;
      expect(files.where((f) => f.localPath.contains(paper.id)), isEmpty);
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8h Add a document', () {
    _tw('a photo, end to end: Just you by default, sealed on disk', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      await _tap(tester, find.byKey(V3DocumentsPage.plusKey));
      expect(find.text('Add a document'), findsOneWidget);
      final justYou = tester.widget<V3Chip>(find.byKey(V3AddPaperSheet.justYouKey));
      expect(justYou.selected, isTrue);
      expect(find.text(addPaperLockLine(both: false)), findsOneWidget);

      final photo = _jpeg(1);
      phone.media.photos.add(PaperPick(photo, photo: true));
      await _tap(tester, find.byKey(V3AddPaperSheet.photoKey));
      // V3.19d: a page picked goes to Pages (692:46463).
      expect(find.byKey(V3AddPaperSheet.pagesStepKey), findsOneWidget);
      expect(find.text('Page 1', findRichText: true), findsOneWidget);
      await _tap(tester, find.byKey(V3AddPaperSheet.nextKey));
      await tester.enterText(find.byKey(V3AddPaperSheet.nameKey), 'Passport');
      await _tap(tester, find.byKey(V3AddPaperSheet.folderKey('doc_folder:$_home:ids')));
      await _tap(tester, find.byKey(V3AddPaperSheet.saveKey));
      await _until(tester, () async => find.byKey(V3AddPaperSheet.sheetKey).evaluate().isEmpty);

      expect(find.byKey(V3AddPaperSheet.sheetKey), findsNothing);
      expect(find.text('Saved and locked'), findsOneWidget);
      final p = (await tester.runAsync(phone.papers))!.firstWhere((p) => p.name == 'Passport');
      expect(p.visibility, 'justOwner');
      expect(p.folderId, 'doc_folder:$_home:ids');
      expect(phone.sent.where((e) => e.$1.startsWith('paper_')), isEmpty, reason: 'Just you never syncs');
      final sealed = phone.sealedFiles().single.readAsBytesSync();
      expect(sealed.sublist(0, 4), utf8.encode('CVF1'));
      expect(sealed.length, greaterThan(photo.length));
    });

    _tw('a file, end to end: suggested name, several pages, Both of you', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, const V3FolderPage(folderId: _insurance, hasBottomNav: false));
      await _tap(tester, find.byKey(V3FolderPage.addKey));
      phone.media.files
        ..add(PaperPick(_pdf(1), photo: false, fileName: 'car_insurance-2027.pdf'))
        ..add(PaperPick(_jpeg(2), photo: false, fileName: 'scan.jpg'));
      await _tap(tester, find.byKey(V3AddPaperSheet.fileKey));
      // + Add a page picks the same way the last page came in.
      await _tap(tester, find.byKey(V3AddPaperSheet.addPageKey));
      expect(find.text('Page 2', findRichText: true), findsOneWidget);
      expect(find.text('Two pages, in this order. Drag to change it.'), findsOneWidget);
      await _tap(tester, find.byKey(V3AddPaperSheet.nextKey));
      String name() => tester.widget<TextField>(find.byKey(V3AddPaperSheet.nameKey)).controller!.text;
      expect(name(), 'Car insurance 2027', reason: 'from the first file; the second does not change it');
      expect(find.byKey(V3AddPaperSheet.pagesRowKey), findsOneWidget);
      await _tap(tester, find.byKey(V3AddPaperSheet.bothKey));
      expect(find.text(addPaperLockLine(both: true)), findsOneWidget);
      await _tap(tester, find.byKey(V3AddPaperSheet.saveKey));
      await _until(tester, () async => find.byKey(V3AddPaperSheet.sheetKey).evaluate().isEmpty);

      final p = (await tester.runAsync(phone.papers))!.firstWhere((p) => p.name == 'Car insurance 2027');
      expect(p.visibility, 'both');
      expect(p.folderId, _insurance);
      expect(phone.sent.where((e) => e.$1 == 'paper_saved'), hasLength(1));
      expect(jsonEncode(phone.sent.last.$2), isNot(contains('.enc')), reason: 'details only, never files');
      // V3.19b: it lands in its folder, open.
      await _until(tester, () async => find.byKey(V3DocStack.paperRowKey(p.id)).evaluate().isNotEmpty);
      expect(find.byKey(V3DocStack.paperRowKey(p.id)), findsOneWidget);
    });

    _tw('V3.19b: a paper saved from the closed stack lands in its folder, opened in place', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      expect(find.byKey(V3DocStack.folderKey('doc_folder:$_home:education')), findsOneWidget);
      await _tap(tester, find.byKey(V3DocumentsPage.plusKey));
      phone.media.files.add(PaperPick(_pdf(1), photo: false, fileName: 'bike_insurance.pdf'));
      await _tap(tester, find.byKey(V3AddPaperSheet.fileKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.nextKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.folderKey(_insurance)));
      await _tap(tester, find.byKey(V3AddPaperSheet.saveKey));
      await _until(tester, () async => find.byKey(V3AddPaperSheet.sheetKey).evaluate().isEmpty);
      final p = (await tester.runAsync(phone.papers))!.firstWhere((p) => p.name == 'Bike insurance');
      await _until(tester, () async => find.byKey(V3DocStack.paperRowKey(p.id)).evaluate().isNotEmpty);
      expect(find.byKey(V3DocStack.paperRowKey(p.id)), findsOneWidget);
      expect(find.byKey(V3DocStack.folderKey('doc_folder:$_home:education')), findsNothing, reason: 'Insurance is open');
      expect(find.bySemanticsLabel('Close Insurance'), findsOneWidget);
    });

    _tw('a refused file says so plainly', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      await _tap(tester, find.byKey(V3DocumentsPage.plusKey));
      phone.media.files.add(PaperPick(Uint8List.fromList(utf8.encode('hello')), photo: false, fileName: 'a.txt'));
      await _tap(tester, find.byKey(V3AddPaperSheet.fileKey));
      expect(find.text('Add a photo or a PDF.'), findsOneWidget);
      expect(find.byKey(V3AddPaperSheet.pageKey(0)), findsNothing);
    });

    _tw('a name is needed, and closing with entries asks "Discard this?"', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      await _tap(tester, find.byKey(V3DocumentsPage.plusKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.saveKey));
      expect(find.text('Name the document first'), findsOneWidget);

      await tester.enterText(find.byKey(V3AddPaperSheet.nameKey), 'Lease');
      await tester.pumpAndSettle();
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.maybePop();
      await _settle(tester);
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      expect(find.byKey(V3AddPaperSheet.sheetKey), findsOneWidget, reason: 'the entries are still there');
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.11f papers are screenshot-proof', () {
    _tw('the paper page and the viewer mark the window secure; leaving clears it', (tester) async {
      final calls = <Object?>[];
      V3SecureScreen.instance = V3SecureScreen();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(V3SecureScreen.defaultChannel, (call) async {
        calls.add(call.arguments);
        return true;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(V3SecureScreen.defaultChannel, null));
      final phone = await _Phone.create(tester);
      final paper = await _addWithFiles(tester, phone);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      expect(calls, [true]);
      expect(V3SecureScreen.instance.count, 1);
      await _tap(tester, find.byKey(V3PaperView.fileCardKey));
      expect(find.byKey(V3PaperViewerPage.pageKey), findsOneWidget);
      expect(V3SecureScreen.instance.count, 2, reason: 'the viewer is secure too');
      Navigator.of(tester.element(find.byKey(V3PaperViewerPage.pageKey))).pop();
      await _settle(tester);
      expect(V3SecureScreen.instance.count, 1);
      expect(calls, [true], reason: 'the paper page is still open');
      await tester.pumpWidget(const SizedBox());
      expect(calls, [true, false]);
    });
  });

  group('V3.10f previews on the page', () {
    _tw('a photo paper shows its photo, decoded at the card size; a tap opens it full screen', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      await _until(tester, () async => find.byType(Image).evaluate().isNotEmpty);
      expect(find.byKey(V3PaperView.photoPreviewKey), findsOneWidget);
      expect(find.byKey(V3PaperView.pageCounterKey), findsNothing, reason: 'one page has no counter');
      expect(find.text('Tap to open'), findsNothing, reason: 'no empty dashed box');
      final provider = tester.widget<Image>(find.byType(Image)).image as ResizeImage;
      expect((provider.width, provider.height), (353, 265), reason: 'the card, not the 400 x 300 picture');
      expect(phone.sealedFiles(), hasLength(1), reason: 'nothing decrypted was written');

      // V3.19d: the file viewer (692:46437), not the photo viewer.
      await _tap(tester, find.byKey(V3PaperView.previewPageKey(0)));
      expect(find.byKey(V3PaperViewerPage.pageKey), findsOneWidget);
      expect(find.byKey(V3PaperViewerPage.titleKey), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(V3PaperViewerPage.titleKey)).data, 'Bike papers');
      await _tap(tester, find.byKey(V3PaperViewerPage.backKey));
      expect(find.byKey(V3PaperViewerPage.pageKey), findsNothing);
      expect(find.byKey(V3PaperView.photoPreviewKey), findsOneWidget);
    });

    _tw('several pages: a swipe strip with "Page 1 of 3" and dots; the viewer opens on the page shown', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone, pages: 3);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      await _until(tester, () async => find.byType(Image).evaluate().isNotEmpty);
      expect(find.text('Page 1 of 3', findRichText: true), findsOneWidget);
      expect(find.byKey(V3PaperView.dotsKey), findsOneWidget);
      await tester.fling(find.byKey(V3PaperView.previewPageKey(0)), const Offset(-300, 0), 1000);
      await _settle(tester);
      expect(find.text('Page 2 of 3', findRichText: true), findsOneWidget);
      await _tap(tester, find.byKey(V3PaperView.previewPageKey(1)));
      await _until(tester, () async => find.byKey(V3PaperViewerPage.counterKey).evaluate().isNotEmpty);
      expect(tester.widget<V3InlineMonoText>(find.byKey(V3PaperViewerPage.counterKey)).text, 'Page 2 of 3');
    });

    _tw('ten pages build and swipe through', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone, pages: 10);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      for (var i = 0; i < 9; i++) {
        await tester.fling(find.byKey(V3PaperView.previewPageKey(i)), const Offset(-300, 0), 1000);
        await _settle(tester, rounds: 2);
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Page 10 of 10', findRichText: true), findsOneWidget);
      // Pages that left the strip are released (only a neighbour is kept).
      expect(find.byKey(V3PaperView.previewPageKey(0), skipOffstage: false), findsNothing);
    });

    _tw("a file that fails to open says Can't open this file, and Try again reads it again", (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone);
      final f = phone.sealedFiles().single;
      final good = f.readAsBytesSync();
      final bad = Uint8List.fromList(good)..[good.length ~/ 2] ^= 1;
      f.writeAsBytesSync(bad);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      await _until(tester, () async => find.byKey(V3PaperView.cannotOpenKey).evaluate().isNotEmpty);
      expect(find.text("Can't open this file"), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      f.writeAsBytesSync(good);
      // Centred, clear of the sheet's grabber zone at its top edge.
      await tester.runAsync(() => Scrollable.ensureVisible(tester.element(find.byKey(V3PaperView.retryKey)), alignment: 0.5));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3PaperView.retryKey));
      await _settle(tester);
      await _until(tester, () async => find.byType(Image).evaluate().isNotEmpty);
      expect(find.byKey(V3PaperView.cannotOpenKey), findsNothing);
      expect(find.byType(Image), findsOneWidget);
    });

    _tw('a PDF with no renderer: the card alone, and a tap opens the viewer as before', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addWithFiles(tester, phone, pages: 1);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      expect(find.byKey(V3PaperView.pdfCardKey), findsOneWidget);
      expect(find.byKey(V3PaperView.pdfPreviewKey), findsNothing);
      expect(find.text('Bike insurance'), findsWidgets);
      expect(find.text('Policy PDF'), findsOneWidget);
      expect(find.text('3\u00A0KB', findRichText: true), findsOneWidget);
      await _tap(tester, find.byKey(V3PaperView.pdfCardKey));
      await _until(tester, () async => find.byKey(V3PaperViewerPage.pdfKey(0)).evaluate().isNotEmpty);
      expect(find.byKey(V3PaperViewerPage.pdfKey(0)), findsOneWidget);
    });

    _tw('a PDF with a renderer: the first page and its own page count', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addWithFiles(tester, phone, pages: 1);
      phone.pdfRenderer = const _FakePdf(4);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      await _until(tester, () async => find.byKey(V3PaperView.pdfPreviewKey).evaluate().isNotEmpty);
      expect(find.byKey(V3PaperView.pdfPreviewKey), findsOneWidget);
      expect(find.text('4 pages · 3\u00A0KB', findRichText: true), findsOneWidget);
    });

    _tw("on Ancy's phone a paper whose file is on Saba's phone keeps the line and no preview", (tester) async {
      final keys = HomeKeyStore();
      await tester.runAsync(() => keys.saveKey(_home, _bytes(32, 7)));
      final saba = await _Phone.create(tester, fixture: V3MoreFixture.dayOne(), keys: keys);
      final ancy = await _Phone.create(tester, viewer: _ancy, fixture: V3MoreFixture.dayOne(), keys: keys);
      final paper = await _addPhotos(tester, saba, visibility: 'both');
      await tester.runAsync(() => saba.relayTo(ancy));
      await _pump(tester, ancy, paperSheetPreview(paper.id));
      expect(find.text('The file is on Saba’s phone'), findsOneWidget);
      expect(find.byKey(V3PaperView.photoPreviewKey), findsNothing);
      expect(find.byKey(V3PaperView.fileCardKey), findsNothing);
      expect(find.byType(Image), findsNothing);
    });

    _tw('a paper with no file keeps the empty state', (tester) async {
      final phone = await _Phone.create(tester);
      late LocalPaper paper;
      await tester.runAsync(() async {
        final repo = PapersRepository(
          db: phone.db,
          writer: MoreWriter(db: phone.db, dispatch: phone._dispatch),
          files: PaperFileStore(db: phone.db, keyStore: phone.keys, root: () async => phone.files),
        );
        paper = await repo.addPaper(
          homeId: _home,
          folderId: _insurance,
          name: 'No file',
          ownerMemberId: phone.viewer,
          visibility: 'justOwner',
          kind: 'renews',
          uploads: const [],
        );
      });
      await _pump(tester, phone, paperSheetPreview(paper.id));
      expect(find.byKey(V3PaperView.fileCardKey), findsNothing);
      expect(find.byKey(V3PaperView.photoPreviewKey), findsNothing);
    });

    _tw('the lock gate comes first: no preview and nothing decrypted until it opens', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone);
      phone.lock.passes = false;
      await _pump(tester, phone, paperSheetPreview(paper.id));
      expect(find.byKey(V3DocumentsLockGate.gateKey), findsOneWidget);
      expect(find.byKey(V3PaperView.photoPreviewKey), findsNothing);
      expect(find.byType(Image), findsNothing);
      phone.lock.passes = true;
      await _tap(tester, find.byKey(V3DocumentsLockGate.unlockKey));
      await _until(tester, () async => find.byType(Image).evaluate().isNotEmpty);
      expect(find.byKey(V3PaperView.photoPreviewKey), findsOneWidget);
    });

    _tw('hidden while the app is away, so it is not in the app switcher', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      await _until(tester, () async => find.byType(Image).evaluate().isNotEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
    });

    _tw('screen reader names the preview and the PDF card', (tester) async {
      final handle = tester.ensureSemantics();
      final phone = await _Phone.create(tester);
      final photos = await _addPhotos(tester, phone, pages: 2);
      final pdf = await _addWithFiles(tester, phone, pages: 1);
      await _pump(tester, phone, paperSheetPreview(photos.id));
      await _until(tester, () async => find.byType(Image).evaluate().isNotEmpty);
      expect(find.bySemanticsLabel('Photos · 2 pages, page 1 of 2. Tap to open'), findsOneWidget);
      await _pump(tester, phone, paperSheetPreview(pdf.id));
      expect(find.bySemanticsLabel('Policy PDF, 3\u00A0KB. Tap to open'), findsOneWidget);
      handle.dispose();
    });

    for (final size in const [Size(393, 852), Size(320, 700)]) {
      _tw('200 percent text at ${size.width.toInt()} wide: photo strip and PDF card fit', (tester) async {
        final phone = await _Phone.create(tester);
        final photos = await _addPhotos(tester, phone, pages: 3);
        final broken = await _addPhotos(tester, phone);
        final pdf = await _addWithFiles(tester, phone, pages: 1);
        await _pump(tester, phone, paperSheetPreview(photos.id), size: size, textScale: 2);
        await _until(tester, () async => find.byType(Image).evaluate().isNotEmpty);
        expect(tester.takeException(), isNull);
        await _pump(tester, phone, paperSheetPreview(pdf.id), size: size, textScale: 2);
        expect(tester.takeException(), isNull);
        // The failed state at 200 percent too.
        phone.sealedFiles().firstWhere((f) => f.path.contains(broken.id)).writeAsBytesSync([1, 2, 3]);
        await _pump(tester, phone, paperSheetPreview(broken.id), size: size, textScale: 2);
        await _until(tester, () async => find.byKey(V3PaperView.cannotOpenKey).evaluate().isNotEmpty);
        expect(find.byKey(V3PaperView.retryKey), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // ---------------------------------------------------------------------------
  group('V3.8h two phones', () {
    _tw('who sees it changes what Ancy\'s phone lists', (tester) async {
      final keys = HomeKeyStore();
      await tester.runAsync(() => keys.saveKey(_home, _bytes(32, 7)));
      final saba = await _Phone.create(tester, fixture: V3MoreFixture.dayOne(), keys: keys);
      final ancy = await _Phone.create(tester, viewer: _ancy, fixture: V3MoreFixture.dayOne(), keys: keys);
      final paper = await _addWithFiles(tester, saba, visibility: 'both');
      var relayed = await tester.runAsync(() => saba.relayTo(ancy)) ?? 0;

      await _pump(tester, ancy, const V3FolderPage(folderId: _insurance, hasBottomNav: false));
      expect(find.text('Bike insurance'), findsOneWidget);
      await _tap(tester, find.text('Bike insurance'));
      expect(find.text('The file is on Saba’s phone'), findsOneWidget);
      expect(find.byKey(V3PaperView.fileCardKey), findsNothing);
      expect(find.byKey(V3PaperView.renewKey), findsNothing);
      final who = tester.widget<V3PaperValue>(
        find.descendant(of: find.byKey(V3PaperView.detailKey('who')), matching: find.byType(V3PaperValue)),
      );
      expect(who.showChevron, isFalse, reason: 'the view is read only');
      await _tap(tester, find.byKey(V3PaperView.editKey));
      expect(find.byKey(V3AddPaperSheet.justYouKey), findsNothing, reason: 'only the owner changes who sees it');

      // Saba switches it to Just you in Edit document.
      await _pump(tester, saba, paperSheetPreview(paper.id));
      await _tap(tester, find.byKey(V3PaperView.editKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.justYouKey));
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      expect(find.text('Only you'), findsOneWidget);
      expect(saba.sent.last.$1, 'paper_withdrawn');
      relayed = await tester.runAsync(() => saba.relayTo(ancy, from: relayed)) ?? 0;

      await _pump(tester, ancy, const V3DocumentsPage(hasBottomNav: false));
      expect(find.byKey(V3DocumentsPage.dayOneKey), findsOneWidget, reason: 'Ancy has no papers again');
      expect(find.text('Bike insurance'), findsNothing);
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8h states, sizes and targets', () {
    // Documents does not change with the money states; each is built as a
    // fixture day and checked for its own lines.
    final states = <String, (DateTime, V3MoreFixture Function(), String)>{
      // V3.19a: the due dates moved onto the folder tabs; each day checks
      // the header's count (car insurance, 22 Nov, enters the 30 days on 23 Oct).
      'Today': (V3MoreFixture.now, V3MoreFixture.today, '17 documents · 2 due'),
      'Day one': (V3MoreFixture.now, V3MoreFixture.dayOne, 'Documents, safe and findable'),
      'Missed a payment': (DateTime(2026, 10, 5, 9), V3MoreFixture.today, '17 documents · 2 due'),
      'Over budget': (DateTime(2026, 10, 25, 9), V3MoreFixture.today, '17 documents · 3 due'),
      'Month end': (DateTime(2026, 10, 31, 9), V3MoreFixture.today, '17 documents · 3 due'),
    };
    for (final e in states.entries) {
      _tw('five states: ${e.key}', (tester) async {
        final (now, fixture, line) = e.value;
        final phone = await _Phone.create(tester, fixture: fixture());
        phone.now = now;
        await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
        expect(find.text(line), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    final pages = <String, Widget>{
      'Documents': const V3DocumentsPage(hasBottomNav: false),
      'Insurance': const V3FolderPage(folderId: _insurance, hasBottomNav: false),
      'Car insurance': paperSheetPreview('paper_car_insurance'),
      'Day one': const V3DocumentsPage(hasBottomNav: false),
    };
    for (final e in pages.entries) {
      _tw('${e.key} at 320 wide and 200% text has no overflow', (tester) async {
        final phone = await _Phone.create(tester, fixture: e.key == 'Day one' ? V3MoreFixture.dayOne() : null);
        await _pump(tester, phone, e.value, size: const Size(320, 700), textScale: 2);
        expect(tester.takeException(), isNull);
      });

      _tw('${e.key}: tap targets are at least 44 by 44', (tester) async {
        final phone = await _Phone.create(tester, fixture: e.key == 'Day one' ? V3MoreFixture.dayOne() : null);
        final handle = tester.ensureSemantics();
        await _pump(tester, phone, e.value);
        await expectLater(tester, meetsGuideline(const MinimumTapTargetGuideline(size: Size(44, 44), link: '')));
        handle.dispose();
      });
    }

    _tw('Add a document at 320 wide and 200% text has no overflow', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false), size: const Size(320, 700), textScale: 2);
      await _tap(tester, find.byKey(V3DocumentsPage.plusKey));
      expect(find.byKey(V3AddPaperSheet.sheetKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    _tw('screen reader order on Documents: header, the folders top down, foot', (tester) async {
      final phone = await _Phone.create(tester);
      final handle = tester.ensureSemantics();
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      final order = <String>[];
      void walk(SemanticsNode n) {
        if (n.label.isNotEmpty) order.add(n.label);
        for (final c in n.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)) {
          walk(c);
        }
      }

      walk(tester.getSemantics(find.byKey(V3DocumentsPage.pageKey)));
      int at(String s) => order.indexWhere((l) => l.contains(s));
      expect(at('Documents'), lessThan(at('IDs, 4 documents')));
      expect(at('IDs, 4 documents'), lessThan(at('Insurance, 3 documents')));
      expect(at('Insurance, 3 documents'), lessThan(at('Warranties, 2 documents, next due 1 May')));
      expect(at('Warranties, 2 documents'), lessThan(at(kDocumentsFootLine)));
      handle.dispose();
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.14f a paper is an item sheet: view first, the pencil edits', () {
    Future<void> openFromFolder(WidgetTester tester, _Phone phone) async {
      await _pump(tester, phone, const V3FolderPage(folderId: _insurance, hasBottomNav: false));
      await _tap(tester, find.text('Car insurance'));
    }

    _tw('opens over the folder page, read only, with no Delete', (tester) async {
      final phone = await _Phone.create(tester);
      await openFromFolder(tester, phone);
      expect(find.byType(V3ItemSheet), findsOneWidget);
      expect(find.byKey(V3DocStack.paperRowKey('paper_car_insurance')), findsOneWidget, reason: 'the folder stays behind');
      expect(find.byKey(V3PaperView.pageKey), findsOneWidget);
      expect(find.byKey(V3PaperView.editKey), findsOneWidget);
      expect(find.byKey(V3AddPaperSheet.deleteKey), findsNothing);
      expect(find.text('Edit anytime'), findsNothing);
      for (final v in tester.widgetList<V3PaperValue>(find.byType(V3PaperValue))) {
        expect(v.showChevron, isFalse);
      }
      expect(find.byType(V3SecureScope), findsWidgets);
    });

    _tw('the pencil makes the same sheet Edit document; Save lands on the view', (tester) async {
      final phone = await _Phone.create(tester);
      await openFromFolder(tester, phone);
      final sheet = tester.state(find.byType(V3ItemSheet));
      await _tap(tester, find.byKey(V3PaperView.editKey));
      expect(find.byType(V3ItemSheet), findsOneWidget);
      expect(identical(tester.state(find.byType(V3ItemSheet)), sheet), isTrue, reason: 'no second sheet');
      expect(find.text('Edit document'), findsOneWidget);
      expect(find.byKey(V3AddPaperSheet.editSubtitleKey), findsOneWidget);
      expect(find.byKey(V3AddPaperSheet.saveKey), findsNothing, reason: 'the bar has Save');
      expect(find.byType(V3SecureScope), findsWidgets);
      await tester.enterText(find.byKey(V3AddPaperSheet.nameKey), 'Car insurance 2027');
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      expect(find.text('Saved changes'), findsOneWidget);
      expect(find.byKey(V3PaperView.pageKey), findsOneWidget);
      expect(find.text('Car insurance 2027'), findsWidgets);
    });

    _tw('Cancel with nothing changed lands on the view; with a change asks', (tester) async {
      final phone = await _Phone.create(tester);
      await openFromFolder(tester, phone);
      await _tap(tester, find.byKey(V3PaperView.editKey));
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(find.byKey(V3PaperView.pageKey), findsOneWidget);

      await _tap(tester, find.byKey(V3PaperView.editKey));
      await tester.enterText(find.byKey(V3AddPaperSheet.insurerKey), 'Digit');
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.keepButtonKey));
      expect(find.text('Edit document'), findsOneWidget, reason: 'Keep editing stays in the form');
    });

    _tw('Delete this document asks, closes the sheet and has no Undo', (tester) async {
      final phone = await _Phone.create(tester);
      await openFromFolder(tester, phone);
      await _tap(tester, find.byKey(V3PaperView.editKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.deleteKey));
      expect(find.text('DELETE THIS DOCUMENT?'), findsOneWidget);
      await _tap(tester, find.byKey(V3DeletePaperSheet.deleteKey));
      await _until(tester, () async => (await phone.papers()).every((p) => p.id != 'paper_car_insurance'));
      expect(find.byType(V3ItemSheet), findsNothing);
      expect(find.text('Car insurance deleted'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
    });

    _tw('Edit document at 320 by 568 and 200% text has no overflow', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, paperSheetPreview('paper_car_insurance'), size: const Size(320, 568), textScale: 2);
      await _tap(tester, find.byKey(V3PaperView.editKey));
      expect(find.text('Edit document'), findsOneWidget);
      await _tap(tester, find.byKey(V3AddPaperSheet.deleteKey), rounds: 2);
      expect(find.text('DELETE THIS DOCUMENT?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    _tw('a locked Documents asks to unlock before the sheet opens', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, const V3FolderPage(folderId: _insurance, hasBottomNav: false));
      final container = ProviderScope.containerOf(tester.element(find.byType(V3FolderPage)));
      // The folder stays drawn while the lock closes under it (as when the
      // app comes back from the background and the gate has not rebuilt).
      final row = tester.widget<GestureDetector>(find.byKey(V3DocStack.paperRowKey('paper_car_insurance')));
      container.read(paperLockProvider.notifier).lock();
      phone.lock.passes = false;
      final before = phone.lock.prompts;
      row.onTap!();
      await _settle(tester);
      expect(phone.lock.prompts, greaterThan(before), reason: 'it asked first');
      expect(find.byType(V3ItemSheet), findsNothing, reason: 'no sheet while locked');

      phone.lock.passes = true;
      final ctx = tester.element(find.byType(Scaffold).first);
      unawaited(V3PaperItem.open(ctx, 'paper_car_insurance'));
      await _settle(tester);
      expect(find.byType(V3ItemSheet), findsOneWidget, reason: 'unlocked, the sheet opens');
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.8h copy', () {
    final p = V3MoreFixture.today().papers.firstWhere((p) => p.id == 'paper_car_insurance');
    test('lines', () {
      final today = DateTime(2026, 10, 21);
      expect(paperComingUpLine(p, today: today), 'Renews in 32 days. Cove reminds you both.');
      expect(paperComingUpLine(p.copyWith(visibility: 'justOwner'), today: today), 'Renews in 32 days. Cove reminds you.');
      expect(paperComingUpLine(p, today: DateTime(2026, 11, 21)), 'Renews in 1 day. Cove reminds you both.');
      expect(paperDaysCaps(32), 'IN 32 DAYS');
      expect(paperIsUrgent(31), isFalse);
      expect(paperIsUrgent(30), isTrue);
      expect(folderCountLine(0, 0), 'Empty');
      expect(suggestPaperName('car_insurance-2027.pdf'), 'Car insurance 2027');
      expect(suggestPaperName('IMG.jpeg'), 'IMG');
      expect(paperRemindLabel(const [14]), '2 weeks before');
      expect(paperRemindLabel(const []), "Don't remind me");
      expect(
        paperDeleteBody(pages: 3, earlier: 1, shared: true),
        'Its details and its 3 pages go from this phone. Its earlier version goes too. '
        'It goes from both phones. This cannot be undone.',
      );
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.19c Documents states', () {
    _tw('Locked: the frame words, read as one sentence, then Unlock opens the stack', (tester) async {
      final phone = await _Phone.create(tester);
      phone.lock.passes = false;
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      expect(find.text('Your documents are locked'), findsOneWidget);
      expect(find.text('Unlock with your phone’s lock to see them.'), findsOneWidget);
      expect(find.text('Locked'), findsOneWidget);
      expect(find.byKey(V3DocumentsPage.plusKey), findsNothing);
      expect(find.byKey(V3DocStack.stackKey), findsNothing);
      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.byKey(V3DocumentsLockGate.messageKey)).label,
        'Your documents are locked. Unlock with your phone’s lock to see them.',
      );
      semantics.dispose();

      phone.lock.passes = true;
      await _tap(tester, find.byKey(V3DocumentsLockGate.unlockKey));
      expect(find.byKey(V3DocStack.stackKey), findsOneWidget);
      expect(find.text('Your documents are locked'), findsNothing);
    });

    _tw('No screen lock: Open settings, then back with a lock set it asks and opens', (tester) async {
      final phone = await _Phone.create(tester);
      phone.lock.screenLock = false;
      final settings = _Settings();
      await _pump(
        tester,
        phone,
        const V3DocumentsPage(hasBottomNav: false),
        extra: [phoneSettingsProvider.overrideWithValue(settings)],
      );
      expect(find.text('Set a screen lock first'), findsOneWidget);
      expect(
        find.text(
          'Your phone has no lock, so anyone holding it could open your documents. '
          'Set one in your phone’s settings, then come back.',
        ),
        findsOneWidget,
      );
      expect(find.text('Not locked'), findsOneWidget);
      expect(find.byKey(V3DocumentsLockGate.unlockKey), findsNothing);
      expect(phone.lock.prompts, 0);
      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.byKey(V3DocumentsLockGate.messageKey)).label,
        startsWith('Set a screen lock first. Your phone has no lock'),
      );
      semantics.dispose();

      await _tap(tester, find.byKey(V3DocumentsLockGate.settingsKey));
      expect(settings.opened, 1);

      // Back from the phone's settings with a lock set.
      phone.lock.screenLock = true;
      ProviderScope.containerOf(tester.element(find.byType(V3DocumentsPage))).read(paperLockProvider.notifier)
        ..leftForeground()
        ..returnedToForeground();
      await _settle(tester);
      expect(phone.lock.prompts, 1);
      expect(find.byKey(V3DocStack.stackKey), findsOneWidget);
    });

    _tw('Edit folders: an empty folder asks plainly, goes, and Undo brings it back', (tester) async {
      final phone = await _Phone.create(tester);
      final pets = (await tester.runAsync(() => _repo(phone).addFolder(_home, 'Pets')))!;
      await _pump(tester, phone, const V3EditFoldersPage(hasBottomNav: false));
      expect(find.text('9 folders'), findsOneWidget);
      // Rename in place: done and the focus leaving save once.
      await _rename(tester, pets, 'Pet papers');
      FocusManager.instance.primaryFocus?.unfocus();
      await _settle(tester);
      expect(find.text('Renamed to Pet papers'), findsOneWidget);
      expect((await tester.runAsync(() => phone.db.getDocFolders(_home)))!.last.name, 'Pet papers');
      expect(find.text('Drag to reorder. A folder with documents asks where they go before it’s deleted.'), findsOneWidget);

      await _tap(tester, find.byKey(V3EditFoldersPage.binKey(pets)));
      expect(find.text('DELETE THIS FOLDER?'), findsOneWidget);
      expect(find.text('Nothing in it.', findRichText: true), findsOneWidget);
      expect(find.byType(V3Chip), findsNothing);
      await _tap(tester, find.byKey(V3DeleteFolderPopup.yesKey));
      var folders = (await tester.runAsync(() => phone.db.getDocFolders(_home)))!;
      expect(folders.map((f) => f.id), isNot(contains(pets)));
      expect(find.text('Pet papers deleted'), findsOneWidget);
      expect(find.text('8 folders'), findsOneWidget);

      await _tap(tester, find.text('Undo'));
      folders = (await tester.runAsync(() => phone.db.getDocFolders(_home)))!;
      expect(folders.last.name, 'Pet papers');
    });

    _tw('Edit folders: Keep it keeps the folder', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, const V3EditFoldersPage(hasBottomNav: false));
      await _tap(tester, find.byKey(V3EditFoldersPage.binKey(_insurance)));
      await _tap(tester, find.byKey(V3DeleteFolderPopup.noKey));
      final folders = (await tester.runAsync(() => phone.db.getDocFolders(_home)))!;
      expect(folders.map((f) => f.id), contains(_insurance));
    });

    _tw('Edit folders: a folder with papers asks where they go, moves them, Undo puts them back', (tester) async {
      final phone = await _Phone.create(tester);
      const vehicle = 'doc_folder:$_home:vehicle';
      final before = (await tester.runAsync(phone.papers))!;
      final inInsurance = {for (final p in before) if (p.folderId == _insurance) p.id};
      expect(inInsurance, isNotEmpty);
      await _pump(tester, phone, const V3EditFoldersPage(hasBottomNav: false));

      await _tap(tester, find.byKey(V3EditFoldersPage.binKey(_insurance)));
      expect(find.textContaining('in Insurance. Move them to:', findRichText: true), findsOneWidget);
      // The other folders, never the one going.
      expect(find.byKey(V3DeleteFolderPopup.toKey(_insurance)), findsNothing);
      expect(find.byType(V3Chip), findsNWidgets(7));
      await _tap(tester, find.byKey(V3DeleteFolderPopup.toKey(vehicle)));
      await _tap(tester, find.byKey(V3DeleteFolderPopup.yesKey));

      var papers = (await tester.runAsync(phone.papers))!;
      expect(papers.where((p) => p.folderId == _insurance), isEmpty);
      expect({for (final p in papers) if (inInsurance.contains(p.id)) p.folderId}, {vehicle});
      expect((await tester.runAsync(() => phone.db.getDocFolders(_home)))!.map((f) => f.id), isNot(contains(_insurance)));
      // A default folder that was deleted is tombstoned, so
      // `ensureDefaultDocFolders` does not make it again.
      expect(await tester.runAsync(() => phone.db.isTombstoned(_insurance)), isTrue);
      expect(find.textContaining(RegExp(r'^Insurance deleted\. \d+ moved to Vehicle$')), findsOneWidget);

      await _tap(tester, find.text('Undo'));
      papers = (await tester.runAsync(phone.papers))!;
      expect({for (final p in papers) if (inInsurance.contains(p.id)) p.folderId}, {_insurance});
      expect((await tester.runAsync(() => phone.db.getDocFolders(_home)))!.map((f) => f.id), contains(_insurance));
      expect(await tester.runAsync(() => phone.db.isTombstoned(_insurance)), isFalse);
    });

    _tw('Edit folders: the last folder cannot be deleted', (tester) async {
      final phone = await _Phone.create(tester);
      await tester.runAsync(() async {
        await (phone.db.delete(phone.db.localDocFolders)..where((t) => t.id.equals(_insurance).not())).go();
      });
      await _pump(tester, phone, const V3EditFoldersPage(hasBottomNav: false));
      expect(find.text('1 folder'), findsOneWidget);
      final bin = tester.widget<V3PaperIconButton>(find.byKey(V3EditFoldersPage.binKey(_insurance)));
      expect(bin.onTap, isNull);
      expect(bin.semanticLabel, 'The last folder stays');
      await _tap(tester, find.byKey(V3EditFoldersPage.binKey(_insurance)));
      expect(find.byKey(V3DeleteFolderPopup.popupKey), findsNothing);
      expect(await tester.runAsync(() => _repo(phone).deleteFolder(_home, _insurance)), isNull);
      expect((await tester.runAsync(() => phone.db.getDocFolders(_home)))!, hasLength(1));
    });

    _tw('Edit folders: a screen reader moves a folder without the handle', (tester) async {
      final phone = await _Phone.create(tester);
      await _pump(tester, phone, const V3EditFoldersPage(hasBottomNav: false));
      final row = tester.widget<Semantics>(find.byKey(V3EditFoldersPage.rowKey('doc_folder:$_home:ids')));
      final actions = row.properties.customSemanticsActions!;
      expect(actions.keys.map((a) => a.label), ['Move IDs down'], reason: 'the first folder only moves down');
      actions.values.single();
      await _settle(tester);
      final folders = (await tester.runAsync(() => phone.db.getDocFolders(_home)))!;
      expect(folders.take(2).map((f) => f.name), ['Insurance', 'IDs']);
    });

    _tw('Ran out: the burnt-edged card renews, and the old one moves to Earlier versions', (tester) async {
      final phone = await _Phone.create(tester);
      phone.now = DateTime(2026, 11, 25, 9);
      final paper = await _addWithFiles(tester, phone);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      expect(find.byKey(V3PaperView.ranOutKey), findsOneWidget);
      expect(find.text('RAN OUT ON 10 NOV', findRichText: true), findsOneWidget);
      expect(find.text('This policy has ended.'), findsOneWidget);
      expect(find.text('Add the new one so Cove reminds you next year.'), findsOneWidget);
      expect(find.text('Ran out on'), findsOneWidget);
      // One burnt button: the card's.
      expect(find.byKey(V3PaperView.renewKey), findsNothing);
      expect(find.byKey(V3PaperView.dateBlockKey), findsNothing);

      phone.media.files.add(PaperPick(_pdf(9), photo: false, fileName: 'bike_2027.pdf'));
      await _tap(tester, find.byKey(V3PaperView.ranOutRenewKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.fileKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.nextKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.saveKey));
      await _until(tester, () async => find.byKey(V3AddPaperSheet.sheetKey).evaluate().isEmpty);

      // The old one moved down to Earlier versions.
      expect(find.byKey(V3PaperView.historyKey), findsOneWidget);
      expect(find.text('2026 policy', findRichText: true), findsOneWidget);
      expect(find.text('Until 10 Nov 2026 · 2 pages', findRichText: true), findsOneWidget);
      final versions = (await tester.runAsync(
        () => (phone.db.select(phone.db.localPaperVersions)..where((t) => t.paperId.equals(paper.id))).get(),
      ))!;
      expect(versions.where((v) => v.isCurrent), hasLength(1));
      expect(versions, hasLength(2));
    });

    _tw("Ran out on Ancy's phone: the card, with no button", (tester) async {
      final keys = HomeKeyStore();
      await tester.runAsync(() => keys.saveKey(_home, _bytes(32, 7)));
      final saba = await _Phone.create(tester, fixture: V3MoreFixture.dayOne(), keys: keys);
      final ancy = await _Phone.create(tester, viewer: _ancy, fixture: V3MoreFixture.dayOne(), keys: keys);
      ancy.now = DateTime(2026, 11, 25, 9);
      final paper = await _addWithFiles(tester, saba, visibility: 'both');
      await tester.runAsync(() => saba.relayTo(ancy));
      await _pump(tester, ancy, paperSheetPreview(paper.id));
      expect(find.byKey(V3PaperView.ranOutKey), findsOneWidget);
      expect(find.byKey(V3PaperView.ranOutRenewKey), findsNothing);
      expect(find.byKey(V3PaperView.fileElsewhereKey), findsOneWidget);
      expect(find.text('The file is on Saba’s phone'), findsOneWidget);
      expect(find.text('It shows here once Saba’s phone is online.'), findsOneWidget);
    });

    for (final n in [0, 1, 3]) {
      _tw('Earlier versions with $n', (tester) async {
        final phone = await _Phone.create(tester);
        final paper = await _addWithFiles(tester, phone, pages: 1);
        await tester.runAsync(() async {
          for (var i = 1; i <= n; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
            await _repo(phone).addNewVersion(paper.id, endsOn: '${2026 + i}-11-10', uploads: [PaperUpload(_pdf(20 + i))]);
          }
        });
        await _pump(tester, phone, paperSheetPreview(paper.id), size: const Size(393, 1600));
        final versions = (await tester.runAsync(
          () => (phone.db.select(phone.db.localPaperVersions)..where((t) => t.paperId.equals(paper.id))).get(),
        ))!;
        final earlier = versions.where((v) => !v.isCurrent).toList();
        expect(earlier, hasLength(n));
        if (n == 0) {
          expect(find.byKey(V3PaperView.historyKey), findsNothing);
          return;
        }
        expect(find.byKey(V3PaperView.historyKey), findsOneWidget);
        for (final v in earlier) {
          expect(find.byKey(V3PaperView.historyRowKey(v.id)), findsOneWidget);
        }
        // Newest first; each runs from the end of the one before.
        if (n == 3) {
          expect(find.text('2028 policy', findRichText: true), findsOneWidget);
          expect(find.text('10 Nov 2027 to 10 Nov 2028 · 1 page', findRichText: true), findsOneWidget);
          expect(find.text('10 Nov 2026 to 10 Nov 2027 · 1 page', findRichText: true), findsOneWidget);
          expect(find.text('Until 10 Nov 2026 · 1 page', findRichText: true), findsOneWidget);
        } else {
          expect(find.text('2026 policy', findRichText: true), findsOneWidget);
        }
        // Not run out: Add the new policy at the foot, with its line.
        expect(find.byKey(V3PaperView.renewKey), findsOneWidget);
        expect(find.text('The new one goes on top. This one moves to Earlier versions.'), findsOneWidget);
        // A version's file opens like any file.
        final oldest = earlier.firstWhere((v) => v.endsOn == '2026-11-10');
        await _tap(tester, find.byKey(V3PaperView.historyRowKey(oldest.id)));
        await _until(tester, () async => find.byKey(V3PaperViewerPage.pageKey).evaluate().isNotEmpty);
        expect(find.byKey(V3PaperViewerPage.pageKey), findsOneWidget);
      });
    }

    _tw('every state fits 320 x 568 at 200 percent', (tester) async {
      final phone = await _Phone.create(tester);
      phone.now = DateTime(2026, 11, 25, 9);
      const small = Size(320, 568);
      phone.lock.passes = false;
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false), size: small, textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(V3DocumentsLockGate.unlockKey));
      phone.lock.passes = true;
      phone.lock.screenLock = false;
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false), size: small, textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(V3DocumentsLockGate.settingsKey));
      phone.lock.screenLock = true;
      await _pump(tester, phone, const V3EditFoldersPage(hasBottomNav: false), size: small, textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(V3EditFoldersPage.doneKey));
      final paper = await _addWithFiles(tester, phone);
      await _pump(tester, phone, paperSheetPreview(paper.id), size: small, textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(V3PaperView.ranOutRenewKey));
    });
  });

  // ---------------------------------------------------------------------------
  group('V3.19d the file viewer (692:46437)', () {
    Future<void> openViewer(WidgetTester tester, _Phone phone, LocalPaper paper, {Size size = const Size(393, 852), double textScale = 1}) async {
      final version = (await tester.runAsync(
        () => (phone.db.select(phone.db.localPaperVersions)..where((t) => t.paperId.equals(paper.id))).getSingle(),
      ))!;
      await _pump(
        tester,
        phone,
        V3PaperViewerPage(versionId: version.id, homeId: _home, title: paper.name),
        size: size,
        textScale: textScale,
      );
      // Twelve pages decrypt one by one: give them longer than _until.
      for (var i = 0; i < 4 && find.byKey(V3PaperViewerPage.pagesKey).evaluate().isEmpty; i++) {
        await _until(tester, () async => find.byKey(V3PaperViewerPage.pagesKey).evaluate().isNotEmpty);
      }
      await _settle(tester, rounds: 3);
    }

    Future<void> swipe(WidgetTester tester) async {
      await tester.fling(find.byKey(V3PaperViewerPage.pagesKey), const Offset(-300, 0), 1000);
      await _settle(tester, rounds: 3);
    }

    String counter(WidgetTester tester) => tester.widget<V3InlineMonoText>(find.byKey(V3PaperViewerPage.counterKey)).text;

    _tw('dark, the name on top, ‹ and Share; one page has no counter', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone);
      await openViewer(tester, phone, paper);
      final scaffold = tester.widget<Scaffold>(find.byKey(V3PaperViewerPage.pageKey));
      expect(scaffold.backgroundColor, V3Colors.viewerGround);
      expect(find.text('Bike papers'), findsOneWidget);
      expect(find.byKey(V3PaperViewerPage.backKey), findsOneWidget);
      expect(find.byKey(V3PaperViewerPage.shareKey), findsOneWidget);
      expect(find.byKey(V3PaperViewerPage.imageKey(0)), findsOneWidget);
      expect(find.byKey(V3PaperViewerPage.counterKey), findsNothing);
    });

    _tw('three pages: "Page 1 of 3", a swipe turns to the next', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone, pages: 3);
      await openViewer(tester, phone, paper);
      expect(counter(tester), 'Page 1 of 3');
      await swipe(tester);
      expect(counter(tester), 'Page 2 of 3');
      await swipe(tester);
      expect(counter(tester), 'Page 3 of 3');
      await swipe(tester);
      expect(counter(tester), 'Page 3 of 3', reason: 'the last page stays');
    });

    _tw('twelve pages: every page is reachable', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone, pages: 12);
      await openViewer(tester, phone, paper);
      expect(counter(tester), 'Page 1 of 12');
      for (var i = 0; i < 11; i++) {
        await swipe(tester);
      }
      expect(counter(tester), 'Page 12 of 12');
      expect(find.byKey(V3PaperViewerPage.imageKey(11)), findsOneWidget);
    });

    _tw("a PDF's pages render as pages", (tester) async {
      final phone = await _Phone.create(tester);
      phone.pdfPageCount = 3;
      final paper = await _addWithFiles(tester, phone, pages: 1);
      await openViewer(tester, phone, paper);
      expect(counter(tester), 'Page 1 of 3');
      expect(find.byKey(V3PaperViewerPage.pdfKey(0)), findsOneWidget);
      await swipe(tester);
      expect(counter(tester), 'Page 2 of 3');
      expect(find.byKey(V3PaperViewerPage.pdfKey(1)), findsOneWidget);
    });

    _tw('Share hands the system sheet the decrypted files, named after the paper', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addWithFiles(tester, phone);
      await openViewer(tester, phone, paper);
      await _tap(tester, find.byKey(V3PaperViewerPage.shareKey));
      expect(phone.share.shared, hasLength(1));
      final files = phone.share.shared.single;
      expect([for (final f in files) f.name], ['Bike insurance 1.pdf', 'Bike insurance 2.pdf']);
      expect(files.first.bytes, _pdf(0), reason: 'decrypted, in order');
      expect(files.last.bytes, _pdf(1));
      expect(files.every((f) => f.mime == PaperFileLimits.pdf), isTrue);
      expect(phone.share.titles.single, 'Bike insurance');
    });

    test('the share copy is deleted when the sheet closes', () {
      final src = File('lib/v3/documents/paper_share.dart').readAsStringSync();
      final share = src.substring(src.indexOf('Future<void> share('));
      expect(share.indexOf('SharePlus.instance.share('), lessThan(share.indexOf('finally {')));
      expect(share.substring(share.indexOf('finally {')), contains('delete(recursive: true)'));
      expect(src, contains('appTemporaryDirectory()'));
      expect(paperShareFileName('Car insurance', index: 0, count: 1, mime: PaperFileLimits.pdf), 'Car insurance.pdf');
      expect(paperShareFileName('A/B: C', index: 1, count: 3, mime: PaperFileLimits.jpeg), 'AB C 2.jpg');
    });

    _tw('pinch zooms a page; a zoomed page does not turn', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone, pages: 3);
      await openViewer(tester, phone, paper);
      final centre = tester.getCenter(find.byKey(V3PaperViewerPage.zoomKey(0)));
      final a = await tester.startGesture(centre - const Offset(20, 0));
      final b = await tester.startGesture(centre + const Offset(20, 0));
      for (var i = 0; i < 10; i++) {
        await a.moveBy(const Offset(-10, 0));
        await b.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      final viewer = tester.widget<InteractiveViewer>(
        find.descendant(of: find.byKey(V3PaperViewerPage.zoomKey(0)), matching: find.byType(InteractiveViewer)),
      );
      expect(viewer.transformationController!.value.getMaxScaleOnAxis(), greaterThan(1.5));
      expect(viewer.maxScale, V3PaperViewerPage.maxScale);
      final pages = tester.widget<PageView>(find.byKey(V3PaperViewerPage.pagesKey));
      expect(pages.physics, isA<NeverScrollableScrollPhysics>());
      await swipe(tester);
      expect(counter(tester), 'Page 1 of 3');
    });

    _tw('labelled controls; the page count is a live region', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone, pages: 3);
      final handle = tester.ensureSemantics();
      await openViewer(tester, phone, paper);
      expect(tester.getSemantics(find.byKey(V3PaperViewerPage.backKey)), matchesSemantics(label: 'Back', isButton: true, hasTapAction: true, hasEnabledState: true, isEnabled: true));
      expect(tester.getSemantics(find.byKey(V3PaperViewerPage.shareKey)), matchesSemantics(label: 'Share', isButton: true, hasTapAction: true, hasEnabledState: true, isEnabled: true));
      final live = find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true && w.properties.label == 'Page 1 of 3');
      expect(live, findsOneWidget);
      expect(find.bySemanticsLabel('Bike papers'), findsOneWidget);
      handle.dispose();
    });

    for (final width in [393.0, 320.0]) {
      _tw('at ${width.toInt()} and 200% the name wraps and Share stays', (tester) async {
        final phone = await _Phone.create(tester);
        late LocalPaper paper;
        await tester.runAsync(() async {
          paper = await _repo(phone).addPaper(
            homeId: _home,
            folderId: _insurance,
            name: 'Two wheeler insurance certificate and receipt',
            ownerMemberId: phone.viewer,
            visibility: 'justOwner',
            uploads: [PaperUpload(v3TestPng(400, 300), photo: true)],
          );
        });
        await openViewer(tester, phone, paper, size: Size(width, 852), textScale: 2);
        expect(tester.takeException(), isNull);
        final share = tester.getRect(find.byKey(V3PaperViewerPage.shareKey));
        expect(share.right, lessThanOrEqualTo(width));
        expect(share.width, greaterThanOrEqualTo(V3Size.minTapTarget));
        final title = tester.getRect(find.byKey(V3PaperViewerPage.titleKey));
        expect(title.right, lessThanOrEqualTo(share.left));
        expect(title.height, greaterThan(15 * 2 * 1.5), reason: 'it wraps');
      });
    }

    _tw('a photo paper opens in the file viewer at the page tapped', (tester) async {
      final phone = await _Phone.create(tester);
      final paper = await _addPhotos(tester, phone, pages: 3);
      await _pump(tester, phone, paperSheetPreview(paper.id));
      await _until(tester, () async => find.byKey(V3PaperView.previewPageKey(0)).evaluate().isNotEmpty);
      await _until(tester, () async => find.byType(Image).evaluate().isNotEmpty);
      await _tap(tester, find.byKey(V3PaperView.previewPageKey(0)));
      await _until(tester, () async => find.byKey(V3PaperViewerPage.pageKey).evaluate().isNotEmpty);
      expect(find.byKey(V3PaperViewerPage.pageKey), findsOneWidget);
      expect(find.byType(V3PhotoViewerPage), findsNothing);
    });
  });

  group('V3.19d several pages (692:46463)', () {
    Uint8List pdfOf(int k) => Uint8List.fromList([...utf8.encode('%PDF-1.7\n'), ..._bytes(1000 * (k + 1), k)]);

    Future<void> openPages(WidgetTester tester, _Phone phone, int n) async {
      await _pump(tester, phone, const V3DocumentsPage(hasBottomNav: false));
      await _tap(tester, find.byKey(V3DocumentsPage.plusKey));
      for (var k = 0; k < n; k++) {
        phone.media.files.add(PaperPick(pdfOf(k), photo: false, fileName: 'lease.pdf'));
      }
      await _tap(tester, find.byKey(V3AddPaperSheet.fileKey));
      for (var k = 1; k < n; k++) {
        await _tap(tester, find.byKey(V3AddPaperSheet.addPageKey));
      }
    }

    String rowName(WidgetTester tester, int i) => tester
        .widget<V3InlineMonoText>(
          find.descendant(of: find.byKey(V3AddPaperSheet.pageKey(i)), matching: find.byType(V3InlineMonoText)),
        )
        .text;

    _tw('Pages: a row per page with a thumbnail, ⋮⋮, ×; + Add a page; Next', (tester) async {
      final phone = await _Phone.create(tester);
      await openPages(tester, phone, 3);
      expect(find.text('Pages'), findsOneWidget);
      expect(find.text('New document · 2/3', findRichText: true), findsOneWidget);
      expect(find.text('Three pages, in this order. Drag to change it.'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        expect(find.byKey(V3AddPaperSheet.pageThumbKey(i)), findsOneWidget);
        expect(find.byKey(V3AddPaperSheet.pageHandleKey(i)), findsOneWidget);
        expect(find.byKey(V3AddPaperSheet.removePageKey(i)), findsOneWidget);
        expect(rowName(tester, i), 'Page ${i + 1}');
      }
      expect(find.text('+ Add a page'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.byKey(V3AddPaperSheet.saveKey), findsNothing);
      expect(tester.getSize(find.byKey(V3AddPaperSheet.pageThumbKey(0))), const Size(36, 46));
    });

    _tw('reorder by drag and by the screen reader, remove with ×; saved in that order', (tester) async {
      final phone = await _Phone.create(tester);
      await openPages(tester, phone, 3);
      // Drag the first page below the second: 2, 1, 3.
      final size = tester.getSize(find.byKey(V3AddPaperSheet.pageKey(0)));
      final g = await tester.startGesture(tester.getCenter(find.byKey(V3AddPaperSheet.pageHandleKey(0))));
      await tester.pump(const Duration(milliseconds: 50));
      for (var i = 0; i < 20; i++) {
        await g.moveBy(Offset(0, size.height * 1.2 / 20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await _settle(tester);
      // Move the (new) last page up with the screen reader's action: 2, 3, 1.
      final row = tester.widget<Semantics>(
        find.ancestor(of: find.byKey(V3AddPaperSheet.pageKey(2)), matching: find.byType(Semantics)).first,
      );
      final actions = row.properties.customSemanticsActions!;
      expect(actions.keys.map((a) => a.label), ['Move Page 3 up'], reason: 'the last page only moves up');
      actions.values.single();
      await _settle(tester);
      // Remove the first row: 3, 1.
      await _tap(tester, find.byKey(V3AddPaperSheet.removePageKey(0)));
      expect(find.text('Two pages, in this order. Drag to change it.'), findsOneWidget);
      expect(phone.sealedFiles(), isEmpty, reason: 'nothing is saved before Save document');

      await _tap(tester, find.byKey(V3AddPaperSheet.nextKey));
      await tester.enterText(find.byKey(V3AddPaperSheet.nameKey), 'Lease');
      await _tap(tester, find.byKey(V3AddPaperSheet.saveKey));
      await _until(tester, () async => find.byKey(V3AddPaperSheet.sheetKey).evaluate().isEmpty);
      final p = (await tester.runAsync(phone.papers))!.firstWhere((p) => p.name == 'Lease');
      final files = (await tester.runAsync(() async {
        final v = await (phone.db.select(phone.db.localPaperVersions)..where((t) => t.paperId.equals(p.id))).getSingle();
        return (phone.db.select(phone.db.localPaperFiles)
              ..where((t) => t.versionId.equals(v.id))
              ..orderBy([(t) => OrderingTerm.asc(t.position)]))
            .get();
      }))!;
      expect([for (final f in files) f.bytes], [pdfOf(2).length, pdfOf(0).length]);
      expect(files.map((f) => f.id).toSet(), hasLength(2), reason: 'each page is its own file id');
    });

    _tw('removing the last page goes back to the form; the Pages row opens Pages again', (tester) async {
      final phone = await _Phone.create(tester);
      await openPages(tester, phone, 2);
      await _tap(tester, find.byKey(V3AddPaperSheet.nextKey));
      expect(find.byKey(V3AddPaperSheet.pagesRowKey), findsOneWidget);
      expect(find.byKey(V3AddPaperSheet.photoKey), findsNothing);
      await _tap(tester, find.byKey(V3AddPaperSheet.pagesRowKey));
      expect(find.byKey(V3AddPaperSheet.pagesStepKey), findsOneWidget);
      await _tap(tester, find.byKey(V3AddPaperSheet.removePageKey(1)));
      expect(find.text('One page.'), findsOneWidget);
      await _tap(tester, find.byKey(V3AddPaperSheet.removePageKey(0)));
      expect(find.byKey(V3AddPaperSheet.pagesStepKey), findsNothing);
      expect(find.byKey(V3AddPaperSheet.photoKey), findsOneWidget);
    });

    test('the line counts in words to ten', () {
      expect(paperPagesLine(3), 'Three pages, in this order. Drag to change it.');
      expect(paperPagesLine(10), 'Ten pages, in this order. Drag to change it.');
      expect(paperPagesLine(12), '12 pages, in this order. Drag to change it.');
      expect(paperPagesLine(1), 'One page.');
    });
  });
}
