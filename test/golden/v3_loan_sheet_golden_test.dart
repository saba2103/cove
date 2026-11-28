import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

Widget _sheetBackdropHost(Widget sheet) {
  return Stack(
    fit: StackFit.expand,
    children: [
      const IgnorePointer(
        child: V3LoansPage(),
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

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
    V3SelectedLoanPlanStrategyNotifier.resetTestState();
  });

  testWidgets(
      '1a. New loan — Bank loan top (486:23450) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_add_bank_loan',
      _sheetBackdropHost(
        const V3LoanSheet(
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
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '1b. New loan — Bank loan scrolled to summary, share of pay, optional & Save loan (486:21484 + 486:23450) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_add_bank_loan_bottom',
      _sheetBackdropHost(
        const V3LoanSheet(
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
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3LoanSheet.saveButtonKey)),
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
      '2. New loan — Card EMI (I pay it locked + Bought for / Interest / Order number) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_add_card_emi',
      _sheetBackdropHost(
        const V3LoanSheet(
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
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3LoanSheet.saveButtonKey)),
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
      '3. New loan — Merchant EMI at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_add_merchant_emi',
      _sheetBackdropHost(
        const V3LoanSheet(
          initialLoanType: CommitmentLoanType.merchantEmi,
          initialDraft: V3AddLoanDraft(
            name: 'Sofa EMI',
            rawAmount: '4000',
            loanType: CommitmentLoanType.merchantEmi,
            lender: 'Bajaj Finserv',
            dueDay: 5,
            markedHow: CommitmentMarkedHow.auto,
            whoPays: CommitmentWhoPays.both,
            tenure: 12,
            paidInstallments: 3,
            loanAmount: 48000,
            interestKind: CommitmentInterestKind.noCost,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '4. Due on picker sheet (486:21617) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_due_on_picker',
      _sheetBackdropHost(
        V3LoanDueOnPickerSheet(
          initialDay: 10,
          today: fixture.now,
          onDone: (_) {},
          onCancel: () {},
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '5a. Edit loan sheet top at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.carLoanAutoDebit();
    final carLoan = fixture.subscriptions.firstWhere((s) => s.id == 'e_car');
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_edit_sheet',
      _sheetBackdropHost(
        V3LoanSheet(existingSubscription: carLoan),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '5b. Edit loan sheet scrolled to Save changes, Close it early & Delete this loan at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.carLoanAutoDebit();
    final carLoan = fixture.subscriptions.firstWhere((s) => s.id == 'e_car');
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_edit_sheet_bottom',
      _sheetBackdropHost(
        V3LoanSheet(existingSubscription: carLoan),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3LoanSheet.deleteButtonKey)),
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
