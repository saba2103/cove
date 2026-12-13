import 'package:clock/clock.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// V3.21c: the Day sheet and the Category sheet with Who spent on you (from
/// the pill on "only mine"). Your spends normal (Both at your half, the full
/// amount struck), Ancy's own spends dimmed under "Ancy's" (PROPOSED 3,
/// NO-FRAME); at 393 and 320.
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 568)];
  final base = V3SpendFixtures.today();
  // Ancy's spends are hers alone; Saba's stay Both.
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
        e.paidBy == V3SpendFixture.partnerUserId
            ? e.copyWith(splitRatio: 0.0)
            : e,
    ],
    subscriptions: base.subscriptions,
  );
  final overrides = [
    ...fixture.providerOverrides(),
    v3ViewProvider.overrideWith(() => V3ViewController(V3View.viewer)),
  ];

  testWidgets('Day sheet, pick on you (393 and 320)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_21c_day_sheet_pick',
      Stack(
        fit: StackFit.expand,
        children: [
          const V3SpendsPage(initialTab: V3SpendsTab.daily),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: V3DaySpendSheet(
              date: DateTime(2026, 10, 21),
              monthOverride: '2026-10',
              onDismiss: () {},
              followsPick: true,
            ),
          ),
        ],
      ),
      widths: widths,
      textScales: const [1.0],
      overrides: overrides,
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets('Category sheet, pick on you (393 and 320)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_21c_category_sheet_pick',
      V3ItemSheetPreview(
        background: const IgnorePointer(child: V3SpendsPage()),
        page: V3SpendCategorySheet.page(
          categoryLabel: 'Eating out',
          followsPick: true,
        ),
      ),
      widths: widths,
      textScales: const [1.0],
      overrides: overrides,
      clock: Clock.fixed(fixture.now),
      onCapture: (t, path, _, _) async {
        await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
        await t.pumpWidget(const SizedBox());
      },
    );
  });
}
