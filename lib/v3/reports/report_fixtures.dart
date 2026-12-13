import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../sync/db/app_database.dart';
import '../money/money_fixtures.dart';
import '../money/money_sources.dart';
import '../spends/budget_months.dart';
import '../spends/spend_fixtures.dart';
import 'report_maths.dart';
import '../view/partner_words.dart';

/// Deterministic month-aware [MoneyLoansSource] for report fixtures (`486:14738`
/// & `486:15058`) before Phase 4 adds dedicated `Loan + LoanPayment` history:
/// - `2026-10`: `₹23,31,422` (`₹23.3L`) left, `₹1,39,310/mo` (`▼ ₹1.39L` vs Sep)
/// - `2026-09`: `₹24,70,732` (`₹24.7L`) left, `₹1,39,310/mo` (`▼ ₹1.39L` vs Aug)
/// - `2026-08`: `₹26,10,042` (`₹26.1L`) left, `₹1,39,310/mo`
@immutable
class HistoricalFixtureLoansSource implements MoneyLoansSource {
  final Map<String, MoneyLoansSnapshot> byMonth;

  HistoricalFixtureLoansSource({
    required Map<String, MoneyLoansSnapshot> byMonth,
  }) : byMonth = Map<String, MoneyLoansSnapshot>.unmodifiable(byMonth);

  factory HistoricalFixtureLoansSource.standard2026() {
    const emiPerMonth = 139310.0;
    const octBal = 2331422.0; // ₹23.3L
    const sepBal = octBal + emiPerMonth; // ₹24,70,732 -> ₹24.7L
    const augBal = sepBal + emiPerMonth; // ₹26,10,042 -> ₹26.1L
    final freeDate = DateTime(2029, 8, 1);

    return HistoricalFixtureLoansSource(
      byMonth: <String, MoneyLoansSnapshot>{
        '2026-08': MoneyLoansSnapshot(
          month: '2026-08',
          emisPerMonth: emiPerMonth,
          emisLeft: 36,
          loanFreeDate: freeDate,
          activeLoanCount: 19,
          remainingBalance: augBal,
          totalBalance: 4392507.0,
        ),
        '2026-09': MoneyLoansSnapshot(
          month: '2026-09',
          emisPerMonth: emiPerMonth,
          emisLeft: 35,
          loanFreeDate: freeDate,
          activeLoanCount: 19,
          remainingBalance: sepBal,
          totalBalance: 4392507.0,
        ),
        '2026-10': MoneyLoansSnapshot(
          month: '2026-10',
          emisPerMonth: emiPerMonth,
          emisLeft: 34,
          loanFreeDate: freeDate,
          activeLoanCount: 19,
          remainingBalance: octBal,
          totalBalance: 4392507.0,
        ),
        '2026-11': MoneyLoansSnapshot(
          month: '2026-11',
          emisPerMonth: emiPerMonth,
          emisLeft: 34,
          loanFreeDate: freeDate,
          activeLoanCount: 19,
          remainingBalance: octBal,
          totalBalance: 4392507.0,
        ),
      },
    );
  }

  @override
  MoneyLoansSnapshot loansForMonth({
    required String month,
    required DateTime now,
  }) {
    return byMonth[month] ?? MoneyLoansSnapshot.empty(month: month);
  }
}

/// Deterministic month-aware [MoneySavingsSource] matching Figma `486:14738` &
/// `486:15058` (`wave1.js:448`) for verifying the savings figures on reports
/// alongside the default Phase 3 `ZeroMoneySavingsSource`:
/// - `2026-10`: `savedThisMonth = ₹19,000`, `savedSoFar = ₹6,48,500` (`₹6.49L`,
///   `+₹47,500` vs Sep `₹6,01,000`)
/// - `2026-09`: `savedThisMonth = ₹19,000`, `savedSoFar = ₹6,01,000` (`₹6.01L`,
///   `+₹31,000` vs Aug `₹5,70,000`)
/// - `2026-08`: `savedThisMonth = ₹19,000`, `savedSoFar = ₹5,70,000`
@immutable
class HistoricalFixtureSavingsSource implements MoneySavingsSource {
  final Map<String, MoneySavingsSnapshot> byMonth;

