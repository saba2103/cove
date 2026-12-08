import 'package:clock/clock.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// V3.15i (change 43): Spends with a Who spent card picked (`692:16118`).
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  for (final pick in V3SpendsWhoPick.values) {
    final name = pick == V3SpendsWhoPick.partner ? 'ancy' : 'saba';
    testWidgets('Spends with $name picked at 393 and 320 (1x + 2x light)',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_15i_spends_${name}_picked',
        const V3SpendsPage(),
        widths: const [Size(393, 852), Size(320, 568)],
        overrides: [
          ...fixture.providerOverrides(),
          v3SpendsWhoPickProvider
              .overrideWith(() => V3SpendsWhoPickNotifier(initial: pick)),
        ],
        clock: Clock.fixed(fixture.now),
      );
    });
  }
}
