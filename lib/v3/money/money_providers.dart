import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/commitment_sources.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart';
import '../reports/report_data.dart';
import '../savings/saving_models.dart';
import '../savings/saving_providers.dart';
import '../spends/budget_months.dart';
import '../spends/spend_providers.dart';
import 'money_maths.dart';
import 'money_sources.dart';
import '../view/partner_words.dart';

// =============================================================================
// 1. SOURCE PROVIDERS (`V3.3b` item 1 & `V3.4b` item 1)
// =============================================================================

/// Pluggable [MoneyBillsSource] provider: always reads schema-v17 commitments +
/// [LocalCommitmentPayment] records via [V3CommitmentsBillsSource] (`V3.4b`
/// item 1, `V3.4k` item 3), the same engine as Home and the Bills page.
final v3MoneyBillsSourceProvider = Provider<MoneyBillsSource>((ref) {
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  return V3CommitmentsBillsSource(
    subscriptions: subscriptions,
    payments: payments,
    homeCreatorId: homeCreatorId,
  );
});

/// Pluggable [MoneyLoansSource] provider: always reads schema-v17 loan
/// commitments + [LocalCommitmentPayment] records via
/// [V3CommitmentsLoansSource] (`V3.4b` item 1, `V3.4k` item 3), the same engine
/// as Home and the Loans pages.
final v3MoneyLoansSourceProvider = Provider<MoneyLoansSource>((ref) {
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  return V3CommitmentsLoansSource(
    subscriptions: subscriptions,
    payments: payments,
    homeCreatorId: homeCreatorId,
  );
});

/// Pluggable [MoneySavingsSource] provider: reads schema-v19 SIP commitments,
/// goals, entries, kinds, and typed worth snapshots via [V3SavingsMoneySource]
/// (`V3.6a` item 5), returning [MoneySavingsSnapshot.noData] when the home has
/// zero savings records. Tests may still override this provider with
/// [ZeroMoneySavingsSource] or a custom [MoneySavingsSource].
final v3MoneySavingsSourceProvider = Provider<MoneySavingsSource>((ref) {
  final sips = ref.watch(v3SavingSipsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final values = ref.watch(v3FilteredSavingValuesProvider);
  return V3SavingsMoneySource(
    sips: sips,
    payments: payments,
    goals: goals,
    kindRows: kindRows,
    entries: entries,
    values: values,
  );
});

/// Pluggable list of active household savings goals (`V3.6a` item 5): reads
/// open `LocalSavingGoals` + `LocalSavingEntries` + SIP plans via
/// [v3ActiveSavingGoalReadModelsProvider]. Tests may still override this
/// provider directly.
final v3SavingsGoalsProvider = Provider<List<MoneyGoalSummary>>((ref) {
  final goals = ref.watch(v3ActiveSavingGoalReadModelsProvider);
  if (goals.isEmpty) return const <MoneyGoalSummary>[];
  return goals.map((g) => g.toMoneyGoalSummary()).toList(growable: false);
});

/// `true` when at least one household savings goal exists (`V3.3d` item 4:
/// gates `"Give it a job"` on Income, Home payday, and payday notifications).
final v3HasSavingsGoalsProvider = Provider<bool>((ref) {
  return ref.watch(v3SavingsGoalsProvider).isNotEmpty;
});

/// Monthly [MoneyBillsSnapshot] for a given `'YYYY-MM'` [month].
final v3MoneyBillsForMonthProvider =
    Provider.family<MoneyBillsSnapshot, String>((ref, month) {
  final source = ref.watch(v3MoneyBillsSourceProvider);
  final now = ref.watch(homeClockNowProvider);
  return source.billsForMonth(month: month, now: now);
});

/// Monthly [MoneyBillsSnapshot] for the current calendar month.
final v3CurrentMonthBillsProvider = Provider<MoneyBillsSnapshot>((ref) {
  final currentMonth = formatIncomeMonthKey(ref.watch(homeClockNowProvider));
  return ref.watch(v3MoneyBillsForMonthProvider(currentMonth));
});

/// Monthly [MoneyBillsSnapshot] for the currently selected month on Money / Spends.
final v3ActiveMonthBillsProvider = Provider<MoneyBillsSnapshot>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  return ref.watch(v3MoneyBillsForMonthProvider(month));
});

