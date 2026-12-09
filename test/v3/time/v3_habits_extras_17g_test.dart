// V3.17g: One miss is fine (692:42460), the Stopped list (692:42561), the
// stick card (692:42580, 692:42597) and the edit forms (692:42355,
// 692:42410).
import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/habits/habit_sticks.dart';
import 'package:cove/v3/time/habits/habits_data.dart';
import 'package:cove/v3/time/habits/v3_habit_form.dart';
import 'package:cove/v3/time/habits/v3_habit_sheets.dart';
import 'package:cove/v3/time/habits/v3_habit_sticks_page.dart';
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routine_form.dart';
import 'package:cove/v3/time/sheets/v3_routine_sheet.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../item_sheet_harness.dart';
import 'calendar_day_harness.dart';
import 'habits_harness.dart';
import 'routines_harness.dart';
import 'time_page_harness.dart';
import 'time_sheets_harness.dart';

final DateTime _today = DateTime.utc(2026, 10, 21);

RestDaysPageData _page(V3TimeSources s) =>
    computeRestDaysPage(sources: s, member: kYou, today: _today);

Future<void> _pump(
  WidgetTester tester, {
  required Widget home,
  required List<Override> overrides,
  double width = 393,
  double height = 1400,
  double textScale = 1,
}) async {
  tester.view
    ..physicalSize = Size(width, height) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(kTimePageNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _text(String s) => find.text(s, findRichText: true);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3HabitSticksSeenNotifier.resetTestState();
  });

  group('One miss is fine: the month', () {
    test('none used', () {
      final d = _page(restSources());
      expect(d.used, isEmpty);
      expect(d.usedLine, '0 of 2 used');
      expect(d.footLine, '2 left in October.');
      expect(d.cells[0], RestDayCell.kept);
      expect(d.cells[20], RestDayCell.open, reason: 'today, still open');
      expect(d.cells[21], RestDayCell.open, reason: 'ahead');
      expect(d.todayIndex, 20);
      expect(d.leadingBlanks, 3, reason: '1 Oct 2026 is a Thursday');
    });

    test('one used: the Used row says what was missed and the streak held', () {
      final d = _page(restSources(missed: {9}));
      expect(d.cells[8], RestDayCell.rest);
      expect(d.usedLine, '1 of 2 used');
      expect(d.used.single.day, DateTime.utc(2026, 10, 9));
      expect(d.used.single.line, 'Gym, missed. The streak stayed at 8.');
      expect(d.footLine, '1 left in October.');
      expect(d.endedOn, isNull);
    });

    test('both used: none left, and the next miss ends the streak', () {
      final d = _page(restSources(missed: {9, 14}));
      expect(d.used.length, 2);
      expect(d.left, 0);
      expect(
        d.footLine,
        '0 left in October. A miss this month ends the streak.',
      );
    });

    test('a miss with none left ends the streak and the page says so', () {
      final s = restSources(missed: {9, 14, 17});
      final d = _page(s);
      expect(d.cells[16], RestDayCell.missed);
      expect(d.endedOn, DateTime.utc(2026, 10, 17));
      expect(
        d.footLine,
        '0 left in October. A miss ended the streak on Sat 17 Oct.',
      );
      final page = computeHabitsPage(
        sources: s,
        people: kTimePagePeople,
        member: kYou,
        today: _today,
      );
      expect(page.streak.current, 3, reason: '18, 19 and 20 Oct');
    });
  });

  group('One miss is fine: the page', () {
    testWidgets('the words, the month, the Used list and what is left', (
      tester,
    ) async {
      await _pump(
        tester,
        home: const V3RestDaysPage(member: kYou),
        overrides: habitsOverrides(sources: restSources(missed: {9})),
      );
      expect(find.text('One miss is fine'), findsOneWidget);
      expect(_text('2 rest days a month'), findsOneWidget);
      expect(find.text(V3RestDaysPage.body), findsOneWidget);
      expect(_text('1 of 2 used'), findsOneWidget);
      expect(find.byKey(V3RestDaysPage.usedKey), findsOneWidget);
      expect(_text('Fri 9 Oct'), findsOneWidget);
      expect(_text('Gym, missed. The streak stayed at 8.'), findsOneWidget);
      expect(_text('1 left in October.'), findsOneWidget);
      // No colour-only meaning: the hatched day says "rest day".
      expect(
        tester.getSemantics(find.byKey(V3RestDaysPage.dayKey(9))).label,
        '9 October, rest day',
      );
      expect(
        tester.getSemantics(find.byKey(V3RestDaysPage.dayKey(21))).label,
        '21 October, today',
      );
      expect(find.text('Rest day'), findsOneWidget);
    });

    testWidgets('the Rest days row opens it for the person in view', (
      tester,
    ) async {
      await _pump(
        tester,
        home: const V3HabitsPage(hasBottomNav: false),
        overrides: habitsOverrides(),
        height: 2400,
      );
      await _tap(tester, find.byKey(V3HabitsPage.restKey));
      expect(find.byKey(V3RestDaysPage.pageKey), findsOneWidget);
      expect(
        tester.widget<V3RestDaysPage>(find.byType(V3RestDaysPage)).member,
        kYou,
      );
    });

    for (final width in [393.0, 320.0]) {
      testWidgets('200% at $width x 568: no overflow', (tester) async {
        await _pump(
          tester,
          home: const V3RestDaysPage(member: kYou),
          overrides: habitsOverrides(sources: restSources(missed: {9})),
          width: width,
          height: 568,
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Stopped habits', () {
    testWidgets('the quiet list: name, when it stopped, its best, Start '
        'again; the NO-FRAME flag is gone', (tester) async {
      await _pump(
        tester,
        home: const V3HabitsPage(hasBottomNav: false),
        overrides: habitsOverrides(sources: stoppedSources()),
        height: 2600,
      );
      expect(find.byKey(V3HabitsPage.stoppedKey), findsOneWidget);
      expect(find.text('Stretch'), findsOneWidget);
      expect(_text('Stopped 2 Oct · best 41 days'), findsOneWidget);
      expect(find.text('Start again'), findsOneWidget);
    });

    testWidgets('Start again restarts it today with a toast; Undo puts the '
        'old run back', (tester) async {
      final writer = FakeHabitWriter();
      await _pump(
        tester,
        home: const V3HabitsPage(hasBottomNav: false),
        overrides: habitsOverrides(sources: stoppedSources(), writer: writer),
        height: 2600,
      );
      await _tap(tester, find.byKey(V3HabitsPage.startAgainKey('h_old')));
      expect(writer.runs.single.id, 'h_old');
      expect(writer.runs.single.startedOn, '2026-10-21');
      expect(writer.runs.single.stoppedAt, isNull);
      expect(find.text('Started again. Day 1 is today'), findsOneWidget);
      await _tap(tester, find.text('Undo'));
      expect(writer.runs.length, 2);
      expect(writer.runs.last.startedOn, '2026-08-22');
      expect(writer.runs.last.stoppedAt, DateTime.utc(2026, 10, 2, 6));
    });

    testWidgets("not in Ancy's view (read only)", (tester) async {
      await _pump(
        tester,
        home: const V3HabitsPage(
          hasBottomNav: false,
          initialWho: V3View.partner,
        ),
        overrides: habitsOverrides(sources: stoppedSources()),
        height: 2600,
      );
      expect(find.byKey(V3HabitsPage.stoppedKey), findsNothing);
      expect(find.text('Start again'), findsNothing);
    });

    test('a restarted habit has a streak of zero', () {
      final s = stoppedSources();
      final row = s.habits.last;
      final restarted = V3TimeSources(
        habits: [
          ...s.habits.take(s.habits.length - 1),
          row.copyWith(
            startedOn: const Value<String?>('2026-10-21'),
            stoppedAt: const Value<DateTime?>(null),
          ),
        ],
        checkins: s.checkins,
      );
      final d = computeHabitDetail(
        sources: restarted,
        people: kTimePagePeople,
        habitId: 'h_old',
        member: kYou,
        today: _today,
      )!;
      expect(d.streak.current, 0);
      expect(d.stopped, isFalse);
    });
  });

  group('A habit sticks: the card on the Day view', () {
    V3TimeSources sticks() {
      final from = DateTime.utc(2026, 8, 17);
      return V3TimeSources(
        habits: [habitRow('h_s', 'Morning walk', startedOn: isoDate(from))],
        checkins: [
          for (var d = from; !d.isAfter(_today); d = addDays(d, 1))
            checkin('h_s', d, kYou),
        ],
      );
    }

    testWidgets('under the strip, Nice puts it away', (tester) async {
      await _pump(
        tester,
        home: const V3CalendarDayPage(hasBottomNav: false),
        overrides: calendarDayOverrides(sources: AsyncValue.data(sticks())),
        height: 2400,
      );
      expect(find.byKey(V3HabitSticksSlot.cardKey), findsOneWidget);
      expect(_text('Morning walk, 66 days in a row'), findsOneWidget);
      await _tap(tester, find.byKey(V3HabitSticksSlot.niceKey));
      expect(find.byKey(V3HabitSticksSlot.cardKey), findsNothing);
    });

    testWidgets("not in Ancy's view", (tester) async {
      await _pump(
        tester,
        home: const V3CalendarDayPage(hasBottomNav: false),
        overrides: calendarDayOverrides(
          sources: AsyncValue.data(sticks()),
          who: V3View.partner,
        ),
        height: 2400,
      );
      expect(find.byKey(V3HabitSticksSlot.cardKey), findsNothing);
    });

    test('the card and the page agree: the page is day 66', () {
      final m = pendingHabitSticks(
        sources: sticks(),
        people: kTimePagePeople,
        member: kYou,
        today: _today,
        seen: const {},
      )!;
      expect(m.eyebrow, 'DAY 66 · WED 21 OCT');
      expect(V3HabitSticksSlot.titleFor(m.name, 66), contains('66 days'));
    });
  });

  group('Edit habit and Edit routine against their frames', () {
    testWidgets('Edit habit: With sits under How often, above When '
        '(692:42410); the streak line and the bin', (tester) async {
      await _pump(
        tester,
        home: habitSheetHost('h_walk', name: 'Morning walk'),
        overrides: habitsOverrides(),
        height: 2400,
      );
      await _tap(tester, find.byKey(V3HabitView.editKey));
      final withY = tester.getCenter(find.byKey(V3HabitForm.justYouKey)).dy;
      final whenY = tester.getCenter(find.byKey(V3HabitForm.whenKey)).dy;
      expect(withY, lessThan(whenY));
      expect(_text('The 23-day streak stays.'), findsOneWidget);
      expect(find.text('Delete this habit'), findsOneWidget);
    });

    testWidgets('Edit routine: Stop this routine right under Remind, no '
        'add-form line (692:42355)', (tester) async {
      await _pump(
        tester,
        home: TimeSheetLauncher(
          open: (c) => V3RoutineSheet.show(c, routineEventId: 're_walk'),
        ),
        overrides: routinesOverrides(),
      );
      await _tap(tester, find.byKey(TimeSheetLauncher.openKey));
      await _tap(tester, find.byKey(V3RoutineSheet.editKey));
      expect(find.text('Shows on both calendars on the day.'), findsNothing);
      final remind = tester.getCenter(find.byKey(V3RoutineForm.remindKey)).dy;
      final stop = tester.getCenter(find.byKey(V3RoutineForm.stopKey)).dy;
      expect(stop, greaterThan(remind));
    });
  });
}
