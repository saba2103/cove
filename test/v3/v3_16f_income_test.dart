// V3.16f: Income leads with Unplanned (692:14620), How do you get paid?
// (692:15205), One-time expected (692:15084), Money on the way (692:15224),
// the plan over the pay (692:32535) and Skip this month on a salary
// (692:15076).
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/savings/v3_savings.dart'
    show
        SavingMutationResult,
        SavingsRepository,
        savingsRepositoryProvider,
        v3ComingUpSummaryProvider;
import 'package:cove/v3/spends/v3_budget_setup_sheet.dart';
import 'package:cove/v3/view/v3_view.dart' show V3View;
import 'package:cove/v3/view/v3_view_scope.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'v3_16f_fixtures.dart';

// -----------------------------------------------------------------------------
// One phone with a real IncomeController (as v3_income_start_and_delete_test).
// -----------------------------------------------------------------------------

const _home = 'home_v316f';
const _saba = 'user_saba';

class _Auth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncValue.data(
        CoveUser(id: _saba, email: 'saba@x', displayName: 'Saba'),
      );
}

class _HomeId extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

Future<({AppDatabase db, ProviderContainer c})> _phone(DateTime now) async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.into(db.localHomes).insert(
        LocalHomesCompanion.insert(
          id: _home,
          name: 'Our Cove',
          currency: const Value('INR'),
          createdAt: DateTime.utc(2026),
          createdBy: _saba,
        ),
      );
  final c = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      activeHomeIdProvider.overrideWith(_HomeId.new),
      authProvider.overrideWith(_Auth.new),
      homeClockNowProvider.overrideWithValue(now),
      coveEmitActionProvider.overrideWithValue(
        ({required eventType, required payload, targetHomeId}) async {
          await LocalStateStoreImpl(db).applyEvent(
            homeId: _home,
            eventType: eventType,
            payload: jsonDecode(jsonEncode(payload)) as Map<String, dynamic>,
            timestamp: clock.now().toUtc(),
            authorId: _saba,
          );
        },
      ),
    ],
  );
  return (db: db, c: c);
}

Future<MonthIncomeFigures> _figures(
  AppDatabase db,
  String month,
  DateTime today,
) async =>
    computeMonthIncomeFigures(
      month: month,
      today: today,
      incomes: await db.select(db.localIncomes).get(),
      amounts: await db.select(db.localIncomeAmounts).get(),
      receipts: await db.select(db.localIncomeReceipts).get(),
      currentUserId: _saba,
      hasPartner: false,
    );

// -----------------------------------------------------------------------------
// Fakes for the view actions and Skip a SIP.
// -----------------------------------------------------------------------------

class _FakeIncome extends Fake implements IncomeController {
  final calls = <String>[];
  @override
  Future<IncomeMutationResult> markIncomeSkipped({
    required String incomeId,
    required String month,
    DateTime? nowOverride,
  }) async {
    calls.add('skip $incomeId $month');
    return IncomeMutationResult(
      incomeId: incomeId,
      onUndo: () async => calls.add('undo $incomeId'),
    );
  }

  @override
  Future<IncomeMutationResult> markIncomeLanded({
    required String incomeId,
    required String month,
    String? landedOn,
    double? amount,
    DateTime? nowOverride,
  }) async {
    calls.add('landed $incomeId $month');
    return IncomeMutationResult(
      incomeId: incomeId,
      onUndo: () async => calls.add('undo $incomeId'),
    );
  }

  @override
  Future<void> clearIncomeReceipt({
    required String incomeId,
    required String month,
    DateTime? nowOverride,
  }) async {
    calls.add('clear $incomeId $month');
  }
}

