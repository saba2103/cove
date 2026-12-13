// Phase 4 (V3.4l) accessibility and text-scale surface definitions for Cove v3
// Bills, Loans, All loans, the loan pages, Close early, the three celebrations
// and every Phase 4 sheet (add and edit bills and loans, the pickers, Did you
// pay it, Mark as closed, the stop and delete confirmations).
//
// Each surface runs the three Flutter guidelines (48 by 48 tap targets,
// labelled tap targets, text contrast) here, and the text-at-200% overflow,
// clipping and ellipsis guard in `test/golden/text_scale_52_golden_test.dart`.
// All v3 surfaces are light only and use `buildV3GoldenTheme()`.
import 'package:cove/v3/pickers/v3_day_picker.dart';
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/bills_celebration_maths.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show WidgetTester, find;

import 'a11y_harness.dart';
import 'v3_phase6_a11y_surfaces.dart' show v3A11yClearPinnedRow;
import '../v3/item_sheet_harness.dart';

A11ySurface _v3CommitmentSurface({
  required String id,
  required String title,
  required String category,
  required V3CommitmentFixture fixture,
  required Widget Function() build,
  List<Override> Function()? overrides,
  Widget Function(Widget)? wrap,
  Future<void> Function(WidgetTester tester)? afterPump,
}) {
  return A11ySurface(
    id: id,
    title: title,
    category: category,
    build: build,
    overrides: overrides ?? fixture.providerOverrides,
    wrap: wrap,
    clock: Clock.fixed(fixture.now),
    modes: const <Brightness>[Brightness.light],
    themeOverride: buildV3GoldenTheme(),
    afterPump: afterPump,
  );
}

/// A sheet over a dimmed page, as the app shows it.
Widget _wrapV3Phase4Sheet(Widget sheet) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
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
    ),
  );
}

