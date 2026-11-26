import 'package:clock/clock.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// Calm on-track variant of [V3SpendFixtures.today] (`Wed 21 Oct 2026`,
/// `₹24,740` of `₹50,000`, `Lasts till 31 Oct`).
V3SpendFixture _buildOnTrackTodayFixture() {
  final base = V3SpendFixtures.today();
  final filtered = base.expenses
      .where((e) => e.id != 's12' && e.id != 's25')
      .toList(growable: false);
  return V3SpendFixture(
    scenario: V3SpendScenario.today,
    now: base.now,
    activeMonth: base.activeMonth,
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    expenses: filtered,
    subscriptions: base.subscriptions,
  );
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('1. Spends — Today (on pace) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = _buildOnTrackTodayFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_today',
      V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets('2. Spends — Day one (486:15382) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.dayOne();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_day_one',
      V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3. Spends — Heading over (486:13469 / 486:16228) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_heading_over',
      V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '4. Spends — Over budget (486:14549) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.overBudget();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_over_budget',
      V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '5. Category detail — Over budget (Eating out, 486:13978) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_category_over_budget',
      const V3SpendCategoryDetailPage(categoryLabel: 'Eating out'),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '6. Category detail — No budget (Travel) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_category_no_budget',
      const V3SpendCategoryDetailPage(categoryLabel: 'Travel'),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '7. Spends — Empty Categories tab (Month end 1 Nov) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.monthEnd();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_categories_empty',
      V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
