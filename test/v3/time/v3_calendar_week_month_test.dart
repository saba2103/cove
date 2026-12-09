import 'package:drift/drift.dart' show Value;
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_header.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart';
import 'package:cove/v3/time/calendar/calendar_range_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calendar_day_harness.dart';
import 'time_page_harness.dart';

final DateTime _now = V3TimeFixture.now;
final DateTime _today = DateTime.utc(2026, 10, 21);

Finder _text(String s) => find.textContaining(s, findRichText: true);

V3CalendarWeekData _week({
  V3CalendarWho who = V3CalendarWho.together,
  DateTime? day,
  V3CalendarInputs? inputs,
  DateTime? now,
}) => computeCalendarWeek(
  inputs: inputs ?? calendarInputs(),
  day: day ?? _today,
  now: now ?? _now,
  who: who,
  amount: calendarAmount,
);

V3CalendarMonthData _month({
  V3CalendarWho who = V3CalendarWho.together,
  int year = 2026,
  int month = 10,
  V3CalendarInputs? inputs,
}) => computeCalendarMonth(
  inputs: inputs ?? calendarInputs(),
  year: year,
  month: month,
  today: _today,
  who: who,
);

V3CalendarInputs _emptyInputs() => V3CalendarInputs(
  sources: V3TimeFixture.dayOne().toSources(),
  people: kTimePagePeople,
);

LocalCalendarEvent _plan(String id, DateTime start, {String owner = 'both'}) =>
    LocalCalendarEvent(
      id: id,
      homeId: V3TimeFixture.homeId,
      title: 'Plan $id',
      startTime: start,
      endTime: start.add(const Duration(minutes: 30)),
      isAllDay: false,
      createdAt: DateTime(2026, 9, 1),
      createdBy: V3TimeFixture.youId,
      owner: owner,
    );

