// V3.16f fixtures shared by the Income tests and goldens: Today with the
// freelance money still on the way (692:15224), and Today with Ancy's
// salary skipped for October.
import 'package:cove/sync/db/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/savings/v3_savings.dart'
    show V3SavingsFixtures, V3ComingUpSummary, v3ComingUpSummaryProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

V3MoneyFixture _copy(
  V3MoneyFixture base, {
  List<LocalIncome>? incomes,
  List<LocalIncomeReceipt>? receipts,
}) =>
    V3MoneyFixture(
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
      subscriptions: base.subscriptions,
      incomes: incomes ?? base.incomes,
      incomeAmounts: base.incomeAmounts,
      incomeReceipts: receipts ?? base.incomeReceipts,
    );

/// Today (Wed 21 Oct) with "Logo for Ria’s café" expected on 28 Oct.
V3MoneyFixture onTheWayFixture() {
  final base = V3IncomeFixtures.today();
  return _copy(
    base,
    incomes: [
      for (final i in base.incomes)
        i.id == 'i3' ? i.copyWith(receivedOn: const Value('2026-10-28')) : i,
    ],
  );
}

/// Today with Ancy's salary (`i2`) skipped for October.
V3MoneyFixture skippedSalaryFixture() {
  final base = V3IncomeFixtures.today();
  return _copy(
    base,
    receipts: [
      LocalIncomeReceipt(
        incomeId: 'i2',
        month: '2026-10',
        state: IncomeReceiptState.skipped.wireValue,
        landedOn: null,
        amount: null,
        markedBy: V3MoneyFixture.viewerUserId,
        updatedAt: DateTime.utc(2026, 10, 21, 4),
      ),
    ],
  );
}

/// This month's SIPs from the Savings Today fixture, for Skip a SIP.
V3ComingUpSummary savingsComingUp() {
  final c = ProviderContainer(
    overrides: V3SavingsFixtures.today().providerOverrides(),
  );
  try {
    return c.read(v3ComingUpSummaryProvider);
  } finally {
    c.dispose();
  }
}
