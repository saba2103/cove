import 'package:clock/clock.dart';
import 'package:cove/v3/income/v3_income_page.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('1. Income — Today (486:12890) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3IncomeFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_today',
      const V3IncomePage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets('2. Income — Day one (486:35726) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3IncomeFixtures.dayOne();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_income_day_one',
      const V3IncomePage(),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
