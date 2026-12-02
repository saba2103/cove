import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/auth/auth_controller.dart';
import '../../features/expenses/monthly_budget_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/user_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_providers.dart';
import '../home/home_headline.dart';
import '../income/income_data.dart';
import '../money/money_fixtures.dart';
import '../money/money_providers.dart';
import '../money/money_sources.dart';
import '../reports/report_data.dart';
import '../savings/saving_providers.dart';
import '../shell/v3_shell_flag.dart';
import '../spends/budget_months.dart';
import '../spends/spend_providers.dart';
import '../widgets/v3_avatar_stack.dart';
import 'bills_maths.dart';
import 'commitment_backfill.dart';
import 'commitment_data.dart';
import 'commitment_due_maths.dart';
import 'commitment_providers.dart';
import 'commitment_sources.dart';
import 'loans_maths.dart';

/// All 12 deterministic commitment scenarios required by `V3.4b` item 9 & Rule 5:
/// - Five canonical household states: [today], [dayOne], [missedPayment],
///   [overBudget], [monthEnd].
/// - Seven commitment-specific states: [noBills], [noLoans], [allBillsPaid],
///   [loanOnLastEmi], [loanClosedEarly], [ancysLoansOnly],
///   [monthWithYearlyBillDue].
enum V3CommitmentScenario {
  today,
  dayOne,
  missedPayment,
  overBudget,
  monthEnd,
  noBills,
  noLoans,
  allBillsPaid,
  loanOnLastEmi,
  loanClosedEarly,
  ancysLoansOnly,
  monthWithYearlyBillDue,
}

/// Complete schema-v17 deterministic fixture for Bills, Loans, Money, and Home
/// (`V3.4b` items 1 & 9).
@immutable
class V3CommitmentFixture {
  static const String homeId = V3MoneyFixture.homeId;
  static const String viewerUserId = V3MoneyFixture.viewerUserId;
  static const String partnerUserId = V3MoneyFixture.partnerUserId;

  /// Picked 3 loans on Close early (`486:19439`: `iPhone EMI`, `Sofa EMI`, `Watch EMI`).
  static const Set<String> defaultCloseEarlyPickedIds = <String>{
    'e7',
    'e9',
    'e13',
  };

  final V3CommitmentScenario scenario;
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
  final List<LocalCommitmentPayment> payments;
  final List<LocalIncome> incomes;
  final List<LocalIncomeAmount> incomeAmounts;
  final List<LocalIncomeReceipt> incomeReceipts;

  V3CommitmentFixture({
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
    required List<LocalCommitmentPayment> payments,
    required List<LocalIncome> incomes,
    required List<LocalIncomeAmount> incomeAmounts,
    List<LocalIncomeReceipt> incomeReceipts = const <LocalIncomeReceipt>[],
  }) : budgetRows = List<LocalBudgetMonth>.unmodifiable(budgetRows),
       expenses = List<LocalExpense>.unmodifiable(expenses),
       subscriptions = List<LocalSubscription>.unmodifiable(subscriptions),
       payments = List<LocalCommitmentPayment>.unmodifiable(payments),
       incomes = List<LocalIncome>.unmodifiable(incomes),
       incomeAmounts = List<LocalIncomeAmount>.unmodifiable(incomeAmounts),
       incomeReceipts = List<LocalIncomeReceipt>.unmodifiable(incomeReceipts);

  V3CommitmentsBillsSource get billsSource => V3CommitmentsBillsSource(
    subscriptions: subscriptions,
    payments: payments,
    homeCreatorId: home.createdBy,
  );

  V3CommitmentsLoansSource get loansSource => V3CommitmentsLoansSource(
    subscriptions: subscriptions,
    payments: payments,
    homeCreatorId: home.createdBy,
  );

  BillsOverviewSummary billsOverview({
    String? month,
    BillsTabFilter tab = BillsTabFilter.all,
  }) {
    final due = dueSnapshot();
    return computeBillsOverview(
      subscriptions: subscriptions,
      payments: payments,
      month: month ?? activeMonth,
      now: now,
      tab: tab,
      hasHigherPriorityNudge: due.missedCount > 0,
      homeCreatorId: home.createdBy,
    );
  }

  LoansOverviewSummary loansOverview({
    double? regularPayOverride,
    LoanSortMode sortMode = LoanSortMode.byWho,
    LoanPlanStrategy planStrategy = LoanPlanStrategy.smallestFirst,
    double selectedExtra = 0.0,
  }) {
    final regPay = regularPayOverride ?? _regularPayForActiveMonth();
    return computeLoansOverview(
      subscriptions: subscriptions,
      payments: payments,
      now: now,
      regularPay: regPay,
      sortMode: sortMode,
      planStrategy: planStrategy,
      selectedExtra: selectedExtra,
      viewerLabel: 'You',
      partnerLabel: partnerProfile.displayName.trim().isNotEmpty
          ? partnerProfile.displayName.trim()
          : 'Ancy',
      homeCreatorId: home.createdBy,
    );
  }

  CommitmentsDueSnapshot dueSnapshot({
    CommitmentWhoPays? viewerRole,
    bool onlyMissedWhenPayableByViewer = false,
  }) {
    return evaluateCommitmentsDueAndMissed(
      subscriptions: subscriptions,
      payments: payments,
      now: now,
      viewerRole: viewerRole,
      onlyMissedWhenPayableByViewer: onlyMissedWhenPayableByViewer,
      homeCreatorId: home.createdBy,
    );
  }

  double _regularPayForActiveMonth() {
    var sum = 0.0;
    for (final inc in incomes) {
      if (inc.kind != IncomeKind.monthly.wireValue) continue;
      final res = resolveIncomeStatusForMonth(
        income: inc,
        month: activeMonth,
        today: now,
        amounts: incomeAmounts,
        receipts: incomeReceipts,
      );
      if (res.isActive && !res.isSkipped && res.scheduledAmount != null) {
        sum += res.scheduledAmount!;
      }
    }
    return sum;
  }

