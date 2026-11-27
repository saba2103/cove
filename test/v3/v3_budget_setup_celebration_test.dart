import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/routines/routine_controller.dart';
import 'package:cove/features/routines/routine_models.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/charts/v3_arc_gauge.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/v3_home_headline.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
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

class _FixedV3ShellFlag extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

class _FixedActiveHomeId extends ActiveHomeNotifier {
  final String id;
  _FixedActiveHomeId(this.id);

  @override
  String? build() => id;
}

class _FixedHasPartner extends ActiveHomePartnerNotifier {
  final bool value;
  _FixedHasPartner(this.value);

  @override
  bool build() => value;
}

class _FixedAuthNotifier extends AuthNotifier {
  final CoveUser user;
  _FixedAuthNotifier(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
}

class _FixedUserProfileNotifier extends UserProfileNotifier {
  final UserProfileState initial;
  _FixedUserProfileNotifier(this.initial);

  @override
  UserProfileState build() => initial;
}

class _FixedPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _FixedPartnerProfileNotifier(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _MutableMonthlyBudgetNotifier extends MonthlyBudgetNotifier {
  final double? initial;
  _MutableMonthlyBudgetNotifier(this.initial);

  @override
  double? build() => initial;

  @override
  Future<void> setBudget(double? amount) async {
    state = amount;
  }
}

class _FixedCustomCategoriesNotifier extends CustomCategoriesNotifier {
  final List<String> initial;
  _FixedCustomCategoriesNotifier(this.initial);

  @override
  List<String> build() => List<String>.unmodifiable(initial);
}

class _FakeReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _StubHomeDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}

class _NoopSubscriptionController extends Fake
    implements SubscriptionController {}

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

/// Real SQLite Drift harness for testing `V3BudgetSetupSheet` save, Undo,
/// zero budget, and month history end-to-end through `V3.2a` (`BudgetMonthsController`
/// + `LocalStateStoreImpl` + `LocalBudgetMonths`).
class _LiveBudgetHarness {
  final AppDatabase db;
  final LocalStateStoreImpl stateStore;
  final _InMemoryHomeKeyStore keyStore;
  final SodiumCryptoService crypto;
  final V3SpendFixture seed;
  final List<({String eventType, Map<String, dynamic> payload})> emittedEvents =
      <({String eventType, Map<String, dynamic> payload})>[];

  _LiveBudgetHarness._({
    required this.db,
    required this.stateStore,
    required this.keyStore,
    required this.crypto,
    required this.seed,
  });

  static Future<_LiveBudgetHarness> create(V3SpendFixture seed) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    MonthlyBudgetNotifier.storage = const FlutterSecureStorage();
    final db = AppDatabase(NativeDatabase.memory());
    final crypto = SodiumCryptoService();
    final keyStore = _InMemoryHomeKeyStore();
    await keyStore.saveKey(seed.home.id, crypto.generateHomeKey());
    final stateStore = LocalStateStoreImpl(db);

    await db.into(db.localHomes).insert(seed.home);
    for (final row in seed.budgetRows) {
      await db.into(db.localBudgetMonths).insert(row);
    }
    for (final exp in seed.expenses) {
      await db.into(db.localExpenses).insert(exp);
    }
    for (final sub in seed.subscriptions) {
      await db.into(db.localSubscriptions).insert(sub);
    }

    return _LiveBudgetHarness._(
      db: db,
      stateStore: stateStore,
      keyStore: keyStore,
      crypto: crypto,
      seed: seed,
    );
  }

  Future<void> dispose() async {
    await db.close();
  }

  List<Override> overrides({
    List<String> customCategories = const <String>[],
  }) {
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
          emittedEvents.add((eventType: eventType, payload: payload));
          await stateStore.applyEvent(
            homeId: targetHomeId ?? seed.home.id,
            eventType: eventType,
            payload: payload,
            timestamp: clock.now().toUtc(),
            authorId: seed.authUser.id,
          );
        },
      ),
      homeClockNowProvider.overrideWithValue(seed.now),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      v3ShellProvider.overrideWith(_FixedV3ShellFlag.new),
      activeHomeIdProvider.overrideWith(() => _FixedActiveHomeId(seed.home.id)),
      activeHomeHasPartnerProvider.overrideWith(
        () => _FixedHasPartner(seed.hasPartner),
      ),
      authProvider.overrideWith(() => _FixedAuthNotifier(seed.authUser)),
      userProfileProvider.overrideWith(
        () => _FixedUserProfileNotifier(seed.viewerProfile),
      ),
      partnerProfileProvider.overrideWith(
        () => _FixedPartnerProfileNotifier(seed.partnerProfile),
      ),
      monthlyBudgetProvider.overrideWith(
        () => _MutableMonthlyBudgetNotifier(seed.home.monthlyBudget),
      ),
      customCategoriesProvider.overrideWith(
        () => _FixedCustomCategoriesNotifier(customCategories),
      ),
      pendingDeleteIdsProvider(PendingDeleteKind.expense)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.commitment)
          .overrideWithValue(const <String>{}),
    ];
  }
}

