import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_tokens.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/expenses_screen.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/features/today/today_screen.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/charts/v3_tick_bar.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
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

class _InMemoryHomeKeyStore extends HomeKeyStore {
  final Map<String, Uint8List> _keys = <String, Uint8List>{};

  @override
  Future<void> saveKey(String homeId, Uint8List key) async {
    _keys[homeId] = Uint8List.fromList(key);
  }

  @override
  Future<Uint8List?> getKey(String homeId) async => _keys[homeId];

  @override
  Future<List<String>> getAllHomeIds() async => _keys.keys.toList();
}

class _FixedSavingsSource implements MoneySavingsSource {
  final MoneySavingsSnapshot snapshot;
  const _FixedSavingsSource(this.snapshot);

  @override
  MoneySavingsSnapshot savingsForMonth({
    required String month,
    required DateTime now,
  }) =>
      snapshot;
}

class _FixedHomeId extends ActiveHomeNotifier {
  final String id;
  _FixedHomeId(this.id);

  @override
  String? build() => id;
}

class _FixedHasPartner extends ActiveHomePartnerNotifier {
  final bool value;
  _FixedHasPartner(this.value);

  @override
  bool build() => value;
}

class _FixedAuth extends AuthNotifier {
  final CoveUser user;
  _FixedAuth(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
}

class _FixedUserProfile extends UserProfileNotifier {
  final UserProfileState initial;
  _FixedUserProfile(this.initial);