/// Monthly [MoneyLoansSnapshot] for a given `'YYYY-MM'` [month].
final v3MoneyLoansForMonthProvider =
    Provider.family<MoneyLoansSnapshot, String>((ref, month) {
  final source = ref.watch(v3MoneyLoansSourceProvider);
  final now = ref.watch(homeClockNowProvider);
  return source.loansForMonth(month: month, now: now);
});

/// Monthly [MoneyLoansSnapshot] for the current calendar month.
final v3CurrentMonthLoansProvider = Provider<MoneyLoansSnapshot>((ref) {
  final currentMonth = formatIncomeMonthKey(ref.watch(homeClockNowProvider));
  return ref.watch(v3MoneyLoansForMonthProvider(currentMonth));
});

/// Monthly [MoneyLoansSnapshot] for the currently selected month on Money / Spends.
final v3ActiveMonthLoansProvider = Provider<MoneyLoansSnapshot>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  return ref.watch(v3MoneyLoansForMonthProvider(month));
});

/// Monthly [MoneySavingsSnapshot] for a given `'YYYY-MM'` [month].
final v3MoneySavingsForMonthProvider =
    Provider.family<MoneySavingsSnapshot, String>((ref, month) {
  final source = ref.watch(v3MoneySavingsSourceProvider);
  final now = ref.watch(homeClockNowProvider);
  return source.savingsForMonth(month: month, now: now);
});

/// Monthly [MoneySavingsSnapshot] for the current calendar month.
final v3CurrentMonthSavingsProvider = Provider<MoneySavingsSnapshot>((ref) {
  final currentMonth = formatIncomeMonthKey(ref.watch(homeClockNowProvider));
  return ref.watch(v3MoneySavingsForMonthProvider(currentMonth));
});

/// Monthly [MoneySavingsSnapshot] for the currently selected month on Money / Spends.
final v3ActiveMonthSavingsProvider = Provider<MoneySavingsSnapshot>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  return ref.watch(v3MoneySavingsForMonthProvider(month));
});

// =============================================================================
// 2 & 3. INCOME FIGURES, WHO EARNS WHAT & PAYDAY PROVIDERS (`V3.3b` items 2 & 3)
// =============================================================================

/// Active-home `LocalIncomes` excluding any income currently held in the
/// `3.2 s` deferred undo window (`PendingDeleteKind.income`).
final v3FilteredIncomesProvider = Provider<List<LocalIncome>>((ref) {
  final incomes =
      ref.watch(activeHomeIncomesProvider).value ?? const <LocalIncome>[];
  final pendingIds = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.income),
  );
  if (pendingIds.isEmpty || incomes.isEmpty) {
    return incomes;
  }
  return incomes
      .where((i) => !pendingIds.contains(i.id))
      .toList(growable: false);
});

/// Computed [MonthIncomeFigures] for a given `'YYYY-MM'` [month].
final v3IncomeFiguresForMonthProvider =
    Provider.family<MonthIncomeFigures, String>((ref, month) {
  final incomes = ref.watch(v3FilteredIncomesProvider);
  final amounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final receipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final now = ref.watch(homeClockNowProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final hasPartner = ref.watch(activeHomeHasPartnerProvider);
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : kYourPartner;

  return computeMonthIncomeFigures(
    month: month,
    today: now,
    incomes: incomes,
    amounts: amounts,
    receipts: receipts,
    currentUserId: header.currentUserId,
    partnerUserId: header.partnerUserId,
    viewerLabel: 'You',
    partnerLabel: partnerLabel,
    viewerProfileName: header.viewer.name,
    partnerProfileName: header.partner?.name,
    hasPartner: hasPartner,
  );
});

/// Computed [MonthIncomeFigures] for the current calendar month.
final v3CurrentMonthIncomeFiguresProvider = Provider<MonthIncomeFigures>((ref) {
  final currentMonth = formatIncomeMonthKey(ref.watch(homeClockNowProvider));
  return ref.watch(v3IncomeFiguresForMonthProvider(currentMonth));
});

/// Computed [MonthIncomeFigures] for the currently selected month on Money / Spends.
final v3ActiveMonthIncomeFiguresProvider = Provider<MonthIncomeFigures>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  return ref.watch(v3IncomeFiguresForMonthProvider(month));
});

