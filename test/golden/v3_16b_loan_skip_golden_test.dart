// V3.16b goldens at 393 and 320: the loan sheet still to pay (Wedding loan,
// built from 692:22609 with V3.16a's Mark as paid + Skip this month pair,
// NO-FRAME), the same sheet skipped (the quiet line, NO-FRAME), and Loans
// with "Skipped in October" at its foot (as Bills, V3.16a).
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// Today's fixture (Wed 21 Oct) with the Wedding loan's (`e1`) October EMI,
/// due Sun 25 Oct, skipped.
V3CommitmentFixture weddingSkippedFixture() {
  final base = V3CommitmentFixtures.today();
  return V3CommitmentFixture(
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
    budgetRows: base.budgetRows,
    expenses: base.expenses,
    subscriptions: [
      for (final s in base.subscriptions)
        s.id == 'e1' ? s.copyWith(nextBillingDate: DateTime(2026, 11, 25)) : s,
    ],
    payments: [
      ...base.payments,
      LocalCommitmentPayment(
        id: 'pay_e1_skip',
        subscriptionId: 'e1',
        dueOn: '2026-10-25',
        state: 'skipped',
        source: 'exact',
        markedBy: base.home.createdBy,
        markedAt: DateTime.utc(2026, 10, 21, 4),
      ),
    ],
    incomes: base.incomes,
    incomeAmounts: base.incomeAmounts,
    incomeReceipts: base.incomeReceipts,
  );
}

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

  // Tall enough to show the foot of the sheet (the pair) at both widths.
  const sheetSizes = [Size(393, 1900), Size(320, 2200)];
  const behind = ColoredBox(color: V3Colors.bg);

  Future<void> sheet(
    WidgetTester tester,
    String name,
    V3CommitmentFixture fixture,
  ) =>
      v3ScreenGoldenMatrix(
        tester,
        name,
        V3ToastHost(
          child: V3ItemSheetPreview(
            background: behind,
            page: V3LoanItem.page(
              fixture.subscriptions.firstWhere((s) => s.id == 'e1'),
            ),
          ),
        ),
        widths: sheetSizes,
        textScales: const [1.0],
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );

  testWidgets('loan sheet, still to pay (Wedding loan)', (tester) async {
    await sheet(tester, 'v3_16b_loan_sheet_due', V3CommitmentFixtures.today());
    expect(find.byKey(V3LoanView.skipKey), findsOneWidget);
  });

  testWidgets('loan sheet, skipped (Wedding loan)', (tester) async {
    await sheet(tester, 'v3_16b_loan_sheet_skipped', weddingSkippedFixture());
    expect(find.byKey(V3LoanView.skippedLineKey), findsOneWidget);
    expect(find.byKey(V3LoanView.skipKey), findsNothing);
  });

  testWidgets('Loans with Skipped in October', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16b_loans_skipped',
      const V3LoansPage(hasBottomNav: false),
      widths: const [Size(393, 3000), Size(320, 3400)],
      textScales: const [1.0],
      overrides: weddingSkippedFixture().providerOverrides(),
      clock: Clock.fixed(weddingSkippedFixture().now),
    );
    expect(find.byKey(V3LoansPage.skippedSectionKey), findsOneWidget);
  });
}
