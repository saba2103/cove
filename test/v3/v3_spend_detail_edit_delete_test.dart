import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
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
import 'item_sheet_harness.dart';

class _TestAuthNotifier extends AuthNotifier {
  final CoveUser? user;
  _TestAuthNotifier(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncValue<CoveUser?>.data(user);
}

class _ActiveHomeIdStub extends ActiveHomeNotifier {
  final String? initial;
  _ActiveHomeIdStub(this.initial);

  @override
  String? build() => initial;
}

class _FixedV3ShellFlag extends V3ShellFlagNotifier {
  final bool enabled;
  _FixedV3ShellFlag(this.enabled);

  @override
  bool build() => enabled;
}

class _FixedHasPartner extends ActiveHomePartnerNotifier {
  final bool value;
  _FixedHasPartner(this.value);

  @override
  bool build() => value;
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

/// Real `SyncEngineImpl` with network flushing stubbed so `db.localOutboxEvents`
/// retains every encrypted outbox event for exact assertions and in-memory relay.
class _OfflineSyncEngine extends SyncEngineImpl {
  _OfflineSyncEngine({
    required super.eventStore,
    required super.localStateStore,
    required super.encryptionService,
    required super.keyStore,
    super.getCurrentUserId,
    super.getActiveHomeId,
    super.onInboundActivityReceived,
  });

  @override
  Future<void> start({String? activeHomeId, List<int>? activeHomeKey}) async {}

  @override
  Future<void> flushOutbox() async {}
}

Map<String, dynamic> _outboxRowToRelayRecord(LocalOutboxEvent row) {
  return <String, dynamic>{
    'id': row.id,
    'home_id': row.homeId,
    'actor_id': row.actorId,
    'event_type': row.eventType,
    'encrypted_payload': row.encryptedPayload,
    'created_at': row.createdAt.toUtc().toIso8601String(),
  };
}

class _DeviceHarness {
  final AppDatabase db;
  final SodiumCryptoService crypto;
  final Uint8List homeKey;
  final _OfflineSyncEngine engine;
  final ValueNotifier<List<LocalExpense>> expensesNotifier;
  final String homeId;
  final CoveUser viewer;
  final CoveUser? partner;
  final DateTime fixedNow;
  final List<LocalBudgetMonth> budgetRows;
  final List<CoveNotificationPayload> receivedPartnerNotifications =
      <CoveNotificationPayload>[];
  int _relayedOutboxCount = 0;
  bool loadingStateObserved = false;

  _DeviceHarness._({
    required this.db,
    required this.crypto,
    required this.homeKey,
    required this.engine,
    required this.expensesNotifier,
    required this.homeId,
    required this.viewer,
    required this.partner,
    required this.fixedNow,
    required this.budgetRows,
  });

  static Future<_DeviceHarness> create({
    String homeId = 'home_v3_2i',
    CoveUser viewer = const CoveUser(
      id: 'user_saba',
      email: 'saba@cove.app',
      displayName: 'Saba',
    ),
    CoveUser? partner = const CoveUser(
      id: 'user_ancy',
      email: 'ancy@cove.app',
      displayName: 'Ancy',
    ),
    Uint8List? sharedHomeKey,
    SodiumCryptoService? sharedCrypto,
    DateTime? fixedNow,
    double? monthlyBudget = 50000.0,
    Map<String, double> categoryBudgets =
        V3SpendFixtures.defaultOctoberCategoryBudgets,
    List<LocalExpense> seedExpenses = const <LocalExpense>[],
  }) async {
    final now = fixedNow ?? DateTime(2026, 10, 21, 18, 30);
    final db = AppDatabase(NativeDatabase.memory());
    final crypto = sharedCrypto ?? SodiumCryptoService();
    final homeKey = sharedHomeKey ?? crypto.generateHomeKey();
    final keyStore = _InMemoryHomeKeyStore();
    await keyStore.saveKey(homeId, homeKey);

    await db.into(db.localHomes).insert(
          LocalHomesCompanion.insert(
            id: homeId,
            name: 'Home',
            currency: const Value('INR'),
            monthlyBudget: Value(monthlyBudget),
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: 'user_saba',
          ),
        );

    final budgetRows = <LocalBudgetMonth>[];
    if (monthlyBudget != null || categoryBudgets.isNotEmpty) {
      final row = LocalBudgetMonth(
        homeId: homeId,
        month: formatBudgetMonthKey(now),
        total: monthlyBudget,
        categoryJson: encodeBudgetCategoryMap(categoryBudgets),
        updatedAt: DateTime.utc(2026, 10, 1, 9, 0),
        updatedBy: 'user_saba',
      );
      budgetRows.add(row);
      await db.into(db.localBudgetMonths).insertOnConflictUpdate(row);
    }

    for (final exp in seedExpenses) {
      await db.into(db.localExpenses).insert(exp.copyWith(homeId: homeId));
    }

    late final _DeviceHarness instance;
    final localStore = LocalStateStoreImpl(db);
    final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
    final engine = _OfflineSyncEngine(
      eventStore: eventStore,
      localStateStore: localStore,
      encryptionService: crypto,
      keyStore: keyStore,
      getCurrentUserId: () => viewer.id,
      getActiveHomeId: () => homeId,
      onInboundActivityReceived: (payload) {
        instance.receivedPartnerNotifications.add(payload);
      },
    );

    final initialExpenses = await db.getExpenses(
      homeId,
      currentUserId: viewer.id,
    );
    final expensesNotifier = ValueNotifier<List<LocalExpense>>(initialExpenses);

    instance = _DeviceHarness._(
      db: db,
      crypto: crypto,
      homeKey: homeKey,
      engine: engine,
      expensesNotifier: expensesNotifier,
      homeId: homeId,
      viewer: viewer,
      partner: partner,
      fixedNow: now,
      budgetRows: budgetRows,
    );
    return instance;
  }

  Future<void> reloadExpenses() async {
    expensesNotifier.value = await db.getExpenses(
      homeId,
      currentUserId: viewer.id,
    );
  }

