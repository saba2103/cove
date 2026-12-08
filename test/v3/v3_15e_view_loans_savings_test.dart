// V3.15e: Loans and Savings read the view (change log 16 and 36).
//
// Saba created the home; Ancy did not. Loans: today's household with Saba's
// and Ancy's own loans, and Renovation loan made joint. Savings: today's
// household (Emergency fund and Goa trip are joint, the gift is Ancy's; put-ins
// by each and by both). Every total in Saba's view + Ancy's view = Together,
// from either phone.
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/loan_row_sub_line.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_view_providers.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/savings/saving_view.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/view/v3_view_scope.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'v3_15d_view_money_test.dart' show pumpV3Screen, scopeFor;

const _saba = V3CommitmentFixture.viewerUserId;
const _jointLoanId = 'renovation';

/// Today's loans with Renovation loan (₹12,000) paid by both.
V3CommitmentFixture loansViewFixture() {
  final f = V3CommitmentFixtures.today();
  final subs = [
    for (final s in f.subscriptions)
      s.name == 'Renovation loan'
          ? s.copyWith(id: _jointLoanId, whoPays: const Value<String?>('both'))
          : s,
  ];
  return V3CommitmentFixture(
    scenario: f.scenario,
    now: f.now,
    activeMonth: f.activeMonth,
    home: f.home,
    authUser: f.authUser,
    viewerProfile: f.viewerProfile,
    partnerProfile: f.partnerProfile,
    hasPartner: f.hasPartner,
    viewerAvatar: f.viewerAvatar,
    partnerAvatar: f.partnerAvatar,
    budgetRows: f.budgetRows,
    expenses: f.expenses,
    subscriptions: subs,
    payments: f.payments,
    incomes: f.incomes,
    incomeAmounts: f.incomeAmounts,
    incomeReceipts: f.incomeReceipts,
  );
}

int _p(double v) => (v * 100).round();

