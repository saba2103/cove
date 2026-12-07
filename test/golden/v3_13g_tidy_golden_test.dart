// V3.13g: the Habits tile's DAY gap (78), the white "Waiting for" card (78),
// the week lists (70), and the Big days label that wraps in full (7 Dec).
import 'package:clock/clock.dart';
import 'package:cove/v3/charts/v3_week_dots.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_grid.dart';
import 'package:cove/v3/home/v3_home_time.dart';
import 'package:cove/v3/home/widgets/big_days_widget.dart';
import 'package:cove/v3/home/widgets/habit_widget.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/v3_habit_sheets.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/calendar_day_harness.dart';
import 'golden_harness.dart';

const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');
final _now = DateTime(2026, 10, 21, 18, 30);

const _read = V3HabitOptionItem(
  id: 'h_read',
  name: 'Read before bed',
  streak: 17,
  isDoneToday: false,
  isDueToday: true,
);

final _habit = V3HabitWidgetData(
  now: _now,
  habits: const [_read],
  selectedHabit: _read,
  weekStates: const [
    V3WeekDotState.ticked,
    V3WeekDotState.ticked,
    V3WeekDotState.today,
    V3WeekDotState.empty,
    V3WeekDotState.empty,
    V3WeekDotState.empty,
    V3WeekDotState.empty,
  ],
);

V3BigDaysWidgetData _bigDays(String title) => V3BigDaysWidgetData(
  planId: 'b1',
  title: title,
  day: DateTime(2026, 11, 8),
  daysAway: 18,
);

const _long = "Amma and Appa's wedding anniversary dinner";

Future<void> _pumpAt(
  WidgetTester tester,
  Widget child, {
  double width = 171,
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(393, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(393, 1400),
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(
            backgroundColor: V3Colors.bg,
            body: SingleChildScrollView(
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: width, child: child),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('1. Habits tile: 4 between DAY and the number', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('at 171, ${scale}x', (tester) async {
        await _pumpAt(tester, V3HabitWidget(data: _habit), scale: scale);
        expect(tester.takeException(), isNull);
        final day = tester.getRect(find.text('DAY'));
        final n = tester.getRect(find.text('17'));
        expect(n.top - day.bottom, greaterThanOrEqualTo(V3Space.xs));
      });
    }

    testWidgets('golden at 171', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_13g_habit_widget',
        () => V3HabitWidget(data: _habit),
        widths: const [Size(171, 380)],
        padding: EdgeInsets.zero,
        constrainMaxWidth: false,
        clock: Clock.fixed(_now),
      );
    });
  });

  group('2. The waiting banner is a white card', () {
    testWidgets('paper ground, the frame words', (tester) async {
      await _pumpAt(
        tester,
        const V3WaitingCard(partnerName: 'Ancy', partner: _ancy),
        width: 353,
      );
      expect(find.text('Waiting for Ancy'), findsOneWidget);
      expect(
        find.text('It goes on both calendars once Ancy says yes.'),
        findsOneWidget,
      );
      final box = tester.widget<Container>(
        find.descendant(
          of: find.byType(V3WaitingCard),
          matching: find.byType(Container),
        ).first,
      );
      expect(
        (box.decoration! as ShapeDecoration).color,
        V3Colors.paper,
      );
    });

    testWidgets('golden at 393', (tester) async {
      await v3AtomGoldenMatrix(
        tester,
        'v3_13g_waiting_banner',
        () => const V3WaitingCard(partnerName: 'Ancy', partner: _ancy),
        widths: const [Size(393, 140)],
        clock: Clock.fixed(_now),
      );
    });
  });

  group('3. Week lists', () {
    for (final (name, offset) in [('last', -7), ('next', 7)]) {
      testWidgets('Week · $name week golden at 393', (tester) async {
        SharedPreferences.setMockInitialValues(
          calendarPrefs(who: V3CalendarWho.both),
        );
        await v3ScreenGoldenMatrix(
          tester,
          'v3_13g_week_$name',
          V3CalendarWeekPage(
            hasBottomNav: false,
            initialDay: DateTime.utc(2026, 10, 21 + offset),
          ),
          widths: const [Size(393, 2200)],
          textScales: const [1.0],
          overrides: calendarDayOverrides(),
          clock: Clock.fixed(V3TimeFixture.now),
        );
      });
    }

    testWidgets('Week at 320 golden', (tester) async {
      SharedPreferences.setMockInitialValues(
        calendarPrefs(who: V3CalendarWho.both),
      );
      await v3ScreenGoldenMatrix(
        tester,
        'v3_13g_week_this',
        const V3CalendarWeekPage(hasBottomNav: false),
        widths: const [Size(320, 2400)],
        textScales: const [1.0],
        overrides: calendarDayOverrides(),
        clock: Clock.fixed(V3TimeFixture.now),
      );
    });

    testWidgets('One miss is fine golden at 393', (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        'v3_13g_one_miss_is_fine',
        const V3RestDaysPage(),
        widths: const [Size(393, 852), Size(320, 852)],
        clock: Clock.fixed(_now),
      );
    });
  });

  group('4b. Big days wraps in full', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('a long name at 171, ${scale}x is never cut', (
        tester,
      ) async {
        await _pumpAt(
          tester,
          V3BigDaysWidget(data: _bigDays(_long), onTap: () {}),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        final para = tester.renderObject<RenderParagraph>(
          find.byKey(V3BigDaysWidget.titleKey),
        );
        expect(para.didExceedMaxLines, isFalse);
        expect(para.maxLines, isNull);
        final card = tester.getRect(find.byKey(V3BigDaysWidget.cardKey));
        final title = tester.getRect(find.byKey(V3BigDaysWidget.titleKey));
        expect(title.bottom, lessThanOrEqualTo(card.bottom));
        // ignore: avoid_print
        print(
          'Big days at ${scale}x: '
          '${para.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: _long.length)).map((b) => b.top).toSet().length} lines',
        );
      });
    }

    testWidgets('golden at 171, 2x', (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        'v3_13g_big_days',
        Scaffold(
          backgroundColor: V3Colors.bg,
          body: Align(
            alignment: Alignment.topLeft,
            child: V3BigDaysWidget(data: _bigDays(_long), onTap: () {}),
          ),
        ),
        widths: const [Size(171, 520)],
        textScales: const [1.0, 2.0],
        clock: Clock.fixed(_now),
      );
    });

    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('Home grid at 393, ${scale}x copes with a tall Big days', (
        tester,
      ) async {
        await _pumpAt(
          tester,
          V3HomeGrid(
            data: V3HomeData(
              viewer: _saba,
              partner: _ancy,
              headline: ('Free at 7:30.', 'Movie night?'),
              spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
              bills: V3BillsWidgetData(
                state: V3BillsState.toPay,
                leftAmount: 3600,
                totalMonthAmount: 145907,
                monthName: 'October',
                dueDate: DateTime(2026, 10, 22),
              ),
              nextPlan: V3NextPlanWidgetData(now: _now),
              habit: _habit,
              todo: const V3TodoWidgetData(
                openCount: 0,
                items: <V3TodoItemEntry>[],
              ),
              bigDays: _bigDays(_long),
            ),
            order: const [
              HomeWidgetKind.bigDays,
              HomeWidgetKind.nextPlan,
            ],
          ),
          width: 393,
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        final big = tester.getRect(find.byKey(V3BigDaysWidget.cardKey));
        final title = tester.getRect(find.byKey(V3BigDaysWidget.titleKey));
        expect(title.bottom, lessThanOrEqualTo(big.bottom));
      });
    }
  });
}
