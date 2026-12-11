// V3.18i: what a person sees of a file's trip (Sending, On its way,
// Couldn't send. Try again, Stays on this phone), the Mood privacy words that
// follow the share switch, and the Delete everything line.
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/features/profile/delete_data_dialog.dart' show InviteLinkBeforeWipe;
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/more/files/file_sync_providers.dart';
import 'package:cove/v3/more/files/file_sync_service.dart';
import 'package:cove/v3/more/files/file_transfer_line.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/mood_form.dart';
import 'package:cove/v3/more/mood/v3_mood_day_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_sheets.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides;
import '../golden/v3_mood_golden_test.dart'
    show moodFrameEntries, moodGoldenOverrides;
import 'paper_sheet_harness.dart';

const _paper = 'paper_car_insurance';
const _today = '2026-10-21';

LocalFileTransfer row(
  String fileId,
  String state, {
  String direction = FileTransferDirection.up,
  String owner = FileTransferOwner.paper,
  String parentId = _paper,
}) => LocalFileTransfer(
  fileId: fileId,
  owner: owner,
  parentId: parentId,
  direction: direction,
  state: state,
  bytes: 10,
  tries: 0,
);

/// The current version's file ids of the car insurance paper.
Set<String> carFileIds() {
  final f = V3MoreFixture.today();
  final current = f.paperVersions
      .where((v) => v.paperId == _paper && v.isCurrent)
      .single;
  return {
    for (final file in f.paperFiles)
      if (file.versionId == current.id) file.id,
  };
}

/// The transfer rows shown, by parent id.
List<Override> transferOverrides(
  Map<String, List<LocalFileTransfer>> rows, {
  bool shown = true,
}) => [
  v3FileTransfersShownProvider.overrideWithValue(shown),
  v3FileTransfersForParentProvider.overrideWith(
    (ref, id) => Stream.value(
      ref.watch(v3FileTransfersShownProvider) ? rows[id] ?? const [] : const [],
    ),
  ),
];

/// The paper's rows for each state the golden and the tests show.
Map<String, List<LocalFileTransfer>> paperRows(String state) {
  final ids = carFileIds();
  return switch (state) {
    'sending' => {
      _paper: [for (final id in ids) row(id, FileTransferState.working)],
    },
    'failed' => {
      _paper: [for (final id in ids) row(id, FileTransferState.failed)],
    },
    'refused' => {
      _paper: [for (final id in ids) row(id, FileTransferState.refused)],
    },
    'done' => {
      _paper: [for (final id in ids) row(id, FileTransferState.done)],
    },
    'coming' => {
      _paper: [
        row(
          'incoming_1',
          FileTransferState.waiting,
          direction: FileTransferDirection.down,
        ),
      ],
    },
    'comingFailed' => {
      _paper: [
        row(
          'incoming_1',
          FileTransferState.failed,
          direction: FileTransferDirection.down,
        ),
      ],
    },
    _ => const {},
  };
}

class _Media implements V3MoodMedia {
  @override
  Future<Duration?> lengthOf(String path) async => const Duration(seconds: 3);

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
  Stream<void> get playbackDone => const Stream.empty();
}

String get _myEntry => moodEntryId(V3MoreFixture.youId, _today);
String get _ancyEntry => moodEntryId(V3MoreFixture.ancyId, _today);

/// A shared Mood day: my photo could not be sent, my voice note is sending,
/// and Ancy's photo is on its way.
List<Override> moodStateOverrides({
  bool shown = true,
  String photoState = FileTransferState.failed,
  String voiceState = FileTransferState.working,
}) => [
  ...moodGoldenOverrides(
    moodFrameEntries(),
    attachments: [
      LocalMoodAttachment(
        id: 'm_photo',
        entryId: _myEntry,
        kind: 'photo',
        localPath: 'mood/$_myEntry/m_photo.enc',
      ),
      LocalMoodAttachment(
        id: 'm_voice',
        entryId: _myEntry,
        kind: 'voice',
        localPath: 'mood/$_myEntry/m_voice.enc',
      ),
    ],
  ),
  v3MoodMediaProvider.overrideWithValue(_Media()),
  v3MoodFilesRootProvider.overrideWithValue(() async => null),
  v3MoodScratchRootProvider.overrideWithValue(() async => null),
  ...transferOverrides({
    _myEntry: [
      row('m_photo', photoState, owner: 'mood', parentId: _myEntry),
      row('m_voice', voiceState, owner: 'mood', parentId: _myEntry),
    ],
    _ancyEntry: [
      row(
        'a_photo',
        FileTransferState.working,
        owner: 'mood',
        parentId: _ancyEntry,
        direction: FileTransferDirection.down,
      ),
    ],
  }, shown: shown),
];