  /// Self-contained Riverpod [Override]s for isolated unit and widget tests.
  List<Override> providerOverrides({
    bool v3ShellEnabled = true,
    String? selectedMonth,
    BillsTabFilter? billsTab,
    LoanSortMode? loanSort,
    Set<CommitmentWhoPays>? loanFoldedGroups,
    LoanPlanStrategy? loanPlanStrategy,
    int? loanExtraChip,
    double? loanRolledClosedEmi,
    Set<String>? closeEarlyPickedIds,
    V3JustClosedLoansBannerEntry? justClosedNotice,
    List<MoneyGoalSummary> savingsGoals = const <MoneyGoalSummary>[],
    MoneySavingsSource savingsSource = const ZeroMoneySavingsSource(),
    bool overrideSavingsProviders = true,
    MoneySavingsSource? savingsSourceOverride,
    List<MoneyGoalSummary>? savingsGoalsOverride,
    List<LocalAccount> accounts = const <LocalAccount>[],
    List<LocalStatementCheck> statementChecks = const <LocalStatementCheck>[],
    List<LocalSavingKind> savingKinds = const <LocalSavingKind>[],
    List<LocalSavingGoal> savingGoalRows = const <LocalSavingGoal>[],
    List<LocalSavingPlan> savingPlans = const <LocalSavingPlan>[],
    List<LocalSavingEntry> savingEntries = const <LocalSavingEntry>[],
    List<LocalSavingValue> savingValues = const <LocalSavingValue>[],
    Map<String, String> localGoalPhotoPaths = const <String, String>{},
    Set<String> pendingDeleteExpenseIds = const <String>{},
    Set<String> pendingDeleteCommitmentIds = const <String>{},
    Set<String> pendingDeleteAccountIds = const <String>{},
    Set<String> pendingDeleteSavingGoalIds = const <String>{},
    Set<String> pendingDeleteSavingEntryIds = const <String>{},
  }) {
    final filteredSubs = pendingDeleteCommitmentIds.isEmpty
        ? subscriptions
        : subscriptions
              .where((s) => !pendingDeleteCommitmentIds.contains(s.id))
              .toList(growable: false);
    final filteredAccounts = pendingDeleteAccountIds.isEmpty
        ? accounts
        : accounts
              .where((a) => !pendingDeleteAccountIds.contains(a.id))
              .toList(growable: false);
    final effectiveSelectedMonth =
        selectedMonth ??
        (activeMonth != formatBudgetMonthKey(now) ? activeMonth : null);

    return <Override>[
      homeClockNowProvider.overrideWithValue(now),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      v3ShellProvider.overrideWith(
        () => _FixedCommitmentShellFlag(v3ShellEnabled),
      ),
      activeHomeIdProvider.overrideWith(() => _FixedCommitmentHomeId(home.id)),
      activeHomeProvider.overrideWithValue(AsyncData<LocalHome?>(home)),
      activeHomeHasPartnerProvider.overrideWith(
        () => _FixedCommitmentHasPartner(hasPartner),
      ),
      authProvider.overrideWith(() => _FixedCommitmentAuth(authUser)),
      userProfileProvider.overrideWith(
        () => _FixedCommitmentUserProfile(viewerProfile),
      ),
      partnerProfileProvider.overrideWith(
        () => _FixedCommitmentPartnerProfile(partnerProfile),
      ),
      monthlyBudgetProvider.overrideWith(
        () => _FixedCommitmentBudget(home.monthlyBudget),
      ),
      activeHomeBudgetMonthsProvider.overrideWithValue(
        AsyncData<List<LocalBudgetMonth>>(budgetRows),
      ),
      activeHomeExpensesProvider.overrideWithValue(
        AsyncData<List<LocalExpense>>(expenses),
      ),
      activeHomeSubscriptionsProvider.overrideWithValue(
        AsyncData<List<LocalSubscription>>(filteredSubs),
      ),
      activeHomeCommitmentPaymentsProvider.overrideWithValue(
        AsyncData<List<LocalCommitmentPayment>>(payments),
      ),
      activeHomeIncomesProvider.overrideWithValue(
        AsyncData<List<LocalIncome>>(incomes),
      ),
      activeHomeIncomeAmountsProvider.overrideWithValue(
        AsyncData<List<LocalIncomeAmount>>(incomeAmounts),
      ),
      activeHomeIncomeReceiptsProvider.overrideWithValue(
        AsyncData<List<LocalIncomeReceipt>>(incomeReceipts),
      ),
      activeHomeMoneyDateMarksProvider.overrideWithValue(
        const AsyncData<List<LocalMoneyDateMark>>(<LocalMoneyDateMark>[]),
      ),
      activeHomePayAllocationsProvider.overrideWithValue(
        const AsyncData<List<LocalPayAllocation>>(<LocalPayAllocation>[]),
      ),
      activeHomeAccountsProvider.overrideWithValue(
        AsyncData<List<LocalAccount>>(filteredAccounts),
      ),
      activeHomeStatementChecksProvider.overrideWithValue(
        AsyncData<List<LocalStatementCheck>>(statementChecks),
      ),
      activeHomeSavingKindsProvider.overrideWithValue(
        AsyncData<List<LocalSavingKind>>(savingKinds),
      ),
      activeHomeSavingGoalsProvider.overrideWithValue(
        AsyncData<List<LocalSavingGoal>>(savingGoalRows),
      ),
      activeHomeSavingPlansProvider.overrideWithValue(
        AsyncData<List<LocalSavingPlan>>(savingPlans),
      ),
      activeHomeSavingEntriesProvider.overrideWithValue(
        AsyncData<List<LocalSavingEntry>>(savingEntries),
      ),
      activeHomeSavingValuesProvider.overrideWithValue(
        AsyncData<List<LocalSavingValue>>(savingValues),
      ),
      v3GoalLocalPhotoPathsProvider.overrideWithValue(
        AsyncData<Map<String, String>>(localGoalPhotoPaths),
      ),
      pendingDeleteIdsProvider(
        PendingDeleteKind.income,
      ).overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(
        PendingDeleteKind.expense,
      ).overrideWithValue(pendingDeleteExpenseIds),
      pendingDeleteIdsProvider(
        PendingDeleteKind.commitment,
      ).overrideWithValue(pendingDeleteCommitmentIds),
      pendingDeleteIdsProvider(
        PendingDeleteKind.payAllocation,
      ).overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(
        PendingDeleteKind.account,
      ).overrideWithValue(pendingDeleteAccountIds),
      pendingDeleteIdsProvider(
        PendingDeleteKind.savingGoal,
      ).overrideWithValue(pendingDeleteSavingGoalIds),
      pendingDeleteIdsProvider(
        PendingDeleteKind.savingEntry,
      ).overrideWithValue(pendingDeleteSavingEntryIds),
      if (overrideSavingsProviders) ...<Override>[
        v3MoneySavingsSourceProvider.overrideWithValue(savingsSource),
        v3SavingsGoalsProvider.overrideWithValue(savingsGoals),
      ] else ...<Override>[
        if (savingsSourceOverride != null)
          v3MoneySavingsSourceProvider.overrideWithValue(savingsSourceOverride),
        if (savingsGoalsOverride != null)
          v3SavingsGoalsProvider.overrideWithValue(savingsGoalsOverride),
      ],
      if (effectiveSelectedMonth != null)
        v3SelectedSpendMonthProvider.overrideWith(
          () => _FixedCommitmentSelectedMonth(effectiveSelectedMonth),
        ),
      if (billsTab != null)
        v3SelectedBillsTabProvider.overrideWith(() => _FixedBillsTab(billsTab)),
      if (loanSort != null)
        v3SelectedLoanSortProvider.overrideWith(() => _FixedLoanSort(loanSort)),
      if (loanFoldedGroups != null)
        v3FoldedLoanGroupsProvider.overrideWith(
          () => _FixedLoanFoldedGroups(loanFoldedGroups),
        ),
      if (loanPlanStrategy != null)
        v3SelectedLoanPlanStrategyProvider.overrideWith(
          () => _FixedLoanStrategy(loanPlanStrategy),
        ),
      if (loanExtraChip != null)
        v3SelectedLoanExtraChipProvider.overrideWith(
          () => _FixedLoanExtra(loanExtraChip),
        ),
      if (loanRolledClosedEmi != null)
        v3LoanPlanRolledClosedEmiProvider.overrideWith(
          () => _FixedLoanRolledClosedEmi(loanRolledClosedEmi),
        ),
      if (closeEarlyPickedIds != null)
        v3CloseEarlyPickedIdsProvider.overrideWith(
          () => _FixedCloseEarlyPicked(closeEarlyPickedIds),
        ),
      if (justClosedNotice != null)
        v3JustClosedLoansNoticeProvider.overrideWith(
          () => _FixedJustClosedNotice(justClosedNotice),
        ),
    ];
  }
}

class _FixedCommitmentShellFlag extends V3ShellFlagNotifier {
  final bool enabled;
  _FixedCommitmentShellFlag(this.enabled);
  @override
  bool build() => enabled;
}

class _FixedCommitmentHomeId extends ActiveHomeNotifier {
  final String id;
  _FixedCommitmentHomeId(this.id);
  @override
  String? build() => id;
}

class _FixedCommitmentHasPartner extends ActiveHomePartnerNotifier {
  final bool value;
  _FixedCommitmentHasPartner(this.value);
  @override
  bool build() => value;
}

class _FixedCommitmentAuth extends AuthNotifier {
  final CoveUser user;
  _FixedCommitmentAuth(this.user);
  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
}

class _FixedCommitmentUserProfile extends UserProfileNotifier {
  final UserProfileState initial;
  _FixedCommitmentUserProfile(this.initial);
  @override
  UserProfileState build() => initial;
}

class _FixedCommitmentPartnerProfile extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _FixedCommitmentPartnerProfile(this.initial);
  @override
  PartnerProfileState build() => initial;
}

class _FixedCommitmentBudget extends MonthlyBudgetNotifier {
  final double? initial;
  _FixedCommitmentBudget(this.initial);
  @override
  double? build() => initial;
}

class _FixedCommitmentSelectedMonth extends V3SelectedSpendMonthNotifier {
  final String? initial;
  _FixedCommitmentSelectedMonth(this.initial);
  @override
  String? build() => initial;
}

class _FixedBillsTab extends V3SelectedBillsTabNotifier {
  final BillsTabFilter initial;
  _FixedBillsTab(this.initial);
  @override
  BillsTabFilter build() => initial;
}

class _FixedLoanSort extends V3SelectedLoanSortNotifier {
  final LoanSortMode initial;
  _FixedLoanSort(this.initial);
  @override
  LoanSortMode build() => initial;
}

class _FixedLoanFoldedGroups extends V3FoldedLoanGroupsNotifier {
  final Set<CommitmentWhoPays> initial;
  bool _seeded = false;
  _FixedLoanFoldedGroups(this.initial);
  @override
  Set<CommitmentWhoPays> build() {
    final current = super.build();
    if (!_seeded) {
      _seeded = true;
      return Set<CommitmentWhoPays>.unmodifiable(initial);
    }
    return current;
  }
}

class _FixedLoanStrategy extends V3SelectedLoanPlanStrategyNotifier {
  final LoanPlanStrategy initial;
  _FixedLoanStrategy(this.initial);
  @override
  LoanPlanStrategy build() => initial;
}

class _FixedLoanExtra extends V3SelectedLoanExtraChipNotifier {
  final int initial;
  _FixedLoanExtra(this.initial);
  @override
  int build() => initial;
}

