import 'package:clock/clock.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/profile/v3_category_edit_sheets.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

/// Categories page (`V3.9g`, no frame; `V3.10g` adds the pencil on each row
/// after the eight) at 393 and 320, 1x and 2x, and the `V3.10g` Rename and
/// Where should these go sheets.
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

  final sheetOverrides = [
    ...V3SpendFixtures.today().providerOverrides(
      customCategories: const ['Shopping'],
    ),
    v3CategorySettingsProvider.overrideWith(_Settings.new),
  ];

  Widget atBottom(Widget sheet) => Scaffold(
    backgroundColor: Colors.transparent,
    body: Align(alignment: Alignment.bottomCenter, child: sheet),
  );

  testWidgets('v3_category_rename_sheet', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_category_rename_sheet',
      atBottom(
        const V3RenameCategorySheet(
          label: 'Books',
          existing: ['Groceries', 'Books', 'Shopping'],
        ),
      ),
      widths: const [Size(393, 852), Size(320, 568)],
      overrides: sheetOverrides,
      clock: Clock.fixed(V3SpendFixtures.today().now),
    );
  });

  // V3.14a: Where should these go? is a centred pop-up.
  Widget centred(Widget popup) => Scaffold(
    backgroundColor: Colors.transparent,
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(V3Space.pageMargin),
        child: popup,
      ),
    ),
  );

  testWidgets('v3_category_move_sheet', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_category_move_sheet',
      centred(
        Consumer(
          builder: (context, ref, _) => V3MoveCategorySheet(
            label: 'Shopping',
            usage: const V3CategoryUsage(spends: 3, bills: 1, budgetMonths: 2),
            options: [
              for (final o in ref.watch(v3PickerCategoriesProvider))
                if (o.label != 'Shopping') o,
            ],
          ),
        ),
      ),
      widths: const [Size(393, 852), Size(320, 568)],
      overrides: sheetOverrides,
      clock: Clock.fixed(V3SpendFixtures.today().now),
    );
  });
}
