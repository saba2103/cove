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
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/mood_reminder.dart';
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

  group('the page', () {
    _testPage('nothing yet: the day one page, then the check-in', (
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
      // Change 35: the first step is "Add today’s mood".
      expect(find.text('Check in tonight'), findsNothing);
      expect(find.text('Add today’s mood'), findsOneWidget);
      expect(
        find.text('A face and a few words. It takes a minute.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('9:30 PM works for most.', findRichText: true), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodPage.checkInKey));
      expect(find.byKey(V3MoodPage.dayOneKey), findsNothing);
      expect(find.text('Saves as you go'), findsOneWidget);
      expect(find.text('Mostly good'), findsNothing);
      expect(find.text('Only you see this.'), findsOneWidget);
      // The empty week: every dot names its day and says why it is empty.
      expect(find.bySemanticsLabel('You, Wed: no check-in'), findsOneWidget);
      expect(find.bySemanticsLabel('Ancy, Thu: not shared'), findsOneWidget);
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

    _testPage('save as you go; a new entry is private', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      expect(find.text('Saves as you go'), findsOneWidget);
      expect(await h.today(), isNull);

      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      var e = await h.today();
      expect(e!.level, 4);
      expect(e.fine, 70);
      expect(e.isShared, isFalse);
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text(' · only you'), findsOneWidget);

      await _tap(tester, find.byKey(V3MoodPage.feelingKey('Grateful')));
      await _tap(tester, find.byKey(V3MoodPage.feelingKey('Calm')));
      e = await h.today();
      expect(decodeMoodFeelings(e!.feelingsJson), ['Calm', 'Grateful']);

      await _type(tester, V3MoodPage.lineKey, 'Long day, good evening.');
      expect((await h.today())!.line, 'Long day, good evening.');

      await _type(tester, V3MoodPage.goodKey(2), 'Walk after dinner');
      final g = await h.goods();
      expect(g.single.position, 2);
      expect(g.single.body, 'Walk after dinner');

      // Private the whole time: nothing went to the outbox.
      expect(h.sent, isEmpty);
      expect(await h.db.select(h.db.localOutboxEvents).get(), isEmpty);
    });

    _testPage('words written before a face save, and stay private', (
      tester,
    ) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _type(tester, V3MoodPage.lineKey, 'Quiet one');
      final e = await h.today();
      expect(e!.level, kMoodNoLevel);
      expect(e.line, 'Quiet one');
      // No face, no sharing: the words after Saved are not a button.
      await _tap(tester, find.byKey(V3MoodPage.shareKey));
      expect((await h.today())!.isShared, isFalse);
      expect(h.sent, isEmpty);
    });

    _testPage('face and slider agree, with one screen-reader value', (
      tester,
    ) async {
      final h = await _Harness.create();
      final handle = tester.ensureSemantics();
      await _pump(tester, h);
      expect(_controlValue(tester), 'Not chosen');

      await _tap(tester, find.byKey(V3MoodControl.faceKey(5)));
      expect(_controlValue(tester), 'Great, 90 out of 100');

      // Tap the ruler at 30 percent: Meh, and the Meh face is chosen.
      final ruler = tester.getRect(find.byKey(V3MoodControl.rulerKey));
      await tester.tapAt(Offset(ruler.left + ruler.width * 0.3, ruler.center.dy));
      await _settle(tester);
      expect(_controlValue(tester), 'Meh, 30 out of 100');
      var e = await h.today();
      expect((e!.level, e.fine), (2, 30));

      // Drag to the right end: Great, 100.
      await tester.drag(
        find.byKey(V3MoodControl.rulerKey),
        Offset(ruler.width, 0),
      );
      await _settle(tester);
      expect(_controlValue(tester), 'Great, 100 out of 100');
      e = await h.today();
      expect((e!.level, e.fine), (5, 100));

      // Every face is a named action of the one control.
      final node = tester.getSemantics(find.byType(V3MoodControl));
      final actions = node.getSemanticsData().customSemanticsActionIds!
          .map((id) => CustomSemanticsAction.getAction(id)!.label)
          .toList();
      expect(actions, kMoodLevelNames);
      handle.dispose();
    });

    _testPage('toggling sharing, with Undo', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _tap(tester, find.byKey(V3MoodPage.feelingKey('Calm')));
      expect(find.text('Only you see this.'), findsOneWidget);

      await _tap(tester, find.byKey(V3MoodPage.shareKey));
      expect((await h.today())!.isShared, isTrue);
      expect(find.text(' · shared with Ancy'), findsOneWidget);
      expect(find.text('Shared with Ancy'), findsOneWidget); // the toast
      expect(find.text('Only you two see this.'), findsOneWidget);
      expect(h.sent.single.$1, MoreEventTypes.moodEntrySaved);
      expect(h.sent.single.$2['feelings'], ['Calm']);

      await _tap(tester, find.text('Undo'));
      expect((await h.today())!.isShared, isFalse);
      expect(find.text(' · only you'), findsOneWidget);
      expect(find.text('Only you see this.'), findsOneWidget);
      expect(h.sent.last.$1, MoreEventTypes.moodEntryWithdrawn);
      expect(h.sent.last.$2.keys, ['id']);
    });

    _testPage('today saved and shared, Ancy shared: the frame\'s state', (
      tester,
    ) async {
      final h = await _Harness.create(keepToday: true);
      await _pump(tester, h);
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text(' · shared with Ancy'), findsOneWidget);
      expect(find.text('Ancy felt grateful today.'), findsOneWidget);
      expect(find.text('Mostly good'), findsOneWidget);
      expect(find.text('Only you two see this.'), findsOneWidget);
      expect(find.text('Long day, good evening.'), findsOneWidget);
      expect(find.text('Cooked lunch at home together'), findsOneWidget);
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
      await _tap(tester, find.byKey(V3MoodControl.faceKey(3)));
      await _tap(tester, find.byKey(V3MoodPage.shareKey));
      expect(find.text('Saved'), findsOneWidget);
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
      // A sheet over the page, not a page push: Mood stays drawn behind.
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      expect(find.byKey(V3MoodPage.pageKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(V3ItemSheet.sheetKey),
          matching: find.text('Mon 19 Oct'),
        ),
        findsOneWidget,
      );
      // Read only: no pencil on a past day, nothing to type or tap.
      expect(find.byKey(V3MoodDaySheet.editKey), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(V3ItemSheet.sheetKey),
          matching: find.byType(TextField),
        ),
        findsNothing,
      );
      // Android back closes it; nothing was written.
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byKey(V3MoodDaySheet.viewKey), findsNothing);
      final after = await (h.db.select(
        h.db.localMoodEntries,
      )..where((t) => t.id.equals(moodEntryId(_you, '2026-10-19')))).getSingle();
      expect(after, mon);
    });

    _testPage('today: view, pencil, the same sheet becomes the form (V3.14c)', (
      tester,
    ) async {
      final h = await _Harness.create(keepToday: true);
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodWeekView.dotKey('you', 6)));
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(V3ItemSheet.sheetKey),
          matching: find.text('Today'),
        ),
        findsOneWidget,
      );
      final pencil = find.byKey(V3MoodDaySheet.editKey);
      expect(pencil, findsOneWidget);
      expect(tester.getSemantics(pencil).label, 'Edit Today');

      // Pencil: the same sheet (one V3Sheet, no second route) is the form.
      await _tap(tester, pencil);
      expect(find.byKey(V3MoodDaySheet.formKey), findsOneWidget);
      expect(find.byKey(V3MoodDaySheet.viewKey), findsNothing);
      expect(find.byType(V3Sheet), findsOneWidget);
      expect(find.text('Edit today'), findsOneWidget);

      // Cancel untouched: back on the view, no confirm.
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);

      // Changed: Cancel asks; Keep editing stays; Save lands on the view.
      await _tap(tester, pencil);
      final entry = (await h.today())!;
      final had = decodeMoodFeelings(entry.feelingsJson);
      final pick = kMoodFeelings.firstWhere((f) => !had.contains(f));
      await _tap(tester, find.byKey(V3MoodDaySheet.feelingKey(pick)));
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.keepButtonKey));
      expect(find.byKey(V3MoodDaySheet.formKey), findsOneWidget);
      await _tap(tester, find.byKey(V3ItemSheet.saveKey));
      await _settle(tester);
      expect(find.byKey(V3MoodDaySheet.viewKey), findsOneWidget);
      expect(find.text('Saved changes'), findsOneWidget);
      expect(decodeMoodFeelings((await h.today())!.feelingsJson), contains(pick));
    });

    _testPage('a photo stays on this phone; remove has Undo', (
      tester,
    ) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.photoKey));
      expect(find.text('It stays on this phone.'), findsOneWidget);
      // V3.14a: Add a photo is a centred pop-up.
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.byType(V3Sheet), findsNothing);
      await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
      await _settleFiles(tester);
      final a = (await h.attachments()).single;
      expect(a.kind, 'photo');
      expect(a.localPath, startsWith('mood/${moodEntryId(_you, _today)}/'));
      // V3.9e: sealed on disk, never the plain bytes.
      final onDisk = File('${h.files.path}/${a.localPath}').readAsBytesSync();
      expect(PaperCrypto.isSealed(onDisk), isTrue);
      expect(_has(onDisk, List<int>.filled(16, 7)), isFalse);
      expect(find.byKey(V3MoodPage.photoAttachmentKey), findsOneWidget);
      // The thumbnail is decrypted in memory.
      expect(find.byType(Image), findsWidgets);
      expect(
        tester.widgetList<Image>(find.byType(Image)).any(
          (i) =>
              i.image is ResizeImage &&
              (i.image as ResizeImage).imageProvider is MemoryImage,
        ),
        isTrue,
      );
      // The entry was made private to hold it; nothing was sent.
      expect(h.sent, isEmpty);

      await _tap(tester, find.byKey(V3MoodPage.removePhotoKey));
      expect(await h.attachments(), isEmpty);
      await _tap(tester, find.text('Undo'));
      expect((await h.attachments()).single.id, a.id);
    });

    // V3.10f item 1: a tap on the photo opens it full screen, from memory.
    _testPage('a tap on the photo opens it full screen; Close comes back', (
      tester,
    ) async {
      final h = await _Harness.create();
      h.media.photoBytes = v3TestPng(400, 300);
      final handle = tester.ensureSemantics();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
      await _settleFiles(tester);
      final before = h.files.listSync(recursive: true).length;
      final scratch = h.scratch.existsSync()
          ? h.scratch.listSync(recursive: true).length
          : 0;
      await _tap(tester, find.byKey(V3MoodPage.photoOpenKey));
      await _settleFiles(tester);
      expect(find.byKey(V3PhotoViewerPage.pageKey), findsOneWidget);
      expect(find.bySemanticsLabel('Photo, full screen'), findsOneWidget);
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      expect(find.byKey(V3PhotoViewerPage.errorKey), findsNothing);
      // Nothing decrypted was written: no new file, no scratch copy.
      expect(h.files.listSync(recursive: true).length, before);
      expect(
        h.scratch.existsSync() ? h.scratch.listSync(recursive: true).length : 0,
        scratch,
      );
      await _tap(tester, find.byKey(V3PhotoViewerPage.closeKey));
      expect(find.byKey(V3PhotoViewerPage.pageKey), findsNothing);
      expect(find.byKey(V3MoodPage.photoAttachmentKey), findsOneWidget);
      handle.dispose();
    });

    // A photo that is not on this phone (gone after a restore): nothing to
    // open, as before.
    _testPage('a photo missing from this phone does not open', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
      await _settleFiles(tester);
      final a = (await h.attachments()).single;
      File('${h.files.path}/${a.localPath}').deleteSync();
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, h);
      await _settleFiles(tester);
      expect(find.byKey(V3MoodPage.photoAttachmentKey), findsOneWidget);
      expect(find.byKey(V3MoodPage.photoOpenKey), findsNothing);
    });

    _testPage('a voice note: record, play, delete', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.voiceKey));
      expect(
        find.text('Up to 60 seconds. It stays on this phone.'),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(V3MoodVoiceSheet.recordKey));
      expect(find.text('Stop'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await _tap(tester, find.byKey(V3MoodVoiceSheet.recordKey));
      await _settleFiles(tester);
      final a = (await h.attachments()).single;
      expect(a.kind, 'voice');
      // V3.9e: the recorder's raw file is gone; only the sealed copy stays.
      expect(h.media.recordingTo, startsWith(h.scratch.path));
      expect(File(h.media.recordingTo!).existsSync(), isFalse);
      final onDisk = File('${h.files.path}/${a.localPath}').readAsBytesSync();
      expect(PaperCrypto.isSealed(onDisk), isTrue);
      await _tap(tester, find.byKey(V3MoodPage.playKey));
      await _settleFiles(tester);
      // Played from a decrypted scratch copy, not the sealed file.
      final played = h.media.played.single;
      expect(played, startsWith('${h.scratch.path}/play/'));
      expect(h.media.playedBytes.single, const [1, 2, 3]);
      await _tap(tester, find.byKey(V3MoodPage.deleteVoiceKey));
      expect(await h.attachments(), isEmpty);
      expect(find.text('Voice note deleted'), findsOneWidget);
    });

    _testPage('the microphone refused: a plain line, nothing kept', (
      tester,
    ) async {
      final h = await _Harness.create();
      h.media.allowMic = false;
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.voiceKey));
      await _tap(tester, find.byKey(V3MoodVoiceSheet.recordKey));
      expect(
        find.textContaining('Cove needs the microphone to record.'),
        findsOneWidget,
      );
      expect(await h.attachments(), isEmpty);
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
      for (final rel in ['mood/$id/p.jpg', 'mood/$id/v.m4a']) {
        final b = File('${h.files.path}/$rel').readAsBytesSync();
        expect(PaperCrypto.isSealed(b), isTrue);
      }
      await _pump(tester, h);
      await _settleFiles(tester);
      final thumb = tester
          .widgetList<Image>(find.byType(Image))
          .map((i) => i.image)
          .whereType<ResizeImage>()
          .map((r) => r.imageProvider)
          .whereType<MemoryImage>()
          .single;
      expect(thumb.bytes, photo);
      await _tap(tester, find.byKey(V3MoodPage.playKey));
      await _settleFiles(tester);
      expect(h.media.playedBytes.single, voice);
      final copy = File(h.media.played.single);
      expect(copy.existsSync(), isTrue);
      // Closing the page removes the decrypted copy.
      await tester.pumpWidget(const SizedBox());
      await _settleFiles(tester);
      expect(copy.existsSync(), isFalse);
      expect(Directory('${h.scratch.path}/play').existsSync(), isFalse);
    });

    // V3.9e item 3: a shared entry never carries an attachment.
    _testPage('a shared entry with a photo and a voice note: the outbox has '
        'neither', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _tap(tester, find.byKey(V3MoodPage.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.galleryKey));
      await _settleFiles(tester);
      await _tap(tester, find.byKey(V3MoodPage.voiceKey));
      await _tap(tester, find.byKey(V3MoodVoiceSheet.recordKey));
      await tester.pump(const Duration(seconds: 2));
      await _tap(tester, find.byKey(V3MoodVoiceSheet.recordKey));
      await _settleFiles(tester);
      final atts = await h.attachments();
      expect(atts.map((a) => a.kind).toSet(), {'photo', 'voice'});
      expect(h.sent, isEmpty);

      await _tap(tester, find.byKey(V3MoodPage.shareKey));
      await _tap(tester, find.byKey(V3MoodPage.feelingKey('Calm')));
      expect(h.sent, isNotEmpty);
      for (final (type, payload) in h.sent) {
        expect(type, MoreEventTypes.moodEntrySaved);
        expect(payload.keys.toSet(), {
          'id',
          'member_id',
          'date',
          'level',
          'fine',
          'feelings',
          'line',
          'good_things',
          'created_at',
          'updated_at',
        });
        final json = jsonEncode(payload);
        expect(json, isNot(contains('mood/')));
        expect(json.toLowerCase(), isNot(contains('attach')));
        for (final a in atts) {
          expect(json, isNot(contains(a.id)));
        }
      }
    });

    _testPage('a voice note stops itself at 60 seconds', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.voiceKey));
      await _tap(tester, find.byKey(V3MoodVoiceSheet.recordKey));
      for (var i = 0; i < 61; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await _settleFiles(tester);
      expect(find.byType(V3MoodVoiceSheet), findsNothing);
      expect((await h.attachments()).single.kind, 'voice');
    });

    _testPage('Mood insights opens its page', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await _tap(tester, find.byKey(V3MoodPage.insightsKey));
      expect(find.byType(V3MoodInsightsPage), findsOneWidget);
    });

    // V3.8f item 7: day one, then the next day with real data.
    _testPage('the day after day one, Mood and its insights', (tester) async {
      final h = await _Harness.create(fixture: V3MoreFixture.dayOne());
      await _pump(tester, h);
      expect(find.byKey(V3MoodPage.dayOneKey), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodPage.checkInKey));
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      expect((await h.today())!.level, 4);
      await tester.pumpWidget(const SizedBox());

      h.now = DateTime(2026, 10, 22, 9);
      await _pump(tester, h);
      expect(find.byKey(V3MoodPage.dayOneKey), findsNothing);
      expect(find.bySemanticsLabel('You, Wed: Good'), findsOneWidget);
      await _tap(tester, find.byKey(V3MoodPage.insightsKey));
      expect(find.byType(V3MoodInsightsPage), findsOneWidget);
      expect(find.text('Not enough yet'), findsOneWidget);
      expect(find.text('1 CHECK-IN', findRichText: true), findsOneWidget);
      expect(find.bySemanticsLabel('You, Wed: Good'), findsOneWidget);
    });

    _testPage('the More card opens Mood', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h, page: const V3MorePage());
      await _tap(tester, find.byKey(V3MorePage.doorKey(V3MoreDoor.mood)));
      expect(find.byType(V3MoodPage), findsOneWidget);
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
      await _tap(tester, find.byKey(V3MoodControl.faceKey(2)));
      await _tap(tester, find.byKey(V3MoodPage.feelingKey('Anxious')));
      await _type(tester, V3MoodPage.lineKey, secretLine);
      await _type(tester, V3MoodPage.goodKey(1), secretGood);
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
      await _tap(tester, find.byKey(V3MoodControl.faceKey(4)));
      await _tap(tester, find.byKey(V3MoodPage.feelingKey('Calm')));
      await _type(tester, V3MoodPage.lineKey, 'Just for me');
      await _type(tester, V3MoodPage.goodKey(3), 'Tea');
      await _tap(tester, find.byKey(V3MoodPage.photoKey));
      await _tap(tester, find.byKey(V3MoodPhotoSheet.cameraKey));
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
          find.byKey(V3MoodPage.footKey),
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

    _testPage('reduce motion: a face tap draws at once', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      await tester.tap(find.byKey(V3MoodControl.faceKey(4)));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      await _settle(tester);
    });

    _testPage('every face has a name on screen', (tester) async {
      final h = await _Harness.create();
      await _pump(tester, h);
      for (final n in kMoodLevelNames) {
        expect(find.text(n), findsOneWidget);
      }
    });
  });
}
