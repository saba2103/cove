import 'package:clock/clock.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// Builds the celebration page from the fixture's providers.
class _Celebration extends ConsumerWidget {
  final String goalId;
  const _Celebration(this.goalId);

  @override
  Widget build(BuildContext context, WidgetRef ref) => V3SavingCelebrationPage(
    goalId: goalId,
    initialData: ref.read(v3SavingCelebrationForGoalProvider(goalId))!,
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    '1. Celebration, Goal reached (486:26221) at 320/411/840 (1x + 2x)',
    (tester) async {
      final f = V3SavingsFixtures.oneGoalReached();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_saving_celebration_goal_reached',
        const _Celebration(V3SavingsFixture.giftGoalId),
        overrides: f.providerOverrides(),
        clock: Clock.fixed(f.now),
      );
    },
  );

  testWidgets(
    '2. Celebration, Emergency fund full (486:26244) at 320/411/840 (1x + 2x)',
    (tester) async {
      final f = V3SavingsFixtures.oneFundFull();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_saving_celebration_fund_full',
        const _Celebration(V3SavingsFixture.emergencyGoalId),
        overrides: f.providerOverrides(),
        clock: Clock.fixed(f.now),
      );
    },
  );

  testWidgets(
    '3. Savings with the goal-reached card on top at 320/411/840 (1x + 2x)',
    (tester) async {
      final f = V3SavingsFixtures.oneGoalReached();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_savings_goal_reached_card',
        const V3SavingsPage(),
        overrides: f.providerOverrides(),
        clock: Clock.fixed(f.now),
      );
    },
  );
}
