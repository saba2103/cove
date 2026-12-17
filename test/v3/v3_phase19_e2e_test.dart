// V3.19j item 1: Phase 19 end to end. The real pages over in-memory
// databases with the More fixture (Documents, Mood, To-do), the account
// fixtures (Accounts & cards), the Time harnesses (Routines, Habits), and two
// phones (`user_saba`, `user_ancy`) over the Phase 18 fake bucket
// (`phase18_two_phones.dart`) for the files. Never the live project.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/documents_providers.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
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
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:cove/v3/more/mood/mood_form.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_add_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_day_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_sheets.dart';
import 'package:cove/v3/more/mood/v3_mood_widgets.dart';
import 'package:cove/v3/more/v3_more_page.dart';
import 'package:cove/v3/more/v3_todo_archived_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/more/v3_todo_sheets.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../helpers/phase18_two_phones.dart';
import 'paper_sheet_harness.dart';
import 'paper_viewer_fakes.dart';
import 'time/habits_harness.dart';
import 'time/routines_harness.dart';
import 'time/time_page_harness.dart';
import 'v3_photo_viewer_test.dart' show v3TestPng;

const String _home = V3MoreFixture.homeId;
const String _you = V3MoreFixture.youId;
const String _ancy = V3MoreFixture.ancyId;
const String _insurance = 'doc_folder:$_home:insurance';
const String _vehicle = 'doc_folder:$_home:vehicle';

Uint8List _pdf(int seed) {
  final r = Random(seed);
  return Uint8List.fromList([...utf8.encode('%PDF-1.7\n'), ...List<int>.generate(3000, (_) => r.nextInt(256))]);
}

// ---------------------------------------------------------------------------
// One phone's providers, shared by the More fixture phone and the P18 phones.

class _Auth extends AuthNotifier {
  _Auth(this.id);
  final String id;
  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(CoveUser(id: id, email: '$id@example.com'));
}

class _Home extends ActiveHomeNotifier {
  _Home(this.id);
  final String id;
  @override
  String? build() => id;
}

class _Lock implements DeviceLock {
  bool screenLock = true;
  bool passes = true;
  int prompts = 0;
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

class _PaperMedia implements PaperMedia {
  final List<PaperPick> files = [];
  @override
  Future<PaperPick?> takePhoto() async => null;
  @override
  Future<PaperPick?> pickFile() async => files.isEmpty ? null : files.removeAt(0);
}

class _MoodMedia implements V3MoodMedia {
  _MoodMedia(this.photoBytes, this.voiceBytes);
  final Uint8List photoBytes;
  final Uint8List voiceBytes;
  String? recordingTo;
  @override
  Future<List<int>?> photo({required bool camera}) async => photoBytes;
  @override
  Future<bool> startRecording(String path) async {
    recordingTo = path;
    return true;
  }

  @override
  Future<void> stopRecording() async {
    final p = recordingTo;
    if (p != null) File(p).writeAsBytesSync(voiceBytes);
  }

  @override
  Future<void> play(String path) async {}
  @override
  Future<void> stopPlaying() async {}
  @override
  Future<Duration?> lengthOf(String path) async => const Duration(seconds: 3);
  @override
  Stream<void> get playbackDone => const Stream.empty();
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

/// The providers of one phone: its database, viewer, home, files, key,
/// writer, lock and media.
class _Rig {
  _Rig({
    required this.db,
    required this.viewer,
    required this.home,
    required this.root,
    required this.scratch,
    required this.keys,
    required this.writer,
    required this.now,
    this.moodUploads,
  });

  final AppDatabase db;
  final String viewer;
  final String home;
  final Directory root;
  final Directory scratch;
  final HomeKeyStore keys;
  final MoreWriter writer;
  final DateTime now;
  final MoodFileUploads? moodUploads;
  final lock = _Lock();
  final settings = _Settings();
  final paperMedia = _PaperMedia();
  final moodMedia = _MoodMedia(p18Jpeg(3000, 1), p18M4a(5000, 2));
  final events = <(String, Map<String, dynamic>)>[];

  bool get isSaba => viewer == _you || viewer == p18Saba;

