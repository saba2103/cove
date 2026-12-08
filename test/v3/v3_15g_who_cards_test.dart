// V3.15g: Who pays the EMIs (Loans) and Who put it in (Savings), change log
// 22 and 29. Together only; the two cards add up to the page's totals for
// joint, one-sided and legacy rows, from either phone.
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/savings/saving_view.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'v3_15d_view_money_test.dart' show pumpV3Screen;
import 'v3_15e_view_loans_savings_test.dart' show loansViewFixture;

const _ancy = V3CommitmentFixture.partnerUserId;

int _p(double v) => (v * 100).round();

V3CommitmentFixture _with(
  V3CommitmentFixture f, {
  List<LocalSubscription>? subscriptions,
  bool onAncyPhone = false,
  bool? hasPartner,
}) {
  final viewerName = f.viewerProfile.displayName;
  final partnerName = f.partnerProfile.displayName;
  return V3CommitmentFixture(
    scenario: f.scenario,
    now: f.now,
    activeMonth: f.activeMonth,
    home: f.home,
    authUser: onAncyPhone
        ? const CoveUser(id: _ancy, email: 'ancy@example.com')
        : f.authUser,
    viewerProfile: onAncyPhone
        ? UserProfileState(
            displayName: partnerName,
            email: 'ancy@example.com',
            hasCustomName: true,
            hasCustomAvatar: false,
          )
        : f.viewerProfile,
    partnerProfile: onAncyPhone
        ? PartnerProfileState(
            displayName: viewerName,
            userId: V3CommitmentFixture.viewerUserId,
          )
        : f.partnerProfile,
    hasPartner: hasPartner ?? f.hasPartner,
    viewerAvatar: onAncyPhone ? f.partnerAvatar! : f.viewerAvatar,
    partnerAvatar: onAncyPhone ? f.viewerAvatar : f.partnerAvatar,
    budgetRows: f.budgetRows,
    expenses: f.expenses,
    subscriptions: subscriptions ?? f.subscriptions,
    payments: f.payments,
    incomes: f.incomes,
    incomeAmounts: f.incomeAmounts,
    incomeReceipts: f.incomeReceipts,
  );
}

/// Today's loans with three rows saved the old way: no `who_pays` word, and
/// `paidBy` of `'me'`, `'partner'` and `'split'`.
V3CommitmentFixture _legacyLoans() {
  final f = V3CommitmentFixtures.today();
  final legacy = <String>['me', 'partner', 'split'];
  var i = 0;
  final subs = [
    for (final s in f.subscriptions)
      if (s.kind == CommitmentKind.loan.wireValue && i < legacy.length)
        s.copyWith(
          whoPays: const Value<String?>(null),
          paidBy: Value<String?>(legacy[i++]),
        )
      else
        s,
  ];
  return _with(f, subscriptions: subs);
}

