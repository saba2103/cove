// V3.19g: Mood is shared by default, with a Just me switch (entry 48).
// Two phones (Saba and Ancy, two viewer ids) over the Phase 18 fake bucket
// (`phase18_two_phones.dart`); Saba's phone draws the real Mood page and
// sheets. Never the live project.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:cove/v3/more/more_page_providers.dart';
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
import 'package:cove/sync/share_gate.dart' show ShareSwitches, ShareKind;
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:cove/v3/time/sheets/time_sheet_widgets.dart' show V3TimeSwitch;
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../golden/golden_harness.dart';
import '../helpers/phase12_figures.dart' show p12Saba;
import '../helpers/phase17_figures.dart';
import '../helpers/phase18_two_phones.dart';

final DateTime _now = DateTime(2026, 12, 10, 20, 30); // p18Date, evening
const String _sharedPhotoId = '0b7e4f6a-1c2d-4e3f-8a9b-000000000001';
const String _privatePhotoId = '0b7e4f6a-1c2d-4e3f-8a9b-000000000002';
const String _realHome = 'home_1'; // the realistic phone's home
final Uint8List _photo = p18Jpeg(3000, 1);
final Uint8List _voice = p18M4a(5000, 2);

class _FixedHomeId extends ActiveHomeNotifier {
  @override
  String? build() => p18Home;
}

class _FixedAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() =>
      const AsyncData<CoveUser?>(CoveUser(id: p18Saba, email: 'saba@cove.app'));
}

const _header = V3HomeHeaderData(
  viewer: V3AvatarPerson(name: 'Saba'),
  partner: V3AvatarPerson(name: 'Ancy'),
  currentUserId: p18Saba,
  partnerUserId: p18Ancy,
);

class _Sink implements LocalNotificationSink {
  @override
  Future<void> show(RenderedNotification notification) async {}
  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async {}
  @override
  Future<void> cancel({required int id, String? tag}) async {}
  @override
  Future<void> cancelAll() async {}
}

class _Media implements V3MoodMedia {
  String? recordingTo;
  @override
  Future<List<int>?> photo({required bool camera}) async => _photo;
  @override
  Future<bool> startRecording(String path) async {
    recordingTo = path;
    return true;
  }

  @override
  Future<void> stopRecording() async {
    final p = recordingTo;
    if (p != null) File(p).writeAsBytesSync(_voice);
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

/// Saba's phone drawing Mood, Ancy's phone receiving.
class _Two {
  _Two(this.bucket, this.saba, this.ancy, this.scratch);
  final P18Bucket bucket;
  final P18Phone saba;
  final P18Phone ancy;
  final Directory scratch;
  final media = _Media();

  List<Override> get overrides => [
    appDatabaseProvider.overrideWithValue(saba.db),
    activeHomeIdProvider.overrideWith(_FixedHomeId.new),
    authProvider.overrideWith(_FixedAuth.new),
    v3HomeHeaderProvider.overrideWithValue(_header),
    homeClockNowProvider.overrideWithValue(_now),
    v3MoreShowUnshippedProvider.overrideWithValue(true),
    v3MoodWriterProvider.overrideWithValue(saba.writer),
    v3MoodFileUploadsProvider.overrideWithValue(saba.moodUploads),
    v3MoodFileVaultProvider.overrideWithValue(
      MoodFileVault(
        keyStore: saba.keys,
        root: () async => saba.root,
        scratch: () async => scratch,
      ),
    ),
    v3MoodFilesRootProvider.overrideWithValue(() async => saba.root),
    v3MoodScratchRootProvider.overrideWithValue(() async => scratch),
    v3MoodMediaProvider.overrideWithValue(media),
    homeKeyStoreProvider.overrideWithValue(saba.keys),
    notificationServiceProvider.overrideWithValue(
      NotificationService(appDatabase: saba.db, notificationSink: _Sink()),
    ),
  ];

  /// Uploads, delivers to Ancy, downloads, confirms back.
  Future<void> sync(WidgetTester tester) async {
    await tester.runAsync(() async {
      await saba.service.run();
      await saba.relayTo(ancy);
      await ancy.service.run();
      await ancy.relayTo(saba);
      await saba.service.run();
    });
    await _settle(tester);
  }

  Future<LocalMoodEntry?> entryOn(P18Phone p) => (p.db.select(
    p.db.localMoodEntries,
  )..where((t) => t.id.equals(saba.entryId))).getSingleOrNull();
}

Future<_Two> _two(WidgetTester tester) async {
  late _Two two;
  await tester.runAsync(() async {
    final bucket = P18Bucket();
    final saba = await p18Phone(p18Saba, bucket);
    final ancy = await p18Phone(p18Ancy, bucket);
    final scratch = await Directory.systemTemp.createTemp('cove_v319g_');
    addTearDown(() async {
      if (await scratch.exists()) await scratch.delete(recursive: true);
    });
    // One earlier day of hers (private), so Mood opens past Day one.
    await saba.db.into(saba.db.localMoodEntries).insert(
      LocalMoodEntry(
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
      ),
    );
    two = _Two(bucket, saba, ancy, scratch);
  });
  return two;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _settleFiles(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await _settle(tester);
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await _settle(tester);
}

Future<void> _pump(
  WidgetTester tester,
  _Two t, {
  Size size = const Size(393, 852),
  double textScale = 1,
  List<Override> extra = const [],
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...t.overrides, ...extra],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: CoveTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: const V3ToastHost(
          autoDismiss: false,
          child: V3MoodPage(hasBottomNav: false),
        ),
      ),
    ),
  );
  await _settle(tester);
}

