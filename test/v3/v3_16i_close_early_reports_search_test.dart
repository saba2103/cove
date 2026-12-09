// V3.16i: Close early says the interest you skip (change log 77), the loan-free
// date is said once on Loans (69 §2), the month report opens on the Spent card
// (69 §3), and a search with no results says so (53).
import 'package:clock/clock.dart';
import 'package:cove/v3/charts/v3_loans_payoff_curve.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

/// A running loan of [emi] a month with [left] EMIs left at [rate]% a year
/// (`null`: no rate added), built on a fixture loan's row.
LoanSummaryItem _loan(
  LoanSummaryItem base, {
  required String id,
  required double emi,
  required int left,
  required double? rate,
  bool noCost = false,
}) {
  return LoanSummaryItem(
    subscription: base.subscription.copyWith(id: id, name: 'Loan $id'),
    loanType: base.loanType,
    markedHow: base.markedHow,
    whoPays: base.whoPays,
    lender: base.lender,
    dueDay: base.dueDay,
    cycleMonths: 1,
    firstEmiMonth: '2026-01',
    endMonth: '2028-12',
    loanFreeMonth: '2029-01',
    totalInstallments: left + 2,
    paidInstallments: 2,
    leftInstallments: left,
    installmentAmount: emi,
    monthlyEmi: emi,
    leftToPay: emi * left,
    paidSoFar: emi * 2,
    totalPayable: emi * (left + 2),
    effectiveInterestRate: noCost ? 0.0 : rate,
    isNoCost: noCost,
    isClosed: false,
    closedHow: null,
    nextDueDate: DateTime.utc(2026, 11, 5),
  );
}

