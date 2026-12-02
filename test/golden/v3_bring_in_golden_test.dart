import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

Widget _sheetHost(Widget sheet) => Scaffold(
      backgroundColor: V3Colors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: sheet,
              ),
            ),
          ),
        ],
      ),
    );

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('1. Bring in, pick what you have (486:25903) at 320/411/840',
      (tester) async {
    final f = V3SavingsFixtures.dayOne();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bring_in_1_pick',
      _sheetHost(
        const V3BringInSheet(initialPicks: V3BringInSamples.picks),
      ),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('2. Bring in, one kind (486:25949) at 320/411/840',
      (tester) async {
    // Today's household has the Bank ··7781 account the frame pays from.
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bring_in_2_one_kind',
      _sheetHost(
        V3BringInSheet(
          initialStep: 2,
          initialPicks: V3BringInSamples.picks,
          initialDrafts: V3BringInSamples.drafts(
            accountRef: V3AccountFixture.bank7781Id,
          ),
        ),
      ),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('3. Bring in, where you stand (486:26022) at 320/411/840',
      (tester) async {
    final f = V3SavingsFixtures.dayOne();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bring_in_3_where_you_stand',
      _sheetHost(
        V3BringInSheet(
          initialStep: 3,
          initialPicks: V3BringInSamples.picks,
          initialDrafts: V3BringInSamples.drafts(),
        ),
      ),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });
}
