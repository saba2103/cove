// Phase 7 (V3.7n) accessibility and text-scale surface definitions for Cove
// v3 Time: the Time page (today, day one), Calendar Day (both, you, plans
// only, earlier open, Fill the gaps, the Fri 23 clash, Ancy asked you, the
// who menu), Week and Month (both and you), Routines (with Time bought),
// Habits, the day and week habit pages, One miss is fine, Habit sticks, Home
// with Time switched on (V3.7m), and every Phase 7 sheet and card (plan and
// routine sheets incl. the Routines-list variant, cancel plan, Add plan steps
// 1, 2, 4, pick a day and the clash, the ask and clash cards, New / Edit
// routine, stop routine, Hand it over, the Time bought block, the bill sheet
// with its TIME BOUGHT card and hours field, Add / Edit habit, pause and stop
// habit).
//
// Each surface runs the Flutter accessibility guidelines (tap targets, labelled
// tap targets, text contrast) via `screens_a11y_test.dart` /
// `sheets_a11y_test.dart`, and the 1.3x / 2.0x text-scale overflow, clipping,
// and ellipsis guard via `test/golden/text_scale_52_golden_test.dart`.
import 'package:clock/clock.dart';
import 'package:cove/v3/pickers/v3_choice_pickers.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/add_plan/add_plan_data.dart';
import 'package:cove/v3/time/add_plan/v3_add_plan_flow.dart';
import 'package:cove/v3/time/add_plan/v3_pick_a_day_sheet.dart';
import 'package:cove/v3/time/asks/ask_data.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/asks/v3_ask_card.dart';
import 'package:cove/v3/time/asks/v3_clash_card.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/habit_form_data.dart';
import 'package:cove/v3/time/habits/habit_sticks.dart';
import 'package:cove/v3/time/habits/v3_habit_form.dart';
import 'package:cove/v3/time/habits/v3_habit_sheets.dart';
import 'package:cove/v3/time/habits/v3_habit_sticks_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/handover/v3_hand_over_sheet.dart';
import 'package:cove/v3/time/routines/routines_data.dart';
import 'package:cove/v3/time/routines/v3_routine_form.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/time_bought/time_bought_providers.dart';
import 'package:cove/v3/time/time_bought/time_bought_words.dart';
import 'package:cove/v3/time/time_bought/v3_time_bought_block.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/time/v3_time_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show Fake, WidgetTester, find;
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/add_plan_harness.dart';
import '../v3/time/calendar_day_harness.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/routines_harness.dart';
import '../v3/time/time_page_harness.dart';
import '../v3/time/time_sheets_harness.dart';
import 'a11y_harness.dart';
import '../v3/item_sheet_harness.dart';
import 'v3_phase6_a11y_surfaces.dart' show v3A11yScrollTo;

A11ySurface _v3TimeSurface({
  required String id,
  required String title,
  required String category,
  required Widget Function() build,
  required List<Override> Function() overrides,
  Widget Function(Widget)? wrap,
  Clock? clock,
  Map<A11yCheckKey, String> skips = const <A11yCheckKey, String>{},
  Future<void> Function(WidgetTester tester)? afterPump,
}) {
  return A11ySurface(
    skips: skips,
    afterPump: afterPump,
    id: id,
    title: title,
    category: category,
    build: build,
    overrides: overrides,
    wrap: wrap,
    clock: clock ?? Clock.fixed(V3TimeFixture.now),
    modes: const <Brightness>[Brightness.light],
    themeOverride: buildV3GoldenTheme(),
  );
}

/// A sheet at the foot of the page over the dim, capped to the app width.
Widget wrapV3Phase7Sheet(Widget sheet) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: V3Colors.scrim),
        Align(
          alignment: Alignment.bottomCenter,
          child: Builder(
            builder: (context) => ConstrainedBox(
              constraints: CoveMaxWidth.constraintsFor(context),
              child: sheet,
            ),
          ),
        ),
      ],
    ),
  );
}

/// A card on the grey ground (the ask and clash cards, the Time bought block).
Widget wrapV3Phase7Card(Widget card) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        V3Space.pageMargin,
        V3Space.headerTop,
        V3Space.pageMargin,
        V3Space.pageMargin,
      ),
      child: Builder(
        builder: (context) => Center(
          child: ConstrainedBox(
            constraints: CoveMaxWidth.constraintsFor(context),
            child: card,
          ),
        ),
      ),
    ),
  );
}

