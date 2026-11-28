// Phase 3 (V3.3i) accessibility & text-scale surface definitions for Cove v3
// Money overview, Income page, Add/Edit income sheets & pickers, Monthly
// report sheet, Give it a job sheet, Home Phase 3 state cards & Day-one setup,
// and income-enabled Add keypad / Budget setup surfaces.
//
// All v3 surfaces run in light mode (`modes: [Brightness.light]`) using
// `buildV3GoldenTheme()` and zero baseline skips.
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
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'a11y_harness.dart';

class _EmptyPhase3Reminders extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _Phase3A11yStubDb extends Fake implements AppDatabase {
  @override
  Future<void> close() async {}
}

class _NoopPhase3ExpenseController extends Fake implements ExpenseController {}

class _NoopPhase3SubscriptionController extends Fake
    implements SubscriptionController {}

class _NoopPhase3ListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

Widget _wrapV3Phase3SheetSurface(Widget sheet) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: V3Colors.scrim),
        Align(
          alignment: Alignment.bottomCenter,
          child: wrapInAppShellConstraint(sheet),
        ),
      ],
    ),
  );
}

List<Override> _homeExtraStreamOverrides({
  required String homeId,
  required DateTime now,
  bool populated = true,
}) {
  final baseStubs = <Override>[
    appDatabaseProvider.overrideWithValue(_Phase3A11yStubDb()),
    checkinRemindersProvider.overrideWith(_EmptyPhase3Reminders.new),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    subscriptionControllerProvider.overrideWithValue(
      _NoopPhase3SubscriptionController(),
    ),
    expenseControllerProvider.overrideWithValue(_NoopPhase3ExpenseController()),
    listControllerProvider.overrideWithValue(_NoopPhase3ListController()),
    pendingDeleteIdsProvider(PendingDeleteKind.habit)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.event)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.routineEvent)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.listItem)
        .overrideWithValue(const <String>{}),
  ];

  if (!populated) {
    return <Override>[
      ...baseStubs,
      activeHomeCalendarEventsProvider.overrideWithValue(
        const AsyncData<List<LocalCalendarEvent>>(<LocalCalendarEvent>[]),
      ),
      activeHomeRoutinesProvider.overrideWithValue(
        const AsyncData<List<Routine>>(<Routine>[]),
      ),
      activeHomeAllRoutineEventsProvider.overrideWithValue(
        const AsyncData<List<RoutineEvent>>(<RoutineEvent>[]),
      ),
      activeHomeHabitsProvider.overrideWithValue(
        const AsyncData<List<LocalHabit>>(<LocalHabit>[]),
      ),
      activeHomeAllHabitCheckinsProvider.overrideWithValue(
        const AsyncData<List<LocalHabitCheckin>>(<LocalHabitCheckin>[]),
      ),
      activeHomeListsProvider.overrideWithValue(
        const AsyncData<List<LocalList>>(<LocalList>[]),
      ),
      activeHomeListItemsProvider.overrideWith(
        (_, _) => Stream<List<LocalListItem>>.value(const <LocalListItem>[]),
      ),
      activeHomeAllListItemsProvider.overrideWithValue(
        const AsyncData<List<LocalListItem>>(<LocalListItem>[]),
      ),
      activeHomeOutboxProvider.overrideWithValue(
        const AsyncData<List<LocalOutboxEvent>>(<LocalOutboxEvent>[]),
      ),
    ];
  }

  final readHabit = LocalHabit(
    id: 'hab_read',
    homeId: homeId,
    name: 'Read before bed',
    cadence: 'daily',
    targetDaysPerWeek: 7,
    isArchived: false,
    createdBy: V3MoneyFixture.viewerUserId,
    createdAt: DateTime(2026, 1, 1),
  );
  final checkins = List<LocalHabitCheckin>.generate(17, (i) {
    final day = DateTime(now.year, now.month, now.day - 1 - i);
    return LocalHabitCheckin(
      id: 'chk_p3_$i',
      homeId: homeId,
      habitId: 'hab_read',
      memberId: V3MoneyFixture.viewerUserId,
      checkinDate: HabitStreakCalculator.formatDate(day),
      createdAt: day,
    );
  });
  final list = LocalList(
    id: 'list_p3_1',
    homeId: homeId,
    name: 'Home',
    isArchived: false,
    createdAt: DateTime(2026, 1, 1),
    createdBy: V3MoneyFixture.viewerUserId,
  );
  final items = <LocalListItem>[
    LocalListItem(
      id: 'item_p3_1',
      homeId: homeId,
      listId: 'list_p3_1',
      title: 'Dishwasher tablets',
      isCompleted: false,
      owner: V3MoneyFixture.partnerUserId,
      createdAt: now,
      createdBy: V3MoneyFixture.partnerUserId,
    ),
    LocalListItem(
      id: 'item_p3_2',
      homeId: homeId,
      listId: 'list_p3_1',
      title: 'Gas cylinder',
      isCompleted: false,
      owner: V3MoneyFixture.viewerUserId,
      createdAt: now,
      createdBy: V3MoneyFixture.viewerUserId,
    ),
  ];

  return <Override>[
    ...baseStubs,
    activeHomeCalendarEventsProvider.overrideWithValue(
      AsyncData<List<LocalCalendarEvent>>(<LocalCalendarEvent>[
        LocalCalendarEvent(
          id: 'ev_p3_1',
          homeId: homeId,
          title: 'Call with Amma',
          startTime: DateTime(now.year, now.month, now.day, 19, 0),
          endTime: DateTime(now.year, now.month, now.day, 19, 30),
          isAllDay: false,
          owner: 'both',
          createdBy: V3MoneyFixture.viewerUserId,
          createdAt: now,
        ),
      ]),
    ),
    activeHomeRoutinesProvider.overrideWithValue(
      const AsyncData<List<Routine>>(<Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWithValue(
      const AsyncData<List<RoutineEvent>>(<RoutineEvent>[]),
    ),
    activeHomeHabitsProvider.overrideWithValue(
      AsyncData<List<LocalHabit>>(<LocalHabit>[readHabit]),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWithValue(
      AsyncData<List<LocalHabitCheckin>>(checkins),
    ),
    activeHomeListsProvider.overrideWithValue(
      AsyncData<List<LocalList>>(<LocalList>[list]),
    ),
    activeHomeListItemsProvider.overrideWith(
      (_, _) => Stream<List<LocalListItem>>.value(items),
    ),
    activeHomeAllListItemsProvider.overrideWithValue(
      AsyncData<List<LocalListItem>>(items),
    ),
    activeHomeOutboxProvider.overrideWithValue(
      const AsyncData<List<LocalOutboxEvent>>(<LocalOutboxEvent>[]),
    ),
  ];
}

A11ySurface _v3MoneySurface({
  required String id,
  required String title,
  required String category,
  required DateTime now,
  required List<Override> Function() overrides,
  required Widget Function() build,
  Widget Function(Widget)? wrap,
  Future<void> Function(WidgetTester tester)? afterPump,
}) {
  return A11ySurface(
    id: id,
    title: title,
    category: category,
    build: build,
    overrides: overrides,
    wrap: wrap,
    clock: Clock.fixed(now),
    modes: const <Brightness>[Brightness.light],
    themeOverride: buildV3GoldenTheme(),
    afterPump: afterPump,
  );
}

List<A11ySurface> buildV3Phase3ScreenA11ySurfaces() {
  final today = V3MoneyFixtures.today();
  final dayOne = V3MoneyFixtures.dayOne();
  final missed = V3MoneyFixtures.missedPayment();
  final over = V3MoneyFixtures.overBudget();
  final monthEnd = V3MoneyFixtures.monthEnd();
  final overPay = V3IncomeFixtures.overBudget();

  final seenOctTime = DateTime.utc(2026, 11, 1, 9, 0);
  final seenOctoberMarks = <LocalMoneyDateMark>[
    LocalMoneyDateMark(
      homeId: monthEnd.home.id,
      month: '2026-10',
      userId: V3MoneyFixture.viewerUserId,
      seenAt: seenOctTime,
    ),
    LocalMoneyDateMark(
      homeId: monthEnd.home.id,
      month: '2026-10',
      userId: V3MoneyFixture.partnerUserId,
      seenAt: seenOctTime,
    ),
  ];

  return <A11ySurface>[
    _v3MoneySurface(
      id: 'v3_money_page',
      title: 'V3MoneyPage (Today · 21 Oct)',
      category: 'Screens',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => const V3MoneyPage(),
      wrap: wrapInAppShellConstraint,
    ),
    _v3MoneySurface(
      id: 'v3_money_day_one',
      title: 'V3MoneyPage (Day one · 1 Jun)',
      category: 'Screens',
      now: dayOne.now,
      overrides: dayOne.providerOverrides,
      build: () => const V3MoneyPage(),
      wrap: wrapInAppShellConstraint,
    ),
    _v3MoneySurface(
      id: 'v3_money_missed_payment',
      title: 'V3MoneyPage (Missed a payment · 26 Oct)',
      category: 'Screens',
      now: missed.now,
      overrides: missed.providerOverrides,
      build: () => const V3MoneyPage(),
      wrap: wrapInAppShellConstraint,
    ),
    _v3MoneySurface(
      id: 'v3_money_over_budget',
      title: 'V3MoneyPage (Over budget · 30 Oct)',
      category: 'Screens',
      now: over.now,
      overrides: over.providerOverrides,
      build: () => const V3MoneyPage(),
      wrap: wrapInAppShellConstraint,
    ),
    _v3MoneySurface(
      id: 'v3_money_month_end',
      title: 'V3MoneyPage (Month end · 1 Nov)',
      category: 'Screens',
      now: monthEnd.now,
      overrides: () => monthEnd.providerOverrides(
        dismissedReportLaterMonths: const <String>{'2026-10'},
      ),
      build: () => const V3MoneyPage(),
      wrap: wrapInAppShellConstraint,
    ),
    _v3MoneySurface(
      id: 'v3_income_page',
      title: 'V3IncomePage (Today · 21 Oct)',
      category: 'Screens',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => const V3IncomePage(),
      wrap: wrapInAppShellConstraint,
    ),
    _v3MoneySurface(
      id: 'v3_income_day_one',
      title: 'V3IncomePage (Day one · 1 Jun)',
      category: 'Screens',
      now: dayOne.now,
      overrides: dayOne.providerOverrides,
      build: () => const V3IncomePage(),
      wrap: wrapInAppShellConstraint,
    ),
    _v3MoneySurface(
      id: 'v3_income_over_pay',
      title: 'V3IncomePage (Pay plan overshoots pay)',
      category: 'Screens',
      now: overPay.now,
      overrides: overPay.providerOverrides,
      build: () => const V3IncomePage(),
      wrap: wrapInAppShellConstraint,
    ),
    _v3MoneySurface(
      id: 'v3_income_with_goals',
      title: 'V3IncomePage (With goals -> Give it a job + Change budget)',
      category: 'Screens',
      now: today.now,
      overrides: () => today.providerOverrides(
        goals: V3IncomeFixtures.sampleGoals,
      ),
      build: () => const V3IncomePage(),
      wrap: wrapInAppShellConstraint,
    ),
    _v3MoneySurface(
      id: 'v3_home_day_one_v3',
      title: 'V3Home (Day one with START HERE steps)',
      category: 'Screens',
      now: dayOne.now,
      overrides: () => <Override>[
        ...dayOne.providerOverrides(),
        ..._homeExtraStreamOverrides(
          homeId: dayOne.home.id,
          now: dayOne.now,
          populated: false,
        ),
      ],
      build: () => Scaffold(
        backgroundColor: V3Colors.bg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(child: V3Home()),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: V3Nav(
                selected: V3NavPlace.home,
                onSelect: (_) {},
                onAdd: () {},
              ),
            ),
          ],
        ),
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3MoneySurface(
      id: 'v3_home_month_end_report_card',
      title: 'V3Home (Month end · October report is ready card)',
      category: 'Screens',
      now: monthEnd.now,
      overrides: () => <Override>[
        ...monthEnd.providerOverrides(
          dismissedReportLaterMonths: const <String>{'2026-10'},
        ),
        ..._homeExtraStreamOverrides(
          homeId: monthEnd.home.id,
          now: monthEnd.now,
        ),
      ],
      build: () => Scaffold(
        backgroundColor: V3Colors.bg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(child: V3Home()),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: V3Nav(
                selected: V3NavPlace.home,
                onSelect: (_) {},
                onAdd: () {},
              ),
            ),
          ],
        ),
      ),
      wrap: wrapInAppShellConstraint,
    ),
    _v3MoneySurface(
      id: 'v3_home_payday_card',
      title: 'V3Home (Payday after report · Give it a job card)',
      category: 'Screens',
      now: monthEnd.now,
      overrides: () => <Override>[
        ...monthEnd.providerOverrides(
          goals: V3IncomeFixtures.sampleGoals,
          moneyDateMarks: seenOctoberMarks,
        ),
        ..._homeExtraStreamOverrides(
          homeId: monthEnd.home.id,
          now: monthEnd.now,
        ),
      ],
      build: () => Scaffold(
        backgroundColor: V3Colors.bg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(child: V3Home()),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: V3Nav(
                selected: V3NavPlace.home,
                onSelect: (_) {},
                onAdd: () {},
              ),
            ),
          ],
        ),
      ),
      wrap: wrapInAppShellConstraint,
    ),
  ];
}

