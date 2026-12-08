// V3.16a goldens at 393 and 320: the bill sheet still to pay (Car
// insurance), missed (Laundry, 692:20199) and paid (Cook, 692:19967 sheet),
// and Bills with "Skipped in October" at its foot (prototype wave1.js).
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// Today's fixture with Laundry (`u20`) due on 20 Oct either unpaid
/// (missed) or skipped.
V3CommitmentFixture laundryFixture({required bool skipped}) {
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
        s.id == 'u20' && !skipped
            ? s.copyWith(nextBillingDate: DateTime(2026, 10, 20))
            : s,
    ],
    payments: [
      for (final p in base.payments)
        if (!(p.subscriptionId == 'u20' && p.dueOn.startsWith('2026-10'))) p,
      if (skipped)
        LocalCommitmentPayment(
          id: 'pay_u20_skip',
          subscriptionId: 'u20',
          dueOn: '2026-10-20',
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

  const sheetSizes = [Size(393, 852), Size(320, 568)];
  const behind = ColoredBox(color: V3Colors.bg);

  Future<void> sheet(
    WidgetTester tester,
    String name,
    V3CommitmentFixture fixture,
    String id,
  ) =>
      v3ScreenGoldenMatrix(
        tester,
        name,
        V3ToastHost(
          child: V3ItemSheetPreview(
            background: behind,
            page: V3BillItem.page(
              fixture.subscriptions.firstWhere((s) => s.id == id),
            ),
          ),
        ),
        widths: sheetSizes,
        textScales: const [1.0],
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );

  testWidgets('bill sheet, still to pay (Car insurance)', (tester) async {
    await sheet(
      tester,
      'v3_16a_bill_sheet_due',
      V3CommitmentFixtures.today(),
      'u22',
    );
  });

  testWidgets('bill sheet, missed (Laundry)', (tester) async {
    await sheet(
      tester,
      'v3_16a_bill_sheet_missed',
      laundryFixture(skipped: false),
      'u20',
    );
  });

  testWidgets('bill sheet, paid (Cook)', (tester) async {
    await sheet(
      tester,
      'v3_16a_bill_sheet_paid',
      V3CommitmentFixtures.today(),
      'u9',
    );
  });

  testWidgets('Bills with Skipped in October', (tester) async {
    final fixture = laundryFixture(skipped: true);
    expect(fixture.billsOverview().skippedItems.single.subscription.id, 'u20');
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16a_bills_skipped',
      const V3BillsPage(),
      widths: const [Size(393, 2200), Size(320, 2600)],
      textScales: const [1.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
