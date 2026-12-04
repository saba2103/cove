// V3.9d goldens: the two Add sheet headers whose picture changed, at 393 by
// 852 and 320 by 568, 1x and 2x text. One-time (486:25715) shows `savings`,
// New goal (486:25831) shows `home` (the target), both in a 54 box with no plate.
import 'package:clock/clock.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

const List<Size> _sizes = <Size>[Size(393, 852), Size(320, 568)];

Widget _host(Widget sheet) => Scaffold(
  backgroundColor: V3Colors.bg,
  body: Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: V3Colors.scrim),
      Align(alignment: Alignment.bottomCenter, child: sheet),
    ],
  ),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('One-time header (486:25715) at 393 and 320', (tester) async {
    final fixture = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_9d_add_one_time',
      _host(
        const V3SavingSheet(
          initialTab: V3SavingTab.oneTime,
          initialDraft: V3AddSavingDraft(
            kindKey: 'fixed_deposit',
            heldWith: 'SBI',
            rawAmount: '25000',
            onDate: '2026-10-21',
          ),
        ),
      ),
      widths: _sizes,
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets('New goal header (486:25831) at 393 and 320', (tester) async {
    final fixture = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_9d_add_new_goal',
      _host(
        const V3GoalSheet(
          initialDraft: V3AddGoalDraft(
            name: 'Europe trip',
            rawAmount: '300000',
            targetMonth: '2027-12',
            whoPutsIn: SavingPutInBy.both,
          ),
        ),
      ),
      widths: _sizes,
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
