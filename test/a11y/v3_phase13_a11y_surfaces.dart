// Phase 13 (V3.13h) accessibility and text-scale surfaces: the screens
// Phase 13 added or changed that were not already surfaces. Pages with the
// one back arrow beside the title (Spends, Bills, Loans, Savings, Income,
// Routines, Habits, To-do, Mood, Documents, Accounts and cards, Categories,
// All loans, Close early), the Which day? picker, Edit spend and the edit
// sheets with a Delete link were already surfaces and now draw the Phase 13
// design.
//
// Each surface runs the Flutter accessibility guidelines (tap targets,
// labelled tap targets, text contrast) via `screens_a11y_test.dart`, and the
// 1.3x / 2.0x overflow, clip and ellipsis guard via
// `test/golden/text_scale_52_golden_test.dart` (none is a golden id there).
import 'package:clock/clock.dart';
import 'package:cove/v3/charts/v3_week_dots.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_grid.dart';
import 'package:cove/v3/home/v3_home_money_left_data.dart';
import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_savings_data.dart';
import 'package:cove/v3/home/v3_home_time.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/big_days_widget.dart';
import 'package:cove/v3/home/widgets/bills_widget.dart';
import 'package:cove/v3/home/widgets/habit_widget.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/money/v3_money_page.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show WidgetTester, find;

import '../golden/v3_spends_search_filter_month_picker_golden_test.dart' show buildFiveMonthMenuFixture;
import '../v3/time/calendar_day_harness.dart';
import 'a11y_harness.dart';
import 'v3_phase7_a11y_surfaces.dart' show v3A11yCalendar;

const V3AvatarPerson _saba = V3AvatarPerson(name: 'Saba');
const V3AvatarPerson _ancy = V3AvatarPerson(name: 'Ancy');
final DateTime _now = DateTime(2026, 10, 21, 18, 30);

/// Wed 21 Oct 2026, 18:30 (the frames' evening).
final Clock kV3Phase13Clock = Clock.fixed(_now);

const V3HabitOptionItem _read = V3HabitOptionItem(
  id: 'h_read',
  name: 'Read before bed',
  streak: 17,
  isDoneToday: false,
  isDueToday: true,
);

final V3HabitWidgetData kV3Phase13Habit = V3HabitWidgetData(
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

/// The burnt Bills widget, To pay (692:12703).
final V3BillsWidgetData kV3Phase13BillsToPay = V3BillsWidgetData(
  state: V3BillsState.toPay,
  leftAmount: 3600,
  totalMonthAmount: 145907,
  monthName: 'October',
  dueDate: DateTime(2026, 10, 22),
);

V3BigDaysWidgetData kV3Phase13BigDays(String title) =>
    V3BigDaysWidgetData(planId: 'b1', title: title, day: DateTime(2026, 11, 8), daysAway: 18);

const String kV3Phase13LongBigDay = "Amma and Appa's wedding anniversary dinner";

/// Home with every widget and every Phase 13 title (as V3.13e's golden).
V3HomeData kV3Phase13HomeData() => V3HomeData(
  viewer: _saba,
  partner: _ancy,
  headline: ('Free at 7:30.', 'Movie night?'),
  spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
  bills: kV3Phase13BillsToPay,
  nextPlan: V3NextPlanWidgetData(
    now: _now,
    nextPlan: V3PlanItem(
      id: 'p1',
      title: 'Call with Amma',
      startTime: DateTime(2026, 10, 21, 19),
      endTime: DateTime(2026, 10, 21, 19, 30),
      people: const [_saba, _ancy],
    ),
  ),
  habit: kV3Phase13Habit,
  todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
  photo: const V3HomePhotoState(),
  bigDays: kV3Phase13BigDays('Diwali'),
  goals: V3GoalWidgetData(goals: const [
    V3GoalWidgetItem(
      goalId: 'g1',
      name: 'Amma & Appa’s gift',
      putIn: 27500,
      target: 40000,
      progress: 0.69,
      nextShare: null,
      byWhenLabel: 'Jan 2027',
    ),
  ]),
  savings: const V3SavingsWidgetData(savedSoFar: 649000, savedThisMonth: 19000),
  moneyLeft: const V3MoneyLeftWidgetData(left: 207363, hasIncome: true, expenses: 323637, saved: 19000, daysToPayday: 11),
  mood: const V3MoodWidgetData(viewer: _saba, partner: _ancy, partnerLevel: 4),
  documents: V3DocumentsWidgetData(
    papers: 3,
    dueSoon: 2,
    nextName: 'Car insurance',
    nextDate: DateTime.utc(2026, 11, 22),
    nextDaysLeft: 32,
    nextVerbCaps: 'RENEWS',
  ),
  routines: const V3RoutinesWidgetData(hasRoutines: false),
  freeTogether: const V3FreeTogetherWidgetData(hasCalendar: true, windowsToday: [60, 30, 45], startMinute: 19 * 60, endMinute: 20 * 60, weekMinutes: 23 * 60 + 20),
);

const List<HomeWidgetKind> kV3Phase13EveryWidget = <HomeWidgetKind>[
  HomeWidgetKind.moneyLeft,
  HomeWidgetKind.spent,
  HomeWidgetKind.bills,
  HomeWidgetKind.nextPlan,
  HomeWidgetKind.habit,
  HomeWidgetKind.photo,
  HomeWidgetKind.bigDays,
  HomeWidgetKind.goal,
  HomeWidgetKind.todo,
  HomeWidgetKind.loanFree,
  HomeWidgetKind.savings,
  HomeWidgetKind.mood,
  HomeWidgetKind.documents,
  HomeWidgetKind.routines,
  HomeWidgetKind.freeTogether,
];

Widget _page(Widget child, {double width = 393}) => Scaffold(
  backgroundColor: V3Colors.bg,
  body: SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(V3Space.pageMargin),
      child: Align(
        alignment: Alignment.topLeft,
        child: width >= 393 ? child : SizedBox(width: width, child: child),
      ),
    ),
  ),
);