/// Complete Home + Spends override bundle built from a single [V3SpendFixture]
/// so the exact same fixture can be pumped into both `V3Home` and `V3SpendsPage`.
List<Override> _sharedHomeAndSpendsOverrides(V3SpendFixture fixture) {
  return <Override>[
    ...fixture.providerOverrides(),
    appDatabaseProvider.overrideWithValue(_StubHomeDatabase()),
    checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
    for (final screen in CoveScreen.values)
      firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
    activeHomeHabitsProvider.overrideWith(
      (_) => Stream<List<LocalHabit>>.value(const <LocalHabit>[]),
    ),
    activeHomeAllHabitCheckinsProvider.overrideWith(
      (_) => Stream<List<LocalHabitCheckin>>.value(const <LocalHabitCheckin>[]),
    ),
    activeHomeCalendarEventsProvider.overrideWith(
      (_) => Stream<List<LocalCalendarEvent>>.value(
        const <LocalCalendarEvent>[],
      ),
    ),
    activeHomeRoutinesProvider.overrideWith(
      (_) => Stream<List<Routine>>.value(const <Routine>[]),
    ),
    activeHomeAllRoutineEventsProvider.overrideWith(
      (_) => Stream<List<RoutineEvent>>.value(const <RoutineEvent>[]),
    ),
    activeHomeListsProvider.overrideWith(
      (_) => Stream<List<LocalList>>.value(const <LocalList>[]),
    ),
    activeHomeListItemsProvider.overrideWith(
      (_, _) => Stream<List<LocalListItem>>.value(const <LocalListItem>[]),
    ),
    activeHomeAllListItemsProvider.overrideWith(
      (_) => Stream<List<LocalListItem>>.value(const <LocalListItem>[]),
    ),
    activeHomeOutboxProvider.overrideWith(
      (_) => Stream<List<LocalOutboxEvent>>.value(const <LocalOutboxEvent>[]),
    ),
    subscriptionControllerProvider
        .overrideWithValue(_NoopSubscriptionController()),
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(_NoopListController()),
  ];
}

/// Builds a fixture on `Thu 1 Oct 2026` (`09:00`), immediately after September
/// (`2026-09`) finished within budget (`₹46,180` of `₹50,000`, `₹3,820` left).
V3SpendFixture buildBudgetHeldMonthEndFixture({
  bool hasPartner = true,
  DateTime? nowOverride,
}) {
  final base = V3SpendFixtures.today();
  final septExpenses = base.expenses
      .where((e) => e.expenseDate.year == 2026 && e.expenseDate.month == 9)
      .toList(growable: false);
  final septBudgetRows = base.budgetRows
      .where((r) => r.month == '2026-09')
      .toList(growable: false);
  return V3SpendFixture(
    scenario: V3SpendScenario.monthEnd,
    now: nowOverride ?? DateTime(2026, 10, 1, 9, 0),
    activeMonth: '2026-10',
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: hasPartner ? base.partnerAvatar : null,
    budgetRows: septBudgetRows,
    expenses: septExpenses,
    subscriptions: base.subscriptions,
  );
}

