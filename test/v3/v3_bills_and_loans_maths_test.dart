import 'package:clock/clock.dart';
import 'package:cove/core/utils/cove_currency_formatter.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAuthNotifier extends Notifier<AsyncValue<CoveUser?>>
    implements AuthNotifier {
  final CoveUser? user;
  _TestAuthNotifier(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData(user);

  @override
  Future<void> signInWithGoogle() async {}

  @override
  void signInWithDemoUser([
    String name = 'You',
    String email = 'you@cove.local',
  ]) {}

  @override
  Future<void> signOut() async {}
}

class _FixedActiveHomeNotifier extends ActiveHomeNotifier {
  final String? initialHomeId;
  _FixedActiveHomeNotifier(this.initialHomeId);

  @override
  String? build() => initialHomeId;
}

class _RecordingAutoMarkController extends CommitmentsController {
  final List<LocalSubscription> subscriptions;
  final List<LocalCommitmentPayment> payments;
  int markCallCount = 0;
  int undoCallCount = 0;

  _RecordingAutoMarkController(
    super.ref, {
    required this.subscriptions,
    required this.payments,
  });

  @override
  Future<AutoMarkResult> markDueAutoPayments(
    DateTime now, {
    String? homeIdOverride,
    Duration? timeZoneOffset,
    Set<String> pendingDeleteIds = const <String>{},
  }) async {
    markCallCount += 1;
    final snap = evaluateCommitmentsDueAndMissed(
      subscriptions: subscriptions,
      payments: payments,
      now: now,
      timeZoneOffset: timeZoneOffset,
      homeCreatorId: V3CommitmentFixture.viewerUserId,
    );
    if (snap.autoDueItems.isEmpty) {
      return const AutoMarkResult.empty();
    }
    final created = <LocalCommitmentPayment>[];
    final marked = <AutoMarkedPaymentItem>[];
    for (final due in snap.autoDueItems) {
      final row = LocalCommitmentPayment(
        id: 'pay_${due.subscription.id}_${due.dueOn}',
        subscriptionId: due.subscription.id,
        dueOn: due.dueOn,
        state: CommitmentPaymentState.paid.wireValue,
        paidOn: due.dueOn,
        amount: due.amount,
        source: CommitmentPaymentSource.auto.wireValue,
        markedBy: V3CommitmentFixture.viewerUserId,
        markedAt: now.toUtc(),
      );
      payments.add(row);
      created.add(row);
      marked.add(
        AutoMarkedPaymentItem(
          subscriptionId: due.subscription.id,
          name: due.subscription.name,
          kind: due.kind,
          dueOn: due.dueOn,
          paidOn: due.dueOn,
          amount: due.amount,
          paymentId: row.id,
        ),
      );
    }
    return AutoMarkResult(
      markedItems: marked,
      onUndo: () async {
        undoCallCount += 1;
        for (final row in created) {
          payments.remove(row);
        }
      },
    );
  }
}

Future<AppDatabase> _openSeededInMemoryDb({
  String homeId = V3CommitmentFixture.homeId,
  String creatorId = V3CommitmentFixture.viewerUserId,
}) async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.into(db.localHomes).insert(
        LocalHomesCompanion.insert(
          id: homeId,
          name: 'Cove Home',
          currency: const Value('INR'),
          createdBy: creatorId,
          createdAt: DateTime.utc(2025, 1, 1),
        ),
      );
  return db;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3SelectedLoanSortNotifier.resetTestState();
    V3SelectedLoanPlanStrategyNotifier.resetTestState();
    V3AutoPaymentOpenGate.resetTestState();
  });

  // ===========================================================================
  // 1. V17 MONEY SOURCES & HOME / MONEY / COMMITMENTS EQUIVALENCE (`V3.4b` #1)
  // ===========================================================================
  group('1. V3CommitmentsBillsSource & V3CommitmentsLoansSource (V3.4b #1)', () {
    test('swaps v17 sources under v3ShellProvider while keeping v2 sources off-flag',
        () {
      final fixture = V3CommitmentFixtures.today();

      final v3Container = ProviderContainer(
        overrides: fixture.providerOverrides(v3ShellEnabled: true),
      );
      addTearDown(v3Container.dispose);

      expect(
        v3Container.read(v3MoneyBillsSourceProvider),
        isA<V3CommitmentsBillsSource>(),
      );
      expect(
        v3Container.read(v3MoneyLoansSourceProvider),
        isA<V3CommitmentsLoansSource>(),
      );

      // The flag no longer picks a source: even with the v3 shell off the Money
      // sources are the v17 ones (`V3.4k` item 3, no v2-only read left).
      final flagOffContainer = ProviderContainer(
        overrides: fixture.providerOverrides(v3ShellEnabled: false),
      );
      addTearDown(flagOffContainer.dispose);

      expect(
        flagOffContainer.read(v3MoneyBillsSourceProvider),
        isA<V3CommitmentsBillsSource>(),
      );
      expect(
        flagOffContainer.read(v3MoneyLoansSourceProvider),
        isA<V3CommitmentsLoansSource>(),
      );
    });

    test('savings commitments never count as bills or loans anywhere', () {
      final withoutSavings = V3CommitmentFixtures.today(
        includeYearlySetAsideBills: true,
        includeSavingsCommitments: false,
      );
      final withSavings = V3CommitmentFixtures.today(
        includeYearlySetAsideBills: true,
        includeSavingsCommitments: true,
      );

      // Confirm `withSavings` actually contains the 3 savings commitments:
      expect(
        withSavings.subscriptions.length,
        withoutSavings.subscriptions.length + 3,
      );

      final billsWithout = withoutSavings.billsSource
          .billsForMonth(month: '2026-10', now: withoutSavings.now);
      final billsWith = withSavings.billsSource
          .billsForMonth(month: '2026-10', now: withSavings.now);

      final loansWithout = withoutSavings.loansSource
          .loansForMonth(month: '2026-10', now: withoutSavings.now);
      final loansWith = withSavings.loansSource
          .loansForMonth(month: '2026-10', now: withSavings.now);

      expect(billsWith, equals(billsWithout));
      expect(loansWith, equals(loansWithout));
      expect(
        withSavings.billsOverview(),
        equals(withoutSavings.billsOverview()),
      );
      expect(
        withSavings.loansOverview(),
        equals(withoutSavings.loansOverview()),
      );
      expect(
        withSavings.dueSnapshot(),
        equals(withoutSavings.dueSnapshot()),
      );
    });

    test('Home, Money, and Commitments sources give the exact same numbers on one fixture',
        () {
      final fixture = V3CommitmentFixtures.today(
        includeYearlySetAsideBills: false,
        includeSavingsCommitments: true,
      );
      final container = ProviderContainer(
        overrides: fixture.providerOverrides(v3ShellEnabled: true),
      );
      addTearDown(container.dispose);

      final homeBills = container.read(v3BillsWidgetDataProvider);
      final moneyBills = container.read(v3CurrentMonthBillsProvider);
      final commitmentsBills =
          container.read(v3BillsOverviewForMonthProvider('2026-10'));
      final moneyOverview = container.read(v3CurrentMonthOverviewSplitProvider);
      final payPlan = container.read(v3CurrentMonthPayPlanProvider);

      // Bills agreement across Home, Money, and Bills overview:
      expect(commitmentsBills.billsPerMonth, 145907.0);
      expect(commitmentsBills.totalThisMonth, 145907.0);
      expect(moneyBills.total, commitmentsBills.totalThisMonth);
      expect(homeBills.totalMonthAmount, commitmentsBills.totalThisMonth);
      expect(moneyOverview.bills, commitmentsBills.totalThisMonth);
      expect(payPlan.bills, commitmentsBills.totalThisMonth);

      expect(commitmentsBills.leftThisMonth, 3600.0);
      expect(homeBills.leftAmount, commitmentsBills.leftThisMonth);
      expect(moneyBills.left, commitmentsBills.leftThisMonth);

      expect(commitmentsBills.paidSoFarThisMonth, 142307.0);
      expect(
        moneyBills.total - moneyBills.left,
        commitmentsBills.paidSoFarThisMonth,
      );

      expect(homeBills.nextCommitment?.name, 'Car insurance');
      expect(moneyBills.nextBill?.name, 'Car insurance');
      expect(commitmentsBills.nextBill?.subscription.name, 'Car insurance');
      expect(homeBills.dueDate, DateTime(2026, 10, 22));
      expect(moneyBills.nextBill?.dueDate, DateTime(2026, 10, 22));

      // Loans agreement across Home, Money, and Loans overview:
      final homeLoans = container.read(v3LoanFreeWidgetDataProvider)!;
      final moneyLoans = container.read(v3CurrentMonthLoansProvider);
      final commitmentsLoans = container.read(v3LoansOverviewProvider);

      expect(commitmentsLoans.activeLoanCount, 19);
      expect(moneyLoans.activeLoanCount, commitmentsLoans.activeLoanCount);

      expect(commitmentsLoans.monthlyEmis, 139310.0);
      expect(moneyLoans.emisPerMonth, commitmentsLoans.monthlyEmis);
      expect(moneyOverview.loans, commitmentsLoans.monthlyEmis);
      expect(payPlan.loans, commitmentsLoans.monthlyEmis);

      expect(commitmentsLoans.leftToPay, 2328098.0);
      expect(homeLoans.remainingAmount, commitmentsLoans.leftToPay);
      expect(moneyLoans.remainingBalance, commitmentsLoans.leftToPay);

      expect(commitmentsLoans.totalPayable, 4392507.0);
      expect(homeLoans.totalAmount, commitmentsLoans.totalPayable);
      expect(moneyLoans.totalBalance, commitmentsLoans.totalPayable);

      expect(commitmentsLoans.loanFreeDate, DateTime(2029, 8));
      expect(homeLoans.lastInstalmentMonth, commitmentsLoans.loanFreeDate);
      expect(moneyLoans.loanFreeDate, commitmentsLoans.loanFreeDate);

      // Missed card agreement across Home and Commitments due snapshot:
      final missedFixture = V3CommitmentFixtures.missedPayment();
      final missedContainer = ProviderContainer(
        overrides: missedFixture.providerOverrides(v3ShellEnabled: true),
      );
      addTearDown(missedContainer.dispose);
      final homeMissed = missedContainer.read(v3HomeMissedPaymentProvider)!;
      final sharedDue = missedContainer.read(v3CommitmentsDueProvider);
      expect(
        homeMissed.oldestCommitment.id,
        sharedDue.oldestMissed!.subscription.id,
      );
      expect(homeMissed.totalCount, sharedDue.missedCount);
    });
  });

  // ===========================================================================
  // 2. BILLS MATHS, CALENDAR, YEARLY SET-ASIDE & TABS (`V3.4b` #2)
  // ===========================================================================
  group('2. Bills overview, calendar, yearly set-aside & tabs (V3.4b #2)', () {
    test('matches all figures in frame 486:16726 on Wed 21 Oct 2026', () {
      final monthlyOnly = V3CommitmentFixtures.today(
        includeYearlySetAsideBills: false,
      );
      final overview22 = monthlyOnly.billsOverview();

      expect(overview22.billsPerMonth, 145907.0);
      expect(overview22.formatBillsPerMonthLabel(), '₹1,45,907 a month');
      expect(overview22.leftThisMonth, 3600.0);
      expect(overview22.paidSoFarThisMonth, 142307.0);
      expect(overview22.totalThisMonth, 145907.0);
      expect(overview22.toGoCount, 1);
      expect(overview22.paidCount, 21);
      expect(overview22.scheduledCount, 22);
      expect(overview22.toGoLabel, '1 of 22 to go');
      expect(overview22.paidLabel, '21 of 22 paid');
      expect(overview22.nextBillLabel, 'Car insurance, tomorrow');
      expect(
        overview22.heroSubline,
        'Car insurance tomorrow, then October is done.',
      );

      // Tab counts (`All 22`, `Monthly bills 17`, `Subscriptions 5`):
      expect(overview22.tabCounts.all, 22);
      expect(overview22.tabCounts.monthlyBills, 17);
      expect(overview22.tabCounts.subscriptions, 5);

      // With yearly bills included, `billsPerMonth` adds `amount / 12` (`₹4,250`):
      final withYearly = V3CommitmentFixtures.today(
        includeYearlySetAsideBills: true,
      );
      final overviewWithYearly = withYearly.billsOverview();
      expect(overviewWithYearly.billsPerMonth, 145907.0 + 4250.0);
      expect(
        overviewWithYearly.yearlySetAside.totalMonthlySetAside,
        4250.0,
      );
      expect(
        overviewWithYearly.yearlySetAside.formatTotalMonthlyLabel(),
        '₹4,250 a month',
      );
      expect(overviewWithYearly.yearlySetAside.items.length, 3);

      final healthIns = overviewWithYearly.yearlySetAside.items.firstWhere(
        (i) => i.subscription.id == 'y1',
      );
      expect(healthIns.monthlySetAside, 1500.0);
      expect(healthIns.formatMonthlyLabel(), '₹1,500 a month');
      expect(healthIns.readyByLabel, 'Ready by Mar');
      expect(healthIns.progress, inInclusiveRange(0.0, 1.0));

      final carService = overviewWithYearly.yearlySetAside.items.firstWhere(
        (i) => i.subscription.id == 'y3',
      );
      expect(carService.formatMonthlyLabel(), '₹750 a month');
      expect(carService.readyByLabel, 'Ready by Feb');

      final diwali = overviewWithYearly.yearlySetAside.items.firstWhere(
        (i) => i.subscription.id == 'y2',
      );
      expect(diwali.formatMonthlyLabel(), '₹2,000 a month');
      expect(diwali.readyByLabel, 'Ready by Oct');
    });

    test('filters Monthly bills vs Subscriptions tabs while preserving chip counts',
        () {
      final fixture = V3CommitmentFixtures.today(
        includeYearlySetAsideBills: false,
      );

      final monthlyTab = fixture.billsOverview(tab: BillsTabFilter.monthlyBills);
      expect(monthlyTab.tabCounts.all, 22);
      expect(monthlyTab.tabCounts.monthlyBills, 17);
      expect(monthlyTab.tabCounts.subscriptions, 5);
      expect(monthlyTab.scheduledCount, 17);
      expect(monthlyTab.toGoCount, 1);
      expect(monthlyTab.paidCount, 16);
      expect(monthlyTab.stillUsingNudge, isNull);

      final subsTab = fixture.billsOverview(tab: BillsTabFilter.subscriptions);
      expect(subsTab.scheduledCount, 5);
      expect(subsTab.toGoCount, 0);
      expect(subsTab.paidCount, 5);
      expect(subsTab.leftThisMonth, 0.0);
      expect(subsTab.paidSoFarThisMonth, 4345.0);
      expect(subsTab.stillUsingNudge?.subscription.name, 'Cult gym');
      expect(subsTab.yearlySetAside.hasItems, isFalse);
    });

    test('day-dot calendar handles 28-day, 29-day leap, and 31-day months accurately',
        () {
      final octFixture = V3CommitmentFixtures.today(
        includeYearlySetAsideBills: false,
      );
      final calOct = octFixture.billsOverview().calendar;
      expect(calOct.daysInMonth, 31);
      expect(calOct.leadingEmptySlots, 3); // 1 Oct 2026 is Thursday (`weekday == 4`)
      expect(calOct.todayDay, 21);
      expect(calOct.nextDueDay, 22);
      expect(
        calOct.paidDayNumbers,
        equals(<int>[2, 4, 5, 6, 7, 9, 10, 11, 12, 13, 14, 16, 19, 20]),
      );
      expect(calOct.dueDayNumbers, equals(<int>[22]));
      expect(calOct.days[20].day, 21);
      expect(calOct.days[20].isToday, isTrue);
      expect(calOct.days[20].state, BillsCalendarDayState.todayEmpty);
      expect(calOct.days[21].day, 22);
      expect(calOct.days[21].state, BillsCalendarDayState.nextDue);
      expect(calOct.emptyDayNumbers.contains(21), isTrue);
      expect(calOct.emptyDayNumbers.contains(31), isTrue);

      // 28-day month (Feb 2026) with a bill whose `dueDay == 31`:
      final monthEndSub = LocalSubscription(
        id: 'bill_eom',
        homeId: V3CommitmentFixture.homeId,
        name: 'Broadband',
        amount: 1199,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 2, 28),
        category: 'Home',
        isActive: true,
        isPrivate: false,
        createdBy: V3CommitmentFixture.viewerUserId,
        createdAt: DateTime(2025, 1, 1),
        kind: CommitmentKind.bill.wireValue,
        dueDay: 31,
        markedHow: CommitmentMarkedHow.manual.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
      );

      final feb28 = computeBillsOverview(
        subscriptions: <LocalSubscription>[monthEndSub],
        month: '2026-02',
        now: DateTime(2026, 2, 15, 10),
      );
      expect(feb28.calendar.daysInMonth, 28);
      expect(feb28.calendar.todayDay, 15);
      expect(feb28.calendar.nextDueDay, 28);
      expect(feb28.calendar.dueDayNumbers, equals(<int>[28]));

      // 29-day leap month (Feb 2028) clamps `dueDay == 31` to day 29:
      final feb29 = computeBillsOverview(
        subscriptions: <LocalSubscription>[
          monthEndSub.copyWith(nextBillingDate: DateTime(2028, 2, 29)),
        ],
        month: '2028-02',
        now: DateTime(2028, 2, 10, 10),
      );
      expect(feb29.calendar.daysInMonth, 29);
      expect(feb29.calendar.nextDueDay, 29);
      expect(feb29.calendar.dueDayNumbers, equals(<int>[29]));
    });
  });

  // ===========================================================================
  // 3. STILL USING? & PRICE-WENT-UP (`V3.4b` #3)
  // ===========================================================================
  group('3. Still using? nudge & subscription price changes (V3.4b #3)', () {
    test('shows at most one Still using? card every 3 months and suppresses on missed',
        () {
      final subA = LocalSubscription(
        id: 'sub_a',
        homeId: V3CommitmentFixture.homeId,
        name: 'Netflix',
        amount: 649,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 11, 18),
        category: 'Entertainment',
        isActive: true,
        isPrivate: false,
        createdBy: V3CommitmentFixture.viewerUserId,
        createdAt: DateTime(2025, 1, 1),
        kind: CommitmentKind.subscription.wireValue,
        dueDay: 18,
        markedHow: CommitmentMarkedHow.auto.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
        lastCheckedAt: DateTime.utc(2026, 7, 15), // 3 months ago
      );
      final subB = LocalSubscription(
        id: 'sub_b',
        homeId: V3CommitmentFixture.homeId,
        name: 'Cult gym',
        amount: 2999,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 11, 6),
        category: 'Health',
        isActive: true,
        isPrivate: false,
        createdBy: V3CommitmentFixture.viewerUserId,
        createdAt: DateTime(2025, 1, 1),
        kind: CommitmentKind.subscription.wireValue,
        dueDay: 6,
        markedHow: CommitmentMarkedHow.auto.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
        lastCheckedAt: DateTime.utc(2026, 7, 15), // same check date, higher cost
      );
      final subRecent = LocalSubscription(
        id: 'sub_recent',
        homeId: V3CommitmentFixture.homeId,
        name: 'Spotify',
        amount: 179,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 11, 12),
        category: 'Entertainment',
        isActive: true,
        isPrivate: false,
        createdBy: V3CommitmentFixture.viewerUserId,
        createdAt: DateTime(2025, 1, 1),
        kind: CommitmentKind.subscription.wireValue,
        dueDay: 12,
        markedHow: CommitmentMarkedHow.auto.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
        lastCheckedAt: DateTime.utc(2026, 9, 1), // < 3 months ago
      );

      // Returns at most ONE card (`Cult gym`, tie-breaking on highest cost):
      final nudge = computeStillUsingSubscriptionNudge(
        subscriptions: <LocalSubscription>[subA, subB, subRecent],
        now: DateTime(2026, 10, 21, 14),
      );
      expect(nudge, isNotNull);
      expect(nudge!.subscription.id, 'sub_b');
      expect(nudge.titleLabel, 'Still using Cult gym?');
      expect(
        nudge.formatBodyLabel(),
        '₹2,999 a month. Last checked in July. One tap, every three months.',
      );

      // Suppressed when a higher-priority missed payment exists:
      final suppressed = computeStillUsingSubscriptionNudge(
        subscriptions: <LocalSubscription>[subA, subB],
        now: DateTime(2026, 10, 21, 14),
        hasHigherPriorityNudge: true,
      );
      expect(suppressed, isNull);

      // Returns null when every subscription was checked within the last 3 months:
      final noneDue = computeStillUsingSubscriptionNudge(
        subscriptions: <LocalSubscription>[subRecent],
        now: DateTime(2026, 10, 21, 14),
      );
      expect(noneDue, isNull);
    });

    test('keepSubscriptionChecked updates lastCheckedAt and Undo restores it',
        () async {
      final db = await _openSeededInMemoryDb();
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          activeHomeIdProvider.overrideWith(
            () => _FixedActiveHomeNotifier(V3CommitmentFixture.homeId),
          ),
          authProvider.overrideWith(
            () => _TestAuthNotifier(
              const CoveUser(
                id: V3CommitmentFixture.viewerUserId,
                email: 'you@cove.local',
                displayName: 'You',
              ),
            ),
          ),
          coveEmitActionProvider.overrideWithValue(
            ({
              required String eventType,
              required Map<String, dynamic> payload,
              String? targetHomeId,
            }) async {},
          ),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(commitmentsControllerProvider);
      final added = await ctrl.addCommitment(
        id: 'cult_sub',
        kind: CommitmentKind.subscription,
        name: 'Cult gym',
        amount: 2999,
        dueDay: 6,
        markedHow: CommitmentMarkedHow.auto,
        lastCheckedAt: DateTime.utc(2026, 7, 15),
        nowOverride: DateTime(2026, 7, 15, 10),
      );

      final beforeRow = await db.getSubscriptionById(added.subscriptionId);
      expect(
        computeStillUsingSubscriptionNudge(
          subscriptions: <LocalSubscription>[beforeRow!],
          now: DateTime(2026, 10, 21, 14),
        ),
        isNotNull,
      );

      final keepRes = await ctrl.keepSubscriptionChecked(
        id: added.subscriptionId,
        nowOverride: DateTime(2026, 10, 21, 14),
      );
      final afterKeep = await db.getSubscriptionById(added.subscriptionId);
      expect(
        computeStillUsingSubscriptionNudge(
          subscriptions: <LocalSubscription>[afterKeep!],
          now: DateTime(2026, 10, 21, 14),
        ),
        isNull,
      );

      await keepRes.undo();
      final afterUndo = await db.getSubscriptionById(added.subscriptionId);
      expect(
        computeStillUsingSubscriptionNudge(
          subscriptions: <LocalSubscription>[afterUndo!],
          now: DateTime(2026, 10, 21, 14),
        ),
        isNotNull,
      );
    });

    test('detects subscription price-went-up and price-went-down', () {
      final base = LocalSubscription(
        id: 'netflix_sub',
        homeId: V3CommitmentFixture.homeId,
        name: 'Netflix',
        amount: 649,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 11, 18),
        category: 'Entertainment',
        isActive: true,
        isPrivate: false,
        createdBy: V3CommitmentFixture.viewerUserId,
        createdAt: DateTime(2025, 1, 1),
        kind: CommitmentKind.subscription.wireValue,
        lastAmount: 499,
      );

      final up = computeSubscriptionPriceChange(base);
      expect(up, isNotNull);
      expect(up!.didIncrease, isTrue);
      expect(up.deltaAmount, 150.0);
      expect(up.formatInlineLabel(), 'up ₹150 from ₹499');
      expect(up.formatDetailLabel(), 'Up ₹150 from ₹499');

      final down = computeSubscriptionPriceChange(
        base.copyWith(amount: 399, lastAmount: const Value(499.0)),
      );
      expect(down, isNotNull);
      expect(down!.didDecrease, isTrue);
      expect(down.formatInlineLabel(), 'down ₹100 from ₹499');

      final unchanged = computeSubscriptionPriceChange(
        base.copyWith(amount: 649, lastAmount: const Value(649.0)),
      );
      expect(unchanged, isNull);
    });
  });

  // ===========================================================================
  // 4. LOANS OVERVIEW, SHARE OF PAY, CURVE, SORTING & TYPE TOTALS (`V3.4b` #4)
  // ===========================================================================
  group('4. Loans overview, share of pay, curve, grouping & types (V3.4b #4)',
      () {
    test('matches frames 486:16857 & 486:16944 across all 19 loans', () {
      final fixture = V3CommitmentFixtures.today();
      final loans = fixture.loansOverview();

      expect(loans.activeLoanCount, 19);
      expect(loans.monthlyEmis, 139310.0);
      expect(loans.leftToPay, 2328098.0);
      expect(loans.totalPayable, 4392507.0);
      expect(loans.paidBackPercent, 47);
      expect(loans.latestEndMonth, '2029-07');
      expect(loans.loanFreeMonth, '2029-08');
      expect(loans.loanFreeShortLabel, 'Aug ’29');
      expect(loans.loanFreeFullYearLabel, 'Aug 2029');
      expect(loans.endsLastSubtitle, 'Wedding loan ends last. 34 EMIs to go.');

      // Share of pay (`1,39,310 / 5,10,000 = 27%`, calm under 40%):
      expect(loans.shareOfPay.isKnown, isTrue);
      expect(loans.shareOfPay.percent, 27);
      expect(loans.shareOfPay.isCalm, isTrue);
      expect(loans.shareOfPay.band, LoanShareOfPayBand.wellUnder40);
      expect(loans.shareOfPay.percentOrUnknownLabel, '27%');
      expect(
        loans.shareOfPay.statusLine,
        'Under 40% is calm. You’re well under it.',
      );

      // Payoff curve points: monthly from earliest `firstEmiMonth` to `loanFreeMonth`,
      // `today` (`2026-10`) marked, final `0.0`:
      final curvePts = loans.payoffCurve.points;
      expect(curvePts.first.month, loans.payoffCurve.startMonth);
      expect(curvePts.last.month, '2029-08');
      expect(curvePts.last.balance, 0.0);
      expect(curvePts.last.isLoanFree, isTrue);
      final todayPoints =
          curvePts.where((p) => p.isToday).toList(growable: false);
      expect(todayPoints.length, 1);
      expect(todayPoints.single.month, '2026-10');
      expect(todayPoints.single.balance, 2328098.0);

      // Grouping `By who`: You (16, ₹1,14,100) and Ancy (3, ₹25,210):
      expect(loans.byWhoGroups.length, 2);
      expect(loans.byWhoGroups[0].label, 'You');
      expect(loans.byWhoGroups[0].count, 16);
      expect(loans.byWhoGroups[0].monthlyTotal, 114100.0);
      expect(loans.byWhoGroups[1].label, 'Ancy');
      expect(loans.byWhoGroups[1].count, 3);
      expect(loans.byWhoGroups[1].monthlyTotal, 25210.0);

      // Sorting `Ends first` & `Biggest`:
      final endsFirst =
          sortLoanItems(loans.runningLoans, LoanSortMode.endsFirst);
      expect(endsFirst.first.subscription.name, 'AC instalment');
      expect(endsFirst.first.endMonth, '2026-12');
      expect(endsFirst.first.leftInstallments, 3);
      expect(endsFirst.last.subscription.name, 'Wedding loan');
      expect(endsFirst.last.endMonth, '2029-07');

      final biggest = sortLoanItems(loans.runningLoans, LoanSortMode.biggest);
      expect(biggest.first.subscription.name, 'Wedding loan');
      expect(biggest.first.monthlyEmi, 25201.0);
      expect(biggest.first.leftToPay, 856834.0);

      // Stacked bar totals per type (`486:16960`):
      expect(loans.typeBreakdown.merchantEmis.count, 4);
      expect(loans.typeBreakdown.merchantEmis.monthlyTotal, 11524.0);
      expect(loans.typeBreakdown.cardEmis.count, 8);
      expect(loans.typeBreakdown.cardEmis.monthlyTotal, 29694.0);
      expect(loans.typeBreakdown.bankLoans.count, 7);
      expect(loans.typeBreakdown.bankLoans.monthlyTotal, 98092.0);
      final splitItems = loans.typeBreakdown.toSplitBarItems();
      expect(splitItems.length, 3);
      expect(splitItems[0].label, 'Merchant EMIs · 4');
      expect(splitItems[1].label, 'Card EMIs · 8');
      expect(splitItems[2].label, 'Bank loans · 7');

      // Coming up in October (`22 OCT · TOMORROW` = `₹5,274`, `25 OCT` = `₹25,201`):
      expect(loans.comingUpGroups.length, 2);
      expect(loans.comingUpGroups[0].headerLabel, '22 OCT · TOMORROW');
      expect(loans.comingUpGroups[0].dayTotal, 5274.0);
      expect(loans.comingUpGroups[1].headerLabel, '25 OCT');
      expect(loans.comingUpGroups[1].dayTotal, 25201.0);
    });

    test('zero regular pay returns unknown share of pay without division by zero',
        () {
      final zeroShare = computeLoanShareOfPay(
        monthlyEmis: 139310,
        regularPay: 0,
      );
      expect(zeroShare.isKnown, isFalse);
      expect(zeroShare.percent, isNull);
      expect(zeroShare.ratio, isNull);
      expect(zeroShare.band, LoanShareOfPayBand.unknown);
      expect(zeroShare.percentOrUnknownLabel, 'Unknown');
      expect(zeroShare.statusLine, isNull);

      // 31..40% and >40% bands:
      final midBand = computeLoanShareOfPay(
        monthlyEmis: 180000,
        regularPay: 500000, // 36%
      );
      expect(midBand.percent, 36);
      expect(midBand.isCalm, isTrue);
      expect(midBand.band, LoanShareOfPayBand.closeTo40);
      expect(midBand.statusLine, 'Under 40% is calm. You’re close to it.');

      final highBand = computeLoanShareOfPay(
        monthlyEmis: 225000,
        regularPay: 500000, // 45%
      );
      expect(highBand.percent, 45);
      expect(highBand.isCalm, isFalse);
      expect(highBand.isPastThreshold, isTrue);
      expect(highBand.band, LoanShareOfPayBand.past40);
      expect(
        highBand.statusLine,
        'Past 40%, lenders get careful. Worth slowing down.',
      );
    });
  });

  // ===========================================================================
  // 5. THE PLAN (`loanPlan` PORT FROM `wave1.js`, `V3.4b` #5)
  // ===========================================================================
  group('5. Loan payoff plan port (wave1.js loanPlan, V3.4b #5)', () {
    test('matches handoff loanPlan() numbers: Aug ’29 -> Mar ’28, 17 months sooner',
        () {
      final fixture = V3CommitmentFixtures.today();
      final overview = fixture.loansOverview();

      final plan = overview.plan;
      expect(plan.baseline.months, 34);
      expect(plan.baseline.loanFreeMonth, '2029-08');
      expect(plan.baseline.loanFreeShortLabel, 'Aug ’29');

      expect(plan.rolledNoExtra.months, 17);
      expect(plan.rolledNoExtra.loanFreeMonth, '2028-03');
      expect(plan.rolledNoExtra.loanFreeShortLabel, 'Mar ’28');
      expect(plan.rolledMonthsSooner, 17);
      expect(plan.rolledMonthsSoonerLabel, '17 months sooner');
      expect(
        plan.smallestFirstSubtitle,
        'AC instalment closes first, Dec ’26.',
      );
      expect(plan.canUseCostliestFirst, isFalse);
      expect(
        plan.costliestFirstSubtitle,
        'Least interest. Add each loan’s rate to see it.',
      );
      expect(
        plan.formatRolledSamePayLine(),
        'Loan-free by then, paying the same ₹1.39L a month.',
      );

      // Extra chips (`0`, `+₹2K`, `+₹5K`, `+₹10K`): deterministic and monotonically faster:
      var prevMonths = plan.rolledNoExtra.months;
      for (final extra in kLoanPlanExtraOptions.skip(1)) {
        final withExtra = computeLoanPlanComparison(
          runningLoans: overview.runningLoans,
          anchorMonth: '2026-10',
          selectedExtra: extra.toDouble(),
          preferredStrategy: LoanPlanStrategy.smallestFirst,
        );
        expect(withExtra.activePlan.months, lessThanOrEqualTo(prevMonths));
        prevMonths = withExtra.activePlan.months;
      }
      final plus10k = computeLoanPlanComparison(
        runningLoans: overview.runningLoans,
        anchorMonth: '2026-10',
        selectedExtra: 10000,
      );
      expect(plus10k.activePlan.months, 16);
      expect(plus10k.activePlan.loanFreeMonth, '2028-02');
      expect(plus10k.formatExtraImpactLine(), isNotNull);
    });

    test('costliestFirst activates only when every running loan has a rate / no_cost',
        () {
      final ratedFixture = V3CommitmentFixtures.withAllLoanInterestRates(
        V3CommitmentFixtures.today(),
      );
      final overview = ratedFixture.loansOverview(
        planStrategy: LoanPlanStrategy.costliestFirst,
      );

      expect(overview.plan.canUseCostliestFirst, isTrue);
      expect(
        overview.plan.effectiveStrategy,
        LoanPlanStrategy.costliestFirst,
      );
      expect(overview.plan.rolledNoExtra.months, 17);
      expect(overview.plan.rolledMonthsSooner, 17);
      expect(overview.plan.costliestFirstSubtitle, contains('closes first'));
    });
  });

  // ===========================================================================
  // 6. CLOSE EARLY MATHS (`486:19439`, `V3.4b` #6)
  // ===========================================================================
  group('6. Close early maths (486:19439, V3.4b #6)', () {
    test('matches frame 486:19439 for 3 picked loans (iPhone, Sofa, Watch EMIs)',
        () {
      final fixture = V3CommitmentFixtures.today();
      final loans = fixture.loansOverview();

      final closeSummary = computeCloseEarlySummary(
        runningLoans: loans.runningLoans,
        pickedLoanIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
        regularPay: 510000,
      );

      expect(closeSummary.pickedCount, 3);
      expect(closeSummary.cardCapsHeader, 'IF YOU CLOSE THESE 3');
      expect(closeSummary.markClosedButtonLabel, 'Mark 3 as closed');
      expect(closeSummary.moreInHandPerMonth, 12000.0);
      expect(closeSummary.overNextYear, 144000.0);
      expect(closeSummary.toCloseNow, 208000.0);
      expect(closeSummary.remainingMonthlyEmis, 127310.0);
      expect(closeSummary.remainingLeftToPay, 2120098.0);
      expect(closeSummary.remainingCount, 16);
      expect(closeSummary.newShareOfPay.percent, 25);

      // Zero regular pay produces unknown share without division by zero:
      final unknownPay = computeCloseEarlySummary(
        runningLoans: loans.runningLoans,
        pickedLoanIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
        regularPay: 0,
      );
      expect(unknownPay.newShareOfPay.isKnown, isFalse);
      expect(unknownPay.newShareOfPay.percent, isNull);
    });
  });

  // ===========================================================================
  // 7. SHARED MISSED & DUE FUNCTION (`V3.4b` #7)
  // ===========================================================================
  group('7. Shared missed & due evaluation (V3.4b #7)', () {
    test('classifies missed (oldest first), dueToday, dueTomorrow, dueUpcoming & autoDue',
        () {
      final now = DateTime(2026, 10, 21, 14);
      final subs = <LocalSubscription>[
        // Missed manual belonging only to Ancy (`14 Oct`):
        LocalSubscription(
          id: 'm_ancy',
          homeId: V3CommitmentFixture.homeId,
          name: 'Ancy card bill',
          amount: 3200,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 10, 14),
          category: 'Home',
          isActive: true,
          isPrivate: false,
          createdBy: V3CommitmentFixture.partnerUserId,
          createdAt: DateTime(2025, 1, 1),
          kind: CommitmentKind.bill.wireValue,
          dueDay: 14,
          markedHow: CommitmentMarkedHow.manual.wireValue,
          whoPays: CommitmentWhoPays.ancy.wireValue,
        ),
        // Missed manual #1 (`15 Oct`):
        LocalSubscription(
          id: 'm_old',
          homeId: V3CommitmentFixture.homeId,
          name: 'Electricity',
          amount: 2800,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 10, 15),
          category: 'Home',
          isActive: true,
          isPrivate: false,
          createdBy: V3CommitmentFixture.viewerUserId,
          createdAt: DateTime(2025, 1, 1),
          kind: CommitmentKind.bill.wireValue,
          dueDay: 15,
          markedHow: CommitmentMarkedHow.manual.wireValue,
          whoPays: CommitmentWhoPays.you.wireValue,
        ),
        // Missed manual #2 (`19 Oct`):
        LocalSubscription(
          id: 'm_new',
          homeId: V3CommitmentFixture.homeId,
          name: 'Card EMI',
          amount: 4000,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 10, 19),
          category: 'Finance',
          isActive: true,
          isPrivate: false,
          createdBy: V3CommitmentFixture.viewerUserId,
          createdAt: DateTime(2025, 1, 1),
          totalInstallments: 12,
          paidInstallments: 2,
          kind: CommitmentKind.loan.wireValue,
          loanType: CommitmentLoanType.cardEmi.wireValue,
          dueDay: 19,
          markedHow: CommitmentMarkedHow.manual.wireValue,
          whoPays: CommitmentWhoPays.both.wireValue,
          firstEmiMonth: '2026-08',
        ),
        // Manual due today (`21 Oct`):
        LocalSubscription(
          id: 'd_today',
          homeId: V3CommitmentFixture.homeId,
          name: 'Water bill',
          amount: 550,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 10, 21),
          category: 'Home',
          isActive: true,
          isPrivate: false,
          createdBy: V3CommitmentFixture.viewerUserId,
          createdAt: DateTime(2025, 1, 1),
          kind: CommitmentKind.bill.wireValue,
          dueDay: 21,
          markedHow: CommitmentMarkedHow.manual.wireValue,
          whoPays: CommitmentWhoPays.you.wireValue,
        ),
        // Auto due today (`21 Oct` -> lands in `autoDue`, NOT `missed` or `dueToday`):
        LocalSubscription(
          id: 'auto_today',
          homeId: V3CommitmentFixture.homeId,
          name: 'Broadband autopay',
          amount: 1199,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 10, 21),
          category: 'Home',
          isActive: true,
          isPrivate: false,
          createdBy: V3CommitmentFixture.viewerUserId,
          createdAt: DateTime(2025, 1, 1),
          kind: CommitmentKind.bill.wireValue,
          dueDay: 21,
          markedHow: CommitmentMarkedHow.auto.wireValue,
          whoPays: CommitmentWhoPays.you.wireValue,
        ),
        // Due tomorrow (`22 Oct`):
        LocalSubscription(
          id: 'd_tomorrow',
          homeId: V3CommitmentFixture.homeId,
          name: 'Car insurance',
          amount: 3600,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 10, 22),
          category: 'Home',
          isActive: true,
          isPrivate: false,
          createdBy: V3CommitmentFixture.viewerUserId,
          createdAt: DateTime(2025, 1, 1),
          kind: CommitmentKind.bill.wireValue,
          dueDay: 22,
          markedHow: CommitmentMarkedHow.manual.wireValue,
          whoPays: CommitmentWhoPays.you.wireValue,
        ),
        // Due later (`27 Oct`):
        LocalSubscription(
          id: 'd_later',
          homeId: V3CommitmentFixture.homeId,
          name: 'Rent',
          amount: 42000,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 10, 27),
          category: 'Home',
          isActive: true,
          isPrivate: false,
          createdBy: V3CommitmentFixture.viewerUserId,
          createdAt: DateTime(2025, 1, 1),
          kind: CommitmentKind.bill.wireValue,
          dueDay: 27,
          markedHow: CommitmentMarkedHow.manual.wireValue,
          whoPays: CommitmentWhoPays.both.wireValue,
        ),
      ];

      final householdSnap = evaluateCommitmentsDueAndMissed(
        subscriptions: subs,
        now: now,
        homeCreatorId: V3CommitmentFixture.viewerUserId,
      );
      expect(householdSnap.missedCount, 3);
      expect(
        householdSnap.missedItems.map((i) => i.subscription.id).toList(),
        equals(<String>['m_ancy', 'm_old', 'm_new']),
      );
      expect(householdSnap.dueTodayItems.single.subscription.id, 'd_today');
      expect(
        householdSnap.dueTomorrowItems.single.subscription.id,
        'd_tomorrow',
      );
      expect(
        householdSnap.dueUpcomingItems.any((i) => i.subscription.id == 'd_later'),
        isTrue,
      );
      expect(householdSnap.autoDueItems.single.subscription.id, 'auto_today');

      // Viewer-scoped missed excludes Ancy-only manual items:
      final viewerSnap = evaluateCommitmentsDueAndMissed(
        subscriptions: subs,
        now: now,
        viewerRole: CommitmentWhoPays.you,
        onlyMissedWhenPayableByViewer: true,
        homeCreatorId: V3CommitmentFixture.viewerUserId,
      );
      expect(viewerSnap.missedCount, 2);
      expect(viewerSnap.oldestMissed?.subscription.id, 'm_old');

      // Month-boundary `dueTomorrow` check (`28 Feb 2026 -> 1 Mar 2026`):
      final mar1Bill = LocalSubscription(
        id: 'mar_1',
        homeId: V3CommitmentFixture.homeId,
        name: 'Rent',
        amount: 42000,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 3, 1),
        category: 'Home',
        isActive: true,
        isPrivate: false,
        createdBy: V3CommitmentFixture.viewerUserId,
        createdAt: DateTime(2025, 1, 1),
        kind: CommitmentKind.bill.wireValue,
        dueDay: 1,
        markedHow: CommitmentMarkedHow.manual.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
      );
      final feb28Snap = evaluateCommitmentsDueAndMissed(
        subscriptions: <LocalSubscription>[mar1Bill],
        now: DateTime(2026, 2, 28, 12),
      );
      expect(feb28Snap.dueTomorrowItems.single.subscription.id, 'mar_1');
    });
  });

  // ===========================================================================
  // 8. AUTO MARKING & MULTI-DAY OFFLINE CATCH-UP + V3 SHELL OPEN (`V3.4b` #8)
  // ===========================================================================
  group('8. markDueAutoPayments & V3Shell open gate (V3.4b #8)', () {
    test('marks due auto bills & loans backdated to dueOn, is idempotent, catches up after 41 days closed, and supports Undo',
        () async {
      final db = await _openSeededInMemoryDb();
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          activeHomeIdProvider.overrideWith(
            () => _FixedActiveHomeNotifier(V3CommitmentFixture.homeId),
          ),
          authProvider.overrideWith(
            () => _TestAuthNotifier(
              const CoveUser(
                id: V3CommitmentFixture.viewerUserId,
                email: 'you@cove.local',
                displayName: 'You',
              ),
            ),
          ),
          coveEmitActionProvider.overrideWithValue(
            ({
              required String eventType,
              required Map<String, dynamic> payload,
              String? targetHomeId,
            }) async {},
          ),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(commitmentsControllerProvider);

      // 1) Auto monthly bill whose nextBillingDate is `2026-09-10` (phone closed for 41 days until `2026-10-21`):
      await ctrl.addCommitment(
        id: 'auto_elec',
        kind: CommitmentKind.bill,
        name: 'Electricity',
        amount: 2800,
        dueDay: 10,
        nextBillingDate: DateTime(2026, 9, 10),
        markedHow: CommitmentMarkedHow.auto,
        nowOverride: DateTime(2026, 9, 1, 9),
      );

      // 2) Auto-debit loan on its LAST EMI (`9` of `10` paid, final EMI due `2026-10-15`):
      await ctrl.addCommitment(
        id: 'auto_last_emi',
        kind: CommitmentKind.loan,
        loanType: CommitmentLoanType.bank,
        name: 'Phone loan',
        lender: 'HDFC',
        amount: 4500,
        dueDay: 15,
        totalInstallments: 10,
        paidInstallments: 9,
        firstEmiMonth: '2026-01',
        markedHow: CommitmentMarkedHow.auto,
        nowOverride: DateTime(2026, 9, 20, 9),
      );

      // 3) Manual bill past due (`2026-10-12`) -> MUST NOT be auto-marked:
      await ctrl.addCommitment(
        id: 'manual_card',
        kind: CommitmentKind.bill,
        name: 'Credit card',
        amount: 14000,
        dueDay: 12,
        nextBillingDate: DateTime(2026, 10, 12),
        markedHow: CommitmentMarkedHow.manual,
        nowOverride: DateTime(2026, 10, 1, 9),
      );

      final openNow = DateTime(2026, 10, 21, 9, 30);
      final result = await markDueAutoPayments(
        openNow,
        controller: ctrl,
      );

      // Marked 3 items: Electricity `2026-09-10`, Electricity `2026-10-10`, Phone loan `2026-10-15`:
      expect(result.didMarkAny, isTrue);
      expect(result.markedCount, 3);
      expect(result.countToastMessage, 'Marked 3 as paid');
      expect(
        result.markedItems.map((m) => '${m.subscriptionId}:${m.dueOn}').toList(),
        equals(<String>[
          'auto_elec:2026-09-10',
          'auto_elec:2026-10-10',
          'auto_last_emi:2026-10-15',
        ]),
      );

      // Backdated `paidOn == dueOn` with `source == 'auto'`:
      final sepPay =
          await db.getCommitmentPaymentByDueOn('auto_elec', '2026-09-10');
      final octPay =
          await db.getCommitmentPaymentByDueOn('auto_elec', '2026-10-10');
      final loanFinalPay =
          await db.getCommitmentPaymentByDueOn('auto_last_emi', '2026-10-15');
      final manualPay =
          await db.getCommitmentPaymentByDueOn('manual_card', '2026-10-12');

      expect(sepPay?.paidOn, '2026-09-10');
      expect(sepPay?.source, CommitmentPaymentSource.auto.wireValue);
      expect(octPay?.paidOn, '2026-10-10');
      expect(octPay?.source, CommitmentPaymentSource.auto.wireValue);
      expect(loanFinalPay?.paidOn, '2026-10-15');
      expect(loanFinalPay?.source, CommitmentPaymentSource.auto.wireValue);
      expect(manualPay, isNull);

      final elecAfter = await db.getSubscriptionById('auto_elec');
      expect(elecAfter?.nextBillingDate, DateTime(2026, 11, 10));

      final loanAfter = await db.getSubscriptionById('auto_last_emi');
      expect(loanAfter?.paidInstallments, 10);
      expect(loanAfter?.isActive, isFalse);
      expect(loanAfter?.closedHow, CommitmentClosedHow.paidOff.wireValue);

      // Idempotence: calling again at the same `now` marks nothing:
      final secondRun = await markDueAutoPayments(
        openNow,
        controller: ctrl,
      );
      expect(secondRun.didMarkAny, isFalse);
      expect(secondRun.markedCount, 0);

      // Undo reverses all 3 auto-marks in reverse chronological order:
      await result.undo();
      expect(
        await db.getCommitmentPaymentByDueOn('auto_elec', '2026-09-10'),
        isNull,
      );
      expect(
        await db.getCommitmentPaymentByDueOn('auto_elec', '2026-10-10'),
        isNull,
      );
      expect(
        await db.getCommitmentPaymentByDueOn('auto_last_emi', '2026-10-15'),
        isNull,
      );
      final elecRestored = await db.getSubscriptionById('auto_elec');
      expect(elecRestored?.nextBillingDate, DateTime(2026, 9, 10));
      final loanRestored = await db.getSubscriptionById('auto_last_emi');
      expect(loanRestored?.paidInstallments, 9);
      expect(loanRestored?.isActive, isTrue);
      expect(loanRestored?.closedHow, isNull);
    });

    testWidgets('V3Shell runs markDueAutoPayments on open and shows Undo toast once per day',
        (tester) async {
      final openNow = DateTime(2026, 10, 21, 9, 30);
      final subs = <LocalSubscription>[
        LocalSubscription(
          id: 'shell_auto_1',
          homeId: V3CommitmentFixture.homeId,
          name: 'Internet',
          amount: 999,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 10, 19),
          category: 'Internet',
          isActive: true,
          isPrivate: false,
          createdBy: V3CommitmentFixture.viewerUserId,
          createdAt: DateTime.utc(2026, 10, 1, 9),
          kind: CommitmentKind.bill.wireValue,
          dueDay: 19,
          markedHow: CommitmentMarkedHow.auto.wireValue,
          whoPays: CommitmentWhoPays.you.wireValue,
        ),
        LocalSubscription(
          id: 'shell_auto_2',
          homeId: V3CommitmentFixture.homeId,
          name: 'iCloud',
          amount: 75,
          currency: 'INR',
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 10, 20),
          category: 'Cloud',
          isActive: true,
          isPrivate: false,
          createdBy: V3CommitmentFixture.viewerUserId,
          createdAt: DateTime.utc(2026, 10, 1, 9),
          kind: CommitmentKind.subscription.wireValue,
          dueDay: 20,
          markedHow: CommitmentMarkedHow.auto.wireValue,
          whoPays: CommitmentWhoPays.you.wireValue,
        ),
      ];
      final payments = <LocalCommitmentPayment>[];
      final baseDayOne = V3CommitmentFixtures.dayOne();
      final shellFixture = V3CommitmentFixture(
        scenario: V3CommitmentScenario.today,
        now: openNow,
        activeMonth: '2026-10',
        home: baseDayOne.home,
        authUser: baseDayOne.authUser,
        viewerProfile: baseDayOne.viewerProfile,
        partnerProfile: baseDayOne.partnerProfile,
        hasPartner: true,
        viewerAvatar: baseDayOne.viewerAvatar,
        partnerAvatar: baseDayOne.partnerAvatar,
        budgetRows: baseDayOne.budgetRows,
        expenses: baseDayOne.expenses,
        subscriptions: subs,
        payments: payments,
        incomes: baseDayOne.incomes,
        incomeAmounts: baseDayOne.incomeAmounts,
      );
      late _RecordingAutoMarkController recorder;

      await withClock(Clock.fixed(openNow), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...shellFixture.providerOverrides(v3ShellEnabled: true),
              commitmentsControllerProvider.overrideWith((ref) {
                recorder = _RecordingAutoMarkController(
                  ref,
                  subscriptions: subs,
                  payments: payments,
                );
                return recorder;
              }),
            ],
            child: MaterialApp(
              home: V3Shell(
                selected: V3NavPlace.home,
                onSelect: (_) {},
                onAdd: () {},
                enableAutoReport: false,
                v2OverrideChild: const SizedBox.shrink(),
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(recorder.markCallCount, 1);
        expect(payments.length, 2);
        expect(payments[0].paidOn, '2026-10-19');
        expect(payments[1].paidOn, '2026-10-20');
        expect(find.text('Marked 2 as paid'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);

        // Tap Undo on the toast and verify both payment records are reversed:
        await tester.tap(find.text('Undo'));
        await tester.pump();
        expect(recorder.undoCallCount, 1);
        expect(payments, isEmpty);

        // Let any remaining toast animation settle cleanly:
        await tester.pump(const Duration(seconds: 4));
      });
    });
  });

  // ===========================================================================
  // 9 & 10. ALL 12 FIXTURES + EDGE CASES (LOAN STARTING THIS MONTH, TENURE 1, PAISE, COVEAMOUNT)
  // ===========================================================================
  group('9 & 10. Canonical 5 states + 7 edge fixtures + edge maths (V3.4b #9 & #10)',
      () {
    test('exercises all 12 V3CommitmentFixtures scenarios cleanly', () {
      expect(V3CommitmentFixtures.allFixtures().length, 12);
      expect(V3CommitmentFixtures.allFiveStates().length, 5);

      // 1. Today:
      final fToday = V3CommitmentFixtures.today();
      expect(fToday.billsOverview().leftThisMonth, 3600.0);
      expect(fToday.loansOverview().activeLoanCount, 19);

      // 2. Day one:
      final fDayOne = V3CommitmentFixtures.dayOne();
      expect(fDayOne.billsOverview().hasAnyBills, isFalse);
      expect(fDayOne.loansOverview().hasRunningLoans, isFalse);
      expect(fDayOne.loansOverview().shareOfPay.isKnown, isFalse);

      // 3. Missed a payment (`Wedding loan` due `25 Oct` missed on `26 Oct`):
      final fMissed = V3CommitmentFixtures.missedPayment();
      final dMissed = fMissed.dueSnapshot();
      expect(dMissed.missedCount, 1);
      expect(dMissed.oldestMissed?.subscription.name, 'Wedding loan');
      expect(fMissed.billsOverview().stillUsingNudge, isNull);

      // 4. Over budget:
      final fOver = V3CommitmentFixtures.overBudget();
      expect(fOver.loansOverview().activeLoanCount, 19);
      expect(fOver.billsOverview().isAllPaidThisMonth, isTrue);

      // 5. Month end (`1 Nov 2026`):
      final fMonthEnd = V3CommitmentFixtures.monthEnd();
      final bMonthEnd = fMonthEnd.billsOverview(month: '2026-11');
      expect(bMonthEnd.toGoCount, 22);
      expect(bMonthEnd.paidCount, 0);

      // 6. No bills:
      final fNoBills = V3CommitmentFixtures.noBills();
      expect(fNoBills.billsOverview().hasAnyBills, isFalse);
      expect(fNoBills.loansOverview().activeLoanCount, 19);

      // 7. No loans:
      final fNoLoans = V3CommitmentFixtures.noLoans();
      expect(fNoLoans.loansOverview().hasRunningLoans, isFalse);
      expect(
        computeV3HomeLoanFreeFromV17(
          subscriptions: fNoLoans.subscriptions,
          payments: fNoLoans.payments,
          now: fNoLoans.now,
        ),
        isNull,
      );

      // 8. All bills paid:
      final fAllPaid = V3CommitmentFixtures.allBillsPaid();
      final bAllPaid = fAllPaid.billsOverview();
      expect(bAllPaid.isAllPaidThisMonth, isTrue);
      expect(bAllPaid.leftThisMonth, 0.0);
      expect(bAllPaid.paidCount, 22);
      expect(bAllPaid.nextBillLabel, 'All paid');
      final homeAllPaid = computeV3HomeBillsFromV17(
        subscriptions: fAllPaid.subscriptions,
        payments: fAllPaid.payments,
        now: fAllPaid.now,
      );
      expect(homeAllPaid.state, V3BillsState.allPaid);

      // 9. Loan on its last EMI:
      final fLastEmi = V3CommitmentFixtures.loanOnLastEmi();
      final lLastEmi = fLastEmi.loansOverview();
      expect(lLastEmi.runningLoans.single.leftInstallments, 1);
      expect(lLastEmi.runningLoans.single.paidInstallments, 11);
      expect(lLastEmi.loanFreeMonth, '2026-11');

      // 10. Loan closed early (3 closed early -> 16 running):
      final fClosedEarly = V3CommitmentFixtures.loanClosedEarly();
      final lClosedEarly = fClosedEarly.loansOverview();
      expect(lClosedEarly.activeLoanCount, 16);
      expect(lClosedEarly.monthlyEmis, 127310.0);
      expect(lClosedEarly.leftToPay, 2120098.0);
      expect(lClosedEarly.closedLoans.length, 3);
      expect(
        lClosedEarly.closedLoans
            .every((c) => c.closedHow == CommitmentClosedHow.early),
        isTrue,
      );

      // 11. Ancy's loans only:
      final fAncyOnly = V3CommitmentFixtures.ancysLoansOnly();
      final lAncyOnly = fAncyOnly.loansOverview();
      expect(lAncyOnly.activeLoanCount, 3);
      expect(lAncyOnly.byWhoGroups.single.label, 'Ancy');
      expect(lAncyOnly.monthlyEmis, 25210.0);

      // 12. Month with a yearly bill due (`Diwali gifts ₹24,000` due `25 Oct`):
      final fYearlyDue = V3CommitmentFixtures.monthWithYearlyBillDue();
      final bYearlyDue = fYearlyDue.billsOverview();
      expect(bYearlyDue.leftThisMonth, 3600.0 + 24000.0);
      expect(bYearlyDue.toGoCount, 2);
      expect(bYearlyDue.yearlySetAside.totalMonthlySetAside, 4250.0);
    });

    test('handles loan starting this month, tenure 1, and paise cleanly', () {
      final now = DateTime(2026, 10, 21, 12);

      // Loan starting this month (`firstEmiMonth == '2026-10'`, due `28 Oct` in the future):
      final startingThisMonth = LocalSubscription(
        id: 'loan_start_oct',
        homeId: V3CommitmentFixture.homeId,
        name: 'Mixer EMI',
        amount: 2499.50,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 10, 28),
        category: 'Shopping',
        isActive: true,
        isPrivate: false,
        createdBy: V3CommitmentFixture.viewerUserId,
        createdAt: DateTime(2026, 10, 20),
        totalInstallments: 6,
        paidInstallments: 0,
        kind: CommitmentKind.loan.wireValue,
        loanType: CommitmentLoanType.merchantEmi.wireValue,
        lender: 'Amazon Pay',
        dueDay: 28,
        markedHow: CommitmentMarkedHow.auto.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
        firstEmiMonth: '2026-10',
      );

      // Tenure 1 loan (`totalInstallments == 1`, due `25 Oct`):
      final tenureOne = LocalSubscription(
        id: 'loan_tenure_1',
        homeId: V3CommitmentFixture.homeId,
        name: 'Pay-in-1 card split',
        amount: 1500.25,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 10, 25),
        category: 'Finance',
        isActive: true,
        isPrivate: false,
        createdBy: V3CommitmentFixture.viewerUserId,
        createdAt: DateTime(2026, 10, 5),
        totalInstallments: 1,
        paidInstallments: 0,
        kind: CommitmentKind.loan.wireValue,
        loanType: CommitmentLoanType.cardEmi.wireValue,
        lender: 'HDFC Millennia',
        dueDay: 25,
        markedHow: CommitmentMarkedHow.manual.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
        firstEmiMonth: '2026-10',
      );

      final loans = computeLoansOverview(
        subscriptions: <LocalSubscription>[startingThisMonth, tenureOne],
        now: now,
        regularPay: 100000,
      );
      expect(loans.activeLoanCount, 2);
      final itemStart = loans.runningLoans
          .firstWhere((i) => i.subscription.id == 'loan_start_oct');
      expect(itemStart.paidInstallments, 0);
      expect(itemStart.leftInstallments, 6);
      expect(itemStart.leftToPay, 14997.0); // 6 * 2499.50
      expect(itemStart.endMonth, '2027-03');
      expect(itemStart.loanFreeMonth, '2027-04');

      final itemTenure1 = loans.runningLoans
          .firstWhere((i) => i.subscription.id == 'loan_tenure_1');
      expect(itemTenure1.paidInstallments, 0);
      expect(itemTenure1.leftInstallments, 1);
      expect(itemTenure1.leftToPay, 1500.25);
      expect(itemTenure1.endMonth, '2026-10');
      expect(itemTenure1.loanFreeMonth, '2026-11');

      expect(loans.monthlyEmis, 3999.75);
      expect(loans.leftToPay, 16497.25);
      expect(formatCoveAmount(loans.monthlyEmis), '3,999.75');
      expect(formatCoveAmount(loans.leftToPay), '16,497.25');

      // Paise subscription + price change:
      final paiseBill = LocalSubscription(
        id: 'bill_paise',
        homeId: V3CommitmentFixture.homeId,
        name: 'Cloud backup',
        amount: 199.50,
        currency: 'INR',
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 10, 25),
        category: 'Entertainment',
        isActive: true,
        isPrivate: false,
        createdBy: V3CommitmentFixture.viewerUserId,
        createdAt: DateTime(2026, 1, 1),
        kind: CommitmentKind.subscription.wireValue,
        dueDay: 25,
        markedHow: CommitmentMarkedHow.manual.wireValue,
        whoPays: CommitmentWhoPays.you.wireValue,
        lastAmount: 149.25,
      );
      final paiseOverview = computeBillsOverview(
        subscriptions: <LocalSubscription>[paiseBill],
        month: '2026-10',
        now: now,
      );
      expect(paiseOverview.billsPerMonth, 199.50);
      expect(paiseOverview.leftThisMonth, 199.50);
      expect(
        paiseOverview.formatBillsPerMonthLabel(),
        '₹199.50 a month',
      );
      expect(
        paiseOverview.priceChanges['bill_paise']?.formatInlineLabel(),
        'up ₹50.25 from ₹149.25',
      );
    });

    testWidgets('CoveAmount from V3.0b formats computed bills & loans amounts in Indian system',
        (tester) async {
      final fixture = V3CommitmentFixtures.today(
        includeYearlySetAsideBills: false,
      );
      final bills = fixture.billsOverview();
      final loans = fixture.loansOverview();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: <Widget>[
                CoveAmount(
                  amount: bills.billsPerMonth,
                  style: V3Text.monoCard,
                ),
                CoveAmount(
                  amount: loans.leftToPay,
                  style: V3Text.monoCard,
                  compact: true,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('₹1,45,907'), findsOneWidget);
      expect(find.text('₹23.3L'), findsOneWidget);
    });
  });
}
