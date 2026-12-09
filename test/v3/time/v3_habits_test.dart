import 'package:clock/clock.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/pickers/v3_choice_pickers.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/habit_maths.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart' show V3HabitMark;
import 'package:cove/v3/time/calendar/calendar_timeline.dart';
import 'package:cove/v3/time/habits/habit_marks.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/habits/habits_data.dart';
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import 'package:cove/v3/time/habits/v3_habit_sheets.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'dart:ui' show PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../item_sheet_harness.dart';
import 'habits_harness.dart';
import 'time_page_harness.dart';

final DateTime _today = HabitsFixture.today;

Finder _text(String s) => find.textContaining(s, findRichText: true);

HabitsPageData _page({
  V3TimeSources? sources,
  String member = kYou,
  DateTime? today,
}) => computeHabitsPage(
  sources: sources ?? HabitsFixture.sources(),
  people: kTimePagePeople,
  member: member,
  today: today ?? _today,
);

HabitDetailData _detail(String id, {V3TimeSources? sources, String? member}) =>
    computeHabitDetail(
      sources: sources ?? HabitsFixture.sources(),
      people: kTimePagePeople,
      habitId: id,
      member: member ?? kYou,
      today: _today,
    )!;

Future<void> _pump(
  WidgetTester tester, {
  Widget? home,
  V3TimeSources? sources,
  FakeHabitWriter? writer,
  double textScale = 1,
  double width = 411,
  double height = 2400,
}) async {
  tester.view
    ..physicalSize = Size(width, height) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(kTimePageNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: habitsOverrides(sources: sources, writer: writer),
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: home ?? const V3HabitsPage(hasBottomNav: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

/// Two day habits, for the grid levels.
V3TimeSources _twoDayHabits(Map<String, List<int>> keptOn) => V3TimeSources(
  habits: [
    habitRow('a', 'A', startedOn: '2026-10-01', whenKind: 'morning'),
    habitRow('b', 'B', startedOn: '2026-10-01', whenKind: 'night'),
    habitRow('c', 'C', startedOn: '2026-10-01', whenKind: 'anytime'),
  ],
  checkins: [
    for (final e in keptOn.entries)
      for (final d in e.value) checkin(e.key, DateTime.utc(2026, 10, d), kYou),
  ],
);

void main() {
  _v317fTests();
  group('the page for each person', () {
    test('you: count, streak, groups, rows and lines', () {
      final p = _page();
      expect(p.habitCount, 4);
      expect(p.streak.current, 22);
      expect(p.streak.since, DateTime.utc(2026, 9, 29));
      expect(p.streak.isBest, isFalse);
      expect(
        [for (final g in p.groups) g.$1],
        [HabitWhen.morning, HabitWhen.evening, HabitWhen.night],
      );
      final walk = p.groups.first.$2.single;
      expect(walk.line, 'Every day · with Ancy');
      expect(walk.circle, HabitCircle.kept);
      expect(walk.streak, 23);
      expect(walk.streakUnit, 'day streak');
      final gym = p.groups[1].$2.firstWhere((r) => r.id == 'h_gym');
      expect(gym.line, '3 a week');
      expect(gym.circle, HabitCircle.ring);
      expect((gym.done, gym.target), (2, 3));
      expect(gym.streak, 6);
      expect(gym.streakUnit, 'week streak');
      expect(
        habitsLeftLine(p.left, anyDue: true),
        '1 left: Read before bed at 10 PM keeps it going.',
      );
      expect(
        restDaysLine(p.restDaysLeft, 10),
        '2 rest days left in October. The streak stays.',
      );
      // Ancy's own habit is not yours.
      expect(p.groups.expand((g) => g.$2).any((r) => r.id == 'h_yoga'), false);
    });

    test("Ancy: her habits, her ticks, 'with you'", () {
      final p = _page(member: kAncy);
      final rows = {for (final r in p.groups.expand((g) => g.$2)) r.id: r};
      expect(rows.keys, containsAll(['h_walk', 'h_cook', 'h_read', 'h_yoga']));
      expect(rows.containsKey('h_gym'), isFalse);
      expect(rows['h_walk']!.line, 'Every day · with you');
      expect(rows['h_walk']!.streak, 6);
      expect(rows['h_yoga']!.circle, HabitCircle.kept);
      expect(p.groups.last.$1, HabitWhen.anytime);
    });

    testWidgets('the page for you (486:32157)', (tester) async {
      await _pump(tester);
      expect(find.text('Habits'), findsOneWidget);
      expect(_text('4 habits'), findsOneWidget);
      expect(find.text('YOUR STREAK'), findsOneWidget);
      expect(find.text('YOUR BEST YET'), findsNothing);
      expect(find.text('22'), findsWidgets);
      expect(find.text('days in a row'), findsOneWidget);
      expect(find.text('every habit kept'), findsOneWidget);
      expect(find.text('October'), findsOneWidget);
      expect(find.text('None'), findsOneWidget);
      expect(find.text('All done'), findsOneWidget);
      expect(_text('keeps it going.'), findsOneWidget);
      expect(find.text('One miss is fine'), findsOneWidget);
      expect(
        _text('rest days left in October. The streak stays.'),
        findsOneWidget,
      );
      expect(find.text('Today'), findsOneWidget);
      expect(_text('Wed 21 Oct'), findsOneWidget);
      for (final g in ['MORNING', 'EVENING', 'NIGHT']) {
        expect(find.text(g), findsOneWidget);
      }
      expect(find.text('ANYTIME'), findsNothing);
      expect(find.text('Morning walk'), findsOneWidget);
      expect(find.text('day streak'), findsNWidgets(2));
      expect(find.text('week streak'), findsNWidgets(2));
    });

    testWidgets('switching to Ancy shows her habits and ticks', (tester) async {
      final writer = FakeHabitWriter();
      await _pump(tester, writer: writer);
      await tester.tap(find.byKey(V3HabitsPage.personKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ViewKeys.row(V3View.partner)));
      await tester.pumpAndSettle();
      expect(find.text("ANCY'S STREAK"), findsOneWidget);
      expect(find.text('Yoga'), findsOneWidget);
      expect(find.text('Gym'), findsNothing);
      expect(find.text('ANYTIME'), findsOneWidget);
      // Her circles are hers to tap: nothing is written from your phone.
      await tester.tap(find.byKey(V3HabitsPage.circleKey('h_read')));
      await tester.pumpAndSettle();
      expect(writer.keeps, isEmpty);
    });

    testWidgets('the menu offers Together, Saba and Ancy (V3.15b)', (
      tester,
    ) async {
      await _pump(tester);
      await tester.tap(find.byKey(V3HabitsPage.personKey));
      await tester.pumpAndSettle();
      for (final v in V3View.values) {
        expect(find.byKey(V3ViewKeys.row(v)), findsOneWidget);
      }
      expect(find.text('Together'), findsOneWidget);
      expect(find.text('SHOW'), findsNothing);
    });
  });

  group('the month grid', () {
    test('levels: all, most, some, none, nothing due, ahead', () {
      // 1 Oct all three. 2 and 3 Oct: a miss each, so the month's two
      // rest days go there. 4 Oct two of three, 5 Oct one of three, then
      // nothing.
      final s = _twoDayHabits({
        'a': [1, 2, 3, 4, 5],
        'b': [1, 2, 3, 4],
        'c': [1],
      });
      final g = _page(sources: s).month.levels;
      expect(g[0], HabitDayLevel.all);
      expect(g[1], HabitDayLevel.rest);
      expect(g[2], HabitDayLevel.rest);
      expect(g[3], HabitDayLevel.most);
      expect(g[4], HabitDayLevel.some);
      expect(g[8], HabitDayLevel.none);
      expect(g[20], HabitDayLevel.none); // today, nothing kept yet
      expect(g[21], HabitDayLevel.future);
      final sept = computeHabitsPage(
        sources: s,
        people: kTimePagePeople,
        member: kYou,
        today: _today,
        year: 2026,
        month: 9,
      ).month;
      expect(sept.levels.every((l) => l == HabitDayLevel.noHabits), isTrue);
      expect(sept.canGoBack, isFalse);
      expect(sept.canGoForward, isTrue);
    });

    test('the fixture month reads 20 of 21 days all kept', () {
      final m = _page().month;
      expect(m.allKept, 20);
      expect(m.counted, 21);
      expect(m.todayIndex, 20);
      expect(m.leadingBlanks, 3); // 1 Oct 2026 is a Thursday
    });

    testWidgets('tiles: today burnt outline, rest day with its mark', (
      tester,
    ) async {
      await _pump(
        tester,
        sources: _twoDayHabits({
          'a': [1, 2],
          'b': [1, 2],
          'c': [1, 2],
        }),
      );
      final handle = tester.ensureSemantics();
      // The grid says it in words, rest days included.
      expect(
        tester.getSemantics(find.byKey(V3HabitMonthGrid.gridKey)).label,
        'October. 2 of 21 days all done, 2 rest days.',
      );
      handle.dispose();
      ShapeDecoration deco(int day) =>
          tester
                  .widget<Container>(find.byKey(V3HabitMonthGrid.tileKey(day)))
                  .decoration!
              as ShapeDecoration;
      // A rest day (entry 73): no outline, its share's tint (none done is
      // plain white), and the rest mark so it is not colour alone.
      final rest = deco(3);
      expect((rest.shape as OutlinedBorder).side, BorderSide.none);
      expect(rest.color, habitShareFill(0));
      expect(
        find.descendant(
          of: find.byKey(V3HabitMonthGrid.tileKey(3)),
          matching: find.byType(V3Icon),
        ),
        findsOneWidget,
      );
      // Today: the burnt outline.
      expect((deco(21).shape as OutlinedBorder).side.color, V3Colors.burnt);
    });

    testWidgets('arrows move the month, and stop at this month', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.text('October'), findsOneWidget);
      await tester.tap(find.byKey(V3HabitMonthGrid.nextKey));
      await tester.pumpAndSettle();
      expect(find.text('October'), findsOneWidget);
      await tester.tap(find.byKey(V3HabitMonthGrid.prevKey));
      await tester.pumpAndSettle();
      expect(find.text('September'), findsOneWidget);
    });
  });

  group('one habit', () {
    test('Morning walk, from the fixture', () {
      final d = _detail('h_walk');
      expect(d.streak.current, 23);
      expect(d.streak.since, DateTime.utc(2026, 9, 29));
      expect(d.keptThisMonth, const KeptCount(21, 21));
      expect(d.keptTogether, const KeptCount(18, 21));
      expect(d.sticks!.kept, 59);
      expect(d.sticks!.toGo, 7);
      expect(d.weekReadout, '3 of 3 so far');
      expect(d.dayStrip.length, 30);
      // The used rest day is the one burnt tick.
      expect(d.dayStrip.where((t) => t == HabitTick.rest).length, 1);
      expect(d.dayStrip[3], HabitTick.rest); // 25 Sep
      expect(
        [d.howOften, d.when, d.remind, d.withWho, d.started],
        ['Every day', 'Morning, 7:00 AM', 'At 7:00 AM', 'Ancy', 'Tue 18 Aug'],
      );
    });

    test('Gym, from the fixture', () {
      final d = _detail('h_gym');
      expect(d.streak.current, 6);
      expect(d.streak.best, 9);
      expect(d.streak.since, DateTime.utc(2026, 9, 7));
      expect(d.sticks, isNull);
      expect(d.keptTogether, isNull);
      expect(d.weekReadout, '1 more by Sun');
      expect(d.sessionsLast10Weeks, 27);
      expect(d.everyWeekOnPlan, isTrue);
      expect(
        [for (final b in d.weekBars) b.kind],
        [
          HabitWeekBar.met,
          HabitWeekBar.met,
          HabitWeekBar.missed,
          ...List.filled(6, HabitWeekBar.met),
          HabitWeekBar.current,
        ],
      );
      expect(d.barsFrom, DateTime.utc(2026, 8, 17));
      expect(
        [d.howOften, d.when, d.remind, d.withWho, d.started],
        ['3 a week', 'Evening, any time', 'Off', 'Just you', 'Mon 1 Jun'],
      );
    });

    testWidgets('Morning walk page (486:32418)', (tester) async {
      await _pump(tester, home: habitSheetHost('h_walk'));
      for (final t in [
        'Morning walk',
        'DAY STREAK',
        '23',
        'days in a row',
        'KEPT IN OCTOBER',
        '21 of 21',
        'so far',
        'WITH ANCY',
        '18 of 21',
        'days together',
        'Till it sticks',
        '7 days to go',
        'This week',
        '3 of 3 so far',
        'Details',
        'How often',
        'Every day',
        'When',
        'Remind me',
        'With',
        'Started',
        'Pause for a few days',
        'Stop this habit',
      ]) {
        expect(_text(t), findsWidgets, reason: t);
      }
      expect(_text('BEST 36 DAYS'), findsOneWidget);
      expect(_text('Since Tue 29 Sep'), findsOneWidget);
      expect(_text('22 SEP'), findsOneWidget);
      expect(_text('21 OCT'), findsOneWidget);
      expect(
        _text(
          '59 of 66 days kept. Habits take about 66 days to feel automatic. '
          'One miss won’t undo it.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Gym page (486:32590)', (tester) async {
      await _pump(tester, home: habitSheetHost('h_gym'));
      for (final t in [
        'WEEK STREAK',
        'BEST 9 WEEKS',
        '6',
        'weeks in a row',
        'Since Mon 7 Sep',
        '17 AUG',
        'THIS WEEK',
        'IN OCTOBER',
        'on plan every week',
        'LAST 10 WEEKS',
        '27',
        'sessions in all',
        '1 more by Sun',
        '3 a week',
        'Evening, any time',
        'Off',
        'Just you',
        'Mon 1 Jun',
      ]) {
        expect(_text(t), findsWidgets, reason: t);
      }
      expect(find.text('Till it sticks'), findsNothing);
      expect(find.text('WITH ANCY'), findsNothing);
    });

    testWidgets("Ancy's habit is read only", (tester) async {
      await _pump(tester, home: habitSheetHost('h_yoga', member: kAncy));
      expect(find.text('Yoga'), findsOneWidget);
      expect(find.byKey(V3HabitView.editKey), findsNothing);
      expect(find.byKey(V3HabitView.pauseKey), findsNothing);
      expect(find.byKey(V3HabitView.stopKey), findsNothing);
    });

    testWidgets('a row opens its habit', (tester) async {
      await _pump(tester);
      await tester.tap(find.text('Gym'));
      await tester.pumpAndSettle();
      expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
      expect(find.text('WEEK STREAK'), findsOneWidget);
    });
  });

  group('keep and undo', () {
    testWidgets('tapping the circle keeps it; a second tap undoes it', (
      tester,
    ) async {
      final writer = FakeHabitWriter();
      await _pump(tester, writer: writer);
      await tester.tap(find.byKey(V3HabitsPage.circleKey('h_read')));
      await tester.pumpAndSettle();
      expect(writer.keeps, ['h_read|2026-10-21|true']);
      // Kept today (the fixture's walk): a tap undoes it.
      await tester.tap(find.byKey(V3HabitsPage.circleKey('h_walk')));
      await tester.pumpAndSettle();
      expect(writer.keeps.last, 'h_walk|2026-10-21|false');
    });

    test('keeping the last one moves the streak and the line', () {
      final s = HabitsFixture.sources(
        checkins: [
          ...HabitsFixture.checkins(),
          checkin('h_read', _today, kYou),
        ],
      );
      final p = _page(sources: s);
      expect(p.streak.current, 23);
      expect(p.left, isEmpty);
      expect(
        habitsLeftLine(p.left, anyDue: true),
        'All done today. The streak goes on.',
      );
      expect(p.month.levels[20], HabitDayLevel.all);
    });
  });

  group('pause and stop', () {
    testWidgets('Pause: a number of days, a toast with Undo', (tester) async {
      final writer = FakeHabitWriter();
      await _pump(tester, writer: writer, home: habitSheetHost('h_walk'));
      await tester.tap(find.byKey(V3HabitView.pauseKey));
      await tester.pumpAndSettle();
      // V3.14i: the Pause picker previews; Done keeps it.
      expect(find.byType(V3PausePicker), findsOneWidget);
      expect(_text('Back on Sat 24 Oct'), findsOneWidget);
      await tester.tap(find.byKey(V3PausePicker.lengthKey(7)));
      await tester.pumpAndSettle();
      expect(_text('Back on Wed 28 Oct'), findsOneWidget);
      expect(writer.pauses, isEmpty, reason: 'nothing kept before Done');
      await tester.tap(find.byKey(V3PausePicker.doneKey));
      await tester.pumpAndSettle();
      expect(writer.pauses.single.until, DateTime.utc(2026, 10, 28));
      expect(_text('Paused till Tue 27 Oct. The streak waits'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(writer.pauses.last.until, isNull);
    });

    test('while paused: greyed, not a miss, and back by itself', () {
      final habits = HabitsFixture.habits()
          .map(
            (h) => h.id == 'h_read'
                ? h.copyWith(pausedUntil: const Value('2026-10-24'))
                : h,
          )
          .toList();
      final s = HabitsFixture.sources(habits: habits);
      final read = _page(
        sources: s,
      ).groups.expand((g) => g.$2).firstWhere((r) => r.id == 'h_read');
      expect(read.paused, isTrue);
      expect(read.pausedUntil, DateTime.utc(2026, 10, 24));
      // Nothing left today: the paused habit is not waiting to be kept.
      expect(_page(sources: s).left, isEmpty);
      // Three days later, with no keeps while paused, it counts again and
      // the paused days were not misses.
      final later = _page(sources: s, today: DateTime.utc(2026, 10, 24));
      final r = later.groups
          .expand((g) => g.$2)
          .firstWhere((x) => x.id == 'h_read');
      expect(r.paused, isFalse);
      expect(r.streak, 17);
    });

    testWidgets('a paused row is greyed and its circle does nothing', (
      tester,
    ) async {
      final writer = FakeHabitWriter();
      final habits = HabitsFixture.habits()
          .map(
            (h) => h.id == 'h_read'
                ? h.copyWith(pausedUntil: const Value('2026-10-24'))
                : h,
          )
          .toList();
      await _pump(
        tester,
        writer: writer,
        sources: HabitsFixture.sources(habits: habits),
      );
      expect(_text('Paused till Fri 23 Oct'), findsOneWidget);
      await tester.tap(find.byKey(V3HabitsPage.circleKey('h_read')));
      await tester.pumpAndSettle();
      expect(writer.keeps, isEmpty);
    });

    test('the Stop habit line names the streak and its unit', () {
      expect(
        V3StopHabitConfirmSheet.lineFor(23),
        'The 23-day streak ends. It moves to Stopped habits, and you can '
        'start it again.',
      );
      expect(
        V3StopHabitConfirmSheet.lineFor(4, isWeek: true),
        startsWith('The 4-week streak ends.'),
      );
      expect(
        V3StopHabitConfirmSheet.lineFor(0),
        'It moves to Stopped habits, and you can start it again.',
      );
    });

    testWidgets('Stop asks once, writes, and offers Undo', (tester) async {
      final writer = FakeHabitWriter();
      await _pump(tester, writer: writer);
      await tester.tap(find.text('Gym'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3HabitView.stopKey));
      await tester.pumpAndSettle();
      // A centred pop-up now (V3.14a), not a sheet: only the habit's own
      // item sheet is a sheet (V3.14f).
      expect(find.byType(V3ConfirmPopup), findsOneWidget);
      expect(find.byType(V3Sheet), findsOneWidget);
      expect(find.text('STOP THIS HABIT?'), findsOneWidget);
      expect(find.text('Stop habit'), findsOneWidget);
      await tester.tap(find.byKey(V3StopHabitConfirmSheet.keepKey));
      await tester.pumpAndSettle();
      expect(writer.stops, isEmpty);
      await tester.tap(find.byKey(V3HabitView.stopKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3StopHabitConfirmSheet.confirmKey));
      await tester.pumpAndSettle();
      expect(writer.stops.single, (id: 'h_gym', stopped: true));
      expect(find.byKey(V3HabitsPage.pageKey), findsOneWidget);
      expect(find.byKey(V3ItemSheet.sheetKey), findsNothing);
      expect(_text('Gym stopped'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(writer.stops.last, (id: 'h_gym', stopped: false));
    });

    testWidgets('a stopped habit moves to the quiet Stopped list', (
      tester,
    ) async {
      final habits = HabitsFixture.habits()
          .map(
            (h) => h.id == 'h_gym'
                ? h.copyWith(stoppedAt: Value(DateTime.utc(2026, 10, 20, 9)))
                : h,
          )
          .toList();
      final s = HabitsFixture.sources(habits: habits);
      final p = _page(sources: s);
      expect(p.habitCount, 3);
      expect(p.stopped.single.id, 'h_gym');
      await _pump(tester, sources: s);
      expect(find.byKey(V3HabitsPage.stoppedKey), findsOneWidget);
      expect(find.text('Stopped'), findsOneWidget);
      expect(find.byKey(V3HabitsPage.circleKey('h_gym')), findsNothing);
      // Its history stays: the page still opens with its streak.
      await tester.tap(find.text('Gym'));
      await tester.pumpAndSettle();
      expect(find.text('WEEK STREAK'), findsOneWidget);
      expect(find.byKey(V3HabitView.stopKey), findsNothing);
    });
  });

  testWidgets('the End of day row is on and opens Mood (V3.8e)', (
    tester,
  ) async {
    expect(kHabitsShowEndOfDay, isTrue);
    tester.view
      ..physicalSize = const Size(411, 2400) * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await withClock(Clock.fixed(kTimePageNow), () async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...habitsOverrides(),
            v3MoodEntriesProvider.overrideWithValue(
              const AsyncData<List<LocalMoodEntry>>([]),
            ),
            v3MoodGoodThingsProvider.overrideWith(
              (ref, id) => Stream.value(const <LocalGoodThing>[]),
            ),
            v3MoodAttachmentsProvider.overrideWith(
              (ref, id) => Stream.value(const <LocalMoodAttachment>[]),
            ),
            v3MoodPeopleProvider.overrideWithValue(
              const V3MoodPeople(
                viewerId: kYou,
                partnerId: null,
                viewer: V3AvatarPerson(name: 'Saba'),
                partner: null,
              ),
            ),
          ],
          child: const MaterialApp(home: V3HabitsPage(hasBottomNav: false)),
        ),
      );
      await tester.pumpAndSettle();
    });
    expect(find.byKey(V3HabitsPage.endOfDayKey), findsOneWidget);
    expect(find.text('End of day'), findsOneWidget);
    expect(_text('How was today? Three good things'), findsOneWidget);
    expect(
      find.bySemanticsLabel('End of day. How was today? Three good things'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(V3HabitsPage.endOfDayKey));
    await tester.pumpAndSettle();
    expect(find.byType(V3MoodPage), findsOneWidget);
  });

  testWidgets('End of day is not on Ancy\'s view', (tester) async {
    await _pump(
      tester,
      home: const V3HabitsPage(hasBottomNav: false, initialWho: V3View.partner),
    );
    expect(find.byKey(V3HabitsPage.endOfDayKey), findsNothing);
  });

  testWidgets('One miss is fine opens the plain page', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(V3HabitsPage.restKey));
    await tester.pumpAndSettle();
    expect(find.byKey(V3RestDaysPage.pageKey), findsOneWidget);
    expect(find.text(V3RestDaysPage.body), findsOneWidget);
  });

  group('states', () {
    testWidgets('day one (486:36024): headline, line, two rows', (
      tester,
    ) async {
      await _pump(tester, sources: const V3TimeSources());
      expect(find.byKey(V3HabitsPage.dayOneKey), findsOneWidget);
      expect(find.text('Small things, every day'), findsOneWidget);
      expect(find.byKey(V3HabitsPage.dayOneWithKey), findsOneWidget);
      expect(
        find.text('Start one. Cove counts the streak, and one miss is fine.'),
        findsOneWidget,
      );
      expect(find.text('Start a habit'), findsOneWidget);
      expect(_text('0 habits'), findsNothing);
    });

    testWidgets('one habit', (tester) async {
      await _pump(
        tester,
        sources: V3TimeSources(
          habits: [habitRow('a', 'Stretch', startedOn: '2026-10-21')],
        ),
      );
      expect(_text('1 habit'), findsOneWidget);
      expect(find.text('Stretch'), findsOneWidget);
      expect(find.text('ANYTIME'), findsOneWidget);
      expect(_text('1 left: Stretch keeps it going.'), findsOneWidget);
    });

    V3TimeSources fifteen({int days = 21}) {
      final habits = [
        for (var i = 0; i < 15; i++)
          i % 3 == 0
              ? habitRow(
                  'h$i',
                  'Habit $i',
                  cadence: 'times_a_week',
                  target: 3,
                  whenKind: 'evening',
                  startedOn: isoDate(addDays(_today, -days)),
                )
              : habitRow(
                  'h$i',
                  'Habit $i',
                  whenKind: i.isEven ? 'morning' : 'night',
                  startedOn: isoDate(addDays(_today, -days)),
                ),
      ];
      return V3TimeSources(
        habits: habits,
        checkins: [
          for (final h in habits)
            for (var d = 1; d <= days; d++)
              if ((d + h.id.length) % 9 != 0)
                checkin(h.id, addDays(_today, -d), kYou),
        ],
      );
    }

    testWidgets('fifteen habits', (tester) async {
      await _pump(tester, sources: fifteen(), height: 4000);
      expect(_text('15 habits'), findsOneWidget);
      for (var i = 0; i < 15; i++) {
        expect(find.text('Habit $i'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    test('a year of check-ins for fifteen habits computes quickly', () {
      final s = fifteen(days: 365);
      expect(s.checkins.length, greaterThan(4500));
      final sw = Stopwatch()..start();
      final p = _page(sources: s);
      for (final h in s.habits) {
        _detail(h.id, sources: s);
      }
      sw.stop();
      expect(p.habitCount, 15);
      // Generous on a busy desktop; the frame-time check is on the phone.
      expect(sw.elapsedMilliseconds, lessThan(1500));
    });

    testWidgets('a year of check-ins renders', (tester) async {
      await _pump(tester, sources: fifteen(days: 365), height: 4000);
      expect(tester.takeException(), isNull);
      expect(_text('15 habits'), findsOneWidget);
    });
  });

  group('text and screen reader', () {
    for (final (name, home) in [
      ('Habits', const V3HabitsPage(hasBottomNav: false) as Widget),
      ('Morning walk', habitSheetHost('h_walk')),
      ('Gym', habitSheetHost('h_gym')),
    ]) {
      for (final width in [320.0, 411.0]) {
        testWidgets('$name at 200% text, $width wide', (tester) async {
          await _pump(
            tester,
            home: home,
            textScale: 2,
            width: width,
            height: 5000,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('the streak is a sentence and the grid a count', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);
      expect(
        tester.getSemantics(find.byKey(V3HabitsPage.streakKey)).label,
        'Your streak: 22 days in a row, every habit kept.',
      );
      expect(
        tester.getSemantics(find.byKey(V3HabitMonthGrid.gridKey)).label,
        'October. 20 of 21 days all done.',
      );
      handle.dispose();
    });

    testWidgets('one habit reads its streak as a sentence', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, home: habitSheetHost('h_walk'));
      expect(
        tester.getSemantics(find.byKey(V3HabitView.heroKey)).label,
        'Day streak: 23 days in a row, since tue 29 sep. Best 36 days.',
      );
      handle.dispose();
    });

    testWidgets('the circle says what a tap does', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);
      expect(
        tester.getSemantics(find.byKey(V3HabitsPage.circleKey('h_read'))),
        matchesSemantics(
          label: 'Keep Read before bed',
          isButton: true,
          hasCheckedState: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });
  });

  group('sync round trip for a keep by each phone', () {
    Future<(AppDatabase, AppDatabase)> twoPhones() async {
      final you = AppDatabase(NativeDatabase.memory());
      final ancy = AppDatabase(NativeDatabase.memory());
      addTearDown(you.close);
      addTearDown(ancy.close);
      for (final db in [you, ancy]) {
        await db.batch(
          (b) => b.insertAll(db.localHabits, HabitsFixture.habits()),
        );
      }
      return (you, ancy);
    }

    /// The real writer on one phone; every event it emits is applied on
    /// both phones, as the relay does.
    ProviderContainer phone(
      String me,
      AppDatabase local,
      List<AppDatabase> all,
    ) {
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(local),
          authProvider.overrideWith(
            () => _Auth(CoveUser(id: me, email: '$me@cove.test')),
          ),
          activeHomeIdProvider.overrideWith(_Home.new),
          coveEmitActionProvider.overrideWithValue(({
            required String eventType,
            required Map<String, dynamic> payload,
            String? targetHomeId,
          }) async {
            for (final db in all) {
              await LocalStateStoreImpl(db).applyEvent(
                homeId: V3TimeFixture.homeId,
                eventType: eventType,
                payload: payload,
                timestamp: DateTime.utc(2026, 10, 21, 8),
                authorId: me,
              );
            }
          }),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<Set<String>> keeps(AppDatabase db) async => {
      for (final c in await db.select(db.localHabitCheckins).get())
        '${c.habitId}|${c.checkinDate}|${c.memberId}',
    };

    test('a habit with Ancy: each phone keeps its own tick', () async {
      final (you, ancy) = await twoPhones();
      final walk = HabitsFixture.habits().first;
      await phone(kYou, you, [
        you,
        ancy,
      ]).read(v3HabitWriterProvider).keep(walk, _today, kept: true);
      await phone(kAncy, ancy, [
        you,
        ancy,
      ]).read(v3HabitWriterProvider).keep(walk, _today, kept: true);
      final both = {'h_walk|2026-10-21|$kYou', 'h_walk|2026-10-21|$kAncy'};
      expect(await keeps(you), both);
      expect(await keeps(ancy), both);
      // Undo on Ancy's phone takes only her tick, on both phones.
      await phone(kAncy, ancy, [
        you,
        ancy,
      ]).read(v3HabitWriterProvider).keep(walk, _today, kept: false);
      expect(await keeps(you), {'h_walk|2026-10-21|$kYou'});
      expect(await keeps(ancy), {'h_walk|2026-10-21|$kYou'});
    });

    test("a habit of yours alone: Ancy's phone cannot tick it", () async {
      final (you, ancy) = await twoPhones();
      final gym = HabitsFixture.habits()[1];
      await phone(kAncy, ancy, [
        you,
        ancy,
      ]).read(v3HabitWriterProvider).keep(gym, _today, kept: true);
      expect(await keeps(you), isEmpty);
      await phone(kYou, you, [
        you,
        ancy,
      ]).read(v3HabitWriterProvider).keep(gym, _today, kept: true);
      expect(await keeps(ancy), {'h_gym|2026-10-21|$kYou'});
    });

    test('pause and stop reach the other phone', () async {
      final (you, ancy) = await twoPhones();
      final walk = HabitsFixture.habits().first;
      final w = phone(kYou, you, [you, ancy]).read(v3HabitWriterProvider);
      await w.pause(walk, DateTime.utc(2026, 10, 24));
      var row = await (ancy.select(
        ancy.localHabits,
      )..where((t) => t.id.equals('h_walk'))).getSingle();
      expect(row.pausedUntil, '2026-10-24');
      await w.pause(walk, null);
      await withClock(Clock.fixed(DateTime.utc(2026, 10, 21, 9)), () async {
        await w.stop(walk, stopped: true);
      });
      row = await (ancy.select(
        ancy.localHabits,
      )..where((t) => t.id.equals('h_walk'))).getSingle();
      expect(row.pausedUntil, isNull);
      expect(
        row.stoppedAt!.isAtSameMomentAs(DateTime.utc(2026, 10, 21, 9)),
        isTrue,
      );
      await w.stop(walk, stopped: false);
      row = await (ancy.select(
        ancy.localHabits,
      )..where((t) => t.id.equals('h_walk'))).getSingle();
      expect(row.stoppedAt, isNull);
    });
  });

  test('words', () {
    final h = HabitInput.fromRow(
      habitRow('x', 'X', customDaysJson: '[1,3,5]', startedOn: '2026-10-01'),
    )!;
    expect(habitHowOften(h), 'Mon, Wed and Fri');
    expect(
      habitHowOften(
        HabitInput.fromRow(
          habitRow(
            'x',
            'X',
            customDaysJson: '[1,2,3,4,5]',
            startedOn: '2026-10-01',
          ),
        )!,
      ),
      'Weekdays',
    );
    expect(
      habitHowOften(
        HabitInput.fromRow(
          habitRow('x', 'X', customDaysJson: '[6,7]', startedOn: '2026-10-01'),
        )!,
      ),
      'Weekends',
    );
    expect(habitRemindLine(10, 7 * 60), '10 min before');
    expect(habitRemindLine(60, 7 * 60), '1 hour before');
    expect(habitRemindLine(null, 7 * 60), 'Off');
    expect(habitWhenLine(HabitWhen.night, 22 * 60), 'Night, 10:00 PM');
    expect(
      restDaysLine(1, 11),
      '1 rest day left in November. The streak stays.',
    );
    expect(restDaysLine(0, 11), 'No rest days left in November.');
    expect(
      habitPausedLine(DateTime.utc(2026, 10, 24)),
      'Paused till Fri 23 Oct',
    );
    // A v2 habit with only a time lands in its group.
    expect(
      habitWhenOf(
        habitRow('x', 'X', cadence: 'daily@19:30', startedOn: '2026-10-01'),
      ),
      HabitWhen.evening,
    );
  });
}

class _Auth extends Notifier<AsyncValue<CoveUser?>> implements AuthNotifier {
  final CoveUser user;
  _Auth(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData(user);

  @override
  Future<void> signInWithGoogle() async {}

  @override
  void signInWithDemoUser([
    String name = 'Priya',
    String email = 'priya@cove.local',
  ]) {}

  @override
  Future<void> signOut() async {}
}

class _Home extends Notifier<String?> implements ActiveHomeNotifier {
  @override
  String? build() => V3TimeFixture.homeId;

  @override
  void setActiveHome(String homeId) => state = homeId;
}

/// Records the stroke colour of each arc drawn.
class _CountingCanvas implements Canvas {
  final Canvas _inner;
  final List<int> colours = [];
  _CountingCanvas(this._inner);

  @override
  void drawArc(
    Rect rect,
    double startAngle,
    double sweepAngle,
    bool useCenter,
    Paint paint,
  ) {
    colours.add(paint.color.toARGB32());
    _inner.drawArc(rect, startAngle, sweepAngle, useCenter, paint);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _v317fTests() {
  group('V3.17f habits as the frame shows it (entry 73)', () {
    ShapeDecoration deco(WidgetTester tester, int day) =>
        tester
                .widget<Container>(find.byKey(V3HabitMonthGrid.tileKey(day)))
                .decoration!
            as ShapeDecoration;

    test('share to opacity: 1, 2 of 3, 1 of 2, none', () {
      expect(habitShareOpacity(1), closeTo(0.85, 1e-9));
      expect(habitShareOpacity(2 / 3), closeTo(0.57, 0.005));
      expect(habitShareOpacity(1 / 2), closeTo(0.42, 0.006));
      expect(habitShareOpacity(0), 0);
      expect(habitShareFill(0), V3Colors.paper);
      expect(habitShareFill(1), isNot(V3Colors.paper));
    });

    test(
      'a day share counts due day habits; ahead and nothing due are null',
      () {
        final s = _twoDayHabits({
          'a': [1, 2],
          'b': [1],
        });
        final m = _page(sources: s).month;
        expect(m.shares[0], closeTo(2 / 3, 1e-9));
        expect(m.shares[1], closeTo(1 / 3, 1e-9));
        expect(m.shares[4], 0);
        expect(m.shares[21], isNull); // 22 Oct is ahead
        expect(m.shares.length, 31);
      },
    );

    test('a weekly habit counts only on a day it was done', () {
      final s = V3TimeSources(
        habits: [
          habitRow('a', 'A', startedOn: '2026-10-01', whenKind: 'morning'),
          habitRow(
            'w',
            'W',
            startedOn: '2026-10-01',
            whenKind: 'evening',
            cadence: 'times_a_week',
            target: 3,
          ),
        ],
        checkins: [
          checkin('a', DateTime.utc(2026, 10, 5), kYou),
          checkin('w', DateTime.utc(2026, 10, 6), kYou),
        ],
      );
      final m = _page(sources: s).month;
      expect(m.shares[4], 1); // 5 Oct: A done, W not counted
      expect(m.shares[5], closeTo(0.5, 1e-9)); // 6 Oct: W done, A missed
    });

    testWidgets(
      'past days fill without outline, ahead outlined, today ringed',
      (tester) async {
        await _pump(tester);
        final past = deco(tester, 5);
        expect((past.shape as OutlinedBorder).side, BorderSide.none);
        expect(past.color, habitShareFill(1));
        final ahead = deco(tester, 22);
        expect(ahead.color, isNull);
        expect((ahead.shape as OutlinedBorder).side.color, V3Colors.line);
        expect((ahead.shape as OutlinedBorder).side.width, 1);
        final today = deco(tester, 21);
        expect((today.shape as OutlinedBorder).side.color, V3Colors.burnt);
        expect((today.shape as OutlinedBorder).side.width, 2);
        final m = _page().month;
        expect(today.color, habitShareFill(m.shares[20]!));
      },
    );

    testWidgets('the key: None, five steps 48 by 5, All done', (tester) async {
      await _pump(tester);
      expect(kHabitKeySteps, [0, 0.21, 0.42, 0.64, 0.85]);
      final steps = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints?.maxWidth == 48 &&
            w.constraints?.maxHeight == 5,
      );
      expect(steps, findsNWidgets(5));
      // 48 wide at most (they give way to the words on a narrow phone).
      final size = tester.getSize(steps.first);
      expect(size.width, inInclusiveRange(30, 48));
      expect(size.height, 5);
    });

    testWidgets('each check state, the weekly ring segments', (tester) async {
      await _pump(tester);
      V3HabitMarkCircle mark(String id) => tester.widget<V3HabitMarkCircle>(
        find.descendant(
          of: find.byKey(V3HabitsPage.rowKey(id)),
          matching: find.byType(V3HabitMarkCircle),
        ),
      );
      expect(mark('h_walk').mark, V3HabitMark.kept);
      expect(mark('h_read').mark, V3HabitMark.empty);
      expect(mark('h_read').segmented, isTrue);
      final read = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byWidget(mark('h_read')),
          matching: find.byType(DecoratedBox),
        ),
      );
      final shape = read.decoration as ShapeDecoration;
      expect(shape.color, V3Colors.paper);
      expect((shape.shape as CircleBorder).side.width, 1.5);
      expect(mark('h_gym').mark, V3HabitMark.ring);
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byWidget(mark('h_gym')),
          matching: find.byType(CustomPaint),
        ),
      );
      final seg = paint.painter! as V3HabitSegmentsPainter;
      expect((seg.done, seg.target), (2, 3));
      expect(V3HabitSegmentsPainter.stroke, 2.5);
      expect(tester.getSize(find.byWidget(mark('h_gym'))), const Size(28, 28));
    });

    testWidgets('the segments paint one arc per time', (tester) async {
      final rec = PictureRecorder();
      final canvas = _CountingCanvas(Canvas(rec));
      const V3HabitSegmentsPainter(
        done: 2,
        target: 5,
      ).paint(canvas, const Size(28, 28));
      expect(canvas.colours, [
        for (final c in [
          V3Colors.good,
          V3Colors.good,
          V3Colors.ghost,
          V3Colors.ghost,
          V3Colors.ghost,
        ])
          c.toARGB32(),
      ]);
      rec.endRecording();
    });

    testWidgets('rows are 80 high; the 14-day line is 2 by 12, 3.5 apart', (
      tester,
    ) async {
      await _pump(tester);
      for (final id in ['h_walk', 'h_gym', 'h_cook', 'h_read']) {
        expect(
          tester.getSize(find.byKey(V3HabitsPage.rowKey(id))).height,
          greaterThanOrEqualTo(80),
        );
      }
      final strip = find.descendant(
        of: find.byKey(V3HabitsPage.rowKey('h_walk')),
        matching: find.byType(V3HabitRowStrip),
      );
      expect(tester.getSize(strip), const Size(14 * 5.5 - 3.5, 12));
    });

    testWidgets('screen reader: row, month summary, each day', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);
      expect(
        find.bySemanticsLabel(
          RegExp(
            r'^Gym\. 3 a week\. 2 of 3 this week\. 6 week streak\. '
            r'Last 14 days: \d+ kept',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('October. 20 of 21 days all done.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('5 October, all done'), findsOneWidget);
      expect(find.bySemanticsLabel('25 October, ahead'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^21 October, today, \d+% done$')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('200% text on 320 by 568 lays out', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, textScale: 2, width: 320, height: 568);
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('5 October, all done'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
      "the sub-line is the real count; Ancy's view reads 'with you'",
      (tester) async {
        await _pump(tester);
        expect(_text('4 habits'), findsOneWidget);
        await tester.tap(find.byKey(V3HabitsPage.personKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ViewKeys.row(V3View.partner)));
        await tester.pumpAndSettle();
        expect(_text('read only'), findsOneWidget);
        expect(_text('Every day · with you'), findsWidgets);
      },
    );

    testWidgets('Together cards carry no flame', (tester) async {
      await _pump(
        tester,
        home: const V3HabitsPage(
          hasBottomNav: false,
          initialWho: V3View.together,
        ),
      );
      expect(find.text('SABA'), findsOneWidget);
      expect(find.text('ANCY'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is V3Icon && w.icon == V3IconKey.flame),
        findsNothing,
      );
    });
  });
}