  List<Override> get overrides => [
        appDatabaseProvider.overrideWithValue(db),
        activeHomeIdProvider.overrideWith(() => _Home(home)),
        authProvider.overrideWith(() => _Auth(viewer)),
        v3HomeHeaderProvider.overrideWithValue(
          V3HomeHeaderData(
            viewer: V3AvatarPerson(name: isSaba ? 'Saba' : 'Ancy'),
            partner: V3AvatarPerson(name: isSaba ? 'Ancy' : 'Saba'),
            currentUserId: viewer,
            partnerUserId: viewer == _you
                ? _ancy
                : viewer == _ancy
                    ? _you
                    : viewer == p18Saba
                        ? p18Ancy
                        : p18Saba,
          ),
        ),
        homeClockNowProvider.overrideWithValue(now),
        v3MoreShowUnshippedProvider.overrideWithValue(true),
        v3MoodWriterProvider.overrideWithValue(writer),
        if (moodUploads != null) v3MoodFileUploadsProvider.overrideWithValue(moodUploads),
        v3MoodFileVaultProvider.overrideWithValue(
          MoodFileVault(keyStore: keys, root: () async => root, scratch: () async => scratch),
        ),
        v3MoodFilesRootProvider.overrideWithValue(() async => root),
        v3MoodScratchRootProvider.overrideWithValue(() async => scratch),
        v3MoodMediaProvider.overrideWithValue(moodMedia),
        v3PaperFilesRootProvider.overrideWithValue(() async => root),
        homeKeyStoreProvider.overrideWithValue(keys),
        deviceLockProvider.overrideWithValue(lock),
        phoneSettingsProvider.overrideWithValue(settings),
        paperLockIsWebProvider.overrideWithValue(false),
        v3PaperMediaProvider.overrideWithValue(paperMedia),
        v3PaperPdfPagesProvider.overrideWithValue(FakePaperPdfPages(() => 1)),
        v3PaperShareProvider.overrideWithValue(FakePaperShare()),
        v3PaperPdfRendererProvider.overrideWithValue(null),
        notificationServiceProvider.overrideWithValue(NotificationService(appDatabase: db, notificationSink: _Sink())),
        coveEmitActionProvider.overrideWithValue(({
          required String eventType,
          required Map<String, dynamic> payload,
          String? targetHomeId,
        }) async {
          events.add((eventType, payload));
          await LocalStateStoreImpl(db).applyEvent(
            homeId: home,
            eventType: eventType,
            payload: payload,
            timestamp: now.toUtc(),
            authorId: viewer,
          );
        }),
      ];
}

/// Saba's phone with the More fixture (Wed 21 Oct 2026).
Future<_Rig> _fixturePhone(WidgetTester tester, {V3MoreFixture? fixture, DateTime? now}) async {
  late _Rig rig;
  await tester.runAsync(() async {
    final db = AppDatabase(NativeDatabase.memory());
    await (fixture ?? V3MoreFixture.today()).insertInto(db);
    final root = await Directory.systemTemp.createTemp('cove_v319j_');
    final scratch = await Directory.systemTemp.createTemp('cove_v319j_s_');
    final keys = HomeKeyStore();
    await keys.saveKey(_home, Uint8List.fromList(List<int>.filled(32, 7)));
    late _Rig r;
    Future<void> dispatch({required String eventType, required Map<String, dynamic> payload, String? homeId}) async {
      r.events.add((eventType, payload));
      await LocalStateStoreImpl(db).applyEvent(
        homeId: homeId ?? _home,
        eventType: eventType,
        payload: payload,
        timestamp: DateTime.now().toUtc(),
        authorId: _you,
      );
    }

    r = _Rig(
      db: db,
      viewer: _you,
      home: _home,
      root: root,
      scratch: scratch,
      keys: keys,
      writer: MoreWriter(db: db, dispatch: dispatch),
      now: now ?? V3MoreFixture.now,
    );
    rig = r;
  });
  addTearDown(() async {
    await rig.db.close();
    for (final d in [rig.root, rig.scratch]) {
      if (d.existsSync()) d.deleteSync(recursive: true);
    }
  });
  return rig;
}

/// The rig for a P18 phone (two phones, one bucket).
Future<_Rig> _p18Rig(WidgetTester tester, P18Phone p, {DateTime? now}) async {
  final scratch = (await tester.runAsync(() => Directory.systemTemp.createTemp('cove_v319j_s_')))!;
  addTearDown(() async {
    if (scratch.existsSync()) scratch.deleteSync(recursive: true);
  });
  return _Rig(
    db: p.db,
    viewer: p.userId,
    home: p18Home,
    root: p.root,
    scratch: scratch,
    keys: p.keys,
    writer: p.writer,
    now: now ?? DateTime(2026, 12, 10, 20, 30),
    moodUploads: p.moodUploads,
  );
}

Future<void> _settle(WidgetTester tester, {int rounds = 10}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
  }
}

Future<void> _settleFiles(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await _settle(tester);
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  // The folder strips hit-test through their stack, not their name.
  await tester.tap(f, warnIfMissed: false);
  await _settle(tester);
}

Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 60 && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }
}

Future<void> _pump(
  WidgetTester tester,
  List<Override> overrides,
  Widget page, {
  Size size = const Size(393, 852),
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: CoveTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: V3ToastHost(autoDismiss: false, child: page),
      ),
    ),
  );
  await _settle(tester);
}