/// Opens Add today's mood and fills it: a face, a photo, a voice note.
Future<void> _fill(WidgetTester tester) async {
  await _tap(tester, find.byKey(V3MoodPage.addKey));
  await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
  await _tap(tester, find.byKey(V3MoodForm.photoKey));
  await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
  await _tap(tester, find.byKey(V3MoodForm.voiceKey));
  await tester.pump(const Duration(seconds: 2));
  await _tap(tester, find.byKey(V3MoodForm.stopKey));
  await _settleFiles(tester);
}

Future<void> _save(WidgetTester tester) async {
  await _tap(tester, find.byKey(V3MoodAddSheet.saveKey));
  await _settleFiles(tester);
}

/// Opens today, Edit, flips Just me, Save.
Future<void> _editFlip(WidgetTester tester) async {
  await _tap(tester, find.byKey(V3MoodPage.myRowKey));
  await _tap(tester, find.byKey(V3MoodDaySheet.editKey));
  await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
  await _tap(tester, find.byKey(V3ItemSheet.saveKey));
  await _settleFiles(tester);
}

String _line(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(V3MoodJustMeRow.lineKey)).data!;

void _testPage(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

typedef _Dump = Map<String, List<String>>;

_Dump _dump(String path, List<String> tables) {
  final db = raw.sqlite3.open(path);
  try {
    return {
      for (final t in tables)
        t: [
          for (final r in db.select('SELECT * FROM "$t" ORDER BY rowid'))
            jsonEncode(r.values),
        ],
    };
  } finally {
    db.close();
  }
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
  });


  group('Your mood is the default for new days (V3.20h)', () {
    List<Override> moodSwitch(bool on) => [
      shareSwitchesProvider.overrideWith(
        () => ShareSwitchesNotifier(ShareSwitches(mood: on)),
      ),
      shareSettingWriterProvider.overrideWithValue((_, _) async {}),
    ];

    Future<LocalMoodEntry?> oldDay(P18Phone p) => (p.db.select(
      p.db.localMoodEntries,
    )..where((t) => t.date.equals('2026-12-09'))).getSingleOrNull();

    _testPage('off: a new day starts as Just me and nothing is sent', (
      tester,
    ) async {
      final t = await _two(tester);
      final before = await tester.runAsync(() => oldDay(t.saba));
      await _pump(tester, t, extra: moodSwitch(false));
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      expect(_line(tester), 'Only you see this day.');
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _save(tester);
      expect((await t.entryOn(t.saba))!.isShared, isFalse);
      expect(t.saba.sent, isEmpty);
      await t.sync(tester);
      expect(await t.entryOn(t.ancy), isNull);
      expect(await tester.runAsync(() => oldDay(t.saba)), before);
    });

    _testPage('off, but the day\'s own switch wins: shared and sent', (
      tester,
    ) async {
      final t = await _two(tester);
      await _pump(tester, t, extra: moodSwitch(false));
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(3)));
      await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
      expect(_line(tester), 'Off, so Ancy sees it once you save.');
      await _save(tester);
      expect((await t.entryOn(t.saba))!.isShared, isTrue);
      expect(t.saba.kinds(), [MoreEventTypes.moodEntrySaved]);
    });

    _testPage('on: a new day starts shared (as V3.19g); turning the switch '
        'off later leaves saved days as they are', (tester) async {
      final t = await _two(tester);
      final before = await tester.runAsync(() => oldDay(t.saba));
      await _pump(tester, t, extra: moodSwitch(true));
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      expect(_line(tester), 'Off, so Ancy sees it once you save.');
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _save(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(V3MoodPage)),
      );
      await tester.runAsync(
        () => container
            .read(shareSwitchesProvider.notifier)
            .set(ShareKind.mood, false),
      );
      await _settle(tester);
      expect((await t.entryOn(t.saba))!.isShared, isTrue);
      expect(await tester.runAsync(() => oldDay(t.saba)), before);
      expect(t.saba.kinds(), [MoreEventTypes.moodEntrySaved]);
    });
  });

  group('a new day', () {
    _testPage('is shared by default; Ancy\'s phone gets it, with the photo '
        'and the voice note', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _fill(tester);
      // The frame's words with the switch off (692:43455).
      expect(find.text('Ancy sees it once you save.'), findsOneWidget);
      expect(_line(tester), 'Off, so Ancy sees it once you save.');
      expect(
        find.text(
          'Tap × to take it off. The photo shows on the day, for both of you.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Voice note saved. Play it, or tap × to record again.'),
        findsOneWidget,
      );
      expect(t.saba.sent, isEmpty); // nothing until Save mood

      await _save(tester);
      expect((await t.entryOn(t.saba))!.isShared, isTrue);
      expect(t.saba.kinds(), [MoreEventTypes.moodEntrySaved]);
      expect(find.text('Saved. Ancy can see it now'), findsOneWidget);
      expect(find.text('Saved · shared with Ancy'), findsOneWidget);

      await t.sync(tester);
      final hers = (await t.entryOn(t.ancy))!;
      expect((hers.isShared, hers.level), (true, 4));
      final mine = await moodAttachmentsInOrder(t.saba.db, t.saba.entryId);
      final theirs = await moodAttachmentsInOrder(t.ancy.db, t.saba.entryId);
      expect(theirs.map((a) => a.kind), ['photo', 'voice']);
      for (var i = 0; i < 2; i++) {
        expect(theirs[i].id, mine[i].id);
        final bytes = t.ancy.bytesAt(theirs[i].localPath);
        expect(bytes, t.saba.bytesAt(mine[i].localPath));
        expect(PaperCrypto.isSealed(bytes), isTrue);
      }
      await p18ExpectNothingUnwanted(t.bucket, [t.saba, t.ancy]);
    });

    _testPage('with Just me on writes no event and uploads nothing', (
      tester,
    ) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _fill(tester);
      await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
      // Entry 48: the row and the title line; V3.18i's words for the files.
      expect(_line(tester), 'Only you see this day.');
      expect(find.text('Only you see this day.'), findsNWidgets(2));
      expect(
        find.text('Tap × to take it off. It stays on this phone.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Voice note saved. Play it, or tap × to record again. '
          'It stays on this phone.',
        ),
        findsOneWidget,
      );

      await _save(tester);
      expect((await t.entryOn(t.saba))!.isShared, isFalse);
      expect(t.saba.sent, isEmpty);
      expect(await t.saba.rows(), isEmpty);
      expect(await t.saba.db.select(t.saba.db.localOutboxEvents).get(), isEmpty);
      expect(find.text('Saved. Only you see it'), findsOneWidget);
      expect(find.text('Saved · just you'), findsOneWidget);
      expect(await t.saba.attachments(), hasLength(2)); // kept here

      await t.sync(tester);
      expect(t.bucket.stored, isEmpty);
      expect(await t.entryOn(t.ancy), isNull);
      expect(await t.ancy.attachments(), isEmpty);

      // The day view (Figma 692:43826 for a private day, entry 48).
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      expect(find.text('Thu 10 Dec · just you'), findsOneWidget);
      expect(find.text('Only you see this day.'), findsOneWidget);
    });

    _testPage('the photo pop-up follows the switch, live', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodForm.photoKey));
      expect(find.text('One photo a day. Only you two see it.'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await _settle(tester);
      await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
      await _tap(tester, find.byKey(V3MoodForm.photoKey));
      expect(
        find.text('One photo a day. It stays on this phone.'),
        findsOneWidget,
      );
    });
  });

  group('Edit keeps the day\'s setting; the switch changes it', () {
    _testPage('shared, then Just me: withdrawn from Ancy\'s phone with its '
        'files', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _fill(tester);
      await _save(tester);
      await t.sync(tester);
      expect(await t.ancy.attachments(), hasLength(2));

      // Edit opens with the day's setting: shared, the switch off.
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      await _tap(tester, find.byKey(V3MoodDaySheet.editKey));
      expect(_line(tester), 'Off, so Ancy sees it once you save.');
      expect(find.text('Ancy sees the change right away.'), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
      expect(find.text('Only you see this day.'), findsNWidgets(2));
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      await _settleFiles(tester);

      expect((await t.entryOn(t.saba))!.isShared, isFalse);
      expect(t.saba.kinds().last, MoreEventTypes.moodEntryWithdrawn);
      await t.sync(tester);
      expect(await t.entryOn(t.ancy), isNull);
      expect(await t.ancy.attachments(), isEmpty);
      expect(t.ancy.onDisk('mood'), isEmpty);
      expect(t.bucket.stored, isEmpty);
      expect(await t.saba.attachments(), hasLength(2)); // still on her phone
    });

    _testPage('shared, then Just me before Ancy got the files: the stored '
        'copies go', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _fill(tester);
      await _save(tester);
      await tester.runAsync(() => t.saba.service.run()); // stored, not sent
      expect(t.bucket.stored, hasLength(2));
      await _editFlip(tester);
      expect(
        t.saba.kinds().where((k) => k == MoreEventTypes.fileRemoved),
        hasLength(2),
      );
      await t.sync(tester);
      expect(t.bucket.stored, isEmpty);
      expect(await t.entryOn(t.ancy), isNull);
      expect(await t.ancy.attachments(), isEmpty);
    });

    _testPage('Just me, then shared: the entry event, then the files', (
      tester,
    ) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _fill(tester);
      await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
      await _save(tester);
      expect(t.saba.sent, isEmpty);

      // Edit opens with the switch on.
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      await _tap(tester, find.byKey(V3MoodDaySheet.editKey));
      expect(_line(tester), 'Only you see this day.');
      await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      await _settleFiles(tester);

      expect((await t.entryOn(t.saba))!.isShared, isTrue);
      expect(t.saba.kinds(), [MoreEventTypes.moodEntrySaved]);
      await t.sync(tester);
      expect(
        t.saba.kinds(),
        [
          MoreEventTypes.moodEntrySaved,
          MoreEventTypes.fileStored,
          MoreEventTypes.fileStored,
        ],
      );
      expect((await t.entryOn(t.ancy))!.isShared, isTrue);
      expect(
        (await t.ancy.attachments()).map((a) => a.kind).toSet(),
        {'photo', 'voice'},
      );
    });

    _testPage('a no-op Edit save keeps a private day private', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(3)));
      await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
      await _save(tester);
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      await _tap(tester, find.byKey(V3MoodDaySheet.editKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(5)));
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      await _settleFiles(tester);
      final e = (await t.entryOn(t.saba))!;
      expect((e.level, e.isShared), (5, false));
      expect(t.saba.sent, isEmpty);
    });
  });

  group('accessibility', () {
    _testPage('one control, its line as its description', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      final handle = tester.ensureSemantics();
      final node = tester.getSemantics(find.byKey(V3MoodJustMeRow.rowKey));
      final data = node.getSemanticsData();
      expect(data.label, 'Just me');
      expect(data.hint, 'Off, so Ancy sees it once you save.');
      expect(data.flagsCollection.isToggled, Tristate.isFalse);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      // Nothing inside is read on its own.
      expect(
        find.descendant(
          of: find.byKey(V3MoodJustMeRow.rowKey),
          matching: find.bySemanticsLabel('Off, so Ancy sees it once you save.'),
        ),
        findsNothing,
      );
      await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
      final on = tester
          .getSemantics(find.byKey(V3MoodJustMeRow.rowKey))
          .getSemanticsData();
      expect(on.flagsCollection.isToggled, Tristate.isTrue);
      expect(on.hint, 'Only you see this day.');
      handle.dispose();
    });

    for (final size in const [Size(320, 568), Size(393, 852)]) {
      _testPage('200 percent at ${size.width.toInt()}: the words wrap, the '
          'switch stays on the right', (tester) async {
        final t = await _two(tester);
        await _pump(tester, t, size: size, textScale: 2);
        await _tap(tester, find.byKey(V3MoodPage.addKey));
        await tester.ensureVisible(find.byKey(V3MoodJustMeRow.rowKey));
        await tester.pumpAndSettle();
        final row = tester.getRect(find.byKey(V3MoodJustMeRow.rowKey));
        final line = tester.getRect(find.byKey(V3MoodJustMeRow.lineKey));
        final sw = tester.getRect(
          find.descendant(
            of: find.byKey(V3MoodJustMeRow.rowKey),
            matching: find.byType(V3TimeSwitch),
          ),
        );
        expect(sw.right, closeTo(row.right, 0.5));
        expect(sw.left, greaterThan(line.right));
        expect(line.height, greaterThan(40)); // wrapped
        expect(sw.top, greaterThanOrEqualTo(row.top));
        expect(sw.bottom, lessThanOrEqualTo(row.bottom));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('entries saved before this update (PROPOSED 1)', () {
    test('a copied v23 phone: an old private and an old shared day keep '
        'their setting; nothing new uploads', () async {
      final dir = await Directory.systemTemp.createTemp('cove_v319g_v23_');
      addTearDown(() => dir.delete(recursive: true));
      final key = Uint8List.fromList(List<int>.filled(32, 7));

      // A v23 phone: the realistic phone opened once by Phase 18's schema,
      // with a photo on an old shared day and one on an old private day.
      final file = await phase17V22File(dir, 'v23.sqlite');
      final root = Directory('${dir.path}/root')..createSync();
      late String sharedId, privateId;
      {
        final db = AppDatabase(NativeDatabase(file));
        final mine = await (db.select(
          db.localMoodEntries,
        )..where((t) => t.memberId.equals(p12Saba))).get();
        sharedId = mine.firstWhere((e) => e.isShared).id;
        privateId = mine.firstWhere((e) => !e.isShared).id;
        final keys = HomeKeyStore();
        final homeId = mine.first.homeId;
        await keys.saveKey(homeId, key);
        final vault = MoodFileVault(keyStore: keys, root: () async => root);
        for (final (id, seed) in [(sharedId, 1), (privateId, 2)]) {
          final fileId = seed == 1 ? _sharedPhotoId : _privatePhotoId;
          final rel = 'mood/$id/$fileId.enc';
          expect(
            await vault.write(homeId: homeId, rel: rel, bytes: p18Jpeg(900, seed)),
            isTrue,
          );
          await db.into(db.localMoodAttachments).insert(
            LocalMoodAttachment(
              id: fileId,
              entryId: id,
              kind: 'photo',
              localPath: rel,
            ),
          );
        }
        await db.close();
      }
      final v23 = raw.sqlite3.open(file.path);
      expect(v23.select('PRAGMA user_version').first.values.first, 24);
      v23.close();

      // The copy this build opens.
      final copy = file.copySync('${dir.path}/copy.sqlite');
      final copyRoot = Directory('${dir.path}/copy_root')..createSync();
      for (final f in root.listSync(recursive: true).whereType<File>()) {
        final rel = f.path.substring(root.path.length + 1);
        File('${copyRoot.path}/$rel')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(f.readAsBytesSync());
      }
      const tables = ['local_mood_entries', 'local_good_things', 'local_mood_attachments'];
      final before = _dump(copy.path, tables);

      final bucket = P18Bucket()..members[_realHome] = {p12Saba, 'user_ancy'};
      final phone = await p18Phone(
        p12Saba,
        bucket,
        executor: NativeDatabase(copy),
        root: copyRoot,
        key: key,
      );
      final homeId = (await (phone.db.select(
        phone.db.localMoodEntries,
      )..where((t) => t.id.equals(privateId))).getSingle()).homeId;
      await phone.keys.saveKey(homeId, key);

      // Opening Edit on each day starts from its own setting.
      for (final (id, shared) in [(sharedId, true), (privateId, false)]) {
        final e = await (phone.db.select(
          phone.db.localMoodEntries,
        )..where((t) => t.id.equals(id))).getSingle();
        expect(MoodDraft.fromEntry(e, const []).shared, shared);
      }
      // What the app runs at start: the Phase 18 pass, then a sync.
      await phone.moodUploads.queueExistingOnce(
        prefs: await SharedPreferences.getInstance(),
      );
      await phone.service.run();

      final after = _dump(copy.path, tables);
      expect(after, before); // no entry changed its setting
      final rows = await phone.rows();
      expect(rows.map((r) => r.parentId).toSet(), {sharedId});
      expect(rows.map((r) => r.fileId), [_sharedPhotoId]);
      expect(bucket.uploader.keys.length, 1); // the shared day's photo only
      expect(
        phone.sent.any((e) => jsonEncode(e.$3).contains(privateId)),
        isFalse,
      );
      expect(
        phone.kinds().where(
          (k) =>
              k == MoreEventTypes.moodEntrySaved ||
              k == MoreEventTypes.moodEntryWithdrawn,
        ),
        isEmpty,
      );
    });
  });
}
