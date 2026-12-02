import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

Widget _sheetHost({required Widget sheet, Widget? background}) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
        if (background != null)
          IgnorePointer(child: background)
        else
          const ColoredBox(color: V3Colors.bg),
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

/// Focused household fixture with `HDFC Regalia ··4521` (`statementDay: 12`) +
/// `Bank ··7781` so sheet chip rows stay crisp and deterministic across
/// `320 / 411 / 840dp` (`1x + 2x`).
V3AccountFixture _oneCardAndOneBankFixture() {
  final today = V3AccountFixtures.today();
  final regalia = today
      .accountById(V3AccountFixture.cardRegaliaId)!
      .copyWith(last4: '4521');
  final bank7781 = today.accountById(V3AccountFixture.bank7781Id)!;

  return V3AccountFixture(
    scenario: V3AccountScenario.today,
    base: today.base,
    accounts: <LocalAccount>[regalia, bank7781],
    statementChecks: today.statementChecks,
    expenses: today.expenses,
    subscriptions: today.subscriptions,
    payments: today.payments,
    incomes: today.incomes,
    incomeAmounts: today.incomeAmounts,
    incomeReceipts: today.incomeReceipts,
  );
}

/// `Car loan` (`486:19272`) linked to `Bank ··7781` so `"Keep it in Bank ··7781
/// by then."` and `"Bank ··7781, auto-debit"` render on the loan page.
V3AccountFixture _linkedCarLoanFixture() {
  final carBase = V3CommitmentFixtures.carLoanAutoDebit();
  final todayAcct = V3AccountFixtures.today();
  final bank7781 = todayAcct.accountById(V3AccountFixture.bank7781Id)!;
  final linkedSubs = carBase.subscriptions.map((s) {
    if (s.id == 'e_car') {
      return s.copyWith(
        accountRef: const Value<String?>(V3AccountFixture.bank7781Id),
      );
    }
    return s;
  }).toList(growable: false);

  return V3AccountFixture(
    scenario: V3AccountScenario.today,
    base: carBase,
    accounts: <LocalAccount>[bank7781],
    statementChecks: const <LocalStatementCheck>[],
    expenses: carBase.expenses,
    subscriptions: linkedSubs,
    payments: carBase.payments,
    incomes: carBase.incomes,
    incomeAmounts: carBase.incomeAmounts,
    incomeReceipts: carBase.incomeReceipts,
  );
}

