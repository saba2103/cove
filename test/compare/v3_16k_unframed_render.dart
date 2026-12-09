// V3.16k: 393-wide renders of the Phase 16 states built without a Figma
// frame that no golden shows.
// Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_16k_unframed_render.dart
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/savings/v3_savings.dart'
    show v3ComingUpSummaryProvider;
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../v3/account_sheet_harness.dart';
import '../v3/v3_16f_fixtures.dart';

const _out = '../../build/compare/V3.16k/unframed';
const _size = Size(393, 852);

void _noop() {}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  required List<Override> overrides,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = _size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: V3ToastHost(autoDismiss: false, child: home),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String name) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('$_out/$name.393.png'),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

Widget _sheetHost(Widget sheet, {Widget? behind}) => Scaffold(
      backgroundColor: V3Colors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (behind != null) IgnorePointer(child: behind),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: sheet,
              ),
            ),
          ),
        ],
      ),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    V3Sheet.resetTestState();
    V3AutoPaymentOpenGate.resetTestState();
  });

  testWidgets('skip_a_sip_picker', (tester) async {
    final f = V3IncomeFixtures.overBudget();
    await withClock(Clock.fixed(f.now), () async {
      await _pump(
        tester,
        _sheetHost(
          const V3GiveItAJobSheet(monthOverride: '2026-10'),
          behind: const V3IncomePage(),
        ),
        overrides: [
          ...f.providerOverrides(goals: V3IncomeFixtures.sampleGoals),
          v3ComingUpSummaryProvider.overrideWithValue(savingsComingUp()),
        ],
      );
      await tester.ensureVisible(
        find.byKey(V3GiveItAJobSheet.skipASipButtonKey),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3GiveItAJobSheet.skipASipButtonKey));
      await tester.pumpAndSettle();
      await _capture(tester, 'skip_a_sip_picker');
    });
  });

  testWidgets('search_filters_no_results', (tester) async {
    final f = V3SpendFixtures.today();
    await withClock(Clock.fixed(f.now), () async {
      await _pump(
        tester,
        const V3SpendsSearchPage(
          debounceDuration: Duration.zero,
          hasBottomNav: false,
        ),
        overrides: f.providerOverrides(),
      );
      ProviderScope.containerOf(
        tester.element(find.byType(V3SpendsSearchPage)),
      ).read(v3SpendsFilterProvider.notifier).setCategory('Not a category');
      await tester.pumpAndSettle();
      await _capture(tester, 'search_filters_no_results');
    });
  });

  testWidgets('stopped_account_nothing_linked', (tester) async {
    final full = V3AccountFixtures.stoppedAccounts();
    // Nothing debits Bank ··2290: its auto-debits are taken away.
    final f = V3AccountFixture(
      scenario: full.scenario,
      base: full.base,
      accounts: full.accounts,
      statementChecks: full.statementChecks,
      expenses: full.expenses,
      subscriptions: full.subscriptions
          .where((s) => s.accountRef != V3AccountFixture.bank2290Id)
          .toList(),
      payments: full.payments,
      incomes: full.incomes,
      incomeAmounts: full.incomeAmounts,
      incomeReceipts: full.incomeReceipts,
    );
    await withClock(Clock.fixed(f.now), () async {
      await _pump(
        tester,
        bankSheetHost(V3AccountFixture.bank2290Id),
        overrides: f.providerOverrides(),
      );
      await _capture(tester, 'stopped_account_nothing_linked');
    });
  });

  testWidgets('same_spend_past_day', (tester) async {
    final f = V3SpendFixtures.today();
    final existing = LocalExpense(
      id: 'same_past_1',
      homeId: V3SpendFixture.homeId,
      title: 'Namdhari’s',
      amount: 842,
      currency: 'INR',
      paidBy: V3SpendFixture.viewerUserId,
      splitRatio: 0.0,
      expenseDate: DateTime.utc(2026, 10, 15, 10),
      category: 'Groceries',
      paymentMethod: 'upi',
      isTransfer: false,
      createdAt: DateTime.utc(2026, 10, 15, 10),
    );
    await withClock(Clock.fixed(DateTime(2026, 10, 21, 18, 30)), () async {
      await _pump(
        tester,
        _sheetHost(
          V3SameSpendSheet(
            existingSpend: existing,
            header: V3HomeHeaderData(
              viewer: f.viewerAvatar,
              partner: f.partnerAvatar,
              currentUserId: V3SpendFixture.viewerUserId,
              partnerUserId: V3SpendFixture.partnerUserId,
            ),
            timeZoneOffset: Duration.zero,
            now: DateTime.utc(2026, 10, 21, 18, 30),
            onAddAgain: _noop,
            onDontAdd: _noop,
          ),
        ),
        overrides: f.providerOverrides(),
      );
      await _capture(tester, 'same_spend_past_day');
    });
  });
}
