import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_edit_sheets.dart';
import 'package:cove/v3/home/v3_home_layout_controller.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/free_together_widget.dart';
import 'package:cove/v3/home/widgets/routines_widget.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/free_together.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

// V3.12j: the Routines and Free together Home widgets (change 18, Figma
// 692:12912 / 692:12913).

const _me = 'user_saba';
const _her = 'user_ancy';
const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');
const _people = V3TimePeople(viewerId: _me, partnerId: _her, partnerName: 'Ancy');
const _utc = CoveTimeZone.fixed(Duration.zero);
const _everyDay = '[1,2,3,4,5,6,7]';

/// Wednesday 21 October 2026 (the frames' today), in UTC wall time.
DateTime _at(int day, int h, [int m = 0]) => DateTime.utc(2026, 10, day, h, m);

final _created = DateTime.utc(2026, 9, 1);

class _Src {
  final routines = <LocalRoutine>[];
  final events = <LocalRoutineEvent>[];
  final plans = <LocalCalendarEvent>[];
  final ticks = <LocalRoutineTick>[];

  void routine(
    String id,
    String title,
    int start, {
    String owner = 'both',
    String frequency = 'daily',
    String days = _everyDay,
    int takes = 20,
  }) {
    routines.add(LocalRoutine(
      id: 'r_$id',
      homeId: 'h',
      name: title,
      daysJson: days,
      createdAt: _created,
    ));
    events.add(LocalRoutineEvent(
      id: id,
      routineId: 'r_$id',
      homeId: 'h',
      title: title,
      startMinutes: start,
      endMinutes: start + takes,
      createdAt: _created,
      owner: owner,
      frequency: frequency,
      showOnCalendar: true,
      isActive: true,
    ));
  }

  void plan(String id, DateTime s, DateTime e) => plans.add(LocalCalendarEvent(
        id: id,
        homeId: 'h',
        title: 'Plan $id',
        startTime: s,
        endTime: e,
        isAllDay: false,
        createdAt: _created,
        createdBy: _me,
        owner: 'both',
      ));

  void tick(String id, String date) => ticks.add(LocalRoutineTick(
        homeId: 'h',
        routineEventId: id,
        date: date,
        memberId: _me,
        doneAt: _created,
      ));

  V3TimeSources get sources => V3TimeSources(
        plans: plans,
        routines: routines,
        routineEvents: events,
        ticks: ticks,
      );
}

/// Through the Time page's own "Routines today" rule.
V3RoutinesWidgetData _routines(_Src s, DateTime now) {
  final page = computeTimePage(sources: s.sources, people: _people, now: now, zone: _utc);
  return buildRoutinesWidgetData(
    hasRoutines: s.events.isNotEmpty,
    left: page.routinesLeft,
    doneToday: page.routinesDoneToday,
    nowMinute: page.nowMinute,
    viewer: _saba,
    partner: _ancy,
    partnerName: 'Ancy',
  );
}

V3FreeTogetherWidgetData _free(_Src s, DateTime now) =>
    buildFreeTogetherWidgetData(sources: s.sources, now: now, zone: _utc);

Widget _at171(Widget child, {double textScale = 1, bool use24 = false}) => MediaQuery(
      data: MediaQueryData(
        size: const Size(393, 852),
        alwaysUse24HourFormat: use24,
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true,
      ),
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        home: Scaffold(
          backgroundColor: V3Colors.bg,
          body: SingleChildScrollView(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 171, child: child),
            ),
          ),
        ),
      ),
    );

