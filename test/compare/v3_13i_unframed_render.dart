// V3.13i item 5: a 393-wide render of the Phase 13 state built without a
// design that no golden shows: the month menu at 200 percent text.
// Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_13i_unframed_render.dart
import 'package:clock/clock.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_dropdown_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_spends_search_filter_month_picker_golden_test.dart' show buildFiveMonthMenuFixture;

const _out = '../../build/compare/V3.13i/unframed';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('month menu at 200 percent text, 393 wide', (tester) async {
    final fixture = buildFiveMonthMenuFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_13i_month_menu_200',
      const V3SpendsPage(),
      widths: const [Size(393, 852)],
      textScales: const [2.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, path, size, scale) async {
        await tester.tap(find.byKey(V3SpendsPage.monthPillKey));
        await tester.pumpAndSettle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/month_menu_200pct.393.png'));
        V3MenuHost.close();
        await tester.pumpAndSettle();
      },
    );
  });
}
