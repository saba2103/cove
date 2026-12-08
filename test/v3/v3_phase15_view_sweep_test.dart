// V3.15j item 2: the sum sweep (change log 16 and 36).
//
// Every page that carries the view switch: Money, Income, Bills, Loans,
// Savings, Time and Calendar, Routines, Habits, To-do, Mood and Accounts.
// Saba created the home; Ancy did not.
//
// 1. For every total a page shows, Saba's view + Ancy's view = Together,
//    from both phones where the maths takes a phone. Money adds up to the
//    paisa. Item counts add up with each joint item counted once: a joint
//    bill, loan, goal, plan, routine, habit or shared to-do shows in both
//    people's views (change 16), so the rule is Saba's ∪ Ancy's = Together.
//    Where a figure is the household's in every view by decision, the test
//    asserts that rule instead (each one says why).
// 2. Together is the default on every tab; Habits opens on your own view.
// 3. A pick holds inside the tab and goes back to Together on a tab change;
//    leaving Habits puts back the view you had.
// 4. No page keeps a second, older who control: one V3ViewPill, no photos
//    beside it in the header, no Routines chips.
// 5. A guard over lib/v3: no per-page view state or per-phone saved view
//    besides the allow list (each entry with its reason).
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/accounts/account_page_helpers.dart';
import 'package:cove/v3/accounts/account_providers.dart';
import 'package:cove/v3/accounts/v3_accounts_and_cards_page.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_view_providers.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/todo_data.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/savings/saving_view.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart'
    show calendarAmount, v3CalendarBillsProvider;
import 'package:cove/v3/time/calendar/calendar_range_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/habits_data.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/routines_data.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart'
    show V3TimeOwner, V3TimePeople;
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/view/v3_view_scope.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:cove/v3/widgets/v3_widgets.dart' show V3ToastHost;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart' show loadV3GoldenAssets;
import 'time/calendar_day_harness.dart';
import 'time/habits_harness.dart';
import 'time/routines_harness.dart';
import 'time/time_page_harness.dart';
import 'v3_15d_view_money_test.dart' show pumpV3Screen, scopeFor, viewFixture;
import 'v3_15e_view_loans_savings_test.dart' show loansViewFixture;
import 'v3_15f_harness.dart';

const _saba = V3CommitmentFixture.viewerUserId;
const _phones = {"Saba's phone": true, "Ancy's phone": false};

int _p(double v) => (v * 100).round();

