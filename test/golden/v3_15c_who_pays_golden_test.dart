// V3.15c: WHO PAYS as three photo tiles on Add bill (You, Ancy, Both),
// Edit bill, Add loan, and the photos on the Bills and Loans rows, at 393
// and 320.
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/commitments/v3_who_pays_tiles.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

const _sheetWidths = <Size>[Size(393, 852), Size(320, 568)];
const _pageWidths = <Size>[Size(393, 3200), Size(320, 3600)];

Widget _host(Widget page, Widget sheet) => Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(child: page),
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

Future<void> _atSection(
  WidgetTester tester,
  String goldenPath,
  Size size,
  double textScale,
) async {
  await Scrollable.ensureVisible(
    tester.element(find.byKey(V3WhoPaysKeys.section)),
    duration: Duration.zero,
    alignment: 0.5,
  );
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(goldenPath));
}

V3AddBillDraft _draft(CommitmentWhoPays who) => V3AddBillDraft(
      name: 'Gardener',
      rawAmount: '1500',
      category: 'Home',
      dueDay: 5,
      markedHow: CommitmentMarkedHow.manual,
      whoPays: who,
      remindDaysBefore: 2,
    );

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage =
        const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
  });

  for (final who in CommitmentWhoPays.values) {
    testWidgets('Add bill, ${who.name}', (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_15c_add_bill_${who.name}',
        _host(const V3BillsPage(), V3BillSheet(initialDraft: _draft(who))),
        widths: _sheetWidths,
        textScales: const [1.0],
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
        onCapture: _atSection,
      );
    });
  }

  testWidgets('Edit bill (Cook)', (tester) async {
    final fixture = V3CommitmentFixtures.today();
    final cook = fixture.subscriptions.firstWhere((s) => s.id == 'u9');
    await v3ScreenGoldenMatrix(
      tester,
      'v3_15c_edit_bill',
      _host(const V3BillsPage(), V3BillSheet(existingSubscription: cook)),
      widths: _sheetWidths,
      textScales: const [1.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: _atSection,
    );
  });

  testWidgets('Add loan', (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_15c_add_loan',
      _host(
        const V3LoansPage(),
        const V3LoanSheet(
          initialDraft: V3AddLoanDraft(
            name: 'Car loan',
            rawAmount: '18465',
            loanType: CommitmentLoanType.bank,
            lender: 'SBI',
            dueDay: 10,
            markedHow: CommitmentMarkedHow.auto,
          ),
        ),
      ),
      widths: _sheetWidths,
      textScales: const [1.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: _atSection,
    );
  });

  testWidgets('Bills rows with photos', (tester) async {
    final fixture =
        V3CommitmentFixtures.today(includeYearlySetAsideBills: true);
    await v3ScreenGoldenMatrix(
      tester,
      'v3_15c_bills_rows',
      const V3BillsPage(),
      widths: _pageWidths,
      textScales: const [1.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets('Loans rows with photos', (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_15c_loans_rows',
      const V3LoansPage(),
      widths: _pageWidths,
      textScales: const [1.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });

  testWidgets('All loans rows with photos', (tester) async {
    final fixture = V3CommitmentFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_15c_all_loans_rows',
      const V3AllLoansPage(),
      widths: _pageWidths,
      textScales: const [1.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
    );
  });
}
