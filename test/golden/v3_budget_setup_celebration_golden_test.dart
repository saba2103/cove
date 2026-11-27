import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/v3_budget_setup_celebration_test.dart'
    show buildBudgetHeldMonthEndFixture;
import 'golden_harness.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetWarnAtPercentNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
  });

  testWidgets(
      '1. Budget setup sheet (486:14304) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_budget_setup_sheet',
      Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: V3Shell(
              selected: V3NavPlace.money,
              onSelect: (_) {},
              onAdd: () {},
            ),
          ),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: const V3BudgetSetupSheet(),
              ),
            ),
          ),
        ],
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Budget setup sheet — categories & Save budget scrolled into view at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_budget_setup_sheet_categories',
      Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: V3Shell(
              selected: V3NavPlace.money,
              onSelect: (_) {},
              onAdd: () {},
            ),
          ),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: const V3BudgetSetupSheet(),
              ),
            ),
          ),
        ],
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3BudgetSetupSheet.saveButtonKey)),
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
      '3. Celebration — Budget held (486:15440) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = buildBudgetHeldMonthEndFixture();
    final celebrationData = BudgetHeldCelebrationData.fromTotals(
      totals: fixture.snapshotForMonth('2026-09').totals,
      hasPartner: true,
      partnerLabel: 'Ancy',
    );
    await v3ScreenGoldenMatrix(
      tester,
      'v3_budget_held_celebration',
      V3BudgetHeldCelebrationPage(data: celebrationData),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
