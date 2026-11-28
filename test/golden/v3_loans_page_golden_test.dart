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

  testWidgets('1. Loans — Today (486:16857) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_today',
      const V3LoansPage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Loans — Missed a payment (486:21381, Mon 26 Oct) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.missedPayment();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_missed_payment',
      const V3LoansPage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3. Loans — Day one (486:35826, Mon 1 Jun) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.dayOne();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_loans_day_one',
      const V3LoansPage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
