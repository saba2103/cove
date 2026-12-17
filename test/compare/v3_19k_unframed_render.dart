// V3.19k: 393-wide renders of the Phase 19 NO-FRAME items that no golden
// shows (Documents, Accounts & cards, Mood, To-do). The pages are the real
// ones over the golden overrides, or over an in-memory database with the More
// fixture where a write must happen (the toasts), as in
// `test/v3/v3_phase19_e2e_test.dart`. Never the live project.
// Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_19k_unframed_render.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/documents/documents_providers.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/paper_media.dart';
import 'package:cove/v3/documents/v3_add_paper_sheet.dart';
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_documents_stack.dart';
import 'package:cove/v3/documents/v3_edit_folders_page.dart';
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/mood/mood_form.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_add_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_day_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_sheets.dart';
import 'package:cove/v3/more/mood/v3_mood_widgets.dart';
import 'package:cove/v3/more/v3_todo_sheets.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides;
import '../golden/v3_mood_golden_test.dart' show moodFrameEntries, moodGoldenOverrides;
import '../golden/v3_todo_page_golden_test.dart' show todoGoldenOverrides;
import '../v3/paper_sheet_harness.dart';
import '../v3/time/time_sheets_harness.dart';
import '../v3/v3_photo_viewer_test.dart' show v3TestPng;

const _out = '../../build/compare/V3.19k/unframed';
const _phone = Size(393, 852);
const String _home = V3MoreFixture.homeId;
const String _you = V3MoreFixture.youId;
const String _ancy = V3MoreFixture.ancyId;
const String _today = '2026-10-21';
String _folder(String key) => 'doc_folder:$_home:$key';

// ---------------------------------------------------------------------------
// Pumping and capture.

Future<void> _settle(WidgetTester t, {int rounds = 6}) async {
  for (var i = 0; i < rounds; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f, warnIfMissed: false);
  await _settle(t);
}

Future<void> _show(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
}

Future<void> _pump(WidgetTester t, List<Override> overrides, Widget page, {Size size = _phone}) async {
  await loadV3GoldenAssets(t);
  t.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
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
  await _settle(t);
}

