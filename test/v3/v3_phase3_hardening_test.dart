// Phase 3 hardening suite (V3.3i items 1, 2, 3, 4):
// 1. Five canonical states (Today, Day one, Missed a payment, Over budget,
//    Month end) end-to-end for Money, Income, and the Monthly Report, asserting
//    visible words and Indian-grouped / compact numbers.
// 2. Numbers agree: one fixture drives Home, Money, Income, Spends, and the
//    report, comparing every number that appears on more than one of them
//    (spent, left, budget, income, expenses, bills, loans, payday days, who spent).
// 3. Accessibility: screen-reader names & traversal order across every new
//    Phase 3 screen and sheet, text at 200% + boldText without clipping or
//    ellipsis, tap targets >= 44x44dp (48dp Android floor), and Reduce Motion.
// 4. Responsive at 320 / 411 / 840dp: zero overflow, V3MonthReportSheet scrolls
//    cleanly to "Money date" & "Mark as seen" at 320dp, and V3SplitBars
//    staircase bars never collide with their labels at 320dp.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/habits/habit_streak_calculator.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/charts/v3_split_bars.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../a11y/v3_phase3_a11y_surfaces.dart';
import '../golden/golden_harness.dart';

class _EmptyHardeningReminders extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _HardeningStubDb extends Fake implements AppDatabase {
  @override
  Future<void> close() async {}
}

class _NoopHardeningExpenseController extends Fake
    implements ExpenseController {}

class _NoopHardeningSubscriptionController extends Fake
    implements SubscriptionController {}

class _NoopHardeningListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

