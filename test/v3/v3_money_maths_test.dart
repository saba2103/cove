import 'dart:io';

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/income/income_data.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/spends/budget_months.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

class _Phase6FakeSavingsSource implements MoneySavingsSource {
  final double monthlySaved;
  final double cumulativeWorth;

  const _Phase6FakeSavingsSource({
    required this.monthlySaved,
    required this.cumulativeWorth,
  });

  @override
  MoneySavingsSnapshot savingsForMonth({
    required String month,
    required DateTime now,
  }) {
    parseIncomeMonthKey(month);
    return MoneySavingsSnapshot(
      savedThisMonth: monthlySaved,
      savedSoFar: cumulativeWorth,
      hasData: true,
    );
  }
}

class _Phase4FakeBillsSource implements MoneyBillsSource {
  final double total;
  final double left;

  const _Phase4FakeBillsSource({required this.total, required this.left});

  @override
  MoneyBillsSnapshot billsForMonth({
    required String month,
    required DateTime now,
  }) {
    return MoneyBillsSnapshot(
      month: month,
      total: total,
      left: left,
      billCount: 5,
    );
  }
}

class _Phase4FakeLoansSource implements MoneyLoansSource {
  final double emisPerMonth;
  final int emisLeft;
  final DateTime? loanFreeDate;

  const _Phase4FakeLoansSource({
    required this.emisPerMonth,
    required this.emisLeft,
    this.loanFreeDate,
  });

  @override
  MoneyLoansSnapshot loansForMonth({
    required String month,
    required DateTime now,
  }) {
    return MoneyLoansSnapshot(
      month: month,
      emisPerMonth: emisPerMonth,
      emisLeft: emisLeft,
      loanFreeDate: loanFreeDate,
      activeLoanCount: 2,
    );
  }
}

class _TestHomeIdNotifier extends ActiveHomeNotifier {
  final String id;
  _TestHomeIdNotifier(this.id);

  @override
  String? build() => id;
}

class _TestHasPartnerNotifier extends ActiveHomePartnerNotifier {
  final bool value;
  _TestHasPartnerNotifier(this.value);

  @override
  bool build() => value;
}

class _TestAuthNotifier extends AuthNotifier {
  final CoveUser user;
  _TestAuthNotifier(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
}

class _TestUserProfileNotifier extends UserProfileNotifier {
  final UserProfileState initial;
  _TestUserProfileNotifier(this.initial);

