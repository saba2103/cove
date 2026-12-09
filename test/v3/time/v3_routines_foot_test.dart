// V3.17e: Routines at the foot of Time (entries 71 and 76): one hairline of
// ticks, one stop per routine today, + New routine last.
import 'package:clock/clock.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/routines_foot.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:cove/v3/widgets/v3_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calendar_day_harness.dart';
import 'routines_foot_harness.dart';

Finder _text(String s) => find.textContaining(s, findRichText: true);

class _Taps {
  final List<String> stops = [];
  int all = 0;
  int add = 0;
}

Future<_Taps> _pump(
  WidgetTester tester, {
  V3TimeSources? sources,
  DateTime? now,
  V3CalendarWho who = V3CalendarWho.together,
  Size size = const Size(393, 3200),
  double textScale = 1,
}) async {
  final taps = _Taps();
  final at = now ?? V3TimeFixture.now;
  SharedPreferences.setMockInitialValues(calendarPrefs());
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(at), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: calendarDayOverrides(
          who: who,
          now: at,
          sources: AsyncValue.data(sources ?? routinesFootSources()),
        ),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: V3ToastHost(
              child: V3CalendarDayPage(
                hasBottomNav: false,
                onOpenRoutine: taps.stops.add,
                onOpenRoutines: () => taps.all++,
                onAddRoutine: () => taps.add++,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
  return taps;
}

V3CalendarDayData _day({
  V3TimeSources? sources,
  DateTime? now,
  V3CalendarWho who = V3CalendarWho.together,
}) {
  final at = now ?? V3TimeFixture.now;
  return computeCalendarDay(
    inputs: calendarInputs(sources: sources ?? routinesFootSources()),
    day: DateTime.utc(2026, 10, 21),
    now: at,
    who: who,
  );
}

double _scroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byKey(V3RoutinesFoot.lineKey),
        matching: find.byType(Scrollable),
      ),
    )
    .position
    .pixels;

