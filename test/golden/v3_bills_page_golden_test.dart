import 'package:clock/clock.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  testWidgets('1. Bills — Today (486:16726) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today(
      includeYearlySetAsideBills: true,
    );
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_today',
      const V3BillsPage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Bills — Day one (486:35677 pattern, Mon 1 Jun) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.dayOne();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_day_one',
      const V3BillsPage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3. Bills — Missed a payment (Mon 26 Oct) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.missedPayment();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_missed_payment',
      const V3BillsPage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '4. Bills — Month end (Sun 1 Nov) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.monthEnd();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_month_end',
      const V3BillsPage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
