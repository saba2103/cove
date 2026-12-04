import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/charts/v3_free_strip.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/time/v3_time_page.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'time_page_harness.dart';

V3TimePageData _page(V3TimeSources sources, {DateTime? now}) => computeTimePage(
  sources: sources,
  people: kTimePagePeople,
  now: now ?? kTimePageNow,
);

LocalCalendarEvent _plan(String id, String title, DateTime s, DateTime e) =>
    LocalCalendarEvent(
      id: id,
      homeId: V3TimeFixture.homeId,
      title: title,
      startTime: s,
      endTime: e,
      isAllDay: false,
      createdAt: DateTime(2026, 10, 1),
      createdBy: V3TimeFixture.youId,
      owner: 'both',
    );

Future<void> _pump(
  WidgetTester tester, {
  List<Override> overrides = const [],
  Widget page = const V3TimePage(),
  double textScale = 1.0,
  Size size = const Size(393, 1200),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(body: page),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  group('free-together sentence', () {
    test('0 to 4 windows', () {
      expect(freeTogetherSentence(const []), isNull);
      expect(freeTogetherSentence(const ['7:30']), 'Free together at 7:30.');
      expect(
        freeTogetherSentence(const ['7:30', '8:45']),
        'Free together at 7:30 and 8:45.',
      );
      expect(
        freeTogetherSentence(const ['7:30', '8:45', '9:30']),
        'Free together at 7:30, 8:45 and 9:30.',
      );
      expect(
        freeTogetherSentence(const ['6:00', '7:30', '8:45', '9:30']),
        'Free together at 6:00, 7:30, 8:45 and 9:30.',
      );
    });

    test('windows come from the shared rule (V3.7b)', () {
      final d = _page(V3TimeFixture.today().toSources());
      expect(freeTogetherTimes(d.free), ['8:00', '9:30']);
    });
  });

  group('page data from the fixture', () {
    test('next up, strip, routines and rows', () {
      final d = _page(V3TimeFixture.today().toSources());
      expect(d.isDayOne, isFalse);
      expect(d.nextUp!.title, 'Call with Amma');
      expect(d.nextUp!.clock, '7:00');
      expect(d.nextUp!.period, 'PM');
      expect(d.nextUp!.whenLabel, 'In 30 min');
      expect(d.nextUp!.owner, V3TimeOwner.both);
      expect(d.slots, hasLength(69));
      expect(d.nowIndex, 50);
      expect(d.slots[52], V3TimeSlotKind.plan); // 7 PM
      expect(d.slots[48], V3TimeSlotKind.quiet); // 6:00 PM
      expect(d.slots[51], V3TimeSlotKind.routine); // pets' dinner 6:45
      expect(d.slots[56], V3TimeSlotKind.freeTogether); // 8 PM
      expect(d.routinesLeft.map((r) => r.title), [
        'Water the plants',
        "Lyla and Cabo's dinner",
        'Evening walk, Lyla and Cabo',
        'Lights out',
      ]);
      // "Just tonight": the walk is Ancy's today.
      expect(d.routinesLeft[2].owner, V3TimeOwner.partner);
      expect(d.routinesDoneToday, 2);
      expect(d.plansToday, 3);
      expect(d.bigDayTitle, "Riya's birthday");
      expect(d.jobsAtHome, 11);
      expect(d.habitsLeftToday, 2);
    });

    test('nothing left today: the next plan on a later day, with its day', () {
      final d = _page(
        V3TimeFixture.today().toSources(),
        now: DateTime(2026, 10, 21, 22, 0),
      );
      expect(d.nextUp!.isToday, isFalse);
      expect(d.nextUp!.whenLabel, 'Thu 22');
      expect(d.nextUp!.title, 'Tuesday and Thursday class');
    });

    test('no plans at all: no next up', () {
      final d = _page(timeSourcesWith(plans: const []));
      expect(d.nextUp, isNull);
      expect(d.isDayOne, isFalse);
    });

    test('day one', () {
      final d = _page(V3TimeFixture.dayOne().toSources());
      expect(d.isDayOne, isTrue);
    });

    test('no free window today', () {
      final d = _page(
        timeSourcesWith(
          plans: [
            _plan(
              'busy',
              'Long evening',
              DateTime(2026, 10, 21, 18, 30),
              DateTime(2026, 10, 21, 23),
            ),
          ],
        ),
      );
      expect(d.free.windows, isEmpty);
    });
  });

  group('page', () {
    testWidgets('each section from the fixture, in reading order', (
      tester,
    ) async {
      await _pump(tester, overrides: timePageOverrides());
      expect(find.text('Time'), findsOneWidget);
      expect(find.text('Wed 21 Oct'), findsOneWidget);
      expect(find.text('NEXT UP'), findsOneWidget);
      expect(find.text('IN 30 MIN'), findsOneWidget);
      expect(find.text('7:00'), findsOneWidget);
      expect(find.text('Call with Amma'), findsOneWidget);
      expect(find.text('Both of you · 1h'), findsOneWidget);
      expect(find.text('Free together at 8:00 and 9:30.'), findsOneWidget);
      expect(find.text('4 left'), findsOneWidget);
      expect(find.text('6:35 PM · Ancy’s'), findsOneWidget);
      expect(find.text('10:30 PM · Together'), findsOneWidget);
      expect(find.text('7:30 AM · Yours'), findsOneWidget);
      expect(find.text('2 done earlier · see all routines'), findsOneWidget);
      expect(find.text('3 plans today · Riya\'s birthday Fri'), findsOneWidget);
      expect(find.text('11 jobs at home · one owner each'), findsOneWidget);
      expect(find.text('2 left today'), findsOneWidget);

      // The strip reads as one sentence.
      final strip = tester.getSemantics(find.byKey(V3TimePage.stripKey));
      expect(
        strip.label,
        'Today from 6 AM to 11 PM: plans, routines and free time together, '
        'now 6:30 PM.',
      );

      // Reading order: next up, today, routines, the three rows.
      double y(Key k) => tester.getTopLeft(find.byKey(k)).dy;
      expect(y(V3TimePage.nextUpKey), lessThan(y(V3TimePage.todayKey)));
      expect(y(V3TimePage.todayKey), lessThan(y(V3TimePage.routinesKey)));
      expect(y(V3TimePage.routinesKey), lessThan(y(V3TimePage.calendarRowKey)));
    });

    testWidgets('the three rows open their pages', (tester) async {
      final opened = <String>[];
      await _pump(
        tester,
        size: const Size(393, 1800),
        overrides: timePageOverrides(),
        page: V3TimePage(
          onOpenCalendar: () => opened.add('calendar'),
          onOpenRoutines: () => opened.add('routines'),
          onOpenHabits: () => opened.add('habits'),
          onOpenProfile: () => opened.add('profile'),
        ),
      );
      await tester.tap(find.byKey(V3TimePage.profileButtonKey));
      await tester.tap(find.byKey(V3TimePage.seeAllRoutinesKey));
      await tester.tap(find.byKey(V3TimePage.calendarRowKey));
      await tester.tap(find.byKey(V3TimePage.routinesRowKey));
      await tester.tap(find.byKey(V3TimePage.habitsRowKey));
      expect(opened, ['profile', 'routines', 'calendar', 'routines', 'habits']);
    });

    testWidgets('the tick writes a routine tick and Undo clears it', (
      tester,
    ) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final writer = V3RoutineTickWriter(
        db: db,
        resolveHomeId: () => V3TimeFixture.homeId,
      );
      await _pump(tester, overrides: timePageOverrides(writer: writer));

      const id = 're_pets_dinner';
      await tester.runAsync(() async {
        await tester.tap(find.byKey(V3TimePage.routineTickKey(id)));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(find.byKey(V3TimePage.routineRowKey(id)), findsNothing);
      expect(find.text('3 left'), findsOneWidget);
      expect(find.text("Lyla and Cabo's dinner, done"), findsOneWidget);
      final ticks = await tester.runAsync(
        () => db.select(db.localRoutineTicks).get(),
      );
      expect(ticks, hasLength(1));
      expect(ticks!.single.routineEventId, id);
      expect(ticks.single.date, '2026-10-21');
      // Ancy's job, ticked by you: attributed to you.
      expect(ticks.single.memberId, V3TimeFixture.youId);

      await tester.runAsync(() async {
        await tester.tap(find.text('Undo'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(find.byKey(V3TimePage.routineRowKey(id)), findsOneWidget);
      final after = await tester.runAsync(
        () => db.select(db.localRoutineTicks).get(),
      );
      expect(after, isEmpty);
    });

    testWidgets('the tick keeps its Undo for 5 seconds', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final writer = V3RoutineTickWriter(
        db: db,
        resolveHomeId: () => V3TimeFixture.homeId,
      );
      await _pump(tester, overrides: timePageOverrides(writer: writer));
      await tester.tap(find.byKey(V3TimePage.routineTickKey('re_walk')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      // Past the usual 3.2 s, the Undo is still there.
      await tester.pump(const Duration(milliseconds: 4500));
      expect(find.text('Undo'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('empty next up: one calm line and Add a plan', (tester) async {
      var added = 0;
      await _pump(
        tester,
        overrides: timePageOverrides(
          sources: AsyncValue.data(timeSourcesWith(plans: const [])),
        ),
        page: V3TimePage(onAddPlan: () => added++),
      );
      expect(find.byKey(V3TimePage.nextUpEmptyKey), findsOneWidget);
      expect(find.text('Nothing planned yet.'), findsOneWidget);
      await tester.tap(find.byKey(V3TimePage.addPlanButtonKey));
      expect(added, 1);
      expect(find.text('0 plans today'), findsOneWidget);
    });

    testWidgets('one routine left, no free time', (tester) async {
      final s = V3TimeFixture.today().toSources();
      final one = s.routineEvents
          .where((e) => e.id == 're_lights_out')
          .toList();
      await _pump(
        tester,
        overrides: timePageOverrides(
          sources: AsyncValue.data(
            V3TimeSources(
              plans: [
                _plan(
                  'busy',
                  'A long evening out with friends from college and their families',
                  DateTime(2026, 10, 21, 18, 40),
                  DateTime(2026, 10, 21, 23),
                ),
              ],
              routines: s.routines,
              routineEvents: one,
            ),
          ),
        ),
      );
      expect(find.text('1 left'), findsOneWidget);
      expect(find.text('See all routines'), findsOneWidget);
      expect(find.text('No free time together today.'), findsOneWidget);
      expect(find.text('1 job at home · one owner each'), findsOneWidget);
      expect(find.text('Start your first habit'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('day one (486:35924): picture, headline, three numbered rows', (
      tester,
    ) async {
      await _pump(
        tester,
        overrides: timePageOverrides(
          sources: AsyncValue.data(V3TimeFixture.dayOne().toSources()),
        ),
      );
      expect(find.byKey(V3TimePage.dayOneKey), findsOneWidget);
      expect(find.text('Your time, together'), findsOneWidget);
      expect(
        find.text('Plans, routines and habits in one place, for both of you.'),
        findsOneWidget,
      );
      expect(find.text('START HERE'), findsOneWidget);
      expect(find.text('Add a plan'), findsOneWidget);
      expect(find.text('Set up routines'), findsOneWidget);
      expect(find.text('Start a habit'), findsOneWidget);
      expect(find.text('NEXT UP'), findsNothing);
    });

    testWidgets('loading and error', (tester) async {
      await _pump(
        tester,
        overrides: timePageOverrides(sources: const AsyncValue.loading()),
      );
      expect(find.byKey(V3TimePage.loadingKey), findsOneWidget);
      expect(find.text('Time'), findsOneWidget);

      await _pump(
        tester,
        overrides: timePageOverrides(
          sources: AsyncValue.error(StateError('x'), StackTrace.empty),
        ),
      );
      expect(find.byKey(V3TimePage.errorKey), findsOneWidget);
    });

    testWidgets('a long plan name wraps', (tester) async {
      const long = 'Call with Amma and the whole family about the trip home';
      final f = V3TimeFixture.today();
      await _pump(
        tester,
        size: const Size(320, 1400),
        overrides: timePageOverrides(
          sources: AsyncValue.data(
            timeSourcesWith(
              plans: [
                for (final p in f.plans)
                  p.id == 'plan_call_amma' ? p.copyWith(title: long) : p,
              ],
            ),
          ),
        ),
      );
      final text = find.text(long);
      expect(text, findsOneWidget);
      expect(tester.getSize(text).height, greaterThan(40));
      expect(tester.takeException(), isNull);
    });

    for (final width in [320.0, 411.0, 840.0]) {
      testWidgets('text at 200% at ${width.toInt()} has no overflow', (
        tester,
      ) async {
        await _pump(
          tester,
          size: Size(width, 3000),
          textScale: 2.0,
          overrides: timePageOverrides(),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Call with Amma'), findsOneWidget);
        expect(find.byKey(V3TimePage.habitsRowKey), findsOneWidget);
      });
    }
  });
}
