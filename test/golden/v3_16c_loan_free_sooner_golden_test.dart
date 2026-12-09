// V3.16c goldens at 393 and 320: Loans with Get loan-free sooner (692:20429)
// on No extra, and with +₹5K picked (692:20528: the zero-months line and the
// which-loan line).
import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanPlanStrategyNotifier.resetTestState();
  });

  Future<void> loans(WidgetTester tester, String name, int extra) {
    final f = V3CommitmentFixtures.today();
    return v3ScreenGoldenMatrix(
      tester,
      name,
      const V3LoansPage(hasBottomNav: false),
      widths: const [Size(393, 2800), Size(320, 3200)],
      textScales: const [1.0],
      overrides: f.providerOverrides(loanExtraChip: extra),
      clock: Clock.fixed(f.now),
    );
  }

  testWidgets('Loans, Get loan-free sooner, No extra', (tester) async {
    await loans(tester, 'v3_16c_loans_no_extra', 0);
    expect(find.byKey(V3LoansPage.whichLoanLineKey), findsNothing);
  });

  testWidgets('Loans, Get loan-free sooner, +₹5K picked', (tester) async {
    await loans(tester, 'v3_16c_loans_plus_5k', 5000);
    expect(find.byKey(V3LoansPage.whichLoanLineKey), findsOneWidget);
  });
}
