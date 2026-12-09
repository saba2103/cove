// V3.16j item 2: the view switch over the screens Phase 16 changed.
//
// Bills (the Skipped list), Loans (Skip, Get loan-free sooner, Close early),
// Income (Unplanned, Money on the way, plan over the pay, a skipped salary),
// Savings (All history, 16e), Accounts and cards (Stopped, 16g) and Money's
// loan-free card (16h), each in Together, Saba's view and Ancy's view, from
// both phones. Saba created the home; Ancy did not.
//
// The data has skipped months in it: this month a bill of Saba's, one of
// Ancy's and a joint one; last month a joint bill and one of Saba's; this
// month an EMI of Saba's, one of Ancy's and the joint Renovation loan's; a
// salary skipped (Ancy's, last month, and in a variant this month). Two
// one-time incomes are still on the way (expected), one each.
//
// 1. Saba + Ancy = Together for Bills left, the Skipped list, Loans left to
//    pay and its Skipped list, Income (this month, regular pay, expected)
//    and Close early; a joint row shows in both people's lists, once in
//    Together.
// 2. The loan-free date is each person's own: worked out here from that
//    person's EMIs (each skipped one moved out a month), Together from all.
// 3. Unplanned: every part of the plan adds up; the spend budget is shared,
//    so it is whole in each person's view (V3.15d, `V3_DECISIONS.md`), and
//    Unplanned adds up once the budget is counted once.
import 'dart:io';

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/accounts/account_providers.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/money_view_providers.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/savings/saving_view.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'v3_15d_view_money_test.dart' show scopeFor;

const _saba = V3CommitmentFixture.viewerUserId;
const _ancy = V3CommitmentFixture.partnerUserId;
const _phones = {"Saba's phone": true, "Ancy's phone": false};
const _oct = '2026-10';
const _sep = '2026-09';

int _p(double v) => (v * 100).round();

/// This month's skips (bill or EMI id → the due date skipped).
const Map<String, String> _octSkips = {
  'u20': '2026-10-20', // Laundry, Saba's
  'u18': '2026-10-16', // Spotify, Ancy's
  'u21': '2026-10-20', // Pet daycare, joint (missed, then skipped)
  'e1': '2026-10-25', // Wedding loan, Saba's
  'e5': '2026-10-02', // Renovation loan, joint here
  'e17': '2026-10-07', // Education loan, Ancy's
};

/// Last month's skips.
const Map<String, String> _sepSkips = {
  'u9': '2026-09-07', // Cook, joint
  'u15': '2026-09-13', // iCloud, Saba's
};

const _skippedLoans = {'e1', 'e5', 'e17'};

