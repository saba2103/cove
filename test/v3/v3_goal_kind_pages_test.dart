import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/widgets/v3_widgets.dart'
    show V3ConfirmPopup, V3ItemSheet;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'arrow_audit.dart';
import 'saving_sheet_harness.dart';

class _RecordingRepo extends Fake implements SavingsRepository {
  final List<({String id, String? name, num? target})> edits = [];
  final List<String> closed = [];
  int undos = 0;

  @override
  Future<SavingMutationResult> editGoal({
    required String id,
    String? homeId,
    String? actorId,
    String? name,
    num? targetAmount,
    String? targetMonth,
    bool clearTargetMonth = false,
    SavingPutInBy? putInBy,
    bool? isEmergencyFund,
    String? startedOn,
    String? note,
    bool clearNote = false,
    DateTime? nowOverride,
  }) async {
    edits.add((id: id, name: name, target: targetAmount));
    return SavingMutationResult(id: id, onUndo: () async => undos++);
  }

  @override
  Future<SavingMutationResult> closeGoal({
    required String id,
    String? homeId,
    String? actorId,
    String? reachedOn,
    String? usedOn,
    DateTime? closedAt,
    bool closeGoalNow = true,
    num? reachedPutInAmount,
    DateTime? nowOverride,
  }) async {
    closed.add(id);
    return SavingMutationResult(id: id, onUndo: () async => undos++);
  }
}

const _gift = V3SavingsFixture.giftGoalId;

Future<ProviderContainer> _pump(
  WidgetTester tester,
  V3SavingsFixture fixture,
  Widget page, {
  double height = 1800,
  double width = 393,
  double textScale = 1.0,
  List<Override> extra = const [],
}) async {
  await loadV3GoldenAssets(tester);
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view
    ..physicalSize = Size(width, height)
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
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byWidget(page)));
}

// V3.14e: the goal and the holding open as tall item sheets.
Widget _goal(String id) => goalSheetHost(id);
Widget _kind(String key) => holdingSheetHost(key);

String _full(num v) => formatSavingFullAmount(v.toDouble());

Future<void> _expectSheet(WidgetTester tester, Key sheetKey) async {
  await tester.pumpAndSettle();
  expect(find.byKey(sheetKey), findsOneWidget);
  Navigator.of(tester.element(find.byKey(sheetKey))).pop();
  await tester.pumpAndSettle();
}

/// V3.16e: All history opens the History page.
Future<void> _expectHistoryPage(WidgetTester tester) async {
  await tester.pumpAndSettle();
  expect(find.byKey(V3SavingsHistoryPage.pageKey), findsOneWidget);
  Navigator.of(tester.element(find.byKey(V3SavingsHistoryPage.pageKey))).pop();
  await tester.pumpAndSettle();
}