  HistoricalFixtureSavingsSource({
    required Map<String, MoneySavingsSnapshot> byMonth,
  }) : byMonth = Map<String, MoneySavingsSnapshot>.unmodifiable(byMonth);

  factory HistoricalFixtureSavingsSource.standard2026() {
    return HistoricalFixtureSavingsSource(
      byMonth: const <String, MoneySavingsSnapshot>{
        '2026-08': MoneySavingsSnapshot(
          savedThisMonth: 19000,
          savedSoFar: 570000,
          hasData: true,
        ),
        '2026-09': MoneySavingsSnapshot(
          savedThisMonth: 19000,
          savedSoFar: 601000,
          hasData: true,
        ),
        '2026-10': MoneySavingsSnapshot(
          savedThisMonth: 19000,
          savedSoFar: 648500,
          hasData: true,
        ),
        '2026-11': MoneySavingsSnapshot(
          savedThisMonth: 19000,
          savedSoFar: 648500,
          hasData: true,
        ),
      },
    );
  }

  @override
  MoneySavingsSnapshot savingsForMonth({
    required String month,
    required DateTime now,
  }) {
    return byMonth[month] ?? const MoneySavingsSnapshot.noData();
  }
}

/// Complete deterministic report fixture (`V3.3f` item 4, reusable by `V3.3g`
/// and `V3.3i`) wrapping a [V3MoneyFixture] with report-specific sources,
/// `LocalMoneyDateMarks`, and `LocalPayAllocations`.
@immutable
class V3ReportFixture {
  final String reportMonth;
  final V3MoneyFixture moneyBase;
  final MoneyBillsSource? billsSource;
  final MoneyLoansSource loansSource;
  final MoneySavingsSource savingsSource;
  final List<MoneyGoalSummary> goals;
  final List<LocalMoneyDateMark> moneyDateMarks;
  final List<LocalPayAllocation> payAllocations;

  V3ReportFixture({
    required this.reportMonth,
    required this.moneyBase,
    this.billsSource,
    required this.loansSource,
    this.savingsSource = const ZeroMoneySavingsSource(),
    List<MoneyGoalSummary> goals = const <MoneyGoalSummary>[],
    List<LocalMoneyDateMark> moneyDateMarks = const <LocalMoneyDateMark>[],
    List<LocalPayAllocation> payAllocations = const <LocalPayAllocation>[],
  })  : goals = List<MoneyGoalSummary>.unmodifiable(goals),
        moneyDateMarks = List<LocalMoneyDateMark>.unmodifiable(moneyDateMarks),
        payAllocations = List<LocalPayAllocation>.unmodifiable(payAllocations);

  MonthReport computeReport({
    MoneySavingsSource? savingsOverride,
    List<MoneyGoalSummary>? goalsOverride,
    List<LocalMoneyDateMark>? marksOverride,
    bool? hasPreviousMonthOverride,
  }) {
    final partnerName = moneyBase.partnerProfile.displayName.trim().isNotEmpty
        ? moneyBase.partnerProfile.displayName.trim()
        : kYourPartner;
    return reportFor(
      month: reportMonth,
      now: moneyBase.now,
      expenses: moneyBase.expenses,
      budgetRows: moneyBase.budgetRows,
      legacyMonthlyBudget: moneyBase.home.monthlyBudget,
      incomes: moneyBase.incomes,
      incomeAmounts: moneyBase.incomeAmounts,
      incomeReceipts: moneyBase.incomeReceipts,
      billsSource: billsSource,
      loansSource: loansSource,
      savingsSource: savingsOverride ?? savingsSource,
      subscriptions: moneyBase.subscriptions,
      moneyDateMarks: marksOverride ?? moneyDateMarks,
      goals: goalsOverride ?? goals,
      currentUserId: moneyBase.authUser.id,
      partnerUserId: moneyBase.partnerProfile.userId,
      viewerLabel: 'You',
      partnerLabel: partnerName,
      viewerProfileName: moneyBase.viewerProfile.displayName,
      partnerProfileName: moneyBase.partnerProfile.displayName,
      hasPartner: moneyBase.hasPartner,
      homeCreatedAt: moneyBase.home.createdAt,
      hasPreviousMonthOverride: hasPreviousMonthOverride,
    );
  }

