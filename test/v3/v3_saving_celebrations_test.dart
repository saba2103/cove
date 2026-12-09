import 'package:cove/core/utils/cove_currency_formatter.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/widgets/v3_celebration_queue.dart';
import 'package:cove/v3/widgets/v3_widgets.dart' show V3ToastHost;
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show DebugSemanticsDumpOrder, SemanticsNode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'saving_sheet_harness.dart';

// ── Fakes ──────────────────────────────────────────────────────────────────

class _RecordingRepo extends Fake implements SavingsRepository {
  final List<({String id, num? amount})> used = [];
  final List<({String id, num target})> raised = [];
  final List<({String id, String? reachedOn, num? amount})> reached = [];
  int undos = 0;

  @override
  Future<SavingGoalUsedResult> markGoalUsed({
    required String id,
    String? usedEntryId,
    String? homeId,
    String? actorId,
    num? amount,
    String? usedOn,
    String? kindKey,
    String? heldWith,
    SavingPutInBy? putInBy,
    String? note,
    DateTime? nowOverride,
  }) async {
    used.add((id: id, amount: amount));
    return SavingGoalUsedResult(
      goalId: id,
      usedEntryId: 'used_1',
      usedAmount: (amount ?? 0).toDouble(),
      onUndo: () async => undos++,
    );
  }

  @override
  Future<SavingMutationResult> raiseEmergencyFundGoal({
    required String goalId,
    required num newTargetAmount,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) async {
    raised.add((id: goalId, target: newTargetAmount));
    return SavingMutationResult(id: goalId, onUndo: () async => undos++);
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
    reached.add((id: id, reachedOn: reachedOn, amount: reachedPutInAmount));
    return SavingMutationResult(id: id, onUndo: () async => undos++);
  }
}

/// One phone with its own database; what it emits is kept for the relay.
class _Phone {
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final String actor;
  final List<({String type, Map<String, dynamic> payload})> outbox = [];
  late final SavingsRepository repo = SavingsRepository(
    db: db,
    resolveHomeId: () => 'home_1',
    resolveActorId: () => actor,
    emitSyncEvent:
        ({
          required String eventType,
          required Map<String, dynamic> payload,
          String? targetHomeId,
        }) async => outbox.add((type: eventType, payload: payload)),
  );

  _Phone(this.actor);

  Future<void> seed() => db
      .into(db.localHomes)
      .insertOnConflictUpdate(
        LocalHomesCompanion.insert(
          id: 'home_1',
          name: 'Our Cove',
          currency: const Value('INR'),
          monthlyBudget: const Value(50000.0),
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: 'user_saba',
        ),
      );

  /// Sends everything not yet sent to [other], as the relay would.
  Future<void> relayTo(_Phone other, {int from = 0}) async {
    final store = LocalStateStoreImpl(other.db);
    for (final e in outbox.skip(from)) {
      final ts =
          DateTime.tryParse('${e.payload['updated_at']}')?.toUtc() ??
          DateTime.utc(2026, 10, 25, 12);
      await store.applyEvent(
        homeId: 'home_1',
        eventType: e.type,
        payload: e.payload,
        timestamp: ts,
        authorId: actor,
      );
    }
  }

  Future<V3GoalMaths> goal(String id, DateTime now) async => computeGoalMaths(
    goal: (await db.getSavingGoalById(id))!,
    entries: await db.getSavingEntries('home_1'),
    sips: const [],
    payments: const [],
    now: now,
  );

  /// A one-time saving through V3.6a, then the V3.6h trigger, as the sheet
  /// does it.
  Future<SavingMutationResult?> putIn(
    String goalId,
    num amount,
    DateTime now,
  ) async {
    final before = await goal(goalId, now);
    await repo.addOneTimeSaving(
      kindKey: 'gold',
      heldWith: '',
      amount: amount,
      onDate: formatSavingDateKey(now),
      goalRef: goalId,
      putInBy: SavingPutInBy.you,
      nowOverride: now,
    );
    return recordSavingGoalCrossingFor(
      repo: repo,
      goal: await goal(goalId, now),
      beforePaise: before.putInPaise,
      afterPaise: before.putInPaise + savingAmountInPaise(amount),
      now: now,
    );
  }
}

// ── Helpers ────────────────────────────────────────────────────────────────

V3SavingCelebrationData _data(V3SavingsFixture f, String goalId) {
  final c = ProviderContainer(overrides: f.providerOverrides());
  addTearDown(c.dispose);
  return c.read(v3SavingCelebrationForGoalProvider(goalId))!;
}

V3SavingsFixture _withGoals(V3SavingsFixture b, List<LocalSavingGoal> goals) =>
    V3SavingsFixture(
      scenario: b.scenario,
      accountBase: b.accountBase,
      kindRows: b.kindRows,
      goals: goals,
      plans: b.plans,
      entries: b.entries,
      values: b.values,
      subscriptions: b.subscriptions,
      payments: b.payments,
    );

/// Hosts a page that presents the celebration on demand.
class _Host extends StatelessWidget {
  final String goalId;
  const _Host(this.goalId);