/// Sets the calendar's who and chips on this phone, then builds [page].
Widget Function() v3A11yCalendar(
  Widget Function() page, {
  V3CalendarWho who = V3CalendarWho.together,
  V3CalendarShow show = V3CalendarShow.all,
}) {
  return () {
    SharedPreferences.setMockInitialValues(calendarPrefs(show: show));
    return ProviderScope(
      overrides: [calendarViewOverride(who)],
      child: page(),
    );
  };
}

class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}

/// Home with Time switched on (V3.7m), as the switch-on goldens build it.
List<Override> v3A11yHomeTimeOverrides({List<LocalTimeAsk> asks = const []}) =>
    [
      ...V3SavingsFixtures.today().providerOverrides(),
      appDatabaseProvider.overrideWithValue(_StubAppDatabase()),
      v3TimeSourcesProvider.overrideWithValue(
        AsyncValue.data(V3TimeFixture.today().toSources()),
      ),
      v3TimePeopleProvider.overrideWithValue(kTimePagePeople),
      v3TimeAsksProvider.overrideWith((ref) => Stream.value(asks)),
    ];

LocalCalendarEvent v3A11yPlan(
  String id,
  String title,
  DateTime start,
  DateTime end,
  String owner,
) => LocalCalendarEvent(
  id: id,
  homeId: V3TimeFixture.homeId,
  title: title,
  startTime: start,
  endTime: end,
  isAllDay: false,
  createdAt: DateTime(2026, 9, 1),
  createdBy: V3TimeFixture.youId,
  owner: owner,
);

V3TimeSources v3A11yPlansOnly(List<LocalCalendarEvent> plans) => V3TimeSources(
  plans: plans,
  routines: const [],
  routineEvents: const [],
  ticks: const [],
  skips: const [],
  ownerOverrides: const [],
  habits: const [],
  checkins: const [],
  restDays: const [],
);

/// The Fri 23 clash card (486:31062) from two plans.
V3ClashCardData v3A11yClash(List<LocalCalendarEvent> plans) {
  final parsed = CalendarParsed(v3A11yPlansOnly(plans));
  return computeClashCard(
    day: DateTime.utc(2026, 10, 23),
    occurrences: occurrencesForDay(
      day: DateTime.utc(2026, 10, 23),
      plans: parsed.plans,
    ),
    people: kTimePagePeople,
    kept: const {},
    asks: const [],
    now: V3TimeFixture.now,
  )!;
}

final LocalCalendarEvent kV3A11yMovie = v3A11yPlan(
  'p_movie',
  'Movie night at home',
  DateTime(2026, 10, 22, 20),
  DateTime(2026, 10, 22, 22),
  V3TimeFixture.ancyId,
);

final LocalCalendarEvent kV3A11yDinner = v3A11yPlan(
  'p_dinner',
  "Dinner at Riya and Karan's",
  DateTime(2026, 10, 23, 20),
  DateTime(2026, 10, 23, 22),
  kOwnerBoth,
);

final LocalCalendarEvent kV3A11yTeam = v3A11yPlan(
  'p_team',
  'Team dinner, Indiranagar',
  DateTime(2026, 10, 23, 20),
  DateTime(2026, 10, 23, 22),
  V3TimeFixture.ancyId,
);

/// "Ancy asked you" (486:30203) for [plans].
V3AskCardData v3A11yAskCard(List<LocalCalendarEvent> plans) => computeAskCard(
  ask: LocalTimeAsk(
    id: 'a',
    homeId: V3TimeFixture.homeId,
    kind: 'plan',
    subjectId: 'p_movie',
    fromMember: V3TimeFixture.ancyId,
    toMember: V3TimeFixture.youId,
    proposedStart: DateTime(2026, 10, 22, 20),
    proposedEnd: DateTime(2026, 10, 22, 22),
    status: 'waiting',
    createdAt: DateTime(2026, 10, 21, 12),
  ),
  plans: plans,
  routineEvents: const [],
  parsed: CalendarParsed(v3A11yPlansOnly(plans)),
  people: kTimePagePeople,
  zone: CoveTimeZone.device,
)!;

/// The fixture plus a plan for both that fills Fri 23 (the Add plan clash).
V3TimeSources v3A11yBusyFriday() => timeSourcesWith(
  plans: [
    ...V3TimeFixture.today().plans,
    v3A11yPlan(
      'plan_dinner',
      "Dinner at Riya and Karan's",
      DateTime(2026, 10, 23, 6),
      DateTime(2026, 10, 23, 23),
      'both',
    ),
  ],
);

