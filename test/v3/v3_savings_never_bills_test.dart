// V3.6i item 7: savings commitments (SIPs) never appear in Bills,
// Subscriptions or Loans, before or after Savings switched on. Runs over the
// three fixture rows: Emergency SIP (sav_1), Nifty 50 Mutual Fund (sav_2) and
// Gold SIP (sav_3), both as plain v2 savings commitments and as configured
// V3.6a SIPs with plans, goals, auto-debit and an account.

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/bills_maths.dart';
import 'package:cove/v3/commitments/commitment_backfill.dart';
import 'package:cove/v3/commitments/commitment_data.dart';
import 'package:cove/v3/commitments/commitment_fixtures.dart';
import 'package:cove/v3/commitments/commitment_providers.dart';
import 'package:cove/v3/home/v3_home_data.dart' show v3FilteredSubscriptionsProvider;
import 'package:cove/v3/commitments/commitment_sources.dart';
import 'package:cove/v3/commitments/loans_maths.dart';
import 'package:cove/v3/income/v3_give_it_a_job_sheet.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/savings/saving_fixtures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _sipIds = <String>{'sav_1', 'sav_2', 'sav_3'};
const _sipNames = <String>{
  'Emergency SIP',
  'Nifty 50 Mutual Fund',
  'Gold SIP',
};

void _expectNoSipItems(BillsOverviewSummary bills, String reason) {
  final items = <BillMonthItem>[
    ...bills.stillToGoGroups.expand((g) => g.items),
    ...bills.paidGroups.expand((g) => g.items),
  ];
  expect(items, isNotEmpty, reason: reason);
  for (final item in items) {
    expect(_sipIds.contains(item.subscription.id), isFalse, reason: reason);
    expect(_sipNames.contains(item.subscription.name), isFalse, reason: reason);
  }
}

void _expectNoSipLoans(LoansOverviewSummary loans, String reason) {
  for (final l in <LoanSummaryItem>[...loans.runningLoans, ...loans.closedLoans]) {
    expect(_sipIds.contains(l.subscription.id), isFalse, reason: reason);
  }
}

