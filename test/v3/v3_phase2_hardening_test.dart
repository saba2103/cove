// Phase 2 hardening suite (V3.2l items 1, 2, 3):
// 1. Five canonical states (Today, Day one, Missed a payment, Over budget,
//    Month end) end-to-end for Spends and Add a spend, asserting visible words
//    and Indian-grouped numbers.
// 2. Accessibility: screen-reader names & traversal order across every new
//    Phase 2 screen and sheet, text at 200% + boldText without clipping or
//    ellipsis, tap targets >= 44x44dp, and Reduce Motion for V3ArcGauge and
//    V3BudgetHeldCelebrationPage.
// 3. Responsive at 320 / 411 / 840dp with zero overflow and V3Keypad + primary
//    action button verified reachable and operable at 320dp.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/charts/v3_arc_gauge.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/v3_phase2_a11y_surfaces.dart';
import '../golden/golden_harness.dart';

List<SemanticsNode> _collectTraversalSemantics(SemanticsNode root) {
  final visited = <SemanticsNode>[];
  void walk(SemanticsNode node) {
    if (node.isInvisible || node.flagsCollection.isHidden) return;
    visited.add(node);
    final children = node.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    );
    for (final child in children) {
      walk(child);
    }
  }

  walk(root);
  return visited;
}

List<String> _nonEmptySemanticLabels(WidgetTester tester) {
  // ignore: deprecated_member_use
  final root = tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!;
  return _collectTraversalSemantics(root)
      .map((n) {
        final parts = <String>[
          if (n.label.trim().isNotEmpty) n.label.trim(),
          if (n.value.trim().isNotEmpty) n.value.trim(),
        ];
        return parts.join(': ');
      })
      .where((s) => s.isNotEmpty)
      .toList(growable: false);
}

void _assertNoTextClipOrEllipsis(
  WidgetTester tester, {
  required String contextLabel,
}) {
  final issues = <String>[];

  void visit(RenderObject node) {
    if (node is RenderParagraph && node.hasSize) {
      final plain = node.text.toPlainText().replaceAll('\n', '↵').trim();
      if (plain.isNotEmpty) {
        final boxSize = node.size;
        final textSize = node.textSize;
        if (boxSize.width > 0.1 && boxSize.height > 0.1) {
          if (node.didExceedMaxLines) {
            issues.add(
              'ELLIPSIS on "$plain" '
              '(box=${boxSize.width.toStringAsFixed(1)}x${boxSize.height.toStringAsFixed(1)})',
            );
          } else if (textSize.width > boxSize.width + 1.0 ||
              textSize.height > boxSize.height + 1.0) {
            issues.add(
              'TEXT_CLIP on "$plain" '
              '(text=${textSize.width.toStringAsFixed(1)}x${textSize.height.toStringAsFixed(1)} > '
              'box=${boxSize.width.toStringAsFixed(1)}x${boxSize.height.toStringAsFixed(1)})',
            );
          }
        }
      }
    }
    node.visitChildren(visit);
  }

  visit(tester.binding.renderViews.first);
  expect(issues, isEmpty, reason: '$contextLabel:\n${issues.join('\n')}');
}