/// `Wedding loan` (`486:18995`) with optional `Bank ··7781` linked (`"Bank ··7781,
/// by you"` in Details, no `"Keep it in..."` line in Next EMI).
V3AccountFixture _linkedWeddingLoanFixture() {
  final today = V3AccountFixtures.today();
  final linkedSubs = today.subscriptions.map((s) {
    if (s.id == 'e1') {
      return s.copyWith(
        accountRef: const Value<String?>(V3AccountFixture.bank7781Id),
      );
    }
    return s;
  }).toList(growable: false);

  return V3AccountFixture(
    scenario: V3AccountScenario.today,
    base: today.base,
    accounts: today.accounts,
    statementChecks: today.statementChecks,
    expenses: today.expenses,
    subscriptions: linkedSubs,
    payments: today.payments,
    incomes: today.incomes,
    incomeAmounts: today.incomeAmounts,
    incomeReceipts: today.incomeReceipts,
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage =
        const FlutterSecureStorage();
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
    V3SelectedLoanPlanStrategyNotifier.resetTestState();
  });

  testWidgets(
      '1. New monthly bill with PAID WITH card & bank chips (486:16384) at 320/411/840 (1x + 2x)',
      (tester) async {
    final fixture = _oneCardAndOneBankFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_add_monthly_bill_accounts',
      _sheetHost(
        background: const V3BillsPage(),
        sheet: const V3BillSheet(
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
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3BillSheet.saveButtonKey)),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });

  testWidgets(
      '2. New subscription with PAID WITH card selected (486:16481) at 320/411/840 (1x + 2x)',
      (tester) async {
    final fixture = _oneCardAndOneBankFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_add_subscription_accounts',
      _sheetHost(
        background: const V3BillsPage(),
        sheet: const V3BillSheet(
          initialKind: CommitmentKind.subscription,
          initialDraft: V3AddBillDraft(
            name: 'Claude Pro',
            rawAmount: '1998',
            category: 'Software',
            cycle: V3BillCycle.monthly,
            dueDay: 5,
            markedHow: CommitmentMarkedHow.manual,
            accountRef: V3AccountFixture.cardRegaliaId,
            whoPays: CommitmentWhoPays.both,
            remindDaysBefore: 2,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3BillSheet.saveButtonKey)),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });

  testWidgets(
      '3. New loan — Bank loan auto-debit with PAID FROM Bank ··7781 (486:23450) at 320/411/840 (1x + 2x)',
      (tester) async {
    final fixture = _oneCardAndOneBankFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_add_bank_loan_accounts',
      _sheetHost(
        background: const V3LoansPage(),
        sheet: const V3LoanSheet(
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
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3LoanSheet.accountChipsKey)),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });

  testWidgets(
      '4. New loan — Card EMI with CARD HDFC Regalia ··4521 selected at 320/411/840 (1x + 2x)',
      (tester) async {
    final fixture = _oneCardAndOneBankFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_add_card_emi_accounts',
      _sheetHost(
        background: const V3LoansPage(),
        sheet: const V3LoanSheet(
          initialLoanType: CommitmentLoanType.cardEmi,
          initialDraft: V3AddLoanDraft(
            name: 'iPhone EMI',
            rawAmount: '5000',
            loanType: CommitmentLoanType.cardEmi,
            lender: 'HDFC card',
            dueDay: 18,
            accountRef: V3AccountFixture.cardRegaliaId,
            whoPays: CommitmentWhoPays.you,
            tenure: 24,
            paidInstallments: 9,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3LoanSheet.accountChipsKey)),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });

  testWidgets(
      '5. Loan page Style 1 — Car loan auto-debit linked to Bank ··7781 (486:19272) at 320/411/840 (1x + 2x)',
      (tester) async {
    final fixture = _linkedCarLoanFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loan_page_car_auto_debit_linked',
      const V3LoanPage(subscriptionId: 'e_car'),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '6. Loan page Style 2 — Wedding loan paid by you linked to Bank ··7781 (486:18995) at 320/411/840 (1x + 2x)',
      (tester) async {
    final fixture = _linkedWeddingLoanFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loan_page_wedding_by_you_linked',
      const V3LoanPage(subscriptionId: 'e1'),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.paysFrom)),
          ),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });

  testWidgets(
      '7. Loan page Style 3 — iPhone EMI linked to Amex ··1009 (486:19145) at 320/411/840 (1x + 2x)',
      (tester) async {
    final fixture = V3AccountFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loan_page_iphone_card_emi_linked',
      const V3LoanPage(subscriptionId: 'e7'),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(
            find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.card)),
          ),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });

  testWidgets(
      '8. Mark 3 as closed with per-loan Paid from · Account (486:19665) at 320/411/840 (1x + 2x)',
      (tester) async {
    final today = V3AccountFixtures.today();
    final linkedSofaSubs = today.subscriptions.map((s) {
      if (s.id == 'e9') {
        return s.copyWith(
          accountRef: const Value<String?>(V3AccountFixture.bank7781Id),
        );
      }
      if (s.id == 'e13') {
        // Leave Watch EMI unlinked so golden verifies both linked + omitted rows!
        return s.copyWith(accountRef: const Value<String?>(null));
      }
      return s;
    }).toList(growable: false);
    final fixture = V3AccountFixture(
      scenario: V3AccountScenario.today,
      base: today.base,
      accounts: today.accounts,
      statementChecks: today.statementChecks,
      expenses: today.expenses,
      subscriptions: linkedSofaSubs,
      payments: today.payments,
      incomes: today.incomes,
      incomeAmounts: today.incomeAmounts,
      incomeReceipts: today.incomeReceipts,
    );
    final picked = const <String>['e9', 'e7', 'e13']
        .map(
          (id) => computeLoanSummaryItem(
            subscription: fixture.subscriptions.firstWhere((s) => s.id == id),
            payments: fixture.payments,
            now: fixture.now,
          )!,
        )
        .toList(growable: false);

    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_mark_3_closed_accounts',
      _sheetHost(
        background: const V3CloseEarlyPage(),
        sheet: V3MarkLoansClosedSheet(pickedLoans: picked),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '9. Add income — Every month with GOES INTO Bank ··7781 (486:12310) at 320/411/840 (1x + 2x)',
      (tester) async {
    final fixture = _oneCardAndOneBankFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_add_every_month_accounts',
      _sheetHost(
        background: const V3SpendsPage(),
        sheet: const V3AddIncomeSheet(
          initialKind: IncomeKind.monthly,
          initialDraft: V3AddIncomeDraft(
            name: 'Salary',
            category: 'Salary',
            source: 'Studio Nine',
            rawAmount: '3,20,000',
            dayOfMonth: 1,
            markedHow: IncomeMarkedHow.auto,
            accountRef: V3AccountFixture.bank7781Id,
            whose: V3IncomeWhose.you,
            visibility: IncomeVisibility.amount,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3AddIncomeSheet.saveButtonKey)),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });

  testWidgets(
      '10. Add income — One-time with GOES INTO Bank ··7781 (486:12412) at 320/411/840 (1x + 2x)',
      (tester) async {
    final fixture = _oneCardAndOneBankFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_add_one_time_accounts',
      _sheetHost(
        background: const V3SpendsPage(),
        sheet: const V3AddIncomeSheet(
          initialKind: IncomeKind.oneTime,
          initialDraft: V3AddIncomeDraft(
            name: 'Logo for Ria’s café',
            category: 'Freelance',
            source: 'Ria’s café',
            rawAmount: '40,000',
            accountRef: V3AccountFixture.bank7781Id,
            whose: V3IncomeWhose.you,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3AddIncomeSheet.saveButtonKey)),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });

  testWidgets(
      '11. Edit salary with raise & GOES INTO Bank ··7781 (486:12515) at 320/411/840 (1x + 2x)',
      (tester) async {
    final fixture = _oneCardAndOneBankFixture();
    final salary = fixture.incomes.firstWhere((i) => i.id == 'i1');
    final salaryAmts = fixture.incomeAmounts
        .where((a) => a.incomeId == 'i1')
        .toList(growable: false);
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_edit_salary_accounts',
      _sheetHost(
        background: const V3IncomePage(),
        sheet: V3EditSalarySheet(
          income: salary,
          existingAmounts: salaryAmts,
          initialRawAmountOverride: '3,40,000',
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3EditSalarySheet.saveButtonKey)),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });
}
