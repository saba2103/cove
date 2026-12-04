// V3.10b: the headers of Spends, Loans and Savings with the shared Back
// button, at 393 wide.
import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

// A short screen so the capture is the header and the top of the page.
const _width = [Size(393, 320)];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  testWidgets('Spends header with Back (393)', (tester) async {
    final f = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_header_spends',
      const V3SpendsPage(hasBottomNav: false),
      widths: _width,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('Loans header with Back (393)', (tester) async {
    final f = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_header_loans',
      const V3LoansPage(hasBottomNav: false),
      widths: _width,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('Savings header with Back (393)', (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_header_savings',
      const V3SavingsPage(hasBottomNav: false),
      widths: _width,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });
}