  List<Override> providerOverrides({
    MoneySavingsSource? savingsOverride,
    List<MoneyGoalSummary>? goalsOverride,
    List<LocalMoneyDateMark>? marksOverride,
    List<LocalPayAllocation>? allocationsOverride,
    Set<String> dismissedLaterMonths = const <String>{},
  }) {
    return moneyBase.providerOverrides(
      selectedMonth: reportMonth,
      billsSource: billsSource,
      loansSource: loansSource,
      savingsSource: savingsOverride ?? savingsSource,
      goals: goalsOverride ?? goals,
      moneyDateMarks: marksOverride ?? moneyDateMarks,
      payAllocations: allocationsOverride ?? payAllocations,
      dismissedReportLaterMonths: dismissedLaterMonths,
    );
  }
}

/// Canonical report fixtures for `V3.3f`, `V3.3g`, and `V3.3i` (`486:14738`
/// October went over, `486:15058` September held, plus edge cases).
abstract final class V3ReportFixtures {
  /// **October 2026 report (`486:14738` — month went over)** evaluated on
  /// `Sun 1 Nov 2026`:
  /// - `₹52,340` spent across `57` spends (`₹2,340 over budget`, `₹6,160 more than September`).
  /// - `You ₹28,900 · 55% · 27 spends`, `Ancy ₹23,440 · 45% · 30 spends`.
  /// - `Groceries ₹11,480` (`22% · 14 spends`), 3 categories over budget
  ///   (`Eating out ₹3,850 over`, `Home ₹720 over`, `Pets ₹600 over`), inferred
  ///   `FOR NOVEMBER` suggestion `₹6,000` on `Eating out`.
  static V3ReportFixture octoberOverBudget({
    bool includePhase6SavingsAndGoals = false,
    List<LocalMoneyDateMark> moneyDateMarks = const <LocalMoneyDateMark>[],
    List<LocalPayAllocation> payAllocations = const <LocalPayAllocation>[],
  }) {
    final base = V3MoneyFixtures.monthEnd();
    return V3ReportFixture(
      reportMonth: '2026-10',
      moneyBase: base,
      loansSource: HistoricalFixtureLoansSource.standard2026(),
      savingsSource: includePhase6SavingsAndGoals
          ? HistoricalFixtureSavingsSource.standard2026()
          : const ZeroMoneySavingsSource(),
      goals: includePhase6SavingsAndGoals
          ? V3IncomeFixtures.sampleGoals
          : const <MoneyGoalSummary>[],
      moneyDateMarks: moneyDateMarks,
      payAllocations: payAllocations,
    );
  }

  /// **September 2026 report (`486:15058` — month held)** evaluated on
  /// `Thu 1 Oct 2026` (or `Sun 1 Nov 2026` from past months):
  /// - `₹46,180` spent across `49` spends (`You ₹24,600 · 53% · 25 spends`,
  ///   `Ancy ₹21,580 · 47% · 24 spends`), `₹3,820 under budget`,
  ///   `₹5,020 less than August` (`₹51,200`).
  /// - `Groceries ₹11,400` (`25%`, `"Namdhari's and Blinkit most"`), top 3
  ///   `Goa trip stay ₹6,800`, `Monthly stock-up ₹3,100`,
  ///   `Ganesh Chaturthi gifts ₹2,900`, `Budgets · All 5 held` (`Home ₹100 left`,
  ///   `Pets ₹140 left`, `Groceries ₹600 left`), `leftOverAmount = ₹3,820`.
  static V3ReportFixture septemberHeld({
    DateTime? nowOverride,
    bool includePhase6SavingsAndGoals = false,
    List<LocalMoneyDateMark> moneyDateMarks = const <LocalMoneyDateMark>[],
  }) {
    final base = V3MoneyFixtures.monthEnd();
    final now = nowOverride ?? DateTime(2026, 10, 1, 10, 0);
    final budgetRows = <LocalBudgetMonth>[
      LocalBudgetMonth(
        homeId: V3SpendFixture.homeId,
        month: '2026-08',
        total: 50000,
        categoryJson: encodeBudgetCategoryMap(
          V3SpendFixtures.defaultOctoberCategoryBudgets,
        ),
        updatedAt: DateTime.utc(2026, 8, 1, 9, 0),
        updatedBy: V3SpendFixture.viewerUserId,
      ),
      ...base.budgetRows,
    ];

    final fullSepAndAugExpenses = <LocalExpense>[
      ..._augustSpends51200(),
      ..._septemberFull49Spends46180(),
    ];

    final moneyBase = V3MoneyFixture(
      scenario: V3MoneyScenario.monthEnd,
      now: now,
      activeMonth: formatBudgetMonthKey(now),
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: base.partnerProfile,
      hasPartner: base.hasPartner,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: budgetRows,
      expenses: fullSepAndAugExpenses,
      subscriptions: base.subscriptions,
      incomes: base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: base.incomeReceipts,
    );

    return V3ReportFixture(
      reportMonth: '2026-09',
      moneyBase: moneyBase,
      loansSource: HistoricalFixtureLoansSource.standard2026(),
      savingsSource: includePhase6SavingsAndGoals
          ? HistoricalFixtureSavingsSource.standard2026()
          : const ZeroMoneySavingsSource(),
      goals: includePhase6SavingsAndGoals
          ? V3IncomeFixtures.sampleGoals
          : const <MoneyGoalSummary>[],
      moneyDateMarks: moneyDateMarks,
    );
  }

