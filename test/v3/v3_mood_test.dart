import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:cove/v3/more/mood/mood_form.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/mood_reminder.dart';
import 'package:cove/v3/more/mood/v3_mood_add_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_day_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_sheets.dart';
import 'package:cove/v3/more/mood/v3_mood_widgets.dart';
import 'package:cove/v3/more/v3_more_page.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:cove/v3/widgets/v3_photo_viewer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'v3_photo_viewer_test.dart' show v3TestPng;

const String _home = V3MoreFixture.homeId;
const String _you = V3MoreFixture.youId;
const String _ancy = V3MoreFixture.ancyId;
final DateTime _now = V3MoreFixture.now; // Wed 21 Oct 2026, 8:30 PM
const String _today = '2026-10-21';

class _FixedHomeId extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _FixedAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData<CoveUser?>(
    CoveUser(id: _you, email: 'you@example.com'),
  );
}

const _header = V3HomeHeaderData(
  viewer: V3AvatarPerson(name: 'Saba'),
  partner: V3AvatarPerson(name: 'Ancy'),
  currentUserId: _you,
  partnerUserId: _ancy,
);

class _Sink implements LocalNotificationSink {
  final shown = <RenderedNotification>[];
  final scheduled = <({RenderedNotification n, DateTime at})>[];
  final cancelled = <String?>[];

  @override
  Future<void> show(RenderedNotification notification) async =>
      shown.add(notification);

  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async => scheduled.add((n: notification, at: scheduledAt));

  @override
  Future<void> cancel({required int id, String? tag}) async =>
      cancelled.add(tag);

  @override
  Future<void> cancelAll() async {}
}

bool _has(List<int> hay, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= hay.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}

class _FakeMedia implements V3MoodMedia {
  @override
  Future<Duration?> lengthOf(String path) async => const Duration(seconds: 3);

  bool allowMic = true;
  String? recordingTo;
  final played = <String>[];
  final _done = StreamController<void>.broadcast();

  List<int> photoBytes = List<int>.filled(16, 7);

  @override
  Future<List<int>?> photo({required bool camera}) async => photoBytes;

  @override
  Future<bool> startRecording(String path) async {
    if (!allowMic) return false;
    recordingTo = path;
    return true;
  }

  @override
  Future<void> stopRecording() async {
    final p = recordingTo;
    if (p != null) File(p).writeAsBytesSync(const [1, 2, 3]);
  }

  final playedBytes = <List<int>>[];

  @override
  Future<void> play(String path) async {
    played.add(path);
    playedBytes.add(File(path).readAsBytesSync());
  }

  @override
  Future<void> stopPlaying() async {}

  @override
  Stream<void> get playbackDone => _done.stream;
}

/// Writes go through `MoreWriter` and the real projection over an in-memory
/// database. [sent] is the outbox: every event the writer dispatched. With
/// [online] false nothing is relayed, as with no connection.
class _Harness {
  final AppDatabase db;
  final Directory files;
  final Directory scratch;
  final HomeKeyStore keys;
  final sent = <(String, Map<String, dynamic>)>[];
  final sink = _Sink();
  final media = _FakeMedia();
  late final NotificationService notifications = NotificationService(
    appDatabase: db,
    notificationSink: sink,
  );
  bool online = true;
  final relayed = <String>[];
  DateTime now = _now;

  _Harness(this.db, this.files, this.scratch, this.keys);

  static Future<_Harness> create({
    V3MoreFixture? fixture,
    bool keepToday = false,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    await (fixture ?? V3MoreFixture.today()).insertInto(db);
    if (!keepToday) {
      // Your entry for today starts empty (the frame's state before typing).
      final id = moodEntryId(_you, _today);
      await (db.delete(db.localGoodThings)
            ..where((t) => t.entryId.equals(id)))
          .go();
      await (db.delete(db.localMoodAttachments)
            ..where((t) => t.entryId.equals(id)))
          .go();
      await (db.delete(db.localMoodEntries)..where((t) => t.id.equals(id)))
          .go();
    }
    final dir = Directory.systemTemp.createTempSync('cove_mood_test');
    final scratch = Directory.systemTemp.createTempSync('cove_mood_scratch');
    final keys = HomeKeyStore();
    await keys.saveKey(
      _home,
      Uint8List.fromList(List<int>.generate(32, (i) => i)),
    );
    return _Harness(db, dir, scratch, keys);
  }

  Future<void> _dispatch({
    required String eventType,
    required Map<String, dynamic> payload,
    String? homeId,
  }) async {
    sent.add((eventType, payload));
    if (online) relayed.add(eventType);
    await LocalStateStoreImpl(db).applyEvent(
      homeId: homeId ?? _home,
      eventType: eventType,
      payload: payload,
      timestamp: DateTime.now().toUtc(),
      authorId: _you,
    );
  }

  List<Override> get overrides => [
    appDatabaseProvider.overrideWithValue(db),
    activeHomeIdProvider.overrideWith(_FixedHomeId.new),
    authProvider.overrideWith(_FixedAuth.new),
    v3HomeHeaderProvider.overrideWithValue(_header),
    homeClockNowProvider.overrideWithValue(now),
    v3MoreShowUnshippedProvider.overrideWithValue(true),
    v3MoodWriterProvider.overrideWithValue(
      MoreWriter(db: db, dispatch: _dispatch),
    ),
    v3MoodMediaProvider.overrideWithValue(media),
    v3MoodFilesRootProvider.overrideWithValue(() async => files),
    v3MoodScratchRootProvider.overrideWithValue(() async => scratch),
    homeKeyStoreProvider.overrideWithValue(keys),
    notificationServiceProvider.overrideWithValue(notifications),
  ];

  Future<LocalMoodEntry?> today() =>
      (db.select(db.localMoodEntries)
            ..where((t) => t.id.equals(moodEntryId(_you, _today))))
          .getSingleOrNull();

  Future<List<LocalGoodThing>> goods() =>
      (db.select(db.localGoodThings)
            ..where((t) => t.entryId.equals(moodEntryId(_you, _today))))
          .get();

  Future<List<LocalMoodAttachment>> attachments() =>
      (db.select(db.localMoodAttachments)
            ..where((t) => t.entryId.equals(moodEntryId(_you, _today))))
          .get();
}

Future<void> _pump(
  WidgetTester tester,
  _Harness h, {
  Widget page = const V3MoodPage(hasBottomNav: false),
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
      overrides: [...h.overrides, ...extra],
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
        home: V3ToastHost(autoDismiss: false, child: page),
      ),
    ),
  );
  await _settle(tester);
}