V3SavingsFixture _copy(
  V3SavingsFixture f, {
  List<LocalSavingGoal>? goals,
  List<LocalSavingEntry>? entries,
  List<LocalSavingValue>? values,
  List<LocalSavingPlan>? plans,
}) =>
    V3SavingsFixture(
      scenario: f.scenario,
      accountBase: f.accountBase,
      kindRows: f.kindRows,
      goals: goals ?? f.goals,
      plans: plans ?? f.plans,
      entries: entries ?? f.entries,
      values: values ?? f.values,
      subscriptions: f.subscriptions,
      payments: f.payments,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3SavingCelebrationActedNotifier.resetTestState();
  });

  group('Goal page', () {
    testWidgets('on track (486:24469): numbers equal V3.6b', (tester) async {
      final f = V3SavingsFixtures.today();
      final c = await _pump(tester, f, _goal(_gift));
      final m = c.read(v3GoalMathsByIdProvider(_gift))!;

      expect(find.text('Amma & Appa’s gift'), findsOneWidget);
      expect(find.text('Gold SIP'), findsOneWidget);
      expect(find.byKey(V3GoalView.editKey), findsOneWidget);
      expect(find.text('PUT IN SO FAR'), findsOneWidget);
      // V3.16h: the ring says the share and the target.
      expect(find.text('${m.percentThere}% THERE'), findsNothing);
      expect(find.byKey(V3GoalView.ringKey), findsOneWidget);
      expect(find.text('${m.percentThere}%'), findsOneWidget);
      expect(m.percentThere, 69);
      expect(m.putIn, 27500);
      expect(find.text('Of ${_full(m.targetAmount)}.'), findsNothing);
      expect(find.text('of ₹40K', findRichText: true), findsOneWidget);
      expect(find.text('APR 2026'), findsOneWidget);
      expect(find.text('JAN 2027'), findsOneWidget);
      expect(find.text('LEFT TO PUT IN'), findsOneWidget);
      expect(find.text(_full(m.leftToPutIn)), findsOneWidget);
      expect(find.text('4 more months'), findsOneWidget);
      expect(find.text('EVERY MONTH'), findsOneWidget);
      expect(find.text('On the 25th, by you'), findsOneWidget);

      expect(find.text('In 4 days'), findsOneWidget);
      expect(find.text('Sun 25 Oct'), findsOneWidget);
      expect(find.text('Reminder that morning'), findsOneWidget);
      expect(find.byKey(V3GoalView.missedCardKey), findsNothing);
      expect(find.byKey(V3GoalView.reachedCardKey), findsNothing);

      final strip = m.monthStrip!;
      expect(find.text(strip.countLabel), findsOneWidget);
      expect(strip.countLabel, '5 of 9 in');
      expect(find.text(strip.footerLine!), findsOneWidget);
      for (final label in ['MAY', 'SEP', 'OCT', 'JAN']) {
        expect(find.text(label), findsOneWidget);
      }

      expect(find.text('10 Apr'), findsOneWidget);
      expect(find.text('One-time · You'), findsOneWidget);
      expect(find.text('Put in'), findsOneWidget);

      // V3.14e, change 27: read only, empty reads "Not added".
      expect(find.text('Edit anytime'), findsNothing);
      expect(find.text('Gold'), findsOneWidget);
      expect(find.text('Not added'), findsOneWidget);
      expect(find.text('Bank ··7781, by you'), findsOneWidget);
      expect(find.text('Ancy'), findsOneWidget);
      expect(find.text('On the day, 9 AM'), findsOneWidget);
      expect(find.text('Used the money? Close the goal'), findsOneWidget);

      // V3.10b arrow audit: the frame's arrow, as an icon.
      for (final key in [
        V3GoalView.tickLinkKey,
        V3GoalView.allHistoryKey,
        V3GoalView.closeLinkKey,
      ]) {
        await tester.ensureVisible(find.byKey(key));
        expectTrailingArrow(tester, find.byKey(key));
      }

      // The tick link opens Did you put it in (V3.6f).
      await tester.tap(find.byKey(V3GoalView.tickLinkKey));
      await _expectSheet(tester, V3DidYouPutItInSheet.sheetKey);
      await tester.tap(find.byKey(V3GoalView.allHistoryKey));
      await _expectHistoryPage(tester);
    });

    testWidgets('screen reader reads the month circles', (tester) async {
      final handle = tester.ensureSemantics();
      final f = V3SavingsFixtures.today();
      await _pump(tester, f, _goal(_gift));
      expect(find.bySemanticsLabel('May, put in'), findsOneWidget);
      expect(find.bySemanticsLabel('Oct, now'), findsOneWidget);
      expect(find.bySemanticsLabel('Jan, ahead'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('missed a month (486:24632)', (tester) async {
      final handle = tester.ensureSemantics();
      final f = V3SavingsFixtures.missedPayment();
      final c = await _pump(tester, f, _goal(_gift));
      final m = c.read(v3GoalMathsByIdProvider(_gift))!;

      expect(find.byKey(V3GoalView.missedCardKey), findsOneWidget);
      expect(find.text('Missed ₹4,000 for October'), findsOneWidget);
      expect(
        find.text('Due Sun 25 Oct. Put it in now, or skip this month.'),
        findsOneWidget,
      );
      expect(m.behindLabel, '1 behind');
      expect(m.doneByLabel, 'Done by Feb 2027');
      expect(find.text('1 behind · Done by Feb 2027.'), findsOneWidget);
      expect(find.text('FEB 2027'), findsOneWidget);
      expect(find.text('5 more months'), findsOneWidget);
      expect(find.text('In 30 days'), findsOneWidget);
      expect(find.text('Wed 25 Nov'), findsOneWidget);
      expect(find.byKey(V3GoalView.tickLinkKey), findsNothing);
      expect(find.text(m.monthStrip!.countLabel), findsOneWidget);
      expect(find.text(m.catchUp!.line), findsOneWidget);
      expect(find.bySemanticsLabel('Oct, missed'), findsOneWidget);
      expect(find.bySemanticsLabel('Nov, now'), findsOneWidget);
      handle.dispose();

      await tester.tap(find.byKey(V3SavingsPage.missedPutItInKey));
      await _expectSheet(tester, V3DidYouPutItInSheet.sheetKey);
    });

    testWidgets('reached (486:24808)', (tester) async {
      final f = V3SavingsFixtures.oneGoalReached();
      final c = await _pump(tester, f, _goal(_gift));
      final m = c.read(v3GoalMathsByIdProvider(_gift))!;

      expect(find.text('Bought the gift?'), findsOneWidget);
      expect(
        find.text(
          'Mark it used. Cove closes the goal and takes ₹40,000 out of Savings.',
        ),
        findsOneWidget,
      );
      expect(find.text('PUT IN'), findsOneWidget);
      expect(find.text('GOAL REACHED'), findsOneWidget);
      expect(find.text('You did it. The gift is ready.'), findsOneWidget);
      expect(find.text('YOU PUT IN'), findsOneWidget);
      expect(find.text('ANCY PUT IN'), findsOneWidget);
      // You put in ₹7,500: once in the stat, once on the 10 Apr row.
      expect(find.text(_full(m.whoPutIn.youAmount)), findsNWidgets(2));
      expect(find.text(_full(m.whoPutIn.ancyAmount)), findsOneWidget);
      expect(find.text('${m.whoPutIn.youSharePct}%'), findsOneWidget);
      expect(find.text('${m.whoPutIn.ancySharePct}%'), findsOneWidget);
      expect(m.whoPutIn.youSharePct, 19);
      expect(find.text('9 of 9 in'), findsOneWidget);
      expect(find.text('Every month in. January needed just ₹500.'), findsOneWidget);
      expect(find.byKey(V3GoalView.nextKey), findsNothing);
      expect(find.byKey(V3GoalView.closeLinkKey), findsNothing);

      // V3.6h: Keep it saved writes nothing and takes the card away.
      await tester.tap(find.byKey(V3GoalView.keepSavedKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3GoalView.reachedCardKey), findsNothing);
    });

    test('reached wording: gift only for gift goals', () {
      expect(formatGoalReachedLine('Amma & Appa’s gift'),
          'You did it. The gift is ready.');
      expect(formatGoalReachedCardTitle('Amma & Appa’s gift'), 'Bought the gift?');
      expect(formatGoalReachedLine('Goa trip'), 'You did it.');
      expect(formatGoalReachedCardTitle('Goa trip'), 'Used the money?');
      expect(formatGoalRemindMeValue(0), 'On the day, 9 AM');
      expect(formatGoalRemindMeValue(null), 'No reminder');
    });

    testWidgets('no SIP and no date: Add a saving, no month strip',
        (tester) async {
      final base = V3SavingsFixtures.goalsOnly();
      final f = _copy(
        base,
        goals: [
          for (final g in base.goals)
            g.id == V3SavingsFixture.goaGoalId
                ? g.copyWith(targetMonth: const Value<String?>(null))
                : g,
        ],
      );
      await _pump(tester, f, _goal(V3SavingsFixture.goaGoalId));
      expect(find.text('PUT IN SO FAR'), findsOneWidget);
      expect(find.byKey(V3GoalView.monthByMonthKey), findsNothing);
      expect(find.byKey(V3GoalView.nextKey), findsNothing);
      expect(find.text('EVERY MONTH'), findsNothing);
      expect(find.byKey(V3GoalView.addSavingKey), findsOneWidget);
      await tester.tap(find.byKey(V3GoalView.addSavingKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SavingSheet.sheetKey), findsOneWidget);
    });

    testWidgets('emergency fund: the Sized for you line', (tester) async {
      final f = V3SavingsFixtures.today();
      final c = await _pump(tester, f, _goal(V3SavingsFixture.emergencyGoalId));
      final ef = c.read(v3EmergencyFundSummaryProvider)!;
      expect(find.byKey(V3GoalView.sizedForYouKey), findsOneWidget);
      expect(find.text('SIZED FOR YOU'), findsOneWidget);
      expect(find.text(ef.explanationLine!), findsOneWidget);
    });

    testWidgets('closed goal is read only', (tester) async {
      final base = V3SavingsFixtures.oneGoalReached();
      final f = _copy(
        base,
        goals: [
          for (final g in base.goals)
            g.id == _gift
                ? g.copyWith(
                    usedOn: const Value<String?>('2027-01-25'),
                    closedAt: Value<DateTime?>(DateTime.utc(2027, 1, 25, 10)),
                  )
                : g,
        ],
      );
      await _pump(tester, f, _goal(_gift));
      expect(find.text('Used on 25 Jan 2027.'), findsOneWidget);
      expect(find.byKey(V3GoalView.editKey), findsNothing);
      expect(find.byKey(V3GoalView.reachedCardKey), findsNothing);
      expect(find.byKey(V3GoalView.closeLinkKey), findsNothing);
      expect(find.text('Edit anytime'), findsNothing);
      await tester.ensureVisible(find.byKey(V3GoalView.detailRowKey('Goal')));
      await tester.tap(find.byKey(V3GoalView.detailRowKey('Goal')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3GoalSheet.sheetKey), findsNothing);
    });

    testWidgets('Edit round trip writes the goal and toasts', (tester) async {
      final repo = _RecordingRepo();
      final f = V3SavingsFixtures.today();
      await _pump(
        tester,
        f,
        _goal(_gift),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
      );
      // V3.14e: the pencil turns the same sheet into Edit goal.
      await tester.tap(find.byKey(V3GoalView.editKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3GoalSheet.sheetKey), findsOneWidget);
      expect(find.byKey(V3GoalSheet.saveButtonKey), findsNothing);
      expect(find.text('What you’ve saved so far stays.'), findsOneWidget);
      await tester.enterText(find.byKey(V3GoalSheet.nameInputKey), 'Amma’s gift');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ItemSheet.saveKey));
      await tester.pumpAndSettle();
      expect(repo.edits, hasLength(1));
      expect(repo.edits.single.id, _gift);
      expect(repo.edits.single.name, 'Amma’s gift');
      expect(repo.edits.single.target, 40000);
      expect(find.text('Saved changes'), findsOneWidget);
      expect(find.byKey(V3GoalView.pageKey), findsOneWidget);

      // Change 27: Details rows are read only.
      await tester.ensureVisible(
        find.byKey(V3GoalView.detailRowKey('Category')),
      );
      await tester.tap(find.byKey(V3GoalView.detailRowKey('Category')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SavingSheet.sheetKey), findsNothing);
    });

    testWidgets('Close the goal confirms, closes and offers Undo',
        (tester) async {
      final repo = _RecordingRepo();
      final f = V3SavingsFixtures.today();
      await _pump(
        tester,
        f,
        _goal(_gift),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
      );
      await tester.tap(find.byKey(V3GoalView.closeLinkKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3ConfirmPopup), findsOneWidget);
      expect(find.text('CLOSE THIS GOAL?'), findsOneWidget);
      // V3.14b: the frame's line with the real amount.
      expect(
        find.textContaining(
          RegExp(r'^₹[\d,]+ stays in Savings\.$'),
          findRichText: true,
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(V3CloseGoalConfirmSheet.keepKey));
      await tester.pumpAndSettle();
      expect(repo.closed, isEmpty);

      await tester.tap(find.byKey(V3GoalView.closeLinkKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3CloseGoalConfirmSheet.confirmKey));
      await tester.pumpAndSettle();
      expect(repo.closed, [_gift]);
      expect(find.text('Goal closed'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(repo.undos, 1);
    });

    testWidgets('60-month goal scrolls the strip and keeps now in view',
        (tester) async {
      final base = V3SavingsFixtures.today();
      final f = _copy(
        base,
        goals: [
          for (final g in base.goals)
            g.id == _gift
                ? g.copyWith(
                    targetAmount: 260000,
                    targetMonth: const Value<String?>(null),
                  )
                : g,
        ],
      );
      final c = await _pump(tester, f, _goal(_gift));
      final strip = c.read(v3GoalMathsByIdProvider(_gift))!.monthStrip!;
      expect(strip.circles.length, greaterThanOrEqualTo(60));
      expect(find.byKey(V3GoalMonthCircles.circleKey('2026-10')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('text at 200% lays out without overflow', (tester) async {
      for (final f in [
        V3SavingsFixtures.today(),
        V3SavingsFixtures.missedPayment(),
        V3SavingsFixtures.oneGoalReached(),
      ]) {
        await _pump(tester, f, _goal(_gift), height: 3600, textScale: 2.0);
        expect(tester.takeException(), isNull);
        expect(find.text('Month by month'), findsOneWidget);
      }
    });
  });

  testWidgets('Rule 5: goal and kind pages in all five household states',
      (tester) async {
    for (final f in V3SavingsFixtures.allFiveStates()) {
      await _pump(tester, f, _goal(_gift));
      expect(tester.takeException(), isNull, reason: f.scenario.name);
      expect(find.byKey(V3GoalView.pageKey), findsOneWidget);
      final hasGoal = f.goals.any((g) => g.id == _gift);
      expect(find.byKey(V3GoalView.heroKey),
          hasGoal ? findsOneWidget : findsNothing,
          reason: f.scenario.name);
      await _pump(tester, f, _kind('mutual_funds'));
      expect(tester.takeException(), isNull, reason: f.scenario.name);
      expect(find.text('Mutual funds'), findsOneWidget);
    }
  });

  group('Kind page', () {
    testWidgets('typed kind, Mutual funds (486:24978): numbers equal V3.6b',
        (tester) async {
      final f = V3SavingsFixtures.today();
      final c = await _pump(tester, f, _kind('mutual_funds'));
      final h = c.read(v3HoldingForKindProvider('mutual_funds'));
      expect(find.text('Mutual funds'), findsOneWidget);
      expect(find.text('WORTH NOW'), findsOneWidget);
      expect(h.worthNow, 242500);
      expect(h.putIn, 220000);
      expect(find.text('PUT IN'), findsOneWidget);
      expect(find.text(_full(h.putIn)), findsOneWidget);
      expect(find.text('+₹22,500 · +10% grew'), findsOneWidget);
      // Typed on 1 Oct, 20 days ago: not older than a month, so no card.
      expect(find.byKey(V3HoldingView.valuesCardKey), findsNothing);

      expect(find.text('Coming up'), findsOneWidget);
      expect(find.text('2 SIPs'), findsOneWidget);
      expect(find.text('Sun 25 Oct · Emergency fund · Auto'), findsOneWidget);
      expect(find.text('Wed 25 Nov · Goa trip · first one'), findsOneWidget);

      final history = c.read(v3SavingHistoryGroupsForKindProvider('mutual_funds'));
      for (final g in history.take(V3HoldingView.historyMonthsOnPage)) {
        expect(find.byKey(V3HoldingView.historyMonthKey(g.monthKey)),
            findsOneWidget);
      }
      expect(find.text('SEPTEMBER'), findsOneWidget);
      expect(find.text('₹35,000'), findsOneWidget);
      expect(find.text('9 Jul · One-time · Ancy'), findsOneWidget);
      await tester.ensureVisible(find.byKey(V3HoldingView.allHistoryKey));
      expectTrailingArrow(tester, find.byKey(V3HoldingView.allHistoryKey));
      await tester.tap(find.byKey(V3HoldingView.allHistoryKey));
      await _expectHistoryPage(tester);
    });

    testWidgets('typed value older than a month shows the Values card',
        (tester) async {
      final base = V3SavingsFixtures.today();
      final f = _copy(
        base,
        values: [for (final v in base.values) v.copyWith(asOn: '2026-09-01')],
      );
      await _pump(tester, f, _kind('mutual_funds'));
      expect(find.byKey(V3HoldingView.valuesCardKey), findsOneWidget);
      expect(find.text('Values from 1 Sep'), findsOneWidget);
      expect(
        find.text('Markets moved since. Update to see today’s worth.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(V3HoldingView.updateKey));
      await _expectSheet(tester, V3UpdateValuesSheet.sheetKey);
    });

    testWidgets('rate kind, PPF: worked out from the rate', (tester) async {
      final f = V3SavingsFixtures.today();
      final c = await _pump(tester, f, _kind('ppf'));
      final h = c.read(v3HoldingForKindProvider('ppf'));
      expect(find.text('Cove works this out from the 7.1% rate.'), findsOneWidget);
      expect(find.byKey(V3HoldingView.valuesCardKey), findsNothing);
      expect(find.text(_full(h.putIn)), findsOneWidget);
    });

    testWidgets('empty kind: Add a saving', (tester) async {
      final f = V3SavingsFixtures.goalsOnly();
      await _pump(tester, f, _kind('silver'));
      expect(find.text('Silver'), findsOneWidget);
      expect(find.byKey(V3HoldingView.addSavingKey), findsOneWidget);
      expect(find.text('Coming up'), findsNothing);
      expect(find.text('History'), findsNothing);
      await tester.tap(find.byKey(V3HoldingView.addSavingKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SavingSheet.sheetKey), findsOneWidget);
    });

    testWidgets('a kind with 300 entries keeps the page short', (tester) async {
      final base = V3SavingsFixtures.today();
      final template = base.entries.firstWhere(
        (e) => e.kindKey == 'mutual_funds' && e.source == 'one_time',
      );
      final many = [
        for (var i = 0; i < 300; i++)
          template.copyWith(
            id: 'many_$i',
            onDate:
                '2026-${(1 + i % 9).toString().padLeft(2, '0')}-${(1 + i % 28).toString().padLeft(2, '0')}',
          ),
      ];
      final f = _copy(base, entries: [...base.entries, ...many]);
      final sw = Stopwatch()..start();
      await _pump(tester, f, _kind('mutual_funds'), height: 4000);
      sw.stop();
      expect(tester.takeException(), isNull);
      final rows = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('v3_kind_history_row_'),
      );
      expect(rows.evaluate().length,
          lessThanOrEqualTo(V3HoldingView.historyRowsOnPage));
      expect(sw.elapsedMilliseconds, lessThan(5000));
    });

    testWidgets('text at 200% lays out without overflow', (tester) async {
      await _pump(tester, V3SavingsFixtures.today(), _kind('mutual_funds'),
          height: 3600, textScale: 2.0);
      expect(tester.takeException(), isNull);
    });
  });
}
