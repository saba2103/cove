// V3.15d: Money, Income and Bills read the view (change log 16 and 36).
//
// Saba created the home; Ancy did not. The fixture is the household's today
// with joint bills, a legacy custom split (Rent, ₹50,000 and ₹35,000), an odd
// joint amount, yearly bills, loans for each and both, income for both and
// spends by both. Every total in Saba's view + Ancy's view = Together, from
// either phone.
import 'package:clock/clock.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/commitments/view_share.dart';
import 'package:cove/v3/home/v3_home_data.dart' show v3FilteredSubscriptionsProvider;
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/money_view_providers.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/view/v3_view_scope.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart'
    show buildV3GoldenTheme, loadV3GoldenAssets;

Future<void> pumpV3Screen(
  WidgetTester tester,
  Widget page, {
  required Size size,
  double textScale = 1.0,
  required List<Override> overrides,
  required DateTime now,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final scaler = TextScaler.linear(textScale);
  await withClock(Clock.fixed(now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: scaler,
              disableAnimations: true,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: page,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

const _saba = V3CommitmentFixture.viewerUserId;

/// Today's household with a legacy custom split on Rent and an odd joint
/// amount on Laundry, so halves and saved splits are both exercised.
V3CommitmentFixture viewFixture() {
  final f = V3CommitmentFixtures.today(includeYearlySetAsideBills: true);
  final subs = [
    for (final s in f.subscriptions)
      if (s.id == 'u1')
        s.copyWith(
          splitJson: const Value<String?>('{"you":50000,"ancy":35000}'),
        )
      else if (s.id == 'u19')
        s.copyWith(amount: 299.99)
      else
        s,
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

/// A phone's scope: [onSabaPhone] says who holds it, [person] whose view.
V3ViewScope scopeFor({required bool onSabaPhone, required String? person}) {
  if (person == null) return V3ViewScope.together;
  final isHolder = (person == 'Saba') == onSabaPhone;
  return V3ViewScope(
    view: isHolder ? V3View.viewer : V3View.partner,
    viewerIsHomeCreator: onSabaPhone,
    homeCreatorId: _saba,
    viewerName: onSabaPhone ? 'Saba' : 'Ancy',
    partnerName: onSabaPhone ? 'Ancy' : 'Saba',
  );
}

int _p(double v) => (v * 100).round();

ProviderContainer _container(V3CommitmentFixture f, V3View view) {
  final c = ProviderContainer(
    overrides: [
      ...f.providerOverrides(),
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

  group('V3.15d the share maths, from both phones', () {
    final f = viewFixture();

    BillsOverviewSummary bills(V3ViewScope s) => computeBillsOverview(
          subscriptions: f.subscriptions,
          payments: f.payments,
          month: f.activeMonth,
          now: f.now,
          homeCreatorId: _saba,
          share: s.isTogether ? null : s.commitment,
        );

    for (final onSaba in [true, false]) {
      final phone = onSaba ? "Saba's phone" : "Ancy's phone";
      test('Bills: Saba + Ancy = Together, on $phone', () {
        final t = bills(scopeFor(onSabaPhone: onSaba, person: null));
        final s = bills(scopeFor(onSabaPhone: onSaba, person: 'Saba'));
        final a = bills(scopeFor(onSabaPhone: onSaba, person: 'Ancy'));
        for (final pick in <double Function(BillsOverviewSummary)>[
          (o) => o.billsPerMonth,
          (o) => o.leftThisMonth,
          (o) => o.paidSoFarThisMonth,
          (o) => o.totalThisMonth,
          (o) => o.yearlySetAside.totalMonthlySetAside,
        ]) {
          expect(_p(pick(s)) + _p(pick(a)), _p(pick(t)));
        }
        // A person's list is their own bills plus the joint ones.
        expect(s.scheduledCount, lessThan(t.scheduledCount));
        expect(a.scheduledCount, lessThan(t.scheduledCount));
      });

      test('Money sources: bills, loans and EMIs add up, on $phone', () {
        MoneyBillsSnapshot b(String? who) {
          final s = scopeFor(onSabaPhone: onSaba, person: who);
          return V3CommitmentsBillsSource(
            subscriptions: f.subscriptions,
            payments: f.payments,
            homeCreatorId: _saba,
            share: s.isTogether ? null : s.commitment,
          ).billsForMonth(month: f.activeMonth, now: f.now);
        }

        MoneyLoansSnapshot l(String? who) {
          final s = scopeFor(onSabaPhone: onSaba, person: who);
          return V3CommitmentsLoansSource(
            subscriptions: f.subscriptions,
            payments: f.payments,
            homeCreatorId: _saba,
            share: s.isTogether ? null : s.commitment,
          ).loansForMonth(month: f.activeMonth, now: f.now);
        }

        expect(_p(b('Saba').total) + _p(b('Ancy').total), _p(b(null).total));
        expect(_p(b('Saba').left) + _p(b('Ancy').left), _p(b(null).left));
        expect(
          _p(l('Saba').emisPerMonth) + _p(l('Ancy').emisPerMonth),
          _p(l(null).emisPerMonth),
        );
        expect(
          _p(l('Saba').remainingBalance) + _p(l('Ancy').remainingBalance),
          _p(l(null).remainingBalance),
        );
      });
    }

    test("Saba's view reads the same on both phones", () {
      final onSaba = bills(scopeFor(onSabaPhone: true, person: 'Saba'));
      final onAncy = bills(scopeFor(onSabaPhone: false, person: 'Saba'));
      expect(_p(onSaba.billsPerMonth), _p(onAncy.billsPerMonth));
      expect(_p(onSaba.leftThisMonth), _p(onAncy.leftThisMonth));
    });

    test('a legacy custom split keeps its saved amounts', () {
      final rent = f.subscriptions.firstWhere((s) => s.id == 'u1');
      final s = scopeFor(onSabaPhone: true, person: 'Saba');
      final a = scopeFor(onSabaPhone: true, person: 'Ancy');
      expect(s.commitment(rent, 85000).amount, 50000);
      expect(a.commitment(rent, 85000).amount, 35000);
      // A different amount (a paid price) is shared in the same proportion.
      expect(
        _p(s.commitment(rent, 85001).amount) +
            _p(a.commitment(rent, 85001).amount),
        8500100,
      );
    });

    test('the joint row line', () {
      final o = bills(scopeFor(onSabaPhone: true, person: 'Saba'));
      final rows = [
        for (final g in [...o.stillToGoGroups, ...o.paidGroups]) ...g.items,
      ];
      final cook = rows.firstWhere((i) => i.subscription.id == 'u8');
      expect(cook.viewPartLabel, 'Half of ₹9,000');
      expect(cook.amount, 4500);
      final rent = rows.firstWhere((i) => i.subscription.id == 'u1');
      expect(rent.viewPartLabel, '59% of ₹85,000');
      final own = rows.firstWhere((i) => i.subscription.id == 'u11');
      expect(own.viewPartLabel, isNull);
      // Ancy's own bill is not in Saba's view.
      expect(rows.any((i) => i.subscription.id == 'u18'), isFalse);
      // The row still opens the saved bill, never a halved copy.
      expect(cook.subscription.amount, 9000);
    });
  });

  group('V3.15d Money and Income providers', () {
    final f = viewFixture();

    test('every Money total: Saba + Ancy = Together', () {
      final t = _container(f, V3View.together);
      final s = _container(f, V3View.viewer);
      final a = _container(f, V3View.partner);
      final m = f.activeMonth;
      final splits = [
        for (final c in [t, s, a])
          c.read(v3ViewOverviewSplitForMonthProvider(m)),
      ];
      for (final pick in <double Function(MoneyOverviewSplit)>[
        (x) => x.incomeLanded,
        (x) => x.saved,
        (x) => x.others,
        (x) => x.loans,
        (x) => x.bills,
        (x) => x.expenses,
      ]) {
        expect(
          _p(pick(splits[1])) + _p(pick(splits[2])),
          _p(pick(splits[0])),
        );
      }
      final bt = t.read(v3ViewBillsForMonthProvider(m));
      final bs = s.read(v3ViewBillsForMonthProvider(m));
      final ba = a.read(v3ViewBillsForMonthProvider(m));
      expect(_p(bs.left) + _p(ba.left), _p(bt.left));
      final st = t.read(v3ViewSavingsForMonthProvider(m));
      final ss = s.read(v3ViewSavingsForMonthProvider(m));
      final sa = a.read(v3ViewSavingsForMonthProvider(m));
      expect(_p(ss.savedSoFar) + _p(sa.savedSoFar), _p(st.savedSoFar));
      // Together is the household provider, unchanged.
      expect(splits[0], t.read(v3MoneyOverviewSplitForMonthProvider(m)));
    });

    test('Income: hero, regular pay and rows are that person only', () {
      final m = f.activeMonth;
      final t = _container(f, V3View.together)
          .read(v3ViewIncomeFiguresForMonthProvider(m));
      final s = _container(f, V3View.viewer)
          .read(v3ViewIncomeFiguresForMonthProvider(m));
      final a = _container(f, V3View.partner)
          .read(v3ViewIncomeFiguresForMonthProvider(m));
      expect(_p(s.incomeThisMonth) + _p(a.incomeThisMonth),
          _p(t.incomeThisMonth));
      expect(_p(s.regularPay) + _p(a.regularPay), _p(t.regularPay));
      expect(
        _p(s.expectedThisMonth) + _p(a.expectedThisMonth),
        _p(t.expectedThisMonth),
      );
      expect(s.landedItems.every((i) => i.isViewer), isTrue);
      expect(a.landedItems.every((i) => !i.isViewer), isTrue);
      expect(s.incomeThisMonth, greaterThan(0));
      expect(a.incomeThisMonth, greaterThan(0));
    });

    test('Where the pay goes: bills and loans follow the view', () {
      final m = f.activeMonth;
      final t = _container(f, V3View.together)
          .read(v3ViewPayPlanForMonthProvider(m));
      final s = _container(f, V3View.viewer)
          .read(v3ViewPayPlanForMonthProvider(m));
      final a = _container(f, V3View.partner)
          .read(v3ViewPayPlanForMonthProvider(m));
      expect(_p(s.bills) + _p(a.bills), _p(t.bills));
      expect(_p(s.loans) + _p(a.loans), _p(t.loans));
      expect(_p(s.regularPay) + _p(a.regularPay), _p(t.regularPay));
      // The spend budget is shared: it stays whole in each view.
      expect(s.spendBudget, t.spendBudget);
    });

    test('the spends sentence', () {
      final c = _container(f, V3View.viewer);
      final spent = c.read(v3ViewSpentForMonthProvider(f.activeMonth))!;
      final other = _container(f, V3View.partner)
          .read(v3ViewSpentForMonthProvider(f.activeMonth))!;
      expect(_p(spent.mine) + _p(other.mine), _p(spent.all));
      expect(spent.budget, isNotNull);
      expect(
        moneyViewSpentLine(
          const V3ViewSpent(mine: 21600, all: 38400, budget: 50000),
        ),
        '56% of ₹38.4K, the ₹50K budget is shared',
      );
      expect(
        moneyViewSpentLine(const V3ViewSpent(mine: 21600, all: 38400)),
        '56% of ₹38.4K',
      );
      expect(
        _container(f, V3View.together)
            .read(v3ViewSpentForMonthProvider(f.activeMonth)),
        isNull,
      );
    });

    test('the view holds inside the tab and resets on a tab change', () {
      final c = _container(f, V3View.together);
      final together = c.read(v3CurrentBillsPageOverviewProvider);
      c.read(v3ViewProvider.notifier).pick(V3View.partner);
      // Money, Bills and a bill read the one view.
      expect(c.read(v3ViewScopeProvider).view, V3View.partner);
      final ancys = c.read(v3CurrentBillsPageOverviewProvider);
      expect(_p(ancys.billsPerMonth), lessThan(_p(together.billsPerMonth)));
      c.read(v3ViewProvider.notifier).tabChanged();
      expect(c.read(v3ViewScopeProvider).isTogether, isTrue);
      expect(
        _p(c.read(v3CurrentBillsPageOverviewProvider).billsPerMonth),
        _p(together.billsPerMonth),
      );
    });

    test('the other phone: its pill and the data are unaffected', () {
      final mine = _container(f, V3View.together);
      final theirs = _container(f, V3View.together);
      final rowsBefore = mine.read(v3FilteredSubscriptionsProvider);
      mine.read(v3ViewProvider.notifier).pick(V3View.viewer);
      mine.read(v3ViewOverviewSplitForMonthProvider(f.activeMonth));
      expect(theirs.read(v3ViewProvider), V3View.together);
      expect(theirs.read(v3ViewScopeProvider).isTogether, isTrue);
      expect(
        identical(mine.read(v3FilteredSubscriptionsProvider), rowsBefore),
        isTrue,
      );
      expect(
        mine
            .read(v3FilteredSubscriptionsProvider)
            .firstWhere((s) => s.id == 'u8')
            .amount,
        9000,
      );
    });

    test('without a partner the view is always Together', () {
      final solo = V3CommitmentFixtures.today();
      final noPartner = V3CommitmentFixture(
        scenario: solo.scenario,
        now: solo.now,
        activeMonth: solo.activeMonth,
        home: solo.home,
        authUser: solo.authUser,
        viewerProfile: solo.viewerProfile,
        partnerProfile: solo.partnerProfile,
        hasPartner: false,
        viewerAvatar: solo.viewerAvatar,
        budgetRows: solo.budgetRows,
        expenses: solo.expenses,
        subscriptions: solo.subscriptions,
        payments: solo.payments,
        incomes: solo.incomes,
        incomeAmounts: solo.incomeAmounts,
      );
      final c = _container(noPartner, V3View.partner);
      expect(c.read(v3ViewScopeProvider).isTogether, isTrue);
    });
  });

  group('V3.15d the pages', () {
    final f = viewFixture();

    Future<void> pump(WidgetTester tester, Widget page, V3View view,
        {Size size = const Size(393, 852), double scale = 1.0}) async {
      await pumpV3Screen(
        tester,
        page,
        size: size,
        textScale: scale,
        now: f.now,
        overrides: [
          ...f.providerOverrides(),
          v3ViewProvider.overrideWith(() => V3ViewController(view)),
        ],
      );
    }

    testWidgets('Bills: the pill, the sub-line and the joint row',
        (tester) async {
      await pump(tester, const V3BillsPage(), V3View.viewer,
          size: const Size(393, 3200));
      expect(find.byKey(V3ViewKeys.pill), findsOneWidget);
      final label = tester
          .widget<V3InlineMonoText>(find.byKey(V3BillsPage.monthlyTotalLabelKey))
          .text;
      expect(label, startsWith("Saba's share · ₹"));
      expect(label, endsWith(' a month'));
      // Car insurance (₹3,600, both) is still to go.
      final joint = find.byKey(V3BillsPage.rowPartKey('u22'));
      expect(
        tester.widget<V3InlineMonoText>(joint).text,
        endsWith(' · Half of ₹3,600'),
      );
    });

    testWidgets('Bills in Together keep the plain sub-line', (tester) async {
      await pump(tester, const V3BillsPage(), V3View.together);
      final label = tester
          .widget<V3InlineMonoText>(find.byKey(V3BillsPage.monthlyTotalLabelKey))
          .text;
      expect(label, isNot(contains('share')));
      expect(find.byKey(V3BillsPage.rowPartKey('u8')), findsNothing);
    });

    testWidgets("Money: the pill, Ancy's share and the Spent card",
        (tester) async {
      await pump(tester, const V3MoneyPage(hasBottomNav: false), V3View.partner,
          size: const Size(393, 3200));
      expect(find.byKey(V3ViewKeys.pill), findsOneWidget);
      expect(find.text("Ancy's share"), findsOneWidget);
      final line = find.byKey(V3MoneyPage.viewSpentLineKey);
      expect(find.text('SPENT'), findsOneWidget);
      expect(
        tester.widget<V3InlineMonoText>(line).text,
        matches(RegExp(r'^\d+% of ₹[\d.]+[KL]?, the ₹[\d.]+[KL]? budget is shared$')),
      );
    });

    testWidgets("Income: Saba's share, Saba's income only", (tester) async {
      await pump(tester, const V3IncomePage(hasBottomNav: false), V3View.viewer);
      expect(find.byKey(V3ViewKeys.pill), findsOneWidget);
      expect(find.text("Saba's share"), findsOneWidget);
      expect(find.textContaining('· Ancy'), findsNothing);
    });

    testWidgets('the sub-line is read after the title', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const V3MoneyPage(hasBottomNav: false), V3View.viewer);
      final title = tester.getSemantics(find.text('Money').first);
      final sub = tester.getSemantics(find.text("Saba's share"));
      expect(title.label, 'Money');
      expect(sub.label, "Saba's share");
      expect(
        tester.getTopLeft(find.text("Saba's share")).dy,
        greaterThan(tester.getTopLeft(find.text('Money').first).dy),
      );
      handle.dispose();
    });

    for (final page in <String, Widget>{
      'Money': const V3MoneyPage(hasBottomNav: false),
      'Income': const V3IncomePage(hasBottomNav: false),
      'Bills': const V3BillsPage(),
    }.entries) {
      testWidgets('${page.key} at 200 percent on 320 x 568', (tester) async {
        await pump(tester, page.value, V3View.viewer,
            size: const Size(320, 568), scale: 2.0);
        expect(tester.takeException(), isNull);
        expect(find.byKey(V3ViewKeys.pill), findsOneWidget);
        expect(tester.getSize(find.byKey(V3ViewKeys.pill)).height,
            greaterThanOrEqualTo(44));
      });
    }

    test('the share helper is the one rule', () {
      expect(
        viewShare(
          const V3ShareItem(who: CommitmentWhoPays.both, amount: 9000),
          V3View.viewer,
          viewerIsHomeCreator: true,
        ).amount,
        4500,
      );
    });
  });
}