class _FixedCloseEarlyPicked extends V3CloseEarlyPickedIdsNotifier {
  final Set<String> initial;
  bool _seeded = false;
  _FixedCloseEarlyPicked(this.initial);
  @override
  Set<String> build() {
    final current = super.build();
    if (!_seeded) {
      _seeded = true;
      return Set<String>.unmodifiable(initial);
    }
    return current;
  }
}

class _FixedLoanRolledClosedEmi extends V3LoanPlanRolledClosedEmiNotifier {
  final double initial;
  _FixedLoanRolledClosedEmi(this.initial);
  @override
  double build() => initial;
}

class _FixedJustClosedNotice extends V3JustClosedLoansNoticeNotifier {
  final V3JustClosedLoansBannerEntry? initial;
  bool _seeded = false;
  _FixedJustClosedNotice(this.initial);
  @override
  V3JustClosedLoansBannerEntry? build() {
    final current = super.build();
    if (!_seeded) {
      _seeded = true;
      return initial;
    }
    return current;
  }
}

/// Deterministic fixture factory for all 12 scenarios (`V3.4b` item 9 & Rule 5).
abstract final class V3CommitmentFixtures {
  static V3CommitmentFixture forScenario(V3CommitmentScenario scenario) {
    switch (scenario) {
      case V3CommitmentScenario.today:
        return today();
      case V3CommitmentScenario.dayOne:
        return dayOne();
      case V3CommitmentScenario.missedPayment:
        return missedPayment();
      case V3CommitmentScenario.overBudget:
        return overBudget();
      case V3CommitmentScenario.monthEnd:
        return monthEnd();
      case V3CommitmentScenario.noBills:
        return noBills();
      case V3CommitmentScenario.noLoans:
        return noLoans();
      case V3CommitmentScenario.allBillsPaid:
        return allBillsPaid();
      case V3CommitmentScenario.loanOnLastEmi:
        return loanOnLastEmi();
      case V3CommitmentScenario.loanClosedEarly:
        return loanClosedEarly();
      case V3CommitmentScenario.ancysLoansOnly:
        return ancysLoansOnly();
      case V3CommitmentScenario.monthWithYearlyBillDue:
        return monthWithYearlyBillDue();
    }
  }

  /// The five canonical household states required by rule 5.
  static List<V3CommitmentFixture> allFiveStates() => <V3CommitmentFixture>[
    today(),
    dayOne(),
    missedPayment(),
    overBudget(),
    monthEnd(),
  ];

  /// All twelve fixtures required by `V3.4b` item 9.
  static List<V3CommitmentFixture> allFixtures() =>
      V3CommitmentScenario.values.map(forScenario).toList(growable: false);

