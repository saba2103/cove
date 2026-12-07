import 'dart:ui' show Size;
import 'package:clock/clock.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('1. Money — Today (486:12083) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3MoneyFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_money_today',
      V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
        enableAutoReport: false,
      ),
      overrides: fixture.providerOverrides(),
      // V3.13a: the graphs and the Expenses split at 393 and 320.
      widths: const [Size(393, 852), Size(320, 568), CoveWidth.phone, CoveWidth.wide],
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Money — Day one (486:35677, Mon 1 Jun) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3MoneyFixtures.dayOne();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_money_day_one',
      V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
        enableAutoReport: false,
      ),
      // V3.9b: 393 and the short 320 by 568 screen.
      widths: const [Size(393, 852), Size(320, 568), CoveWidth.phone, CoveWidth.wide],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3. Money — Over budget (Fri 30 Oct) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3MoneyFixtures.overBudget();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_money_over_budget',
      V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
        enableAutoReport: false,
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '4. Money — Month end (Sun 1 Nov) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3MoneyFixtures.monthEnd();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_money_month_end',
      V3Shell(
        selected: V3NavPlace.money,
        onSelect: (_) {},
        onAdd: () {},
        enableAutoReport: false,
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