class _FakeSavings extends Fake implements SavingsRepository {
  final skipped = <String>[];
  @override
  Future<SavingMutationResult> recordSipInstalmentSkipped({
    required String subscriptionId,
    required String dueOn,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) async {
    skipped.add('$subscriptionId $dueOn');
    return SavingMutationResult(
      id: subscriptionId,
      onUndo: () async => skipped.add('undo $subscriptionId'),
    );
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required V3MoneyFixture fixture,
  List<Override> extra = const [],
  List<MoneyGoalSummary>? goals,
  Size size = const Size(393, 1400),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...fixture.providerOverrides(goals: goals),
        ...extra,
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, nav) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: nav!,
        ),
        home: V3ToastHost(child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
  });

  group('maths', () {
    test('Expected on picks: In a week and In 2 weeks inside the month', () {
      final on21 = buildExpectedOnOptions(DateTime(2026, 10, 21));
      expect(on21.map((o) => '${o.label} ${o.date.day}'), [
        'In a week 28',
        'In 2 weeks 31',
      ]);
      expect(
        buildExpectedOnOptions(DateTime(2026, 10, 5))
            .map((o) => '${o.label} ${o.date.day}'),
        ['In a week 12', 'In 2 weeks 19', 'Month end 31'],
      );
      expect(
        buildExpectedOnOptions(DateTime(2026, 10, 30)).map((o) => o.label),
        ['In a week'],
      );
      expect(
        buildExpectedOnOptions(DateTime(2026, 10, 31)).map((o) => o.label),
        ['Today'],
      );
    });

    test('Unplanned is the pay less the plan, from the fixture maths', () {
      final plan = V3IncomeFixtures.today().payPlanForMonth();
      expect(plan.hasUnplannedPay, isTrue);
      expect(
        plan.noJobYet,
        plan.regularPay - plan.plannedTotal,
      );
      expect(plan.allSlices.first.label, 'Unplanned');
    });

    test('an expected one-time income is on the way, not counted', () {
      final f = onTheWayFixture();
      final fig = f.incomeFiguresForMonth();
      expect(fig.incomeThisMonth, 510000);
      expect(fig.expectedThisMonth, 40000);
      expect(fig.expectedItems.single.subtitleLabel, 'Expected 28 Oct · Freelance');
    });

    test('a skipped salary month is not pay, and is listed as skipped', () {
      final f = skippedSalaryFixture();
      final fig = f.incomeFiguresForMonth();
      expect(fig.regularPay, 320000);
      expect(fig.incomeThisMonth, 360000);
      expect(fig.skippedItems.single.income.id, 'i2');
      // November is not skipped: the salary comes back.
      expect(f.incomeFiguresForMonth(month: '2026-11').regularPay, 510000);
    });
  });

  group('SQLite', () {
    test('expected lands on its date, or when marked "Got it"', () async {
      final today = DateTime.utc(2026, 10, 21, 10);
      final p = await _phone(today);
      addTearDown(() async {
        p.c.dispose();
        await p.db.close();
      });
      final ctrl = p.c.read(incomeControllerProvider);
      await ctrl.addOneTimeIncome(
        id: 'one',
        name: 'Logo for Ria’s café',
        category: 'Freelance',
        source: 'Ria’s café',
        amount: 40000,
        receivedOn: '2026-10-28',
        nowOverride: today,
      );

      var fig = await _figures(p.db, '2026-10', today);
      expect(fig.incomeThisMonth, 0);
      expect(fig.expectedThisMonth, 40000);

      // On its date it counts.
      fig = await _figures(p.db, '2026-10', DateTime.utc(2026, 10, 28, 9));
      expect(fig.incomeThisMonth, 40000);
      expect(fig.expectedItems, isEmpty);

      // Marked received before the date: counted now; Undo puts it back.
      final res = await ctrl.markIncomeLanded(
        incomeId: 'one',
        month: '2026-10',
        nowOverride: today,
      );
      fig = await _figures(p.db, '2026-10', today);
      expect(fig.incomeThisMonth, 40000);
      await res.undo();
      fig = await _figures(p.db, '2026-10', today);
      expect(fig.incomeThisMonth, 0);
      expect(fig.expectedThisMonth, 40000);
    });

    test('a skipped salary month is out of the pay; clearing brings it back',
        () async {
      final today = DateTime.utc(2026, 10, 21, 10);
      final p = await _phone(today);
      addTearDown(() async {
        p.c.dispose();
        await p.db.close();
      });
      final ctrl = p.c.read(incomeControllerProvider);
      await ctrl.addMonthlyIncome(
        id: 'sal',
        name: 'Salary',
        amount: 320000,
        dayOfMonth: 1,
        startsOn: '2026-06-01',
        nowOverride: today,
      );
      await ctrl.markIncomeSkipped(
        incomeId: 'sal',
        month: '2026-10',
        nowOverride: today,
      );
      var fig = await _figures(p.db, '2026-10', today);
      expect(fig.regularPay, 0);
      expect(fig.incomeThisMonth, 0);
      expect(fig.skippedItems.single.income.id, 'sal');
      expect(
        (await _figures(p.db, '2026-11', DateTime.utc(2026, 11, 2)))
            .incomeThisMonth,
        320000,
      );

      await ctrl.clearIncomeReceipt(
        incomeId: 'sal',
        month: '2026-10',
        nowOverride: today.add(const Duration(minutes: 1)),
      );
      fig = await _figures(p.db, '2026-10', today);
      expect(fig.regularPay, 320000);
      expect(fig.skippedItems, isEmpty);
    });
  });

  group('Income page (692:14603, 692:15224)', () {
    testWidgets('leads with Unplanned in October; Money does not repeat it',
        (tester) async {
      final f = V3IncomeFixtures.today();
      await _pump(tester, const V3IncomePage(), fixture: f);
      final plan = f.payPlanForMonth();
      expect(find.text('UNPLANNED · OCTOBER'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          '₹${formatCoveAmount(plan.noJobYet)} of ₹5,10,000',
        ),
        findsOneWidget,
      );
      // The card comes first, before Where it came from.
      expect(
        tester.getTopLeft(find.byKey(V3IncomePage.thisMonthHeroKey)).dy,
        lessThan(
          tester.getTopLeft(find.byKey(V3IncomePage.whereItCameFromKey)).dy,
        ),
      );

      await _pump(tester, const V3MoneyPage(), fixture: f);
      expect(find.textContaining('UNPLANNED'), findsNothing);
      expect(find.text('INCOME'), findsOneWidget);
    });

    testWidgets('Money on the way: listed with its date, not counted',
        (tester) async {
      await _pump(tester, const V3IncomePage(), fixture: onTheWayFixture());
      expect(find.byKey(V3IncomePage.onTheWayKey), findsOneWidget);
      expect(
        find.text('₹40,000 not counted yet', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Expected 28 Oct · Freelance', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('₹5,10,000 this month', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('a skipped salary shows Skipped in October with Undo',
        (tester) async {
      final fake = _FakeIncome();
      await _pump(
        tester,
        const V3IncomePage(),
        fixture: skippedSalaryFixture(),
        extra: [incomeControllerProvider.overrideWithValue(fake)],
      );
      expect(find.byKey(V3IncomePage.skippedSectionKey), findsOneWidget);
      expect(find.text('Skipped in October'), findsOneWidget);
      expect(find.text('/₹3,20,000'), findsOneWidget);
      await tester.ensureVisible(find.byKey(V3IncomePage.skippedUndoKey('i2')));
      await tester.tap(find.byKey(V3IncomePage.skippedUndoKey('i2')));
      await tester.pumpAndSettle();
      expect(fake.calls, ['clear i2 2026-10']);
      expect(find.text('Salary is back in October'), findsOneWidget);
    });

    testWidgets('Saba’s view shows only Saba’s pay on the card', (tester) async {
      final f = V3IncomeFixtures.today();
      await _pump(
        tester,
        const V3IncomePage(),
        fixture: f,
        extra: [
          v3ViewScopeProvider.overrideWithValue(
            const V3ViewScope(
              view: V3View.viewer,
              viewerName: 'Saba',
              partnerName: 'Ancy',
            ),
          ),
        ],
      );
      expect(find.text('/₹3,20,000'), findsOneWidget);
      expect(find.text('/₹5,10,000'), findsNothing);
    });

    testWidgets('200% on 320 x 568: card, on the way and skipped, no overflow',
        (tester) async {
      for (final f in [onTheWayFixture(), skippedSalaryFixture()]) {
        await _pump(
          tester,
          const V3IncomePage(),
          fixture: f,
          size: const Size(320, 568),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(V3IncomePage.paydayBlockKey), findsOneWidget);
      }
      await _pump(
        tester,
        const V3IncomePage(),
        fixture: V3IncomeFixtures.overBudget(),
        goals: V3IncomeFixtures.sampleGoals,
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('How do you get paid? and Add income, expected (692:15205, 692:15084)',
      () {
    testWidgets('It varies opens One-time with Expected and Expected on',
        (tester) async {
      final f = V3IncomeFixtures.today();
      await _pump(tester, const V3IncomePage(), fixture: f);
      await tester.tap(find.byKey(V3IncomePage.headerAddButtonKey));
      await tester.pumpAndSettle();
      expect(find.text('How do you get paid?'), findsOneWidget);
      expect(find.text('Cove plans the month around it.'), findsOneWidget);
      expect(find.text('Fixed salary'), findsOneWidget);
      expect(find.text('Same amount, same day, every month'), findsOneWidget);
      expect(find.text('It varies'), findsOneWidget);
      expect(find.text('Freelance, business or gigs'), findsOneWidget);
      await tester.tap(
        find.byKey(V3HowDoYouGetPaidPopup.rowKey(V3HowPaid.varies)),
      );
      await tester.pumpAndSettle();

      expect(find.text('One-time income'), findsOneWidget);
      expect(find.text('STATUS'), findsOneWidget);
      expect(
        tester
            .widget<V3Chip>(find.byKey(V3AddIncomeSheet.expectedChipKey))
            .selected,
        isTrue,
      );
      expect(find.byKey(V3AddIncomeSheet.expectedOnGroupKey), findsOneWidget);
      expect(find.text('In a week · 28 Oct'), findsOneWidget);
      expect(find.text('In 2 weeks · 31 Oct'), findsOneWidget);
      expect(
        find.text('It counts once it lands. Till then, Money shows the date.'),
        findsOneWidget,
      );
      // The six category chips and + New (item 6).
      for (final c in [
        'Salary',
        'Freelance',
        'Rent received',
        'Bonus',
        'Interest',
        'Gift',
      ]) {
        expect(find.widgetWithText(V3Chip, c), findsOneWidget, reason: c);
      }

      // Received hides Expected on and brings back the date row.
      await tester.tap(find.byKey(V3AddIncomeSheet.cameInChipKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AddIncomeSheet.expectedOnGroupKey), findsNothing);
      expect(find.byKey(V3AddIncomeSheet.comesInOnRowKey), findsOneWidget);
    });

    testWidgets('Fixed salary opens New income, Every month', (tester) async {
      await _pump(
        tester,
        const V3IncomePage(),
        fixture: V3IncomeFixtures.today(),
      );
      await tester.tap(find.byKey(V3IncomePage.headerAddButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3HowDoYouGetPaidPopup.rowKey(V3HowPaid.salary)),
      );
      await tester.pumpAndSettle();
      expect(find.text('New income'), findsOneWidget);
      expect(find.text('STATUS'), findsNothing);
    });

    testWidgets('the pop-up rows are 44 high or more at 200% on 320',
        (tester) async {
      await _pump(
        tester,
        const V3IncomePage(),
        fixture: V3IncomeFixtures.today(),
        size: const Size(320, 568),
        textScale: 2.0,
      );
      await tester.tap(find.byKey(V3IncomePage.headerAddButtonKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final v in V3HowPaid.values) {
        expect(
          tester.getSize(find.byKey(V3HowDoYouGetPaidPopup.rowKey(v))).height,
          greaterThanOrEqualTo(44),
        );
      }
    });
  });

  group('Income view: Skip this month and Got it (692:14909)', () {
    testWidgets('a salary skips this month with a toast and Undo',
        (tester) async {
      final fake = _FakeIncome();
      final f = V3IncomeFixtures.today();
      await _pump(
        tester,
        const V3IncomePage(),
        fixture: f,
        extra: [incomeControllerProvider.overrideWithValue(fake)],
      );
      await tester.tap(find.byKey(V3IncomePage.incomeRowKey('i1')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3IncomeItem.cameInKey), findsNothing);
      await tester.tap(find.byKey(V3IncomeItem.skipKey));
      await tester.pumpAndSettle();
      expect(fake.calls, ['skip i1 2026-10']);
      expect(find.text('Skipped for October'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(fake.calls.last, 'undo i1');
    });

    testWidgets('money on the way shows Got it, then "₹40,000 is in"',
        (tester) async {
      final fake = _FakeIncome();
      await _pump(
        tester,
        const V3IncomePage(),
        fixture: onTheWayFixture(),
        extra: [incomeControllerProvider.overrideWithValue(fake)],
      );
      await tester.ensureVisible(find.byKey(V3IncomePage.incomeRowKey('i3')));
      await tester.tap(find.byKey(V3IncomePage.incomeRowKey('i3')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3IncomeItem.skipKey), findsNothing);
      final came =
          tester.widget<V3Button>(find.byKey(V3IncomeItem.cameInKey));
      expect(came.variant, V3ButtonVariant.primary);
      await tester.tap(find.byKey(V3IncomeItem.cameInKey));
      await tester.pumpAndSettle();
      expect(fake.calls, ['landed i3 2026-10']);
      expect(find.text('₹40,000 is in'), findsOneWidget);
    });

    testWidgets('a one-time income already in shows Close only',
        (tester) async {
      await _pump(
        tester,
        const V3IncomePage(),
        fixture: V3IncomeFixtures.today(),
      );
      await tester.tap(find.byKey(V3IncomePage.incomeRowKey('i3')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3IncomeItem.skipKey), findsNothing);
      expect(find.byKey(V3IncomeItem.cameInKey), findsNothing);
      expect(find.byKey(V3IncomeItem.closeButtonKey), findsOneWidget);
    });
  });

  group('Plan it over the pay (692:32535)', () {
    testWidgets('Over by says the real amount; Skip a SIP skips the pick',
        (tester) async {
      final f = V3IncomeFixtures.overBudget();
      final plan = f.payPlanForMonth();
      final over = '₹${formatCoveAmount(plan.overshoot)}';
      final savings = _FakeSavings();
      final summary = savingsComingUp();
      final sips = [
        ...summary.thisMonthItems,
      ].where((i) => !i.isPutIn && !i.isSkipped).toList();
      expect(sips, isNotEmpty);

      await _pump(
        tester,
        const V3GiveItAJobSheet(monthOverride: '2026-10'),
        fixture: f,
        goals: V3IncomeFixtures.sampleGoals,
        extra: [
          v3ComingUpSummaryProvider.overrideWithValue(summary),
          savingsRepositoryProvider.overrideWithValue(savings),
        ],
      );
      expect(find.text('Plan it'), findsOneWidget);
      expect(find.byKey(V3GiveItAJobSheet.overCardKey), findsOneWidget);
      expect(find.text('OVER BY $over', findRichText: true), findsOneWidget);
      expect(find.bySemanticsLabel('Over by $over'), findsOneWidget);
      expect(
        find.text('The plan is $over more than the pay.', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text(
          'Trim a part, or let a SIP skip October. Nothing moves till you pick.',
        ),
        findsOneWidget,
      );
      // Above Unplanned.
      expect(
        tester.getTopLeft(find.byKey(V3GiveItAJobSheet.overCardKey)).dy,
        lessThan(tester.getTopLeft(find.text('UNPLANNED')).dy),
      );

      await tester.tap(find.byKey(V3GiveItAJobSheet.skipASipButtonKey));
      await tester.pumpAndSettle();
      expect(find.text('SKIP A SIP'), findsOneWidget);
      final first = sips.first;
      await tester.tap(
        find.byKey(V3PickerRows.rowKey(first.goalName ?? first.kindLabel)),
      );
      await tester.pumpAndSettle();
      expect(savings.skipped, ['${first.sip.subscriptionId} ${first.dueOn}']);
      expect(find.textContaining('Skipped October'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(savings.skipped.last, 'undo ${first.sip.subscriptionId}');
    });

    testWidgets('Trim the budget opens Budget setup with the trim filled in',
        (tester) async {
      final f = V3IncomeFixtures.overBudget();
      await _pump(
        tester,
        const V3GiveItAJobSheet(monthOverride: '2026-10'),
        fixture: f,
        goals: V3IncomeFixtures.sampleGoals,
        extra: [
          v3ComingUpSummaryProvider.overrideWithValue(savingsComingUp()),
        ],
      );
      await tester.tap(find.byKey(V3GiveItAJobSheet.trimBudgetButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BudgetSetupSheet.sheetKey), findsOneWidget);
      final plan = f.payPlanForMonth();
      final trimmed = plan.spendBudget - plan.overshoot;
      expect(
        find.textContaining(formatCoveAmount(trimmed), findRichText: true),
        findsWidgets,
      );
    });

    testWidgets('within the pay there is no Over by card', (tester) async {
      await _pump(
        tester,
        const V3GiveItAJobSheet(monthOverride: '2026-10'),
        fixture: V3IncomeFixtures.today(),
        goals: V3IncomeFixtures.sampleGoals,
      );
      expect(find.byKey(V3GiveItAJobSheet.overCardKey), findsNothing);
    });

    testWidgets('the plan opens over the pay even with no goals',
        (tester) async {
      await _pump(
        tester,
        const V3IncomePage(),
        fixture: V3IncomeFixtures.overBudget(),
      );
      await tester.tap(find.byKey(V3IncomePage.giveItAJobButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3GiveItAJobSheet.overCardKey), findsOneWidget);
    });

    testWidgets('Over by at 200% on 320 x 568', (tester) async {
      await _pump(
        tester,
        const V3GiveItAJobSheet(monthOverride: '2026-10'),
        fixture: V3IncomeFixtures.overBudget(),
        goals: V3IncomeFixtures.sampleGoals,
        size: const Size(320, 568),
        textScale: 2.0,
        extra: [
          v3ComingUpSummaryProvider.overrideWithValue(savingsComingUp()),
        ],
      );
      expect(tester.takeException(), isNull);
      for (final k in [
        V3GiveItAJobSheet.skipASipButtonKey,
        V3GiveItAJobSheet.trimBudgetButtonKey,
      ]) {
        await tester.ensureVisible(find.byKey(k));
        expect(tester.getSize(find.byKey(k)).height, greaterThanOrEqualTo(44));
      }
    });
  });
}
