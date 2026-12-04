import 'package:clock/clock.dart';
import 'package:cove/core/utils/cove_currency_formatter.dart';
import 'package:drift/drift.dart' show Value;
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show DebugSemanticsDumpOrder, SemanticsNode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'arrow_audit.dart';

class _RecordingRepo extends Fake implements SavingsRepository {
  final List<({String goalId, num target})> raised = [];

  @override
  Future<SavingMutationResult> raiseEmergencyFundGoal({
    required String goalId,
    required num newTargetAmount,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) async {
    raised.add((goalId: goalId, target: newTargetAmount));
    return SavingMutationResult(id: goalId, onUndo: () async {});
  }
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  V3SavingsFixture fixture, {
  V3SavingsTab tab = V3SavingsTab.goals,
  Size size = const Size(393, 900),
  double textScale = 1.0,
  List<Override> extra = const [],
}) async {
  await loadV3GoldenAssets(tester);
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...fixture.providerOverrides(), ...extra],
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: V3SavingsPage(initialTab: tab, isDebugBuildOverride: true),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(V3SavingsPage)),
  );
}

Future<void> _scrollTo(
  WidgetTester tester,
  Finder finder, {
  double delta = 300,
}) async {
  await tester.scrollUntilVisible(
    finder,
    delta,
    scrollable: find
        .descendant(
          of: find.byKey(V3SavingsPage.pageKey),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> _expectStub(WidgetTester tester, String title) async {
  await tester.pumpAndSettle();
  expect(find.byKey(V3SavingsPage.stubSheetKey), findsOneWidget);
  expect(
    find.descendant(
      of: find.byKey(V3SavingsPage.stubSheetKey),
      matching: find.text(title),
    ),
    findsOneWidget,
  );
  Navigator.of(tester.element(find.byKey(V3SavingsPage.stubSheetKey))).pop();
  await tester.pumpAndSettle();
}

Future<void> _expectSheet(WidgetTester tester, Key sheetKey) async {
  await tester.pumpAndSettle();
  expect(find.byKey(sheetKey), findsOneWidget);
  Navigator.of(tester.element(find.byKey(sheetKey))).pop();
  await tester.pumpAndSettle();
}

String _full(double v) => '₹${formatCoveAmount(v, compact: false)}';

List<String> _traversalLabels(SemanticsNode root) {
  final labels = <String>[];
  void walk(SemanticsNode node) {
    if (node.isInvisible) return;
    final l = node.label.trim();
    if (l.isNotEmpty) labels.add(l);
    for (final c in node.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      walk(c);
    }
  }

  walk(root);
  return labels;
}

V3SavingsFixture _withGoals(V3SavingsFixture base, int count) {
  final template =
      base.goals.firstWhere((g) => g.id == V3SavingsFixture.goaGoalId);
  return V3SavingsFixture(
    scenario: base.scenario,
    accountBase: base.accountBase,
    kindRows: base.kindRows,
    goals: [
      for (var i = 0; i < count; i++)
        template.copyWith(id: 'goal_$i', name: 'Goal number $i'),
    ],
    plans: const [],
    entries: base.entries
        .map((e) => e.copyWith(goalRef: const Value<String?>(null)))
        .toList(),
    values: base.values,
    subscriptions: base.subscriptions,
    payments: base.payments,
  );
}

V3SavingsFixture _withManyRows(V3SavingsFixture base) {
  final template = base.entries.first;
  final kinds = [
    ...base.kindRows,
    for (var k = 0; k < 80; k++)
      base.kindRows.first.copyWith(
        id: 'kind_row_custom_$k',
        key: 'custom_$k',
        name: 'Custom kind $k',
        ratePct: const Value<double?>(null),
      ),
  ];
  final entries = [
    ...base.entries,
    for (var i = 0; i < 400; i++)
      template.copyWith(
        id: 'bulk_$i',
        kindKey: 'custom_${i % 80}',
        amount: 1000.0 + i,
        onDate: '2026-${i.isEven ? '10' : '09'}-${(i % 20 + 1).toString().padLeft(2, '0')}',
        subscriptionRef: const Value<String?>(null),
        goalRef: const Value<String?>(null),
        dueOn: const Value<String?>(null),
        source: 'one_time',
      ),
  ];
  return V3SavingsFixture(
    scenario: base.scenario,
    accountBase: base.accountBase,
    kindRows: kinds,
    goals: base.goals,
    plans: base.plans,
    entries: entries,
    values: base.values,
    subscriptions: base.subscriptions,
    payments: base.payments,
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('top card order (rule 5)', () {
    test('missed payment, then missed saving, then report, payday, statement',
        () {
      expect(resolveV3TopCard(), isNull);
      expect(
        resolveV3TopCard(missedPayment: true, missedSaving: true),
        V3TopCardKind.missedPayment,
      );
      expect(
        resolveV3TopCard(missedSaving: true, monthEndReport: true),
        V3TopCardKind.missedSaving,
      );
      expect(
        resolveV3TopCard(monthEndReport: true, payday: true),
        V3TopCardKind.monthEndReport,
      );
      expect(
        resolveV3TopCard(payday: true, statementCheck: true),
        V3TopCardKind.payday,
      );
      expect(
        resolveV3TopCard(statementCheck: true),
        V3TopCardKind.statementCheck,
      );
    });
  });

  testWidgets('Goals tab: every section from the Today fixture (486:24091)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await withClock(Clock.fixed(f.now), () async {
      final c = await _pump(tester, f, size: const Size(393, 2600));
      final pay = c.read(v3CurrentMonthSavedFromPayProvider);
      final portfolio = c.read(v3PortfolioSummaryProvider);
      final goals = c.read(v3ActiveGoalsMathsProvider);

      expect(find.text('Savings'), findsOneWidget);
      expect(find.text('${goals.length} goals'), findsOneWidget);
      expect(find.byKey(V3SavingsPage.headerAddButtonKey), findsOneWidget);
      expect(find.text('SAVED FROM PAY · OCTOBER'), findsOneWidget);
      expect(find.text(_full(pay.savedAmount)), findsOneWidget);
      expect(find.byKey(V3SavingsPage.savedFromPayBarKey), findsOneWidget);
      expect(find.text(pay.yourPayLine), findsOneWidget);
      expect(find.byKey(V3SavingsPage.missedCardKey), findsNothing);
      expect(find.byKey(V3SavingsPage.savedTogetherKey), findsNothing);

      // Worth now card: totals equal V3.6b's maths.
      expect(find.byKey(V3SavingsPage.worthCardKey), findsOneWidget);
      expect(find.text('WORTH NOW'), findsOneWidget);
      expect(find.text(portfolio.formattedPutInShort), findsOneWidget);
      expect(find.text(portfolio.formattedGrownCardStat), findsOneWidget);
      expect(find.text("Nov '25"), findsOneWidget);
      expect(find.text('At this pace'), findsOneWidget);

      // The chart reads as one sentence.
      final projection = c.read(v3SavingsProjectionProvider);
      final chartLabel = tester
          .getSemantics(find.byKey(V3SavingsPage.growthChartKey))
          .label;
      expect(chartLabel, contains(projection.endFigureAsciiLabel));
      expect(chartLabel.split('. ').length, lessThanOrEqualTo(2));

      // Values from -> Update values (V3.6f).
      expectTrailingArrow(
        tester,
        find.byKey(V3SavingsPage.valuesFromLinkKey),
        icon: V3IconKey.chevronRight,
        color: V3Colors.ink,
      );
      await tester.tap(find.byKey(V3SavingsPage.valuesFromLinkKey));
      await _expectSheet(tester, V3UpdateValuesSheet.sheetKey);

      // Emergency fund.
      final ef = c.read(v3EmergencyFundSummaryProvider)!;
      await _scrollTo(tester, find.byKey(V3SavingsPage.raiseGoalButtonKey));
      expect(find.text('Emergency fund'), findsWidgets);
      expect(find.text('Sized for you'), findsOneWidget);
      expect(find.text(ef.coverageLabel!), findsOneWidget);
      expect(find.text(ef.explanationLine!), findsOneWidget);
      expect(find.text(ef.raiseButtonLabel), findsOneWidget);
      expect(find.text(ef.keepButtonLabel), findsOneWidget);

      // Goal cards use the photo slot, not the ring.
      await _scrollTo(tester, find.byKey(V3SavingsPage.newGoalTileKey));
      for (final g in goals) {
        expect(find.byKey(V3SavingsPage.goalPhotoSlotKey(g.id)), findsOneWidget);
        expect(find.byKey(V3SavingsPage.goalRingKey(g.id)), findsNothing);
      }
      expect(find.text('Add a photo'), findsNWidgets(goals.length));
      expect(find.text('By what you put in'), findsOneWidget);
      final gift = goals.firstWhere((g) => g.id == V3SavingsFixture.giftGoalId);
      expect(find.text(gift.cardStatusLabel), findsOneWidget);

      // Goal tap -> the goal page (V3.6e).
      await tester.tap(find.byKey(V3SavingsPage.goalCardKey(gift.id)));
      await tester.pumpAndSettle();
      expect(find.byKey(V3GoalPage.pageKey), findsOneWidget);
      Navigator.of(tester.element(find.byKey(V3GoalPage.pageKey))).pop();
      await tester.pumpAndSettle();

      // Coming up rows: a tick opens Did you put it in.
      final comingUp = c.read(v3ComingUpSummaryProvider);
      expect(comingUp.isNextMonthCardMode, isFalse);
      final tickItem = comingUp.displayItems.firstWhere((i) => i.isTick);
      final tick = find.byKey(
        V3SavingsPage.comingUpTickKey(tickItem.dueOn, tickItem.sip.subscriptionId),
      );
      await _scrollTo(tester, tick);
      expect(find.text('Auto'), findsWidgets);
      await tester.tap(tick);
      await _expectSheet(tester, V3DidYouPutItInSheet.sheetKey);

      // History newest first with month totals from the maths.
      final history = c.read(v3SavingHistoryGroupsProvider);
      await _scrollTo(tester, find.byKey(V3SavingsPage.allHistoryKey));
      expect(find.text('Newest first'), findsOneWidget);
      for (final g in history.take(V3SavingsPage.historyMonthsOnPage)) {
        expect(find.byKey(V3SavingsPage.historyMonthKey(g.monthKey)), findsOneWidget);
        if (g.items.length > 1) {
          expect(find.text(g.formattedMonthTotal), findsOneWidget);
        }
      }
      expect(history.first.monthKey.compareTo(history[1].monthKey), greaterThan(0));
      expectTrailingArrow(tester, find.byKey(V3SavingsPage.allHistoryKey));
      await tester.tap(find.byKey(V3SavingsPage.allHistoryKey));
      await _expectStub(tester, 'History');
    });
  });

  testWidgets('Portfolio tab: kinds, sub lines, growth and kind tap (486:23678)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await withClock(Clock.fixed(f.now), () async {
      final c = await _pump(tester, f, size: const Size(393, 3000));
      await tester.tap(find.byKey(V3SavingsPage.portfolioTabKey));
      await tester.pumpAndSettle();
      final portfolio = c.read(v3PortfolioSummaryProvider);
      expect(find.text(portfolio.kindsWorthHeaderLabel), findsOneWidget);
      expect(find.text('By what you put in'), findsNothing);
      expect(find.byKey(V3SavingsPage.kindStripKey), findsOneWidget);
      final held = portfolio.holdings.where((h) => h.hasMoney).toList();
      for (final h in held) {
        expect(find.byKey(V3SavingsPage.kindRowKey(h.kindKey)), findsOneWidget);
        expect(find.text(v3HoldingSubLine(h)), findsOneWidget);
      }
      expect(find.text('Put in ₹2,20,000 · Groww'), findsOneWidget);
      expect(find.text('Put in ₹70,000 · 7.1% a year'), findsOneWidget);
      expect(find.text('Put in ₹57,000 · 7% a year · SBI'), findsOneWidget);
      expect(find.text('+₹22,500 · +10%'), findsOneWidget);
      expect(find.text('−₹3,000 · −6%'), findsOneWidget);
      expect(find.text('Add a photo'), findsNothing);

      await tester.tap(find.byKey(V3SavingsPage.kindRowKey('mutual_funds')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SavingKindPage.pageKey), findsOneWidget);
      Navigator.of(tester.element(find.byKey(V3SavingKindPage.pageKey))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(V3SavingsPage.goalsTabKey));
      await tester.pumpAndSettle();
      expect(find.text('By what you put in'), findsOneWidget);
    });
  });

  testWidgets('Missed saving on top uses the frame 3 layout (486:25090)',
      (tester) async {
    final f = V3SavingsFixtures.missedPayment();
    await withClock(Clock.fixed(f.now), () async {
      final c = await _pump(tester, f, size: const Size(393, 2200));
      final missed = c.read(v3ComingUpSummaryProvider).missedThisMonthItems.first;
      expect(find.byKey(V3SavingsPage.missedCardKey), findsOneWidget);
      expect(
        find.text('Missed ${_full(missed.amount)} for ${missed.goalName}'),
        findsOneWidget,
      );
      expect(
        find.text('Due ${missed.formattedDate}. Put it in now, or skip this month.'),
        findsOneWidget,
      );
      expect(find.text('SAVED TOGETHER'), findsOneWidget);
      expect(find.text('NOW'), findsOneWidget);
      expect(find.text('INVESTED'), findsOneWidget);
      expect(find.text('WHO PUT IT IN'), findsOneWidget);
      final who = c.read(v3SavingWhoPutInProvider);
      expect(find.text(_full(who.youAmount)), findsOneWidget);
      expect(find.text('${who.youSharePct}%'), findsOneWidget);
      expect(who.youSharePct + who.ancySharePct, 100);
      // Frame 1 sections are not on this layout.
      expect(find.byKey(V3SavingsPage.savedFromPayKey), findsNothing);
      expect(find.byKey(V3SavingsPage.worthCardKey), findsNothing);
      expect(find.byKey(V3SavingsPage.emergencyFundKey), findsNothing);
      // Ring goal cards.
      for (final g in c.read(v3ActiveGoalsMathsProvider)) {
        expect(find.byKey(V3SavingsPage.goalRingKey(g.id)), findsOneWidget);
        expect(find.byKey(V3SavingsPage.goalPhotoSlotKey(g.id)), findsNothing);
      }
      // Next month's swipe cards with the month total.
      final comingUp = c.read(v3ComingUpSummaryProvider);
      expect(comingUp.isNextMonthCardMode, isTrue);
      expect(find.byKey(V3SavingsPage.comingUpCardsKey), findsOneWidget);
      expect(find.text(comingUp.nextMonthHeaderTotalLabel!), findsOneWidget);
      expect(find.byKey(V3SavingsPage.allHistoryKey), findsOneWidget);

      await tester.tap(find.byKey(V3SavingsPage.missedPutItInKey));
      await _expectSheet(tester, V3DidYouPutItInSheet.sheetKey);
      // "Skip this month" writes (covered in v3_put_in_and_values_test.dart).
    });
  });

  testWidgets('Raise writes through the raise rule only on tap; Keep writes nothing',
      (tester) async {
    final f = V3SavingsFixtures.today();
    final repo = _RecordingRepo();
    await withClock(Clock.fixed(f.now), () async {
      final c = await _pump(
        tester,
        f,
        size: const Size(393, 1400),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
      );
      expect(repo.raised, isEmpty);
      final ef = c.read(v3EmergencyFundSummaryProvider)!;
      await tester.tap(find.byKey(V3SavingsPage.keepGoalButtonKey));
      await tester.pump();
      expect(repo.raised, isEmpty);
      await tester.pump(const Duration(seconds: 4));
      await tester.tap(find.byKey(V3SavingsPage.raiseGoalButtonKey));
      await tester.pump();
      expect(repo.raised, hasLength(1));
      expect(repo.raised.single.goalId, ef.goal.id);
      expect(repo.raised.single.target, ef.sizedForYou);
      await tester.pump(const Duration(seconds: 4));
    });
  });

  testWidgets('Day one: copy, three steps and their flows (486:35875)',
      (tester) async {
    final f = V3SavingsFixtures.dayOne();
    await withClock(Clock.fixed(f.now), () async {
      await _pump(tester, f);
      expect(find.byKey(V3SavingsPage.dayOneBodyKey), findsOneWidget);
      expect(find.text('Watch it grow'), findsOneWidget);
      expect(
        find.text('Bring in what you have, then the SIPs that keep it going.'),
        findsOneWidget,
      );
      expect(find.text('START HERE'), findsOneWidget);
      for (final s in [1, 2, 3]) {
        expect(find.byKey(V3SavingsPage.dayOneStepKey(s)), findsOneWidget);
      }
      expect(find.byKey(V3SavingsPage.headerAddButtonKey), findsNothing);
      await tester.tap(find.byKey(V3SavingsPage.dayOneStepKey(1)));
      await tester.pumpAndSettle();
      expect(find.byType(V3BringInSheet), findsOneWidget);
      expect(find.text('What do you already have?'), findsOneWidget);
      Navigator.of(tester.element(find.byType(V3BringInSheet))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3SavingsPage.dayOneStepKey(3)));
      await tester.pumpAndSettle();
      expect(find.byType(V3GoalSheet), findsOneWidget);
    });
  });

  testWidgets('Empty goals tab shows only "+ New goal"; one goal; fifteen goals',
      (tester) async {
    final base = V3SavingsFixtures.today();
    for (final count in [0, 1, 15]) {
      final f = _withGoals(base, count);
      await withClock(Clock.fixed(f.now), () async {
        await _pump(tester, f, size: const Size(393, 900));
        if (count == 0) {
          expect(find.text('0 goals'), findsNothing);
        } else {
          expect(
            find.text('$count ${count == 1 ? 'goal' : 'goals'}'),
            findsOneWidget,
          );
        }
        await _scrollTo(tester, find.byKey(V3SavingsPage.newGoalTileKey));
        expect(find.byKey(V3SavingsPage.newGoalTileKey), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('400 history rows and 80 kinds build lazily and scroll',
      (tester) async {
    final f = _withManyRows(V3SavingsFixtures.today());
    await withClock(Clock.fixed(f.now), () async {
      await _pump(tester, f, tab: V3SavingsTab.portfolio);
      // Lazy: only a handful of kind rows are built at once.
      expect(
        find.byWidgetPredicate(
          (w) => w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('v3_savings_kind_custom_'),
          skipOffstage: false,
        ).evaluate().length,
        lessThan(40),
      );
      await _scrollTo(
        tester,
        find.byKey(V3SavingsPage.allHistoryKey),
        delta: 1500,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3SavingsPage.allHistoryKey), findsOneWidget);
    });
  });

  testWidgets('Five states as fixtures (rule 5)', (tester) async {
    for (final f in V3SavingsFixtures.allFiveStates()) {
      await withClock(Clock.fixed(f.now), () async {
        final c = await _pump(tester, f);
        final missed = c.read(v3ComingUpSummaryProvider).missedThisMonthItems;
        switch (f.scenario) {
          case V3SavingsScenario.dayOne:
            expect(find.byKey(V3SavingsPage.dayOneBodyKey), findsOneWidget);
          case V3SavingsScenario.missedPayment:
            expect(find.byKey(V3SavingsPage.missedCardKey), findsOneWidget);
          default:
            expect(find.byKey(V3SavingsPage.dayOneBodyKey), findsNothing);
            expect(
              find.byKey(V3SavingsPage.missedCardKey),
              missed.isEmpty ? findsNothing : findsOneWidget,
            );
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('Text at 200% wraps at 320 with no overflow', (tester) async {
    for (final f in [
      V3SavingsFixtures.today(),
      V3SavingsFixtures.missedPayment(),
      V3SavingsFixtures.dayOne(),
    ]) {
      await withClock(Clock.fixed(f.now), () async {
        await _pump(tester, f, size: const Size(320, 6000), textScale: 2.0);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('Screen reader order: hero, chart, emergency fund, tabs, lists',
      (tester) async {
    final handle = tester.ensureSemantics();
    final f = V3SavingsFixtures.today();
    await withClock(Clock.fixed(f.now), () async {
      final c = await _pump(tester, f, size: const Size(393, 3000));
      final pay = c.read(v3CurrentMonthSavedFromPayProvider);
      final labels = _traversalLabels(
        tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
      );
      int at(bool Function(String) test) => labels.indexWhere(test);
      final hero = at((l) => l.contains(_full(pay.savedAmount)));
      final chart = at((l) => l.contains('At this pace'));
      final ef = at((l) => l.startsWith('Emergency fund ₹'));
      final tabs = at((l) => l == 'Goals');
      final coming = at((l) => l.startsWith('₹') && l.contains(' for '));
      final history = at((l) => l == 'History');
      expect(hero, greaterThanOrEqualTo(0));
      expect(chart, greaterThan(hero));
      expect(ef, greaterThan(chart));
      expect(tabs, greaterThan(ef));
      expect(coming, greaterThan(tabs));
      expect(history, greaterThan(coming));
    });
    handle.dispose();
  });
}
