import 'package:clock/clock.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// V3.21b: the All tab with Who spent on you (from the pill on "only mine"):
/// Both spends at your half with the full amount small and struck out
/// (PROPOSED 2, NO-FRAME); one person's spends at their one amount.
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('All tab, pick on you, shared spends at half (393 and 320)',
      (tester) async {
    final base = V3SpendFixtures.today();
    // Every third spend is one person's; the rest stay Both.
    var i = 0;
    final fixture = V3SpendFixture(
      scenario: base.scenario,
      now: base.now,
      activeMonth: base.activeMonth,
      home: base.home,
      authUser: base.authUser,
      viewerProfile: base.viewerProfile,
      partnerProfile: base.partnerProfile,
      viewerAvatar: base.viewerAvatar,
      partnerAvatar: base.partnerAvatar,
      budgetRows: base.budgetRows,
      expenses: [
        for (final e in base.expenses)
          (i++ % 3 == 0) ? e.copyWith(splitRatio: 0.0) : e,
      ],
      subscriptions: base.subscriptions,
    );
    await v3ScreenGoldenMatrix(
      tester,
      'v3_21b_spends_all_tab_pick_shared',
      const Scaffold(
        backgroundColor: V3Colors.bg,
        body: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
              sliver: V3SpendsAllTab(),
            ),
          ],
        ),
      ),
      widths: const [Size(393, 852), Size(320, 568)],
      overrides: [
        ...fixture.providerOverrides(),
        v3ViewProvider.overrideWith(() => V3ViewController(V3View.viewer)),
      ],
      clock: Clock.fixed(fixture.now),
    );
  });
}
