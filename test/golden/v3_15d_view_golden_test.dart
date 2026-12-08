// V3.15d: Money, Income and Bills in Together, Saba's view and Ancy's view,
// at 393 and 320.
import 'package:clock/clock.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/v3_15d_view_money_test.dart' show viewFixture;
import 'golden_harness.dart';

const _widths = <Size>[Size(393, 2000), Size(320, 2400)];

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage =
        const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
  });

  const pages = <String, Widget>{
    'money': V3MoneyPage(hasBottomNav: false),
    'income': V3IncomePage(hasBottomNav: false),
    'bills': V3BillsPage(),
  };
  const views = <V3View, String>{
    V3View.together: 'together',
    V3View.viewer: 'saba',
    V3View.partner: 'ancy',
  };

  for (final page in pages.entries) {
    for (final view in views.entries) {
      testWidgets('${page.key} in ${view.value}', (tester) async {
        final fixture = viewFixture();
        await v3ScreenGoldenMatrix(
          tester,
          'v3_15d_${page.key}_${view.value}',
          page.value,
          widths: _widths,
          textScales: const [1.0],
          overrides: [
            ...fixture.providerOverrides(),
            v3ViewProvider.overrideWith(() => V3ViewController(view.key)),
          ],
          clock: Clock.fixed(fixture.now),
        );
      });
    }
  }
}
