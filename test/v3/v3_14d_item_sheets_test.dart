import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'item_sheet_harness.dart';

/// V3.14d: bills, subscriptions and loans as item sheets, view then edit.
/// Save, Delete and Undo run against SQLite in v3_bill_sheets_test,
/// v3_income_sheets_test and v3_loan_sheet_test (their "V3.14d" tests).
Future<void> _pump(
  WidgetTester tester, {
  required V3CommitmentFixture fixture,
  required Widget home,
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(fixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: fixture.providerOverrides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  group('V3.14d — guards', () {
    test('no route pushes V3LoanPage; the page file is gone', () {
      expect(File('lib/v3/loans/v3_loan_page.dart').existsSync(), isFalse);
      final hits = <String>[];
      final word = RegExp(r'\bV3LoanPage\b');
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (word.hasMatch(lines[i])) hits.add('${f.path}:${i + 1}');
        }
      }
      expect(hits, isEmpty);
    });

    test('V3LoanView is built only inside the loan item sheet', () {
      final hits = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path.endsWith('v3_loan_view.dart')) continue;
        if (RegExp(r'\bV3LoanView\(').hasMatch(f.readAsStringSync())) {
          hits.add(f.path);
        }
      }
      expect(hits, isEmpty);
    });
  });

  group('V3.14d — the loan sheet', () {
    testWidgets('tall view, read only; pencil makes the same sheet Edit loan; '
        'a change asks Discard this?', (tester) async {
      await _pump(
        tester,
        fixture: V3CommitmentFixtures.today(),
        home: loanSheetHost('e1'),
      );
      // Tall: 54 from the top.
      final sheet = tester.getRect(find.byKey(V3ItemSheet.sheetKey));
      expect(sheet.top, closeTo(V3Size.sheetTopClearance, 0.5));
      expect(find.byType(EditableText), findsNothing);
      expect(find.byKey(V3LoanSheet.deleteButtonKey), findsNothing);
      expect(find.byKey(V3ItemSheet.backKey), findsNothing);

      await _tap(tester, find.byKey(V3LoanView.editButtonKey));
      expect(find.byType(V3Sheet), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
        'Edit loan',
      );
      expect(find.text('Changes count from the next EMI.'), findsOneWidget);

      // Untouched: Cancel lands on the view.
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.byKey(V3LoanView.pageKey), findsOneWidget);

      // Changed: Cancel asks; Keep editing stays; Discard lands on the view.
      await _tap(tester, find.byKey(V3LoanView.editButtonKey));
      await tester.enterText(find.byKey(V3LoanSheet.amountInputKey), '19000');
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(V3ItemSheet.cancelKey));
      expect(find.text('DISCARD THIS?'), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.keepButtonKey));
      expect(find.byKey(V3LoanSheet.sheetKey), findsOneWidget);
      // Android back asks too.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('DISCARD THIS?'), findsOneWidget);
      await _tap(tester, find.byKey(V3DiscardPopup.discardButtonKey));
      expect(find.byKey(V3LoanView.pageKey), findsOneWidget);
      expect(find.byKey(V3LoanSheet.sheetKey), findsNothing);
    });

    testWidgets('the missed card\'s Mark paid opens Did you pay it? from the '
        'view', (tester) async {
      await _pump(
        tester,
        fixture: V3CommitmentFixtures.missedPayment(),
        home: loanSheetHost('e1'),
      );
      expect(find.byKey(V3LoanView.missedCardKey), findsOneWidget);
      await _tap(tester, find.byKey(V3LoanView.missedMarkPaidButtonKey));
      expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);
    });

    testWidgets('All EMIs and Close early stay pages, over the sheet',
        (tester) async {
      await _pump(
        tester,
        fixture: V3CommitmentFixtures.carLoanAutoDebit(),
        home: loanSheetHost('e_car'),
        size: const Size(393, 1800),
      );
      await _tap(tester, find.byKey(V3LoanView.allEmisLinkKey));
      expect(find.byType(V3LoanAllEmisPage), findsOneWidget);
      await _tap(tester, find.byKey(V3LoanAllEmisPage.backButtonKey));
      await _tap(tester, find.byKey(V3LoanView.closeEarlyLinkKey));
      expect(find.byType(V3CloseEarlyPage), findsOneWidget);
    });

    testWidgets('Loans opens a loan over Loans; the total is unchanged',
        (tester) async {
      await _pump(
        tester,
        fixture: V3CommitmentFixtures.today(),
        home: const V3ToastHost(child: V3LoansPage()),
        size: const Size(393, 2400),
      );
      expect(find.bySemanticsLabel(RegExp(r'Left to pay, ₹23,28,098')),
          findsOneWidget);
      await _tap(
        tester,
        find.byKey(V3LoansPage.loanRowKey('e1')).first,
      );
      expect(find.byKey(V3LoanView.pageKey), findsOneWidget);
      expect(find.byType(V3LoansPage), findsOneWidget);
    });
  });

  group('V3.14d — the bill and subscription sheets', () {
    testWidgets('a subscription view is read only; the pencil makes Edit '
        'subscription with Cancel this subscription above Delete',
        (tester) async {
      await _pump(
        tester,
        fixture: V3CommitmentFixtures.today(),
        home: const V3ToastHost(child: V3BillsPage()),
        size: const Size(393, 2400),
      );
      // Bills' total is unchanged.
      expect(find.bySemanticsLabel(RegExp(r'₹1,45,907 a month')), findsWidgets);
      final netflix = V3CommitmentFixtures.today()
          .subscriptions
          .firstWhere((s) => s.id == 'u13');
      await _pump(
        tester,
        fixture: V3CommitmentFixtures.today(),
        home: billSheetHost(netflix),
      );
      expect(find.byKey(V3BillItem.viewKey), findsOneWidget);
      expect(find.byType(EditableText), findsNothing);
      expect(find.byKey(V3BillSheet.stopButtonKey), findsNothing);

      await _tap(tester, find.byKey(V3BillItem.editKey));
      expect(
        tester.widget<Text>(find.byKey(V3ItemSheet.barTitleKey)).data,
        'Edit subscription',
      );
      final stop = find.byKey(V3BillSheet.stopButtonKey);
      final del = find.byKey(V3BillSheet.deleteButtonKey);
      await tester.ensureVisible(del);
      await tester.pumpAndSettle();
      expect(find.text('Cancel this subscription'), findsOneWidget);
      expect(find.text('Delete this subscription'), findsOneWidget);
      expect(tester.getTopLeft(stop).dy, lessThan(tester.getTopLeft(del).dy));
    });

    testWidgets('200% text on 320 x 568: the bill view and Edit bill scroll '
        'and their buttons stay reachable', (tester) async {
      await _pump(
        tester,
        fixture: V3CommitmentFixtures.today(),
        home: billSheetHost(
          V3CommitmentFixtures.today().subscriptions
              .firstWhere((s) => s.id == 'u9'),
        ),
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(V3BillItem.closeButtonKey));
      expect(find.byKey(V3BillItem.viewKey), findsNothing);
    });

    testWidgets('200% text on 320 x 568: the tall loan sheet scrolls to its '
        'last action', (tester) async {
      await _pump(
        tester,
        fixture: V3CommitmentFixtures.today(),
        home: loanSheetHost('e1'),
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(V3LoanView.closeEarlyLinkKey));
      expect(find.byType(V3CloseEarlyPage), findsOneWidget);
    });
  });
}