V3RoutinesWidgetData _dinner() {
  final s = _Src()..routine('dinner', "Lyla and Cabo's dinner", 18 * 60 + 35, owner: _her);
  for (final t in [19 * 60, 20 * 60, 21 * 60]) {
    s.routine('r$t', 'Job $t', t);
  }
  return _routines(s, _at(21, 18, 30));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  group('Routines data', () {
    test('no routine at all: the no-data words (PROPOSED)', () {
      final d = _routines(_Src(), _at(21, 18, 30));
      expect(d.hasRoutines, isFalse);
      expect(d.line, 'Nothing set up yet');
      expect(d.label, 'Add a routine');
      expect(d.hasNext, isFalse);
    });

    test('none left: all ticked done today', () {
      final s = _Src()
        ..routine('a', 'Coffee', 6 * 60)
        ..tick('a', '2026-10-21');
      final d = _routines(s, _at(21, 18, 30));
      expect(d.left, 0);
      expect(d.line, 'All done today');
      expect(d.label, isNull);
    });

    test('none today: a Sunday routine on a Wednesday', () {
      final s = _Src()..routine('meals', "Plan the week's meals", 18 * 60, frequency: 'weekly', days: '[7]');
      final d = _routines(s, _at(21, 9));
      expect(d.line, '0 left today');
      expect(d.label, 'See all routines');
    });

    test('one left', () {
      final s = _Src()
        ..routine('a', 'Coffee', 6 * 60)
        ..routine('b', 'Dinner', 20 * 60)
        ..tick('a', '2026-10-21');
      final d = _routines(s, _at(21, 18, 30));
      expect(d.line, '1 left today');
      expect(d.nextTitle, 'Dinner');
      expect((d.timeMain, d.timePeriod), ('8:00', 'PM'));
    });

    test('several: the next one ahead of now; earlier ones not done still count', () {
      final s = _Src()
        ..routine('a', 'Coffee', 6 * 60)
        ..routine('dinner', "Lyla and Cabo's dinner", 18 * 60 + 35, owner: _her)
        ..routine('b', 'Dinner', 20 * 60)
        ..routine('c', 'Walk', 21 * 60, owner: _me);
      final d = _routines(s, _at(21, 18, 30));
      expect(d.line, '4 left today');
      expect(d.nextTitle, "Lyla and Cabo's dinner");
      expect((d.timeMain, d.timePeriod), ('6:35', 'PM'));
    });

    test('every one left is earlier than now: the earliest of them', () {
      final s = _Src()
        ..routine('a', 'Coffee', 6 * 60)
        ..routine('b', 'Plants', 7 * 60 + 5);
      final d = _routines(s, _at(21, 22));
      expect(d.left, 2);
      expect(d.nextTitle, 'Coffee');
      expect((d.timeMain, d.timePeriod), ('6:00', 'AM'));
    });

    test('across midnight: ticks belong to their day, the list resets', () {
      final s = _Src()
        ..routine('a', 'Coffee', 6 * 60)
        ..routine('b', 'Lights out', 22 * 60 + 30)
        ..tick('a', '2026-10-21')
        ..tick('b', '2026-10-21');
      final late = _routines(s, _at(21, 23, 59));
      expect(late.line, 'All done today');
      final after = _routines(s, _at(22, 0, 1));
      expect(after.line, '2 left today');
      expect(after.nextTitle, 'Coffee');
      expect((after.timeMain, after.timePeriod), ('6:00', 'AM'));
    });

    test('12-hour times with AM and PM', () {
      String at(int minute) {
        final s = _Src()..routine('x', 'X', minute);
        final d = _routines(s, _at(21, 0, 0));
        return '${d.timeMain} ${d.timePeriod}';
      }

      expect(at(6 * 60 + 35), '6:35 AM');
      expect(at(18 * 60 + 35), '6:35 PM');
      expect(at(12 * 60), '12:00 PM');
      expect(at(15), '12:15 AM');
      expect(at(23 * 60 + 5), '11:05 PM');
    });

    test('the owner photo: yours, hers, both, unknown', () {
      List<String> owner(String o) {
        final s = _Src()..routine('x', 'X', 20 * 60, owner: o);
        return _routines(s, _at(21, 9)).ownerPeople.map((p) => p.name).toList();
      }

      expect(owner(_me), ['Saba']);
      expect(owner(_her), ['Ancy']);
      expect(owner('both'), ['Saba', 'Ancy']);
      expect(owner('someone_else'), isEmpty);
    });

    test('semantics: spelled out with the owner word', () {
      expect(
        _dinner().semanticLabel,
        "Routines: next, Lyla and Cabo's dinner at 6:35 PM, Ancy’s. 4 left today.",
      );
      expect(_routines(_Src(), _at(21, 9)).semanticLabel, 'Routines: nothing set up yet.');
    });
  });

  group('Free together data', () {
    test('nothing on the calendar: the no-data words (PROPOSED)', () {
      final d = _free(_Src(), _at(21, 18, 30));
      expect(d.hasCalendar, isFalse);
      expect(d.line, 'Add your plans');
      expect(d.big(), isNull);
      expect(d.label, 'Cove finds the gaps');
    });

    test('no window left today: the old reading (PROPOSED 2)', () {
      final s = _Src()..plan('p', _at(21, 18), _at(21, 23));
      final d = _free(s, _at(21, 18, 30));
      expect(d.line, 'Today · 0 gaps');
      expect(d.big(), '0 min');
      expect(d.hasWindow, isFalse);
      // Thursday to Sunday, 06:00 to 23:00 each.
      expect(d.weekMinutes, 4 * 17 * 60);
      expect(d.label, '68h this week');
    });

    test('a window that began before now keeps its real start', () {
      final s = _Src()..plan('p', _at(21, 20), _at(21, 23));
      final d = _free(s, _at(21, 18, 30));
      expect(d.big(), '6 AM to 8 PM');
      expect(d.line, 'Today · 1 gap');
    });

    test('several, all under 2 hours: "short"', () {
      final s = _Src()
        ..plan('m', _at(21, 6), _at(21, 19))
        ..plan('a', _at(21, 19, 30), _at(21, 19, 45))
        ..plan('b', _at(21, 20, 15), _at(21, 21))
        ..plan('c', _at(21, 22), _at(21, 23));
      final d = _free(s, _at(21, 18, 30));
      // 19:00 to 19:30 is shown; 19:45 to 20:15 and 21:00 to 22:00 follow.
      expect(d.windowsToday, [30, 30, 60]);
      expect(d.line, 'Today · 3 short gaps');
      expect(d.big(), '7 to 7:30 PM');
    });

    test('some 2 hours or more: no "short"', () {
      final s = _Src()
        ..plan('m', _at(21, 6), _at(21, 12))
        ..plan('a', _at(21, 15), _at(21, 16))
        ..plan('b', _at(21, 16, 30), _at(21, 23));
      final d = _free(s, _at(21, 12));
      expect(d.windowsToday, [180, 30]);
      expect(d.line, 'Today · 2 gaps');
      expect(d.big(), '12 to 3 PM');
    });

    test('the week total: today from now plus each day to Sunday', () {
      final s = _Src()
        ..plan('a', _at(21, 19), _at(21, 19, 45))
        ..plan('b', _at(21, 20, 15), _at(21, 21))
        ..plan('c', _at(21, 22), _at(21, 23))
        ..plan('fri', _at(23, 6), _at(23, 18));
      final d = _free(s, _at(21, 18, 30));
      // Today 2h; Thu 17h; Fri 5h; Sat 17h; Sun 17h.
      expect(d.weekMinutes, 120 + 17 * 60 + 5 * 60 + 17 * 60 + 17 * 60);
      expect(d.label, '58h this week');
    });

    test('across a week boundary: Sunday counts only Sunday; Monday starts a new week', () {
      final s = _Src()..plan('p', _at(1, 9), _at(1, 10));
      final sunday = _free(s, DateTime.utc(2026, 10, 25, 22));
      expect(sunday.weekMinutes, 60);
      expect(sunday.label, '1h this week');
      final monday = _free(s, DateTime.utc(2026, 10, 26, 0, 30));
      expect(monday.weekMinutes, 7 * 17 * 60);
      expect(monday.label, '119h this week');
    });

    test('the same rule as Home and the Time page: Lights out ends the day', () {
      final s = _Src()..routine('lo', 'Lights out', 22 * 60, takes: 30);
      final now = _at(21, 18, 30);
      final d = _free(s, now);
      final shared = computeFreeTogether(
        now: now,
        routines: [
          for (final e in s.events)
            RoutineInput.fromRows(e, parent: s.routines.firstWhere((r) => r.id == e.routineId)),
        ],
        zone: _utc,
      );
      // The rule is untouched: from now, the shared rule has 18:31 to 22:00.
      expect(shared.today.windows.single.rawEndMinutes, 22 * 60);
      expect(d.endMinute, 22 * 60);
      expect(d.big(), '6 AM to 10 PM');
    });

    test('semantics: spelled out, the range in words', () {
      final s = _Src()
        ..plan('m', _at(21, 6), _at(21, 19))
        ..plan('a', _at(21, 19, 30), _at(21, 19, 45))
        ..plan('b', _at(21, 20, 15), _at(21, 21))
        ..plan('c', _at(21, 22), _at(21, 23));
      expect(
        _free(s, _at(21, 18, 30)).semanticLabel(),
        'Free together: today, 3 short gaps left, 7 PM to 7:30 PM. 70 hours this week.',
      );
    });
  });

  group('Free together: the current or next window (V3.21o)', () {
    // Busy 06:00 to 13:00 and 17:00 to 23:00: free 13:00 to 17:00.
    _Src afternoon() => _Src()
      ..plan('am', _at(21, 6), _at(21, 13))
      ..plan('pm', _at(21, 17), _at(21, 23));

    test('12:00, free 13:00 to 17:00: the range 1 to 5 PM', () {
      final d = _free(afternoon(), _at(21, 12));
      expect((d.startMinute, d.endMinute), (13 * 60, 17 * 60));
      expect(d.big(), '1 to 5 PM');
    });

    test('14:30, inside: still 1 to 5 PM (it does not shrink)', () {
      expect(_free(afternoon(), _at(21, 14, 30)).big(), '1 to 5 PM');
      expect(_free(afternoon(), DateTime.utc(2026, 10, 21, 16, 59, 59)).big(), '1 to 5 PM');
    });

    test('17:00, event to 18:00 and another at 21:00: 6 to 9 PM', () {
      final s = _Src()
        ..plan('am', _at(21, 6), _at(21, 13))
        ..plan('e1', _at(21, 17), _at(21, 18))
        ..plan('e2', _at(21, 21), _at(21, 23));
      final d = _free(s, _at(21, 17));
      expect(d.big(), '6 to 9 PM');
      expect(d.line, 'Today · 1 gap');
    });

    test('the boundary minute: one window up to the end, the next from it', () {
      final s = _Src()
        ..plan('am', _at(21, 6), _at(21, 13))
        ..plan('e1', _at(21, 17), _at(21, 18))
        ..plan('e2', _at(21, 21), _at(21, 23));
      String at(int h, int m, int sec) =>
          _free(s, DateTime.utc(2026, 10, 21, h, m, sec)).big()!;
      expect(at(16, 59, 59), '1 to 5 PM');
      expect(at(17, 0, 0), '6 to 9 PM');
      expect(at(17, 0, 1), '6 to 9 PM');
    });

    test('a window under 30 minutes is skipped', () {
      final s = _Src()
        ..plan('am', _at(21, 6), _at(21, 13))
        ..plan('b', _at(21, 13, 20), _at(21, 15))
        ..plan('c', _at(21, 16), _at(21, 23));
      expect(_free(s, _at(21, 12)).big(), '3 to 4 PM');
    });

    test('all-day plans do not block', () {
      final s = afternoon()
        ..plans.add(LocalCalendarEvent(
          id: 'bday',
          homeId: 'h',
          title: 'Birthday',
          startTime: _at(21, 0),
          endTime: _at(22, 0),
          isAllDay: true,
          createdAt: _created,
          createdBy: _me,
          owner: 'both',
        ));
      expect(_free(s, _at(21, 12)).big(), '1 to 5 PM');
    });

    test('one person’s routine blocks together', () {
      final s = afternoon()..routine('gym', 'Gym', 14 * 60, owner: _her, takes: 60);
      final d = _free(s, _at(21, 12));
      expect(d.big(), '1 to 2 PM');
      expect(d.windowsToday, [60, 120]);
    });

    test('Lights out ends the day', () {
      final s = _Src()
        ..plan('am', _at(21, 6), _at(21, 19))
        ..routine('lo', 'Lights out', 21 * 60 + 30, takes: 30);
      expect(_free(s, _at(21, 18)).big(), '7 to 9:30 PM');
      final late = _free(s, _at(21, 21, 45));
      expect(late.hasWindow, isFalse);
      expect(late.big(), '0 min');
    });

    test('a start between five-minute marks rounds up, as before', () {
      final s = _Src()
        ..plan('am', _at(21, 6), _at(21, 13, 2))
        ..plan('pm', _at(21, 17), _at(21, 23));
      expect(_free(s, _at(21, 12)).big(), '1:05 to 5 PM');
    });

    test('no windows left; no calendar', () {
      expect(_free(afternoon(), _at(21, 17, 30)).big(), '0 min');
      expect(_free(afternoon(), _at(21, 17, 30)).line, 'Today · 0 gaps');
      expect(_free(_Src(), _at(21, 12)).line, 'Add your plans');
    });

    test('24 hour phone', () {
      final d = _free(afternoon(), _at(21, 12));
      expect(d.big(use24Hour: true), '13:00 to 17:00');
      expect(d.semanticLabel(use24Hour: true), contains('13:00 to 17:00'));
    });

    test('daylight-saving day: wall times, whole lengths', () {
      // 25 Oct 2026, Europe-style fall back at 03:00 wall (UTC+2 to UTC+1).
      final zone = _DstZone();
      final s = _Src()
        ..plan('am', DateTime.utc(2026, 10, 25, 4), DateTime.utc(2026, 10, 25, 11))
        ..plan('pm', DateTime.utc(2026, 10, 25, 15), DateTime.utc(2026, 10, 25, 22));
      // Wall: busy 05:00 to 12:00 and 16:00 to 23:00; free 12:00 to 16:00.
      final d = buildFreeTogetherWidgetData(
        sources: s.sources,
        now: DateTime.utc(2026, 10, 25, 12),
        zone: zone,
      );
      expect(d.big(), '12 to 4 PM');
      expect(d.windowsToday, [240]);
    });
  });

  group('Routines widget', () {
    testWidgets('time, line, label, owner photo; tap opens; 48 target', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(_at171(V3RoutinesWidget(data: _dinner(), onTap: () => taps++)));
      expect(find.text('ROUTINES'), findsOneWidget);
      expect(find.textContaining('6:35', findRichText: true), findsOneWidget);
      expect(find.text("LYLA AND CABO'S DINNER"), findsOneWidget);
      expect(find.byKey(V3RoutinesWidget.ownerKey), findsOneWidget);
      expect(
        find.bySemanticsLabel("Routines: next, Lyla and Cabo's dinner at 6:35 PM, Ancy’s. 4 left today."),
        findsOneWidget,
      );
      await tester.tap(find.byKey(V3RoutinesWidget.cardKey));
      expect(taps, 1);
      final size = tester.getSize(find.byKey(V3RoutinesWidget.cardKey));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      handle.dispose();
    });

    testWidgets('all done: a check with words, no owner photo', (tester) async {
      final s = _Src()
        ..routine('a', 'Coffee', 6 * 60)
        ..tick('a', '2026-10-21');
      await tester.pumpWidget(_at171(V3RoutinesWidget(data: _routines(s, _at(21, 18)), onTap: () {})));
      expect(find.byKey(V3RoutinesWidget.doneKey), findsOneWidget);
      expect(find.text('All done today', findRichText: true), findsOneWidget);
      expect(find.byKey(V3RoutinesWidget.ownerKey), findsNothing);
    });

    testWidgets('loading and text at 200 percent', (tester) async {
      await tester.pumpWidget(_at171(V3RoutinesWidget(data: null, onTap: () {})));
      expect(find.text('ROUTINES'), findsOneWidget);
      await tester.pumpWidget(_at171(V3RoutinesWidget(data: _dinner(), onTap: () {}), textScale: 2));
      expect(tester.takeException(), isNull);
      expect(find.text("LYLA AND CABO'S DINNER"), findsOneWidget);
    });
  });

  group('Free together widget', () {
    final s = _Src()
      ..plan('m', _at(21, 6), _at(21, 19))
      ..plan('a', _at(21, 19, 30), _at(21, 19, 45))
      ..plan('b', _at(21, 20, 15), _at(21, 21))
      ..plan('c', _at(21, 22), _at(21, 23));
    final afternoon = _Src()
      ..plan('am', _at(21, 6), _at(21, 13))
      ..plan('pm', _at(21, 17), _at(21, 23));

    testWidgets('line, range, label; tap opens; 48 target', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(_at171(V3FreeTogetherWidget(data: _free(s, _at(21, 18, 30)), onTap: () => taps++)));
      expect(find.text('FREE TOGETHER'), findsOneWidget);
      expect(find.text('Today · 3 short gaps', findRichText: true), findsOneWidget);
      expect(find.text('7 to 7:30 PM', findRichText: true), findsOneWidget);
      expect(find.text('70H THIS WEEK'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Free together: today, 3 short gaps')), findsOneWidget);
      await tester.tap(find.byKey(V3FreeTogetherWidget.cardKey));
      expect(taps, 1);
      expect(tester.getSize(find.byKey(V3FreeTogetherWidget.cardKey)).height, greaterThanOrEqualTo(48));
      handle.dispose();
    });

    testWidgets('loading, no data, and text at 200 percent', (tester) async {
      await tester.pumpWidget(_at171(V3FreeTogetherWidget(data: null, onTap: () {})));
      expect(find.text('FREE TOGETHER'), findsOneWidget);
      await tester.pumpWidget(_at171(V3FreeTogetherWidget(data: _free(_Src(), _at(21, 9)), onTap: () {})));
      expect(find.text('COVE FINDS THE GAPS'), findsOneWidget);
      await tester.pumpWidget(_at171(
        V3FreeTogetherWidget(data: _free(s, _at(21, 18, 30)), onTap: () {}),
        textScale: 2,
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('70H THIS WEEK'), findsOneWidget);
    });

    testWidgets('24 hour phone and the screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _at171(V3FreeTogetherWidget(data: _free(afternoon, _at(21, 12)), onTap: () {}), use24: true),
      );
      expect(find.text('13:00 to 17:00', findRichText: true), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('13:00 to 17:00')), findsOneWidget);
      await tester.pumpWidget(_at171(V3FreeTogetherWidget(data: _free(afternoon, _at(21, 12)), onTap: () {})));
      expect(find.bySemanticsLabel(RegExp('1 PM to 5 PM')), findsOneWidget);
      handle.dispose();
    });

    for (final width in [320.0, 393.0]) {
      testWidgets('a long range at ${width.toInt()} wide and 200 percent: no clipping', (tester) async {
        final long = _Src()
          ..plan('am', _at(21, 6), _at(21, 10, 30))
          ..plan('pm', _at(21, 12, 30), _at(21, 23));
        final data = _free(long, _at(21, 9));
        expect(data.big(), '10:30 AM to 12:30 PM');
        tester.view.physicalSize = Size(width, 852);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        for (final scale in [1.0, 2.0]) {
          await tester.pumpWidget(MediaQuery(
            data: MediaQueryData(size: Size(width, 852), textScaler: TextScaler.linear(scale)),
            child: MaterialApp(
              theme: buildV3GoldenTheme(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(children: [
                      Expanded(child: V3FreeTogetherWidget(data: data, onTap: () {})),
                      const SizedBox(width: 11),
                      const Expanded(child: SizedBox()),
                    ]),
                  ),
                ),
              ),
            ),
          ));
          expect(tester.takeException(), isNull);
          final card = tester.getRect(find.byKey(V3FreeTogetherWidget.cardKey));
          final range = tester.getRect(find.text('10:30 AM to 12:30 PM', findRichText: true));
          expect(range.right, lessThanOrEqualTo(card.right));
          expect(range.bottom, lessThanOrEqualTo(card.bottom));
        }
      });
    }
  });

  group('Registry and Add a widget', () {
    V3HomeData homeData() => V3HomeData(
          viewer: _saba,
          partner: _ancy,
          headline: ('Free at 7:30.', 'Movie night?'),
          spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
          bills: const V3BillsWidgetData.empty(monthName: 'October'),
          nextPlan: V3NextPlanWidgetData(now: DateTime(2026, 10, 21, 18, 30)),
          todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
          documents: const V3DocumentsWidgetData(papers: 0),
          routines: _dinner(),
          freeTogether: const V3FreeTogetherWidgetData(
            hasCalendar: true,
            windowsToday: [60, 30, 45],
            weekMinutes: 23 * 60 + 10,
          ),
        );

    test('both are available, small, and not on Home by default', () {
      for (final k in [HomeWidgetKind.routines, HomeWidgetKind.freeTogether]) {
        final spec = HomeWidgetRegistry.specFor(k);
        expect(spec.isAvailable(homeData()), isTrue);
        expect(spec.size, HomeWidgetSize.half);
        expect(HomeWidgetRegistry.defaultOrder, isNot(contains(k)));
      }
      expect(HomeWidgetRegistry.specFor(HomeWidgetKind.routines).displayName, 'Routines');
      expect(HomeWidgetRegistry.specFor(HomeWidgetKind.freeTogether).displayName, 'Free together');
    });

    testWidgets('the sheet lists them: Routines beside Documents, Free together alone', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.binding.setSurfaceSize(const Size(393, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final data = homeData();
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(393, 1600), disableAnimations: true),
        child: MaterialApp(
          theme: buildV3GoldenTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
              child: V3AddWidgetSheet(
                data: data,
                addableKinds: const [
                  HomeWidgetKind.documents,
                  HomeWidgetKind.routines,
                  HomeWidgetKind.freeTogether,
                ],
                onAddWidget: (_) {},
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final docs = tester.getRect(find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.documents)));
      final routines = tester.getRect(find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.routines)));
      final free = tester.getRect(find.byKey(V3AddWidgetSheet.previewKey(HomeWidgetKind.freeTogether)));
      expect(routines.top, docs.top);
      expect(routines.left - docs.right, 11);
      expect(routines.width, 171);
      expect(free.top, greaterThan(routines.bottom));
      expect(free.left, docs.left);
      expect(find.bySemanticsLabel('Add Routines'), findsOneWidget);
      expect(find.bySemanticsLabel('Add Free together'), findsOneWidget);
      handle.dispose();
    });

    test('addable once, gone once placed', () {
      final data = homeData();
      final state = HomeLayoutState.defaults();
      expect(state.addableKindsFor(data), containsAll([HomeWidgetKind.routines, HomeWidgetKind.freeTogether]));
      final placed = state.copyWith(items: [
        ...state.items,
        HomeLayoutItem(kind: HomeWidgetKind.routines, size: HomeWidgetSize.half),
      ]);
      expect(placed.addableKindsFor(data), isNot(contains(HomeWidgetKind.routines)));
      expect(placed.visibleKindsFor(data).last, HomeWidgetKind.routines);
    });
  });

  group('Privacy', () {
    test('only a routine name, time and owner reach the widget data', () {
      final d = _dinner();
      // The data class holds no notes, reminders, ticks by person or asks.
      expect(d.nextTitle, "Lyla and Cabo's dinner");
      expect(d.ownerPeople.single.name, 'Ancy');
    });

    test('the new files never log or send analytics', () {
      for (final path in [
        'lib/v3/home/v3_home_time_widgets_data.dart',
        'lib/v3/home/widgets/routines_widget.dart',
        'lib/v3/home/widgets/free_together_widget.dart',
      ]) {
        final src = File(path).readAsStringSync();
        for (final banned in ['debugPrint', 'print(', 'log(', 'analytics', 'Analytics', 'emit']) {
          expect(src.contains(banned), isFalse, reason: '$path contains $banned');
        }
      }
    });
  });
}

/// UTC+2 before 01:00 UTC on 25 Oct 2026, UTC+1 after (fall back).
class _DstZone extends CoveTimeZone {
  @override
  Duration offsetAt(DateTime instant) =>
      instant.toUtc().isBefore(DateTime.utc(2026, 10, 25, 1))
          ? const Duration(hours: 2)
          : const Duration(hours: 1);
}
