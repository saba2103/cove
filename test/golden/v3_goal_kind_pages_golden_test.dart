import 'package:clock/clock.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';
import '../v3/saving_sheet_harness.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('1. Goal, on track (486:24469) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_goal_on_track',
      goalSheetHost(V3SavingsFixture.giftGoalId),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('2. Goal, missed a month (486:24632) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.missedPayment();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_goal_missed_a_month',
      goalSheetHost(V3SavingsFixture.giftGoalId),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('3. Goal, reached (486:24808) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.oneGoalReached();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_goal_reached',
      goalSheetHost(V3SavingsFixture.giftGoalId),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('4. Kind, Mutual funds (486:24978) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_kind_mutual_funds',
      holdingSheetHost('mutual_funds', name: 'Mutual funds'),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });
}