  static LocalExpense _exp({
    required String id,
    required int month,
    required int day,
    required String title,
    required String category,
    required double amount,
    required bool byViewer,
  }) {
    final dt = DateTime(2026, month, day, 12, 0);
    return LocalExpense(
      id: id,
      homeId: V3SpendFixture.homeId,
      title: title,
      amount: amount,
      currency: 'INR',
      paidBy: byViewer
          ? V3SpendFixture.viewerUserId
          : V3SpendFixture.partnerUserId,
      splitRatio: 0.5,
      expenseDate: dt,
      category: category,
      paymentMethod: 'upi',
      isTransfer: false,
      createdAt: dt,
    );
  }

  /// August 2026 spends (`SEED.past[1]`) totalling `₹51,200` so September's
  /// comparison line reads `"₹5,020 less than August"`.
  static List<LocalExpense> _augustSpends51200() => <LocalExpense>[
        _exp(
          id: 'aug_1',
          month: 8,
          day: 9,
          title: 'Raksha Bandhan gifts',
          category: 'Gifts',
          amount: 23800,
          byViewer: false,
        ),
        _exp(
          id: 'aug_2',
          month: 8,
          day: 15,
          title: 'Weekend in Coorg',
          category: 'Travel',
          amount: 27400,
          byViewer: true,
        ),
      ];