void main() {
  group('data', () {
    test('stops in time order, today only', () {
      final d = _day();
      expect(d.routineStops.map((s) => s.routineEventId), kRoutinesToday);
      expect(d.jobsAtHome, 11);
      final other = computeCalendarDay(
        inputs: calendarInputs(sources: routinesFootSources()),
        day: DateTime.utc(2026, 10, 22),
        now: V3TimeFixture.now,
        who: V3CalendarWho.together,
      );
      expect(other.routineStops, isEmpty);
    });

    test('done, next and later from the clock', () {
      final stops = _day().routineStops;
      // 6:30 PM: coffee and breakfast done, the pets' dinner (6:35) next,
      // the plants (7:30 AM, not done) later.
      expect(routineStopStates(stops, 18 * 60 + 30), [
        V3RoutineStopState.done,
        V3RoutineStopState.done,
        V3RoutineStopState.later,
        V3RoutineStopState.next,
        V3RoutineStopState.later,
        V3RoutineStopState.later,
      ]);
      // 9:15 PM: the walk has started, lights out is next.
      expect(
        routineStopStates(stops, 21 * 60 + 15)[5],
        V3RoutineStopState.next,
      );
      // After lights out: nothing is next.
      expect(
        routineStopStates(stops, 23 * 60),
        isNot(contains(V3RoutineStopState.next)),
      );
    });

    test('the ticks split at the last done', () {
      expect(routineTickSplit(_day().routineStops), 2);
      final none = _day(sources: routinesFootSources(done: {}));
      expect(routineTickSplit(none.routineStops), 0);
      final gap = _day(
        sources: routinesFootSources(done: {'re_coffee', 're_pets_dinner'}),
      );
      expect(routineTickSplit(gap.routineStops), 4);
      final all = _day(
        sources: routinesFootSources(done: kRoutinesToday.toSet()),
      );
      expect(routineTickSplit(all.routineStops), 6);
    });

    test('the opening offset puts the next stop second from the left', () {
      final stops = _day().routineStops;
      double at(int minute, double viewport) => routineLineOpeningOffset(
        stops: stops,
        nowMinute: minute,
        step: 128,
        contentWidth: 7 * 128 + 40,
        viewportWidth: viewport,
      );
      expect(at(18 * 60 + 30, 393), 2 * 128);
      // 5 AM: coffee and breakfast are done, the plants are next.
      expect(at(5 * 60, 393), 128);
      // Nothing next: + New routine second from the left, clamped.
      expect(at(23 * 60, 393), 7 * 128 + 40 - 393);
    });

    test('the view: Saba, Ancy, Together', () {
      List<String> ids(V3CalendarWho w) =>
          _day(who: w).routineStops.map((s) => s.routineEventId).toList();
      expect(ids(V3CalendarWho.viewer), [
        're_coffee',
        're_plants',
        're_lights_out',
      ]);
      expect(ids(V3CalendarWho.partner), [
        're_coffee',
        're_breakfast',
        're_pets_dinner',
        're_walk',
        're_lights_out',
      ]);
      expect(ids(V3CalendarWho.together), kRoutinesToday);
    });
  });

  group('section', () {
    testWidgets('header, the line, and its counts', (tester) async {
      await _pump(tester);
      expect(find.byKey(V3CalendarDayPage.routinesFootKey), findsOneWidget);
      expect(_text('All routines'), findsOneWidget);
      expect(_text('4 left today · 11 jobs at home'), findsOneWidget);
      for (final id in kRoutinesToday) {
        expect(find.byKey(V3RoutinesFoot.stopKey(id)), findsOneWidget);
      }
      // In time order on the line.
      final xs = [
        for (final id in kRoutinesToday)
          tester.getTopLeft(find.byKey(V3RoutinesFoot.stopKey(id))).dx,
      ];
      expect(xs, orderedEquals([...xs]..sort()));
      expect(find.text('Next'), findsOneWidget);
    });

    testWidgets('opens with the next routine second from the left', (
      tester,
    ) async {
      await _pump(tester);
      expect(_scroll(tester), 2 * V3RoutinesFoot.step);
      final next = tester.getTopLeft(
        find.byKey(V3RoutinesFoot.stopKey('re_pets_dinner')),
      );
      expect(next.dx, 20 + V3RoutinesFoot.step);
    });

    testWidgets('runs to the phone edges', (tester) async {
      await _pump(tester);
      final r = tester.getRect(
        find.descendant(
          of: find.byKey(V3RoutinesFoot.lineKey),
          matching: find.byType(Scrollable),
        ),
      );
      expect(r.left, 0);
      expect(r.right, 393);
    });

    testWidgets('a stop opens its routine; a tap never ticks', (tester) async {
      final taps = await _pump(tester);
      await tester.tap(find.byKey(V3RoutinesFoot.stopKey('re_pets_dinner')));
      await tester.pumpAndSettle();
      expect(taps.stops, ['re_pets_dinner']);
      expect(_text('4 left today'), findsOneWidget);
    });

    testWidgets('All routines and + New routine', (tester) async {
      final taps = await _pump(tester);
      await tester.tap(find.byKey(V3RoutinesFoot.allRoutinesKey));
      await tester.drag(
        find.byKey(V3RoutinesFoot.lineKey),
        const Offset(-2000, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3RoutinesFoot.addKey));
      expect(taps.all, 1);
      expect(taps.add, 1);
      expect(find.text('New routine'), findsOneWidget);
    });

    testWidgets('all done', (tester) async {
      await _pump(
        tester,
        sources: routinesFootSources(done: kRoutinesToday.toSet()),
      );
      expect(_text('All handled today · 11 jobs at home'), findsOneWidget);
      expect(find.text('Next'), findsNothing);
    });

    testWidgets("Saba's view: Saba's own and the shared", (tester) async {
      await _pump(tester, who: V3CalendarWho.viewer);
      expect(_text('2 left today · 11 jobs at home'), findsOneWidget);
      expect(find.byKey(V3RoutinesFoot.stopKey('re_walk')), findsNothing);
    });

    testWidgets("Ancy's view: Ancy's own and the shared", (tester) async {
      await _pump(tester, who: V3CalendarWho.partner);
      expect(_text('3 left today · 11 jobs at home'), findsOneWidget);
      expect(find.byKey(V3RoutinesFoot.stopKey('re_plants')), findsNothing);
    });

    testWidgets('Together shows both photos on a shared routine', (
      tester,
    ) async {
      await _pump(tester);
      V3AvatarStack stack(String id) => tester.widget<V3AvatarStack>(
        find.descendant(
          of: find.byKey(V3RoutinesFoot.stopKey(id)),
          matching: find.byType(V3AvatarStack),
        ),
      );
      expect(stack('re_coffee').people.length, 2);
      expect(stack('re_plants').people.single.name, 'Saba');
      expect(stack('re_pets_dinner').people.single.name, 'Ancy');
    });

    testWidgets('no routines: the empty words and + New routine', (
      tester,
    ) async {
      await _pump(tester, sources: manyRoutinesSources(0));
      expect(find.byKey(V3RoutinesFoot.emptyKey), findsOneWidget);
      expect(find.text('No routines yet'), findsOneWidget);
      expect(find.byKey(V3RoutinesFoot.addKey), findsOneWidget);
    });

    testWidgets('11 routines scroll sideways', (tester) async {
      await _pump(
        tester,
        sources: manyRoutinesSources(11),
        now: routinesFootNow(5),
      );
      expect(_text('11 left today · 11 jobs at home'), findsOneWidget);
      expect(_scroll(tester), 0);
      await tester.drag(
        find.byKey(V3RoutinesFoot.lineKey),
        const Offset(-600, 0),
      );
      await tester.pumpAndSettle();
      expect(_scroll(tester), greaterThan(0));
      await tester.drag(
        find.byKey(V3RoutinesFoot.lineKey),
        const Offset(-4000, 0),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(V3RoutinesFoot.addKey)).left,
        lessThan(393),
      );
    });

    testWidgets('another day has no Routines section', (tester) async {
      await _pump(tester);
      await tester.tap(
        find.byKey(V3CalendarDayPage.dayKey(DateTime.utc(2026, 10, 22))),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3CalendarDayPage.routinesFootKey), findsNothing);
    });
  });

  group('accessibility', () {
    testWidgets('each stop reads time, name, owner, state', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);
      expect(
        tester
            .getSemantics(find.byKey(V3RoutinesFoot.stopKey('re_coffee')))
            .label,
        '6 AM, Coffee together, Together, done',
      );
      expect(
        tester
            .getSemantics(find.byKey(V3RoutinesFoot.stopKey('re_pets_dinner')))
            .label,
        "6:35 PM, Lyla and Cabo's dinner, Ancy's, next",
      );
      expect(
        tester
            .getSemantics(find.byKey(V3RoutinesFoot.stopKey('re_plants')))
            .label,
        '7:30 AM, Water the plants, Yours, later',
      );
      expect(find.bySemanticsLabel("Today's routines"), findsOneWidget);
      handle.dispose();
    });

    testWidgets('200% on 320 x 568 lays out', (tester) async {
      await _pump(tester, size: const Size(320, 568), textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.byKey(V3RoutinesFoot.lineKey),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(V3CalendarDayPage.pageKey),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byKey(V3RoutinesFoot.stopKey('re_coffee'))).width,
        2 * V3RoutinesFoot.step,
      );
    });
  });
}