  @override
  UserProfileState build() => initial;
}

class _FixedPartnerProfile extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _FixedPartnerProfile(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _FixedShellFlag extends V3ShellFlagNotifier {
  final bool enabled;
  _FixedShellFlag([this.enabled = true]);

  @override
  bool build() => enabled;
}

class _FixedMonthlyBudget extends MonthlyBudgetNotifier {
  final double? initial;
  _FixedMonthlyBudget(this.initial);

  @override
  double? build() => initial;
}

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopSubscriptionController extends Fake
    implements SubscriptionController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

class _FakeReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _RecordingNotificationSink implements LocalNotificationSink {
  final List<({RenderedNotification notification, DateTime scheduledAt})>
      scheduled = <({RenderedNotification notification, DateTime scheduledAt})>[];

  @override
  Future<void> cancel({required int id, String? tag}) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async {
    scheduled.add((notification: notification, scheduledAt: scheduledAt));
  }

  @override
  Future<void> show(RenderedNotification notification) async {}
}

class _LiveV33hHarness {
  final AppDatabase db;
  final LocalStateStoreImpl stateStore;
  final _InMemoryHomeKeyStore keyStore;
  final SodiumCryptoService crypto;
  final V3MoneyFixture seed;
  final List<({String eventType, Map<String, dynamic> payload})> emitted =
      <({String eventType, Map<String, dynamic> payload})>[];

  _LiveV33hHarness._({
    required this.db,
    required this.stateStore,
    required this.keyStore,
    required this.crypto,
    required this.seed,
  });

  static Future<_LiveV33hHarness> create(V3MoneyFixture seed) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    MonthlyBudgetNotifier.storage = const FlutterSecureStorage();
    final db = AppDatabase(NativeDatabase.memory());
    final crypto = SodiumCryptoService();
    final keyStore = _InMemoryHomeKeyStore();
    await keyStore.saveKey(seed.home.id, crypto.generateHomeKey());
    final stateStore = LocalStateStoreImpl(db);

    await db.into(db.localHomes).insert(seed.home);
    for (final b in seed.budgetRows) {
      await db.into(db.localBudgetMonths).insert(b);
    }
    for (final e in seed.expenses) {
      await db.into(db.localExpenses).insert(e);
    }
    for (final s in seed.subscriptions) {
      await db.into(db.localSubscriptions).insert(s);
    }
    for (final inc in seed.incomes) {
      await db.into(db.localIncomes).insert(inc);
    }
    for (final amt in seed.incomeAmounts) {
      await db.into(db.localIncomeAmounts).insert(amt);
    }
    for (final rec in seed.incomeReceipts) {
      await db.into(db.localIncomeReceipts).insert(rec);
    }

    return _LiveV33hHarness._(
      db: db,
      stateStore: stateStore,
      keyStore: keyStore,
      crypto: crypto,
      seed: seed,
    );
  }

  List<Override> overrides({
    DateTime? nowOverride,
    bool hasPartnerOverride = true,
    List<MoneyGoalSummary> goals = const <MoneyGoalSummary>[],
    MoneySavingsSource? savingsSource,
    bool v3ShellEnabled = true,
  }) {
    final effectiveNow = nowOverride ?? seed.now;
    return <Override>[
      appDatabaseProvider.overrideWithValue(db),
      localStateStoreProvider.overrideWithValue(stateStore),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      coveEmitActionProvider.overrideWithValue(
        ({
          required String eventType,
          required Map<String, dynamic> payload,
          String? targetHomeId,
        }) async {
          emitted.add((eventType: eventType, payload: payload));
          final rawTs = (payload['updated_at'] ??
              payload['seen_at'] ??
              payload['deleted_at'] ??
              payload['created_at']) as String?;
          final ts = (rawTs != null ? DateTime.tryParse(rawTs) : null) ??
              clock.now().toUtc();
          await stateStore.applyEvent(
            homeId: targetHomeId ?? seed.home.id,
            eventType: eventType,
            payload: payload,
            timestamp: ts.toUtc(),
            authorId: seed.authUser.id,
          );
        },
      ),
      homeClockNowProvider.overrideWithValue(effectiveNow),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      v3ShellProvider.overrideWith(() => _FixedShellFlag(v3ShellEnabled)),
      activeHomeIdProvider.overrideWith(() => _FixedHomeId(seed.home.id)),
      activeHomeHasPartnerProvider.overrideWith(
        () => _FixedHasPartner(hasPartnerOverride),
      ),
      authProvider.overrideWith(() => _FixedAuth(seed.authUser)),
      userProfileProvider.overrideWith(
        () => _FixedUserProfile(seed.viewerProfile),
      ),
      partnerProfileProvider.overrideWith(
        () => _FixedPartnerProfile(seed.partnerProfile),
      ),
      monthlyBudgetProvider.overrideWith(
        () => _FixedMonthlyBudget(seed.home.monthlyBudget),
      ),
      checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
      for (final screen in CoveScreen.values)
        firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
      v3SavingsGoalsProvider.overrideWithValue(
        List<MoneyGoalSummary>.unmodifiable(goals),
      ),
      if (savingsSource != null)
        v3MoneySavingsSourceProvider.overrideWithValue(savingsSource),
    ];
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(db.close);
  }
}

List<Override> _fullHomeFixtureOverrides(
  V3MoneyFixture fixture, {
  bool v3ShellEnabled = true,
  List<MoneyGoalSummary>? goals,
  MoneySavingsSource? savingsSource,
  List<LocalMoneyDateMark>? moneyDateMarks,
  List<LocalPayAllocation> payAllocations = const <LocalPayAllocation>[],
  Set<String>? dismissedHomeReportMonths,
  Set<String>? dismissedHomePaydayMonths,
  List<LocalCalendarEvent> calendarEvents = const <LocalCalendarEvent>[],
  List<LocalHabit> habits = const <LocalHabit>[],
  List<LocalListItem> listItems = const <LocalListItem>[],
}) {
  return <Override>[
    ...fixture.providerOverrides(
      v3ShellEnabled: v3ShellEnabled,
      goals: goals,
      savingsSource: savingsSource,
      moneyDateMarks: moneyDateMarks,
      payAllocations: payAllocations,
      dismissedHomeReportMonths: dismissedHomeReportMonths,
      dismissedHomePaydayMonths: dismissedHomePaydayMonths,
    ),
    checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    activeHomeHabitsProvider.overrideWithValue(
      AsyncData<List<LocalHabit>>(habits),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWithValue(
      const AsyncData<List<LocalHabitCheckin>>(<LocalHabitCheckin>[]),
    ),
    activeHomeCalendarEventsProvider.overrideWithValue(
      AsyncData<List<LocalCalendarEvent>>(calendarEvents),
    ),
    activeHomeRoutinesProvider.overrideWithValue(
      const AsyncData<List<Routine>>(<Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWithValue(
      const AsyncData<List<RoutineEvent>>(<RoutineEvent>[]),
    ),
    activeHomeListsProvider.overrideWithValue(
      const AsyncData<List<LocalList>>(<LocalList>[]),
    ),
    activeHomeListItemsProvider.overrideWith(
      (_, _) => Stream<List<LocalListItem>>.value(listItems),
    ),
    activeHomeAllListItemsProvider.overrideWithValue(
      AsyncData<List<LocalListItem>>(listItems),
    ),
    activeHomeOutboxProvider.overrideWithValue(
      const AsyncData<List<LocalOutboxEvent>>(<LocalOutboxEvent>[]),
    ),
    subscriptionControllerProvider.overrideWithValue(
      _NoopSubscriptionController(),
    ),
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(_NoopListController()),
    pendingDeleteIdsProvider(PendingDeleteKind.habit)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.event)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.routineEvent)
        .overrideWithValue(const <String>{}),
    pendingDeleteIdsProvider(PendingDeleteKind.listItem)
        .overrideWithValue(const <String>{}),
  ];
}

Future<void> _pumpTestApp(
  WidgetTester tester, {
  required DateTime now,
  required List<Override> overrides,
  required Widget home,
  Size size = const Size(393, 950),
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2.0
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  await withClock(Clock.fixed(now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          home: V3ToastHost(
            aboveNavBar: false,
            child: Scaffold(
              backgroundColor: V3Colors.bg,
              body: home,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
    V3Sheet.resetTestState();
    V3MonthReportAutoOpenGate.resetTestState();
    V3ReportAutoOpenDismissedNotifier.resetTestState();
    V3HomeReportCardDismissedNotifier.resetTestState();
    V3HomePaydayCardDismissedNotifier.resetTestState();
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
  });

  // ===========================================================================
  // PART 1: GIVE IT A JOB SHEET (`V3GiveItAJobSheet`)
  // ===========================================================================
  group('Part 1 — V3GiveItAJobSheet, goals gate, presets, write & Undo', () {
    test('computeGiveItAJobAmountPresets never exceeds noJobYet across all balances', () {
      expect(computeGiveItAJobAmountPresets(0), isEmpty);
      expect(computeGiveItAJobAmountPresets(-500), isEmpty);

      // >= ₹1L -> canonical [25K, 50K, 1L] with ₹50K default.
      final full = computeGiveItAJobAmountPresets(155783);
      expect(full, const <double>[25000, 50000, 100000]);
      expect(defaultGiveItAJobAmount(full), 50000);

      // ₹60K -> [25K, 50K, 60K], all <= 60K.
      final mid = computeGiveItAJobAmountPresets(60000);
      expect(mid, const <double>[25000, 50000, 60000]);
      expect(mid.every((v) => v <= 60000), isTrue);

      // ₹18K -> [5K, 10K, 18K], all <= 18K.
      final small = computeGiveItAJobAmountPresets(18000);
      expect(small, const <double>[5000, 10000, 18000]);
      expect(small.every((v) => v <= 18000), isTrue);

      // ₹800 -> [800], strictly <= 800.
      final tiny = computeGiveItAJobAmountPresets(800);
      expect(tiny, const <double>[800]);
      expect(tiny.every((v) => v <= 800), isTrue);
    });

    testWidgets(
      'goals stub is empty today: entry points on Income, Home, and V3GiveItAJobSheet.show are absent/no-op',
      (tester) async {
        final monthEnd = V3MoneyFixtures.monthEnd();
        final seenOct = <LocalMoneyDateMark>[
          LocalMoneyDateMark(
            homeId: monthEnd.home.id,
            month: '2026-10',
            userId: V3MoneyFixture.viewerUserId,
            seenAt: DateTime.utc(2026, 11, 1, 9, 0),
          ),
        ];

        // Default v3SavingsGoalsProvider (no override) is empty.
        final container = ProviderContainer(
          overrides: monthEnd.providerOverrides(moneyDateMarks: seenOct),
        );
        addTearDown(container.dispose);
        expect(container.read(v3SavingsGoalsProvider), isEmpty);
        expect(container.read(v3HasSavingsGoalsProvider), isFalse);

        // 1. Home on payday (after report seen) shows NO payday Give-it-a-job card.
        await _pumpTestApp(
          tester,
          now: monthEnd.now,
          overrides: _fullHomeFixtureOverrides(
            monthEnd,
            moneyDateMarks: seenOct,
          ),
          home: const V3Home(),
        );
        expect(find.byKey(V3PaydayGiveItAJobCard.cardKey), findsNothing);
        expect(find.textContaining('has no plan yet'), findsNothing);

        // 2. V3GiveItAJobSheet.show returns false and does not open a modal.
        final ctx = tester.element(find.byType(V3Home));
        final opened = await V3GiveItAJobSheet.show(context: ctx);
        await tester.pumpAndSettle();
        expect(opened, isFalse);
        expect(find.byKey(V3GiveItAJobSheet.sheetKey), findsNothing);

        // 3. V3IncomePage hides "Give it a job" button when goals are empty.
        await _pumpTestApp(
          tester,
          now: monthEnd.now,
          overrides: monthEnd.providerOverrides(),
          home: const V3IncomePage(),
          size: const Size(393, 1100),
        );
        expect(find.byKey(V3IncomePage.giveItAJobButtonKey), findsNothing);
      },
    );

    testWidgets(
      'renders exact 486:12632 copy & figures from fixtures, omits Savings with no savings data vs shows it with savings data, and updates split + completion line live',
      (tester) async {
        final monthEnd = V3MoneyFixtures.monthEnd();

        // 1. No savings data: Savings row omitted -> 01 Loans, 02 Bills, 03 Spend budget.
        await _pumpTestApp(
          tester,
          now: monthEnd.now,
          overrides: monthEnd.providerOverrides(
            goals: V3IncomeFixtures.sampleGoals,
          ),
          home: const V3GiveItAJobSheet(),
          size: const Size(393, 1100),
        );

        expect(find.text('PAYDAY · 1 NOV', findRichText: true), findsOneWidget);
        expect(find.text('Plan it'), findsOneWidget);
        expect(
          find.text(
            '₹5.1L came in. Savings go first, then the rest.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(V3GiveItAJobSheet.breakdownRowKey('Savings')),
          findsNothing,
        );
        expect(
          find.byKey(V3GiveItAJobSheet.breakdownRowKey('Loans')),
          findsOneWidget,
        );
        expect(find.text('19 EMIs', findRichText: true), findsOneWidget);
        expect(find.text('₹1,39,310', findRichText: true), findsOneWidget);
        expect(
          find.byKey(V3GiveItAJobSheet.breakdownRowKey('Bills')),
          findsOneWidget,
        );
        expect(find.text('22 bills', findRichText: true), findsOneWidget);
        expect(find.text('₹1,45,907', findRichText: true), findsOneWidget);
        expect(
          find.byKey(V3GiveItAJobSheet.breakdownRowKey('Spend budget')),
          findsOneWidget,
        );
        expect(find.text('₹1.7K a day', findRichText: true), findsOneWidget);
        expect(find.text('₹50,000', findRichText: true), findsOneWidget);

        // 2. With savings data (₹19,000 SIPs): matches 486:12632 to the rupee (`₹1,55,783`, `30% OF PAY`).
        await _pumpTestApp(
          tester,
          now: monthEnd.now,
          overrides: monthEnd.providerOverrides(
            goals: V3IncomeFixtures.sampleGoals,
            savingsSource: const _FixedSavingsSource(
              MoneySavingsSnapshot(
                savedThisMonth: 19000,
                savedSoFar: 648500,
                hasData: true,
              ),
            ),
          ),
          home: const V3GiveItAJobSheet(
            savingsSublineOverride: 'SIPs on the 25th',
          ),
          size: const Size(393, 1150),
        );

        expect(
          find.byKey(V3GiveItAJobSheet.breakdownRowKey('Savings')),
          findsOneWidget,
        );
        expect(find.text('SIPs on the 25th', findRichText: true), findsOneWidget);
        expect(find.text('₹19,000', findRichText: true), findsOneWidget);
        expect(find.text('UNPLANNED'), findsOneWidget);
        expect(find.text('30% OF PAY', findRichText: true), findsOneWidget);
        expect(find.text('₹1,55,783', findRichText: true), findsOneWidget);
        expect(find.byType(V3TickBar), findsOneWidget);
        expect(
          find.text('₹50K to Emergency fund', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('₹1.06L stays as a buffer', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text(
            'Emergency fund is done in about 2 months.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(
          find.text('Give ₹50K a job', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Not now'), findsOneWidget);

        // Selecting ₹1L updates button label, buffer (`₹55.8K stays as a buffer`), and months (`2 months` -> ceil(120k/115k) = 2; Goa trip 50k/(10k+100k) = 1 month).
        await tester.tap(find.byKey(V3GiveItAJobSheet.amountChipKey(100000)));
        await tester.pumpAndSettle();
        expect(find.text('Give ₹1L a job', findRichText: true), findsOneWidget);
        expect(
          find.text('₹55.8K stays as a buffer', findRichText: true),
          findsOneWidget,
        );

        await tester.tap(find.byKey(V3GiveItAJobSheet.targetChipKey('g3')));
        await tester.pumpAndSettle();
        expect(
          find.text('Goa trip is done in about 1 month.', findRichText: true),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'live SQLite: tapping "Give ₹50K a job" writes LocalPayAllocations, emits outbox event, updates PayPlan, and Undo reverts cleanly; "Not now" writes nothing',
      (tester) async {
        final seed = V3MoneyFixtures.monthEnd();
        final harness = (await tester.runAsync(
          () => _LiveV33hHarness.create(seed),
        ))!;

        await _pumpTestApp(
          tester,
          now: seed.now,
          overrides: harness.overrides(goals: V3IncomeFixtures.sampleGoals),
          home: const V3IncomePage(),
          size: const Size(393, 1150),
        );

        // Open sheet from V3IncomePage's "Give it a job" button.
        await tester.ensureVisible(
          find.byKey(V3IncomePage.giveItAJobButtonKey),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3IncomePage.giveItAJobButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3GiveItAJobSheet.sheetKey), findsOneWidget);

        // First test "Not now": closes sheet and writes zero rows.
        await tester.ensureVisible(find.byKey(V3GiveItAJobSheet.notNowButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3GiveItAJobSheet.notNowButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3GiveItAJobSheet.sheetKey), findsNothing);
        final rowsAfterNotNow =
            await tester.runAsync(() => harness.db.getPayAllocations(seed.home.id));
        expect(rowsAfterNotNow, isEmpty);

        // Reopen and tap "Give ₹50K a job".
        await tester.tap(find.byKey(V3IncomePage.giveItAJobButtonKey));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(V3GiveItAJobSheet.primaryButtonKey),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3GiveItAJobSheet.primaryButtonKey));
        await tester.pumpAndSettle();

        // Sheet dismissed, row persisted in SQLite, outbox event emitted, toast shown.
        expect(find.byKey(V3GiveItAJobSheet.sheetKey), findsNothing);
        final rows = (await tester.runAsync(
          () => harness.db.getPayAllocations(seed.home.id),
        ))!;
        expect(rows, hasLength(1));
        expect(rows.single.month, '2026-11');
        expect(rows.single.label, 'Emergency fund');
        expect(rows.single.goalRef, 'g1');
        expect(rows.single.amountPerMonth, 50000.0);
        expect(rows.single.status, 'active');
        expect(
          harness.emitted.any(
            (e) => e.eventType == PayAllocationEventTypes.created,
          ),
          isTrue,
        );
        expect(
          find.text('₹50K a month goes to Emergency fund from the 1st'),
          findsOneWidget,
        );
        expect(find.text('Undo'), findsOneWidget);

        // Tap Undo -> deletes allocation row & emits delete event.
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        final rowsAfterUndo = (await tester.runAsync(
          () => harness.db.getPayAllocations(seed.home.id),
        ))!;
        expect(rowsAfterUndo, isEmpty);
        expect(
          harness.emitted.any(
            (e) => e.eventType == PayAllocationEventTypes.deleted,
          ),
          isTrue,
        );

        await harness.dispose(tester);
      },
    );
  });

  // ===========================================================================
  // PART 2: HOME NUDGE ORDER, CARDS, HEADLINE & DAY ONE
  // ===========================================================================
  group('Part 2 — Home single-card nudge priority, report/payday actions, headline & Day one', () {
    testWidgets(
      'enforces strict single-card order (missed payment -> month-end report -> payday Give it a job) and handles Open report, Mark as seen, Give it a job, and Later + Undo',
      (tester) async {
        final baseMonthEnd = V3MoneyFixtures.monthEnd();
        // Inject one slipped October EMI on Sun 1 Nov so ALL THREE nudges are simultaneously eligible!
        final slippedSubscriptions = <LocalSubscription>[
          for (final s in baseMonthEnd.subscriptions)
            if (s.id == 'e1')
              s.copyWith(nextBillingDate: DateTime(2026, 10, 25))
            else
              s,
        ];
        final allThreeEligible = V3MoneyFixture(
          scenario: V3MoneyScenario.monthEnd,
          now: baseMonthEnd.now,
          activeMonth: baseMonthEnd.activeMonth,
          home: baseMonthEnd.home,
          authUser: baseMonthEnd.authUser,
          viewerProfile: baseMonthEnd.viewerProfile,
          partnerProfile: baseMonthEnd.partnerProfile,
          hasPartner: true,
          viewerAvatar: baseMonthEnd.viewerAvatar,
          partnerAvatar: baseMonthEnd.partnerAvatar,
          budgetRows: baseMonthEnd.budgetRows,
          expenses: baseMonthEnd.expenses,
          subscriptions: slippedSubscriptions,
          incomes: baseMonthEnd.incomes,
          incomeAmounts: baseMonthEnd.incomeAmounts,
        );

        // 1. When all 3 nudges apply -> ONLY MissedPaymentCard shows!
        await _pumpTestApp(
          tester,
          now: allThreeEligible.now,
          overrides: _fullHomeFixtureOverrides(
            allThreeEligible,
            goals: V3IncomeFixtures.sampleGoals,
          ),
          home: const V3Home(),
        );
        expect(find.byKey(V3MissedStack.topCardKey), findsOneWidget);
        expect(find.byKey(V3MonthReportReadyCard.cardKey), findsNothing);
        expect(find.byKey(V3PaydayGiveItAJobCard.cardKey), findsNothing);
        expect(find.text('One EMI slipped by.'), findsOneWidget);

        // 2. With no missed payment (standard Month end + goals) -> ONLY MonthReportReadyCard shows!
        final harness = (await tester.runAsync(
          () => _LiveV33hHarness.create(baseMonthEnd),
        ))!;
        await _pumpTestApp(
          tester,
          now: baseMonthEnd.now,
          overrides: harness.overrides(
            goals: V3IncomeFixtures.sampleGoals,
            savingsSource: const _FixedSavingsSource(
              MoneySavingsSnapshot(
                savedThisMonth: 19000,
                savedSoFar: 648500,
                hasData: true,
              ),
            ),
          ),
          home: const V3Home(),
        );
        expect(find.text('Payday! A fresh month.'), findsOneWidget);
        expect(find.text('Plan it together today.'), findsOneWidget);
        expect(find.byKey(V3MissedStack.topCardKey), findsNothing);
        expect(find.byKey(V3MonthReportReadyCard.cardKey), findsOneWidget);
        expect(find.byKey(V3PaydayGiveItAJobCard.cardKey), findsNothing);
        expect(find.text('October report is ready'), findsOneWidget);

        // Tap "Later" on report card -> dismisses report card and reveals PaydayGiveItAJobCard!
        await tester.tap(find.byKey(V3MonthReportReadyCard.laterButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3MonthReportReadyCard.cardKey), findsNothing);
        expect(find.byKey(V3PaydayGiveItAJobCard.cardKey), findsOneWidget);
        expect(
          find.text('₹1,55,783 has no plan yet', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('Plan it before it blends into the month. Savings first?'),
          findsOneWidget,
        );

        // Undo "Later" -> brings back report card and hides payday card again!
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(find.byKey(V3MonthReportReadyCard.cardKey), findsOneWidget);
        expect(find.byKey(V3PaydayGiveItAJobCard.cardKey), findsNothing);

        // Tap "Open the report" -> opens V3MonthReportSheet -> tap "Mark as seen" -> permanently clears report card and reveals payday card!
        await tester.tap(find.byKey(V3MonthReportReadyCard.openReportButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3MonthReportSheet.sheetKey), findsOneWidget);

        final reportScroll = find.descendant(
          of: find.byKey(V3MonthReportSheet.sheetKey),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.byKey(V3MonthReportSheet.markAsSeenButtonKey),
          250,
          scrollable: reportScroll.first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3MonthReportSheet.markAsSeenButtonKey));
        await tester.pumpAndSettle();
        // Close report sheet via grabber.
        await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
        await tester.pumpAndSettle();

        expect(find.byKey(V3MonthReportReadyCard.cardKey), findsNothing);
        expect(find.byKey(V3PaydayGiveItAJobCard.cardKey), findsOneWidget);

        // Tap "Give it a job" on payday card -> opens V3GiveItAJobSheet -> save allocation -> clears payday card!
        await tester.tap(find.byKey(V3PaydayGiveItAJobCard.giveItAJobButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3GiveItAJobSheet.sheetKey), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(V3GiveItAJobSheet.primaryButtonKey),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3GiveItAJobSheet.primaryButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(V3PaydayGiveItAJobCard.cardKey), findsNothing);
        await harness.dispose(tester);
      },
    );

    test('Home headline uses real payday & report signals (custom payday day and post-planning completion)', () {
      // Custom salary payday on the 25th with unplanned money triggers Payday headline even when monthStartDay == 1.
      const customPaydaySignals = HomeSignals(
        monthStartDay: 1,
        hasUnseenMonthReport: false,
        isPaydayToday: true,
        noJobYetAmount: 85000,
      );
      expect(
        composeHomeHeadline(customPaydaySignals, DateTime(2026, 10, 25, 14, 0)),
        equals(('Payday! A fresh month.', 'Plan it together today.')),
      );

      // On the 1st of the month, once the report is marked seen AND all pay has a job (`noJobYet == 0`),
      // headline advances calmly to time-of-day.
      const allPlannedOnFirst = HomeSignals(
        monthStartDay: 1,
        monthlyBudget: 50000,
        monthlySpent: 0,
        hasUnseenMonthReport: false,
        isPaydayToday: true,
        noJobYetAmount: 0,
      );
      expect(
        composeHomeHeadline(allPlannedOnFirst, DateTime(2026, 11, 1, 14, 0)),
        equals(('Spends are on track.', 'Nice. Keep it going.')),
      );
    });

    testWidgets(
      'V3.9b Day one Home: the home illustration above the line, which uses the member\'s real first name',
      (tester) async {
        final seed = V3MoneyFixtures.dayOne(
          viewerName: 'Meera Iyer',
          partnerName: 'Ancy',
        );
        final harness = (await tester.runAsync(
          () => _LiveV33hHarness.create(seed),
        ))!;
        await _pumpTestApp(
          tester,
          now: seed.now,
          overrides: harness.overrides(hasPartnerOverride: false),
          home: const V3Home(),
        );
        expect(find.text('Welcome home, Meera.'), findsOneWidget);
        expect(find.text('Welcome home, Saba.'), findsNothing);
        final art = find.byWidgetPredicate(
          (w) => w is V3Illustration && w.name == V3Art.home,
        );
        expect(art, findsOneWidget);
        expect(
          tester.getBottomLeft(art).dy,
          lessThan(tester.getTopLeft(find.text('Welcome home, Meera.')).dy),
        );

        await harness.dispose(tester);
      },
    );

    testWidgets(
      'Day one Home (692:48018): exact copy, opens New income / Budget / Pairing QR / Add plan, done steps stay as done until Home leaves day one',
      (tester) async {
        final dayOneSeed = V3MoneyFixtures.dayOne(
          viewerName: 'Saba',
          partnerName: 'Ancy',
        );
        final harness = (await tester.runAsync(
          () => _LiveV33hHarness.create(dayOneSeed),
        ))!;

        // Step 0: 0 of 3 steps complete -> all 3 START HERE cards show!
        await _pumpTestApp(
          tester,
          now: dayOneSeed.now,
          overrides: harness.overrides(hasPartnerOverride: false),
          home: const V3Home(),
        );

        expect(find.text('Welcome home, Saba.'), findsOneWidget);
        expect(find.text('Let’s set up money first.'), findsOneWidget);
        // V3.12h: income, budget and plan, plus the invite (PROPOSED 1)
        // while no partner has joined.
        expect(find.text('Four steps, in any order.'), findsOneWidget);
        expect(find.text('START HERE'), findsOneWidget);
        expect(find.text('STEP 1 OF 4', findRichText: true), findsOneWidget);
        expect(find.byKey(V3HomeDayOneBody.stepIncomeKey), findsOneWidget);
        expect(find.byKey(V3HomeDayOneBody.stepBudgetKey), findsOneWidget);
        expect(find.text('Set a monthly budget'), findsOneWidget);
        expect(find.text('Cove turns it into a daily amount.'), findsOneWidget);
        expect(find.text('Add your income'), findsOneWidget);
        expect(
          find.text('Salary or freelance. Cove plans around it.'),
          findsOneWidget,
        );
        expect(find.byKey(V3HomeDayOneBody.stepInviteKey), findsOneWidget);
        expect(find.text('Invite your partner'), findsOneWidget);
        expect(
          find.text('A link or a QR. It’s your partner’s home too.'),
          findsOneWidget,
        );
        expect(find.byKey(V3HomeDayOneBody.stepPlanKey), findsOneWidget);
        expect(find.text('Add your first plan'), findsOneWidget);
        expect(find.text('Dinner, a call, a trip.'), findsOneWidget);
        expect(
          find.text(
            'You add everything yourself. Cove never reads your bank, SMS or email.',
          ),
          findsOneWidget,
        );
        // V3.9b: the Day one picture is the home illustration.
        expect(
          find.byWidgetPredicate((w) => w is V3Illustration && w.name == V3Art.home),
          findsOneWidget,
        );
        expect(find.byType(V3PrimaryIcon), findsNothing);

        // The budget step opens the Budget sheet Spends uses.
        await tester.ensureVisible(find.byKey(V3HomeDayOneBody.stepBudgetKey));
        await tester.tap(find.byKey(V3HomeDayOneBody.stepBudgetKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3BudgetSetupSheet.sheetKey), findsOneWidget);
        Navigator.of(
          tester.element(find.byKey(V3BudgetSetupSheet.sheetKey)),
        ).pop();
        await tester.pumpAndSettle();

        // The invite line opens the v3 invite page (V3.8k).
        await tester.ensureVisible(find.byKey(V3HomeDayOneBody.stepInviteKey));
        await tester.tap(find.byKey(V3HomeDayOneBody.stepInviteKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3InviteScreen), findsOneWidget);
        Navigator.of(tester.element(find.byType(V3InviteScreen))).pop();
        await tester.pumpAndSettle();

        // The plan line opens V3AddSheetFrame wrapping AddFlow.
        await tester.ensureVisible(find.byKey(V3HomeDayOneBody.stepPlanKey));
        await tester.tap(find.byKey(V3HomeDayOneBody.stepPlanKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3AddSheetFrame), findsOneWidget);
        expect(
          find.textContaining('New plan', findRichText: true),
          findsOneWidget,
        );
        Navigator.of(tester.element(find.byType(V3AddSheetFrame))).pop();
        await tester.pumpAndSettle();

        // The burnt button ("Add your income") opens New income -> save.
        await tester.ensureVisible(find.byKey(V3HomeDayOneBody.stepIncomeKey));
        await tester.tap(find.byKey(V3HomeDayOneBody.stepIncomeKey));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(V3HowDoYouGetPaidPopup.rowKey(V3HowPaid.salary)),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3AddIncomeSheet.sheetKey), findsOneWidget);
        await tester.enterText(
          find.byKey(V3AddIncomeSheet.amountInputKey),
          '320000',
        );
        await tester.pump();
        await tester.ensureVisible(find.byKey(V3AddIncomeSheet.saveButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AddIncomeSheet.saveButtonKey));
        await tester.pumpAndSettle();

        // Income done: it stays as a done line and the button moves on.
        expect(find.byKey(V3HomeDayOneBody.stepIncomeKey), findsOneWidget);
        expect(find.text('Done'), findsOneWidget);
        expect(find.text('STEP 2 OF 4', findRichText: true), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(V3DayOneSteps.firstButtonKey),
            matching: find.text('Set a monthly budget'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(V3HomeDayOneBody.stepInviteKey), findsOneWidget);
        expect(find.byKey(V3HomeDayOneBody.stepPlanKey), findsOneWidget);

        // Partner joins (`hasPartnerOverride: true`) -> the invite line goes.
        await _pumpTestApp(
          tester,
          now: dayOneSeed.now,
          overrides: harness.overrides(hasPartnerOverride: true),
          home: const V3Home(),
        );
        expect(find.text('Three steps, in any order.'), findsOneWidget);
        expect(find.byKey(V3HomeDayOneBody.stepIncomeKey), findsOneWidget);
        expect(find.byKey(V3HomeDayOneBody.stepInviteKey), findsNothing);
        expect(find.byKey(V3HomeDayOneBody.stepPlanKey), findsOneWidget);

        // Step 3 complete: Insert first plan (`LocalCalendarEvent`) -> all 3 cards done -> Home switches to normal grid!
        await tester.runAsync(() async {
          await harness.db.into(harness.db.localCalendarEvents).insert(
                LocalCalendarEventsCompanion.insert(
                  id: 'ev_first_plan',
                  homeId: dayOneSeed.home.id,
                  title: 'Dinner together',
                  startTime: DateTime(2026, 6, 1, 20, 0),
                  endTime: DateTime(2026, 6, 1, 21, 30),
                  isAllDay: const Value<bool>(false),
                  createdAt: dayOneSeed.now,
                  createdBy: dayOneSeed.authUser.id,
                ),
              );
        });
        await tester.pumpAndSettle();

        expect(find.byKey(V3HomeDayOneBody.bodyKey), findsNothing);
        expect(find.byKey(V3SpentWidget.cardKey), findsOneWidget);
        expect(find.byKey(V3Home.editHomePillKey), findsOneWidget);

        await harness.dispose(tester);
      },
    );
  });

  // ===========================================================================
  // PART 3 & PART 4: "FROM YOUR PAY", PIPELINE COLOR & V2 FLAG-OFF
  // ===========================================================================
  group('Part 3 & 4 — From your pay on Budget setup, pipeline non-red scheduling & v2 flag-off', () {
    testWidgets(
      'V3BudgetSetupSheet renders FROM YOUR PAY when regular pay exists and updates monthly input on tap, and hides it when regular pay is absent',
      (tester) async {
        // 1. With regular pay (`today` + ₹19K savings -> exact 486:14304: ₹2,05,783 left, ₹50,000 / ₹75,000 / ₹1,00,000).
        final today = V3MoneyFixtures.today();
        await _pumpTestApp(
          tester,
          now: today.now,
          overrides: today.providerOverrides(
            savingsSource: const _FixedSavingsSource(
              MoneySavingsSnapshot(
                savedThisMonth: 19000,
                savedSoFar: 648500,
                hasData: true,
              ),
            ),
          ),
          home: const Align(
            alignment: Alignment.bottomCenter,
            child: V3BudgetSetupSheet(),
          ),
          size: const Size(393, 1200),
        );

        expect(
          find.byKey(V3BudgetSetupSheet.fromYourPaySectionKey),
          findsOneWidget,
        );
        expect(find.text('FROM YOUR PAY'), findsOneWidget);
        expect(
          find.text(
            '₹2,05,783 is left after bills, loans and savings. Pick a budget. Save the rest.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(
          find.text('₹1,55,783 a month left to save', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('10% of pay', findRichText: true), findsOneWidget);
        expect(find.text('15% of pay', findRichText: true), findsOneWidget);
        expect(find.text('20% of pay', findRichText: true), findsOneWidget);

        // Tap ₹75,000 (15% of pay) -> updates monthly input field to 75,000!
        await tester.tap(find.byKey(V3BudgetSetupSheet.fromYourPayOptionKey(75000)));
        await tester.pumpAndSettle();
        final textField = tester.widget<TextField>(
          find.byKey(V3BudgetSetupSheet.monthlyInputKey),
        );
        expect(textField.controller?.text, '75,000');

        // 2. Without regular pay (`oneTimeIncomeOnly` and `noIncomeAtAll`) -> FROM YOUR PAY hidden!
        for (final noReg in <V3MoneyFixture>[
          V3MoneyFixtures.noIncomeAtAll(),
          V3MoneyFixtures.oneTimeIncomeOnly(),
        ]) {
          await _pumpTestApp(
            tester,
            now: noReg.now,
            overrides: noReg.providerOverrides(),
            home: const Align(
              alignment: Alignment.bottomCenter,
              child: V3BudgetSetupSheet(),
            ),
          );
          expect(
            find.byKey(V3BudgetSetupSheet.fromYourPaySectionKey),
            findsNothing,
          );
          expect(find.text('FROM YOUR PAY'), findsNothing);
        }
      },
    );

    test(
      'NotificationService schedules 1st-of-month & goal-gated payday reminders through NotificationPipeline with calm non-red accentFill',
      () async {
        final sink = _RecordingNotificationSink();
        final service = NotificationService(
          notificationSink: sink,
          getCurrencySymbol: () => '₹',
        );
        addTearDown(service.dispose);

        final nov1Morning = DateTime(2026, 11, 1, 9, 0);

        // 1. Month report notification schedules cleanly with CoveTokens.light.accentFill.
        final repRes = await service.scheduleMonthReportReadyNotification(
          monthKey: '2026-10',
          monthName: 'October',
          scheduledAt: nov1Morning,
          homeName: 'Home',
          homeId: 'h1',
        );
        expect(repRes, isNotNull);
        expect(sink.scheduled, hasLength(1));
        expect(
          sink.scheduled.single.notification.body,
          "October's report is ready. Ten minutes, both of you.",
        );
        expect(
          sink.scheduled.single.notification.color,
          CoveTokens.light.accentFill,
        );

        // 2. Payday notification suppressed when hasGoals == false.
        final gatedOff = await service.schedulePaydayGiveItAJobNotification(
          monthKey: '2026-11',
          unplannedAmount: 155783,
          hasGoals: false,
          scheduledAt: nov1Morning,
          homeName: 'Home',
          homeId: 'h1',
        );
        expect(gatedOff, isNull);
        expect(sink.scheduled, hasLength(1));

        // 3. Payday notification schedules when hasGoals == true && unplannedAmount > 0.
        final gatedOn = await service.schedulePaydayGiveItAJobNotification(
          monthKey: '2026-11',
          unplannedAmount: 155783,
          hasGoals: true,
          scheduledAt: nov1Morning,
          homeName: 'Home',
          homeId: 'h1',
        );
        expect(gatedOn, isNotNull);
        expect(sink.scheduled, hasLength(2));
        expect(
          sink.scheduled.last.notification.body,
          'Payday! Give ₹1.56L a job.',
        );
        expect(
          sink.scheduled.last.notification.color,
          CoveTokens.light.accentFill,
        );
      },
    );

    testWidgets('v2 surfaces continue to render with v3Shell flag off', (tester) async {
      final today = V3MoneyFixtures.today();
      await _pumpTestApp(
        tester,
        now: today.now,
        overrides: _fullHomeFixtureOverrides(
          today,
          v3ShellEnabled: false,
        ),
        home: const TodayScreen(),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(TodayScreen), findsOneWidget);

      await _pumpTestApp(
        tester,
        now: today.now,
        overrides: _fullHomeFixtureOverrides(
          today,
          v3ShellEnabled: false,
        ),
        home: const ExpensesScreen(),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(ExpensesScreen), findsOneWidget);
    });
  });
}