ProviderContainer _container(List<Override> overrides, V3View view) {
  final c = ProviderContainer(
    overrides: [
      ...overrides,
      v3ViewProvider.overrideWith(() => V3ViewController(view)),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

/// The Time people as each phone reads them.
const V3TimePeople _ancyPhonePeople = V3TimePeople(
  viewerId: V3TimeFixture.ancyId,
  partnerId: V3TimeFixture.youId,
  partnerName: 'Saba',
);

V3TimePeople _timePeople({required bool onSaba}) =>
    onSaba ? kTimePagePeople : _ancyPhonePeople;

/// The view that shows [person] on the phone in hand (null: Together).
V3View _viewOf(String? person, {required bool onSaba}) {
  if (person == null) return V3View.together;
  return (person == 'Saba') == onSaba ? V3View.viewer : V3View.partner;
}

V3CalendarInputs _calendarInputs({required bool onSaba}) => V3CalendarInputs(
  sources: V3TimeFixture.today().toSources(),
  people: _timePeople(onSaba: onSaba),
  // The AC instalment is Saba's; the Internet is joint, half each
  // (V3.15j: each bill carries both people's parts, viewer first).
  bills: [
    for (final b in kCalendarBills)
      V3CalendarBill(
        id: b.id,
        name: b.name,
        dueDay: b.dueDay,
        amount: b.amount,
        viewerAmount: b.id == 'bill_ac'
            ? (onSaba ? b.amount : 0)
            : b.amount / 2,
        partnerAmount: b.id == 'bill_ac'
            ? (onSaba ? 0 : b.amount)
            : b.amount / 2,
      ),
  ],
  spends: [
    for (final s in kCalendarSpends)
      V3CalendarSpend(
        day: s.day,
        amount: s.amount,
        byViewer: onSaba ? s.byViewer : !s.byViewer,
      ),
  ],
);

/// A widget test that unmounts the page and lets drift close its streams.
void _testWidgets(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage = const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
  });

  // ===========================================================================
  // 1. Saba + Ancy = Together, page by page
  // ===========================================================================
  group('the sum sweep', () {
    // ------------------------------------------------------------- Money
    test('Money: every block adds up (the page providers)', () {
      final f = viewFixture();
      final m = f.activeMonth;
      final t = _container(f.providerOverrides(), V3View.together);
      final s = _container(f.providerOverrides(), V3View.viewer);
      final a = _container(f.providerOverrides(), V3View.partner);
      final split = [
        for (final c in [t, s, a])
          c.read(v3ViewOverviewSplitForMonthProvider(m)),
      ];
      for (final (name, pick)
          in <(String, double Function(MoneyOverviewSplit))>[
            ('income landed', (x) => x.incomeLanded),
            ('saved', (x) => x.saved),
            ('others', (x) => x.others),
            ('loans', (x) => x.loans),
            ('bills', (x) => x.bills),
            ('spends', (x) => x.expenses),
          ]) {
        expect(
          _p(pick(split[1])) + _p(pick(split[2])),
          _p(pick(split[0])),
          reason: name,
        );
      }
      MoneyBillsSnapshot b(ProviderContainer c) =>
          c.read(v3ViewBillsForMonthProvider(m));
      expect(_p(b(s).total) + _p(b(a).total), _p(b(t).total));
      expect(_p(b(s).left) + _p(b(a).left), _p(b(t).left));
      MoneySavingsSnapshot sv(ProviderContainer c) =>
          c.read(v3ViewSavingsForMonthProvider(m));
      expect(_p(sv(s).savedSoFar) + _p(sv(a).savedSoFar), _p(sv(t).savedSoFar));
      expect(
        _p(sv(s).savedThisMonth) + _p(sv(a).savedThisMonth),
        _p(sv(t).savedThisMonth),
      );
      // The Spent card in a person's view: theirs + the other's = all.
      final ss = s.read(v3ViewSpentForMonthProvider(m))!;
      final as = a.read(v3ViewSpentForMonthProvider(m))!;
      expect(_p(ss.mine) + _p(as.mine), _p(ss.all));
      expect(_p(ss.all), _p(as.all));
      // Together shows Left to spend, not SPENT.
      expect(t.read(v3ViewSpentForMonthProvider(m)), isNull);
    });

    // ------------------------------------------------------------ Income
    test('Income: hero, regular pay, expected and Where the pay goes', () {
      final f = viewFixture();
      final m = f.activeMonth;
      final cs = [
        for (final v in [V3View.together, V3View.viewer, V3View.partner])
          _container(f.providerOverrides(), v),
      ];
      final fig = [
        for (final c in cs) c.read(v3ViewIncomeFiguresForMonthProvider(m)),
      ];
      for (final (name, pick) in <(String, double Function(dynamic))>[
        ('income this month', (x) => x.incomeThisMonth as double),
        ('regular pay', (x) => x.regularPay as double),
        ('expected', (x) => x.expectedThisMonth as double),
      ]) {
        expect(
          _p(pick(fig[1])) + _p(pick(fig[2])),
          _p(pick(fig[0])),
          reason: name,
        );
      }
      expect(
        fig[1].landedItems.length + fig[2].landedItems.length,
        fig[0].landedItems.length,
        reason: 'each pay is one person\'s',
      );
      final plan = [
        for (final c in cs) c.read(v3ViewPayPlanForMonthProvider(m)),
      ];
      expect(_p(plan[1].bills) + _p(plan[2].bills), _p(plan[0].bills));
      expect(_p(plan[1].loans) + _p(plan[2].loans), _p(plan[0].loans));
      expect(
        _p(plan[1].regularPay) + _p(plan[2].regularPay),
        _p(plan[0].regularPay),
      );
      // Decision (V3.15d, Saba to confirm): the spend budget is shared, so
      // Where the pay goes keeps it whole in each person's view; this slice
      // (and "No job yet") is the one that does not add up.
      expect(plan[1].spendBudget, plan[0].spendBudget);
      expect(plan[2].spendBudget, plan[0].spendBudget);
    });

    // ------------------------------------------------------------- Bills
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('Bills: money and rows add up, on $phone', () {
        final f = viewFixture();
        BillsOverviewSummary o(String? who) {
          final s = scopeFor(onSabaPhone: onSaba, person: who);
          return computeBillsOverview(
            subscriptions: f.subscriptions,
            payments: f.payments,
            month: f.activeMonth,
            now: f.now,
            homeCreatorId: _saba,
            share: s.isTogether ? null : s.commitment,
          );
        }

        final t = o(null), s = o('Saba'), a = o('Ancy');
        for (final (name, pick)
            in <(String, double Function(BillsOverviewSummary))>[
              ('a month', (x) => x.billsPerMonth),
              ('left', (x) => x.leftThisMonth),
              ('paid', (x) => x.paidSoFarThisMonth),
              ('total', (x) => x.totalThisMonth),
              (
                'yearly set-aside',
                (x) => x.yearlySetAside.totalMonthlySetAside,
              ),
            ]) {
          expect(_p(pick(s)) + _p(pick(a)), _p(pick(t)), reason: name);
        }
        Set<String> ids(BillsOverviewSummary x) => {
          for (final g in [...x.stillToGoGroups, ...x.paidGroups])
            for (final i in g.items) i.subscription.id,
        };
        Set<String> joint(BillsOverviewSummary x) => {
          for (final g in [...x.stillToGoGroups, ...x.paidGroups])
            for (final i in g.items)
              if (i.viewPartLabel != null) i.subscription.id,
        };
        // Rows: each joint bill once.
        expect(ids(s).union(ids(a)), ids(t));
        expect(ids(s).intersection(ids(a)), joint(s));
        expect(joint(s), joint(a));
        expect(joint(s), isNotEmpty);
      });
    }

    test('Bills: the page provider reads the view and adds up', () {
      final f = viewFixture();
      double month(V3View v) => _container(
        f.providerOverrides(),
        v,
      ).read(v3CurrentBillsPageOverviewProvider).billsPerMonth;
      expect(
        _p(month(V3View.viewer)) + _p(month(V3View.partner)),
        _p(month(V3View.together)),
      );
    });

    test('Calendar bills: each bill carries both parts, which add up', () {
      final f = viewFixture();
      final bills = _container(
        f.providerOverrides(),
        V3View.together,
      ).read(v3CalendarBillsProvider);
      expect(bills, isNotEmpty);
      var joint = 0;
      for (final b in bills) {
        expect(b.viewerAmount, isNotNull, reason: b.name);
        expect(
          _p(b.viewerAmount!) + _p(b.partnerAmount!),
          _p(b.amount),
          reason: b.name,
        );
        if (b.viewerAmount! > 0 && b.partnerAmount! > 0) joint++;
      }
      expect(joint, greaterThan(0), reason: 'a joint bill is in the fixture');
    });

    // ------------------------------------------------------------- Loans
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('Loans: left, EMIs, total, kinds, curve and rows, on $phone', () {
        final f = loansViewFixture();
        LoansOverviewSummary o(String? who) {
          final s = scopeFor(onSabaPhone: onSaba, person: who);
          return computeLoansOverview(
            subscriptions: f.subscriptions,
            payments: f.payments,
            now: f.now,
            regularPay: 300000,
            homeCreatorId: _saba,
            share: s.isTogether ? null : s.commitment,
          );
        }

        final t = o(null), s = o('Saba'), a = o('Ancy');
        for (final (name, pick)
            in <(String, double Function(LoansOverviewSummary))>[
              ('left to pay', (x) => x.leftToPay),
              ('EMIs a month', (x) => x.monthlyEmis),
              ('total payable', (x) => x.totalPayable),
              (
                'bank loans left',
                (x) => x.typeBreakdown.bankLoans.leftToPayTotal,
              ),
              (
                'EMIs a month',
                (x) => x.typeBreakdown.merchantEmis.monthlyTotal,
              ),
              ('curve today', (x) => x.payoffCurve.todayBalance),
            ]) {
          expect(_p(pick(s)) + _p(pick(a)), _p(pick(t)), reason: name);
        }
        Set<String> ids(LoansOverviewSummary x) => {
          for (final l in x.runningLoans) l.subscription.id,
        };
        Set<String> joint(LoansOverviewSummary x) => {
          for (final l in x.runningLoans)
            if (l.viewPartLabel != null) l.subscription.id,
        };
        expect(ids(s).union(ids(a)), ids(t));
        expect(ids(s).intersection(ids(a)), joint(s));
        expect(joint(s), {'renovation'});
        expect(s.activeLoanCount + a.activeLoanCount, t.activeLoanCount + 1);
        // Decision (V3.15e): Share of your pay stays the household's; the
        // Loans page no longer shows it (V3.15g), All loans' sub-line does.
        expect(s.shareOfPay, t.shareOfPay);
        expect(a.shareOfPay, t.shareOfPay);
      });
    }

    test('Loans: the page providers and Who pays the EMIs add up', () {
      final f = loansViewFixture();
      final t = _container(f.providerOverrides(), V3View.together);
      final s = _container(f.providerOverrides(), V3View.viewer);
      final a = _container(f.providerOverrides(), V3View.partner);
      LoansOverviewSummary o(ProviderContainer c) =>
          c.read(v3ViewLoansOverviewProvider);
      expect(_p(o(s).leftToPay) + _p(o(a).leftToPay), _p(o(t).leftToPay));
      expect(_p(o(s).monthlyEmis) + _p(o(a).monthlyEmis), _p(o(t).monthlyEmis));
      // Together is the household provider itself.
      expect(identical(o(t), t.read(v3LoansOverviewProvider)), isTrue);
    });

    // ----------------------------------------------------------- Savings
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('Savings: put in, worth, grown, each holding, goals, SIPs, '
          'on $phone', () {
        final f = V3SavingsFixtures.today();
        V3PortfolioSummary p(String? who) => computeSavingViewPortfolio(
          scope: scopeFor(onSabaPhone: onSaba, person: who),
          kindRows: f.kindRows,
          goals: f.goals,
          entries: f.entries,
          values: f.values,
          sips: f.resolvedSips,
          now: f.now,
        );
        V3SavingViewRows r(String? who) => computeSavingViewRows(
          scope: scopeFor(onSabaPhone: onSaba, person: who),
          goals: f.goals,
          entries: f.entries,
          values: f.values,
          sips: f.resolvedSips,
        );
        final t = p(null), s = p('Saba'), a = p('Ancy');
        expect(s.putInPaise + a.putInPaise, t.putInPaise);
        expect(s.worthNowPaise + a.worthNowPaise, t.worthNowPaise);
        expect(s.grownPaise + a.grownPaise, t.grownPaise);
        for (final h in t.holdings) {
          int w(V3PortfolioSummary x) => x.holdings
              .where((y) => y.kindKey == h.kindKey)
              .fold(0, (sum, y) => sum + y.worthNowPaise);
          int pi(V3PortfolioSummary x) => x.holdings
              .where((y) => y.kindKey == h.kindKey)
              .fold(0, (sum, y) => sum + y.netPutInPaise);
          expect(w(s) + w(a), h.worthNowPaise, reason: h.kindKey);
          expect(pi(s) + pi(a), h.netPutInPaise, reason: h.kindKey);
        }
        final rt = r(null), rs = r('Saba'), ra = r('Ancy');
        // Goals: each joint goal once, at half its target in each view.
        final sg = {for (final g in rs.goals) g.id};
        final ag = {for (final g in ra.goals) g.id};
        expect(sg.union(ag), {for (final g in rt.goals) g.id});
        for (final id in sg.intersection(ag)) {
          double target(V3SavingViewRows x) =>
              x.goals.firstWhere((g) => g.id == id).targetAmount;
          expect(_p(target(rs)) + _p(target(ra)), _p(target(rt)), reason: id);
        }
        int sips(V3SavingViewRows x) =>
            x.sips.fold(0, (sum, y) => sum + _p(y.amount));
        expect(sips(rs) + sips(ra), sips(rt));
      });
    }

    test('Savings: the page providers add up; Emergency fund stays whole', () {
      final f = V3SavingsFixtures.today();
      final t = _container(f.providerOverrides(), V3View.together);
      final s = _container(f.providerOverrides(), V3View.viewer);
      final a = _container(f.providerOverrides(), V3View.partner);
      V3PortfolioSummary p(ProviderContainer c) =>
          c.read(v3ViewPortfolioSummaryProvider);
      expect(p(s).putInPaise + p(a).putInPaise, p(t).putInPaise);
      expect(p(s).worthNowPaise + p(a).worthNowPaise, p(t).worthNowPaise);
      expect(identical(p(t), t.read(v3PortfolioSummaryProvider)), isTrue);
      // Decision (V3.15e): the Emergency fund card is the household's in
      // every view; its Raise and Keep write to the shared goal.
      final ef = t.read(v3EmergencyFundSummaryProvider);
      expect(ef, isNotNull);
      expect(s.read(v3EmergencyFundSummaryProvider), ef);
      expect(a.read(v3EmergencyFundSummaryProvider), ef);
    });

    // --------------------------------------------------- Time and Calendar
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('Calendar Day, Week and Month: spends and plans, on $phone', () {
        final inputs = _calendarInputs(onSaba: onSaba);
        final now = kTimePageNow;
        final today = DateTime.utc(now.year, now.month, now.day);
        V3View v(String? who) => _viewOf(who, onSaba: onSaba);

        // Day: spent today.
        double spent(String? who) =>
            computeCalendarDay(
              inputs: inputs,
              day: today,
              now: now,
              who: v(who),
            ).spent ??
            0;
        expect(spent(null), greaterThan(0));
        expect(_p(spent('Saba')) + _p(spent('Ancy')), _p(spent(null)));
        expect(_p(spent('Saba')), _p(3140), reason: "Saba's spends");

        // Week: each day's spent line and plans.
        V3CalendarWeekData week(String? who) => computeCalendarWeek(
          inputs: inputs,
          day: today,
          now: now,
          who: v(who),
          amount: calendarAmount,
        );
        final wt = week(null), ws = week('Saba'), wa = week('Ancy');
        Set<String> plans(V3CalendarWeekData w) => {
          for (final d in w.days)
            for (final p in d.plans) '${d.day.toIso8601String()}|${p.planId}',
        };
        expect(plans(wt), isNotEmpty);
        // A plan for both shows in both views, once in Together.
        expect(plans(ws).union(plans(wa)), plans(wt));
        // "₹X due": each view counts its part (V3.15j fix, change log 16).
        expect(wt.dueTotal, greaterThan(0));
        expect(_p(ws.dueTotal) + _p(wa.dueTotal), _p(wt.dueTotal));
        expect(_p(ws.dueTotal), _p(8874 + 44201 / 2), reason: "Saba's part");

        // Month: plans and birthdays, each shared one once.
        V3CalendarMonthData month(String? who) => computeCalendarMonth(
          inputs: inputs,
          year: today.year,
          month: today.month,
          today: today,
          who: v(who),
        );
        final mt = month(null), ms = month('Saba'), ma = month('Ancy');
        expect(ms.planCount, lessThanOrEqualTo(mt.planCount));
        expect(ma.planCount, lessThanOrEqualTo(mt.planCount));
        expect(ms.planCount + ma.planCount, greaterThanOrEqualTo(mt.planCount));
        for (var i = 0; i < mt.cells.length; i++) {
          expect(
            mt.cells[i].hasPlan,
            ms.cells[i].hasPlan || ma.cells[i].hasPlan,
            reason: 'day ${i + 1}: a plan in Together is someone\'s',
          );
        }
      });
    }

    test('Calendar: Saba\'s view is the same on both phones', () {
      final now = kTimePageNow;
      final today = DateTime.utc(now.year, now.month, now.day);
      double spent(bool onSaba) =>
          computeCalendarDay(
            inputs: _calendarInputs(onSaba: onSaba),
            day: today,
            now: now,
            who: _viewOf('Saba', onSaba: onSaba),
          ).spent ??
          0;
      expect(spent(true), spent(false));
    });

    // ---------------------------------------------------------- Routines
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('Routines: each job once, the shared ones in both, on $phone', () {
        final s = V3TimeFixture.today().toSources();
        final people = _timePeople(onSaba: onSaba);
        Map<String, V3TimeOwner> rows(String? who) => {
          for (final (_, list) in computeRoutinesPage(
            sources: s,
            people: people,
            today: DateTime.utc(2026, 10, 21),
            now: kTimePageNow,
            view: _viewOf(who, onSaba: onSaba),
          ).groups)
            for (final r in list) r.id: r.owner,
        };
        final t = rows(null), sa = rows('Saba'), an = rows('Ancy');
        expect(sa.keys.toSet().union(an.keys.toSet()), t.keys.toSet());
        expect(sa.keys.toSet().intersection(an.keys.toSet()), {
          for (final e in t.entries)
            if (e.value == V3TimeOwner.both) e.key,
        });
        expect(t.values, contains(V3TimeOwner.both));
      });
    }

    // ------------------------------------------------------------ Habits
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test(
        'Habits: Together is both people\'s habits, each once, on $phone',
        () {
          final people = _timePeople(onSaba: onSaba);
          final src = HabitsFixture.sources();
          Set<String> of(String id) => {
            for (final (_, rows) in computeHabitsPage(
              sources: src,
              people: people,
              member: id,
              today: HabitsFixture.today,
            ).groups)
              for (final r in rows) r.id,
          };
          final saba = of(V3TimeFixture.youId);
          final ancy = of(V3TimeFixture.ancyId);
          final t = computeHabitsTogether(
            sources: src,
            people: people,
            partnerId: people.partnerId!,
            viewerName: onSaba ? 'Saba' : 'Ancy',
            partnerName: onSaba ? 'Ancy' : 'Saba',
            today: HabitsFixture.today,
          );
          final together = {
            for (final (_, rows) in t.groups)
              for (final r in rows) r.id,
          };
          expect(saba.union(ancy), together);
          expect(t.habitCount, together.length);
          // A habit you do together has a mark for each person.
          for (final (_, rows) in t.groups) {
            for (final r in rows) {
              expect(r.viewerDone != null || r.partnerDone != null, isTrue);
              if (saba.contains(r.id) && ancy.contains(r.id)) {
                expect(r.viewerDone, isNotNull, reason: r.id);
                expect(r.partnerDone, isNotNull, reason: r.id);
              }
            }
          }
          expect(saba.intersection(ancy), isNotEmpty);
        },
      );
    }

    // ------------------------------------------------------------- To-do
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('To-do: every item in one view or both, on $phone', () {
        final items = V3MoreFixture.today().items;
        Set<String> shown(String who) {
          final view = _viewOf(who, onSaba: onSaba);
          return {
            for (final i in items)
              if (todoInView(
                i,
                personId: who == 'Saba' ? moreSaba : moreAncy,
                isViewer: view == V3View.viewer,
              ))
                i.id,
          };
        }

        final s = shown('Saba'), a = shown('Ancy');
        // Decision (V3.15f): a shared or nobody's to-do shows in both views,
        // so the counts add up as a union, not a sum.
        expect(s.union(a), {for (final i in items) i.id});
        expect(s.intersection(a), isNotEmpty);
      });
    }

    // -------------------------------------------------------------- Mood
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      _testWidgets('Mood: check-ins add up, on $phone', (tester) async {
        Future<int> checkIns(String? who) async {
          final db = await moreDb();
          addTearDown(db.close);
          final c = await pumpMorePage(
            tester,
            overrides: moreOverrides(
              db,
              onAncyPhone: !onSaba,
              view: moreViewOf(who, onAncyPhone: !onSaba),
            ),
            page: const V3MoodInsightsPage(hasBottomNav: false),
          );
          return c.read(v3MoodInsightsProvider).value!.checkIns;
        }

        final t = await checkIns(null);
        final s = await checkIns('Saba');
        final a = await checkIns('Ancy');
        expect(t, greaterThan(0));
        // Each phone counts the other person's shared days only, so the
        // totals differ by phone; on each, Saba + Ancy = Together.
        expect(s + a, t);
      });
    }

    // ---------------------------------------------------------- Accounts
    _testWidgets('Accounts: accounts, cards and keep for auto-debits add up', (
      tester,
    ) async {
      final fixture = V3AccountFixtures.today();
      late ProviderContainer c;
      await withClock(Clock.fixed(fixture.now), () async {
        await loadV3GoldenAssets(tester);
        await tester.pumpWidget(
          ProviderScope(
            overrides: fixture.providerOverrides(),
            child: MaterialApp(
              theme: CoveTheme.lightTheme,
              home: const V3ToastHost(
                autoDismiss: false,
                child: V3AccountsAndCardsPage(hasBottomNav: false),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        c = ProviderScope.containerOf(
          tester.element(find.byType(V3AccountsAndCardsPage)),
        );
      });
      final all = c.read(v3AccountsOverviewProvider);
      final s = accountsInView(all, viewer: true);
      final a = accountsInView(all, viewer: false);
      expect(s.allEntries.length + a.allEntries.length, all.allEntries.length);
      expect(
        s.activeBankEntries.length + a.activeBankEntries.length,
        all.activeBankEntries.length,
      );
      expect(
        s.activeCardEntries.length + a.activeCardEntries.length,
        all.activeCardEntries.length,
      );
      expect(
        s.totalCardsSoFarPaise + a.totalCardsSoFarPaise,
        all.totalCardsSoFarPaise,
      );
      int keep(V3AccountsOverview o) =>
          V3AccountPageHelpers.keepForAutoDebitsPaise(o.activeBankEntries);
      expect(keep(s) + keep(a), keep(all));
      expect(keep(all), greaterThan(0));
    });
  });

  // ===========================================================================
  // 2 and 4. Each page opens on Together with one pill and no older control
  // ===========================================================================
  group('every page: Together by default, one pill, no older who control', () {
    String pillLabel(WidgetTester tester) => tester
        .widget<Semantics>(
          find
              .descendant(
                of: find.byType(V3ViewPill),
                matching: find.byType(Semantics),
              )
              .first,
        )
        .properties
        .label!;

    void onePillOnly(WidgetTester tester, String expectLabel) {
      expect(find.byType(V3ViewPill), findsOneWidget);
      expect(pillLabel(tester), expectLabel);
      // No photos beside the pill in the header (Mood's two photos, the
      // Calendar's old labelled pill).
      final pill = tester.getRect(find.byType(V3ViewPill));
      final stray = [
        for (final e in find.byType(V3AvatarStack).evaluate())
          if (find
                  .ancestor(
                    of: find.byWidget(e.widget),
                    matching: find.byType(V3ViewPill),
                  )
                  .evaluate()
                  .isEmpty &&
              tester.getRect(find.byWidget(e.widget)).top < pill.bottom)
            e.widget,
      ];
      expect(stray, isEmpty, reason: 'a second photo control in the header');
      // No Routines chips, no old calendar labels.
      for (final old in ['Yours', "Ancy's", 'Both of you', 'SHOW']) {
        expect(find.text(old), findsNothing, reason: old);
      }
    }

    // Commitment pages: Money, Income, Bills, Loans, Savings.
    final money = viewFixture();
    final loans = loansViewFixture();
    final savings = V3SavingsFixtures.today();
    for (final (name, page, overrides) in <(String, Widget, List<Override>)>[
      (
        'Money',
        const V3MoneyPage(hasBottomNav: false),
        money.providerOverrides(),
      ),
      (
        'Income',
        const V3IncomePage(hasBottomNav: false),
        money.providerOverrides(),
      ),
      ('Bills', const V3BillsPage(), money.providerOverrides()),
      (
        'Loans',
        const V3LoansPage(hasBottomNav: false),
        loans.providerOverrides(),
      ),
      (
        'Savings',
        const V3SavingsPage(hasBottomNav: false),
        savings.providerOverrides(),
      ),
    ]) {
      testWidgets(name, (tester) async {
        await pumpV3Screen(
          tester,
          page,
          size: const Size(393, 1200),
          overrides: overrides, // no view override: the app's default
          now: money.now,
        );
        onePillOnly(tester, 'View, Together');
      });
    }

    // Time and Calendar.
    for (final (name, page) in <(String, Widget)>[
      ('Calendar Day', const V3CalendarDayPage(hasBottomNav: false)),
      ('Calendar Week', const V3CalendarWeekPage(hasBottomNav: false)),
      ('Calendar Month', const V3CalendarMonthPage(hasBottomNav: false)),
    ]) {
      testWidgets(name, (tester) async {
        SharedPreferences.setMockInitialValues(
          // The old per-phone choice is on disk and must not be read.
          calendarPrefs(savedWho: V3View.partner),
        );
        final overrides = calendarDayOverrides();
        // Drop the harness's view override: the app's default decides.
        expect(overrides.first.toString(), contains('V3ViewController'));
        tester.view
          ..physicalSize = const Size(411, 1600) * 2
          ..devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await withClock(Clock.fixed(V3TimeFixture.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: overrides.sublist(1),
              child: MaterialApp(home: page),
            ),
          );
          await tester.pumpAndSettle();
        });
        onePillOnly(tester, 'View, Together');
      });
    }

    testWidgets('Routines', (tester) async {
      tester.view
        ..physicalSize = const Size(411, 1600) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(kTimePageNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: routinesOverrides(),
            child: const MaterialApp(home: V3RoutinesPage(hasBottomNav: false)),
          ),
        );
        await tester.pumpAndSettle();
      });
      onePillOnly(tester, 'View, Together');
    });

    testWidgets('Habits opens on your own view', (tester) async {
      tester.view
        ..physicalSize = const Size(411, 1600) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(kTimePageNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: habitsOverrides(),
            child: const MaterialApp(home: V3HabitsPage(hasBottomNav: false)),
          ),
        );
        await tester.pumpAndSettle();
      });
      onePillOnly(tester, 'View, Saba');
      final c = ProviderScope.containerOf(
        tester.element(find.byType(V3HabitsPage)),
      );
      // The tab's view is untouched.
      expect(c.read(v3ViewProvider), V3View.together);
    });

    for (final (name, page) in <(String, Widget)>[
      ('To-do', const V3TodoPage(hasBottomNav: false)),
      ('Mood', const V3MoodPage(hasBottomNav: false)),
    ]) {
      _testWidgets(name, (tester) async {
        final db = await moreDb();
        addTearDown(db.close);
        // The harness adds a view override last; drop it.
        final overrides = moreOverrides(db, onAncyPhone: false)..removeLast();
        await pumpMorePage(tester, overrides: overrides, page: page);
        onePillOnly(tester, 'View, Together');
      });
    }

    _testWidgets('Accounts', (tester) async {
      final fixture = V3AccountFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await loadV3GoldenAssets(tester);
        await tester.binding.setSurfaceSize(const Size(393, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          ProviderScope(
            overrides: fixture.providerOverrides(),
            child: MaterialApp(
              theme: CoveTheme.lightTheme,
              home: const V3ToastHost(
                autoDismiss: false,
                child: V3AccountsAndCardsPage(hasBottomNav: false),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
      onePillOnly(tester, 'View, Together');
    });
  });

  // ===========================================================================
  // 3. A pick holds inside the tab and resets on a tab change
  // ===========================================================================
  group('a pick holds inside the tab, a new tab resets', () {
    test('every page provider of the Money tab reads the one view', () {
      final f = viewFixture();
      final c = _container(f.providerOverrides(), V3View.together);
      final m = f.activeMonth;
      final together = (
        c.read(v3CurrentBillsPageOverviewProvider).billsPerMonth,
        c.read(v3ViewLoansOverviewProvider).monthlyEmis,
        c.read(v3ViewIncomeFiguresForMonthProvider(m)).incomeThisMonth,
      );
      c.read(v3ViewProvider.notifier).pick(V3View.partner);
      // Money, Bills, Loans and Income all see Ancy's view.
      expect(c.read(v3ViewScopeProvider).view, V3View.partner);
      expect(
        c.read(v3CurrentBillsPageOverviewProvider).billsPerMonth,
        lessThan(together.$1),
      );
      expect(
        c.read(v3ViewLoansOverviewProvider).monthlyEmis,
        lessThan(together.$2),
      );
      expect(
        c.read(v3ViewIncomeFiguresForMonthProvider(m)).incomeThisMonth,
        lessThan(together.$3),
      );
      c.read(v3ViewProvider.notifier).tabChanged();
      expect(c.read(v3ViewProvider), V3View.together);
      expect(
        c.read(v3CurrentBillsPageOverviewProvider).billsPerMonth,
        together.$1,
      );
    });

    testWidgets('picked on Bills, still picked on Loans pushed from it', (
      tester,
    ) async {
      final f = loansViewFixture();
      await pumpV3Screen(
        tester,
        const V3BillsPage(),
        size: const Size(393, 1200),
        overrides: f.providerOverrides(),
        now: f.now,
      );
      await tester.tap(find.byKey(V3ViewKeys.pill));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ViewKeys.row(V3View.partner)));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(V3BillsPage))).push(
        MaterialPageRoute<void>(
          builder: (_) => const V3LoansPage(hasBottomNav: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(V3LoansPage.viewSubKey)).data,
        "Ancy's share",
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(V3LoansPage)),
      );
      c.read(v3ViewProvider.notifier).tabChanged();
      await tester.pumpAndSettle();
      expect(find.byKey(V3LoansPage.viewSubKey), findsNothing);
    });

    for (final before in [V3View.together, V3View.partner]) {
      testWidgets('Habits opens on yours and puts back ${before.name}', (
        tester,
      ) async {
        await withClock(Clock.fixed(kTimePageNow), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ...habitsOverrides(),
                v3ViewProvider.overrideWith(() => V3ViewController(before)),
              ],
              child: MaterialApp(
                home: Builder(
                  builder: (context) => Scaffold(
                    body: TextButton(
                      onPressed: () => Navigator.of(context).push<void>(
                        CupertinoPageRoute<void>(
                          builder: (_) =>
                              const V3HabitsPage(hasBottomNav: false),
                        ),
                      ),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          expect(find.byKey(V3HabitsPage.addKey), findsOneWidget);
          // Pick Ancy on Habits; the tab's view is not touched.
          await tester.tap(find.byKey(V3ViewKeys.pill));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3ViewKeys.row(V3View.partner)));
          await tester.pumpAndSettle();
          expect(find.byKey(V3HabitsPage.addKey), findsNothing);
          final c = ProviderScope.containerOf(
            tester.element(find.byKey(V3HabitsPage.pageKey)),
          );
          expect(c.read(v3ViewProvider), before);
          await tester.tap(find.byKey(V3HabitsPage.backKey));
          await tester.pumpAndSettle();
          expect(c.read(v3ViewProvider), before);
        });
      });
    }

    test('the shell resets the view on every tab change, and only there', () {
      final src = File('lib/features/app_shell.dart').readAsStringSync();
      // The one write of the place is inside the setter, which resets.
      expect(
        RegExp(r'_v3PlaceValue\s*=').allMatches(src).length,
        2,
        reason: 'the field and the setter',
      );
      final setter = RegExp(
        r'set _v3Place\(V3NavPlace place\) \{[\s\S]*?\n  \}',
      ).firstMatch(src)!.group(0)!;
      expect(setter, contains('if (place == _v3PlaceValue) return;'));
      expect(setter, contains('tabChanged()'));
      // Nothing else in lib resets or picks the view on its own.
      final callers = <String>[];
      for (final f
          in Directory('lib')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))) {
        final s = f.readAsStringSync();
        if (s.contains('.tabChanged()')) callers.add('tabChanged ${f.path}');
        if (RegExp(r'v3ViewProvider\.notifier\)\s*\.pick\(').hasMatch(s)) {
          callers.add('pick ${f.path}');
        }
      }
      expect(callers..sort(), [
        'pick lib/v3/view/v3_view_pill.dart',
        'tabChanged lib/features/app_shell.dart',
      ]);
    });
  });

  // ===========================================================================
  // 5. Guard: no per-page view state or per-phone saved view in lib/v3
  // ===========================================================================
  group('guard: one view, held in memory', () {
    final files = [
      for (final f
          in Directory('lib/v3')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart')))
        (f.path, f.readAsStringSync()),
    ];

    test('every enum of people (together / viewer / partner) is allowed', () {
      // An enum with a partner value plus a both-of-you or a you value.
      final enumRe = RegExp(r'enum (\w+)\s*\{([^}]*)\}');
      final found = <String>{};
      for (final (_, src) in files) {
        for (final m in enumRe.allMatches(src)) {
          final values = m
              .group(2)!
              .split(',')
              .map((v) => v.trim().split(RegExp(r'[\s(]')).first)
              .toSet();
          final hasPartner = values.contains('partner');
          final hasOther = values.intersection({
            'together',
            'both',
            'everyone',
            'viewer',
            'you',
            'yours',
          }).isNotEmpty;
          if (hasPartner && hasOther) found.add(m.group(1)!);
        }
      }
      expect(
        found,
        _allowedPeopleEnums.keys.toSet(),
        reason:
            'a new who enum: is it a second view? Allow it with a '
            'reason or use V3View',
      );
    });

    test('no notifier, state or saved value holds a view per page', () {
      final hits = <String>[];
      final stateRe = RegExp(
        r'(Notifier|StateProvider|ValueNotifier|StateNotifier)\w*<\s*'
        r'(V3View|V3CalendarWho|RoutineFilter|\w*Who\w*)\??\s*>',
      );
      final fieldRe = RegExp(
        r'(late\s+)?(V3View|V3CalendarWho|RoutineFilter)\??\s+_\w+\s*[=;]',
      );
      for (final (path, src) in files) {
        for (final m in stateRe.allMatches(src)) {
          hits.add('$path: ${m.group(0)}');
        }
        for (final m in fieldRe.allMatches(src)) {
          hits.add('$path: ${m.group(0)}');
        }
      }
      expect(
        hits..sort(),
        _allowedViewState.keys.toList()..sort(),
        reason: hits.join('\n'),
      );
    });

    test('no phone key saves a who or a view', () {
      final hits = <String>[];
      final keyRe = RegExp(r"'([a-z0-9_]*(?:who|_view)[a-z0-9_]*)'");
      for (final (path, src) in files) {
        for (final line in src.split('\n')) {
          if (!RegExp(
            r'prefs|Prefs|Prefix|prefKey|storageKey',
          ).hasMatch(line)) {
            continue;
          }
          for (final m in keyRe.allMatches(line)) {
            hits.add('$path: ${m.group(1)}');
          }
        }
      }
      expect(
        hits..sort(),
        _allowedPrefsKeys.keys.toList()..sort(),
        reason: hits.join('\n'),
      );
      // The legacy key is only named, never read or written.
      final cal = File(
        'lib/v3/time/calendar/calendar_providers.dart',
      ).readAsStringSync();
      expect(
        RegExp(r'kV3CalendarWhoLegacyPrefsPrefix').allMatches(cal).length,
        1,
        reason: 'declared once, not used in calendar_providers.dart',
      );
      for (final (path, src) in files) {
        if (path.endsWith('calendar_providers.dart')) continue;
        expect(
          src.contains('kV3CalendarWhoLegacyPrefsPrefix'),
          isFalse,
          reason: path,
        );
      }
    });

    test('the old who controls are gone from lib', () {
      final all = [
        for (final f
            in Directory('lib')
                .listSync(recursive: true)
                .whereType<File>()
                .where((f) => f.path.endsWith('.dart')))
          (f.path, f.readAsStringSync()),
      ];
      for (final gone in [
        'V3CalendarWhoNotifier',
        'class _WhoMenu',
        'showV3WhoMenu',
        'class _PersonPill',
        'V3RoutinesPage.initialFilter',
        'v3_routines_chip_',
        'V3BillWhoPaysSheet',
      ]) {
        final where = [
          for (final (p, s) in all)
            if (s.contains(gone)) p,
        ];
        expect(where, isEmpty, reason: gone);
      }
      // RoutineFilter survives only as maths no page passes.
      final routineUses = [
        for (final (p, s) in all)
          if (s.contains('RoutineFilter') && !p.endsWith('routines_data.dart'))
            p,
      ];
      expect(routineUses, isEmpty);
      final page = File(
        'lib/v3/time/routines/v3_routines_page.dart',
      ).readAsStringSync();
      expect(page.contains('filter:'), isFalse);
    });
  });
}

