import 'package:clock/clock.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/v3_time_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/time/time_page_harness.dart';
import 'golden_harness.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('1. Time (486:26276) at 320/411/840 (1x + 2x)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_time_page',
      const V3TimePage(),
      overrides: timePageOverrides(),
      clock: Clock.fixed(kTimePageNow),
    );
  });

  testWidgets('2. Time, day one (486:35924) at 320/411/840 (1x + 2x)', (
    tester,
  ) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_time_page_day_one',
      const V3TimePage(),
      overrides: timePageOverrides(
        sources: AsyncValue.data(V3TimeFixture.dayOne().toSources()),
      ),
      clock: Clock.fixed(kTimePageNow),
    );
  });
}
