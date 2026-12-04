import 'dart:ui' show Size;
import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/savings/saving_fixtures.dart';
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
      '1. Accounts and cards list (486:33983) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3AccountFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_accounts_and_cards_list',
      const V3AccountsAndCardsPage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Card — HDFC Regalia (486:34073) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3AccountFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_accounts_card_hdfc_regalia',
      const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3. Bank account — Bank ··7781 (486:34200) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3AccountFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_accounts_bank_7781',
      const V3BankAccountPage(accountId: V3AccountFixture.bank7781Id),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '4. Accounts and cards — Day one (486:36226) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3AccountFixtures.dayOne();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_accounts_day_one',
      const V3AccountsAndCardsPage(),
      // V3.9b: 393 and the short 320 by 568 screen.
      widths: const [Size(393, 852), Size(320, 568), CoveWidth.phone, CoveWidth.wide],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '5. Bank account with SIP rows by goal (486:34200, V3.6i) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SavingsFixtures.forScenario(V3SavingsScenario.today);
    await v3ScreenGoldenMatrix(
      tester,
      'v3_accounts_bank_7781_with_sips',
      const V3BankAccountPage(accountId: V3AccountFixture.bank7781Id),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
