import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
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
/// retains every encrypted outbox event for exact assertions.
class _OfflineSyncEngine extends SyncEngineImpl {
  _OfflineSyncEngine({
    required super.eventStore,
    required super.localStateStore,
    required super.encryptionService,
    required super.keyStore,
  });

  @override
  Future<void> start({String? activeHomeId, List<int>? activeHomeKey}) async {}

  @override
  Future<void> flushOutbox() async {}
}

class _RealDbHarness {
  final AppDatabase db;
  final SodiumCryptoService crypto;
  final Uint8List homeKey;
  final _OfflineSyncEngine engine;
  final ValueNotifier<List<LocalExpense>> expensesNotifier;
  final String homeId;
  final CoveUser viewer;
  final CoveUser? partner;
  final DateTime fixedNow;

  _RealDbHarness._({
    required this.db,
    required this.crypto,
    required this.homeKey,
    required this.engine,
    required this.expensesNotifier,
    required this.homeId,
    required this.viewer,
    required this.partner,
    required this.fixedNow,
  });

  static Future<_RealDbHarness> create({
    String homeId = 'home_v3_step2',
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
    DateTime? fixedNow,
    double? monthlyBudget = 50000.0,
    List<LocalExpense> seedExpenses = const <LocalExpense>[],
  }) async {
    final now = fixedNow ?? DateTime(2026, 10, 21, 18, 30);
    final db = AppDatabase(NativeDatabase.memory());
    final crypto = SodiumCryptoService();
    final homeKey = crypto.generateHomeKey();
    final keyStore = _InMemoryHomeKeyStore();
    await keyStore.saveKey(homeId, homeKey);

    await db.into(db.localHomes).insert(
          LocalHomesCompanion.insert(
            id: homeId,
            name: 'Home',
            currency: const Value('INR'),
            monthlyBudget: Value(monthlyBudget),
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: viewer.id,
          ),
        );

    for (final exp in seedExpenses) {
      await db.into(db.localExpenses).insert(exp);
    }

    final localStore = LocalStateStoreImpl(db);
    final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
    final engine = _OfflineSyncEngine(
      eventStore: eventStore,
      localStateStore: localStore,
      encryptionService: crypto,
      keyStore: keyStore,
    );

    final initialExpenses = await db.getExpenses(
      homeId,
      currentUserId: viewer.id,
    );
    final expensesNotifier = ValueNotifier<List<LocalExpense>>(initialExpenses);

    return _RealDbHarness._(
      db: db,
      crypto: crypto,
      homeKey: homeKey,
      engine: engine,
      expensesNotifier: expensesNotifier,
      homeId: homeId,
      viewer: viewer,
      partner: partner,
      fixedNow: now,
    );
  }

  Future<void> reloadExpenses() async {
    expensesNotifier.value = await db.getExpenses(
      homeId,
      currentUserId: viewer.id,
    );
  }

  Future<Map<String, dynamic>> decryptOutboxPayload(LocalOutboxEvent row) async {
    final encrypted = crypto.deserializeFromTransportString(
      row.encryptedPayload,
    );
    final plaintext = await crypto.decrypt(
      payload: encrypted,
      homeKey: homeKey,
    );
    return jsonDecode(plaintext) as Map<String, dynamic>;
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
            createdBy: viewer.id,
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
      homeTimeZoneOffsetProvider.overrideWithValue(Duration.zero),
      activeHomeBudgetMonthsProvider.overrideWithValue(
        const AsyncData<List<LocalBudgetMonth>>(<LocalBudgetMonth>[]),
      ),
      activeHomeIncomesProvider.overrideWithValue(
        const AsyncData<List<LocalIncome>>(<LocalIncome>[]),
      ),
      activeHomeIncomeAmountsProvider.overrideWithValue(
        const AsyncData<List<LocalIncomeAmount>>(<LocalIncomeAmount>[]),
      ),
      activeHomeIncomeReceiptsProvider.overrideWithValue(
        const AsyncData<List<LocalIncomeReceipt>>(<LocalIncomeReceipt>[]),
      ),
      activeHomePayAllocationsProvider.overrideWithValue(
        const AsyncData<List<LocalPayAllocation>>(<LocalPayAllocation>[]),
      ),
      activeHomeMoneyDateMarksProvider.overrideWithValue(
        const AsyncData<List<LocalMoneyDateMark>>(<LocalMoneyDateMark>[]),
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
        await engine.dispatchLocalEvent(
          eventType: eventType,
          payload: payload,
          homeId: targetHomeId ?? homeId,
        );
        await reloadExpenses();
      }),
      activeHomeExpensesProvider.overrideWith((ref) {
        final controller = StreamController<List<LocalExpense>>();
        controller.add(expensesNotifier.value);
        void listener() {
          if (!controller.isClosed) {
            controller.add(expensesNotifier.value);
          }
        }

        expensesNotifier.addListener(listener);
        ref.onDispose(() {
          expensesNotifier.removeListener(listener);
          controller.close();
        });
        return controller.stream;
      }),
      activeHomeOutboxProvider.overrideWith(
        (ref) => Stream<List<LocalOutboxEvent>>.value(const <LocalOutboxEvent>[]),
      ),
    ];
  }

  Future<void> dispose() async {
    expensesNotifier.dispose();
    await db.close();
  }
}