/// Today's household (Wed 21 Oct 2026) made for this sweep: a legacy custom
/// split on Rent, the Renovation loan joint, Netflix Ancy's and unpaid
/// (missed), Cult gym unpaid (Saba's, missed), Car insurance still to pay
/// (joint, 22 Oct), the skips above (a month skipped was not paid), the
/// freelance income on the way (Saba's, 28 Oct) and one of Ancy's (30 Oct).
/// [skips] false gives the same household with the skipped months left
/// unpaid instead (the baseline for the loan-free dates and the balances).
V3CommitmentFixture sweepFixture({
  bool skips = true,
  bool ancySalarySkippedInOctober = false,
}) {
  final f = V3CommitmentFixtures.today(includeYearlySetAsideBills: true);
  final all = {..._octSkips, ..._sepSkips};
  const unpaid = {'u13', 'u11'};
  final subs = [
    for (final s in f.subscriptions)
      switch (s.id) {
        'u1' => s.copyWith(
          splitJson: const Value<String?>('{"you":50000,"ancy":35000}'),
        ),
        // October's EMI was not paid (it is skipped, or missed in the
        // baseline), so the stored count is one less than the fixture's;
        // paid by hand, so the app does not mark the passed date itself.
        'e5' => s.copyWith(
          whoPays: const Value<String?>('both'),
          paidBy: const Value<String?>('split'),
          paidInstallments: Value(s.paidInstallments! - 1),
          markedHow: Value(CommitmentMarkedHow.manual.wireValue),
        ),
        'e17' => s.copyWith(
          paidInstallments: Value(s.paidInstallments! - 1),
          markedHow: Value(CommitmentMarkedHow.manual.wireValue),
        ),
        'u13' => s.copyWith(
          whoPays: const Value<String?>('ancy'),
          paidBy: const Value<String?>(_ancy),
          nextBillingDate: DateTime(2026, 10, 11),
        ),
        'u11' => s.copyWith(nextBillingDate: DateTime(2026, 10, 9)),
        // A skip moves the next due date on (skipCommitmentMonth).
        'e1' when skips => s.copyWith(
          nextBillingDate: DateTime(2026, 11, s.dueDay!),
        ),
        _ => s,
      },
  ];
  final payments = [
    for (final p in f.payments)
      if (all[p.subscriptionId] != p.dueOn &&
          !(unpaid.contains(p.subscriptionId) && p.dueOn.startsWith(_oct)))
        p,
    if (skips)
      for (final e in all.entries)
        LocalCommitmentPayment(
          id: 'p16j_skip_${e.key}_${e.value}',
          subscriptionId: e.key,
          dueOn: e.value,
          state: 'skipped',
          source: 'exact',
          markedBy: _saba,
          markedAt: DateTime.utc(2026, 10, 21, 4),
        ),
  ];
  final i3 = f.incomes.firstWhere((i) => i.id == 'i3');
  final i3Amount = f.incomeAmounts.firstWhere((a) => a.incomeId == 'i3');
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
    payments: payments,
    incomes: [
      for (final i in f.incomes)
        i.id == 'i3' ? i.copyWith(receivedOn: const Value('2026-10-28')) : i,
      i3.copyWith(
        id: 'p16j_i4',
        name: 'Illustration',
        source: 'Kite Press',
        whoUserId: _ancy,
        createdBy: _ancy,
        receivedOn: const Value('2026-10-30'),
      ),
    ],
    incomeAmounts: [
      ...f.incomeAmounts,
      LocalIncomeAmount(
        incomeId: 'p16j_i4',
        effectiveFrom: i3Amount.effectiveFrom,
        amount: 12000,
        updatedAt: i3Amount.updatedAt,
        updatedBy: _ancy,
      ),
    ],
    incomeReceipts: [
      ...f.incomeReceipts,
      if (skips)
        for (final month in [_sep, if (ancySalarySkippedInOctober) _oct])
          LocalIncomeReceipt(
            incomeId: 'i2',
            month: month,
            state: IncomeReceiptState.skipped.wireValue,
            landedOn: null,
            amount: null,
            markedBy: _ancy,
            updatedAt: DateTime.utc(2026, 10, 21, 4),
          ),
    ],
  );
}

/// The same rows on Ancy's phone: the signed-in user, the profiles and the
/// photos swap (as the Phase 15 mine / hers sweep does).
V3CommitmentFixture onPhone(V3CommitmentFixture f, {required bool onSaba}) {
  if (onSaba) return f;
  return V3CommitmentFixture(
    scenario: f.scenario,
    now: f.now,
    activeMonth: f.activeMonth,
    home: f.home,
    authUser: const CoveUser(id: _ancy, email: 'ancy@example.com'),
    viewerProfile: UserProfileState(
      displayName: f.partnerProfile.displayName,
      email: 'ancy@example.com',
      hasCustomName: true,
      hasCustomAvatar: false,
    ),
    partnerProfile: PartnerProfileState(
      displayName: f.viewerProfile.displayName,
      userId: _saba,
    ),
    hasPartner: f.hasPartner,
    viewerAvatar: f.partnerAvatar!,
    partnerAvatar: f.viewerAvatar,
    budgetRows: f.budgetRows,
    expenses: f.expenses,
    subscriptions: f.subscriptions,
    payments: f.payments,
    incomes: f.incomes,
    incomeAmounts: f.incomeAmounts,
    incomeReceipts: f.incomeReceipts,
  );
}

/// The view that shows [person] on the phone in hand (null: Together).
V3View _viewOf(String? person, {required bool onSaba}) {
  if (person == null) return V3View.together;
  return (person == 'Saba') == onSaba ? V3View.viewer : V3View.partner;
}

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

/// Together, Saba's view and Ancy's view on one phone, as containers.
({ProviderContainer t, ProviderContainer s, ProviderContainer a}) _views(
  List<Override> overrides, {
  required bool onSaba,
}) => (
  t: _container(overrides, V3View.together),
  s: _container(overrides, _viewOf('Saba', onSaba: onSaba)),
  a: _container(overrides, _viewOf('Ancy', onSaba: onSaba)),
);

String _nextMonth(String month) {
  final y = int.parse(month.substring(0, 4));
  final m = int.parse(month.substring(5, 7));
  final d = DateTime(y, m + 1);
  return '${d.year}-${d.month.toString().padLeft(2, '0')}';
}

