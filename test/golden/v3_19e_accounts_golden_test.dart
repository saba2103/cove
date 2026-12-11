// V3.19e goldens: Accounts & cards as passbooks (692:44630), the views, the
// account with no auto-debits (692:45081), and the chip at 1x and 3x.
import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/account_sheet_harness.dart';
import 'golden_harness.dart';

const _sizes = [Size(393, 852), Size(320, 568)];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  for (final view in V3View.values) {
    testWidgets('Accounts as passbooks, ${view.name} view', (tester) async {
      final fixture = V3AccountFixtures.passbooks();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_19e_accounts_${view.name}',
        const V3AccountsAndCardsPage(),
        widths: _sizes,
        // 200 percent on the Together page only.
        textScales: view == V3View.together ? const [1.0, 2.0] : const [1.0],
        overrides: [
          ...fixture.providerOverrides(),
          v3ViewProvider.overrideWith(() => V3ViewController(view)),
        ],
        clock: Clock.fixed(fixture.now),
      );
    });
  }

  testWidgets('an account with no auto-debits', (tester) async {
    final fixture = V3AccountFixtures.passbooks();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_19e_account_no_auto_debits',
      bankSheetHost('acc_bank_4410'),
      widths: _sizes,
      textScales: const [1.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  for (final dpr in [1.0, 3.0]) {
    testWidgets('the card chip at ${dpr.toInt()}x', (tester) async {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = const Size(48, 40) * dpr;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: ColoredBox(
            color: V3Colors.cardFaceYours,
            child: Center(child: RepaintBoundary(child: V3CardChip())),
          ),
        ),
      );
      await expectLater(
        find.byType(ColoredBox),
        matchesGoldenFile('goldens/v3_19e_card_chip.${dpr.toInt()}x.png'),
      );
    });
  }
}
