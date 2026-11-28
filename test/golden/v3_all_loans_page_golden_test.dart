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
    V3SelectedLoanSortNotifier.resetTestState();
  });

  testWidgets(
      '1. All loans — By who (486:16944, all 19) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_all_loans_by_who',
      const V3AllLoansPage(),
      overrides: fixture.providerOverrides(loanSort: LoanSortMode.byWho),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. All loans — Ends first at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_all_loans_ends_first',
      const V3AllLoansPage(),
      overrides: fixture.providerOverrides(loanSort: LoanSortMode.endsFirst),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3. All loans — Biggest at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_all_loans_biggest',
      const V3AllLoansPage(),
      overrides: fixture.providerOverrides(loanSort: LoanSortMode.biggest),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '4. All loans — You folded (486:18610) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_all_loans_you_folded',
      const V3AllLoansPage(),
      overrides: fixture.providerOverrides(
        loanSort: LoanSortMode.byWho,
        loanFoldedGroups: const <CommitmentWhoPays>{CommitmentWhoPays.you},
      ),
      clock: Clock.fixed(fixture.now),
    );
  });
}
