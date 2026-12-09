// V3.7n compare renders (rule 10). Not a test: no `_test` suffix, so
// tool/check.sh never runs it. Run by hand:
//   flutter test --update-goldens test/compare/v3_phase7_compare_render.dart
// It writes 393-wide light renders to build/compare/V3.7n/built/ (frames) and
// build/compare/V3.7n/unframed/ (screens built without a design).
import 'package:clock/clock.dart';
import 'package:cove/v3/view/v3_view.dart';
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
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/habit_form_data.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/habits/habit_sticks.dart';
import 'package:cove/v3/time/habits/v3_habit_form.dart';
import 'package:cove/v3/time/habits/v3_habit_sheets.dart';
import 'package:cove/v3/time/habits/v3_habit_sticks_page.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/handover/v3_hand_over_sheet.dart';
import 'package:cove/v3/time/routines/routine_writer.dart';
import 'package:cove/v3/time/routines/routines_data.dart';
import 'package:cove/v3/time/routines/v3_routine_form.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/sheets/v3_routine_sheet.dart';
import 'package:cove/v3/time/time_bought.dart';
import 'package:cove/v3/time/time_bought/time_bought_providers.dart';
import 'package:cove/v3/time/time_bought/time_bought_words.dart';
import 'package:cove/v3/time/time_bought/v3_time_bought_card.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/time/v3_time_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../v3/time/add_plan_harness.dart';
import '../v3/time/calendar_day_harness.dart';
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import '../v3/item_sheet_harness.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/routines_harness.dart';
import '../v3/time/time_page_harness.dart';
import '../v3/time/time_sheets_harness.dart';

const String kBuilt = '../../build/compare/V3.7n/built';
const String kUnframed = '../../build/compare/V3.7n/unframed';

class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}

/// One render at 393 wide, light, 1x text.
Future<void> shot(
  WidgetTester tester,
  String name,
  Widget screen, {
  double height = 852,
  List<Override> overrides = const [],
  Clock? clock,
  Map<String, Object> prefs = const {},
  V3GoldenCaptureCallback? onCapture,
  String dir = kBuilt,
  int passes = 2,
}) async {
  SharedPreferences.setMockInitialValues({...calendarPrefs(), ...prefs});
  await v3ScreenGoldenMatrix(
    tester,
    name,
    screen,
    // Twice: the first pass lets fixture avatars settle into monograms.
    widths: [for (var i = 0; i < passes; i++) Size(393, height)],
    textScales: const [1.0],
    overrides: overrides,
    clock: clock ?? Clock.fixed(V3TimeFixture.now),
    goldenDirectory: dir,
    onCapture: onCapture,
  );
}

/// Taps [keys] in order, then captures.
V3GoldenCaptureCallback tapThen(List<Key> keys) =>
    (tester, goldenPath, size, textScale) async {
      // The second pass keeps the first pass's routes; close them first.
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .popUntil((r) => r.isFirst);
      await tester.pumpAndSettle();
      final scroll = find.byType(Scrollable);
      if (scroll.evaluate().isNotEmpty) {
        tester.state<ScrollableState>(scroll.first).position.jumpTo(0);
        await tester.pumpAndSettle();
      }
      for (final k in keys) {
        if (find.byKey(k).hitTestable().evaluate().isEmpty) {
          await tester.ensureVisible(find.byKey(k).last);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(k).last);
        await tester.pumpAndSettle();
      }
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(goldenPath),
      );
    };

/// Scrolls [key] into view, then captures.
V3GoldenCaptureCallback showKey(Key key) =>
    (tester, goldenPath, size, textScale) async {
      await tester.ensureVisible(find.byKey(key).first);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(goldenPath),
      );
    };

List<Override> dayOverrides({V3TimeSources? sources, bool asks = false}) => [
  ...calendarDayOverrides(
    sources: sources == null ? null : AsyncValue.data(sources),
  ),
  v3TimeAsksProvider.overrideWith(
    (ref) => Stream.value(asks ? V3TimeFixture.today().asks : const []),
  ),
];

List<Override> homeTime({List<LocalTimeAsk> asks = const []}) => [
  appDatabaseProvider.overrideWithValue(_StubAppDatabase()),
  v3TimeSourcesProvider.overrideWithValue(
    AsyncValue.data(V3TimeFixture.today().toSources()),
  ),
  v3TimePeopleProvider.overrideWithValue(kTimePagePeople),
  v3TimeAsksProvider.overrideWith((ref) => Stream.value(const [])),
];

