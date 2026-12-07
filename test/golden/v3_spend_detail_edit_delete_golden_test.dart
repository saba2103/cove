import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_item_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
      '1. Spend detail — Toit (486:14023) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spend_detail_toit',
      V3ItemSheetPreview(
        background: const IgnorePointer(child: V3SpendsPage()),
        page: V3SpendSheet.pageById('s35', name: 'Toit'),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Edit spend sheet — Toit (486:14073) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.today();
    final toit = fixture.expenses.firstWhere((e) => e.id == 's35');
    await v3ScreenGoldenMatrix(
      tester,
      'v3_edit_spend_sheet',
      Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(child: V3SpendsPage()),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: V3EditSpendSheet(
                  expense: toit,
                  onClose: (_) {},
                ),
              ),
            ),
          ),
        ],
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3. Delete this spend sheet — Toit (486:14128) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3SpendFixtures.today();
    final toit = fixture.expenses.firstWhere((e) => e.id == 's35');
    await v3ScreenGoldenMatrix(
      tester,
      'v3_delete_spend_sheet',
      Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(child: V3SpendsPage()),
          const ColoredBox(color: V3Colors.scrim),
          // V3.14a: a centred pop-up, 20 from each side.
          Center(
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: Padding(
                  padding: const EdgeInsets.all(V3Space.pageMargin),
                  child: V3DeleteSpendSheet(
                    expense: toit,
                    onConfirmDelete: () {},
                    onKeepIt: () {},
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      // V3.14a: Delete this spend at 393 and 320.
      widths: const [Size(393, 852), Size(320, 568)],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
