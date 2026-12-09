import 'package:clock/clock.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_timeline.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calendar_day_harness.dart';
import 'day_went_harness.dart';

// V3.17c: the Day view on a later day and a past day (entry 54).

V3CalendarDayData _day(
  DateTime day, {
  V3TimeSources? sources,
  V3CalendarWho who = V3CalendarWho.together,
}) => computeCalendarDay(
  inputs: calendarInputs(sources: sources),
  day: DateTime.utc(day.year, day.month, day.day),
  now: V3TimeFixture.now,
  who: who,
);

Future<void> _pump(
  WidgetTester tester, {
  required DateTime? day,
  V3TimeSources? sources,
  V3CalendarWho who = V3CalendarWho.together,
  Size size = const Size(411, 2600),
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs());
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(V3TimeFixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: calendarDayOverrides(
          who: who,
          sources: sources == null ? null : AsyncValue.data(sources),
        ),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: V3CalendarDayPage(
              key: UniqueKey(),
              hasBottomNav: false,
              initialDay: day,
              onOpenItem: (_) {},
              onOpenView: (_) {},
              onOpenSpends: (_) {},
              onOpenHabit: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Finder _text(String s) => find.textContaining(s, findRichText: true);

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  group('how it went (maths)', () {
    test('the frame: 6 of 7, Gym slipped (Saba)', () {
      final d = _day(
        kPastDay,
        sources: wentFrameSources(),
        who: V3CalendarWho.viewer,
      );
      final w = d.went!;
      // Saba: the plan, 4 habits, the 3 shared routines.
      expect(w.done, 7);
      expect(w.total, 8);
      expect(
        w.line,
        'Plans 1 of 1 · habits 3 of 4 · routines 3 of 3. '
        'Gym was the one that slipped.',
      );
    });

    test('all done', () {
      final w = _day(
        kPastDay,
        sources: wentSources(kept: allHabits, ticked: allRoutines),
      ).went!;
      expect(w.done, w.total);
      expect(w.line, endsWith('All of it done.'));
    });

    test('two slipped', () {
      final w = _day(
        kPastDay,
        sources: wentSources(
          kept: allHabits.difference({'h_gym', 'h_read'}),
          ticked: allRoutines,
        ),
      ).went!;
      expect(w.slipped, ['Gym', 'Read before bed']);
      expect(w.line, endsWith('Two slipped.'));
    });

    test('three slipped says three', () {
      final w = _day(
        kPastDay,
        sources: wentSources(
          kept: allHabits.difference({'h_gym', 'h_read'}),
          ticked: allRoutines.difference({'re_dinner'}),
        ),
      ).went!;
      expect(w.line, endsWith('Three slipped.'));
    });

    test('none planned: an empty count', () {
      final w = _day(kPastDay, sources: const V3TimeSources()).went!;
      expect(w.isEmpty, isTrue);
    });

    test('Together, Saba and Ancy count their own', () {
      final s = wentFrameSources();
      final both = _day(kPastDay, sources: s).went!;
      final saba = _day(kPastDay, sources: s, who: V3CalendarWho.viewer).went!;
      final ancy = _day(kPastDay, sources: s, who: V3CalendarWho.partner).went!;
      // Together: plan, 5 habits, 4 routines.
      expect((both.done, both.total), (9, 10));
      expect((saba.plans, saba.habits, saba.routines), (1, 4, 3));
      // Ancy: her yoga, her breakfast and the shared routines; Saba's
      // plan is not hers.
      expect((ancy.plans, ancy.habits, ancy.routines), (0, 1, 4));
      expect(ancy.line, 'Habits 1 of 1 · routines 4 of 4. All of it done.');
    });

    test('never a percentage', () {
      final w = _day(kPastDay, sources: wentFrameSources()).went!;
      expect(w.sentence, isNot(contains('%')));
    });

    test('today and a later day carry no count', () {
      expect(_day(V3TimeFixture.now).went, isNull);
      expect(_day(kLaterDay).went, isNull);
    });
  });

  group('a later day (maths)', () {
    test('the longest window and the line for both of you', () {
      final d = _day(kLaterDay);
      expect(d.isLater, isTrue);
      expect(d.free.laterLine, isNotNull);
      expect(d.free.laterLine, matches(RegExp(r'^.+ to .+ · \d+ h')));
      expect(d.free.sharedPlanOnDay, isFalse);
    });

    test('a plan for both: the line knows', () {
      final d = _day(
        kLaterDay,
        sources: wentSources(
          plans: [
            wentPlan(
              'p_dinner',
              'Dinner at Riya’s',
              DateTime(2026, 10, 24, 20),
              DateTime(2026, 10, 24, 22),
            ),
          ],
        ),
      );
      expect(d.free.sharedPlanOnDay, isTrue);
    });

    test('3 h, 2 h 30 min, 45 min', () {
      expect(formatHoursSpaced(180), '3 h');
      expect(formatHoursSpaced(150), '2 h 30 min');
      expect(formatHoursSpaced(45), '45 min');
    });
  });

  group('page', () {
    testWidgets('a later day: FREE TOGETHER, no Now line, no strip', (
      tester,
    ) async {
      await _pump(tester, day: kLaterDay);
      expect(find.byKey(V3CalendarDayPage.laterCardKey), findsOneWidget);
      expect(find.text('FREE TOGETHER'), findsOneWidget);
      expect(
        _text('Nothing planned for both of you yet. Add a plan to keep it.'),
        findsOneWidget,
      );
      expect(find.byKey(V3CalendarTimeline.nowLineKey), findsNothing);
      expect(find.byKey(V3CalendarDayPage.freeStripKey), findsNothing);
      expect(find.text('REST OF TODAY'), findsNothing);
    });

    testWidgets('a later day with a plan for both: no nudge line', (
      tester,
    ) async {
      await _pump(
        tester,
        day: kLaterDay,
        sources: wentSources(
          plans: [
            wentPlan(
              'p_dinner',
              'Dinner at Riya’s',
              DateTime(2026, 10, 24, 20),
              DateTime(2026, 10, 24, 22),
            ),
          ],
        ),
      );
      expect(find.text('FREE TOGETHER'), findsOneWidget);
      expect(_text('Nothing planned for both of you yet.'), findsNothing);
    });

    testWidgets('a later day in one view says FREE', (tester) async {
      await _pump(tester, day: kLaterDay, who: V3CalendarWho.viewer);
      expect(find.text('FREE'), findsOneWidget);
      expect(find.text('FREE TOGETHER'), findsNothing);
    });

    testWidgets('a past day: HOW IT WENT, grey plans, no Now line', (
      tester,
    ) async {
      await _pump(tester, day: kPastDay, sources: wentFrameSources());
      expect(find.text('HOW IT WENT'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
      expect(_text('of 10 done'), findsOneWidget);
      expect(_text('Gym was the one that slipped.'), findsOneWidget);
      expect(find.byKey(V3CalendarTimeline.nowLineKey), findsNothing);
      // No red anywhere in the card.
      final texts = tester.widgetList<RichText>(
        find.descendant(
          of: find.byKey(V3CalendarDayPage.wentCardKey),
          matching: find.byType(RichText),
        ),
      );
      for (final t in texts) {
        expect(t.text.style?.color, isNot(const Color(0xFFB3430F)));
      }
    });

    testWidgets('a past day reads as one sentence', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, day: kPastDay, sources: wentFrameSources());
      expect(
        find.bySemanticsLabel(
          RegExp(r'^How it went: 9 of 10 done\. .*Gym was the one'),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a past day in Ancy’s view counts Ancy', (tester) async {
      await _pump(
        tester,
        day: kPastDay,
        sources: wentFrameSources(),
        who: V3CalendarWho.partner,
      );
      expect(_text('Habits 1 of 1 · routines 4 of 4.'), findsOneWidget);
    });

    testWidgets('a past day with nothing planned: no card, one line', (
      tester,
    ) async {
      await _pump(
        tester,
        day: kPastDay,
        sources: V3TimeSources(
          plans: [
            wentPlan(
              'p_later',
              'Dinner at Riya’s',
              DateTime(2026, 10, 24, 20),
              DateTime(2026, 10, 24, 22),
            ),
          ],
        ),
      );
      expect(find.byKey(V3CalendarDayPage.wentCardKey), findsNothing);
      expect(find.text('Nothing was planned.'), findsOneWidget);
    });

    testWidgets('today keeps Rest of today, the strip and the Now line', (
      tester,
    ) async {
      await _pump(tester, day: null);
      expect(find.text('REST OF TODAY'), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.freeStripKey), findsOneWidget);
      expect(find.byKey(V3CalendarTimeline.nowLineKey), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.laterCardKey), findsNothing);
      expect(find.byKey(V3CalendarDayPage.wentCardKey), findsNothing);
    });

    testWidgets('moving to another day updates the card', (tester) async {
      await _pump(tester, day: kPastDay, sources: wentFrameSources());
      expect(find.text('HOW IT WENT'), findsOneWidget);
      await withClock(Clock.fixed(V3TimeFixture.now), () async {
        await tester.tap(find.byKey(V3CalendarDayPage.dayKey(kLaterDay)));
        await tester.pumpAndSettle();
      });
      expect(find.text('HOW IT WENT'), findsNothing);
      expect(find.text('FREE TOGETHER'), findsOneWidget);
    });

    testWidgets('200 percent on 320 x 568 does not overflow', (tester) async {
      for (final day in [kPastDay, kLaterDay]) {
        await _pump(
          tester,
          day: day,
          sources: wentFrameSources(),
          size: const Size(320, 568),
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
      }
    });
  });
}