Set<String> _words(WidgetTester tester) => <String>{
      for (final ro in tester.allRenderObjects)
        if (ro is RenderParagraph)
          ro.text.toPlainText().replaceAll(' ', ' ').trim(),
    };

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required Widget home,
  required List<Override> overrides,
  required DateTime now,
  Size size = const Size(393, 2400),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);
  await withClock(Clock.fixed(now), () async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: V3ToastHost(autoDismiss: false, child: home),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
  return container;
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Close early: interest you skip', () {
    late LoanSummaryItem base;
    setUp(() {
      final f = V3CommitmentFixtures.today();
      final container = ProviderContainer(overrides: f.providerOverrides());
      addTearDown(container.dispose);
      base = container.read(v3LoansOverviewProvider).runningLoans.first;
    });

    test(
        'three loans, three rates: payoff P = A × (1 − (1 + i)^−n) / i with '
        'i = rate / 1200, interest = A × n − P', () {
      // A ₹10,000 × 24 at 12%: P = 2,12,434, interest 27,566.
      // B ₹5,000 × 6 at 18%:   P = 28,486,   interest 1,514.
      // C ₹3,000 × 10 at 9.5%: P = 28,734,   interest 1,266.
      final loans = [
        _loan(base, id: 'a', emi: 10000, left: 24, rate: 12),
        _loan(base, id: 'b', emi: 5000, left: 6, rate: 18),
        _loan(base, id: 'c', emi: 3000, left: 10, rate: 9.5),
      ];
      expect(loanPayoffNow(loans[0]), 212434);
      expect(loanInterestLeft(loans[1]), 1514);
      final s = computeCloseEarlySummary(
        runningLoans: loans,
        pickedLoanIds: const {'a', 'b', 'c'},
      );
      expect(s.cardCapsHeader, 'IF YOU CLOSE THESE 3');
      expect(s.moreInHandPerMonth, 18000);
      // Over the next year: each EMI × min(12, months left).
      expect(s.overNextYear, 10000 * 12 + 5000 * 6 + 3000 * 10);
      expect(s.toCloseNow, 212434 + 28486 + 28734);
      expect(s.interestSkipped, 27566 + 1514 + 1266);
      expect(
        s.interestLine,
        "Closing now pays what's left on the loan, not the interest still to "
        'come. Rates are what you added on each loan.',
      );
    });

    test('a loan with no rate adds no interest and the line says so', () {
      final loans = [
        _loan(base, id: 'a', emi: 10000, left: 24, rate: 12),
        _loan(base, id: 'n', emi: 4000, left: 8, rate: null),
        _loan(base, id: 'z', emi: 2000, left: 5, rate: null, noCost: true),
      ];
      final s = computeCloseEarlySummary(
        runningLoans: loans,
        pickedLoanIds: const {'a', 'n', 'z'},
      );
      expect(loanInterestLeft(loans[1]), 0);
      expect(loanPayoffNow(loans[1]), 32000);
      expect(s.interestSkipped, 27566);
      expect(s.toCloseNow, 212434 + 32000 + 10000);
      expect(s.pickedNoRateCount, 1);
      expect(s.pickedNoCostCount, 1);
      expect(
        s.interestLine,
        "Closing now pays what's left on the loan, not the interest still to "
        'come. 1 of these is a no-cost EMI: no interest to save there. 1 of '
        'these has no rate added: Cove counts no interest there. Rates are '
        'what you added on each loan.',
      );

      final onlyNoRate = computeCloseEarlySummary(
        runningLoans: loans,
        pickedLoanIds: const {'n'},
      );
      expect(onlyNoRate.interestSkipped, 0);
      expect(
        onlyNoRate.interestLine,
        '1 of these has no rate added: Cove counts no interest there. It '
        'frees the money each month. Rates are what you added on each loan.',
      );

      final onlyNoCost = computeCloseEarlySummary(
        runningLoans: loans,
        pickedLoanIds: const {'z'},
      );
      expect(
        onlyNoCost.interestLine,
        'These are no-cost EMIs, so closing them saves no interest. It frees '
        'the money each month. Rates are what you added on each loan.',
      );
    });

    testWidgets('the page shows the card, the rates and the interest row',
        (tester) async {
      final f = V3CommitmentFixtures.today();
      await _pump(
        tester,
        home: const V3CloseEarlyPage(),
        overrides: f.providerOverrides(
          closeEarlyPickedIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
        ),
        now: f.now,
      );
      final w = _words(tester);
      expect(w, contains('IF YOU CLOSE THESE 3'));
      expect(w, contains('OVER THE NEXT YEAR'));
      expect(w, contains('INTEREST YOU SKIP'));
      expect(find.byKey(V3CloseEarlyPage.interestSkipAmountKey), findsOneWidget);
      expect(
        w.any((t) => t.contains('% a year ·') || t.startsWith('No-cost ·')),
        isTrue,
      );
      expect(w.where((t) => t.startsWith('Loan-free')), isEmpty);
    });

    testWidgets('200% on 320 x 568: no overflow', (tester) async {
      final f = V3CommitmentFixtures.today();
      await _pump(
        tester,
        home: const V3CloseEarlyPage(),
        overrides: f.providerOverrides(
          closeEarlyPickedIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
        ),
        now: f.now,
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Loans says the loan-free date once', (tester) async {
    final f = V3CommitmentFixtures.today();
    await _pump(
      tester,
      home: const V3LoansPage(),
      overrides: f.providerOverrides(),
      now: f.now,
      size: const Size(393, 3600),
    );
    // The Left to pay line ends on its dot; Loan-free in keeps the date.
    expect(
      _words(tester).where((t) => t.startsWith('Loan-free ·')),
      isEmpty,
    );
    expect(find.byKey(V3LoansPage.loanFreeInReadoutKey), findsOneWidget);
    final curve = tester.widget<V3LoansPayoffCurve>(
      find.byKey(V3LoansPage.payoffCurveKey),
    );
    expect(curve.endLabel, isNull);
  });

  group('Report Spent card', () {
    for (final fixture in [
      V3ReportFixtures.octoberOverBudget(),
      V3ReportFixtures.septemberHeld(),
    ]) {
      testWidgets(
          '${fixture.reportMonth}: the card equals the Spends figures for the '
          'same month', (tester) async {
        final c = await _pump(
          tester,
          home: V3MonthReportSheet(month: fixture.reportMonth),
          overrides: fixture.providerOverrides(),
          now: fixture.moneyBase.now,
          size: const Size(393, 2800),
        );
        final totals =
            c.read(v3MonthSpendTotalsProvider(fixture.reportMonth));
        final card = tester.widget<V3ReportSpentCard>(
          find.byType(V3ReportSpentCard),
        );
        expect(card.header.spent, totals.spent);
        expect(card.header.budget, totals.budget);
        expect(card.header.isOverBudget, totals.isOverBudget);
        if (totals.isOverBudget) {
          expect(card.header.overBudgetBy, closeTo(totals.overBy, 0.01));
          expect(
            find.byKey(V3ReportSpentCard.overOutlineKey),
            findsOneWidget,
          );
          expect(find.text('Over by'), findsOneWidget);
        } else {
          expect(find.byKey(V3ReportSpentCard.overOutlineKey), findsNothing);
          expect(find.text('Left'), findsOneWidget);
        }
        final w = _words(tester);
        expect(
          w,
          contains('SPENT IN ${totals.monthName.toUpperCase()}'),
        );
        expect(w, contains('Day-to-day spends. Bills and EMIs not included.'));
        expect(w, contains('A day'));
        expect(find.byKey(V3ReportSpentCard.blockKey), findsOneWidget);
      });
    }

    test('the block: mid up to the budget, then over lines past it', () {
      final over = reportSpentBlockColors(
        spent: 52340,
        budget: 50000,
        width: 313,
      );
      expect(over.first, V3Colors.midMark);
      expect(over.last, V3Colors.spendOver);
      final held = reportSpentBlockColors(
        spent: 46180,
        budget: 50000,
        width: 313,
      );
      expect(held.first, V3Colors.midMark);
      expect(held.last, V3Colors.line);
      expect(held, isNot(contains(V3Colors.spendOver)));
    });

    testWidgets('200% on 320 x 568: no overflow', (tester) async {
      final fixture = V3ReportFixtures.octoberOverBudget();
      await _pump(
        tester,
        home: V3MonthReportSheet(month: fixture.reportMonth),
        overrides: fixture.providerOverrides(),
        now: fixture.moneyBase.now,
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Search with no results', () {
    testWidgets('says so and Clear search and filters brings spends back',
        (tester) async {
      final f = V3SpendFixtures.today();
      final c = await _pump(
        tester,
        home: const V3SpendsSearchPage(
          initialQuery: 'pottery class',
          debounceDuration: Duration.zero,
          hasBottomNav: false,
        ),
        overrides: f.providerOverrides(),
        now: f.now,
      );
      expect(find.byKey(V3SpendsSearchPage.noResultsKey), findsOneWidget);
      final w = _words(tester);
      expect(w, contains('Nothing matches “pottery class”'));
      expect(
        w,
        contains('Try a shop name or a category, or clear the filters.'),
      );
      expect(w, contains('0 spends · ₹0'));

      c.read(v3SpendsFilterProvider.notifier).setCategory('Groceries');
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3SpendsSearchPage.clearSearchAndFiltersKey),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsSearchPage.noResultsKey), findsNothing);
      expect(c.read(v3SpendsFilterProvider).category, isNull);
      final field = tester.widget<TextField>(
        find.byKey(V3SpendsSearchPage.textFieldKey),
      );
      expect(field.controller!.text, isEmpty);
    });

    testWidgets('filters alone: "Nothing with these filters"', (tester) async {
      final f = V3SpendFixtures.today();
      final c = await _pump(
        tester,
        home: const V3SpendsSearchPage(
          debounceDuration: Duration.zero,
          hasBottomNav: false,
        ),
        overrides: f.providerOverrides(),
        now: f.now,
      );
      expect(find.byKey(V3SpendsSearchPage.noResultsKey), findsNothing);
      c.read(v3SpendsFilterProvider.notifier).setCategory('Not a category');
      await tester.pumpAndSettle();
      expect(find.text('Nothing with these filters'), findsOneWidget);
    });

    testWidgets('200% on 320 x 568: no overflow', (tester) async {
      final f = V3SpendFixtures.today();
      await _pump(
        tester,
        home: const V3SpendsSearchPage(
          initialQuery: 'pottery class',
          debounceDuration: Duration.zero,
        ),
        overrides: f.providerOverrides(),
        now: f.now,
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3SpendsSearchPage.noResultsKey), findsOneWidget);
    });
  });
}
