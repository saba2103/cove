// V3.16c: Get loan-free sooner and the which-loan line (change logs 17 and
// 66, frames 692:20429 and 692:20528). The maths on Today's fixture, the
// zero-months wording, one loan, no loans, a person's view, a skipped EMI,
// and the page at 393 and at 200 percent on 320 x 568.
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

LoanPlanComparison _plan(
  Iterable<LoanSummaryItem> loans,
  int extra, {
  String anchor = '2026-10',
}) =>
    computeLoanPlanComparison(
      runningLoans: loans,
      anchorMonth: anchor,
      selectedExtra: extra.toDouble(),
    );

/// Today's fixture with [loanId]'s October EMI (due [dueOn]) skipped.
V3CommitmentFixture _skipped(String loanId, String dueOn, DateTime next) {
  final b = V3CommitmentFixtures.today();
  return V3CommitmentFixture(
    scenario: b.scenario,
    now: b.now,
    activeMonth: b.activeMonth,
    home: b.home,
    authUser: b.authUser,
    viewerProfile: b.viewerProfile,
    partnerProfile: b.partnerProfile,
    hasPartner: b.hasPartner,
    viewerAvatar: b.viewerAvatar,
    partnerAvatar: b.partnerAvatar,
    budgetRows: b.budgetRows,
    expenses: b.expenses,
    subscriptions: [
      for (final s in b.subscriptions)
        s.id == loanId ? s.copyWith(nextBillingDate: next) : s,
    ],
    payments: [
      ...b.payments,
      LocalCommitmentPayment(
        id: 'pay_${loanId}_skip',
        subscriptionId: loanId,
        dueOn: dueOn,
        state: 'skipped',
        source: 'exact',
        markedBy: b.home.createdBy,
        markedAt: DateTime.utc(2026, 10, 21, 4),
      ),
    ],
    incomes: b.incomes,
    incomeAmounts: b.incomeAmounts,
    incomeReceipts: b.incomeReceipts,
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required V3CommitmentFixture fixture,
  int? extra,
  Size size = const Size(393, 2600),
  double textScale = 1.0,
  List<Override> more = const <Override>[],
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final scaler = TextScaler.linear(textScale);
  await withClock(Clock.fixed(fixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: <Override>[
          ...fixture.providerOverrides(loanExtraChip: extra),
          ...more,
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: scaler,
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: const V3LoansPage(hasBottomNav: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3SelectedLoanPlanStrategyNotifier.resetTestState();
  });

  group('V3.16c the maths (Today, 19 loans)', () {
    final loans = V3CommitmentFixtures.today().loansOverview().runningLoans;

    test('no extra: Mar ’28, 17 months sooner, the one sub-line', () {
      final p = _plan(loans, 0);
      expect(p.rollsSooner, isTrue);
      expect(p.rolledNoExtra.loanFreeShortLabel, 'Mar ’28');
      expect(p.rolledMonthsSoonerLabel, '17 months sooner');
      expect(
        p.formatRolledSamePayLine(),
        'When a loan ends, put its EMI into the next one. Same ₹1.39L a month.',
      );
      expect(p.formatExtraImpactLine(), isNull);
      expect(p.formatWhichLoanLine(), isNull);
    });

    test('each chip: the date and the line under the chips', () {
      expect(
        _plan(loans, 2000).formatExtraImpactLine(),
        '+₹2K a month: the last EMI still lands in Mar ’28.',
      );
      expect(
        _plan(loans, 5000).formatExtraImpactLine(),
        '+₹5K a month: the last EMI still lands in Mar ’28.',
      );
      final p10 = _plan(loans, 10000);
      expect(p10.activePlan.loanFreeShortLabel, 'Feb ’28');
      expect(
        p10.formatExtraImpactLine(),
        '+₹10K a month: loan-free Feb ’28, 1 more month sooner.',
      );
      // The headline stays the no-extra roll date with every chip.
      for (final x in kLoanPlanExtraOptions) {
        expect(_plan(loans, x).rolledNoExtra.loanFreeShortLabel, 'Mar ’28');
      }
    });

    test('zero months: never "0 months sooner"', () {
      for (final x in kLoanPlanExtraOptions.skip(1)) {
        final line = _plan(loans, x).formatExtraImpactLine()!;
        expect(line, isNot(contains(' 0 ')));
        expect(line, isNot(contains('0 more months')));
      }
    });

    test('the loan named is the one with least left, months real', () {
      final least = loans.reduce((a, b) => a.leftToPay <= b.leftToPay ? a : b);
      expect(least.subscription.name, 'Merchant loan');
      final p5 = _plan(loans, 5000);
      expect(p5.extraTarget!.id, least.subscription.id);
      expect(p5.extraTarget!.monthsWithoutExtra, 4);
      expect(p5.extraTarget!.monthsWithExtra, 1);
      expect(
        p5.formatWhichLoanLine(),
        'Put it into Merchant loan first, the least left (₹5,200). It ends in '
        '1 month instead of 4, then its EMI rolls into the next.',
      );
      expect(
        _plan(loans, 2000).formatWhichLoanLine(),
        'Put it into Merchant loan first, the least left (₹5,200). It ends in '
        '2 months instead of 4, then its EMI rolls into the next.',
      );
    });

    test('one loan: nothing rolls, no which-loan line', () {
      final one = loans.where((l) => l.subscription.name == 'Wedding loan');
      final p = _plan(one, 5000);
      expect(p.rollsSooner, isFalse);
      expect(p.extraTarget, isNull);
      expect(p.formatWhichLoanLine(), isNull);
      expect(p.formatExtraImpactLine(), startsWith('+₹5K a month: loan-free '));
      expect(
        LoanPlanComparison.nothingToRollLine,
        'Pay a little more each month and it ends sooner.',
      );
    });

    test('a skipped EMI moves its loan out a month', () {
      final f = _skipped('e15', '2026-10-22', DateTime(2026, 11, 22));
      final skipped = f.loansOverview().runningLoans;
      final merchant = skipped.firstWhere((l) => l.subscription.id == 'e15');
      expect(merchant.skippedMonths, contains('2026-10'));
      int closeStep(LoanPlanComparison p) =>
          p.baseline.closes.firstWhere((c) => c.id == 'e15').stepMonth;
      // Paying each loan alone, it pays nothing in October: 4 EMIs from
      // November end in month 5 instead of 4.
      final loans = V3CommitmentFixtures.today().loansOverview().runningLoans;
      expect(closeStep(_plan(loans, 0)), 4);
      expect(closeStep(_plan(skipped, 0)), 5);
      // The Wedding loan ends last: skipping it moves loan-free out a month.
      final w = _skipped('e1', '2026-10-25', DateTime(2026, 11, 25))
          .loansOverview()
          .plan;
      final base = V3CommitmentFixtures.today().loansOverview().plan;
      expect(w.baseline.months, base.baseline.months + 1);
    });
  });

  group('V3.16c providers', () {
    test("a person's view plans only that person's EMIs", () {
      final f = V3CommitmentFixtures.today();
      ProviderContainer c(V3View view) {
        final x = ProviderContainer(
          overrides: [
            ...f.providerOverrides(loanExtraChip: 5000),
            v3ViewProvider.overrideWith(() => V3ViewController(view)),
          ],
        );
        addTearDown(x.dispose);
        return x;
      }

      final together = c(V3View.together).read(
        v3ViewLoanPlanComparisonProvider,
      );
      final partnerC = c(V3View.partner);
      final partner = partnerC.read(v3ViewLoanPlanComparisonProvider);
      final partnerLoans = partnerC
          .read(v3ViewLoansOverviewProvider)
          .runningLoans;
      expect(partner.currentMonthlyEmis, lessThan(together.currentMonthlyEmis));
      expect(
        partner,
        _plan(partnerLoans, 5000),
        reason: 'the plan is built from the view’s own loans',
      );
    });

    test('an old Costliest first pick no longer reorders the plan', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final f = V3CommitmentFixtures.withAllLoanInterestRates(
        V3CommitmentFixtures.today(),
      );
      final c = ProviderContainer(
        overrides: f.providerOverrides(
          loanPlanStrategy: LoanPlanStrategy.costliestFirst,
        ),
      );
      addTearDown(c.dispose);
      final p = c.read(v3ViewLoanPlanComparisonProvider);
      expect(p.effectiveStrategy, LoanPlanStrategy.smallestFirst);
      expect(p.canUseCostliestFirst, isTrue, reason: 'the maths stays');
    });
  });

  group('V3.16c the page', () {
    testWidgets('no extra: the title, date, sooner and sub-line; no cards',
        (tester) async {
      await _pump(tester, fixture: V3CommitmentFixtures.today());
      expect(find.text('Get loan-free sooner'), findsOneWidget);
      expect(find.text('Mar ’28', findRichText: true), findsOneWidget);
      expect(find.text('17 months sooner', findRichText: true), findsOneWidget);
      expect(find.text('Smallest first'), findsNothing);
      expect(find.text('Costliest first'), findsNothing);
      expect(find.text('Your plan'), findsNothing);
      expect(find.byKey(V3LoansPage.extraImpactLineKey), findsNothing);
      expect(find.byKey(V3LoansPage.whichLoanLineKey), findsNothing);
    });

    testWidgets('+₹5K picked: the frame’s two lines, live', (tester) async {
      await _pump(tester, fixture: V3CommitmentFixtures.today());
      await tester.tap(find.byKey(V3LoansPage.extraChipKey(5000)));
      await tester.pumpAndSettle();
      expect(
        find.text('+₹5K a month: the last EMI still lands in Mar ’28.',
            findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text(
          'Put it into Merchant loan first, the least left (₹5,200). It ends '
          'in 1 month instead of 4, then its EMI rolls into the next.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(V3LoansPage.extraChipKey(10000)));
      await tester.pumpAndSettle();
      expect(
        find.text('+₹10K a month: loan-free Feb ’28, 1 more month sooner.',
            findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('the missed page shows it under the Missed card',
        (tester) async {
      await _pump(tester, fixture: V3CommitmentFixtures.missedPayment());
      final missed = tester.getTopLeft(
        find.byKey(V3LoansPage.missedLoanCardKey),
      );
      final plan = tester.getTopLeft(
        find.byKey(V3LoansPage.yourPlanSectionKey),
      );
      expect(plan.dy, greaterThan(missed.dy));
      expect(find.byKey(V3LoansPage.extraChipsRowKey), findsOneWidget);
    });

    testWidgets('no loans: the block is gone', (tester) async {
      await _pump(tester, fixture: V3CommitmentFixtures.dayOne());
      expect(find.byKey(V3LoansPage.yourPlanSectionKey), findsNothing);
      expect(find.text('Get loan-free sooner'), findsNothing);
    });

    testWidgets('200 percent on 320 x 568: no overflow, nothing clipped',
        (tester) async {
      await _pump(
        tester,
        fixture: V3CommitmentFixtures.today(),
        extra: 5000,
        size: const Size(320, 568),
        textScale: 2.0,
      );
      await tester.scrollUntilVisible(
        find.byKey(V3LoansPage.whichLoanLineKey),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final ro in tester.allRenderObjects) {
        if (ro is RenderParagraph) {
          expect(ro.didExceedMaxLines, isFalse, reason: ro.text.toPlainText());
        }
      }
      // The green says the number in words too.
      expect(find.text('17 months sooner', findRichText: true), findsOneWidget);
    });
  });
}
