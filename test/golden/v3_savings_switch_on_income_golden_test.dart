// V3.6i item 2 goldens: Income with savings switched on (real V3.6a fixture
// data, goals present).
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

Widget _sheetHost(Widget sheet) {
  return Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: V3Colors.scrim),
      Align(
        alignment: Alignment.bottomCenter,
        child: Builder(
          builder: (context) => ConstrainedBox(
            constraints: CoveMaxWidth.constraintsFor(context),
            child: sheet,
          ),
        ),
      ),
    ],
  );
}

Future<void> _captureAt(
  WidgetTester tester,
  String goldenPath,
  Key key,
) async {
  await Scrollable.ensureVisible(
    tester.element(find.byKey(key)),
    duration: Duration.zero,
  );
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(goldenPath));
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
  });

  testWidgets(
      '1. Income with goals: Give it a job / Change budget (486:12890) at 320/411/840',
      (tester) async {
    final fixture = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_with_goals',
      const V3IncomePage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) =>
          _captureAt(tester, goldenPath, V3IncomePage.changeBudgetButtonKey),
    );
  });

  testWidgets(
      '2. One-time income with "Put some aside?" goal chips (486:12412) at 320/411/840',
      (tester) async {
    final fixture = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_add_one_time_goals',
      _sheetHost(
        const V3AddIncomeSheet(
          initialKind: IncomeKind.oneTime,
          initialDraft: V3AddIncomeDraft(
            name: 'Logo for Ria’s café',
            category: 'Freelance',
            source: 'Ria’s café',
            rawAmount: '40,000',
            whose: V3IncomeWhose.you,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) =>
          _captureAt(tester, goldenPath, V3AddIncomeSheet.putAsideHelperKey),
    );
  });

  testWidgets('3. Edit salary with the raise card (486:13026) at 320/411/840',
      (tester) async {
    final fixture = V3SavingsFixtures.today();
    final salary = fixture.accountBase.incomes.firstWhere((i) => i.id == 'i1');
    final amounts = fixture.accountBase.incomeAmounts
        .where((a) => a.incomeId == 'i1')
        .toList(growable: false);
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_edit_salary_raise',
      _sheetHost(
        V3EditSalarySheet(
          income: salary,
          existingAmounts: amounts,
          initialRawAmountOverride: '3,40,000',
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) =>
          _captureAt(tester, goldenPath, V3EditSalarySheet.raiseCardKey),
    );
  });

  testWidgets(
      '4. Payday Give it a job with real savings (486:12632) at 320/411/840',
      (tester) async {
    final fixture = V3SavingsFixtures.today();
    await v3AtomGoldenMatrix(
      tester,
      'v3_give_it_a_job_sheet_savings',
      () => const V3GiveItAJobSheet(),
      height: 1200,
      padding: EdgeInsets.zero,
      alignment: Alignment.bottomCenter,
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
