import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/auth/auth_controller.dart';
import '../../features/expenses/expense_controller.dart';
import '../../features/expenses/monthly_budget_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/user_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_providers.dart';
import '../commitments/commitment_data.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart';
import '../reports/report_data.dart';
import '../commitments/commitment_sources.dart';
import '../savings/saving_providers.dart';
import '../shell/v3_shell_flag.dart';
import '../spends/budget_months.dart';
import '../spends/spend_fixtures.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../widgets/v3_avatar_stack.dart';
import 'money_maths.dart';
import 'money_providers.dart';
import 'money_sources.dart';
import '../view/partner_words.dart';

/// Named fixture scenarios for Cove v3 Money & Income (`V3.3b` item 7):
/// - The five canonical states from `04-states-and-reminders.md` (rule 5):
///   [today], [dayOne], [missedPayment], [overBudget], [monthEnd].
/// - The five income-specific states from `V3.3b` item 7:
///   [noIncomeAtAll], [oneSalaryOnly], [raiseFromDate], [oneTimeIncomeOnly],
///   [incomeBelowBills].
enum V3MoneyScenario {
  today,
  dayOne,
  missedPayment,
  overBudget,
  monthEnd,
  noIncomeAtAll,
  oneSalaryOnly,
  raiseFromDate,
  oneTimeIncomeOnly,
  incomeBelowBills,
}

/// Complete deterministic fixture dataset for Money, Income, Pay-plan, and
/// Report tests across `V3.3b`..`V3.3i`.
@immutable
class V3MoneyFixture {
  static const String homeId = V3SpendFixture.homeId;
  static const String viewerUserId = V3SpendFixture.viewerUserId;
  static const String partnerUserId = V3SpendFixture.partnerUserId;

  final V3MoneyScenario scenario;
  final DateTime now;
  final String activeMonth;
  final LocalHome home;
  final CoveUser authUser;
  final UserProfileState viewerProfile;
  final PartnerProfileState partnerProfile;
  final bool hasPartner;
  final V3AvatarPerson viewerAvatar;
  final V3AvatarPerson? partnerAvatar;
  final List<LocalBudgetMonth> budgetRows;
  final List<LocalExpense> expenses;
  final List<LocalSubscription> subscriptions;
  final List<LocalIncome> incomes;
  final List<LocalIncomeAmount> incomeAmounts;
  final List<LocalIncomeReceipt> incomeReceipts;

  V3MoneyFixture({
    required this.scenario,
    required this.now,
    required this.activeMonth,
    required this.home,
    required this.authUser,
    required this.viewerProfile,
    required this.partnerProfile,
    this.hasPartner = true,
    required this.viewerAvatar,
    this.partnerAvatar,
    required List<LocalBudgetMonth> budgetRows,
    required List<LocalExpense> expenses,
    required List<LocalSubscription> subscriptions,
    required List<LocalIncome> incomes,
    required List<LocalIncomeAmount> incomeAmounts,
    List<LocalIncomeReceipt> incomeReceipts = const <LocalIncomeReceipt>[],
  })  : budgetRows = List<LocalBudgetMonth>.unmodifiable(budgetRows),
        expenses = List<LocalExpense>.unmodifiable(expenses),
        subscriptions = List<LocalSubscription>.unmodifiable(subscriptions),
        incomes = List<LocalIncome>.unmodifiable(incomes),
        incomeAmounts = List<LocalIncomeAmount>.unmodifiable(incomeAmounts),
        incomeReceipts = List<LocalIncomeReceipt>.unmodifiable(incomeReceipts);

  MonthBudget budgetForMonth([String? month]) {
    return resolveBudgetForMonth(
      month: month ?? activeMonth,
      rows: budgetRows,
      legacyMonthlyBudget: home.monthlyBudget,
    );
  }

  MonthSpendTotals spendTotalsForMonth([String? month]) {
    final target = month ?? activeMonth;
    return computeMonthSpendTotals(
      month: target,
      expenses: expenses,
      monthBudget: budgetForMonth(target),
      now: now,
    );
  }

  MoneyBillsSnapshot billsForMonth([String? month]) {
    return V3CommitmentsBillsSource(subscriptions: subscriptions)
        .billsForMonth(month: month ?? activeMonth, now: now);
  }

  MoneyLoansSnapshot loansForMonth([String? month]) {
    return V3CommitmentsLoansSource(subscriptions: subscriptions)
        .loansForMonth(month: month ?? activeMonth, now: now);
  }

  MonthIncomeFigures incomeFiguresForMonth({
    String? month,
    String? asViewerUserId,
  }) {
    final target = month ?? activeMonth;
    final viewingPartnerSide = asViewerUserId == partnerUserId;
    final currentId = asViewerUserId ?? authUser.id;
    final otherId = viewingPartnerSide
        ? viewerUserId
        : partnerProfile.userId;
    final otherLabel = viewingPartnerSide
        ? viewerProfile.displayName
        : (partnerProfile.displayName.trim().isNotEmpty
            ? partnerProfile.displayName.trim()
            : kYourPartner);

    return computeMonthIncomeFigures(
      month: target,
      today: now,
      incomes: incomes,
      amounts: incomeAmounts,
      receipts: incomeReceipts,
      currentUserId: currentId,
      partnerUserId: otherId,
      viewerLabel: 'You',
      partnerLabel: otherLabel,
      viewerProfileName: viewingPartnerSide
          ? partnerProfile.displayName
          : viewerProfile.displayName,
      partnerProfileName: otherLabel,
      hasPartner: hasPartner,
    );
  }

  PaydaySummary paydaySummary() {
    final pName = partnerProfile.displayName.trim().isNotEmpty
        ? partnerProfile.displayName.trim()
        : kYourPartner;
    return computePayday(
      today: now,
      incomes: incomes,
      amounts: incomeAmounts,
      receipts: incomeReceipts,
      currentUserId: authUser.id,
      partnerUserId: partnerProfile.userId,
      partnerLabel: pName,
      viewerProfileName: viewerProfile.displayName,
      partnerProfileName: partnerProfile.displayName,
      hasPartner: hasPartner,
    );
  }

