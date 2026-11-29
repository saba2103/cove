import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_sources.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
  });

  testWidgets(
      '1. Close early, 3 picked (486:19439) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_close_early_3_picked',
      const V3CloseEarlyPage(),
      overrides: fixture.providerOverrides(
        loanSort: LoanSortMode.byWho,
        closeEarlyPickedIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
      ),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Mark 3 as closed sheet (486:19665) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    final running = fixture.loansOverview().runningLoans;
    final picked = running
        .where(
          (l) => V3CommitmentFixture.defaultCloseEarlyPickedIds.contains(
            l.subscription.id,
          ),
        )
        .toList(growable: false);
    await v3ScreenGoldenMatrix(
      tester,
      'v3_mark_3_as_closed_sheet',
      V3MarkLoansClosedSheet(pickedLoans: picked),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      wrap: (child) => Align(
        alignment: Alignment.bottomCenter,
        child: child,
      ),
    );
  });

  testWidgets(
      '3. Loans after closing 3 (486:19708) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.loanClosedEarly();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_after_closing_3',
      const V3AllLoansPage(),
      overrides: fixture.providerOverrides(
        loanSort: LoanSortMode.byWho,
        justClosedNotice: V3JustClosedLoansBannerEntry(
          notice: JustClosedLoansNotice(
            closedIds: const <String>['e7', 'e9', 'e13'],
            closedNames: const <String>[
              'iPhone EMI',
              'Sofa EMI',
              'Watch EMI',
            ],
            freedMonthlyAmount: 12000,
            closedOn: DateTime(2026, 10, 21),
          ),
          onUndo: () async {},
        ),
      ),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '4. Loan closed, a whole page (486:21137) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    // The frame's loan paid its 12th of 12 EMIs; every other figure comes
    // from the same maths the presenter uses.
    final data = LoanClosedCelebrationData(
      closedLoanId: 'e10',
      closedLoanName: 'AC instalment',
      allBatchClosedIds: const <String>['e10'],
      closedMonth: '2026-12',
      paidInstallments: 12,
      totalInstallments: 12,
      freedMonthlyEmi: 3974,
      batchFreedMonthlyEmi: 3974,
      nextLoanId: 'e15',
      nextLoanName: 'Merchant loan',
      nextLoanMonthsSooner: 3,
      remainingLoanCount: 18,
    );
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loan_closed_celebration',
      V3LoanClosedCelebrationPage(data: data),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '5. Loan-free celebration without goals (Phase 4) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loan_free_celebration',
      const V3LoanFreeCelebrationPage(
        data: LoanFreeCelebrationData(
          milestoneKey: 'golden_loan_free',
          closedMonth: '2029-08',
          totalLoansPaidOff: 19,
          totalMonthlyFreed: 139310,
          halfMonthlyAmount: 69655,
          fiveYearProjectionAmount: 5118030,
          hasGoals: false,
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '6. Loan-free celebration with Give it a job (486:23646) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loan_free_celebration_with_goals',
      const V3LoanFreeCelebrationPage(
        data: LoanFreeCelebrationData(
          milestoneKey: 'golden_loan_free_goals',
          closedMonth: '2029-08',
          totalLoansPaidOff: 19,
          totalMonthlyFreed: 139310,
          halfMonthlyAmount: 69655,
          fiveYearProjectionAmount: 5118030,
          hasGoals: true,
        ),
      ),
      overrides: fixture.providerOverrides(
        savingsGoals: const <MoneyGoalSummary>[
          MoneyGoalSummary(id: 'g1', name: 'Goa trip', targetAmount: 100000),
        ],
      ),
      clock: Clock.fixed(fixture.now),
    );
  });
}
