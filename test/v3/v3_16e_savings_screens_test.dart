import 'package:clock/clock.dart';
import 'package:cove/v3/savings/saving_view.dart'
    show v3ViewSavingHistoryGroupsProvider;
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

/// V3.16e: Savings screens from the Dec frames.
Future<void> _pump(
  WidgetTester tester,
  V3SavingsFixture f,
  Widget home, {
  Size size = const Size(393, 852),
  double textScale = 1.0,
  List<Override> extra = const [],
}) async {
  await loadV3GoldenAssets(tester);
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(f.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...f.providerOverrides(), ...extra],
        child: MaterialApp(
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Widget _bringInStep3() => Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: V3BringInSheet(
          initialStep: 3,
          initialPicks: V3BringInSamples.picks,
          initialDrafts: V3BringInSamples.drafts(),
        ),
      ),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3SavingCelebrationActedNotifier.resetTestState();
  });

  group('Where you stand (692:32263, change 23)', () {
    testWidgets('Now on the left in mono 40, You put in on the right in mono '
        '20, bottoms aligned', (tester) async {
      await _pump(tester, V3SavingsFixtures.dayOne(), _bringInStep3());
      final now = find.byKey(V3BringInSheet.nowFigureKey);
      final put = find.byKey(V3BringInSheet.putInFigureKey);
      expect(tester.getTopLeft(now).dx, lessThan(tester.getTopLeft(put).dx));
      expect(
        (tester.getBottomLeft(now).dy - tester.getBottomLeft(put).dy).abs(),
        lessThan(6),
      );
      expect(tester.widget<CoveAmount>(now).style.fontSize, 40);
      expect(tester.widget<CoveAmount>(put).style.fontSize, 20);
      expect(tester.widget<CoveAmount>(put).style.color, V3Colors.graphite);
      expect(V3Text.monoStand.fontSize, 40);
    });

    testWidgets('200% at 320 x 568: stacks, no overflow', (tester) async {
      await _pump(
        tester,
        V3SavingsFixtures.dayOne(),
        _bringInStep3(),
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Edit SIP and Edit one-time: goal chips (692:32904, 692:32984)', () {
    for (final (id, name) in [
      (V3SavingsFixture.goaSipId, 'Goa trip'),
      ('ot_gift_2026_04_10', 'Amma & Appa’s gift'),
    ]) {
      testWidgets('$name: No goal, each goal, + New goal; tap picks', (
        tester,
      ) async {
        final f = V3SavingsFixtures.today();
        await _pump(
          tester,
          f,
          V3ToastHost(
            child: V3ItemSheetPreview(
              background: const ColoredBox(color: V3Colors.bg),
              page: V3SavingItem.pageById(id, name: name),
            ),
          ),
        );
        await tester.tap(find.byKey(V3SavingDetailSheet.editButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3SavingSheet.goalRowKey), findsNothing);
        await tester.ensureVisible(find.byKey(V3SavingSheet.goalHeaderKey));
        expect(find.text('GOAL · OPTIONAL'), findsOneWidget);
        expect(find.byKey(V3SavingSheet.noGoalChipKey), findsOneWidget);
        expect(find.byKey(V3SavingSheet.newGoalChipKey), findsOneWidget);
        for (final g in f.goals.where((g) => g.closedAt == null)) {
          expect(find.byKey(V3SavingSheet.goalChipKey(g.id)), findsOneWidget);
        }
        await tester.tap(find.byKey(V3SavingSheet.noGoalChipKey));
        await tester.pumpAndSettle();
        expect(
          tester.widget<V3Chip>(find.byKey(V3SavingSheet.noGoalChipKey)).selected,
          isTrue,
        );
      });
    }
  });

  group('New saving kind (692:33044)', () {
    testWidgets('switch shows Rate a year; Add kind returns the name and rate',
        (tester) async {
      String? gotName;
      double? gotRate;
      await _pump(
        tester,
        V3SavingsFixtures.today(),
        Scaffold(
          body: Center(
            child: V3NewSavingKindSheet(
              onCreateOverride: (n, r) async {
                gotName = n;
                gotRate = r;
                return 'k';
              },
              onCompleted: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('Off: you update what it’s worth yourself.'),
          findsOneWidget);
      expect(find.byKey(V3NewSavingKindSheet.rateInputKey), findsNothing);
      await tester.enterText(
        find.byKey(V3NewSavingKindSheet.nameInputKey),
        'Chit fund',
      );
      await tester.tap(find.byKey(V3NewSavingKindSheet.fixedRateSwitchKey));
      await tester.pumpAndSettle();
      expect(find.text('Cove works out what it’s worth each month.'),
          findsOneWidget);
      await tester.enterText(
        find.byKey(V3NewSavingKindSheet.rateInputKey),
        '7.1',
      );
      await tester.pump();
      await tester.tap(find.byKey(V3NewSavingKindSheet.saveButtonKey));
      await tester.pumpAndSettle();
      expect(gotName, 'Chit fund');
      expect(gotRate, 7.1);
    });

    testWidgets('switch off: the rate is not kept', (tester) async {
      double? gotRate = -1;
      await _pump(
        tester,
        V3SavingsFixtures.today(),
        Scaffold(
          body: Center(
            child: V3NewSavingKindSheet(
              onCreateOverride: (_, r) async {
                gotRate = r;
                return 'k';
              },
              onCompleted: (_) {},
            ),
          ),
        ),
      );
      await tester.enterText(
        find.byKey(V3NewSavingKindSheet.nameInputKey),
        'Bonds',
      );
      await tester.pump();
      await tester.tap(find.byKey(V3NewSavingKindSheet.saveButtonKey));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(gotRate, isNull);
    });
  });

  group('All history (692:33117)', () {
    testWidgets('every month with its total, the count, the foot line; tap '
        'opens the saving', (tester) async {
      final f = V3SavingsFixtures.today();
      String? opened;
      await _pump(
        tester,
        f,
        V3SavingsHistoryPage(onOpenSavingDetail: (id) => opened = id),
        size: const Size(393, 4000),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byKey(V3SavingsHistoryPage.pageKey)),
      );
      final groups = container.read(v3ViewSavingHistoryGroupsProvider);
      expect(groups.length, greaterThan(2));
      final count = groups.fold<int>(0, (n, g) => n + g.items.length);
      expect(find.text(formatSavingHistoryCount(count)), findsOneWidget);
      for (final g in groups) {
        expect(find.byKey(V3SavingsPage.historyMonthKey(g.monthKey)),
            findsOneWidget);
        // Sentence case, the total always shown.
        final upper = g.monthUpperName;
        expect(
          find.textContaining(upper[0] + upper.substring(1).toLowerCase()),
          findsWidgets,
        );
        for (final item in g.items) {
          expect(find.byKey(V3SavingsPage.historyRowKey(item.entry.id)),
              findsOneWidget);
        }
      }
      // Newest month first.
      expect(groups.first.monthKey.compareTo(groups.last.monthKey),
          greaterThan(0));
      expect(find.text(V3SavingsHistoryPage.footLine), findsOneWidget);
      final first = groups.first.items.first;
      await tester.tap(find.byKey(V3SavingsPage.historyRowKey(first.entry.id)));
      expect(opened, first.entry.id);
    });

    testWidgets('follows the view: it reads the view history provider', (
      tester,
    ) async {
      final f = V3SavingsFixtures.today();
      await _pump(
        tester,
        f,
        const V3SavingsHistoryPage(),
        extra: [
          v3ViewSavingHistoryGroupsProvider.overrideWithValue(const []),
        ],
      );
      expect(find.text('0 put-ins'), findsOneWidget);
    });

    test('grouping: filtering keeps month order and works totals out again',
        () {
      final f = V3SavingsFixtures.today();
      final goals = f.goals;
      final all = computeSavingHistoryByMonth(
        entries: f.entries,
        goals: goals,
        kindRows: f.kindRows,
        sips: const [],
        now: f.now,
        partnerName: 'Ancy',
      );
      final one = filterSavingHistoryGroups(
        all,
        (i) => i.entry.goalRef == V3SavingsFixture.emergencyGoalId,
      );
      expect(one, isNotEmpty);
      for (final g in one) {
        expect(
          g.items.every(
            (i) => i.entry.goalRef == V3SavingsFixture.emergencyGoalId,
          ),
          isTrue,
        );
        final sum = g.items
            .where((i) => i.amountPaise > 0)
            .fold<int>(0, (n, i) => n + i.amountPaise);
        expect(g.putInTotalPaise, sum);
      }
      expect(formatSavingHistoryCount(1), '1 put-in');
      expect(formatSavingHistoryCount(4), '4 put-ins');
    });

    testWidgets('200% at 320 x 568: no overflow', (tester) async {
      await _pump(
        tester,
        V3SavingsFixtures.today(),
        const V3SavingsHistoryPage(),
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Goal reached, the quiet card (692:33158)', () {
    testWidgets('one card even with two goals reached', (tester) async {
      final f = V3SavingsFixtures.oneGoalReached();
      final goa = f.goals.firstWhere((g) => g.id == V3SavingsFixture.goaGoalId);
      final two = V3SavingsFixture(
        scenario: f.scenario,
        accountBase: f.accountBase,
        kindRows: f.kindRows,
        goals: [
          for (final g in f.goals)
            g.id == goa.id ? g.copyWith(targetAmount: 1) : g,
        ],
        plans: f.plans,
        entries: f.entries,
        values: f.values,
        subscriptions: f.subscriptions,
        payments: f.payments,
      );
      await _pump(tester, two, const V3SavingsPage(isDebugBuildOverride: true));
      expect(find.byKey(V3SavingsPage.goalReachedCardKey), findsOneWidget);
      expect(find.text('Close goal'), findsOneWidget);
    });

    testWidgets('caps say GOAL REACHED with the date, words not colour only',
        (tester) async {
      final f = V3SavingsFixtures.oneGoalReached();
      await _pump(tester, f, const V3SavingsPage(isDebugBuildOverride: true));
      final caps = tester.widget<Text>(
        find.byKey(V3GoalReachedQuietCard.capsKey),
      );
      expect(caps.data, startsWith('GOAL REACHED · '));
      expect(find.text('Raise the goal'), findsOneWidget);
    });

    testWidgets('200% at 320 x 568: no overflow', (tester) async {
      await _pump(
        tester,
        V3SavingsFixtures.oneGoalReached(),
        const V3SavingsPage(isDebugBuildOverride: true),
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    });

  });
}
