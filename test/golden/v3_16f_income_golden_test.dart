// V3.16f goldens at 393 and 320: Income leading with Unplanned (692:14603),
// over the pay, with Money on the way (692:15224) and a skipped salary;
// One-time income, expected (692:15084); How do you get paid? (692:15205);
// and Plan it over the pay (692:32535).
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/savings/v3_savings.dart'
    show v3ComingUpSummaryProvider;
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/v3_16f_fixtures.dart';
import 'golden_harness.dart';

Widget _over(Widget child, {Alignment align = Alignment.bottomCenter}) =>
    Stack(
      fit: StackFit.expand,
      children: [
        const IgnorePointer(child: V3IncomePage()),
        const ColoredBox(color: V3Colors.scrim),
        Align(
          alignment: align,
          child: Builder(
            builder: (context) => ConstrainedBox(
              constraints: CoveMaxWidth.constraintsFor(context),
              child: align == Alignment.center
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: V3Space.pageMargin,
                      ),
                      child: child,
                    )
                  : child,
            ),
          ),
        ),
      ],
    );

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
  });

  const tall = [Size(393, 1500), Size(320, 1800)];
  const phone = [Size(393, 852), Size(320, 568)];

  Future<void> page(
    WidgetTester tester,
    String name,
    V3MoneyFixture f, {
    List<MoneyGoalSummary>? goals,
  }) =>
      v3ScreenGoldenMatrix(
        tester,
        name,
        const V3IncomePage(),
        widths: tall,
        textScales: const [1.0],
        overrides: f.providerOverrides(goals: goals),
        clock: Clock.fixed(f.now),
      );

  testWidgets('Income, Unplanned', (tester) async {
    await page(
      tester,
      'v3_16f_income',
      V3IncomeFixtures.today(),
      goals: V3IncomeFixtures.sampleGoals,
    );
  });

  testWidgets('Income, over the pay', (tester) async {
    await page(
      tester,
      'v3_16f_income_over',
      V3IncomeFixtures.overBudget(),
      goals: V3IncomeFixtures.sampleGoals,
    );
  });

  testWidgets('Income, Money on the way', (tester) async {
    await page(
      tester,
      'v3_16f_income_on_the_way',
      onTheWayFixture(),
      goals: V3IncomeFixtures.sampleGoals,
    );
  });

  testWidgets('Income, a skipped salary', (tester) async {
    await page(tester, 'v3_16f_income_skipped', skippedSalaryFixture());
  });

  testWidgets('Add income, one-time expected', (tester) async {
    final f = V3IncomeFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16f_add_income_expected',
      _over(
        const V3AddIncomeSheet(
          initialKind: IncomeKind.oneTime,
          initialExpected: true,
          initialDraft: V3AddIncomeDraft(
            name: 'Logo for Ria’s café',
            category: 'Freelance',
            source: 'Ria’s café',
            rawAmount: '40,000',
          ),
        ),
      ),
      widths: phone,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('How do you get paid?', (tester) async {
    final f = V3IncomeFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16f_how_paid',
      _over(const V3HowDoYouGetPaidPopup(), align: Alignment.center),
      widths: phone,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('Plan it, over the pay', (tester) async {
    final f = V3IncomeFixtures.overBudget();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16f_plan_over',
      _over(const V3GiveItAJobSheet(monthOverride: '2026-10')),
      widths: const [Size(393, 1000), Size(320, 1100)],
      textScales: const [1.0],
      overrides: [
        ...f.providerOverrides(goals: V3IncomeFixtures.sampleGoals),
        v3ComingUpSummaryProvider.overrideWithValue(savingsComingUp()),
      ],
      clock: Clock.fixed(f.now),
    );
  });
}