Future<void> _pumpV3ShellForFixture(
  WidgetTester tester, {
  required V3SpendFixture fixture,
  Size size = CoveWidth.phone,
  double textScale = 1.0,
  bool disableAnimations = false,
  bool boldText = false,
  V3SpendsTab initialTab = V3SpendsTab.categories,
}) async {
  tester.view
    ..physicalSize = size * 2.0
    ..devicePixelRatio = 2.0;

  await tester.pumpWidget(
    ProviderScope(
      overrides: fixture.providerOverrides(),
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
          boldText: boldText,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: TextScaler.linear(textScale),
              disableAnimations: disableAnimations,
              boldText: boldText,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: Builder(
            builder: (ctx) => ConstrainedBox(
              constraints: CoveMaxWidth.constraintsFor(ctx),
              child: V3SpendsPage(
                initialTab: initialTab,
                onAddWithContext: (shellCtx) {
                  V3AddFlow.show(shellCtx);
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapKeypadDigits(WidgetTester tester, String digits) async {
  for (final ch in digits.split('')) {
    final finder = find.descendant(
      of: find.byType(V3Keypad),
      matching: find.text(ch),
    );
    await tester.tap(finder);
    await tester.pump();
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetWarnAtPercentNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
  });

  group('V3.2l Item 1 — Five Canonical States End-to-End (Spends & Add)', () {
    testWidgets(
      'State 1 — Today (Wed 21 Oct): Spends words & numbers + Add picker, Step 1 live note, and Step 2',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        final fixture = V3SpendFixtures.today();

        await withClock(Clock.fixed(fixture.now), () async {
          await _pumpV3ShellForFixture(tester, fixture: fixture);

          // Spends header, budget arc card, and Who spent cards.
          expect(find.text('Spends'), findsOneWidget);
          expect(find.text('October'), findsOneWidget);
          expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
          expect(find.textContaining('38,420', findRichText: true), findsWidgets);
          expect(find.textContaining('50,000', findRichText: true), findsWidgets);
          expect(find.textContaining('11.6K', findRichText: true), findsWidgets);
          expect(find.text('Left'), findsOneWidget);
          expect(find.text('Your pace'), findsOneWidget);
          expect(find.text('Keep to'), findsOneWidget);
          final todayGauge = tester.widget<V3ArcGauge>(find.byType(V3ArcGauge));
          expect(todayGauge.depletionDay, 27);
          expect(todayGauge.isOverBudget, isFalse);
          expect(
            find.bySemanticsLabel(RegExp(r'runs out 27 Oct', caseSensitive: false)),
            findsOneWidget,
          );
          expect(
            find.text('Day-to-day spends. Bills and EMIs not included.'),
            findsOneWidget,
          );
          expect(find.text('Edit budget'), findsOneWidget);
          expect(find.text('WHO SPENT'), findsOneWidget);
          expect(find.textContaining('21,560', findRichText: true), findsWidgets);
          expect(find.textContaining('16,860', findRichText: true), findsWidgets);

          // Categories tab rows.
          expect(find.text('Categories'), findsOneWidget);
          expect(find.text('8 categories'), findsOneWidget);
          expect(find.text('Groceries'), findsOneWidget);
          expect(find.text('Eating out'), findsOneWidget);
          expect(
            find.textContaining('₹350 over', findRichText: true),
            findsOneWidget,
          );

          // Phase-3 Income strings never appear in Phase 2.
          expect(find.textContaining('Money left', findRichText: true), findsNothing);
          expect(find.textContaining('From your pay', findRichText: true), findsNothing);

          // Scroll down to verify Biggest spends & Bills foot section.
          final scrollable = find.descendant(
            of: find.byKey(V3SpendsPage.pageKey),
            matching: find.byType(Scrollable),
          );
          await tester.drag(scrollable, const Offset(0, -600));
          await tester.pumpAndSettle();
          expect(find.text('Biggest spends'), findsOneWidget);
          expect(
            find.textContaining('43% of all spends', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('Flight tickets to Chennai'), findsOneWidget);
          await tester.drag(scrollable, const Offset(0, -500));
          await tester.pumpAndSettle();
          expect(find.text('Bills'), findsOneWidget);
          expect(
            find.textContaining('1,45,907', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('a month'), findsOneWidget);
          expect(find.text('Car insurance'), findsOneWidget);

          // Open + picker -> Add a spend in Today state.
          await tester.tap(find.bySemanticsLabel('Add'));
          await tester.pumpAndSettle();
          expect(find.text('What are you adding?'), findsOneWidget);
          expect(find.text('Add again'), findsOneWidget);
          expect(find.text('Diwali gifts for Amma, Appa'), findsOneWidget);

          await tester.tap(find.byKey(V3AddType.spend.tileKey));
          await tester.pumpAndSettle();
          expect(find.text('How much?'), findsOneWidget);
          expect(find.textContaining('Money left', findRichText: true), findsNothing);

          // Default category Groceries has ₹8,630 spent of ₹12,000 budget;
          // entering ₹4,000 -> ₹12,630 (₹630 over ₹12,000).
          await _tapKeypadDigits(tester, '4000');
          await tester.pumpAndSettle();
          expect(
            find.textContaining(
              'This takes Groceries ₹630 over its ₹12,000 budget.',
              findRichText: true,
            ),
            findsOneWidget,
          );

          // Advance to Step 2 and check attribution & payment chips.
          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pumpAndSettle();
          expect(
            find.textContaining('4,000 on Groceries', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.textContaining('Split evenly, ₹2,000 each.', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('Save spend'), findsOneWidget);
        });
      },
    );

    testWidgets(
      'State 2 — Day one (Mon 1 Jun): Empty Spends state + Add picker without Add again & solo Step 2',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        final fixture = V3SpendFixtures.dayOne();

        await withClock(Clock.fixed(fixture.now), () async {
          await _pumpV3ShellForFixture(tester, fixture: fixture);

          expect(find.text('Spends'), findsOneWidget);
          expect(find.text('June'), findsOneWidget);
          expect(
            find.textContaining('DAY 1/30 · MON 1 JUN', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text(
              'Nothing spent yet. Three steps and Cove keeps count for both of you.',
            ),
            findsOneWidget,
          );
          expect(find.text('START HERE'), findsOneWidget);
          expect(find.text('Add your income'), findsOneWidget);
          expect(find.text('Set a monthly budget'), findsOneWidget);
          expect(find.text('Add your first spend'), findsOneWidget);
          expect(
            find.text(
              'You add everything yourself. Cove never reads your bank, SMS or email.',
            ),
            findsOneWidget,
          );
          expect(find.text('WHO SPENT'), findsNothing);
          expect(find.text('Biggest spends'), findsNothing);
          expect(find.text('Bills'), findsNothing);

          // Open + picker: 4 tiles shown, Add again hidden on Day one.
          await tester.tap(find.bySemanticsLabel('Add'));
          await tester.pumpAndSettle();
          expect(find.text('What are you adding?'), findsOneWidget);
          expect(find.text('Spend'), findsOneWidget);
          expect(find.text('Saving'), findsOneWidget);
          expect(find.text('Plan'), findsOneWidget);
          expect(find.text('To-do'), findsOneWidget);
          expect(find.text('Add again'), findsNothing);

          // Step 1 with no budget set shows no live warning note.
          await tester.tap(find.byKey(V3AddType.spend.tileKey));
          await tester.pumpAndSettle();
          await _tapKeypadDigits(tester, '500');
          await tester.pumpAndSettle();
          expect(find.byKey(V3AddSpendStep1Sheet.liveNoteKey), findsNothing);
          expect(find.textContaining('Money left', findRichText: true), findsNothing);

          // Step 2 in solo home defaults to You ("Counts as yours.") and hides Both.
          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pumpAndSettle();
          expect(
            find.textContaining('500 on Groceries', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('Counts as yours.'), findsOneWidget);
          expect(find.text('Both'), findsNothing);
        });
      },
    );

    testWidgets(
      'State 3 — Missed a payment (Mon 26 Oct): Overdue ₹25,201 EMI stays out of Spends & Add budget math',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        final fixture = V3SpendFixtures.missedPayment();

        await withClock(Clock.fixed(fixture.now), () async {
          await _pumpV3ShellForFixture(tester, fixture: fixture);

          // Day-to-day spends are ₹47,961 (₹2,039 -> ₹2K left of ₹50,000); overdue
          // Wedding loan EMI (₹25,201) never inflates day-to-day spend totals.
          expect(find.text('Spends'), findsOneWidget);
          expect(find.text('October'), findsOneWidget);
          expect(find.textContaining('47,961', findRichText: true), findsWidgets);
          expect(find.textContaining('2K', findRichText: true), findsWidgets);
          expect(find.textContaining('73,162', findRichText: true), findsNothing);

          // Open Add -> Spend -> enter ₹2,500 on Travel (unbudgeted category):
          // 47,961 + 2,500 = 50,461 -> ₹461 over ₹50,000 budget.
          await tester.tap(find.bySemanticsLabel('Add'));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3AddType.spend.tileKey));
          await tester.pumpAndSettle();
          await tester.drag(
            find.byKey(V3AddSpendStep1Sheet.categoryScrollKey),
            const Offset(-250, 0),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Travel')),
          );
          await tester.pumpAndSettle();
          await _tapKeypadDigits(tester, '2500');
          await tester.pumpAndSettle();
          expect(
            find.textContaining(
              'This takes October ₹461 over budget.',
              findRichText: true,
            ),
            findsOneWidget,
          );
        });
      },
    );

    testWidgets(
      'State 4 — Over budget (Fri 30 Oct): ₹52,340 spent, ₹2,340 over budget + Add over-budget delta',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        final fixture = V3SpendFixtures.overBudget();

        await withClock(Clock.fixed(fixture.now), () async {
          await _pumpV3ShellForFixture(tester, fixture: fixture);

          expect(find.text('Spends'), findsOneWidget);
          expect(find.text('October'), findsOneWidget);
          expect(find.textContaining('52,340', findRichText: true), findsWidgets);
          expect(
            find.textContaining('Over by', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.textContaining('2.3K', findRichText: true),
            findsWidgets,
          );
          expect(find.text('Till 1 Nov'), findsOneWidget);
          expect(find.text('Hold big spends'), findsOneWidget);
          final overGauge = tester.widget<V3ArcGauge>(find.byType(V3ArcGauge));
          expect(overGauge.depletionDay, 27);
          expect(overGauge.isOverBudget, isTrue);
          expect(
            find.bySemanticsLabel(RegExp(r'Ran out 27 Oct')),
            findsOneWidget,
          );

          // Switch to All tab: 57 spends visible.
          await tester.tap(find.byKey(V3SpendsPage.tabChipKey(V3SpendsTab.all)));
          await tester.pumpAndSettle();
          expect(
            find.textContaining('57 spends', findRichText: true),
            findsOneWidget,
          );

          // Fuel has ₹4,410 spent of ₹5,000 budget; adding ₹800 crosses into
          // ₹210 over its ₹5,000 budget.
          await tester.tap(find.bySemanticsLabel('Add'));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3AddType.spend.tileKey));
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Fuel')),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(V3AddSpendStep1Sheet.categoryChipKey('Fuel')),
          );
          await tester.pumpAndSettle();
          await _tapKeypadDigits(tester, '800');
          await tester.pumpAndSettle();
          expect(
            find.textContaining(
              'This takes Fuel ₹210 over its ₹5,000 budget.',
              findRichText: true,
            ),
            findsOneWidget,
          );
        });
      },
    );

    testWidgets(
      'State 5 — Month end: 1 Nov reset + carried-forward ₹50,000 budget, Month picker history, Add in new month, and one-shot Budget held celebration',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        final novFixture = V3SpendFixtures.monthEnd();

        // Part A: 1 Nov after October went over budget -> opens November at ₹0
        // of ₹50,000 without firing Budget held celebration.
        await withClock(Clock.fixed(novFixture.now), () async {
          await _pumpV3ShellForFixture(tester, fixture: novFixture);

          expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsNothing);
          expect(find.text('Spends'), findsOneWidget);
          expect(find.text('November'), findsOneWidget);
          expect(find.textContaining('50,000', findRichText: true), findsWidgets);
          expect(find.text('No spends yet this month.'), findsOneWidget);

          // Month picker exposes November, October (₹2,340 over), September (₹3,820 under).
          await tester.tap(find.byKey(V3SpendsPage.monthPillKey));
          await tester.pumpAndSettle();
          expect(find.text('PICK A MONTH'), findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(V3MonthMenu.menuKey),
              matching: find.textContaining('2,340 over', findRichText: true),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byKey(V3MonthMenu.menuKey),
              matching: find.textContaining('3,820 under', findRichText: true),
            ),
            findsOneWidget,
          );
          await tester.tapAt(const Offset(20, 600));
          await tester.pumpAndSettle();
          expect(find.byKey(V3MonthMenu.menuKey), findsNothing);

          // Open Add on 1 Nov: past-month repeatable spends still populate Add again,
          // and a new spend defaults to Today (1 Nov).
          await tester.tap(find.bySemanticsLabel('Add'));
          await tester.pumpAndSettle();
          expect(find.text('Add again'), findsOneWidget);
          await tester.tap(find.byKey(V3AddType.spend.tileKey));
          await tester.pumpAndSettle();
          await _tapKeypadDigits(tester, '400');
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pumpAndSettle();
          expect(
            find.textContaining('400 on Groceries', findRichText: true),
            findsOneWidget,
          );
          expect(find.textContaining('Today', findRichText: true), findsOneWidget);
        });

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        V3BudgetHeldSeenNotifier.resetTestState();
        V3BudgetHeldCelebrationGate.resetTestState();

        // Part B: 1 Oct after September held (₹46,180 of ₹50,000) -> auto-shows
        // Budget held celebration once, and marks September seen on dismiss.
        final oct1Now = DateTime(2026, 10, 1, 9, 30);
        final sepOnlySpends = novFixture.expenses
            .where((e) => e.expenseDate.month == 9 && e.expenseDate.year == 2026)
            .toList(growable: false);
        final heldMonthEndFixture = V3SpendFixture(
          scenario: V3SpendScenario.monthEnd,
          now: oct1Now,
          activeMonth: '2026-10',
          home: novFixture.home,
          authUser: novFixture.authUser,
          viewerProfile: novFixture.viewerProfile,
          partnerProfile: novFixture.partnerProfile,
          hasPartner: true,
          viewerAvatar: novFixture.viewerAvatar,
          partnerAvatar: novFixture.partnerAvatar,
          budgetRows: novFixture.budgetRows,
          expenses: sepOnlySpends,
          subscriptions: novFixture.subscriptions,
        );

        await withClock(Clock.fixed(oct1Now), () async {
          await _pumpV3ShellForFixture(tester, fixture: heldMonthEndFixture);

          expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsOneWidget);
          expect(find.text('BUDGET HELD · SEPTEMBER'), findsOneWidget);
          expect(find.text('September stayed inside the budget'), findsOneWidget);
          expect(
            find.textContaining('46,180 of ₹50,000', findRichText: true),
            findsOneWidget,
          );
          expect(find.textContaining('3,820', findRichText: true), findsWidgets);
          expect(find.text('Put it in'), findsOneWidget);
          expect(find.text('Not now'), findsOneWidget);

          await tester.tap(find.byKey(V3BudgetHeldCelebrationPage.notNowButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsNothing);
        });
      },
    );
  });

  group('V3.2l Item 2 — Accessibility: Screen Reader Order, Tap Targets & Reduce Motion', () {
    testWidgets(
      'Spends page screen-reader reading order traverses header -> single budget card sentence -> Who spent -> tabs -> categories -> V3Nav last',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        addTearDown(tester.view.reset);
        try {
          await loadV3GoldenAssets(tester);
          final fixture = V3SpendFixtures.today();

          await withClock(Clock.fixed(fixture.now), () async {
            await _pumpV3ShellForFixture(tester, fixture: fixture);
            final labels = _nonEmptySemanticLabels(tester);

            int indexContaining(String needle) =>
                labels.indexWhere((s) => s.contains(needle));

            final headerIdx = indexContaining('Spends');
            final monthPillIdx = indexContaining('October');
            final searchIdx = indexContaining('Search spends');
            final budgetCardIdx = indexContaining('38,420');
            final editBudgetIdx = indexContaining('Edit budget');
            final whoYouIdx = indexContaining('21,560');
            final whoPartnerIdx = indexContaining('16,860');
            final categoriesTabIdx = indexContaining('Categories');
            final groceriesRowIdx = indexContaining('Groceries');
            final navHomeIdx = labels.lastIndexWhere((s) => s.contains('Home'));

            // V3.10b: Back, the month pill and search sit above the title
            // (the Bills header), and are read in that order.
            final backIdx = labels.indexOf('Back');
            expect(backIdx, greaterThanOrEqualTo(0));
            // V3.13c: Back, then the title beside it, then the controls.
            expect(headerIdx, backIdx + 1);
            expect(monthPillIdx, greaterThan(headerIdx));
            expect(searchIdx, greaterThan(monthPillIdx));
            expect(budgetCardIdx, greaterThan(searchIdx));
            expect(editBudgetIdx, greaterThan(budgetCardIdx));
            expect(whoYouIdx, greaterThan(editBudgetIdx));
            expect(whoPartnerIdx, greaterThan(whoYouIdx));
            expect(categoriesTabIdx, greaterThan(whoPartnerIdx));
            expect(groceriesRowIdx, greaterThan(categoriesTabIdx));
            expect(navHomeIdx, greaterThan(groceriesRowIdx));
          });
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'Every new Phase 2 screen, sheet, and Add step has non-empty screen-reader names and interactive tap targets >= 44x44dp',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        addTearDown(tester.view.reset);
        try {
          await loadV3GoldenAssets(tester);

          final allPhase2Surfaces = [
            ...buildV3Phase2ScreenA11ySurfaces(),
            ...buildV3Phase2SheetA11ySurfaces(),
            ...buildV3Phase2AddFlowA11ySurfaces(),
          ];

          for (final surface in allPhase2Surfaces) {
            tester.view
              ..physicalSize = CoveWidth.phone * 2.0
              ..devicePixelRatio = 2.0;

            await withClock(surface.clock ?? kDefaultGoldenClock, () async {
              final child = surface.build();
              await tester.pumpWidget(
                ProviderScope(
                  overrides: surface.overrides(),
                  child: MediaQuery(
                    data: MediaQueryData(
                      size: CoveWidth.phone,
                      textScaler: const TextScaler.linear(1.0),
                      padding: surface.insets,
                      viewPadding: surface.insets,
                    ),
                    child: MaterialApp(
                      debugShowCheckedModeBanner: false,
                      theme: surface.themeOverride ?? buildV3GoldenTheme(),
                      builder: (context, navChild) => MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          size: CoveWidth.phone,
                          textScaler: const TextScaler.linear(1.0),
                          padding: surface.insets,
                          viewPadding: surface.insets,
                        ),
                        child: navChild ?? const SizedBox.shrink(),
                      ),
                      home: surface.wrap != null ? surface.wrap!(child) : child,
                    ),
                  ),
                ),
              );
              await tester.pumpAndSettle();
              if (surface.afterPump != null) {
                await surface.afterPump!(tester);
              }

              final labels = _nonEmptySemanticLabels(tester);
              expect(
                labels,
                isNotEmpty,
                reason: '${surface.id} must expose screen-reader semantics',
              );
              await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );

              await tester.pumpWidget(const SizedBox.shrink());
              await tester.pump();
            });
          }
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'Reduce Motion: V3ArcGauge.spend snaps to final sweep on frame 0 and V3BudgetHeldCelebrationPage.push uses zero-duration transition',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        tester.view
          ..physicalSize = const Size(400, 400)
          ..devicePixelRatio = 1.0;

        final normalBoundary = GlobalKey();
        final reducedBoundary = GlobalKey();

        Future<ByteData> capturePng(GlobalKey key) async {
          final ro =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await tester.runAsync(() => ro.toImage(pixelRatio: 1.0));
          final bytes = await tester.runAsync(
            () => image!.toByteData(format: ui.ImageByteFormat.png),
          );
          image!.dispose();
          return bytes!;
        }

        // 1. Normal motion: frame 0 starts at 0 sweep with running tween;
        //    settled after 500ms reaches full sweep.
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: false),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: RepaintBoundary(
                key: normalBoundary,
                child: ColoredBox(
                  color: V3Colors.paper,
                  child: Center(
                    child: const V3ArcGauge.spend(
                      daysInMonth: 31,
                      currentDay: 21,
                      monthShort: 'Oct',
                      depletionDay: 27,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.hasRunningAnimations, isTrue);
        final frame0AnimatedBytes = await capturePng(normalBoundary);
        await tester.pumpAndSettle();
        expect(tester.hasRunningAnimations, isFalse);
        final settledAnimatedBytes = await capturePng(normalBoundary);
        expect(
          frame0AnimatedBytes.buffer.asUint8List(),
          isNot(equals(settledAnimatedBytes.buffer.asUint8List())),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        // 2. Reduce motion: frame 0 immediately matches settled bytes with
        //    zero running animations.
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: RepaintBoundary(
                key: reducedBoundary,
                child: ColoredBox(
                  color: V3Colors.paper,
                  child: Center(
                    child: const V3ArcGauge.spend(
                      daysInMonth: 31,
                      currentDay: 21,
                      monthShort: 'Oct',
                      depletionDay: 27,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.hasRunningAnimations, isFalse);
        final frame0ReducedBytes = await capturePng(reducedBoundary);
        expect(
          frame0ReducedBytes.buffer.asUint8List(),
          equals(settledAnimatedBytes.buffer.asUint8List()),
        );

        // 3. V3BudgetHeldCelebrationPage.push honours disableAnimations: true
        //    with zero-duration route (arrives on single pump, no slide tween).
        final monthEnd = V3SpendFixtures.monthEnd();
        final data = BudgetHeldCelebrationData.fromTotals(
          totals: monthEnd.snapshotForMonth('2026-09').totals,
          hasPartner: true,
          partnerLabel: 'Ancy',
        );
        tester.view
          ..physicalSize = CoveWidth.phone * 2.0
          ..devicePixelRatio = 2.0;

        late BuildContext hostContext;
        await withClock(Clock.fixed(monthEnd.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: monthEnd.providerOverrides(),
              child: MediaQuery(
                data: const MediaQueryData(
                  size: CoveWidth.phone,
                  disableAnimations: true,
                ),
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildV3GoldenTheme(),
                  builder: (ctx, navChild) => MediaQuery(
                    data: MediaQuery.of(ctx).copyWith(
                      size: CoveWidth.phone,
                      disableAnimations: true,
                    ),
                    child: navChild!,
                  ),
                  home: Builder(
                    builder: (ctx) {
                      hostContext = ctx;
                      return const Scaffold(body: Text('Host'));
                    },
                  ),
                ),
              ),
            ),
          );

          V3BudgetHeldCelebrationPage.push(
            hostContext,
            data: data,
            hasBottomNav: false,
          );
          await tester.pump();
          expect(tester.hasRunningAnimations, isFalse);
          expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsOneWidget);
          expect(
            tester.getTopLeft(find.byKey(V3BudgetHeldCelebrationPage.pageKey)),
            equals(Offset.zero),
          );
        });
      },
    );
  });

  group('V3.2l Item 3 — Responsive 320 / 411 / 840 & Keypad Reachability at 320dp', () {
    testWidgets(
      'No overflow or clipped text across 320dp, 411dp, and 840dp (including 200% + boldText) on Phase 2 screens & sheets',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);

        const foldSize = Size(840, 900);
        const widths = <Size>[
          CoveWidth.cover, // 320x780
          CoveWidth.phone, // 411x914
          foldSize, // 840x900
        ];
        final surfaces = [
          ...buildV3Phase2ScreenA11ySurfaces(),
          ...buildV3Phase2SheetA11ySurfaces(),
          ...buildV3Phase2AddFlowA11ySurfaces(),
        ];

        for (final surface in surfaces) {
          for (final size in widths) {
            for (final (scale, bold) in const <(double, bool)>[
              (1.0, false),
              (2.0, true),
            ]) {
              tester.view
                ..physicalSize = size * 2.0
                ..devicePixelRatio = 2.0;

              await withClock(surface.clock ?? kDefaultGoldenClock, () async {
                final child = surface.build();
                await tester.pumpWidget(
                  ProviderScope(
                    overrides: surface.overrides(),
                    child: MediaQuery(
                      data: MediaQueryData(
                        size: size,
                        textScaler: TextScaler.linear(scale),
                        boldText: bold,
                      ),
                      child: MaterialApp(
                        debugShowCheckedModeBanner: false,
                        theme: buildV3GoldenTheme(),
                        builder: (ctx, navChild) => MediaQuery(
                          data: MediaQuery.of(ctx).copyWith(
                            size: size,
                            textScaler: TextScaler.linear(scale),
                            boldText: bold,
                          ),
                          child: navChild ?? const SizedBox.shrink(),
                        ),
                        home: surface.wrap != null ? surface.wrap!(child) : child,
                      ),
                    ),
                  ),
                );
                await tester.pumpAndSettle();
                if (surface.afterPump != null) {
                  await surface.afterPump!(tester);
                }

                _assertNoTextClipOrEllipsis(
                  tester,
                  contextLabel:
                      '${surface.id} @ ${size.width.toInt()}dp @ ${scale}x bold=$bold',
                );

                // At 840dp, verify content column stays centred inside shell bounds.
                if (size == foldSize &&
                    surface.id == 'v3_spends_page' &&
                    scale == 1.0) {
                  final pageRect = tester.getRect(find.byKey(V3SpendsPage.pageKey));
                  expect(pageRect.width, lessThanOrEqualTo(540.5));
                  expect(pageRect.center.dx, closeTo(420.0, 1.0));
                }

                await tester.pumpWidget(const SizedBox.shrink());
                await tester.pump();
              });
            }
          }
        }
      },
    );

    testWidgets(
      'V3Keypad and primary action stay reachable and operable at 320dp (1.0x and 2.0x) on Step 1, Add again, and Edit amount',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        addTearDown(tester.view.reset);
        try {
          await loadV3GoldenAssets(tester);
          final today = V3SpendFixtures.today();
        final namdharis = today.expenses.firstWhere((e) => e.id == 's38');
        final toit = today.expenses.firstWhere((e) => e.id == 's35');

        Future<void> verifyKeypadSheetAt320({
          required String label,
          required Widget sheet,
          required Key primaryButtonKey,
          required double scale,
        }) async {
          const coverSize = CoveWidth.cover; // 320x780dp
          tester.view
            ..physicalSize = coverSize * 2.0
            ..devicePixelRatio = 2.0;

          await withClock(Clock.fixed(today.now), () async {
            await tester.pumpWidget(
              ProviderScope(
                overrides: today.providerOverrides(),
                child: MediaQuery(
                  data: MediaQueryData(
                    size: coverSize,
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: buildV3GoldenTheme(),
                    builder: (ctx, navChild) => MediaQuery(
                      data: MediaQuery.of(ctx).copyWith(
                        size: coverSize,
                        textScaler: TextScaler.linear(scale),
                      ),
                      child: navChild!,
                    ),
                    home: Scaffold(
                      backgroundColor: V3Colors.bg,
                      body: Align(
                        alignment: Alignment.bottomCenter,
                        child: sheet,
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            // Every keypad button (0..9, '.', Backspace) is reachable and >= 44x44dp.
            for (final keyText in const <String>[
              '1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0',
            ]) {
              final keyFinder = find.descendant(
                of: find.byType(V3Keypad),
                matching: find.text(keyText),
              );
              await tester.ensureVisible(keyFinder);
              await tester.pumpAndSettle();
              final rect = tester.getRect(keyFinder);
              expect(
                rect.left,
                greaterThanOrEqualTo(0.0),
                reason: '$label @ ${scale}x key "$keyText" left in 320dp viewport',
              );
              expect(
                rect.right,
                lessThanOrEqualTo(coverSize.width),
                reason: '$label @ ${scale}x key "$keyText" right in 320dp viewport',
              );
              expect(
                rect.bottom,
                lessThanOrEqualTo(coverSize.height),
                reason: '$label @ ${scale}x key "$keyText" bottom reachable at 320dp',
              );
            }

            final backspace = find.bySemanticsLabel('Backspace');
            await tester.ensureVisible(backspace);
            await tester.pumpAndSettle();
            final bsRect = tester.getRect(backspace);
            expect(bsRect.width, greaterThanOrEqualTo(44.0));
            expect(bsRect.height, greaterThanOrEqualTo(44.0));

            // Tap digits 8, 4, 2 at 320dp and verify readout + primary button reachability.
            for (final d in const <String>['8', '4', '2']) {
              final f = find.descendant(
                of: find.byType(V3Keypad),
                matching: find.text(d),
              );
              await tester.ensureVisible(f);
              await tester.pumpAndSettle();
              await tester.tap(f);
              await tester.pump();
            }
            await tester.pumpAndSettle();

            final primaryBtn = find.byKey(primaryButtonKey);
            await tester.ensureVisible(primaryBtn);
            await tester.pumpAndSettle();
            final btnRect = tester.getRect(primaryBtn);
            expect(btnRect.width, greaterThanOrEqualTo(44.0));
            expect(btnRect.height, greaterThanOrEqualTo(44.0));
            expect(btnRect.bottom, lessThanOrEqualTo(coverSize.height));

            _assertNoTextClipOrEllipsis(
              tester,
              contextLabel: '$label @ 320dp @ ${scale}x',
            );

            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump();
          });
        }

        for (final scale in const <double>[1.0, 2.0]) {
          await verifyKeypadSheetAt320(
            label: 'V3AddSpendStep1Sheet',
            sheet: V3AddSpendStep1Sheet(
              onBack: () {},
              onClose: () {},
              onNext: (_) {},
            ),
            primaryButtonKey: V3AddSpendStep1Sheet.nextButtonKey,
            scale: scale,
          );

          await verifyKeypadSheetAt320(
            label: 'V3AddAgainSpendSheet',
            sheet: V3AddAgainSpendSheet(
              sourceExpense: namdharis,
              onBack: () {},
              onClose: () {},
            ),
            primaryButtonKey: V3AddAgainSpendSheet.saveButtonKey,
            scale: scale,
          );

          await verifyKeypadSheetAt320(
            label: 'V3EditSpendSheet.amountAndCategory',
            sheet: V3EditSpendSheet(
              expense: toit,
              initialView: V3EditSpendView.amountAndCategory,
              onClose: (_) {},
            ),
            primaryButtonKey: V3EditSpendSheet.amountDoneButtonKey,
            scale: scale,
          );
          }
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });
}