V3SavingsFixture _savings(
  V3SavingsFixture s, {
  List<LocalSavingEntry>? entries,
  bool onAncyPhone = false,
}) {
  final a = s.accountBase;
  return V3SavingsFixture(
    scenario: s.scenario,
    accountBase: V3AccountFixture(
      scenario: a.scenario,
      base: _with(a.base, onAncyPhone: onAncyPhone),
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

/// Today's savings with put-ins saved the old way (an empty `putInBy`, and
/// `'me'`).
V3SavingsFixture _legacySavings() {
  final s = V3SavingsFixtures.today();
  var i = 0;
  return _savings(
    s,
    entries: [
      for (final e in s.entries)
        switch (i++ % 3) {
          0 => e.copyWith(putInBy: ''),
          1 => e.copyWith(putInBy: 'me'),
          _ => e,
        },
    ],
  );
}

ProviderContainer _container(List<Override> overrides) {
  final c = ProviderContainer(overrides: overrides);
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

  group('V3.15g the cards add up', () {
    final loanFixtures = <String, V3CommitmentFixture>{
      'one-sided': V3CommitmentFixtures.today(),
      'joint': loansViewFixture(),
      'legacy': _legacyLoans(),
    };
    for (final e in loanFixtures.entries) {
      for (final onAncy in [false, true]) {
        test('Loans, ${e.key}, on ${onAncy ? "Ancy's" : "Saba's"} phone', () {
          final c = _container(
            _with(e.value, onAncyPhone: onAncy).providerOverrides(),
          );
          final sides = c.read(v3LoansWhoPaysProvider)!;
          final t = c.read(v3LoansBaseOverviewProvider);
          expect(
            _p(sides.viewer.monthlyEmis) + _p(sides.partner.monthlyEmis),
            _p(t.monthlyEmis),
          );
          expect(
            _p(sides.viewer.leftToPay) + _p(sides.partner.leftToPay),
            _p(t.leftToPay),
          );
        });
      }
    }

    test('Loans: the frame numbers, the right way round on each phone', () {
      final f = V3CommitmentFixtures.today();
      final saba = _container(f.providerOverrides())
          .read(v3LoansWhoPaysProvider)!;
      final ancy = _container(_with(f, onAncyPhone: true).providerOverrides())
          .read(v3LoansWhoPaysProvider)!;
      expect(_p(saba.viewer.monthlyEmis), _p(114100));
      expect(_p(saba.partner.monthlyEmis), _p(25210));
      expect(_p(ancy.viewer.monthlyEmis), _p(25210));
      expect(_p(ancy.partner.monthlyEmis), _p(114100));
      expect(_p(ancy.viewer.leftToPay), _p(saba.partner.leftToPay));
    });

    final savingFixtures = <String, V3SavingsFixture>{
      'joint and one-sided': V3SavingsFixtures.today(),
      'missed': V3SavingsFixtures.missedPayment(),
      'legacy': _legacySavings(),
    };
    for (final e in savingFixtures.entries) {
      for (final onAncy in [false, true]) {
        test('Savings, ${e.key}, on ${onAncy ? "Ancy's" : "Saba's"} phone',
            () {
          final c = _container(
            _savings(e.value, onAncyPhone: onAncy).providerOverrides(),
          );
          final sides = c.read(v3SavingWhoPutInSidesProvider)!;
          final t = c.read(v3PortfolioSummaryProvider);
          expect(_p(sides.viewer) + _p(sides.partner), t.putInPaise);
        });
      }
    }

    test('Savings: the same split read from the other phone', () {
      final s = _container(V3SavingsFixtures.today().providerOverrides())
          .read(v3SavingWhoPutInSidesProvider)!;
      final a = _container(
        _savings(V3SavingsFixtures.today(), onAncyPhone: true)
            .providerOverrides(),
      ).read(v3SavingWhoPutInSidesProvider)!;
      expect(_p(s.viewer), _p(a.partner));
      expect(_p(s.partner), _p(a.viewer));
    });

    test('no partner, no cards', () {
      final f = V3CommitmentFixtures.today();
      final c = _container(_with(f, hasPartner: false).providerOverrides());
      expect(c.read(v3LoansWhoPaysProvider), isNull);
      expect(c.read(v3SavingWhoPutInSidesProvider), isNull);
    });
  });

  group('V3WhoCard', () {
    testWidgets('amount, share, left line, and one spoken label',
        (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: V3WhoCardsSection(
              label: 'Who pays the EMIs, a month',
              you: V3WhoCardSide(
                person: V3AvatarPerson(name: 'Saba'),
                name: 'You',
                amount: 114100,
                left: 1950000,
              ),
              partner: V3WhoCardSide(
                person: V3AvatarPerson(name: 'Ancy'),
                name: 'Ancy',
                amount: 25210,
                left: 381000,
              ),
            ),
          ),
        ),
      );
      expect(find.text('WHO PAYS THE EMIS, A MONTH'), findsOneWidget);
      expect(find.text('82%'), findsOneWidget);
      expect(find.text('18%'), findsOneWidget);
      expect(
        find.bySemanticsLabel('You, ₹1,14,100, 82 percent, ₹19.5L left'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Ancy, ₹25,210, 18 percent, ₹3.81L left'),
        findsOneWidget,
      );
      // The photo falls back to the person's initial, not "Y".
      expect(find.text('S'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('shares always sum to 100; no left line without one',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: V3WhoCardsSection(
              label: 'Who put it in',
              you: V3WhoCardSide(
                person: V3AvatarPerson(name: 'Saba'),
                name: 'You',
                amount: 100,
              ),
              partner: V3WhoCardSide(
                person: V3AvatarPerson(name: 'Ancy'),
                name: 'Ancy',
                amount: 200,
              ),
            ),
          ),
        ),
      );
      expect(find.text('33%'), findsOneWidget);
      expect(find.text('67%'), findsOneWidget);
      expect(find.textContaining('left', findRichText: true), findsNothing);
    });
  });

  group('V3.15g the pages', () {
    Future<void> pump(
      WidgetTester tester,
      Widget page,
      List<Override> overrides,
      DateTime now,
      V3View view, {
      Size size = const Size(393, 3000),
      double scale = 1.0,
    }) =>
        pumpV3Screen(
          tester,
          page,
          size: size,
          textScale: scale,
          now: now,
          overrides: [
            ...overrides,
            v3ViewProvider.overrideWith(() => V3ViewController(view)),
          ],
        );

    final loans = V3CommitmentFixtures.today();
    final savings = V3SavingsFixtures.today();

    testWidgets('Loans in Together: the cards, no Share of your pay',
        (tester) async {
      await pump(tester, const V3LoansPage(hasBottomNav: false),
          loans.providerOverrides(), loans.now, V3View.together);
      expect(find.byKey(V3LoansPage.whoPaysEmisSectionKey), findsOneWidget);
      expect(find.text('WHO PAYS THE EMIS, A MONTH'), findsOneWidget);
      expect(find.text('Share of your pay'), findsNothing);
      expect(find.textContaining('of pay against', findRichText: true),
          findsNothing);
      expect(
        find.bySemanticsLabel('You, ₹1,14,100, 82 percent, ₹19.5L left'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Ancy, ₹25,210, 18 percent, ₹3.81L left'),
        findsOneWidget,
      );
    });

    testWidgets('Loans on Ancy\'s phone: she is You, Saba by name',
        (tester) async {
      final f = _with(loans, onAncyPhone: true);
      await pump(tester, const V3LoansPage(hasBottomNav: false),
          f.providerOverrides(), f.now, V3View.together);
      expect(
        find.bySemanticsLabel('You, ₹25,210, 18 percent, ₹3.81L left'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Saba, ₹1,14,100, 82 percent, ₹19.5L left'),
        findsOneWidget,
      );
    });

    for (final view in [V3View.viewer, V3View.partner]) {
      testWidgets('Loans in a person\'s view: no cards ($view)',
          (tester) async {
        await pump(tester, const V3LoansPage(hasBottomNav: false),
            loans.providerOverrides(), loans.now, view);
        expect(find.byKey(V3LoansPage.whoPaysEmisSectionKey), findsNothing);
        expect(find.byType(V3WhoCard), findsNothing);
        expect(find.text('Share of your pay'), findsNothing);
      });

      testWidgets('Savings in a person\'s view: no cards ($view)',
          (tester) async {
        await pump(tester, const V3SavingsPage(hasBottomNav: false),
            savings.providerOverrides(), savings.now, view);
        expect(find.byKey(V3SavingsPage.whoPutItInKey), findsNothing);
        expect(find.byType(V3WhoCard), findsNothing);
      });
    }

    for (final tab in V3SavingsTab.values) {
      testWidgets('Savings in Together, $tab: under Worth now, adds up',
          (tester) async {
        await pump(tester, V3SavingsPage(hasBottomNav: false, initialTab: tab),
            savings.providerOverrides(), savings.now, V3View.together);
        expect(find.byKey(V3SavingsPage.whoPutItInKey), findsOneWidget);
        expect(find.text('WHO PUT IT IN'), findsOneWidget);
        final worthBottom =
            tester.getBottomLeft(find.byKey(V3SavingsPage.worthCardKey)).dy;
        final whoTop =
            tester.getTopLeft(find.byKey(V3SavingsPage.whoPutItInKey)).dy;
        expect(whoTop, greaterThan(worthBottom));
        final c = ProviderScope.containerOf(
          tester.element(find.byType(V3SavingsPage)),
        );
        final sides = c.read(v3SavingWhoPutInSidesProvider)!;
        expect(
          _p(sides.viewer) + _p(sides.partner),
          c.read(v3PortfolioSummaryProvider).putInPaise,
        );
      });
    }

    testWidgets('200 percent on 320 x 568: the cards stack', (tester) async {
      await pump(tester, const V3LoansPage(hasBottomNav: false),
          loans.providerOverrides(), loans.now, V3View.together,
          size: const Size(320, 568), scale: 2.0);
      await tester.scrollUntilVisible(
        find.byKey(V3WhoCardsSection.partnerCardKey),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final you = tester.getRect(find.byKey(V3WhoCardsSection.youCardKey));
      final them =
          tester.getRect(find.byKey(V3WhoCardsSection.partnerCardKey));
      expect(them.top, greaterThanOrEqualTo(you.bottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the Add a loan sheet still shows what a new EMI does to pay',
        (tester) async {
      await pump(
        tester,
        const Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: V3LoanSheet(
              initialDraft: V3AddLoanDraft(name: 'Home loan', rawAmount: '90000'),
            ),
          ),
        ),
        loans.providerOverrides(),
        loans.now,
        V3View.together,
        size: const Size(393, 2400),
      );
      await tester.scrollUntilVisible(
        find.byKey(V3LoanSheet.shareOfPaySectionKey),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('27% → 45%', findRichText: true), findsOneWidget);
      expect(find.byKey(V3LoanSheet.shareOfPaySectionKey), findsOneWidget);
    });
  });
}
