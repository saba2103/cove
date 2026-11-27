import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

Widget _sheetBackdropHost(Widget sheet) {
  return Stack(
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
            child: sheet,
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
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
  });

  testWidgets(
      '1a. Add income — Every month top (486:12310) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3MoneyFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_add_every_month',
      _sheetBackdropHost(
        const V3AddIncomeSheet(
          initialKind: IncomeKind.monthly,
          initialDraft: V3AddIncomeDraft(
            name: 'Salary',
            category: 'Salary',
            source: 'Studio Nine',
            rawAmount: '3,20,000',
            dayOfMonth: 1,
            markedHow: IncomeMarkedHow.auto,
            whose: V3IncomeWhose.you,
            visibility: IncomeVisibility.amount,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '1b. Add income — Every month scrolled to Save income (486:12310) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3MoneyFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_add_every_month_bottom',
      _sheetBackdropHost(
        const V3AddIncomeSheet(
          initialKind: IncomeKind.monthly,
          initialDraft: V3AddIncomeDraft(
            name: 'Salary',
            category: 'Salary',
            source: 'Studio Nine',
            rawAmount: '3,20,000',
            dayOfMonth: 1,
            markedHow: IncomeMarkedHow.auto,
            whose: V3IncomeWhose.you,
            visibility: IncomeVisibility.amount,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3AddIncomeSheet.saveButtonKey)),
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
      '2a. Add income — One-time top (486:12412) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3MoneyFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_add_one_time',
      _sheetBackdropHost(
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
    );
  });

  testWidgets(
      '2b. Add income — One-time scrolled to Save income (486:12412) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3MoneyFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_add_one_time_bottom',
      _sheetBackdropHost(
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
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3AddIncomeSheet.saveButtonKey)),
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
      '3a. Edit salary top (486:12515) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3MoneyFixtures.today();
    final salary = fixture.incomes.firstWhere((i) => i.id == 'i1');
    final salaryAmts = fixture.incomeAmounts
        .where((a) => a.incomeId == 'i1')
        .toList(growable: false);
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_edit_salary',
      _sheetBackdropHost(
        V3EditSalarySheet(
          income: salary,
          existingAmounts: salaryAmts,
          initialRawAmountOverride: '3,40,000',
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3b. Edit salary scrolled to Save changes & Stop this salary (486:12515) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3MoneyFixtures.today();
    final salary = fixture.incomes.firstWhere((i) => i.id == 'i1');
    final salaryAmts = fixture.incomeAmounts
        .where((a) => a.incomeId == 'i1')
        .toList(growable: false);
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_edit_salary_bottom',
      _sheetBackdropHost(
        V3EditSalarySheet(
          income: salary,
          existingAmounts: salaryAmts,
          initialRawAmountOverride: '3,40,000',
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3EditSalarySheet.stopButtonKey)),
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
      '4. Edit a one-time income (486:13195) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3MoneyFixtures.today();
    final oneTime = fixture.incomes.firstWhere((i) => i.id == 'i3');
    final oneTimeAmts = fixture.incomeAmounts
        .where((a) => a.incomeId == 'i3')
        .toList(growable: false);
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_edit_one_time',
      _sheetBackdropHost(
        V3EditOneTimeIncomeSheet(
          income: oneTime,
          existingAmounts: oneTimeAmts,
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
