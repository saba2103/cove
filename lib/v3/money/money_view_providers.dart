import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/commitment_sources.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart';
import '../reports/report_data.dart' show v3ExtraAllocatedForMonthProvider;
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart' show computeWhoSpent;
import '../spends/spend_providers.dart';
import '../savings/saving_providers.dart';
import '../savings/saving_models.dart' show V3SavingsMoneySource;
import '../savings/saving_view.dart';
import '../view/v3_view_scope.dart';
import 'money_maths.dart';
import 'money_providers.dart';
import 'money_sources.dart';
import '../view/partner_words.dart';

// Money, Income and Bills in the tab's view (`V3.15d`, change log 16 and 36).
// In Together every provider here returns the household one unchanged; in a
// person's view it counts that person's bills, loans, income and spends plus
// their part of the joint ones ([V3ViewScope]). Home, sheets, reports and
// Give it a job keep reading the household providers.

/// Bills for [month] in the view.
final v3ViewBillsForMonthProvider =
    Provider.family<MoneyBillsSnapshot, String>((ref, month) {
  final scope = ref.watch(v3ViewScopeProvider);
  if (scope.isTogether) return ref.watch(v3MoneyBillsForMonthProvider(month));
  return V3CommitmentsBillsSource(
    subscriptions: ref.watch(v3FilteredSubscriptionsProvider),
    payments: ref.watch(v3FilteredCommitmentPaymentsProvider),
    homeCreatorId: ref.watch(v3SafeActiveHomeCreatorIdProvider),
    share: scope.commitment,
  ).billsForMonth(month: month, now: ref.watch(homeClockNowProvider));
});

/// Loans for [month] in the view (loan-free is that person's date).
final v3ViewLoansForMonthProvider =
    Provider.family<MoneyLoansSnapshot, String>((ref, month) {
  final scope = ref.watch(v3ViewScopeProvider);
  if (scope.isTogether) return ref.watch(v3MoneyLoansForMonthProvider(month));
  return V3CommitmentsLoansSource(
    subscriptions: ref.watch(v3FilteredSubscriptionsProvider),
    payments: ref.watch(v3FilteredCommitmentPaymentsProvider),
    homeCreatorId: ref.watch(v3SafeActiveHomeCreatorIdProvider),
    share: scope.commitment,
  ).loansForMonth(month: month, now: ref.watch(homeClockNowProvider));
});

/// Savings for [month] in the view: that person's put-ins and SIPs and their
/// half of the joint ones, as Savings counts them (`V3.15e`).
final v3ViewSavingsForMonthProvider =
    Provider.family<MoneySavingsSnapshot, String>((ref, month) {
  final scope = ref.watch(v3ViewScopeProvider);
  final all = ref.watch(v3MoneySavingsForMonthProvider(month));
  if (scope.isTogether || !all.hasData) return all;
  final rows = ref.watch(v3ViewSavingRowsProvider);
  return V3SavingsMoneySource(
    sips: rows.sips,
    payments: ref.watch(v3FilteredCommitmentPaymentsProvider),
    goals: rows.goals,
    kindRows: ref.watch(v3FilteredSavingKindRowsProvider),
    entries: rows.entries,
    values: rows.values,
  ).savingsForMonth(month: month, now: ref.watch(homeClockNowProvider));
});

/// The incomes the view shows: that person's only.
final v3ViewIncomesProvider = Provider<List<LocalIncome>>((ref) {
  final scope = ref.watch(v3ViewScopeProvider);
  final incomes = ref.watch(v3FilteredIncomesProvider);
  if (scope.isTogether) return incomes;
  final header = ref.watch(v3HomeHeaderProvider);
  return incomes
      .where(
        (i) => scope.showsPerson(
          byViewer: isIncomeEarnedByViewer(
            i,
            currentUserId: header.currentUserId,
            partnerUserId: header.partnerUserId,
            viewerProfileName: header.viewer.name,
            partnerProfileName: header.partner?.name,
          ),
        ),
      )
      .toList(growable: false);
});

/// Income figures for [month] in the view.
final v3ViewIncomeFiguresForMonthProvider =
    Provider.family<MonthIncomeFigures, String>((ref, month) {
  final scope = ref.watch(v3ViewScopeProvider);
  if (scope.isTogether) {
    return ref.watch(v3IncomeFiguresForMonthProvider(month));
  }
  final header = ref.watch(v3HomeHeaderProvider);
  return computeMonthIncomeFigures(
    month: month,
    today: ref.watch(homeClockNowProvider),
    incomes: ref.watch(v3ViewIncomesProvider),
    amounts: ref.watch(activeHomeIncomeAmountsProvider).value ??
        const <LocalIncomeAmount>[],
    receipts: ref.watch(activeHomeIncomeReceiptsProvider).value ??
        const <LocalIncomeReceipt>[],
    currentUserId: header.currentUserId,
    partnerUserId: header.partnerUserId,
    viewerLabel: 'You',
    partnerLabel: scope.partnerName,
    viewerProfileName: header.viewer.name,
    partnerProfileName: header.partner?.name,
    hasPartner: ref.watch(activeHomeHasPartnerProvider),
  );
});

