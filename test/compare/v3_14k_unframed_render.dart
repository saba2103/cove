// V3.14k item 5: 393-wide renders of the Phase 14 pop-ups built without a
// design that no golden shows.
// Not a test: no `_test` suffix, so tool/check.sh never runs it.
// Run: flutter test --update-goldens test/compare/v3_14k_unframed_render.dart
import 'package:cove/v3/accounts/v3_account_pickers.dart';
import 'package:cove/v3/bills/bill_sheet_helpers.dart';
import 'package:cove/v3/bills/v3_bill_pickers.dart';
import 'package:cove/v3/loans/v3_loan_pickers.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/pickers/v3_row_pickers.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

const _out = '../../build/compare/V3.14k/unframed';

class _Opener extends StatefulWidget {
  final void Function(BuildContext context) open;
  const _Opener(this.open);
  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.open(context));
  }

  @override
  Widget build(BuildContext context) => const V3ToastHost(
        child: Scaffold(backgroundColor: V3Colors.bg, body: SizedBox.expand()),
      );
}

final DateTime _today = DateTime(2026, 10, 21);

final Map<String, void Function(BuildContext)> _renders = {
  'delete_bill_confirm': (c) => V3DeleteConfirm.ask(c, kind: V3DeleteKind.bill, name: 'Cook'),
  'delete_todo_confirm': (c) => V3DeleteConfirm.ask(c, kind: V3DeleteKind.todo, name: 'Call the plumber'),
  'delete_loan_with_payments': (c) => V3DeleteLoanConfirmSheet.show(context: c, loanName: 'Car loan', paidCount: 15),
  'delete_account_confirm': (c) => V3DeleteAccountConfirmSheet.show(context: c, displayLabel: 'HDFC ·· 7781'),
  'leave_this_cove': (c) => V3ProfileConfirmSheet.show(
        c,
        question: 'Leave this Cove?',
        name: 'You and Ancy',
        line: V3LeaveHomeSheet.lineFor('Ancy'),
        confirmLabel: 'Leave',
      ),
  'remind_in_days': (c) => showV3RemindDaysPicker(
        c,
        days: 2,
        options: const [null, 0, 1, 2, 3, 7],
        nextDue: DateTime(2026, 11, 7),
      ),
  'how_often_every_year': (c) => showV3HowOftenPicker(
        c,
        cycle: V3BillCycle.annual,
        annualMonth: 3,
        dueDay: 15,
        lastDay: false,
        amount: 12000,
        today: _today,
      ),
  'new_category': V3CategoryEdit.openNew,
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final e in _renders.entries) {
    testWidgets(e.key, (tester) async {
      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 852) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: V3SpendFixtures.today().providerOverrides(),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            home: _Opener(e.value),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/${e.key}.393.png'));
    });
  }
}
