import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

Widget _sheetBackdropHost(Widget sheet) {
  return Stack(
    fit: StackFit.expand,
    children: [
      const IgnorePointer(
        child: V3BillsPage(),
      ),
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
  });

  testWidgets(
      '1a. New monthly bill top (486:16384) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_add_monthly_bill',
      _sheetBackdropHost(
        const V3BillSheet(
          initialKind: CommitmentKind.bill,
          initialDraft: V3AddBillDraft(
            name: 'Gardener',
            rawAmount: '1500',
            category: 'Home',
            dueDay: 5,
            markedHow: CommitmentMarkedHow.manual,
            whoPays: CommitmentWhoPays.both,
            remindDaysBefore: 2,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '1b. New monthly bill scrolled to Save bill (486:16384) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_add_monthly_bill_bottom',
      _sheetBackdropHost(
        const V3BillSheet(
          initialKind: CommitmentKind.bill,
          initialDraft: V3AddBillDraft(
            name: 'Gardener',
            rawAmount: '1500',
            category: 'Home',
            dueDay: 5,
            markedHow: CommitmentMarkedHow.manual,
            whoPays: CommitmentWhoPays.both,
            remindDaysBefore: 2,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3BillSheet.saveButtonKey)),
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

  testWidgets(
      '2a. New subscription — monthly top (486:16481) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_add_subscription',
      _sheetBackdropHost(
        const V3BillSheet(
          initialKind: CommitmentKind.subscription,
          initialDraft: V3AddBillDraft(
            name: 'Claude Pro',
            rawAmount: '1998',
            category: 'Software',
            cycle: V3BillCycle.monthly,
            dueDay: 5,
            markedHow: CommitmentMarkedHow.manual,
            whoPays: CommitmentWhoPays.both,
            remindDaysBefore: 2,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '2b. New subscription — yearly scrolled to Save subscription (486:16630) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_add_subscription_yearly',
      _sheetBackdropHost(
        const V3BillSheet(
          initialKind: CommitmentKind.subscription,
          initialDraft: V3AddBillDraft(
            name: 'Amazon Prime',
            rawAmount: '1499',
            category: 'Shopping',
            cycle: V3BillCycle.annual,
            dueDay: 15,
            annualMonth: 3,
            markedHow: CommitmentMarkedHow.manual,
            whoPays: CommitmentWhoPays.you,
            remindDaysBefore: 7,
          ),
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3BillSheet.saveButtonKey)),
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

  testWidgets(
      '3. How often? sheet (486:16577) at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_how_often',
      _sheetBackdropHost(
        V3HowOftenSheet(
          initialCycle: V3BillCycle.annual,
          initialAnnualMonth: 3,
          dueDay: 15,
          amount: 1499,
          onDone: (_) {},
          onCancel: () {},
        ),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '4a. Edit subscription sheet top with price change at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    final sub = fixture.subscriptions
        .firstWhere((s) => s.id == 'u13')
        .copyWith(lastAmount: const Value<double?>(499.0));
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_edit_sheet',
      _sheetBackdropHost(
        V3BillSheet(existingSubscription: sub),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets(
      '4b. Edit monthly bill scrolled to Save changes, Mark it paid & Stop this bill at 320/411/840 (1x + 2x light)',
      (tester) async {
    final fixture = V3CommitmentFixtures.today();
    final carBill = fixture.subscriptions.firstWhere((s) => s.id == 'u22');
    await v3ScreenGoldenMatrix(
      tester,
      'v3_bills_edit_sheet_bottom',
      _sheetBackdropHost(
        V3BillSheet(existingSubscription: carBill),
      ),
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3BillSheet.stopButtonKey)),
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
