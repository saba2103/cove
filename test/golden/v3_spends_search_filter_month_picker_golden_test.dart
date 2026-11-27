import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/v3_spends_search_filter_month_picker_test.dart'
    show buildSearchAndHistoryFixture;
import 'golden_harness.dart';

/// Builds the 5-month (`October`..`June`) dataset matching Figma `486:14713`
/// (`Month picker`) while keeping `October` (`₹38,420`), `September` (`₹46,180`,
/// `₹3,820 under budget`), and `August` (`₹51,200`, `₹1,200 over budget`) plus
/// `July` (`₹47,900`, `₹2,100 under budget`) and `June` (`₹49,350`, `₹650 under budget`).
V3SpendFixture _buildFiveMonthPickerGoldenFixture() {
  final base = buildSearchAndHistoryFixture();
  final extraPastExpenses = <LocalExpense>[
    LocalExpense(
      id: 'jul_1',
      homeId: V3SpendFixture.homeId,
      title: 'Monsoon trip and July household spends',
      amount: 47900,
      currency: 'INR',
      paidBy: V3SpendFixture.viewerUserId,
      splitRatio: 0.5,
      expenseDate: DateTime(2026, 7, 18, 12, 0),
      category: 'Travel',
      paymentMethod: 'card',
      isTransfer: false,
      createdAt: DateTime(2026, 7, 18, 12, 0),
    ),
    LocalExpense(
      id: 'jun_1',
      homeId: V3SpendFixture.homeId,
      title: 'Flights home and June household spends',
      amount: 49350,
      currency: 'INR',
      paidBy: V3SpendFixture.viewerUserId,
      splitRatio: 0.5,
      expenseDate: DateTime(2026, 6, 20, 12, 0),
      category: 'Travel',
      paymentMethod: 'card',
      isTransfer: false,
      createdAt: DateTime(2026, 6, 20, 12, 0),
    ),
  ];

  final budgetRows = <LocalBudgetMonth>[
    LocalBudgetMonth(
      homeId: V3SpendFixture.homeId,
      month: '2026-06',
      total: 50000,
      categoryJson:
          encodeBudgetCategoryMap(V3SpendFixtures.defaultOctoberCategoryBudgets),
      updatedAt: DateTime.utc(2026, 6, 1, 9, 0),
      updatedBy: V3SpendFixture.viewerUserId,
    ),
    LocalBudgetMonth(
      homeId: V3SpendFixture.homeId,
      month: '2026-07',
      total: 50000,
      categoryJson:
          encodeBudgetCategoryMap(V3SpendFixtures.defaultOctoberCategoryBudgets),
      updatedAt: DateTime.utc(2026, 7, 1, 9, 0),
      updatedBy: V3SpendFixture.viewerUserId,
    ),
    ...base.budgetRows,
  ];

  return V3SpendFixture(
    scenario: base.scenario,
    now: base.now,
    activeMonth: base.activeMonth,
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: budgetRows,
    expenses: <LocalExpense>[...base.expenses, ...extraPastExpenses],
    subscriptions: base.subscriptions,
  );
}

class _PresetFilterNotifier extends V3SpendsFilterNotifier {
  final V3SpendFilter initial;
  _PresetFilterNotifier(this.initial);

  @override
  V3SpendFilter build() => initial;
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
      '1. Spends Search — "auto" with Earlier past months (486:14166) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = buildSearchAndHistoryFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_search_auto',
      const V3SpendsSearchPage(
        initialQuery: 'auto',
        debounceDuration: Duration.zero,
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2. Spends Search — empty result at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = buildSearchAndHistoryFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_search_empty',
      const V3SpendsSearchPage(
        initialQuery: 'zzzz',
        debounceDuration: Duration.zero,
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '3. Spends Filter sheet (486:14221) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = buildSearchAndHistoryFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_filter_sheet',
      Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(
            child: V3SpendsSearchPage(
              initialQuery: 'auto',
              debounceDuration: Duration.zero,
            ),
          ),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: V3SpendsFilterSheet(
                  searchQuery: 'auto',
                  onDismiss: () {},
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
      '4. Spends Month picker sheet (486:14713) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = _buildFiveMonthPickerGoldenFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_month_picker_sheet',
      Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: V3Shell(
              selected: V3NavPlace.money,
              onSelect: (_) {},
              onAdd: () {},
            ),
          ),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: V3SpendsMonthPickerSheet(
                  onDismiss: () {},
                  onSelectMonth: (_) {},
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
      '5. Spends All tab — filtered removable chip row + unchanged whole-month budget card at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = buildSearchAndHistoryFixture();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_spends_all_filtered',
      V3Shell(
        selected: V3NavPlace.money,
        initialSpendsTab: V3SpendsTab.all,
        onSelect: (_) {},
        onAdd: () {},
      ),
      overrides: <Override>[
        ...fixture.providerOverrides(),
        v3SpendsFilterProvider.overrideWith(
          () => _PresetFilterNotifier(
            const V3SpendFilter(
              who: V3SpendWhoFilter.you,
              category: 'Fuel',
              paymentMethod: 'cash',
            ),
          ),
        ),
      ],
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(V3SpendsPage.pageKey),
            matching: find.byType(Scrollable),
          ),
        );
        scrollable.position.jumpTo(0.0);
        await tester.pumpAndSettle();

        final tabChip = find.byKey(V3SpendsPage.tabChipKey(V3SpendsTab.all));
        await Scrollable.ensureVisible(
          tester.element(tabChip),
          alignment: 0.04,
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });
}