List<A11ySurface> buildV3Phase3SheetA11ySurfaces() {
  final today = V3MoneyFixtures.today();
  final monthEnd = V3MoneyFixtures.monthEnd();
  final octReport = V3ReportFixtures.octoberOverBudget();
  final sepReport = V3ReportFixtures.septemberHeld();

  final sabaSalary = today.incomes.firstWhere((i) => i.id == 'i1');
  final sabaSalaryAmounts = today.incomeAmounts
      .where((a) => a.incomeId == 'i1')
      .toList(growable: false);
  final riaFreelance = today.incomes.firstWhere((i) => i.id == 'i3');
  final riaFreelanceAmounts = today.incomeAmounts
      .where((a) => a.incomeId == 'i3')
      .toList(growable: false);

  return <A11ySurface>[
    _v3MoneySurface(
      id: 'v3_add_income_monthly_sheet',
      title: 'V3AddIncomeSheet (Every month · New income)',
      category: 'Sheets & Dialogs',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        V3AddIncomeSheet(
          initialKind: IncomeKind.monthly,
          initialDraft: const V3AddIncomeDraft(
            name: 'Salary',
            category: 'Salary',
            source: 'Studio Nine',
            rawAmount: '3,20,000',
            dayOfMonth: 1,
          ),
          onClose: (_) {},
        ),
      ),
    ),
    _v3MoneySurface(
      id: 'v3_add_income_one_time_sheet',
      title: 'V3AddIncomeSheet (One-time income)',
      category: 'Sheets & Dialogs',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        V3AddIncomeSheet(
          initialKind: IncomeKind.oneTime,
          initialDraft: V3AddIncomeDraft(
            name: 'Logo for Ria’s café',
            category: 'Freelance',
            source: 'Ria’s café',
            rawAmount: '40,000',
            receivedOn: today.now,
          ),
          onClose: (_) {},
        ),
      ),
    ),
    _v3MoneySurface(
      id: 'v3_edit_salary_sheet',
      title: 'V3EditSalarySheet (Edit salary · raise to ₹3,40,000)',
      category: 'Sheets & Dialogs',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        V3EditSalarySheet(
          income: sabaSalary,
          existingAmounts: sabaSalaryAmounts,
          initialRawAmountOverride: '3,40,000',
          onClose: (_) {},
        ),
      ),
    ),
    _v3MoneySurface(
      id: 'v3_edit_one_time_income_sheet',
      title: 'V3EditOneTimeIncomeSheet (Logo for Ria’s café)',
      category: 'Sheets & Dialogs',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        V3EditOneTimeIncomeSheet(
          income: riaFreelance,
          existingAmounts: riaFreelanceAmounts,
          onClose: (_) {},
        ),
      ),
    ),
    _v3MoneySurface(
      id: 'v3_stop_salary_confirm_sheet',
      title: 'V3StopSalaryConfirmSheet (Stop this salary?)',
      category: 'Sheets & Dialogs',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        V3StopSalaryConfirmSheet(
          onConfirmStop: () {},
          onKeep: () {},
        ),
      ),
    ),
    _v3MoneySurface(
      id: 'v3_income_day_of_month_picker_sheet',
      title: 'V3IncomeDayOfMonthPickerSheet (1..31)',
      category: 'Sheets & Dialogs',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        V3IncomeDayOfMonthPickerSheet(
          initialDay: 1,
          today: today.now,
          onDone: (_) {},
          onCancel: () {},
        ),
      ),
    ),
    _v3MoneySurface(
      id: 'v3_income_date_picker_sheet',
      title: 'V3IncomeDatePickerSheet (Starts on / Came in on)',
      category: 'Sheets & Dialogs',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        V3IncomeDatePickerSheet(
          title: 'New amount from',
          initialDate: DateTime.utc(2026, 11, 1),
          today: today.now,
          shortcuts: <V3IncomeDateShortcut>[
            V3IncomeDateShortcut(
              label: 'Next payday · 1 Nov',
              date: DateTime.utc(2026, 11, 1),
            ),
          ],
          onDone: (_) {},
          onCancel: () {},
        ),
      ),
    ),
    _v3MoneySurface(
      id: 'v3_income_note_sheet',
      title: 'V3IncomeNoteSheet (Add a note)',
      category: 'Sheets & Dialogs',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        V3IncomeNoteSheet(
          initialNote: 'Annual appraisal increment',
          autofocus: false,
          onSubmit: (_) {},
        ),
      ),
    ),
    _v3MoneySurface(
      id: 'v3_month_report_october_sheet',
      title: 'V3MonthReportSheet (October report · month went over)',
      category: 'Sheets & Dialogs',
      now: octReport.moneyBase.now,
      overrides: octReport.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        V3MonthReportSheet(
          month: '2026-10',
          onDismiss: () {},
        ),
      ),
    ),
    _v3MoneySurface(
      id: 'v3_month_report_september_sheet',
      title: 'V3MonthReportSheet (September report · month held)',
      category: 'Sheets & Dialogs',
      now: sepReport.moneyBase.now,
      overrides: sepReport.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        V3MonthReportSheet(
          month: '2026-09',
          onDismiss: () {},
        ),
      ),
    ),
    _v3MoneySurface(
      id: 'v3_give_it_a_job_sheet',
      title: 'V3GiveItAJobSheet (Payday · Give ₹50K a job)',
      category: 'Sheets & Dialogs',
      now: monthEnd.now,
      overrides: () => monthEnd.providerOverrides(
        goals: V3IncomeFixtures.sampleGoals,
      ),
      build: () => _wrapV3Phase3SheetSurface(
        V3GiveItAJobSheet(
          monthOverride: '2026-11',
          onDismiss: () {},
        ),
      ),
    ),
    _v3MoneySurface(
      id: 'v3_budget_setup_from_pay_sheet',
      title: 'V3BudgetSetupSheet (With FROM YOUR PAY section active)',
      category: 'Sheets & Dialogs',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        const V3BudgetSetupSheet(),
      ),
    ),
  ];
}

List<A11ySurface> buildV3Phase3AddFlowA11ySurfaces() {
  final today = V3MoneyFixtures.today();

  return <A11ySurface>[
    _v3MoneySurface(
      id: 'v3_add_spend_step1_money_left_sheet',
      title: 'V3AddSpendStep1Sheet (With Money left ₹2,26,363 → ₹2,25,521)',
      category: 'Add Flow',
      now: today.now,
      overrides: today.providerOverrides,
      build: () => _wrapV3Phase3SheetSurface(
        V3AddSpendStep1Sheet(
          initialRawAmount: '842',
          initialCategory: 'Groceries',
          onBack: () {},
          onClose: () {},
          onNext: (_) {},
        ),
      ),
    ),
  ];
}