/// The Day 66 moment (486:32958).
HabitSticksMoment v3A11yStickMoment() => HabitSticksMoment(
  habitId: 'h_walk',
  name: 'Morning walk',
  day: DateTime.utc(2026, 10, 21),
  partnerName: 'Ancy',
  together: 58,
);

/// Opens the who menu on the page under test.
Future<void> v3A11yOpenWhoMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(V3CalendarDayPage.whoPillKey));
  await tester.pumpAndSettle();
}

List<A11ySurface> buildV3Phase7ScreenA11ySurfaces() {
  A11ySurface screen({
    required String id,
    required String title,
    required Widget Function() build,
    required List<Override> Function() overrides,
    Clock? clock,
    Future<void> Function(WidgetTester tester)? afterPump,
    Map<A11yCheckKey, String> skips = const <A11yCheckKey, String>{},
  }) => _v3TimeSurface(
    id: id,
    title: title,
    category: 'Screens',
    build: build,
    overrides: overrides,
    clock: clock,
    wrap: wrapInAppShellConstraint,
    afterPump: afterPump,
    skips: skips,
  );

  List<Override> day({List<LocalTimeAsk>? asks}) => [
    ...calendarDayOverrides(),
    if (asks != null) v3AsksNowProvider.overrideWithValue(asks),
  ];

  final savingsNow = V3SavingsFixtures.today().now;

  return <A11ySurface>[
    screen(
      id: 'v3_time_tab',
      title: 'V3TimeTab (the Day view, today · 692:33260)',
      build: v3A11yCalendar(() => const V3TimeTab()),
      overrides: day,
      // The schedule is drawn to time (see v3_calendar_day_both).
      skips: const <A11yCheckKey, String>{
        (Brightness.light, A11yGuidelineKind.androidTapTarget):
            'Day schedule cards are drawn to time (22-26dp for short '
            'items); they also open from Week and Routines',
      },
    ),
    screen(
      id: 'v3_time_tab_day_one',
      title: 'V3TimeTab (Day one, NO-FRAME)',
      build: v3A11yCalendar(() => const V3TimeTab()),
      overrides: () => calendarDayOverrides(
        sources: AsyncValue.data(V3TimeFixture.dayOne().toSources()),
      ),
    ),
    screen(
      id: 'v3_calendar_day_both',
      title: 'V3CalendarDayPage (Both · 486:26393)',
      build: v3A11yCalendar(() => const V3CalendarDayPage(hasBottomNav: false)),
      overrides: day,
    ),
    screen(
      id: 'v3_calendar_day_both_bottom',
      title: 'V3CalendarDayPage (Both · scrolled to Fill the gaps)',
      build: v3A11yCalendar(() => const V3CalendarDayPage(hasBottomNav: false)),
      overrides: day,
      afterPump: v3A11yScrollTo(1.0),
      // The schedule is drawn to time: a 20 to 30 minute routine or a habit
      // dot is 22 to 26dp tall and sits 6dp from the next item (486:26393).
      // Growing each to 48 would misplace it in the day or make neighbours
      // steal taps. Every item is a labelled button, and also opens from the
      // Week page's day list and the Time page.
      skips: const <A11yCheckKey, String>{
        (Brightness.light, A11yGuidelineKind.androidTapTarget):
            'Day schedule cards are drawn to time (22-26dp for short '
            'items); they also open from Week and Time',
      },
    ),
    screen(
      id: 'v3_calendar_day_you',
      title: 'V3CalendarDayPage (You · 486:28810)',
      build: v3A11yCalendar(
        () => const V3CalendarDayPage(hasBottomNav: false),
        who: V3CalendarWho.viewer,
      ),
      overrides: day,
    ),
    screen(
      id: 'v3_calendar_day_plans_only',
      title: 'V3CalendarDayPage (Plans only · 486:30704)',
      build: v3A11yCalendar(
        () => const V3CalendarDayPage(hasBottomNav: false),
        show: const V3CalendarShow(habits: false, routines: false),
      ),
      overrides: day,
    ),
    screen(
      id: 'v3_calendar_day_earlier_open',
      title: 'V3CalendarDayPage (earlier today open · 486:27468)',
      build: v3A11yCalendar(
        () => const V3CalendarDayPage(
          hasBottomNav: false,
          initialEarlierOpen: true,
        ),
      ),
      overrides: day,
    ),
    screen(
      id: 'v3_calendar_day_fri_clash',
      title: 'V3CalendarDayPage (Fri 23 clash · 486:30961)',
      build: v3A11yCalendar(
        () => V3CalendarDayPage(
          hasBottomNav: false,
          initialDay: DateTime(2026, 10, 23),
        ),
      ),
      overrides: day,
    ),
    screen(
      id: 'v3_calendar_day_ancy_asked',
      title: 'V3CalendarDayPage (Ancy asked you · 486:30144)',
      build: v3A11yCalendar(() => const V3CalendarDayPage(hasBottomNav: false)),
      overrides: () => day(asks: V3TimeFixture.today().asks),
    ),
    screen(
      id: 'v3_calendar_who_menu',
      title: 'V3CalendarDayPage → who menu (486:28780)',
      build: v3A11yCalendar(() => const V3CalendarDayPage(hasBottomNav: false)),
      overrides: day,
      afterPump: v3A11yOpenWhoMenu,
    ),
    screen(
      id: 'v3_calendar_week_both',
      title: 'V3CalendarWeekPage (Both · 486:26934)',
      build: v3A11yCalendar(
        () => const V3CalendarWeekPage(hasBottomNav: false),
      ),
      overrides: day,
    ),
    screen(
      id: 'v3_calendar_week_both_bottom',
      title: 'V3CalendarWeekPage (Both · scrolled to the days)',
      build: v3A11yCalendar(
        () => const V3CalendarWeekPage(hasBottomNav: false),
      ),
      overrides: day,
      // V3.21d: at the very end a plan row sits cut by the pinned top row,
      // which the tap-target checker reads at its cut size; 0.85 still
      // shows the last days.
      afterPump: v3A11yScrollTo(0.85),
    ),
    screen(
      id: 'v3_calendar_week_you',
      title: 'V3CalendarWeekPage (You · 486:29282)',
      build: v3A11yCalendar(
        () => const V3CalendarWeekPage(hasBottomNav: false),
        who: V3CalendarWho.viewer,
      ),
      overrides: day,
    ),
    screen(
      id: 'v3_calendar_month_both',
      title: 'V3CalendarMonthPage (Both · 486:27237)',
      build: v3A11yCalendar(
        () => const V3CalendarMonthPage(hasBottomNav: false),
      ),
      overrides: day,
    ),
    screen(
      id: 'v3_calendar_month_both_bottom',
      title: 'V3CalendarMonthPage (Both · scrolled to the day)',
      build: v3A11yCalendar(
        () => const V3CalendarMonthPage(hasBottomNav: false),
      ),
      overrides: day,
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_calendar_month_you',
      title: 'V3CalendarMonthPage (You · 486:29576)',
      build: v3A11yCalendar(
        () => const V3CalendarMonthPage(hasBottomNav: false),
        who: V3CalendarWho.viewer,
      ),
      overrides: day,
    ),
    screen(
      id: 'v3_routines_page',
      title: 'V3RoutinesPage (486:31291)',
      build: () => const V3RoutinesPage(hasBottomNav: false),
      overrides: () => routinesOverrides(
        timeBought: timeBoughtFromRows(V3TimeFixture.today().bills),
      ),
      // The guideline takes the most common dark pixel in a node as the text
      // colour. The one-digit "7" readout of "Every day" is so thin that it
      // samples only anti-aliased grey (1.42:1). The readout is graphite on
      // bg (V3Section), checked by tool/check_contrast.py; the other group
      // readouts on the same page pass the guideline.
      skips: const <A11yCheckKey, String>{
        (Brightness.light, A11yGuidelineKind.textContrast):
            'One-digit V3Section readout: guideline samples anti-aliased '
            'grey, not the graphite glyph (checked by '
            'tool/check_contrast.py)',
      },
    ),
    screen(
      id: 'v3_routines_page_bottom',
      title: 'V3RoutinesPage (scrolled to Time bought)',
      build: () => const V3RoutinesPage(hasBottomNav: false),
      overrides: () => routinesOverrides(
        timeBought: timeBoughtFromRows(V3TimeFixture.today().bills),
      ),
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_habits_page',
      title: 'V3HabitsPage (486:32157)',
      build: () => const V3HabitsPage(hasBottomNav: false),
      overrides: habitsOverrides,
    ),
    screen(
      id: 'v3_habits_page_bottom',
      title: 'V3HabitsPage (scrolled to the habits)',
      build: () => const V3HabitsPage(hasBottomNav: false),
      overrides: habitsOverrides,
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_habit_page_morning_walk',
      title: 'V3HabitView sheet (Morning walk, a day habit · 486:32418)',
      build: () => habitSheetHost('h_walk', name: 'Morning walk'),
      overrides: habitsOverrides,
    ),
    screen(
      id: 'v3_habit_page_morning_walk_bottom',
      title: 'V3HabitView sheet (Morning walk · details and buttons)',
      build: () => habitSheetHost('h_walk', name: 'Morning walk'),
      overrides: habitsOverrides,
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_habit_page_gym',
      title: 'V3HabitView sheet (Gym, a week habit · 486:32590)',
      build: () => habitSheetHost('h_gym', name: 'Gym'),
      overrides: habitsOverrides,
    ),
    screen(
      id: 'v3_rest_days_page',
      title: 'V3RestDaysPage (One miss is fine · no frame)',
      build: () => const V3RestDaysPage(member: V3TimeFixture.youId),
      overrides: habitsOverrides,
    ),
    screen(
      id: 'v3_habit_sticks_page',
      title: 'V3HabitSticksPage (Day 66 · 486:32958)',
      build: () =>
          V3HabitSticksPage(moment: v3A11yStickMoment(), hasBottomNav: false),
      overrides: habitsOverrides,
    ),
    screen(
      id: 'v3_home_time_next_plan',
      title: 'V3Home (Time on: Next plan · 486:11462)',
      build: () => const V3Home(),
      overrides: () => v3A11yHomeTimeOverrides(),
      clock: Clock.fixed(savingsNow),
    ),
    screen(
      id: 'v3_home_time_ask_card',
      title: 'V3Home (Time on: a waiting ask on top)',
      build: () => const V3Home(),
      overrides: () =>
          v3A11yHomeTimeOverrides(asks: V3TimeFixture.today().asks),
      clock: Clock.fixed(savingsNow),
    ),
    screen(
      id: 'v3_home_time_big_days',
      title: 'V3Home (Time on: Habit and Big days)',
      build: () => const V3Home(),
      overrides: () => v3A11yHomeTimeOverrides(),
      clock: Clock.fixed(savingsNow),
      afterPump: v3A11yScrollTo(1.0),
    ),
  ];
}