  MoneyOverviewSplit overviewSplitForMonth({
    String? month,
    MoneySavingsSource savingsSource = const ZeroMoneySavingsSource(),
  }) {
    final target = month ?? activeMonth;
    final inc = incomeFiguresForMonth(month: target);
    final sav = savingsSource.savingsForMonth(month: target, now: now);
    final sp = spendTotalsForMonth(target);
    final ln = loansForMonth(target);
    final bl = billsForMonth(target);
    return computeMoneyOverviewSplit(
      incomeLanded: inc.incomeThisMonth,
      saved: sav.savedThisMonth,
      others: sp.spent,
      loans: ln.emisPerMonth,
      bills: bl.total,
      hasSavedData: sav.hasData,
    );
  }

  PayPlan payPlanForMonth({
    String? month,
    MoneySavingsSource savingsSource = const ZeroMoneySavingsSource(),
    Iterable<LocalPayAllocation> payAllocations = const <LocalPayAllocation>[],
  }) {
    final target = month ?? activeMonth;
    final inc = incomeFiguresForMonth(month: target);
    final bl = billsForMonth(target);
    final ln = loansForMonth(target);
    final bud = budgetForMonth(target);
    final sav = savingsSource.savingsForMonth(month: target, now: now);
    final extra = computeExtraAllocatedForMonth(
      month: target,
      allocations: payAllocations,
    );
    return computePayPlan(
      regularPay: inc.regularPay,
      bills: bl.total,
      loans: ln.emisPerMonth,
      spendBudget: bud.effectiveTotal,
      savings: sav.savedThisMonth,
      extraAllocatedPerMonth: extra,
      hasSavingsData: sav.hasData,
    );
  }

  /// Self-contained Riverpod [Override]s so `ProviderContainer` and
  /// `ProviderScope` tests never touch platform channels, network, or disk.
  List<Override> providerOverrides({
    String? selectedMonth,
    bool v3ShellEnabled = true,
    MoneyBillsSource? billsSource,
    MoneyLoansSource? loansSource,
    MoneySavingsSource? savingsSource,
    List<MoneyGoalSummary>? goals,
    List<LocalMoneyDateMark>? moneyDateMarks,
    List<LocalPayAllocation> payAllocations = const <LocalPayAllocation>[],
    Set<String>? dismissedReportLaterMonths,
    Set<String>? dismissedHomeReportMonths,
    Set<String>? dismissedHomePaydayMonths,
    Set<String> pendingDeleteIncomeIds = const <String>{},
    Set<String> pendingDeleteExpenseIds = const <String>{},
    Set<String> pendingDeleteCommitmentIds = const <String>{},
    Set<String> pendingDeleteAllocationIds = const <String>{},
  }) {
    final filteredIncomes = pendingDeleteIncomeIds.isEmpty
        ? incomes
        : incomes
            .where((i) => !pendingDeleteIncomeIds.contains(i.id))
            .toList(growable: false);
    final filteredExpenses = pendingDeleteExpenseIds.isEmpty
        ? expenses
        : expenses
            .where((e) => !pendingDeleteExpenseIds.contains(e.id))
            .toList(growable: false);
    final filteredSubs = pendingDeleteCommitmentIds.isEmpty
        ? subscriptions
        : subscriptions
            .where((s) => !pendingDeleteCommitmentIds.contains(s.id))
            .toList(growable: false);
    final effectiveMarks = moneyDateMarks ?? _defaultSeenMarksForScenario();

    final effectiveSelectedMonth = selectedMonth ??
        (activeMonth != formatBudgetMonthKey(now) ? activeMonth : null);

    return <Override>[
      homeClockNowProvider.overrideWithValue(now),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      v3ShellProvider.overrideWith(() => _FixedMoneyShellFlag(v3ShellEnabled)),
      activeHomeIdProvider.overrideWith(() => _FixedMoneyHomeId(home.id)),
      activeHomeProvider.overrideWithValue(AsyncData<LocalHome?>(home)),
      activeHomeHasPartnerProvider.overrideWith(
        () => _FixedMoneyHasPartner(hasPartner),
      ),
      authProvider.overrideWith(() => _FixedMoneyAuthNotifier(authUser)),
      userProfileProvider.overrideWith(
        () => _FixedMoneyUserProfile(viewerProfile),
      ),
      partnerProfileProvider.overrideWith(
        () => _FixedMoneyPartnerProfile(partnerProfile),
      ),
      monthlyBudgetProvider.overrideWith(
        () => _FixedMoneyBudgetNotifier(home.monthlyBudget),
      ),
      customCategoriesProvider.overrideWith(
        () => _FixedMoneyCustomCategories(const <String>[]),
      ),
      customIncomeCategoriesProvider.overrideWith(
        () => _FixedMoneyCustomIncomeCategories(const <String>[]),
      ),
      activeHomeBudgetMonthsProvider.overrideWithValue(
        AsyncData<List<LocalBudgetMonth>>(budgetRows),
      ),
      activeHomeExpensesProvider.overrideWithValue(
        AsyncData<List<LocalExpense>>(filteredExpenses),
      ),
      activeHomeSubscriptionsProvider.overrideWithValue(
        AsyncData<List<LocalSubscription>>(filteredSubs),
      ),
      activeHomeCommitmentPaymentsProvider.overrideWithValue(
        const AsyncData<List<LocalCommitmentPayment>>(
          <LocalCommitmentPayment>[],
        ),
      ),
      activeHomeIncomesProvider.overrideWithValue(
        AsyncData<List<LocalIncome>>(filteredIncomes),
      ),
      activeHomeIncomeAmountsProvider.overrideWithValue(
        AsyncData<List<LocalIncomeAmount>>(incomeAmounts),
      ),
      activeHomeIncomeReceiptsProvider.overrideWithValue(
        AsyncData<List<LocalIncomeReceipt>>(incomeReceipts),
      ),
      activeHomeMoneyDateMarksProvider.overrideWithValue(
        AsyncData<List<LocalMoneyDateMark>>(effectiveMarks),
      ),
      activeHomePayAllocationsProvider.overrideWithValue(
        AsyncData<List<LocalPayAllocation>>(payAllocations),
      ),
      activeHomeAccountsProvider.overrideWithValue(
        const AsyncData<List<LocalAccount>>(<LocalAccount>[]),
      ),
      activeHomeStatementChecksProvider.overrideWithValue(
        const AsyncData<List<LocalStatementCheck>>(<LocalStatementCheck>[]),
      ),
      activeHomeSavingKindsProvider.overrideWithValue(
        const AsyncData<List<LocalSavingKind>>(<LocalSavingKind>[]),
      ),
      activeHomeSavingGoalsProvider.overrideWithValue(
        const AsyncData<List<LocalSavingGoal>>(<LocalSavingGoal>[]),
      ),
      activeHomeSavingPlansProvider.overrideWithValue(
        const AsyncData<List<LocalSavingPlan>>(<LocalSavingPlan>[]),
      ),
      activeHomeSavingEntriesProvider.overrideWithValue(
        const AsyncData<List<LocalSavingEntry>>(<LocalSavingEntry>[]),
      ),
      activeHomeSavingValuesProvider.overrideWithValue(
        const AsyncData<List<LocalSavingValue>>(<LocalSavingValue>[]),
      ),
      v3GoalLocalPhotoPathsProvider.overrideWithValue(
        const AsyncData<Map<String, String>>(<String, String>{}),
      ),
      pendingDeleteIdsProvider(PendingDeleteKind.income)
          .overrideWithValue(pendingDeleteIncomeIds),
      pendingDeleteIdsProvider(PendingDeleteKind.expense)
          .overrideWithValue(pendingDeleteExpenseIds),
      pendingDeleteIdsProvider(PendingDeleteKind.commitment)
          .overrideWithValue(pendingDeleteCommitmentIds),
      pendingDeleteIdsProvider(PendingDeleteKind.payAllocation)
          .overrideWithValue(pendingDeleteAllocationIds),
      pendingDeleteIdsProvider(PendingDeleteKind.account)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.savingGoal)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.savingEntry)
          .overrideWithValue(const <String>{}),
      if (dismissedReportLaterMonths != null)
        v3ReportDismissedLaterMonthsProvider.overrideWith(
          () => _FixedReportLaterMonths(dismissedReportLaterMonths),
        ),
      if (dismissedHomeReportMonths != null)
        v3HomeReportCardDismissedMonthsProvider.overrideWith(
          () => _FixedHomeReportCardMonths(dismissedHomeReportMonths),
        ),
      if (dismissedHomePaydayMonths != null)
        v3HomePaydayCardDismissedMonthsProvider.overrideWith(
          () => _FixedHomePaydayCardMonths(dismissedHomePaydayMonths),
        ),
      if (effectiveSelectedMonth != null)
        v3SelectedSpendMonthProvider.overrideWith(
          () => _FixedMoneySelectedMonth(effectiveSelectedMonth),
        ),
      if (billsSource != null)
        v3MoneyBillsSourceProvider.overrideWithValue(billsSource),
      if (loansSource != null)
        v3MoneyLoansSourceProvider.overrideWithValue(loansSource),
      if (savingsSource != null)
        v3MoneySavingsSourceProvider.overrideWithValue(savingsSource),
      if (goals != null)
        v3SavingsGoalsProvider.overrideWithValue(
          List<MoneyGoalSummary>.unmodifiable(goals),
        ),
    ];
  }

  /// For mid-October fixtures (`Today`, `Missed payment`, `Over budget`, etc.),
  /// September's report (`'2026-09'`) was already completed and seen on `1 Oct`,
  /// while `Month end` (`Sun 1 Nov 2026`) leaves `'2026-10'` unseen so auto-open
  /// triggers cleanly on `Month end`.
  List<LocalMoneyDateMark> _defaultSeenMarksForScenario() {
    if (scenario == V3MoneyScenario.monthEnd ||
        scenario == V3MoneyScenario.dayOne) {
      return const <LocalMoneyDateMark>[];
    }
    final currentMonth = formatBudgetMonthKey(now);
    if (currentMonth == '2026-10') {
      final seenTime = DateTime.utc(2026, 10, 1, 20, 0);
      return <LocalMoneyDateMark>[
        LocalMoneyDateMark(
          homeId: home.id,
          month: '2026-09',
          userId: viewerUserId,
          seenAt: seenTime,
        ),
        LocalMoneyDateMark(
          homeId: home.id,
          month: '2026-09',
          userId: partnerUserId,
          seenAt: seenTime,
        ),
      ];
    }
    return const <LocalMoneyDateMark>[];
  }
}