/// Per-person [WhoEarnsWhat] breakdown for a given `'YYYY-MM'` [month].
final v3WhoEarnsWhatForMonthProvider =
    Provider.family<WhoEarnsWhat, String>((ref, month) {
  return ref.watch(
    v3IncomeFiguresForMonthProvider(month).select((f) => f.whoEarnsWhat),
  );
});

/// Per-person [WhoEarnsWhat] breakdown for the current calendar month.
final v3CurrentMonthWhoEarnsWhatProvider = Provider<WhoEarnsWhat>((ref) {
  return ref.watch(
    v3CurrentMonthIncomeFiguresProvider.select((f) => f.whoEarnsWhat),
  );
});

/// Computed [PaydaySummary] (`"Payday in 11 days"`, `"Your pay in ..."`,
/// `"<Name>’s pay in ..."`, `"Expected in ..."`, `"Next money · Add a date"`).
final v3PaydayProvider = Provider<PaydaySummary>((ref) {
  final incomes = ref.watch(v3FilteredIncomesProvider);
  final amounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final receipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final now = ref.watch(homeClockNowProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final hasPartner = ref.watch(activeHomeHasPartnerProvider);
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : kYourPartner;

  return computePayday(
    today: now,
    incomes: incomes,
    amounts: amounts,
    receipts: receipts,
    currentUserId: header.currentUserId,
    partnerUserId: header.partnerUserId,
    partnerLabel: partnerLabel,
    viewerProfileName: header.viewer.name,
    partnerProfileName: header.partner?.name,
    hasPartner: hasPartner,
  );
});

// =============================================================================
// 4. MONEY OVERVIEW SPLIT PROVIDERS (`V3.3b` item 4)
// =============================================================================

/// Computed [MoneyOverviewSplit] (`Left`, `Saved`, `Others`, `Loans`, `Bills` +
/// `Expenses` & largest-remainder shares) for a given `'YYYY-MM'` [month].
final v3MoneyOverviewSplitForMonthProvider =
    Provider.family<MoneyOverviewSplit, String>((ref, month) {
  final incomeFigures = ref.watch(v3IncomeFiguresForMonthProvider(month));
  final savings = ref.watch(v3MoneySavingsForMonthProvider(month));
  final spends = ref.watch(v3MonthSpendTotalsProvider(month));
  final loans = ref.watch(v3MoneyLoansForMonthProvider(month));
  final bills = ref.watch(v3MoneyBillsForMonthProvider(month));

  return computeMoneyOverviewSplit(
    incomeLanded: incomeFigures.incomeThisMonth,
    saved: savings.savedThisMonth,
    others: spends.spent,
    loans: loans.emisPerMonth,
    bills: bills.total,
    hasSavedData: savings.hasData,
  );
});

/// Computed [MoneyOverviewSplit] for the current calendar month.
final v3CurrentMonthOverviewSplitProvider = Provider<MoneyOverviewSplit>((ref) {
  final currentMonth = formatIncomeMonthKey(ref.watch(homeClockNowProvider));
  return ref.watch(v3MoneyOverviewSplitForMonthProvider(currentMonth));
});

/// Computed [MoneyOverviewSplit] for the currently selected month on Money.
final v3ActiveMonthOverviewSplitProvider = Provider<MoneyOverviewSplit>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  return ref.watch(v3MoneyOverviewSplitForMonthProvider(month));
});

// =============================================================================
// 5. PAY PLAN PROVIDERS (`V3.3b` item 5)
// =============================================================================

