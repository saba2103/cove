// V3.14a (changes 49, 57, 59): the Money confirms open as centred pop-ups and
// keep their action; add and edit forms ask "Discard this?" once touched.
import 'package:cove/v3/accounts/v3_account_pickers.dart';
import 'package:cove/v3/bills/v3_bill_pickers.dart';
import 'package:cove/v3/commitments/commitment_backfill.dart' show CommitmentKind;
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/income/v3_income_pickers.dart';
import 'package:cove/v3/loans/v3_loan_detail_sheets.dart';
import 'package:cove/v3/loans/v3_loan_pickers.dart';
import 'package:cove/v3/savings/v3_goal_page.dart';
import 'package:cove/v3/savings/v3_saving_pickers.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _dim = Offset(4, 4);

/// Pumps a page with one button that runs [open] and keeps its result.
Future<List<Object?>> _host(
  WidgetTester tester,
  Future<Object?> Function(BuildContext context) open,
) async {
  final results = <Object?>[];
  await tester.binding.setSurfaceSize(const Size(393, 852));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () async => results.add(await open(context)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return results;
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Opens the confirm, checks it is a pop-up with [words], answers No, then
/// opens it again and answers Yes.
Future<void> _expectConfirm(
  WidgetTester tester, {
  required Future<bool> Function(BuildContext context) show,
  required List<String> words,
  required Key yesKey,
  required Key noKey,
}) async {
  final results = await _host(tester, show);
  await _open(tester);
  expect(find.byType(V3ConfirmPopup), findsOneWidget);
  expect(find.byType(V3Popup), findsOneWidget);
  expect(find.byType(V3Sheet), findsNothing);
  for (final w in words) {
    expect(find.text(w), findsOneWidget, reason: w);
  }
  await tester.tap(find.byKey(noKey));
  await tester.pumpAndSettle();
  expect(find.byType(V3Popup), findsNothing);
  await _open(tester);
  await tester.tapAt(_dim);
  await tester.pumpAndSettle();
  expect(find.byType(V3Popup), findsNothing);
  await _open(tester);
  await tester.tap(find.byKey(yesKey));
  await tester.pumpAndSettle();
  expect(results, [false, false, true]);
}

void main() {
  group('Confirms are pop-ups and keep their action (change 49)', () {
    testWidgets('Stop tracking this account?', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3StopTrackingAccountConfirmSheet.show(
          context: c,
          displayLabel: 'SBI ··4410',
        ),
        words: const [
          'STOP TRACKING THIS ACCOUNT?',
          'SBI ··4410',
          'Nothing leaves it in Cove anymore. Its page stays, read only, '
              'under Stopped.',
          'Stop tracking',
          'Keep it',
        ],
        yesKey: V3StopTrackingAccountConfirmSheet.confirmButtonKey,
        noKey: V3StopTrackingAccountConfirmSheet.keepButtonKey,
      );
    });

    testWidgets('Delete account', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3DeleteAccountConfirmSheet.show(
          context: c,
          displayLabel: 'SBI ··4410',
        ),
        words: const ['DELETE THIS ACCOUNT?', 'Delete', 'Keep it'],
        yesKey: V3DeleteAccountConfirmSheet.confirmButtonKey,
        noKey: V3DeleteAccountConfirmSheet.keepButtonKey,
      );
    });

    testWidgets('Delete this loan?', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3DeleteLoanConfirmSheet.show(
          context: c,
          loanName: 'Car loan',
          paidCount: 3,
        ),
        words: const [
          'DELETE THIS LOAN?',
          'Car loan',
          'Removes Car loan and its 3 paid EMIs from Loans.',
        ],
        yesKey: V3DeleteLoanConfirmSheet.confirmButtonKey,
        noKey: V3DeleteLoanConfirmSheet.keepButtonKey,
      );
    });

    testWidgets('Stop this bill?', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3StopBillConfirmSheet.show(
          context: c,
          kind: CommitmentKind.bill,
          name: 'Broadband',
        ),
        words: const [
          'STOP THIS BILL?',
          'Broadband',
          'No reminders from next month. Payments already made stay in '
              'History.',
          'Stop bill',
          'Keep it',
        ],
        yesKey: V3StopBillConfirmSheet.confirmButtonKey,
        noKey: V3StopBillConfirmSheet.keepButtonKey,
      );
    });

    testWidgets('Cancel this subscription?', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3StopBillConfirmSheet.show(
          context: c,
          kind: CommitmentKind.subscription,
          name: 'Netflix',
        ),
        words: const [
          'CANCEL THIS SUBSCRIPTION?',
          'Netflix',
          'Cove stops counting it from next month. Cancel it with Netflix too.',
          'Cancel it',
        ],
        yesKey: V3StopBillConfirmSheet.confirmButtonKey,
        noKey: V3StopBillConfirmSheet.keepButtonKey,
      );
    });

    testWidgets('Stop this salary?', (tester) async {
      await _expectConfirm(
        tester,
        show: V3StopSalaryConfirmSheet.show,
        words: const ['STOP THIS SALARY?', 'Past months keep their income.'],
        yesKey: V3StopSalaryConfirmSheet.confirmButtonKey,
        noKey: V3StopSalaryConfirmSheet.keepButtonKey,
      );
    });

    testWidgets('Close this goal?', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3CloseGoalConfirmSheet.show(c, goalName: 'Goa trip'),
        words: const [
          'CLOSE THIS GOAL?',
          'Goa trip',
          'Close goal',
          'Keep going',
        ],
        yesKey: V3CloseGoalConfirmSheet.confirmKey,
        noKey: V3CloseGoalConfirmSheet.keepKey,
      );
    });

    testWidgets('Stop the monthly put-in? (change 57 rows)', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3StopSipConfirmSheet.show(
          c,
          name: 'Emergency fund',
          rows: const [
            V3ConfirmRow('Stops', '₹15,000 a month'),
            V3ConfirmRow('Stays in it', '₹1,80,000'),
          ],
        ),
        words: const [
          'STOP THE MONTHLY PUT-IN?',
          'Emergency fund',
          'Stops',
          'Stays in it',
          'The goal date moves out. Start it again any time.',
          'Stop it',
        ],
        yesKey: V3StopSipConfirmSheet.confirmButtonKey,
        noKey: V3StopSipConfirmSheet.keepButtonKey,
      );
    });

    testWidgets('Delete this saving?', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3DeleteSavingConfirmSheet.show(
          context: c,
          title: 'Delete this saving?',
        ),
        words: const ['DELETE THIS SAVING?', 'Delete', 'Keep it'],
        yesKey: V3DeleteSavingConfirmSheet.confirmButtonKey,
        noKey: V3DeleteSavingConfirmSheet.keepButtonKey,
      );
    });

    testWidgets('Delete this paper?', (tester) async {
      await _expectConfirm(
        tester,
        show: (c) => V3DeletePaperSheet.show(
          c,
          name: 'Car insurance',
          body: V3DeletePaperSheet.sharedLine,
        ),
        words: const [
          'DELETE THIS PAPER?',
          'Car insurance',
          'The file goes too, for both of you. You can’t undo this.',
        ],
        yesKey: V3DeletePaperSheet.deleteKey,
        noKey: V3DeletePaperSheet.keepKey,
      );
    });
  });

  group('Discard this? on Money forms (change 49)', () {
    /// Untouched closes silently; a tap inside then the dim asks; Keep editing
    /// keeps the form; Discard closes it.
    Future<void> expectGuard(
      WidgetTester tester, {
      required Future<Object?> Function(BuildContext context) open,
      required Finder form,
      required Finder tapInside,
    }) async {
      await _host(tester, open);
      await _open(tester);
      expect(form, findsOneWidget);
      await tester.tapAt(_dim);
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(form, findsNothing);

      await _open(tester);
      await tester.tap(tapInside);
      await tester.pumpAndSettle();
      await tester.tapAt(_dim);
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      expect(find.text('DISCARD THIS?'), findsOneWidget);
      expect(find.text('Keep editing'), findsOneWidget);

      await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(form, findsOneWidget);

      await tester.tapAt(_dim);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(form, findsNothing);
    }

    testWidgets('Loan text field sheet', (tester) async {
      await expectGuard(
        tester,
        open: (c) => V3LoanTextFieldSheet.show(
          context: c,
          title: 'Lender',
          capsLabel: 'LENDER',
          initialValue: 'HDFC',
          hintText: 'HDFC Bank',
        ),
        form: find.byKey(V3LoanTextFieldSheet.sheetKey),
        tapInside: find.byKey(V3LoanTextFieldSheet.inputKey),
      );
    });

    testWidgets('Paper text sheet (rename)', (tester) async {
      await expectGuard(
        tester,
        open: (c) => V3PaperTextSheet.show(
          c,
          title: 'Rename paper',
          initial: 'Car insurance',
        ),
        form: find.byKey(V3PaperTextSheet.fieldKey),
        tapInside: find.byKey(V3PaperTextSheet.fieldKey),
      );
    });

    testWidgets('New saving kind is a pop-up and asks once touched', (
      tester,
    ) async {
      await expectGuard(
        tester,
        open: (c) => V3NewSavingKindSheet.show(
          context: c,
          onCreateOverride: (name, rate) async => 'custom_$name',
        ),
        form: find.byKey(V3NewSavingKindSheet.sheetKey),
        tapInside: find.byKey(V3NewSavingKindSheet.nameInputKey),
      );
      // It is a centred pop-up, not a bottom sheet (Figma 692:33044).
      await _open(tester);
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.byType(V3Sheet), findsNothing);
      expect(find.text('NEW SAVING KIND'), findsOneWidget);
      expect(find.text('What is it?'), findsOneWidget);
    });

    testWidgets('Typing without a tap also counts as a change', (tester) async {
      await _host(
        tester,
        (c) => V3PaperTextSheet.show(c, title: 'Rename paper', initial: 'A'),
      );
      await _open(tester);
      await tester.enterText(find.byKey(V3PaperTextSheet.fieldKey), 'B');
      await tester.pumpAndSettle();
      await tester.tapAt(_dim);
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
    });
  });
}