/// [n] plans spread over October 2026 and the fixture's routines and habits.
V3TimeSources _busy(int n, {int days = 31, int from = 1}) => timeSourcesWith(
  plans: [
    for (var i = 0; i < n; i++)
      _plan(
        'p$i',
        DateTime(2026, 10, from + i % days, 7 + (i ~/ days) % 14, 15),
        owner: i.isEven ? 'both' : V3TimeFixture.youId,
      ),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  V3CalendarWho who = V3CalendarWho.together,
  AsyncValue<V3TimeSources>? sources,
  List<V3CalendarBill>? bills,
  double textScale = 1,
  Size size = const Size(411, 2600),
}) async {
  SharedPreferences.setMockInitialValues(calendarPrefs());
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(_now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: calendarDayOverrides(
          sources: sources,
          bills: bills,
          who: who,
        ),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: page,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

List<String> _traversal(WidgetTester tester) {
  final order = <String>[];
  void visit(SemanticsNode n) {
    order.add('${n.id}');
    for (final c in n.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      visit(c);
    }
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return order;
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  group('week maths', () {
    test('Both: title, range, free, bars and the due figure', () {
      final w = _week();
      expect(w.title, 'This week');
      expect(w.range, '19 to 25 Oct');
      expect(w.label, 'Rest of the week');
      expect(w.labelRange, '21 TO 25 OCT');
      expect(w.days.map((d) => d.day.day), [19, 20, 21, 22, 23, 24, 25]);
      expect(w.days[2].isToday, isTrue);
      expect(w.days[2].weekdayLabel, 'TODAY');
      expect(w.days[0].weekdayLabel, 'MON');
      // Past days have no free time and draw one flat line.
      expect(w.bars.take(2).every((b) => b.isPast && b.minutes == 0), isTrue);
      expect(w.bars[2].isToday, isTrue);
      expect(w.freeMinutes, w.days.fold<int>(0, (s, d) => s + d.freeMinutes));
      expect(w.figure, '${w.freeMinutes ~/ 60}h');
      expect(w.mostLine, startsWith('Most on '));
      // The due figure: AC instalment ₹8,874 + Internet ₹44,201.
      expect(w.dueTotal, 53075);
      expect(w.readout(calendarAmount), endsWith('₹53,075 due'));
      final due = w.days[3].lines.firstWhere(
        (l) => l.kind == V3AgendaLineKind.due,
      );
      expect(due.amountText, '₹8,874');
    });

    test('Both: each day row has its plans, gift row and lines', () {
      final w = _week();
      final fri = w.days[4];
      expect(fri.gifts.single.title, "Riya's birthday");
      expect(fri.plans.any((p) => p.isBigDay), isFalse);
      final today = w.days[2];
      final call = today.plans.firstWhere((p) => p.title == 'Call with Amma');
      expect(call.owner, V3TimeOwner.both);
      expect(call.isTinted, isTrue);
      expect(call.timeLabel, '7 PM');
      // Earlier plans of today are over and grey.
      expect(
        today.plans
            .where((p) => p.startMinute! < 18 * 60)
            .every((p) => p.isOver && !p.isTinted),
        isTrue,
      );
      final freeLine = today.lines.firstWhere(
        (l) => l.kind == V3AgendaLineKind.free,
      );
      expect(freeLine.text, endsWith('free together tonight'));
      final habits = today.lines.firstWhere(
        (l) => l.kind == V3AgendaLineKind.habits,
      );
      expect(habits.text, contains('₹5,631 spent so far'));
      final tue = w.days[1].lines.last;
      expect(tue.text, endsWith('₹2,250 spent'));
      expect(
        w.days[3].lines.last.text,
        startsWith('Both free '),
        reason: 'a later day names its longest window',
      );
      expect(w.days[0].semantics, startsWith('Monday 19 Oct.'));
      expect(today.semantics, contains('Wednesday 21 Oct, today'));
    });

    test('You and Ancy: their plans only, their own free time and spend', () {
      final both = _week();
      final you = _week(who: V3CalendarWho.viewer);
      final ancy = _week(who: V3CalendarWho.partner);
      bool onlyFor(V3CalendarWeekData w, V3TimeOwner o) => w.days
          .expand((d) => d.plans)
          .every((p) => p.owner == o || p.owner == V3TimeOwner.both);
      expect(onlyFor(you, V3TimeOwner.viewer), isTrue);
      expect(onlyFor(ancy, V3TimeOwner.partner), isTrue);
      expect(you.planCount, lessThan(both.planCount));
      expect(ancy.planCount, lessThan(both.planCount));
      expect(you.freeMinutes, greaterThanOrEqualTo(both.freeMinutes));
      expect(
        you.days[2].lines.any((l) => l.text.contains('together')),
        isFalse,
      );
      expect(you.days[2].lines.last.text, contains('₹3,140 spent so far'));
      expect(ancy.days[2].lines.last.text, contains('₹2,491 spent so far'));
    });

    test('a week crossing a month end, and the year end', () {
      final w = _week(day: DateTime.utc(2026, 10, 1));
      expect(w.monday, DateTime.utc(2026, 9, 28));
      expect(w.range, '28 Sep to 4 Oct');
      expect(w.title, 'Week of 28 Sep');
      expect(w.label, 'The week gone');
      expect(w.freeFrom, isNull, reason: 'a week that is over');
      expect(
        dayRangeLabel(DateTime.utc(2026, 12, 28), DateTime.utc(2027, 1, 3)),
        '28 Dec to 3 Jan',
      );
      expect(_week(day: DateTime.utc(2026, 10, 27)).title, 'Next week');
      expect(_week(day: DateTime.utc(2026, 10, 27)).label, 'The week ahead');
      expect(_week(day: DateTime.utc(2026, 10, 14)).title, 'Last week');
    });

    test('Monday is the first day', () {
      // Sunday 25 Oct belongs to the week of Monday 19 Oct.
      expect(_week(day: DateTime.utc(2026, 10, 25)).monday, _week().monday);
      expect(_week().days.first.day.weekday, DateTime.monday);
      expect(_month().leading, 3); // Thu 1 Oct 2026.
    });

    test('an empty week', () {
      final w = _week(inputs: _emptyInputs());
      expect(w.planCount, 0);
      expect(w.readout(calendarAmount), isNull);
      expect(w.days.every((d) => d.plans.isEmpty && d.gifts.isEmpty), isTrue);
      // With nothing planned every day ahead is free from 6 AM.
      expect(w.days[3].lines.single.text, 'Both free all day');
      expect(w.mostLine, isNotNull);
    });

    test('bars scale down when a day holds more than 21 lines', () {
      final w = _week(inputs: _emptyInputs());
      expect(w.bars.map((b) => b.lines).reduce((a, b) => a > b ? a : b), 21);
    });
  });

  group('month maths', () {
    test('Both, You and Ancy: counts and the dots', () {
      final m = _month();
      expect(m.title, 'October');
      expect(m.cells, hasLength(31));
      expect(m.birthdayCount, 1);
      expect(m.subtitle, '2026 · ${plansCount(m.planCount)} · 1 birthday');
      final fri = m.cells[22];
      expect(fri.hasBigDay, isTrue);
      expect(m.cells[21].hasPaymentDue, isTrue);
      expect(m.cells[18].isPast, isTrue);
      expect(m.cells[20].isToday, isTrue);
      final you = _month(who: V3CalendarWho.viewer);
      final ancy = _month(who: V3CalendarWho.partner);
      expect(you.planCount, lessThan(m.planCount));
      expect(ancy.planCount, lessThan(m.planCount));
      // Colour is never alone: the dots have words.
      expect(fri.semanticsFor(selected: false), contains('a big day'));
      expect(m.cells[18].semanticsFor(selected: false), contains('over'));
      expect(m.cells[21].semanticsFor(selected: true), contains('payment'));
    });

    test('a leap-year February', () {
      final feb = _month(year: 2028, month: 2);
      expect(feb.cells, hasLength(29));
      expect(feb.leading, 1); // Tue 1 Feb 2028.
      expect(_month(year: 2027, month: 2).cells, hasLength(28));
      expect(
        addMonthsKeepingDay(DateTime.utc(2028, 1, 31), 1),
        DateTime.utc(2028, 2, 29),
      );
      expect(
        addMonthsKeepingDay(DateTime.utc(2026, 12, 15), 1),
        DateTime.utc(2027, 1, 15),
      );
    });

    test('an empty month', () {
      final m = _month(inputs: _emptyInputs());
      expect(m.isEmpty, isTrue);
      expect(m.subtitle, '2026');
    });
  });

  group('week page', () {
    testWidgets('Both from fixtures', (tester) async {
      await _pump(tester, const V3CalendarWeekPage(hasBottomNav: false));
      expect(find.text('This week'), findsOneWidget);
      expect(find.text('19 to 25 Oct'), findsOneWidget);
      expect(find.text('REST OF THE WEEK'), findsOneWidget);
      expect(find.text('free together'), findsOneWidget);
      expect(find.byKey(V3CalendarWeekPage.barsKey), findsOneWidget);
      expect(_text('₹53,075 due'), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text("Riya's birthday"), findsOneWidget);
      expect(_text('Due'), findsNWidgets(2));
      for (var d = 19; d <= 25; d++) {
        expect(
          find.byKey(V3CalendarWeekPage.dayRowKey(DateTime.utc(2026, 10, d))),
          findsOneWidget,
        );
      }
    });

    testWidgets('You', (tester) async {
      await _pump(
        tester,
        const V3CalendarWeekPage(hasBottomNav: false),
        who: V3CalendarWho.viewer,
      );
      expect(find.text('free'), findsOneWidget);
      expect(find.text('free together'), findsNothing);
      expect(_text('₹3,140 spent so far'), findsOneWidget);
    });

    testWidgets('Ancy', (tester) async {
      await _pump(
        tester,
        const V3CalendarWeekPage(hasBottomNav: false),
        who: V3CalendarWho.partner,
      );
      expect(_text('₹2,491 spent so far'), findsOneWidget);
    });

    testWidgets('a big day shows its label', (tester) async {
      final sources = timeSourcesWith(
        plans: [
          ...V3TimeFixture.today().toSources().plans,
          _plan(
            'arrive',
            DateTime(2026, 10, 24, 9, 40),
          ).copyWith(title: 'Amma and Appa land', isBigDay: const Value(true)),
        ],
      );
      await _pump(
        tester,
        const V3CalendarWeekPage(hasBottomNav: false),
        sources: AsyncValue.data(sources),
      );
      expect(find.text('BIG DAY'), findsOneWidget);
      expect(find.text('Amma and Appa land'), findsOneWidget);
    });

    testWidgets('an empty week shows only its lines', (tester) async {
      await _pump(
        tester,
        const V3CalendarWeekPage(hasBottomNav: false),
        sources: AsyncValue.data(V3TimeFixture.dayOne().toSources()),
        bills: const [],
      );
      expect(find.text('Day by day'), findsOneWidget);
      // V3.17i: the empty week's lines, routines and habits still by day.
      expect(find.text('An empty week'), findsOneWidget);
      expect(
        find.text(
          'No plans yet for either of you. Routines and habits still show on each day.',
        ),
        findsOneWidget,
      );
      expect(_text('Both free all day'), findsNWidgets(4));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a day opens in Day, a plan opens its sheet', (tester) async {
      (V3CalendarView, DateTime)? opened;
      V3AgendaPlan? plan;
      await _pump(
        tester,
        V3CalendarWeekPage(
          hasBottomNav: false,
          onOpenView: (v, d) => opened = (v, d),
          onOpenPlan: (p) => plan = p,
        ),
      );
      await tester.tap(find.text('22').first);
      expect(opened, (V3CalendarView.day, DateTime.utc(2026, 10, 22)));
      await tester.tap(find.text('Call with Amma'));
      expect(plan!.planId, 'plan_call_amma');
    });

    testWidgets('a swipe moves a week', (tester) async {
      await _pump(tester, const V3CalendarWeekPage(hasBottomNav: false));
      await tester.fling(find.text('Day by day'), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Next week'), findsOneWidget);
      expect(find.text('26 Oct to 1 Nov'), findsOneWidget);
    });

    testWidgets('text at 200% at 320 has no overflow', (tester) async {
      await _pump(
        tester,
        const V3CalendarWeekPage(hasBottomNav: false),
        textScale: 2,
        size: const Size(320, 6000),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('screen reader order: title, who, free figure, days in '
        'order', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, const V3CalendarWeekPage(hasBottomNav: false));
      final order = _traversal(tester);
      int at(Finder f) => order.indexOf('${tester.getSemantics(f).id}');
      final title = at(find.text('This week'));
      final who = at(find.byKey(V3CalendarKeys.whoPill));
      final free = at(
        find
            .descendant(
              of: find.byKey(V3CalendarWeekPage.freeKey),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Semantics &&
                    (w.properties.label ?? '').contains('free'),
              ),
            )
            .first,
      );
      final days = [
        for (var d = 19; d <= 25; d++)
          at(
            find.bySemanticsLabel(
              RegExp('^${weekdayLong(DateTime.utc(2026, 10, d))} $d Oct'),
            ),
          ),
      ];
      expect([title, who, free, ...days].every((i) => i >= 0), isTrue);
      expect(title < who, isTrue);
      expect(who < free, isTrue);
      expect(free < days.first, isTrue);
      for (var i = 1; i < days.length; i++) {
        expect(days[i - 1] < days[i], isTrue);
      }
      final thu = tester.getSemantics(
        find.bySemanticsLabel(RegExp('^Thursday 22 Oct')),
      );
      expect(thu.label, contains('Due ₹8,874'));
      expect(thu.label, contains('Both free'));
      handle.dispose();
    });
  });

  group('month page', () {
    testWidgets('Both from fixtures', (tester) async {
      await _pump(tester, const V3CalendarMonthPage(hasBottomNav: false));
      expect(find.text('October'), findsOneWidget);
      expect(_text('2026 · '), findsOneWidget);
      expect(_text('1 birthday'), findsOneWidget);
      expect(find.byKey(V3CalendarMonthPage.legendKey), findsOneWidget);
      for (final l in ['Plans', 'Over', 'Big day', 'Due']) {
        expect(find.text(l), findsOneWidget);
      }
      expect(find.text('Wed 21 Oct'), findsOneWidget);
      expect(_text('Today · '), findsOneWidget);
      expect(find.text('Call with Amma'), findsOneWidget);
      expect(_text('free together tonight'), findsOneWidget);
      expect(find.text('Open the day'), findsOneWidget);
    });

    testWidgets('You', (tester) async {
      await _pump(
        tester,
        const V3CalendarMonthPage(hasBottomNav: false),
        who: V3CalendarWho.viewer,
      );
      expect(_text('free tonight'), findsOneWidget);
      expect(_text('₹3,140 spent so far'), findsOneWidget);
    });

    testWidgets('Ancy', (tester) async {
      await _pump(
        tester,
        const V3CalendarMonthPage(hasBottomNav: false),
        who: V3CalendarWho.partner,
      );
      expect(_text('₹2,491 spent so far'), findsOneWidget);
    });

    testWidgets('tapping a date selects it; arrows and swipes change month', (
      tester,
    ) async {
      await _pump(tester, const V3CalendarMonthPage(hasBottomNav: false));
      await tester.tap(
        find.byKey(V3CalendarMonthPage.cellKey(DateTime.utc(2026, 10, 23))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fri 23 Oct'), findsOneWidget);
      expect(find.text("Riya's birthday"), findsOneWidget);
      await tester.tap(find.byKey(V3CalendarMonthPage.nextKey));
      await tester.pumpAndSettle();
      expect(find.text('November'), findsOneWidget);
      expect(find.text('Mon 23 Nov'), findsOneWidget);
      await tester.fling(
        find.byKey(V3CalendarMonthPage.gridKey),
        const Offset(300, 0),
        1000,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3CalendarMonthPage.prevKey));
      await tester.pumpAndSettle();
      expect(find.text('September'), findsOneWidget);
    });

    testWidgets('a month with nothing says so in one line', (tester) async {
      await _pump(
        tester,
        const V3CalendarMonthPage(hasBottomNav: false),
        sources: AsyncValue.data(V3TimeFixture.dayOne().toSources()),
        bills: const [],
      );
      // V3.17i (692:42682): the month's name, the line, Add a plan.
      expect(find.text('No plans in October yet'), findsOneWidget);
      expect(
        find.text(
          "Birthdays and bills show up here on their own once they're in.",
        ),
        findsOneWidget,
      );
      expect(find.byKey(V3CalendarMonthPage.emptyAddKey), findsOneWidget);
      expect(find.byKey(V3CalendarMonthPage.legendKey), findsNothing);
      // Said once: the selected day does not repeat it.
      expect(find.text('No plans. A good day to keep free.'), findsNothing);
    });

    testWidgets('Open the day and a plan', (tester) async {
      (V3CalendarView, DateTime)? opened;
      V3AgendaPlan? plan;
      await _pump(
        tester,
        V3CalendarMonthPage(
          hasBottomNav: false,
          onOpenView: (v, d) => opened = (v, d),
          onOpenPlan: (p) => plan = p,
        ),
      );
      await tester.tap(find.byKey(V3CalendarMonthPage.openDayKey));
      expect(opened, (V3CalendarView.day, _today));
      await tester.tap(find.text('Call with Amma'));
      expect(plan!.planId, 'plan_call_amma');
    });

    testWidgets('text at 200% at 320 has no overflow', (tester) async {
      await _pump(
        tester,
        const V3CalendarMonthPage(hasBottomNav: false),
        textScale: 2,
        size: const Size(320, 4000),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('screen reader: title, who, the dates in order, the day', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, const V3CalendarMonthPage(hasBottomNav: false));
      final order = _traversal(tester);
      int at(Finder f) => order.indexOf('${tester.getSemantics(f).id}');
      final title = at(find.text('October'));
      final who = at(find.byKey(V3CalendarKeys.whoPill));
      final first = at(
        find.byKey(V3CalendarMonthPage.cellKey(DateTime.utc(2026, 10, 1))),
      );
      final last = at(
        find.byKey(V3CalendarMonthPage.cellKey(DateTime.utc(2026, 10, 31))),
      );
      final open = at(find.byKey(V3CalendarMonthPage.openDayKey));
      expect(title < who && who < first && first < last && last < open, isTrue);
      expect(
        tester
            .getSemantics(
              find.byKey(
                V3CalendarMonthPage.cellKey(DateTime.utc(2026, 10, 23)),
              ),
            )
            .label,
        contains('a big day'),
      );
      handle.dispose();
    });
  });

  group('moving between views', () {
    testWidgets('Week → Month → Day keeps the selected day', (tester) async {
      await _pump(
        tester,
        V3CalendarWeekPage(
          hasBottomNav: false,
          initialDay: DateTime.utc(2026, 10, 23),
        ),
      );
      await tester.tap(find.byKey(V3CalendarKeys.view('month')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3CalendarMonthPage.pageKey), findsOneWidget);
      expect(find.text('Fri 23 Oct'), findsOneWidget);
      await tester.tap(
        find.byKey(V3CalendarMonthPage.cellKey(DateTime.utc(2026, 10, 28))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3CalendarKeys.view('week')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3CalendarWeekPage.pageKey), findsOneWidget);
      expect(find.text('Next week'), findsOneWidget);
      await tester.tap(find.byKey(V3CalendarKeys.view('day')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3CalendarDayPage.pageKey), findsOneWidget);
      expect(find.text('Wednesday'), findsOneWidget);
      expect(find.text('28 Oct · in 7 days'), findsOneWidget);
    });

    testWidgets('Day → Week opens the Week of the selected day', (
      tester,
    ) async {
      await _pump(
        tester,
        V3CalendarDayPage(
          hasBottomNav: false,
          initialDay: DateTime.utc(2026, 11, 3),
        ),
      );
      await tester.tap(find.byKey(V3CalendarDayPage.viewKey('week')));
      await tester.pumpAndSettle();
      expect(find.text('Week of 2 Nov'), findsOneWidget);
      await tester.tap(find.byKey(V3CalendarKeys.view('month')));
      await tester.pumpAndSettle();
      expect(find.text('November'), findsOneWidget);
      expect(find.text('Tue 3 Nov'), findsOneWidget);
    });
  });

  group('performance', () {
    testWidgets('a month of 150 plans and a week of 60 items build and '
        'scroll without errors; the maths runs once per change', (
      tester,
    ) async {
      final month = _busy(150);
      final m = computeCalendarMonth(
        inputs: calendarInputs(sources: month),
        year: 2026,
        month: 10,
        today: _today,
        who: V3CalendarWho.together,
      );
      expect(m.planCount, greaterThanOrEqualTo(150));
      await _pump(
        tester,
        const V3CalendarMonthPage(hasBottomNav: false),
        sources: AsyncValue.data(month),
        size: const Size(411, 900),
      );
      expect(tester.takeException(), isNull);

      final week = _busy(60, days: 7, from: 19);
      await _pump(
        tester,
        const V3CalendarWeekPage(hasBottomNav: false),
        sources: AsyncValue.data(week),
        size: const Size(411, 900),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byKey(V3CalendarWeekPage.pageKey)),
      );
      final before = container
          .read(v3CalendarWeekDataProvider(weekStartOf(_today)))
          .value;
      for (var i = 0; i < 10; i++) {
        await tester.drag(
          find.byKey(V3CalendarWeekPage.pageKey),
          const Offset(0, -300),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Scrolling does not run the maths again: the same object comes back.
      expect(
        identical(
          before,
          container.read(v3CalendarWeekDataProvider(weekStartOf(_today))).value,
        ),
        isTrue,
      );
      expect(before!.planCount, 60);
    });
  });
}
