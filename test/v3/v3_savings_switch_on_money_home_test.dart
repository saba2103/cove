import 'package:clock/clock.dart';
import 'package:cove/v3/more/profile/v3_activity_seen.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/v3/charts/v3_split_bars.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/v3_home_payday_reminder.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/money/money_sources.dart' show MoneyGoalSummary;
import 'package:cove/v3/money/v3_money_page.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/widgets/v3_widgets.dart' show V3ToastHost;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

class _RecordingSink implements LocalNotificationSink {
  final List<RenderedNotification> scheduled = <RenderedNotification>[];
  final List<String?> cancelledTags = <String?>[];

  @override
  Future<void> cancel({required int id, String? tag}) async {
    cancelledTags.add(tag);
  }

  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async {
    scheduled.add(notification);
  }

  @override
  Future<void> show(RenderedNotification notification) async {}
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  V3SavingsFixture f,
  Widget screen, {
  List<Override> extra = const <Override>[],
  List<MoneyGoalSummary>? goalsOverride,
  Set<String> sortedCommitmentIds = const <String>{},
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = const Size(393, 2200)
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: <Override>[
      ...f.providerOverrides(
        savingsGoalsOverride: goalsOverride,
        pendingDeleteCommitmentIds: sortedCommitmentIds,
      ),
      // V3.21p: the bell's dot reads Activity; keep it quiet here.
      v3LatestPartnerActivityProvider.overrideWith((ref) => Stream.value(null)),
      ...extra,
    ],
  );
  addTearDown(container.dispose);
  await withClock(Clock.fixed(f.now), () async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          home: V3ToastHost(child: screen),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
  return container;
}

List<String> _splitLabels(WidgetTester tester) => tester
    .widgetList<V3SplitBars>(find.byType(V3SplitBars))
    .expand((w) => w.items.map((i) => i.label))
    .toList();

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('V3.6i item 1: Money', () {
    testWidgets('no savings: Saved, Savings and Saved so far stay out',
        (tester) async {
      final f = V3SavingsFixtures.none();
      final c = await _pump(tester, f, const V3MoneyPage());
      expect(c.read(v3CurrentMonthSavingsProvider).hasData, isFalse);
      expect(find.byKey(V3MoneyPage.savedSoFarCardKey), findsNothing);
      expect(_splitLabels(tester), isNot(contains('Saved')));
      final split = c.read(v3MoneyOverviewSplitForMonthProvider('2026-10'));
      expect(split.hasSavedData, isFalse);
      expect(split.visibleSlices, hasLength(4));
    });

    testWidgets(
        'savings: Saved (this month SIPs) and Saved so far (put in) equal V3.6b, '
        'the staircase regains Saved, and the card opens Savings',
        (tester) async {
      final f = V3SavingsFixtures.today();
      final c = await _pump(tester, f, const V3MoneyPage());
      final expected =
          f.savingsSource.savingsForMonth(month: '2026-10', now: f.now);
      final snap = c.read(v3CurrentMonthSavingsProvider);
      expect(snap, expected);
      expect(snap.savedThisMonth, 19000);
      expect(snap.savedSoFar, 601000);

      final split = c.read(v3MoneyOverviewSplitForMonthProvider('2026-10'));
      expect(split.hasSavedData, isTrue);
      expect(split.visibleSlices, hasLength(5));
      expect(_splitLabels(tester), contains('Saved'));
      final plan = c.read(v3PayPlanForMonthProvider('2026-10'));
      expect(plan.hasSavingsData, isTrue);
      expect(plan.savings, 19000);

      final card = find.byKey(V3MoneyPage.savedSoFarCardKey);
      expect(card, findsOneWidget);
      expect(
        find.descendant(
          of: card,
          matching: find.text('+₹19K this month', findRichText: true),
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(card);
      await withClock(Clock.fixed(f.now), () async {
        await tester.tap(card);
        await tester.pumpAndSettle();
      });
      expect(find.byType(V3SavingsPage), findsOneWidget);
    });
  });

  group('V3.6i item 4: Home', () {
    testWidgets('no savings: no Savings or Goal widget, no missed saving card',
        (tester) async {
      final f = V3SavingsFixtures.none();
      final c = await _pump(tester, f, const V3Home());
      expect(find.byKey(V3SavingsWidget.cardKey), findsNothing);
      expect(find.byKey(V3GoalWidget.cardKey), findsNothing);
      expect(find.byKey(V3HomeStateCardSlot.missedSavingSlotKey), findsNothing);
      final data = c.read(v3HomeDataProvider);
      expect(data.savings, isNull);
      expect(data.goals, isNull);
      final layout = c.read(v3HomeLayoutProvider);
      expect(
        layout.visibleKindsFor(data),
        isNot(contains(HomeWidgetKind.savings)),
      );
    });

    testWidgets('day one stays as it is', (tester) async {
      final f = V3SavingsFixtures.dayOne();
      await _pump(tester, f, const V3Home());
      expect(find.byType(V3HomeDayOneBody), findsOneWidget);
      expect(find.byKey(V3SavingsWidget.cardKey), findsNothing);
      expect(find.byKey(V3GoalWidget.cardKey), findsNothing);
    });

    testWidgets(
        'goals: Savings and Goal widgets show V3.6b figures, page goals, '
        'and sit in the frame order', (tester) async {
      final f = V3SavingsFixtures.today();
      final c = await _pump(tester, f, const V3Home());
      final data = c.read(v3HomeDataProvider);
      expect(
        c.read(v3HomeLayoutProvider).visibleKindsFor(data),
        <HomeWidgetKind>[
          HomeWidgetKind.spent,
          HomeWidgetKind.bills,
          HomeWidgetKind.nextPlan,
          HomeWidgetKind.habit,
          HomeWidgetKind.goal,
          HomeWidgetKind.todo,
          HomeWidgetKind.loanFree,
          HomeWidgetKind.savings,
          HomeWidgetKind.photo,
        ],
      );

      // Savings widget equals Money's figures (V3.6b put in, this month SIPs).
      expect(data.savings!.savedSoFar, 601000);
      expect(data.savings!.savedThisMonth, 19000);
      final savings = find.byKey(V3SavingsWidget.cardKey);
      expect(savings, findsOneWidget);
      expect(
        find.descendant(
          of: savings,
          matching: find.text('+₹19K this month', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: savings, matching: find.text('SAVED AND INVESTED')),
        findsOneWidget,
      );

      // Goal widget: every open goal from V3.6b goal maths.
      final maths = c.read(v3ActiveGoalsMathsProvider);
      expect(data.goals!.goals.map((g) => g.goalId),
          maths.map((g) => g.id).toList());
      final first = data.goals!.goals.first;
      expect(first.name, 'Emergency fund');
      expect(first.putIn, 180000);
      expect(first.target, 300000);
      expect(first.byWhenLabel, 'May 2027');
      expect(first.progress, closeTo(0.6, 1e-9));
      expect(first.nextShare, closeTo(0.65, 1e-9));
      expect(find.byKey(V3GoalWidget.nameKey), findsOneWidget);
      expect(find.text('Emergency fund'), findsWidgets);

      final gift = data.goals!.goals[1];
      expect(gift.name, 'Amma & Appa’s gift');
      expect(gift.putIn, 27500);
      expect(gift.target, 40000);
      expect(gift.byWhenLabel, 'Jan 2027');

      await tester.ensureVisible(find.byKey(V3GoalWidget.nextKey));
      await tester.tap(find.byKey(V3GoalWidget.nextKey));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(V3GoalWidget.nameKey)).data,
        'Amma & Appa’s gift',
      );
      await tester.tap(find.byKey(V3GoalWidget.previousKey));
      await tester.tap(find.byKey(V3GoalWidget.previousKey));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(V3GoalWidget.nameKey)).data,
        'Goa trip',
      );
    });

    testWidgets('Savings widget opens Savings; Goal widget opens that goal',
        (tester) async {
      final f = V3SavingsFixtures.today();
      await _pump(tester, f, const V3Home());
      await withClock(Clock.fixed(f.now), () async {
        await tester.ensureVisible(find.byKey(V3SavingsWidget.cardKey));
        await tester.tap(find.byKey(V3SavingsWidget.cardKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3SavingsPage), findsOneWidget);
        Navigator.of(tester.element(find.byType(V3SavingsPage))).pop();
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byKey(V3GoalWidget.cardKey));
        await tester.tap(find.byKey(V3GoalWidget.nameKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3GoalView), findsOneWidget);
        expect(
          tester.widget<V3GoalView>(find.byType(V3GoalView)).goalId,
          V3SavingsFixture.emergencyGoalId,
        );
      });
    });

