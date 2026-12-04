// V3.9c goldens: the eight celebration frames at 393 by 852 and 320 by 568,
// 1x and 2x text (rule 10 compare at 393). Six show their 200 artwork; the
// Mark 3 closed sheet has no picture and Goal reached keeps its photo place.
import 'package:clock/clock.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/bills_celebration_maths.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_sources.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/time/habits/habit_sticks.dart';
import 'package:cove/v3/time/habits/v3_habit_sticks_page.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/habits_harness.dart';
import '../v3/time/time_page_harness.dart';
import '../v3/v3_budget_setup_celebration_test.dart'
    show buildBudgetHeldMonthEndFixture;
import 'golden_harness.dart';

/// One celebration frame: its golden name, the art it shows (null when the
/// frame has none), and how to build it.
class CelebrationFrame {
  final String golden;
  final String node;
  final String? art;
  final Widget Function() page;
  final List<Override> Function() overrides;
  final DateTime now;
  final bool isSheet;
  const CelebrationFrame(
    this.golden,
    this.node,
    this.art,
    this.page,
    this.overrides,
    this.now, {
    this.isSheet = false,
  });
}

class _Saving extends ConsumerWidget {
  final String goalId;
  const _Saving(this.goalId);

  @override
  Widget build(BuildContext context, WidgetRef ref) => V3SavingCelebrationPage(
    goalId: goalId,
    initialData: ref.read(v3SavingCelebrationForGoalProvider(goalId))!,
  );
}

List<CelebrationFrame> celebrationFrames() {
  final held = buildBudgetHeldMonthEndFixture();
  final bills = V3CommitmentFixtures.allBillsPaid();
  final loans = V3CommitmentFixtures.today();
  final goal = V3SavingsFixtures.oneGoalReached();
  final fund = V3SavingsFixtures.oneFundFull();
  return [
    CelebrationFrame(
      'v3_9c_budget_held',
      '486:15440',
      V3Art.budgetHeld,
      () => V3BudgetHeldCelebrationPage(
        data: BudgetHeldCelebrationData.fromTotals(
          totals: held.snapshotForMonth('2026-09').totals,
          hasPartner: true,
          partnerLabel: 'Ancy',
        ),
      ),
      held.providerOverrides,
      held.now,
    ),
    CelebrationFrame(
      'v3_9c_all_bills_paid',
      '486:16830',
      V3Art.billsPaid,
      () => V3AllBillsPaidCelebrationPage(
        data: AllBillsPaidCelebrationData(
          month: '2026-10',
          monthName: 'October',
          billCount: 22,
          totalPaid: 145907,
          nextUp: AllBillsPaidNextUp(
            name: 'Rent',
            amount: 85000,
            dueDate: DateTime(2026, 11, 2),
            reminderDay: 31,
          ),
        ),
      ),
      () => bills.providerOverrides(),
      bills.now,
    ),
    CelebrationFrame(
      'v3_9c_loan_free',
      '486:23646',
      V3Art.loanFree,
      () => const V3LoanFreeCelebrationPage(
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
      () => loans.providerOverrides(
        savingsGoals: const <MoneyGoalSummary>[
          MoneyGoalSummary(id: 'g1', name: 'Goa trip', targetAmount: 100000),
        ],
      ),
      loans.now,
    ),
    CelebrationFrame(
      'v3_9c_loan_closed',
      '486:21137',
      V3Art.loanClosed,
      () => V3LoanClosedCelebrationPage(
        data: LoanClosedCelebrationData(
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
        ),
      ),
      () => loans.providerOverrides(),
      loans.now,
    ),
    CelebrationFrame(
      'v3_9c_mark_3_closed',
      '486:19665',
      null,
      () => V3MarkLoansClosedSheet(
        pickedLoans: loans
            .loansOverview()
            .runningLoans
            .where(
              (l) => V3CommitmentFixture.defaultCloseEarlyPickedIds.contains(
                l.subscription.id,
              ),
            )
            .toList(growable: false),
      ),
      () => loans.providerOverrides(),
      loans.now,
      isSheet: true,
    ),
    CelebrationFrame(
      'v3_9c_goal_reached',
      '486:26221',
      null,
      () => const _Saving(V3SavingsFixture.giftGoalId),
      goal.providerOverrides,
      goal.now,
    ),
    CelebrationFrame(
      'v3_9c_fund_full',
      '486:26244',
      V3Art.fundFull,
      () => const _Saving(V3SavingsFixture.emergencyGoalId),
      fund.providerOverrides,
      fund.now,
    ),
    CelebrationFrame(
      'v3_9c_habit_sticks',
      '486:32958',
      V3Art.habitSticks,
      () => V3HabitSticksPage(
        moment: HabitSticksMoment(
          habitId: 'h_walk',
          name: 'Morning walk',
          day: DateTime.utc(2026, 10, 21),
          partnerName: 'Ancy',
          together: 58,
        ),
      ),
      habitsOverrides,
      kTimePageNow,
    ),
  ];
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
  });

  for (final f in celebrationFrames()) {
    testWidgets('${f.golden} (${f.node}) at 393 and 320 wide, 1x and 2x', (
      tester,
    ) async {
      await v3ScreenGoldenMatrix(
        tester,
        f.golden,
        f.page(),
        widths: const [Size(393, 852), Size(320, 568)],
        overrides: f.overrides(),
        clock: Clock.fixed(f.now),
        wrap: f.isSheet
            ? (child) => Align(alignment: Alignment.bottomCenter, child: child)
            : null,
      );
    });
  }
}