Future<void> _pump(
  WidgetTester tester,
  Widget home,
  List<Override> overrides, {
  Size size = const Size(393, 1400),
  double textScale = 1,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _pumpPaper(
  WidgetTester tester,
  String state, {
  String viewer = V3MoreFixture.youId,
  bool shown = true,
  bool filesArrived = false,
  List<Override> extra = const [],
  Size size = const Size(393, 1400),
  double textScale = 1,
}) => withClock(
  Clock.fixed(V3MoreFixture.now),
  () => _pump(
    tester,
    paperSheetPreview(_paper, name: 'Car insurance'),
    [
      ...documentsGoldenOverrides(V3MoreFixture.today(), viewerId: viewer, filesArrived: filesArrived),
      ...transferOverrides(paperRows(state), shown: shown),
      ...extra,
    ],
    size: size,
    textScale: textScale,
  ),
);

Future<void> _pumpMood(
  WidgetTester tester, {
  bool shown = true,
  bool partner = false,
  Size size = const Size(393, 1400),
  double textScale = 1,
}) => _pump(
  tester,
  const V3ToastHost(
    autoDismiss: false,
    child: V3MoodPage(hasBottomNav: false),
  ),
  [
    ...moodStateOverrides(shown: shown),
    if (partner)
      v3ViewProvider.overrideWith(() => V3ViewController(V3View.partner)),
  ],
  size: size,
  textScale: textScale,
);

/// V3.19f: a day's files show on its view sheet; open it from its row.
Future<void> _openRow(WidgetTester tester, Key row) async {
  await tester.ensureVisible(find.byKey(row));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(row));
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
  }
}

