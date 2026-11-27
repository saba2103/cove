import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/expenses/monthly_budget_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart';
import '../money/money_providers.dart';
import '../spends/budget_months.dart';
import '../spends/spend_providers.dart';
import 'report_data.dart';
import 'report_maths.dart';

/// Computes the complete [MonthReport] (`reportFor(month)`) for any `'YYYY-MM'`
/// [month] in the active home (`V3.3f` item 2).
final v3ReportForMonthProvider =
    Provider.family<MonthReport, String>((ref, month) {
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
  final home = ref.watch(activeHomeProvider).value;
  final fallbackBudget = ref.watch(monthlyBudgetProvider);

  final incomes = ref.watch(v3FilteredIncomesProvider);
  final incomeAmounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final incomeReceipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];

  final billsSource = ref.watch(v3MoneyBillsSourceProvider);
  final loansSource = ref.watch(v3MoneyLoansSourceProvider);
  final savingsSource = ref.watch(v3MoneySavingsSourceProvider);
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);

  final moneyDateMarks = ref.watch(v3EffectiveMoneyDateMarksProvider);
  final goals = ref.watch(v3SavingsGoalsProvider);

  final header = ref.watch(v3HomeHeaderProvider);
  final hasPartner = ref.watch(activeHomeHasPartnerProvider);
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : 'Partner';

  return reportFor(
    month: month,
    now: now,
    expenses: allSpends,
    budgetRows: budgetRows,
    legacyMonthlyBudget: home?.monthlyBudget ?? fallbackBudget,
    incomes: incomes,
    incomeAmounts: incomeAmounts,
    incomeReceipts: incomeReceipts,
    billsSource: billsSource,
    loansSource: loansSource,
    savingsSource: savingsSource,
    subscriptions: subscriptions,
    moneyDateMarks: moneyDateMarks,
    goals: goals,
    currentUserId: header.currentUserId,
    partnerUserId: header.partnerUserId,
    viewerLabel: 'You',
    partnerLabel: partnerLabel,
    viewerProfileName: header.viewer.name,
    partnerProfileName: header.partner?.name,
    hasPartner: hasPartner,
    homeCreatedAt: home?.createdAt,
    timeZoneOffset: tzOffset,
  );
});

/// Evaluates which `'YYYY-MM'` month's report should auto-open once for the
/// current signed-in person (`V3.3f` item 3), or `null` once marked seen or
/// dismissed as `"Later"`.
final v3ReportToOpenOnceProvider = Provider<String?>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final userId = ref.watch(authProvider.select((a) => a.value?.id)) ??
      ref.watch(v3HomeHeaderProvider.select((h) => h.currentUserId)) ??
      'local_user';

  final moneyDateMarks = ref.watch(v3EffectiveMoneyDateMarksProvider);
  final dismissedLater = ref.watch(v3ReportDismissedLaterMonthsProvider);
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
  final incomes = ref.watch(v3FilteredIncomesProvider);
  final incomeAmounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final incomeReceipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final home = ref.watch(activeHomeProvider).value;

  return reportToOpenOnce(
    now: now,
    userId: userId,
    moneyDateMarks: moneyDateMarks,
    dismissedLaterMonths: dismissedLater,
    expenses: allSpends,
    budgetRows: budgetRows,
    incomes: incomes,
    incomeAmounts: incomeAmounts,
    incomeReceipts: incomeReceipts,
    subscriptions: subscriptions,
    homeCreatedAt: home?.createdAt,
    timeZoneOffset: tzOffset,
  );
});

/// Resolved [MonthReport] to auto-open once for the current person, or `null`.
final v3PendingAutoOpenReportProvider = Provider<MonthReport?>((ref) {
  final targetMonth = ref.watch(v3ReportToOpenOnceProvider);
  if (targetMonth == null) return null;
  return ref.watch(v3ReportForMonthProvider(targetMonth));
});

/// Completed `'YYYY-MM'` months (newest first) whose reports are reachable from
/// the month picker (`V3.3f` item 3 & `V3.3g` item 2).
final v3ReachableReportMonthsProvider = Provider<List<String>>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
  final incomes = ref.watch(v3FilteredIncomesProvider);
  final incomeAmounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final incomeReceipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final moneyDateMarks = ref.watch(v3EffectiveMoneyDateMarksProvider);

  return reachableReportMonths(
    now: now,
    expenses: allSpends,
    budgetRows: budgetRows,
    incomes: incomes,
    incomeAmounts: incomeAmounts,
    incomeReceipts: incomeReceipts,
    moneyDateMarks: moneyDateMarks,
    timeZoneOffset: tzOffset,
  );
});
