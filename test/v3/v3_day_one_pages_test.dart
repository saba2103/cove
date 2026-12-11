// V3.8k: the Day one pages for Bills, Loans, Time, Routines and Habits show
// only on an empty tab, never over data, and their rows open the real flows.
import 'package:clock/clock.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/time/habits/v3_habit_form.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routine_form.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'time/habits_harness.dart';
import 'time/routines_harness.dart';
import 'time/calendar_day_harness.dart';
import 'time/time_page_harness.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget home,
  List<Override> overrides, {
  DateTime? now,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = const Size(393, 1200) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(now ?? kTimePageNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MaterialApp(theme: buildV3GoldenTheme(), home: home),
      ),
    );
    await tester.pumpAndSettle();
  });
}

/// One loan, closed: data, but nothing running.
V3CommitmentFixture _closedLoanOnly() {
  final base = V3CommitmentFixtures.oneLoan();
  return V3CommitmentFixture(
    scenario: V3CommitmentScenario.today,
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
    subscriptions: [
      for (final s in base.subscriptions)
        if (s.id == 'e1')
          s.copyWith(
            isActive: false,
            closedAt: Value<DateTime?>(base.now.toUtc()),
            closedHow: Value<String?>(CommitmentClosedHow.paidOff.wireValue),
          )
        else
          s,
    ],
    payments: base.payments,
    incomes: base.incomes,
    incomeAmounts: base.incomeAmounts,
    incomeReceipts: base.incomeReceipts,
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  group('Bills (486:35777)', () {
    testWidgets('empty tab: Day one with the picture place and two rows', (
      tester,
    ) async {
      final f = V3CommitmentFixtures.dayOne();
      await _pump(
        tester,
        const V3BillsPage(),
        f.providerOverrides(),
        now: f.now,
      );
      expect(find.byKey(V3BillsPage.dayOneBodyKey), findsOneWidget);
      // V3.9b: the Day one picture is the bills illustration.
      expect(
        find.byWidgetPredicate((w) => w is V3Illustration && w.name == V3Art.bills),
        findsOneWidget,
      );
      expect(find.byKey(V3BillsPage.dayOneStepKey(1)), findsOneWidget);
      expect(find.byKey(V3BillsPage.dayOneStepKey(2)), findsOneWidget);
      await tester.tap(find.byKey(V3BillsPage.dayOneStepKey(1)));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);
    });

    testWidgets('never over data', (tester) async {
      for (final f in [
        V3CommitmentFixtures.today(),
        V3CommitmentFixtures.allBillsPaid(),
      ]) {
        await _pump(
          tester,
          const V3BillsPage(),
          f.providerOverrides(),
          now: f.now,
        );
        expect(find.byKey(V3BillsPage.dayOneBodyKey), findsNothing);
      }
    });
  });

  group('Loans (486:35826)', () {
    testWidgets('empty tab: Day one; the bank loan row opens the loan sheet', (
      tester,
    ) async {
      final f = V3CommitmentFixtures.dayOne();
      await _pump(
        tester,
        const V3LoansPage(),
        f.providerOverrides(),
        now: f.now,
      );
      expect(find.byKey(V3LoansPage.dayOneBodyKey), findsOneWidget);
      await tester.tap(find.byKey(V3LoansPage.dayOneStepKey(1)));
      await tester.pumpAndSettle();
      expect(find.byKey(V3LoanSheet.sheetKey), findsOneWidget);
    });

    testWidgets('never over data, closed loans included', (tester) async {
      for (final f in [V3CommitmentFixtures.today(), _closedLoanOnly()]) {
        await _pump(
          tester,
          const V3LoansPage(),
          f.providerOverrides(),
          now: f.now,
        );
        expect(find.byKey(V3LoansPage.dayOneBodyKey), findsNothing);
      }
    });
  });

  // V3.17a: Time's day one is the Day view's empty day with the starters
  // (NO-FRAME).
  group('Time (Day view, day one)', () {
    List<Override> dayOne() => calendarDayOverrides(
      sources: AsyncValue.data(V3TimeFixture.dayOne().toSources()),
    );

    testWidgets('empty tab: three rows open plan, routine and habit', (
      tester,
    ) async {
      var plans = 0;
      await _pump(
        tester,
        V3CalendarDayPage(hasBottomNav: false, onAddPlan: () => plans++),
        dayOne(),
      );
      expect(find.byKey(V3CalendarDayPage.dayOneKey), findsOneWidget);
      expect(find.text('Nothing planned'), findsOneWidget);
      await tester.tap(find.byKey(V3DayOneSteps.firstButtonKey));
      await tester.pumpAndSettle();
      expect(plans, 1);
      await tester.tap(find.byKey(V3CalendarDayPage.dayOneStepKey(2)));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RoutineForm.formKey), findsOneWidget);
    });

    testWidgets('the habit row opens Start a habit', (tester) async {
      await _pump(
        tester,
        const V3CalendarDayPage(hasBottomNav: false),
        dayOne(),
      );
      await tester.tap(find.byKey(V3CalendarDayPage.dayOneStepKey(3)));
      await tester.pumpAndSettle();
      expect(find.byKey(V3HabitForm.formKey), findsOneWidget);
    });

    testWidgets('never over data', (tester) async {
      await _pump(
        tester,
        const V3CalendarDayPage(hasBottomNav: false),
        calendarDayOverrides(),
      );
      expect(find.byKey(V3CalendarDayPage.dayOneKey), findsNothing);
    });
  });

  group('Routines, empty (change 68, V3.19i)', () {
    testWidgets('headline, line, ghost, Add a routine opens the form', (
      tester,
    ) async {
      await _pump(
        tester,
        const V3RoutinesPage(hasBottomNav: false),
        routinesOverrides(sources: const V3TimeSources()),
      );
      expect(find.byKey(V3RoutinesPage.emptyKey), findsOneWidget);
      expect(find.text('No routines yet'), findsOneWidget);
      expect(find.text('None yet'), findsOneWidget);
      expect(find.text('HOW IT SHOWS'), findsOneWidget);
      expect(find.byKey(V3EmptyPage.ghostKey), findsOneWidget);
      expect(find.byKey(V3RoutinesPage.addKey), findsNothing);
      // The ghost is never tappable.
      await tester.tap(find.text("Lyla and Cabo's dinner"), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(V3RoutineForm.formKey), findsNothing);
      await tester.tap(find.byKey(V3RoutinesPage.emptyAddKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RoutineForm.formKey), findsOneWidget);
    });

    testWidgets('never over data', (tester) async {
      await _pump(
        tester,
        const V3RoutinesPage(hasBottomNav: false),
        routinesOverrides(),
      );
      expect(find.byKey(V3RoutinesPage.emptyKey), findsNothing);
      expect(find.text('No routines yet'), findsNothing);
    });
  });

  group('Habits, empty (change 68, V3.19i)', () {
    testWidgets('headline, line, ghost, Add a habit opens the form', (
      tester,
    ) async {
      await _pump(
        tester,
        const V3HabitsPage(hasBottomNav: false),
        habitsOverrides(sources: const V3TimeSources()),
      );
      expect(find.byKey(V3HabitsPage.dayOneKey), findsOneWidget);
      expect(find.text('No habits yet'), findsOneWidget);
      expect(find.text('None yet'), findsOneWidget);
      expect(find.byKey(V3EmptyPage.ghostKey), findsOneWidget);
      expect(find.byKey(V3HabitsPage.addKey), findsNothing);
      await tester.tap(find.text('Morning walk'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(V3HabitForm.formKey), findsNothing);
      await tester.tap(find.byKey(V3HabitsPage.emptyAddKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3HabitForm.formKey), findsOneWidget);
    });

    testWidgets('never over data, a stopped habit included', (tester) async {
      await _pump(
        tester,
        const V3HabitsPage(hasBottomNav: false),
        habitsOverrides(),
      );
      expect(find.byKey(V3HabitsPage.dayOneKey), findsNothing);
      final stoppedOnly = V3TimeSources(
        habits: [
          habitRow(
            's',
            'Stretch',
            startedOn: '2026-10-01',
            stoppedAt: DateTime.utc(2026, 10, 10),
          ),
        ],
      );
      await _pump(
        tester,
        const V3HabitsPage(hasBottomNav: false),
        habitsOverrides(sources: stoppedOnly),
      );
      expect(find.byKey(V3HabitsPage.dayOneKey), findsNothing);
    });
  });
}
