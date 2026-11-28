import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  testWidgets(
      '1. Loan page — Car loan, bank auto-debit (486:19272) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.carLoanAutoDebit();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loan_page_car_auto_debit',
      const V3LoanPage(subscriptionId: 'e_car'),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Loan page — Wedding loan, bank paid by you (486:18995) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loan_page_wedding_by_you',
      const V3LoanPage(subscriptionId: 'e1'),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3. Loan page — iPhone EMI, card EMI (486:19145) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loan_page_iphone_card_emi',
      const V3LoanPage(subscriptionId: 'e7'),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '4. Loan page — Wedding loan, missed (486:21219, Mon 26 Oct) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.missedPayment();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loan_page_wedding_missed',
      const V3LoanPage(subscriptionId: 'e1'),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