  /// Full 49-spend September 2026 dataset matching every single number in Figma
  /// `486:15058` (`SEED.past[0]`):
  /// - `49` spends = `₹46,180`: `You` = `25` spends / `₹24,600` (`53%`),
  ///   `Ancy` = `24` spends / `₹21,580` (`47%`).
  /// - Categories: `Groceries ₹11,400` (`Namdhari's` x3, `Blinkit` x2 ->
  ///   `"Namdhari's and Blinkit most"`), `Travel ₹9,900`, `Home ₹5,900`,
  ///   `Gifts ₹4,600`, `Fuel ₹4,300`, `Health ₹4,100`, `Eating out ₹3,120`,
  ///   `Pets ₹2,860`.
  /// - Top 3: `Goa trip stay ₹6,800`, `Monthly stock-up ₹3,100`,
  ///   `Ganesh Chaturthi gifts ₹2,900` (all other spends strictly `< ₹2,900`).
  static List<LocalExpense> _septemberFull49Spends46180() {
    // Viewer (`You`): 25 spends summing to ₹24,600.
    final youSpends = <LocalExpense>[
      // Groceries (You = ₹6,100 across 6 spends: Monthly stock-up 3100, Namdhari's x3 = 1800, Vegetables 600, Milk 600)
      _exp(id: 's9_y1', month: 9, day: 2, title: 'Monthly stock-up', category: 'Groceries', amount: 3100, byViewer: true),
      _exp(id: 's9_y2', month: 9, day: 5, title: "Namdhari's, fruits", category: 'Groceries', amount: 700, byViewer: true),
      _exp(id: 's9_y3', month: 9, day: 11, title: "Namdhari's, greens", category: 'Groceries', amount: 600, byViewer: true),
      _exp(id: 's9_y4', month: 9, day: 19, title: "Namdhari's, dairy", category: 'Groceries', amount: 500, byViewer: true),
      _exp(id: 's9_y5', month: 9, day: 21, title: 'Vegetables', category: 'Groceries', amount: 600, byViewer: true),
      _exp(id: 's9_y6', month: 9, day: 26, title: 'Milk and eggs', category: 'Groceries', amount: 600, byViewer: true),
      // Travel (You = ₹3,100 across 2 spends: 1600 + 1500)
      _exp(id: 's9_y7', month: 9, day: 12, title: 'Goa cabs', category: 'Travel', amount: 1600, byViewer: true),
      _exp(id: 's9_y8', month: 9, day: 14, title: 'Airport cab', category: 'Travel', amount: 1500, byViewer: true),
      // Home (You = ₹5,900 across 4 spends: 1800 + 1600 + 1400 + 1100)
      _exp(id: 's9_y9', month: 9, day: 6, title: 'Curtains', category: 'Home', amount: 1800, byViewer: true),
      _exp(id: 's9_y10', month: 9, day: 10, title: 'Kitchen storage', category: 'Home', amount: 1600, byViewer: true),
      _exp(id: 's9_y11', month: 9, day: 17, title: 'Cleaning supplies', category: 'Home', amount: 1400, byViewer: true),
      _exp(id: 's9_y12', month: 9, day: 24, title: 'Hardware fix', category: 'Home', amount: 1100, byViewer: true),
      // Fuel (You = ₹4,300 across 6 spends: 1200 + 1000 + 700 + 600 + 400 + 400)
      _exp(id: 's9_y13', month: 9, day: 3, title: 'Petrol', category: 'Fuel', amount: 1200, byViewer: true),
      _exp(id: 's9_y14', month: 9, day: 9, title: 'Petrol top-up', category: 'Fuel', amount: 1000, byViewer: true),
      _exp(id: 's9_y15', month: 9, day: 15, title: 'Cab to studio', category: 'Fuel', amount: 700, byViewer: true),
      _exp(id: 's9_y16', month: 9, day: 18, title: 'Auto', category: 'Fuel', amount: 600, byViewer: true),
      _exp(id: 's9_y17', month: 9, day: 23, title: 'Metro & auto', category: 'Fuel', amount: 400, byViewer: true),
      _exp(id: 's9_y18', month: 9, day: 28, title: 'Evening cab', category: 'Fuel', amount: 400, byViewer: true),
      // Health (You = ₹4,100 across 4 spends: 1500 + 1100 + 900 + 600)
      _exp(id: 's9_y19', month: 9, day: 7, title: 'Check-up', category: 'Health', amount: 1500, byViewer: true),
      _exp(id: 's9_y20', month: 9, day: 14, title: 'Pharmacy', category: 'Health', amount: 1100, byViewer: true),
      _exp(id: 's9_y21', month: 9, day: 20, title: 'Vitamins', category: 'Health', amount: 900, byViewer: true),
      _exp(id: 's9_y22', month: 9, day: 27, title: 'First-aid refill', category: 'Health', amount: 600, byViewer: true),
      // Eating out (You = ₹1,100 across 3 spends: 450 + 350 + 300)
      _exp(id: 's9_y23', month: 9, day: 4, title: 'Coffee run', category: 'Eating out', amount: 450, byViewer: true),
      _exp(id: 's9_y24', month: 9, day: 16, title: 'Bakery', category: 'Eating out', amount: 350, byViewer: true),
      _exp(id: 's9_y25', month: 9, day: 29, title: 'Dosa breakfast', category: 'Eating out', amount: 300, byViewer: true),
    ];

    // Partner (`Ancy`): 24 spends summing to ₹21,580.
    final ancySpends = <LocalExpense>[
      // Travel (Ancy = ₹6,800 across 1 spend: Goa trip stay 6800 -> total Travel = ₹9,900)
      _exp(id: 's9_a1', month: 9, day: 12, title: 'Goa trip stay', category: 'Travel', amount: 6800, byViewer: false),
      // Gifts (Ancy = ₹4,600 across 3 spends: Ganesh Chaturthi gifts 2900 + 1000 + 700 -> total Gifts = ₹4,600)
      _exp(id: 's9_a2', month: 9, day: 13, title: 'Ganesh Chaturthi gifts', category: 'Gifts', amount: 2900, byViewer: false),
      _exp(id: 's9_a3', month: 9, day: 15, title: 'Festive sweets', category: 'Gifts', amount: 1000, byViewer: false),
      _exp(id: 's9_a4', month: 9, day: 22, title: 'Flowers for host', category: 'Gifts', amount: 700, byViewer: false),
      // Groceries (Ancy = ₹5,300 across 8 spends: Blinkit x2 = 1700, rest singletons = 3600 -> total Groceries = ₹11,400)
      _exp(id: 's9_a5', month: 9, day: 3, title: 'Blinkit, bread and curd', category: 'Groceries', amount: 900, byViewer: false),
      _exp(id: 's9_a6', month: 9, day: 8, title: 'Blinkit, snacks', category: 'Groceries', amount: 800, byViewer: false),
      _exp(id: 's9_a7', month: 9, day: 10, title: 'Spices and rice', category: 'Groceries', amount: 900, byViewer: false),
      _exp(id: 's9_a8', month: 9, day: 14, title: 'Coffee beans', category: 'Groceries', amount: 700, byViewer: false),
      _exp(id: 's9_a9', month: 9, day: 18, title: 'Fresh fruit', category: 'Groceries', amount: 600, byViewer: false),
      _exp(id: 's9_a10', month: 9, day: 22, title: 'Dry fruits', category: 'Groceries', amount: 550, byViewer: false),
      _exp(id: 's9_a11', month: 9, day: 25, title: 'Cheese and butter', category: 'Groceries', amount: 500, byViewer: false),
      _exp(id: 's9_a12', month: 9, day: 30, title: 'Herbs and lemons', category: 'Groceries', amount: 350, byViewer: false),
      // Eating out (Ancy = ₹2,020 across 6 spends -> total Eating out = ₹3,120)
      _exp(id: 's9_a13', month: 9, day: 5, title: 'Pizza night', category: 'Eating out', amount: 520, byViewer: false),
      _exp(id: 's9_a14', month: 9, day: 9, title: 'Lunch at Truffles', category: 'Eating out', amount: 420, byViewer: false),
      _exp(id: 's9_a15', month: 9, day: 13, title: 'Beach shack lunch', category: 'Eating out', amount: 380, byViewer: false),
      _exp(id: 's9_a16', month: 9, day: 19, title: 'Momos', category: 'Eating out', amount: 280, byViewer: false),
      _exp(id: 's9_a17', month: 9, day: 24, title: 'Ice cream', category: 'Eating out', amount: 220, byViewer: false),
      _exp(id: 's9_a18', month: 9, day: 28, title: 'Chai and snacks', category: 'Eating out', amount: 200, byViewer: false),
      // Pets (Ancy = ₹2,860 across 6 spends -> total Pets = ₹2,860)
      _exp(id: 's9_a19', month: 9, day: 4, title: 'Pet food top-up', category: 'Pets', amount: 760, byViewer: false),
      _exp(id: 's9_a20', month: 9, day: 11, title: "Lyla's grooming", category: 'Pets', amount: 600, byViewer: false),
      _exp(id: 's9_a21', month: 9, day: 16, title: "Cabo's treats", category: 'Pets', amount: 500, byViewer: false),
      _exp(id: 's9_a22', month: 9, day: 20, title: 'Litter & pads', category: 'Pets', amount: 400, byViewer: false),
      _exp(id: 's9_a23', month: 9, day: 25, title: 'Chew toys', category: 'Pets', amount: 350, byViewer: false),
      _exp(id: 's9_a24', month: 9, day: 29, title: 'Fish food', category: 'Pets', amount: 250, byViewer: false),
    ];

    return <LocalExpense>[...youSpends, ...ancySpends];
  }
}
