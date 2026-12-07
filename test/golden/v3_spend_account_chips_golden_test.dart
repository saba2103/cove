import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/commitments/commitment_fixtures.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_item_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

void _noop() {}
void _noopClose(String? _) {}

V3AccountFixture _oneCardAndOneBankFixture({DateTime? now}) {
  final today = V3AccountFixtures.today();
  final regalia = today.accountById(V3AccountFixture.cardRegaliaId)!;
  final bank7781 = today.accountById(V3AccountFixture.bank7781Id)!;
  final effectiveNow = now ?? today.now;

  final adaptedBase = V3CommitmentFixture(
    scenario: today.base.scenario,
    now: effectiveNow,
    activeMonth: today.base.activeMonth,
    home: today.base.home,
    authUser: today.base.authUser,
    viewerProfile: today.base.viewerProfile,
    partnerProfile: today.base.partnerProfile,
    hasPartner: today.base.hasPartner,
    viewerAvatar: today.base.viewerAvatar,
    partnerAvatar: today.base.partnerAvatar,
    budgetRows: today.base.budgetRows,
    expenses: today.expenses,
    subscriptions: today.subscriptions,
    payments: today.payments,
    incomes: today.incomes,
    incomeAmounts: today.incomeAmounts,
    incomeReceipts: today.incomeReceipts,
  );

  return V3AccountFixture(
    scenario: V3AccountScenario.today,
    base: adaptedBase,
    accounts: <LocalAccount>[regalia, bank7781],
    statementChecks: today.statementChecks,
    expenses: today.expenses,
    subscriptions: today.subscriptions,
    payments: today.payments,
    incomes: today.incomes,
    incomeAmounts: today.incomeAmounts,
    incomeReceipts: today.incomeReceipts,
  );
}

Widget _sheetHost({required Widget sheet, Widget? background}) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
        if (background != null)
          IgnorePointer(child: background)
        else
          const ColoredBox(color: V3Colors.bg),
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
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    '1. Add a spend Step 2 with card chip + Add account (486:15535) at 320/411/840 (1x + 2x)',
    (tester) async {
      final twoFourteenPm = DateTime(2026, 10, 21, 14, 14);
      final fixture = _oneCardAndOneBankFixture(now: twoFourteenPm);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_add_spend_step2_cards',
        const SizedBox.shrink(),
        clock: Clock.fixed(twoFourteenPm),
        overrides: fixture.providerOverrides(),
        wrap: (_) => _sheetHost(
          sheet: V3AddSpendStep2Sheet(
            step1Draft: const V3SpendStep1Draft(
              rawAmount: '842',
              amount: 842,
              category: 'Groceries',
            ),
            initialStep2Draft: V3SpendStep2Draft(
              whose: V3SpendWhose.both,
              paymentMethod: V3SpendPaymentMethod.upi,
              when: twoFourteenPm,
              note: 'Namdhari’s',
            ),
            onBack: _noop,
            onClose: _noopClose,
          ),
        ),
      );
    },
  );

  testWidgets(
    '2. Edit spend sheet — Toit linked to HDFC Regalia ··4821 (486:14073) at 320/411/840 (1x + 2x)',
    (tester) async {
      final fixture = _oneCardAndOneBankFixture();
      final toit = fixture.expenses.firstWhere((e) => e.id == 's35');
      await v3ScreenGoldenMatrix(
        tester,
        'v3_edit_spend_sheet_cards',
        _sheetHost(
          background: V3ItemSheetPreview(
            background: const ColoredBox(color: V3Colors.bg),
            page: V3SpendSheet.page(toit),
          ),
          sheet: V3EditSpendSheet(
            expense: toit,
            onClose: _noopClose,
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );
    },
  );

  testWidgets(
    '3. Filter spends sheet with tracked card & bank chips (486:14221) at 320/411/840 (1x + 2x)',
    (tester) async {
      final fixture = _oneCardAndOneBankFixture();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_spends_filter_sheet_cards',
        _sheetHost(
          background: const V3SpendsSearchPage(
            initialQuery: 'auto',
            debounceDuration: Duration.zero,
          ),
          sheet: V3SpendsFilterSheet(
            searchQuery: 'auto',
            onDismiss: _noop,
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );
    },
  );
}
