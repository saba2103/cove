import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

void _noop() {}
void _noopDraft(V3SpendStep1Draft _) {}

Widget _sheetHost({
  required String initialRawAmount,
  String? initialCategory = V3AddSpendStep1Sheet.defaultInitialCategory,
}) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: V3Colors.bg),
        const ColoredBox(color: V3Colors.scrim),
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: V3Size.maxContent),
            child: V3AddSpendStep1Sheet(
              initialRawAmount: initialRawAmount,
              initialCategory: initialCategory,
              onBack: _noop,
              onClose: _noop,
              onNext: _noopDraft,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Fixture matching Figma `486:14414` (`Wed 21 Oct`, `₹38,420` spent against
/// `₹50,000` monthly budget with no per-category Groceries cap so `₹12,420` on
/// `Groceries` displays `"This takes October ₹840 over budget."`).
V3SpendFixture _monthOverFrameFixture() {
  final base = V3SpendFixtures.today();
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
    budgetRows: <LocalBudgetMonth>[
      LocalBudgetMonth(
        homeId: V3SpendFixture.homeId,
        month: '2026-10',
        total: 50000,
        categoryJson: encodeBudgetCategoryMap(const <String, double>{}),
        updatedAt: DateTime.utc(2026, 10, 1, 9, 0),
        updatedBy: V3SpendFixture.viewerUserId,
      ),
    ],
    expenses: base.expenses,
    subscriptions: base.subscriptions,
  );
}

/// Fixture matching Figma `486:14477` (`Tue 20 Oct`, `Eating out` at `₹3,730`
/// of `₹4,000` before `Toit ₹620`, so typing `₹620` displays
/// `"This takes Eating out ₹350 over its ₹4,000 budget."`).
V3SpendFixture _categoryOverFrameFixture() {
  final base = V3SpendFixtures.today();
  return V3SpendFixture(
    scenario: base.scenario,
    now: DateTime(2026, 10, 20, 21, 35),
    activeMonth: base.activeMonth,
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    expenses: base.expenses.where((e) => e.id != 's35').toList(),
    subscriptions: base.subscriptions,
  );
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets(
    'V3AddSpendStep1Sheet plain state (486:15469) golden across 320, 411, and 840 at 1.0x and 2.0x',
    (tester) async {
      final fixture = V3SpendFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_add_spend_step1_plain',
        const SizedBox.shrink(),
        clock: Clock.fixed(fixture.now),
        overrides: fixture.providerOverrides(),
        wrap: (_) => _sheetHost(
          initialRawAmount: '842',
          initialCategory: 'Groceries',
        ),
      );
    },
  );

  testWidgets(
    'V3AddSpendStep1Sheet big spend pause (486:15924) golden across 320, 411, and 840 at 1.0x and 2.0x',
    (tester) async {
      final fixture = V3SpendFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_add_spend_step1_big_spend',
        const SizedBox.shrink(),
        clock: Clock.fixed(fixture.now),
        overrides: fixture.providerOverrides(),
        wrap: (_) => _sheetHost(
          initialRawAmount: '6500',
          initialCategory: 'Gifts',
        ),
      );
    },
  );

  testWidgets(
    'V3AddSpendStep1Sheet takes month over budget (486:14414) golden across 320, 411, and 840 at 1.0x and 2.0x',
    (tester) async {
      final fixture = _monthOverFrameFixture();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_add_spend_step1_month_over',
        const SizedBox.shrink(),
        clock: Clock.fixed(fixture.now),
        overrides: fixture.providerOverrides(),
        wrap: (_) => _sheetHost(
          initialRawAmount: '12420',
          initialCategory: 'Groceries',
        ),
      );
    },
  );

  testWidgets(
    'V3AddSpendStep1Sheet takes category over budget (486:14477) golden across 320, 411, and 840 at 1.0x and 2.0x',
    (tester) async {
      final fixture = _categoryOverFrameFixture();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_add_spend_step1_category_over',
        const SizedBox.shrink(),
        clock: Clock.fixed(fixture.now),
        overrides: fixture.providerOverrides(),
        wrap: (_) => _sheetHost(
          initialRawAmount: '620',
          initialCategory: 'Eating out',
        ),
      );
    },
  );

  testWidgets(
    'V3AddSpendStep1Sheet no budget & disabled Next (Day one) golden across 320, 411, and 840 at 1.0x and 2.0x',
    (tester) async {
      final fixture = V3SpendFixtures.dayOne();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_add_spend_step1_disabled_no_budget',
        const SizedBox.shrink(),
        clock: Clock.fixed(fixture.now),
        overrides: fixture.providerOverrides(),
        wrap: (_) => _sheetHost(
          initialRawAmount: '',
          initialCategory: 'Groceries',
        ),
      );
    },
  );
}