/// Payday in the view: that person's next pay.
final v3ViewPaydayProvider = Provider<PaydaySummary>((ref) {
  final scope = ref.watch(v3ViewScopeProvider);
  if (scope.isTogether) return ref.watch(v3PaydayProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  return computePayday(
    today: ref.watch(homeClockNowProvider),
    incomes: ref.watch(v3ViewIncomesProvider),
    amounts: ref.watch(activeHomeIncomeAmountsProvider).value ??
        const <LocalIncomeAmount>[],
    receipts: ref.watch(activeHomeIncomeReceiptsProvider).value ??
        const <LocalIncomeReceipt>[],
    currentUserId: header.currentUserId,
    partnerUserId: header.partnerUserId,
    partnerLabel: scope.partnerName,
    viewerProfileName: header.viewer.name,
    partnerProfileName: header.partner?.name,
    hasPartner: ref.watch(activeHomeHasPartnerProvider),
  );
});

/// A person's spends against the shared budget (Money's spends block).
@immutable
class V3ViewSpent {
  /// What this person spent.
  final double mine;

  /// What both spent.
  final double all;

  /// The shared budget, or null when none is set.
  final double? budget;

  const V3ViewSpent({required this.mine, required this.all, this.budget});

  /// [mine] as a whole percent of [all].
  int get percent => all <= 0 ? 0 : (mine / all * 100).round();
}

/// [V3ViewSpent] for [month]; null in Together.
final v3ViewSpentForMonthProvider =
    Provider.family<V3ViewSpent?, String>((ref, month) {
  final scope = ref.watch(v3ViewScopeProvider);
  if (scope.isTogether) return null;
  final who = ref.watch(v3WhoSpentForMonthProvider(month));
  final budget = ref.watch(v3BudgetForMonthProvider(month));
  // The owner's own view counts their unshared spends too (`V3.20g`).
  final mine = scope.isViewer
      ? ref.watch(v3OwnSpentWithUnsharedForMonthProvider(month))
      : who.partner.amount;
  return V3ViewSpent(
    mine: mine,
    all: paiseToRupees(
      moneyAmountInPaise(scope.isViewer ? mine : who.viewer.amount) +
          moneyAmountInPaise(who.partner.amount),
    ),
    budget: budget.effectiveTotal,
  );
});

/// What the phone owner spent in [month], their unshared spends too
/// (`V3.20g`); the same as Who spent's own figure when nothing is unshared.
final v3OwnSpentWithUnsharedForMonthProvider =
    Provider.family<double, String>((ref, month) {
  final header = ref.watch(v3HomeHeaderProvider);
  return computeWhoSpent(
    monthSpends: ref.watch(v3MonthSpendsWithUnsharedProvider(month)),
    currentUserId: header.currentUserId,
    viewerLabel: 'You',
    partnerLabel: header.partner?.name ?? kYourPartner,
    viewerProfileName: header.viewer.name,
  ).viewer.amount;
});

/// Money's Left / Saved / Others / Loans / Bills split for [month] in the
/// view.
final v3ViewOverviewSplitForMonthProvider =
    Provider.family<MoneyOverviewSplit, String>((ref, month) {
  final scope = ref.watch(v3ViewScopeProvider);
  if (scope.isTogether) {
    return ref.watch(v3MoneyOverviewSplitForMonthProvider(month));
  }
  final savings = ref.watch(v3ViewSavingsForMonthProvider(month));
  return computeMoneyOverviewSplit(
    incomeLanded:
        ref.watch(v3ViewIncomeFiguresForMonthProvider(month)).incomeThisMonth,
    saved: savings.savedThisMonth,
    others: ref.watch(v3ViewSpentForMonthProvider(month))?.mine ?? 0,
    loans: ref.watch(v3ViewLoansForMonthProvider(month)).emisPerMonth,
    bills: ref.watch(v3ViewBillsForMonthProvider(month)).total,
    hasSavedData: savings.hasData,
  );
});

/// Where the pay goes for [month] in the view: that person's pay against
/// their bills, loans and savings. The spend budget is shared, so it stays
/// whole (as the prototype's `inView`).
final v3ViewPayPlanForMonthProvider =
    Provider.family<PayPlan, String>((ref, month) {
  final scope = ref.watch(v3ViewScopeProvider);
  if (scope.isTogether) return ref.watch(v3PayPlanForMonthProvider(month));
  final savings = ref.watch(v3ViewSavingsForMonthProvider(month));
  final extra = ref.watch(v3ExtraAllocatedForMonthProvider(month));
  return computePayPlan(
    regularPay: ref.watch(v3ViewIncomeFiguresForMonthProvider(month)).regularPay,
    bills: ref.watch(v3ViewBillsForMonthProvider(month)).total,
    loans: ref.watch(v3ViewLoansForMonthProvider(month)).emisPerMonth,
    spendBudget: ref.watch(v3BudgetForMonthProvider(month)).effectiveTotal,
    savings: savings.savedThisMonth,
    extraAllocatedPerMonth: scope.half(extra),
    hasSavingsData: savings.hasData || moneyAmountInPaise(extra) > 0,
  );
});