List<Override> _homeSupportOverrides(V3MoneyFixture fixture) {
  final readHabit = LocalHabit(
    id: 'hab_read',
    homeId: fixture.home.id,
    name: 'Read before bed',
    cadence: 'daily',
    targetDaysPerWeek: 7,
    isArchived: false,
    createdBy: V3MoneyFixture.viewerUserId,
    createdAt: DateTime(2026, 1, 1),
  );
  final checkins = List<LocalHabitCheckin>.generate(10, (i) {
    final day = DateTime(fixture.now.year, fixture.now.month, fixture.now.day - 1 - i);
    return LocalHabitCheckin(
      id: 'chk_h_$i',
      homeId: fixture.home.id,
      habitId: 'hab_read',
      memberId: V3MoneyFixture.viewerUserId,
      checkinDate: HabitStreakCalculator.formatDate(day),
      createdAt: day,
    );
  });
  return <Override>[
    appDatabaseProvider.overrideWithValue(_HardeningStubDb()),
    checkinRemindersProvider.overrideWith(_EmptyHardeningReminders.new),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    subscriptionControllerProvider.overrideWithValue(
      _NoopHardeningSubscriptionController(),
    ),
    expenseControllerProvider.overrideWithValue(
      _NoopHardeningExpenseController(),
    ),
    listControllerProvider.overrideWithValue(_NoopHardeningListController()),
    pendingDeleteIdsProvider(PendingDeleteKind.habit)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.event)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.routineEvent)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.listItem)
        .overrideWithValue(const <String>{}),
    activeHomeCalendarEventsProvider.overrideWithValue(
      const AsyncData<List<LocalCalendarEvent>>(<LocalCalendarEvent>[]),
    ),
    activeHomeRoutinesProvider.overrideWithValue(
      const AsyncData<List<Routine>>(<Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWithValue(
      const AsyncData<List<RoutineEvent>>(<RoutineEvent>[]),
    ),
    activeHomeHabitsProvider.overrideWithValue(
      AsyncData<List<LocalHabit>>(<LocalHabit>[readHabit]),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWithValue(
      AsyncData<List<LocalHabitCheckin>>(checkins),
    ),
    activeHomeListsProvider.overrideWithValue(
      const AsyncData<List<LocalList>>(<LocalList>[]),
    ),
    activeHomeListItemsProvider.overrideWith(
      (_, _) => Stream<List<LocalListItem>>.value(const <LocalListItem>[]),
    ),
    activeHomeAllListItemsProvider.overrideWithValue(
      const AsyncData<List<LocalListItem>>(<LocalListItem>[]),
    ),
    activeHomeOutboxProvider.overrideWithValue(
      const AsyncData<List<LocalOutboxEvent>>(<LocalOutboxEvent>[]),
    ),
  ];
}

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

Future<ProviderContainer> _pumpPhase3Surface(
  WidgetTester tester, {
  required DateTime now,
  required List<Override> overrides,
  required Widget home,
  Size size = CoveWidth.phone,
  double textScale = 1.0,
  bool disableAnimations = false,
  bool boldText = false,
}) async {
  tester.view
    ..physicalSize = size * 2.0
    ..devicePixelRatio = 2.0;

  await tester.pumpWidget(const SizedBox.shrink());

  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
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
              child: home,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetWarnAtPercentNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
    V3MonthReportAutoOpenGate.resetTestState();
    V3DismissedReportSuggestionNotifier.resetTestState();
    V3ReportAutoOpenDismissedNotifier.resetTestState();
    V3HomeReportCardDismissedNotifier.resetTestState();
    V3HomePaydayCardDismissedNotifier.resetTestState();
  });

  // ===========================================================================
  // ITEM 1 — Five Canonical States End-to-End (Money, Income & Monthly Report)
  // ===========================================================================

  group('V3.3i Item 1 — Five Canonical States End-to-End (Money, Income & Report)', () {
    testWidgets(
      'State 1 — Today (Wed 21 Oct): Money overview -> Income page -> Past September report from Month picker',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        final fixture = V3MoneyFixtures.today();

        await withClock(Clock.fixed(fixture.now), () async {
          await _pumpPhase3Surface(
            tester,
            now: fixture.now,
            overrides: fixture.providerOverrides(
              loansSource: HistoricalFixtureLoansSource.standard2026(),
            ),
            home: const V3MoneyPage(),
          );

          // 1. Money overview in Today state (Wed 21 Oct).
          expect(find.text('Money'), findsWidgets);
          expect(find.text('October'), findsOneWidget);
          expect(find.text('INCOME'), findsOneWidget);
          expect(find.textContaining('5,50,000', findRichText: true), findsOneWidget);
          expect(
            find.textContaining('2 salaries · 1 freelance job', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('PAYDAY IN'), findsOneWidget);
          expect(find.textContaining('11 days', findRichText: true), findsOneWidget);
          expect(find.text('EXPENSES'), findsOneWidget);
          expect(find.textContaining('3,23,637', findRichText: true), findsOneWidget);
          expect(find.text('45%'), findsOneWidget);
          expect(find.text('43%'), findsOneWidget);
          expect(find.text('12%'), findsOneWidget);
          expect(find.text('LEFT TO SPEND'), findsOneWidget);
          expect(find.textContaining('11.6K', findRichText: true), findsOneWidget);
          expect(
            find.textContaining('runs out 27 Oct', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('BILLS LEFT'), findsOneWidget);
          expect(find.textContaining('3.6K', findRichText: true), findsOneWidget);
          expect(
            find.textContaining('Car insurance, tomorrow', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('LOAN-FREE IN'), findsOneWidget);
          expect(find.textContaining('Aug 2029', findRichText: true), findsOneWidget);
          expect(
            find.textContaining('34 EMIs to go', findRichText: true),
            findsOneWidget,
          );
          expect(find.byKey(V3MoneyPage.savedSoFarCardKey), findsNothing);

          // 2. Tap INCOME > to push V3IncomePage and verify Today words & numbers.
          await tester.tap(find.text('INCOME'));
          await tester.pumpAndSettle();

          expect(find.byKey(V3IncomePage.pageKey), findsOneWidget);
          expect(find.text('Income'), findsOneWidget);
          expect(find.text('UNPLANNED · OCTOBER'), findsOneWidget);
          expect(find.textContaining('5,50,000', findRichText: true), findsOneWidget);
          expect(find.text('WHERE IT CAME FROM'), findsOneWidget);
          expect(
            find.textContaining('Salary · You', findRichText: true),
            findsOneWidget,
          );
          expect(find.textContaining('3,20,000', findRichText: true), findsOneWidget);
          expect(
            find.textContaining('Salary · Ancy', findRichText: true),
            findsOneWidget,
          );
          expect(find.textContaining('1,90,000', findRichText: true), findsOneWidget);
          expect(
            find.textContaining('Logo for Ria’s café · You', findRichText: true),
            findsOneWidget,
          );
          expect(find.textContaining('40,000', findRichText: true), findsOneWidget);
          expect(find.text('WHERE THE PAY GOES'), findsOneWidget);
          expect(
            find.textContaining('5.1L salaries a month', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.textContaining(
              'Plan it before it blends into the month. Savings first.',
              findRichText: true,
            ),
            findsOneWidget,
          );
          expect(find.byKey(V3IncomePage.changeBudgetButtonKey), findsOneWidget);
          expect(find.byKey(V3IncomePage.giveItAJobButtonKey), findsNothing);

          // Pop back to Money overview -> open Month picker -> open September report.
          Navigator.of(tester.element(find.byKey(V3IncomePage.pageKey))).pop();
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(V3MoneyPage.monthPillKey));
          await tester.pumpAndSettle();
          expect(find.text('PICK A MONTH'), findsOneWidget);
          await tester.tap(
            find.byKey(V3MonthMenu.rowKey('2026-09')),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
          expect(find.text('September report'), findsOneWidget);
          expect(find.text('1 OCT 2026'), findsOneWidget);
          expect(find.text('SPENT IN SEPTEMBER'), findsOneWidget);
          expect(find.textContaining('46,180', findRichText: true), findsWidgets);
          expect(
            find.textContaining('₹3,820 under budget', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('Seen'), findsNWidgets(2));
        });
      },
    );

    testWidgets(
      'State 2 — Day one (Mon 1 Jun): Money Day-one onboarding, Income Day-one onboarding, and empty first-month report state',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        final fixture = V3MoneyFixtures.dayOne();

        await withClock(Clock.fixed(fixture.now), () async {
          final container = await _pumpPhase3Surface(
            tester,
            now: fixture.now,
            overrides: fixture.providerOverrides(),
            home: const V3MoneyPage(),
          );

          // 1. Money Day-one view.
          expect(find.text('Money'), findsWidgets);
          expect(find.byKey(V3MoneyPage.monthPillKey), findsNothing);
          expect(find.text('One look at your month'), findsOneWidget);
          expect(
            find.text('Add your pay and what goes out. Cove shows where it all goes.'),
            findsOneWidget,
          );
          expect(find.text('START HERE'), findsOneWidget);
          expect(find.text('Add your income'), findsOneWidget);
          expect(find.text('Add your bills'), findsOneWidget);
          expect(find.text('Add your loans'), findsOneWidget);
          expect(find.text('Skip any step. Nothing locks.'), findsOneWidget);
          expect(find.byKey(V3MoneyPage.incomeBlockKey), findsNothing);
          expect(find.byKey(V3MoneyPage.expensesBlockKey), findsNothing);

          // No completed report month exists on Day one.
          expect(container.read(v3ReportToOpenOnceProvider), isNull);
          expect(container.read(v3ReachableReportMonthsProvider), isEmpty);

          // 2. Pump V3IncomePage on Day one.
          await _pumpPhase3Surface(
            tester,
            now: fixture.now,
            overrides: fixture.providerOverrides(),
            home: const V3IncomePage(),
          );
          expect(find.text('Income'), findsOneWidget);
          expect(find.byKey(V3IncomePage.headerAddButtonKey), findsNothing);
          expect(find.text('Your pay plans the month'), findsOneWidget);
          expect(
            find.text('A fixed salary or money that varies. Cove plans around both.'),
            findsOneWidget,
          );
          expect(find.text('START HERE'), findsOneWidget);
          expect(find.text('Add your income'), findsOneWidget);
          // V3.12h (change 06): no partner step.
          expect(find.text('Ancy adds hers'), findsNothing);
          expect(find.text('Add one-time money'), findsOneWidget);

          // 3. Opening V3MonthReportSheet on an empty first month renders ₹0 with
          //    no previous-month comparison line and no Worth-it chips.
          await _pumpPhase3Surface(
            tester,
            now: fixture.now,
            overrides: fixture.providerOverrides(),
            home: Scaffold(
              backgroundColor: V3Colors.bg,
              body: Align(
                alignment: Alignment.bottomCenter,
                child: V3MonthReportSheet(
                  month: '2026-06',
                  onDismiss: () {},
                ),
              ),
            ),
          );
          expect(find.text('June report'), findsOneWidget);
          expect(find.text('SPENT IN JUNE'), findsOneWidget);
          expect(find.byKey(V3MonthReportSheet.comparisonLineKey), findsNothing);
          expect(find.text('Worth it?'), findsNothing);
        });
      },
    );

    testWidgets(
      'State 3 — Missed a payment (Mon 26 Oct): Money, Income & October report keep overdue ₹25,201 EMI out of day-to-day spends',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        final fixture = V3MoneyFixtures.missedPayment();

        await withClock(Clock.fixed(fixture.now), () async {
          await _pumpPhase3Surface(
            tester,
            now: fixture.now,
            overrides: fixture.providerOverrides(
              loansSource: HistoricalFixtureLoansSource.standard2026(),
            ),
            home: const V3MoneyPage(),
          );

          // 1. Money overview: ₹5,50,000 income, 6 days to payday, ₹3,33,178
          //    expenses (47,961 spends + 1,45,907 bills + 1,39,310 loans), ₹2K left to spend.
          expect(find.textContaining('5,50,000', findRichText: true), findsOneWidget);
          expect(find.textContaining('6 days', findRichText: true), findsOneWidget);
          expect(find.textContaining('3,33,178', findRichText: true), findsOneWidget);
          expect(find.textContaining('2K', findRichText: true), findsOneWidget);

          // 2. Open Income page: unaffected by missed EMI, shows 6 days to payday.
          await tester.tap(find.text('INCOME'));
          await tester.pumpAndSettle();
          expect(find.byKey(V3IncomePage.pageKey), findsOneWidget);
          expect(find.textContaining('5,50,000', findRichText: true), findsOneWidget);
          expect(find.textContaining('6 days', findRichText: true), findsOneWidget);
          expect(
            find.textContaining('5.1L salaries a month', findRichText: true),
            findsOneWidget,
          );

          // 3. Pump V3MonthReportSheet for '2026-10' under Missed payment:
          //    spent is strictly ₹47,961 (₹2,039 under budget), never ₹73,162.
          await _pumpPhase3Surface(
            tester,
            now: fixture.now,
            overrides: fixture.providerOverrides(
              loansSource: HistoricalFixtureLoansSource.standard2026(),
            ),
            home: Scaffold(
              backgroundColor: V3Colors.bg,
              body: Align(
                alignment: Alignment.bottomCenter,
                child: V3MonthReportSheet(
                  month: '2026-10',
                  onDismiss: () {},
                ),
              ),
            ),
          );
          expect(find.text('October report'), findsOneWidget);
          expect(find.textContaining('47,961', findRichText: true), findsWidgets);
          expect(
            find.textContaining('₹2,039 under budget', findRichText: true),
            findsOneWidget,
          );
          expect(find.textContaining('73,162', findRichText: true), findsNothing);
        });
      },
    );

    testWidgets(
      'State 4 — Over budget (Fri 30 Oct): Money −₹2.3K ran out 27 Oct, Income over-pay burnt overshoot, and October over-budget report',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        final over = V3MoneyFixtures.overBudget();
        final overPay = V3IncomeFixtures.overBudget();
        final octReport = V3ReportFixtures.octoberOverBudget();

        await withClock(Clock.fixed(over.now), () async {
          // 1. Money overview in Over budget state.
          await _pumpPhase3Surface(
            tester,
            now: over.now,
            overrides: over.providerOverrides(),
            home: const V3MoneyPage(),
          );
          expect(find.textContaining('5,50,000', findRichText: true), findsOneWidget);
          expect(find.textContaining('2 days', findRichText: true), findsOneWidget);
          expect(find.textContaining('3,37,557', findRichText: true), findsOneWidget);
          expect(find.textContaining('−₹2.3K', findRichText: true), findsOneWidget);
          expect(
            find.textContaining('ran out 27 Oct', findRichText: true),
            findsOneWidget,
          );

          // 2. Income page when pay plan overshoots regular pay (`−₹25.2K` in burnt).
          await _pumpPhase3Surface(
            tester,
            now: overPay.now,
            overrides: overPay.providerOverrides(),
            home: const V3IncomePage(),
          );
          expect(find.text('WHERE THE PAY GOES'), findsOneWidget);
          expect(
            find.bySemanticsLabel(RegExp(r'Unplanned −₹25\.2K')),
            findsOneWidget,
          );
          expect(
            find.textContaining(
              'Nothing moves till you pick.',
              findRichText: true,
            ),
            findsOneWidget,
          );
        });

        // 3. October over-budget report (`486:14738`).
        await withClock(Clock.fixed(octReport.moneyBase.now), () async {
          await _pumpPhase3Surface(
            tester,
            now: octReport.moneyBase.now,
            overrides: octReport.providerOverrides(),
            size: const Size(411, 2800),
            home: Scaffold(
              backgroundColor: V3Colors.bg,
              body: Align(
                alignment: Alignment.bottomCenter,
                child: V3MonthReportSheet(
                  month: '2026-10',
                  onDismiss: () {},
                ),
              ),
            ),
          );
          expect(find.text('October report'), findsOneWidget);
          expect(find.text('1 NOV 2026'), findsOneWidget);
          expect(find.textContaining('52,340', findRichText: true), findsWidgets);
          expect(
            find.textContaining('₹2,340 over budget', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.textContaining('₹6,160 more than September', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('Over budget'), findsOneWidget);
          expect(find.text('FOR NOVEMBER'), findsOneWidget);
          expect(
            find.text('Eating out was nearly twice its budget.'),
            findsOneWidget,
          );
          expect(
            find.textContaining('Cove suggests ₹6,000', findRichText: true),
            findsOneWidget,
          );
        });
      },
    );

    testWidgets(
      'State 5 — Month end (Sun 1 Nov): Auto-opens October report once over Money, shows Payday Today ₹5,10,000, and Income shows November & past October',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        final monthEnd = V3MoneyFixtures.monthEnd();

        await withClock(Clock.fixed(monthEnd.now), () async {
          await _pumpPhase3Surface(
            tester,
            now: monthEnd.now,
            overrides: monthEnd.providerOverrides(
              loansSource: HistoricalFixtureLoansSource.standard2026(),
            ),
            home: V3Shell(
              selected: V3NavPlace.money,
              onSelect: (_) {},
              onAdd: () {},
            ),
          );
          await tester.pumpAndSettle();

          // 1. October report auto-opens once on 1 Nov over the shell.
          expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
          expect(find.text('October report'), findsOneWidget);

          // Dismiss via grabber ("Later") and verify Money overview on 1 Nov.
          await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
          await tester.pumpAndSettle();
          expect(find.byKey(V3MonthReportSheet.sheetKey), findsNothing);

          expect(find.text('Money'), findsWidgets);
          expect(find.text('November'), findsOneWidget);
          expect(find.textContaining('5,10,000', findRichText: true), findsOneWidget);
          expect(find.text('2 salaries'), findsOneWidget);
          expect(find.text('Today'), findsOneWidget);
          expect(find.textContaining('2,85,217', findRichText: true), findsOneWidget);
          expect(find.textContaining('50K', findRichText: true), findsWidgets);
          expect(
            find.textContaining('Rent, tomorrow', findRichText: true),
            findsOneWidget,
          );

          // 2. Tap INCOME > on 1 Nov -> shows THIS MONTH ₹5,10,000 & Payday Today.
          await tester.tap(find.text('INCOME'));
          await tester.pumpAndSettle();
          expect(find.byKey(V3IncomePage.pageKey), findsOneWidget);
          expect(find.textContaining('· NOVEMBER'), findsOneWidget);
          expect(find.text('/₹5,10,000'), findsOneWidget);
          expect(
            find.text('Payday in · Today', findRichText: true),
            findsOneWidget,
          );

          // 3. Viewing completed October on V3IncomePage shows OCTOBER ₹5,50,000.
          await _pumpPhase3Surface(
            tester,
            now: monthEnd.now,
            overrides: monthEnd.providerOverrides(selectedMonth: '2026-10'),
            home: const V3IncomePage(monthOverride: '2026-10'),
          );
          expect(find.textContaining('· OCTOBER'), findsOneWidget);
          expect(
            find.text('₹5,50,000 this month', findRichText: true),
            findsOneWidget,
          );
        });
      },
    );
  });

  // ===========================================================================
  // ITEM 2 — Numbers Agree Across Home, Money, Income, Spends & Report
  // ===========================================================================

  group('V3.3i Item 2 — Numbers Agree Across Home, Money, Income, Spends & Report', () {
    for (final (label, fixture) in <(String, V3MoneyFixture)>[
      ('Today · 21 Oct', V3MoneyFixtures.today()),
      ('Over budget · 30 Oct', V3MoneyFixtures.overBudget()),
    ]) {
      testWidgets(
        'All shared figures agree across Home, Money, Income, Spends, and Report ($label)',
        (tester) async {
          addTearDown(tester.view.reset);
          await loadV3GoldenAssets(tester);

          final overrides = <Override>[
            ...fixture.providerOverrides(
              loansSource: HistoricalFixtureLoansSource.standard2026(),
            ),
            ..._homeSupportOverrides(fixture),
          ];

          await withClock(Clock.fixed(fixture.now), () async {
            final container = ProviderContainer(overrides: overrides);
            addTearDown(container.dispose);

            const month = '2026-10';
            final homeSpent = container.read(v3SpentWidgetDataProvider);
            final homeBills = container.read(v3BillsWidgetDataProvider);
            final homeLoanFree = container.read(v3LoanFreeWidgetDataProvider);

            final moneyIncome =
                container.read(v3IncomeFiguresForMonthProvider(month));
            final moneyPayday = container.read(v3PaydayProvider);
            final moneySplit =
                container.read(v3MoneyOverviewSplitForMonthProvider(month));
            final moneyPayPlan =
                container.read(v3PayPlanForMonthProvider(month));
            final moneyBills =
                container.read(v3MoneyBillsForMonthProvider(month));
            final moneyLoans =
                container.read(v3MoneyLoansForMonthProvider(month));
            final keypadPair =
                container.read(v3KeypadMoneyLeftPairProvider(0.0));

            final spendTotals =
                container.read(v3MonthSpendTotalsProvider(month));
            final whoSpent = container.read(v3WhoSpentForMonthProvider(month));
            final report = container.read(v3ReportForMonthProvider(month));

            // 1. Provider-level mathematical agreement across all 5 modules:
            // - Spent: Home == Spends == Money overview Split.others == Report header & What moved
            expect(
              moneyAmountInPaise(homeSpent.spent),
              equals(moneyAmountInPaise(spendTotals.spent)),
            );
            expect(
              moneyAmountInPaise(moneySplit.others),
              equals(moneyAmountInPaise(spendTotals.spent)),
            );
            expect(
              moneyAmountInPaise(report.header.spent),
              equals(moneyAmountInPaise(spendTotals.spent)),
            );
            expect(
              moneyAmountInPaise(report.whatMoved.spent.amount),
              equals(moneyAmountInPaise(spendTotals.spent)),
            );

            // - Budget & Left to spend: Home == Spends == Money PayPlan == Report
            expect(
              moneyAmountInPaise(homeSpent.budget!),
              equals(moneyAmountInPaise(spendTotals.budget!)),
            );
            expect(
              moneyAmountInPaise(moneyPayPlan.spendBudget),
              equals(moneyAmountInPaise(spendTotals.budget!)),
            );
            expect(
              moneyAmountInPaise(report.header.budget!),
              equals(moneyAmountInPaise(spendTotals.budget!)),
            );
            final signedBudgetLeft = spendTotals.budget! - spendTotals.spent;
            expect(homeSpent.isOverBudget, equals(spendTotals.isOverBudget));
            expect(report.header.isOverBudget, equals(spendTotals.isOverBudget));

            // - Cashflow Left: Money Split.left == Keypad Money left == Report IncomeAndExpenses.left
            expect(
              moneyAmountInPaise(moneySplit.left),
              equals(moneyAmountInPaise(keypadPair.before)),
            );
            expect(
              moneyAmountInPaise(report.incomeAndExpenses.left),
              equals(moneyAmountInPaise(moneySplit.left)),
            );

            // - Income: Money == Income page == Report IncomeAndExpenses.income
            expect(
              moneyAmountInPaise(report.incomeAndExpenses.income),
              equals(moneyAmountInPaise(moneyIncome.incomeThisMonth)),
            );
            final landedItemsSum = moneyIncome.landedItems.fold<double>(
              0.0,
              (sum, i) => sum + (i.visibleAmount ?? 0.0),
            );
            expect(
              moneyAmountInPaise(landedItemsSum),
              equals(moneyAmountInPaise(moneyIncome.incomeThisMonth)),
            );

            // - Expenses: Money Split.expenses == Report IncomeAndExpenses.expenses == spends + bills + loans
            expect(
              moneyAmountInPaise(report.incomeAndExpenses.expenses),
              equals(moneyAmountInPaise(moneySplit.expenses)),
            );
            expect(
              moneyAmountInPaise(moneySplit.expenses),
              equals(
                moneyAmountInPaise(
                  spendTotals.spent + moneyBills.total + moneyLoans.emisPerMonth,
                ),
              ),
            );

            // - Bills: Home Bills == Money Bills == PayPlan Bills
            expect(
              moneyAmountInPaise(homeBills.totalMonthAmount),
              equals(moneyAmountInPaise(moneyBills.total)),
            );
            expect(
              moneyAmountInPaise(homeBills.leftAmount),
              equals(moneyAmountInPaise(moneyBills.left)),
            );
            expect(
              moneyAmountInPaise(moneyPayPlan.bills),
              equals(moneyAmountInPaise(moneyBills.total)),
            );

            // - Loans: Home Loan-free == Money Loans == PayPlan Loans == Report Loans left
            expect(
              homeLoanFree?.lastInstalmentMonth,
              equals(moneyLoans.loanFreeDate),
            );
            expect(
              moneyAmountInPaise(moneyPayPlan.loans),
              equals(moneyAmountInPaise(moneyLoans.emisPerMonth)),
            );
            expect(
              moneyAmountInPaise(report.whatMoved.loansLeft.amount),
              equals(moneyAmountInPaise(moneyLoans.remainingBalance)),
            );

            // - Who spent: Spends == Report
            expect(
              moneyAmountInPaise(report.whoSpent.viewer.amount),
              equals(moneyAmountInPaise(whoSpent.viewer.amount)),
            );
            expect(
              moneyAmountInPaise(report.whoSpent.partner.amount),
              equals(moneyAmountInPaise(whoSpent.partner.amount)),
            );

            // 2. UI-level rendered string comparison across all 5 mounted surfaces!
            final fullIncomeStr = formatCoveAmount(moneyIncome.incomeThisMonth);
            final fullExpensesStr = formatCoveAmount(moneySplit.expenses);
            final fullSpentStr = formatCoveAmount(spendTotals.spent);
            final compactSpentStr =
                formatCoveAmount(spendTotals.spent, compact: true);
            final compactBudgetStr =
                formatCoveAmount(spendTotals.budget!, compact: true);
            final compactBudgetLeftStr =
                formatCoveCurrency(signedBudgetLeft, '₹', compact: true);
            final compactBillsLeftStr =
                formatCoveAmount(moneyBills.left, compact: true);
            final paydayValueStr = moneyPayday.valueLabel;

            // (a) Mount Home
            await _pumpPhase3Surface(
              tester,
              now: fixture.now,
              overrides: overrides,
              home: const V3Home(),
            );
            expect(
              find.textContaining(compactSpentStr, findRichText: true),
              findsWidgets,
            );
            // V3.12f: over budget, Home's Spent shows "₹X over" instead
            // of the budget.
            expect(
              find.textContaining(
                spendTotals.isOverBudget
                    ? '₹${formatCoveAmount(spendTotals.overBy, compact: true)} over'
                    : compactBudgetStr,
                findRichText: true,
              ),
              findsWidgets,
            );
            expect(
              find.textContaining(compactBillsLeftStr, findRichText: true),
              findsWidgets,
            );
            expect(
              find.textContaining('Aug ’29', findRichText: true),
              findsOneWidget,
            );

            // (b) Mount Money overview
            await _pumpPhase3Surface(
              tester,
              now: fixture.now,
              overrides: overrides,
              home: const V3MoneyPage(),
            );
            expect(
              find.textContaining(fullIncomeStr, findRichText: true),
              findsOneWidget,
            );
            expect(
              find.textContaining(fullExpensesStr, findRichText: true),
              findsOneWidget,
            );
            expect(
              find.textContaining(paydayValueStr, findRichText: true),
              findsOneWidget,
            );
            expect(
              find.textContaining(compactBudgetLeftStr, findRichText: true),
              findsOneWidget,
            );
            expect(
              find.textContaining(compactBillsLeftStr, findRichText: true),
              findsWidgets,
            );
            expect(
              find.textContaining('Aug 2029', findRichText: true),
              findsOneWidget,
            );
            expect(
              find.textContaining('34 EMIs to go', findRichText: true),
              findsOneWidget,
            );

            // (c) Mount Income page
            await _pumpPhase3Surface(
              tester,
              now: fixture.now,
              overrides: overrides,
              home: const V3IncomePage(),
            );
            expect(
              find.textContaining(fullIncomeStr, findRichText: true),
              findsOneWidget,
            );
            expect(
              find.textContaining(paydayValueStr, findRichText: true),
              findsOneWidget,
            );

            // (d) Mount Spends page
            await _pumpPhase3Surface(
              tester,
              now: fixture.now,
              overrides: overrides,
              size: const Size(411, 2200),
              home: const V3SpendsPage(),
            );
            expect(
              find.textContaining(fullSpentStr, findRichText: true),
              findsWidgets,
            );
            expect(
              find.textContaining('1,45,907', findRichText: true),
              findsOneWidget,
            );
            expect(
              find.textContaining(
                formatCoveAmount(whoSpent.viewer.amount),
                findRichText: true,
              ),
              findsWidgets,
            );
            expect(
              find.textContaining(
                formatCoveAmount(whoSpent.partner.amount),
                findRichText: true,
              ),
              findsWidgets,
            );

            // (e) Mount Monthly Report sheet
            await _pumpPhase3Surface(
              tester,
              now: fixture.now,
              overrides: overrides,
              size: const Size(411, 2800),
              home: Scaffold(
                backgroundColor: V3Colors.bg,
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: V3MonthReportSheet(
                    month: month,
                    onDismiss: () {},
                  ),
                ),
              ),
            );
            expect(
              find.textContaining(fullSpentStr, findRichText: true),
              findsWidgets,
            );
            expect(
              find.textContaining(fullIncomeStr, findRichText: true),
              findsOneWidget,
            );
            expect(
              find.textContaining(fullExpensesStr, findRichText: true),
              findsOneWidget,
            );
            expect(
              find.textContaining(
                formatCoveAmount(whoSpent.viewer.amount),
                findRichText: true,
              ),
              findsOneWidget,
            );
            expect(
              find.textContaining(
                formatCoveAmount(whoSpent.partner.amount),
                findRichText: true,
              ),
              findsOneWidget,
            );
          });
        },
      );
    }
  });

  // ===========================================================================
  // ITEM 3 — Accessibility: Screen Reader Order, Tap Targets, Contrast & Motion
  // ===========================================================================

  group('V3.3i Item 3 — Accessibility: Screen Reader Order, Tap Targets, Contrast & Reduce Motion', () {
    testWidgets(
      'Screen-reader reading order on Money, Income, Report, Add/Edit Income, and Give it a job',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        addTearDown(tester.view.reset);
        try {
          await loadV3GoldenAssets(tester);
          final today = V3MoneyFixtures.today();
          final monthEnd = V3MoneyFixtures.monthEnd();
          final octReport = V3ReportFixtures.octoberOverBudget();

          // 1. V3MoneyPage reading order: Money -> October -> Income -> SplitBars -> Expenses -> Cards -> Nav
          await withClock(Clock.fixed(today.now), () async {
            await _pumpPhase3Surface(
              tester,
              now: today.now,
              overrides: today.providerOverrides(),
              size: const Size(411, 1400),
              home: const V3MoneyPage(),
            );
            final labels = _nonEmptySemanticLabels(tester);
            int idxOf(String needle) =>
                labels.indexWhere((s) => s.contains(needle));

            final titleIdx = idxOf('Money');
            final monthIdx = idxOf('October');
            final incomeIdx = idxOf('Income: ₹5,50,000');
            final splitIdx = idxOf('Where the income went');
            final expensesIdx = idxOf('Expenses: ₹3,23,637');
            final leftCardIdx = idxOf('Left to spend:');
            final billsCardIdx = idxOf('Bills left:');
            final loanCardIdx = idxOf('Loan-free in');
            final navHomeIdx = labels.lastIndexWhere((s) => s.contains('Home'));

            expect(titleIdx, greaterThanOrEqualTo(0));
            expect(monthIdx, greaterThan(titleIdx));
            expect(incomeIdx, greaterThan(monthIdx));
            expect(splitIdx, greaterThan(incomeIdx));
            expect(expensesIdx, greaterThan(splitIdx));
            expect(leftCardIdx, greaterThan(expensesIdx));
            expect(billsCardIdx, greaterThan(leftCardIdx));
            expect(loanCardIdx, greaterThan(billsCardIdx));
            expect(navHomeIdx, greaterThan(loanCardIdx));

            // 2. V3IncomePage reading order: Income -> Add income -> This month -> Where it came from -> rows -> Where the pay goes -> Change budget -> Nav
            await _pumpPhase3Surface(
              tester,
              now: today.now,
              overrides: today.providerOverrides(),
              size: const Size(411, 1400),
              home: const V3IncomePage(),
            );
            final incLabels = _nonEmptySemanticLabels(tester);
            int incIdx(String needle) =>
                incLabels.indexWhere((s) => s.contains(needle));

            final incTitleIdx = incLabels.indexOf('Income');
            final addBtnIdx = incIdx('Add income');
            final heroIdx = incIdx('UNPLANNED · OCTOBER');
            final fromHdrIdx = incIdx('WHERE IT CAME FROM');
            final row1Idx = incIdx('Salary · You');
            final payHdrIdx = incIdx('WHERE THE PAY GOES');
            final payBarsIdx = incIdx('Where the pay goes:');
            final changeBudIdx = incIdx('Change budget');
            final incNavHomeIdx =
                incLabels.lastIndexWhere((s) => s.contains('Home'));

            // V3.13c: Back, the title beside it, then Add on the right.
            final incBackIdx = incLabels.indexOf('Back');
            expect(incBackIdx, greaterThanOrEqualTo(0));
            expect(incTitleIdx, incBackIdx + 1);
            expect(addBtnIdx, greaterThan(incTitleIdx));
            expect(heroIdx, greaterThan(addBtnIdx));
            // V3.16f: Change budget sits on the top card, before the lists.
            expect(changeBudIdx, greaterThan(heroIdx));
            expect(fromHdrIdx, greaterThan(changeBudIdx));
            expect(row1Idx, greaterThan(fromHdrIdx));
            expect(payHdrIdx, greaterThan(row1Idx));
            expect(payBarsIdx, greaterThan(payHdrIdx));
            expect(incNavHomeIdx, greaterThan(payBarsIdx));

            // 3. V3AddIncomeSheet reading order: Every month / One-time -> New income -> fields -> Save income
            await _pumpPhase3Surface(
              tester,
              now: today.now,
              overrides: today.providerOverrides(),
              size: const Size(411, 1400),
              home: Scaffold(
                backgroundColor: V3Colors.bg,
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: V3AddIncomeSheet(
                    initialKind: IncomeKind.monthly,
                    initialDraft: const V3AddIncomeDraft(rawAmount: '320000'),
                    onClose: (_) {},
                  ),
                ),
              ),
            );
            final addLabels = _nonEmptySemanticLabels(tester);
            int addIdx(String needle) =>
                addLabels.indexWhere((s) => s.contains(needle));
            expect(addIdx('Every month'), lessThan(addIdx('New income')));
            expect(addIdx('New income'), lessThan(addIdx('Income name')));
            expect(addIdx('Income name'), lessThan(addIdx('Every month amount')));
            expect(addIdx('Every month amount'), lessThan(addIdx('Save income')));
          });

          // 4. V3MonthReportSheet & V3GiveItAJobSheet reading order
          await withClock(Clock.fixed(octReport.moneyBase.now), () async {
            await _pumpPhase3Surface(
              tester,
              now: octReport.moneyBase.now,
              overrides: octReport.providerOverrides(),
              size: const Size(411, 2800),
              home: Scaffold(
                backgroundColor: V3Colors.bg,
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: V3MonthReportSheet(
                    month: '2026-10',
                    onDismiss: () {},
                  ),
                ),
              ),
            );
            final repLabels = _nonEmptySemanticLabels(tester);
            int repIdx(String needle) =>
                repLabels.indexWhere((s) => s.contains(needle));

            final rTitle = repIdx('October report');
            final rHero = repIdx('Spent in October');
            final rMoved = repIdx('What moved');
            final rIncExp = repIdx('Income and expenses');
            final rWho = repIdx('Who spent');
            final rWhere = repIdx('Where it went');
            final rBig = repIdx('Biggest spends');
            final rOver = repIdx('Over budget');
            final rNov = repIdx('FOR NOVEMBER');
            final rDate = repIdx('Money date');
            final rSeen = repIdx('Mark as seen');

            expect(rTitle, greaterThanOrEqualTo(0));
            expect(rHero, greaterThan(rTitle));
            expect(rMoved, greaterThan(rHero));
            expect(rIncExp, greaterThan(rMoved));
            expect(rWho, greaterThan(rIncExp));
            expect(rWhere, greaterThan(rWho));
            expect(rBig, greaterThan(rWhere));
            expect(rOver, greaterThan(rBig));
            expect(rNov, greaterThan(rOver));
            expect(rDate, greaterThan(rNov));
            expect(rSeen, greaterThan(rDate));

            await _pumpPhase3Surface(
              tester,
              now: monthEnd.now,
              overrides: monthEnd.providerOverrides(
                goals: V3IncomeFixtures.sampleGoals,
              ),
              size: const Size(411, 1400),
              home: Scaffold(
                backgroundColor: V3Colors.bg,
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: V3GiveItAJobSheet(
                    monthOverride: '2026-11',
                    onDismiss: () {},
                  ),
                ),
              ),
            );
            final jobLabels = _nonEmptySemanticLabels(tester);
            int jobIdx(String needle) =>
                jobLabels.indexWhere((s) => s.contains(needle));
            expect(jobIdx('Plan it'), lessThan(jobIdx('UNPLANNED')));
            expect(jobIdx('UNPLANNED'), lessThan(jobIdx('Emergency fund')));
            expect(jobIdx('Emergency fund'), lessThan(jobIdx('Give ₹50K a job')));
            expect(jobIdx('Give ₹50K a job'), lessThan(jobIdx('Not now')));
          });
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'Every Phase 3 screen, sheet, picker & inline custom category editor meets >= 44x44dp / 48x48dp tap targets, labeled targets, and text contrast',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        addTearDown(tester.view.reset);
        try {
          await loadV3GoldenAssets(tester);
          final allPhase3Surfaces = [
            ...buildV3Phase3ScreenA11ySurfaces(),
            ...buildV3Phase3SheetA11ySurfaces(),
            ...buildV3Phase3AddFlowA11ySurfaces(),
          ];

          for (final surface in allPhase3Surfaces) {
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

              expect(
                _nonEmptySemanticLabels(tester),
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
              await expectLater(tester, meetsGuideline(textContrastGuideline));

              // Also check inline "+ New" custom category editor tap target on V3AddIncomeSheet.
              if (surface.id == 'v3_add_income_monthly_sheet') {
                await tester.tap(
                  find.byKey(V3IncomeCategoryChips.addNewChipKey),
                );
                await tester.pumpAndSettle();
                await expectLater(
                  tester,
                  meetsGuideline(androidTapTargetGuideline),
                );
                await expectLater(
                  tester,
                  meetsGuideline(labeledTapTargetGuideline),
                );
              }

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
      'Reduce Motion: V3SplitBars snaps to settled geometry on frame 0 and V3MonthReportSheet.show opens with zero running animations',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        tester.view
          ..physicalSize = const Size(400, 320)
          ..devicePixelRatio = 1.0;

        final normalBoundary = GlobalKey();
        final reducedBoundary = GlobalKey();
        final splitItems = V3MoneyFixtures.today()
            .overviewSplitForMonth()
            .toVisibleSplitBarItems();

        Future<ByteData> capturePng(GlobalKey key) async {
          final ro =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image =
              await tester.runAsync(() => ro.toImage(pixelRatio: 1.0));
          final bytes = await tester.runAsync(
            () => image!.toByteData(format: ui.ImageByteFormat.png),
          );
          image!.dispose();
          return bytes!;
        }

        // 1. Normal motion: frame 0 starts animating; settled reaches final staircase.
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: false),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: RepaintBoundary(
                key: normalBoundary,
                child: ColoredBox(
                  color: V3Colors.bg,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: V3SplitBars(items: splitItems),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.hasRunningAnimations, isTrue);
        final frame0Animated = await capturePng(normalBoundary);
        await tester.pumpAndSettle();
        final settledBytes = await capturePng(normalBoundary);
        expect(
          frame0Animated.buffer.asUint8List(),
          isNot(equals(settledBytes.buffer.asUint8List())),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        // 2. Reduce motion: frame 0 immediately matches settled staircase with
        //    hasRunningAnimations == false.
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: RepaintBoundary(
                key: reducedBoundary,
                child: ColoredBox(
                  color: V3Colors.bg,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: V3SplitBars(items: splitItems),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.hasRunningAnimations, isFalse);
        final frame0Reduced = await capturePng(reducedBoundary);
        expect(
          frame0Reduced.buffer.asUint8List(),
          equals(settledBytes.buffer.asUint8List()),
        );

        // 3. V3MonthReportSheet.show honours disableAnimations: true (zero running
        //    animations on sheet open and internal bars).
        final octReport = V3ReportFixtures.octoberOverBudget();
        tester.view
          ..physicalSize = CoveWidth.phone * 2.0
          ..devicePixelRatio = 2.0;

        late BuildContext hostContext;
        await withClock(Clock.fixed(octReport.moneyBase.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: octReport.providerOverrides(),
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

          // ignore: unawaited_futures
          V3MonthReportSheet.show(
            context: hostContext,
            month: '2026-10',
          );
          await tester.pump();
          expect(tester.hasRunningAnimations, isFalse);
          expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);
        });
      },
    );
  });

  // ===========================================================================
  // ITEM 4 — Responsive at 320 / 411 / 840dp, Report Scroll & Staircase @ 320dp
  // ===========================================================================

  group('V3.3i Item 4 — Responsive 320 / 411 / 840, Report Sheet Scroll & Staircase @ 320dp', () {
    testWidgets(
      'No overflow, text clip, or ellipsis across 320dp, 411dp, and 840dp (1.0x and 2.0x + boldText) on all Phase 3 screens & sheets',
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
          ...buildV3Phase3ScreenA11ySurfaces(),
          ...buildV3Phase3SheetA11ySurfaces(),
          ...buildV3Phase3AddFlowA11ySurfaces(),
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

                // At 840dp, verify Money & Income stay centred inside AppShell bounds.
                if (size == foldSize && scale == 1.0) {
                  if (surface.id == 'v3_money_page') {
                    final rect =
                        tester.getRect(find.byKey(V3MoneyPage.pageKey));
                    expect(rect.width, lessThanOrEqualTo(540.5));
                    expect(rect.center.dx, closeTo(420.0, 1.0));
                  } else if (surface.id == 'v3_income_page') {
                    final rect =
                        tester.getRect(find.byKey(V3IncomePage.pageKey));
                    expect(rect.width, lessThanOrEqualTo(540.5));
                    expect(rect.center.dx, closeTo(420.0, 1.0));
                  }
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
      'V3MonthReportSheet scrolls cleanly all the way to the end ("Money date" & "Mark as seen") at 320dp (1.0x and 2.0x)',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);
        final octReport = V3ReportFixtures.octoberOverBudget();
        const coverViewport = Size(320, 640);

        for (final scale in const <double>[1.0, 2.0]) {
          final scrollController = ScrollController();
          addTearDown(scrollController.dispose);

          await withClock(Clock.fixed(octReport.moneyBase.now), () async {
            await _pumpPhase3Surface(
              tester,
              now: octReport.moneyBase.now,
              overrides: octReport.providerOverrides(),
              size: coverViewport,
              textScale: scale,
              home: Scaffold(
                backgroundColor: V3Colors.bg,
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: V3MonthReportSheet(
                    month: '2026-10',
                    scrollController: scrollController,
                    onDismiss: () {},
                  ),
                ),
              ),
            );

            expect(scrollController.hasClients, isTrue);
            expect(scrollController.position.maxScrollExtent, greaterThan(600.0));

            // Scroll all the way to the bottom at 320dp.
            scrollController.jumpTo(scrollController.position.maxScrollExtent);
            await tester.pumpAndSettle();

            _assertNoTextClipOrEllipsis(
              tester,
              contextLabel: 'V3MonthReportSheet bottom @ 320dp @ ${scale}x',
            );

            final markBtn = find.byKey(V3MonthReportSheet.markAsSeenButtonKey);
            expect(markBtn, findsOneWidget);
            final btnRect = tester.getRect(markBtn);
            expect(btnRect.left, greaterThanOrEqualTo(0.0));
            expect(btnRect.right, lessThanOrEqualTo(coverViewport.width));
            expect(btnRect.top, greaterThanOrEqualTo(0.0));
            expect(btnRect.bottom, lessThanOrEqualTo(coverViewport.height));
            expect(btnRect.height, greaterThanOrEqualTo(44.0));
          });

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        }
      },
    );

    testWidgets(
      'Staircase bars (V3SplitBars) never collide with their amount or bucket labels at 320dp (1.0x and 2.0x)',
      (tester) async {
        addTearDown(tester.view.reset);
        await loadV3GoldenAssets(tester);

        final today = V3MoneyFixtures.today();
        final overPay = V3IncomeFixtures.overBudget();
        final withSavingsSplit = today.overviewSplitForMonth(
          savingsSource: HistoricalFixtureSavingsSource.standard2026(),
        );
        final withSavingsPlan = today.payPlanForMonth(
          savingsSource: HistoricalFixtureSavingsSource.standard2026(),
        );

        final datasets = <(String, List<V3SplitBarItem>)>[
          ('money_today_4bars', today.overviewSplitForMonth().toVisibleSplitBarItems()),
          ('money_with_savings_5bars', withSavingsSplit.toVisibleSplitBarItems()),
          ('income_today_4bars', today.payPlanForMonth().toIncomePageSplitBarItems()),
          ('income_with_savings_5bars', withSavingsPlan.toIncomePageSplitBarItems()),
          ('income_over_pay_overshoot', overPay.payPlanForMonth().toIncomePageSplitBarItems()),
        ];

        // At 320dp screen width with 20dp horizontal page margins, V3SplitBars
        // receives contentWidth = 280dp. Verify both rendered overflow-free
        // pump AND exact geometric non-intersection of every vertical tick bar
        // against every amount caption, right-aligned label, and horizontal rule!
        const contentWidth = 280.0; // 320 - 2 * 20dp

        for (final (name, items) in datasets) {
          for (final scale in const <double>[1.0, 2.0]) {
            tester.view
              ..physicalSize = CoveWidth.cover * 2.0
              ..devicePixelRatio = 2.0;

            await tester.pumpWidget(
              MediaQuery(
                data: MediaQueryData(
                  size: CoveWidth.cover,
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true,
                ),
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: buildV3GoldenTheme(),
                  home: Scaffold(
                    backgroundColor: V3Colors.bg,
                    body: Padding(
                      padding: const EdgeInsets.all(V3Space.pageMargin),
                      child: V3SplitBars(items: items),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            final paintFinder = find.descendant(
              of: find.byType(V3SplitBars),
              matching: find.byType(CustomPaint),
            );
            final canvasSize = tester.getSize(paintFinder);
            expect(canvasSize.width, closeTo(contentWidth, 0.5));

            // Reconstruct the exact layout geometry at 280dp and assert:
            // 1. Amount rect and Label rect on the same tier never overlap and
            //    stay strictly within [0, 280].
            // 2. Every vertical tick line segment (x, y1..y2) has zero
            //    intersection with every tier's amount rect and label rect!
            final scaler = TextScaler.linear(scale);
            final sumAmounts = items.fold<double>(
              0.0,
              (s, e) => s + math.max(0.0, e.amount.toDouble()),
            );
            final denom = sumAmounts > 0 ? sumAmounts : 1.0;

            var maxHeaderH = 0.0;
            var anyStack = false;
            for (final item in items) {
              final caption = item.captionOverride ??
                  formatCoveCurrency(item.amount, '₹', compact: true);
              final amtP = TextPainter(
                text: TextSpan(
                  text: caption,
                  style: V3Text.monoRow.copyWith(fontWeight: FontWeight.w500),
                ),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                maxLines: 1,
              )..layout(maxWidth: contentWidth);
              final lblP = TextPainter(
                text: TextSpan(
                  text: item.label.toUpperCase(),
                  style: V3Text.tinyCaps,
                ),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                maxLines: 1,
              )..layout(maxWidth: contentWidth);
              final stacked = amtP.width + V3Space.sm + lblP.width > contentWidth;
              if (stacked) anyStack = true;
              final h = stacked
                  ? amtP.height + V3Space.xxs + lblP.height
                  : math.max(amtP.height, lblP.height);
              if (h > maxHeaderH) maxHeaderH = h;
            }

            final isScaled = scale > 1.0;
            final double stepHeight;
            final double ruleOffset;
            if (!isScaled && !anyStack) {
              stepHeight = V3Size.splitBarsStep;
              ruleOffset = V3Size.todayPillHeight;
            } else {
              ruleOffset = maxHeaderH + V3Space.xs;
              stepHeight = math.max(
                V3Size.splitBarsStep,
                ruleOffset + V3Space.md,
              );
            }

            final labelRects = <Rect>[];
            final tierBounds = <({
              double sliceStart,
              double sliceWidth,
              double occupiedLeft,
              double clearTop,
              double ticksTop,
              double amount,
            })>[];

            var cumX = 0.0;
            for (var i = 0; i < items.length; i++) {
              final item = items[i];
              final amt = math.max(0.0, item.amount.toDouble());
              final sliceW = (amt / denom).clamp(0.0, 1.0) * contentWidth;
              final sliceStart = cumX;
              cumX += sliceW;

              final tierTop = i * stepHeight;
              final ruleY = tierTop + ruleOffset;
              final ticksTop = ruleY + V3Space.navPadding;
              final caption = item.captionOverride ??
                  formatCoveCurrency(item.amount, '₹', compact: true);

              final amtP = TextPainter(
                text: TextSpan(
                  text: caption,
                  style: V3Text.monoRow.copyWith(fontWeight: FontWeight.w500),
                ),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                maxLines: 1,
              )..layout(maxWidth: contentWidth);
              final lblP = TextPainter(
                text: TextSpan(
                  text: item.label.toUpperCase(),
                  style: V3Text.tinyCaps,
                ),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                maxLines: 1,
              )..layout(maxWidth: contentWidth);

              final minSpan = amtP.width + V3Space.sm + lblP.width;
              final stacked = minSpan > contentWidth;
              final maxStart = stacked
                  ? math.max(0.0, contentWidth - math.max(amtP.width, lblP.width))
                  : math.max(0.0, contentWidth - minSpan);
              final headerStart = math.min(sliceStart, maxStart);
              final ruleStart = math.min(sliceStart, headerStart);
              final labelLeft = stacked
                  ? math.max(0.0, contentWidth - lblP.width)
                  : math.max(
                      headerStart + amtP.width + V3Space.xs,
                      contentWidth - lblP.width,
                    );

              final Rect amtRect;
              final Rect lblRect;
              if (stacked) {
                final lblY = math.max(0.0, ruleY - lblP.height - V3Space.xxs);
                final amtY = math.max(0.0, lblY - amtP.height - V3Space.xxs);
                amtRect = Rect.fromLTWH(headerStart, amtY, amtP.width, amtP.height);
                lblRect = Rect.fromLTWH(labelLeft, lblY, lblP.width, lblP.height);
              } else {
                final amtY = math.max(0.0, ruleY - amtP.height - V3Space.xxs);
                final lblY = math.max(0.0, ruleY - lblP.height - V3Space.xxs);
                amtRect = Rect.fromLTWH(headerStart, amtY, amtP.width, amtP.height);
                lblRect = Rect.fromLTWH(labelLeft, lblY, lblP.width, lblP.height);
              }

              expect(
                amtRect.left,
                greaterThanOrEqualTo(-0.1),
                reason: '$name @ ${scale}x tier $i amount inside left bound',
              );
              expect(
                lblRect.right,
                lessThanOrEqualTo(contentWidth + 0.5),
                reason: '$name @ ${scale}x tier $i label inside right bound',
              );
              expect(
                amtRect.overlaps(lblRect),
                isFalse,
                reason:
                    '$name @ ${scale}x tier $i amount $amtRect must not collide with label $lblRect',
              );

              labelRects
                ..add(amtRect)
                ..add(lblRect);

              tierBounds.add((
                sliceStart: sliceStart,
                sliceWidth: sliceW,
                occupiedLeft: math.min(ruleStart, labelLeft),
                clearTop: math.min(tierTop, amtRect.top),
                ticksTop: ticksTop,
                amount: amt,
              ));
            }

            // Verify no vertical hairline tick from tier i intersects any label
            // or amount rect of any tier.
            const strokeW = V3Size.hairline;
            const tickPitch = V3Size.hairline + V3Space.xs;
            for (var i = 0; i < tierBounds.length; i++) {
              final tb = tierBounds[i];
              if (tb.amount <= 0 || tb.sliceWidth < strokeW) continue;
              final barSpan = i < tierBounds.length - 1
                  ? math.max(strokeW, tb.sliceWidth - V3Space.sm)
                  : tb.sliceWidth;
              final tickCount = math.max(
                1,
                ((barSpan - strokeW) / tickPitch).floor() + 1,
              );
              for (var k = 0; k < tickCount; k++) {
                final x = tb.sliceStart + strokeW / 2.0 + k * tickPitch;
                if (x > contentWidth) break;
                var tickBottom = canvasSize.height;
                for (var m = i + 1; m < tierBounds.length; m++) {
                  final lower = tierBounds[m];
                  if (x >= lower.occupiedLeft - V3Space.xs) {
                    tickBottom = math.min(
                      tickBottom,
                      math.max(tb.ticksTop, lower.clearTop - V3Space.xs),
                    );
                  }
                }
                if (tickBottom > tb.ticksTop) {
                  final tickRect = Rect.fromLTRB(
                    x - 0.5,
                    tb.ticksTop,
                    x + 0.5,
                    tickBottom,
                  );
                  for (final textRect in labelRects) {
                    expect(
                      tickRect.overlaps(textRect),
                      isFalse,
                      reason:
                          '$name @ ${scale}x tier $i tick $tickRect collided with text $textRect',
                    );
                  }
                }
              }
            }
          }
        }
      },
    );
  });
}