/// Decodes the pictures on screen, then writes `<name>.393.png`.
Future<void> _shot(WidgetTester t, String name) async {
  for (var round = 0; round < 3; round++) {
    await t.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await t.pumpAndSettle();
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/$name.393.png'));
}

void _render(String name, Future<void> Function(WidgetTester t) body) {
  testWidgets(name, (t) async {
    await withClock(Clock.fixed(V3MoreFixture.now), () async {
      await body(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  });
}

/// A grey page that opens [open] once it is on screen.
class _Opener extends StatefulWidget {
  final void Function(BuildContext context) open;
  const _Opener(this.open);
  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.open(context));
  }

  @override
  Widget build(BuildContext context) => const Scaffold(backgroundColor: V3Colors.bg, body: SizedBox.expand());
}

// ---------------------------------------------------------------------------
// Fakes.

/// A photo of a page: white paper, a heading bar and lines of text.
final Uint8List _page = () {
  final i = img.Image(width: 600, height: 800);
  img.fill(i, color: img.ColorRgb8(236, 234, 228));
  img.fillRect(i, x1: 40, y1: 40, x2: 560, y2: 760, color: img.ColorRgb8(255, 255, 255));
  img.fillRect(i, x1: 90, y1: 90, x2: 380, y2: 120, color: img.ColorRgb8(40, 40, 40));
  for (var y = 170; y < 720; y += 36) {
    img.fillRect(i, x1: 90, y1: y, x2: y % 3 == 0 ? 420 : 510, y2: y + 10, color: img.ColorRgb8(150, 150, 146));
  }
  return Uint8List.fromList(img.encodePng(i));
}();

class _FailingStore implements PaperFileStore {
  @override
  Future<Uint8List> read(LocalPaperFile file, {required String homeId}) async =>
      throw const FileSystemException('gone');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Held extends PaperLockController {
  final PaperLockState held;
  _Held(this.held);
  @override
  PaperLockState build() => held;
  @override
  Future<bool> unlock() async => false;
}

class _Media implements V3MoodMedia {
  @override
  Future<List<int>?> photo({required bool camera}) async => v3TestPng(120, 120);
  @override
  Future<bool> startRecording(String path) async => true;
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

class _Auth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData<CoveUser?>(CoveUser(id: _you, email: 'you@example.com'));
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

class _HomeId extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

/// Today's fixture changed by [papers], [folders] and [mood].
V3MoreFixture _fixture({
  List<LocalPaper> Function(List<LocalPaper>)? papers,
  List<LocalDocFolder> Function(List<LocalDocFolder>)? folders,
  List<LocalMoodEntry> Function(List<LocalMoodEntry>)? mood,
}) {
  final t = V3MoreFixture.today();
  return V3MoreFixture(
    lists: t.lists,
    items: t.items,
    moodEntries: mood == null ? t.moodEntries : mood(t.moodEntries),
    goodThings: t.goodThings,
    moodAttachments: t.moodAttachments,
    folders: folders == null ? t.folders : folders(t.folders),
    papers: papers == null ? t.papers : papers(t.papers),
    paperVersions: t.paperVersions,
    paperFiles: t.paperFiles,
  );
}

/// Work's one paper gone: Work reads "Empty".
V3MoreFixture _workEmpty() => _fixture(papers: (ps) => [for (final p in ps) if (p.id != 'paper_offer') p]);

late Directory _scratch;

List<Override> _mood(List<LocalMoodEntry> entries, {V3View? view, bool noPartner = false}) => [
      ...moodGoldenOverrides(entries, goods: V3MoreFixture.moodInsights().goodThings),
      v3MoodMediaProvider.overrideWithValue(_Media()),
      v3MoodScratchRootProvider.overrideWithValue(() async => _scratch),
      v3MoodFilesRootProvider.overrideWithValue(() async => null),
      if (view != null) v3ViewProvider.overrideWith(() => V3ViewController(view)),
      if (noPartner)
        v3MoodPeopleProvider.overrideWithValue(
          const V3MoodPeople(viewerId: _you, partnerId: null, viewer: V3AvatarPerson(name: 'Saba'), partner: null),
        ),
    ];

List<LocalMoodEntry> _beforeToday() => [
      for (final e in moodFrameEntries())
        if (!(e.date == _today && e.memberId == _you)) e,
    ];

Future<void> _openAdd(WidgetTester t, {bool face = true}) async {
  await _tap(t, find.byKey(V3MoodPage.addKey));
  if (!face) return;
  await _tap(t, find.byKey(V3MoodControl.faceKey(4)));
  await _tap(t, find.byKey(V3MoodForm.feelingKey('Calm')));
}

// ---------------------------------------------------------------------------
// One phone over an in-memory database (the toasts need a real write).

List<Override> _rigOverrides(AppDatabase db, MoreWriter writer) => [
      appDatabaseProvider.overrideWithValue(db),
      activeHomeIdProvider.overrideWith(_HomeId.new),
      authProvider.overrideWith(_Auth.new),
      v3HomeHeaderProvider.overrideWithValue(
        const V3HomeHeaderData(
          viewer: V3AvatarPerson(name: 'Saba'),
          partner: V3AvatarPerson(name: 'Ancy'),
          currentUserId: _you,
          partnerUserId: _ancy,
        ),
      ),
      homeClockNowProvider.overrideWithValue(V3MoreFixture.now),
      v3MoreShowUnshippedProvider.overrideWithValue(true),
      v3MoodWriterProvider.overrideWithValue(writer),
      v3MoodMediaProvider.overrideWithValue(_Media()),
      v3MoodScratchRootProvider.overrideWithValue(() async => _scratch),
      v3MoodFilesRootProvider.overrideWithValue(() async => _scratch),
      paperLockProvider.overrideWith(() => _Held(PaperLockState.unlocked)),
      notificationServiceProvider.overrideWithValue(NotificationService(appDatabase: db, notificationSink: _Sink())),
      coveEmitActionProvider.overrideWithValue(({
        required String eventType,
        required Map<String, dynamic> payload,
        String? targetHomeId,
      }) async {
        await LocalStateStoreImpl(db).applyEvent(
          homeId: _home,
          eventType: eventType,
          payload: payload,
          timestamp: V3MoreFixture.now.toUtc(),
          authorId: _you,
        );
      }),
    ];

Future<List<Override>> _rig(WidgetTester t, V3MoreFixture fixture) async {
  late List<Override> out;
  late AppDatabase db;
  await t.runAsync(() async {
    db = AppDatabase(NativeDatabase.memory());
    await fixture.insertInto(db);
    Future<void> dispatch({required String eventType, required Map<String, dynamic> payload, String? homeId}) =>
        LocalStateStoreImpl(db).applyEvent(
          homeId: homeId ?? _home,
          eventType: eventType,
          payload: payload,
          timestamp: V3MoreFixture.now.toUtc(),
          authorId: _you,
        );
    out = _rigOverrides(db, MoreWriter(db: db, dispatch: dispatch));
  });
  addTearDown(() => db.close());
  return out;
}

// ---------------------------------------------------------------------------

void main() {
  setUpAll(() => _scratch = Directory.systemTemp.createTempSync('v319k'));
  tearDownAll(() => _scratch.deleteSync(recursive: true));
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  final today = V3MoreFixture.today();
  List<Override> docs(V3MoreFixture f, {PaperLockController Function()? lock, bool images = false}) =>
      documentsGoldenOverrides(f, lock: lock, filesMime: images ? 'image/png' : null);

  // --- Documents ----------------------------------------------------------
  _render('Edit folders link and an empty folder', (t) async {
    await _pump(t, docs(_workEmpty()), const V3DocumentsPage(hasBottomNav: false), size: const Size(393, 1400));
    await _show(t, find.byKey(V3DocumentsPage.editFoldersKey));
    await _shot(t, '01_documents_edit_folders_link_and_empty');
  });

  _render('Vehicle open: a paper that ran out', (t) async {
    await _pump(t, docs(today), V3DocumentsPage(hasBottomNav: false, initialFolderId: _folder('vehicle')));
    await _shot(t, '02_documents_vehicle_ran_out_line');
  });

  _render('Reduce motion: half-way through the cross-fade', (t) async {
    await _pump(t, docs(today), const V3DocumentsPage(hasBottomNav: false));
    await t.tap(find.byKey(V3DocStack.nameKey(_folder('insurance'))), warnIfMissed: false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/03_documents_cross_fade_half_way.393.png'));
    await t.pumpAndSettle();
  });

  _render('Delete this folder? with papers', (t) async {
    await _pump(t, await _rig(t, today), const V3EditFoldersPage());
    await _tap(t, find.byKey(V3EditFoldersPage.binKey(_folder('insurance'))));
    await _shot(t, '04_delete_folder_with_papers');
  });

  _render('Delete this folder? empty', (t) async {
    await _pump(t, await _rig(t, _workEmpty()), const V3EditFoldersPage());
    await _tap(t, find.byKey(V3EditFoldersPage.binKey(_folder('work'))));
    await _shot(t, '05_delete_folder_empty');
  });

  _render('Folder deleted toast with Undo', (t) async {
    await _pump(t, await _rig(t, today), const V3EditFoldersPage());
    await _tap(t, find.byKey(V3EditFoldersPage.binKey(_folder('insurance'))));
    await _tap(t, find.byKey(V3DeleteFolderPopup.toKey(_folder('vehicle'))));
    await _tap(t, find.byKey(V3DeleteFolderPopup.yesKey));
    await _shot(t, '06_edit_folders_deleted_toast');
  });

  _render('The last folder stays', (t) async {
    final f = _fixture(
      folders: (fs) => [for (final x in fs) if (x.id == _folder('insurance')) x],
      papers: (ps) => [for (final p in ps) if (p.folderId == _folder('insurance')) p],
    );
    await _pump(t, docs(f), const V3EditFoldersPage());
    await _shot(t, '07_edit_folders_last_folder');
  });

  _render('New folder sheet', (t) async {
    await _pump(t, docs(today), const V3EditFoldersPage());
    await _tap(t, find.byKey(V3EditFoldersPage.addKey));
    await _shot(t, '08_new_folder_sheet');
  });

  _render('Ran-out card on a Vehicle paper', (t) async {
    await _pump(t, docs(today), paperSheetPreview('paper_puc', name: 'Pollution certificate'));
    await _shot(t, '09_ran_out_card_pollution_certificate');
  });

  _render('Delete this document? with earlier versions', (t) async {
    await _pump(
      t,
      docs(today),
      _Opener((c) => V3DeletePaperSheet.show(
            c,
            name: 'Car insurance',
            body: paperDeleteBody(pages: 3, earlier: 2, shared: true),
          )),
    );
    await _shot(t, '10_delete_paper_earlier_versions');
  });

  _render('Documents on the web', (t) async {
    await _pump(t, docs(today, lock: () => _Held(PaperLockState.web)), const V3DocumentsPage(hasBottomNav: false));
    await _shot(t, '11_documents_web');
  });

  for (final (n, name) in [(1, '12_pages_one_page'), (12, '13_pages_twelve')]) {
    _render('Pages with $n', (t) async {
      await _pump(
        t,
        docs(today),
        timeSheetBackdrop(Align(
          alignment: Alignment.bottomCenter,
          child: V3AddPaperSheet(
            initialFolderId: _folder('insurance'),
            initialOnPages: true,
            initialPages: [for (var i = 0; i < n; i++) PaperPick(_page, photo: true)],
          ),
        )),
      );
      await _shot(t, name);
    });
  }

  _render('The viewer with one page', (t) async {
    await _pump(
      t,
      docs(today, images: true),
      const V3PaperViewerPage(versionId: 'paper_puc_v1', homeId: _home, title: 'Pollution certificate'),
    );
    await _shot(t, '14_viewer_one_page');
  });

  _render('The viewer, a file that cannot open', (t) async {
    await _pump(
      t,
      docs(today, images: true),
      // The file's bytes cannot be read: a nested scope swaps the store.
      ProviderScope(
        overrides: [v3PaperFileStoreProvider.overrideWithValue(_FailingStore())],
        child: const V3PaperViewerPage(versionId: 'paper_puc_v1', homeId: _home, title: 'Pollution certificate'),
      ),
    );
    await _shot(t, '15_viewer_cannot_open');
  });

  // --- Accounts & cards ---------------------------------------------------
  _render('Card faces', (t) async {
    final fixture = V3AccountFixtures.passbooks();
    await withClock(Clock.fixed(fixture.now), () async {
      await _pump(t, fixture.providerOverrides(), const V3AccountsAndCardsPage(hasBottomNav: false),
          size: const Size(393, 1400));
      await _shot(t, '16_accounts_card_faces');
    });
  });

  // --- Mood ---------------------------------------------------------------
  _render('Pick a face first', (t) async {
    await _pump(t, _mood(_beforeToday()), const V3MoodPage(hasBottomNav: false));
    await _openAdd(t, face: false);
    await _tap(t, find.byKey(V3MoodAddSheet.saveKey));
    await _show(t, find.byKey(V3MoodAddSheet.saveKey));
    await _shot(t, '17_mood_pick_a_face_first');
  });

  _render('Not enough yet, today saved', (t) async {
    final mine = [for (final e in moodFrameEntries()) if (e.date == _today && e.memberId == _you) e];
    await _pump(t, _mood(mine), const V3MoodPage(hasBottomNav: false));
    await _shot(t, '18_mood_not_enough_today_saved');
  });

  _render('Not enough yet, two check-ins', (t) async {
    final mine = [for (final e in moodFrameEntries()) if (e.memberId == _you && e.date != _today) e].take(2).toList();
    await _pump(t, _mood(mine), const V3MoodPage(hasBottomNav: false));
    await _shot(t, '19_mood_not_enough_two');
  });

  _render("Ancy's view, nothing from Ancy", (t) async {
    final mine = [for (final e in moodFrameEntries()) if (e.memberId == _you) e];
    await _pump(t, _mood(mine, view: V3View.partner), const V3MoodPage(hasBottomNav: false));
    await _shot(t, '20_mood_ancy_view_nothing_yet');
  });

  _render("Ancy's view, not checked in today", (t) async {
    final entries = [for (final e in moodFrameEntries()) if (!(e.memberId == _ancy && e.date == _today)) e];
    await _pump(t, _mood(entries, view: V3View.partner), const V3MoodPage(hasBottomNav: false));
    await _shot(t, '21_mood_ancy_not_checked_in');
  });

  _render('Photo pop-up, Just me on', (t) async {
    await _pump(t, _mood(_beforeToday()), const V3MoodPage(hasBottomNav: false));
    await _openAdd(t);
    await _tap(t, find.byKey(V3MoodJustMeRow.rowKey));
    await _tap(t, find.byKey(V3MoodForm.photoKey));
    await _shot(t, '22_mood_photo_popup_just_me');
  });

  _render('Photo line, Just me on', (t) async {
    await _pump(t, _mood(_beforeToday()), const V3MoodPage(hasBottomNav: false));
    await _openAdd(t);
    await _tap(t, find.byKey(V3MoodJustMeRow.rowKey));
    await _tap(t, find.byKey(V3MoodForm.photoKey));
    await _tap(t, find.byKey(V3MoodPhotoSheet.galleryKey));
    await _show(t, find.byKey(V3MoodForm.photoRowKey));
    await _shot(t, '23_mood_photo_line_just_me');
  });

  _render('Voice note, Just me on', (t) async {
    await _pump(t, _mood(_beforeToday()), const V3MoodPage(hasBottomNav: false));
    await _openAdd(t);
    await _tap(t, find.byKey(V3MoodJustMeRow.rowKey));
    await _tap(t, find.byKey(V3MoodForm.voiceKey));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await _show(t, find.byKey(V3MoodForm.recordingKey));
    await _shot(t, '24_mood_recording_just_me');
    await _tap(t, find.byKey(V3MoodForm.stopKey));
    await _show(t, find.byKey(V3MoodForm.voiceKey).evaluate().isEmpty
        ? find.byKey(V3MoodVoiceNote.key_)
        : find.byKey(V3MoodForm.voiceKey));
    await _shot(t, '25_mood_voice_saved_just_me');
  });

  _render('No partner yet', (t) async {
    await _pump(t, _mood(_beforeToday(), noPartner: true), const V3MoodPage(hasBottomNav: false));
    await _openAdd(t);
    await _show(t, find.byKey(V3MoodAddSheet.saveKey));
    await _shot(t, '26_mood_no_partner');
  });

  _render('Edit today', (t) async {
    await _pump(t, await _rig(t, today), const V3MoodPage(hasBottomNav: false));
    await _tap(t, find.byKey(V3MoodPage.myRowKey));
    await _tap(t, find.byKey(V3MoodDaySheet.editKey));
    await _shot(t, '27_mood_edit_today_top');
    await _show(t, find.byKey(V3MoodDaySheet.deleteKey));
    await _shot(t, '28_mood_edit_today_foot');
    await _tap(t, find.byKey(V3MoodDaySheet.deleteKey));
    await _shot(t, '29_mood_delete_confirm');
  });

  _render("Ancy's day, read only", (t) async {
    await _pump(t, _mood(moodFrameEntries()), const V3MoodPage(hasBottomNav: false));
    await _tap(t, find.byKey(V3MoodPage.partnerRowKey));
    await _shot(t, '30_mood_ancy_day_read_only');
  });

  _render('Saved toast', (t) async {
    final f = _fixture(mood: (es) => [for (final e in es) if (!(e.date == _today && e.memberId == _you)) e]);
    await _pump(t, await _rig(t, f), const V3MoodPage(hasBottomNav: false));
    await _openAdd(t);
    await _tap(t, find.byKey(V3MoodAddSheet.saveKey));
    await _settle(t, rounds: 10);
    await _shot(t, '31_mood_saved_toast');
  });

  _render('Mood deleted toast', (t) async {
    await _pump(t, await _rig(t, today), const V3MoodPage(hasBottomNav: false));
    await _tap(t, find.byKey(V3MoodPage.myRowKey));
    await _tap(t, find.byKey(V3MoodDaySheet.editKey));
    await _tap(t, find.byKey(V3MoodDaySheet.deleteKey));
    await _tap(t, find.byKey(V3MoodDeleteConfirm.yesKey));
    await _settle(t, rounds: 10);
    await _shot(t, '32_mood_deleted_toast');
  });

  // --- To-do --------------------------------------------------------------
  final todo = todoGoldenOverrides(today);

  _render('That list already exists', (t) async {
    await _pump(t, todo, _Opener((c) => V3TodoListNameSheet.show(c, otherNames: [for (final l in today.lists) l.name])));
    await t.enterText(find.byKey(V3TodoListNameSheet.fieldKey), today.lists.first.name);
    await _settle(t);
    await _shot(t, '33_todo_list_name_taken');
  });

  _render('Delete this list, nothing open', (t) async {
    await _pump(
      t,
      todo,
      _Opener((c) => V3TodoDeleteListSheet.show(c, listName: 'Home', openCount: 0, itemCount: 3, partnerName: 'Ancy')),
    );
    await _shot(t, '34_todo_delete_list_nothing_open');
  });

  V3ItemPage item() => V3TodoItem.page(
        item: today.items.firstWhere((i) => i.id == 'todo_gas').copyWith(
              notes: const Value('Book on the HP app, refill number 8821'),
            ),
        lists: today.lists,
        viewerId: _you,
        partnerId: _ancy,
        partnerName: 'Ancy',
        you: const V3AvatarPerson(name: 'Saba'),
        partner: const V3AvatarPerson(name: 'Ancy'),
        addedBy: 'you',
        today: V3MoreFixture.now,
        onSave: (_) async => null,
        onDelete: () async {},
      );

  _render('The List picker', (t) async {
    await _pump(t, todo, _Opener((c) => V3ItemSheet.show(c, item(), editFirst: true)));
    await _tap(t, find.byKey(V3TodoItemSheet.listKey));
    await _shot(t, '35_todo_list_picker');
  });

  _render('The to-do view', (t) async {
    await _pump(t, todo, _Opener((c) => V3ItemSheet.show(c, item())));
    await _shot(t, '36_todo_view');
  });
}