/// A Home tile 171 wide (the frames' half width at 393).
Widget v3Phase13Tile(Widget child) => _page(child, width: 171);

/// The Delete link as it sits at the foot of an edit sheet (692:20196).
Widget v3Phase13DeleteLink() => _page(
  Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [V3DeleteLink(label: 'Delete this loan', onPressed: () {})],
  ),
);

Future<void> Function(WidgetTester) _openMenu(Key pill) => (tester) async {
  await tester.tap(find.byKey(pill));
  await tester.pumpAndSettle();
};

A11ySurface _screen(
  String id,
  String title,
  Widget Function() build, {
  List<Override> Function()? overrides,
  Future<void> Function(WidgetTester tester)? afterPump,
  Clock? clock,
}) => A11ySurface(
  id: id,
  title: title,
  category: 'Screens',
  build: build,
  overrides: overrides ?? () => const <Override>[],
  wrap: wrapInAppShellConstraint,
  afterPump: afterPump,
  clock: clock ?? kV3Phase13Clock,
  modes: const <Brightness>[Brightness.light],
  themeOverride: buildV3GoldenTheme(),
);

/// The Phase 13 screens.
List<A11ySurface> buildV3Phase13ScreenA11ySurfaces() {
  final spends = buildFiveMonthMenuFixture();
  final money = V3MoneyFixtures.today();
  return <A11ySurface>[
    _screen(
      'v3_spends_month_menu_open',
      'V3SpendsPage with the month menu open (692:18226)',
      () => const V3SpendsPage(),
      overrides: spends.providerOverrides,
      afterPump: _openMenu(V3SpendsPage.monthPillKey),
      clock: Clock.fixed(spends.now),
    ),
    _screen(
      'v3_money_month_menu_open',
      'V3MoneyPage with the month menu open (692:13559, 692:18379)',
      () => const V3MoneyPage(),
      overrides: money.providerOverrides,
      afterPump: _openMenu(V3MoneyPage.monthPillKey),
      clock: Clock.fixed(money.now),
    ),
    _screen(
      'v3_home_every_widget_p13',
      'V3HomeGrid with every widget: caps titles, the burnt Bills (692:12683)',
      () => _page(V3HomeGrid(data: kV3Phase13HomeData(), order: kV3Phase13EveryWidget)),
    ),
    _screen(
      'v3_bills_widget_to_pay_171',
      'V3BillsWidget, To pay, burnt (692:12703)',
      () => v3Phase13Tile(V3BillsWidget(data: kV3Phase13BillsToPay)),
    ),
    _screen(
      'v3_habit_widget_171',
      'V3HabitWidget with HABITS (692:12706, label NO-FRAME)',
      () => v3Phase13Tile(V3HabitWidget(data: kV3Phase13Habit)),
    ),
    _screen(
      'v3_big_days_long_171',
      'V3BigDaysWidget, a long name that wraps in full (692:12709)',
      () => v3Phase13Tile(V3BigDaysWidget(data: kV3Phase13BigDays(kV3Phase13LongBigDay), onTap: () {})),
    ),
    _screen('v3_delete_link_p13', 'V3DeleteLink, the bin and the words (692:20196)', v3Phase13DeleteLink),
    _screen(
      'v3_waiting_card_p13',
      'V3WaitingCard, Waiting for Ancy (692:42161)',
      () => _page(const V3WaitingCard(partnerName: 'Ancy', partner: _ancy)),
    ),
    for (final (name, offset, node) in const [('last', -7, '692:41749'), ('next', 7, '692:41660')])
      _screen(
        'v3_calendar_week_$name',
        'V3CalendarWeekPage, $name week ($node)',
        v3A11yCalendar(() => V3CalendarWeekPage(hasBottomNav: false, initialDay: DateTime.utc(2026, 10, 21 + offset))),
        overrides: calendarDayOverrides,
      ),
  ];
}