  @override
  Widget build(BuildContext context) => V3ToastHost(
    child: Scaffold(
      body: Center(
        child: Builder(
          builder: (ctx) => TextButton(
            key: const ValueKey<String>('present'),
            onPressed: () => V3SavingCelebrations.present(ctx, goalId: goalId),
            child: const Text('present'),
          ),
        ),
      ),
    ),
  );
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  V3SavingsFixture f,
  Widget home, {
  double width = 393,
  double height = 900,
  double textScale = 1.0,
  bool reduceMotion = true,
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
      overrides: [...f.providerOverrides(), ...extra],
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(Navigator)));
}

Future<void> _present(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('present')));
  await tester.pumpAndSettle();
}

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

const _gift = V3SavingsFixture.giftGoalId;
const _fund = V3SavingsFixture.emergencyGoalId;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3SavingCelebrationActedNotifier.resetTestState();
    V3SavingCrossings.resetTestState();
    V3CelebrationQueue.resetTestState();
  });

  group('V3.6h item 4: the trigger rule', () {
    const target = 4000000; // ₹40,000 in paise

    test('crosses exactly at the amount and above it, never below', () {
      expect(
        savingGoalCrossesLine(
          targetPaise: target,
          beforePaise: 3950000,
          afterPaise: 3999900,
        ),
        isFalse,
        reason: 'below the amount',
      );
      expect(
        savingGoalCrossesLine(
          targetPaise: target,
          beforePaise: 3950000,
          afterPaise: target,
        ),
        isTrue,
        reason: 'exactly at the amount',
      );
      expect(
        savingGoalCrossesLine(
          targetPaise: target,
          beforePaise: 3950000,
          afterPaise: 4500000,
        ),
        isTrue,
        reason: 'above the amount',
      );
    });

    test('never twice, never for a closed goal or one already past it', () {
      expect(
        savingGoalCrossesLine(
          targetPaise: target,
          beforePaise: target,
          afterPaise: 4100000,
        ),
        isFalse,
      );
      expect(
        savingGoalCrossesLine(
          targetPaise: target,
          beforePaise: 0,
          afterPaise: target,
          alreadyShown: true,
        ),
        isFalse,
      );
      expect(
        savingGoalCrossesLine(
          targetPaise: target,
          beforePaise: 0,
          afterPaise: target,
          isClosed: true,
        ),
        isFalse,
      );
      expect(
        savingGoalCrossesLine(targetPaise: 0, beforePaise: 0, afterPaise: 1),
        isFalse,
      );
    });

    test(
      'the shown-on record is written once through V3.6a and synced; a write below the line writes nothing',
      () async {
        final saba = _Phone('user_saba');
        addTearDown(saba.db.close);
        await saba.seed();
        final t0 = DateTime(2026, 10, 1, 9);
        await saba.repo.addGoal(
          id: 'goal_gift',
          name: 'Amma & Appa’s gift',
          targetAmount: 8000,
          startedOn: '2026-10-01',
          nowOverride: t0,
        );

        expect(
          await saba.putIn('goal_gift', 4000, DateTime(2026, 10, 5, 9)),
          isNull,
        );
        expect(
          (await saba.db.getSavingGoalById('goal_gift'))!.reachedOn,
          isNull,
        );
        expect(V3SavingCrossings.pendingGoalIds, isEmpty);

        final crossed = await saba.putIn(
          'goal_gift',
          4000,
          DateTime(2026, 10, 25, 9),
        );
        expect(crossed, isNotNull);
        final g = (await saba.db.getSavingGoalById('goal_gift'))!;
        expect(g.reachedOn, '2026-10-25');
        expect(g.closedAt, isNull, reason: 'reaching does not close the goal');
        expect(V3SavingCrossings.take(), ['goal_gift']);
        expect(
          saba.outbox.where((e) => e.type == 'saving_goal_reached'),
          hasLength(1),
        );

        // Above the line again: never twice.
        expect(
          await saba.putIn('goal_gift', 500, DateTime(2026, 10, 26, 9)),
          isNull,
        );
        expect(V3SavingCrossings.pendingGoalIds, isEmpty);
        expect(
          saba.outbox.where((e) => e.type == 'saving_goal_reached'),
          hasLength(1),
        );
      },
    );
  });

  group('V3.6h item 4: two phones', () {
    test(
      'offline phones each raise it once; once merged, neither raises it again',
      () async {
        final saba = _Phone('user_saba');
        final ancy = _Phone('user_ancy');
        addTearDown(saba.db.close);
        addTearDown(ancy.db.close);
        await saba.seed();
        await ancy.seed();
        await saba.repo.addGoal(
          id: 'goal_gift',
          name: 'Amma & Appa’s gift',
          targetAmount: 8000,
          startedOn: '2026-10-01',
          nowOverride: DateTime(2026, 10, 1, 9),
        );
        await saba.putIn('goal_gift', 4000, DateTime(2026, 10, 2, 9));
        await saba.relayTo(ancy);
        final synced = saba.outbox.length;

        // Both offline, both cross.
        expect(
          await saba.putIn('goal_gift', 4000, DateTime(2026, 10, 25, 9)),
          isNotNull,
        );
        expect(
          await ancy.putIn('goal_gift', 4000, DateTime(2026, 10, 25, 10)),
          isNotNull,
        );
        expect(V3SavingCrossings.take(), ['goal_gift']);

        // They merge.
        await saba.relayTo(ancy, from: synced);
        await ancy.relayTo(saba);
        for (final p in [saba, ancy]) {
          final g = (await p.db.getSavingGoalById('goal_gift'))!;
          expect(g.reachedOn, isNotNull);
          expect(g.closedAt, isNull);
        }

        // Neither raises it again.
        expect(
          await saba.putIn('goal_gift', 100, DateTime(2026, 10, 27, 9)),
          isNull,
        );
        expect(
          await ancy.putIn('goal_gift', 100, DateTime(2026, 10, 27, 9)),
          isNull,
        );
        expect(V3SavingCrossings.pendingGoalIds, isEmpty);
      },
    );

    test('the second phone that merges first sees it already shown', () async {
      final saba = _Phone('user_saba');
      final ancy = _Phone('user_ancy');
      addTearDown(saba.db.close);
      addTearDown(ancy.db.close);
      await saba.seed();
      await ancy.seed();
      await saba.repo.addGoal(
        id: 'goal_gift',
        name: 'Amma & Appa’s gift',
        targetAmount: 8000,
        startedOn: '2026-10-01',
        nowOverride: DateTime(2026, 10, 1, 9),
      );
      expect(
        await saba.putIn('goal_gift', 8000, DateTime(2026, 10, 25, 9)),
        isNotNull,
      );
      V3SavingCrossings.take();
      await saba.relayTo(ancy);

      // Ancy's own put in lands above a line Saba already crossed.
      expect(
        await ancy.putIn('goal_gift', 1000, DateTime(2026, 10, 25, 11)),
        isNull,
      );
      expect(V3SavingCrossings.pendingGoalIds, isEmpty);
      expect(
        ancy.outbox.where((e) => e.type == 'saving_goal_reached'),
        isEmpty,
      );
    });
  });

  group('V3.6h items 2 and 3: Mark it used, Undo, Raise', () {
    test(
      'Mark it used writes the entry, usedOn and closedAt; Savings put in drops by the amount; Undo restores',
      () async {
        final saba = _Phone('user_saba');
        addTearDown(saba.db.close);
        await saba.seed();
        final now = DateTime(2027, 1, 25, 10);
        await saba.repo.addGoal(
          id: 'goal_gift',
          name: 'Amma & Appa’s gift',
          targetAmount: 40000,
          startedOn: '2026-04-10',
          nowOverride: DateTime(2026, 4, 10, 9),
        );
        await saba.repo.addOneTimeSaving(
          kindKey: 'mutual_funds',
          heldWith: 'Groww',
          amount: 100000,
          onDate: '2026-04-01',
          putInBy: SavingPutInBy.both,
          nowOverride: DateTime(2026, 4, 1, 9),
        );
        await saba.putIn('goal_gift', 40000, DateTime(2027, 1, 25, 9));

        Future<V3PortfolioSummary> portfolio() async => computePortfolioSummary(
          kindRows: await saba.db.getSavingKinds('home_1'),
          entries: await saba.db.getSavingEntries('home_1'),
          values: const [],
          sips: const [],
          now: now,
        );
        final before = await portfolio();
        expect(before.putIn, 140000);

        final data = computeSavingCelebrationData(
          goal: await saba.goal('goal_gift', now),
          hasPartner: true,
          partnerName: 'Ancy',
          viewer: SavingPutInBy.you,
        )!;
        final used = await saba.repo.markGoalUsed(
          id: data.goalId,
          amount: data.usedAmount,
          nowOverride: now,
        );
        final entry = (await saba.db.getSavingEntries(
          'home_1',
        )).singleWhere((e) => e.source == SavingEntrySource.used.wireValue);
        expect(entry.amount, -40000);
        expect(entry.goalRef, 'goal_gift');
        final closed = (await saba.db.getSavingGoalById('goal_gift'))!;
        expect(closed.usedOn, '2027-01-25');
        expect(closed.closedAt, isNotNull);
        final after = await portfolio();
        expect(before.putIn - after.putIn, data.usedAmount);

        await used.undo();
        final restored = (await saba.db.getSavingGoalById('goal_gift'))!;
        expect(restored.usedOn, isNull);
        expect(restored.closedAt, isNull);
        expect((await portfolio()).putIn, before.putIn);
      },
    );

    test(
      'Raise changes the amount and nothing else, un-reaches the goal and moves the finish month; Undo restores',
      () async {
        final saba = _Phone('user_saba');
        addTearDown(saba.db.close);
        await saba.seed();
        final now = DateTime(2027, 5, 25, 10);
        await saba.repo.addGoal(
          id: 'goal_ef',
          name: 'Emergency fund',
          targetAmount: 300000,
          isEmergencyFund: true,
          startedOn: '2025-12-01',
          nowOverride: DateTime(2025, 12, 1, 9),
        );
        await saba.putIn('goal_ef', 300000, DateTime(2027, 5, 25, 9));
        final reached = (await saba.db.getSavingGoalById('goal_ef'))!;
        expect(reached.reachedOn, '2027-05-25');

        final res = await saba.repo.raiseEmergencyFundGoal(
          goalId: 'goal_ef',
          newTargetAmount: 892000,
          nowOverride: now,
        );
        final raised = (await saba.db.getSavingGoalById('goal_ef'))!;
        expect(raised.targetAmount, 892000);
        expect(raised.reachedOn, isNull, reason: 'it can be reached again');
        expect(raised.name, reached.name);
        expect(raised.targetMonth, reached.targetMonth);
        expect(raised.putInBy, reached.putInBy);
        expect(raised.isEmergencyFund, isTrue);
        expect(raised.closedAt, isNull);

        await res.undo();
        final undone = (await saba.db.getSavingGoalById('goal_ef'))!;
        expect(undone.targetAmount, 300000);
        expect(undone.reachedOn, '2027-05-25');
      },
    );

    test('the finish month moves with the same ₹15,000 SIP (fixture)', () {
      final f = V3SavingsFixtures.oneFundFull();
      final c = ProviderContainer(overrides: f.providerOverrides());
      addTearDown(c.dispose);
      final ef = c.read(v3EmergencyFundSummaryProvider)!;
      final goal = c.read(v3GoalMathsByIdProvider(_fund))!;
      final sips = c.read(v3SavingSipsProvider);
      final raised = computeGoalMaths(
        goal: goal.goal.copyWith(
          targetAmount: ef.sizedForYou,
          reachedOn: const Value<String?>(null),
        ),
        entries: c.read(v3SavingEntriesProvider),
        sips: sips,
        payments: f.payments,
        now: f.now,
      );
      expect(goal.isReached, isTrue);
      expect(raised.isReached, isFalse);
      expect(raised.everyMonth, 15000);
      final left = ef.sizedForYouPaise - goal.putInPaise;
      final months = (left / 1500000).ceil();
      expect(raised.monthsLeft ?? raised.instalmentsLeft, months);
      expect(raised.doneByMonthKey, isNotNull);
      expect(raised.doneByMonthKey!.compareTo('2027-05') > 0, isTrue);
    });
  });

  group('V3.6h items 1 and 3: copy from fixtures', () {
    test('goal reached (486:26221)', () {
      final d = _data(V3SavingsFixtures.oneGoalReached(), _gift);
      expect(d.kind, V3SavingCelebrationKind.goalReached);
      expect(d.eyebrow, 'GOAL REACHED · 25 JAN 2027');
      expect(d.title, 'The gift is ready');
      expect(d.proofLine, 'Amma & Appa’s gift: ₹40,000 put in over 10 months.');
      expect(d.cardTitle, 'Bought it?');
      expect(
        d.cardBody,
        'Mark it used. Cove closes the goal and takes ₹40,000 out of Savings.',
      );
      expect(d.primaryLabel, 'Mark it used');
      expect(d.secondaryLabel, 'Not yet');
      expect(d.footer, 'Ancy’s goal. You both see this.');
      expect(d.usedAmount, 40000);
    });

    test(
      'a goal that is not a gift: "You did it" and "Done with it?" (inferred)',
      () {
        final b = V3SavingsFixtures.oneGoalReached();
        final f = _withGoals(b, [
          for (final g in b.goals)
            g.id == _gift ? g.copyWith(name: 'New sofa') : g,
        ]);
        final d = _data(f, _gift);
        expect(d.title, 'You did it');
        expect(d.cardTitle, 'Done with it?');
        expect(d.proofLine, 'New sofa: ₹40,000 put in over 10 months.');
      },
    );

    test('footer says whose goal it is, and is left out with no partner', () {
      final b = V3SavingsFixtures.oneGoalReached();
      String? footerFor(String who) => _data(
        _withGoals(b, [
          for (final g in b.goals) g.id == _gift ? g.copyWith(putInBy: who) : g,
        ]),
        _gift,
      ).footer;
      expect(footerFor('you'), 'Your goal. You both see this.');
      expect(footerFor('both'), 'You both see this.');
      final c = ProviderContainer(overrides: b.providerOverrides());
      addTearDown(c.dispose);
      final solo = computeSavingCelebrationData(
        goal: c.read(v3GoalMathsByIdProvider(_gift))!,
        hasPartner: false,
        partnerName: 'Ancy',
        viewer: SavingPutInBy.you,
      )!;
      expect(solo.footer, isNull);
    });

    test('fund full (486:26244)', () {
      final f = V3SavingsFixtures.oneFundFull();
      final c = ProviderContainer(overrides: f.providerOverrides());
      addTearDown(c.dispose);
      final ef = c.read(v3EmergencyFundSummaryProvider)!;
      final d = c.read(v3SavingCelebrationForGoalProvider(_fund))!;
      final sized = '₹${formatCoveAmount(ef.sizedForYou, compact: true)}';
      expect(d.kind, V3SavingCelebrationKind.fundFull);
      expect(d.eyebrow, 'EMERGENCY FUND · 25 MAY 2027');
      expect(d.title, 'Your emergency fund is full');
      expect(
        d.proofLine,
        '₹3,00,000 put away. ${ef.fundFullAboutCoverageLine}',
      );
      expect(
        ef.fundFullAboutCoverageLine,
        'About a month of rent, bills, EMIs and groceries.',
      );
      expect(d.cardTitle, 'Go for three months?');
      expect(
        d.cardBody,
        'Three months is $sized for you two. Keep the same ₹15,000 SIP and '
        'Cove moves the goal.',
      );
      expect(d.primaryLabel, 'Raise it to $sized');
      expect(d.secondaryLabel, 'Keep ₹3L');
      expect(d.footer, 'Ancy sees this too.');
      expect(d.raiseTo, ef.sizedForYou);
    });

    test('no celebration before the amount is reached', () {
      final f = V3SavingsFixtures.today();
      final c = ProviderContainer(overrides: f.providerOverrides());
      addTearDown(c.dispose);
      expect(c.read(v3SavingCelebrationForGoalProvider(_gift)), isNull);
      expect(c.read(v3SavingCelebrationCardProvider), isNull);
    });
  });

  group('V3.6h: the page', () {
    testWidgets(
      'goal reached: copy, silent, and nothing animates with reduce motion',
      (tester) async {
        final f = V3SavingsFixtures.oneGoalReached();
        await _pump(tester, f, const _Host(_gift));
        await tester.tap(find.byKey(const ValueKey<String>('present')));
        // Reduce motion: the page is fully there on the very next frames, with
        // no route transition still running.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1));
        expect(find.byKey(V3SavingCelebrationPage.pageKey), findsOneWidget);
        expect(tester.hasRunningAnimations, isFalse);
        expect(find.text('YOUR PHOTO'), findsOneWidget);
        expect(find.text('Amma & Appa’s gift'), findsOneWidget);
        expect(find.text('The gift is ready'), findsOneWidget);
        expect(find.text('Bought it?'), findsOneWidget);
        expect(find.text('Ancy’s goal. You both see this.'), findsOneWidget);
        expect(find.byKey(V3SavingCelebrationPage.artKey), findsNothing);
      },
    );

    testWidgets('fund full: art, no photo slot, both buttons', (
      tester,
    ) async {
      final f = V3SavingsFixtures.oneFundFull();
      await _pump(tester, f, const _Host(_fund));
      await _present(tester);
      expect(find.byKey(V3SavingCelebrationPage.artKey), findsOneWidget);
      expect(find.byKey(V3SavingCelebrationPage.photoSlotKey), findsNothing);
      expect(find.text('Go for three months?'), findsOneWidget);
      expect(find.text('Ancy sees this too.'), findsOneWidget);
      expect(find.byKey(V3SavingCelebrationPage.primaryKey), findsOneWidget);
      expect(find.byKey(V3SavingCelebrationPage.secondaryKey), findsOneWidget);
    });

    testWidgets(
      'Mark it used writes through V3.6a, returns, and shows "Used. Goal closed" with Undo',
      (tester) async {
        final f = V3SavingsFixtures.oneGoalReached();
        final repo = _RecordingRepo();
        await _pump(
          tester,
          f,
          const _Host(_gift),
          extra: [savingsRepositoryProvider.overrideWithValue(repo)],
        );
        await _present(tester);
        await tester.tap(find.byKey(V3SavingCelebrationPage.primaryKey));
        await tester.pumpAndSettle();
        expect(repo.used.single, (id: _gift, amount: 40000.0));
        expect(find.byKey(V3SavingCelebrationPage.pageKey), findsNothing);
        expect(find.text('Used. Goal closed'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(repo.undos, 1);
      },
    );

    testWidgets(
      'Not yet writes nothing, closes, and the card does not come back',
      (tester) async {
        final f = V3SavingsFixtures.oneGoalReached();
        final repo = _RecordingRepo();
        final c = await _pump(
          tester,
          f,
          const _Host(_gift),
          extra: [savingsRepositoryProvider.overrideWithValue(repo)],
        );
        expect(c.read(v3SavingCelebrationCardProvider)?.goalId, _gift);
        await _present(tester);
        await tester.tap(find.byKey(V3SavingCelebrationPage.secondaryKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3SavingCelebrationPage.pageKey), findsNothing);
        expect(repo.used, isEmpty);
        expect(repo.raised, isEmpty);
        expect(c.read(v3SavingCelebrationCardProvider), isNull);

        // A raised amount reached again is a new reaching: the card returns.
        final key = c.read(v3SavingCelebrationForGoalProvider(_gift))!.actedKey;
        expect(key, contains('|4000000|'));
      },
    );

    testWidgets('Raise it to writes the raise rule only; Keep writes nothing', (
      tester,
    ) async {
      final f = V3SavingsFixtures.oneFundFull();
      final repo = _RecordingRepo();
      final c = await _pump(
        tester,
        f,
        const _Host(_fund),
        extra: [savingsRepositoryProvider.overrideWithValue(repo)],
      );
      final ef = c.read(v3EmergencyFundSummaryProvider)!;
      await _present(tester);
      await tester.tap(find.byKey(V3SavingCelebrationPage.primaryKey));
      await tester.pumpAndSettle();
      expect(repo.raised.single, (id: _fund, target: ef.sizedForYou));
      expect(repo.used, isEmpty);
      expect(find.byKey(V3SavingCelebrationPage.pageKey), findsNothing);

      await _present(tester);
      await tester.tap(find.byKey(V3SavingCelebrationPage.secondaryKey));
      await tester.pumpAndSettle();
      expect(repo.raised, hasLength(1));
      expect(c.read(v3SavingCelebrationCardProvider), isNull);
    });

    testWidgets('text at 200% at 320 wide: no overflow on either page', (
      tester,
    ) async {
      for (final (f, id) in [
        (V3SavingsFixtures.oneGoalReached(), _gift),
        (V3SavingsFixtures.oneFundFull(), _fund),
      ]) {
        V3CelebrationQueue.resetTestState();
        await _pump(
          tester,
          f,
          _Host(id),
          width: 320,
          height: 700,
          textScale: 2.0,
        );
        await _present(tester);
        expect(find.byKey(V3SavingCelebrationPage.pageKey), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.byKey(V3SavingCelebrationPage.primaryKey),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('screen reader order: back, photo, words, card, footer', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final f = V3SavingsFixtures.oneGoalReached();
      await _pump(tester, f, const _Host(_gift), height: 1200);
      await _present(tester);
      final labels = _traversalLabels(
        tester.getSemantics(find.byKey(V3SavingCelebrationPage.pageKey)),
      );
      int at(String s) => labels.indexWhere((l) => l.contains(s));
      expect(at('Back'), greaterThanOrEqualTo(0));
      expect(at('Back'), lessThan(at('Your photo')));
      expect(at('Your photo'), lessThan(at('GOAL REACHED')));
      expect(at('GOAL REACHED'), lessThan(at('The gift is ready')));
      expect(at('The gift is ready'), lessThan(at('put in over')));
      expect(at('put in over'), lessThan(at('Bought it?')));
      expect(at('Bought it?'), lessThan(labels.indexOf('Mark it used')));
      expect(
        labels.indexOf('Mark it used'),
        lessThan(labels.indexOf('Not yet')),
      );
      expect(labels.indexOf('Not yet'), lessThan(at('You both see this')));
      handle.dispose();
    });
  });

  group('V3.6h items 4 and 5: shown once, from its page, and the top card', () {
    testWidgets(
      'never at app start: opening Savings with a reached goal shows the card, not the page',
      (tester) async {
        final f = V3SavingsFixtures.oneGoalReached();
        await _pump(tester, f, const V3SavingsPage(isDebugBuildOverride: true));
        expect(find.byKey(V3SavingCelebrationPage.pageKey), findsNothing);
        // V3.16e: the quiet card (692:33158), once, with its two words.
        expect(find.byKey(V3SavingsPage.goalReachedCardKey), findsOneWidget);
        expect(find.byKey(V3SavingsPage.celebrationCardKey), findsNothing);
        expect(find.text('Close goal'), findsOneWidget);
        expect(find.text('Raise the goal'), findsOneWidget);
        expect(
          find.text('Close it, or keep putting in for a bigger one.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('the card sits after a missed saving (rule 5 order)', (
      tester,
    ) async {
      expect(
        resolveV3TopCard(missedSaving: true, goalReached: true),
        V3TopCardKind.missedSaving,
      );
      expect(
        resolveV3TopCard(goalReached: true, monthEndReport: true),
        V3TopCardKind.goalReached,
      );
    });

    testWidgets('Savings quiet card goes after Close goal or Raise the goal', (
      tester,
    ) async {
      final f = V3SavingsFixtures.oneGoalReached();
      LocalSavingGoal gift(V3SavingsFixture x) =>
          x.goals.firstWhere((g) => g.id == _gift);
      V3SavingsFixture withGift(LocalSavingGoal g) => V3SavingsFixture(
            scenario: f.scenario,
            accountBase: f.accountBase,
            kindRows: f.kindRows,
            goals: [
              for (final x in f.goals) x.id == _gift ? g : x,
            ],
            plans: f.plans,
            entries: f.entries,
            values: f.values,
            subscriptions: f.subscriptions,
            payments: f.payments,
          );
      // Not yet on the celebration page does not hide the quiet card.
      await _pump(tester, f, const V3SavingsPage(isDebugBuildOverride: true));
      expect(find.byKey(V3SavingsPage.goalReachedCardKey), findsOneWidget);
      // Closed: gone.
      final closed = withGift(
        gift(f).copyWith(closedAt: Value(DateTime.utc(2027, 1, 26))),
      );
      await _pump(
        tester,
        closed,
        const V3SavingsPage(isDebugBuildOverride: true),
      );
      expect(find.byKey(V3SavingsPage.goalReachedCardKey), findsNothing);
      // Raised past what is in it: gone.
      final raised = withGift(
        gift(f).copyWith(targetAmount: gift(f).targetAmount * 2),
      );
      await _pump(
        tester,
        raised,
        const V3SavingsPage(isDebugBuildOverride: true),
      );
      expect(find.byKey(V3SavingsPage.goalReachedCardKey), findsNothing);
    });

    testWidgets('Savings quiet card: Close goal asks first', (tester) async {
      final f = V3SavingsFixtures.oneGoalReached();
      await _pump(tester, f, const V3SavingsPage(isDebugBuildOverride: true));
      await tester.tap(find.byKey(V3GoalReachedQuietCard.closeKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3CloseGoalConfirmSheet.sheetKey), findsOneWidget);
    });

    testWidgets('Savings quiet card: Raise the goal opens Edit goal', (
      tester,
    ) async {
      final f = V3SavingsFixtures.oneGoalReached();
      await _pump(tester, f, const V3SavingsPage(isDebugBuildOverride: true));
      await tester.tap(find.byKey(V3GoalReachedQuietCard.raiseKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3GoalSheet), findsOneWidget);
    });

    testWidgets('fund full on the goal page: the Go for three months card', (
      tester,
    ) async {
      final f = V3SavingsFixtures.oneFundFull();
      await _pump(tester, f, goalSheetHost(_fund), height: 1600);
      expect(find.byKey(V3GoalView.reachedCardKey), findsOneWidget);
      expect(find.text('Go for three months?'), findsOneWidget);
      expect(find.text('Used the money?'), findsNothing);
    });

    testWidgets(
      'a crossing presents once from the page; a second present of the same goal after Not yet still shows only on request',
      (tester) async {
        final f = V3SavingsFixtures.oneGoalReached();
        await _pump(tester, f, const _Host(_gift));
        final ctx = tester.element(
          find.byKey(const ValueKey<String>('present')),
        );
        V3SavingCrossings.note(_gift);
        V3SavingCrossings.note(_gift);
        V3SavingCelebrations.presentPending(ctx);
        await tester.pumpAndSettle();
        expect(find.byKey(V3SavingCelebrationPage.pageKey), findsOneWidget);
        await tester.tap(find.byKey(V3SavingCelebrationPage.backKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3SavingCelebrationPage.pageKey), findsNothing);
        // Nothing pending: presenting again shows nothing.
        V3SavingCelebrations.presentPending(ctx);
        await tester.pumpAndSettle();
        expect(find.byKey(V3SavingCelebrationPage.pageKey), findsNothing);
      },
    );

    test(
      'the helper notes a crossing once and writes reachedOn through closeGoal',
      () async {
        final f = V3SavingsFixtures.today();
        final c = ProviderContainer(overrides: f.providerOverrides());
        addTearDown(c.dispose);
        final goal = c.read(v3GoalMathsByIdProvider(_gift))!;
        final repo = _RecordingRepo();
        final now = DateTime(2026, 10, 25, 10);
        final left = goal.targetPaise - goal.putInPaise;

        expect(
          await recordSavingGoalCrossingFor(
            repo: repo,
            goal: goal,
            beforePaise: goal.putInPaise,
            afterPaise: goal.putInPaise + left - 100,
            now: now,
          ),
          isNull,
        );
        expect(repo.reached, isEmpty);
        await recordSavingGoalCrossingFor(
          repo: repo,
          goal: goal,
          beforePaise: goal.putInPaise,
          afterPaise: goal.targetPaise,
          now: now,
        );
        expect(repo.reached.single.reachedOn, '2026-10-25');
        expect(repo.reached.single.amount, 40000);
        expect(V3SavingCrossings.pendingGoalIds, [_gift]);

        final shown = computeGoalMaths(
          goal: goal.goal.copyWith(
            reachedOn: const Value<String?>('2026-10-25'),
          ),
          entries: goal.entries,
          sips: const [],
          payments: const [],
          now: now,
        );
        expect(
          await recordSavingGoalCrossingFor(
            repo: repo,
            goal: shown,
            beforePaise: goal.putInPaise,
            afterPaise: goal.targetPaise,
            now: now,
          ),
          isNull,
        );
        expect(repo.reached, hasLength(1));
      },
    );
  });
}
