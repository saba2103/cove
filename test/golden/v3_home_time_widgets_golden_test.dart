import 'package:clock/clock.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_grid.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/free_together_widget.dart';
import 'package:cove/v3/home/widgets/routines_widget.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

// V3.12j: the Routines and Free together widgets at 171 wide in each state,
// and Home with all four new widgets at 393 and 320 (Figma 692:12912,
// 692:12913, 692:12858).

const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');
final _now = DateTime(2026, 10, 21, 18, 30);

V3RoutinesWidgetData _r(
  List<V3RoutineToday> left, {
  bool has = true,
  int done = 0,
  int now = 18 * 60 + 30,
}) =>
    buildRoutinesWidgetData(
      hasRoutines: has,
      left: left,
      doneToday: done,
      nowMinute: now,
      viewer: _saba,
      partner: _ancy,
      partnerName: 'Ancy',
    );

V3RoutineToday _job(String title, int start, V3TimeOwner owner) =>
    V3RoutineToday(routineEventId: title, title: title, startMinute: start, owner: owner);

final _four = [
  _job("Lyla and Cabo's dinner", 18 * 60 + 35, V3TimeOwner.partner),
  _job('Dinner', 20 * 60, V3TimeOwner.both),
  _job('Evening walk, Lyla and Cabo', 21 * 60, V3TimeOwner.viewer),
  _job('Lights out', 22 * 60 + 30, V3TimeOwner.both),
];

V3MoodWidgetData get _mood => const V3MoodWidgetData(
      viewer: _saba,
      partner: _ancy,
      partnerLevel: 4,
    );

V3DocumentsWidgetData get _docs => V3DocumentsWidgetData(
      papers: 3,
      dueSoon: 2,
      nextName: 'Car insurance',
      nextDate: DateTime.utc(2026, 11, 22),
      nextDaysLeft: 32,
      nextVerbCaps: 'RENEWS',
    );

const _freeFrame = V3FreeTogetherWidgetData(
  hasCalendar: true,
  windowsToday: [60, 30, 45],
  startMinute: 19 * 60,
  endMinute: 20 * 60,
  weekMinutes: 23 * 60 + 20,
);

void main() {
  const card171 = <Size>[Size(171, 168)];

  Future<void> card(WidgetTester tester, String name, Widget Function() build) =>
      v3AtomGoldenMatrix(
        tester,
        name,
        build,
        widths: card171,
        padding: EdgeInsets.zero,
        constrainMaxWidth: false,
        clock: Clock.fixed(_now),
      );

  group('V3.12j — Routines widget at 171', () {
    final states = <String, V3RoutinesWidgetData?>{
      'loading': null,
      'none_set_up': _r(const [], has: false),
      'none_today': _r(const []),
      'all_done': _r(const [], done: 4),
      'one': _r([_four[1]]),
      'several': _r(_four),
      'together': _r(_four.sublist(1)),
      'morning': _r([_job('Coffee together', 6 * 60 + 35, V3TimeOwner.viewer)], now: 6 * 60),
    };
    for (final e in states.entries) {
      testWidgets(e.key, (tester) async {
        await card(tester, 'v3_routines_widget_${e.key}', () => V3RoutinesWidget(data: e.value, onTap: () {}));
      });
    }
  });

  group('V3.12j — Free together widget at 171', () {
    final states = <String, V3FreeTogetherWidgetData?>{
      'loading': null,
      'no_data': const V3FreeTogetherWidgetData(hasCalendar: false),
      'none_left': const V3FreeTogetherWidgetData(hasCalendar: true, weekMinutes: 68 * 60),
      'one': const V3FreeTogetherWidgetData(hasCalendar: true, windowsToday: [90], startMinute: 21 * 60 + 30, endMinute: 23 * 60, weekMinutes: 69 * 60 + 30),
      'several_short': _freeFrame,
      'some_long': const V3FreeTogetherWidgetData(
        hasCalendar: true,
        windowsToday: [180, 30],
        startMinute: 12 * 60,
        endMinute: 15 * 60,
        weekMinutes: 40 * 60,
      ),
      'under_an_hour': const V3FreeTogetherWidgetData(
        hasCalendar: true,
        windowsToday: [45],
        startMinute: 22 * 60 + 15,
        endMinute: 23 * 60,
        weekMinutes: 45,
      ),
    };
    for (final e in states.entries) {
      testWidgets(e.key, (tester) async {
        await card(tester, 'v3_free_together_widget_${e.key}', () => V3FreeTogetherWidget(data: e.value, onTap: () {}));
      });
    }
  });

  group('V3.12j — Home with the four new widgets (393 / 320)', () {
    testWidgets('Mood, Documents, Routines and Free together added', (tester) async {
      final data = V3HomeData(
        viewer: _saba,
        partner: _ancy,
        headline: ('Free at 7:30.', 'Movie night?'),
        spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
        bills: const V3BillsWidgetData.empty(monthName: 'October'),
        nextPlan: V3NextPlanWidgetData(now: _now),
        todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
        mood: _mood,
        documents: _docs,
        routines: _r(_four),
        freeTogether: _freeFrame,
      );
      await v3AtomGoldenMatrix(
        tester,
        'v3_home_four_new_widgets',
        () => V3HomeGrid(
          data: data,
          order: const <HomeWidgetKind>[
            HomeWidgetKind.spent,
            HomeWidgetKind.bills,
            HomeWidgetKind.mood,
            HomeWidgetKind.documents,
            HomeWidgetKind.routines,
            HomeWidgetKind.freeTogether,
          ],
        ),
        widths: const <Size>[Size(393, 852), CoveWidth.cover],
        height: 760,
        clock: Clock.fixed(_now),
      );
    });
  });
}