/// Enums with a partner value and a you or both value: what each one is.
/// None is a view; [V3View] is the only one.
const Map<String, String> _allowedPeopleEnums = {
  'V3View': 'the one view (lib/v3/view/v3_view.dart), held in memory',
  'V3TodoWho':
      "a to-do's owner in its form (you / partner / nobody), an item field",
  'V3TimeOwner':
      'whose a plan, routine or habit is, as the phone reads '
      'it (viewer / partner / both / other), an item field',
  'V3IncomeWhose':
      "an income's owner in the Income sheets (WHOSE), an "
      'item field',
  'V3SpendWhose':
      "a spend's owner on Add a spend step 2 and Edit spend "
      '(WHOSE), an item field',
  'V3AccountWhose':
      "an account's owner on the Add / Edit account sheet, "
      'an item field',
  'RoutineWho': "a routine's owner in the routine form, an item field",
  'RoutineFilter':
      'the old Routines chips maths; no page passes a filter '
      '(the pill replaced them in V3.15b); computeRoutinesPage keeps the '
      'parameter at its default and v3_routines_test still reads its counts',
  'AddPlanWho': "a plan's people in Add a plan, an item field",
  'V3WhoPick': 'the Who picker (V3.14i): a value for one item being edited',
  'V3SpendWhoFilter':
      'the WHO filter of the Filter spends sheet on Spends '
      '(486:14221), a list filter of Spends, which carries no view switch',
  'V3SpendsWhoPick':
      'the Who spent cards pick on Spends (V3.15i, change '
      '43), auto-dispose, never the view',
};

/// State that holds a who or a view, and why it is not a per-page view.
const Map<String, String> _allowedViewState = {
  'lib/v3/view/v3_view.dart: Notifier<V3View>': 'the one view, in memory',
  'lib/v3/time/habits/v3_habits_page.dart: late V3View _who =':
      "Habits' own pick (change 74): opens on yours and leaves the tab's "
      'view alone, so leaving Habits puts it back',
  'lib/v3/spends/spend_providers.dart: Notifier<V3SpendsWhoPick?>':
      'the Who spent pick on Spends (V3.15i), auto-dispose, never saved',
};

/// Phone keys whose name says who or view.
const Map<String, String> _allowedPrefsKeys = {
  'lib/v3/time/calendar/calendar_providers.dart: v3_calendar_who_':
      'kV3CalendarWhoLegacyPrefsPrefix: names the old per-phone choice, '
      'left on disk and never read or written (PROPOSED 3)',
};
