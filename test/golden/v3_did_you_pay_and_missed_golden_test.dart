import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

Widget _loanSheetBackdropHost(Widget sheet) {
  return Stack(
    fit: StackFit.expand,
    children: [
      const IgnorePointer(
        child: V3LoanPage(
          subscriptionId: 'e1',
          isDebugBuildOverride: false,
        ),
      ),
      const ColoredBox(color: V3Colors.scrim),
      Align(
        alignment: Alignment.bottomCenter,
        child: Builder(
          builder: (context) => ConstrainedBox(
            constraints: CoveMaxWidth.constraintsFor(context),
            child: sheet,
          ),
        ),
      ),
    ],
  );
}

V3CommitmentFixture _missedBillFixture() {
  final base = V3CommitmentFixtures.today();
  final carInsurance = LocalSubscription(
    id: 'b_car_ins',
    homeId: base.home.id,
    name: 'Car insurance',
    amount: 3600.0,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: DateTime(2026, 10, 20),
    category: 'Insurance',
    isActive: true,
    isPrivate: false,
    kind: CommitmentKind.bill.wireValue,
    dueDay: 20,
    markedHow: CommitmentMarkedHow.manual.wireValue,
    whoPays: CommitmentWhoPays.you.wireValue,
    remindDaysBefore: 1,
    createdBy: base.authUser.id,
    createdAt: DateTime(2026, 1, 5),
  );
  return V3CommitmentFixture(
    scenario: V3CommitmentScenario.missedPayment,
    now: base.now, // Wed 21 Oct 2026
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
      carInsurance,
    ],
    payments: base.payments,
    incomes: base.incomes,
    incomeAmounts: base.incomeAmounts,
    incomeReceipts: base.incomeReceipts,
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3SelectedLoanSortNotifier.resetTestState();
    V3SelectedLoanPlanStrategyNotifier.resetTestState();
  });

  testWidgets(
      '1. Did you pay it sheet (486:21167 — Wedding loan missed) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.missedPayment();
    final weddingLoan = fixture.subscriptions.firstWhere((s) => s.id == 'e1');

    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_sheet_did_you_pay_it',
      _loanSheetBackdropHost(
        V3DidYouPaySheet(subscription: weddingLoan),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Did you pay it sheet — Paid a different amount expanded at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.missedPayment();
    final weddingLoan = fixture.subscriptions.firstWhere((s) => s.id == 'e1');

    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_sheet_did_you_pay_different_amount',
      _loanSheetBackdropHost(
        V3DidYouPaySheet(
          subscription: weddingLoan,
          initialDifferentAmountExpanded: true,
          initialCustomAmountText: '26000',
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3. Bills page — missed by-you bill on top ("Missed ₹3,600 for Car insurance") at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = _missedBillFixture();

    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_missed_bill_on_top',
      const V3BillsPage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
