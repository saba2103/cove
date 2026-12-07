import 'package:clock/clock.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// V3.14d goldens at 393 and 320: the Bill view (692:19967 Cook) and Edit
/// bill (692:20082), Edit subscription (692:19681), the Income view
/// (692:14909) and Edit salary (692:14232), the tall Loan view for three
/// kinds (692:22609 by you, 692:22860 card EMI, 692:23088 auto-debit) and
/// Edit loan (692:23352).
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  setUp(V3AutoPaymentOpenGate.resetTestState);

  const widths = [Size(393, 852), Size(320, 568)];
  const behind = ColoredBox(color: V3Colors.bg);

  Future<void> capture(
    WidgetTester tester,
    String path, {
    Finder? pencil,
  }) async {
    if (pencil != null) {
      await tester.tap(pencil);
      await tester.pumpAndSettle();
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
    await tester.pumpWidget(const SizedBox());
  }

  Future<void> sheet(
    WidgetTester tester,
    String name,
    V3ItemPage page, {
    required V3CommitmentFixture? commitments,
    V3MoneyFixture? money,
    Finder? pencil,
  }) =>
      v3ScreenGoldenMatrix(
        tester,
        name,
        V3ToastHost(child: V3ItemSheetPreview(background: behind, page: page)),
        widths: widths,
        textScales: const [1.0],
        overrides: commitments?.providerOverrides() ?? money!.providerOverrides(),
        clock: Clock.fixed(commitments?.now ?? money!.now),
        onCapture: (t, path, _, _) => capture(t, path, pencil: pencil),
      );

  final today = V3CommitmentFixtures.today();
  final cook = today.subscriptions.firstWhere((s) => s.id == 'u9');
  final netflix = today.subscriptions.firstWhere((s) => s.id == 'u13');

  testWidgets('Bill view (Cook)', (tester) async {
    await sheet(tester, 'v3_14d_bill_view', V3BillItem.page(cook),
        commitments: today);
  });

  testWidgets('Edit bill (Cook)', (tester) async {
    await sheet(tester, 'v3_14d_edit_bill', V3BillItem.page(cook),
        commitments: today, pencil: find.byKey(V3BillItem.editKey));
  });

  testWidgets('Edit subscription (Netflix)', (tester) async {
    await sheet(tester, 'v3_14d_edit_subscription', V3BillItem.page(netflix),
        commitments: today, pencil: find.byKey(V3BillItem.editKey));
  });

  final money = V3MoneyFixtures.today();
  final salary = money.incomes.firstWhere((i) => i.id == 'i1');

  testWidgets('Income view (Salary)', (tester) async {
    await sheet(tester, 'v3_14d_income_view', V3IncomeItem.page(salary),
        commitments: null, money: money);
  });

  testWidgets('Edit salary', (tester) async {
    await sheet(tester, 'v3_14d_edit_salary', V3IncomeItem.page(salary),
        commitments: null,
        money: money,
        pencil: find.byKey(V3IncomeItem.editKey));
  });

  testWidgets('Loan view, by you (Wedding loan)', (tester) async {
    await sheet(tester, 'v3_14d_loan_view_by_you',
        V3LoanItem.pageById('e1'), commitments: today);
  });

  testWidgets('Loan view, card EMI (iPhone EMI)', (tester) async {
    await sheet(tester, 'v3_14d_loan_view_card_emi',
        V3LoanItem.pageById('e7'), commitments: today);
  });

  testWidgets('Loan view, auto-debit (Car loan)', (tester) async {
    await sheet(tester, 'v3_14d_loan_view_auto_debit',
        V3LoanItem.pageById('e_car'),
        commitments: V3CommitmentFixtures.carLoanAutoDebit());
  });

  testWidgets('Edit loan (Wedding loan)', (tester) async {
    await sheet(tester, 'v3_14d_edit_loan', V3LoanItem.pageById('e1'),
        commitments: today, pencil: find.byKey(V3LoanView.editButtonKey));
  });
}