/// Lets drift streams and the write queue land.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pumpAndSettle();
  }
}

/// Sealed file writes are several real file steps; give them real time.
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

/// Save mood, then let the sealed files land.
Future<void> _save(WidgetTester tester) async {
  await _tap(tester, find.byKey(V3MoodAddSheet.saveKey));
  await _settleFiles(tester);
}

/// V3.19g: turns **Just me** on (a new day is shared by default).
Future<void> _justMe(WidgetTester tester) =>
    _tap(tester, find.byKey(V3MoodJustMeRow.rowKey));

Future<void> _type(WidgetTester tester, Key key, String text) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.enterText(find.byKey(key), text);
  await tester.pump(const Duration(milliseconds: 700));
  await _settle(tester);
}

void _testPage(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

String _controlValue(WidgetTester tester) =>
    tester.getSemantics(find.byType(V3MoodControl)).value;

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
  });

  group('maths', () {
    test('faces and the slider agree', () {
      expect(moodFineForLevel(4), 70);
      expect(moodControlValue(4, 70), 'Good, 70 out of 100');
      for (var l = 1; l <= 5; l++) {
        expect(moodLevelForFine(moodFineForLevel(l)), l);
      }
      expect(moodLevelForFine(0), 1);
      expect(moodLevelForFine(19), 1);
      expect(moodLevelForFine(20), 2);
      expect(moodLevelForFine(59), 3);
      expect(moodLevelForFine(60), 4);
      expect(moodLevelForFine(100), 5);
    });

    test('the partner line only for a shared entry', () {
      LocalMoodEntry e(List<String> f, {bool shared = true}) => LocalMoodEntry(
        id: 'x',
        homeId: _home,
        memberId: _ancy,
        date: _today,
        level: 4,
        fine: 70,
        feelingsJson: jsonEncode(f),
        isShared: shared,
        createdAt: _now,
        updatedAt: _now,
      );
      expect(
        moodPartnerLine('Ancy', e(['Grateful', 'Calm'])),
        'Ancy felt calm and grateful today.',
      );
      expect(
        moodPartnerLine('Ancy', e(['Calm', 'Tired', 'Proud'])),
        'Ancy felt calm, tired and proud today.',
      );
      expect(moodPartnerLine('Ancy', e([])), 'Ancy felt good today.');
      expect(moodPartnerLine('Ancy', e(['Calm'], shared: false)), isNull);
      expect(moodPartnerLine('Ancy', null), isNull);
    });

    test('week dots from the fixture; Ancy\'s private days are empty', () {
      final f = V3MoreFixture.today();
      final w = buildMoodWeek(
        entries: f.moodEntries,
        viewerId: _you,
        partnerId: _ancy,
        today: _now,
      );
      expect(w.days.first, DateTime(2026, 10, 15));
      expect(w.days.last, DateTime(2026, 10, 21));
      expect([for (final d in w.you) d.level], [4, 3, 4, 4, 2, 4, 4]);
      // Fri 16 is not shared by Ancy.
      expect([for (final d in w.partner) d.level], [3, null, 4, 4, 3, 4, 4]);
      expect(w.mostly, 4);
    });

    test('the empty week', () {
      final w = buildMoodWeek(
        entries: const [],
        viewerId: _you,
        partnerId: _ancy,
        today: _now,
      );
      expect(w.isEmpty, isTrue);
      expect(w.mostly, isNull);
      expect(w.you.length, 7);
      expect(w.partner.every((d) => d.level == null), isTrue);
    });

    test('mostly: a tie goes to the lower level', () {
      expect(moodMostly([4, 4, 2, 2]), 2);
      expect(moodMostly([5, 4, 4]), 4);
      expect(moodMostly([]), isNull);
    });

    test('a draft with no face never shares', () {
      final e = const MoodDraft(line: 'x', shared: true).toEntry(
        homeId: _home,
        memberId: _you,
        dateKey: _today,
        createdAt: _now,
        now: _now,
      );
      expect(e.isShared, isFalse);
      expect(e.level, kMoodNoLevel);
    });

    test('the reminder plan', () {
      expect(
        planMoodReminder(
          minutes: kMoodReminderDefaultMinutes,
          now: DateTime(2026, 10, 21, 20, 30),
          checkedInToday: false,
        ),
        DateTime(2026, 10, 21, 21, 30),
      );
      expect(
        planMoodReminder(
          minutes: kMoodReminderDefaultMinutes,
          now: DateTime(2026, 10, 21, 20, 30),
          checkedInToday: true,
        ),
        DateTime(2026, 10, 22, 21, 30),
      );
      expect(
        planMoodReminder(
          minutes: kMoodReminderDefaultMinutes,
          now: DateTime(2026, 10, 21, 22),
          checkedInToday: false,
        ),
        DateTime(2026, 10, 22, 21, 30),
      );
      final copy = composeMoodReminder(homeId: _home);
      expect(copy.body, 'How was today?');
      expect(copy.title, 'End of day');
    });
  });

  group('the page (V3.19f: opens on insights)', () {
    _testPage('day one, then Add today\'s mood opens the sheet', (
      tester,
    ) async {
      final h = await _Harness.create(fixture: V3MoreFixture.dayOne());
      await _pump(tester, h);
      expect(find.byKey(V3MoodPage.dayOneKey), findsOneWidget);
      expect(find.text('How was today?'), findsOneWidget);
      expect(
        find.text(
          'A face, a few words, three good things. Only you two see this.',
        ),
        findsOneWidget,
      );
      expect(find.text('Add today’s mood'), findsOneWidget);
      expect(
        find.text('A face and a few words. It takes a minute.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('9:30 PM works for most.', findRichText: true), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodPage.checkInKey));
      expect(find.byKey(V3MoodAddSheet.sheetKey), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _save(tester);
      expect(find.byKey(V3MoodPage.dayOneKey), findsNothing);
      expect(find.byKey(V3MoodPage.myRowKey), findsOneWidget);
      expect(find.text('You felt good'), findsOneWidget);
      // One check-in: not enough for insights yet.
      expect(
        find.text('Two more check-ins and Cove shows how your week feels.'),
        findsOneWidget,
      );
    });

    _testPage('the reminder row sets a daily "How was today?" reminder', (
      tester,
    ) async {
      final h = await _Harness.create(fixture: V3MoreFixture.dayOne());
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.reminderKey));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(kMoodReminderPrefsKey), 21 * 60 + 30);
      expect(h.sink.scheduled.single.n.body, 'How was today?');
      expect(h.sink.scheduled.single.at, DateTime(2026, 10, 21, 21, 30));
      expect(h.sink.scheduled.single.n.tag, kMoodReminderTag);
      expect(find.text('Reminder set'), findsOneWidget);
      await _tap(tester, find.text('Undo'));
      expect(prefs.getInt(kMoodReminderPrefsKey), isNull);
      expect(h.sink.cancelled, contains(kMoodReminderTag));
    });

    _testPage('before today: the white Today card on top of the week', (
      tester,
    ) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      expect(find.byKey(V3MoodPage.todayCardKey), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text('How was today?'), findsOneWidget);
      expect(
        find.text('A face, a few words, three good things. It takes a minute.'),
        findsOneWidget,
      );
      expect(find.text('Ancy checked in: Good, grateful.'), findsOneWidget);
      // One burnt button on the page.
      expect(find.byType(V3Button), findsOneWidget);
      expect(find.text('Add today’s mood'), findsOneWidget);
      // The week: no separate insights page any more.
      expect(find.text('THIS WEEK, MOSTLY'), findsOneWidget);
      expect(find.text('12 CHECK-INS', findRichText: true), findsOneWidget);
      expect(find.text('Day by day'), findsOneWidget);
      expect(find.text('Tap a day'), findsOneWidget);
      expect(find.text('Felt most'), findsOneWidget);
      expect(find.text('Wed 21 Oct · this week', findRichText: true), findsOneWidget);
      expect(find.text('Mood insights'), findsNothing);
    });

    _testPage('Save mood is the only thing that writes', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      expect(find.text('How was today?'), findsWidgets);
      // V3.19g: shared by default.
      expect(find.text('Ancy sees it once you save.'), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _tap(tester, find.byKey(V3MoodForm.feelingKey('Grateful')));
      await _tap(tester, find.byKey(V3MoodForm.feelingKey('Calm')));
      await _type(tester, V3MoodForm.lineKey, 'Long day, good evening.');
      await _type(tester, V3MoodForm.goodKey(2), 'Walk after dinner');
      await _tap(tester, find.byKey(V3MoodForm.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
      await _tap(tester, find.byKey(V3MoodForm.voiceKey));
      await tester.pump(const Duration(seconds: 2));
      await _tap(tester, find.byKey(V3MoodForm.stopKey));
      await _settleFiles(tester);
      // Everything picked, nothing written.
      expect(await h.today(), isNull);
      expect(await h.goods(), isEmpty);
      expect(await h.attachments(), isEmpty);
      expect(h.sent, isEmpty);
      expect(
        h.files.existsSync() ? h.files.listSync(recursive: true) : const [],
        isEmpty,
      );

      await _save(tester);
      final e = (await h.today())!;
      expect((e.level, e.fine), (4, 70));
      expect(decodeMoodFeelings(e.feelingsJson), ['Calm', 'Grateful']);
      expect(e.line, 'Long day, good evening.');
      expect(e.isShared, isTrue); // V3.19g: shared unless Just me is on.
      final g = await h.goods();
      expect((g.single.position, g.single.body), (2, 'Walk after dinner'));
      final atts = await h.attachments();
      expect(atts.map((a) => a.kind).toSet(), {'photo', 'voice'});
      for (final a in atts) {
        final onDisk = File('${h.files.path}/${a.localPath}').readAsBytesSync();
        expect(PaperCrypto.isSealed(onDisk), isTrue);
      }
      // The recorder's raw file is gone; only the sealed copy stays.
      expect(File(h.media.recordingTo!).existsSync(), isFalse);
      expect(h.sent.map((e) => e.$1), [MoreEventTypes.moodEntrySaved]);
      // The Today card became the Today section.
      expect(find.byKey(V3MoodAddSheet.sheetKey), findsNothing);
      expect(find.text('Saved. Ancy can see it now'), findsOneWidget); // toast
      expect(find.byKey(V3MoodPage.todayCardKey), findsNothing);
      expect(find.text('Saved · shared with Ancy'), findsOneWidget);
      expect(find.text('You felt good'), findsOneWidget);
      expect(find.text('Ancy felt good'), findsOneWidget);
      expect(find.byKey(V3MoodPage.addKey), findsNothing);
    });

    _testPage('closing with something picked asks; Discard writes nothing', (
      tester,
    ) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(3)));
      await _tap(tester, find.byKey(V3MoodForm.voiceKey));
      await tester.pump(const Duration(seconds: 1));
      await _tap(tester, find.byKey(V3MoodForm.stopKey));
      final raw = h.media.recordingTo!;
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.discardButtonKey));
      await _settleFiles(tester);
      expect(find.byKey(V3MoodAddSheet.sheetKey), findsNothing);
      expect(await h.today(), isNull);
      expect(File(raw).existsSync(), isFalse);
    });

    _testPage('Save mood with no face asks for one', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _type(tester, V3MoodForm.lineKey, 'Quiet one');
      await _tap(tester, find.byKey(V3MoodAddSheet.saveKey));
      expect(find.text('Pick a face first'), findsOneWidget);
      expect(await h.today(), isNull);
    });

    _testPage('face and slider agree, with one screen-reader value', (
      tester,
    ) async {
      final h = await _Harness.create();
      final handle = tester.ensureSemantics();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      expect(_controlValue(tester), 'Not chosen');
      await _tap(tester, find.byKey(V3MoodControl.faceKey(5)));
      expect(_controlValue(tester), 'Great, 90 out of 100');
      final ruler = tester.getRect(find.byKey(V3MoodControl.rulerKey));
      await tester.tapAt(Offset(ruler.left + ruler.width * 0.3, ruler.center.dy));
      await _settle(tester);
      expect(_controlValue(tester), 'Meh, 30 out of 100');
      await tester.drag(
        find.byKey(V3MoodControl.rulerKey),
        Offset(ruler.width, 0),
      );
      await _settle(tester);
      expect(_controlValue(tester), 'Great, 100 out of 100');
      final node = tester.getSemantics(find.byType(V3MoodControl));
      final actions = node.getSemanticsData().customSemanticsActionIds!
          .map((id) => CustomSemanticsAction.getAction(id)!.label)
          .toList();
      expect(actions, kMoodLevelNames);
      await _save(tester);
      final e = (await h.today())!;
      expect((e.level, e.fine), (5, 100));
      handle.dispose();
    });

    _testPage('toggling sharing on the saved words, with Undo', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _tap(tester, find.byKey(V3MoodForm.feelingKey('Calm')));
      await _justMe(tester);
      await _save(tester);
      expect(find.text('Saved · just you'), findsOneWidget);

      await _tap(tester, find.byKey(V3MoodPage.shareKey));
      expect((await h.today())!.isShared, isTrue);
      expect(find.text('Saved · shared with Ancy'), findsOneWidget);
      expect(find.text('Shared with Ancy'), findsOneWidget); // the toast
      expect(h.sent.single.$1, MoreEventTypes.moodEntrySaved);
      expect(h.sent.single.$2['feelings'], ['Calm']);

      await _tap(tester, find.text('Undo'));
      expect((await h.today())!.isShared, isFalse);
      expect(find.text('Saved · just you'), findsOneWidget);
      expect(h.sent.last.$1, MoreEventTypes.moodEntryWithdrawn);
      expect(h.sent.last.$2.keys, ['id']);
    });

    _testPage('today saved and shared, Ancy shared: the frame\'s state', (
      tester,
    ) async {
      final h = await _Harness.create(keepToday: true);
      await _pump(tester, h);
      expect(find.text('Saved · shared with Ancy'), findsOneWidget);
      expect(find.text('You felt good'), findsOneWidget);
      expect(find.text('Ancy felt good'), findsOneWidget);
      expect(
        find.text('Grateful · Photo · “Long day, good evening.”'),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(find.byKey(V3MoodWeekInsights.mostlyKey)).label,
        'Mostly Good',
      );
      expect(find.text('13 CHECK-INS', findRichText: true), findsOneWidget);
      expect(find.text('Only you two see this.'), findsNothing);
      expect(find.text('Cooked lunch at home together'), findsWidgets);
      expect(find.bySemanticsLabel('Ancy, Fri: not shared'), findsOneWidget);
      expect(find.bySemanticsLabel('You, Mon: Meh'), findsOneWidget);
      expect(find.bySemanticsLabel('Ancy, Wed: Good'), findsOneWidget);
    });

    _testPage('no partner line when Ancy has not shared today', (
      tester,
    ) async {
      final h = await _Harness.create();
      await (h.db.update(h.db.localMoodEntries)
            ..where((t) => t.id.equals(moodEntryId(_ancy, _today))))
          .write(const LocalMoodEntriesCompanion(isShared: Value(false)));
      await _pump(tester, h);
      expect(find.byKey(V3MoodPage.partnerLineKey), findsNothing);
      expect(find.bySemanticsLabel('Ancy, Wed: not shared'), findsOneWidget);
    });

    _testPage('offline: saving and sharing work and wait in the outbox', (
      tester,
    ) async {
      final h = await _Harness.create()..online = false;
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(3)));
      await _justMe(tester);
      await _save(tester);
      await _tap(tester, find.byKey(V3MoodPage.shareKey));
      expect((await h.today())!.isShared, isTrue);
      expect(h.sent.single.$1, MoreEventTypes.moodEntrySaved);
      expect(h.relayed, isEmpty);
    });

    _testPage('a past day opens as a read-only sheet over Mood (V3.14c)', (
      tester,
    ) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      final mon = await (h.db.select(
        h.db.localMoodEntries,
      )..where((t) => t.id.equals(moodEntryId(_you, '2026-10-19')))).getSingle();
      await _tap(tester, find.byKey(V3MoodWeekView.dotKey('you', 4)));
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      expect(find.byKey(V3MoodPage.pageKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(V3ItemSheet.sheetKey),
          matching: find.text('Mon 19 Oct'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(V3MoodDaySheet.editKey), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(V3ItemSheet.sheetKey),
          matching: find.byType(TextField),
        ),
        findsNothing,
      );
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byKey(V3MoodDaySheet.viewKey), findsNothing);
      final after = await (h.db.select(
        h.db.localMoodEntries,
      )..where((t) => t.id.equals(moodEntryId(_you, '2026-10-19')))).getSingle();
      expect(after, mon);
    });

    _testPage('Ancy\'s day is read only', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.partnerLineKey));
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      expect(find.byKey(V3MoodDaySheet.editKey), findsNothing);
      expect(find.text('Only Ancy can change this.'), findsOneWidget);
      expect(find.text('Wed 21 Oct · Ancy’s, read only', findRichText: true), findsOneWidget);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      // Her past day from Day by day: read only too.
      await _tap(tester, find.byKey(V3MoodWeekView.dotKey('partner', 3)));
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      expect(find.byKey(V3MoodDaySheet.editKey), findsNothing);
    });

    _testPage('today: view, Edit on top, the same sheet becomes the form', (
      tester,
    ) async {
      final h = await _Harness.create(keepToday: true);
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      final pencil = find.byKey(V3MoodDaySheet.editKey);
      expect(pencil, findsOneWidget);
      expect(tester.getSemantics(pencil).label, 'Edit Today');

      await _tap(tester, pencil);
      expect(find.byKey(V3MoodDaySheet.formKey), findsOneWidget);
      expect(find.byType(V3Sheet), findsOneWidget);
      expect(find.text('Edit today'), findsOneWidget);
      expect(find.text('Delete today’s mood'), findsOneWidget);

      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);

      await _tap(tester, pencil);
      final had = decodeMoodFeelings((await h.today())!.feelingsJson);
      final pick = kMoodFeelings.firstWhere((f) => !had.contains(f));
      await _tap(tester, find.byKey(V3MoodForm.feelingKey(pick)));
      // Nothing written until Save.
      expect(decodeMoodFeelings((await h.today())!.feelingsJson), had);
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.keepButtonKey));
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      expect(find.text('Saved changes'), findsOneWidget);
      expect(decodeMoodFeelings((await h.today())!.feelingsJson), contains(pick));
    });

    _testPage('Edit ends with Delete today\'s mood; Undo brings it back', (
      tester,
    ) async {
      final h = await _Harness.create(keepToday: true);
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      await _tap(tester, find.byKey(V3MoodDaySheet.editKey));
      await _tap(tester, find.byKey(V3MoodDaySheet.deleteKey));
      expect(find.text('DELETE TODAY’S MOOD?'), findsOneWidget);
      expect(
        find.text(
          'The line and your good things go too. Ancy won’t see it anymore.',
        ),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(V3MoodDeleteConfirm.yesKey));
      await _settleFiles(tester);
      expect(await h.today(), isNull);
      expect(await h.goods(), isEmpty);
      expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
      expect(find.text('Mood deleted'), findsOneWidget);
      expect(find.byKey(V3MoodPage.todayCardKey), findsOneWidget);
      expect(h.sent.last.$1, MoreEventTypes.moodEntryWithdrawn);

      await _tap(tester, find.text('Undo'));
      await _settleFiles(tester);
      final back = (await h.today())!;
      expect(back.line, 'Long day, good evening.');
      expect((await h.goods()).length, 2);
      expect((await h.attachments()).single.id, 'att_today_photo');
      expect(find.byKey(V3MoodPage.myRowKey), findsOneWidget);
    });

    _testPage('a photo added and removed; one photo a day', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _justMe(tester);
      await _tap(tester, find.byKey(V3MoodForm.photoKey));
      // Figma 692:46306 as a pop-up; a Just me day keeps V3.18i's words.
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Choose from your phone'), findsOneWidget);
      expect(find.text('One photo a day. It stays on this phone.'), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
      expect(find.byKey(V3MoodForm.photoRowKey), findsOneWidget);
      expect(find.text('Photo added'), findsOneWidget);
      // The thumbnail and × are separate targets, each at least 44.
      final thumb = tester.getSize(find.byKey(V3MoodPhotoThumb.openKey));
      expect(thumb, const Size(40, 40));
      final x = tester.getSize(find.byKey(V3MoodForm.removePhotoKey));
      expect(x.height, greaterThanOrEqualTo(44));
      await _tap(tester, find.byKey(V3MoodForm.removePhotoKey));
      expect(find.text('Photo added'), findsNothing);
      // One photo a day: once one is on, the photo button goes.
      await _tap(tester, find.byKey(V3MoodForm.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.cameraKey));
      expect(find.text('Photo added'), findsOneWidget);
      expect(find.byKey(V3MoodForm.photoKey), findsNothing);
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _save(tester);
      final a = (await h.attachments()).single;
      expect(a.kind, 'photo');
      final onDisk = File('${h.files.path}/${a.localPath}').readAsBytesSync();
      expect(PaperCrypto.isSealed(onDisk), isTrue);
      expect(_has(onDisk, List<int>.filled(16, 7)), isFalse);
      expect(h.sent, isEmpty);

      // Edit, take it off, Save: the row and the file go.
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      expect(find.byKey(V3MoodDayView.photoKey), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodDaySheet.editKey));
      expect(find.text('Photo added'), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodForm.removePhotoKey));
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      await _settleFiles(tester);
      expect(await h.attachments(), isEmpty);
      expect(File('${h.files.path}/${a.localPath}').existsSync(), isFalse);
    });

    _testPage('a tap on the photo opens it full screen; Close comes back', (
      tester,
    ) async {
      final h = await _Harness.create(keepToday: true);
      final handle = tester.ensureSemantics();
      await tester.runAsync(() async {
        final rel = (await h.attachments()).single.localPath;
        await MoodFileVault(
          keyStore: h.keys,
          root: () async => h.files,
          scratch: () async => h.scratch,
        ).write(homeId: _home, rel: rel, bytes: v3TestPng(400, 300));
      });
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      await _settleFiles(tester);
      final before = h.files.listSync(recursive: true).length;
      await _tap(tester, find.byKey(V3MoodPhotoThumb.openKey));
      await _settleFiles(tester);
      expect(find.byKey(V3PhotoViewerPage.pageKey), findsOneWidget);
      expect(find.bySemanticsLabel('Photo, full screen'), findsOneWidget);
      expect(h.files.listSync(recursive: true).length, before);
      await _tap(tester, find.byKey(V3PhotoViewerPage.closeKey));
      expect(find.byKey(V3PhotoViewerPage.pageKey), findsNothing);
      expect(find.byKey(V3MoodDayView.photoKey), findsOneWidget);
      handle.dispose();
    });

    _testPage('a photo missing from this phone does not open', (tester) async {
      final h = await _Harness.create(keepToday: true);
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      await _settleFiles(tester);
      expect(find.byKey(V3MoodDayView.photoKey), findsOneWidget);
      expect(find.byKey(V3MoodPhotoThumb.openKey), findsNothing);
    });

    _testPage('a voice note: record, stop, play, delete and record again', (
      tester,
    ) async {
      final h = await _Harness.create();
      final handle = tester.ensureSemantics();
      final said = <String>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<
        dynamic
      >(SystemChannels.accessibility, (m) async {
        final data = (m as Map)['data'];
        if (data is Map && data['message'] is String) {
          said.add(data['message'] as String);
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockDecodedMessageHandler<dynamic>(
              SystemChannels.accessibility,
              null,
            ),
      );
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodForm.voiceKey));
      // The bar replaces the mic: dot, wave, mono timer, stop.
      expect(find.byKey(V3MoodForm.recordingKey), findsOneWidget);
      expect(find.byKey(V3MoodForm.voiceKey), findsNothing);
      expect(find.text('Recording'), findsOneWidget);
      expect(
        find.text('Tap stop when you’re done. Up to 60 seconds.'),
        findsOneWidget,
      );
      for (var i = 0; i < 24; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      // The mono timer counts up (the taps around it take a moment too).
      final shown = tester.widget<Text>(find.byKey(V3MoodForm.timeKey)).data!;
      expect(shown, matches(RegExp(r'^0:2\d$')));
      await _tap(tester, find.byKey(V3MoodForm.stopKey));
      expect(said, containsAllInOrder(['Recording', 'Recording stopped']));
      // Stop: the player, with its length and ×.
      expect(find.byKey(V3MoodVoiceNote.key_), findsOneWidget);
      expect(find.text(shown), findsOneWidget);
      expect(
        find.text('Voice note saved. Play it, or tap × to record again.'),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(V3MoodVoiceNote.playKey));
      await _settleFiles(tester);
      // Not saved yet: it plays from the recorder's scratch file.
      expect(h.media.played.single, h.media.recordingTo);
      expect(await h.attachments(), isEmpty);
      final first = h.media.recordingTo!;
      await _tap(tester, find.byKey(V3MoodVoiceNote.deleteKey));
      await _settleFiles(tester);
      expect(File(first).existsSync(), isFalse);
      expect(find.byKey(V3MoodForm.voiceKey), findsOneWidget);
      // Record again, then save.
      await _tap(tester, find.byKey(V3MoodForm.voiceKey));
      await tester.pump(const Duration(seconds: 3));
      await _tap(tester, find.byKey(V3MoodForm.stopKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _save(tester);
      final a = (await h.attachments()).single;
      expect(a.kind, 'voice');
      // From the day's view it plays from a decrypted scratch copy.
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      // Its length, known from the recording.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Text &&
              w.key == V3MoodVoiceNote.lengthKey &&
              RegExp(r'^0:0[3-5]$').hasMatch(w.data!),
        ),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(V3MoodVoiceNote.playKey));
      await _settleFiles(tester);
      expect(h.media.played.last, startsWith('${h.scratch.path}/play/'));
      expect(h.media.playedBytes.last, const [1, 2, 3]);
      handle.dispose();
    });

    _testPage('the microphone refused: a plain line, nothing kept', (
      tester,
    ) async {
      final h = await _Harness.create();
      h.media.allowMic = false;
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodForm.voiceKey));
      expect(
        find.textContaining('Cove needs the microphone to record.'),
        findsOneWidget,
      );
      expect(find.byKey(V3MoodForm.recordingKey), findsNothing);
      expect(await h.attachments(), isEmpty);
    });

    _testPage('a voice note stops itself at 60 seconds', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodForm.voiceKey));
      for (var i = 0; i < 61; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await _settleFiles(tester);
      expect(find.byKey(V3MoodForm.recordingKey), findsNothing);
      expect(find.text('1:00'), findsOneWidget);
    });

    // V3.9e: old plain files, sealed by the migration, still show and play.
    _testPage('after the migration the photo shows and the voice note plays', (
      tester,
    ) async {
      final h = await _Harness.create();
      final id = moodEntryId(_you, _today);
      final photo = <int>[0xFF, 0xD8, 0xFF, 0xE0, ...List<int>.filled(40, 9)];
      const voice = <int>[0, 0, 0, 0x20, 0x66, 0x74, 0x79, 0x70, 5, 6, 7];
      await tester.runAsync(() async {
        await h.db.into(h.db.localMoodEntries).insert(
          LocalMoodEntry(
            id: id,
            homeId: _home,
            memberId: _you,
            date: _today,
            level: 4,
            fine: 70,
            feelingsJson: '[]',
            isShared: false,
            createdAt: _now.toUtc(),
            updatedAt: _now.toUtc(),
          ),
        );
        for (final (rel, kind, bytes) in [
          ('mood/$id/p.jpg', 'photo', photo),
          ('mood/$id/v.m4a', 'voice', voice),
        ]) {
          final f = File('${h.files.path}/$rel');
          await f.parent.create(recursive: true);
          await f.writeAsBytes(bytes);
          await h.db.into(h.db.localMoodAttachments).insert(
            LocalMoodAttachment(
              id: kind,
              entryId: id,
              kind: kind,
              localPath: rel,
            ),
          );
        }
        final r = await MoodFileVault(
          keyStore: h.keys,
          root: () async => h.files,
          scratch: () async => h.scratch,
        ).migrate(h.db);
        expect(r.sealed, 2);
      });
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.myRowKey));
      await _settleFiles(tester);
      final thumb = tester
          .widgetList<Image>(find.byType(Image))
          .map((i) => i.image)
          .whereType<ResizeImage>()
          .map((r) => r.imageProvider)
          .whereType<MemoryImage>()
          .single;
      expect(thumb.bytes, photo);
      await _tap(tester, find.byKey(V3MoodVoiceNote.playKey));
      await _settleFiles(tester);
      expect(h.media.playedBytes.single, voice);
      final copy = File(h.media.played.single);
      expect(copy.existsSync(), isTrue);
      // Closing removes the decrypted copy.
      await tester.pumpWidget(const SizedBox());
      await _settleFiles(tester);
      expect(copy.existsSync(), isFalse);
    });

    // V3.9e item 3: a shared entry never carries an attachment.
    _testPage('a shared entry with a photo and a voice note: the outbox has '
        'neither', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _tap(tester, find.byKey(V3MoodForm.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
      await _tap(tester, find.byKey(V3MoodForm.voiceKey));
      await tester.pump(const Duration(seconds: 2));
      await _tap(tester, find.byKey(V3MoodForm.stopKey));
      await _save(tester);
      final atts = await h.attachments();
      expect(atts.map((a) => a.kind).toSet(), {'photo', 'voice'});
      // V3.19g: shared by default, so the entry went at Save.
      expect(h.sent, isNotEmpty);
      for (final (type, payload) in h.sent) {
        expect(type, MoreEventTypes.moodEntrySaved);
        final json = jsonEncode(payload);
        expect(json, isNot(contains('mood/')));
        expect(json.toLowerCase(), isNot(contains('attach')));
        for (final a in atts) {
          expect(json, isNot(contains(a.id)));
        }
      }
    });

    _testPage('the old insights page is the Mood page', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h, page: const V3MoodInsightsPage(hasBottomNav: false));
      expect(find.byKey(V3MoodPage.pageKey), findsOneWidget);
      expect(find.byKey(V3MoodPage.todayCardKey), findsOneWidget);
    });

    _testPage('the More card opens Mood', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h, page: const V3MorePage());
      await _tap(tester, find.byKey(V3MorePage.doorKey(V3MoreDoor.mood)));
      expect(find.byType(V3MoodPage), findsOneWidget);
    });
  });

  group('not enough yet (under 3 check-ins, PROPOSED 3)', () {
    Future<_Harness> withEntries(
      List<(String member, String date, bool shared)> rows,
    ) async {
      final h = await _Harness.create(fixture: V3MoreFixture.dayOne());
      for (final (member, date, shared) in rows) {
        await h.db.into(h.db.localMoodEntries).insert(
          LocalMoodEntry(
            id: moodEntryId(member, date),
            homeId: _home,
            memberId: member,
            date: date,
            level: 4,
            fine: 70,
            feelingsJson: jsonEncode(['Calm']),
            isShared: shared,
            createdAt: _now.toUtc(),
            updatedAt: _now.toUtc(),
          ),
        );
      }
      return h;
    }

    String? title(WidgetTester tester) {
      final f = find.byKey(V3MoodPage.notEnoughTitleKey);
      return f.evaluate().isEmpty ? null : tester.widget<Text>(f).data;
    }

    test('the number follows', () {
      expect(
        moodNotEnoughLine(0),
        'Three more check-ins and Cove shows how your week feels.',
      );
      expect(
        moodNotEnoughLine(1),
        'Two more check-ins and Cove shows how your week feels.',
      );
      expect(
        moodNotEnoughLine(2),
        'One more check-in and Cove shows how your week feels.',
      );
    });

    _testPage('0 check-ins this week', (tester) async {
      final h = await withEntries([(_you, '2026-10-01', false)]);
      await _pump(tester, h);
      expect(title(tester), moodNotEnoughLine(0));
      expect(find.text('0 of 3 · Insights start after 3 check-ins.', findRichText: true), findsOneWidget);
      expect(find.text('This week', findRichText: true), findsOneWidget);
      expect(find.byKey(V3MoodPage.addKey), findsOneWidget);
      expect(find.byKey(V3MoodPage.todayCardKey), findsNothing);
      expect(find.byKey(V3MoodPage.weekKey), findsNothing);
      // No figure is invented: no Mostly, no Felt most, no count.
      expect(find.text('THIS WEEK, MOSTLY'), findsNothing);
      expect(find.text('Felt most'), findsNothing);
    });

    _testPage('1 check-in: the frame\'s state', (tester) async {
      final h = await withEntries([(_you, '2026-10-20', false)]);
      await _pump(tester, h);
      expect(find.text('NOT ENOUGH YET'), findsOneWidget);
      expect(
        title(tester),
        'Two more check-ins and Cove shows how your week feels.',
      );
      expect(find.text('1 of 3 · Insights start after 3 check-ins.', findRichText: true), findsOneWidget);
      expect(find.text('Add today’s mood'), findsOneWidget);
      expect(find.byType(V3Button), findsOneWidget);
    });

    _testPage('2 check-ins: Ancy\'s shared day counts, a private one does not', (
      tester,
    ) async {
      final h = await withEntries([
        (_you, '2026-10-20', false),
        (_ancy, '2026-10-19', true),
        (_ancy, '2026-10-18', false),
      ]);
      await _pump(tester, h);
      expect(title(tester), moodNotEnoughLine(2));
      // Saving today makes 3: the week shows, with today on top.
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(5)));
      await _save(tester);
      expect(title(tester), isNull);
      expect(find.byKey(V3MoodPage.weekKey), findsOneWidget);
      expect(find.text('3 CHECK-INS', findRichText: true), findsOneWidget);
      expect(find.byKey(V3MoodPage.myRowKey), findsOneWidget);
    });

    _testPage('3 check-ins open on the insights', (tester) async {
      final h = await withEntries([
        (_you, '2026-10-20', false),
        (_you, '2026-10-19', false),
        (_ancy, '2026-10-19', true),
      ]);
      await _pump(tester, h);
      expect(title(tester), isNull);
      expect(find.byKey(V3MoodPage.todayCardKey), findsOneWidget);
      expect(find.text('3 CHECK-INS', findRichText: true), findsOneWidget);
      expect(find.text('Good or Great on 3 of them.', findRichText: true), findsOneWidget);
    });

    _testPage('saved today with 1 check-in: the Today section, no second '
        'button', (tester) async {
      final h = await withEntries([(_you, '2026-10-21', false)]);
      await _pump(tester, h);
      expect(find.byKey(V3MoodPage.myRowKey), findsOneWidget);
      expect(title(tester), moodNotEnoughLine(1));
      expect(find.byKey(V3MoodPage.addKey), findsNothing);
    });
  });

  group('numbers agree (V3.19f item 8)', () {
    int feltTimes(WidgetTester tester, String feeling) {
      final node = find.bySemanticsLabel(RegExp('^$feeling, \\d+ times?\$'));
      final label = tester.getSemantics(node).label;
      return int.parse(RegExp(r'(\d+)').firstMatch(label)!.group(1)!);
    }

    _testPage('check-ins and Felt most move once today is saved', (
      tester,
    ) async {
      final h = await _Harness.create();
      final handle = tester.ensureSemantics();
      await _pump(tester, h);
      // Yours Thu to Tue (6) and Ancy's shared days (6).
      expect(find.text('12 CHECK-INS', findRichText: true), findsOneWidget);
      expect(feltTimes(tester, 'Calm'), 6);
      expect(feltTimes(tester, 'Grateful'), 3);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _tap(tester, find.byKey(V3MoodForm.feelingKey('Calm')));
      await _tap(tester, find.byKey(V3MoodForm.feelingKey('Grateful')));
      await _save(tester);
      expect(find.text('13 CHECK-INS', findRichText: true), findsOneWidget);
      expect(feltTimes(tester, 'Calm'), 7);
      expect(feltTimes(tester, 'Grateful'), 4);
      // The day-by-day dots count the same check-ins.
      final dots = tester
          .widgetList<V3MoodDotView>(find.byType(V3MoodDotView))
          .where((d) => d.level != null)
          .length;
      expect(dots, 13);
      handle.dispose();
    });
  });

  group('privacy (V3.8e item 10)', () {
    _testPage('no mood words reach a log line or a notification', (
      tester,
    ) async {
      final h = await _Harness.create();
      final lines = <String>[];
      final original = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) {
        if (m != null) lines.add(m);
      };

      const secretLine = 'Secret line about the day';
      const secretGood = 'Secret good thing';
      await (h.notifications.scheduleMoodReminder(
        at: DateTime(2026, 10, 21, 21, 30),
        homeId: _home,
      ));
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(2)));
      await _tap(tester, find.byKey(V3MoodForm.feelingKey('Anxious')));
      await _type(tester, V3MoodForm.lineKey, secretLine);
      await _type(tester, V3MoodForm.goodKey(1), secretGood);
      await _save(tester);
      await _tap(tester, find.byKey(V3MoodPage.shareKey));
      await _tap(tester, find.byKey(V3MoodPage.shareKey));

      debugPrint = original;
      final secrets = [secretLine, secretGood, 'Anxious', 'Meh', '"level"'];
      for (final l in lines) {
        for (final s in secrets) {
          expect(l.contains(s), isFalse, reason: 'log line: $l');
        }
      }
      final notes = [...h.sink.shown, for (final s in h.sink.scheduled) s.n];
      expect(notes, isNotEmpty);
      for (final n in notes) {
        final text = '${n.title} ${n.body} ${n.tapPayload.payload}';
        for (final s in secrets) {
          expect(text.contains(s), isFalse, reason: 'notification: $text');
        }
        expect(n.body, 'How was today?');
      }
    });

    _testPage('a private entry is in no outbox row', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _tap(tester, find.byKey(V3MoodForm.feelingKey('Calm')));
      await _type(tester, V3MoodForm.lineKey, 'Just for me');
      await _type(tester, V3MoodForm.goodKey(3), 'Tea');
      await _tap(tester, find.byKey(V3MoodForm.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.cameraKey));
      await _justMe(tester);
      await _save(tester);
      expect(h.sent, isEmpty);
      expect(await h.db.select(h.db.localOutboxEvents).get(), isEmpty);
      expect(await h.db.select(h.db.localAppliedEvents).get(), isEmpty);
    });

    test('no analytics or crash-report package is in the app', () {
      final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
      for (final p in [
        'firebase_analytics',
        'firebase_crashlytics',
        'sentry',
        'mixpanel',
        'amplitude',
        'posthog',
      ]) {
        expect(pubspec.contains(p), isFalse, reason: p);
      }
    });
  });

  group('large text, small screens, reduce motion', () {
    for (final size in const [Size(393, 852), Size(320, 700)]) {
      _testPage('200 percent text at ${size.width.toInt()} wide', (
        tester,
      ) async {
        final h = await _Harness.create(keepToday: true);
        await _pump(tester, h, size: size, textScale: 2);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.byKey(V3MoodWeekInsights.footKey),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        final d1 = await _Harness.create(fixture: V3MoreFixture.dayOne());
        await _pump(tester, d1, size: size, textScale: 2);
        expect(find.byKey(V3MoodPage.dayOneKey), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    _testPage('the sheet at 200 percent on 320 x 568: recording and a photo',
        (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h, size: const Size(320, 568), textScale: 2);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(V3MoodForm.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
      await _tap(tester, find.byKey(V3MoodForm.voiceKey));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(V3MoodForm.stopKey));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(V3MoodAddSheet.saveKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    _testPage('reduce motion: a face tap draws at once', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      await tester.tap(find.byKey(V3MoodControl.faceKey(4)));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      await _settle(tester);
    });

    _testPage('every face has a name on screen', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.addKey));
      for (final n in kMoodLevelNames) {
        expect(
          find.descendant(
            of: find.byKey(V3MoodAddSheet.sheetKey),
            matching: find.text(n),
          ),
          findsOneWidget,
        );
      }
    });
  });
}
