// V3.13d: Spends and Money with the month menu open, at 393 x 852 and
// 320 x 568 (compare: Figma 692:18226, menu 692:18379).
import 'package:clock/clock.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/money/v3_money_page.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_dropdown_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';
import 'v3_spends_search_filter_month_picker_golden_test.dart'
    show buildFiveMonthMenuFixture;

const List<Size> _sizes = <Size>[Size(393, 852), Size(320, 568)];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> openThenMatch(
    WidgetTester tester,
    Key pill,
    String path,
  ) async {
    await tester.tap(find.byKey(pill));
    await tester.pumpAndSettle();
    expect(find.byKey(V3MonthMenu.menuKey), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
    // The harness keeps the same Navigator between sizes: close the menu.
    V3MenuHost.close();
    await tester.pumpAndSettle();
  }

  testWidgets('Spends with the month menu open', (tester) async {
    final fixture = buildFiveMonthMenuFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_13d_spends_month_menu',
      const V3SpendsPage(),
      widths: _sizes,
      textScales: const [1.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, path, size, scale) =>
          openThenMatch(tester, V3SpendsPage.monthPillKey, path),
    );
  });

  testWidgets('Money with the month menu open', (tester) async {
    final fixture = V3MoneyFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_13d_money_month_menu',
      const V3MoneyPage(),
      widths: _sizes,
      textScales: const [1.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, path, size, scale) =>
          openThenMatch(tester, V3MoneyPage.monthPillKey, path),
    );
  });
}