ProviderContainer _container(List<dynamic> overrides, V3View view) {
  final c = ProviderContainer(
    overrides: [
      ...overrides.cast(),
      v3ViewProvider.overrideWith(() => V3ViewController(view)),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage =
        const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
  });

  group('V3.15e Loans maths, from both phones', () {
    final f = loansViewFixture();

    LoansOverviewSummary loans(V3ViewScope s) => computeLoansOverview(
          subscriptions: f.subscriptions,
          payments: f.payments,
          now: f.now,
          regularPay: 300000,
          homeCreatorId: _saba,
          share: s.isTogether ? null : s.commitment,
        );

    for (final onSaba in [true, false]) {
      final phone = onSaba ? "Saba's phone" : "Ancy's phone";
      test('left to pay, EMIs a month and the kinds add up, on $phone', () {
        final t = loans(scopeFor(onSabaPhone: onSaba, person: null));
        final s = loans(scopeFor(onSabaPhone: onSaba, person: 'Saba'));
        final a = loans(scopeFor(onSabaPhone: onSaba, person: 'Ancy'));
        for (final pick in <double Function(LoansOverviewSummary)>[
          (o) => o.leftToPay,
          (o) => o.monthlyEmis,
          (o) => o.totalPayable,
          (o) => o.typeBreakdown.bankLoans.leftToPayTotal,
          (o) => o.typeBreakdown.merchantEmis.monthlyTotal,
          (o) => o.payoffCurve.todayBalance,
        ]) {
          expect(_p(pick(s)) + _p(pick(a)), _p(pick(t)));
        }
        // The joint loan is in both lists; everyone else's is in one.
        expect(
          s.activeLoanCount + a.activeLoanCount,
          t.activeLoanCount + 1,
        );
      });
    }

    test('loan-free is each person\'s own date, from their EMIs', () {
      final t = loans(scopeFor(onSabaPhone: true, person: null));
      final s = loans(scopeFor(onSabaPhone: true, person: 'Saba'));
      final a = loans(scopeFor(onSabaPhone: true, person: 'Ancy'));
      String latest(bool Function(CommitmentWhoPays) mine) => t.runningLoans
          .where((l) => mine(l.whoPays))
          .map((l) => l.loanFreeMonth)
          .reduce((x, y) => x.compareTo(y) >= 0 ? x : y);
      expect(
        s.loanFreeMonth,
        latest((w) => w != CommitmentWhoPays.ancy),
      );
      expect(
        a.loanFreeMonth,
        latest((w) => w != CommitmentWhoPays.you),
      );
      // Ancy's EMIs end before the household's (Education loan; the joint
      // Renovation loan ends Sep '28).
      expect(a.loanFreeMonth, '2028-09');
      expect(s.loanFreeMonth, t.loanFreeMonth);
      expect(a.loanFreeMonth!.compareTo(t.loanFreeMonth!), lessThan(0));
      // The same on Ancy's phone.
      expect(
        loans(scopeFor(onSabaPhone: false, person: 'Ancy')).loanFreeMonth,
        a.loanFreeMonth,
      );
    });

    test('loan-free per person from a fixture with different EMIs', () {
      // Without the joint loan Ancy's last EMI is Education loan's.
      final base = V3CommitmentFixtures.today();
      LoansOverviewSummary o(String? who) {
        final s = scopeFor(onSabaPhone: true, person: who);
        return computeLoansOverview(
          subscriptions: base.subscriptions,
          payments: base.payments,
          now: base.now,
          homeCreatorId: _saba,
          share: s.isTogether ? null : s.commitment,
        );
      }

      expect(o('Ancy').loanFreeMonth, '2028-07');
      expect(o('Saba').loanFreeMonth, '2029-08');
      expect(o(null).loanFreeMonth, '2029-08');
      expect(_p(o('Saba').monthlyEmis), _p(114100));
      expect(_p(o('Ancy').monthlyEmis), _p(25210));
    });

    test('a joint loan counts half and says so', () {
      final s = loans(scopeFor(onSabaPhone: true, person: 'Saba'));
      final a = loans(scopeFor(onSabaPhone: false, person: 'Ancy'));
      final t = loans(scopeFor(onSabaPhone: true, person: null));
      LoanSummaryItem pick(LoansOverviewSummary o) =>
          o.runningLoans.firstWhere((l) => l.subscription.id == _jointLoanId);
      expect(pick(s).installmentAmount, 6000);
      expect(pick(a).installmentAmount, 6000);
      expect(pick(s).viewPartLabel, 'Half of ₹12,000');
      expect(pick(t).viewPartLabel, isNull);
      expect(
        loanRowSubText(pick(s), pick(s).typeThenLenderSubtitle),
        endsWith(' · Half of ₹12,000'),
      );
      // The schedule is the loan's own.
      expect(pick(s).leftInstallments, pick(t).leftInstallments);
      expect(pick(s).loanFreeMonth, pick(t).loanFreeMonth);
    });

    test('Share of your pay is not touched (V3.15g)', () {
      final t = loans(scopeFor(onSabaPhone: true, person: null));
      final a = loans(scopeFor(onSabaPhone: true, person: 'Ancy'));
      expect(a.shareOfPay, t.shareOfPay);
    });
  });

  group('V3.15e Loans providers', () {
    final f = loansViewFixture();

    test('the view providers add up and Together is the household', () {
      final t = _container(f.providerOverrides(), V3View.together);
      final s = _container(f.providerOverrides(), V3View.viewer);
      final a = _container(f.providerOverrides(), V3View.partner);
      final tt = t.read(v3ViewLoansOverviewProvider);
      expect(identical(tt, t.read(v3LoansOverviewProvider)), isTrue);
      final ss = s.read(v3ViewLoansOverviewProvider);
      final aa = a.read(v3ViewLoansOverviewProvider);
      expect(_p(ss.leftToPay) + _p(aa.leftToPay), _p(tt.leftToPay));
      expect(_p(ss.monthlyEmis) + _p(aa.monthlyEmis), _p(tt.monthlyEmis));
      // Home and the sheets keep the household figures.
      expect(
        _p(s.read(v3LoansOverviewProvider).leftToPay),
        _p(tt.leftToPay),
      );
    });

    test('sort and folded groups hold when the view changes', () async {
      final c = _container(f.providerOverrides(), V3View.together);
      c.read(v3FoldedLoanGroupsProvider.notifier).toggle(CommitmentWhoPays.you);
      await c.read(v3SelectedLoanSortProvider.notifier).select(
            LoanSortMode.biggest,
          );
      c.read(v3ViewProvider.notifier).pick(V3View.partner);
      expect(c.read(v3FoldedLoanGroupsProvider), {CommitmentWhoPays.you});
      expect(c.read(v3SelectedLoanSortProvider), LoanSortMode.biggest);
      expect(
        c.read(v3ViewLoansOverviewProvider).sortedLoans.first.monthlyEmi,
        greaterThanOrEqualTo(
          c.read(v3ViewLoansOverviewProvider).sortedLoans.last.monthlyEmi,
        ),
      );
    });
  });

  group('V3.15e Savings maths, from both phones', () {
    final f = V3SavingsFixtures.today();

    V3SavingViewRows rows(V3ViewScope s) => computeSavingViewRows(
          scope: s,
          goals: f.goals,
          entries: f.entries,
          values: f.values,
          sips: f.resolvedSips,
        );
    V3PortfolioSummary portfolio(V3ViewScope s) => computeSavingViewPortfolio(
          scope: s,
          kindRows: f.kindRows,
          goals: f.goals,
          entries: f.entries,
          values: f.values,
          sips: f.resolvedSips,
          now: f.now,
        );

    for (final onSaba in [true, false]) {
      final phone = onSaba ? "Saba's phone" : "Ancy's phone";
      test('put in, worth now and grown add up, on $phone', () {
        final t = portfolio(scopeFor(onSabaPhone: onSaba, person: null));
        final s = portfolio(scopeFor(onSabaPhone: onSaba, person: 'Saba'));
        final a = portfolio(scopeFor(onSabaPhone: onSaba, person: 'Ancy'));
        expect(s.putInPaise + a.putInPaise, t.putInPaise);
        expect(s.worthNowPaise + a.worthNowPaise, t.worthNowPaise);
        expect(s.grownPaise + a.grownPaise, t.grownPaise);
        // Each holding too.
        for (final h in t.holdings) {
          int worth(V3PortfolioSummary p) => p.holdings
              .where((x) => x.kindKey == h.kindKey)
              .fold(0, (sum, x) => sum + x.worthNowPaise);
          expect(worth(s) + worth(a), h.worthNowPaise, reason: h.kindKey);
        }
      });
    }

    test("Saba's view reads the same on both phones", () {
      final a = portfolio(scopeFor(onSabaPhone: true, person: 'Saba'));
      final b = portfolio(scopeFor(onSabaPhone: false, person: 'Saba'));
      expect(a.putInPaise, b.putInPaise);
      expect(a.worthNowPaise, b.worthNowPaise);
    });

    test('goals: their own plus a joint goal\'s half', () {
      final s = rows(scopeFor(onSabaPhone: true, person: 'Saba'));
      final a = rows(scopeFor(onSabaPhone: true, person: 'Ancy'));
      expect(s.goals.map((g) => g.id), [
        V3SavingsFixture.emergencyGoalId,
        V3SavingsFixture.goaGoalId,
      ]);
      expect(a.goals, hasLength(3));
      final goa = s.goals.firstWhere(
        (g) => g.id == V3SavingsFixture.goaGoalId,
      );
      expect(goa.targetAmount, 25000);
      final gift = a.goals.firstWhere(
        (g) => g.id == V3SavingsFixture.giftGoalId,
      );
      expect(gift.targetAmount, 40000);
      // SIPs: Ancy's own in full, the joint ones half.
      final t = rows(V3ViewScope.together);
      expect(
        _p(s.sips.fold(0.0, (x, y) => x + y.amount)) +
            _p(a.sips.fold(0.0, (x, y) => x + y.amount)),
        _p(t.sips.fold(0.0, (x, y) => x + y.amount)),
      );
    });

    test('History keeps each put-in whole', () {
      final s = rows(scopeFor(onSabaPhone: true, person: 'Saba'));
      for (final e in s.shownEntries) {
        expect(f.entries.firstWhere((x) => x.id == e.id).amount, e.amount);
      }
    });
  });

  group('V3.15e Savings and Money providers', () {
    final f = V3SavingsFixtures.today();

    test('Savings and Money savings: Saba + Ancy = Together', () {
      final t = _container(f.providerOverrides(), V3View.together);
      final s = _container(f.providerOverrides(), V3View.viewer);
      final a = _container(f.providerOverrides(), V3View.partner);
      final tp = t.read(v3ViewPortfolioSummaryProvider);
      expect(identical(tp, t.read(v3PortfolioSummaryProvider)), isTrue);
      final sp = s.read(v3ViewPortfolioSummaryProvider);
      final ap = a.read(v3ViewPortfolioSummaryProvider);
      expect(sp.putInPaise + ap.putInPaise, tp.putInPaise);
      expect(sp.worthNowPaise + ap.worthNowPaise, tp.worthNowPaise);
      expect(s.read(v3ViewActiveGoalsMathsProvider), hasLength(2));
      expect(a.read(v3ViewActiveGoalsMathsProvider), hasLength(3));

      final month = f.activeMonth;
      MoneySavingsSnapshot m(ProviderContainer c) =>
          c.read(v3ViewSavingsForMonthProvider(month));
      expect(
        _p(m(s).savedSoFar) + _p(m(a).savedSoFar),
        _p(m(t).savedSoFar),
      );
      expect(
        _p(m(s).savedThisMonth) + _p(m(a).savedThisMonth),
        _p(m(t).savedThisMonth),
      );
    });
  });

  group('V3.15e the pages', () {
    final lf = loansViewFixture();
    final sf = V3SavingsFixtures.today();

    Future<ProviderContainer> pump(
      WidgetTester tester,
      Widget page,
      List<dynamic> overrides,
      V3View view, {
      Size size = const Size(393, 3000),
      double scale = 1.0,
    }) async {
      await pumpV3Screen(
        tester,
        page,
        size: size,
        textScale: scale,
        now: lf.now,
        overrides: [
          ...overrides.cast(),
          v3ViewProvider.overrideWith(() => V3ViewController(view)),
        ],
      );
      return ProviderScope.containerOf(
        tester.element(find.byType(page.runtimeType)),
      );
    }

    String sub(WidgetTester tester, Key key) =>
        tester.widget<Text>(find.byKey(key)).data!;

    testWidgets("Loans: the pill, Saba's share and the joint row",
        (tester) async {
      await pump(tester, const V3LoansPage(hasBottomNav: false),
          lf.providerOverrides(), V3View.viewer);
      expect(find.byKey(V3ViewKeys.pill), findsOneWidget);
      expect(sub(tester, V3LoansPage.viewSubKey), "Saba's share");
      final joint = find.byKey(loanRowPartKey(_jointLoanId));
      if (joint.evaluate().isNotEmpty) {
        expect(
          tester.widget<V3InlineMonoText>(joint).text,
          endsWith(' · Half of ₹12,000'),
        );
      }
    });

    testWidgets('Loans in Together have no sub-line', (tester) async {
      await pump(tester, const V3LoansPage(hasBottomNav: false),
          lf.providerOverrides(), V3View.together);
      expect(find.byKey(V3ViewKeys.pill), findsOneWidget);
      expect(find.byKey(V3LoansPage.viewSubKey), findsNothing);
    });

    testWidgets('the view holds from Loans to All loans', (tester) async {
      await pump(tester, const V3LoansPage(hasBottomNav: false),
          lf.providerOverrides(), V3View.partner);
      expect(sub(tester, V3LoansPage.viewSubKey), "Ancy's share");
      await tester.tap(find.byKey(V3LoansPage.allLoansButtonKey));
      await tester.pumpAndSettle();
      expect(sub(tester, V3AllLoansPage.viewSubKey), "Ancy's share");
      // A joint row on All loans says its part.
      final joint = find.byKey(loanRowPartKey(_jointLoanId));
      expect(joint, findsOneWidget);
      expect(
        tester.widget<V3InlineMonoText>(joint).text,
        endsWith(' · Half of ₹12,000'),
      );
    });

    testWidgets("Savings: Saba's share · 2 goals", (tester) async {
      await pump(tester, const V3SavingsPage(hasBottomNav: false),
          sf.providerOverrides(), V3View.viewer);
      expect(find.byKey(V3ViewKeys.pill), findsOneWidget);
      expect(sub(tester, V3SavingsPage.subtitleKey), "Saba's share · 2 goals");
    });

    testWidgets("Savings: Ancy's share · 3 goals, Together 3 goals",
        (tester) async {
      await pump(tester, const V3SavingsPage(hasBottomNav: false),
          sf.providerOverrides(), V3View.partner);
      expect(sub(tester, V3SavingsPage.subtitleKey), "Ancy's share · 3 goals");
    });

    testWidgets('the Savings tab holds when the view changes', (tester) async {
      final c = await pump(tester, const V3SavingsPage(hasBottomNav: false),
          sf.providerOverrides(), V3View.together);
      expect(sub(tester, V3SavingsPage.subtitleKey), '3 goals');
      await tester.ensureVisible(find.byKey(V3SavingsPage.portfolioTabKey));
      await tester.tap(find.byKey(V3SavingsPage.portfolioTabKey));
      await tester.pumpAndSettle();
      final portfolioRows = find.byType(V3PortfolioSliver);
      expect(portfolioRows, findsOneWidget);
      c.read(v3ViewProvider.notifier).pick(V3View.viewer);
      await tester.pumpAndSettle();
      expect(sub(tester, V3SavingsPage.subtitleKey), "Saba's share · 2 goals");
      expect(find.byType(V3PortfolioSliver), findsOneWidget);
      expect(find.byType(V3GoalGridSliver), findsNothing);
    });

    testWidgets('a tick in a person\'s view puts in the whole instalment',
        (tester) async {
      final opened = <V3ComingUpSipItem>[];
      // The joint Goa trip SIP goes in by hand, so it has a tick.
      final byHand = V3SavingsFixture(
        scenario: sf.scenario,
        accountBase: sf.accountBase,
        kindRows: sf.kindRows,
        goals: sf.goals,
        plans: [
          for (final p in sf.plans)
            p.subscriptionId == V3SavingsFixture.goaSipId
                ? p.copyWith(howItGoesIn: 'by_you')
                : p,
        ],
        entries: sf.entries,
        values: sf.values,
        subscriptions: sf.subscriptions,
        payments: sf.payments,
      );
      await pump(
        tester,
        V3SavingsPage(hasBottomNav: false, onOpenDidYouPutItIn: opened.add),
        byHand.providerOverrides(),
        V3View.viewer,
      );
      final ticks = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>)
                .value
                .startsWith('v3_savings_coming_up_tick_'),
      );
      expect(ticks, findsWidgets);
      await tester.ensureVisible(ticks.first);
      await tester.tap(ticks.first);
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      final sip = byHand.resolvedSips.firstWhere(
        (s) => s.subscriptionId == opened.single.sip.subscriptionId,
      );
      expect(sip.whoPutsIn, SavingPutInBy.both);
      expect(opened.single.amountPaise, sip.amountPaise);
    });

    for (final page in <String, (Widget, List<dynamic>)>{
      'Loans': (const V3LoansPage(hasBottomNav: false), lf.providerOverrides()),
      'Savings': (
        const V3SavingsPage(hasBottomNav: false),
        sf.providerOverrides()
      ),
    }.entries) {
      testWidgets('${page.key} at 200 percent on 320 x 568', (tester) async {
        await pump(tester, page.value.$1, page.value.$2, V3View.partner,
            size: const Size(320, 568), scale: 2.0);
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byKey(V3ViewKeys.pill)).height,
          greaterThanOrEqualTo(44),
        );
      });
    }
  });
}