LocalCalendarEvent plan(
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

/// The frame's Fri 23: Dinner for both against Ancy's team dinner.
V3TimeSources fridayClash() => timeSourcesWith(
  plans: [
    for (final p in V3TimeFixture.today().plans)
      if (!p.id.startsWith('plan_clash')) p,
    plan(
      'p_dinner',
      "Dinner at Riya and Karan's",
      DateTime(2026, 10, 23, 20),
      DateTime(2026, 10, 23, 22),
      'both',
    ),
    plan(
      'p_team',
      'Team dinner, Indiranagar',
      DateTime(2026, 10, 23, 20),
      DateTime(2026, 10, 23, 22),
      V3TimeFixture.ancyId,
    ),
  ],
);

Widget launcher(void Function(BuildContext) open) =>
    TimeSheetLauncher(open: open);

const _planName = 'Coffee with Meera and Arjun';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage = const FlutterSecureStorage();
  });

  group('frames', () {
    testWidgets('486-26276 Time', (t) async {
      await shot(
        t,
        '486-26276',
        const V3TimeTab(),
        height: 1194,
        overrides: calendarDayOverrides(),
      );
    });

    Future<void> day(
      WidgetTester t,
      String name,
      double h, {
      V3CalendarWho who = V3CalendarWho.together,
      V3CalendarShow show = V3CalendarShow.all,
      bool earlier = false,
      bool asks = false,
      DateTime? on,
      V3TimeSources? sources,
      V3GoldenCaptureCallback? onCapture,
    }) => shot(
      t,
      name,
      V3CalendarDayPage(
        hasBottomNav: false,
        initialDay: on,
        initialEarlierOpen: earlier ? true : null,
      ),
      height: h,
      overrides: [
        ...dayOverrides(asks: asks, sources: sources),
        calendarViewOverride(who),
      ],
      prefs: calendarPrefs(show: show),
      onCapture: onCapture,
    );

    testWidgets('486-26393 Day', (t) => day(t, '486-26393', 1596));
    testWidgets(
      '486-27468 Day earlier open',
      (t) => day(t, '486-27468', 2268, earlier: true),
    );
    testWidgets(
      '486-28780 Who menu',
      (t) => day(
        t,
        '486-28780',
        852,
        onCapture: tapThen([V3CalendarDayPage.whoPillKey]),
      ),
    );
    testWidgets(
      '486-28810 Day you',
      (t) => day(t, '486-28810', 1633, who: V3CalendarWho.viewer),
    );
    testWidgets(
      '486-30144 Day ask',
      (t) => day(t, '486-30144', 1801, asks: true),
    );
    testWidgets(
      '486-30704 Day plans only',
      (t) => day(
        t,
        '486-30704',
        1627,
        show: const V3CalendarShow(habits: false, routines: false),
      ),
    );
    testWidgets(
      '486-30961 Day Fri 23 clash',
      (t) => day(
        t,
        '486-30961',
        1145,
        on: DateTime.utc(2026, 10, 23),
        sources: fridayClash(),
      ),
    );

    Future<void> range(
      WidgetTester t,
      String name,
      Widget page,
      double h, {
      V3CalendarWho who = V3CalendarWho.together,
    }) => shot(
      t,
      name,
      page,
      height: h,
      overrides: [...dayOverrides(), calendarViewOverride(who)],
      prefs: calendarPrefs(),
    );

    testWidgets(
      '486-26934 Week',
      (t) => range(
        t,
        '486-26934',
        const V3CalendarWeekPage(hasBottomNav: false),
        1657,
      ),
    );
    testWidgets(
      '486-29282 Week you',
      (t) => range(
        t,
        '486-29282',
        const V3CalendarWeekPage(hasBottomNav: false),
        1543,
        who: V3CalendarWho.viewer,
      ),
    );
    testWidgets(
      '486-27237 Month',
      (t) => range(
        t,
        '486-27237',
        const V3CalendarMonthPage(hasBottomNav: false),
        1082,
      ),
    );
    testWidgets(
      '486-29576 Month you',
      (t) => range(
        t,
        '486-29576',
        const V3CalendarMonthPage(hasBottomNav: false),
        956,
        who: V3CalendarWho.viewer,
      ),
    );

    testWidgets('486-28588 Plan sheet', (t) async {
      await shot(
        t,
        '486-28588',
        timeSheetBackdrop(planSheetFor('plan_call_amma')),
        overrides: timeSheetOverrides(),
      );
    });
    testWidgets('486-28637 Routine sheet', (t) async {
      await shot(
        t,
        '486-28637',
        timeSheetBackdrop(routineSheetFor('re_walk')),
        overrides: timeSheetOverrides(),
      );
    });
    testWidgets('486-31426 Routine sheet yours', (t) async {
      await shot(
        t,
        '486-31426',
        timeSheetBackdrop(routineSheetFor('re_walk', fromList: true)),
        overrides: timeSheetOverrides(),
      );
    });

    testWidgets('486-29787 Add plan what', (t) async {
      await shot(
        t,
        '486-29787',
        timeSheetBackdrop(const V3AddPlanFlow(initialName: _planName)),
        overrides: addPlanOverrides(),
      );
    });
    testWidgets('486-29844 Add plan when once', (t) async {
      await shot(
        t,
        '486-29844',
        timeSheetBackdrop(
          const V3AddPlanFlow(
            initialName: _planName,
            initialStep: V3AddPlanStep.when,
          ),
        ),
        overrides: addPlanOverrides(),
      );
    });
    testWidgets('486-29895 Pick a day', (t) async {
      await shot(
        t,
        '486-29895',
        timeSheetBackdrop(
          Align(
            alignment: Alignment.bottomCenter,
            child: V3PickADaySheet(
              initial: AddPlanSlot(
                day: DateTime.utc(2026, 10, 23),
                startMinute: 19 * 60,
                endMinute: 21 * 60,
              ),
              who: AddPlanWho.both,
            ),
          ),
        ),
        overrides: addPlanOverrides(),
      );
    });
    testWidgets('486-30093 Add plan repeats', (t) async {
      await shot(
        t,
        '486-30093',
        timeSheetBackdrop(
          V3AddPlanFlow(
            initialName: 'Clean the bathroom',
            initialStep: V3AddPlanStep.when,
            initialWho: AddPlanWho.you,
            initialRepeat: AddPlanRepeat.weekly,
            initialDay: DateTime(2026, 10, 25),
          ),
        ),
        overrides: addPlanOverrides(),
      );
    });
    testWidgets('486-31241 Add plan clash', (t) async {
      await shot(
        t,
        '486-31241',
        timeSheetBackdrop(
          V3AddPlanFlow(
            initialName: _planName,
            initialStep: V3AddPlanStep.clash,
            initialDay: DateTime(2026, 10, 23),
          ),
        ),
        overrides: addPlanOverrides(
          sources: timeSourcesWith(
            plans: [
              ...V3TimeFixture.today().plans,
              LocalCalendarEvent(
                id: 'plan_dinner',
                homeId: V3TimeFixture.homeId,
                title: "Dinner at Riya and Karan's",
                startTime: DateTime(2026, 10, 23, 6),
                endTime: DateTime(2026, 10, 23, 23),
                isAllDay: false,
                createdAt: DateTime(2026, 10, 1),
                createdBy: V3TimeFixture.youId,
                owner: 'both',
              ),
            ],
          ),
        ),
      );
    });

    final bought = timeBoughtFromRows(V3TimeFixture.today().bills);

    testWidgets('486-31291 Routines', (t) async {
      await shot(
        t,
        '486-31291',
        const V3RoutinesPage(hasBottomNav: false),
        height: 1727,
        overrides: routinesOverrides(timeBought: bought),
      );
    });
    testWidgets('486-31602 Hand it over', (t) async {
      await shot(
        t,
        '486-31602',
        timeSheetBackdrop(
          const Align(
            alignment: Alignment.bottomCenter,
            child: V3HandOverSheet(routineEventId: 're_walk'),
          ),
        ),
        overrides: routinesOverrides(
          sources: V3TimeFixture.today().toSources(),
        ),
      );
    });
    testWidgets('486-31760 New routine', (t) async {
      await shot(
        t,
        '486-31760',
        timeSheetBackdrop(
          const V3RoutineForm(
            initialDraft: RoutineDraft(
              name: 'Take out the recycling',
              howOften: RoutineHowOften.someDays,
              days: [2, 5],
            ),
          ),
        ),
        height: 965,
        overrides: routinesOverrides(),
      );
    });
    testWidgets('486-31978 Bill Cook time bought', (t) async {
      final commitments = V3CommitmentFixtures.today();
      final cook = V3TimeFixture.today().bills.firstWhere((b) => b.id == 'u9');
      await shot(
        t,
        '486-31978',
        Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: V3Colors.bg),
            const ColoredBox(color: V3Colors.scrim),
            Align(
              alignment: Alignment.bottomCenter,
              child: Builder(
                builder: (context) => ConstrainedBox(
                  constraints: CoveMaxWidth.constraintsFor(context),
                  child: V3BillSheet(existingSubscription: cook),
                ),
              ),
            ),
          ],
        ),
        overrides: [
          ...commitments.providerOverrides(),
          v3TimeBoughtProvider.overrideWithValue(bought),
        ],
        clock: Clock.fixed(commitments.now),
      );
    });

    Future<void> habit(
      WidgetTester t,
      String name,
      Widget w,
      double h, {
      String dir = kBuilt,
      V3TimeSources? sources,
      V3GoldenCaptureCallback? onCapture,
    }) => shot(
      t,
      name,
      w,
      height: h,
      overrides: habitsOverrides(sources: sources),
      clock: Clock.fixed(kTimePageNow),
      dir: dir,
      onCapture: onCapture,
    );

    testWidgets(
      '486-32157 Habits',
      (t) =>
          habit(t, '486-32157', const V3HabitsPage(hasBottomNav: false), 1474),
    );
    testWidgets(
      '486-32418 Morning walk',
      (t) => habit(
        t,
        '486-32418',
        habitSheetPreview('h_walk', name: 'Morning walk'),
        1341,
      ),
    );
    testWidgets(
      '486-32590 Gym',
      (t) => habit(
        t,
        '486-32590',
        habitSheetPreview('h_gym', name: 'Gym'),
        1177,
      ),
    );
    const stretch = HabitFormDraft(name: 'Stretch');
    testWidgets(
      '486-32722 Add habit weekdays',
      (t) => habit(
        t,
        '486-32722',
        timeSheetBackdrop(const V3HabitForm(initialDraft: stretch)),
        852,
      ),
    );
    testWidgets(
      '486-32808 Add habit custom',
      (t) => habit(
        t,
        '486-32808',
        timeSheetBackdrop(
          V3HabitForm(
            initialDraft: stretch.withOften(
              HabitOften.custom,
              whenTouched: false,
            ),
          ),
        ),
        852,
      ),
    );
    testWidgets(
      '486-32884 Add habit times a week',
      (t) => habit(
        t,
        '486-32884',
        timeSheetBackdrop(
          V3HabitForm(
            initialDraft: const HabitFormDraft(
              name: 'Gym',
            ).withOften(HabitOften.timesAWeek, whenTouched: false),
          ),
        ),
        852,
      ),
    );
    testWidgets(
      '486-32958 Habit sticks',
      (t) => habit(
        t,
        '486-32958',
        V3HabitSticksPage(
          moment: HabitSticksMoment(
            habitId: 'h_walk',
            name: 'Morning walk',
            day: DateTime.utc(2026, 10, 21),
            partnerName: 'Ancy',
            together: 58,
          ),
          hasBottomNav: false,
        ),
        852,
      ),
    );

    testWidgets('486-11462 Home', (t) async {
      final f = V3SavingsFixtures.today();
      await shot(
        t,
        '486-11462',
        const V3Home(),
        height: 1685,
        overrides: [...f.providerOverrides(), ...homeTime()],
        clock: Clock.fixed(f.now),
        prefs: const {},
      );
    });
  });

  group('unframed', () {
    const u = kUnframed;
    final todayPlans = V3TimeFixture.today().plans;
    V3TimeSources withPlans(List<LocalCalendarEvent> plans) =>
        timeSourcesWith(plans: plans);
    final busyEvening = withPlans([
      ...todayPlans,
      plan(
        'p_busy',
        'Busy evening',
        DateTime(2026, 10, 21, 18),
        DateTime(2026, 10, 21, 23, 30),
        'both',
      ),
    ]);
    final failed = AsyncValue<V3TimeSources>.error(
      StateError('x'),
      StackTrace.empty,
    );

    // Time page (V3.7c).
    testWidgets('time_day_one', (t) async {
      await shot(
        t,
        'time_day_one',
        const V3TimeTab(),
        dir: u,
        overrides: calendarDayOverrides(
          sources: AsyncValue.data(V3TimeFixture.dayOne().toSources()),
        ),
      );
    });
    testWidgets('time_next_up_empty', (t) async {
      await shot(
        t,
        'time_next_up_empty',
        const V3TimeTab(),
        dir: u,
        overrides: calendarDayOverrides(sources: AsyncValue.data(withPlans([]))),
      );
    });
    testWidgets('time_next_up_later_day', (t) async {
      await shot(
        t,
        'time_next_up_later_day',
        const V3TimeTab(),
        dir: u,
        overrides: calendarDayOverrides(
          sources: AsyncValue.data(
            withPlans([
              for (final p in todayPlans)
                if (p.id != 'plan_call_amma') p,
            ]),
          ),
        ),
      );
    });
    testWidgets('time_no_free_time', (t) async {
      await shot(
        t,
        'time_no_free_time',
        const V3TimeTab(),
        dir: u,
        overrides: calendarDayOverrides(sources: AsyncValue.data(busyEvening)),
      );
    });
    testWidgets('time_error', (t) async {
      await shot(
        t,
        'time_error',
        const V3TimeTab(),
        dir: u,
        overrides: calendarDayOverrides(sources: failed),
      );
    });
    testWidgets('time_ask_card', (t) async {
      await shot(
        t,
        'time_ask_card',
        const V3TimeTab(),
        dir: u,
        overrides: [
          ...calendarDayOverrides(),
          v3TimeAsksProvider.overrideWith(
            (ref) => Stream.value(V3TimeFixture.today().asks),
          ),
        ],
      );
    });

    // Day page (V3.7d).
    Future<void> day(
      WidgetTester t,
      String name, {
      DateTime? on,
      V3TimeSources? sources,
      AsyncValue<V3TimeSources>? async,
      V3CalendarWho who = V3CalendarWho.together,
      double h = 1400,
    }) => shot(
      t,
      name,
      V3CalendarDayPage(hasBottomNav: false, initialDay: on),
      height: h,
      dir: u,
      prefs: calendarPrefs(),
      overrides: [
        ...calendarDayOverrides(
          who: who,
          sources: async ?? (sources == null ? null : AsyncValue.data(sources)),
        ),
        v3TimeAsksProvider.overrideWith((ref) => Stream.value(const [])),
      ],
    );
    testWidgets(
      'day_later_day',
      (t) => day(t, 'day_later_day', on: DateTime.utc(2026, 10, 22)),
    );
    testWidgets(
      'day_past_day',
      (t) => day(t, 'day_past_day', on: DateTime.utc(2026, 10, 20)),
    );
    testWidgets(
      'day_no_free_window',
      (t) => day(t, 'day_no_free_window', sources: busyEvening),
    );
    testWidgets(
      'day_partner_view',
      (t) => day(t, 'day_partner_view', who: V3CalendarWho.partner),
    );
    testWidgets('day_error', (t) => day(t, 'day_error', async: failed));
    testWidgets(
      'day_own_clash',
      (t) => day(t, 'day_own_clash', on: DateTime.utc(2026, 10, 23)),
    );

    // Week and Month (V3.7e).
    Future<void> range(
      WidgetTester t,
      String name,
      Widget page, {
      V3TimeSources? sources,
      AsyncValue<V3TimeSources>? async,
      DateTime? now,
      double h = 1400,
    }) => shot(
      t,
      name,
      page,
      height: h,
      dir: u,
      clock: now == null ? null : Clock.fixed(now),
      overrides: [
        ...calendarDayOverrides(
          sources: async ?? (sources == null ? null : AsyncValue.data(sources)),
          now: now,
        ),
        v3TimeAsksProvider.overrideWith((ref) => Stream.value(const [])),
      ],
    );
    testWidgets(
      'week_next_week',
      (t) => range(
        t,
        'week_next_week',
        V3CalendarWeekPage(
          hasBottomNav: false,
          initialDay: DateTime.utc(2026, 10, 28),
        ),
      ),
    );
    testWidgets(
      'week_last_week',
      (t) => range(
        t,
        'week_last_week',
        V3CalendarWeekPage(
          hasBottomNav: false,
          initialDay: DateTime.utc(2026, 10, 14),
        ),
      ),
    );
    testWidgets(
      'week_today_before_5pm',
      (t) => range(
        t,
        'week_today_before_5pm',
        const V3CalendarWeekPage(hasBottomNav: false),
        now: DateTime(2026, 10, 21, 14),
      ),
    );
    testWidgets(
      'week_error',
      (t) => range(
        t,
        'week_error',
        const V3CalendarWeekPage(hasBottomNav: false),
        async: failed,
        h: 852,
      ),
    );
    testWidgets(
      'month_empty',
      (t) => range(
        t,
        'month_empty',
        V3CalendarMonthPage(
          hasBottomNav: false,
          initialDay: DateTime.utc(2026, 11, 16),
        ),
        sources: withPlans([]),
        h: 1000,
      ),
    );

    // Plan and routine sheets (V3.7f).
    Future<void> planSheet(WidgetTester t, String name, List<Key> taps) => shot(
      t,
      name,
      timeSheetBackdrop(planSheetFor('plan_call_amma')),
      dir: u,
      overrides: timeSheetOverrides(),
      onCapture: tapThen(taps),
    );
    testWidgets(
      'plan_time_picker',
      (t) => planSheet(t, 'plan_time_picker', [V3PlanSheet.editKey, V3EditPlanForm.timeKey]),
    );
    testWidgets(
      'plan_move_it',
      (t) => planSheet(t, 'plan_move_it', [V3PlanSheet.moveKey]),
    );
    testWidgets(
      'plan_repeats_picker',
      (t) => planSheet(t, 'plan_repeats_picker', [V3PlanSheet.editKey, V3EditPlanForm.repeatsKey]),
    );
    testWidgets(
      'plan_who_picker',
      (t) => planSheet(t, 'plan_who_picker', [V3PlanSheet.editKey, V3EditPlanForm.whoKey]),
    );
    testWidgets(
      'plan_reminder_picker',
      (t) => planSheet(t, 'plan_reminder_picker', [V3PlanSheet.editKey, V3EditPlanForm.reminderKey]),
    );
    testWidgets(
      'plan_cancel_confirm',
      (t) => planSheet(t, 'plan_cancel_confirm', [V3PlanSheet.cancelKey]),
    );
    testWidgets('routine_days_picker', (t) async {
      await shot(
        t,
        'routine_days_picker',
        timeSheetBackdrop(routineSheetFor('re_walk')),
        dir: u,
        overrides: timeSheetOverrides(),
        onCapture: tapThen([V3RoutineSheet.editKey]),
      );
    });
    testWidgets('routine_sheet_ancys', (t) async {
      await shot(
        t,
        'routine_sheet_ancys',
        timeSheetBackdrop(routineSheetFor('re_pets_dinner', fromList: true)),
        dir: u,
        overrides: timeSheetOverrides(),
      );
    });

    // Add plan (V3.7g, V3.7h).
    testWidgets('add_plan_for_ancy', (t) async {
      await shot(
        t,
        'add_plan_for_ancy',
        timeSheetBackdrop(
          const V3AddPlanFlow(
            initialName: _planName,
            initialStep: V3AddPlanStep.when,
            initialWho: AddPlanWho.partner,
          ),
        ),
        dir: u,
        overrides: addPlanOverrides(),
      );
    });
    testWidgets('add_plan_time_picker', (t) async {
      await shot(
        t,
        'add_plan_time_picker',
        timeSheetBackdrop(
          const V3AddPlanFlow(
            initialName: _planName,
            initialStep: V3AddPlanStep.when,
          ),
        ),
        dir: u,
        overrides: addPlanOverrides(),
        onCapture: tapThen([V3AddPlanFlow.timeKey]),
      );
    });
    Widget pick(AddPlanWho who) => timeSheetBackdrop(
      Align(
        alignment: Alignment.bottomCenter,
        child: V3PickADaySheet(
          initial: AddPlanSlot(
            day: DateTime.utc(2026, 10, 23),
            startMinute: 19 * 60,
            endMinute: 21 * 60,
          ),
          who: who,
        ),
      ),
    );
    testWidgets('pick_a_day_you', (t) async {
      await shot(
        t,
        'pick_a_day_you',
        pick(AddPlanWho.you),
        dir: u,
        overrides: addPlanOverrides(),
      );
    });
    testWidgets('pick_a_day_starts_picker', (t) async {
      await shot(
        t,
        'pick_a_day_starts_picker',
        pick(AddPlanWho.both),
        dir: u,
        overrides: addPlanOverrides(),
        onCapture: tapThen([V3PickADaySheet.startsKey]),
      );
    });

    // Routines (V3.7i, V3.7j).
    testWidgets('routines_empty', (t) async {
      await shot(
        t,
        'routines_empty',
        const V3RoutinesPage(hasBottomNav: false),
        dir: u,
        overrides: routinesOverrides(
          sources: timeSourcesWith(noRoutines: true),
        ),
      );
    });
    testWidgets('routines_error', (t) async {
      await shot(
        t,
        'routines_error',
        const V3RoutinesPage(hasBottomNav: false),
        dir: u,
        overrides: [
          ...calendarDayOverrides(sources: failed),
          v3TimeBoughtProvider.overrideWithValue(const TimeBought([])),
          v3AsksNowProvider.overrideWithValue(const <LocalTimeAsk>[]),
          v3RoutineWriterProvider.overrideWithValue(FakeRoutineWriter()),
        ],
      );
    });
    Future<void> form(
      WidgetTester t,
      String name,
      V3RoutineForm f, [
      List<Key> taps = const [],
    ]) => shot(
      t,
      name,
      timeSheetBackdrop(f),
      height: 965,
      dir: u,
      overrides: routinesOverrides(),
      onCapture: taps.isEmpty ? null : tapThen(taps),
    );
    testWidgets(
      'routine_edit',
      (t) => form(
        t,
        'routine_edit',
        const V3RoutineForm(routineEventId: 're_walk'),
      ),
    );
    testWidgets(
      'routine_stop_confirm',
      (t) => form(
        t,
        'routine_stop_confirm',
        const V3RoutineForm(routineEventId: 're_walk'),
        [V3RoutineForm.stopKey],
      ),
    );
    const monthly = V3RoutineForm(
      initialDraft: RoutineDraft(
        name: 'Book the gas cylinder',
        howOften: RoutineHowOften.everyMonth,
      ),
    );
    testWidgets(
      'routine_every_month_day',
      (t) => form(t, 'routine_every_month_day', monthly),
    );
    testWidgets(
      'routine_day_of_month_picker',
      (t) => form(t, 'routine_day_of_month_picker', monthly, [
        V3RoutineForm.dayOfMonthKey,
      ]),
    );
    testWidgets(
      'routine_remind_picker',
      (t) => form(t, 'routine_remind_picker', const V3RoutineForm(), [
        V3RoutineForm.remindKey,
      ]),
    );
    testWidgets(
      'routine_takes_picker',
      (t) => form(t, 'routine_takes_picker', const V3RoutineForm(), [
        V3RoutineForm.takesKey,
      ]),
    );
    testWidgets(
      'routine_time_picker',
      (t) => form(t, 'routine_time_picker', const V3RoutineForm(), [
        V3RoutineForm.timeKey,
      ]),
    );
    testWidgets('bill_buys_time', (t) async {
      final commitments = V3CommitmentFixtures.today();
      final cook = V3TimeFixture.today().bills.firstWhere((b) => b.id == 'u9');
      await shot(
        t,
        'bill_buys_time',
        Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: V3Colors.bg),
            const ColoredBox(color: V3Colors.scrim),
            Align(
              alignment: Alignment.bottomCenter,
              child: Builder(
                builder: (context) => ConstrainedBox(
                  constraints: CoveMaxWidth.constraintsFor(context),
                  child: V3BillSheet(existingSubscription: cook),
                ),
              ),
            ),
          ],
        ),
        dir: u,
        overrides: [
          ...commitments.providerOverrides(),
          v3TimeBoughtProvider.overrideWithValue(
            timeBoughtFromRows(V3TimeFixture.today().bills),
          ),
        ],
        clock: Clock.fixed(commitments.now),
        onCapture: showKey(V3BuysTimeField.hoursKey),
      );
    });

    // Habits (V3.7k, V3.7l).
    Future<void> habit(
      WidgetTester t,
      String name,
      Widget w, {
      V3TimeSources? sources,
      AsyncValue<V3TimeSources>? async,
      V3GoldenCaptureCallback? onCapture,
      double h = 852,
    }) => shot(
      t,
      name,
      w,
      height: h,
      dir: u,
      clock: Clock.fixed(kTimePageNow),
      overrides: async == null
          ? habitsOverrides(sources: sources)
          : [
              ...calendarDayOverrides(sources: async),
              v3HabitWriterProvider.overrideWithValue(FakeHabitWriter()),
            ],
      onCapture: onCapture,
    );
    final walk = habitSheetPreview('h_walk', name: 'Morning walk');
    testWidgets(
      'habit_pause_sheet',
      (t) => habit(
        t,
        'habit_pause_sheet',
        walk,
        onCapture: tapThen([V3HabitView.pauseKey]),
      ),
    );
    testWidgets(
      'habit_stop_confirm',
      (t) => habit(
        t,
        'habit_stop_confirm',
        walk,
        onCapture: tapThen([V3HabitView.stopKey]),
      ),
    );
    testWidgets(
      'habit_one_miss_is_fine',
      (t) => habit(t, 'habit_one_miss_is_fine', const V3RestDaysPage(member: V3TimeFixture.youId)),
    );
    testWidgets(
      'habits_stopped_list',
      (t) => habit(
        t,
        'habits_stopped_list',
        const V3HabitsPage(hasBottomNav: false),
        onCapture: showKey(V3HabitsPage.stoppedKey),
        sources: HabitsFixture.sources(
          habits: [
            ...HabitsFixture.habits(),
            habitRow(
              'h_stretch',
              'Stretch',
              startedOn: '2026-07-01',
              stoppedAt: DateTime.utc(2026, 9, 30),
            ),
          ],
        ),
      ),
    );
    testWidgets(
      'habits_day_one',
      (t) => habit(
        t,
        'habits_day_one',
        const V3HabitsPage(hasBottomNav: false),
        sources: HabitsFixture.sources(habits: const [], checkins: const []),
      ),
    );
    testWidgets(
      'habits_error',
      (t) => habit(
        t,
        'habits_error',
        const V3HabitsPage(hasBottomNav: false),
        async: failed,
      ),
    );
    testWidgets(
      'habits_ancys_view',
      (t) => habit(
        t,
        'habits_ancys_view',
        const V3HabitsPage(
          hasBottomNav: false,
          initialWho: V3View.partner,
        ),
        h: 1474,
      ),
    );
    Future<void> habitForm(
      WidgetTester t,
      String name,
      V3HabitForm f, [
      List<Key> taps = const [],
    ]) => habit(
      t,
      name,
      timeSheetBackdrop(f),
      onCapture: taps.isEmpty ? null : tapThen(taps),
    );
    testWidgets(
      'habit_when_picker',
      (t) => habitForm(
        t,
        'habit_when_picker',
        const V3HabitForm(initialDraft: HabitFormDraft(name: 'Stretch')),
        [V3HabitForm.whenKey],
      ),
    );
    testWidgets(
      'habit_remind_picker',
      (t) => habitForm(
        t,
        'habit_remind_picker',
        const V3HabitForm(initialDraft: HabitFormDraft(name: 'Stretch')),
        [V3HabitForm.remindKey],
      ),
    );
    testWidgets(
      'habit_edit',
      (t) => habitForm(t, 'habit_edit', const V3HabitForm(habitId: 'h_walk')),
    );
    testWidgets('habit_sticks_card', (t) async {
      final from = DateTime.utc(2026, 8, 17);
      final checkins = <LocalHabitCheckin>[
        for (
          var d = from;
          !d.isAfter(DateTime.utc(2026, 10, 21));
          d = addDays(d, 1)
        )
          checkin('h_s', d, kYou),
      ];
      await habit(
        t,
        'habit_sticks_card',
        const V3HabitsPage(hasBottomNav: false),
        sources: V3TimeSources(
          habits: [
            habitRow(
              'h_s',
              'Morning walk',
              whenKind: 'morning',
              whenMinutes: 7 * 60,
              startedOn: isoDate(from),
            ),
          ],
          checkins: checkins,
        ),
      );
    });

    // Home (V3.7m).
    testWidgets('home_ask_card', (t) async {
      final f = V3SavingsFixtures.today();
      await shot(
        t,
        'home_ask_card',
        const V3Home(),
        dir: u,
        overrides: [
          ...f.providerOverrides(),
          ...homeTime(asks: V3TimeFixture.today().asks),
        ],
        clock: Clock.fixed(f.now),
        prefs: const {},
        passes: 1,
      );
    });
  });
}