/// Computed [PayPlan] (`Bills`, `Loans`, `Spend budget`, `Savings`, `No job yet`
/// / `overshoot`) for a given `'YYYY-MM'` [month], including active
/// [LocalPayAllocation] rows (`V3.3b` item 5 & `V3.3f` item 1).
final v3PayPlanForMonthProvider = Provider.family<PayPlan, String>((ref, month) {
  final incomeFigures = ref.watch(v3IncomeFiguresForMonthProvider(month));
  final bills = ref.watch(v3MoneyBillsForMonthProvider(month));
  final loans = ref.watch(v3MoneyLoansForMonthProvider(month));
  final monthBudget = ref.watch(v3BudgetForMonthProvider(month));
  final savings = ref.watch(v3MoneySavingsForMonthProvider(month));
  final extraAllocated = ref.watch(v3ExtraAllocatedForMonthProvider(month));

  return computePayPlan(
    regularPay: incomeFigures.regularPay,
    bills: bills.total,
    loans: loans.emisPerMonth,
    spendBudget: monthBudget.effectiveTotal,
    savings: savings.savedThisMonth,
    extraAllocatedPerMonth: extraAllocated,
    hasSavingsData: savings.hasData || moneyAmountInPaise(extraAllocated) > 0,
  );
});

/// Computed [PayPlan] for the current calendar month (`Income` & `Give it a job`
/// use the current month's spend budget from `V3.2a` per `V3.3b` item 5).
final v3CurrentMonthPayPlanProvider = Provider<PayPlan>((ref) {
  final currentMonth = formatIncomeMonthKey(ref.watch(homeClockNowProvider));
  return ref.watch(v3PayPlanForMonthProvider(currentMonth));
});

/// Computed [PayPlan] for the currently selected month.
final v3ActiveMonthPayPlanProvider = Provider<PayPlan>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  return ref.watch(v3PayPlanForMonthProvider(month));
});

// =============================================================================
// 6. ADD KEYPAD MONEY LEFT PROVIDERS (`V3.3b` item 6 — unused until `V3.3h`)
// =============================================================================

/// Current-month Money left (`incomeLanded − bills − emis − savings − spendsSoFar`)
/// for the Add spend keypad (`V3.3b` item 6; remains unused until `V3.3h`).
final v3KeypadMoneyLeftProvider = Provider<double>((ref) {
  final currentMonth = formatIncomeMonthKey(ref.watch(homeClockNowProvider));
  final incomeFigures = ref.watch(v3IncomeFiguresForMonthProvider(currentMonth));
  final bills = ref.watch(v3MoneyBillsForMonthProvider(currentMonth));
  final loans = ref.watch(v3MoneyLoansForMonthProvider(currentMonth));
  final savings = ref.watch(v3MoneySavingsForMonthProvider(currentMonth));
  final spends = ref.watch(v3MonthSpendTotalsProvider(currentMonth));

  return computeMoneyLeft(
    incomeLanded: incomeFigures.incomeThisMonth,
    bills: bills.total,
    emis: loans.emisPerMonth,
    savings: savings.savedThisMonth,
    spendsSoFar: spends.spent,
  );
});

/// Computes the `"before → after"` [KeypadMoneyLeftPair] for a [pendingAmount]
/// typed on the Add spend keypad (`V3.3b` item 6; remains unused until `V3.3h`).
final v3KeypadMoneyLeftPairProvider =
    Provider.family<KeypadMoneyLeftPair, double>((ref, pendingAmount) {
  final currentMonth = formatIncomeMonthKey(ref.watch(homeClockNowProvider));
  final incomeFigures = ref.watch(v3IncomeFiguresForMonthProvider(currentMonth));
  final bills = ref.watch(v3MoneyBillsForMonthProvider(currentMonth));
  final loans = ref.watch(v3MoneyLoansForMonthProvider(currentMonth));
  final savings = ref.watch(v3MoneySavingsForMonthProvider(currentMonth));
  final spends = ref.watch(v3MonthSpendTotalsProvider(currentMonth));

  return computePendingMoneyLeftPair(
    incomeLanded: incomeFigures.incomeThisMonth,
    bills: bills.total,
    emis: loans.emisPerMonth,
    savings: savings.savedThisMonth,
    spendsSoFar: spends.spent,
    pendingAmount: pendingAmount,
  );
});
