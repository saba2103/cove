// Phase 5 (V3.5g) accessibility and text-scale surface definitions for Cove v3
// Accounts and cards, Card pages (statement-in, checked, nothing-yet, stopped),
// Bank account pages (active and stopped), every Phase 5 sheet (add/edit bank
// and card, statement/due/top-up day picker, EMI link offer, stop/delete/
// blocked-delete confirms, statement check), and the Phase 2–4 sheets and pages
// with real account & card chips active.
//
// Each surface runs the Flutter accessibility guidelines (tap targets, labelled
// tap targets, text contrast) via `screens_a11y_test.dart` /
// `sheets_a11y_test.dart`, and the 1.3x / 2.0x text-scale overflow, clipping,
// and ellipsis guard via `test/golden/text_scale_52_golden_test.dart`.
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_item_sheet.dart' show V3ItemSheetPreview;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show WidgetTester;

import 'a11y_harness.dart';

A11ySurface _v3AccountSurface({
  required String id,
  required String title,
  required String category,
  required V3AccountFixture fixture,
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

Widget _wrapV3Phase5Sheet(Widget sheet) {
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

List<A11ySurface> buildV3Phase5ScreenA11ySurfaces() {
  final today = V3AccountFixtures.today();
  final dayOne = V3AccountFixtures.dayOne();
  final missed = V3AccountFixtures.missedPayment();
  final over = V3AccountFixtures.overBudget();
  final monthEnd = V3AccountFixtures.monthEnd();
  final notIn = V3AccountFixtures.statementNotIn();
  final stopped = V3AccountFixtures.stoppedAccounts();
  final bankNoInc = V3AccountFixtures.bankWithoutIncome();

  A11ySurface screen({
    required String id,
    required String title,
    required V3AccountFixture fixture,
    required Widget Function() build,
    List<Override> Function()? overrides,
  }) => _v3AccountSurface(
    id: id,
    title: title,
    category: 'Screens',
    fixture: fixture,
    build: build,
    overrides: overrides,
    wrap: wrapInAppShellConstraint,
  );

  return <A11ySurface>[
    screen(
      id: 'v3_accounts_and_cards_page',
      title: 'V3AccountsAndCardsPage (Today · 2 banks + 6 cards)',
      fixture: today,
      build: () => const V3AccountsAndCardsPage(),
    ),
    screen(
      id: 'v3_accounts_day_one',
      title: 'V3AccountsAndCardsPage (Day one)',
      fixture: dayOne,
      build: () => const V3AccountsAndCardsPage(),
    ),
    screen(
      id: 'v3_accounts_missed_payment',
      title: 'V3AccountsAndCardsPage (Missed a payment · 26 Oct)',
      fixture: missed,
      build: () => const V3AccountsAndCardsPage(),
    ),
    screen(
      id: 'v3_accounts_over_budget',
      title: 'V3AccountsAndCardsPage (Over budget · 30 Oct)',
      fixture: over,
      build: () => const V3AccountsAndCardsPage(),
    ),
    screen(
      id: 'v3_accounts_month_end',
      title: 'V3AccountsAndCardsPage (Month end · 1 Nov)',
      fixture: monthEnd,
      build: () => const V3AccountsAndCardsPage(),
    ),
    screen(
      id: 'v3_accounts_stopped_section',
      title: 'V3AccountsAndCardsPage (with Stopped section)',
      fixture: stopped,
      build: () => const V3AccountsAndCardsPage(),
    ),
    screen(
      id: 'v3_accounts_bank_without_income',
      title: 'V3AccountsAndCardsPage (top bank without covering income)',
      fixture: bankNoInc,
      build: () => const V3AccountsAndCardsPage(),
    ),
    screen(
      id: 'v3_card_page_statement_in',
      title: 'V3CardPage (HDFC Regalia · statement-in card)',
      fixture: today,
      build: () =>
          const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
    ),
    screen(
      id: 'v3_card_page_checked',
      title: 'V3CardPage (HDFC Regalia · statement checked)',
      fixture: notIn,
      build: () =>
          const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
    ),
    screen(
      id: 'v3_card_page_nothing_yet',
      title: 'V3CardPage (IndusInd · Nothing yet)',
      fixture: today,
      build: () =>
          const V3CardPage(accountId: V3AccountFixture.cardIndusIndId),
    ),
    screen(
      id: 'v3_card_page_stopped',
      title: 'V3CardPage (SBI card · stopped read-only)',
      fixture: stopped,
      build: () => const V3CardPage(accountId: V3AccountFixture.cardSbiId),
    ),
    screen(
      id: 'v3_bank_account_page',
      title: 'V3BankAccountPage (Bank ··7781 · calendar + 19 auto-debits)',
      fixture: today,
      build: () =>
          const V3BankAccountPage(accountId: V3AccountFixture.bank7781Id),
    ),
    screen(
      id: 'v3_bank_account_page_stopped',
      title: 'V3BankAccountPage (Bank ··2290 · stopped read-only)',
      fixture: stopped,
      build: () =>
          const V3BankAccountPage(accountId: V3AccountFixture.bank2290Id),
    ),
    screen(
      id: 'v3_spend_detail_with_card',
      title: 'V3SpendSheet (Toit · Paid with HDFC Regalia ··4821)',
      fixture: today,
      build: () => V3ItemSheetPreview(
        background: const ColoredBox(color: V3Colors.bg),
        page: V3SpendSheet.pageById('s35', name: 'Toit'),
      ),
    ),
    screen(
      id: 'v3_loan_page_iphone_linked_card',
      title: 'V3LoanPage (iPhone EMI · linked Amex ··1009)',
      fixture: today,
      build: () =>
          const V3LoanPage(subscriptionId: 'e7', isDebugBuildOverride: false),
    ),
    screen(
      id: 'v3_loan_page_personal_linked_bank',
      title: 'V3LoanPage (Personal loan · linked Bank ··7781 auto-debit)',
      fixture: today,
      build: () =>
          const V3LoanPage(subscriptionId: 'e3', isDebugBuildOverride: false),
    ),
  ];
}

List<A11ySurface> buildV3Phase5SheetA11ySurfaces() {
  final today = V3AccountFixtures.today();

  A11ySurface sheet({
    required String id,
    required String title,
    required Widget Function() build,
    V3AccountFixture? fixture,
  }) => _v3AccountSurface(
    id: id,
    title: title,
    category: 'Sheets & Dialogs',
    fixture: fixture ?? today,
    build: () => _wrapV3Phase5Sheet(build()),
  );

  final bank7781 = today.accountById(V3AccountFixture.bank7781Id)!;
  final regalia = today.accountById(V3AccountFixture.cardRegaliaId)!;
  final amex = today.accountById(V3AccountFixture.cardAmexId)!;
  final toitSpend = today.expenses.firstWhere((e) => e.id == 's35');
  final amexEmis = today.subscriptions
      .where((s) => s.id == 'e7' || s.id == 'e13')
      .toList(growable: false);

  final regaliaOctCycle = computeLastPassedCardCycle(
    statementDay: 12,
    today: today.now,
  );
  final regaliaOctSummary = computeCardCycleSummary(
    card: regalia,
    cycle: regaliaOctCycle,
    expenses: today.expenses,
    subscriptions: today.subscriptions,
    payments: today.payments,
    today: today.now,
    homeCreatorId: V3AccountFixture.viewerUserId,
  );

  final runningLoans = V3CommitmentFixture(
    scenario: today.base.scenario,
    now: today.now,
    activeMonth: today.activeMonth,
    home: today.home,
    authUser: today.authUser,
    viewerProfile: today.base.viewerProfile,
    partnerProfile: today.base.partnerProfile,
    hasPartner: today.hasPartner,
    viewerAvatar: today.viewerAvatar,
    partnerAvatar: today.partnerAvatar,
    budgetRows: today.base.budgetRows,
    expenses: today.expenses,
    subscriptions: today.subscriptions,
    payments: today.payments,
    incomes: today.incomes,
    incomeAmounts: today.incomeAmounts,
    incomeReceipts: today.incomeReceipts,
  ).loansOverview().runningLoans;
  final pickedClosedLoans = runningLoans
      .where(
        (l) => V3CommitmentFixture.defaultCloseEarlyPickedIds.contains(
          l.subscription.id,
        ),
      )
      .toList(growable: false);

  return <A11ySurface>[
    sheet(
      id: 'v3_add_account_bank_sheet',
      title: 'V3AccountSheet (Add bank account)',
      build: () => const V3AccountSheet(
        initialKind: AccountKind.bank,
        initialDraft: V3AddAccountDraft(
          nickname: 'Bank',
          last4: '7781',
          whose: V3AccountWhose.you,
          topUpDay: 28,
        ),
      ),
    ),
    sheet(
      id: 'v3_add_account_card_sheet',
      title: 'V3AccountSheet (Add card)',
      build: () => const V3AccountSheet(
        initialKind: AccountKind.card,
        initialDraft: V3AddAccountDraft(
          nickname: 'HDFC Regalia',
          last4: '4821',
          whose: V3AccountWhose.you,
          statementDay: 12,
          dueDay: 2,
        ),
      ),
    ),
    sheet(
      id: 'v3_edit_account_bank_sheet',
      title: 'V3AccountSheet (Edit Bank ··7781)',
      build: () => V3AccountSheet(existingAccount: bank7781),
    ),
    sheet(
      id: 'v3_edit_account_card_sheet',
      title: 'V3AccountSheet (Edit HDFC Regalia ··4821)',
      build: () => V3AccountSheet(existingAccount: regalia),
    ),
    sheet(
      id: 'v3_account_statement_day_picker_sheet',
      title: 'V3AccountDayPickerSheet (Statement day + Last day)',
      build: () => V3AccountDayPickerSheet(
        title: 'Statement day',
        initialDay: 12,
        allowLastDay: true,
        allowClear: false,
        captionBuilder: (day) => day == kCardStatementLastDay
            ? 'Closes on the last day of every month.'
            : 'Closes on the ${formatAccountDayOrdinal(day)} of every month.',
        onDone: (_) {},
        onCancel: () {},
      ),
    ),
    sheet(
      id: 'v3_emi_link_offer_sheet',
      title: 'V3EmiLinkOfferSheet (Link 2 EMIs to Amex?)',
      build: () => V3EmiLinkOfferSheet(
        offer: CardEmiLinkOffer(
          card: amex,
          matchingEmis: amexEmis,
        ),
        onLinkThem: () {},
        onNotNow: () {},
      ),
    ),
    sheet(
      id: 'v3_stop_tracking_account_confirm_sheet',
      title: 'V3StopTrackingAccountConfirmSheet',
      build: () => V3StopTrackingAccountConfirmSheet(
        displayLabel: 'Bank ··7781',
        onConfirm: () {},
        onKeep: () {},
      ),
    ),
    sheet(
      id: 'v3_delete_account_confirm_sheet',
      title: 'V3DeleteAccountConfirmSheet',
      build: () => V3DeleteAccountConfirmSheet(
        displayLabel: 'IndusInd ··6631',
        onConfirmDelete: () {},
        onKeep: () {},
      ),
    ),
    sheet(
      id: 'v3_cannot_delete_account_sheet',
      title: 'V3CannotDeleteAccountSheet (Stop tracking instead?)',
      build: () => V3CannotDeleteAccountSheet(
        displayLabel: 'Bank ··7781',
        linkCounts: const AccountLinkCounts(
          spendCount: 2,
          billCount: 12,
          loanCount: 5,
          incomeCount: 1,
        ),
        onStopTracking: () {},
        onKeep: () {},
      ),
    ),
    sheet(
      id: 'v3_statement_check_sheet',
      title: 'V3StatementCheckSheet (HDFC Regalia, 12 Oct · ₹26,872)',
      build: () => V3StatementCheckSheet(
        card: regalia,
        cycle: regaliaOctCycle,
        summary: regaliaOctSummary,
        onComplete: (_) {},
        onDismiss: () {},
      ),
    ),
    sheet(
      id: 'v3_add_spend_step2_with_cards_sheet',
      title: 'V3AddSpendStep2Sheet (with 6 tracked cards)',
      build: () => V3AddSpendStep2Sheet(
        step1Draft: const V3SpendStep1Draft(
          rawAmount: '842',
          amount: 842,
          category: 'Groceries',
        ),
        initialStep2Draft: V3SpendStep2Draft(
          whose: V3SpendWhose.both,
          paymentMethod: V3SpendPaymentMethod.card,
          accountRef: V3AccountFixture.cardRegaliaId,
          when: today.now,
          note: 'Namdhari’s',
        ),
        onClose: (_) {},
      ),
    ),
    sheet(
      id: 'v3_edit_spend_with_cards_sheet',
      title: 'V3EditSpendSheet (Toit · HDFC Regalia ··4821 selected)',
      build: () => V3EditSpendSheet(
        expense: toitSpend,
        onClose: (_) {},
      ),
    ),
    sheet(
      id: 'v3_spends_filter_with_accounts_sheet',
      title: 'V3SpendsFilterSheet (with tracked cards & accounts)',
      build: () => V3SpendsFilterSheet(
        onDismiss: () {},
        onApply: (_) {},
      ),
    ),
    sheet(
      id: 'v3_bill_sheet_with_accounts',
      title: 'V3BillSheet (New monthly bill · PAID WITH chips)',
      build: () => const V3BillSheet(
        initialKind: CommitmentKind.bill,
        initialDraft: V3AddBillDraft(
          name: 'Gardener',
          rawAmount: '1500',
          category: 'Home',
          dueDay: 5,
          markedHow: CommitmentMarkedHow.manual,
          accountRef: V3AccountFixture.bank7781Id,
          whoPays: CommitmentWhoPays.both,
          remindDaysBefore: 2,
        ),
      ),
    ),
    sheet(
      id: 'v3_loan_sheet_with_accounts',
      title: 'V3LoanSheet (New bank loan · PAID FROM Bank ··7781)',
      build: () => const V3LoanSheet(
        initialLoanType: CommitmentLoanType.bank,
        initialDraft: V3AddLoanDraft(
          name: 'Car loan',
          rawAmount: '18465',
          loanType: CommitmentLoanType.bank,
          lender: 'SBI',
          dueDay: 10,
          markedHow: CommitmentMarkedHow.auto,
          accountRef: V3AccountFixture.bank7781Id,
          whoPays: CommitmentWhoPays.you,
          remindDaysBefore: 2,
          tenure: 60,
          paidInstallments: 15,
        ),
      ),
    ),
    sheet(
      id: 'v3_mark_loans_closed_with_accounts_sheet',
      title: 'V3MarkLoansClosedSheet (with Paid from per loan)',
      build: () => V3MarkLoansClosedSheet(pickedLoans: pickedClosedLoans),
    ),
    sheet(
      id: 'v3_add_income_with_accounts_sheet',
      title: 'V3AddIncomeSheet (Every month · GOES INTO Bank ··7781)',
      build: () => V3AddIncomeSheet(
        initialKind: IncomeKind.monthly,
        initialDraft: const V3AddIncomeDraft(
          name: 'Salary',
          category: 'Salary',
          source: 'Studio Nine',
          rawAmount: '3,20,000',
          dayOfMonth: 1,
          accountRef: V3AccountFixture.bank7781Id,
        ),
        onClose: (_) {},
      ),
    ),
  ];
}