  /// 1. **Today** (`Wed 21 Oct 2026, 18:30`):
  /// - `22` monthly bills & subscriptions (`17` bills + `5` subscriptions =
  ///   `₹1,45,907/month`; `21` paid = `₹1,42,307`; `Car insurance ₹3,600` due
  ///   tomorrow `22 Oct`; `Cult gym` due for `"Still using?"`; `Netflix` price
  ///   went up from `₹499` to `₹649`).
  /// - `19` active loans (`16` You = `₹1,14,100`, `3` Ancy = `₹25,210`, total
  ///   `₹1,39,310/month`, `₹23,28,098` left of `₹43,92,507`, `47%` paid back,
  ///   `Aug 2029` loan-free, `27%` of `₹5,10,000` regular pay, rolled plan
  ///   `Mar ’28` `17 months sooner`).
  /// - `3` savings commitments (`Emergency SIP`, `Nifty 50 Mutual Fund`,
  ///   `Gold SIP`) included in `LocalSubscriptions` to verify savings never
  ///   appear as bills or loans (`V3.4b` item 1).
  static V3CommitmentFixture today({
    bool includeYearlySetAsideBills = false,
    bool includeSavingsCommitments = true,
  }) {
    final base = V3MoneyFixtures.today();
    final data = _buildHouseholdV17Dataset(
      now: base.now,
      missedWeddingEmi: false,
      includeYearlySetAsideBills: includeYearlySetAsideBills,
      includeSavingsCommitments: includeSavingsCommitments,
    );
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.today,
      moneyBase: base,
      subscriptions: data.subscriptions,
      payments: data.payments,
    );
  }

  /// 2. **Day one** (`Mon 1 Jun 2026, 09:12`): brand-new household with zero
  /// commitments, zero payments, and zero incomes.
  static V3CommitmentFixture dayOne({bool hasPartner = false}) {
    final base = V3MoneyFixtures.dayOne(hasPartner: hasPartner);
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.dayOne,
      moneyBase: base,
      subscriptions: const <LocalSubscription>[],
      payments: const <LocalCommitmentPayment>[],
    );
  }

  /// 3. **Missed a payment** (`Mon 26 Oct 2026, 09:40`): `Wedding loan`
  /// (`₹25,201`, `'manual'`, due `Sun 25 Oct`) is missed; all `22` October bills
  /// are paid (`₹1,45,907`).
  static V3CommitmentFixture missedPayment() {
    final base = V3MoneyFixtures.missedPayment();
    final data = _buildHouseholdV17Dataset(
      now: base.now,
      missedWeddingEmi: true,
    );
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.missedPayment,
      moneyBase: base,
      subscriptions: data.subscriptions,
      payments: data.payments,
    );
  }

  /// 4. **Over budget** (`Fri 30 Oct 2026, 20:05`): spends `₹52,340` over
  /// `₹50,000` budget; all October bills and EMIs are paid.
  static V3CommitmentFixture overBudget() {
    final base = V3MoneyFixtures.overBudget();
    final data = _buildHouseholdV17Dataset(
      now: base.now,
      missedWeddingEmi: false,
    );
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.overBudget,
      moneyBase: base,
      subscriptions: data.subscriptions,
      payments: data.payments,
    );
  }

  /// 5. **Month end** (`Sun 1 Nov 2026, 10:20`): fresh November (`22` bills
  /// unpaid starting `2 Nov` = `₹1,45,907` left; October fully paid in
  /// `LocalCommitmentPayments`).
  static V3CommitmentFixture monthEnd() {
    final base = V3MoneyFixtures.monthEnd();
    final data = _buildHouseholdV17Dataset(
      now: base.now,
      missedWeddingEmi: false,
    );
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.monthEnd,
      moneyBase: base,
      subscriptions: data.subscriptions,
      payments: data.payments,
    );
  }

  /// 6. **No bills** (`Wed 21 Oct 2026`): household has all `19` loans and
  /// incomes, plus `3` savings commitments, and **zero** bills or subscriptions.
  static V3CommitmentFixture noBills() {
    final base = V3MoneyFixtures.today();
    final data = _buildHouseholdV17Dataset(
      now: base.now,
      missedWeddingEmi: false,
      includeBills: false,
      includeLoans: true,
    );
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.noBills,
      moneyBase: base,
      subscriptions: data.subscriptions,
      payments: data.payments,
    );
  }

  /// 7. **No loans** (`Wed 21 Oct 2026`): household has all `22` bills &
  /// subscriptions and incomes, plus `3` savings commitments, and **zero** loans.
  static V3CommitmentFixture noLoans() {
    final base = V3MoneyFixtures.today();
    final data = _buildHouseholdV17Dataset(
      now: base.now,
      missedWeddingEmi: false,
      includeBills: true,
      includeLoans: false,
    );
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.noLoans,
      moneyBase: base,
      subscriptions: data.subscriptions,
      payments: data.payments,
    );
  }

  /// 8. **All bills paid** (`Fri 23 Oct 2026, 12:00`): all `22` October bills
  /// (`₹1,45,907`) are marked paid (`leftThisMonth == 0`, next due `2 Nov`),
  /// with no missed loans.
  static V3CommitmentFixture allBillsPaid() {
    final base = V3MoneyFixtures.today();
    final oct23 = DateTime(2026, 10, 23, 12, 0);
    final data = _buildHouseholdV17Dataset(
      now: oct23,
      missedWeddingEmi: false,
      markAllCurrentMonthBillsPaid: true,
    );
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.allBillsPaid,
      moneyBase: base,
      nowOverride: oct23,
      subscriptions: data.subscriptions,
      payments: data.payments,
    );
  }

  /// 9. **Loan on its last EMI** (`Wed 21 Oct 2026`): single active loan
  /// (`AC instalment`, `totalInstallments: 12`, `paidInstallments: 11`,
  /// `leftInstallments: 1`, due `22 Oct 2026`, `endMonth == '2026-10'`,
  /// `loanFreeMonth == '2026-11'`).
  static V3CommitmentFixture loanOnLastEmi() {
    final base = V3MoneyFixtures.today();
    final billsOnly = _buildHouseholdV17Dataset(
      now: base.now,
      missedWeddingEmi: false,
      includeBills: true,
      includeLoans: false,
    );
    const lastLoanId = 'e_last_emi';
    const firstMonth = '2025-11';
    final loan = LocalSubscription(
      id: lastLoanId,
      homeId: V3CommitmentFixture.homeId,
      name: 'AC instalment',
      amount: 3974,
      currency: 'INR',
      billingCycle: 'monthly',
      nextBillingDate: DateTime(2026, 10, 22),
      category: 'Loan',
      isActive: true,
      isPrivate: false,
      createdBy: V3CommitmentFixture.viewerUserId,
      createdAt: DateTime.utc(2025, 11, 1),
      endDate: DateTime(2026, 10, 22),
      paidBy: V3CommitmentFixture.viewerUserId,
      financedThrough: 'Bajaj Finserv',
      totalInstallments: 12,
      paidInstallments: 11,
      kind: CommitmentKind.loan.wireValue,
      loanType: CommitmentLoanType.merchantEmi.wireValue,
      lender: 'Bajaj Finserv',
      dueDay: 22,
      markedHow: CommitmentMarkedHow.manual.wireValue,
      whoPays: CommitmentWhoPays.you.wireValue,
      remindDaysBefore: 2,
      firstEmiMonth: firstMonth,
    );
    final inferred = buildInferredLoanPayments(
      subscriptionId: lastLoanId,
      paidCount: 11,
      dueDay: 22,
      amount: 3974,
      markedAtUtc: DateTime.utc(2026, 9, 22, 10, 0),
      markedBy: V3CommitmentFixture.viewerUserId,
      firstEmiMonthKey: firstMonth,
    );
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.loanOnLastEmi,
      moneyBase: base,
      subscriptions: <LocalSubscription>[...billsOnly.subscriptions, loan],
      payments: <LocalCommitmentPayment>[
        ...billsOnly.payments,
        for (final spec in inferred)
          LocalCommitmentPayment(
            id: spec.id,
            subscriptionId: spec.subscriptionId,
            dueOn: spec.dueOn,
            state: spec.state,
            paidOn: spec.paidOn,
            amount: spec.amount,
            source: spec.source,
            markedBy: spec.markedBy,
            markedAt: spec.markedAtUtc,
          ),
      ],
    );
  }

  /// 10. **Loan closed early** (`Wed 21 Oct 2026`, `486:19708`): the 3 picked
  /// loans from `486:19439` (`iPhone EMI ₹5,000`, `Sofa EMI ₹4,000`,
  /// `Watch EMI ₹3,000`) are closed early (`isActive = false`, `closedHow = 'early'`,
  /// zero payment rows written for skipped future months), leaving `16` running
  /// loans (`₹1,27,310/month`, `₹21,20,098` left to pay).
  static V3CommitmentFixture loanClosedEarly() {
    final base = V3MoneyFixtures.today();
    final data = _buildHouseholdV17Dataset(
      now: base.now,
      missedWeddingEmi: false,
      closedEarlyIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
    );
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.loanClosedEarly,
      moneyBase: base,
      subscriptions: data.subscriptions,
      payments: data.payments,
    );
  }

  /// 11. **Ancy's loans only** (`Wed 21 Oct 2026`): only Ancy's `3` loans are
  /// active (`Education loan ₹16,511`, `Laptop EMI ₹6,200`, `Phone EMI ₹2,499` =
  /// `₹25,210/month`), with `You` having zero loans.
  static V3CommitmentFixture ancysLoansOnly() {
    final base = V3MoneyFixtures.today();
    final data = _buildHouseholdV17Dataset(
      now: base.now,
      missedWeddingEmi: false,
      onlyPartnerLoans: true,
    );
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.ancysLoansOnly,
      moneyBase: base,
      subscriptions: data.subscriptions,
      payments: data.payments,
    );
  }

  /// 12. **A month with a yearly bill due** (`Wed 21 Oct 2026`): includes the
  /// 3 annual bills from `486:16794` (`Health insurance ₹18,000` Mar,
  /// `Diwali gifts ₹24,000` due `25 Oct 2026` in the viewed October month,
  /// `Car service ₹9,000` Feb; total set-aside `₹4,250 a month`).
  static V3CommitmentFixture monthWithYearlyBillDue() {
    final base = V3MoneyFixtures.today();
    final data = _buildHouseholdV17Dataset(
      now: base.now,
      missedWeddingEmi: false,
      includeYearlySetAsideBills: true,
      yearlyDiwaliDueThisMonth: true,
    );
    return _fromMoneyBase(
      scenario: V3CommitmentScenario.monthWithYearlyBillDue,
      moneyBase: base,
      subscriptions: data.subscriptions,
      payments: data.payments,
    );
  }

  /// **One loan** (`V3.4f` item 6): single active loan (`Wedding loan`,
  /// `₹25,201/month`, `34` left of `48`, `Cred · Bank loan`, `You`), alongside
  /// the household's bills and regular pay (`₹5,10,000` -> `5%` of pay).
  static V3CommitmentFixture oneLoan() {
    final base = today();
    final keptSubs = base.subscriptions
        .where((s) => s.kind != CommitmentKind.loan.wireValue || s.id == 'e1')
        .toList(growable: false);
    final keptSubIds = keptSubs.map((s) => s.id).toSet();
    final keptPayments = base.payments
        .where((p) => keptSubIds.contains(p.subscriptionId))
        .toList(growable: false);
    return V3CommitmentFixture(
      scenario: V3CommitmentScenario.today,
      now: base.now,
      activeMonth: base.activeMonth,
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: base.partnerProfile,
      hasPartner: base.hasPartner,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: base.expenses,
      subscriptions: keptSubs,
      payments: keptPayments,
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }

  /// **40 running loans** (`V3.4f` item 5 performance fixture): deterministic
  /// `40`-loan household (`28` You + `12` Ancy across `Bank loan`, `Card EMI`,
  /// and `Merchant EMI`) for verifying jank-free sliver scrolling.
  static V3CommitmentFixture fortyLoans({int count = 40}) {
    final base = today();
    final nonLoanSubs = base.subscriptions
        .where((s) => s.kind != CommitmentKind.loan.wireValue)
        .toList(growable: false);
    final nonLoanIds = nonLoanSubs.map((s) => s.id).toSet();
    final nonLoanPayments = base.payments
        .where((p) => nonLoanIds.contains(p.subscriptionId))
        .toList(growable: false);

    const types = <CommitmentLoanType>[
      CommitmentLoanType.bank,
      CommitmentLoanType.cardEmi,
      CommitmentLoanType.merchantEmi,
    ];
    const lendersByType = <CommitmentLoanType, List<String>>{
      CommitmentLoanType.bank: <String>['SBI', 'HDFC', 'Bajaj Finance', 'Cred'],
      CommitmentLoanType.cardEmi: <String>[
        'Amex card',
        'HDFC card',
        'SBI card',
        'ICICI card',
      ],
      CommitmentLoanType.merchantEmi: <String>[
        'Bajaj Finserv',
        'Pepperfry',
        'Amazon Pay Later',
        'Paytm',
      ],
    };

    final generatedSubs = <LocalSubscription>[...nonLoanSubs];
    final generatedPayments = <LocalCommitmentPayment>[...nonLoanPayments];

    for (var i = 0; i < count; i++) {
      final id = 'perf_loan_${i + 1}';
      final type = types[i % types.length];
      final lenders = lendersByType[type]!;
      final lender = lenders[i % lenders.length];
      final isPartner = i % 10 >= 7; // 70% You (28), 30% Ancy (12)
      final who = isPartner ? CommitmentWhoPays.ancy : CommitmentWhoPays.you;
      final payerId = isPartner
          ? V3CommitmentFixture.partnerUserId
          : V3CommitmentFixture.viewerUserId;
      final total = 12 + (i % 5) * 12; // 12, 24, 36, 48, 60
      final paid = (3 + (i * 3) % (total - 2)).clamp(1, total - 1);
      final dueDay = (i % 27) + 1;
      final amount = 1200.0 + ((count - i) * 425.0);
      final isPastOrTodayInOct = dueDay <= base.now.day;
      final nextBilling = isPastOrTodayInOct
          ? DateTime(2026, 11, dueDay)
          : DateTime(2026, 10, dueDay);
      final nextKey = formatCommitmentMonthKey(nextBilling);
      final firstMonth = addCommitmentMonths(nextKey, -paid);
      final endMonth = addCommitmentMonths(firstMonth, total - 1);
      final endDate = resolveCommitmentDueDate(month: endMonth, dueDay: dueDay);

      generatedSubs.add(
        LocalSubscription(
          id: id,
          homeId: V3CommitmentFixture.homeId,
          name: 'Loan #${i + 1}',
          amount: amount,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: nextBilling,
          category: 'Loan',
          isActive: true,
          isPrivate: false,
          createdBy: payerId,
          createdAt: DateTime.utc(2025, 1, 1),
          endDate: endDate,
          paidBy: payerId,
          financedThrough: lender,
          totalInstallments: total,
          paidInstallments: paid,
          kind: CommitmentKind.loan.wireValue,
          loanType: type.wireValue,
          lender: lender,
          dueDay: dueDay,
          markedHow: type == CommitmentLoanType.cardEmi
              ? CommitmentMarkedHow.manual.wireValue
              : CommitmentMarkedHow.auto.wireValue,
          whoPays: who.wireValue,
          remindDaysBefore: 2,
          firstEmiMonth: firstMonth,
        ),
      );

      final specs = buildInferredLoanPayments(
        subscriptionId: id,
        paidCount: paid,
        dueDay: dueDay,
        amount: amount,
        markedAtUtc: DateTime.utc(2026, 10, 1, 10, 0),
        markedBy: payerId,
        firstEmiMonthKey: firstMonth,
      );
      for (final spec in specs) {
        generatedPayments.add(
          LocalCommitmentPayment(
            id: spec.id,
            subscriptionId: spec.subscriptionId,
            dueOn: spec.dueOn,
            state: spec.state,
            paidOn: spec.paidOn,
            amount: spec.amount,
            source: spec.source,
            markedBy: spec.markedBy,
            markedAt: spec.markedAtUtc,
          ),
        );
      }
    }

    return V3CommitmentFixture(
      scenario: V3CommitmentScenario.today,
      now: base.now,
      activeMonth: base.activeMonth,
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: base.partnerProfile,
      hasPartner: base.hasPartner,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: base.expenses,
      subscriptions: generatedSubs,
      payments: generatedPayments,
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }

  /// **Car loan, auto-debit** (`V3.4g` frame `486:19272`):
  /// `Car loan` (`SBI · Car`, `₹18,465/month`, `15 of 60 paid`, `dueDay 10`,
  /// `firstEmiMonth '2025-08'`, `endMonth '2030-07'`, `loanAccountLast4 '3391'`,
  /// `Next EMI: Tue 10 Nov` / `In 20 days` / `Reminder on Sun 8 Nov`).
  static V3CommitmentFixture carLoanAutoDebit() {
    final base = today();
    const carLoanId = 'e_car';
    const firstMonth = '2025-08';
    final carSub = LocalSubscription(
      id: carLoanId,
      homeId: V3CommitmentFixture.homeId,
      name: 'Car loan',
      amount: 18465,
      currency: 'INR',
      billingCycle: 'monthly',
      nextBillingDate: DateTime(2026, 11, 10),
      category: 'Car',
      isActive: true,
      isPrivate: false,
      createdBy: V3CommitmentFixture.viewerUserId,
      createdAt: DateTime.utc(2025, 8, 1),
      endDate: DateTime(2030, 7, 10),
      paidBy: V3CommitmentFixture.viewerUserId,
      financedThrough: 'SBI',
      totalInstallments: 60,
      paidInstallments: 15,
      kind: CommitmentKind.loan.wireValue,
      loanType: CommitmentLoanType.bank.wireValue,
      lender: 'SBI',
      dueDay: 10,
      markedHow: CommitmentMarkedHow.auto.wireValue,
      whoPays: CommitmentWhoPays.you.wireValue,
      remindDaysBefore: 2,
      firstEmiMonth: firstMonth,
      loanAccountLast4: '3391',
    );
    final inferred = buildInferredLoanPayments(
      subscriptionId: carLoanId,
      paidCount: 15,
      dueDay: 10,
      amount: 18465,
      markedAtUtc: DateTime.utc(2026, 10, 10, 10, 0),
      markedBy: V3CommitmentFixture.viewerUserId,
      firstEmiMonthKey: firstMonth,
    );
    return V3CommitmentFixture(
      scenario: V3CommitmentScenario.today,
      now: base.now,
      activeMonth: base.activeMonth,
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: base.partnerProfile,
      hasPartner: base.hasPartner,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: base.expenses,
      subscriptions: <LocalSubscription>[...base.subscriptions, carSub],
      payments: <LocalCommitmentPayment>[
        ...base.payments,
        for (final spec in inferred)
          LocalCommitmentPayment(
            id: spec.id,
            subscriptionId: spec.subscriptionId,
            dueOn: spec.dueOn,
            state: spec.state,
            paidOn: spec.paidOn,
            amount: spec.amount,
            source: spec.source,
            markedBy: spec.markedBy,
            markedAt: spec.markedAtUtc,
          ),
      ],
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }

  /// **Loan closed (paid off)** (`V3.4g` item 6): `AC instalment` finished all
  /// `12 of 12` EMIs (`isActive = false`, `closedHow = 'paid_off'`, read-only).
  static V3CommitmentFixture loanPaidOff() {
    final base = loanOnLastEmi();
    final updatedSubs = <LocalSubscription>[
      for (final s in base.subscriptions)
        if (s.id == 'e_last_emi')
          s.copyWith(
            nextBillingDate: DateTime(2026, 11, 22),
            isActive: false,
            paidInstallments: const Value<int?>(12),
            closedAt: Value<DateTime?>(DateTime.utc(2026, 10, 22, 10, 0)),
            closedHow: Value<String?>(CommitmentClosedHow.paidOff.wireValue),
          )
        else
          s,
    ];
    final finalPay = LocalCommitmentPayment(
      id: 'pay_e_last_emi_2026-10-22',
      subscriptionId: 'e_last_emi',
      dueOn: '2026-10-22',
      state: CommitmentPaymentState.paid.wireValue,
      paidOn: '2026-10-22',
      amount: 3974,
      source: CommitmentPaymentSource.exact.wireValue,
      markedBy: V3CommitmentFixture.viewerUserId,
      markedAt: DateTime.utc(2026, 10, 22, 10, 0),
    );
    return V3CommitmentFixture(
      scenario: V3CommitmentScenario.today,
      now: DateTime(2026, 10, 23, 12, 0),
      activeMonth: base.activeMonth,
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: base.partnerProfile,
      hasPartner: base.hasPartner,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: base.expenses,
      subscriptions: updatedSubs,
      payments: <LocalCommitmentPayment>[...base.payments, finalPay],
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }

  /// **Loan with no first EMI** (`V3.4g` item 6): includes both:
  /// - `'e_no_first_emi'` (`firstEmiMonth == null`, `0` paid of `24`, brand-new
  ///   loan whose first EMI hasn't occurred yet), and
  /// - `'e_legacy_null_first'` (`firstEmiMonth == null`, `6` paid of `18`,
  ///   un-backfilled legacy loan row).
  static V3CommitmentFixture loanWithNoFirstEmi() {
    final base = today();
    final brandNewLoan = LocalSubscription(
      id: 'e_no_first_emi',
      homeId: V3CommitmentFixture.homeId,
      name: 'Home interior loan',
      amount: 9500,
      currency: 'INR',
      billingCycle: 'monthly',
      nextBillingDate: DateTime(2026, 11, 15),
      category: 'Home',
      isActive: true,
      isPrivate: false,
      createdBy: V3CommitmentFixture.viewerUserId,
      createdAt: DateTime.utc(2026, 10, 21),
      endDate: DateTime(2028, 10, 15),
      paidBy: V3CommitmentFixture.viewerUserId,
      financedThrough: 'HDFC',
      totalInstallments: 24,
      paidInstallments: 0,
      kind: CommitmentKind.loan.wireValue,
      loanType: CommitmentLoanType.bank.wireValue,
      lender: 'HDFC',
      dueDay: 15,
      markedHow: CommitmentMarkedHow.manual.wireValue,
      whoPays: CommitmentWhoPays.you.wireValue,
      remindDaysBefore: 2,
      firstEmiMonth: null,
    );
    final legacyLoan = LocalSubscription(
      id: 'e_legacy_null_first',
      homeId: V3CommitmentFixture.homeId,
      name: 'Solar loan',
      amount: 4200,
      currency: 'INR',
      billingCycle: 'monthly',
      nextBillingDate: DateTime(2026, 11, 5),
      category: 'Loan',
      isActive: true,
      isPrivate: false,
      createdBy: V3CommitmentFixture.viewerUserId,
      createdAt: DateTime.utc(2026, 5, 1),
      endDate: DateTime(2027, 10, 5),
      paidBy: V3CommitmentFixture.viewerUserId,
      financedThrough: 'SBI',
      totalInstallments: 18,
      paidInstallments: 6,
      kind: CommitmentKind.loan.wireValue,
      loanType: CommitmentLoanType.bank.wireValue,
      lender: 'SBI',
      dueDay: 5,
      markedHow: CommitmentMarkedHow.auto.wireValue,
      whoPays: CommitmentWhoPays.both.wireValue,
      remindDaysBefore: 2,
      firstEmiMonth: null,
    );
    return V3CommitmentFixture(
      scenario: V3CommitmentScenario.today,
      now: base.now,
      activeMonth: base.activeMonth,
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: base.partnerProfile,
      hasPartner: base.hasPartner,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: base.expenses,
      subscriptions: <LocalSubscription>[
        ...base.subscriptions,
        brandNewLoan,
        legacyLoan,
      ],
      payments: base.payments,
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }

  static V3CommitmentFixture _fromMoneyBase({
    required V3CommitmentScenario scenario,
    required V3MoneyFixture moneyBase,
    DateTime? nowOverride,
    String? activeMonthOverride,
    required List<LocalSubscription> subscriptions,
    required List<LocalCommitmentPayment> payments,
  }) {
    return V3CommitmentFixture(
      scenario: scenario,
      now: nowOverride ?? moneyBase.now,
      activeMonth: activeMonthOverride ?? moneyBase.activeMonth,
      home: moneyBase.home,
      authUser: moneyBase.authUser,
      viewerProfile: moneyBase.viewerProfile,
      partnerProfile: moneyBase.partnerProfile,
      hasPartner: moneyBase.hasPartner,
      viewerAvatar: moneyBase.viewerAvatar,
      partnerAvatar: moneyBase.partnerAvatar,
      budgetRows: moneyBase.budgetRows,
      expenses: moneyBase.expenses,
      subscriptions: subscriptions,
      payments: payments,
      incomes: moneyBase.incomes,
      incomeAmounts: moneyBase.incomeAmounts,
      incomeReceipts: moneyBase.incomeReceipts,
    );
  }

  static ({
    List<LocalSubscription> subscriptions,
    List<LocalCommitmentPayment> payments,
  })
  _buildHouseholdV17Dataset({
    required DateTime now,
    required bool missedWeddingEmi,
    bool includeBills = true,
    bool includeLoans = true,
    bool includeYearlySetAsideBills = false,
    bool yearlyDiwaliDueThisMonth = false,
    bool includeSavingsCommitments = true,
    bool markAllCurrentMonthBillsPaid = false,
    Set<String> closedEarlyIds = const <String>{},
    bool onlyPartnerLoans = false,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final subs = <LocalSubscription>[];
    final payments = <LocalCommitmentPayment>[];

    // (id, name, amount, dueDay, category, kind, markedHow, whoPays, lastCheckedAt, lastAmount)
    final billSpecs =
        <
          (
            String,
            String,
            double,
            int,
            String,
            CommitmentKind,
            CommitmentMarkedHow,
            CommitmentWhoPays,
            DateTime?,
            double?,
          )
        >[
          (
            'u1',
            'Rent',
            85000,
            2,
            'Rent',
            CommitmentKind.bill,
            CommitmentMarkedHow.manual,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u2',
            'Car parking',
            2500,
            2,
            'Car',
            CommitmentKind.bill,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u3',
            'Lyla & Cabo’s food',
            6800,
            4,
            'Lyla & Cabo',
            CommitmentKind.bill,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u4',
            'Home Wi-Fi',
            1178,
            5,
            'Internet',
            CommitmentKind.bill,
            CommitmentMarkedHow.manual,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u5',
            'Dog walker',
            4000,
            6,
            'Lyla & Cabo',
            CommitmentKind.bill,
            CommitmentMarkedHow.manual,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u6',
            'Milk',
            2700,
            6,
            'Home',
            CommitmentKind.bill,
            CommitmentMarkedHow.manual,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u7',
            'Newspaper',
            450,
            6,
            'Home',
            CommitmentKind.bill,
            CommitmentMarkedHow.manual,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u8',
            'House help',
            9000,
            7,
            'Home',
            CommitmentKind.bill,
            CommitmentMarkedHow.manual,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u9',
            'Cook',
            7500,
            7,
            'Home',
            CommitmentKind.bill,
            CommitmentMarkedHow.manual,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u10',
            'Mobile plans',
            1198,
            9,
            'Phone',
            CommitmentKind.bill,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u11',
            'Cult gym',
            2999,
            9,
            'Fitness',
            CommitmentKind.subscription,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.you,
            DateTime.utc(2026, 7, 15),
            null,
          ),
          (
            'u12',
            'Water cans',
            600,
            10,
            'Home',
            CommitmentKind.bill,
            CommitmentMarkedHow.manual,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u13',
            'Netflix',
            649,
            11,
            'Streaming',
            CommitmentKind.subscription,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.both,
            DateTime.utc(2026, 9, 15),
            499.0,
          ),
          (
            'u14',
            'Car wash',
            900,
            12,
            'Car',
            CommitmentKind.bill,
            CommitmentMarkedHow.manual,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u15',
            'iCloud',
            219,
            13,
            'Cloud',
            CommitmentKind.subscription,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.you,
            DateTime.utc(2026, 9, 20),
            null,
          ),
          (
            'u16',
            'Electricity',
            5736,
            14,
            'Home',
            CommitmentKind.bill,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u17',
            'Piped gas',
            900,
            14,
            'Home',
            CommitmentKind.bill,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u18',
            'Spotify',
            179,
            16,
            'Music',
            CommitmentKind.subscription,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.ancy,
            DateTime.utc(2026, 9, 25),
            null,
          ),
          (
            'u19',
            'YouTube Premium',
            299,
            19,
            'Streaming',
            CommitmentKind.subscription,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.both,
            DateTime.utc(2026, 10, 1),
            null,
          ),
          (
            'u20',
            'Laundry',
            1500,
            20,
            'Home',
            CommitmentKind.bill,
            CommitmentMarkedHow.manual,
            CommitmentWhoPays.you,
            null,
            null,
          ),
          (
            'u21',
            'Pet daycare',
            8000,
            20,
            'Lyla & Cabo',
            CommitmentKind.bill,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.both,
            null,
            null,
          ),
          (
            'u22',
            'Car insurance',
            3600,
            22,
            'Insurance',
            CommitmentKind.bill,
            CommitmentMarkedHow.auto,
            CommitmentWhoPays.both,
            null,
            null,
          ),
        ];

    if (includeBills) {
      for (final (
            id,
            name,
            amt,
            dueDay,
            cat,
            kind,
            how,
            who,
            checkedAt,
            lastAmt,
          )
          in billSpecs) {
        // Paid in Oct 2026 (`2026-10`), plus Paid in Nov if `today.month == 11 && dueDay <= today.day`.
        final paidInOct =
            today.isAfter(DateTime(2026, 10, 31)) ||
            markAllCurrentMonthBillsPaid ||
            dueDay <= today.day;

        final nextBilling = paidInOct
            ? DateTime(2026, 11, dueDay)
            : DateTime(2026, 10, dueDay);

        subs.add(
          LocalSubscription(
            id: id,
            homeId: V3CommitmentFixture.homeId,
            name: name,
            amount: amt,
            currency: 'INR',
            billingCycle: 'monthly',
            nextBillingDate: nextBilling,
            category: cat,
            isActive: true,
            isPrivate: false,
            createdBy: V3CommitmentFixture.viewerUserId,
            createdAt: DateTime.utc(2026, 1, 1),
            paidBy: who == CommitmentWhoPays.ancy
                ? V3CommitmentFixture.partnerUserId
                : (who == CommitmentWhoPays.both
                      ? 'split'
                      : V3CommitmentFixture.viewerUserId),
            kind: kind.wireValue,
            dueDay: dueDay,
            markedHow: how.wireValue,
            whoPays: who.wireValue,
            remindDaysBefore: 2,
            lastCheckedAt: checkedAt,
            lastAmount: lastAmt,
          ),
        );

        // Historical Sep 2026 + Oct 2026 exact/auto payment rows:
        final sepDueOn = resolveCommitmentDueDateKey(
          month: '2026-09',
          dueDay: dueDay,
        );
        payments.add(
          LocalCommitmentPayment(
            id: 'pay_${id}_$sepDueOn',
            subscriptionId: id,
            dueOn: sepDueOn,
            state: CommitmentPaymentState.paid.wireValue,
            paidOn: sepDueOn,
            amount: id == 'u13' ? 499.0 : amt,
            source: how == CommitmentMarkedHow.auto
                ? CommitmentPaymentSource.auto.wireValue
                : CommitmentPaymentSource.exact.wireValue,
            markedBy: V3CommitmentFixture.viewerUserId,
            markedAt: DateTime.utc(2026, 9, dueDay, 10, 0),
          ),
        );

        if (paidInOct) {
          final octDueOn = resolveCommitmentDueDateKey(
            month: '2026-10',
            dueDay: dueDay,
          );
          payments.add(
            LocalCommitmentPayment(
              id: 'pay_${id}_$octDueOn',
              subscriptionId: id,
              dueOn: octDueOn,
              state: CommitmentPaymentState.paid.wireValue,
              paidOn: octDueOn,
              amount: amt,
              source: how == CommitmentMarkedHow.auto
                  ? CommitmentPaymentSource.auto.wireValue
                  : CommitmentPaymentSource.exact.wireValue,
              markedBy: V3CommitmentFixture.viewerUserId,
              markedAt: DateTime.utc(2026, 10, dueDay, 10, 0),
            ),
          );
        }
      }

      if (includeYearlySetAsideBills) {
        // Frame `486:16794`: Health insurance ₹18,000 (Mar), Diwali gifts ₹24,000 (Oct), Car service ₹9,000 (Feb).
        subs.addAll(<LocalSubscription>[
          LocalSubscription(
            id: 'y1',
            homeId: V3CommitmentFixture.homeId,
            name: 'Health insurance',
            amount: 18000,
            currency: 'INR',
            billingCycle: 'annual',
            nextBillingDate: DateTime(2027, 3, 15),
            category: 'Insurance',
            isActive: true,
            isPrivate: false,
            createdBy: V3CommitmentFixture.viewerUserId,
            createdAt: DateTime.utc(2026, 1, 1),
            paidBy: 'split',
            kind: CommitmentKind.bill.wireValue,
            dueDay: 15,
            markedHow: CommitmentMarkedHow.manual.wireValue,
            whoPays: CommitmentWhoPays.both.wireValue,
            remindDaysBefore: 7,
          ),
          LocalSubscription(
            id: 'y2',
            homeId: V3CommitmentFixture.homeId,
            name: 'Diwali gifts',
            amount: 24000,
            currency: 'INR',
            billingCycle: 'annual',
            nextBillingDate: yearlyDiwaliDueThisMonth
                ? DateTime(2026, 10, 25)
                : DateTime(2027, 10, 10),
            category: 'Gifts',
            isActive: true,
            isPrivate: false,
            createdBy: V3CommitmentFixture.viewerUserId,
            createdAt: yearlyDiwaliDueThisMonth
                ? DateTime.utc(2025, 11, 1)
                : DateTime.utc(2026, 10, 15),
            paidBy: 'split',
            kind: CommitmentKind.bill.wireValue,
            dueDay: yearlyDiwaliDueThisMonth ? 25 : 10,
            markedHow: CommitmentMarkedHow.manual.wireValue,
            whoPays: CommitmentWhoPays.both.wireValue,
            remindDaysBefore: 7,
          ),
          LocalSubscription(
            id: 'y3',
            homeId: V3CommitmentFixture.homeId,
            name: 'Car service',
            amount: 9000,
            currency: 'INR',
            billingCycle: 'annual',
            nextBillingDate: DateTime(2027, 2, 15),
            category: 'Car',
            isActive: true,
            isPrivate: false,
            createdBy: V3CommitmentFixture.viewerUserId,
            createdAt: DateTime.utc(2026, 1, 1),
            paidBy: 'split',
            kind: CommitmentKind.bill.wireValue,
            dueDay: 15,
            markedHow: CommitmentMarkedHow.manual.wireValue,
            whoPays: CommitmentWhoPays.both.wireValue,
            remindDaysBefore: 7,
          ),
        ]);
      }
    }

    if (includeLoans) {
      // Exact 19 loans from `money.js:5-23` & `486:16944`:
      // (id, name, amount, lender, loanType, leftOnOct21, total, dueDay, whoPays, markedHow)
      const loanSpecs =
          <
            (
              String,
              String,
              double,
              String,
              CommitmentLoanType,
              int,
              int,
              int,
              CommitmentWhoPays,
              CommitmentMarkedHow,
            )
          >[
            (
              'e1',
              'Wedding loan',
              25201,
              'Cred',
              CommitmentLoanType.bank,
              34,
              48,
              25,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.manual,
            ),
            (
              'e2',
              'Moneyview',
              13141,
              'Moneyview app',
              CommitmentLoanType.bank,
              5,
              18,
              3,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.auto,
            ),
            (
              'e3',
              'Personal loan',
              12350,
              'HDFC',
              CommitmentLoanType.bank,
              14,
              36,
              1,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.auto,
            ),
            (
              'e4',
              'Gold loan',
              12019,
              'HDFC',
              CommitmentLoanType.bank,
              15,
              24,
              7,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.auto,
            ),
            (
              'e5',
              'Renovation loan',
              12000,
              'Bajaj Finance',
              CommitmentLoanType.bank,
              22,
              36,
              2,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.auto,
            ),
            (
              'e6',
              'Bike loan',
              6870,
              'Hero FinCorp',
              CommitmentLoanType.bank,
              11,
              24,
              10,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.auto,
            ),
            (
              'e7',
              'iPhone EMI',
              5000,
              'Amex card',
              CommitmentLoanType.cardEmi,
              15,
              24,
              18,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.manual,
            ),
            (
              'e8',
              'Fridge EMI',
              4999,
              'HDFC card',
              CommitmentLoanType.cardEmi,
              6,
              12,
              12,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.manual,
            ),
            (
              'e9',
              'Sofa EMI',
              4000,
              'Pepperfry',
              CommitmentLoanType.merchantEmi,
              22,
              24,
              20,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.manual,
            ),
            (
              'e10',
              'AC instalment',
              3974,
              'Bajaj Finserv',
              CommitmentLoanType.merchantEmi,
              3,
              12,
              22,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.manual,
            ),
            (
              'e11',
              'TV EMI',
              3749,
              'HDFC card',
              CommitmentLoanType.cardEmi,
              6,
              12,
              12,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.manual,
            ),
            (
              'e12',
              'Camera EMI',
              3000,
              'SBI card',
              CommitmentLoanType.cardEmi,
              11,
              12,
              15,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.manual,
            ),
            (
              'e13',
              'Watch EMI',
              3000,
              'Amex card',
              CommitmentLoanType.cardEmi,
              15,
              18,
              18,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.manual,
            ),
            (
              'e14',
              'Mattress EMI',
              2250,
              'Amazon Pay Later',
              CommitmentLoanType.merchantEmi,
              6,
              9,
              15,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.manual,
            ),
            (
              'e15',
              'Merchant loan',
              1300,
              'Paytm',
              CommitmentLoanType.merchantEmi,
              4,
              24,
              22,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.manual,
            ),
            (
              'e16',
              'Earbuds EMI',
              1247,
              'SBI card',
              CommitmentLoanType.cardEmi,
              6,
              9,
              15,
              CommitmentWhoPays.you,
              CommitmentMarkedHow.manual,
            ),
            (
              'e17',
              'Education loan',
              16511,
              'SBI',
              CommitmentLoanType.bank,
              20,
              60,
              7,
              CommitmentWhoPays.ancy,
              CommitmentMarkedHow.auto,
            ),
            (
              'e18',
              'Laptop EMI',
              6200,
              'ICICI card',
              CommitmentLoanType.cardEmi,
              5,
              12,
              8,
              CommitmentWhoPays.ancy,
              CommitmentMarkedHow.manual,
            ),
            (
              'e19',
              'Phone EMI',
              2499,
              'HDFC card',
              CommitmentLoanType.cardEmi,
              8,
              12,
              5,
              CommitmentWhoPays.ancy,
              CommitmentMarkedHow.manual,
            ),
          ];

      for (final (
            id,
            name,
            amt,
            lender,
            loanType,
            leftOnOct21,
            total,
            dueDay,
            who,
            how,
          )
          in loanSpecs) {
        if (onlyPartnerLoans && who != CommitmentWhoPays.ancy) {
          continue;
        }

        // On `21 Oct 2026`, loans with `dueDay <= 21` had already paid their
        // Oct 2026 EMI (`firstUnpaidMonthOnOct21 = '2026-11'`), whereas loans
        // with `dueDay > 21` (`22` and `25`) had their next unpaid EMI in `'2026-10'`.
        final paidOnOct21 = total - leftOnOct21;
        final oct21NextMonth = dueDay <= 21 ? '2026-11' : '2026-10';
        final firstEmiMonth = addCommitmentMonths(oct21NextMonth, -paidOnOct21);
        final endMonth = addCommitmentMonths(firstEmiMonth, total - 1);

        // Determine how many installments are paid as of `today`:
        var paidCount = paidOnOct21;
        DateTime nextBillingDate = resolveCommitmentDueDate(
          month: oct21NextMonth,
          dueDay: dueDay,
        );

        final isClosedEarly = closedEarlyIds.contains(id);
        if (!isClosedEarly) {
          // Advance past `21 Oct` when `today` is later (e.g. `26 Oct`, `30 Oct`, `1 Nov`),
          // EXCEPT `Wedding loan` (`e1`) on `missedPayment` (`26 Oct`), which slipped!
          while (!nextBillingDate.isAfter(today)) {
            if (id == 'e1' && missedWeddingEmi) {
              break;
            }
            if (paidCount < total) {
              paidCount += 1;
              nextBillingDate = CommitmentsController.advanceNextBillingDate(
                currentNextBillingDate: nextBillingDate,
                billingCycle: 'monthly',
                dueDay: dueDay,
              );
            } else {
              break;
            }
          }
        }

        final isFinished = paidCount >= total;

        subs.add(
          LocalSubscription(
            id: id,
            homeId: V3CommitmentFixture.homeId,
            name: name,
            amount: amt,
            currency: 'INR',
            billingCycle: 'monthly',
            nextBillingDate: nextBillingDate,
            category: id == 'e1' ? 'Wedding' : 'Loan',
            isActive: !isClosedEarly && !isFinished,
            isPrivate: false,
            createdBy: who == CommitmentWhoPays.ancy
                ? V3CommitmentFixture.partnerUserId
                : V3CommitmentFixture.viewerUserId,
            createdAt: resolveCommitmentDueDate(
              month: firstEmiMonth,
              dueDay: 1,
            ).toUtc(),
            endDate: resolveCommitmentDueDate(month: endMonth, dueDay: dueDay),
            paidBy: who == CommitmentWhoPays.ancy
                ? V3CommitmentFixture.partnerUserId
                : V3CommitmentFixture.viewerUserId,
            financedThrough: lender,
            totalInstallments: total,
            paidInstallments: paidCount,
            kind: CommitmentKind.loan.wireValue,
            loanType: loanType.wireValue,
            lender: lender,
            dueDay: dueDay,
            markedHow: how.wireValue,
            whoPays: who.wireValue,
            remindDaysBefore: 2,
            firstEmiMonth: firstEmiMonth,
            boughtFor: id == 'e7' ? 120000.0 : null,
            interestKind: id == 'e7'
                ? CommitmentInterestKind.noCost.wireValue
                : null,
            closedAt: isClosedEarly
                ? DateTime.utc(2026, 10, 21, 10, 0)
                : (isFinished ? today.toUtc() : null),
            closedHow: isClosedEarly
                ? CommitmentClosedHow.early.wireValue
                : (isFinished ? CommitmentClosedHow.paidOff.wireValue : null),
          ),
        );

        final inferredSpecs = buildInferredLoanPayments(
          subscriptionId: id,
          paidCount: paidCount,
          dueDay: dueDay,
          amount: amt,
          markedAtUtc: DateTime.utc(2026, 10, 21, 10, 0),
          markedBy: who == CommitmentWhoPays.ancy
              ? V3CommitmentFixture.partnerUserId
              : V3CommitmentFixture.viewerUserId,
          firstEmiMonthKey: firstEmiMonth,
        );
        for (final spec in inferredSpecs) {
          payments.add(
            LocalCommitmentPayment(
              id: spec.id,
              subscriptionId: spec.subscriptionId,
              dueOn: spec.dueOn,
              state: spec.state,
              paidOn: spec.paidOn,
              amount: spec.amount,
              source: spec.source,
              markedBy: spec.markedBy,
              markedAt: spec.markedAtUtc,
            ),
          );
        }
      }
    }

    if (includeSavingsCommitments) {
      // Phase 6 savings commitments (`kind == null`) — must NEVER count as bills or loans.
      const savingsSpecs = <(String, String, double, int, String)>[
        ('sav_1', 'Emergency SIP', 15000, 25, 'SIP'),
        ('sav_2', 'Nifty 50 Mutual Fund', 10000, 25, 'Mutual_Funds'),
        ('sav_3', 'Gold SIP', 4000, 25, 'Savings'),
      ];
      for (final (id, name, amt, dueDay, cat) in savingsSpecs) {
        subs.add(
          LocalSubscription(
            id: id,
            homeId: V3CommitmentFixture.homeId,
            name: name,
            amount: amt,
            currency: 'INR',
            billingCycle: 'monthly',
            nextBillingDate: DateTime(2026, 10, dueDay),
            category: cat,
            isActive: true,
            isPrivate: false,
            createdBy: V3CommitmentFixture.viewerUserId,
            createdAt: DateTime.utc(2026, 4, 1),
            paidBy: 'split',
          ),
        );
      }
    }

    return (subscriptions: subs, payments: payments);
  }

  /// A big household for the hardening and frame-time tests (`V3.4l`):
  /// [loans] running loans (the 19 of Today, then copies of them, each with
  /// [historyMonths] months of paid EMIs written as payment records) and
  /// [bills] bills and subscriptions (the 22 of Today, then copies, each with
  /// twelve months of paid records). Dated Wed 21 Oct 2026.
  static V3CommitmentFixture heavyHousehold({
    int loans = 40,
    int bills = 60,
    int historyMonths = 60,
  }) {
    final base = today();
    final baseLoans = base.subscriptions
        .where((s) => s.kind == CommitmentKind.loan.wireValue)
        .toList(growable: false);
    final baseBills = base.subscriptions
        .where(
          (s) =>
              s.kind == CommitmentKind.bill.wireValue ||
              s.kind == CommitmentKind.subscription.wireValue,
        )
        .toList(growable: false);
    final others = base.subscriptions
        .where((s) => s.kind == null)
        .toList(growable: false);
    final subs = <LocalSubscription>[...others];
    final payments = <LocalCommitmentPayment>[];

    LocalCommitmentPayment paid(String subId, String dueOn, double amount) =>
        LocalCommitmentPayment(
          id: 'heavy_${subId}_$dueOn',
          subscriptionId: subId,
          dueOn: dueOn,
          state: CommitmentPaymentState.paid.wireValue,
          paidOn: dueOn,
          amount: amount,
          source: CommitmentPaymentSource.exact.wireValue,
          markedBy: V3CommitmentFixture.viewerUserId,
          markedAt: DateTime.utc(2026, 10, 1),
        );

    // Loans: month 0 is `historyMonths` before September 2026.
    final firstMonth = addCommitmentMonths('2026-10', -historyMonths);
    for (var i = 0; i < loans; i++) {
      final src = baseLoans[i % baseLoans.length];
      final id = i < baseLoans.length ? src.id : 'heavy_loan_$i';
      final name = i < baseLoans.length
          ? src.name
          : '${src.name} ${i ~/ baseLoans.length + 1}';
      final dueDay = src.dueDay ?? 5;
      final loan = src.copyWith(
        id: id,
        name: name,
        totalInstallments: Value<int?>(historyMonths + 24),
        paidInstallments: Value<int?>(historyMonths),
        firstEmiMonth: Value<String?>(firstMonth),
        nextBillingDate: DateTime(2026, 10, dueDay.clamp(1, 28)),
      );
      subs.add(loan);
      for (var m = 0; m < historyMonths; m++) {
        final month = addCommitmentMonths(firstMonth, m);
        payments.add(
          paid(
            id,
            resolveCommitmentDueDateKey(month: month, dueDay: dueDay),
            loan.amount,
          ),
        );
      }
    }

    // Bills: the paid history is the last twelve months before this October.
    for (var i = 0; i < bills; i++) {
      final src = baseBills[i % baseBills.length];
      final id = i < baseBills.length ? src.id : 'heavy_bill_$i';
      final name = i < baseBills.length
          ? src.name
          : '${src.name} ${i ~/ baseBills.length + 1}';
      subs.add(src.copyWith(id: id, name: name));
      final dueDay = src.dueDay ?? 5;
      for (var m = 1; m <= 12; m++) {
        final month = addCommitmentMonths('2026-10', -m);
        payments.add(
          paid(
            id,
            resolveCommitmentDueDateKey(month: month, dueDay: dueDay),
            src.amount,
          ),
        );
      }
      // October: everything before the 21st is paid, like Today.
      if (dueDay < 21) {
        payments.add(
          paid(
            id,
            resolveCommitmentDueDateKey(month: '2026-10', dueDay: dueDay),
            src.amount,
          ),
        );
      }
    }

    return _fromMoneyBase(
      scenario: V3CommitmentScenario.today,
      moneyBase: V3MoneyFixtures.today(),
      subscriptions: subs,
      payments: payments,
    );
  }

  /// Helper adding explicit interest rates across every running loan on [base]
  /// so tests can exercise `LoanPlanStrategy.costliestFirst` deterministically.
  static V3CommitmentFixture withAllLoanInterestRates(
    V3CommitmentFixture base,
  ) {
    final updatedSubs = <LocalSubscription>[];
    var idx = 0;
    for (final s in base.subscriptions) {
      if (s.kind == CommitmentKind.loan.wireValue) {
        idx += 1;
        final isNoCost = s.id == 'e7';
        final rate = isNoCost ? 0.0 : (9.0 + (idx % 9) * 1.5);
        updatedSubs.add(
          s.copyWith(
            interestRate: Value<double?>(rate),
            interestKind: Value<String?>(
              isNoCost
                  ? CommitmentInterestKind.noCost.wireValue
                  : CommitmentInterestKind.rate.wireValue,
            ),
          ),
        );
      } else {
        updatedSubs.add(s);
      }
    }
    return V3CommitmentFixture(
      scenario: base.scenario,
      now: base.now,
      activeMonth: base.activeMonth,
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: base.partnerProfile,
      hasPartner: base.hasPartner,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: base.expenses,
      subscriptions: updatedSubs,
      payments: base.payments,
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );
  }
}
