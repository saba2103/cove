import 'dart:ui' show Tristate;

import 'package:clock/clock.dart';
import 'package:cove/v3/charts/v3_split_bars.dart';
import 'package:cove/v3/charts/v3_tick_bar.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show DebugSemanticsDumpOrder, RenderParagraph, SemanticsNode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

Future<void> _pumpAllLoansPage(
  WidgetTester tester, {
  required V3CommitmentFixture fixture,
  List<Override> extraOverrides = const <Override>[],
  LoanSortMode? loanSort,
  Set<CommitmentWhoPays>? loanFoldedGroups,
  Size size = const Size(393, 1200),
  double textScale = 1.0,
  bool boldText = false,
  Widget? home,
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
          ...fixture.providerOverrides(
            loanSort: loanSort,
            loanFoldedGroups: loanFoldedGroups,
          ),
          ...extraOverrides,
        ],
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: scaler,
            boldText: boldText,
            disableAnimations: true,
          ),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            builder: (context, navChild) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: size,
                textScaler: scaler,
                boldText: boldText,
                disableAnimations: true,
              ),
              child: navChild ?? const SizedBox.shrink(),
            ),
            home: home ?? const V3AllLoansPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

void _assertZeroClippedParagraphs(WidgetTester tester, {required String tag}) {
  final clipped = <String>[];
  for (final ro in tester.allRenderObjects) {
    if (ro is RenderParagraph && ro.didExceedMaxLines) {
      clipped.add(ro.text.toPlainText());
    }
  }
  expect(
    clipped,
    isEmpty,
    reason: 'Expected zero clipped/ellipsed paragraphs in $tag, got: $clipped',
  );
}