Widget _step2TestApp({
  required List<Override> overrides,
  required Widget child,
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
          child: V3ToastHost(child: inner!),
        );
      },
      home: Scaffold(
        backgroundColor: V3Colors.bg,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: child,
        ),
      ),
    ),
  );
}

Future<void> _tapDigits(WidgetTester tester, List<int> digits) async {
  for (final digit in digits) {
    await tester.tap(find.byKey(V3Keypad.digitKey(digit)));
    await tester.pump();
  }
}

Future<void> _selectStep1Category(WidgetTester tester, String label) async {
  final chipFinder = find.byKey(V3AddSpendStep1Sheet.categoryChipKey(label));
  await tester.ensureVisible(chipFinder);
  await tester.pumpAndSettle();
  await tester.tap(chipFinder);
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

  group('V3.2e — Pure Step 2, When, and Note helpers', () {
    test('computeV3SpendWhoseSubline formats Indian amounts and real partner names', () {
      expect(
        computeV3SpendWhoseSubline(
          whose: V3SpendWhose.both,
          amount: 842,
          partnerName: 'Ancy',
        ),
        'Split evenly, ₹421 each.',
      );
      expect(
        computeV3SpendWhoseSubline(
          whose: V3SpendWhose.both,
          amount: 2491,
          partnerName: 'Ancy',
        ),
        'Split evenly, ₹1,245.50 each.',
      );
      expect(
        computeV3SpendWhoseSubline(
          whose: V3SpendWhose.you,
          amount: 2491,
          partnerName: 'Ancy',
        ),
        'Counts as yours.',
      );
      expect(
        computeV3SpendWhoseSubline(
          whose: V3SpendWhose.partner,
          amount: 2491,
          partnerName: 'Ancy',
        ),
        'Counts as Ancy’s.',
      );
      expect(
        computeV3SpendWhoseSubline(
          whose: V3SpendWhose.partner,
          amount: 500,
          partnerName: 'Rohan',
        ),
        'Counts as Rohan’s.',
      );
    });

    test('clampV3SpendDateToPastOrToday and formatV3SpendWhenRow enforce past/today rules', () {
      final now = DateTime(2026, 10, 21, 18, 30);

      // Future day is clamped back to today.
      expect(
        clampV3SpendDateToPastOrToday(DateTime(2026, 10, 25, 9, 0), now: now),
        DateTime(2026, 10, 21, 18, 30),
      );
      // Past day is preserved verbatim.
      expect(
        clampV3SpendDateToPastOrToday(DateTime(2026, 9, 15, 8, 5), now: now),
        DateTime(2026, 9, 15, 8, 5),
      );

      expect(
        formatV3SpendWhenRow(DateTime(2026, 10, 21, 18, 30), now: now),
        'Today, 6:30 PM',
      );
      expect(
        formatV3SpendWhenRow(DateTime(2026, 10, 20, 21, 40), now: now),
        'Yesterday, 9:40 PM',
      );
      expect(
        formatV3SpendWhenRow(DateTime(2026, 10, 15, 14, 14), now: now),
        'Thu 15 Oct, 2:14 PM',
      );
      expect(
        formatV3SpendWhenRow(DateTime(2025, 12, 31, 23, 15), now: now),
        'Wed 31 Dec 2025, 11:15 PM',
      );

      final defaultWeek = buildV3WhenPickerWeekDays(
        today: now,
        selectedDay: DateTime(2026, 10, 20),
      );
      expect(defaultWeek.length, 7);
      expect(defaultWeek.first, DateTime(2026, 10, 15));
      expect(defaultWeek.last, DateTime(2026, 10, 21));

      final olderWeek = buildV3WhenPickerWeekDays(
        today: now,
        selectedDay: DateTime(2026, 9, 10),
      );
      expect(olderWeek.length, 7);
      expect(olderWeek.first, DateTime(2026, 9, 4));
      expect(olderWeek.last, DateTime(2026, 9, 10));
    });

    test('recentCategorySpendNotes deduplicates by normalized title and skips bare category names', () {
      final fixture = V3SpendFixtures.today();
      final notes = recentCategorySpendNotes(
        category: 'Groceries',
        expenses: <LocalExpense>[
          LocalExpense(
            id: 'bare_cat',
            homeId: V3SpendFixture.homeId,
            title: 'Groceries',
            amount: 300,
            currency: 'INR',
            paidBy: V3SpendFixture.viewerUserId,
            splitRatio: 0.5,
            expenseDate: DateTime(2026, 10, 21, 15, 30),
            category: 'Groceries',
            isTransfer: false,
            createdAt: DateTime(2026, 10, 21, 15, 30),
          ),
          LocalExpense(
            id: 'dup_namdharis_upper',
            homeId: V3SpendFixture.homeId,
            title: 'Namdhari’s',
            amount: 842,
            currency: 'INR',
            paidBy: V3SpendFixture.viewerUserId,
            splitRatio: 0.5,
            expenseDate: DateTime(2026, 10, 21, 15, 20),
            category: 'Groceries',
            isTransfer: false,
            createdAt: DateTime(2026, 10, 21, 15, 20),
          ),
          LocalExpense(
            id: 'dup_namdharis_plain',
            homeId: V3SpendFixture.homeId,
            title: "  namdhari's  ",
            amount: 510,
            currency: 'INR',
            paidBy: V3SpendFixture.viewerUserId,
            splitRatio: 0.5,
            expenseDate: DateTime(2026, 10, 21, 15, 10),
            category: 'Groceries',
            isTransfer: false,
            createdAt: DateTime(2026, 10, 21, 15, 10),
          ),
          ...fixture.expenses,
        ],
      );

      expect(notes, isNotEmpty);
      expect(notes.length, lessThanOrEqualTo(4));
      expect(notes.first, 'Namdhari’s');
      expect(notes, isNot(contains("namdhari's")));
      expect(notes, isNot(contains('Groceries')));
    });

    test('formatExpensePaymentMethod supports bank_transfer cleanly', () {
      expect(formatExpensePaymentMethod('upi'), 'UPI');
      expect(formatExpensePaymentMethod('card'), 'Card');
      expect(formatExpensePaymentMethod('cash'), 'Cash');
      expect(formatExpensePaymentMethod('bank_transfer'), 'Bank transfer');
    });
  });

  group('V3.2e — Real SQLite + Outbox + Activity parity with v2', () {
    testWidgets(
      'Save spend writes 1 LocalExpense, 1 encrypted expense_logged outbox event, and 1 activity row identical to v2',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fixedNow = DateTime(2026, 10, 21, 18, 30);
        await withClock(Clock.fixed(fixedNow), () async {
          final v3Harness = await tester.runAsync(
            () => _RealDbHarness.create(fixedNow: fixedNow),
          );
          final v2Harness = await tester.runAsync(
            () => _RealDbHarness.create(
              homeId: 'home_v2_parity',
              fixedNow: fixedNow,
            ),
          );
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox());
            await tester.runAsync(() async {
              await v3Harness!.dispose();
              await v2Harness!.dispose();
            });
          });

          // Log reference expense directly through v2 ExpenseController.logExpense.
          final v2Container = ProviderContainer(
            overrides: v2Harness!.overrides(v3Enabled: false),
          );
          addTearDown(v2Container.dispose);
          await tester.runAsync(() async {
            await v2Container.read(expenseControllerProvider).logExpense(
                  title: 'Namdhari’s',
                  amount: 842,
                  currency: 'INR',
                  expenseDate: fixedNow,
                  paidBy: 'user_saba',
                  category: 'Groceries',
                  paymentMethod: 'upi',
                  visibility: ExpenseVisibility.shared,
                );
          });

          String? closedWithId;
          await tester.pumpWidget(
            _step2TestApp(
              overrides: v3Harness!.overrides(),
              child: V3AddSpendStep2Sheet(
                step1Draft: const V3SpendStep1Draft(
                  rawAmount: '842',
                  amount: 842,
                  category: 'Groceries',
                ),
                initialStep2Draft: const V3SpendStep2Draft(
                  note: 'Namdhari’s',
                ),
                onClose: (id) => closedWithId = id,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('₹842 on Groceries'), findsOneWidget);
          expect(find.text('Split evenly, ₹421 each.'), findsOneWidget);

          await tester.tap(find.byKey(V3AddSpendStep2Sheet.saveButtonKey));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));

          expect(closedWithId, isNotNull);

          final (
            v3Expenses,
            v3Outbox,
            v3Activity,
            v2Expenses,
            v2Outbox,
            v2Activity,
            v3Payload,
            v2Payload,
          ) = await tester.runAsync(() async {
            final v3Exp = await v3Harness.db.select(v3Harness.db.localExpenses).get();
            final v3Out =
                await v3Harness.db.select(v3Harness.db.localOutboxEvents).get();
            final v3Act =
                await v3Harness.db.select(v3Harness.db.localActivityEvents).get();

            final v2Exp = await v2Harness.db.select(v2Harness.db.localExpenses).get();
            final v2Out =
                await v2Harness.db.select(v2Harness.db.localOutboxEvents).get();
            final v2Act =
                await v2Harness.db.select(v2Harness.db.localActivityEvents).get();

            final p3 = await v3Harness.decryptOutboxPayload(v3Out.single);
            final p2 = await v2Harness.decryptOutboxPayload(v2Out.single);
            return (v3Exp, v3Out, v3Act, v2Exp, v2Out, v2Act, p3, p2);
          }) as (
            List<LocalExpense>,
            List<LocalOutboxEvent>,
            List<LocalActivityEvent>,
            List<LocalExpense>,
            List<LocalOutboxEvent>,
            List<LocalActivityEvent>,
            Map<String, dynamic>,
            Map<String, dynamic>,
          );

          // Exact 1-row counts matching v2.
          expect(v3Expenses.length, 1);
          expect(v3Outbox.length, 1);
          expect(v3Activity.length, 1);
          expect(v3Expenses.length, v2Expenses.length);
          expect(v3Outbox.length, v2Outbox.length);
          expect(v3Activity.length, v2Activity.length);

          expect(v3Outbox.single.eventType, 'expense_logged');
          expect(v3Activity.single.eventType, 'expense_logged');

          // Identical outbox payload keys and values (aside from UUID & home_id).
          expect(v3Payload.keys.toSet(), v2Payload.keys.toSet());
          expect(v3Payload['title'], 'Namdhari’s');
          expect(v3Payload['amount'], 842.0);
          expect(v3Payload['currency'], 'INR');
          expect(v3Payload['paid_by'], 'user_saba');
          expect(v3Payload['split_ratio'], 0.5);
          expect(v3Payload['category'], 'Groceries');
          expect(v3Payload['payment_method'], 'upi');
          expect(v3Payload['visibility'], 'shared');
          expect(v3Payload['is_transfer'], isFalse);

          // Toast appears for 3.2s with Undo and dismisses after 3.2s.
          expect(find.text('Saved ₹842 on Groceries'), findsOneWidget);
          expect(find.text('Undo'), findsOneWidget);
          await tester.pump(const Duration(milliseconds: 3000));
          expect(find.text('Saved ₹842 on Groceries'), findsOneWidget);
          await tester.pump(const Duration(milliseconds: 250));
          await tester.pumpAndSettle();
          expect(find.text('Saved ₹842 on Groceries'), findsNothing);
        });
      },
    );

    testWidgets(
      'Each WHOSE choice (Both, You, custom partner name, and solo home) and each PAID WITH method writes expected values',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fixedNow = DateTime(2026, 10, 21, 14, 14);
        await withClock(Clock.fixed(fixedNow), () async {
          final harness = await tester.runAsync(
            () => _RealDbHarness.create(
              viewer: const CoveUser(
                id: 'user_meera',
                email: 'meera@cove.app',
                displayName: 'Meera',
              ),
              partner: const CoveUser(
                id: 'user_rohan',
                email: 'rohan@cove.app',
                displayName: 'Rohan',
              ),
              fixedNow: fixedNow,
            ),
          );
          final soloHarness = await tester.runAsync(
            () => _RealDbHarness.create(
              homeId: 'home_solo',
              partner: null,
              fixedNow: fixedNow,
            ),
          );
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox());
            await tester.runAsync(() async {
              await harness!.dispose();
              await soloHarness!.dispose();
            });
          });

          Future<LocalExpense> renderAndSave({
            required V3SpendWhose whose,
            required V3SpendPaymentMethod method,
            required String expectedSubline,
          }) async {
            String? savedId;
            await tester.pumpWidget(
              _step2TestApp(
                overrides: harness!.overrides(),
                child: V3AddSpendStep2Sheet(
                  key: UniqueKey(),
                  step1Draft: const V3SpendStep1Draft(
                    rawAmount: '2491',
                    amount: 2491,
                    category: 'Gifts',
                  ),
                  onClose: (id) => savedId = id,
                ),
              ),
            );
            await tester.pumpAndSettle();

            // Real partner name ('Rohan', never hardcoded 'Ancy') and plain 'Card' (no '4521').
            expect(find.text('Rohan'), findsOneWidget);
            expect(find.text('Ancy'), findsNothing);
            expect(find.text('Card'), findsOneWidget);
            expect(find.textContaining('4521'), findsNothing);
            expect(find.byType(V3AvatarStack), findsNWidgets(3));

            await tester.tap(find.byKey(V3AddSpendStep2Sheet.whoseChipKey(whose)));
            await tester.pump();
            expect(find.text(expectedSubline), findsOneWidget);

            await tester.tap(
              find.byKey(V3AddSpendStep2Sheet.paymentChipKey(method)),
            );
            await tester.pump();

            await tester.runAsync(() async {
              final btn = tester.widget<V3Button>(
                find.byKey(V3AddSpendStep2Sheet.saveButtonKey),
              );
              btn.onPressed!();
              await Future<void>.delayed(const Duration(milliseconds: 40));
            });
            await tester.pump(const Duration(seconds: 4));

            final row = await tester.runAsync(
              () => (harness.db.select(harness.db.localExpenses)
                    ..where((t) => t.id.equals(savedId!)))
                  .getSingle(),
            );
            return row!;
          }

          // 1. Both + UPI
          final bothRow = await renderAndSave(
            whose: V3SpendWhose.both,
            method: V3SpendPaymentMethod.upi,
            expectedSubline: 'Split evenly, ₹1,245.50 each.',
          );
          expect(bothRow.paidBy, 'user_meera');
          expect(bothRow.splitRatio, 0.5);
          expect(bothRow.paymentMethod, 'upi');
          expect(bothRow.title, 'Gifts'); // Empty note falls back to category!
          expect(bothRow.category, 'Gifts');

          // 2. You + Card
          final youRow = await renderAndSave(
            whose: V3SpendWhose.you,
            method: V3SpendPaymentMethod.card,
            expectedSubline: 'Counts as yours.',
          );
          expect(youRow.paidBy, 'user_meera');
          expect(youRow.splitRatio, 0.0);
          expect(youRow.paymentMethod, 'card');

          // 3. Partner (Rohan) + Cash
          final partnerRow = await renderAndSave(
            whose: V3SpendWhose.partner,
            method: V3SpendPaymentMethod.cash,
            expectedSubline: 'Counts as Rohan’s.',
          );
          expect(partnerRow.paidBy, 'user_rohan');
          expect(partnerRow.splitRatio, 0.0);
          expect(partnerRow.paymentMethod, 'cash');

          // 4. Bank transfer
          final bankRow = await renderAndSave(
            whose: V3SpendWhose.you,
            method: V3SpendPaymentMethod.bankTransfer,
            expectedSubline: 'Counts as yours.',
          );
          expect(bankRow.paymentMethod, 'bank_transfer');

          // 5. Solo home defaults to You and hides Both/Partner chips.
          await tester.pumpWidget(
            _step2TestApp(
              overrides: soloHarness!.overrides(),
              child: const V3AddSpendStep2Sheet(
                step1Draft: V3SpendStep1Draft(
                  rawAmount: '500',
                  amount: 500,
                  category: 'Groceries',
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(V3AddSpendStep2Sheet.whoseChipKey(V3SpendWhose.both)),
            findsNothing,
          );
          expect(
            find.byKey(V3AddSpendStep2Sheet.whoseChipKey(V3SpendWhose.partner)),
            findsNothing,
          );
          expect(
            find.byKey(V3AddSpendStep2Sheet.whoseChipKey(V3SpendWhose.you)),
            findsOneWidget,
          );
          expect(find.text('Counts as yours.'), findsOneWidget);
        });
      },
    );

    testWidgets(
      'Undo removes saved expense, records tombstone + expense_deleted outbox event, and saved spend appears in Add again',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fixedNow = DateTime(2026, 10, 21, 18, 30);
        await withClock(Clock.fixed(fixedNow), () async {
          final harness = await tester.runAsync(
            () => _RealDbHarness.create(fixedNow: fixedNow),
          );
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox());
            await tester.runAsync(() => harness!.dispose());
          });

          await tester.pumpWidget(
            ProviderScope(
              overrides: harness!.overrides(),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: CoveTheme.lightTheme.copyWith(
        scaffoldBackgroundColor: V3Colors.bg,
      ),
                builder: (context, inner) => V3ToastHost(child: inner!),
                home: Scaffold(
                  backgroundColor: V3Colors.bg,
                  body: Builder(
                    builder: (innerCtx) => Center(
                      child: V3Button.primary(
                        key: const ValueKey('open_add_picker'),
                        label: 'Open',
                        onPressed: () => V3AddFlow.show(innerCtx),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Open + picker -> Spend -> ₹1,180 on Gifts -> Next -> Add note -> Save spend.
          await tester.tap(find.byKey(const ValueKey('open_add_picker')));
          await tester.pumpAndSettle();
          expect(find.text('Add again'), findsNothing); // Empty initially

          await tester.tap(find.byKey(V3AddType.spend.tileKey));
          await tester.pumpAndSettle();
          await _tapDigits(tester, const <int>[1, 1, 8, 0]);
          await _selectStep1Category(tester, 'Gifts');
          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('₹1,180 on Gifts'), findsOneWidget);

          // Open Note sheet and enter "Blossom Book House".
          await tester.tap(find.byKey(V3AddSpendStep2Sheet.noteRowKey));
          await tester.pumpAndSettle();
          expect(find.text('Add a note'), findsOneWidget);
          await tester.enterText(
            find.byKey(V3SpendNoteSheet.textFieldKey),
            'Blossom Book House',
          );
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          expect(find.text('Blossom Book House'), findsOneWidget);

          // Save spend.
          await tester.tap(find.byKey(V3AddSpendStep2Sheet.saveButtonKey));
          await tester.pumpAndSettle();

          // Toast shows with Undo.
          expect(find.text('Saved ₹1,180 on Gifts'), findsOneWidget);

          // Open + picker right away: "Add again" now includes Blossom Book House!
          await tester.tap(find.byKey(const ValueKey('open_add_picker')));
          await tester.pumpAndSettle();
          expect(find.text('Add again'), findsOneWidget);
          expect(find.text('Blossom Book House'), findsOneWidget);
          expect(find.text('Last ₹1,180'), findsOneWidget);

          // Dismiss picker via barrier/grabber, then tap Undo on a second save to verify Undo.
          await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
          await tester.pump(const Duration(seconds: 4));
          await tester.pumpAndSettle();

          // Log a second spend and press Undo inside the 3.2s window.
          await tester.tap(find.byKey(const ValueKey('open_add_picker')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3AddType.spend.tileKey));
          await tester.pumpAndSettle();
          await _tapDigits(tester, const <int>[3, 2, 0]);
          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(V3AddSpendStep2Sheet.saveButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('Saved ₹320 on Groceries'), findsOneWidget);

          await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
          await tester.pumpAndSettle();
          await harness.reloadExpenses();
          await tester.pump(const Duration(seconds: 4));

          final (remaining, tombstones, outbox) = await tester.runAsync(() async {
            final exps = await harness.db.select(harness.db.localExpenses).get();
            final tombs =
                await harness.db.select(harness.db.localDeletedTombstones).get();
            final out =
                await harness.db.select(harness.db.localOutboxEvents).get();
            return (exps, tombs, out);
          }) as (
            List<LocalExpense>,
            List<LocalDeletedTombstone>,
            List<LocalOutboxEvent>,
          );

          expect(remaining.map((e) => e.title).toList(), ['Blossom Book House']);
          expect(tombstones.length, 1);
          expect(
            outbox.map((e) => e.eventType).toList(),
            ['expense_logged', 'expense_logged', 'expense_deleted'],
          );
        });
      },
    );
  });

  group('V3.2e — When picker, Note sheet, Same-spend guard, Back & Discard', () {
    testWidgets(
      'When picker supports Today, Yesterday, Now, time wheels, past calendar dates, and blocks future dates',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fixedNow = DateTime(2026, 10, 21, 14, 14);
        await withClock(Clock.fixed(fixedNow), () async {
          final harness = await tester.runAsync(
            () => _RealDbHarness.create(fixedNow: fixedNow),
          );
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox());
            await tester.runAsync(() => harness!.dispose());
          });

          String? savedId;
          await tester.pumpWidget(
            _step2TestApp(
              overrides: harness!.overrides(),
              child: V3AddSpendStep2Sheet(
                step1Draft: const V3SpendStep1Draft(
                  rawAmount: '640',
                  amount: 640,
                  category: 'Groceries',
                ),
                onClose: (id) => savedId = id,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Today, 2:14 PM'), findsOneWidget);

          // 1. Open When picker -> tap Yesterday (20 Oct) -> Done.
          await tester.tap(find.byKey(V3AddSpendStep2Sheet.whenRowKey));
          await tester.pumpAndSettle();
          expect(find.text('When was it?'), findsOneWidget);

          await tester.tap(
            find.byKey(V3SpendWhenPickerSheet.dayTileKey(DateTime(2026, 10, 20))),
          );
          await tester.pump();
          await tester.tap(find.byKey(V3SpendWhenPickerSheet.doneButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('Yesterday, 2:14 PM'), findsOneWidget);

          // 2. Re-open -> tap "Now" -> resets to Today, 2:14 PM; tap hour 6 & PM & minute 30.
          await tester.tap(find.byKey(V3AddSpendStep2Sheet.whenRowKey));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3SpendWhenPickerSheet.nowButtonKey));
          await tester.pumpAndSettle();

          // Move hour wheel to 6 (index 5) and minute wheel to 30 (index 30).
          final hourWheel = tester.widget<ListWheelScrollView>(
            find.byKey(V3SpendWhenPickerSheet.hourWheelKey),
          );
          (hourWheel.controller! as FixedExtentScrollController).jumpToItem(5);
          await tester.pumpAndSettle();

          final minuteWheel = tester.widget<ListWheelScrollView>(
            find.byKey(V3SpendWhenPickerSheet.minuteWheelKey),
          );
          (minuteWheel.controller! as FixedExtentScrollController)
              .jumpToItem(30);
          await tester.pumpAndSettle();

          // Open "Pick a date": Next month is disabled, future date 22 Oct is disabled!
          await tester.tap(find.byKey(V3SpendWhenPickerSheet.pickDateButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('October 2026'), findsOneWidget);

          final nextMonthBtn = tester.widget<InkWell>(
            find.byKey(V3SpendWhenPickerSheet.calendarNextMonthKey),
          );
          expect(nextMonthBtn.onTap, isNull);

          final futureCell = tester.widget<InkWell>(
            find.byKey(
              V3SpendWhenPickerSheet.calendarDayKey(DateTime(2026, 10, 22)),
            ),
          );
          expect(futureCell.onTap, isNull);

          // Navigate to September 2026 (past month) and pick 15 Sep 2026.
          await tester.tap(
            find.byKey(V3SpendWhenPickerSheet.calendarPrevMonthKey),
          );
          await tester.pumpAndSettle();
          expect(find.text('September 2026'), findsOneWidget);

          await tester.tap(
            find.byKey(
              V3SpendWhenPickerSheet.calendarDayKey(DateTime(2026, 9, 15)),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3SpendWhenPickerSheet.doneButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('Tue 15 Sep, 6:30 PM'), findsOneWidget);

          await tester.runAsync(() async {
            final btn = tester.widget<V3Button>(
              find.byKey(V3AddSpendStep2Sheet.saveButtonKey),
            );
            btn.onPressed!();
            await Future<void>.delayed(const Duration(milliseconds: 40));
          });
          await tester.pump(const Duration(seconds: 4));

          final saved = await tester.runAsync(
            () => (harness.db.select(harness.db.localExpenses)
                  ..where((t) => t.id.equals(savedId!)))
                .getSingle(),
          );
          expect(saved!.expenseDate, DateTime(2026, 9, 15, 18, 30));
        });
      },
    );

    testWidgets(
      'Same-spend guard shows ADDED ALREADY?, "Don’t add" skips save + navigates to Spends + shows toast, and "Add it again" saves',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fixedNow = DateTime(2026, 10, 21, 18, 30);
        await withClock(Clock.fixed(fixedNow), () async {
          final existingToday = LocalExpense(
            id: 'exp_existing_1',
            homeId: 'home_v3_step2',
            title: 'Diwali gifts for Amma, Appa',
            amount: 2491,
            currency: 'INR',
            paidBy: 'user_ancy',
            splitRatio: 0.0,
            expenseDate: DateTime.utc(2026, 10, 21, 18, 18),
            category: 'Gifts',
            paymentMethod: 'upi',
            isTransfer: false,
            createdAt: DateTime.utc(2026, 10, 21, 18, 18),
          );

          final harness = await tester.runAsync(
            () => _RealDbHarness.create(
              fixedNow: fixedNow,
              seedExpenses: <LocalExpense>[existingToday],
            ),
          );
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox());
            await tester.runAsync(() => harness!.dispose());
          });

          var navigatedToSpendsCount = 0;
          await tester.pumpWidget(
            ProviderScope(
              overrides: harness!.overrides(),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: CoveTheme.lightTheme.copyWith(
        scaffoldBackgroundColor: V3Colors.bg,
      ),
                builder: (context, inner) => V3ToastHost(child: inner!),
                home: Scaffold(
                  backgroundColor: V3Colors.bg,
                  body: Builder(
                    builder: (innerCtx) => Center(
                      child: V3Button.primary(
                        key: const ValueKey('open_spend_flow'),
                        label: 'Open',
                        onPressed: () => V3AddFlow.show(
                          innerCtx,
                          initialType: V3AddType.spend,
                          onNavigateToSpends: () => navigatedToSpendsCount += 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Case A: "Don’t add" -> does NOT write, navigates to Spends, shows toast.
          await tester.tap(find.byKey(const ValueKey('open_spend_flow')));
          await tester.pumpAndSettle();
          await _tapDigits(tester, const <int>[2, 4, 9, 1]);
          await _selectStep1Category(tester, 'Gifts');
          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pumpAndSettle();

          // Pick RECENT chip "Diwali gifts for Amma, Appa" from Note sheet.
          await tester.tap(find.byKey(V3AddSpendStep2Sheet.noteRowKey));
          await tester.pumpAndSettle();
          expect(
            find.byKey(
              V3SpendNoteSheet.recentChipKey('Diwali gifts for Amma, Appa'),
            ),
            findsOneWidget,
          );
          await tester.tap(
            find.byKey(
              V3SpendNoteSheet.recentChipKey('Diwali gifts for Amma, Appa'),
            ),
          );
          await tester.pumpAndSettle();

          // Press Save spend -> guard triggers!
          await tester.tap(find.byKey(V3AddSpendStep2Sheet.saveButtonKey));
          await tester.pumpAndSettle();

          expect(find.text('ADDED ALREADY?'), findsOneWidget);
          expect(find.text('Ancy added this today'), findsOneWidget);
          expect(find.text('Add it again'), findsOneWidget);
          expect(find.text('Don’t add'), findsOneWidget);

          await tester.tap(find.byKey(V3SameSpendSheet.dontAddButtonKey));
          await tester.pumpAndSettle();

          expect(navigatedToSpendsCount, 1);
          expect(find.text('Not added. The first one stays.'), findsOneWidget);

          final afterDontAddCount = await tester.runAsync(
            () async =>
                (await harness.db.select(harness.db.localExpenses).get()).length,
          );
          final afterDontAddOutbox = await tester.runAsync(
            () async => (await harness.db.select(harness.db.localOutboxEvents).get())
                .length,
          );
          expect(afterDontAddCount, 1);
          expect(afterDontAddOutbox, 0);

          await tester.pump(const Duration(seconds: 4));
          await tester.pumpAndSettle();

          // Case B: "Add it again" -> saves second expense + outbox event.
          await tester.tap(find.byKey(const ValueKey('open_spend_flow')));
          await tester.pumpAndSettle();
          await _tapDigits(tester, const <int>[2, 4, 9, 1]);
          await _selectStep1Category(tester, 'Gifts');
          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(V3AddSpendStep2Sheet.noteRowKey));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(
              V3SpendNoteSheet.recentChipKey('Diwali gifts for Amma, Appa'),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(V3AddSpendStep2Sheet.saveButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('ADDED ALREADY?'), findsOneWidget);

          await tester.runAsync(() async {
            final addAgainBtn = tester.widget<V3Button>(
              find.byKey(V3SameSpendSheet.addAgainButtonKey),
            );
            addAgainBtn.onPressed!();
            await Future<void>.delayed(const Duration(milliseconds: 50));
          });
          await tester.pumpAndSettle();

          expect(find.text('Saved ₹2,491 on Gifts'), findsOneWidget);
          final (afterAddAgainCount, afterAddAgainOutbox) =
              await tester.runAsync(() async {
            final expLen =
                (await harness.db.select(harness.db.localExpenses).get()).length;
            final outLen =
                (await harness.db.select(harness.db.localOutboxEvents).get())
                    .length;
            return (expLen, outLen);
          }) as (int, int);
          expect(afterAddAgainCount, 2);
          expect(afterAddAgainOutbox, 1);

          await tester.pump(const Duration(seconds: 4));
        });
      },
    );

    testWidgets(
      'Back chevron preserves Step 2 selections across Step 1 round-trip, and closing Step 2 asks "Discard this?"',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fixture = V3SpendFixtures.today();
        await withClock(Clock.fixed(fixture.now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: fixture.providerOverrides(),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: CoveTheme.lightTheme.copyWith(
        scaffoldBackgroundColor: V3Colors.bg,
      ),
                home: Scaffold(
                  backgroundColor: V3Colors.bg,
                  body: Builder(
                    builder: (innerCtx) => Center(
                      child: V3Button.primary(
                        key: const ValueKey('open_flow'),
                        label: 'Open',
                        onPressed: () => V3AddFlow.show(
                          innerCtx,
                          initialType: V3AddType.spend,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const ValueKey('open_flow')));
          await tester.pumpAndSettle();
          await _tapDigits(tester, const <int>[2, 4, 9, 1]);
          await _selectStep1Category(tester, 'Gifts');
          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pumpAndSettle();

          // Customize Step 2: Ancy + Card + Note.
          await tester.tap(
            find.byKey(V3AddSpendStep2Sheet.whoseChipKey(V3SpendWhose.partner)),
          );
          await tester.tap(
            find.byKey(
              V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.card),
            ),
          );
          await tester.pump();
          expect(find.text('Counts as Ancy’s.'), findsOneWidget);

          // Step back to Step 1 and advance again -> Step 2 selections stay intact!
          await tester.tap(find.byKey(V3AddSheetFrame.backButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('New spend · 1/2'), findsOneWidget);
          expect(find.text('₹2,491'), findsOneWidget);

          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pumpAndSettle();
          expect(find.text('New spend · 2/2'), findsOneWidget);
          expect(find.text('Counts as Ancy’s.'), findsOneWidget);
          expect(
            tester
                .widget<V3Chip>(
                  find.byKey(
                    V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.card),
                  ),
                )
                .selected,
            isTrue,
          );

          // Grabber dismissal triggers "Discard this?".
          await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
          await tester.pumpAndSettle();
          expect(find.text('Discard this?'), findsOneWidget);

          await tester.tap(find.byKey(V3DiscardConfirmSheet.keepButtonKey));
          await tester.pumpAndSettle();
          expect(find.byType(V3AddSpendStep2Sheet), findsOneWidget);

          await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3DiscardConfirmSheet.discardButtonKey));
          await tester.pumpAndSettle();
          expect(find.byType(V3AddSpendStep2Sheet), findsNothing);
        });
      },
    );

    testWidgets(
      'Step 2, When picker, Note sheet, and Added already render without overflow and >= 44dp targets across 320/411/840 at 1.0x and 2.0x',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final fixture = V3SpendFixtures.today();

        for (final width in <double>[320, 411, 840]) {
          for (final scale in <double>[1.0, 2.0]) {
            await tester.binding.setSurfaceSize(Size(width, 960));

            await tester.pumpWidget(
              _step2TestApp(
                overrides: fixture.providerOverrides(),
                width: width,
                height: 960,
                textScale: scale,
                child: const V3AddSpendStep2Sheet(
                  step1Draft: V3SpendStep1Draft(
                    rawAmount: '2491',
                    amount: 2491,
                    category: 'Gifts',
                  ),
                  initialStep2Draft: V3SpendStep2Draft(
                    whose: V3SpendWhose.partner,
                    note: 'Diwali gifts for Amma, Appa',
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            for (final key in <Key>[
              V3AddSpendStep2Sheet.whoseChipKey(V3SpendWhose.both),
              V3AddSpendStep2Sheet.whoseChipKey(V3SpendWhose.you),
              V3AddSpendStep2Sheet.whoseChipKey(V3SpendWhose.partner),
              V3AddSpendStep2Sheet.paymentChipKey(V3SpendPaymentMethod.upi),
              V3AddSpendStep2Sheet.whenRowKey,
              V3AddSpendStep2Sheet.noteRowKey,
              V3AddSpendStep2Sheet.saveButtonKey,
            ]) {
              final size = tester.getSize(find.byKey(key));
              expect(size.width, greaterThanOrEqualTo(44.0));
              expect(size.height, greaterThanOrEqualTo(44.0));
            }

            await tester.pumpWidget(
              _step2TestApp(
                overrides: fixture.providerOverrides(),
                width: width,
                height: 960,
                textScale: scale,
                child: V3SpendWhenPickerSheet(
                  initialDateTime: fixture.now,
                  now: fixture.now,
                  onDone: (_) {},
                  onCancel: () {},
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final daySize = tester.getSize(
              find.byKey(V3SpendWhenPickerSheet.dayTileKey(fixture.now)),
            );
            expect(daySize.width, greaterThanOrEqualTo(44.0));
            expect(daySize.height, greaterThanOrEqualTo(44.0));

            await tester.pumpWidget(
              _step2TestApp(
                overrides: fixture.providerOverrides(),
                width: width,
                height: 960,
                textScale: scale,
                child: V3SpendNoteSheet(
                  initialNote: 'Namdhari’s',
                  category: 'Groceries',
                  autofocus: false,
                  onSubmit: (_) {},
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        }
      },
    );
  });
}
