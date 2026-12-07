// V3.10b: the shared Back button on every page one level under Money, and the
// Left to pay card on Loans as one tap target.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends_page.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';
import 'arrow_audit.dart';
import 'one_arrow_audit.dart';

Future<void> _pump(
  WidgetTester tester, {
  required Widget home,
  Size size = const Size(393, 1400),
  double textScale = 1.0,
  bool savingsFixture = false,
}) async {
  final fixture = V3CommitmentFixtures.today();
  final savings = V3SavingsFixtures.today();
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final scaler = TextScaler.linear(textScale);
  final now = savingsFixture ? savings.now : fixture.now;
  await withClock(Clock.fixed(now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: savingsFixture
            ? savings.providerOverrides()
            : fixture.providerOverrides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, navChild) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: scaler,
              disableAnimations: true,
            ),
            child: navChild ?? const SizedBox.shrink(),
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

void _expectSharedBackButton(WidgetTester tester, Key key) {
  final finder = find.byKey(key);
  expect(finder, findsOneWidget);
  expect(tester.widget(finder), isA<V3BackButton>());
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(44));
  expect(size.height, greaterThanOrEqualTo(44));
  // Top left, beside the title (V3.13c).
  final topLeft = tester.getTopLeft(finder);
  expect(topLeft.dx, lessThan(V3Space.pageMargin + 1));
  final icon = tester.widget<V3Icon>(
    find.descendant(of: finder, matching: find.byType(V3Icon)),
  );
  expect(icon.icon, V3IconKey.chevronLeft);
  expect(icon.size, V3Size.fabIcon);
  expect(icon.color, V3Colors.ink);
  expect(
    tester.getSemantics(finder),
    matchesSemantics(label: 'Back', isButton: true, hasTapAction: true,
        hasEnabledState: true, isEnabled: true),
  );
}