    testWidgets('Add a widget lists Savings (486:11634) but never Goal',
        (tester) async {
      final f = V3SavingsFixtures.today();
      final c = await _pump(tester, f, const V3Home());
      final data = c.read(v3HomeDataProvider);
      final without = HomeLayoutState(
        items: HomeLayoutState.defaultItems()
            .where((i) =>
                i.kind != HomeWidgetKind.goal &&
                i.kind != HomeWidgetKind.savings)
            .toList(),
        hasPersistedRow: true,
      );
      // V3.12i / V3.12j: Mood, Documents, Routines and Free together are
      // always addable, after Savings. V3.12p: Money left last, offered
      // because this month's income has landed.
      expect(data.moneyLeft?.hasIncome, isTrue);
      expect(without.addableKindsFor(data), <HomeWidgetKind>[
        HomeWidgetKind.savings,
        HomeWidgetKind.mood,
        HomeWidgetKind.documents,
        HomeWidgetKind.routines,
        HomeWidgetKind.freeTogether,
        HomeWidgetKind.moneyLeft,
      ]);
      final c2 = await _pump(tester, V3SavingsFixtures.none(), const V3Home());
      expect(without.addableKindsFor(c2.read(v3HomeDataProvider)), <HomeWidgetKind>[
        HomeWidgetKind.mood,
        HomeWidgetKind.documents,
        HomeWidgetKind.routines,
        HomeWidgetKind.freeTogether,
        HomeWidgetKind.moneyLeft,
      ]);
    });