  Future<List<LocalOutboxEvent>> getOutboxEvents() {
    return (db.select(db.localOutboxEvents)
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<Map<String, dynamic>> decryptOutboxPayload(
    LocalOutboxEvent row,
  ) async {
    final encrypted = crypto.deserializeFromTransportString(
      row.encryptedPayload,
    );
    final plaintext = await crypto.decrypt(
      payload: encrypted,
      homeKey: homeKey,
    );
    return jsonDecode(plaintext) as Map<String, dynamic>;
  }

  /// Flushes any newly written outbox rows on this device across an in-memory
  /// blind relay to [peer].
  Future<int> relayNewOutboxTo(_DeviceHarness peer) async {
    final rows = await getOutboxEvents();
    var count = 0;
    while (_relayedOutboxCount < rows.length) {
      final row = rows[_relayedOutboxCount++];
      await peer.engine.handleInboundEvent(
        _outboxRowToRelayRecord(row),
        isLiveEvent: true,
      );
      count++;
    }
    if (count > 0) {
      await peer.reloadExpenses();
    }
    return count;
  }

  List<Override> overrides({bool v3Enabled = true}) {
    final hasPartner = partner != null;
    final viewerName = viewer.displayName ?? 'You';
    final partnerName = partner?.displayName ?? 'Partner';

    return <Override>[
      v3ShellProvider.overrideWith(() => _FixedV3ShellFlag(v3Enabled)),
      appDatabaseProvider.overrideWithValue(db),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      syncEngineProvider.overrideWithValue(engine),
      activeHomeIdProvider.overrideWith(() => _ActiveHomeIdStub(homeId)),
      activeHomeProvider.overrideWithValue(
        AsyncData<LocalHome?>(
          LocalHome(
            id: homeId,
            name: 'Home',
            currency: 'INR',
            monthlyBudget: 50000.0,
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: 'user_saba',
          ),
        ),
      ),
      activeHomeHasPartnerProvider.overrideWith(
        () => _FixedHasPartner(hasPartner),
      ),
      authProvider.overrideWith(() => _TestAuthNotifier(viewer)),
      userProfileProvider.overrideWith(
        () => _FixedUserProfileNotifier(
          UserProfileState(
            displayName: viewerName,
            email: viewer.email,
          ),
        ),
      ),
      partnerProfileProvider.overrideWith(
        () => _FixedPartnerProfileNotifier(
          PartnerProfileState(
            displayName: hasPartner ? partnerName : 'Partner',
            userId: partner?.id,
            hasCustomName: hasPartner,
          ),
        ),
      ),
      v3HomeHeaderProvider.overrideWithValue(
        V3HomeHeaderData(
          viewer: V3AvatarPerson(
            name: viewerName,
            imageProvider: kV3FixtureAvatarImage,
          ),
          partner: hasPartner
              ? V3AvatarPerson(
                  name: partnerName,
                  imageProvider: kV3FixtureAvatarImage,
                )
              : null,
          currentUserId: viewer.id,
          partnerUserId: partner?.id,
        ),
      ),
      homeClockNowProvider.overrideWithValue(fixedNow),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      activeHomeBudgetMonthsProvider.overrideWithValue(
        AsyncData<List<LocalBudgetMonth>>(budgetRows),
      ),
      activeHomeSubscriptionsProvider.overrideWithValue(
        const AsyncData<List<LocalSubscription>>(<LocalSubscription>[]),
      ),
      activeHomeAccountsProvider.overrideWithValue(
        const AsyncData<List<LocalAccount>>(<LocalAccount>[]),
      ),
      activeHomeStatementChecksProvider.overrideWithValue(
        const AsyncData<List<LocalStatementCheck>>(<LocalStatementCheck>[]),
      ),
      coveEmitActionProvider.overrideWithValue(({
        required String eventType,
        required Map<String, dynamic> payload,
        String? targetHomeId,
      }) async {
        final enriched = Map<String, dynamic>.from(payload);
        if (!enriched.containsKey('actor_name') &&
            viewerName.isNotEmpty &&
            viewerName != 'You') {
          enriched['actor_name'] = viewerName;
        }
        await engine.dispatchLocalEvent(
          eventType: eventType,
          payload: enriched,
          homeId: targetHomeId ?? homeId,
        );
        await reloadExpenses();
      }),
      activeHomeExpensesProvider.overrideWith((ref) {
        final sourceController = StreamController<List<LocalExpense>>();
        sourceController.add(expensesNotifier.value);
        void listener() {
          if (!sourceController.isClosed) {
            sourceController.add(expensesNotifier.value);
          }
        }

        expensesNotifier.addListener(listener);
        ref.onDispose(() {
          expensesNotifier.removeListener(listener);
          sourceController.close();
        });
        return watchWithoutPendingDeletes<LocalExpense>(
          ref: ref,
          kind: PendingDeleteKind.expense,
          source: sourceController.stream,
          idOf: (e) => e.id,
        );
      }),
      activeHomeOutboxProvider.overrideWith(
        (ref) =>
            Stream<List<LocalOutboxEvent>>.value(const <LocalOutboxEvent>[]),
      ),
    ];
  }

  Future<void> dispose() async {
    expensesNotifier.dispose();
    await db.close();
  }
}

Widget _wrapV3App({
  required List<Override> overrides,
  required Widget home,
  double width = 393.0,
  double height = 852.0,
  double textScale = 1.0,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: overrides,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: CoveTheme.lightTheme.copyWith(
        scaffoldBackgroundColor: V3Colors.bg,
      ),
      builder: (context, inner) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            size: Size(width, height),
            textScaler: TextScaler.linear(textScale),
          ),
          child: inner!,
        );
      },
      home: home,
    ),
  );
}

Future<void> _tapKeypadDigits(WidgetTester tester, List<int> digits) async {
  for (final d in digits) {
    await tester.tap(find.byKey(V3Keypad.digitKey(d)));
    await tester.pump();
  }
}