Finder _line(String text) => find.descendant(
  of: find.byKey(V3FileTransferLineView.lineKey),
  matching: find.text(text, findRichText: true),
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('one line for a file\'s rows', () {
    test('each state and the order they win in', () {
      expect(fileTransferLineFor(const []), isNull);
      expect(fileTransferLineFor([row('a', 'done')]), isNull);
      expect(fileTransferLineFor([row('a', 'waiting')]), FileTransferLine.sending);
      expect(fileTransferLineFor([row('a', 'working')]), FileTransferLine.sending);
      expect(fileTransferLineFor([row('a', 'failed')]), FileTransferLine.couldNotSend);
      expect(fileTransferLineFor([row('a', 'refused')]), FileTransferLine.staysHere);
      for (final s in ['waiting', 'working', 'failed']) {
        expect(
          fileTransferLineFor([row('a', s, direction: 'down')]),
          FileTransferLine.onItsWay,
          reason: s,
        );
      }
      expect(fileTransferLineFor([row('a', 'done', direction: 'down')]), isNull);
      // A queued removal is not a trip the person sees.
      expect(fileTransferLineFor([row('a', 'waiting', direction: 'remove')]), isNull);
      // A failure comes first, then anything moving, then a refused file.
      expect(
        fileTransferLineFor([row('a', 'working'), row('b', 'failed'), row('c', 'refused')]),
        FileTransferLine.couldNotSend,
      );
      expect(
        fileTransferLineFor([row('a', 'refused'), row('b', 'waiting')]),
        FileTransferLine.sending,
      );
    });

    test('the words are these and no others', () {
      expect(
        [for (final l in FileTransferLine.values) FileTransferLineCopy.of(l)],
        ['Sending', 'On its way', "Couldn't send. Try again", 'Stays on this phone'],
      );
    });

    test('Try again makes failed rows due now and leaves others alone', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final t = FileTransfers(db, clock: () => DateTime.utc(2026, 12, 11));
      for (final id in ['f1', 'f2']) {
        await t.enqueueUp(fileId: id, owner: 'paper', parentId: 'p', bytes: 1);
      }
      await t.markFailed('f1', 'offline');
      await t.markWorking('f2');
      expect((await t.get('f1'))!.nextTryAt, isNotNull);
      expect(await t.retryNow(['f1', 'f2']), 1);
      final f1 = (await t.get('f1'))!;
      expect(f1.state, FileTransferState.waiting);
      expect(f1.nextTryAt, isNull);
      expect(f1.tries, 1);
      expect((await t.get('f2'))!.state, FileTransferState.working);
      expect((await t.due(DateTime.utc(2026, 12, 11))).map((r) => r.fileId), contains('f1'));
    });
  });

  group('a paper file', () {
    testWidgets('Sending', (tester) async {
      await _pumpPaper(tester, 'sending');
      expect(_line('Sending'), findsOneWidget);
    });

    testWidgets("Couldn't send, in grey with a Try again link", (tester) async {
      await _pumpPaper(tester, 'failed');
      expect(_line("Couldn't send. Try again"), findsOneWidget);
      final text = tester.widget<Text>(find.byKey(V3FileTransferLineView.lineKey));
      expect(text.style!.color, V3Colors.graphite);
      // Never blocks: the file card and the renew button are still there.
      expect(find.byKey(V3PaperView.fileCardKey), findsOneWidget);
      expect(find.byKey(V3PaperView.renewKey), findsOneWidget);
    });

    testWidgets('Stays on this phone, with no action', (tester) async {
      await _pumpPaper(tester, 'refused');
      expect(_line('Stays on this phone'), findsOneWidget);
      expect(find.byKey(V3FileTransferLineView.retryKey), findsNothing);
    });

    testWidgets('nothing when it has arrived', (tester) async {
      await _pumpPaper(tester, 'done');
      expect(find.byKey(V3FileTransferLineView.lineKey), findsNothing);
    });

    testWidgets("theirs: the frame's card wins over On its way (V3.19c)", (tester) async {
      await _pumpPaper(tester, 'coming', viewer: V3MoreFixture.ancyId);
      expect(find.byKey(V3FileTransferLineView.lineKey), findsNothing);
      expect(find.text('The file is on Saba’s phone'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await _pumpPaper(tester, 'none', viewer: V3MoreFixture.ancyId);
      expect(find.byKey(V3FileTransferLineView.lineKey), findsNothing);
      expect(find.text('The file is on Saba’s phone'), findsOneWidget);
    });

    // V3.19c: a paper whose file is on the other phone, in each file state.
    // Not here yet (no row, coming, or its trip failed): the frame's card,
    // and no line. Partly here: the pages that came, with On its way for the
    // rest. All here: the file, no line.
    for (final st in ['none', 'coming', 'comingFailed']) {
      testWidgets('theirs, not here yet ($st): the card only', (tester) async {
        await _pumpPaper(tester, st, viewer: V3MoreFixture.ancyId);
        expect(find.byKey(V3PaperView.fileElsewhereKey), findsOneWidget);
        expect(find.text('The file is on Saba’s phone'), findsOneWidget);
        expect(find.text('It shows here once Saba’s phone is online.'), findsOneWidget);
        expect(find.byKey(V3FileTransferLineView.lineKey), findsNothing);
        expect(find.byKey(V3PaperView.fileCardKey), findsNothing);
      });
    }

    testWidgets('theirs, partly here: the file and On its way for the rest', (tester) async {
      await _pumpPaper(
        tester,
        'coming',
        viewer: V3MoreFixture.ancyId,
        filesArrived: true,
      );
      expect(find.byKey(V3PaperView.fileElsewhereKey), findsNothing);
      expect(find.byKey(V3PaperView.fileCardKey), findsOneWidget);
      expect(_line('On its way'), findsOneWidget);
    });

    testWidgets('theirs, all here: the file and no line', (tester) async {
      await _pumpPaper(
        tester,
        'none',
        viewer: V3MoreFixture.ancyId,
        filesArrived: true,
      );
      expect(find.byKey(V3PaperView.fileElsewhereKey), findsNothing);
      expect(find.byKey(V3PaperView.fileCardKey), findsOneWidget);
      expect(find.byKey(V3FileTransferLineView.lineKey), findsNothing);
    });

    testWidgets('none of the states show on web', (tester) async {
      for (final s in ['sending', 'failed', 'refused']) {
        await _pumpPaper(tester, s, shown: false);
        expect(find.byKey(V3FileTransferLineView.lineKey), findsNothing, reason: s);
        await tester.pumpWidget(const SizedBox());
      }
      await _pumpPaper(tester, 'coming', viewer: V3MoreFixture.ancyId, shown: false);
      expect(find.byKey(V3FileTransferLineView.lineKey), findsNothing);
    });

    test('the switch is off on web and without Supabase', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      // Tests have no Supabase, like a phone that cannot send.
      expect(c.read(v3FileTransfersShownProvider), isFalse);
      expect(kIsWeb, isFalse);
    });

    testWidgets('Try again runs the failed rows now', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final transfers = FileTransfers(db);
      final ids = carFileIds();
      await tester.runAsync(() async {
        for (final id in ids) {
          await transfers.enqueueUp(fileId: id, owner: 'paper', parentId: _paper, bytes: 1);
          await transfers.markFailed(id, 'offline');
        }
      });
      await _pumpPaper(
        tester,
        'failed',
        extra: [fileTransfersProvider.overrideWithValue(transfers)],
      );
      await tester.ensureVisible(find.byKey(V3FileTransferLineView.retryKey));
      await tester.tap(find.byKey(V3FileTransferLineView.retryKey));
      await tester.pump();
      final rows = await tester.runAsync(() async => [
        for (final id in ids) (await transfers.get(id))!,
      ]);
      for (final r in rows!) {
        expect(r.state, FileTransferState.waiting);
        expect(r.nextTryAt, isNull);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
    });

    testWidgets('200% on 320 x 568: one sentence, 44 square, no overflow', (tester) async {
      await _pumpPaper(
        tester,
        'failed',
        size: const Size(320, 568),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      final handle = tester.ensureSemantics();
      await tester.ensureVisible(find.byKey(V3FileTransferLineView.retryKey));
      await tester.pumpAndSettle();
      final node = tester.getSemantics(find.byKey(V3FileTransferLineView.retryKey));
      expect(node.label, "Couldn't send. Try again");
      expect(node.flagsCollection.isButton, isTrue);
      final box = node.rect;
      expect(box.width, greaterThanOrEqualTo(44));
      expect(box.height, greaterThanOrEqualTo(44));
      handle.dispose();
    });
  });

  group('a Mood photo and voice note', () {
    testWidgets("my photo: Couldn't send; my voice note: Sending", (tester) async {
      await _pumpMood(tester);
      await _openRow(tester, V3MoodPage.myRowKey);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.byKey(V3MoodDayView.photoKey),
            matching: find.byType(Column),
          ).first,
          matching: _line("Couldn't send. Try again"),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.byKey(V3MoodDayView.voiceKey),
            matching: find.byType(Column),
          ).first,
          matching: _line('Sending'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a refused photo stays on this phone; a sent one says nothing', (tester) async {
      await _pump(
        tester,
        const V3ToastHost(autoDismiss: false, child: V3MoodPage(hasBottomNav: false)),
        moodStateOverrides(
          photoState: FileTransferState.refused,
          voiceState: FileTransferState.done,
        ),
      );
      await _openRow(tester, V3MoodPage.myRowKey);
      expect(_line('Stays on this phone'), findsOneWidget);
      expect(find.byKey(V3FileTransferLineView.lineKey), findsOneWidget);
    });

    testWidgets("theirs: On its way on Ancy's shared day", (tester) async {
      await _pumpMood(tester, partner: true);
      expect(find.byKey(V3MoodPage.partnerViewKey), findsOneWidget);
      await _openRow(tester, V3MoodPage.partnerRowKey);
      expect(_line('On its way'), findsOneWidget);
    });

    testWidgets('none of the states show on web', (tester) async {
      await _pumpMood(tester, shown: false);
      await _openRow(tester, V3MoodPage.myRowKey);
      expect(find.byKey(V3FileTransferLineView.lineKey), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await _pumpMood(tester, shown: false, partner: true);
      await _openRow(tester, V3MoodPage.partnerRowKey);
      expect(find.byKey(V3FileTransferLineView.lineKey), findsNothing);
    });

    testWidgets('200% on 320 x 568: no overflow', (tester) async {
      await _pumpMood(tester, size: const Size(320, 568), textScale: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('the privacy words follow the share switch', () {
    testWidgets('photo pop-up: the frame\'s words on a shared day, V3.18i\'s on a Just me day', (tester) async {
      await _pump(tester, const Scaffold(body: V3MoodPhotoSheet(shared: true)), const []);
      expect(find.text('One photo a day. Only you two see it.'), findsOneWidget);
      await _pump(tester, const Scaffold(body: V3MoodPhotoSheet()), const []);
      expect(find.text('One photo a day. It stays on this phone.'), findsOneWidget);
    });

    testWidgets('opened from a shared day, the photo pop-up says so', (tester) async {
      await _pumpMood(tester);
      await _openRow(tester, V3MoodPage.myRowKey);
      await tester.tap(find.byKey(V3MoodDaySheet.editKey));
      await tester.pumpAndSettle();
      // One photo a day: take today's off first, then the button is back.
      if (find.byKey(V3MoodForm.removePhotoKey).evaluate().isNotEmpty) {
        await tester.ensureVisible(find.byKey(V3MoodForm.removePhotoKey));
        await tester.tap(find.byKey(V3MoodForm.removePhotoKey));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.byKey(V3MoodForm.photoKey));
      await tester.tap(find.byKey(V3MoodForm.photoKey));
      await tester.pumpAndSettle();
      expect(find.text('One photo a day. Only you two see it.'), findsOneWidget);
    });

    test('privacy page no longer says shared files never leave', () {
      final never = V3PrivacyCopy.neverLines.join(' ');
      expect(never, contains('Just you'));
      expect(never, contains('only you see'));
      expect(V3PrivacyCopy.sharedPapers, endsWith('and files'));
    });
  });

  group('Delete everything', () {
    Future<void> delete(WidgetTester tester, StoredFilesRemoval result) async {
      await _pump(
        tester,
        Scaffold(
          body: V3DeleteEverythingSheet(
            onDelete: (_) async => result,
            hasOpenLink: (_) async => false,
            cancelLink: (_) async => InviteLinkBeforeWipe.none,
          ),
        ),
        const [],
      );
      await tester.enterText(find.byKey(V3DeleteEverythingSheet.fieldKey), 'DELETE');
      await tester.pump();
      await tester.tap(find.byKey(V3DeleteEverythingSheet.deleteKey));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('says one line when a stored file could not be reached', (tester) async {
      await delete(tester, const StoredFilesRemoval(removed: 1, unreachable: 1));
      expect(find.text(V3FilesLeftPopup.line), findsOneWidget);
      expect(
        V3FilesLeftPopup.line,
        'Some files could not be removed from the server while you were offline.',
      );
      expect(find.text(V3DeleteEverythingSheet.linkMayWorkLine), findsNothing);
    });

    testWidgets('says nothing more when all were reached', (tester) async {
      await delete(tester, const StoredFilesRemoval(removed: 2, unreachable: 0));
      expect(find.text(V3FilesLeftPopup.line), findsNothing);
    });

    testWidgets('the Leave result pop-up', (tester) async {
      await _pump(tester, const Scaffold(body: V3FilesLeftPopup()), const []);
      expect(find.text(V3FilesLeftPopup.line), findsOneWidget);
      expect(find.byKey(V3FilesLeftPopup.doneKey), findsOneWidget);
    });
  });

  test('the NO-FRAME comments are present', () {
    final checks = {
      'lib/v3/more/files/file_transfer_line.dart': [
        '// NO-FRAME (PROPOSED, V3.18i): the file transfer line words.',
        '// NO-FRAME: file transfer line',
      ],
      'lib/v3/more/mood/v3_mood_sheets.dart': [
        '// PROPOSED (V3.19f): "One photo a day." with V3.18i',
      ],
      'lib/v3/more/profile/v3_profile_pages.dart': [
        "// NO-FRAME (PROPOSED, V3.18i): a shared paper's files go too now.",
        '// NO-FRAME (PROPOSED, V3.18i): only private files never leave',
      ],
      'lib/v3/more/profile/v3_profile_sheets.dart': [
        '// NO-FRAME: "Some files could not be removed',
      ],
    };
    for (final e in checks.entries) {
      final src = File(e.key).readAsStringSync();
      for (final c in e.value) {
        expect(src, contains(c), reason: '${e.key}: $c');
      }
    }
    // The old promise is gone wherever it is no longer true.
    final mood = File('lib/v3/more/mood/v3_mood_sheets.dart').readAsStringSync();
    expect(mood, contains('One photo a day. Only you two see it.'));
    expect(
      File('lib/v3/more/profile/v3_profile_pages.dart').readAsStringSync(),
      isNot(contains('They stay on the phone that added them.')),
    );
  });
}