String _latest(Iterable<String> months) =>
    months.reduce((x, y) => x.compareTo(y) >= 0 ? x : y);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage = const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
  });

  // ---------------------------------------------------------------- Bills
  group('Bills with the Skipped list', () {
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      for (final month in [_oct, _sep]) {
        test('$month: left, paid, total and Skipped add up, on $phone', () {
          final f = sweepFixture();
          BillsOverviewSummary o(String? who) {
            final s = scopeFor(onSabaPhone: onSaba, person: who);
            return computeBillsOverview(
              subscriptions: f.subscriptions,
              payments: f.payments,
              month: month,
              now: f.now,
              homeCreatorId: _saba,
              share: s.isTogether ? null : s.commitment,
            );
          }

          final t = o(null), s = o('Saba'), a = o('Ancy');
          for (final (name, pick)
              in <(String, double Function(BillsOverviewSummary))>[
                ('left', (x) => x.leftThisMonth),
                ('paid', (x) => x.paidSoFarThisMonth),
                ('total', (x) => x.totalThisMonth),
                ('skipped', (x) => x.skippedTotal),
              ]) {
            expect(_p(pick(s)) + _p(pick(a)), _p(pick(t)), reason: name);
          }
          Set<String> skipped(BillsOverviewSummary x) => {
            for (final i in x.skippedItems) i.subscription.id,
          };
          Set<String> joint(BillsOverviewSummary x) => {
            for (final i in x.skippedItems)
              if (i.viewPartLabel != null) i.subscription.id,
          };
          final want = month == _oct ? {'u20', 'u18', 'u21'} : {'u9', 'u15'};
          expect(skipped(t), want);
          expect(skipped(s).union(skipped(a)), skipped(t));
          expect(skipped(s).intersection(skipped(a)), joint(s));
          expect(joint(s), month == _oct ? {'u21'} : {'u9'});
          if (month == _oct) {
            expect(skipped(s), {'u20', 'u21'});
            expect(skipped(a), {'u18', 'u21'});
            // Something is still left in each view (the missed ones).
            expect(s.leftThisMonth, greaterThan(0));
            expect(a.leftThisMonth, greaterThan(0));
            // Saba's and Ancy's skipped parts are their own figures.
            expect(_p(t.skippedTotal), _p(1500 + 179 + 8000));
            expect(_p(s.skippedTotal), _p(1500 + 4000));
            expect(_p(a.skippedTotal), _p(179 + 4000));
          }
          // A skipped month is out of Left: Left with it unskipped is more.
          final base = sweepFixture(skips: false);
          final unskipped = computeBillsOverview(
            subscriptions: base.subscriptions,
            payments: base.payments,
            month: month,
            now: base.now,
            homeCreatorId: _saba,
          );
          expect(
            _p(unskipped.totalThisMonth),
            _p(t.totalThisMonth + t.skippedTotal),
            reason: 'skipped is out of the month\'s total',
          );
        });
      }
    }

    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('the page provider (Left, Skipped in October), on $phone', () {
        final f = onPhone(sweepFixture(), onSaba: onSaba);
        final v = _views(f.providerOverrides(), onSaba: onSaba);
        BillsOverviewSummary o(ProviderContainer c) =>
            c.read(v3CurrentBillsPageOverviewProvider);
        for (final (name, pick)
            in <(String, double Function(BillsOverviewSummary))>[
              ('a month', (x) => x.billsPerMonth),
              ('left', (x) => x.leftThisMonth),
              ('skipped', (x) => x.skippedTotal),
            ]) {
          expect(
            _p(pick(o(v.s))) + _p(pick(o(v.a))),
            _p(pick(o(v.t))),
            reason: name,
          );
        }
        expect(o(v.t).skippedItems.length, 3);
        // Money's Bills left reads the same view.
        MoneyBillsSnapshot m(ProviderContainer c) =>
            c.read(v3ViewBillsForMonthProvider(_oct));
        expect(_p(m(v.s).left) + _p(m(v.a).left), _p(m(v.t).left));
        expect(_p(m(v.t).left), _p(o(v.t).leftThisMonth));
      });
    }
  });

  // ---------------------------------------------------------------- Loans
  group('Loans with Skip, Get loan-free sooner and Close early', () {
    /// Each loan's own last month with nothing skipped, from the baseline.
    Map<String, ({String month, CommitmentWhoPays who})> baseline() {
      final b = sweepFixture(skips: false);
      final o = computeLoansOverview(
        subscriptions: b.subscriptions,
        payments: b.payments,
        now: b.now,
        homeCreatorId: _saba,
      );
      return {
        for (final l in o.runningLoans)
          l.subscription.id: (month: l.loanFreeMonth, who: l.whoPays),
      };
    }

    /// Loan-free as worked out here: the latest of [person]'s EMIs (a joint
    /// loan is both people's), each skipped one a month later.
    String expectedLoanFree(String? person) {
      final loans = baseline().entries.where(
        (e) =>
            person == null ||
            e.value.who == CommitmentWhoPays.both ||
            (person == 'Saba') == (e.value.who == CommitmentWhoPays.you),
      );
      return _latest([
        for (final e in loans)
          _skippedLoans.contains(e.key)
              ? _nextMonth(e.value.month)
              : e.value.month,
      ]);
    }

    test('the dates worked out by hand', () {
      final b = baseline();
      expect(b['e1']!.month, '2029-08', reason: 'Wedding loan, Saba\'s');
      expect(b['e5']!.month, '2028-09', reason: 'Renovation, joint');
      expect(b['e5']!.who, CommitmentWhoPays.both);
      expect(b['e17']!.who, CommitmentWhoPays.ancy);
      expect(expectedLoanFree(null), '2029-09');
      expect(expectedLoanFree('Saba'), '2029-09');
      // Ancy's last EMI is the joint Renovation loan's, a month later.
      expect(expectedLoanFree('Ancy'), '2028-10');
    });

    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('left to pay, EMIs, Skipped and loan-free, on $phone', () {
        final f = sweepFixture();
        LoansOverviewSummary o(String? who) {
          final s = scopeFor(onSabaPhone: onSaba, person: who);
          return computeLoansOverview(
            subscriptions: f.subscriptions,
            payments: f.payments,
            now: f.now,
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
              ('skipped', (x) => x.skippedTotal),
              ('curve today', (x) => x.payoffCurve.todayBalance),
            ]) {
          expect(_p(pick(s)) + _p(pick(a)), _p(pick(t)), reason: name);
        }
        Set<String> skipped(LoansOverviewSummary x) => {
          for (final i in x.skippedItems) i.loan.subscription.id,
        };
        expect(skipped(t), _skippedLoans);
        expect(skipped(s), {'e1', 'e5'});
        expect(skipped(a), {'e5', 'e17'});
        // A skip leaves the balance alone: left to pay is the baseline's.
        final b = sweepFixture(skips: false);
        final unskipped = computeLoansOverview(
          subscriptions: b.subscriptions,
          payments: b.payments,
          now: b.now,
          homeCreatorId: _saba,
        );
        expect(_p(t.leftToPay), _p(unskipped.leftToPay));
        // Loan-free: each person's own.
        expect(t.loanFreeMonth, expectedLoanFree(null));
        expect(s.loanFreeMonth, expectedLoanFree('Saba'));
        expect(a.loanFreeMonth, expectedLoanFree('Ancy'));
        expect(a.loanFreeMonth, isNot(t.loanFreeMonth));
        // Each skipped loan sits a month later than with no skip.
        final base = baseline();
        for (final l in t.runningLoans) {
          final id = l.subscription.id;
          expect(
            l.loanFreeMonth,
            _skippedLoans.contains(id)
                ? _nextMonth(base[id]!.month)
                : base[id]!.month,
            reason: id,
          );
        }
      });
    }

    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('the page, Money, Get loan-free sooner and Close early read the '
          'view, on $phone', () {
        final f = onPhone(
          V3CommitmentFixtures.withAllLoanInterestRates(sweepFixture()),
          onSaba: onSaba,
        );
        final v = _views(f.providerOverrides(), onSaba: onSaba);
        final want = {
          v.t: expectedLoanFree(null),
          v.s: expectedLoanFree('Saba'),
          v.a: expectedLoanFree('Ancy'),
        };
        LoansOverviewSummary o(ProviderContainer c) =>
            c.read(v3ViewLoansOverviewProvider);
        expect(
          _p(o(v.s).leftToPay) + _p(o(v.a).leftToPay),
          _p(o(v.t).leftToPay),
        );
        expect(
          _p(o(v.s).skippedTotal) + _p(o(v.a).skippedTotal),
          _p(o(v.t).skippedTotal),
        );
        for (final MapEntry(key: c, value: month) in want.entries) {
          // The Loans page's "Loan-free in" and chart.
          expect(o(c).loanFreeMonth, month);
          expect(o(c).payoffCurve.loanFreeMonth, month);
          // Money's loan-free card.
          final money = c.read(v3ViewLoansForMonthProvider(_oct));
          expect(money.loanFreeDate, commitmentMonthToDateTime(month));
          // Get loan-free sooner: paying each loan alone ends on the
          // person's own date; the plan is that person's EMIs.
          final plan = c.read(v3ViewLoanPlanComparisonProvider);
          expect(plan.baseline.loanFreeMonth, month);
          expect(_p(plan.currentMonthlyEmis), _p(o(c).monthlyEmis));
        }
        final plans = [
          for (final c in [v.t, v.s, v.a])
            c.read(v3ViewLoanPlanComparisonProvider),
        ];
        expect(
          _p(plans[1].currentMonthlyEmis) + _p(plans[2].currentMonthlyEmis),
          _p(plans[0].currentMonthlyEmis),
        );
        // Close early, the same three picked in each view (one Saba's, the
        // joint one, one Ancy's): what each frees and costs adds up.
        const picked = {'e7', 'e5', 'e18'};
        final close = [
          for (final c in [v.t, v.s, v.a])
            c.read(v3CloseEarlyForIdsProvider(picked)),
        ];
        expect(close[0].pickedLoans.length, 3);
        expect(close[1].pickedLoans.length, 2);
        expect(close[2].pickedLoans.length, 2);
        for (final (name, pick)
            in <(String, double Function(CloseEarlySummary))>[
              ('more in hand', (x) => x.moreInHandPerMonth),
              ('to close now', (x) => x.toCloseNow),
              ('over the next year', (x) => x.overNextYear),
              ('interest you skip', (x) => x.interestSkipped),
              ('left after', (x) => x.remainingLeftToPay),
            ]) {
          expect(
            _p(pick(close[1])) + _p(pick(close[2])),
            _p(pick(close[0])),
            reason: name,
          );
        }
        expect(close[0].interestSkipped, greaterThan(0));
      });
    }
  });

  // --------------------------------------------------------------- Income
  group('Income: Unplanned, Money on the way, a skipped salary', () {
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('this month, on the way and last month (skipped) add up, '
          'on $phone', () {
        final f = onPhone(sweepFixture(), onSaba: onSaba);
        final v = _views(f.providerOverrides(), onSaba: onSaba);
        for (final month in [_oct, _sep]) {
          final fig = [
            for (final c in [v.t, v.s, v.a])
              c.read(v3ViewIncomeFiguresForMonthProvider(month)),
          ];
          for (final (name, pick) in <(String, double Function(dynamic))>[
            ('income this month', (x) => x.incomeThisMonth as double),
            ('regular pay', (x) => x.regularPay as double),
            ('expected', (x) => x.expectedThisMonth as double),
          ]) {
            expect(
              _p(pick(fig[1])) + _p(pick(fig[2])),
              _p(pick(fig[0])),
              reason: '$month $name',
            );
          }
          Set<String> ids(List<dynamic> items) => {
            for (final i in items) i.income.id as String,
          };
          for (final (name, list)
              in <(String, List<dynamic> Function(dynamic))>[
                ('landed', (x) => x.landedItems as List<dynamic>),
                ('on the way', (x) => x.expectedItems as List<dynamic>),
                ('skipped', (x) => x.skippedItems as List<dynamic>),
              ]) {
            final s = ids(list(fig[1])), a = ids(list(fig[2]));
            expect(s.intersection(a), isEmpty, reason: '$month $name');
            expect(s.union(a), ids(list(fig[0])), reason: '$month $name');
          }
          if (month == _oct) {
            expect(_p(fig[0].expectedThisMonth), _p(40000 + 12000));
            expect(_p(fig[1].expectedThisMonth), _p(40000));
            expect(_p(fig[2].expectedThisMonth), _p(12000));
          } else {
            expect(ids(fig[0].skippedItems), {'i2'});
            expect(ids(fig[2].skippedItems), {'i2'});
            expect(fig[2].regularPay, 0);
          }
        }
      });
    }

    for (final ancySkipped in [false, true]) {
      for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
        test('Unplanned and Where the pay goes'
            '${ancySkipped ? ', Ancy\'s October salary skipped' : ''}, '
            'on $phone', () {
          final f = onPhone(
            sweepFixture(ancySalarySkippedInOctober: ancySkipped),
            onSaba: onSaba,
          );
          final v = _views(f.providerOverrides(), onSaba: onSaba);
          final plan = [
            for (final c in [v.t, v.s, v.a])
              c.read(v3ViewPayPlanForMonthProvider(_oct)),
          ];
          for (final (name, pick) in <(String, double Function(PayPlan))>[
            ('regular pay', (x) => x.regularPay),
            ('bills', (x) => x.bills),
            ('loans', (x) => x.loans),
            ('savings', (x) => x.savings),
            ('extra', (x) => x.extraAllocatedPerMonth),
          ]) {
            expect(
              _p(pick(plan[1])) + _p(pick(plan[2])),
              _p(pick(plan[0])),
              reason: name,
            );
          }
          // Decision (V3.15d, V3_DECISIONS.md): the spend budget is shared,
          // so it is whole in each person's view.
          final budget = plan[0].spendBudget;
          expect(budget, greaterThan(0));
          expect(plan[1].spendBudget, budget);
          expect(plan[2].spendBudget, budget);
          // Pay less the plan (Unplanned, or minus Over by) adds up once
          // the shared budget is taken once: it sits in both people's plans.
          double left(PayPlan x) => x.noJobYet - x.overshoot;
          expect(
            _p(left(plan[1])) + _p(left(plan[2])) + _p(budget),
            _p(left(plan[0])),
          );
          if (!ancySkipped) {
            // Every view has Unplanned pay.
            for (final x in plan) {
              expect(x.hasUnplannedPay, isTrue);
            }
            expect(
              _p(plan[1].noJobYet) + _p(plan[2].noJobYet) + _p(budget),
              _p(plan[0].noJobYet),
            );
          } else {
            // Ancy has no pay this month: her plan is over (Over by).
            expect(plan[2].regularPay, 0);
            expect(plan[2].isOverPay, isTrue);
            expect(plan[2].noJobYet, 0);
            expect(plan[1].hasUnplannedPay, isTrue);
          }
        });
      }
    }
  });

  // -------------------------------------------------------------- Savings
  group('Savings (16e): All history', () {
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('each put-in in its person\'s history, a joint one in both, '
          'on $phone', () {
        final sav = V3SavingsFixtures.today();
        final f = onSaba ? sav : savingsOnAncyPhone(sav);
        final v = _views(f.providerOverrides(), onSaba: onSaba);
        Map<String, double> items(ProviderContainer c) => {
          for (final g in c.read(v3ViewSavingHistoryGroupsProvider))
            for (final i in g.items) i.entry.id: i.entry.amount,
        };
        final t = items(v.t), s = items(v.s), a = items(v.a);
        expect(t, isNotEmpty);
        expect({...s.keys, ...a.keys}, t.keys.toSet());
        final who = {for (final e in sav.entries) e.id: e.putInBy};
        for (final id in t.keys) {
          final w = SavingPutInBy.fromWire(who[id] ?? '');
          expect(s.containsKey(id), w != SavingPutInBy.ancy, reason: id);
          expect(a.containsKey(id), w != SavingPutInBy.you, reason: id);
        }
        // The portfolio's put in still adds up.
        V3PortfolioSummary p(ProviderContainer c) =>
            c.read(v3ViewPortfolioSummaryProvider);
        expect(p(v.s).putInPaise + p(v.a).putInPaise, p(v.t).putInPaise);
      });
    }
  });

  // --------------------------------------------------------- The table
  // V316J_SWEEP=<path> writes the figures per view (Saba's phone and Ancy's
  // phone give the same people's figures; the tests above check both).
  test('the table of figures per view', () {
    final path = Platform.environment['V316J_SWEEP'];
    if (path == null) return;
    String r(double v) => '₹${formatCoveAmount(v)}';
    final rows = <List<String>>[];
    void row(String page, String figure, List<String> tsa, {String? note}) {
      rows.add([page, figure, ...tsa, note ?? 'S + A = T']);
    }

    for (final onSaba in [true, false]) {
      final f = onPhone(
        V3CommitmentFixtures.withAllLoanInterestRates(sweepFixture()),
        onSaba: onSaba,
      );
      final v = _views(f.providerOverrides(), onSaba: onSaba);
      final cs = [v.t, v.s, v.a];
      final phone = onSaba ? "Saba's phone" : "Ancy's phone";
      List<String> each(String Function(ProviderContainer) pick) => [
        for (final c in cs) pick(c),
      ];
      final bills = [
        for (final c in cs) c.read(v3CurrentBillsPageOverviewProvider),
      ];
      List<String> sep(double Function(BillsOverviewSummary) pick) => [
        for (final who in [null, 'Saba', 'Ancy'])
          r(
            pick(
              computeBillsOverview(
                subscriptions: f.subscriptions,
                payments: f.payments,
                month: _sep,
                now: f.now,
                homeCreatorId: _saba,
                share: who == null
                    ? null
                    : scopeFor(onSabaPhone: onSaba, person: who).commitment,
              ),
            ),
          ),
      ];
      row('Bills ($phone)', 'A month', [
        for (final b in bills) r(b.billsPerMonth),
      ]);
      row('', 'Left in October', [for (final b in bills) r(b.leftThisMonth)]);
      row(
        '',
        'Skipped in October',
        [
          for (final b in bills)
            '${r(b.skippedTotal)} (${b.skippedItems.map((i) => i.subscription.name).join(', ')})',
        ],
        note: 'S + A = T; Pet daycare (joint) in both at half',
      );
      row('', 'Skipped in September', sep((x) => x.skippedTotal));
      row(
        '',
        "Money's Bills left",
        each((c) => r(c.read(v3ViewBillsForMonthProvider(_oct)).left)),
      );
      final loans = [for (final c in cs) c.read(v3ViewLoansOverviewProvider)];
      row('Loans ($phone)', 'Left to pay', [
        for (final l in loans) r(l.leftToPay),
      ]);
      row('', 'EMIs a month', [for (final l in loans) r(l.monthlyEmis)]);
      row(
        '',
        'Skipped in October',
        [
          for (final l in loans)
            '${r(l.skippedTotal)} (${l.skippedItems.map((i) => i.loan.subscription.name).join(', ')})',
        ],
        note: 'S + A = T; Renovation (joint) in both at half',
      );
      row(
        '',
        'Loan-free (Loans, chart)',
        [for (final l in loans) l.loanFreeShortLabel ?? "-"],
        note: "each person's own; Together the latest of all",
      );
      row(
        '',
        "Money's Loan-free in",
        each((c) {
          final d = c.read(v3ViewLoansForMonthProvider(_oct)).loanFreeDate!;
          return '${d.year}-${d.month.toString().padLeft(2, '0')}';
        }),
        note: 'the same date as Loans',
      );
      row(
        '',
        'Get loan-free sooner: each loan alone / rolled',
        each((c) {
          final p = c.read(v3ViewLoanPlanComparisonProvider);
          return '${p.baseline.loanFreeShortLabel} / '
              '${p.rolledNoExtra.loanFreeShortLabel}';
        }),
        note:
            "alone = the person's loan-free date; the plan uses only "
            "that person's EMIs",
      );
      const picked = {'e7', 'e5', 'e18'};
      row(
        '',
        'Close early (iPhone, Renovation, Laptop): to close now / '
            'more in hand / interest you skip',
        each((c) {
          final x = c.read(v3CloseEarlyForIdsProvider(picked));
          return '${r(x.toCloseNow)} / ${r(x.moreInHandPerMonth)} / '
              '${r(x.interestSkipped)}';
        }),
      );
      List<String> fig(String month, double Function(dynamic) pick) => each(
        (c) => r(pick(c.read(v3ViewIncomeFiguresForMonthProvider(month)))),
      );
      row('Income ($phone)', 'This month', fig(_oct, (x) => x.incomeThisMonth));
      row('', 'Regular pay', fig(_oct, (x) => x.regularPay));
      row(
        '',
        'Money on the way (expected)',
        fig(_oct, (x) => x.expectedThisMonth),
      );
      row(
        '',
        'September regular pay (Ancy\'s salary skipped)',
        fig(_sep, (x) => x.regularPay),
      );
      final plan = [
        for (final c in cs) c.read(v3ViewPayPlanForMonthProvider(_oct)),
      ];
      row('', 'Where the pay goes: bills + loans', [
        for (final x in plan) r(x.bills + x.loans),
      ]);
      row('', 'Spend budget', [
        for (final x in plan) r(x.spendBudget),
      ], note: 'shared: whole in each view (V3.15d)');
      row('', 'Unplanned', [
        for (final x in plan) r(x.noJobYet),
      ], note: 'S + A + budget = T (the budget sits in both)');
    }
    final sav = V3SavingsFixtures.today();
    final sv = _views(sav.providerOverrides(), onSaba: true);
    row('Savings', 'All history: put-ins', [
      for (final c in [sv.t, sv.s, sv.a])
        '${c.read(v3ViewSavingHistoryGroupsProvider).fold<int>(0, (n, g) => n + g.items.length)}',
    ], note: "S ∪ A = T (a joint put-in in both)");
    row('', 'Put in', [
      for (final c in [sv.t, sv.s, sv.a])
        r(c.read(v3ViewPortfolioSummaryProvider).putInPaise / 100),
    ]);
    final ac = ProviderContainer(
      overrides: stoppedAccountsFixture(onSaba: true).providerOverrides(),
    );
    addTearDown(ac.dispose);
    final all = ac.read(v3AccountsOverviewProvider);
    String stopped(V3AccountsOverview o) =>
        '${o.stoppedEntries.length} (${o.stoppedEntries.map((e) => e.displayLabel).join(', ')})';
    row('Accounts', 'Stopped', [
      stopped(all),
      stopped(accountsInView(all, viewer: true)),
      stopped(accountsInView(all, viewer: false)),
    ], note: "each in its owner's view only");
    final b = StringBuffer()
      ..writeln('| Page | Figure | Together | Saba | Ancy | Rule |')
      ..writeln('|---|---|---|---|---|---|');
    for (final x in rows) {
      b.writeln('| ${x.join(' | ')} |');
    }
    File(path).writeAsStringSync(b.toString());
  });

  // ------------------------------------------------------------- Accounts
  group('Accounts and cards (16g): Stopped', () {
    for (final MapEntry(key: phone, value: onSaba) in _phones.entries) {
      test('each stopped account in its owner\'s view, on $phone', () {
        final f = stoppedAccountsFixture(onSaba: onSaba);
        final c = ProviderContainer(overrides: f.providerOverrides());
        addTearDown(c.dispose);
        final all = c.read(v3AccountsOverviewProvider);
        final mine = accountsInView(all, viewer: true);
        final hers = accountsInView(all, viewer: false);
        final saba = onSaba ? mine : hers;
        final ancy = onSaba ? hers : mine;
        Set<String> ids(List<V3AccountListEntry> e) => {
          for (final x in e) x.id,
        };
        expect(ids(all.stoppedEntries), {
          V3AccountFixture.bank2290Id,
          V3AccountFixture.cardSbiId,
          ancyStoppedBank,
          sabaStoppedBank,
        });
        expect(
          ids(saba.stoppedEntries).union(ids(ancy.stoppedEntries)),
          ids(all.stoppedEntries),
        );
        expect(
          ids(saba.stoppedEntries).intersection(ids(ancy.stoppedEntries)),
          isEmpty,
        );
        // Each in its owner's view, read from the saved owner.
        Set<String> owned(String id) => {
          for (final e in all.stoppedEntries)
            if (e.account.ownerUserId == id) e.id,
        };
        expect(ids(saba.stoppedEntries), owned(_saba));
        expect(ids(ancy.stoppedEntries), owned(_ancy));
        expect(owned(_saba), contains(sabaStoppedBank));
        expect(owned(_ancy), contains(ancyStoppedBank));
        expect(
          saba.allEntries.length + ancy.allEntries.length,
          all.allEntries.length,
        );
        expect(
          saba.totalCardsSoFarPaise + ancy.totalCardsSoFarPaise,
          all.totalCardsSoFarPaise,
        );
      });
    }
  });
}

