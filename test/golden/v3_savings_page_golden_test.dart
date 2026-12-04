import 'package:clock/clock.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

Future<void> _captureAtTabs(
  WidgetTester tester,
  String goldenPath,
  Size size,
  double textScale,
) async {
  final position =
      tester.state<ScrollableState>(find.byType(Scrollable).first).position;
  position.jumpTo(0);
  await tester.pump();
  while (find.byKey(V3SavingsPage.tabsKey).evaluate().isEmpty &&
      position.pixels < position.maxScrollExtent) {
    position.jumpTo(position.pixels + 300);
    await tester.pump();
  }
  await Scrollable.ensureVisible(
    tester.element(find.byKey(V3SavingsPage.tabsKey)),
    duration: Duration.zero,
  );
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(goldenPath));
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('1. Savings, Goals tab (486:24091) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_savings_goals',
      const V3SavingsPage(),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('2. Savings, Goals grid (486:24091) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_savings_goals_grid',
      const V3SavingsPage(),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
      onCapture: _captureAtTabs,
    );
  });

  testWidgets('3. Savings, Portfolio tab (486:23678) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_savings_portfolio',
      const V3SavingsPage(initialTab: V3SavingsTab.portfolio),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
      onCapture: _captureAtTabs,
    );
  });

  testWidgets('4. Savings, missed saving on top (486:25090) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.missedPayment();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_savings_missed_saving',
      const V3SavingsPage(),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('5. Savings, day one (486:35875) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.dayOne();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_savings_day_one',
      const V3SavingsPage(),
      // V3.9b: 393 and the short 320 by 568 screen.
      widths: const [Size(393, 852), Size(320, 568), CoveWidth.phone, CoveWidth.wide],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });
}
