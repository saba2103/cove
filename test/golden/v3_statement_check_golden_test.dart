import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

Widget _statementCheckSheetOverCardHost({
  required LocalAccount card,
  required CardCycleWindow cycle,
  required CardCycleSummary summary,
}) {
  return Stack(
    fit: StackFit.expand,
    children: [
      IgnorePointer(
        child: V3CardPage(accountId: card.id),
      ),
      const ColoredBox(color: V3Colors.scrim),
      Align(
        alignment: Alignment.bottomCenter,
        child: Builder(
          builder: (context) => ConstrainedBox(
            constraints: CoveMaxWidth.constraintsFor(context),
            child: V3StatementCheckSheet(
              card: card,
              cycle: cycle,
              summary: summary,
              onDismiss: () {},
            ),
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
    V3AutoPaymentOpenGate.resetTestState();
  });

  testWidgets(
      '1. Statement check sheet (486:34128) over Card page at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3AccountFixtures.today();
    final regalia = fixture.accountById(V3AccountFixture.cardRegaliaId)!;
    final cycle = computeLastPassedCardCycle(
      statementDay: regalia.statementDay!,
      today: fixture.now,
    );
    final summary = computeCardCycleSummary(
      card: regalia,
      cycle: cycle,
      expenses: fixture.expenses,
      subscriptions: fixture.subscriptions,
      payments: fixture.payments,
      today: fixture.now,
      homeCreatorId: fixture.home.createdBy,
    );

    await v3ScreenGoldenMatrix(
      tester,
      'v3_statement_check_sheet',
      _statementCheckSheetOverCardHost(
        card: regalia,
        cycle: cycle,
        summary: summary,
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Card page WITH Statement check card (486:34073) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3AccountFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_card_with_statement_check_card',
      const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3. Card page WITHOUT Statement check card — checked ("12 Oct statement checked · matched") at 320/411/840 (1x + 2x light)',
      (tester) async {
    final baseFixture = V3AccountFixtures.today();
    final checkedFixture = V3AccountFixture(
      scenario: baseFixture.scenario,
      base: baseFixture.base,
      accounts: baseFixture.accounts,
      statementChecks: <LocalStatementCheck>[
        LocalStatementCheck(
          id: 'g_chk_regalia_oct12',
          accountId: V3AccountFixture.cardRegaliaId,
          statementOn: '2026-10-12',
          cycleFrom: '2026-09-13',
          cycleTo: '2026-10-12',
          coveTotal: 26872.0,
          spendCount: 11,
          emiCount: 2,
          result: StatementCheckResult.matches.wireValue,
          checkedAt: DateTime.utc(2026, 10, 14, 10),
          checkedBy: V3AccountFixture.viewerUserId,
        ),
      ],
      expenses: baseFixture.expenses,
      subscriptions: baseFixture.subscriptions,
      payments: baseFixture.payments,
      incomes: baseFixture.incomes,
      incomeAmounts: baseFixture.incomeAmounts,
      incomeReceipts: baseFixture.incomeReceipts,
    );

    await v3ScreenGoldenMatrix(
      tester,
      'v3_card_without_statement_check_card_checked',
      const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
      overrides: checkedFixture.providerOverrides(),
      clock: Clock.fixed(checkedFixture.now),
    );
  });

  testWidgets(
      '4. Card page WITHOUT Statement check card — before statement date at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3AccountFixtures.statementNotIn();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_card_without_statement_check_card_not_in',
      const V3CardPage(accountId: V3AccountFixture.cardFutureStmtId),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