class _FixedMoneyShellFlag extends V3ShellFlagNotifier {
  final bool enabled;
  _FixedMoneyShellFlag(this.enabled);

  @override
  bool build() => enabled;
}

class _FixedMoneyHomeId extends ActiveHomeNotifier {
  final String id;
  _FixedMoneyHomeId(this.id);

  @override
  String? build() => id;
}

class _FixedMoneyHasPartner extends ActiveHomePartnerNotifier {
  final bool value;
  _FixedMoneyHasPartner(this.value);

  @override
  bool build() => value;
}

class _FixedMoneyAuthNotifier extends AuthNotifier {
  final CoveUser user;
  _FixedMoneyAuthNotifier(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
}

class _FixedMoneyUserProfile extends UserProfileNotifier {
  final UserProfileState initial;
  _FixedMoneyUserProfile(this.initial);

  @override
  UserProfileState build() => initial;
}

class _FixedMoneyPartnerProfile extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _FixedMoneyPartnerProfile(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _FixedMoneyBudgetNotifier extends MonthlyBudgetNotifier {
  final double? initial;
  _FixedMoneyBudgetNotifier(this.initial);

  @override
  double? build() => initial;
}

class _FixedMoneyCustomCategories extends CustomCategoriesNotifier {
  final List<String> initial;
  _FixedMoneyCustomCategories(this.initial);

  @override
  List<String> build() => List<String>.unmodifiable(initial);
}

class _FixedMoneyCustomIncomeCategories extends CustomIncomeCategoriesNotifier {
  final List<String> initial;
  _FixedMoneyCustomIncomeCategories(this.initial);

  @override
  List<String> build() => List<String>.unmodifiable(initial);
}

class _FixedMoneySelectedMonth extends V3SelectedSpendMonthNotifier {
  final String? initial;
  _FixedMoneySelectedMonth(this.initial);

  @override
  String? build() => initial;
}

class _FixedReportLaterMonths extends V3ReportAutoOpenDismissedNotifier {
  final Set<String> initial;
  _FixedReportLaterMonths(this.initial);

  @override
  Set<String> build() => Set<String>.unmodifiable(initial);
}

class _FixedHomeReportCardMonths extends V3HomeReportCardDismissedNotifier {
  final Set<String> initial;
  _FixedHomeReportCardMonths(this.initial);

  @override
  Set<String> build() => Set<String>.unmodifiable(initial);
}

class _FixedHomePaydayCardMonths extends V3HomePaydayCardDismissedNotifier {
  final Set<String> initial;
  _FixedHomePaydayCardMonths(this.initial);

  @override
  Set<String> build() => Set<String>.unmodifiable(initial);
}

/// Canonical five-state + five edge-case fixture factory for Cove v3 Money &
/// Income (`V3.3b` item 7; matches `04-states-and-reminders.md`, `money.js`,
/// `wave1.js`, and `V3SpendFixtures`).
abstract final class V3MoneyFixtures {
  /// Builds the deterministic [V3MoneyFixture] for [scenario].
  static V3MoneyFixture forScenario(V3MoneyScenario scenario) {
    switch (scenario) {
      case V3MoneyScenario.today:
        return today();
      case V3MoneyScenario.dayOne:
        return dayOne();
      case V3MoneyScenario.missedPayment:
        return missedPayment();
      case V3MoneyScenario.overBudget:
        return overBudget();
      case V3MoneyScenario.monthEnd:
        return monthEnd();
      case V3MoneyScenario.noIncomeAtAll:
        return noIncomeAtAll();
      case V3MoneyScenario.oneSalaryOnly:
        return oneSalaryOnly();
      case V3MoneyScenario.raiseFromDate:
        return raiseFromDate();
      case V3MoneyScenario.oneTimeIncomeOnly:
        return oneTimeIncomeOnly();
      case V3MoneyScenario.incomeBelowBills:
        return incomeBelowBills();
    }
  }

  /// The five canonical household states required by rule 5.
  static List<V3MoneyFixture> allFiveStates() => <V3MoneyFixture>[
        today(),
        dayOne(),
        missedPayment(),
        overBudget(),
        monthEnd(),
      ];

  /// All ten fixtures required by `V3.3b` item 7.
  static List<V3MoneyFixture> allTenFixtures() =>
      V3MoneyScenario.values.map(forScenario).toList(growable: false);

  /// 1. **Today** (`Wed 21 Oct 2026, 18:30`):
  /// - `₹5,50,000` landed (`Salary · You ₹3,20,000`, `Salary · Ancy ₹1,90,000`,
  ///   `Logo for Ria’s café · You ₹40,000`), `₹5,10,000` regular pay,
  ///   `"2 salaries · 1 freelance job"`, `"Payday in 11 days"`.
  /// - `22` bills (`₹1,45,907`, `₹3,600` left, `Car insurance` due `22 Oct`),
  ///   `19` loans (`₹1,39,310/mo`, `34` EMIs to go, `Aug 2029`), `₹38,420`
  ///   spent of `₹50,000` (`Expenses = ₹3,23,637`, shares `45% / 43% / 12%`).
  static V3MoneyFixture today({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    IncomeVisibility partnerSalaryVisibility = IncomeVisibility.amount,
  }) {
    final spendBase = V3SpendFixtures.today(
      viewerName: viewerName,
      partnerName: partnerName,
    );
    final inc = _standardHouseholdIncomes(
      partnerSalaryVisibility: partnerSalaryVisibility,
    );
    return _fromSpendBase(
      scenario: V3MoneyScenario.today,
      spendBase: spendBase,
      subscriptions: _fullCommitmentsForDay(nowDay: 21, missedEmi: false),
      incomes: inc.incomes,
      incomeAmounts: inc.amounts,
    );
  }

  /// 2. **Day one** (`Mon 1 Jun 2026, 09:12`): brand-new household with zero
  /// incomes, zero bills, zero loans, zero spends, and no budget set.
  static V3MoneyFixture dayOne({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    bool hasPartner = false,
  }) {
    final spendBase = V3SpendFixtures.dayOne(
      viewerName: viewerName,
      partnerName: partnerName,
      hasPartner: hasPartner,
    );
    final base = _fromSpendBase(
      scenario: V3MoneyScenario.dayOne,
      spendBase: spendBase,
      subscriptions: const <LocalSubscription>[],
      incomes: const <LocalIncome>[],
      incomeAmounts: const <LocalIncomeAmount>[],
    );
    if (hasPartner || partnerName.trim().isEmpty) return base;
    return V3MoneyFixture(
      scenario: base.scenario,
      now: base.now,
      activeMonth: base.activeMonth,
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: PartnerProfileState(displayName: partnerName.trim()),
      hasPartner: false,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: base.expenses,
      subscriptions: base.subscriptions,
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }

  /// 3. **Missed a payment** (`Mon 26 Oct 2026, 09:40`): `Wedding loan` EMI
  /// (`₹25,201`, due `Sun 25 Oct`) slipped unpaid; all `22` October bills paid
  /// (`₹1,45,907`); spends `₹47,961`; payday in `6` days (`1 Nov`).
  static V3MoneyFixture missedPayment({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
  }) {
    final spendBase = V3SpendFixtures.missedPayment(
      viewerName: viewerName,
      partnerName: partnerName,
    );
    final inc = _standardHouseholdIncomes();
    return _fromSpendBase(
      scenario: V3MoneyScenario.missedPayment,
      spendBase: spendBase,
      subscriptions: _fullCommitmentsForDay(nowDay: 26, missedEmi: true),
      incomes: inc.incomes,
      incomeAmounts: inc.amounts,
    );
  }

  /// 4. **Over budget** (`Fri 30 Oct 2026, 20:05`): spends `₹52,340` (`₹2,340`
  /// over `₹50,000` budget, ran out `27 Oct`); expenses `₹3,37,557`; payday in
  /// `2` days (`1 Nov`). Pass [spendBudgetOverride] (e.g. `250000`) to also
  /// push the pay plan past `₹5,10,000` regular pay.
  static V3MoneyFixture overBudget({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    double? spendBudgetOverride,
  }) {
    final spendBase = V3SpendFixtures.overBudget(
      viewerName: viewerName,
      partnerName: partnerName,
    );
    final inc = _standardHouseholdIncomes();
    final budgetRows = spendBudgetOverride == null
        ? spendBase.budgetRows
        : <LocalBudgetMonth>[
            for (final row in spendBase.budgetRows)
              row.month == '2026-10'
                  ? LocalBudgetMonth(
                      homeId: row.homeId,
                      month: row.month,
                      total: spendBudgetOverride,
                      categoryJson: row.categoryJson,
                      updatedAt: row.updatedAt,
                      updatedBy: row.updatedBy,
                    )
                  : row,
          ];
    final home = spendBudgetOverride == null
        ? spendBase.home
        : spendBase.home.copyWith(
            monthlyBudget: Value<double?>(spendBudgetOverride),
          );
    return V3MoneyFixture(
      scenario: V3MoneyScenario.overBudget,
      now: spendBase.now,
      activeMonth: spendBase.activeMonth,
      home: home,
      authUser: spendBase.authUser,
      viewerProfile: spendBase.viewerProfile,
      partnerProfile: spendBase.partnerProfile,
      hasPartner: spendBase.hasPartner,
      viewerAvatar: spendBase.viewerAvatar,
      partnerAvatar: spendBase.partnerAvatar,
      budgetRows: budgetRows,
      expenses: spendBase.expenses,
      subscriptions: _fullCommitmentsForDay(nowDay: 30, missedEmi: false),
      incomes: inc.incomes,
      incomeAmounts: inc.amounts,
    );
  }

  /// 5. **Month end** (`Sun 1 Nov 2026, 10:20`): fresh `November` (`2 salaries`
  /// auto-landed on `1 Nov` = `₹5,10,000`, `Payday in · Today`, `₹0` spent of
  /// `₹50,000` carried-forward budget, `₹1,45,907` November bills due starting
  /// `2 Nov`), with completed `October` (`₹5,50,000` income, `₹52,340` spends)
  /// and `September` (`₹5,10,000` income, `₹46,180` spends) history intact.
  static V3MoneyFixture monthEnd({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
  }) {
    final spendBase = V3SpendFixtures.monthEnd(
      viewerName: viewerName,
      partnerName: partnerName,
    );
    final inc = _standardHouseholdIncomes();
    return _fromSpendBase(
      scenario: V3MoneyScenario.monthEnd,
      spendBase: spendBase,
      subscriptions: _novemberCommitments(),
      incomes: inc.incomes,
      incomeAmounts: inc.amounts,
    );
  }

  /// 6. **No income at all** (`Wed 21 Oct 2026`): commitments and spends exist,
  /// zero income records (`incomeThisMonth == 0`, `regularPay == 0`,
  /// `countLine == 'Nothing in yet'`, `payday == 'Next money · Add a date'`,
  /// negative overview `left`, keypad `hasIncome == false`).
  static V3MoneyFixture noIncomeAtAll({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
  }) {
    final spendBase = V3SpendFixtures.today(
      viewerName: viewerName,
      partnerName: partnerName,
    );
    return _fromSpendBase(
      scenario: V3MoneyScenario.noIncomeAtAll,
      spendBase: spendBase,
      subscriptions: _fullCommitmentsForDay(nowDay: 21, missedEmi: false),
      incomes: const <LocalIncome>[],
      incomeAmounts: const <LocalIncomeAmount>[],
    );
  }

  /// 7. **One salary only** (`Wed 21 Oct 2026`): only `You` has a monthly salary
  /// (`₹3,20,000` on the `1st`, `countLine == '1 salary'`,
  /// `payday == 'Your pay in 11 days'`).
  static V3MoneyFixture oneSalaryOnly({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    double amount = 320000,
    int dayOfMonth = 1,
  }) {
    final spendBase = V3SpendFixtures.today(
      viewerName: viewerName,
      partnerName: partnerName,
    );
    final salary = _monthlyIncome(
      id: 'i1',
      name: 'Salary',
      source: 'Studio Nine',
      whoUserId: V3MoneyFixture.viewerUserId,
      dayOfMonth: dayOfMonth,
      startsOn: '2026-06-01',
    );
    return _fromSpendBase(
      scenario: V3MoneyScenario.oneSalaryOnly,
      spendBase: spendBase,
      subscriptions: _fullCommitmentsForDay(nowDay: 21, missedEmi: false),
      incomes: <LocalIncome>[salary],
      incomeAmounts: <LocalIncomeAmount>[
        _incomeAmt(
          incomeId: 'i1',
          effectiveFrom: '2026-06-01',
          amount: amount,
        ),
      ],
    );
  }

  /// 8. **A raise from a date** (`Wed 21 Oct 2026`, Figma `486:13026`): `You`'s
  /// salary is `₹3,20,000` from `'2026-06-01'` and raises to `₹3,40,000` from
  /// `'2026-11-01'` (`October` stays `₹3,20,000` / `₹5,10,000` total pay;
  /// `November` onwards resolves to `₹3,40,000` / `₹5,30,000` total pay).
  static V3MoneyFixture raiseFromDate({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    double initialAmount = 320000,
    double raisedAmount = 340000,
    String raiseEffectiveFrom = '2026-11-01',
  }) {
    final spendBase = V3SpendFixtures.today(
      viewerName: viewerName,
      partnerName: partnerName,
    );
    final inc = _standardHouseholdIncomes();
    return _fromSpendBase(
      scenario: V3MoneyScenario.raiseFromDate,
      spendBase: spendBase,
      subscriptions: _fullCommitmentsForDay(nowDay: 21, missedEmi: false),
      incomes: inc.incomes,
      incomeAmounts: <LocalIncomeAmount>[
        _incomeAmt(
          incomeId: 'i1',
          effectiveFrom: '2026-06-01',
          amount: initialAmount,
        ),
        _incomeAmt(
          incomeId: 'i1',
          effectiveFrom: raiseEffectiveFrom,
          amount: raisedAmount,
          updatedAt: DateTime.utc(2026, 10, 21, 12, 0),
        ),
        _incomeAmt(
          incomeId: 'i2',
          effectiveFrom: '2026-06-01',
          amount: 190000,
        ),
        _incomeAmt(
          incomeId: 'i3',
          effectiveFrom: '2026-10-21',
          amount: 40000,
        ),
      ],
    );
  }

  /// 9. **One-time income only** (`Wed 21 Oct 2026`): zero monthly salaries,
  /// one landed freelance payment (`₹40,000` on `21 Oct`), plus an optional
  /// upcoming expected one-time payment on [upcomingExpectedDate] (when non-null,
  /// `payday` reads `"Expected in N days"`).
  static V3MoneyFixture oneTimeIncomeOnly({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    String? upcomingExpectedDate,
    double upcomingExpectedAmount = 25000,
  }) {
    final spendBase = V3SpendFixtures.today(
      viewerName: viewerName,
      partnerName: partnerName,
    );
    final incomes = <LocalIncome>[
      _oneTimeIncome(
        id: 'i3',
        name: 'Logo for Ria’s café',
        category: 'Freelance',
        source: 'Ria’s café',
        whoUserId: V3MoneyFixture.viewerUserId,
        receivedOn: '2026-10-21',
      ),
      if (upcomingExpectedDate != null)
        _oneTimeIncome(
          id: 'i4',
          name: 'Website sprint',
          category: 'Freelance',
          source: 'Northstar',
          whoUserId: V3MoneyFixture.viewerUserId,
          receivedOn: upcomingExpectedDate,
        ),
    ];
    final amounts = <LocalIncomeAmount>[
      _incomeAmt(
        incomeId: 'i3',
        effectiveFrom: '2026-10-21',
        amount: 40000,
      ),
      if (upcomingExpectedDate != null)
        _incomeAmt(
          incomeId: 'i4',
          effectiveFrom: upcomingExpectedDate,
          amount: upcomingExpectedAmount,
        ),
    ];
    return _fromSpendBase(
      scenario: V3MoneyScenario.oneTimeIncomeOnly,
      spendBase: spendBase,
      subscriptions: _fullCommitmentsForDay(nowDay: 21, missedEmi: false),
      incomes: incomes,
      incomeAmounts: amounts,
    );
  }

  /// 10. **Income below bills** (`Wed 21 Oct 2026`): `₹1,00,000` monthly salary
  /// against `₹1,45,907` bills, `₹1,39,310` loans, `₹38,420` spends, and
  /// `₹50,000` spend budget (`left == −₹2,23,637`, `noJobYet == ₹0`,
  /// `overshoot == ₹2,35,217`).
  static V3MoneyFixture incomeBelowBills({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    double salaryAmount = 100000,
  }) {
    final spendBase = V3SpendFixtures.today(
      viewerName: viewerName,
      partnerName: partnerName,
    );
    final salary = _monthlyIncome(
      id: 'i1',
      name: 'Salary',
      source: 'Studio Nine',
      whoUserId: V3MoneyFixture.viewerUserId,
      dayOfMonth: 1,
      startsOn: '2026-06-01',
    );
    return _fromSpendBase(
      scenario: V3MoneyScenario.incomeBelowBills,
      spendBase: spendBase,
      subscriptions: _fullCommitmentsForDay(nowDay: 21, missedEmi: false),
      incomes: <LocalIncome>[salary],
      incomeAmounts: <LocalIncomeAmount>[
        _incomeAmt(
          incomeId: 'i1',
          effectiveFrom: '2026-06-01',
          amount: salaryAmount,
        ),
      ],
    );
  }

  static V3MoneyFixture _fromSpendBase({
    required V3MoneyScenario scenario,
    required V3SpendFixture spendBase,
    required List<LocalSubscription> subscriptions,
    required List<LocalIncome> incomes,
    required List<LocalIncomeAmount> incomeAmounts,
    List<LocalIncomeReceipt> incomeReceipts = const <LocalIncomeReceipt>[],
  }) {
    return V3MoneyFixture(
      scenario: scenario,
      now: spendBase.now,
      activeMonth: spendBase.activeMonth,
      home: spendBase.home,
      authUser: spendBase.authUser,
      viewerProfile: spendBase.viewerProfile,
      partnerProfile: spendBase.partnerProfile,
      hasPartner: spendBase.hasPartner,
      viewerAvatar: spendBase.viewerAvatar,
      partnerAvatar: spendBase.partnerAvatar,
      budgetRows: spendBase.budgetRows,
      expenses: spendBase.expenses,
      subscriptions: subscriptions,
      incomes: incomes,
      incomeAmounts: incomeAmounts,
      incomeReceipts: incomeReceipts,
    );
  }

  static ({List<LocalIncome> incomes, List<LocalIncomeAmount> amounts})
      _standardHouseholdIncomes({
    IncomeVisibility partnerSalaryVisibility = IncomeVisibility.amount,
  }) {
    final incomes = <LocalIncome>[
      _monthlyIncome(
        id: 'i1',
        name: 'Salary',
        source: 'Studio Nine',
        whoUserId: V3MoneyFixture.viewerUserId,
        dayOfMonth: 1,
        startsOn: '2026-06-01',
      ),
      _monthlyIncome(
        id: 'i2',
        name: 'Salary',
        source: '',
        whoUserId: V3MoneyFixture.partnerUserId,
        dayOfMonth: 1,
        startsOn: '2026-06-01',
        visibility: partnerSalaryVisibility,
        createdBy: V3MoneyFixture.partnerUserId,
      ),
      _oneTimeIncome(
        id: 'i3',
        name: 'Logo for Ria’s café',
        category: 'Freelance',
        source: 'Ria’s café',
        whoUserId: V3MoneyFixture.viewerUserId,
        receivedOn: '2026-10-21',
      ),
    ];
    final amounts = <LocalIncomeAmount>[
      _incomeAmt(
        incomeId: 'i1',
        effectiveFrom: '2026-06-01',
        amount: 320000,
      ),
      _incomeAmt(
        incomeId: 'i2',
        effectiveFrom: '2026-06-01',
        amount: 190000,
        updatedBy: V3MoneyFixture.partnerUserId,
      ),
      _incomeAmt(
        incomeId: 'i3',
        effectiveFrom: '2026-10-21',
        amount: 40000,
      ),
    ];
    return (incomes: incomes, amounts: amounts);
  }

  static LocalIncome _monthlyIncome({
    required String id,
    required String name,
    String category = 'Salary',
    required String source,
    required String whoUserId,
    required int dayOfMonth,
    IncomeMarkedHow markedHow = IncomeMarkedHow.auto,
    required String startsOn,
    String? stoppedOn,
    IncomeVisibility visibility = IncomeVisibility.amount,
    String? createdBy,
  }) {
    final ts = DateTime.utc(2026, 6, 1, 9, 0);
    final author = createdBy ?? whoUserId;
    return LocalIncome(
      id: id,
      homeId: V3MoneyFixture.homeId,
      name: name,
      kind: IncomeKind.monthly.wireValue,
      category: category,
      source: source,
      whoUserId: whoUserId,
      dayOfMonth: dayOfMonth,
      markedHow: markedHow.wireValue,
      startsOn: startsOn,
      stoppedOn: stoppedOn,
      receivedOn: null,
      visibility: visibility.wireValue,
      note: null,
      accountRef: null,
      goalRef: null,
      createdAt: ts,
      createdBy: author,
      updatedAt: ts,
      updatedBy: author,
    );
  }

  static LocalIncome _oneTimeIncome({
    required String id,
    required String name,
    required String category,
    required String source,
    required String whoUserId,
    required String receivedOn,
    IncomeMarkedHow markedHow = IncomeMarkedHow.auto,
    IncomeVisibility visibility = IncomeVisibility.amount,
  }) {
    final ts = DateTime.utc(2026, 10, 21, 10, 0);
    return LocalIncome(
      id: id,
      homeId: V3MoneyFixture.homeId,
      name: name,
      kind: IncomeKind.oneTime.wireValue,
      category: category,
      source: source,
      whoUserId: whoUserId,
      dayOfMonth: null,
      markedHow: markedHow.wireValue,
      startsOn: null,
      stoppedOn: null,
      receivedOn: receivedOn,
      visibility: visibility.wireValue,
      note: null,
      accountRef: null,
      goalRef: null,
      createdAt: ts,
      createdBy: whoUserId,
      updatedAt: ts,
      updatedBy: whoUserId,
    );
  }

  static LocalIncomeAmount _incomeAmt({
    required String incomeId,
    required String effectiveFrom,
    required double amount,
    DateTime? updatedAt,
    String updatedBy = V3MoneyFixture.viewerUserId,
  }) {
    return LocalIncomeAmount(
      incomeId: incomeId,
      effectiveFrom: effectiveFrom,
      amount: amount,
      updatedAt: updatedAt ?? DateTime.utc(2026, 6, 1, 9, 0),
      updatedBy: updatedBy,
    );
  }

  static LocalSubscription _commitment({
    required String id,
    required String name,
    required double amount,
    required DateTime nextBillingDate,
    String category = 'Utilities',
    String? financedThrough,
    String paidBy = V3MoneyFixture.viewerUserId,
    int? totalInstallments,
    int? paidInstallments,
  }) {
    return LocalSubscription(
      id: id,
      homeId: V3MoneyFixture.homeId,
      name: name,
      amount: amount,
      currency: 'INR',
      billingCycle: 'monthly',
      nextBillingDate: nextBillingDate,
      category: category,
      isActive: true,
      isPrivate: false,
      paidBy: paidBy,
      financedThrough: financedThrough,
      totalInstallments: totalInstallments,
      paidInstallments: paidInstallments,
      createdBy: paidBy,
      createdAt: DateTime(2026, 6, 1),
    );
  }

  /// All `22` household bills (`₹1,45,907/month`) + all `19` active EMIs
  /// (`₹1,39,310/month`, `Wedding loan` ending `Aug 2029` with `34` EMIs left,
  /// `₹23,28,098` left of `₹43,92,507`) from `money.js`.
  static List<LocalSubscription> _fullCommitmentsForDay({
    required int nowDay,
    required bool missedEmi,
  }) {
    const bills = <(String, String, double, int, String)>[
      ('u1', 'Rent', 85000, 2, 'Rent'),
      ('u2', 'Car parking', 2500, 2, 'Car'),
      ('u3', "Lyla & Cabo's food", 6800, 4, 'Pets'),
      ('u4', 'Home Wi-Fi', 1178, 5, 'Internet'),
      ('u5', 'Dog walker', 4000, 6, 'Pets'),
      ('u6', 'Milk', 2700, 6, 'Home'),
      ('u7', 'Newspaper', 450, 6, 'Home'),
      ('u8', 'House help', 9000, 7, 'Home'),
      ('u9', 'Cook', 7500, 7, 'Home'),
      ('u10', 'Mobile plans', 1198, 9, 'Phone'),
      ('u11', 'Cult gym', 2999, 9, 'Fitness'),
      ('u12', 'Water cans', 600, 10, 'Home'),
      ('u13', 'Netflix', 649, 11, 'Streaming'),
      ('u14', 'Car wash', 900, 12, 'Car'),
      ('u15', 'iCloud', 219, 13, 'Cloud'),
      ('u16', 'Electricity', 5736, 14, 'Home'),
      ('u17', 'Piped gas', 900, 14, 'Home'),
      ('u18', 'Spotify', 179, 16, 'Music'),
      ('u19', 'YouTube Premium', 299, 19, 'Streaming'),
      ('u20', 'Laundry', 1500, 20, 'Home'),
      ('u21', 'Pet daycare', 8000, 20, 'Pets'),
      ('u22', 'Car insurance', 3600, 22, 'Insurance'),
    ];

    // (id, name, amount, lender, left, total, dueDay, byViewer)
    const emis = <(String, String, double, String, int, int, int, bool)>[
      ('e1', 'Wedding loan', 25201, 'Cred', 34, 48, 25, true),
      ('e2', 'Moneyview', 13141, 'Moneyview app', 5, 18, 3, true),
      ('e3', 'Personal loan', 12350, 'HDFC', 14, 36, 1, true),
      ('e4', 'Gold loan', 12019, 'HDFC', 15, 24, 7, true),
      ('e5', 'Renovation loan', 12000, 'Bajaj Finance', 22, 36, 2, true),
      ('e6', 'Bike loan', 6870, 'Hero FinCorp', 11, 24, 10, true),
      ('e7', 'iPhone EMI', 5000, 'Amex card', 15, 24, 18, true),
      ('e8', 'Fridge EMI', 4999, 'HDFC card', 6, 12, 12, true),
      ('e9', 'Sofa EMI', 4000, 'Pepperfry', 22, 24, 20, true),
      ('e10', 'AC instalment', 3974, 'Bajaj Finserv', 3, 12, 22, true),
      ('e11', 'TV EMI', 3749, 'HDFC card', 6, 12, 12, true),
      ('e12', 'Camera EMI', 3000, 'SBI card', 11, 12, 15, true),
      ('e13', 'Watch EMI', 3000, 'Amex card', 15, 18, 18, true),
      ('e14', 'Mattress EMI', 2250, 'Amazon Pay Later', 6, 9, 15, true),
      ('e15', 'Merchant loan', 1300, 'Paytm', 4, 24, 22, true),
      ('e16', 'Earbuds EMI', 1247, 'SBI card', 6, 9, 15, true),
      ('e17', 'Education loan', 16511, 'SBI', 20, 60, 7, false),
      ('e18', 'Laptop EMI', 6200, 'ICICI card', 5, 12, 8, false),
      ('e19', 'Phone EMI', 2499, 'HDFC card', 8, 12, 5, false),
    ];

    return <LocalSubscription>[
      for (final (id, name, amt, dueDay, cat) in bills)
        _commitment(
          id: id,
          name: name,
          amount: amt,
          category: cat,
          nextBillingDate: dueDay <= nowDay
              ? DateTime(2026, 11, dueDay)
              : DateTime(2026, 10, dueDay),
        ),
      for (final (id, name, amt, lender, left, total, dueDay, byViewer) in emis)
        _commitment(
          id: id,
          name: name,
          amount: amt,
          category: 'EMI',
          financedThrough: lender,
          paidBy: byViewer
              ? V3MoneyFixture.viewerUserId
              : V3MoneyFixture.partnerUserId,
          nextBillingDate: (id == 'e1' && missedEmi)
              ? DateTime(2026, 10, dueDay)
              : DateTime(2026, 11, dueDay),
          totalInstallments: total,
          paidInstallments: total - left,
        ),
    ];
  }

  static List<LocalSubscription> _novemberCommitments() =>
      _fullCommitmentsForDay(nowDay: 0, missedEmi: false)
          .map(
            (s) => s.copyWith(
              nextBillingDate: DateTime(2026, 11, s.nextBillingDate.day),
            ),
          )
          .toList(growable: false);
}

/// Canonical five-state fixture presets tailored to `V3IncomePage` (`V3.3d`
/// item 7 & Rule 5):
/// 1. [today]: two salaries (`₹3,20,000`, `₹1,90,000`) and one freelance
///    (`₹40,000`) -> `₹5,50,000`, `PAYDAY IN 11 days`.
/// 2. [dayOne]: zero incomes -> `"Your pay plans the month"` + 3 `START HERE`
///    cards (`Add your income`, `Ancy adds hers`, `Add one-time money`).
/// 3. [missedPayment]: `Mon 26 Oct 2026` overdue EMI has no effect on Income ->
///    renders normal Income view (`₹5,50,000`, `PAYDAY IN 6 days`).
/// 4. [overBudget]: `Fri 30 Oct 2026` with `₹2,50,000` spend budget so the pay
///    plan (`₹5,35,217`) overshoots `₹5,10,000` regular pay by `₹25,217`
///    (`"No job yet"` shows `−₹25.2K` in burnt).
/// 5. [monthEnd]: `Sun 1 Nov 2026` viewing `'2026-10'` (`activeMonth: '2026-10'`,
///    the month that just ended: `OCTOBER` `₹5,50,000`, `2 salaries · 1 freelance job`,
///    with next payday readout).
abstract final class V3IncomeFixtures {
  static const double defaultOvershootSpendBudget = 250000.0;

  static const List<MoneyGoalSummary> sampleGoals = <MoneyGoalSummary>[
    MoneyGoalSummary(
      id: 'g1',
      name: 'Emergency fund',
      targetAmount: 300000,
      savedAmount: 180000,
      monthlySip: 15000,
    ),
    MoneyGoalSummary(
      id: 'g2',
      name: 'Amma & Appa’s gift',
      targetAmount: 40000,
      savedAmount: 27500,
      monthlySip: 4000,
    ),
    MoneyGoalSummary(
      id: 'g3',
      name: 'Goa trip',
      targetAmount: 50000,
      savedAmount: 0,
      monthlySip: 10000,
    ),
  ];

  static V3MoneyFixture today({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    IncomeVisibility partnerSalaryVisibility = IncomeVisibility.amount,
  }) =>
      V3MoneyFixtures.today(
        viewerName: viewerName,
        partnerName: partnerName,
        partnerSalaryVisibility: partnerSalaryVisibility,
      );

  static V3MoneyFixture dayOne({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    bool hasPartner = false,
  }) {
    final base = V3MoneyFixtures.dayOne(
      viewerName: viewerName,
      partnerName: partnerName,
      hasPartner: hasPartner,
    );
    if (hasPartner || partnerName.trim().isEmpty) return base;
    return V3MoneyFixture(
      scenario: base.scenario,
      now: base.now,
      activeMonth: base.activeMonth,
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: PartnerProfileState(displayName: partnerName.trim()),
      hasPartner: false,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: base.expenses,
      subscriptions: base.subscriptions,
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }

  static V3MoneyFixture missedPayment({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
  }) =>
      V3MoneyFixtures.missedPayment(
        viewerName: viewerName,
        partnerName: partnerName,
      );

  static V3MoneyFixture overBudget({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    double spendBudgetOverride = defaultOvershootSpendBudget,
  }) =>
      V3MoneyFixtures.overBudget(
        viewerName: viewerName,
        partnerName: partnerName,
        spendBudgetOverride: spendBudgetOverride,
      );

  static V3MoneyFixture monthEnd({
    String viewerName = 'Saba',
    String partnerName = 'Ancy',
    DateTime? nowOverride,
  }) {
    final base = V3MoneyFixtures.monthEnd(
      viewerName: viewerName,
      partnerName: partnerName,
    );
    return V3MoneyFixture(
      scenario: V3MoneyScenario.monthEnd,
      now: nowOverride ?? base.now,
      activeMonth: '2026-10',
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: base.partnerProfile,
      hasPartner: base.hasPartner,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: base.expenses,
      subscriptions: base.subscriptions,
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }

  static List<V3MoneyFixture> allFiveStates() => <V3MoneyFixture>[
        today(),
        dayOne(),
        missedPayment(),
        overBudget(),
        monthEnd(),
      ];
}