List<String> _collectTraversalSemanticLabels(SemanticsNode root) {
  final labels = <String>[];
  void walk(SemanticsNode node) {
    if (node.isInvisible || node.flagsCollection.isHidden) return;
    final trimmed = node.label.trim();
    if (trimmed.isNotEmpty) {
      labels.add(trimmed);
    }
    for (final child in node.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      walk(child);
    }
  }

  walk(root);
  return labels;
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
  });

  group('V3AllLoansPage — Header, hero, stacked split bars & Close early card',
      () {
    testWidgets(
        'renders 19-loan household header, full monthly hero, subline, 3 V3SplitBars tiers, and Close early card (486:16944)',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpAllLoansPage(
        tester,
        fixture: fixture,
        size: const Size(393, 2800),
      );

      expect(find.byKey(V3AllLoansPage.backButtonKey), findsOneWidget);
      expect(find.text('All loans'), findsOneWidget);
      expect(find.text('EVERY MONTH'), findsOneWidget);
      expect(find.text('19 RUNNING'), findsOneWidget);

      final hero =
          tester.widget<CoveAmount>(find.byKey(V3AllLoansPage.heroAmountKey));
      expect(hero.amount, 139310.0);
      expect(hero.compact, isFalse);

      expect(
        find.text(
          '27% of your pay. Free of them all in Aug 2029. ₹23.3L left to pay.',
        ),
        findsOneWidget,
      );

      final splitBars =
          tester.widget<V3SplitBars>(find.byKey(V3AllLoansPage.splitBarsKey));
      expect(splitBars.compactAmounts, isTrue);
      expect(splitBars.items.length, 3);
      expect(splitBars.items[0].label, 'Merchant EMIs · 4');
      expect(splitBars.items[0].amount, 11524.0);
      expect(
        formatCoveCurrency(splitBars.items[0].amount, '₹', compact: true),
        '₹11.5K',
      );
      expect(splitBars.items[1].label, 'Card EMIs · 8');
      expect(splitBars.items[1].amount, 29694.0);
      expect(
        formatCoveCurrency(splitBars.items[1].amount, '₹', compact: true),
        '₹29.7K',
      );
      expect(splitBars.items[2].label, 'Bank loans · 7');
      expect(splitBars.items[2].amount, 98092.0);
      expect(
        formatCoveCurrency(splitBars.items[2].amount, '₹', compact: true),
        '₹98.1K',
      );

      expect(find.byKey(V3AllLoansPage.closeEarlyCardKey), findsOneWidget);
      expect(find.text('Want more in hand each month?'), findsOneWidget);
      expect(
        find.text('Pick the loans you could pay off. See what it frees up.'),
        findsOneWidget,
      );
      expect(find.byKey(V3AllLoansPage.closeEarlyButtonKey), findsOneWidget);
    });

    testWidgets(
        'omits share-of-pay prefix cleanly when regularPay is zero without dividing by zero',
        (tester) async {
      final base = V3CommitmentFixtures.today();
      final zeroPayFixture = V3CommitmentFixture(
        scenario: base.scenario,
        now: base.now,
        activeMonth: base.activeMonth,
        home: base.home,
        authUser: base.authUser,
        viewerProfile: base.viewerProfile,
        partnerProfile: base.partnerProfile,
        hasPartner: base.hasPartner,
        viewerAvatar: base.viewerAvatar,
        partnerAvatar: base.partnerAvatar,
        budgetRows: base.budgetRows,
        expenses: base.expenses,
        subscriptions: base.subscriptions,
        payments: base.payments,
        incomes: const [],
        incomeAmounts: const [],
      );

      await _pumpAllLoansPage(
        tester,
        fixture: zeroPayFixture,
        size: const Size(393, 1200),
      );

      expect(
        find.text('Free of them all in Aug 2029. ₹23.3L left to pay.'),
        findsOneWidget,
      );
      expect(find.textContaining('of your pay'), findsNothing);
    });
  });

  group('V3AllLoansPage — Grouping, sorting & SharedPreferences persistence',
      () {
    testWidgets(
        'By who groups You · 16 and Ancy · 3 in Figma order; Ends first and Biggest render flat sorted lists and persist preference',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpAllLoansPage(
        tester,
        fixture: fixture,
        size: const Size(393, 2800),
      );

      // 1. Default sort is `By who`:
      expect(
        find.byKey(V3AllLoansPage.groupHeaderKey(CommitmentWhoPays.you)),
        findsOneWidget,
      );
      expect(
        find.byKey(V3AllLoansPage.groupHeaderKey(CommitmentWhoPays.ancy)),
        findsOneWidget,
      );
      expect(find.text('You · 16'), findsOneWidget);
      expect(find.text('₹1,14,100 a month'), findsOneWidget);
      expect(find.text('Ancy · 3'), findsOneWidget);
      expect(find.text('₹25,210 a month'), findsOneWidget);

      // Row details on `Wedding loan` (`e1`):
      expect(find.text('Wedding loan'), findsOneWidget);
      expect(find.text('Cred · Bank loan'), findsOneWidget);
      expect(find.text('34 left'), findsOneWidget);
      final weddingTickBar = tester.widget<V3TickBar>(
        find.byKey(V3AllLoansPage.loanTickBarKey('e1')),
      );
      expect(weddingTickBar.count, 71);
      expect(weddingTickBar.color, V3Colors.good);
      expect(weddingTickBar.unfilledColor, V3Colors.ghost);
      expect(weddingTickBar.filledShare, closeTo(14.0 / 48.0, 1e-6));

      // Verify Camera EMI (`e12`, ₹3,000, 11 left) sits above Watch EMI (`e13`, ₹3,000, 15 left) matching 486:16944:
      final cameraY = tester
          .getTopLeft(find.byKey(V3AllLoansPage.loanRowKey('e12')))
          .dy;
      final watchY = tester
          .getTopLeft(find.byKey(V3AllLoansPage.loanRowKey('e13')))
          .dy;
      expect(cameraY, lessThan(watchY));

      // 2. Tap `Ends first`: flat list (`You · 16` / `Ancy · 3` headers absent),
      // `AC instalment` (`e10`, 3 left) first, `Merchant loan` (`e15`, 4 left) second,
      // `Wedding loan` (`e1`, 34 left) last.
      await tester.tap(
        find.byKey(V3AllLoansPage.sortChipKey(LoanSortMode.endsFirst)),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(V3AllLoansPage.groupHeaderKey(CommitmentWhoPays.you)),
        findsNothing,
      );
      expect(
        find.byKey(V3AllLoansPage.groupHeaderKey(CommitmentWhoPays.ancy)),
        findsNothing,
      );

      final acY = tester
          .getTopLeft(find.byKey(V3AllLoansPage.loanRowKey('e10')))
          .dy;
      final merchantY = tester
          .getTopLeft(find.byKey(V3AllLoansPage.loanRowKey('e15')))
          .dy;
      final weddingEndsY = tester
          .getTopLeft(find.byKey(V3AllLoansPage.loanRowKey('e1')))
          .dy;
      expect(acY, lessThan(merchantY));
      expect(merchantY, lessThan(weddingEndsY));

      final prefsAfterEnds = await SharedPreferences.getInstance();
      expect(
        prefsAfterEnds.getString(
          '${V3SelectedLoanSortNotifier.prefKeyPrefix}${fixture.home.id}',
        ),
        LoanSortMode.endsFirst.name,
      );

      // 3. Tap `Biggest`: flat list ordered by monthlyEmi descending across both
      // partners (`Wedding loan` ₹25,201 -> `Education loan` ₹16,511 -> `Moneyview` ₹13,141 ... -> `Earbuds EMI` ₹1,247).
      await tester.tap(
        find.byKey(V3AllLoansPage.sortChipKey(LoanSortMode.biggest)),
      );
      await tester.pumpAndSettle();

      final weddingBigY = tester
          .getTopLeft(find.byKey(V3AllLoansPage.loanRowKey('e1')))
          .dy;
      final eduBigY = tester
          .getTopLeft(find.byKey(V3AllLoansPage.loanRowKey('e17')))
          .dy;
      final moneyviewBigY = tester
          .getTopLeft(find.byKey(V3AllLoansPage.loanRowKey('e2')))
          .dy;
      final earbudsBigY = tester
          .getTopLeft(find.byKey(V3AllLoansPage.loanRowKey('e16')))
          .dy;
      expect(weddingBigY, lessThan(eduBigY));
      expect(eduBigY, lessThan(moneyviewBigY));
      expect(moneyviewBigY, lessThan(earbudsBigY));

      final prefsAfterBiggest = await SharedPreferences.getInstance();
      expect(
        prefsAfterBiggest.getString(
          '${V3SelectedLoanSortNotifier.prefKeyPrefix}${fixture.home.id}',
        ),
        LoanSortMode.biggest.name,
      );

      // 4. Resetting in-memory cache and pumping a fresh ProviderScope hydrates `Biggest` from SharedPreferences:
      V3SelectedLoanSortNotifier.resetTestState();
      await _pumpAllLoansPage(
        tester,
        fixture: fixture,
        size: const Size(393, 2800),
      );
      expect(
        tester
            .getSemantics(
              find.byKey(V3AllLoansPage.sortChipKey(LoanSortMode.biggest)),
            )
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );
    });
  });

  group('V3AllLoansPage — Per-session group folding (486:18610)', () {
    testWidgets(
        'folds and unfolds You and Ancy groups, persists across navigation within session, and never writes fold state to SharedPreferences',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpAllLoansPage(
        tester,
        fixture: fixture,
        size: const Size(393, 2800),
        home: const V3LoansPage(),
      );

      // Navigate Loans -> All loans:
      await tester.tap(find.byKey(V3LoansPage.allLoansButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AllLoansPage), findsOneWidget);
      expect(find.byKey(V3AllLoansPage.loanRowKey('e1')), findsOneWidget);
      expect(find.byKey(V3AllLoansPage.loanRowKey('e17')), findsOneWidget);

      // Fold `You · 16` (`486:18610`):
      await tester.tap(
        find.byKey(V3AllLoansPage.groupHeaderKey(CommitmentWhoPays.you)),
      );
      await tester.pumpAndSettle();

      // You's 16 rows are hidden; Ancy's 3 rows remain visible:
      expect(find.byKey(V3AllLoansPage.loanRowKey('e1')), findsNothing);
      expect(find.byKey(V3AllLoansPage.loanRowKey('e16')), findsNothing);
      expect(find.byKey(V3AllLoansPage.loanRowKey('e17')), findsOneWidget);
      expect(find.byKey(V3AllLoansPage.loanRowKey('e18')), findsOneWidget);
      expect(find.byKey(V3AllLoansPage.loanRowKey('e19')), findsOneWidget);

      // Pop back to Loans overview and re-enter All loans in the same session:
      await tester.tap(find.byKey(V3AllLoansPage.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AllLoansPage), findsNothing);

      await tester.tap(find.byKey(V3LoansPage.allLoansButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AllLoansPage.loanRowKey('e1')), findsNothing);
      expect(find.byKey(V3AllLoansPage.loanRowKey('e17')), findsOneWidget);

      // Unfold `You · 16`:
      await tester.tap(
        find.byKey(V3AllLoansPage.groupHeaderKey(CommitmentWhoPays.you)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3AllLoansPage.loanRowKey('e1')), findsOneWidget);

      // Fold state is NOT persisted to SharedPreferences:
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().where((k) => k.contains('fold')), isEmpty);
    });
  });

  group('V3AllLoansPage — Sums equal Loans overview & fixtures (V3.4f #6)', () {
    testWidgets(
        'counts and monthly/left sums agree identically with Loans overview across 19-loan, Ancy-only, one-loan, and 40-loan fixtures',
        (tester) async {
      final fixtures = <(String, V3CommitmentFixture)>[
        ('19-loan household', V3CommitmentFixtures.today()),
        ('Ancy only', V3CommitmentFixtures.ancysLoansOnly()),
        ('one loan', V3CommitmentFixtures.oneLoan()),
        ('loan on last EMI', V3CommitmentFixtures.loanOnLastEmi()),
        ('40 loans', V3CommitmentFixtures.fortyLoans()),
      ];

      for (final (name, fixture) in fixtures) {
        final overview = fixture.loansOverview();

        // Pure mathematical agreement:
        final byWhoCountSum = overview.byWhoGroups.fold<int>(
          0,
          (sum, g) => sum + g.count,
        );
        final byWhoMonthlySum = overview.byWhoGroups.fold<double>(
          0.0,
          (sum, g) => sum + g.monthlyTotal,
        );
        final typeCountSum = overview.typeBreakdown.inFrameOrder.fold<int>(
          0,
          (sum, t) => sum + t.count,
        );
        final typeMonthlySum = overview.typeBreakdown.inFrameOrder.fold<double>(
          0.0,
          (sum, t) => sum + t.monthlyTotal,
        );

        expect(byWhoCountSum, overview.activeLoanCount, reason: name);
        expect(typeCountSum, overview.activeLoanCount, reason: name);
        expect(
          byWhoMonthlySum,
          closeTo(overview.monthlyEmis, 0.005),
          reason: name,
        );
        expect(
          typeMonthlySum,
          closeTo(overview.monthlyEmis, 0.005),
          reason: name,
        );

        // UI agreement between V3LoansPage and V3AllLoansPage:
        await _pumpAllLoansPage(
          tester,
          fixture: fixture,
          size: const Size(393, 1400),
          home: const V3LoansPage(),
        );

        expect(
          find.descendant(
            of: find.byKey(V3LoansPage.statLoansCountKey),
            matching: find.text('${overview.activeLoanCount}'),
          ),
          findsOneWidget,
          reason: '$name Loans overview count',
        );

        await tester.tap(find.byKey(V3LoansPage.allLoansButtonKey));
        await tester.pumpAndSettle();

        expect(
          find.text('${overview.activeLoanCount} RUNNING'),
          findsOneWidget,
          reason: '$name All loans running count',
        );
        final allLoansHero = tester.widget<CoveAmount>(
          find.byKey(V3AllLoansPage.heroAmountKey),
        );
        expect(
          allLoansHero.amount,
          closeTo(overview.monthlyEmis, 0.005),
          reason: '$name All loans hero matches Loans overview monthlyEmis',
        );
      }

      // Specific check on `Ancy only`: `You` group is omitted, only `Ancy · 3` renders:
      await _pumpAllLoansPage(
        tester,
        fixture: V3CommitmentFixtures.ancysLoansOnly(),
        size: const Size(393, 1400),
      );
      expect(
        find.byKey(V3AllLoansPage.groupHeaderKey(CommitmentWhoPays.you)),
        findsNothing,
      );
      expect(find.text('Ancy · 3'), findsOneWidget);
      expect(find.text('3 RUNNING'), findsOneWidget);

      // Specific check on `one loan`: `1 RUNNING`, `You · 1`, 1 V3SplitBarItem:
      await _pumpAllLoansPage(
        tester,
        fixture: V3CommitmentFixtures.oneLoan(),
        size: const Size(393, 1200),
      );
      expect(find.text('1 RUNNING'), findsOneWidget);
      expect(find.text('You · 1'), findsOneWidget);
      final singleSplit = tester.widget<V3SplitBars>(
        find.byKey(V3AllLoansPage.splitBarsKey),
      );
      expect(singleSplit.items.length, 1);
      expect(singleSplit.items.single.label, 'Bank loans · 1');
    });

    testWidgets(
        'none (noLoans / dayOne) is not reachable from Loans overview, and renders all 5 canonical states without error',
        (tester) async {
      // 1. With `noLoans` and `dayOne`, V3LoansPage shows Day one and has no "All loans >" button:
      for (final emptyFixture in <V3CommitmentFixture>[
        V3CommitmentFixtures.noLoans(),
        V3CommitmentFixtures.dayOne(),
      ]) {
        await _pumpAllLoansPage(
          tester,
          fixture: emptyFixture,
          size: const Size(393, 1000),
          home: const V3LoansPage(),
        );
        expect(find.byKey(V3LoansPage.dayOneBodyKey), findsOneWidget);
        expect(find.byKey(V3LoansPage.allLoansButtonKey), findsNothing);
      }

      // 2. All 5 canonical states render cleanly if V3AllLoansPage is mounted directly:
      for (final stateFixture in V3CommitmentFixtures.allFiveStates()) {
        await _pumpAllLoansPage(
          tester,
          fixture: stateFixture,
          size: const Size(393, 1200),
        );
        expect(find.text('All loans'), findsOneWidget);
      }
    });
  });

  group('V3AllLoansPage — Row tap, Close early & persistent bottom V3Nav (#4)',
      () {
    testWidgets(
        'Money -> Loans -> All loans -> Loan row keeps V3Nav visible throughout, supports back/swipe-back, and invokes callbacks',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpAllLoansPage(
        tester,
        fixture: fixture,
        size: const Size(393, 1400),
        home: const V3MoneyPage(),
      );

      expect(find.byType(V3Nav), findsOneWidget);

      // 1. Money -> Loans overview:
      await tester.tap(find.byKey(V3MoneyPage.loanFreeCardKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3LoansPage), findsOneWidget);
      expect(find.byType(V3Nav), findsOneWidget);

      // 2. Loans overview -> All loans:
      await tester.tap(find.byKey(V3LoansPage.allLoansButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AllLoansPage), findsOneWidget);
      expect(find.byType(V3Nav), findsOneWidget);

      // 3. Tap `Wedding loan` row -> opens loan page route while V3Nav stays visible:
      await tester.tap(find.byKey(V3AllLoansPage.loanRowKey('e1')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AllLoansPage.loanPageDebugStubKey), findsOneWidget);
      expect(find.byType(V3Nav), findsOneWidget);

      // Back pops to All loans:
      await tester.tap(find.byKey(V3AllLoansPage.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AllLoansPage.loanPageDebugStubKey), findsNothing);
      expect(find.byType(V3AllLoansPage), findsOneWidget);

      // Close early opens debug stub sheet in debug mode:
      await tester.tap(find.byKey(V3AllLoansPage.closeEarlyButtonKey));
      await tester.pumpAndSettle();
      expect(
        find.byKey(V3AllLoansPage.closeEarlyDebugStubSheetKey),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Tapping active `Money` tab on V3Nav pops back to V3MoneyPage:
      await tester.tap(find.text('Money'));
      await tester.pumpAndSettle();
      expect(find.byType(V3AllLoansPage), findsNothing);
      expect(find.byType(V3MoneyPage), findsOneWidget);

      // Release mode (`isDebugBuildOverride: false`): stubs do not open, explicit callbacks work:
      var closeEarlyTapped = 0;
      final tappedLoanIds = <String>[];
      await _pumpAllLoansPage(
        tester,
        fixture: fixture,
        size: const Size(393, 1400),
        home: V3AllLoansPage(
          isDebugBuildOverride: false,
          onOpenCloseEarly: () => closeEarlyTapped += 1,
          onOpenLoan: (loan) => tappedLoanIds.add(loan.subscription.id),
        ),
      );
      await tester.tap(find.byKey(V3AllLoansPage.closeEarlyButtonKey));
      await tester.pump();
      await tester.tap(find.byKey(V3AllLoansPage.loanRowKey('e1')));
      await tester.pump();
      expect(closeEarlyTapped, 1);
      expect(tappedLoanIds, <String>['e1']);
    });
  });

  group(
      'V3AllLoansPage — 200% text scaling, Bold Text, tap targets & screen-reader order',
      () {
    testWidgets(
        'renders all 3 sorts and folded state at 200% text scale + Bold Text across 320 / 411 / 840dp with zero overflow or clipped text',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      final configs = <(String, LoanSortMode, Set<CommitmentWhoPays>?)>[
        ('byWho', LoanSortMode.byWho, null),
        ('youFolded', LoanSortMode.byWho, <CommitmentWhoPays>{CommitmentWhoPays.you}),
        ('endsFirst', LoanSortMode.endsFirst, null),
        ('biggest', LoanSortMode.biggest, null),
      ];
      const widths = <Size>[
        CoveWidth.cover,
        CoveWidth.phone,
        CoveWidth.wide,
      ];

      for (final (label, sortMode, folded) in configs) {
        for (final size in widths) {
          await _pumpAllLoansPage(
            tester,
            fixture: fixture,
            loanSort: sortMode,
            loanFoldedGroups: folded,
            size: size,
            textScale: 2.0,
            boldText: true,
          );
          expect(tester.takeException(), isNull, reason: '$label @ $size');
          _assertZeroClippedParagraphs(tester, tag: '$label @ $size 2.0x');
        }
      }
    });

    testWidgets(
        'every interactive control meets >= 44x44dp and screen-reader traversal follows top-to-bottom OrdinalSortKey order',
        (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        final fixture = V3CommitmentFixtures.today();
        await _pumpAllLoansPage(
          tester,
          fixture: fixture,
          size: const Size(393, 2800),
        );

        final interactiveKeys = <Key>[
          V3AllLoansPage.backButtonKey,
          V3AllLoansPage.closeEarlyButtonKey,
          V3AllLoansPage.sortChipKey(LoanSortMode.byWho),
          V3AllLoansPage.sortChipKey(LoanSortMode.endsFirst),
          V3AllLoansPage.sortChipKey(LoanSortMode.biggest),
          V3AllLoansPage.groupHeaderKey(CommitmentWhoPays.you),
          V3AllLoansPage.groupHeaderKey(CommitmentWhoPays.ancy),
          V3AllLoansPage.loanRowKey('e1'),
          V3AllLoansPage.loanRowKey('e17'),
        ];

        for (final key in interactiveKeys) {
          final finder = find.byKey(key);
          expect(finder, findsOneWidget, reason: '$key present');
          final box = tester.getSize(finder);
          expect(box.width, greaterThanOrEqualTo(44.0), reason: '$key width');
          expect(box.height, greaterThanOrEqualTo(44.0), reason: '$key height');
          expect(
            tester.getSemantics(finder).flagsCollection.isButton,
            isTrue,
            reason: '$key semantics button',
          );
        }

        var rootNode = tester.getSemantics(find.byKey(V3AllLoansPage.pageKey));
        while (rootNode.parent != null) {
          rootNode = rootNode.parent!;
        }
        final labels = _collectTraversalSemanticLabels(rootNode);

        int indexContaining(String needle) =>
            labels.indexWhere((l) => l.contains(needle));

        final backIdx = indexContaining('Back');
        final titleIdx = indexContaining('All loans');
        final heroIdx = indexContaining('Every month, 19 running');
        final splitIdx = indexContaining('Loans by kind');
        final closeIdx = indexContaining('Want more in hand each month?');
        final chipIdx = indexContaining('By who');
        final youIdx = indexContaining('You, 16 loans');
        final weddingIdx = indexContaining('Wedding loan, Cred · Bank loan');
        final ancyIdx = indexContaining('Ancy, 3 loans');
        final eduIdx = indexContaining('Education loan, SBI · Bank loan');
        final navIdx = labels.indexWhere((l) => l == 'Money');

        expect(backIdx, greaterThanOrEqualTo(0));
        expect(titleIdx, greaterThan(backIdx));
        expect(heroIdx, greaterThan(titleIdx));
        expect(splitIdx, greaterThan(heroIdx));
        expect(closeIdx, greaterThan(splitIdx));
        expect(chipIdx, greaterThan(closeIdx));
        expect(youIdx, greaterThan(chipIdx));
        expect(weddingIdx, greaterThan(youIdx));
        expect(ancyIdx, greaterThan(weddingIdx));
        expect(eduIdx, greaterThan(ancyIdx));
        expect(navIdx, greaterThan(eduIdx));
      } finally {
        semanticsHandle.dispose();
      }
    });
  });
}
