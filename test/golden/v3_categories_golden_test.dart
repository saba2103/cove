import 'package:clock/clock.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

class _Settings extends V3CategorySettingsNotifier {
  @override
  V3CategorySettings build() {
    const s = V3CategorySettings(
      custom: [V3CustomCategory(name: 'Books', swatch: V3SpendCategory.fuel)],
      hidden: {'pets'},
    );
    setV3CustomCategorySwatches({'books': V3SpendCategory.fuel});
    return s;
  }
}

/// Categories page (`V3.9g`, no frame) at 393 and 320, 1x and 2x.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3CategorySettingsNotifier.resetTestState();
  });

  testWidgets('v3_categories', (tester) async {
    final f = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_categories',
      const V3CategoriesPage(),
      widths: const [Size(393, 1400), Size(320, 700)],
      overrides: [
        ...f.providerOverrides(customCategories: const ['Shopping']),
        v3CategorySettingsProvider.overrideWith(_Settings.new),
      ],
      clock: Clock.fixed(f.now),
    );
  });
}
