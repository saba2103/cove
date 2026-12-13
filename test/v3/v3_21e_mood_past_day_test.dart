// V3.21e: Mood for any past day. Two phones (Saba and Ancy) over the Phase
// 18 fake bucket (`phase18_two_phones.dart`); Saba's phone draws the real
// Mood page, the day control, the picker and the sheets. Today is
// 10 Dec 2026; Saba has a private mood on 9 Dec; the home was made 1 Nov.
// Never the live project.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/income/v3_income_pickers.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/mood_day_pick.dart';
import 'package:cove/v3/more/mood/mood_reminder.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:cove/v3/more/mood/mood_form.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_add_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_day_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_sheets.dart';
import 'package:cove/v3/more/mood/v3_mood_widgets.dart';
import 'package:cove/sync/share_gate.dart' show ShareSwitches;
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../helpers/phase18_two_phones.dart';

final DateTime _now = DateTime(2026, 12, 10, 20, 30); // p18Date, evening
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
    activeHomeProvider.overrideWith(
      (ref) => Stream.value(
        LocalHome(
          id: p18Home,
          name: 'Home',
          createdBy: p18Saba,
          createdAt: DateTime(2026, 11, 1, 9),
          currency: 'INR',
        ),
      ),
    ),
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
    final scratch = await Directory.systemTemp.createTemp('cove_v321e_');
    addTearDown(() async {
      if (await scratch.exists()) await scratch.delete(recursive: true);
    });
    // One earlier day of hers (private), so Mood opens past Day one.
    await saba.db
        .into(saba.db.localMoodEntries)
        .insert(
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

String _line(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(V3MoodJustMeRow.lineKey)).data!;

void _testPage(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

const _hers = '2026-12-09'; // Saba's private day, already saved
const _past = '2026-12-08'; // no mood yet

String _id(String day) => moodEntryId(p18Saba, day);

Future<LocalMoodEntry?> _entry(WidgetTester tester, P18Phone p, String day) =>
    tester.runAsync<LocalMoodEntry?>(
      () => (p.db.select(
        p.db.localMoodEntries,
      )..where((t) => t.id.equals(_id(day)))).getSingleOrNull(),
    );

Future<List<LocalMoodEntry>> _onDay(
  WidgetTester tester,
  P18Phone p,
  String day,
) async => (await tester.runAsync(
  () => (p.db.select(
    p.db.localMoodEntries,
  )..where((t) => t.date.equals(day))).get(),
))!;

/// Opens the picker from [opener], taps [day], Done.
Future<void> _pick(WidgetTester tester, Key opener, DateTime day) async {
  await _tap(tester, find.byKey(opener));
  expect(find.byKey(V3IncomeDatePickerSheet.sheetKey), findsOneWidget);
  await _tap(tester, find.byKey(V3IncomeDatePickerSheet.dayCellKey(day)));
  await _tap(tester, find.byKey(V3IncomeDatePickerSheet.doneButtonKey));
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(V3MoodPage)));

/// Home's Mood widget and the reminder's "checked in today" read today only.
void _todayUntouched(WidgetTester tester) {
  final c = _container(tester);
  expect(c.read(v3MoodWidgetDataProvider)!.myLevel, isNull);
  final entries = c.read(v3MoodEntriesProvider).value!;
  final checkedIn = entries.any(
    (e) => e.memberId == p18Saba && e.date == moodDateKey(_now),
  );
  expect(checkedIn, isFalse);
  // The reminder still rings today at 21:00.
  expect(
    planMoodReminder(minutes: 21 * 60, now: _now, checkedInToday: checkedIn),
    DateTime(2026, 12, 10, 21),
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
  });

  group('the earliest day', () {
    LocalMoodEntry e(String member, String day) => LocalMoodEntry(
      id: moodEntryId(member, day),
      homeId: p18Home,
      memberId: member,
      date: day,
      level: 3,
      fine: 50,
      feelingsJson: '[]',
      isShared: true,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final today = DateTime(2026, 12, 13);

    test('is the day this home was made when there is no entry', () {
      expect(
        moodEarliestDay(
          entries: const [],
          viewerId: p18Saba,
          homeCreatedAt: DateTime(2026, 11, 1, 9),
          today: today,
        ),
        DateTime(2026, 11, 1),
      );
    });

    test('is the earlier of your first entry and the home; the partner\'s '
        'entries do not count', () {
      expect(
        moodEarliestDay(
          entries: [e(p18Saba, '2026-10-20'), e(p18Ancy, '2026-01-01')],
          viewerId: p18Saba,
          homeCreatedAt: DateTime(2026, 11, 1),
          today: today,
        ),
        DateTime(2026, 10, 20),
      );
    });

    test('is today with neither', () {
      expect(
        moodEarliestDay(
          entries: const [],
          viewerId: p18Saba,
          homeCreatedAt: null,
          today: today,
        ),
        today,
      );
    });

    test('the add sheet says the day', () {
      expect(moodAddTitle(today, today), 'How was today?');
      expect(moodAddTitle(DateTime(2026, 12, 8), today), 'How was Tue 8 Dec?');
    });
  });

  group('the picker', () {
    _testPage('future days are disabled, not hidden; the screen reader says '
        'which are disabled and which have a mood', (tester) async {
      final handle = tester.ensureSemantics();
      final t = await _two(tester);
      await _pump(tester, t);
      await _tap(tester, find.byKey(V3MoodPage.pickDayKey));
      // This year's month has no year.
      expect(find.text('December'), findsOneWidget);
      expect(find.textContaining('2026'), findsNothing);

      final future = find.byKey(
        V3IncomeDatePickerSheet.dayCellKey(DateTime(2026, 12, 11)),
      );
      expect(future, findsOneWidget);
      expect(
        tester.getSemantics(future),
        isSemantics(
          label: 'Fri 11 Dec',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      expect(
        tester.getSemantics(
          find.byKey(V3IncomeDatePickerSheet.dayCellKey(DateTime(2026, 12, 9))),
        ),
        isSemantics(
          label: 'Wed 9 Dec, saved',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(
        find.byKey(V3IncomeDatePickerSheet.markKey(DateTime(2026, 12, 9))),
        findsOneWidget,
      );
      expect(
        find.byKey(V3IncomeDatePickerSheet.markKey(DateTime(2026, 12, 8))),
        findsNothing,
      );
      // No month after this one.
      expect(
        tester.getSemantics(find.bySemanticsLabel('Next month')),
        isSemantics(
          label: 'Next month',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );

      // A future day is refused: tapping it changes nothing, Done gives today.
      await tester.tap(future, warnIfMissed: false);
      await _settle(tester);
      await _tap(tester, find.byKey(V3IncomeDatePickerSheet.doneButtonKey));
      // Today has no mood yet: Add opens for today.
      expect(find.byKey(V3MoodAddSheet.sheetKey), findsOneWidget);
      expect(find.text('How was today?'), findsOneWidget);
      handle.dispose();
    });

    _testPage('goes back to the day the home was made, and no further; '
        'last year\'s month shows its year', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _tap(tester, find.byKey(V3MoodPage.pickDayKey));
      await _tap(tester, find.byKey(V3IncomeDatePickerSheet.prevMonthKey));
      expect(find.text('November'), findsOneWidget);
      final first = find.byKey(
        V3IncomeDatePickerSheet.dayCellKey(DateTime(2026, 11, 1)),
      );
      expect(
        tester.getSemantics(first).flagsCollection.isEnabled,
        Tristate.isTrue,
      );
      final prev = tester.widget<InkWell>(
        find.byKey(V3IncomeDatePickerSheet.prevMonthKey),
      );
      expect(prev.onTap, isNull);
    });

    _testPage('200% text at 320 wide: no overflow', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t, size: const Size(320, 640), textScale: 2);
      await _tap(tester, find.byKey(V3MoodPage.pickDayKey));
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3IncomeDatePickerSheet.sheetKey), findsOneWidget);
    });
  });

  group('a past day without a mood', () {
    _testPage('opens Add for that day; shared by default, Ancy\'s phone sees '
        'it on that day; today, Home and the reminder are untouched; no '
        'notification', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _pick(tester, V3MoodPage.pickDayKey, DateTime(2026, 12, 8));
      expect(find.byKey(V3MoodAddSheet.sheetKey), findsOneWidget);
      expect(find.text('How was Tue 8 Dec?'), findsOneWidget);
      expect(_line(tester), 'Off, so Ancy sees it once you save.');
      // Photos and voice notes work as on today.
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _tap(tester, find.byKey(V3MoodForm.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
      await _tap(tester, find.byKey(V3MoodForm.voiceKey));
      await tester.pump(const Duration(seconds: 2));
      await _tap(tester, find.byKey(V3MoodForm.stopKey));
      await _settleFiles(tester);
      await _tap(tester, find.byKey(V3MoodAddSheet.saveKey));
      await _settleFiles(tester);

      final mine = (await _entry(tester, t.saba, _past))!;
      expect((mine.date, mine.level, mine.isShared), (_past, 4, true));
      expect(await _entry(tester, t.saba, moodDateKey(_now)), isNull);
      // One event, and its type never notifies (server and phone).
      expect(t.saba.kinds(), [MoreEventTypes.moodEntrySaved]);
      expect(
        NotificationPipeline.unconditionallySilentEventTypes,
        contains(MoreEventTypes.moodEntrySaved),
      );
      final fn = File(
        'supabase/functions/notify-partner/index.ts',
      ).readAsStringSync();
      final silent = fn.indexOf('Mood and Documents never push');
      expect(silent, greaterThan(0));
      expect(fn.indexOf('"mood_entry_saved"', silent), greaterThan(silent));

      _todayUntouched(tester);
      expect(find.byKey(V3MoodPage.addKey), findsOneWidget); // still to do

      await t.sync(tester);
      final hers = (await _entry(tester, t.ancy, _past))!;
      expect((hers.date, hers.level, hers.isShared), (_past, 4, true));
      final files = await tester.runAsync(
        () => moodAttachmentsInOrder(t.ancy.db, _id(_past)),
      );
      expect(files!.map((a) => a.kind), ['photo', 'voice']);
      expect(await _entry(tester, t.ancy, moodDateKey(_now)), isNull);
    });

    _testPage('with Just me on stays on this phone', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _pick(tester, V3MoodPage.pickDayKey, DateTime(2026, 12, 8));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(2)));
      await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));
      await _tap(tester, find.byKey(V3MoodAddSheet.saveKey));
      await _settleFiles(tester);
      expect((await _entry(tester, t.saba, _past))!.isShared, isFalse);
      expect(t.saba.sent, isEmpty);
      await t.sync(tester);
      expect(await _entry(tester, t.ancy, _past), isNull);
    });

    _testPage('Privacy\'s Your mood off starts a past day as Just me, as it '
        'does today', (tester) async {
      final t = await _two(tester);
      await _pump(
        tester,
        t,
        extra: [
          shareSwitchesProvider.overrideWith(
            () => ShareSwitchesNotifier(const ShareSwitches(mood: false)),
          ),
          shareSettingWriterProvider.overrideWithValue((_, _) async {}),
        ],
      );
      await _pick(tester, V3MoodPage.pickDayKey, DateTime(2026, 12, 8));
      expect(_line(tester), 'Only you see this day.');
    });
  });

  group('a past day with a mood', () {
    _testPage('opens that day to update; the update is the same entry, '
        'two saves for one day are one', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _pick(tester, V3MoodPage.pickDayKey, DateTime(2026, 12, 9));
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      expect(find.byKey(V3MoodAddSheet.sheetKey), findsNothing);
      await _tap(tester, find.byKey(V3MoodDaySheet.editKey));
      expect(find.text('Delete this day’s mood'), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodControl.faceKey(5)));
      await _tap(tester, find.byKey(V3MoodJustMeRow.rowKey)); // share it
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      await _settleFiles(tester);
      final rows = await _onDay(tester, t.saba, _hers);
      expect(rows, hasLength(1));
      expect((rows.single.level, rows.single.isShared), (5, true));
      expect(t.saba.kinds(), [MoreEventTypes.moodEntrySaved]);
      _todayUntouched(tester);
      await t.sync(tester);
      final theirs = await _onDay(tester, t.ancy, _hers);
      expect(theirs, hasLength(1));
      expect(theirs.single.level, 5);
    });

    _testPage('the week still opens a past day read only', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      unawaited(
        V3MoodDaySheet.show(
          tester.element(find.byType(V3MoodPage)),
          day: DateTime(2026, 12, 9),
          today: _now,
          canEdit: true,
        ),
      );
      await _settle(tester);
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      expect(find.byKey(V3MoodDaySheet.editKey), findsNothing);
    });
  });

  group('the add sheet\'s day control', () {
    _testPage('moves the sheet to a past day and saves there, keeping what '
        'was picked', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      expect(find.text('How was today?'), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodControl.faceKey(3)));
      await _pick(tester, V3MoodAddSheet.pickDayKey, DateTime(2026, 12, 7));
      expect(find.text('How was Mon 7 Dec?'), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodAddSheet.saveKey));
      await _settleFiles(tester);
      expect((await _entry(tester, t.saba, '2026-12-07'))!.level, 3);
      expect(await _entry(tester, t.saba, moodDateKey(_now)), isNull);
      _todayUntouched(tester);
    });

    _testPage('a day with a mood closes Add and opens that day (asking '
        'first when something is picked)', (tester) async {
      final t = await _two(tester);
      await _pump(tester, t);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(3)));
      await _pick(tester, V3MoodAddSheet.pickDayKey, DateTime(2026, 12, 9));
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.discardButtonKey));
      expect(find.byKey(V3MoodAddSheet.sheetKey), findsNothing);
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      expect(find.byKey(V3MoodDaySheet.editKey), findsOneWidget);
      expect(t.saba.sent, isEmpty);
    });
  });

  _testPage('the day control is not in Ancy\'s view', (tester) async {
    final t = await _two(tester);
    await _pump(
      tester,
      t,
      extra: [
        v3ViewProvider.overrideWith(() => V3ViewController(V3View.partner)),
      ],
    );
    expect(find.byKey(V3MoodPage.pickDayKey), findsNothing);
  });

  _testPage('the day control at 200% text and 320 wide', (tester) async {
    final handle = tester.ensureSemantics();
    final t = await _two(tester);
    await _pump(tester, t, size: const Size(320, 640), textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Pick a day'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(V3MoodPage.pickDayKey)).width,
      greaterThanOrEqualTo(44),
    );
    handle.dispose();
  });
}
