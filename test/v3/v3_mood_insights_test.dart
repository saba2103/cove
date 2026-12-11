import 'dart:convert';

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/mood_insights.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

const String _home = V3MoreFixture.homeId;
const String _you = V3MoreFixture.youId;
const String _ancy = V3MoreFixture.ancyId;
final DateTime _now = V3MoreFixture.now; // Wed 21 Oct 2026

/// `2026-10-<day>`.
String _d(int day) => '2026-10-$day';

LocalMoodEntry _e(
  String member,
  int day,
  int level, {
  List<String> feelings = const [],
  bool shared = true,
}) => LocalMoodEntry(
  id: moodEntryId(member, _d(day)),
  homeId: _home,
  memberId: member,
  date: _d(day),
  level: level,
  fine: level * 20 - 10,
  feelingsJson: jsonEncode(feelings),
  isShared: shared,
  createdAt: _now,
  updatedAt: _now,
);

LocalGoodThing _g(String member, int day, int pos, String body) {
  final id = moodEntryId(member, _d(day));
  return LocalGoodThing(id: '$id:$pos', entryId: id, position: pos, body: body);
}

MoodInsights _build(
  List<LocalMoodEntry> entries, {
  List<LocalGoodThing> goods = const [],
  String? partnerId = _ancy,
  MoodHabitsKept? habitsKept,
}) => buildMoodInsights(
  entries: entries,
  goodThings: goods,
  viewerId: _you,
  partnerId: partnerId,
  partnerName: 'Ancy',
  today: _now,
  habitsKept: habitsKept,
);

class _FixedHomeId extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _FixedAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() =>
      const AsyncData<CoveUser?>(CoveUser(id: _you, email: 'you@example.com'));
}