void main() {
  final withSips = V3CommitmentFixtures.today();
  final withoutSips = V3CommitmentFixtures.today(includeSavingsCommitments: false);
  final configured = V3SavingsFixtures.forScenario(V3SavingsScenario.today);
  final creator = withSips.home.createdBy;

  List<LocalSubscription> sipRows(Iterable<LocalSubscription> subs) =>
      subs.where((s) => _sipIds.contains(s.id)).toList(growable: false);

  test('the three fixture rows exist and resolve to no commitment kind', () {
    for (final subs in <List<LocalSubscription>>[
      withSips.subscriptions,
      configured.subscriptions,
    ]) {
      final rows = sipRows(subs);
      expect(rows.map((s) => s.name).toSet(), _sipNames);
      for (final s in rows) {
        expect(
          resolveEffectiveCommitmentKind(s, homeCreatorId: creator),
          isNull,
          reason: s.name,
        );
      }
    }
    // The configured SIPs are auto-debit or by-you with an account, which is
    // exactly what would make a bill count; they still have no kind.
    final configuredRows = sipRows(configured.subscriptions);
    expect(configuredRows.where((s) => s.markedHow == 'auto'), hasLength(2));
    expect(configuredRows.every((s) => s.accountRef != null), isTrue);
  });

  test('Bills (All, Monthly bills, Subscriptions) never list a SIP and keep the same totals', () {
    for (final month in <String>['2026-10', '2026-11']) {
      for (final tab in BillsTabFilter.values) {
        BillsOverviewSummary bills(Iterable<LocalSubscription> subs,
                Iterable<LocalCommitmentPayment> payments) =>
            computeBillsOverview(
              subscriptions: subs,
              payments: payments,
              month: month,
              now: withSips.now,
              tab: tab,
              homeCreatorId: creator,
            );
        final base = bills(withoutSips.subscriptions, withoutSips.payments);
        final legacy = bills(withSips.subscriptions, withSips.payments);
        final v36 = bills(configured.subscriptions, configured.payments);
        _expectNoSipItems(legacy, '$month $tab legacy');
        _expectNoSipItems(v36, '$month $tab configured');
        for (final s in <BillsOverviewSummary>[legacy, v36]) {
          expect(s.totalThisMonth, base.totalThisMonth, reason: '$month $tab');
          expect(s.leftThisMonth, base.leftThisMonth, reason: '$month $tab');
          expect(s.scheduledCount, base.scheduledCount, reason: '$month $tab');
          expect(s.billsPerMonth, base.billsPerMonth, reason: '$month $tab');
        }
      }
    }
  });

  test('Loans never list a SIP and keep the same EMIs and balances', () {
    LoansOverviewSummary loans(Iterable<LocalSubscription> subs,
            Iterable<LocalCommitmentPayment> payments) =>
        computeLoansOverview(
          subscriptions: subs,
          payments: payments,
          now: withSips.now,
          homeCreatorId: creator,
        );
    final base = loans(withoutSips.subscriptions, withoutSips.payments);
    for (final s in <LoansOverviewSummary>[
      loans(withSips.subscriptions, withSips.payments),
      loans(configured.subscriptions, configured.payments),
    ]) {
      _expectNoSipLoans(s, 'loans');
      expect(s.activeLoanCount, base.activeLoanCount);
      expect(s.monthlyEmis, base.monthlyEmis);
      expect(s.leftToPay, base.leftToPay);
    }
  });

  test('Money bills and loans sources ignore SIPs in every month', () {
    for (final month in <String>['2026-09', '2026-10', '2026-11']) {
      final baseBills = V3CommitmentsBillsSource(
        subscriptions: withoutSips.subscriptions,
        payments: withoutSips.payments,
        homeCreatorId: creator,
      ).billsForMonth(month: month, now: withSips.now);
      final baseLoans = V3CommitmentsLoansSource(
        subscriptions: withoutSips.subscriptions,
        payments: withoutSips.payments,
        homeCreatorId: creator,
      ).loansForMonth(month: month, now: withSips.now);
      for (final f in <(List<LocalSubscription>, List<LocalCommitmentPayment>)>[
        (withSips.subscriptions, withSips.payments),
        (configured.subscriptions, configured.payments),
      ]) {
        final b = V3CommitmentsBillsSource(
          subscriptions: f.$1,
          payments: f.$2,
          homeCreatorId: creator,
        ).billsForMonth(month: month, now: withSips.now);
        final l = V3CommitmentsLoansSource(
          subscriptions: f.$1,
          payments: f.$2,
          homeCreatorId: creator,
        ).loansForMonth(month: month, now: withSips.now);
        expect(b, baseBills, reason: 'bills $month');
        expect(l.emisPerMonth, baseLoans.emisPerMonth, reason: 'loans $month');
        expect(l.activeLoanCount, baseLoans.activeLoanCount);
        expect(l.remainingBalance, baseLoans.remainingBalance);
      }
    }
  });

  test('Give it a job: Bills and Loans rows never carry a SIP; savings is its own row', () {
    const month = '2026-11';
    final baseContainer = ProviderContainer(
      overrides: withoutSips.providerOverrides(),
    );
    addTearDown(baseContainer.dispose);
    final container = ProviderContainer(
      overrides: configured.providerOverrides(),
    );
    addTearDown(container.dispose);

    final baseRows = buildGiveItAJobBreakdownRows(
      month: month,
      payPlan: baseContainer.read(v3PayPlanForMonthProvider(month)),
      savingsSnapshot: baseContainer.read(v3MoneySavingsForMonthProvider(month)),
      loansSnapshot: baseContainer.read(v3MoneyLoansForMonthProvider(month)),
      billsSnapshot: baseContainer.read(v3MoneyBillsForMonthProvider(month)),
    );
    final rows = buildGiveItAJobBreakdownRows(
      month: month,
      payPlan: container.read(v3PayPlanForMonthProvider(month)),
      savingsSnapshot: container.read(v3MoneySavingsForMonthProvider(month)),
      loansSnapshot: container.read(v3MoneyLoansForMonthProvider(month)),
      billsSnapshot: container.read(v3MoneyBillsForMonthProvider(month)),
    );

    GiveItAJobBreakdownRow row(List<GiveItAJobBreakdownRow> rs, String t) =>
        rs.singleWhere((r) => r.title == t);
    for (final title in <String>['Loans', 'Bills']) {
      expect(row(rows, title).amount, row(baseRows, title).amount, reason: title);
      expect(row(rows, title).subtitle, row(baseRows, title).subtitle,
          reason: title);
    }
    expect(row(rows, 'Bills').subtitle, '22 bills');
    expect(row(rows, 'Loans').subtitle, '19 EMIs');
    expect(rows.any((r) => r.title == 'Savings'), isTrue);

    // The Bills and Loans pages' providers read the same way.
    _expectNoSipLoans(container.read(v3LoansOverviewProvider), 'provider');
    expect(
      container
          .read(v3FilteredSubscriptionsProvider)
          .where((s) => _sipIds.contains(s.id))
          .every(
            (s) =>
                resolveEffectiveCommitmentKind(s, homeCreatorId: creator) ==
                null,
          ),
      isTrue,
    );
    expect(CommitmentKind.tryFromWire(null), isNull);
  });
}
