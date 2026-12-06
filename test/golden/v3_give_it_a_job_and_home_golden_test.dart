import 'package:clock/clock.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/habits/habit_streak_calculator.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

class _GoldenStubDb extends Fake implements AppDatabase {
  @override
  Future<void> close() async {}
}

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopSubscriptionController extends Fake
    implements SubscriptionController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

class _FakeReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _FixedSavingsSource implements MoneySavingsSource {
  final MoneySavingsSnapshot snapshot;
  const _FixedSavingsSource(this.snapshot);

  @override
  MoneySavingsSnapshot savingsForMonth({
    required String month,
    required DateTime now,
  }) =>
      snapshot;
}

const _kPhase6SavingsFixture = _FixedSavingsSource(
  MoneySavingsSnapshot(
    savedThisMonth: 19000,
    savedSoFar: 648500,
    hasData: true,
  ),
);

List<Override> _buildHomeShellOverrides(
  V3MoneyFixture fixture, {
  List<MoneyGoalSummary>? goals,
  MoneySavingsSource? savingsSource,
  List<LocalMoneyDateMark>? moneyDateMarks,
  bool includePopulatedWidgets = true,
}) {
  final list = LocalList(
    id: 'list_1',
    homeId: fixture.home.id,
    name: 'General',
    isArchived: false,
    createdAt: fixture.now,
    createdBy: V3MoneyFixture.viewerUserId,
  );
  final listItems = includePopulatedWidgets
      ? <LocalListItem>[
          LocalListItem(
            id: 'item_1',
            homeId: fixture.home.id,
            listId: 'list_1',
            title: 'Dishwasher tablets',
            isCompleted: false,
            owner: V3MoneyFixture.partnerUserId,
            createdAt: fixture.now,
            createdBy: V3MoneyFixture.partnerUserId,
          ),
          LocalListItem(
            id: 'item_2',
            homeId: fixture.home.id,
            listId: 'list_1',
            title: 'Gas cylinder',
            isCompleted: false,
            owner: V3MoneyFixture.viewerUserId,
            createdAt: fixture.now,
            createdBy: V3MoneyFixture.viewerUserId,
          ),
        ]
      : const <LocalListItem>[];

  final readHabit = LocalHabit(
    id: 'hab_read',
    homeId: fixture.home.id,
    name: 'Read before bed',
    cadence: 'daily',
    targetDaysPerWeek: 7,
    isArchived: false,
    createdBy: V3MoneyFixture.viewerUserId,
    createdAt: DateTime(2026, 6, 1),
  );
  final readCheckins = includePopulatedWidgets
      ? List<LocalHabitCheckin>.generate(17, (i) {
          final day = DateTime(2026, 10, 31 - i);
          return LocalHabitCheckin(
            id: 'chk_read_$i',
            homeId: fixture.home.id,
            habitId: 'hab_read',
            memberId: V3MoneyFixture.viewerUserId,
            checkinDate: HabitStreakCalculator.formatDate(day),
            createdAt: day,
          );
        })
      : const <LocalHabitCheckin>[];

  final calendarEvents = includePopulatedWidgets
      ? <LocalCalendarEvent>[
          LocalCalendarEvent(
            id: 'ev_amma',
            homeId: fixture.home.id,
            title: 'Call with Amma',
            startTime: DateTime(2026, 11, 1, 10, 50),
            endTime: DateTime(2026, 11, 1, 11, 20),
            isAllDay: false,
            owner: 'both',
            createdBy: V3MoneyFixture.viewerUserId,
            createdAt: fixture.now,
          ),
        ]
      : const <LocalCalendarEvent>[];

  return <Override>[
    appDatabaseProvider.overrideWithValue(_GoldenStubDb()),
    ...fixture.providerOverrides(
      goals: goals,
      savingsSource: savingsSource,
      moneyDateMarks: moneyDateMarks,
    ),
    checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    activeHomeHabitsProvider.overrideWithValue(
      AsyncData<List<LocalHabit>>(
        includePopulatedWidgets ? <LocalHabit>[readHabit] : const <LocalHabit>[],
      ),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWithValue(
      AsyncData<List<LocalHabitCheckin>>(readCheckins),
    ),
    activeHomeCalendarEventsProvider.overrideWithValue(
      AsyncData<List<LocalCalendarEvent>>(calendarEvents),
    ),
    activeHomeRoutinesProvider.overrideWithValue(
      const AsyncData<List<Routine>>(<Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWithValue(
      const AsyncData<List<RoutineEvent>>(<RoutineEvent>[]),
    ),
    activeHomeListsProvider.overrideWithValue(
      AsyncData<List<LocalList>>(
        includePopulatedWidgets ? <LocalList>[list] : const <LocalList>[],
      ),
    ),
    activeHomeListItemsProvider.overrideWith(
      (_, _) => Stream<List<LocalListItem>>.value(listItems),
    ),
    activeHomeAllListItemsProvider.overrideWithValue(
      AsyncData<List<LocalListItem>>(listItems),
    ),
    activeHomeOutboxProvider.overrideWithValue(
      const AsyncData<List<LocalOutboxEvent>>(<LocalOutboxEvent>[]),
    ),
    subscriptionControllerProvider.overrideWithValue(
      _NoopSubscriptionController(),
    ),
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(_NoopListController()),
    pendingDeleteIdsProvider(PendingDeleteKind.habit)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.event)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.routineEvent)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.listItem)
        .overrideWithValue(const <String>{}),
  ];
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SelectedHomeHabitIdNotifier.resetTestState();
    V3HomeLayoutNotifier.resetTestState();
    V3HomePhotoNotifier.resetTestState();
    V3HomeReportCardDismissedNotifier.resetTestState();
    V3HomePaydayCardDismissedNotifier.resetTestState();
    V3ReportAutoOpenDismissedNotifier.resetTestState();
    V3MonthReportAutoOpenGate.resetTestState();
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
  });

  group('V3.3h — Give it a job sheet & Home states goldens (320 / 411 / 840)', () {
    testWidgets('Give it a job sheet from fixtures (486:12632, 320 / 411 / 840)', (tester) async {
      final monthEnd = V3MoneyFixtures.monthEnd();
      await v3AtomGoldenMatrix(
        tester,
        'v3_give_it_a_job_sheet',
        () => const V3GiveItAJobSheet(
          savingsSublineOverride: 'SIPs on the 25th',
        ),
        height: 1200,
        padding: EdgeInsets.zero,
        alignment: Alignment.bottomCenter,
        overrides: monthEnd.providerOverrides(
          goals: V3IncomeFixtures.sampleGoals,
          savingsSource: _kPhase6SavingsFixture,
        ),
        clock: Clock.fixed(monthEnd.now),
      );
    });

    testWidgets('Home — Payday after the report (486:11813, 1x + 2x)', (tester) async {
      final monthEnd = V3MoneyFixtures.monthEnd();
      final seenOctober = <LocalMoneyDateMark>[
        LocalMoneyDateMark(
          homeId: monthEnd.home.id,
          month: '2026-10',
          userId: V3MoneyFixture.viewerUserId,
          seenAt: DateTime.utc(2026, 11, 1, 9, 0),
        ),
      ];

      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_payday_after_report',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        overrides: _buildHomeShellOverrides(
          monthEnd,
          goals: V3IncomeFixtures.sampleGoals,
          savingsSource: _kPhase6SavingsFixture,
          moneyDateMarks: seenOctober,
        ),
        clock: Clock.fixed(monthEnd.now),
      );
    });

    testWidgets('Home — Month end report ready (486:11744, 1x + 2x)', (tester) async {
      final monthEnd = V3MoneyFixtures.monthEnd();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_month_end_report_ready',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        overrides: _buildHomeShellOverrides(
          monthEnd,
          goals: V3IncomeFixtures.sampleGoals,
          savingsSource: _kPhase6SavingsFixture,
          moneyDateMarks: const <LocalMoneyDateMark>[],
        ),
        clock: Clock.fixed(monthEnd.now),
      );
    });

    testWidgets('Home — Day one (486:35617, 1x + 2x)', (tester) async {
      final dayOne = V3MoneyFixtures.dayOne(
        viewerName: 'Saba',
        partnerName: 'Ancy',
      );
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_day_one',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        // V3.9b: 393 and the short 320 by 568 screen.
        widths: const [Size(393, 852), Size(320, 568), CoveWidth.phone, CoveWidth.wide],
        overrides: _buildHomeShellOverrides(
          dayOne,
          includePopulatedWidgets: false,
        ),
        clock: Clock.fixed(dayOne.now),
      );
    });

    // V3.12h: at 200 percent on 320 x 568 the first step's burnt button is
    // reachable: scrolled into view, nothing clipped.
    testWidgets('Home — Day one, first step at 200% on 320 x 568', (tester) async {
      final dayOne = V3MoneyFixtures.dayOne(
        viewerName: 'Saba',
        partnerName: 'Ancy',
      );
      await v3ScreenGoldenMatrix(
        tester,
        'v3_home_day_one_first_step',
        V3Shell(
          selected: V3NavPlace.home,
          onSelect: (_) {},
          onAdd: () {},
          enableAutoReport: false,
        ),
        widths: const [Size(320, 568)],
        textScales: const [2.0],
        overrides: _buildHomeShellOverrides(
          dayOne,
          includePopulatedWidgets: false,
        ),
        clock: Clock.fixed(dayOne.now),
        onCapture: (tester, path, size, scale) async {
          final button = find.byKey(V3DayOneSteps.firstButtonKey);
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
          expect(tester.getRect(button).right, lessThanOrEqualTo(size.width));
          await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
        },
      );
    });
  });
}

/// V3.9i: the Home day one overrides, shared with the release walk.
List<Override> homeDayOneShellOverrides(V3MoneyFixture fixture) =>
    _buildHomeShellOverrides(fixture, includePopulatedWidgets: false);