void main() {
  // (Money card, page type, back key) for every page one level under Money.
  final fromMoney = <(Key, Type, Key)>[
    (V3MoneyPage.incomeBlockKey, V3IncomePage, V3IncomePage.backButtonKey),
    (V3MoneyPage.expensesBlockKey, V3SpendsPage, V3SpendsPage.backButtonKey),
    (V3MoneyPage.billsLeftCardKey, V3BillsPage, V3BillsPage.backButtonKey),
    (V3MoneyPage.loanFreeCardKey, V3LoansPage, V3LoansPage.backButtonKey),
    (V3MoneyPage.savedSoFarCardKey, V3SavingsPage, V3SavingsPage.backButtonKey),
  ];

  for (final (cardKey, pageType, backKey) in fromMoney) {
    testWidgets('$pageType: shared Back button returns to Money',
        (tester) async {
      await _pump(
        tester,
        home: const V3MoneyPage(),
        savingsFixture: pageType == V3SavingsPage,
      );
      await tester.ensureVisible(find.byKey(cardKey));
      await tester.tap(find.byKey(cardKey));
      await tester.pumpAndSettle();
      expect(find.byType(pageType), findsOneWidget);
      _expectSharedBackButton(tester, backKey);

      await tester.tap(find.byKey(backKey));
      await tester.pumpAndSettle();
      expect(find.byType(pageType), findsNothing);
      expect(find.byType(V3MoneyPage), findsOneWidget);
    });
  }

  // (Home widget, page type, back key): back returns to Home.
  final fromHome = <(Key, Type, Key)>[
    (V3SpentWidget.cardKey, V3SpendsPage, V3SpendsPage.backButtonKey),
    (V3LoanFreeWidget.cardKey, V3LoansPage, V3LoansPage.backButtonKey),
    (V3SavingsWidget.cardKey, V3SavingsPage, V3SavingsPage.backButtonKey),
  ];
  for (final (cardKey, pageType, backKey) in fromHome) {
    testWidgets('$pageType: shared Back button returns to Home',
        (tester) async {
      await _pump(
        tester,
        home: const V3Home(),
        size: const Size(393, 2400),
        savingsFixture: pageType == V3SavingsPage,
      );
      final card = find.byKey(cardKey);
      if (card.evaluate().isEmpty) {
        markTestSkipped('$cardKey not on the default Home layout');
        return;
      }
      await tester.ensureVisible(card);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.byType(pageType), findsOneWidget);
      await tester.tap(find.byKey(backKey));
      await tester.pumpAndSettle();
      expect(find.byType(pageType), findsNothing);
      expect(find.byType(V3Home), findsOneWidget);
    });
  }

  testWidgets('Accounts and cards uses the shared Back button',
      (tester) async {
    await _pump(tester, home: const SizedBox.shrink());
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(MaterialPageRoute<void>(
            builder: (_) => const V3AccountsAndCardsPage(),
          )),
    );
    await tester.pumpAndSettle();
    _expectSharedBackButton(tester, V3AccountsAndCardsPage.backButtonKey);
  });

  // Each changed header at 200% text on a 320-wide phone: no overflow, the
  // back button keeps its target, the title is not pushed off.
  final pages = <(String, Widget, Key)>[
    ('Spends', const V3SpendsPage(), V3SpendsPage.backButtonKey),
    ('Income', const V3IncomePage(), V3IncomePage.backButtonKey),
    ('Loans', const V3LoansPage(), V3LoansPage.backButtonKey),
    ('Savings', const V3SavingsPage(), V3SavingsPage.backButtonKey),
    ('Bills', const V3BillsPage(), V3BillsPage.backButtonKey),
  ];
  for (final (title, page, backKey) in pages) {
    testWidgets('$title header at 200% text and 320 wide', (tester) async {
      await _pump(
        tester,
        home: page,
        size: const Size(320, 1600),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      final back = find.byKey(backKey);
      expect(tester.getSize(back), const Size(48, 48));
      final titleFinder = find.text(title).first;
      final titleRect = tester.getRect(titleFinder);
      expect(titleRect.left, greaterThanOrEqualTo(0));
      expect(titleRect.right, lessThanOrEqualTo(320));
      // V3.13c: the arrow stays beside the title at large text.
      expectOneArrowBesideTitle(tester, title: title);
    });
  }

  group('Loans Left to pay card (finding 7)', () {
    testWidgets('the whole card opens All loans', (tester) async {
      await _pump(tester, home: const V3LoansPage(), size: const Size(393, 2200));
      final card = find.byKey(V3LoansPage.leftToPayCardKey);
      // Tap the bottom of the card, far from the small link.
      final rect = tester.getRect(card);
      await tester.tapAt(Offset(rect.left + 40, rect.bottom - 20));
      await tester.pumpAndSettle();
      expect(find.byType(V3AllLoansPage), findsOneWidget);
      await tester.tap(find.byKey(V3AllLoansPage.backButtonKey));
      await tester.pumpAndSettle();

      // The link is still visible and a tap on it still opens All loans.
      expect(find.text('All loans'), findsOneWidget);
      expectTrailingArrow(
        tester,
        find.byKey(V3LoansPage.allLoansButtonKey),
        icon: V3IconKey.chevronRight,
        color: V3Colors.graphite,
      );
      await tester.tap(find.byKey(V3LoansPage.allLoansButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AllLoansPage), findsOneWidget);
    });

    testWidgets('one focus stop with the full label', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, home: const V3LoansPage(), size: const Size(393, 2200));
      final card = find.byKey(V3LoansPage.leftToPayCardKey);
      final node = tester.getSemantics(card);
      expect(
        node.label,
        'Left to pay, ₹23,28,098. Opens all loans.',
      );
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      // No separate "All loans" stop inside the card.
      var innerTapTargets = 0;
      node.visitChildren((child) {
        innerTapTargets++;
        return true;
      });
      expect(innerTapTargets, 0);
      expect(find.bySemanticsLabel(RegExp(r'^All loans, ')), findsNothing);
      handle.dispose();
    });

    testWidgets('has a pressed state (ink splash)', (tester) async {
      await _pump(tester, home: const V3LoansPage(), size: const Size(393, 2200));
      final card = find.byKey(V3LoansPage.leftToPayCardKey);
      expect(
        find.descendant(of: card, matching: find.byType(InkWell)),
        findsOneWidget,
      );
    });
  });
}