    testWidgets(
        'missed saving sits under a missed payment in the stack (V3.12k) and '
        'opens Did you put it in', (tester) async {
      final f = V3SavingsFixtures.missedPayment();
      // V3.12k: the missed EMI is on top, the missed saving peeks out under it.
      await _pump(tester, f, const V3Home());
      expect(find.byKey(V3HomeStateCardSlot.missedPaymentSlotKey),
          findsOneWidget);
      expect(find.byKey(V3HomeStateCardSlot.missedSavingSlotKey), findsNothing);
      expect(find.byKey(V3MissedStack.peek1Key), findsOneWidget);

      // Once the slipped EMI (`e1`) is gone, the missed saving takes the top.
      final c = await _pump(
        tester,
        f,
        const V3Home(),
        sortedCommitmentIds: const <String>{'e1'},
      );
      expect(find.byKey(V3HomeStateCardSlot.missedSavingSlotKey),
          findsOneWidget);
      expect(
        find.text('Missed ₹4,000 for Amma & Appa’s gift', findRichText: true),
        findsOneWidget,
      );
      expect(
        V3HomeStateCardSlot.resolveActiveKind(c.read(v3HomeDataProvider)),
        V3HomeStateCardKind.missedSaving,
      );
      await withClock(Clock.fixed(f.now), () async {
        await tester.tap(find.byKey(V3MissedStack.primaryButtonKey));
        await tester.pumpAndSettle();
      });
      expect(find.text('Did you put in ₹4,000?', findRichText: true),
          findsOneWidget);
    });

    testWidgets('rule 5 order: missed payment, missed saving, report, payday',
        (tester) async {
      final f = V3SavingsFixtures.monthEnd();
      final c = await _pump(tester, f, const V3Home());
      final data = c.read(v3HomeDataProvider);
      expect(data.monthReportReady, isNotNull);
      expect(data.paydayGiveItAJob, isNotNull);
      expect(V3HomeStateCardSlot.resolveActiveKind(data),
          V3HomeStateCardKind.monthReportReady);
      final c2 = await _pump(
        tester,
        V3SavingsFixtures.missedPayment(),
        const V3Home(),
      );
      final item = c2.read(v3HomeMissedSavingProvider)!;
      expect(
        V3HomeStateCardSlot.resolveActiveKind(
          data.copyWith(missedSaving: item),
        ),
        V3HomeStateCardKind.missedSaving,
      );
    });

    testWidgets('payday card "Give it a job" only when a goal exists',
        (tester) async {
      final f = V3SavingsFixtures.monthEnd();
      final withGoals = await _pump(tester, f, const V3Home());
      expect(withGoals.read(v3HasSavingsGoalsProvider), isTrue);
      expect(withGoals.read(v3HomePaydayGiveItAJobProvider), isNotNull);

      final noGoals = await _pump(
        tester,
        f,
        const V3Home(),
        goalsOverride: const <MoneyGoalSummary>[],
      );
      expect(noGoals.read(v3HasSavingsGoalsProvider), isFalse);
      expect(noGoals.read(v3HomePaydayGiveItAJobProvider), isNull);
    });

    for (final hasGoals in <bool>[true, false]) {
      testWidgets(
          'payday notification ${hasGoals ? 'is scheduled' : 'is cancelled'} '
          '${hasGoals ? 'with' : 'without'} goals', (tester) async {
        final f = V3SavingsFixtures.today();
        final sink = _RecordingSink();
        final service = NotificationService(
          notificationSink: sink,
          getCurrencySymbol: () => '₹',
        );
        addTearDown(service.dispose);
        late WidgetRef captured;
        await _pump(
          tester,
          f,
          Consumer(
            builder: (context, ref, _) {
              captured = ref;
              return const SizedBox.shrink();
            },
          ),
          goalsOverride: hasGoals ? null : const <MoneyGoalSummary>[],
          extra: <Override>[
            notificationServiceProvider.overrideWithValue(service),
          ],
        );
        await tester.runAsync(() => syncPaydayGiveItAJobReminder(captured));
        if (hasGoals) {
          expect(sink.scheduled, hasLength(1));
          expect(sink.scheduled.single.body, startsWith('Payday! Give ₹'));
          expect(sink.scheduled.single.body, endsWith(' a job.'));
        } else {
          expect(sink.scheduled, isEmpty);
          expect(
            sink.cancelledTags,
            contains(paydayGiveItAJobNotificationTag('2026-11')),
          );
        }
      });
    }
  });
}