void _tw(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

Future<List<LocalPaper>> _papers(WidgetTester tester, _Rig r) async =>
    (await tester.runAsync(() => r.db.getPapers(r.home)))!;

PapersRepository _repo(_Rig r) => PapersRepository(
      db: r.db,
      writer: r.writer,
      files: PaperFileStore(db: r.db, keyStore: r.keys, root: () async => r.root),
    );

LocalMoodEntry _entry(String member, String date, {bool shared = false}) => LocalMoodEntry(
      id: moodEntryId(member, date),
      homeId: _home,
      memberId: member,
      date: date,
      level: 4,
      fine: 70,
      feelingsJson: '["Calm"]',
      isShared: shared,
      createdAt: V3MoreFixture.now.toUtc(),
      updatedAt: V3MoreFixture.now.toUtc(),
    );

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
    V3AutoPaymentOpenGate.resetTestState();
  });

  // -------------------------------------------------------------------------
  group('Documents', () {
    _tw('the closed stack; every folder opens and closes in place; a paper '
        'from an open folder comes back to it', (tester) async {
      final r = await _fixturePhone(tester);
      await _pump(tester, r.overrides, const V3DocumentsPage(hasBottomNav: false));
      expect(find.byKey(V3DocStack.stackKey), findsOneWidget);
      expect(find.text('17 documents · 2 due'), findsOneWidget);
      expect(find.text(kDocumentsFootLine), findsOneWidget);
      final folders = (await tester.runAsync(() => r.db.getDocFolders(_home)))!;
      expect(folders, hasLength(8));
      for (final f in folders) {
        expect(find.byKey(V3DocStack.folderKey(f.id)), findsOneWidget, reason: f.name);
      }

      for (final f in folders) {
        await _tap(tester, find.byKey(V3DocStack.nameKey(f.id)));
        expect(find.byKey(V3DocStack.addPaperKey), findsOneWidget, reason: '${f.name} is open');
        final others = folders.where((o) => o.id != f.id);
        for (final o in others) {
          expect(find.byKey(V3DocStack.folderKey(o.id)), findsNothing, reason: '${o.name} hides under ${f.name}');
        }
        await _tap(tester, find.byKey(V3DocumentsPage.backKey));
        expect(find.byKey(V3DocStack.addPaperKey), findsNothing, reason: '${f.name} closed');
        for (final o in folders) {
          expect(find.byKey(V3DocStack.folderKey(o.id)), findsOneWidget);
        }
        expect(find.byType(V3DocumentsPage), findsOneWidget, reason: 'the arrow closed, not left');
      }

      // A paper from an open folder, then back lands on the open folder.
      await _tap(tester, find.byKey(V3DocStack.nameKey(_insurance)));
      await _tap(tester, find.byKey(V3DocStack.paperRowKey('paper_car_insurance')));
      expect(find.byType(V3ItemSheet), findsOneWidget);
      expect(find.byKey(V3PaperView.pageKey), findsOneWidget);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byType(V3ItemSheet), findsNothing);
      expect(find.byKey(V3DocStack.paperRowKey('paper_car_insurance')), findsOneWidget);
      expect(find.byKey(V3DocStack.addPaperKey), findsOneWidget);
    });

    _tw('Add a document into an open folder: the folder is picked, it lands there '
        'open, with its pages', (tester) async {
      final r = await _fixturePhone(tester);
      await _pump(tester, r.overrides, const V3DocumentsPage(hasBottomNav: false));
      await _tap(tester, find.byKey(V3DocStack.nameKey(_vehicle)));
      await _tap(tester, find.byKey(V3DocStack.addPaperKey));
      expect(find.byKey(V3AddPaperSheet.sheetKey), findsOneWidget);
      expect(tester.widget<V3Chip>(find.byKey(V3AddPaperSheet.folderKey(_vehicle))).selected, isTrue);
      r.paperMedia.files
        ..add(PaperPick(_pdf(1), photo: false, fileName: 'bike_rc.pdf'))
        ..add(PaperPick(_pdf(2), photo: false, fileName: 'bike_rc_back.pdf'));
      await _tap(tester, find.byKey(V3AddPaperSheet.fileKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.addPageKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.nextKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.saveKey));
      await _until(tester, () => find.byKey(V3AddPaperSheet.sheetKey).evaluate().isEmpty);
      final p = (await _papers(tester, r)).firstWhere((p) => p.name == 'Bike rc');
      expect(p.folderId, _vehicle);
      expect(p.visibility, 'justOwner', reason: 'Just you by default');
      expect(r.events.where((e) => e.$1 == 'paper_saved'), isEmpty, reason: 'a Just you paper sends nothing');
      await _until(tester, () => find.byKey(V3DocStack.paperRowKey(p.id)).evaluate().isNotEmpty);
      expect(find.byKey(V3DocStack.paperRowKey(p.id)), findsOneWidget);
      final versions = (await tester.runAsync(
        () => (r.db.select(r.db.localPaperVersions)..where((t) => t.paperId.equals(p.id))).get(),
      ))!;
      final files = (await tester.runAsync(
        () => (r.db.select(r.db.localPaperFiles)..where((t) => t.versionId.equals(versions.single.id))).get(),
      ))!;
      expect(files, hasLength(2));
    });

    _tw('Edit folders with papers: they move to the folder picked, then it goes',
        (tester) async {
      final r = await _fixturePhone(tester);
      final inInsurance = {
        for (final p in await _papers(tester, r))
          if (p.folderId == _insurance) p.id,
      };
      expect(inInsurance, isNotEmpty);
      await _pump(tester, r.overrides, const V3DocumentsPage(hasBottomNav: false));
      await _tap(tester, find.byKey(V3DocumentsPage.editFoldersKey));
      expect(find.byKey(V3EditFoldersPage.pageKey), findsOneWidget);
      await _tap(tester, find.byKey(V3EditFoldersPage.binKey(_insurance)));
      expect(find.byKey(V3DeleteFolderPopup.toKey(_insurance)), findsNothing);
      await _tap(tester, find.byKey(V3DeleteFolderPopup.toKey(_vehicle)));
      await _tap(tester, find.byKey(V3DeleteFolderPopup.yesKey));
      final papers = await _papers(tester, r);
      expect({for (final p in papers) if (inInsurance.contains(p.id)) p.folderId}, {_vehicle});
      final folders = (await tester.runAsync(() => r.db.getDocFolders(_home)))!;
      expect(folders.map((f) => f.id), isNot(contains(_insurance)));
      expect(folders, hasLength(7));
      expect(find.text('7 folders'), findsOneWidget);
    });

    _tw('Locked, then Unlock; No screen lock, then Open settings', (tester) async {
      final r = await _fixturePhone(tester);
      r.lock.passes = false;
      await _pump(tester, r.overrides, const V3DocumentsPage(hasBottomNav: false));
      expect(find.text('Your documents are locked'), findsOneWidget);
      expect(find.byKey(V3DocStack.stackKey), findsNothing);
      expect(find.text('Car insurance'), findsNothing);
      r.lock.passes = true;
      await _tap(tester, find.byKey(V3DocumentsLockGate.unlockKey));
      expect(find.byKey(V3DocStack.stackKey), findsOneWidget);

      final n = await _fixturePhone(tester);
      n.lock.screenLock = false;
      await _pump(tester, n.overrides, const V3DocumentsPage(hasBottomNav: false));
      expect(find.text('Set a screen lock first'), findsOneWidget);
      expect(find.byKey(V3DocStack.stackKey), findsNothing);
      expect(find.byKey(V3DocumentsLockGate.unlockKey), findsNothing);
      expect(n.lock.prompts, 0);
      await _tap(tester, find.byKey(V3DocumentsLockGate.settingsKey));
      expect(n.settings.opened, 1);
    });

    _tw('ran out: Add the new policy; the old one is under Earlier versions',
        (tester) async {
      final r = await _fixturePhone(tester, now: DateTime(2026, 11, 25, 9));
      late LocalPaper paper;
      await tester.runAsync(() async {
        paper = await _repo(r).addPaper(
          homeId: _home,
          folderId: _insurance,
          name: 'Bike insurance',
          ownerMemberId: _you,
          visibility: 'justOwner',
          endsOn: '2026-11-10',
          kind: 'renews',
          uploads: [PaperUpload(_pdf(3))],
        );
      });
      await _pump(tester, r.overrides, paperSheetPreview(paper.id));
      expect(find.byKey(V3PaperView.ranOutKey), findsOneWidget);
      expect(find.text('This policy has ended.'), findsOneWidget);
      r.paperMedia.files.add(PaperPick(_pdf(9), photo: false, fileName: 'bike_2027.pdf'));
      await _tap(tester, find.byKey(V3PaperView.ranOutRenewKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.fileKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.nextKey));
      await _tap(tester, find.byKey(V3AddPaperSheet.saveKey));
      await _until(tester, () => find.byKey(V3AddPaperSheet.sheetKey).evaluate().isEmpty);
      expect(find.byKey(V3PaperView.historyKey), findsOneWidget);
      expect(find.text('Earlier versions'), findsWidgets);
      final versions = (await tester.runAsync(
        () => (r.db.select(r.db.localPaperVersions)..where((t) => t.paperId.equals(paper.id))).get(),
      ))!;
      expect(versions, hasLength(2));
      expect(versions.where((v) => v.isCurrent), hasLength(1));
      final old = versions.firstWhere((v) => !v.isCurrent);
      expect(find.byKey(V3PaperView.historyRowKey(old.id)), findsOneWidget);
    });

    _tw('the viewer with several pages turns through them all', (tester) async {
      final r = await _fixturePhone(tester);
      late LocalPaper paper;
      await tester.runAsync(() async {
        paper = await _repo(r).addPaper(
          homeId: _home,
          folderId: _insurance,
          name: 'Bike papers',
          ownerMemberId: _you,
          visibility: 'justOwner',
          endsOn: '2027-11-10',
          kind: 'renews',
          uploads: [for (var i = 0; i < 3; i++) PaperUpload(v3TestPng(400, 300, shade: 60 + i * 10), photo: true)],
        );
      });
      final version = (await tester.runAsync(
        () => (r.db.select(r.db.localPaperVersions)..where((t) => t.paperId.equals(paper.id))).getSingle(),
      ))!;
      await _pump(tester, r.overrides, V3PaperViewerPage(versionId: version.id, homeId: _home, title: paper.name));
      await _until(tester, () => find.byKey(V3PaperViewerPage.pagesKey).evaluate().isNotEmpty);
      String counter() => tester.widget<V3InlineMonoText>(find.byKey(V3PaperViewerPage.counterKey)).text;
      expect(find.text('Bike papers'), findsOneWidget);
      expect(counter(), 'Page 1 of 3');
      for (final want in ['Page 2 of 3', 'Page 3 of 3']) {
        await tester.fling(find.byKey(V3PaperViewerPage.pagesKey), const Offset(-300, 0), 1000);
        await _settle(tester, rounds: 3);
        expect(counter(), want);
      }
    });
  });

  // -------------------------------------------------------------------------
  group('Accounts & cards', () {
    _tw('Together, then Saba, then Ancy through the view switch', (tester) async {
      final fixture = V3AccountFixtures.passbooks();
      await withClock(Clock.fixed(fixture.now), () async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          ProviderScope(
            overrides: fixture.providerOverrides(),
            child: MediaQuery(
              data: const MediaQueryData(size: Size(393, 1600), disableAnimations: true),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: CoveTheme.lightTheme,
                home: const V3ToastHost(
                  autoDismiss: false,
                  child: V3AccountsAndCardsPage(hasBottomNav: false),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        Set<String> last4() => {for (final p in tester.widgetList<V3Passbook>(find.byType(V3Passbook))) p.last4};
        String note() => tester.widget<V3InlineMonoText>(find.byKey(V3AccountsAndCardsPage.heroSublineKey)).text;

        expect(last4(), {'7781', '4410', '2290', '6015'});
        expect(find.byType(V3CardFace), findsNWidgets(6));
        expect(note(), "Yours ₹1,14,459 · Ancy's ₹16,511");

        for (final (view, want, cards, line) in [
          (V3View.viewer, {'7781', '4410', '6015'}, 3, 'From HDFC Bank ··7781. Salary lands on 1 Nov.'),
          (V3View.partner, {'2290'}, 3, 'From ICICI Bank ··2290. Salary lands on 1 Nov.'),
          (V3View.together, {'7781', '4410', '2290', '6015'}, 6, "Yours ₹1,14,459 · Ancy's ₹16,511"),
        ]) {
          await tester.tap(find.byKey(V3ViewKeys.pill));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3ViewKeys.row(view)));
          await tester.pumpAndSettle();
          expect(last4(), want, reason: '$view');
          expect(find.byType(V3CardFace), findsNWidgets(cards), reason: '$view');
          expect(note(), line, reason: '$view');
        }
        // No full account or card number anywhere on the page.
        final texts = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').join(' ');
        expect(RegExp(r'\d{8,}').hasMatch(texts), isFalse);
      });
    });
  });

  // -------------------------------------------------------------------------
  group('Mood', () {
    _tw('0, 1, 2 then 3 check-ins: day one, not enough yet, then insights',
        (tester) async {
      final r = await _fixturePhone(tester, fixture: V3MoreFixture.dayOne());
      Future<void> show() => _pump(tester, r.overrides, const V3MoodPage(hasBottomNav: false));
      String? title() {
        final f = find.byKey(V3MoodPage.notEnoughTitleKey);
        return f.evaluate().isEmpty ? null : tester.widget<Text>(f).data;
      }

      await show();
      expect(find.byKey(V3MoodPage.dayOneKey), findsOneWidget);

      await tester.runAsync(() => r.db.into(r.db.localMoodEntries).insert(_entry(_you, '2026-10-20')));
      await show();
      expect(find.byKey(V3MoodPage.dayOneKey), findsNothing);
      expect(find.text('NOT ENOUGH YET'), findsOneWidget);
      expect(title(), moodNotEnoughLine(1));

      // Ancy's shared day counts; her private one never reaches this phone
      // in real life, and does not count if it is here.
      await tester.runAsync(() => r.db.batch((b) => b.insertAll(r.db.localMoodEntries, [
            _entry(_ancy, '2026-10-19', shared: true),
            _entry(_ancy, '2026-10-18'),
          ])));
      await show();
      expect(title(), moodNotEnoughLine(2));

      // The third: Add today, shared by default.
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(5)));
      await _tap(tester, find.byKey(V3MoodAddSheet.saveKey));
      await _settleFiles(tester);
      expect(title(), isNull);
      expect(find.byKey(V3MoodPage.weekKey), findsOneWidget);
      expect(find.text('3 CHECK-INS', findRichText: true), findsOneWidget);
      expect(r.events.map((e) => e.$1), [MoreEventTypes.moodEntrySaved]);
    });
  });

  // -------------------------------------------------------------------------
  group('To-do', () {
    _tw('new, rename, archive, bring back, delete with open to-dos', (tester) async {
      final r = await _fixturePhone(tester);
      await _pump(tester, r.overrides, const V3TodoPage());
      Future<void> nameAndSave(String name) async {
        await tester.enterText(find.byKey(V3TodoListNameSheet.fieldKey), name);
        await tester.pump(kDoubleTapTimeout);
        await tester.tap(find.byKey(V3TodoListNameSheet.saveKey));
        await _settle(tester);
      }

      Future<void> menu(V3TodoListAction a) async {
        await _tap(tester, find.byKey(V3TodoPage.listMenuKey));
        await _tap(tester, find.byKey(V3TodoListMenuSheet.actionKey(a)));
      }

      // New.
      await _tap(tester, find.byKey(V3TodoPage.newListChipKey));
      await nameAndSave('Diwali');
      expect(find.text('Add to Diwali'), findsOneWidget);
      final list = (await tester.runAsync(
        () => (r.db.select(r.db.localLists)..where((t) => t.name.equals('Diwali'))).getSingle(),
      ))!;
      // One write per runAsync: a second await inside one, with the page's
      // streams live, does not come back.
      await tester.runAsync(() => r.db.batch((b) => b.insertAll(r.db.localListItems, [
            for (var i = 0; i < 2; i++)
              LocalListItemsCompanion.insert(
                id: 'diwali_$i',
                homeId: _home,
                listId: list.id,
                title: 'Lamps $i',
                createdAt: DateTime.utc(2026, 10, 20),
                createdBy: _you,
              ),
          ])));
      await _settle(tester);

      // Rename.
      await menu(V3TodoListAction.rename);
      await nameAndSave('Diwali 2026');
      expect(find.text('Add to Diwali 2026'), findsOneWidget);
      expect(r.events.last.$1, 'list_renamed');

      // Archive: the to-dos stay.
      await menu(V3TodoListAction.archive);
      expect(find.byKey(V3TodoPage.chipKey(list.id)), findsNothing);
      expect(await tester.runAsync(() => r.db.purgeOrphanedAndArchivedListItems(_home).then((_) => r.db.select(r.db.localListItems).get())),
          predicate<List<LocalListItem>>((items) => items.where((i) => i.listId == list.id).length == 2));

      // Bring back from Archived lists.
      await menu(V3TodoListAction.archived);
      expect(find.byKey(V3TodoArchivedPage.pageKey), findsOneWidget);
      expect(find.text('Diwali 2026'), findsOneWidget);
      await _tap(tester, find.byKey(V3TodoArchivedPage.bringBackKey(list.id)));
      expect(find.byKey(V3TodoArchivedPage.emptyKey), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await _settle(tester);
      expect(find.byKey(V3TodoPage.chipKey(list.id)), findsOneWidget);

      // Delete with 2 open: says so, then the list and its to-dos go.
      await _tap(tester, find.byKey(V3TodoPage.chipKey(list.id)));
      await menu(V3TodoListAction.delete);
      expect(find.text('Its 2 open to-dos go too, for both of you.'), findsOneWidget);
      await _tap(tester, find.byKey(V3TodoDeleteListSheet.confirmKey));
      await tester.pump(PendingDeleteService.defaultToastDuration);
      await _settle(tester);
      final left = (await tester.runAsync(
        () => (r.db.select(r.db.localListItems)..where((t) => t.listId.equals(list.id))).get(),
      ))!;
      expect(left, isEmpty);
      expect(r.events.last.$1, 'list_deleted');
      expect(find.byKey(V3TodoPage.chipKey(list.id)), findsNothing);
    });
  });

  // -------------------------------------------------------------------------
  group('Every empty page and More\'s day one', () {
    _tw('To-do, Mood, Documents and Archived lists on a fresh phone; one item '
        'makes each go', (tester) async {
      final empty = await _fixturePhone(tester, fixture: V3MoreFixture.dayOne());
      final full = await _fixturePhone(tester);
      for (final (page, key) in [
        (const V3TodoPage() as Widget, V3TodoPage.dayOneKey),
        (const V3MoodPage(hasBottomNav: false), V3MoodPage.dayOneKey),
        (const V3DocumentsPage(hasBottomNav: false), V3DocumentsPage.dayOneKey),
      ]) {
        await _pump(tester, empty.overrides, page);
        expect(find.byKey(key), findsOneWidget, reason: '$page empty');
        await _pump(tester, full.overrides, page);
        expect(find.byKey(key), findsNothing, reason: '$page with data');
      }
      await _pump(tester, empty.overrides, const V3TodoArchivedPage());
      expect(find.byKey(V3TodoArchivedPage.emptyKey), findsOneWidget);
      expect(find.text('Nothing archived yet'), findsOneWidget);
    });

    _tw('Accounts & cards: day one with nothing, gone with one card', (tester) async {
      for (final (fixture, dayOne) in [
        (V3AccountFixtures.dayOne(), true),
        (V3AccountFixtures.oneCardOnly(), false),
      ]) {
        await withClock(Clock.fixed(fixture.now), () async {
          await loadV3GoldenAssets(tester);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(ProviderScope(
            key: UniqueKey(),
            overrides: fixture.providerOverrides(),
            child: MaterialApp(
              theme: CoveTheme.lightTheme,
              home: const V3ToastHost(autoDismiss: false, child: V3AccountsAndCardsPage(hasBottomNav: false)),
            ),
          ));
          await tester.pumpAndSettle();
        });
        expect(find.byKey(V3AccountsAndCardsPage.dayOneBodyKey), dayOne ? findsOneWidget : findsNothing);
      }
    });

    for (final (name, page, empty, full, headline) in [
      (
        'Routines',
        () => const V3RoutinesPage(hasBottomNav: false),
        () => routinesOverrides(sources: const V3TimeSources()),
        () => routinesOverrides(sources: timeSourcesWith()),
        'No routines yet',
      ),
      (
        'Habits',
        () => const V3HabitsPage(hasBottomNav: false),
        () => habitsOverrides(sources: const V3TimeSources()),
        () => habitsOverrides(),
        'No habits yet',
      ),
    ]) {
      _tw('$name: the day-one empty page, gone with one item', (tester) async {
        for (final (overrides, isEmpty) in [(empty(), true), (full(), false)]) {
          await loadV3GoldenAssets(tester);
          await tester.pumpWidget(const SizedBox());
          await withClock(Clock.fixed(kTimePageNow), () async {
            await tester.pumpWidget(ProviderScope(
              key: UniqueKey(),
              overrides: overrides,
              child: MaterialApp(theme: buildV3GoldenTheme(), home: page()),
            ));
            await tester.pumpAndSettle();
          });
          expect(find.byType(V3EmptyPage), isEmpty ? findsOneWidget : findsNothing, reason: name);
          expect(find.text(headline), isEmpty ? findsOneWidget : findsNothing);
          if (isEmpty) {
            expect(find.text('None yet'), findsOneWidget);
            expect(find.text('HOW IT SHOWS'), findsOneWidget);
            expect(find.byKey(V3EmptyPage.ghostKey), findsOneWidget);
          }
        }
      });
    }

    _tw('More, day one: each card says what to add first', (tester) async {
      final m = V3MoreFixture.dayOne();
      await loadV3GoldenAssets(tester);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...V3AccountFixtures.dayOne().providerOverrides(),
          v3MoreShowUnshippedProvider.overrideWithValue(true),
          v3DocumentsAccessProvider.overrideWithValue(V3DocumentsAccess.available),
          activeHomeAllListItemsProvider.overrideWithValue(AsyncData<List<LocalListItem>>(m.items)),
          v3MoreMoodEntriesProvider.overrideWithValue(AsyncData<List<LocalMoodEntry>>(m.moodEntries)),
          v3MorePapersProvider.overrideWithValue(AsyncData<List<LocalPaper>>(m.papers)),
        ],
        child: MaterialApp(
          theme: CoveTheme.lightTheme,
          home: const V3ToastHost(autoDismiss: false, child: V3MorePage()),
        ),
      ));
      await tester.pumpAndSettle();
      String line(V3MoreDoor d) => tester.widget<V3MoreDoorCard>(find.byKey(V3MorePage.doorKey(d))).line ?? '';
      expect(line(V3MoreDoor.todo), 'Nothing on the list yet');
      expect(line(V3MoreDoor.mood), 'Check in tonight');
      expect(line(V3MoreDoor.documents), 'Add your first document');
      expect(line(V3MoreDoor.accounts), 'Add a card or an account');
    });
  });

  // -------------------------------------------------------------------------
  group('two phones, the Phase 18 fake storage', () {
    Future<(P18Bucket, P18Phone, P18Phone)> two(WidgetTester tester) async {
      late (P18Bucket, P18Phone, P18Phone) out;
      await tester.runAsync(() async {
        final bucket = P18Bucket();
        out = (bucket, await p18Phone(p18Saba, bucket), await p18Phone(p18Ancy, bucket));
        // One earlier day of hers, private, so Mood opens past Day one.
        final saba = out.$2;
        await saba.db.into(saba.db.localMoodEntries).insert(LocalMoodEntry(
              id: moodEntryId(p18Saba, '2026-12-09'),
              homeId: p18Home,
              memberId: p18Saba,
              date: '2026-12-09',
              level: 3,
              fine: 50,
              feelingsJson: '[]',
              isShared: false,
              createdAt: DateTime.utc(2026, 12, 9, 20),
              updatedAt: DateTime.utc(2026, 12, 9, 20),
            ));
      });
      return out;
    }

    Future<void> sync(WidgetTester tester, P18Phone a, P18Phone b) async {
      await tester.runAsync(() async {
        await a.service.run();
        await a.relayTo(b);
        await b.service.run();
        await b.relayTo(a);
        await a.service.run();
      });
      await _settle(tester);
    }

    _tw("a shared paper's file arrives on Ancy's phone and opens in the viewer",
        (tester) async {
      final (bucket, saba, ancy) = await two(tester);
      final pages = [for (var i = 0; i < 2; i++) v3TestPng(400, 300, shade: 70 + i * 20)];
      late LocalPaper paper;
      await tester.runAsync(() async {
        paper = await saba.addPaper(uploads: [for (final p in pages) PaperUpload(p, photo: true)]);
      });
      await sync(tester, saba, ancy);

      final mine = (await tester.runAsync(() => saba.filesOf(paper.id)))!;
      final theirs = (await tester.runAsync(() => ancy.filesOf(paper.id)))!;
      expect(theirs.map((f) => f.id), mine.map((f) => f.id));
      for (var i = 0; i < theirs.length; i++) {
        final sealed = ancy.bytesAt(theirs[i].localPath);
        expect(PaperCrypto.isSealed(sealed), isTrue);
        expect(await tester.runAsync(() => ancy.files.read(theirs[i], homeId: p18Home)), pages[i]);
      }
      expect(bucket.stored, isEmpty, reason: 'received and cleared');

      // It opens on her phone: the viewer, both pages.
      final rig = await _p18Rig(tester, ancy);
      final version = (await tester.runAsync(() => ancy.versionsOf(paper.id)))!.single;
      await _pump(tester, rig.overrides, V3PaperViewerPage(versionId: version.id, homeId: p18Home, title: paper.name));
      await _until(tester, () => find.byKey(V3PaperViewerPage.pagesKey).evaluate().isNotEmpty);
      expect(find.byKey(V3PaperViewerPage.imageKey(0)), findsOneWidget);
      expect(tester.widget<V3InlineMonoText>(find.byKey(V3PaperViewerPage.counterKey)).text, 'Page 1 of 2');
      await p18ExpectNothingUnwanted(bucket, [saba, ancy]);
    });

    _tw("Mood: a shared day's photo and voice note arrive; Edit and Delete "
        'follow on her phone', (tester) async {
      final (bucket, saba, ancy) = await two(tester);
      final rig = await _p18Rig(tester, saba);
      await _pump(tester, rig.overrides, const V3MoodPage(hasBottomNav: false));
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _tap(tester, find.byKey(V3MoodForm.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
      await _tap(tester, find.byKey(V3MoodForm.voiceKey));
      await tester.pump(const Duration(seconds: 2));
      await _tap(tester, find.byKey(V3MoodForm.stopKey));
      await _settleFiles(tester);
      await _tap(tester, find.byKey(V3MoodAddSheet.saveKey));
      await _settleFiles(tester);
      expect(find.text('Saved. Ancy can see it now'), findsOneWidget);
      await sync(tester, saba, ancy);

      Future<LocalMoodEntry?> hers() => (ancy.db.select(ancy.db.localMoodEntries)
            ..where((t) => t.id.equals(saba.entryId)))
          .getSingleOrNull();
      expect((await tester.runAsync(hers))!.level, 4);
      final theirs = (await tester.runAsync(() => moodAttachmentsInOrder(ancy.db, saba.entryId)))!;
      expect(theirs.map((a) => a.kind), ['photo', 'voice']);
      final plain = [rig.moodMedia.photoBytes, rig.moodMedia.voiceBytes];
      for (var i = 0; i < 2; i++) {
        expect(PaperCrypto.isSealed(ancy.bytesAt(theirs[i].localPath)), isTrue);
        expect(await tester.runAsync(() => ancy.vault.read(homeId: p18Home, rel: theirs[i].localPath)), plain[i]);
      }

      // Edit: a new face reaches her.
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      await _tap(tester, find.byKey(V3MoodDaySheet.editKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(2)));
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      await _settleFiles(tester);
      await sync(tester, saba, ancy);
      expect((await tester.runAsync(hers))!.level, 2);

      // Delete: gone from both phones, with its files. Save left the day's
      // view open.
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodDaySheet.editKey));
      await _tap(tester, find.byKey(V3MoodDaySheet.deleteKey));
      await _tap(tester, find.byKey(V3MoodDeleteConfirm.yesKey));
      await _settleFiles(tester);
      expect(find.text('Mood deleted'), findsOneWidget);
      await sync(tester, saba, ancy);
      expect(await tester.runAsync(hers), isNull);
      expect(await tester.runAsync(ancy.attachments), isEmpty);
      expect(ancy.onDisk('mood'), isEmpty);
      expect(bucket.stored, isEmpty);
      await p18ExpectNothingUnwanted(bucket, [saba, ancy]);
      // Closing Mood clears the deleted day's files from her phone too
      // (kept until then for Undo).
      await tester.pumpWidget(const SizedBox());
      await _settleFiles(tester);
      expect(saba.onDisk('mood'), isEmpty);
    });

    _tw('Mood: a Just me day with a photo and a voice note sends nothing',
        (tester) async {
      final (bucket, saba, ancy) = await two(tester);
      final rig = await _p18Rig(tester, saba);
      await _pump(tester, rig.overrides, const V3MoodPage(hasBottomNav: false));
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(3)));
      await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
      await _tap(tester, find.byKey(V3MoodForm.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
      await _tap(tester, find.byKey(V3MoodForm.voiceKey));
      await tester.pump(const Duration(seconds: 2));
      await _tap(tester, find.byKey(V3MoodForm.stopKey));
      await _settleFiles(tester);
      await _tap(tester, find.byKey(V3MoodAddSheet.saveKey));
      await _settleFiles(tester);
      expect(find.text('Saved. Only you see it'), findsOneWidget);
      await sync(tester, saba, ancy);

      expect(saba.sent, isEmpty, reason: 'no event');
      expect(await tester.runAsync(saba.rows), isEmpty, reason: 'nothing queued');
      expect(bucket.stored, isEmpty);
      expect(bucket.uploader, isEmpty, reason: 'nothing was ever uploaded');
      expect(await tester.runAsync(saba.attachments), hasLength(2), reason: 'kept on her phone');
      expect(
        await tester.runAsync(() => ancy.db.select(ancy.db.localMoodEntries).get()),
        isEmpty,
      );
      expect(await tester.runAsync(ancy.attachments), isEmpty);
    });
  });
}
