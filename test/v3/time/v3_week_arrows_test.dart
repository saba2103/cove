import 'package:clock/clock.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart'
    show calendarAmount;
import 'package:cove/v3/time/calendar/calendar_range_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calendar_day_harness.dart';
import 'week_arrows_harness.dart';

// V3.17d (entries 54 and 76): ‹ › on the label row, the week ahead and the
// week gone.

V3CalendarWeekData _week(
  DateTime day, {
  V3CalendarWho who = V3CalendarWho.together,
  V3TimeSources? sources,
}) => computeCalendarWeek(
  inputs: calendarInputs(sources: sources ?? weekSources()),
  day: day,
  now: V3TimeFixture.now,
  who: who,
  amount: calendarAmount,
);

Future<void> _pump(
  WidgetTester tester, {
  DateTime? day,
  V3CalendarWho who = V3CalendarWho.together,
  V3TimeSources? sources,
  double textScale = 1,
  Size size = const Size(393, 2400),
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
          sources: AsyncValue.data(sources ?? weekSources()),
        ),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: V3CalendarWeekPage(hasBottomNav: false, initialDay: day),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Finder _text(String s) => find.textContaining(s, findRichText: true);

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  group('labels', () {
    test('this week, next week, last week', () {
      final now = _week(DateTime.utc(2026, 10, 21));
      expect(now.label, 'Rest of the week');
      expect(now.labelRange, '21 TO 25 OCT');
      expect(now.subtitle, '19 to 25 Oct');
      final ahead = _week(DateTime.utc(2026, 10, 26));
      expect(ahead.title, 'Next week');
      expect(ahead.label, 'The week ahead');
      expect(ahead.labelRange, '26 OCT TO 1 NOV');
      expect(ahead.subtitle, '26 Oct to 1 Nov');
      final gone = _week(DateTime.utc(2026, 10, 12));
      expect(gone.title, 'Last week');
      expect(gone.label, 'The week gone');
      expect(gone.labelRange, '12 OCT TO 18 OCT');
      expect(gone.subtitle, '12 Oct to 18 Oct');
    });

    test('a year end', () {
      final w = _week(DateTime.utc(2026, 12, 30));
      expect(w.monday, DateTime.utc(2026, 12, 28));
      expect(w.labelRange, '28 DEC TO 3 JAN');
      expect(w.label, 'The week ahead');
    });
  });

  group('the week ahead', () {
    test('Together: free evenings from the fixture', () {
      final w = _week(kWeekAhead);
      // 5 to 10 PM less Dinner (8 to 8:30): 4h 30 min an evening; Tuesday
      // has Movie night from 8 PM, Friday Dinner at Riya's all evening.
      expect(w.days.map((d) => d.eveningFreeMinutes), [
        270,
        180,
        270,
        270,
        0,
        270,
        270,
      ]);
      expect(w.eveningsTitle, '25 h in 6 evenings');
      expect(
        w.eveningsLine,
        'Mon, Tue, Wed, Thu, Sat and Sun evenings are open for both of you.',
      );
    });

    test('Saba and Ancy: the same evenings, without "both of you"', () {
      for (final who in [V3CalendarWho.viewer, V3CalendarWho.partner]) {
        final w = _week(kWeekAhead, who: who);
        expect(w.eveningsTitle, '25 h in 6 evenings');
        expect(w.eveningsLine, endsWith('evenings are open.'));
      }
    });

    test('an empty week: every evening free', () {
      final w = _week(kWeekAhead, sources: weekSources(withPlans: false));
      expect(w.planCount, 0);
      expect(w.eveningsTitle, '31 h in 7 evenings');
    });

    test('one free evening', () {
      final w = _week(kWeekAhead);
      final one = V3CalendarWeekData(
        monday: w.monday,
        today: w.today,
        who: w.who,
        days: [
          for (final d in w.days)
            V3AgendaDay(
              day: d.day,
              isToday: false,
              isPast: false,
              gifts: d.gifts,
              plans: d.plans,
              lines: d.lines,
              freeMinutes: d.freeMinutes,
              due: d.due,
              eveningFreeMinutes: d.day.weekday == DateTime.saturday ? 45 : 0,
            ),
        ],
        bars: w.bars,
      );
      expect(one.eveningsTitle, '45 min in 1 evening');
      expect(one.eveningsLine, 'Sat evening is open for both of you.');
    });
  });

  group('the week gone', () {
    test('Together: plans, habits and routines done of those due', () {
      final w = _week(kWeekGone).went;
      expect((w.plans, w.plansDone), (3, 3));
      expect((w.habits, w.habitsDone), (35, 32));
      expect((w.routines, w.routinesDone), (28, 27));
      expect(w.done, 62);
      expect(w.ofLine, 'of 66 done');
      expect(w.counts, 'Plans 3 of 3 · habits 32 of 35 · routines 27 of 28.');
    });

    test('Saba: own habits and routines, own and shared plans', () {
      final w = _week(kWeekGone, who: V3CalendarWho.viewer).went;
      expect((w.plans, w.habits, w.routines), (2, 28, 21));
      expect((w.done, w.total), (47, 51));
    });

    test('Ancy: Ancy’s habits and routines and the shared plans', () {
      final w = _week(kWeekGone, who: V3CalendarWho.partner).went;
      expect((w.plans, w.habits, w.routines), (2, 7, 28));
      expect((w.done, w.total), (36, 37));
    });

    test('this week and a week ahead have nothing gone', () {
      expect(_week(kWeekAhead).went.isEmpty, isTrue);
    });
  });

  group('page', () {
    testWidgets('the header has no week links; arrows on the label row', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.text('This week'), findsOneWidget);
      expect(find.text('REST OF THE WEEK'), findsOneWidget);
      expect(find.text('21 TO 25 OCT'), findsOneWidget);
      expect(find.text('Last week'), findsNothing);
      expect(find.text('Next week'), findsNothing);
      expect(find.byKey(V3CalendarWeekPage.barsKey), findsOneWidget);
      expect(find.text('Day by day'), findsOneWidget);
      for (final k in [
        V3CalendarWeekPage.prevKey,
        V3CalendarWeekPage.nextKey,
      ]) {
        final s = tester.getSize(find.byKey(k));
        expect(s.width, greaterThanOrEqualTo(44));
        expect(s.height, greaterThanOrEqualTo(44));
      }
      // The two glyphs sit 16 apart (centres 32 apart).
      final icons = find.descendant(
        of: find.byKey(V3CalendarWeekPage.labelRowKey),
        matching: find.byType(Center),
      );
      final a = tester.getCenter(icons.at(0));
      final b = tester.getCenter(icons.at(1));
      expect(b.dx - a.dx, 32);
    });

    testWidgets('next week, then back to this week', (tester) async {
      await _pump(tester);
      await _tap(tester, V3CalendarWeekPage.nextKey);
      expect(find.text('Next week'), findsOneWidget);
      expect(find.text('26 Oct to 1 Nov'), findsOneWidget);
      expect(find.text('THE WEEK AHEAD'), findsOneWidget);
      expect(find.text('26 OCT TO 1 NOV'), findsOneWidget);
      expect(find.text('FREE TOGETHER'), findsOneWidget);
      expect(_text('25 h in 6 evenings'), findsOneWidget);
      expect(find.byKey(V3CalendarWeekPage.barsKey), findsNothing);
      expect(find.text('Day by day'), findsNothing);
      expect(find.text('Movie night'), findsOneWidget);
      expect(find.text('Free'), findsNWidgets(4));
      await _tap(tester, V3CalendarWeekPage.prevKey);
      expect(find.text('This week'), findsOneWidget);
      expect(find.text('REST OF THE WEEK'), findsOneWidget);
    });

    testWidgets('last week: the done card and Nothing planned', (tester) async {
      await _pump(tester);
      await _tap(tester, V3CalendarWeekPage.prevKey);
      expect(find.text('Last week'), findsOneWidget);
      expect(find.text('12 Oct to 18 Oct'), findsOneWidget);
      expect(find.text('THE WEEK GONE'), findsOneWidget);
      expect(find.text('HOW THE WEEK WENT'), findsOneWidget);
      expect(find.text('62'), findsOneWidget);
      expect(_text('of 66 done'), findsOneWidget);
      expect(find.text('Nothing planned'), findsNWidgets(4));
      expect(find.text('Vet for Cabo'), findsOneWidget);
      expect(_text('%'), findsNothing);
    });

    testWidgets('a month end and a year end, both ways', (tester) async {
      await _pump(tester, day: DateTime(2026, 12, 21));
      expect(find.text('21 Dec to 27 Dec'), findsOneWidget);
      await _tap(tester, V3CalendarWeekPage.nextKey);
      expect(find.text('Week of 28 Dec'), findsOneWidget);
      expect(find.text('28 DEC TO 3 JAN'), findsOneWidget);
      await _tap(tester, V3CalendarWeekPage.nextKey);
      expect(find.text('4 JAN TO 10 JAN'), findsOneWidget);
      await _tap(tester, V3CalendarWeekPage.prevKey);
      await _tap(tester, V3CalendarWeekPage.prevKey);
      expect(find.text('21 DEC TO 27 DEC'), findsOneWidget);
    });

    testWidgets('a month end, from a week gone', (tester) async {
      await _pump(tester, day: DateTime(2026, 9, 21));
      await _tap(tester, V3CalendarWeekPage.nextKey);
      expect(find.text('28 SEP TO 4 OCT'), findsOneWidget);
      expect(find.text('THE WEEK GONE'), findsOneWidget);
    });

    testWidgets('Ancy’s view: the week gone counts Ancy', (tester) async {
      await _pump(tester, day: kWeekGone, who: V3CalendarWho.partner);
      expect(find.text('36'), findsOneWidget);
      expect(_text('of 37 done'), findsOneWidget);
      expect(find.text('Vet for Cabo'), findsNothing);
      expect(find.text('Team dinner'), findsOneWidget);
    });

    testWidgets('Saba’s view: the week ahead says Free', (tester) async {
      await _pump(tester, day: kWeekAhead, who: V3CalendarWho.viewer);
      expect(find.text('FREE'), findsOneWidget);
      expect(find.text('FREE TOGETHER'), findsNothing);
    });

    testWidgets('an empty week ahead: the empty week lines (V3.17i)', (
      tester,
    ) async {
      await _pump(
        tester,
        day: kWeekAhead,
        sources: weekSources(withPlans: false),
      );
      // 692:42666: the block says it once, not "Free" seven times.
      expect(find.text('Free'), findsNothing);
      expect(find.text('An empty week'), findsOneWidget);
      expect(_text('31 h in 7 evenings'), findsNothing);
    });

    testWidgets('the arrows have labels and step the week', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);
      expect(find.bySemanticsLabel('Last week'), findsOneWidget);
      expect(find.bySemanticsLabel('Next week'), findsOneWidget);
      tester.semantics.performAction(
        find.semantics.byLabel('Next week'),
        SemanticsAction.tap,
      );
      await tester.pumpAndSettle();
      expect(find.text('THE WEEK AHEAD'), findsOneWidget);
      handle.dispose();
    });

    for (final (name, day) in [
      ('this week', null),
      ('next week', kWeekAhead),
      ('last week', kWeekGone),
    ]) {
      testWidgets('200 percent on 320 x 568, $name: no overflow, the arrows '
          'stay on the label row', (tester) async {
        await _pump(tester, day: day, textScale: 2, size: const Size(320, 568));
        expect(tester.takeException(), isNull);
        final row = tester.getRect(find.byKey(V3CalendarWeekPage.labelRowKey));
        for (final k in [
          V3CalendarWeekPage.prevKey,
          V3CalendarWeekPage.nextKey,
        ]) {
          final r = tester.getRect(find.byKey(k));
          expect(row.contains(r.center), isTrue);
          expect(r.right, lessThanOrEqualTo(320));
        }
      });
    }
  });
}