/// The stopped-accounts household with a bank of each person's stopped too.
const ancyStoppedBank = 'p16j_ancy_stopped_bank';
const sabaStoppedBank = 'p16j_saba_stopped_bank';

/// Shared with the mine / hers test.
V3AccountFixture stoppedAccountsFixture({required bool onSaba}) {
  final s = V3AccountFixtures.stoppedAccounts();
  final template = s.accounts.firstWhere(
    (a) => a.id == V3AccountFixture.bank2290Id,
  );
  return V3AccountFixture(
    scenario: s.scenario,
    base: onPhone(s.base, onSaba: onSaba),
    accounts: [
      ...s.accounts,
      template.copyWith(
        id: ancyStoppedBank,
        nickname: 'Ancy bank',
        last4: '5521',
        ownerUserId: _ancy,
        createdBy: _ancy,
      ),
      template.copyWith(
        id: sabaStoppedBank,
        nickname: 'Saba bank',
        last4: '6610',
        ownerUserId: _saba,
        createdBy: _saba,
      ),
    ],
    statementChecks: s.statementChecks,
    expenses: s.expenses,
    subscriptions: s.subscriptions,
    payments: s.payments,
    incomes: s.incomes,
    incomeAmounts: s.incomeAmounts,
    incomeReceipts: s.incomeReceipts,
  );
}

/// [s] on Ancy's phone (shared with the mine / hers test).
V3SavingsFixture savingsOnAncyPhone(
  V3SavingsFixture s, {
  List<LocalSavingEntry>? entries,
}) {
  final a = s.accountBase;
  return V3SavingsFixture(
    scenario: s.scenario,
    accountBase: V3AccountFixture(
      scenario: a.scenario,
      base: onPhone(a.base, onSaba: false),
      accounts: a.accounts,
      statementChecks: a.statementChecks,
      expenses: a.expenses,
      subscriptions: a.subscriptions,
      payments: a.payments,
      incomes: a.incomes,
      incomeAmounts: a.incomeAmounts,
      incomeReceipts: a.incomeReceipts,
    ),
    kindRows: s.kindRows,
    goals: s.goals,
    plans: s.plans,
    entries: entries ?? s.entries,
    values: s.values,
    subscriptions: s.subscriptions,
    payments: s.payments,
    localGoalPhotoPaths: s.localGoalPhotoPaths,
  );
}