  @override
  UserProfileState build() => initial;
}

class _TestPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _TestPartnerProfileNotifier(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _TestLegacyBudgetNotifier extends MonthlyBudgetNotifier {
  @override
  double? build() => null;

  @override
  Future<void> setBudget(double? value) async {
    state = value;
  }
}

LocalIncome _mkMonthlyIncome({
  required String id,
  String name = 'Salary',
  String category = 'Salary',
  String source = 'Studio Nine',
  String whoUserId = V3MoneyFixture.viewerUserId,
  int dayOfMonth = 1,
  IncomeMarkedHow markedHow = IncomeMarkedHow.auto,
  String startsOn = '2026-01-01',
  String? stoppedOn,
  IncomeVisibility visibility = IncomeVisibility.amount,
}) {
  final ts = DateTime.utc(2026, 6, 1, 9, 0);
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
    createdBy: whoUserId,
    updatedAt: ts,
    updatedBy: whoUserId,
  );
}

LocalIncome _mkOneTimeIncome({
  required String id,
  String name = 'Logo for Ria’s café',
  String category = 'Freelance',
  String source = 'Ria’s café',
  String whoUserId = V3MoneyFixture.viewerUserId,
  required String receivedOn,
  IncomeVisibility visibility = IncomeVisibility.amount,
}) {
  final ts = DateTime.utc(2026, 10, 1, 9, 0);
  return LocalIncome(
    id: id,
    homeId: V3MoneyFixture.homeId,
    name: name,
    kind: IncomeKind.oneTime.wireValue,
    category: category,
    source: source,
    whoUserId: whoUserId,
    dayOfMonth: null,
    markedHow: IncomeMarkedHow.auto.wireValue,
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

LocalIncomeAmount _mkAmount({
  required String incomeId,
  required String effectiveFrom,
  required double amount,
}) {
  return LocalIncomeAmount(
    incomeId: incomeId,
    effectiveFrom: effectiveFrom,
    amount: amount,
    updatedAt: DateTime.utc(2026, 6, 1, 9, 0),
    updatedBy: V3MoneyFixture.viewerUserId,
  );
}

LocalIncomeReceipt _mkReceipt({
  required String incomeId,
  required String month,
  required IncomeReceiptState state,
  String? landedOn,
  double? amount,
}) {
  return LocalIncomeReceipt(
    incomeId: incomeId,
    month: month,
    state: state.wireValue,
    landedOn: landedOn,
    amount: amount,
    markedBy: V3MoneyFixture.viewerUserId,
    updatedAt: DateTime.utc(2026, 10, 21, 10, 0),
  );
}

void main() {
  // ===========================================================================
  // 1. SOURCE INTERFACES (`V3.3b` item 1)
  // ===========================================================================
  group('1. Source interfaces (MoneyBillsSource, MoneyLoansSource, MoneySavingsSource)', () {
    test('MoneyBillsSource & MoneyLoansSource agree identically with Home providers', () {
      final fixture = V3MoneyFixtures.today();
      final container = ProviderContainer(
        overrides: fixture.providerOverrides(),
      );
      addTearDown(container.dispose);

      final homeBills = container.read(v3BillsWidgetDataProvider);
      final moneyBills = container.read(v3CurrentMonthBillsProvider);
      expect(moneyBills.month, '2026-10');
      expect(moneyBills.total, 145907.0);
      expect(moneyBills.total, homeBills.totalMonthAmount);
      expect(moneyBills.left, 3600.0);
      expect(moneyBills.left, homeBills.leftAmount);
      expect(moneyBills.billCount, 22);
      expect(moneyBills.isAllPaid, isFalse);
      expect(moneyBills.nextBill, isNotNull);
      expect(moneyBills.nextBill!.name, 'Car insurance');
      expect(moneyBills.nextBill!.amount, 3600.0);
      expect(moneyBills.nextBill!.dueDate, DateTime(2026, 10, 22));
      expect(moneyBills.nextBill!.subscription?.id, homeBills.nextCommitment?.id);

      final homeLoans = container.read(v3LoanFreeWidgetDataProvider);
      final moneyLoans = container.read(v3CurrentMonthLoansProvider);
      expect(homeLoans, isNotNull);
      expect(moneyLoans.month, '2026-10');
      expect(moneyLoans.emisPerMonth, 139310.0);
      expect(moneyLoans.emisLeft, 34);
      expect(moneyLoans.activeLoanCount, 19);
      expect(moneyLoans.loanFreeDate, DateTime(2029, 8));
      expect(moneyLoans.loanFreeDate, homeLoans!.lastInstalmentMonth);
      expect(moneyLoans.remainingBalance, 2328098.0);
      expect(moneyLoans.remainingBalance, homeLoans.remainingAmount);
      expect(moneyLoans.totalBalance, 4392507.0);
      expect(moneyLoans.totalBalance, homeLoans.totalAmount);
    });

    test('MoneyBillsSource handles all-paid month, past/future months, and quarterly cycles', () {
      final missed = V3MoneyFixtures.missedPayment();
      final octAllPaid = missed.billsForMonth('2026-10');
      expect(octAllPaid.total, 145907.0);
      expect(octAllPaid.left, 0.0);
      expect(octAllPaid.isAllPaid, isTrue);
      expect(octAllPaid.nextBill, isNull);
      expect(octAllPaid.nextUpcomingDueDate, DateTime(2026, 11, 2));

      // Past month (`2026-09`) and future month (`2026-11`).
      final septBills = missed.billsForMonth('2026-09');
      expect(septBills.total, 145907.0);
      expect(septBills.left, 0.0);
      final novBills = missed.billsForMonth('2026-11');
      expect(novBills.total, 145907.0);
      expect(novBills.left, 145907.0);
      expect(novBills.nextBill?.name, 'Rent');

      // Quarterly bill whose prior cycle fell in September (`2026-12-10` - 3m = `2026-09-10`).
      final quarterly = LocalSubscription(
        id: 'q1',
        homeId: V3MoneyFixture.homeId,
        name: 'Society maintenance',
        amount: 12000,
        currency: 'INR',
        billingCycle: 'quarterly',
        nextBillingDate: DateTime(2026, 12, 10),
        category: 'Home',
        isActive: true,
        isPrivate: false,
        paidBy: V3MoneyFixture.viewerUserId,
        createdBy: V3MoneyFixture.viewerUserId,
        createdAt: DateTime(2026, 1, 1),
      );
      final qSource = LocalSubscriptionsBillsSource(
        subscriptions: <LocalSubscription>[quarterly],
      );
      final sepSnap = qSource.billsForMonth(
        month: '2026-09',
        now: DateTime(2026, 10, 21),
      );
      final augSnap = qSource.billsForMonth(
        month: '2026-08',
        now: DateTime(2026, 10, 21),
      );
      expect(sepSnap.total, 12000.0);
      expect(augSnap.total, 0.0);
    });

    test('ZeroMoneySavingsSource returns 0 and "no data", and Phase 6 / Phase 4 can swap all sources cleanly', () {
      final fixture = V3MoneyFixtures.today();

      // Default Phase 3 container: savings returns 0 and `hasData == false` ("no data").
      final phase3Container = ProviderContainer(
        overrides: fixture.providerOverrides(),
      );
      addTearDown(phase3Container.dispose);

      final phase3Savings = phase3Container.read(v3CurrentMonthSavingsProvider);
      expect(phase3Savings.savedThisMonth, 0.0);
      expect(phase3Savings.savedSoFar, 0.0);
      expect(phase3Savings.hasData, isFalse);
      expect(phase3Savings.isNoData, isTrue);

      final phase3Overview =
          phase3Container.read(v3CurrentMonthOverviewSplitProvider);
      expect(phase3Overview.left, 226363.0);
      expect(phase3Overview.hasSavedData, isFalse);
      expect(phase3Overview.visibleSlices.length, 4);
      expect(
        phase3Overview.visibleSlices.map((s) => s.kind),
        <MoneyOverviewSliceKind>[
          MoneyOverviewSliceKind.left,
          MoneyOverviewSliceKind.others,
          MoneyOverviewSliceKind.loans,
          MoneyOverviewSliceKind.bills,
        ],
      );

      final phase3Plan = phase3Container.read(v3CurrentMonthPayPlanProvider);
      expect(phase3Plan.noJobYet, 174783.0);
      expect(phase3Plan.noJobYetShareLabel, '34% of pay');
      expect(phase3Plan.hasSavingsData, isFalse);
      expect(phase3Plan.visibleSlices.length, 4);

      // Phase 6 replacement: swap `v3MoneySavingsSourceProvider` ONLY — zero maths touched.
      final phase6Container = ProviderContainer(
        overrides: fixture.providerOverrides(
          savingsSource: const _Phase6FakeSavingsSource(
            monthlySaved: 19000,
            cumulativeWorth: 648500,
          ),
        ),
      );
      addTearDown(phase6Container.dispose);

      final phase6Savings = phase6Container.read(v3CurrentMonthSavingsProvider);
      expect(phase6Savings.savedThisMonth, 19000.0);
      expect(phase6Savings.savedSoFar, 648500.0);
      expect(phase6Savings.hasData, isTrue);
      expect(phase6Savings.isNoData, isFalse);

      // Matches Figma `486:12083` Money overview (`₹2.07L` Left, `₹19K` Saved, `₹3,23,637` Expenses).
      final phase6Overview =
          phase6Container.read(v3CurrentMonthOverviewSplitProvider);
      expect(phase6Overview.left, 207363.0);
      expect(phase6Overview.formattedLeftCompact(), '₹2.07L');
      expect(phase6Overview.expenses, 323637.0);
      expect(phase6Overview.billsSharePercent, 45);
      expect(phase6Overview.loansSharePercent, 43);
      expect(phase6Overview.otherSharePercent, 12);
      expect(phase6Overview.visibleSlices.length, 5);

      // Matches Figma `486:12890` & `486:12632` (`₹1,55,783` / `₹1.56L` No job yet, `30% of pay`).
      final phase6Plan = phase6Container.read(v3CurrentMonthPayPlanProvider);
      expect(phase6Plan.noJobYet, 155783.0);
      expect(phase6Plan.noJobYetSharePercent, 30);
      expect(phase6Plan.noJobYetShareLabel, '30% of pay');
      expect(phase6Plan.savingsSharePercent, 4);
      expect(phase6Plan.spendBudgetSharePercent, 10);
      expect(phase6Plan.loansSharePercent, 27);
      expect(phase6Plan.billsSharePercent, 29);
      expect(phase6Plan.visibleSlices.length, 5);

      // Matches Figma `486:15469` Add keypad Money left (`₹2,07,363 → ₹2,06,521` for `₹842`).
      final phase6Keypad =
          phase6Container.read(v3KeypadMoneyLeftPairProvider(842));
      expect(phase6Keypad.formattedPair(), '₹2,07,363 → ₹2,06,521');

      // Phase 4 replacement: swap Bills & Loans sources cleanly as well.
      final phase4Container = ProviderContainer(
        overrides: fixture.providerOverrides(
          billsSource: const _Phase4FakeBillsSource(total: 50000, left: 10000),
          loansSource: _Phase4FakeLoansSource(
            emisPerMonth: 25000,
            emisLeft: 12,
            loanFreeDate: DateTime(2027, 10),
          ),
        ),
      );
      addTearDown(phase4Container.dispose);
      expect(phase4Container.read(v3CurrentMonthBillsProvider).total, 50000.0);
      expect(
        phase4Container.read(v3CurrentMonthLoansProvider).emisPerMonth,
        25000.0,
      );
      expect(
        phase4Container.read(v3CurrentMonthPayPlanProvider).noJobYet,
        385000.0,
      );
    });
  });

  // ===========================================================================
  // 2. INCOME FIGURES & VISIBILITY (`V3.3b` item 2)
  // ===========================================================================
  group('2. Income figures for a month & WhoEarnsWhat visibility', () {
    test('computes landed income, regular pay, count line, and row subtitles matching Figma 486:12890', () {
      final figures =
          V3MoneyFixtures.today().incomeFiguresForMonth(month: '2026-10');

      expect(figures.incomeThisMonth, 550000.0);
      expect(figures.expectedThisMonth, 0.0);
      expect(figures.regularPay, 510000.0);
      expect(figures.countLine, '2 salaries · 1 freelance job');
      expect(figures.landedItems.length, 3);

      expect(figures.landedItems[0].titleLabel, 'Salary · You');
      expect(
        figures.landedItems[0].subtitleLabel,
        '1 Oct · Studio Nine · Every month',
      );
      expect(figures.landedItems[0].visibleAmount, 320000.0);
      expect(figures.landedItems[0].landedSharePercent, 58);

      expect(figures.landedItems[1].titleLabel, 'Salary · Ancy');
      expect(figures.landedItems[1].subtitleLabel, '1 Oct · Every month');
      expect(figures.landedItems[1].visibleAmount, 190000.0);
      expect(figures.landedItems[1].landedSharePercent, 35);

      expect(figures.landedItems[2].titleLabel, 'Logo for Ria’s café · You');
      expect(
        figures.landedItems[2].subtitleLabel,
        '21 Oct · Freelance · One-time',
      );
      expect(figures.landedItems[2].visibleAmount, 40000.0);
      expect(figures.landedItems[2].landedSharePercent, 7);

      expect(
        figures.landedItems.fold<int>(0, (s, r) => s + r.landedSharePercent),
        100,
      );
    });

    test('visibility == "total" withholds the other person’s amount and share, never household totals', () {
      final fixture = V3MoneyFixtures.today(
        partnerSalaryVisibility: IncomeVisibility.total,
      );
      final container = ProviderContainer(
        overrides: fixture.providerOverrides(),
      );
      addTearDown(container.dispose);

      // Viewed by Saba (`viewerUserId`): Ancy's salary has `visibility == 'total'`.
      final figures = container.read(v3CurrentMonthIncomeFiguresProvider);
      final who = container.read(v3CurrentMonthWhoEarnsWhatProvider);

      // Household totals are NEVER hidden or reduced.
      expect(figures.incomeThisMonth, 550000.0);
      expect(figures.regularPay, 510000.0);
      expect(who.totalLanded, 550000.0);
      expect(who.totalRegularPay, 510000.0);
      expect(who.hasWithheldPartnerAmount, isTrue);

      // Viewer's own figures remain visible.
      expect(who.viewer.isAmountWithheld, isFalse);
      expect(who.viewer.visibleLandedAmount, 360000.0);
      expect(who.viewer.visibleRegularPay, 320000.0);
      expect(who.viewer.visibleLandedSharePercent, 65);
      expect(who.viewer.visibleRegularPaySharePercent, 63);

      // Partner's amount AND share of the total are withheld in `WhoEarnsWhat`.
      expect(who.partner, isNotNull);
      expect(who.partner!.label, 'Ancy');
      expect(who.partner!.isAmountWithheld, isTrue);
      expect(who.partner!.isPartnerShareHidden, isTrue);
      expect(who.partner!.visibleLandedAmount, isNull);
      expect(who.partner!.visibleRegularPay, isNull);
      expect(who.partner!.visibleLandedSharePercent, isNull);
      expect(who.partner!.visibleRegularPaySharePercent, isNull);

      // Per-row item withholds rupee `visibleAmount` (`null`) while keeping share-only form for V3.3d.
      final ancyRow = figures.landedItems.singleWhere((r) => !r.isViewer);
      expect(ancyRow.isAmountWithheld, isTrue);
      expect(ancyRow.visibleAmount, isNull);
      expect(ancyRow.shareOnlyLabel, '35%');

      // Viewed from Ancy's own phone (`asViewerUserId: partnerUserId`): Ancy sees her own amount.
      final ancyView = fixture.incomeFiguresForMonth(
        month: '2026-10',
        asViewerUserId: V3MoneyFixture.partnerUserId,
      );
      expect(ancyView.whoEarnsWhat.hasWithheldPartnerAmount, isFalse);
      expect(ancyView.whoEarnsWhat.viewer.visibleLandedAmount, 190000.0);
      expect(ancyView.whoEarnsWhat.partner?.visibleLandedAmount, 360000.0);
    });

    test('formatIncomeCountLine covers singular, plural, expected, mixed categories, and empty', () {
      expect(
        formatIncomeCountLine(
          landedSalaryCount: 0,
          landedOneTimeCategories: const <String>[],
          expectedCount: 0,
        ),
        'Nothing in yet',
      );
      expect(
        formatIncomeCountLine(
          landedSalaryCount: 1,
          landedOneTimeCategories: const <String>[],
          expectedCount: 0,
        ),
        '1 salary',
      );
      expect(
        formatIncomeCountLine(
          landedSalaryCount: 2,
          landedOneTimeCategories: const <String>['Freelance', 'Freelance'],
          expectedCount: 0,
        ),
        '2 salaries · 2 freelance jobs',
      );
      expect(
        formatIncomeCountLine(
          landedSalaryCount: 0,
          landedOneTimeCategories: const <String>['Bonus'],
          expectedCount: 1,
        ),
        '1 bonus · 1 on the way',
      );
      expect(
        formatIncomeCountLine(
          landedSalaryCount: 0,
          landedOneTimeCategories: const <String>['Bonus', 'Bonus'],
          expectedCount: 0,
        ),
        '2 bonuses',
      );
      expect(
        formatIncomeCountLine(
          landedSalaryCount: 0,
          landedOneTimeCategories: const <String>['Gift', 'Gift'],
          expectedCount: 0,
        ),
        '2 gifts',
      );
      expect(
        formatIncomeCountLine(
          landedSalaryCount: 1,
          landedOneTimeCategories: const <String>['Freelance', 'Interest'],
          expectedCount: 2,
        ),
        '1 salary · 2 one-time · 2 on the way',
      );
    });

    test('skipped monthly receipt removes salary from both landed income and regular pay', () {
      final s1 = _mkMonthlyIncome(id: 's1', dayOfMonth: 1);
      final s2 = _mkMonthlyIncome(
        id: 's2',
        whoUserId: V3MoneyFixture.partnerUserId,
        dayOfMonth: 1,
      );
      final figs = computeMonthIncomeFigures(
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        incomes: <LocalIncome>[s1, s2],
        amounts: <LocalIncomeAmount>[
          _mkAmount(incomeId: 's1', effectiveFrom: '2026-01-01', amount: 320000),
          _mkAmount(incomeId: 's2', effectiveFrom: '2026-01-01', amount: 190000),
        ],
        receipts: <LocalIncomeReceipt>[
          _mkReceipt(
            incomeId: 's2',
            month: '2026-10',
            state: IncomeReceiptState.skipped,
          ),
        ],
        currentUserId: V3MoneyFixture.viewerUserId,
        partnerUserId: V3MoneyFixture.partnerUserId,
        partnerLabel: 'Ancy',
      );
      expect(figs.incomeThisMonth, 320000.0);
      expect(figs.regularPay, 320000.0);
      expect(figs.countLine, '1 salary');
    });
  });

  // ===========================================================================
  // 3. PAYDAY WORDING & MONTH-END RULES (`V3.3b` item 3)
  // ===========================================================================
  group('3. Payday countdown & wording rules', () {
    test('handles same day, different days, Today, 1 day, expected money, and Add a date', () {
      final sYou1 = _mkMonthlyIncome(
        id: 's1',
        whoUserId: V3MoneyFixture.viewerUserId,
        dayOfMonth: 1,
      );
      final sAncy1 = _mkMonthlyIncome(
        id: 's2',
        whoUserId: V3MoneyFixture.partnerUserId,
        dayOfMonth: 1,
      );
      final amounts = <LocalIncomeAmount>[
        _mkAmount(incomeId: 's1', effectiveFrom: '2026-01-01', amount: 320000),
        _mkAmount(incomeId: 's2', effectiveFrom: '2026-01-01', amount: 190000),
      ];

      // Both on 1st, viewed on 21 Oct -> "Payday in 11 days".
      final sameDay = computePayday(
        today: DateTime(2026, 10, 21),
        incomes: <LocalIncome>[sYou1, sAncy1],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
        partnerUserId: V3MoneyFixture.partnerUserId,
        partnerLabel: 'Ancy',
      );
      expect(sameDay.kind, PaydayStatusKind.bothSameDay);
      expect(sameDay.label, 'Payday in');
      expect(sameDay.days, 11);
      expect(sameDay.valueLabel, '11 days');
      expect(sameDay.fullLabel, 'Payday in 11 days');

      // Both on 1st, viewed on 31 Oct -> singular "1 day".
      final oneDay = computePayday(
        today: DateTime(2026, 10, 31),
        incomes: <LocalIncome>[sYou1, sAncy1],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
        partnerUserId: V3MoneyFixture.partnerUserId,
        partnerLabel: 'Ancy',
      );
      expect(oneDay.fullLabel, 'Payday in 1 day');

      // Both on 1st, viewed on 1 Nov -> "Payday in · Today".
      final onPayday = computePayday(
        today: DateTime(2026, 11, 1),
        incomes: <LocalIncome>[sYou1, sAncy1],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
        partnerUserId: V3MoneyFixture.partnerUserId,
        partnerLabel: 'Ancy',
      );
      expect(onPayday.isToday, isTrue);
      expect(onPayday.valueLabel, 'Today');
      expect(onPayday.fullLabel, 'Payday in · Today');

      // Different days: You on 25th (4 days), Ancy on 1st (11 days) -> "Your pay in 4 days".
      final sYou25 = _mkMonthlyIncome(
        id: 's1',
        whoUserId: V3MoneyFixture.viewerUserId,
        dayOfMonth: 25,
      );
      final viewerFirst = computePayday(
        today: DateTime(2026, 10, 21),
        incomes: <LocalIncome>[sYou25, sAncy1],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
        partnerUserId: V3MoneyFixture.partnerUserId,
        partnerLabel: 'Ancy',
      );
      expect(viewerFirst.kind, PaydayStatusKind.viewerNext);
      expect(viewerFirst.label, 'Your pay in');
      expect(viewerFirst.fullLabel, 'Your pay in 4 days');

      // Different days: Ancy on 25th (4 days), You on 1st (11 days) -> "Ancy’s pay in 4 days".
      final sAncy25 = _mkMonthlyIncome(
        id: 's2',
        whoUserId: V3MoneyFixture.partnerUserId,
        dayOfMonth: 25,
      );
      final partnerFirst = computePayday(
        today: DateTime(2026, 10, 21),
        incomes: <LocalIncome>[sYou1, sAncy25],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
        partnerUserId: V3MoneyFixture.partnerUserId,
        partnerLabel: 'Ancy',
      );
      expect(partnerFirst.kind, PaydayStatusKind.partnerNext);
      expect(partnerFirst.label, 'Ancy’s pay in');
      expect(partnerFirst.fullLabel, 'Ancy’s pay in 4 days');

      // No salary, upcoming expected one-time money on 28 Oct -> "Expected in 7 days".
      final upcoming = V3MoneyFixtures.oneTimeIncomeOnly(
        upcomingExpectedDate: '2026-10-28',
      );
      final expPayday = upcoming.paydaySummary();
      expect(expPayday.kind, PaydayStatusKind.expectedMoney);
      expect(expPayday.label, 'Expected in');
      expect(expPayday.days, 7);
      expect(expPayday.fullLabel, 'Expected in 7 days');

      // No salary and no upcoming expected date -> "Next money · Add a date".
      final noDate = V3MoneyFixtures.oneTimeIncomeOnly().paydaySummary();
      expect(noDate.kind, PaydayStatusKind.noDate);
      expect(noDate.label, 'Next money');
      expect(noDate.valueLabel, 'Add a date');
      expect(noDate.fullLabel, 'Next money · Add a date');
      expect(noDate.hasDate, isFalse);
    });

    test('clamps payday on the 31st across February (28 & leap 29), 30-day April, and 31-day October', () {
      final s31 = _mkMonthlyIncome(id: 's31', dayOfMonth: 31);
      final amounts = <LocalIncomeAmount>[
        _mkAmount(incomeId: 's31', effectiveFrom: '2026-01-01', amount: 250000),
      ];

      // Non-leap February 2026: 20 Feb -> 28 Feb (8 days).
      final feb2026 = computePayday(
        today: DateTime(2026, 2, 20),
        incomes: <LocalIncome>[s31],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(feb2026.nextDate, DateTime.utc(2026, 2, 28));
      expect(feb2026.days, 8);
      expect(feb2026.fullLabel, 'Your pay in 8 days');

      // Leap February 2028: 20 Feb -> 29 Feb (9 days).
      final feb2028 = computePayday(
        today: DateTime(2028, 2, 20),
        incomes: <LocalIncome>[s31],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(feb2028.nextDate, DateTime.utc(2028, 2, 29));
      expect(feb2028.days, 9);
      expect(feb2028.fullLabel, 'Your pay in 9 days');

      // 30-day April 2026: 25 Apr -> 30 Apr (5 days).
      final apr2026 = computePayday(
        today: DateTime(2026, 4, 25),
        incomes: <LocalIncome>[s31],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(apr2026.nextDate, DateTime.utc(2026, 4, 30));
      expect(apr2026.days, 5);

      // 31-day October 2026: 25 Oct -> 31 Oct (6 days).
      final oct2026 = computePayday(
        today: DateTime(2026, 10, 25),
        incomes: <LocalIncome>[s31],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(oct2026.nextDate, DateTime.utc(2026, 10, 31));
      expect(oct2026.days, 6);
    });
  });

  // ===========================================================================
  // 4. MONEY OVERVIEW SPLIT (`V3.3b` item 4)
  // ===========================================================================
  group('4. Money overview split (Left, Saved, Others, Loans, Bills & Expenses)', () {
    test('orders slices Left -> Bills, excludes savings from Expenses, and allows negative Left', () {
      final split = computeMoneyOverviewSplit(
        incomeLanded: 550000,
        saved: 19000,
        others: 38420,
        loans: 139310,
        bills: 145907,
        hasSavedData: true,
      );

      expect(
        split.allSlices.map((s) => s.kind).toList(),
        <MoneyOverviewSliceKind>[
          MoneyOverviewSliceKind.left,
          MoneyOverviewSliceKind.saved,
          MoneyOverviewSliceKind.others,
          MoneyOverviewSliceKind.loans,
          MoneyOverviewSliceKind.bills,
        ],
      );
      expect(split.left, 207363.0);
      expect(split.expenses, 323637.0);
      expect(split.billsSharePercent, 45);
      expect(split.loansSharePercent, 43);
      expect(split.otherSharePercent, 12);
      expect(
        split.billsSharePercent +
            split.loansSharePercent +
            split.otherSharePercent,
        100,
      );

      // Increasing savings to ₹3,00,000 pushes `left` negative (`−₹73,637`)
      // while leaving `expenses` (`₹3,23,637`) and its shares completely unchanged.
      final negativeSplit = computeMoneyOverviewSplit(
        incomeLanded: 550000,
        saved: 300000,
        others: 38420,
        loans: 139310,
        bills: 145907,
        hasSavedData: true,
      );
      expect(negativeSplit.left, -73637.0);
      expect(negativeSplit.isLeftNegative, isTrue);
      expect(negativeSplit.formattedLeftFull(), '−₹73,637');
      expect(negativeSplit.expenses, 323637.0);
      expect(negativeSplit.billsSharePercent, 45);
      expect(negativeSplit.loansSharePercent, 43);
      expect(negativeSplit.otherSharePercent, 12);

      // V3SplitBarItem conversion uses WCAG-safe tokens.
      expect(negativeSplit.toVisibleSplitBarItems().length, 5);
    });
  });

  // ===========================================================================
  // 5. PAY PLAN (`V3.3b` item 5)
  // ===========================================================================
  group('5. Pay plan (Income & Give it a job)', () {
    test('clamps No job yet at zero and exposes positive overshoot when plan exceeds regular pay', () {
      // Overshoot case: regular pay ₹1,00,000 vs ₹3,35,217 planned (`incomeBelowBills`).
      final below = V3MoneyFixtures.incomeBelowBills().payPlanForMonth();
      expect(below.regularPay, 100000.0);
      expect(below.plannedTotal, 335217.0);
      expect(below.noJobYet, 0.0);
      expect(below.noJobYetSharePercent, 0);
      expect(below.noJobYetShareLabel, '0% of pay');
      expect(below.overshoot, 235217.0);
      expect(below.isOverPay, isTrue);
      expect(below.hasUnplannedPay, isFalse);

      // Over-budget fixture with ₹2,50,000 spend budget (`145907 + 139310 + 250000 = ₹5,35,217 > ₹5,10,000`).
      final overPlan = V3MoneyFixtures.overBudget(spendBudgetOverride: 250000)
          .payPlanForMonth();
      expect(overPlan.regularPay, 510000.0);
      expect(overPlan.plannedTotal, 535217.0);
      expect(overPlan.noJobYet, 0.0);
      expect(overPlan.overshoot, 25217.0);
      expect(overPlan.isOverPay, isTrue);

      // Give-it-a-job `+₹25K` extra allocation reduces `noJobYet` cleanly.
      final withExtra = computePayPlan(
        regularPay: 510000,
        bills: 145907,
        loans: 139310,
        spendBudget: 50000,
        savings: 19000,
        extraAllocatedPerMonth: 25000,
        hasSavingsData: true,
      );
      expect(withExtra.noJobYet, 130783.0);
      expect(withExtra.noJobYetShareLabel, '26% of pay');
      expect(withExtra.overshoot, 0.0);
    });

    test('integrates live with Drift AppDatabase, IncomeController (V3.3a), and BudgetMonthsController (V3.2a)', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const homeId = 'home-live-payplan';
      const viewerId = 'u-saba';
      const partnerId = 'u-ancy';
      final now = DateTime(2026, 10, 21, 18, 30);

      await db.into(db.localHomes).insert(
            LocalHomesCompanion.insert(
              id: homeId,
              name: 'Saba & Ancy',
              currency: const Value('INR'),
              createdBy: viewerId,
              createdAt: DateTime.utc(2026, 6, 1),
            ),
          );

      final fixture = V3MoneyFixtures.today();
      final container = ProviderContainer(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(db),
          coveEmitActionProvider.overrideWithValue(
            ({
              required String eventType,
              required Map<String, dynamic> payload,
              String? targetHomeId,
            }) async {},
          ),
          homeClockNowProvider.overrideWithValue(now),
          homeTimeZoneOffsetProvider.overrideWithValue(null),
          activeHomeIdProvider.overrideWith(() => _TestHomeIdNotifier(homeId)),
          activeHomeHasPartnerProvider.overrideWith(
            () => _TestHasPartnerNotifier(true),
          ),
          authProvider.overrideWith(
            () => _TestAuthNotifier(
              const CoveUser(
                id: viewerId,
                displayName: 'Saba',
                email: 'saba@cove.test',
              ),
            ),
          ),
          userProfileProvider.overrideWith(
            () => _TestUserProfileNotifier(fixture.viewerProfile),
          ),
          partnerProfileProvider.overrideWith(
            () => _TestPartnerProfileNotifier(
              fixture.partnerProfile.copyWith(userId: partnerId),
            ),
          ),
          monthlyBudgetProvider.overrideWith(_TestLegacyBudgetNotifier.new),
          activeHomeSubscriptionsProvider.overrideWithValue(
            AsyncData<List<LocalSubscription>>(fixture.subscriptions),
          ),
          activeHomeExpensesProvider.overrideWithValue(
            AsyncData<List<LocalExpense>>(fixture.expenses),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Keep stream providers subscribed while writing to Drift.
      final subIncomes = container.listen(activeHomeIncomesProvider, (_, _) {});
      final subAmounts =
          container.listen(activeHomeIncomeAmountsProvider, (_, _) {});
      final subReceipts =
          container.listen(activeHomeIncomeReceiptsProvider, (_, _) {});
      final subBudgets =
          container.listen(activeHomeBudgetMonthsProvider, (_, _) {});
      addTearDown(() {
        subIncomes.close();
        subAmounts.close();
        subReceipts.close();
        subBudgets.close();
      });

      final incomeCtrl = container.read(incomeControllerProvider);
      final budgetCtrl = container.read(budgetMonthsControllerProvider);

      await incomeCtrl.addMonthlyIncome(
        name: 'Salary',
        category: 'Salary',
        source: 'Studio Nine',
        amount: 320000,
        dayOfMonth: 1,
        markedHow: IncomeMarkedHow.auto,
        startsOn: '2026-06-01',
        whoUserId: viewerId,
      );
      await incomeCtrl.addMonthlyIncome(
        name: 'Salary',
        category: 'Salary',
        source: '',
        amount: 190000,
        dayOfMonth: 1,
        markedHow: IncomeMarkedHow.auto,
        startsOn: '2026-06-01',
        whoUserId: partnerId,
      );
      await budgetCtrl.setMonthBudget(month: '2026-10', total: 50000);

      // Let Drift broadcast streams deliver updates.
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final plan50k = container.read(v3CurrentMonthPayPlanProvider);
      expect(plan50k.regularPay, 510000.0);
      expect(plan50k.spendBudget, 50000.0);
      expect(plan50k.noJobYet, 174783.0);

      // Updating the current month's spend budget in V3.2a updates PayPlan immediately.
      await budgetCtrl.setMonthBudget(month: '2026-10', total: 65000);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final plan65k = container.read(v3CurrentMonthPayPlanProvider);
      expect(plan65k.spendBudget, 65000.0);
      expect(plan65k.noJobYet, 159783.0);
    });
  });

  // ===========================================================================
  // 6. MONEY LEFT FOR THE ADD KEYPAD (`V3.3b` item 6 — unused until `V3.3h`)
  // ===========================================================================
  group('6. Add keypad Money left & pending before->after pair', () {
    test('computes Money left and before->after pair across positive, zero, negative, and no-income cases', () {
      expect(
        computeMoneyLeft(
          incomeLanded: 550000,
          bills: 145907,
          emis: 139310,
          savings: 19000,
          spendsSoFar: 38420,
        ),
        207363.0,
      );

      final pending842 = computePendingMoneyLeftPair(
        incomeLanded: 550000,
        bills: 145907,
        emis: 139310,
        savings: 19000,
        spendsSoFar: 38420,
        pendingAmount: 842,
      );
      expect(pending842.hasIncome, isTrue);
      expect(pending842.before, 207363.0);
      expect(pending842.after, 206521.0);
      expect(pending842.formattedPair(), '₹2,07,363 → ₹2,06,521');

      final pendingZero = computePendingMoneyLeftPair(
        incomeLanded: 550000,
        bills: 145907,
        emis: 139310,
        savings: 19000,
        spendsSoFar: 38420,
        pendingAmount: 0,
      );
      expect(pendingZero.hasPendingAmount, isFalse);
      expect(pendingZero.formattedPair(), '₹2,07,363');

      // Crossing below zero formats `after` with true minus `U+2212` (`−`).
      final crossesZero = computePendingMoneyLeftPair(
        incomeLanded: 10000,
        bills: 5000,
        emis: 0,
        savings: 0,
        spendsSoFar: 4500,
        pendingAmount: 842,
      );
      expect(crossesZero.before, 500.0);
      expect(crossesZero.after, -342.0);
      expect(crossesZero.isAfterNegative, isTrue);
      expect(crossesZero.formattedPair(), '₹500 → −₹342');

      // No landed income -> `hasIncome == false`.
      final noInc = computePendingMoneyLeftPair(
        incomeLanded: 0,
        bills: 145907,
        emis: 139310,
        savings: 0,
        spendsSoFar: 38420,
        pendingAmount: 500,
      );
      expect(noInc.hasIncome, isFalse);
    });

    test('remains unused in lib/v3/add/ until V3.3h switches it on', () {
      final addDir = Directory('lib/v3/add');
      expect(addDir.existsSync(), isTrue);
      for (final entity in addDir.listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          final src = entity.readAsStringSync();
          expect(
            src.contains('money_providers.dart') ||
                src.contains('v3_money.dart') ||
                src.contains('v3KeypadMoneyLeft'),
            isFalse,
            reason:
                '${entity.path} must not wire Money left until V3.3h switches it on',
          );
        }
      }
    });
  });

  // ===========================================================================
  // 7. ALL 10 FIXTURES (`V3.3b` item 7; Rule 5)
  // ===========================================================================
  group('7. Five canonical states + five income edge-case fixtures', () {
    test('all 5 canonical states and all 10 fixtures resolve deterministically through Riverpod', () {
      expect(V3MoneyFixtures.allFiveStates().length, 5);
      final allTen = V3MoneyFixtures.allTenFixtures();
      expect(allTen.length, 10);

      for (final fixture in allTen) {
        final container = ProviderContainer(
          overrides: fixture.providerOverrides(),
        );
        addTearDown(container.dispose);

        final income = container.read(v3CurrentMonthIncomeFiguresProvider);
        final payday = container.read(v3PaydayProvider);
        final overview = container.read(v3CurrentMonthOverviewSplitProvider);
        final plan = container.read(v3CurrentMonthPayPlanProvider);
        final keypadLeft = container.read(v3KeypadMoneyLeftProvider);

        expect(overview.left, keypadLeft);
        expect(plan.noJobYet, greaterThanOrEqualTo(0.0));
        expect(payday.fullLabel, isNotEmpty);
        if (overview.expenses > 0) {
          expect(
            overview.billsSharePercent +
                overview.loansSharePercent +
                overview.otherSharePercent,
            100,
          );
        } else {
          expect(
            overview.billsSharePercent +
                overview.loansSharePercent +
                overview.otherSharePercent,
            0,
          );
        }
        expect(income.month, fixture.activeMonth);
      }
    });

    test('verifies exact numbers on each of the 10 fixtures', () {
      // 1. Today
      final today = V3MoneyFixtures.today();
      expect(today.incomeFiguresForMonth().incomeThisMonth, 550000.0);
      expect(today.incomeFiguresForMonth().regularPay, 510000.0);
      expect(today.paydaySummary().fullLabel, 'Payday in 11 days');
      expect(today.overviewSplitForMonth().expenses, 323637.0);

      // 2. Day one
      final dayOne = V3MoneyFixtures.dayOne();
      expect(dayOne.incomeFiguresForMonth().incomeThisMonth, 0.0);
      expect(dayOne.incomeFiguresForMonth().regularPay, 0.0);
      expect(dayOne.incomeFiguresForMonth().countLine, 'Nothing in yet');
      expect(dayOne.paydaySummary().fullLabel, 'Next money · Add a date');
      expect(dayOne.overviewSplitForMonth().expenses, 0.0);
      expect(dayOne.overviewSplitForMonth().left, 0.0);
      expect(dayOne.payPlanForMonth().noJobYet, 0.0);

      // 3. Missed a payment (26 Oct: Wedding loan overdue, all bills paid, spends ₹47,961)
      final missed = V3MoneyFixtures.missedPayment();
      expect(missed.billsForMonth().isAllPaid, isTrue);
      expect(missed.paydaySummary().fullLabel, 'Payday in 6 days');
      expect(missed.overviewSplitForMonth().expenses, 333178.0);
      expect(missed.overviewSplitForMonth().left, 216822.0);

      // 4. Over budget (30 Oct: spends ₹52,340 > ₹50,000, payday in 2 days)
      final over = V3MoneyFixtures.overBudget();
      expect(over.spendTotalsForMonth().overBy, 2340.0);
      expect(over.paydaySummary().fullLabel, 'Payday in 2 days');
      expect(over.overviewSplitForMonth().expenses, 337557.0);
      expect(over.overviewSplitForMonth().left, 212443.0);

      // 5. Month end (1 Nov: 2 salaries auto-landed = ₹5,10,000, Payday Today, Oct preserved)
      final monthEnd = V3MoneyFixtures.monthEnd();
      expect(
        monthEnd.incomeFiguresForMonth(month: '2026-11').incomeThisMonth,
        510000.0,
      );
      expect(
        monthEnd.incomeFiguresForMonth(month: '2026-11').countLine,
        '2 salaries',
      );
      expect(
        monthEnd.incomeFiguresForMonth(month: '2026-10').incomeThisMonth,
        550000.0,
      );
      expect(monthEnd.paydaySummary().fullLabel, 'Payday in · Today');

      // 6. No income at all
      final noInc = V3MoneyFixtures.noIncomeAtAll();
      expect(noInc.incomeFiguresForMonth().incomeThisMonth, 0.0);
      expect(noInc.paydaySummary().fullLabel, 'Next money · Add a date');
      expect(noInc.overviewSplitForMonth().left, -323637.0);
      expect(noInc.payPlanForMonth().noJobYet, 0.0);
      expect(noInc.payPlanForMonth().overshoot, 335217.0);

      // 7. One salary only
      final oneSal = V3MoneyFixtures.oneSalaryOnly();
      expect(oneSal.incomeFiguresForMonth().incomeThisMonth, 320000.0);
      expect(oneSal.incomeFiguresForMonth().regularPay, 320000.0);
      expect(oneSal.incomeFiguresForMonth().countLine, '1 salary');
      expect(oneSal.paydaySummary().fullLabel, 'Your pay in 11 days');

      // 8. A raise from a date (₹3,20,000 in Oct -> ₹3,40,000 from 1 Nov 2026)
      final raise = V3MoneyFixtures.raiseFromDate();
      expect(raise.incomeFiguresForMonth(month: '2026-10').regularPay, 510000.0);
      expect(
        raise.incomeFiguresForMonth(month: '2026-10').incomeThisMonth,
        550000.0,
      );
      expect(raise.incomeFiguresForMonth(month: '2026-11').regularPay, 530000.0);
      expect(raise.payPlanForMonth(month: '2026-10').noJobYet, 174783.0);
      expect(raise.payPlanForMonth(month: '2026-11').noJobYet, 194783.0);

      // 9. One-time income only
      final oneTime = V3MoneyFixtures.oneTimeIncomeOnly();
      expect(oneTime.incomeFiguresForMonth().incomeThisMonth, 40000.0);
      expect(oneTime.incomeFiguresForMonth().regularPay, 0.0);
      expect(oneTime.incomeFiguresForMonth().countLine, '1 freelance job');
      expect(oneTime.payPlanForMonth().noJobYet, 0.0);
      expect(oneTime.payPlanForMonth().overshoot, 335217.0);

      // 10. Income below bills
      final belowBills = V3MoneyFixtures.incomeBelowBills();
      expect(belowBills.incomeFiguresForMonth().incomeThisMonth, 100000.0);
      expect(belowBills.billsForMonth().total, 145907.0);
      expect(belowBills.overviewSplitForMonth().left, -223637.0);
      expect(belowBills.overviewSplitForMonth().formattedLeftCompact(), '−₹2.24L');
      expect(belowBills.payPlanForMonth().noJobYet, 0.0);
      expect(belowBills.payPlanForMonth().overshoot, 235217.0);
    });
  });

  // ===========================================================================
  // 8. MANDATORY EDGE CASES (`V3.3b` item 8 & V3.0b CoveAmount formatting)
  // ===========================================================================
  group('8. Mandatory edge cases (paise, mid-month start, no landed income, Feb, stopped, largest-remainder)', () {
    test('paise precision across income, overview split, pay plan, keypad, and CoveAmount', () async {
      final s1 = _mkMonthlyIncome(id: 'p1', dayOfMonth: 1);
      final s2 = _mkMonthlyIncome(
        id: 'p2',
        whoUserId: V3MoneyFixture.partnerUserId,
        dayOfMonth: 1,
      );
      final g1 = _mkOneTimeIncome(id: 'p3', receivedOn: '2026-10-10');
      final figs = computeMonthIncomeFigures(
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        incomes: <LocalIncome>[s1, s2, g1],
        amounts: <LocalIncomeAmount>[
          _mkAmount(
            incomeId: 'p1',
            effectiveFrom: '2026-01-01',
            amount: 320000.50,
          ),
          _mkAmount(
            incomeId: 'p2',
            effectiveFrom: '2026-01-01',
            amount: 190000.25,
          ),
          _mkAmount(
            incomeId: 'p3',
            effectiveFrom: '2026-10-10',
            amount: 40000.35,
          ),
        ],
        currentUserId: V3MoneyFixture.viewerUserId,
        partnerUserId: V3MoneyFixture.partnerUserId,
        partnerLabel: 'Ancy',
      );
      expect(figs.incomeThisMonth, 550001.10);
      expect(figs.regularPay, 510000.75);

      // 0.1 + 0.2 IEEE-754 trap check (`0.10 + 0.20 == 0.30` exact).
      final trapLeft = computeMoneyLeft(
        incomeLanded: 100.30,
        bills: 0.10,
        emis: 0.20,
        savings: 0.0,
        spendsSoFar: 0.0,
      );
      expect(trapLeft, 100.0);

      final split = computeMoneyOverviewSplit(
        incomeLanded: figs.incomeThisMonth,
        saved: 19000.05,
        others: 38420.40,
        loans: 139310.20,
        bills: 145907.15,
        hasSavedData: true,
      );
      expect(split.left, 207363.30);
      expect(split.expenses, 323637.75);
      expect(split.formattedLeftFull(), '₹2,07,363.30');

      final pair = computePendingMoneyLeftPair(
        incomeLanded: figs.incomeThisMonth,
        bills: 145907.15,
        emis: 139310.20,
        savings: 19000.05,
        spendsSoFar: 38420.40,
        pendingAmount: 842.55,
      );
      expect(pair.after, 206520.75);
      expect(pair.formattedPair(), '₹2,07,363.30 → ₹2,06,520.75');
    });

    testWidgets('CoveAmount from V3.0b renders negative Money left with U+2212 and clean paise', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CoveAmount(
              amount: -223637.50,
              style: V3Text.monoHero,
            ),
          ),
        ),
      );
      expect(find.bySemanticsLabel('−₹2,23,637.50'), findsOneWidget);
    });

    test('salary starting mid-month respects payday vs startsOn boundary', () {
      // Case A: starts 15 Oct, paid on the 1st -> first payday is 1 Nov (inactive in Oct).
      final midStartsDay1 = _mkMonthlyIncome(
        id: 'm1',
        dayOfMonth: 1,
        startsOn: '2026-10-15',
      );
      final octDay1 = computeMonthIncomeFigures(
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        incomes: <LocalIncome>[midStartsDay1],
        amounts: <LocalIncomeAmount>[
          _mkAmount(incomeId: 'm1', effectiveFrom: '2026-10-15', amount: 300000),
        ],
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(octDay1.incomeThisMonth, 0.0);
      expect(octDay1.regularPay, 0.0);
      expect(octDay1.countLine, 'Nothing in yet');

      final novDay1 = computeMonthIncomeFigures(
        month: '2026-11',
        today: DateTime(2026, 11, 1),
        incomes: <LocalIncome>[midStartsDay1],
        amounts: <LocalIncomeAmount>[
          _mkAmount(incomeId: 'm1', effectiveFrom: '2026-10-15', amount: 300000),
        ],
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(novDay1.incomeThisMonth, 300000.0);
      expect(novDay1.regularPay, 300000.0);

      // Case B: starts 15 Oct, paid on the 25th -> active in Oct (expected on 21 Oct, landed on 25 Oct).
      final midStartsDay25 = _mkMonthlyIncome(
        id: 'm2',
        dayOfMonth: 25,
        startsOn: '2026-10-15',
      );
      final octBeforePayday = computeMonthIncomeFigures(
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        incomes: <LocalIncome>[midStartsDay25],
        amounts: <LocalIncomeAmount>[
          _mkAmount(incomeId: 'm2', effectiveFrom: '2026-10-15', amount: 300000),
        ],
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(octBeforePayday.incomeThisMonth, 0.0);
      expect(octBeforePayday.expectedThisMonth, 300000.0);
      expect(octBeforePayday.regularPay, 300000.0);
      expect(octBeforePayday.countLine, '1 on the way');

      final octOnPayday = computeMonthIncomeFigures(
        month: '2026-10',
        today: DateTime(2026, 10, 25),
        incomes: <LocalIncome>[midStartsDay25],
        amounts: <LocalIncomeAmount>[
          _mkAmount(incomeId: 'm2', effectiveFrom: '2026-10-15', amount: 300000),
        ],
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(octOnPayday.incomeThisMonth, 300000.0);
      expect(octOnPayday.expectedThisMonth, 0.0);
      expect(octOnPayday.countLine, '1 salary');
    });

    test('month with no landed income keeps incomeThisMonth at 0 while preserving regularPay', () {
      final manualSalary = _mkMonthlyIncome(
        id: 'man1',
        dayOfMonth: 1,
        markedHow: IncomeMarkedHow.manual,
      );
      final figs = computeMonthIncomeFigures(
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        incomes: <LocalIncome>[manualSalary],
        amounts: <LocalIncomeAmount>[
          _mkAmount(
            incomeId: 'man1',
            effectiveFrom: '2026-01-01',
            amount: 320000,
          ),
        ],
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(figs.hasLandedIncome, isFalse);
      expect(figs.incomeThisMonth, 0.0);
      expect(figs.expectedThisMonth, 320000.0);
      expect(figs.regularPay, 320000.0);
      expect(figs.countLine, '1 on the way');

      // Overview split uses landed income (0), while PayPlan uses regularPay (3,20,000).
      final overview = computeMoneyOverviewSplit(
        incomeLanded: figs.incomeThisMonth,
        saved: 0,
        others: 10000,
        loans: 0,
        bills: 40000,
      );
      expect(overview.left, -50000.0);

      final plan = computePayPlan(
        regularPay: figs.regularPay,
        bills: 40000,
        loans: 0,
        spendBudget: 50000,
        savings: 0,
      );
      expect(plan.noJobYet, 230000.0);
    });

    test('February (non-leap 2026 and leap 2028) lands dayOfMonth 29/30/31 on 28 Feb and 29 Feb', () {
      final s31 = _mkMonthlyIncome(
        id: 'feb31',
        dayOfMonth: 31,
        startsOn: '2026-01-01',
      );
      final amounts = <LocalIncomeAmount>[
        _mkAmount(
          incomeId: 'feb31',
          effectiveFrom: '2026-01-01',
          amount: 200000,
        ),
      ];

      // 27 Feb 2026: not landed yet; 28 Feb 2026: landed!
      final feb27NonLeap = computeMonthIncomeFigures(
        month: '2026-02',
        today: DateTime(2026, 2, 27),
        incomes: <LocalIncome>[s31],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(feb27NonLeap.incomeThisMonth, 0.0);
      expect(feb27NonLeap.expectedThisMonth, 200000.0);

      final feb28NonLeap = computeMonthIncomeFigures(
        month: '2026-02',
        today: DateTime(2026, 2, 28),
        incomes: <LocalIncome>[s31],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(feb28NonLeap.incomeThisMonth, 200000.0);
      expect(feb28NonLeap.landedItems.single.subtitleLabel, startsWith('28 Feb'));

      // Leap year 2028: 28 Feb 2028 is STILL expected (`dayOfMonth = 31` -> `29 Feb 2028`), lands on 29 Feb!
      final feb28Leap = computeMonthIncomeFigures(
        month: '2028-02',
        today: DateTime(2028, 2, 28),
        incomes: <LocalIncome>[s31],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(feb28Leap.incomeThisMonth, 0.0);
      expect(feb28Leap.expectedThisMonth, 200000.0);

      final feb29Leap = computeMonthIncomeFigures(
        month: '2028-02',
        today: DateTime(2028, 2, 29),
        incomes: <LocalIncome>[s31],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(feb29Leap.incomeThisMonth, 200000.0);
      expect(feb29Leap.landedItems.single.subtitleLabel, startsWith('29 Feb'));
    });

    test('stopped salary preserves history before stoppedOn and excludes stopped month onwards', () {
      final stoppedSal = _mkMonthlyIncome(
        id: 'stop1',
        dayOfMonth: 1,
        startsOn: '2026-06-01',
        stoppedOn: '2026-10-01',
      );
      final amounts = <LocalIncomeAmount>[
        _mkAmount(
          incomeId: 'stop1',
          effectiveFrom: '2026-06-01',
          amount: 320000,
        ),
      ];

      final sept = computeMonthIncomeFigures(
        month: '2026-09',
        today: DateTime(2026, 10, 21),
        incomes: <LocalIncome>[stoppedSal],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(sept.incomeThisMonth, 320000.0);
      expect(sept.regularPay, 320000.0);

      final oct = computeMonthIncomeFigures(
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        incomes: <LocalIncome>[stoppedSal],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(oct.incomeThisMonth, 0.0);
      expect(oct.regularPay, 0.0);
      expect(oct.countLine, 'Nothing in yet');

      final pd = computePayday(
        today: DateTime(2026, 10, 21),
        incomes: <LocalIncome>[stoppedSal],
        amounts: amounts,
        currentUserId: V3MoneyFixture.viewerUserId,
      );
      expect(pd.kind, PaydayStatusKind.noDate);
      expect(pd.fullLabel, 'Next money · Add a date');
    });

    test('largest-remainder shares always sum to 100 across tie and fractional cases', () {
      // 3-way tie (`100 / 3 = 33.33%` each -> `34 + 33 + 33 = 100`).
      final equalOverview = computeMoneyOverviewSplit(
        incomeLanded: 1000,
        saved: 0,
        others: 100,
        loans: 100,
        bills: 100,
      );
      expect(
        <int>[
          equalOverview.billsSharePercent,
          equalOverview.loansSharePercent,
          equalOverview.otherSharePercent,
        ],
        <int>[34, 33, 33],
      );
      expect(
        equalOverview.billsSharePercent +
            equalOverview.loansSharePercent +
            equalOverview.otherSharePercent,
        100,
      );

      // 5-way PayPlan fractional vectors must always sum to 100 when within regularPay.
      const vectors = <(double, double, double, double, double)>[
        (510000, 145907, 139310, 50000, 19000),
        (300000, 100000, 100000, 50000, 25000),
        (100000, 33333, 33333, 16667, 8333),
        (77777.77, 11111.11, 22222.22, 15555.55, 9999.99),
      ];
      for (final (pay, b, l, sb, sav) in vectors) {
        final p = computePayPlan(
          regularPay: pay,
          bills: b,
          loans: l,
          spendBudget: sb,
          savings: sav,
          hasSavingsData: true,
        );
        final sum = p.noJobYetSharePercent +
            p.savingsSharePercent +
            p.spendBudgetSharePercent +
            p.loansSharePercent +
            p.billsSharePercent;
        expect(sum, 100);
      }
    });
  });
}
