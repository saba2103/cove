import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

V3SpendFixture _buildOneSpendMonthFixture() {
  final base = V3SpendFixtures.today();
  final singleSpend = LocalExpense(
    id: 'golden_one_spend',
    homeId: V3SpendFixture.homeId,
    title: 'Third Wave Coffee',
    amount: 380,
    currency: 'INR',
    paidBy: V3SpendFixture.viewerUserId,
    splitRatio: 0.5,
    expenseDate: DateTime(2026, 10, 5, 10, 15),
    category: 'Eating out',
    paymentMethod: 'upi',
    isTransfer: false,
    createdAt: DateTime(2026, 10, 5, 10, 15),
  );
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
    expenses: <LocalExpense>[singleSpend],
    subscriptions: base.subscriptions,
  );
}

V3SpendFixture _buildLongMonthFixture({int count = 240}) {
  final base = V3SpendFixtures.today();
  final now = DateTime(2026, 10, 30, 20, 0);
  const categories = <String>[
    'Groceries',
    'Eating out',
    'Fuel',
    'Home',
    'Pets',
    'Health',
    'Travel',
    'Gifts',
  ];
  const methods = <String>['upi', 'card', 'cash', 'bank_transfer'];
  const titles = <String>[
    'Blinkit, milk and fruit',
    'Auto to Indiranagar',
    'Third Wave Coffee',
    'Fresh vegetables',
    "Lyla's treats",
    'Pharmacy run',
    'Metro top-up',
    'Flowers for home',
  ];

  final expenses = List<LocalExpense>.generate(count, (idx) {
    final day = ((idx * 30) ~/ count) + 1;
    final dt = DateTime(2026, 10, day, 8 + (idx % 12), (idx * 5) % 60);
    return LocalExpense(
      id: 'golden_long_$idx',
      homeId: V3SpendFixture.homeId,
      title: titles[idx % titles.length],
      amount: 160.0 + ((idx % 18) * 55.0),
      currency: 'INR',
      paidBy: idx.isEven
          ? V3SpendFixture.viewerUserId
          : V3SpendFixture.partnerUserId,
      splitRatio: 0.5,
      expenseDate: dt,
      category: categories[idx % categories.length],
      paymentMethod: methods[idx % methods.length],
      isTransfer: false,
      createdAt: dt,
    );
  });

  return V3SpendFixture(
    scenario: V3SpendScenario.overBudget,
    now: now,
    activeMonth: '2026-10',
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    expenses: expenses,
    subscriptions: base.subscriptions,
  );
}

V3GoldenCaptureCallback _scrollToTabsAndCapture(V3SpendsTab tab) {
  return (tester, goldenPath, size, textScale) async {
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(V3SpendsPage.pageKey),
        matching: find.byType(Scrollable),
      ),
    );
    scrollable.position.jumpTo(0.0);
    await tester.pumpAndSettle();

    final tabChip = find.byKey(V3SpendsPage.tabChipKey(tab));
    await Scrollable.ensureVisible(
      tester.element(tabChip),
      alignment: 0.04,
      duration: Duration.zero,
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile(goldenPath),
    );
  };
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
      '1. Spends Daily tab — Today (486:13618, spends on many days) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_daily_today',
      V3Shell(
        selected: V3NavPlace.money,
        initialSpendsTab: V3SpendsTab.daily,
        onSelect: (_) {},
        onAdd: () {},
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: _scrollToTabsAndCapture(V3SpendsTab.daily),
    );
  });

  testWidgets(
      '2. Spends Daily tab — Month with one spend (quiet days + marked Today) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = _buildOneSpendMonthFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_daily_one_spend',
      V3Shell(
        selected: V3NavPlace.money,
        initialSpendsTab: V3SpendsTab.daily,
        onSelect: (_) {},
        onAdd: () {},
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: _scrollToTabsAndCapture(V3SpendsTab.daily),
    );
  });

  testWidgets(
      '3. Spends All tab — Today (486:13798, spends on many days) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_all_today',
      V3Shell(
        selected: V3NavPlace.money,
        initialSpendsTab: V3SpendsTab.all,
        onSelect: (_) {},
        onAdd: () {},
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: _scrollToTabsAndCapture(V3SpendsTab.all),
    );
  });

  testWidgets(
      '4. Spends All tab — Month with one spend at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = _buildOneSpendMonthFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_all_one_spend',
      V3Shell(
        selected: V3NavPlace.money,
        initialSpendsTab: V3SpendsTab.all,
        onSelect: (_) {},
        onAdd: () {},
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: _scrollToTabsAndCapture(V3SpendsTab.all),
    );
  });

  testWidgets(
      '5. Spends All tab — Very long month (240 spends) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = _buildLongMonthFixture(count: 240);
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_all_long_month',
      V3Shell(
        selected: V3NavPlace.money,
        initialSpendsTab: V3SpendsTab.all,
        onSelect: (_) {},
        onAdd: () {},
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: _scrollToTabsAndCapture(V3SpendsTab.all),
    );
  });

  testWidgets(
      '6. Spends Day sheet — Today (486:13246, Wed 21 Oct) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_day_sheet',
      Stack(
        fit: StackFit.expand,
        children: [
          V3Shell(
            selected: V3NavPlace.money,
            initialSpendsTab: V3SpendsTab.daily,
            onSelect: (_) {},
            onAdd: () {},
          ),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: V3DaySpendSheet(
              date: DateTime(2026, 10, 21),
              monthOverride: '2026-10',
              onDismiss: () {},
            ),
          ),
        ],
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