Future<void> _pumpV3App(
  WidgetTester tester, {
  required DateTime now,
  required List<Override> overrides,
  required Widget home,
  Size size = const Size(393, 852),
  double textScale = 1.0,
  bool boldText = false,
  bool disableAnimations = true,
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
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(textScale),
                boldText: boldText,
                disableAnimations: disableAnimations,
              ),
              child: child!,
            );
          },
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Future<void> _cleanupLiveHarness(
  WidgetTester tester,
  _LiveBudgetHarness harness,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 5));
  await tester.runAsync(harness.dispose);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetWarnAtPercentNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
  });

  group('V3.2k — Pure Budget Setup & Celebration Maths', () {
    test(
        'computeBudgetSetupSummary computes daily allowance, category sum, free gap, and over-allocation',
        () {
      // Exact Figma 486:14304 numbers: October ₹50,000, categories ₹30,000.
      final oct = computeBudgetSetupSummary(
        month: '2026-10',
        draftTotal: 50000,
        draftCategories: V3SpendFixtures.defaultOctoberCategoryBudgets,
      );
      expect(oct.dailyAllowance, equals(1613));
      expect(oct.categorySum, equals(30000));
      expect(oct.unallocatedAmount, equals(20000));
      expect(oct.isOverAllocated, isFalse);
      expect(
        oct.fullCaption,
        equals('A day in October. ₹20,000 is free for anything else.'),
      );

      // Over-allocated categories (> monthly total) flip to burnt warning.
      final over = computeBudgetSetupSummary(
        month: '2026-10',
        draftTotal: 25000,
        draftCategories: V3SpendFixtures.defaultOctoberCategoryBudgets,
      );
      expect(over.isOverAllocated, isTrue);
      expect(over.overAllocatedAmount, equals(5000));
      expect(over.fullCaption, equals('A day in October. ₹5,000 over budget.'));

      // Zero or null monthly total -> no budget.
      final zero = computeBudgetSetupSummary(
        month: '2026-10',
        draftTotal: 0,
        draftCategories: const <String, double>{},
      );
      expect(zero.hasTotal, isFalse);
      expect(zero.dailyAllowance, equals(0));
      expect(zero.fullCaption, equals('A day in October.'));
    });

    test(
        'buildV3BudgetSetupCategoryOptions lists the 8 v3 categories in 486:14304 order then unmapped by spend count',
        () {
      final base = V3SpendFixtures.today();
      final extra = <LocalExpense>[
        ...base.expenses,
        for (var i = 0; i < 3; i++)
          LocalExpense(
            id: 'extra_books_$i',
            homeId: V3SpendFixture.homeId,
            title: 'Bookshop $i',
            amount: 450,
            currency: 'INR',
            paidBy: V3SpendFixture.viewerUserId,
            splitRatio: 0.5,
            expenseDate: DateTime(2026, 10, 5 + i, 12, 0),
            category: 'Books',
            isTransfer: false,
            createdAt: DateTime(2026, 10, 5 + i, 12, 0),
          ),
        LocalExpense(
          id: 'extra_hobby_1',
          homeId: V3SpendFixture.homeId,
          title: 'Watercolours',
          amount: 900,
          currency: 'INR',
          paidBy: V3SpendFixture.viewerUserId,
          splitRatio: 0.5,
          expenseDate: DateTime(2026, 10, 9, 12, 0),
          category: 'Hobbies',
          isTransfer: false,
          createdAt: DateTime(2026, 10, 9, 12, 0),
        ),
      ];

      final options = buildV3BudgetSetupCategoryOptions(
        expenses: extra,
        customCategories: const <String>['Gardening'],
      );

      expect(
        options.map((o) => o.label).toList(),
        equals(<String>[
          'Groceries',
          'Eating out',
          'Home',
          'Fuel',
          'Pets',
          'Travel',
          'Health',
          'Gifts',
          'Books',
          'Hobbies',
          'Gardening',
        ]),
      );
    });

    test(
        'resolveAddSpendHint stays completely quiet when monthly budget is zero/empty even if stale category map exists',
        () {
      final fixture = V3SpendFixtures.today();
      final octSpends = fixture.expenses
          .where((e) => e.expenseDate.month == 10)
          .toList(growable: false);
      final clearedMonthBudget = MonthBudget(
        month: '2026-10',
        source: BudgetMonthSource.exactMonth,
        sourceMonth: '2026-10',
        total: null,
        categories: const <String, double>{'Eating out': 4000},
      );

      expect(
        resolveAddSpendHint(
          amount: 15000,
          monthSpends: octSpends,
          monthBudget: clearedMonthBudget,
          month: '2026-10',
          selectedCategory: 'Eating out',
        ),
        isNull,
      );
    });
  });

  group(
      'V3.2k — Budget Setup Sheet: Save, Undo, History, Zero Budget & Discard',
      () {
    testWidgets(
        '1. Setup sheet matches 486:14304, omits "From your pay", saves to current month with 3.2s Undo toast, and leaves last month history untouched',
        (tester) async {
      final seed = V3SpendFixtures.today();
      final harness = (await tester.runAsync(
        () => _LiveBudgetHarness.create(seed),
      ))!;

      await _pumpV3App(
        tester,
        now: seed.now,
        overrides: harness.overrides(
          customCategories: const <String>['Books'],
        ),
        home: V3Shell(
          selected: V3NavPlace.money,
          onSelect: (_) {},
          onAdd: () {},
        ),
      );

      // Open Budget setup from "Edit budget" on V3SpendsBudgetCard.
      await tester.tap(find.byKey(V3SpendsPage.editBudgetButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(V3BudgetSetupSheet.sheetKey), findsOneWidget);
      expect(find.text('October budget'), findsOneWidget);
      expect(
        find.text('Set it once. Cove warns you before it runs out.'),
        findsOneWidget,
      );
      expect(find.text('MONTHLY BUDGET'), findsOneWidget);
      expect(find.text('Repeats'), findsOneWidget);
      expect(find.text('Every month'), findsOneWidget);
      expect(
        find.text('Starts on the 1st. Leftover doesn’t carry over.'),
        findsOneWidget,
      );
      expect(find.text('Warn me at'), findsOneWidget);
      expect(find.text('80% spent'), findsOneWidget);
      expect(find.text('TO STAY ON BUDGET'), findsOneWidget);
      expect(find.text('BY CATEGORY'), findsOneWidget);
      expect(find.text('₹1,613', findRichText: true), findsOneWidget);
      expect(find.text('₹30,000', findRichText: true), findsOneWidget);
      expect(
        find.text(
          'A day in October. ₹20,000 is free for anything else.',
          findRichText: true,
        ),
        findsOneWidget,
      );

      // Phase 2 Decision #2: "From your pay" section must NOT render.
      expect(find.textContaining('FROM YOUR PAY'), findsNothing);
      expect(find.textContaining('From your pay'), findsNothing);
      expect(find.textContaining('left after fixed costs'), findsNothing);

      // Edit monthly total to ₹60,000 and add ₹8,000 for Travel.
      await tester.enterText(
        find.byKey(V3BudgetSetupSheet.monthlyInputKey),
        '60000',
      );
      await tester.pump();
      expect(find.text('₹1,935', findRichText: true), findsOneWidget);
      expect(
        find.text(
          'A day in October. ₹30,000 is free for anything else.',
          findRichText: true,
        ),
        findsOneWidget,
      );

      final sheetScrollable = find.descendant(
        of: find.byKey(V3BudgetSetupSheet.sheetKey),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(V3BudgetSetupSheet.categoryRowKey('Books')),
        120,
        scrollable: sheetScrollable.first,
      );
      // Unmapped custom category "Books" renders after the eight v3 categories.
      expect(
        find.byKey(V3BudgetSetupSheet.categoryRowKey('Books')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(V3BudgetSetupSheet.categoryRowKey('Travel')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(V3BudgetSetupSheet.categoryInputKey('Travel')),
        '8000',
      );
      await tester.pump();
      expect(find.text('₹38,000', findRichText: true), findsOneWidget);
      expect(
        find.text(
          'A day in October. ₹22,000 is free for anything else.',
          findRichText: true,
        ),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.byKey(V3BudgetSetupSheet.saveButtonKey),
        140,
        scrollable: sheetScrollable.first,
      );
      await withClock(Clock.fixed(seed.now), () async {
        await tester.tap(find.byKey(V3BudgetSetupSheet.saveButtonKey));
        await tester.pumpAndSettle();
      });

      // Sheet closed, Spends card updated to /₹60,000, toast with Undo shown.
      expect(find.byKey(V3BudgetSetupSheet.sheetKey), findsNothing);
      expect(find.text('/₹60,000'), findsOneWidget);
      expect(find.text('Budget set: ₹60,000 a month'), findsOneWidget);
      expect(find.byKey(const ValueKey('v3_toast_undo')), findsOneWidget);

      // History check: 2026-10 updated to 60,000 + Travel 8,000, while 2026-09
      // (last month) stays untouched at 50,000 without Travel!
      final octRow = await tester.runAsync(
        () => harness.db.getBudgetMonth(seed.home.id, '2026-10'),
      );
      final sepRow = await tester.runAsync(
        () => harness.db.getBudgetMonth(seed.home.id, '2026-09'),
      );
      expect(octRow!.total, equals(60000));
      expect(
        decodeBudgetCategoryMap(octRow.categoryJson)['Travel'],
        equals(8000),
      );
      expect(sepRow!.total, equals(50000));
      expect(
        decodeBudgetCategoryMap(sepRow.categoryJson).containsKey('Travel'),
        isFalse,
      );

      // Month picker also confirms September is still "₹3,820 under budget" (vs ₹50,000).
      await tester.tap(find.byKey(V3SpendsPage.monthPillKey));
      await tester.pumpAndSettle();
      expect(find.text('₹3,820 under budget'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
      await tester.pumpAndSettle();

      // Tap Undo on the toast -> restores October to ₹50,000 and clears Travel.
      await withClock(
        Clock.fixed(seed.now.add(const Duration(seconds: 2))),
        () async {
          await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
          await tester.pumpAndSettle();
        },
      );

      expect(find.text('/₹50,000'), findsOneWidget);
      final restoredOct = await tester.runAsync(
        () => harness.db.getBudgetMonth(seed.home.id, '2026-10'),
      );
      expect(restoredOct!.total, equals(50000));
      expect(
        decodeBudgetCategoryMap(restoredOct.categoryJson).containsKey('Travel'),
        isFalse,
      );

      await _cleanupLiveHarness(tester, harness);
    });

    testWidgets(
        '2. Zero or empty budget means "no budget": card shows spent only and Add live notes stay quiet',
        (tester) async {
      final seed = V3SpendFixtures.today();
      final harness = (await tester.runAsync(
        () => _LiveBudgetHarness.create(seed),
      ))!;

      await _pumpV3App(
        tester,
        now: seed.now,
        overrides: harness.overrides(),
        home: V3Shell(
          selected: V3NavPlace.money,
          onSelect: (_) {},
          onAdd: () {},
          onAddWithContext: (innerCtx) => V3AddFlow.show(
            innerCtx,
            initialType: V3AddType.spend,
            anchor: seed.now,
          ),
        ),
      );

      // Open Budget setup and set monthly budget to 0.
      await tester.tap(find.byKey(V3SpendsPage.editBudgetButtonKey));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(V3BudgetSetupSheet.monthlyInputKey),
        '0',
      );
      await tester.pump();

      final sheetScrollable = find.descendant(
        of: find.byKey(V3BudgetSetupSheet.sheetKey),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(V3BudgetSetupSheet.saveButtonKey),
        160,
        scrollable: sheetScrollable.first,
      );
      await withClock(Clock.fixed(seed.now), () async {
        await tester.tap(find.byKey(V3BudgetSetupSheet.saveButtonKey));
        await tester.pumpAndSettle();
      });

      expect(find.text('Budget cleared'), findsOneWidget);
      expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
      expect(find.text('₹38,420', findRichText: true), findsOneWidget);
      expect(find.textContaining('/₹'), findsNothing);
      expect(find.byType(V3ArcGauge), findsNothing);
      expect(find.text('Left'), findsNothing);
      expect(find.text('Keep to'), findsNothing);

      // Open Add a spend Step 1 and type ₹25,000 -> live notes stay completely quiet!
      await tester.tap(find.byKey(V3Nav.addKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AddSpendStep1Sheet), findsOneWidget);

      for (final d in <int>[2, 5, 0, 0, 0]) {
        await tester.tap(find.byKey(V3Keypad.digitKey(d)));
        await tester.pump();
      }
      expect(find.byKey(V3AddSpendStep1Sheet.liveNoteKey), findsNothing);

      await _cleanupLiveHarness(tester, harness);
    });

    testWidgets(
        '3. First-time setup from Day one suggests no numbers, supports Undo back to Day one, and offers "Last month’s budget" shortcut only when one exists',
        (tester) async {
      // Part A: Pure Day one (no prior budget) -> zero invented numbers, no shortcut.
      final dayOne = V3SpendFixtures.dayOne();
      final harness = (await tester.runAsync(
        () => _LiveBudgetHarness.create(dayOne),
      ))!;

      await _pumpV3App(
        tester,
        now: dayOne.now,
        overrides: harness.overrides(),
        home: V3Shell(
          selected: V3NavPlace.money,
          onSelect: (_) {},
          onAdd: () {},
        ),
      );

      await tester.tap(find.byKey(V3SpendsPage.dayOneStepKey(2)));
      await tester.pumpAndSettle();

      expect(find.byKey(V3BudgetSetupSheet.sheetKey), findsOneWidget);
      expect(find.text('June budget'), findsOneWidget);
      final monthlyField = tester.widget<TextField>(
        find.byKey(V3BudgetSetupSheet.monthlyInputKey),
      );
      expect(monthlyField.controller!.text, isEmpty);
      expect(find.text('50,000'), findsNothing);
      expect(
        find.byKey(V3BudgetSetupSheet.lastMonthShortcutKey),
        findsNothing,
      );

      // Enter ₹45,000 on Day one and save -> exits Day one, Undo returns to Day one.
      await tester.enterText(
        find.byKey(V3BudgetSetupSheet.monthlyInputKey),
        '45000',
      );
      await tester.pump();
      final sheetScrollable = find.descendant(
        of: find.byKey(V3BudgetSetupSheet.sheetKey),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(V3BudgetSetupSheet.saveButtonKey),
        160,
        scrollable: sheetScrollable.first,
      );
      await withClock(Clock.fixed(dayOne.now), () async {
        await tester.tap(find.byKey(V3BudgetSetupSheet.saveButtonKey));
        await tester.pumpAndSettle();
      });

      expect(find.text('SPENT IN JUNE'), findsOneWidget);
      expect(find.text('/₹45,000'), findsOneWidget);
      expect(find.text('Budget set: ₹45,000 a month'), findsOneWidget);

      await withClock(
        Clock.fixed(dayOne.now.add(const Duration(seconds: 2))),
        () async {
          await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
          await tester.pumpAndSettle();
        },
      );
      expect(find.text('START HERE'), findsOneWidget);
      await _cleanupLiveHarness(tester, harness);

      // Part B: When last month had a ₹50,000 budget and current month is empty,
      // "Last month’s budget · ₹50,000" shortcut is offered and populates the draft.
      final today = V3SpendFixtures.today();
      final clearedCurrentRows = <LocalBudgetMonth>[
        today.budgetRows.firstWhere((r) => r.month == '2026-09'),
        LocalBudgetMonth(
          homeId: today.home.id,
          month: '2026-10',
          total: null,
          categoryJson: '{}',
          updatedAt: DateTime.utc(2026, 10, 1, 9, 0),
          updatedBy: V3SpendFixture.viewerUserId,
        ),
      ];
      final clearedFixture = V3SpendFixture(
        scenario: V3SpendScenario.today,
        now: today.now,
        activeMonth: today.activeMonth,
        home: LocalHome(
          id: today.home.id,
          name: today.home.name,
          createdAt: today.home.createdAt,
          createdBy: today.home.createdBy,
          currency: today.home.currency,
          monthlyBudget: null,
        ),
        authUser: today.authUser,
        viewerProfile: today.viewerProfile,
        partnerProfile: today.partnerProfile,
        hasPartner: today.hasPartner,
        viewerAvatar: today.viewerAvatar,
        partnerAvatar: today.partnerAvatar,
        budgetRows: clearedCurrentRows,
        expenses: today.expenses,
        subscriptions: today.subscriptions,
      );

      await _pumpV3App(
        tester,
        now: clearedFixture.now,
        overrides: clearedFixture.providerOverrides(),
        home: const V3SpendsPage(),
      );

      await tester.tap(find.byKey(V3SpendsPage.editBudgetButtonKey));
      await tester.pumpAndSettle();

      expect(
        find.byKey(V3BudgetSetupSheet.lastMonthShortcutKey),
        findsOneWidget,
      );
      expect(find.text('Last month’s budget · ₹50,000'), findsOneWidget);

      await tester.tap(find.byKey(V3BudgetSetupSheet.lastMonthShortcutKey));
      await tester.pump();
      expect(find.text('₹1,613', findRichText: true), findsOneWidget);
      expect(find.text('₹30,000', findRichText: true), findsOneWidget);
    });

    testWidgets(
        '4. Closing Budget setup with unsaved changes prompts "Discard this?"',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await _pumpV3App(
        tester,
        now: fixture.now,
        overrides: fixture.providerOverrides(),
        home: const V3SpendsPage(),
      );

      await tester.tap(find.byKey(V3SpendsPage.editBudgetButtonKey));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(V3BudgetSetupSheet.monthlyInputKey),
        '55000',
      );
      await tester.pump();

      // Tap grabber -> prompts "Discard this?".
      await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')).first);
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardConfirmSheet.sheetKey), findsOneWidget);
      expect(find.text('Discard this?'), findsOneWidget);

      // Tap "Keep it" -> stays on sheet with 55,000 intact.
      await tester.tap(find.byKey(V3DiscardConfirmSheet.keepButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BudgetSetupSheet.sheetKey), findsOneWidget);
      expect(find.text('55,000'), findsOneWidget);

      // Tap grabber again -> "Discard" closes without saving.
      await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DiscardConfirmSheet.discardButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(V3BudgetSetupSheet.sheetKey), findsNothing);
      expect(find.text('/₹50,000'), findsOneWidget);
    });
  });

  group('V3.2k — Over Budget (486:14549) & Home + Spends Agreement', () {
    testWidgets(
        '5. Feeds one shared fixture to both V3Home and V3SpendsPage and verifies visible numbers, Rule 3 minus sign, burnt restraint, and headline agree',
        (tester) async {
      final baseOver = V3SpendFixtures.overBudget();
      // Include a legacy v2 commitment-mirror expense to prove neither Home nor
      // Spends counts bill/EMI mirrors into day-to-day spends.
      final mirrorBill = LocalExpense(
        id: 'legacy_emi_mirror',
        homeId: baseOver.home.id,
        title: 'Wedding loan',
        amount: 25201,
        currency: 'INR',
        paidBy: V3SpendFixture.viewerUserId,
        splitRatio: 0.5,
        expenseDate: DateTime(2026, 10, 25, 10, 0),
        category: 'EMI • EMI payment via Auto',
        isTransfer: false,
        createdAt: DateTime(2026, 10, 25, 10, 0),
      );
      final sharedOverFixture = V3SpendFixture(
        scenario: baseOver.scenario,
        now: baseOver.now,
        activeMonth: baseOver.activeMonth,
        home: baseOver.home,
        authUser: baseOver.authUser,
        viewerProfile: baseOver.viewerProfile,
        partnerProfile: baseOver.partnerProfile,
        hasPartner: baseOver.hasPartner,
        viewerAvatar: baseOver.viewerAvatar,
        partnerAvatar: baseOver.partnerAvatar,
        budgetRows: baseOver.budgetRows,
        expenses: <LocalExpense>[...baseOver.expenses, mirrorBill],
        subscriptions: baseOver.subscriptions,
      );

      // Rule 3 minus sign check on underlying totals: negative `left` formats
      // with true minus U+2212 (`−2.3K`), while "over" phrases keep plain numbers.
      final overSnap = sharedOverFixture.snapshotForMonth('2026-10');
      expect(overSnap.totals.left, equals(-2340.0));
      expect(
        formatCoveAmount(overSnap.totals.left!, compact: true),
        equals('${kCoveTrueMinus}2.3K'),
      );
      expect(overSnap.totals.overBy, equals(2340.0));

      // 1) Pump V3Home with the shared fixture.
      await _pumpV3App(
        tester,
        now: sharedOverFixture.now,
        overrides: _sharedHomeAndSpendsOverrides(sharedOverFixture),
        home: const V3Home(),
      );

      final homeContainer = ProviderScope.containerOf(
        tester.element(find.byType(V3Home)),
        listen: false,
      );
      final homeSpentData = homeContainer.read(v3SpentWidgetDataProvider);
      final homeSignals = homeContainer.read(homeSignalsProvider);

      expect(find.byType(V3HomeHeadline), findsOneWidget);
      expect(find.text('October ran over budget.'), findsOneWidget);
      expect(find.text('Go slow till payday.'), findsOneWidget);
      expect(find.byKey(V3SpentWidget.cardKey), findsOneWidget);
      expect(find.text('of ₹50K', findRichText: true), findsOneWidget);
      expect(find.text('₹52.3K', findRichText: true), findsOneWidget);

      final homeAmountWidget = tester.widget<CoveAmount>(
        find.byKey(V3SpentWidget.amountKey),
      );
      expect(homeAmountWidget.color, equals(V3Colors.burnt));

      // 2) Pump V3SpendsPage with the EXACT same shared fixture.
      await _pumpV3App(
        tester,
        now: sharedOverFixture.now,
        overrides: _sharedHomeAndSpendsOverrides(sharedOverFixture),
        home: const V3SpendsPage(),
      );

      final spendsContainer = ProviderScope.containerOf(
        tester.element(find.byType(V3SpendsPage)),
        listen: false,
      );
      final spendsTotals =
          spendsContainer.read(v3ActiveMonthSpendTotalsProvider);

      // Exact numeric agreement between Home and Spends:
      expect(homeSpentData.spent, equals(spendsTotals.spent));
      expect(homeSignals.monthlySpent, equals(spendsTotals.spent));
      expect(homeSpentData.budget, equals(spendsTotals.budget));
      expect(homeSignals.monthlyBudget, equals(spendsTotals.budget));
      expect(homeSpentData.isOverBudget, equals(spendsTotals.isOverBudget));
      expect(
        formatCoveAmount(homeSpentData.spent, compact: true),
        equals(formatCoveAmount(spendsTotals.spent, compact: true)),
      );

      // Visible Spends Over-budget numbers & burnt restraint (486:14549):
      expect(find.text('₹52,340', findRichText: true), findsOneWidget);
      expect(find.text('/₹50,000'), findsOneWidget);
      expect(find.text('Over by'), findsOneWidget);
      expect(find.text('₹2.3K', findRichText: true), findsOneWidget);
      expect(find.text('Your pace'), findsOneWidget);
      expect(find.text('₹1.7K', findRichText: true), findsOneWidget);
      expect(find.text('Till 1 Nov', findRichText: true), findsOneWidget);
      expect(find.text('Hold big spends'), findsOneWidget);

      // Hero spent figure (₹52,340) is ink, NOT burnt; Over by (₹2.3K) IS burnt.
      final heroSpent = tester
          .widgetList<CoveAmount>(find.byType(CoveAmount))
          .firstWhere((w) => w.amount == 52340);
      final overByStat = tester
          .widgetList<CoveAmount>(find.byType(CoveAmount))
          .firstWhere((w) => w.amount == 2340);
      expect(heroSpent.color, equals(V3Colors.ink));
      expect(overByStat.color, equals(V3Colors.burnt));

      // Completed over-budget month in Month picker uses "₹2,340 over budget" wording.
      final monthEndItems = computeMonthPickerItems(
        expenses: sharedOverFixture.expenses,
        budgetRows: sharedOverFixture.budgetRows,
        now: DateTime(2026, 11, 1, 9, 0),
        legacyMonthlyBudget: sharedOverFixture.home.monthlyBudget,
      );
      final octItem =
          monthEndItems.firstWhere((item) => item.month == '2026-10');
      expect(octItem.statusLine, equals('₹2,340 over budget'));
      expect(octItem.statusTone, equals(MonthPickerStatusTone.burnt));
    });
  });

  group('V3.2k — "Budget held" Celebration (486:15440)', () {
    testWidgets(
        '6. Shown once at first open after a month ends within budget, omits illustration slot, marks seen on dismiss, and never shows again',
        (tester) async {
      final fixture = buildBudgetHeldMonthEndFixture();

      await _pumpV3App(
        tester,
        now: fixture.now,
        overrides: fixture.providerOverrides(),
        home: V3Shell(
          selected: V3NavPlace.money,
          onSelect: (_) {},
          onAdd: () {},
        ),
      );

      // Auto-presented once at first open on 1 Oct for September's held budget!
      expect(
        find.byKey(V3BudgetHeldCelebrationPage.pageKey),
        findsOneWidget,
      );
      expect(find.text('BUDGET HELD · SEPTEMBER'), findsOneWidget);
      expect(
        find.text('September stayed inside the budget'),
        findsOneWidget,
      );
      expect(
        find.text('₹46,180 of ₹50,000. ₹3,820 left over.'),
        findsOneWidget,
      );
      expect(find.text('Keep what’s left'), findsOneWidget);
      expect(
        find.text(
          'Put the ₹3,820 into Emergency fund before it blends into October.',
        ),
        findsOneWidget,
      );
      expect(find.text('Put it in'), findsOneWidget);
      expect(find.text('Not now'), findsOneWidget);
      expect(find.text('Read September’s report'), findsOneWidget);
      expect(find.text('Ancy sees this too.'), findsOneWidget);

      // No illustration artwork yet: slot is completely omitted.
      expect(find.byType(V3Illustration), findsNothing);
      expect(find.byType(V3IllustrationPlaceholder), findsNothing);

      // Dismiss via "Not now" -> pops back to Spends and persists device-local seen flag.
      await tester.tap(find.byKey(V3BudgetHeldCelebrationPage.notNowButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getStringList('v3_budget_held_seen_${fixture.home.id}'),
        contains('2026-09'),
      );

      // Clear in-memory cache to prove SharedPreferences persistence alone
      // suppresses re-showing on subsequent app opens.
      V3BudgetHeldSeenNotifier.resetTestState();
      await _pumpV3App(
        tester,
        now: fixture.now,
        overrides: fixture.providerOverrides(),
        home: V3Shell(
          key: UniqueKey(),
          selected: V3NavPlace.money,
          onSelect: (_) {},
          onAdd: () {},
        ),
      );

      expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsNothing);
    });

    testWidgets(
        '7. Not shown when the month went over budget, not shown mid-month, and not shown when no budget was set',
        (tester) async {
      // (a) Month went over budget (V3SpendFixtures.monthEnd on 1 Nov: Oct spent ₹52,340 > ₹50,000).
      final overMonthEnd = V3SpendFixtures.monthEnd();
      await _pumpV3App(
        tester,
        now: overMonthEnd.now,
        overrides: overMonthEnd.providerOverrides(),
        home: V3Shell(
          selected: V3NavPlace.money,
          onSelect: (_) {},
          onAdd: () {},
        ),
      );
      expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsNothing);

      // (b) Mid-month (V3SpendFixtures.today on 21 Oct, even with unseen Sept in history).
      final midMonth = V3SpendFixtures.today();
      await _pumpV3App(
        tester,
        now: midMonth.now,
        overrides: midMonth.providerOverrides(),
        home: V3Shell(
          key: UniqueKey(),
          selected: V3NavPlace.money,
          onSelect: (_) {},
          onAdd: () {},
        ),
      );
      expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsNothing);

      // (c) Late in month before month end (31 Oct under budget).
      final oct31 = buildBudgetHeldMonthEndFixture(
        nowOverride: DateTime(2026, 10, 31, 20, 0),
      );
      await _pumpV3App(
        tester,
        now: oct31.now,
        overrides: oct31.providerOverrides(),
        home: V3Shell(
          key: UniqueKey(),
          selected: V3NavPlace.money,
          onSelect: (_) {},
          onAdd: () {},
        ),
      );
      expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsNothing);

      // (d) Ended month had no budget (0 / null).
      final baseHeld = buildBudgetHeldMonthEndFixture();
      final noBudgetEnded = V3SpendFixture(
        scenario: V3SpendScenario.monthEnd,
        now: baseHeld.now,
        activeMonth: baseHeld.activeMonth,
        home: LocalHome(
          id: baseHeld.home.id,
          name: baseHeld.home.name,
          createdAt: baseHeld.home.createdAt,
          createdBy: baseHeld.home.createdBy,
          currency: baseHeld.home.currency,
          monthlyBudget: null,
        ),
        authUser: baseHeld.authUser,
        viewerProfile: baseHeld.viewerProfile,
        partnerProfile: baseHeld.partnerProfile,
        hasPartner: baseHeld.hasPartner,
        viewerAvatar: baseHeld.viewerAvatar,
        partnerAvatar: baseHeld.partnerAvatar,
        budgetRows: const <LocalBudgetMonth>[],
        expenses: baseHeld.expenses,
        subscriptions: baseHeld.subscriptions,
      );
      await _pumpV3App(
        tester,
        now: noBudgetEnded.now,
        overrides: noBudgetEnded.providerOverrides(),
        home: V3Shell(
          key: UniqueKey(),
          selected: V3NavPlace.money,
          onSelect: (_) {},
          onAdd: () {},
        ),
      );
      expect(find.byKey(V3BudgetHeldCelebrationPage.pageKey), findsNothing);
    });

    testWidgets(
        '8. Accessibility: >= 48x48dp hit targets and 320dp cover width at 200% text scale + Bold Text with zero overflow',
        (tester) async {
      final today = V3SpendFixtures.today();
      final held = buildBudgetHeldMonthEndFixture();
      final heldData = BudgetHeldCelebrationData.fromTotals(
        totals: held.snapshotForMonth('2026-09').totals,
        hasPartner: true,
        partnerLabel: 'Ancy',
      );

      // Check 48x48dp targets on V3BudgetHeldCelebrationPage at 1x.
      await _pumpV3App(
        tester,
        now: held.now,
        overrides: held.providerOverrides(),
        home: V3BudgetHeldCelebrationPage(data: heldData),
      );
      for (final key in <Key>[
        V3BudgetHeldCelebrationPage.backButtonKey,
        V3BudgetHeldCelebrationPage.putItInButtonKey,
        V3BudgetHeldCelebrationPage.notNowButtonKey,
        V3BudgetHeldCelebrationPage.readReportButtonKey,
      ]) {
        final rect = tester.getRect(find.byKey(key));
        expect(rect.width, greaterThanOrEqualTo(V3Size.minTapTarget));
        expect(rect.height, greaterThanOrEqualTo(V3Size.minTapTarget));
      }

      // 320dp cover + 200% text scale + Bold Text on Celebration page.
      await _pumpV3App(
        tester,
        now: held.now,
        overrides: held.providerOverrides(),
        size: CoveWidth.cover,
        textScale: 2.0,
        boldText: true,
        home: V3BudgetHeldCelebrationPage(data: heldData),
      );
      expect(tester.takeException(), isNull);

      // 320dp cover + 200% text scale + Bold Text on V3BudgetSetupSheet.
      await _pumpV3App(
        tester,
        now: today.now,
        overrides: today.providerOverrides(),
        size: CoveWidth.cover,
        textScale: 2.0,
        boldText: true,
        home: const Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: V3BudgetSetupSheet(),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
