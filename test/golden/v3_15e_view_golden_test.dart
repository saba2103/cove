// V3.15e: Loans and Savings (Goals and Portfolio) in Together, Saba's view
// and Ancy's view, at 393 and 320.
import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/v3_15e_view_loans_savings_test.dart' show loansViewFixture;
import 'golden_harness.dart';

const _widths = <Size>[Size(393, 2400), Size(320, 2800)];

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

  final loans = loansViewFixture();
  final savings = V3SavingsFixtures.today();
  final pages = <String, (Widget, List<Override>, DateTime)>{
    'loans': (
      const V3LoansPage(hasBottomNav: false),
      loans.providerOverrides(),
      loans.now,
    ),
    'savings_goals': (
      const V3SavingsPage(hasBottomNav: false),
      savings.providerOverrides(),
      savings.now,
    ),
    'savings_portfolio': (
      const V3SavingsPage(
        hasBottomNav: false,
        initialTab: V3SavingsTab.portfolio,
      ),
      savings.providerOverrides(),
      savings.now,
    ),
  };
  const views = <V3View, String>{
    V3View.together: 'together',
    V3View.viewer: 'saba',
    V3View.partner: 'ancy',
  };

  for (final page in pages.entries) {
    for (final view in views.entries) {
      testWidgets('${page.key} in ${view.value}', (tester) async {
        await v3ScreenGoldenMatrix(
          tester,
          'v3_15e_${page.key}_${view.value}',
          page.value.$1,
          widths: _widths,
          textScales: const [1.0],
          overrides: [
            ...page.value.$2,
            v3ViewProvider.overrideWith(() => V3ViewController(view.key)),
          ],
          clock: Clock.fixed(page.value.$3),
        );
      });
    }
  }
}