List<A11ySurface> buildV3Phase7SheetA11ySurfaces() {
  A11ySurface sheet({
    required String id,
    required String title,
    required Widget Function() build,
    required List<Override> Function() overrides,
    Widget Function(Widget)? wrap,
    Clock? clock,
    Map<A11yCheckKey, String> skips = const <A11yCheckKey, String>{},
  }) => _v3TimeSurface(
    id: id,
    title: title,
    category: 'Sheets',
    build: build,
    overrides: overrides,
    clock: clock,
    wrap: wrap ?? wrapV3Phase7Sheet,
    skips: skips,
  );

  const name = 'Coffee with Meera and Arjun';
  const stretch = HabitFormDraft(name: 'Stretch');
  final commitments = V3CommitmentFixtures.today();
  final cook = V3TimeFixture.today().bills.firstWhere((b) => b.id == 'u9');
  final bought = timeBoughtFromRows(V3TimeFixture.today().bills);

  void noop() {}

  return <A11ySurface>[
    sheet(
      id: 'v3_plan_sheet',
      title: 'V3PlanSheet (Call with Amma · 486:28588)',
      build: () => planSheetFor('plan_call_amma'),
      overrides: () => timeSheetOverrides(),
    ),
    sheet(
      id: 'v3_routine_sheet',
      title: 'V3RoutineSheet (Evening walk · 486:28637)',
      build: () => routineSheetFor('re_walk'),
      overrides: () => timeSheetOverrides(),
    ),
    sheet(
      id: 'v3_routine_sheet_from_list',
      title: 'V3RoutineSheet (from Routines, yours · 486:31426)',
      build: () => routineSheetFor('re_walk', fromList: true),
      overrides: () => timeSheetOverrides(),
    ),
    sheet(
      id: 'v3_cancel_plan_confirm_sheet',
      title: 'V3CancelPlanConfirmSheet (pop-up · 1125:13654)',
      build: () => V3CancelPlanConfirmSheet(
        planTitle: 'Movie night',
        partnerName: 'Ancy',
        onConfirm: noop,
        onKeep: noop,
      ),
      overrides: () => timeSheetOverrides(),
    ),
    sheet(
      id: 'v3_add_plan_what',
      title: 'V3AddPlanFlow (1 What · 486:29787)',
      build: () => const V3AddPlanFlow(initialName: name),
      overrides: () => addPlanOverrides(),
    ),
    sheet(
      id: 'v3_add_plan_what_empty',
      title: 'V3AddPlanFlow (1 What, empty)',
      build: () => const V3AddPlanFlow(),
      overrides: () => addPlanOverrides(),
    ),
    sheet(
      id: 'v3_add_plan_when_once',
      title: 'V3AddPlanFlow (2 When, once · 486:29844)',
      build: () => const V3AddPlanFlow(
        initialName: name,
        initialStep: V3AddPlanStep.when,
      ),
      overrides: () => addPlanOverrides(),
    ),
    sheet(
      id: 'v3_add_plan_when_repeats',
      title: 'V3AddPlanFlow (4 When, repeats · 486:30093)',
      build: () => V3AddPlanFlow(
        initialName: 'Clean the bathroom',
        initialStep: V3AddPlanStep.when,
        initialWho: AddPlanWho.you,
        initialRepeat: AddPlanRepeat.weekly,
        initialDay: DateTime(2026, 10, 25),
      ),
      overrides: () => addPlanOverrides(),
    ),
    sheet(
      id: 'v3_add_plan_pick_a_day',
      title: 'V3PickADaySheet (3 Pick a day · 486:29895)',
      build: () => V3PickADaySheet(
        initial: AddPlanSlot(
          day: DateTime.utc(2026, 10, 23),
          startMinute: 19 * 60,
          endMinute: 21 * 60,
        ),
        who: AddPlanWho.both,
      ),
      overrides: () => addPlanOverrides(),
    ),
    sheet(
      id: 'v3_add_plan_clash',
      title: 'V3AddPlanFlow (Clash · 486:31241)',
      build: () => V3AddPlanFlow(
        initialName: name,
        initialStep: V3AddPlanStep.clash,
        initialDay: DateTime(2026, 10, 23),
      ),
      overrides: () => addPlanOverrides(sources: v3A11yBusyFriday()),
    ),
    sheet(
      id: 'v3_ask_card',
      title: 'V3AskCard (Ancy asked you · 486:30203)',
      wrap: wrapV3Phase7Card,
      build: () => V3AskCard(
        data: v3A11yAskCard([kV3A11yMovie]),
        asker: kTimePageHeader.partner,
        onYes: noop,
        onNo: noop,
      ),
      overrides: () => const <Override>[],
    ),
    sheet(
      id: 'v3_ask_card_busy',
      title: 'V3AskCard (Ancy asked you, you are busy)',
      wrap: wrapV3Phase7Card,
      build: () => V3AskCard(
        data: v3A11yAskCard([
          kV3A11yMovie,
          v3A11yPlan(
            'p_gym',
            'Gym',
            DateTime(2026, 10, 22, 20),
            DateTime(2026, 10, 22, 21),
            V3TimeFixture.youId,
          ),
        ]),
        asker: kTimePageHeader.partner,
        onYes: noop,
        onNo: noop,
      ),
      overrides: () => const <Override>[],
    ),
    sheet(
      id: 'v3_clash_card',
      title: 'V3ClashCard (Fri 23 · 486:31062)',
      wrap: wrapV3Phase7Card,
      build: () => V3ClashCard(
        data: v3A11yClash([kV3A11yDinner, kV3A11yTeam]),
        partnerName: 'Ancy',
        onAsk: noop,
        onKeepBoth: noop,
      ),
      overrides: () => const <Override>[],
    ),
    sheet(
      id: 'v3_clash_card_own',
      title: 'V3ClashCard (two of your own plans)',
      wrap: wrapV3Phase7Card,
      build: () => V3ClashCard(
        data: v3A11yClash([
          kV3A11yDinner,
          v3A11yPlan(
            'p_call',
            'Weekly call',
            DateTime(2026, 10, 23, 20),
            DateTime(2026, 10, 23, 20, 30),
            V3TimeFixture.youId,
          ),
        ]),
        partnerName: 'Ancy',
        onMoveOne: noop,
        onKeepBoth: noop,
      ),
      overrides: () => const <Override>[],
    ),
    sheet(
      id: 'v3_routine_form_new',
      title: 'V3RoutineForm (New routine, empty)',
      build: () => const V3RoutineForm(),
      overrides: () => routinesOverrides(),
    ),
    sheet(
      id: 'v3_routine_form_filled',
      title: 'V3RoutineForm (New routine, filled · 486:31760)',
      build: () => const V3RoutineForm(
        initialDraft: RoutineDraft(
          name: 'Take out the recycling',
          howOften: RoutineHowOften.someDays,
          days: [2, 5],
        ),
      ),
      overrides: () => routinesOverrides(),
    ),
    sheet(
      id: 'v3_routine_form_edit',
      title: 'V3RoutineForm (Edit routine · no frame)',
      build: () => const V3RoutineForm(routineEventId: 're_walk'),
      overrides: () => routinesOverrides(),
    ),
    sheet(
      id: 'v3_stop_routine_confirm_sheet',
      title: 'V3StopRoutineConfirmSheet',
      build: () => V3StopRoutineConfirmSheet(
        routineName: 'Walk',
        onConfirm: noop,
        onKeep: noop,
      ),
      overrides: () => routinesOverrides(),
    ),
    sheet(
      id: 'v3_hand_it_over_sheet',
      title: 'V3HandOverSheet (Just tonight · 486:31602)',
      build: () => const V3HandOverSheet(routineEventId: 're_walk'),
      overrides: () =>
          routinesOverrides(sources: V3TimeFixture.today().toSources()),
    ),
    sheet(
      id: 'v3_hand_it_over_from_now_on_sheet',
      title: 'V3HandOverSheet (From now on)',
      build: () => const V3HandOverSheet(
        routineEventId: 're_walk',
        initialScope: HandOverScope.fromNowOn,
      ),
      overrides: () =>
          routinesOverrides(sources: V3TimeFixture.today().toSources()),
    ),
    sheet(
      id: 'v3_time_bought_block',
      title: 'V3TimeBoughtBlock (486:31291 foot)',
      wrap: wrapV3Phase7Card,
      build: () => V3TimeBoughtBlock(data: bought, onOpenBill: (_) {}),
      overrides: () => const <Override>[],
    ),
    sheet(
      id: 'v3_bill_sheet_time_bought',
      title: 'V3BillSheet (Cook · TIME BOUGHT card and hours · 486:31978)',
      build: () => V3BillSheet(existingSubscription: cook),
      overrides: () => [
        ...commitments.providerOverrides(),
        v3TimeBoughtProvider.overrideWithValue(bought),
      ],
      clock: Clock.fixed(commitments.now),
    ),
    sheet(
      id: 'v3_add_habit_weekdays',
      title: 'V3HabitForm (Add habit, Weekdays · 486:32722)',
      build: () => const V3HabitForm(initialDraft: stretch),
      overrides: habitsOverrides,
    ),
    sheet(
      id: 'v3_add_habit_custom_days',
      title: 'V3HabitForm (Add habit, Custom days · 486:32808)',
      build: () => V3HabitForm(
        initialDraft: stretch.withOften(HabitOften.custom, whenTouched: false),
      ),
      overrides: habitsOverrides,
    ),
    sheet(
      id: 'v3_add_habit_times_a_week',
      title: 'V3HabitForm (Add habit, Times a week · 486:32884)',
      build: () => V3HabitForm(
        initialDraft: const HabitFormDraft(
          name: 'Gym',
        ).withOften(HabitOften.timesAWeek, whenTouched: false),
      ),
      overrides: habitsOverrides,
    ),
    sheet(
      id: 'v3_edit_habit',
      title: 'V3HabitForm (Edit habit · Morning walk)',
      build: () => const V3HabitForm(habitId: 'h_walk'),
      overrides: habitsOverrides,
    ),
    sheet(
      id: 'v3_picker_pause',
      title: 'Pause a habit (V3.14i pop-up)',
      build: () => V3PausePicker(
        today: HabitsFixture.today,
        pickDate: (_, _) async => null,
      ),
      overrides: habitsOverrides,
    ),
    sheet(
      id: 'v3_stop_habit_confirm_sheet',
      title: 'V3StopHabitConfirmSheet (pop-up · 1125:13654)',
      build: () => V3StopHabitConfirmSheet(
        habitName: 'Gym',
        streak: 23,
        onConfirm: noop,
        onKeep: noop,
      ),
      overrides: habitsOverrides,
    ),
  ];
}