/// The fixture a Phase 4 surface shows: Today for most, the others where the
/// state is the point.
List<A11ySurface> buildV3Phase4ScreenA11ySurfaces() {
  final today = V3CommitmentFixtures.today();
  final dayOne = V3CommitmentFixtures.dayOne();
  final missed = V3CommitmentFixtures.missedPayment();
  final monthEnd = V3CommitmentFixtures.monthEnd();
  final car = V3CommitmentFixtures.carLoanAutoDebit();
  final allPaid = V3CommitmentFixtures.allBillsPaid();
  final closedEarly = V3CommitmentFixtures.loanClosedEarly();

  A11ySurface screen({
    required String id,
    required String title,
    required V3CommitmentFixture fixture,
    required Widget Function() build,
    List<Override> Function()? overrides,
    Future<void> Function(WidgetTester tester)? afterPump,
  }) => _v3CommitmentSurface(
    id: id,
    title: title,
    category: 'Screens',
    fixture: fixture,
    build: build,
    overrides: overrides,
    wrap: wrapInAppShellConstraint,
    afterPump: afterPump,
  );

  return <A11ySurface>[
    screen(
      id: 'v3_bills_page',
      title: 'V3BillsPage (Today · 21 Oct)',
      fixture: today,
      build: () => const V3BillsPage(),
    ),
    screen(
      id: 'v3_bills_day_one',
      title: 'V3BillsPage (Day one)',
      fixture: dayOne,
      build: () => const V3BillsPage(),
    ),
    screen(
      id: 'v3_bills_month_end',
      title: 'V3BillsPage (Month end · 1 Nov)',
      fixture: monthEnd,
      build: () => const V3BillsPage(),
    ),
    screen(
      id: 'v3_loans_page',
      title: 'V3LoansPage (Today · 21 Oct)',
      fixture: today,
      build: () => const V3LoansPage(isDebugBuildOverride: false),
    ),
    screen(
      id: 'v3_loans_day_one',
      title: 'V3LoansPage (Day one)',
      fixture: dayOne,
      build: () => const V3LoansPage(isDebugBuildOverride: false),
    ),
    screen(
      id: 'v3_loans_missed_payment',
      title: 'V3LoansPage (Missed a payment · 26 Oct)',
      fixture: missed,
      build: () => const V3LoansPage(isDebugBuildOverride: false),
      // V3.16b: the missed card's third action (Skip this month) wraps it
      // to two lines, which left "LOAN-FREE IN" half under the floating nav
      // bar at 914 high, where the contrast check samples the bar. A short
      // scroll keeps every label clear of it.
      afterPump: (tester) async {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -120));
        await tester.pumpAndSettle();
        await v3A11yClearPinnedRow(tester);
      },
    ),
    screen(
      id: 'v3_all_loans_page',
      title: 'V3AllLoansPage (By who, all 19)',
      fixture: today,
      build: () => const V3AllLoansPage(isDebugBuildOverride: false),
      overrides: () => today.providerOverrides(loanSort: LoanSortMode.byWho),
    ),
    screen(
      id: 'v3_all_loans_you_folded',
      title: 'V3AllLoansPage (You folded)',
      fixture: today,
      build: () => const V3AllLoansPage(isDebugBuildOverride: false),
      overrides: () => today.providerOverrides(
        loanSort: LoanSortMode.byWho,
        loanFoldedGroups: const <CommitmentWhoPays>{CommitmentWhoPays.you},
      ),
    ),
    screen(
      id: 'v3_all_loans_after_closing_3',
      title: 'V3AllLoansPage (After closing 3)',
      fixture: closedEarly,
      build: () => const V3AllLoansPage(isDebugBuildOverride: false),
      overrides: () => closedEarly.providerOverrides(
        loanSort: LoanSortMode.byWho,
        justClosedNotice: V3JustClosedLoansBannerEntry(
          notice: JustClosedLoansNotice(
            closedIds: const <String>['e7', 'e9', 'e13'],
            closedNames: const <String>['iPhone EMI', 'Sofa EMI', 'Watch EMI'],
            freedMonthlyAmount: 12000,
            closedOn: DateTime(2026, 10, 21),
          ),
          onUndo: () async {},
        ),
      ),
    ),
    screen(
      id: 'v3_loan_page_wedding_by_you',
      title: 'V3LoanPage (Wedding loan, bank, by you)',
      fixture: today,
      build: () =>
          loanSheetHost('e1'),
    ),
    screen(
      id: 'v3_loan_page_iphone_card_emi',
      title: 'V3LoanPage (iPhone EMI, card EMI)',
      fixture: today,
      build: () =>
          loanSheetHost('e7'),
    ),
    screen(
      id: 'v3_loan_page_car_auto_debit',
      title: 'V3LoanPage (Car loan, auto-debit)',
      fixture: car,
      build: () => loanSheetHost('e_car'),
    ),
    // The "Paid" section heading of this page sits across the bottom edge of
    // the 914 high test viewport, and Flutter's contrast guideline cannot read
    // pixels outside the screen. The page is audited at 411 x 860 instead, so
    // the heading is fully below the edge.
    _v3CommitmentSurface(
      id: 'v3_loan_page_wedding_missed',
      title: 'V3LoanPage (Wedding loan, missed)',
      category: 'Screens',
      fixture: missed,
      build: () =>
          loanSheetHost('e1'),
      wrap: (child) => wrapInAppShellConstraint(
        Align(
          alignment: Alignment.topCenter,
          child: SizedBox(height: 860, child: child),
        ),
      ),
    ),
    screen(
      id: 'v3_loan_all_emis_page',
      title: 'V3LoanAllEmisPage (Wedding loan)',
      fixture: missed,
      build: () => const V3LoanAllEmisPage(subscriptionId: 'e1'),
    ),
    screen(
      id: 'v3_close_early_page',
      title: 'V3CloseEarlyPage (3 picked)',
      fixture: today,
      build: () => const V3CloseEarlyPage(),
      overrides: () => today.providerOverrides(
        loanSort: LoanSortMode.byWho,
        closeEarlyPickedIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
      ),
    ),
    screen(
      id: 'v3_all_bills_paid_celebration',
      title: 'V3AllBillsPaidCelebrationPage',
      fixture: allPaid,
      build: () => V3AllBillsPaidCelebrationPage(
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
    ),
    screen(
      id: 'v3_loan_closed_celebration',
      title: 'V3LoanClosedCelebrationPage',
      fixture: today,
      build: () => V3LoanClosedCelebrationPage(
        data: LoanClosedCelebrationData(
          closedLoanId: 'e10',
          closedLoanName: 'AC instalment',
          allBatchClosedIds: <String>['e10'],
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
    ),
    screen(
      id: 'v3_loan_free_celebration',
      title: 'V3LoanFreeCelebrationPage (no goals)',
      fixture: today,
      build: () => const V3LoanFreeCelebrationPage(
        data: LoanFreeCelebrationData(
          milestoneKey: 'a11y_loan_free',
          closedMonth: '2029-08',
          totalLoansPaidOff: 19,
          totalMonthlyFreed: 139310,
          halfMonthlyAmount: 69655,
          fiveYearProjectionAmount: 5118030,
          hasGoals: false,
        ),
      ),
    ),
    screen(
      id: 'v3_loan_free_celebration_goals',
      title: 'V3LoanFreeCelebrationPage (with Give it a job)',
      fixture: today,
      build: () => const V3LoanFreeCelebrationPage(
        data: LoanFreeCelebrationData(
          milestoneKey: 'a11y_loan_free_goals',
          closedMonth: '2029-08',
          totalLoansPaidOff: 19,
          totalMonthlyFreed: 139310,
          halfMonthlyAmount: 69655,
          fiveYearProjectionAmount: 5118030,
          hasGoals: true,
        ),
      ),
    ),
  ];
}

List<A11ySurface> buildV3Phase4SheetA11ySurfaces() {
  final today = V3CommitmentFixtures.today();
  final missed = V3CommitmentFixtures.missedPayment();

  A11ySurface sheet({
    required String id,
    required String title,
    required Widget Function() build,
    V3CommitmentFixture? fixture,
  }) => _v3CommitmentSurface(
    id: id,
    title: title,
    category: 'Sheets & Dialogs',
    fixture: fixture ?? today,
    build: () => _wrapV3Phase4Sheet(build()),
  );

  final netflix = today.subscriptions.firstWhere((s) => s.id == 'u13');
  final carInsurance = today.subscriptions.firstWhere((s) => s.id == 'u22');
  final weddingLoan = missed.subscriptions.firstWhere((s) => s.id == 'e1');
  final carLoan = V3CommitmentFixtures.carLoanAutoDebit().subscriptions
      .firstWhere((s) => s.id == 'e_car');
  final running = today.loansOverview().runningLoans;
  final picked = running
      .where(
        (l) => V3CommitmentFixture.defaultCloseEarlyPickedIds.contains(
          l.subscription.id,
        ),
      )
      .toList(growable: false);

  return <A11ySurface>[
    sheet(
      id: 'v3_bill_sheet_new_monthly_bill',
      title: 'V3BillSheet (New monthly bill)',
      build: () => const V3BillSheet(
        initialKind: CommitmentKind.bill,
        initialDraft: V3AddBillDraft(
          name: 'Gardener',
          rawAmount: '1500',
          category: 'Home',
          dueDay: 5,
          markedHow: CommitmentMarkedHow.manual,
          whoPays: CommitmentWhoPays.both,
          remindDaysBefore: 2,
        ),
      ),
    ),
    sheet(
      id: 'v3_bill_sheet_new_subscription_yearly',
      title: 'V3BillSheet (New subscription, yearly)',
      build: () => const V3BillSheet(
        initialKind: CommitmentKind.subscription,
        initialDraft: V3AddBillDraft(
          name: 'Amazon Prime',
          rawAmount: '1499',
          category: 'Shopping',
          cycle: V3BillCycle.annual,
          dueDay: 15,
          annualMonth: 3,
          markedHow: CommitmentMarkedHow.manual,
          whoPays: CommitmentWhoPays.you,
          remindDaysBefore: 7,
        ),
      ),
    ),
    sheet(
      id: 'v3_bill_sheet_edit_subscription',
      title: 'V3BillSheet (Edit subscription with price change)',
      build: () => V3BillSheet(
        existingSubscription: netflix.copyWith(
          lastAmount: const Value<double?>(499.0),
        ),
      ),
    ),
    sheet(
      id: 'v3_bill_sheet_edit_bill',
      title: 'V3BillSheet (Edit monthly bill)',
      build: () => V3BillSheet(existingSubscription: carInsurance),
    ),
    sheet(
      id: 'v3_how_often_picker',
      title: 'V3HowOftenPicker (every year)',
      build: () => V3HowOftenPicker(
        cycle: V3BillCycle.annual,
        annualMonth: 3,
        dueDay: 15,
        lastDay: false,
        amount: 1499,
        today: today.now,
      ),
    ),
    sheet(
      id: 'v3_day_of_month_picker_bill',
      title: 'V3DayOfMonthPicker (Due on)',
      build: () => V3DayOfMonthPicker(day: 10, today: today.now),
    ),
    sheet(
      id: 'v3_stop_bill_confirm_sheet',
      title: 'V3StopBillConfirmSheet',
      build: () => V3StopBillConfirmSheet(
        kind: CommitmentKind.bill,
        name: 'Car insurance',
        onConfirm: () {},
        onKeep: () {},
      ),
    ),
    sheet(
      id: 'v3_loan_sheet_new_bank_loan',
      title: 'V3LoanSheet (New bank loan)',
      build: () => const V3LoanSheet(
        initialLoanType: CommitmentLoanType.bank,
        initialDraft: V3AddLoanDraft(
          name: 'Car loan',
          rawAmount: '18465',
          loanType: CommitmentLoanType.bank,
          lender: 'SBI',
          dueDay: 10,
          markedHow: CommitmentMarkedHow.auto,
          whoPays: CommitmentWhoPays.you,
          remindDaysBefore: 2,
          tenure: 60,
          paidInstallments: 15,
        ),
      ),
    ),
    sheet(
      id: 'v3_loan_sheet_new_card_emi',
      title: 'V3LoanSheet (New card EMI)',
      build: () => const V3LoanSheet(
        initialLoanType: CommitmentLoanType.cardEmi,
        initialDraft: V3AddLoanDraft(
          name: 'iPhone EMI',
          rawAmount: '5000',
          loanType: CommitmentLoanType.cardEmi,
          lender: 'HDFC card',
          dueDay: 18,
          whoPays: CommitmentWhoPays.you,
          tenure: 24,
          paidInstallments: 9,
          boughtFor: 120000,
          interestKind: CommitmentInterestKind.noCost,
          orderNumber: '408-9210',
        ),
      ),
    ),
    sheet(
      id: 'v3_loan_sheet_edit_loan',
      title: 'V3LoanSheet (Edit car loan)',
      fixture: V3CommitmentFixtures.carLoanAutoDebit(),
      build: () => V3LoanSheet(existingSubscription: carLoan),
    ),
    sheet(
      id: 'v3_day_of_month_picker_loan',
      title: 'V3DayOfMonthPicker (Last day)',
      build: () => V3DayOfMonthPicker(day: 31, lastDay: true, today: today.now),
    ),
    sheet(
      id: 'v3_delete_loan_confirm_sheet',
      title: 'V3DeleteLoanConfirmSheet',
      build: () => V3DeleteLoanConfirmSheet(
        loanName: 'Wedding loan',
        paidCount: 14,
        onConfirmDelete: () {},
        onKeep: () {},
      ),
    ),
    sheet(
      id: 'v3_did_you_pay_sheet',
      title: 'V3DidYouPaySheet (Wedding loan, missed)',
      fixture: missed,
      build: () => V3DidYouPaySheet(subscription: weddingLoan),
    ),
    sheet(
      id: 'v3_did_you_pay_sheet_different_amount',
      title: 'V3DidYouPaySheet (Paid a different amount)',
      fixture: missed,
      build: () => V3DidYouPaySheet(
        subscription: weddingLoan,
        initialDifferentAmountExpanded: true,
        initialCustomAmountText: '26000',
      ),
    ),
    sheet(
      id: 'v3_mark_loans_closed_sheet',
      title: 'V3MarkLoansClosedSheet (Mark 3 as closed)',
      build: () => V3MarkLoansClosedSheet(pickedLoans: picked),
    ),
  ];
}
