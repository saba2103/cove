// V3.16h goldens at 393 and 320: Bills with the one top card (692:19967),
// Income (692:14603), Money's labels (692:13559), the category card with the
// hairline track over and under its budget (692:16264), the goal with its ring
// on track and reached (692:28704), and Mutual funds with the growth line
// (692:30542).
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income_page.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/money/v3_money_page.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// Mutual funds with a worth typed at the start of each month since May, so
/// the growth line has real points (worth now is unchanged: it reads the
/// newest value, 1 Oct).
V3SavingsFixture _withMonthlyWorth(V3SavingsFixture f) {
  const worths = [208000.0, 214500.0, 221000.0, 229800.0, 236200.0];
  return V3SavingsFixture(
    scenario: f.scenario,
    accountBase: f.accountBase,
    kindRows: f.kindRows,
    goals: f.goals,
    plans: f.plans,
    entries: f.entries,
    values: [
      ...f.values,
      for (var i = 0; i < worths.length; i++)
        LocalSavingValue(
          id: 'val_mf_m${i + 5}',
          homeId: V3SavingsFixture.homeId,
          kindKey: 'mutual_funds',
          worth: worths[i],
          asOn: '2026-0${i + 5}-01',
          createdAt: DateTime.utc(2026, i + 5),
          createdBy: V3SavingsFixture.viewerUserId,
        ),
    ],
    subscriptions: f.subscriptions,
    payments: f.payments,
  );
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  setUp(V3SavingCelebrationActedNotifier.resetTestState);

  const tall = [Size(393, 1500), Size(320, 1800)];
  const phone = [Size(393, 852), Size(320, 568)];

  Future<void> shot(
    WidgetTester tester,
    String name,
    Widget screen,
    List<Override> overrides,
    DateTime now, {
    List<Size> widths = tall,
  }) =>
      v3ScreenGoldenMatrix(
        tester,
        name,
        V3ToastHost(child: screen),
        widths: widths,
        textScales: const [1.0],
        overrides: overrides,
        clock: Clock.fixed(now),
      );

  Widget sheet(V3ItemPage page, {Widget? behind}) => V3ItemSheetPreview(
        background: behind ?? const ColoredBox(color: V3Colors.bg),
        page: page,
      );

  testWidgets('Bills, the one top card', (tester) async {
    final f = V3CommitmentFixtures.today();
    await shot(tester, 'v3_16h_bills', const V3BillsPage(),
        f.providerOverrides(), f.now);
  });

  testWidgets('Income, the one top card', (tester) async {
    final f = V3IncomeFixtures.today();
    await shot(tester, 'v3_16h_income', const V3IncomePage(),
        f.providerOverrides(), f.now);
  });

  testWidgets('Money, one label style', (tester) async {
    final f = V3MoneyFixtures.today();
    await shot(tester, 'v3_16h_money', const V3MoneyPage(),
        f.providerOverrides(), f.now);
  });

  testWidgets('Category over its budget', (tester) async {
    final f = V3SpendFixtures.today();
    await shot(
      tester,
      'v3_16h_category_over',
      sheet(V3SpendCategorySheet.page(categoryLabel: 'Eating out'),
          behind: const IgnorePointer(child: V3SpendsPage())),
      f.providerOverrides(),
      f.now,
      widths: phone,
    );
  });

  testWidgets('Category under its budget', (tester) async {
    final f = V3SpendFixtures.today();
    await shot(
      tester,
      'v3_16h_category_under',
      sheet(V3SpendCategorySheet.page(categoryLabel: 'Groceries'),
          behind: const IgnorePointer(child: V3SpendsPage())),
      f.providerOverrides(),
      f.now,
      widths: phone,
    );
  });

  V3ItemPage goal() => V3GoalItem.pageById(V3SavingsFixture.giftGoalId,
      name: 'Amma & Appa’s gift');

  testWidgets('Goal with its ring, on track', (tester) async {
    final f = V3SavingsFixtures.today();
    await shot(tester, 'v3_16h_goal_on_track', sheet(goal()),
        f.providerOverrides(), f.now,
        widths: phone);
  });

  testWidgets('Goal with its ring, reached', (tester) async {
    final f = V3SavingsFixtures.oneGoalReached();
    await shot(tester, 'v3_16h_goal_reached', sheet(goal()),
        f.providerOverrides(), f.now,
        widths: phone);
  });

  testWidgets('Mutual funds with the growth line', (tester) async {
    final f = _withMonthlyWorth(V3SavingsFixtures.today());
    await shot(
      tester,
      'v3_16h_holding_growth',
      sheet(V3HoldingItem.pageById('mutual_funds', name: 'Mutual funds')),
      f.providerOverrides(),
      f.now,
      widths: phone,
    );
  });
}
