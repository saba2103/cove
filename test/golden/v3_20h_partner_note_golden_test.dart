// V3.20h: what the other phone says. Money and Habits in Together with the
// partner's switch off, at 393 and 320, and at 200 percent (rule 10).
import 'package:clock/clock.dart';
import 'package:cove/sync/share_gate.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:flutter/material.dart' show Size;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/habits_harness.dart';
import '../v3/time/time_page_harness.dart';
import '../v3/v3_15d_view_money_test.dart' show viewFixture;
import 'golden_harness.dart';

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

  testWidgets('Money in Together with a note', (tester) async {
    final fixture = viewFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_20h_money_together_note',
      const V3MoneyPage(hasBottomNav: false),
      widths: const [Size(393, 2000), Size(320, 2400)],
      textScales: const [1.0, 2.0],
      overrides: [
        ...fixture.providerOverrides(),
        v3ViewProvider.overrideWith(() => V3ViewController(V3View.together)),
        v3PartnerShareStatesProvider.overrideWith(
          (ref) => Stream.value({ShareKind.spends: false}),
        ),
      ],
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets('Habits in Together with a note', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_20h_habits_together_note',
      const V3HabitsPage(hasBottomNav: false, initialWho: V3View.together),
      widths: const [Size(393, 1500), Size(320, 1800)],
      textScales: const [1.0, 2.0],
      overrides: [
        ...habitsOverrides(),
        v3PartnerShareStatesProvider.overrideWith(
          (ref) => Stream.value({ShareKind.habits: false}),
        ),
      ],
      clock: Clock.fixed(kTimePageNow),
    );
  });
}