Future<void> _scrollSpendsPageTo(WidgetTester tester, Finder target) async {
  final scrollable = find.descendant(
    of: find.byKey(V3SpendsPage.pageKey),
    matching: find.byType(Scrollable),
  );
  await tester.scrollUntilVisible(
    target,
    180.0,
    scrollable: scrollable,
    maxScrolls: 30,
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpDbAndUi(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 30));
  }
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUpAll(() async {
    await loadCoveFonts();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    MonthlyBudgetNotifier.storage = const FlutterSecureStorage();
    V3ShellFlagNotifier.resetTestState();
  });

  group('V3.2i — Pure Spend detail & delete maths', () {
    test('computeSpendDetailViewData matches Figma 486:14023 and 486:14128 on Toit', () {
      final fixture = V3SpendFixtures.today();
      final toit = fixture.expenses.firstWhere((e) => e.id == 's35');
      final octSpends = fixture.expenses
          .where((e) => e.expenseDate.year == 2026 && e.expenseDate.month == 10)
          .toList();

      final detail = computeSpendDetailViewData(
        expense: toit,
        monthSpends: octSpends,
        monthBudget: fixture.budgetForMonth('2026-10'),
        now: fixture.now,
        currentUserId: V3SpendFixture.viewerUserId,
        viewerLabel: 'You',
        partnerLabel: 'Ancy',
        viewerProfileName: 'Saba',
        hasPartner: true,
      );

      expect(detail.title, 'Toit');
      expect(detail.amount, 620.0);
      expect(detail.categoryLabel, 'Eating out');
      expect(detail.paidWithLabel, 'Card');
      expect(detail.whoPaidLabel, 'You');
      expect(detail.byWhoSentenceLabel, 'you');
      expect(detail.forLabel, 'Both of you');
      expect(detail.whenLabel, 'Tue 20 Oct');
      expect(detail.noteLabel, 'Friday drinks with Ria');
      expect(
        detail.categoryOverBudgetLine,
        'Eating out is ₹350 over its October budget.',
      );
      expect(
        detail.deleteSummaryLine,
        'Toit · Tue 20 Oct · by you. It comes off October and Eating out, for both of you.',
      );
      expect(
        detail.deleteBudgetDropLine,
        'Eating out drops to ₹3,730, back under its ₹4,000 budget.',
      );
      expect(detail.affectsPartner, isTrue);
    });

    test('computeSpendDetailViewData handles under-budget, unbudgeted, partner-only, and solo spends', () {
      final fixture = V3SpendFixtures.today();
      final octSpends = fixture.expenses
          .where((e) => e.expenseDate.year == 2026 && e.expenseDate.month == 10)
          .toList();

      // Groceries (`₹8,630` of `₹12,000` -> within budget, drops to `₹5,990`).
      final namdharis = fixture.expenses.firstWhere((e) => e.id == 's38');
      final grocDetail = computeSpendDetailViewData(
        expense: namdharis,
        monthSpends: octSpends,
        monthBudget: fixture.budgetForMonth('2026-10'),
        now: fixture.now,
        currentUserId: V3SpendFixture.viewerUserId,
        partnerLabel: 'Ancy',
      );
      expect(grocDetail.categoryOverBudgetLine, isNull);
      expect(grocDetail.deleteBudgetDropLine, 'Groceries drops to ₹5,990.');

      // Travel (`s12`, no category budget -> both budget lines omitted).
      final flight = fixture.expenses.firstWhere((e) => e.id == 's12');
      final travelDetail = computeSpendDetailViewData(
        expense: flight,
        monthSpends: octSpends,
        monthBudget: fixture.budgetForMonth('2026-10'),
        now: fixture.now,
        currentUserId: V3SpendFixture.viewerUserId,
        partnerLabel: 'Ancy',
      );
      expect(travelDetail.categoryOverBudgetLine, isNull);
      expect(travelDetail.deleteBudgetDropLine, isNull);
      expect(travelDetail.noteLabel, isNull);

      // Partner personal (`splitRatio == 0.0`) & solo home.
      final ancyPersonal = toitCopy(
        fixture.expenses.firstWhere((e) => e.id == 's37'),
        splitRatio: 0.0,
      );
      final personalDetail = computeSpendDetailViewData(
        expense: ancyPersonal,
        monthSpends: octSpends,
        monthBudget: fixture.budgetForMonth('2026-10'),
        now: fixture.now,
        currentUserId: V3SpendFixture.viewerUserId,
        partnerLabel: 'Ancy',
      );
      expect(personalDetail.whoPaidLabel, 'Ancy');
      expect(personalDetail.forLabel, 'Ancy');
      expect(personalDetail.byWhoSentenceLabel, 'Ancy');

      final soloDetail = computeSpendDetailViewData(
        expense: flight,
        monthSpends: octSpends,
        monthBudget: fixture.budgetForMonth('2026-10'),
        now: fixture.now,
        currentUserId: V3SpendFixture.viewerUserId,
        hasPartner: false,
      );
      expect(soloDetail.affectsPartner, isFalse);
      expect(
        soloDetail.deleteSummaryLine,
        'Flight tickets to Chennai · Wed 7 Oct · by you. It comes off October and Travel.',
      );
    });

    test('formatRawKeypadAmountFromDouble preserves paise without trailing zeros', () {
      expect(formatRawKeypadAmountFromDouble(0), '');
      expect(formatRawKeypadAmountFromDouble(620), '620');
      expect(formatRawKeypadAmountFromDouble(2491.50), '2491.5');
      expect(formatRawKeypadAmountFromDouble(842.05), '842.05');
    });
  });

  group('V3.2i — Spend detail screen, five states & navigation', () {
    testWidgets('renders 486:14023 Toit detail with V3Section, V3Row items, >=44dp targets, and five states',
        (tester) async {
      final todayFixture = V3SpendFixtures.today();
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapV3App(
          overrides: todayFixture.providerOverrides(),
          home: spendSheetPreview('s35'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Toit'), findsOneWidget);
      expect(find.text('SPENT'), findsOneWidget);
      expect(find.byKey(V3SpendSheet.heroAmountKey), findsOneWidget);
      expect(
        find.text('Eating out is ₹350 over its October budget.', findRichText: true),
        findsOneWidget,
      );
      expect(find.byType(V3Section), findsOneWidget);
      expect(find.text('Details'), findsOneWidget);
      // V3.14c / change 27: read only, no "Edit anytime", no chevrons.
      expect(find.text('Edit anytime'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(V3SpendSheet.pageKey),
          matching: find.byWidgetPredicate(
            (w) => w is V3Icon && w.icon == V3IconKey.chevronRight,
          ),
        ),
        findsNothing,
      );
      expect(find.byType(V3Row), findsNWidgets(7));

      expect(find.text('Category'), findsOneWidget);
      expect(find.text('Eating out'), findsOneWidget);
      expect(find.text('Paid with'), findsOneWidget);
      expect(find.text('Card'), findsOneWidget);
      expect(find.text('Who paid'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('For'), findsOneWidget);
      expect(find.text('Both of you'), findsOneWidget);
      expect(find.text('When'), findsOneWidget);
      expect(find.text('Tue 20 Oct', findRichText: true), findsOneWidget);
      expect(find.textContaining('9:40'), findsNothing);
      expect(find.text('Note'), findsOneWidget);
      expect(find.text('Friday drinks with Ria'), findsOneWidget);
      expect(find.text('Bill photo'), findsOneWidget);
      expect(find.text('Not added'), findsOneWidget);
      expect(find.byKey(V3SpendSheet.editButtonKey), findsOneWidget);
      // Delete moved into Edit (change 34).
      expect(find.byKey(V3SpendSheet.deleteButtonKey), findsNothing);

      // Verify interactive hit targets >= 44x44 (Rule 6).
      for (final key in <Key>[
        V3ItemSheet.closeKey,
        V3SpendSheet.editButtonKey,
        V3SpendSheet.detailRowKey('category'),
        V3SpendSheet.detailRowKey('note'),
      ]) {
        final rect = tester.getRect(find.byKey(key));
        expect(rect.width, greaterThanOrEqualTo(44.0));
        expect(rect.height, greaterThanOrEqualTo(44.0));
      }

      // Render cleanly across all 5 canonical states (Rule 5).
      for (final stateFixture in V3SpendFixtures.allFiveStates()) {
        final targetId = stateFixture.expenses.isEmpty
            ? 'missing_on_day_one'
            : stateFixture.expenses.first.id;
        await tester.pumpWidget(
          _wrapV3App(
            overrides: stateFixture.providerOverrides(),
            home: spendSheetPreview(targetId),
          ),
        );
        await tester.pumpAndSettle();
        if (stateFixture.expenses.isEmpty) {
          expect(find.text('Deleted'), findsOneWidget);
          expect(find.text('This spend is gone.'), findsOneWidget);
        } else {
          expect(
            find.byKey(V3SpendSheet.heroAmountKey),
            findsOneWidget,
          );
        }
      }
    });
  });

  group('V3.2i — Edit each field, discard guard, and zero-flicker live updates', () {
    testWidgets('edits amount, category, whose, paid with, when, title & note on one sheet and updates Spends, budget card & Add again with zero flicker',
        (tester) async {
      await withClock(Clock.fixed(DateTime(2026, 10, 21, 18, 30)), () async {
        final fixture = V3SpendFixtures.today();
        final octSpends = fixture.expenses
            .where((e) => e.expenseDate.year == 2026 && e.expenseDate.month == 10)
            .toList();
        final harness = (await tester.runAsync(
          () => _DeviceHarness.create(
            seedExpenses: octSpends,
          ),
        ))!;
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(harness.dispose);
        });

        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        var asyncLoadingCount = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: harness.overrides(),
            child: Consumer(
              builder: (context, ref, child) {
                final expAsync = ref.watch(activeHomeExpensesProvider);
                if (expAsync.isLoading && asyncLoadingCount > 0) {
                  asyncLoadingCount++;
                }
                return MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: CoveTheme.lightTheme.copyWith(
                    scaffoldBackgroundColor: V3Colors.bg,
                  ),
                  home: V3SpendsPage(
                    initialTab: V3SpendsTab.all,
                    onAddWithContext: (ctx) => V3AddFlow.show(
                      ctx,
                      anchor: harness.fixedNow,
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Track any subsequent AsyncLoading flashes after initial hydration.
        var postHydrationLoadingFlashes = 0;
        final rootContainer = ProviderScope.containerOf(
          tester.element(find.byKey(V3SpendsPage.pageKey)),
          listen: false,
        );
        final loadingSub = rootContainer.listen<AsyncValue<List<LocalExpense>>>(
          activeHomeExpensesProvider,
          (prev, next) {
            if (next.isLoading) {
              postHydrationLoadingFlashes++;
            }
          },
        );
        addTearDown(loadingSub.close);

        // Spends page starts at ₹38,420 spent in October.
        expect(find.text('₹38,420', findRichText: true), findsWidgets);

        // Scroll to Toit (`s35`) on the All tab and tap to open Spend detail.
        final toitRow = find.byKey(V3SpendsAllTab.spendRowKey('s35'));
        await _scrollSpendsPageTo(tester, toitRow);
        await tester.tap(toitRow);
        await tester.pumpAndSettle();

        expect(find.byKey(V3SpendSheet.pageKey), findsOneWidget);
        expect(_inSheet(find.text('Toit')), findsOneWidget);

        // Open Edit spend sheet.
        await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(V3EditSpendSheet.sheetKey), findsOneWidget);
        expect(_inSheet(find.text('Edit spend', findRichText: true)), findsOneWidget);
        expect(_inSheet(find.text('Ancy will see this change')), findsOneWidget);

        // 1. Edit Amount (`620` -> `1000`) & Category (`Eating out` -> `Groceries`) on the same sheet.
        await tester.tap(find.byKey(V3EditSpendSheet.amountCategoryButtonKey));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3Keypad.backspaceKey));
        await tester.tap(find.byKey(V3Keypad.backspaceKey));
        await tester.tap(find.byKey(V3Keypad.backspaceKey));
        await tester.pump();
        await _tapKeypadDigits(tester, const <int>[1, 0, 0, 0]);

        final grocChip = find.byKey(
          V3EditSpendSheet.categoryChipKey('Groceries'),
        );
        await tester.ensureVisible(grocChip);
        await tester.pumpAndSettle();
        await tester.tap(grocChip);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3EditSpendSheet.amountDoneButtonKey));
        await tester.pumpAndSettle();

        expect(
          _inSheet(find.text('₹1,000 on Groceries', findRichText: true)),
          findsOneWidget,
        );

        // 2. Edit Whose (`Both` -> `Ancy`).
        await tester.tap(
          find.byKey(V3EditSpendSheet.whoseChipKey(V3SpendWhose.partner)),
        );
        await tester.pumpAndSettle();
        expect(
          _inSheet(find.text('Counts as Ancy’s.', findRichText: true)),
          findsOneWidget,
        );

        // 3. Edit Paid with (`Card` -> `Cash`).
        await tester.tap(find.byKey(V3EditSpendSheet.paymentChipKey('cash')));
        await tester.pumpAndSettle();

        // 4. Edit When (`Tue 20 Oct` -> `Today`, 21 Oct) via When picker.
        await tester.tap(find.byKey(V3EditSpendSheet.whenRowKey));
        await tester.pumpAndSettle();
        expect(find.text('Which day?'), findsOneWidget);
        await tester.tap(
          find.byKey(V3SpendWhenPickerSheet.dayTileKey(DateTime(2026, 10, 21))),
        );
        await tester.pump();
        await tester.tap(find.byKey(V3SpendWhenPickerSheet.doneButtonKey));
        await tester.pumpAndSettle();
        expect(_inSheet(find.text('Today', findRichText: true)), findsOneWidget);

        // 5. Edit Title (`Toit` -> `Toit Indiranagar`) and Note (`Friday drinks with Ria` -> `Craft cider`).
        await tester.tap(find.byKey(V3EditSpendSheet.noteRowKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3EditSpendNoteSheet.titleFieldKey),
          'Toit Indiranagar',
        );
        await tester.enterText(
          find.byKey(V3EditSpendNoteSheet.noteFieldKey),
          'Craft cider',
        );
        await tester.tap(find.byKey(V3EditSpendNoteSheet.doneButtonKey));
        await tester.pumpAndSettle();
        expect(_inSheet(find.text('Craft cider')), findsOneWidget);

        // Save changes!
        await tester.tap(find.byKey(V3ItemSheet.saveKey));
        await tester.pump(); // Single frame: verify immediate update with zero flicker!

        expect(postHydrationLoadingFlashes, 0);
        expect(_inSheet(find.text('Toit Indiranagar', findRichText: true)), findsOneWidget);
        await _pumpDbAndUi(tester);

        // Verify 'Saved changes' 3.2s toast appeared on Spend detail.
        expect(find.text('Saved changes'), findsOneWidget);
        expect(_inSheet(find.text('Groceries')), findsOneWidget);
        expect(_inSheet(find.text('Cash')), findsOneWidget);
        expect(_inSheet(find.text('Ancy')), findsNWidgets(2)); // Who paid + For
        expect(_inSheet(find.text('Wed 21 Oct', findRichText: true)), findsOneWidget);
        expect(find.textContaining('6:30'), findsNothing);
        expect(_inSheet(find.text('Craft cider')), findsOneWidget);

        // Pop back to Spends page: budget card (`38,420 - 620 + 1,000 = 38,800`)
        // and Add again list both reflect the edit straight away!
        await tester.tap(find.byKey(V3ItemSheet.closeKey));
        await tester.pumpAndSettle();

        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byKey(V3SpendsPage.pageKey),
            matching: find.byType(Scrollable),
          ),
        );
        scrollable.position.jumpTo(0.0);
        await tester.pumpAndSettle();

        expect(find.text('₹38,800', findRichText: true), findsWidgets);

        // Open `+` picker: `Toit Indiranagar` (`Today, 6:30 PM`, newest spend!)
        // is now at the top of `Add again`.
        await tester.tap(find.bySemanticsLabel('Add'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(V3AddPickerSheet),
            matching: find.text('Toit Indiranagar', findRichText: true),
          ),
          findsOneWidget,
        );
        expect(postHydrationLoadingFlashes, 0);

        // Verify exact SQLite, outbox (1 `expense_updated`), and activity entry.
        final (outbox, payload, activities) = (await tester.runAsync(() async {
          final out = await harness.getOutboxEvents();
          final p = await harness.decryptOutboxPayload(out.single);
          final acts = await harness.db.getActivityEvents(harness.homeId);
          return (out, p, acts);
        }))!;
        expect(outbox, hasLength(1));
        expect(outbox.single.eventType, 'expense_updated');
        expect(payload['id'], 's35');
        expect(payload['title'], 'Toit Indiranagar');
        expect(payload['amount'], 1000.0);
        expect(payload['category'], 'Groceries');
        expect(payload['notes'], 'Craft cider');
        expect(payload['payment_method'], 'cash');
        expect(payload['paid_by'], 'user_ancy');
        expect(payload['visibility'], 'partner_can_see');

        expect(
          activities.where((a) => a.eventType == 'expense_updated'),
          hasLength(1),
        );
      });
    });

    testWidgets('discard guard: closes silently when untouched and asks "Discard this?" when changed',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      final toit = fixture.expenses.firstWhere((e) => e.id == 's35');
      final harness = (await tester.runAsync(
        () => _DeviceHarness.create(
          seedExpenses: <LocalExpense>[toit],
        ),
      ))!;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(harness.dispose);
      });

      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapV3App(
          overrides: harness.overrides(),
          home: spendSheetHost('s35'),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Open Edit and tap `<` back WITHOUT changing anything -> closes silently.
      await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditSpendSheet.sheetKey), findsOneWidget);

      await tester.tap(find.byKey(V3ItemSheet.cancelKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(find.byKey(V3EditSpendSheet.sheetKey), findsNothing);

      // 2. Open Edit, change payment method to UPI, then tap grabber to close -> asks "Discard this?".
      await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3EditSpendSheet.paymentChipKey('upi')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('v3_sheet_grabber')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      expect(find.text('DISCARD THIS?'), findsOneWidget);

      // "Keep it" stays on Edit spend with UPI still selected.
      await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditSpendSheet.sheetKey), findsOneWidget);

      // Tap `<` back again and confirm "Discard" -> closes without writing any outbox event.
      await tester.tap(find.byKey(V3ItemSheet.cancelKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(V3EditSpendSheet.sheetKey), findsNothing);
      final outboxAfterDiscard = await tester.runAsync(harness.getOutboxEvents);
      expect(outboxAfterDiscard, isEmpty);
      expect(find.text('Card'), findsOneWidget);
    });

    testWidgets('shared notice shows only when partner is affected and detail follows private-to-shared ID transition',
        (tester) async {
      final privateSpend = LocalExpense(
        id: 'priv_1',
        homeId: 'home_priv',
        title: 'Secret gift',
        amount: 1200.0,
        currency: 'INR',
        paidBy: 'user_saba',
        splitRatio: -1.0,
        expenseDate: DateTime(2026, 10, 20, 14, 0),
        category: 'Gifts',
        paymentMethod: 'upi',
        isTransfer: false,
        createdAt: DateTime(2026, 10, 20, 14, 0),
      );

      // 1. Solo home: no partner notice even on normal spend.
      final soloHarness = (await tester.runAsync(
        () => _DeviceHarness.create(
          homeId: 'home_solo',
          partner: null,
          seedExpenses: <LocalExpense>[
            toitCopy(privateSpend, splitRatio: 0.0),
          ],
        ),
      ))!;

      // 2. Couple home with privateToMe spend: hidden until switched to Both/Ancy.
      final coupleHarness = (await tester.runAsync(
        () => _DeviceHarness.create(
          homeId: 'home_priv',
          seedExpenses: <LocalExpense>[privateSpend],
        ),
      ))!;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() async {
          await soloHarness.dispose();
          await coupleHarness.dispose();
        });
      });

      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapV3App(
          overrides: soloHarness.overrides(),
          home: spendSheetHost('priv_1'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditSpendSheet.sharedNoticeKey), findsNothing);
      await tester.tap(find.byKey(V3ItemSheet.cancelKey));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        _wrapV3App(
          overrides: coupleHarness.overrides(),
          home: spendSheetHost('priv_1'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Just you'), findsOneWidget);

      await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
      await tester.pumpAndSettle();
      // Initially privateToMe -> partner is NOT affected yet.
      expect(find.byKey(V3EditSpendSheet.sharedNoticeKey), findsNothing);

      // Switch WHOSE to Both -> partner IS now affected!
      await tester.tap(
        find.byKey(V3EditSpendSheet.whoseChipKey(V3SpendWhose.both)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ancy will see this change'), findsOneWidget);

      await tester.tap(find.byKey(V3ItemSheet.saveKey));
      await _pumpDbAndUi(tester);

      // Detail page seamlessly transitioned to the newly minted shared ID!
      expect(find.text('Secret gift'), findsOneWidget);
      expect(find.text('Both of you'), findsOneWidget);
    });
  });

  group('V3.2i — Delete, 3.2s Undo (exact same id & date), tombstone, and v2 parity', () {
    testWidgets('delete shows confirmation sheet, updates Spends & Add again immediately, Undo within 3.2s restores exact id & date, and expiry writes tombstone + outbox',
        (tester) async {
      await withClock(Clock.fixed(DateTime(2026, 10, 21, 18, 30)), () async {
        final fixture = V3SpendFixtures.today();
        final octSpends = fixture.expenses
            .where((e) => e.expenseDate.year == 2026 && e.expenseDate.month == 10)
            .toList();
        final originalNamdharis =
            octSpends.firstWhere((e) => e.id == 's38'); // ₹2,640 on 21 Oct

        final harness = (await tester.runAsync(
          () => _DeviceHarness.create(
            seedExpenses: octSpends,
          ),
        ))!;
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(harness.dispose);
        });

        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _wrapV3App(
            overrides: harness.overrides(),
            home: const V3SpendsPage(
              initialTab: V3SpendsTab.all,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byKey(V3SpendsPage.pageKey)),
          listen: false,
        );
        expect(
          container.read(v3RepeatableSpendsProvider).any((e) => e.id == 's38'),
          isTrue,
        );

        // Scroll to `Namdhari's, the big run` (`s38`) and open Spend detail.
        final rowFinder = find.byKey(V3SpendsAllTab.spendRowKey('s38'));
        await _scrollSpendsPageTo(tester, rowFinder);
        await tester.tap(rowFinder);
        await tester.pumpAndSettle();

        // Delete lives at the end of Edit (change 34): pencil first.
        await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
        await tester.pumpAndSettle();
        // Tap Delete -> "Keep it" cancels without deleting.
        final delBtn = find.byKey(V3SpendSheet.deleteButtonKey);
        await tester.ensureVisible(delBtn);
        await tester.pumpAndSettle();
        await tester.tap(delBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(V3DeleteSpendSheet.sheetKey), findsOneWidget);
        expect(find.text('DELETE THIS SPEND?'), findsOneWidget);
        // V3.14a: a centred pop-up, not a second bottom sheet (the one
        // V3Sheet is the spend's own item sheet behind it).
        expect(find.byType(V3ConfirmPopup), findsOneWidget);
        expect(find.byType(V3Sheet), findsOneWidget);
        await tester.tap(find.byKey(V3DeleteSpendSheet.keepButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3DeleteSpendSheet.sheetKey), findsNothing);
        expect(find.byKey(V3EditSpendSheet.sheetKey), findsOneWidget);

        // Tap Delete -> confirm "Delete".
        await tester.tap(delBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3DeleteSpendSheet.deleteButtonKey));
        await _pumpDbAndUi(tester);

        // Back on Spends page immediately: total dropped `38,420 - 2,640 = 35,780`,
        // `Add again` removed `s38`, and toast shows `Deleted Namdhari's, the big run` + `Undo`.
        expect(find.byKey(V3SpendsPage.pageKey), findsOneWidget);
        expect(
          container.read(v3ActiveMonthSpendTotalsProvider).spent,
          35780.0,
        );
        expect(
          container.read(v3RepeatableSpendsProvider).any((e) => e.id == 's38'),
          isFalse,
        );
        expect(find.text("Deleted Namdhari's, the big run"), findsOneWidget);
        expect(find.byKey(const ValueKey<String>('v3_toast_undo')), findsOneWidget);

        // Tap Undo at 1.5s (< 3.2s) -> restores EXACT same id and expenseDate!
        await tester.pump(const Duration(milliseconds: 1500));
        await tester.tap(find.byKey(const ValueKey<String>('v3_toast_undo')));
        await _pumpDbAndUi(tester);

        expect(
          container.read(v3ActiveMonthSpendTotalsProvider).spent,
          38420.0,
        );
        final restored = container
            .read(v3AllDayToDaySpendsProvider)
            .firstWhere((e) => e.id == 's38');
        expect(restored.id, originalNamdharis.id);
        expect(restored.expenseDate, originalNamdharis.expenseDate);
        expect(
          container.read(v3RepeatableSpendsProvider).any((e) => e.id == 's38'),
          isTrue,
        );
        final (outboxAfterUndo, tombstonedAfterUndo) =
            (await tester.runAsync(() async {
          return (
            await harness.getOutboxEvents(),
            await harness.db.isTombstoned('s38'),
          );
        }))!;
        expect(outboxAfterUndo, isEmpty);
        expect(tombstonedAfterUndo, isFalse);

        // Now open `s38` again, confirm Delete, and let the full 3.2s expire.
        await _scrollSpendsPageTo(tester, rowFinder);
        await tester.tap(rowFinder);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
        await tester.pumpAndSettle();

        await tester.ensureVisible(delBtn);
        await tester.pumpAndSettle();
        await tester.tap(delBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3DeleteSpendSheet.deleteButtonKey));
        await _pumpDbAndUi(tester);

        // Advance past 3.2s (`3300ms`): toast dismisses and tombstone + outbox commit!
        await tester.pump(const Duration(milliseconds: 3300));
        await _pumpDbAndUi(tester);

        expect(find.text("Deleted Namdhari's, the big run"), findsNothing);
        final (isTomb, tombstone, remainingInDb, outbox, deletedPayload) =
            (await tester.runAsync(() async {
          final tomb = await harness.db.isTombstoned('s38');
          final tombRow = await harness.db.getTombstone('s38');
          final rem = await harness.db.getExpenses(
            harness.homeId,
            currentUserId: harness.viewer.id,
          );
          final out = await harness.getOutboxEvents();
          final payload = await harness.decryptOutboxPayload(out.single);
          return (tomb, tombRow, rem, out, payload);
        }))!;
        expect(isTomb, isTrue);
        expect(tombstone?.entityType, 'expense');
        expect(remainingInDb.any((e) => e.id == 's38'), isFalse);
        expect(outbox, hasLength(1));
        expect(outbox.single.eventType, 'expense_deleted');
        expect(deletedPayload['id'], 's38');
        expect(deletedPayload['title'], "Namdhari's, the big run");
      });
    });

    testWidgets('tombstone and outbox events produced by v3 Edit & Delete are identical in shape to v2',
        (tester) async {
      final fixedClock = Clock.fixed(DateTime.utc(2026, 10, 21, 13, 0));
      await withClock(fixedClock, () async {
        final seed = LocalExpense(
          id: 'exp_parity_1',
          homeId: 'home_parity',
          title: 'Toit',
          amount: 620.0,
          currency: 'INR',
          paidBy: 'user_saba',
          splitRatio: 0.5,
          expenseDate: DateTime.utc(2026, 10, 20, 16, 10),
          category: 'Eating out • Friday drinks with Ria',
          paymentMethod: 'card',
          isTransfer: false,
          createdAt: DateTime.utc(2026, 10, 20, 16, 10),
        );

        final v2Harness = (await tester.runAsync(
          () => _DeviceHarness.create(
            homeId: 'home_parity',
            fixedNow: DateTime.utc(2026, 10, 21, 13, 0),
            seedExpenses: <LocalExpense>[seed],
          ),
        ))!;
        final v3Harness = (await tester.runAsync(
          () => _DeviceHarness.create(
            homeId: 'home_parity',
            fixedNow: DateTime.utc(2026, 10, 21, 13, 0),
            seedExpenses: <LocalExpense>[seed],
          ),
        ))!;
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(() async {
            await v2Harness.dispose();
            await v3Harness.dispose();
          });
        });

        // Execute v2 edit & delete via `ExpenseController` (same calls `ExpenseFormSheet` / `ExpenseDetailSheet` make).
        final v2Container = ProviderContainer(
          overrides: v2Harness.overrides(v3Enabled: false),
        );
        addTearDown(v2Container.dispose);
        await tester.runAsync(() async {
          await v2Container.read(expenseControllerProvider).updateExpense(
                id: 'exp_parity_1',
                title: 'Toit',
                amount: 750.0,
                currency: 'INR',
                expenseDate: DateTime.utc(2026, 10, 20, 16, 10),
                paidBy: 'user_saba',
                category: 'Eating out',
                notes: 'Friday drinks with Ria',
                paymentMethod: 'upi',
                isTransfer: false,
                oldVisibility: ExpenseVisibility.shared,
                visibility: ExpenseVisibility.shared,
              );
          await v2Container.read(expenseControllerProvider).deleteExpense(
                'exp_parity_1',
                visibility: ExpenseVisibility.shared,
              );
        });

        // Execute v3 edit & delete through the real UI widgets!
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _wrapV3App(
            overrides: v3Harness.overrides(v3Enabled: true),
            home: spendSheetHost('exp_parity_1'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditSpendSheet.amountCategoryButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3Keypad.backspaceKey));
        await tester.tap(find.byKey(V3Keypad.backspaceKey));
        await tester.tap(find.byKey(V3Keypad.backspaceKey));
        await _tapKeypadDigits(tester, const <int>[7, 5, 0]);
        await tester.tap(find.byKey(V3EditSpendSheet.amountDoneButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditSpendSheet.paymentChipKey('upi')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3ItemSheet.saveKey));
        await _pumpDbAndUi(tester);

        final delBtn = find.byKey(V3SpendSheet.deleteButtonKey);
        // The centred Delete link (V3.13f) sits under the "Saved changes"
        // toast; let it go first (3.2 s). Save landed on the view, so the
        // pencil opens the form with Delete at its end (change 34).
        await tester.pump(const Duration(milliseconds: 3300));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
        await tester.pumpAndSettle();
        await tester.ensureVisible(delBtn);
        await tester.pumpAndSettle();
        await tester.tap(delBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3DeleteSpendSheet.deleteButtonKey));
        await _pumpDbAndUi(tester);
        await tester.pump(const Duration(milliseconds: 3300));
        await _pumpDbAndUi(tester);

        final (
          v2Outbox,
          v3Outbox,
          v2EditPayload,
          v3EditPayload,
          v2DelPayload,
          v3DelPayload,
          v3Tombstoned,
          v3EntityType,
          v2EntityType,
        ) = (await tester.runAsync(() async {
          final v2Out = await v2Harness.getOutboxEvents();
          final v3Out = await v3Harness.getOutboxEvents();
          final p2Edit = await v2Harness.decryptOutboxPayload(v2Out[0]);
          final p3Edit = await v3Harness.decryptOutboxPayload(v3Out[0]);
          final p2Del = await v2Harness.decryptOutboxPayload(v2Out[1]);
          final p3Del = await v3Harness.decryptOutboxPayload(v3Out[1]);
          final tomb = await v3Harness.db.isTombstoned('exp_parity_1');
          final t3 = (await v3Harness.db.getTombstone('exp_parity_1'))?.entityType;
          final t2 = (await v2Harness.db.getTombstone('exp_parity_1'))?.entityType;
          return (
            v2Out,
            v3Out,
            p2Edit,
            p3Edit,
            p2Del,
            p3Del,
            tomb,
            t3,
            t2,
          );
        }))!;
        expect(v3Outbox.map((e) => e.eventType).toList(), <String>[
          'expense_updated',
          'expense_deleted',
        ]);
        expect(
          v3Outbox.map((e) => e.eventType).toList(),
          equals(v2Outbox.map((e) => e.eventType).toList()),
        );
        expect(v3EditPayload, equals(v2EditPayload));
        expect(v3DelPayload, equals(v2DelPayload));
        expect(v3Tombstoned, isTrue);
        expect(v3EntityType, v2EntityType);
      });
    });
  });

  group('V3.2i — Two-device in-memory relay sync (partner sees edit & delete)', () {
    testWidgets('partner receives encrypted edit and delete over in-memory relay with notification and tombstone',
        (tester) async {
      await withClock(Clock.fixed(DateTime.utc(2026, 10, 21, 13, 0)), () async {
        final sharedCrypto = SodiumCryptoService();
        final sharedHomeKey = sharedCrypto.generateHomeKey();
        final initialSpend = LocalExpense(
          id: 's35',
          homeId: 'home_two_phones',
          title: 'Toit',
          amount: 620.0,
          currency: 'INR',
          paidBy: 'user_saba',
          splitRatio: 0.5,
          expenseDate: DateTime.utc(2026, 10, 20, 16, 10),
          category: 'Eating out • Friday drinks with Ria',
          paymentMethod: 'card',
          isTransfer: false,
          createdAt: DateTime.utc(2026, 10, 20, 16, 10),
        );

        final sabaPhone = (await tester.runAsync(
          () => _DeviceHarness.create(
            homeId: 'home_two_phones',
            sharedCrypto: sharedCrypto,
            sharedHomeKey: sharedHomeKey,
            viewer: const CoveUser(
              id: 'user_saba',
              email: 'saba@cove.app',
              displayName: 'Saba',
            ),
            partner: const CoveUser(
              id: 'user_ancy',
              email: 'ancy@cove.app',
              displayName: 'Ancy',
            ),
            seedExpenses: <LocalExpense>[initialSpend],
          ),
        ))!;

        final ancyPhone = (await tester.runAsync(
          () => _DeviceHarness.create(
            homeId: 'home_two_phones',
            sharedCrypto: sharedCrypto,
            sharedHomeKey: sharedHomeKey,
            viewer: const CoveUser(
              id: 'user_ancy',
              email: 'ancy@cove.app',
              displayName: 'Ancy',
            ),
            partner: const CoveUser(
              id: 'user_saba',
              email: 'saba@cove.app',
              displayName: 'Saba',
            ),
            seedExpenses: <LocalExpense>[initialSpend],
          ),
        ))!;
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(() async {
            await sabaPhone.dispose();
            await ancyPhone.dispose();
          });
        });

        final ancyContainer = ProviderContainer(
          overrides: ancyPhone.overrides(),
        );
        addTearDown(ancyContainer.dispose);
        // Prime Ancy's reactive StreamProvider so initial value settles.
        final ancySub = ancyContainer.listen(
          v3AllDayToDaySpendsProvider,
          (_, _) {},
        );
        addTearDown(ancySub.close);
        await tester.pump(const Duration(milliseconds: 20));
        expect(ancyContainer.read(v3AllDayToDaySpendsProvider), hasLength(1));

        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _wrapV3App(
            overrides: sabaPhone.overrides(),
            home: spendSheetHost('s35'),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Saba edits Toit (`₹620 -> ₹940`, category `Groceries`, note `Dinner together`).
        await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('Ancy will see this change'), findsOneWidget);

        await tester.tap(find.byKey(V3EditSpendSheet.amountCategoryButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3Keypad.backspaceKey));
        await tester.tap(find.byKey(V3Keypad.backspaceKey));
        await tester.tap(find.byKey(V3Keypad.backspaceKey));
        await _tapKeypadDigits(tester, const <int>[9, 4, 0]);
        await tester.tap(
          find.byKey(V3EditSpendSheet.categoryChipKey('Groceries')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditSpendSheet.amountDoneButtonKey));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3EditSpendSheet.noteRowKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3EditSpendNoteSheet.noteFieldKey),
          'Dinner together',
        );
        await tester.tap(find.byKey(V3EditSpendNoteSheet.doneButtonKey));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3ItemSheet.saveKey));
        await _pumpDbAndUi(tester);

        // Relay Saba's outbox event to Ancy's phone!
        final relayedEdits = await tester.runAsync(
          () => sabaPhone.relayNewOutboxTo(ancyPhone),
        );
        expect(relayedEdits, 1);
        await _pumpDbAndUi(tester);

        final ancySpendsAfterEdit =
            ancyContainer.read(v3AllDayToDaySpendsProvider);
        expect(ancySpendsAfterEdit, hasLength(1));
        expect(ancySpendsAfterEdit.single.id, 's35');
        expect(ancySpendsAfterEdit.single.amount, 940.0);
        expect(
          resolveSpendCategoryLabel(ancySpendsAfterEdit.single.category),
          'Groceries',
        );
        expect(
          extractExpenseNotes(ancySpendsAfterEdit.single.category),
          'Dinner together',
        );
        expect(ancyPhone.receivedPartnerNotifications, hasLength(1));
        expect(
          ancyPhone.receivedPartnerNotifications.single.eventType,
          'expense_updated',
        );
        expect(
          ancyPhone.receivedPartnerNotifications.single.module,
          NotificationModule.expenses,
        );

        // 2. Saba deletes Toit and lets the 3.2s Undo window finish -> Ancy sees deletion & tombstone!
        final delBtn = find.byKey(V3SpendSheet.deleteButtonKey);
        // The centred Delete link (V3.13f) sits under the "Saved changes"
        // toast; let it go first (3.2 s). Save landed on the view, so the
        // pencil opens the form with Delete at its end (change 34).
        await tester.pump(const Duration(milliseconds: 3300));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
        await tester.pumpAndSettle();
        await tester.ensureVisible(delBtn);
        await tester.pumpAndSettle();
        await tester.tap(delBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3DeleteSpendSheet.deleteButtonKey));
        await _pumpDbAndUi(tester);
        await tester.pump(const Duration(milliseconds: 3300));
        await _pumpDbAndUi(tester);

        final (relayedDeletes, ancyTombstoned) =
            (await tester.runAsync(() async {
          final r = await sabaPhone.relayNewOutboxTo(ancyPhone);
          final tomb = await ancyPhone.db.isTombstoned('s35');
          return (r, tomb);
        }))!;
        expect(relayedDeletes, 1);
        await tester.pump(const Duration(milliseconds: 20));

        expect(ancyContainer.read(v3AllDayToDaySpendsProvider), isEmpty);
        expect(ancyTombstoned, isTrue);
      });
    });
  });
}

LocalExpense toitCopy(LocalExpense base, {required double splitRatio}) {
  return LocalExpense(
    id: base.id,
    homeId: base.homeId,
    title: base.title,
    amount: base.amount,
    currency: base.currency,
    paidBy: base.paidBy,
    splitRatio: splitRatio,
    expenseDate: base.expenseDate,
    category: base.category,
    paymentMethod: base.paymentMethod,
    isTransfer: base.isTransfer,
    createdAt: base.createdAt,
  );
}

/// Narrows [f] to what the item sheet draws (the page stays drawn behind).
Finder _inSheet(Finder f) =>
    find.descendant(of: find.byKey(V3ItemSheet.sheetKey), matching: f);