Future<AppDatabase> _db(
  List<LocalMoodEntry> entries, [
  List<LocalGoodThing> goods = const [],
]) async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.batch((b) {
    b.insertAll(db.localMoodEntries, entries);
    b.insertAll(db.localGoodThings, goods);
  });
  return db;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _pump(
  WidgetTester tester,
  AppDatabase db, {
  Widget page = const V3MoodInsightsPage(hasBottomNav: false),
  Size size = const Size(393, 1600),
  double textScale = 1,
  DateTime? now,
  bool partner = true,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        activeHomeIdProvider.overrideWith(_FixedHomeId.new),
        authProvider.overrideWith(_FixedAuth.new),
        v3HomeHeaderProvider.overrideWithValue(
          V3HomeHeaderData(
            viewer: const V3AvatarPerson(name: 'Saba'),
            partner: partner ? const V3AvatarPerson(name: 'Ancy') : null,
            currentUserId: _you,
            partnerUserId: partner ? _ancy : null,
          ),
        ),
        homeClockNowProvider.overrideWithValue(now ?? _now),
      ],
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

void _testPage(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

String _text(WidgetTester tester, Key key) {
  final w = tester.widget(find.byKey(key));
  if (w is Text) return w.data ?? w.textSpan!.toPlainText();
  return tester
      .widgetList<RichText>(
        find.descendant(of: find.byKey(key), matching: find.byType(RichText)),
      )
      .map((r) => r.text.toPlainText())
      .join();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
  });

  group('maths (V3.8f)', () {
    test('the frame week: counts, mostly, felt most, stands out', () {
      final f = V3MoreFixture.moodInsights();
      final m = _build(f.moodEntries, goods: f.goodThings);
      // Yours 7; Ancy's 6 shared (Fri 16 is private and does not count).
      expect(m.checkIns, 13);
      expect(m.goodOrGreat, 9);
      expect(m.mostly, [4]);
      expect(moodMostlyWords(m.mostly), 'Good');
      expect(m.feltMost, const [
        MoodFelt('Calm', 6),
        MoodFelt('Grateful', 4),
        MoodFelt('Tired', 3),
        MoodFelt('Motivated', 2),
      ]);
      expect(
        m.standsOut,
        const MoodStandsOut('Saturday was your best day.', 'Both Great.'),
      );
      expect(m.allMineShared, isFalse);
    });

    test('a tie is shown with "and", never settled silently', () {
      final m = _build([
        _e(_you, 19, 3),
        _e(_you, 20, 4),
        _e(_ancy, 20, 3),
        _e(_ancy, 21, 4),
      ]);
      expect(m.mostly, [3, 4]);
      expect(moodMostlyWords(m.mostly), 'Okay and good');
      expect(
        moodMostlyWords(moodMostlyLevels([1, 3, 5])),
        'Low, okay and great',
      );
    });

    test('under 3 check-ins there is no mostly', () {
      final m = _build([_e(_you, 20, 5), _e(_you, 21, 5)]);
      expect(m.checkIns, 2);
      expect(m.enough, isFalse);
      expect(m.mostly, isEmpty);
    });

    test(
      'nothing shared by Ancy: her row is empty and nothing of hers counts',
      () {
        final m = _build(
          [
            for (var d = 15; d <= 21; d++) ...[
              _e(_you, d, 4, feelings: ['Calm']),
              _e(_ancy, d, 1, feelings: ['Stressed'], shared: false),
            ],
          ],
          goods: [
            _g(_ancy, 20, 1, 'Her private thing'),
            _g(_you, 19, 1, 'Mine'),
          ],
        );
        expect(m.week.partner.every((d) => d.level == null), isTrue);
        expect(m.checkIns, 7);
        expect(m.mostly, [4]);
        expect(m.feltMost, const [MoodFelt('Calm', 7)]);
        expect([for (final g in m.goodThings) g.body], ['Mine']);
      },
    );

    test('an entry with no face never counts', () {
      final m = _build([
        _e(_you, 21, kMoodNoLevel, feelings: ['Calm']),
      ]);
      expect(m.checkIns, 0);
      expect(m.feltMost, isEmpty);
      expect(m.week.you.last.level, isNull);
    });

    test('stands out says nothing when nothing is true', () {
      // Two days tie for best.
      expect(_build([_e(_you, 19, 5), _e(_you, 20, 5)]).standsOut, isNull);
      // Only one day has a check-in.
      expect(_build([_e(_you, 20, 5)]).standsOut, isNull);
      // The best day is below Good.
      expect(_build([_e(_you, 19, 3), _e(_you, 20, 2)]).standsOut, isNull);
      // Nothing at all.
      expect(_build(const []).standsOut, isNull);
    });

    test('stands out names only what the records say', () {
      final entries = [_e(_you, 17, 5), _e(_ancy, 17, 4), _e(_you, 18, 3)];
      expect(
        _build(entries).standsOut,
        const MoodStandsOut(
          'Saturday was your best day.',
          'You Great, Ancy Good.',
        ),
      );
      // Every habit kept only when both kept every due habit that day.
      expect(
        _build(entries, habitsKept: (_, _) => true).standsOut!.detail,
        'You Great, Ancy Good. Every habit kept.',
      );
      expect(
        _build(entries, habitsKept: (m, _) => m == _you).standsOut!.detail,
        'You Great, Ancy Good.',
      );
      // Nobody else in the home: no "You".
      expect(
        _build([
          _e(_you, 17, 5),
          _e(_you, 18, 3),
        ], partnerId: null).standsOut!.detail,
        'Great.',
      );
      // No habits due is never "every habit kept".
      final kept = moodHabitsKeptFrom(
        habits: const [],
        checkins: const [],
        today: _now,
      );
      expect(kept(_you, DateTime(2026, 10, 17)), isFalse);
    });

    test(
      'three good things: the newest of each of you, shown oldest first',
      () {
        final m = _build(
          [
            for (var d = 15; d <= 21; d++) ...[_e(_you, d, 4), _e(_ancy, d, 4)],
          ],
          goods: [
            _g(_you, 21, 1, 'You today 1'),
            _g(_you, 21, 2, 'You today 2'),
            _g(_you, 20, 1, 'You yesterday'),
            _g(_ancy, 16, 1, 'Ancy Fri'),
          ],
        );
        expect(
          [for (final g in m.goodThings) g.body],
          ['Ancy Fri', 'You today 2', 'You today 1'],
        );
        expect(m.goodThings.first.mine, isFalse);
        expect(m.goodThings.first.day, DateTime(2026, 10, 16));
      },
    );

    test('a week with no good things has none', () {
      expect(_build([_e(_you, 21, 4)]).goodThings, isEmpty);
    });

    test('older than 7 days does not count', () {
      final m = _build([_e(_you, 14, 5), _e(_you, 15, 4)]);
      expect(m.checkIns, 1);
    });

    test('labels', () {
      expect(moodCheckInsLabel(1), '1 CHECK-IN');
      expect(moodCheckInsLabel(14), '14 CHECK-INS');
      expect(moodTimesLabel(1), '1 time');
      expect(moodTimesLabel(6), '6 times');
    });
  });

  group('page (V3.8f)', () {
    _testPage('the frame week', (tester) async {
      final f = V3MoreFixture.moodInsights();
      final db = await _db(f.moodEntries, f.goodThings);
      await _pump(tester, db);
      // V3.19f: the insights are the Mood page.
      expect(find.text('Mood'), findsOneWidget);
      expect(find.text('Wed 21 Oct · this week', findRichText: true), findsOneWidget);
      expect(find.text('THIS WEEK, MOSTLY'), findsOneWidget);
      expect(find.bySemanticsLabel('Mostly Good'), findsOneWidget);
      expect(_text(tester, V3MoodInsightsPage.checkInsKey), '13 CHECK-INS');
      expect(
        _text(tester, V3MoodInsightsPage.goodOrGreatKey),
        'Good or Great on 9 of them.',
      );
      expect(find.text('Day by day'), findsOneWidget);
      // The legend names every colour.
      for (final n in kMoodLevelNames) {
        expect(
          find.descendant(
            of: find.byKey(V3MoodInsightsPage.legendKey),
            matching: find.text(n),
          ),
          findsOneWidget,
        );
      }
      // Ancy's private Friday is an empty ring, read as not shared.
      expect(find.bySemanticsLabel('Ancy, Fri: not shared'), findsOneWidget);
      expect(find.bySemanticsLabel('Calm, 6 times'), findsOneWidget);
      expect(find.text('Saturday was your best day.'), findsOneWidget);
      expect(find.text('Both Great.'), findsOneWidget);
      expect(find.text('Lyla finally sat on command'), findsOneWidget);
      expect(find.text('Pancakes on the balcony'), findsOneWidget);
      expect(find.text('From your week'), findsOneWidget);
      // Some of your days are private, so not "you two".
      expect(find.text('Only you see this.'), findsOneWidget);
      await db.close();
    });

    _testPage('a tie shows both, with both faces', (tester) async {
      final db = await _db([
        _e(_you, 19, 3),
        _e(_you, 20, 4),
        _e(_ancy, 20, 3),
        _e(_ancy, 21, 4),
      ]);
      await _pump(tester, db);
      expect(find.bySemanticsLabel('Mostly Okay and good'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(V3MoodInsightsPage.mostlyKey),
          matching: find.byType(CustomPaint),
        ),
        findsNWidgets(2),
      );
      await db.close();
    });

    _testPage('fewer than 3 check-ins says Not enough yet', (tester) async {
      final db = await _db([_e(_you, 20, 5), _e(_you, 21, 5)]);
      await _pump(tester, db);
      // V3.19f (Figma 692:46342): the card, and no figure invented.
      expect(find.text('NOT ENOUGH YET'), findsOneWidget);
      expect(
        find.text('One more check-in and Cove shows how your week feels.'),
        findsOneWidget,
      );
      expect(find.byKey(V3MoodInsightsPage.goodOrGreatKey), findsNothing);
      expect(find.byKey(V3MoodInsightsPage.checkInsKey), findsNothing);
      expect(find.byKey(V3MoodInsightsPage.mostlyKey), findsNothing);
      await db.close();
    });

    _testPage('nothing shared by Ancy and no good things', (tester) async {
      final db = await _db([
        for (var d = 17; d <= 21; d++) ...[
          _e(_you, d, 4, shared: true),
          _e(_ancy, d, 2, shared: false),
        ],
      ]);
      await _pump(tester, db);
      expect(
        find.bySemanticsLabel(RegExp(r'^Ancy, .*: not shared$')),
        findsNWidgets(7),
      );
      expect(find.text('Three good things'), findsNothing);
      // Every day equal: no best day, so no card.
      expect(find.byKey(V3MoodInsightsPage.standsOutKey), findsNothing);
      // Everything of yours here is shared.
      expect(find.text('Only you two see this.'), findsOneWidget);
      await db.close();
    });

    _testPage('with no partner the page is yours alone', (tester) async {
      final db = await _db([_e(_you, 20, 4), _e(_you, 21, 4), _e(_you, 19, 5)]);
      await _pump(tester, db, partner: false);
      expect(find.text('Wed 21 Oct · this week', findRichText: true), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Ancy')), findsNothing);
      expect(find.text('Only you see this.'), findsOneWidget);
      await db.close();
    });

    _testPage('the Mood page says a tie with "and" too', (tester) async {
      final db = await _db([
        _e(_you, 18, 3),
        _e(_you, 19, 3),
        _e(_you, 20, 4),
        _e(_you, 21, 4),
      ]);
      await _pump(tester, db, page: const V3MoodPage(hasBottomNav: false));
      expect(find.bySemanticsLabel('Mostly Okay and good'), findsOneWidget);
      await db.close();
    });

    for (final size in const [Size(393, 852), Size(320, 700)]) {
      _testPage('200% text at ${size.width.toInt()} wide fits', (tester) async {
        final f = V3MoreFixture.moodInsights();
        final db = await _db(f.moodEntries, f.goodThings);
        await _pump(tester, db, size: size, textScale: 2);
        expect(tester.takeException(), isNull);
        await db.close();
      });
    }
  });
}
