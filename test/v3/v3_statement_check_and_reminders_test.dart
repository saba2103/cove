import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/core/widgets/cove_toggle_switch.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_detail_dispatcher.dart';
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/reminders/reminders_screen.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/providers/first_run_provider.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/commitments/commitment_fixtures.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import '../drift/generated/schema_v17.dart' as v17;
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

class _FixedShellFlag extends V3ShellFlagNotifier {
  final bool enabled;
  _FixedShellFlag([this.enabled = true]);

  @override
  bool build() => enabled;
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

class _FixedMonthlyBudget extends MonthlyBudgetNotifier {
  final double? initial;
  _FixedMonthlyBudget(this.initial);

  @override
  double? build() => initial;
}

class _FakeReminderNotifier extends ReminderNotifier {
  @override
  List<CheckinReminder> build() => const <CheckinReminder>[];
}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

class _RecordingNotificationSink implements LocalNotificationSink {
  final List<RenderedNotification> shown = <RenderedNotification>[];
  final List<({RenderedNotification notification, DateTime scheduledAt})>
      scheduled = <({RenderedNotification notification, DateTime scheduledAt})>[];
  final List<({int id, String? tag})> cancelled = <({int id, String? tag})>[];

  @override
  Future<void> show(RenderedNotification notification) async {
    shown.add(notification);
  }

  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async {
    scheduled.add((notification: notification, scheduledAt: scheduledAt));
  }

  @override
  Future<void> cancel({required int id, String? tag}) async {
    cancelled.add((id: id, tag: tag));
  }

  @override
  Future<void> cancelAll() async {
    scheduled.clear();
  }
}

class _LiveStatementEnv {
  final AppDatabase db;
  final V3AccountFixture seed;
  final _InMemoryHomeKeyStore keyStore;
  final SodiumCryptoService crypto;
  final SyncEngineImpl engine;

  _LiveStatementEnv({
    required this.db,
    required this.seed,
    required this.keyStore,
    required this.crypto,
    required this.engine,
  });

  List<Override> overrides({
    bool v3ShellEnabled = true,
    DateTime? nowOverride,
  }) {
    final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
    final stateStore = LocalStateStoreImpl(db);
    return <Override>[
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventStore),
      localStateStoreProvider.overrideWithValue(stateStore),
      syncEngineProvider.overrideWithValue(engine),
      v3ShellProvider.overrideWith(() => _FixedShellFlag(v3ShellEnabled)),
      for (final screen in CoveScreen.values)
        firstRunProvider(screen).overrideWithValue(FirstRunState.inUse),
      homeClockNowProvider.overrideWithValue(nowOverride ?? seed.now),
      homeTimeZoneOffsetProvider.overrideWithValue(null),
      activeHomeIdProvider.overrideWith(() => _FixedHomeId(seed.home.id)),
      activeHomeProvider.overrideWithValue(AsyncData<LocalHome?>(seed.home)),
      activeHomeHasPartnerProvider
          .overrideWith(() => _FixedHasPartner(seed.hasPartner)),
      authProvider.overrideWith(() => _FixedAuth(seed.authUser)),
      userProfileProvider
          .overrideWith(() => _FixedUserProfile(seed.base.viewerProfile)),
      partnerProfileProvider
          .overrideWith(() => _FixedPartnerProfile(seed.base.partnerProfile)),
      monthlyBudgetProvider
          .overrideWith(() => _FixedMonthlyBudget(seed.home.monthlyBudget)),
      v3HomeHeaderProvider.overrideWithValue(
        V3HomeHeaderData(
          viewer: seed.viewerAvatar,
          partner: seed.hasPartner ? seed.partnerAvatar : null,
          currentUserId: seed.authUser.id,
          partnerUserId:
              seed.hasPartner ? seed.base.partnerProfile.userId : null,
        ),
      ),
      pendingDeleteIdsProvider(PendingDeleteKind.account)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.expense)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.commitment)
          .overrideWithValue(const <String>{}),
      pendingDeleteIdsProvider(PendingDeleteKind.income)
          .overrideWithValue(const <String>{}),
      checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
      listControllerProvider.overrideWithValue(_NoopListController()),
    ];
  }

  Future<void> dispose() async {
    await db.close();
  }
}

Future<_LiveStatementEnv> _createLiveEnv(V3AccountFixture seed) async {
  final crypto = SodiumCryptoService();
  final keyStore = _InMemoryHomeKeyStore();
  final homeKey = crypto.generateHomeKey();
  await keyStore.saveKey(seed.home.id, homeKey);

  final db = AppDatabase(NativeDatabase.memory());
  await db.into(db.localHomes).insert(seed.home);
  for (final row in seed.base.budgetRows) {
    await db.into(db.localBudgetMonths).insert(row);
  }
  for (final acc in seed.accounts) {
    await db.into(db.localAccounts).insert(acc);
  }
  for (final sc in seed.statementChecks) {
    await db.into(db.localStatementChecks).insert(sc);
  }
  for (final exp in seed.expenses) {
    await db.into(db.localExpenses).insert(exp);
  }
  for (final sub in seed.subscriptions) {
    await db.into(db.localSubscriptions).insert(sub);
  }
  for (final pay in seed.payments) {
    await db.into(db.localCommitmentPayments).insert(pay);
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

  final stateStore = LocalStateStoreImpl(db);
  final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
  final engine = SyncEngineImpl(
    eventStore: eventStore,
    localStateStore: stateStore,
    encryptionService: crypto,
    keyStore: keyStore,
    getCurrentUserId: () => seed.authUser.id,
    getActiveHomeId: () => seed.home.id,
  );

  return _LiveStatementEnv(
    db: db,
    seed: seed,
    keyStore: keyStore,
    crypto: crypto,
    engine: engine,
  );
}

V3AccountFixture _copyFixture(
  V3AccountFixture fixture, {
  DateTime? now,
  List<LocalAccount>? accounts,
  List<LocalStatementCheck>? statementChecks,
  List<LocalExpense>? expenses,
}) {
  final nextBase = now == null
      ? fixture.base
      : V3CommitmentFixture(
          scenario: fixture.base.scenario,
          now: now,
          activeMonth:
              '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}',
          home: fixture.base.home,
          authUser: fixture.base.authUser,
          viewerProfile: fixture.base.viewerProfile,
          partnerProfile: fixture.base.partnerProfile,
          hasPartner: fixture.base.hasPartner,
          viewerAvatar: fixture.base.viewerAvatar,
          partnerAvatar: fixture.base.partnerAvatar,
          budgetRows: fixture.base.budgetRows,
          expenses: expenses ?? fixture.expenses,
          subscriptions: fixture.subscriptions,
          payments: fixture.payments,
          incomes: fixture.incomes,
          incomeAmounts: fixture.incomeAmounts,
          incomeReceipts: fixture.incomeReceipts,
        );
  return V3AccountFixture(
    scenario: fixture.scenario,
    base: nextBase,
    accounts: accounts ?? fixture.accounts,
    statementChecks: statementChecks ?? fixture.statementChecks,
    expenses: expenses ?? fixture.expenses,
    subscriptions: fixture.subscriptions,
    payments: fixture.payments,
    incomes: fixture.incomes,
    incomeAmounts: fixture.incomeAmounts,
    incomeReceipts: fixture.incomeReceipts,
  );
}

Future<void> _withLiveEnv(
  WidgetTester tester,
  V3AccountFixture seed,
  Future<void> Function(_LiveStatementEnv env) body,
) async {
  final env = (await tester.runAsync(() => _createLiveEnv(seed)))!;
  try {
    await body(env);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(env.dispose);
  }
}

Future<void> _pumpLiveApp(
  WidgetTester tester, {
  required _LiveStatementEnv env,
  required Widget home,
  Size size = const Size(393, 1200),
  double textScale = 1.0,
  bool v3ShellEnabled = true,
  DateTime? nowOverride,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: env.overrides(
        v3ShellEnabled: v3ShellEnabled,
        nowOverride: nowOverride,
      ),
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(
            autoDismiss: false,
            child: home,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpFixtureApp(
  WidgetTester tester, {
  required V3AccountFixture fixture,
  required Widget home,
  Size size = const Size(393, 1200),
  double textScale = 1.0,
  bool v3ShellEnabled = true,
  DateTime? nowOverride,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final effectiveFixture =
      nowOverride == null ? fixture : _copyFixture(fixture, now: nowOverride);

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: effectiveFixture.providerOverrides(
        v3ShellEnabled: v3ShellEnabled,
      ),
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(
            autoDismiss: false,
            child: home,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _applyEventAsSimulatedV17Store({
  required v17.DatabaseAtV17 db17,
  required String eventId,
  required String homeId,
  required String eventType,
  required Map<String, dynamic> payload,
  required DateTime timestamp,
  required String authorId,
}) async {
  final already = await (db17.select(db17.localAppliedEvents)
        ..where((t) => t.id.equals(eventId)))
      .getSingleOrNull();
  if (already != null) return;

  await db17.into(db17.localAppliedEvents).insertOnConflictUpdate(
        v17.LocalAppliedEventsCompanion.insert(
          id: eventId,
          appliedAt: timestamp.toUtc().millisecondsSinceEpoch ~/ 1000,
        ),
      );

  final tombstones = await db17.select(db17.localDeletedTombstones).get();
  final tombstonedIds = tombstones.map((t) => t.id).toSet();

  switch (eventType) {
    case 'expense_logged':
    case 'expense_updated':
      final expId = payload['id'] as String?;
      if (expId == null || tombstonedIds.contains(expId)) break;
      final expDate =
          DateTime.tryParse(payload['expense_date']?.toString() ?? '') ??
              timestamp;
      final created =
          DateTime.tryParse(payload['created_at']?.toString() ?? '') ??
              timestamp;
      await db17.into(db17.localExpenses).insertOnConflictUpdate(
            v17.LocalExpensesCompanion.insert(
              id: expId,
              homeId: homeId,
              title: (payload['title'] as String?) ?? 'Spend',
              amount: (payload['amount'] as num?)?.toDouble() ?? 0.0,
              currency: Value((payload['currency'] as String?) ?? 'INR'),
              paidBy: (payload['paid_by'] as String?) ?? authorId,
              splitRatio: Value(
                (payload['split_ratio'] as num?)?.toDouble() ?? 0.5,
              ),
              expenseDate: expDate.toUtc().millisecondsSinceEpoch ~/ 1000,
              category: Value(payload['category'] as String?),
              paymentMethod: Value(payload['payment_method'] as String?),
              isTransfer:
                  Value((payload['is_transfer'] as bool? ?? false) ? 1 : 0),
              createdAt: created.toUtc().millisecondsSinceEpoch ~/ 1000,
            ),
          );
      break;

    case 'subscription_added':
    case 'subscription_updated':
      final subId = payload['id'] as String?;
      if (subId == null || tombstonedIds.contains(subId)) break;
      final nextDate =
          DateTime.tryParse(payload['next_billing_date']?.toString() ?? '') ??
              timestamp;
      final created =
          DateTime.tryParse(payload['created_at']?.toString() ?? '') ??
              timestamp;
      await db17.into(db17.localSubscriptions).insertOnConflictUpdate(
            v17.LocalSubscriptionsCompanion.insert(
              id: subId,
              homeId: homeId,
              name: (payload['name'] as String?) ?? 'Commitment',
              amount: (payload['amount'] as num?)?.toDouble() ?? 0.0,
              currency: Value((payload['currency'] as String?) ?? 'INR'),
              billingCycle:
                  Value((payload['billing_cycle'] as String?) ?? 'monthly'),
              nextBillingDate: nextDate.toUtc().millisecondsSinceEpoch ~/ 1000,
              category: Value(payload['category'] as String?),
              isActive: Value((payload['is_active'] as bool? ?? true) ? 1 : 0),
              isPrivate: const Value(0),
              createdBy: Value((payload['created_by'] as String?) ?? authorId),
              createdAt: created.toUtc().millisecondsSinceEpoch ~/ 1000,
              paidBy: Value(payload['paid_by'] as String?),
              financedThrough: Value(payload['financed_through'] as String?),
              totalInstallments: Value(
                (payload['total_installments'] as num?)?.toInt(),
              ),
              paidInstallments: Value(
                (payload['paid_installments'] as num?)?.toInt() ?? 0,
              ),
              kind: Value(payload['kind'] as String?),
              loanType: Value(payload['loan_type'] as String?),
              lender: Value(payload['lender'] as String?),
              dueDay: Value((payload['due_day'] as num?)?.toInt()),
              markedHow: Value(payload['marked_how'] as String?),
              whoPays: Value(payload['who_pays'] as String?),
              firstEmiMonth: Value(payload['first_emi_month'] as String?),
              accountRef: Value(payload['account_ref'] as String?),
            ),
          );
      break;

    default:
      // v17 ignores `account_*` and `statement_check*` events cleanly.
      break;
  }
}

void _assertCalmCopy(String text) {
  expect(text.toLowerCase(), isNot(contains('overdue')));
  expect(text, isNot(contains('—')));
  expect(text, isNot(contains('–')));
}

void main() {
  late SchemaVerifier verifier;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    verifier = SchemaVerifier(GeneratedHelper());
  });

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountReminderPreferencesNotifier.resetTestState();
    NotificationDetailDispatcher.resetState();
  });

  // ===========================================================================
  // 1. STATEMENT CHECK CARD VISIBILITY (`V3.5f` item 1)
  // ===========================================================================
  group('V3.5f item 1: Statement check card visibility around statement date', () {
    testWidgets(
        'shows after statement date when unchecked (at most one card), hides on/before statement date, hides when stopped, and returns next month',
        (tester) async {
      final fixture = V3AccountFixtures.today();

      // 1. On 21 Oct (`> 12 Oct`), `HDFC Regalia` shows exactly one Statement check card:
      await withClock(Clock.fixed(fixture.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: fixture,
          home: const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
        );

        expect(find.byKey(V3StatementCheckCard.cardKey), findsOneWidget);
        expect(find.byKey(V3StatementCheckedLine.lineKey), findsNothing);
        expect(find.text('STATEMENT CHECK'), findsOneWidget);
        expect(
          find.text('The 12 Oct statement is in.', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text(
            'Cove has ₹26,872 for it. Does it match?',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(V3StatementCheckCard.checkItButtonKey),
          findsOneWidget,
        );
        expect(find.text('Check it'), findsOneWidget);
      });

      // 2. On the statement day itself (`12 Oct`, with the prior `12 Sep`
      //    statement already checked), `12 Oct` has not strictly passed yet ->
      //    the card stays hidden on `12 Oct` (showing the `12 Sep` checked line)
      //    and appears on `13 Oct`:
      final sepChecked = LocalStatementCheck(
        id: 'chk_sep_matched',
        accountId: V3AccountFixture.cardRegaliaId,
        statementOn: '2026-09-12',
        cycleFrom: '2026-08-13',
        cycleTo: '2026-09-12',
        coveTotal: 8748.0,
        spendCount: 0,
        emiCount: 2,
        result: StatementCheckResult.matches.wireValue,
        checkedAt: DateTime.utc(2026, 9, 14, 10),
        checkedBy: V3AccountFixture.viewerUserId,
      );
      final onStmtDayFixture = _copyFixture(
        fixture,
        statementChecks: <LocalStatementCheck>[sepChecked],
      );
      await withClock(Clock.fixed(DateTime(2026, 10, 12, 11)), () async {
        await _pumpFixtureApp(
          tester,
          fixture: onStmtDayFixture,
          nowOverride: DateTime(2026, 10, 12, 11),
          home: const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
        );
        expect(find.byKey(V3StatementCheckCard.cardKey), findsNothing);
        expect(
          find.text('12 Sep statement checked · matched', findRichText: true),
          findsOneWidget,
        );
      });

      // 3. Newly created card before its first statement date (`statementNotIn`
      //    fixture's `cardFutureStmtId`, `statementDay: 28`, viewed `21 Oct`):
      final notInFixture = V3AccountFixtures.statementNotIn();
      await withClock(Clock.fixed(notInFixture.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: notInFixture,
          home: const V3CardPage(accountId: V3AccountFixture.cardFutureStmtId),
        );
        expect(find.byKey(V3StatementCheckCard.cardKey), findsNothing);
        expect(find.byKey(V3StatementCheckedLine.lineKey), findsNothing);
      });

      // 4. Stopped card (`closedAt != null`) -> hidden:
      final stoppedRegalia = fixture
          .accountById(V3AccountFixture.cardRegaliaId)!
          .copyWith(closedAt: Value<DateTime?>(DateTime.utc(2026, 10, 19)));
      final stoppedFixture = _copyFixture(
        fixture,
        accounts: <LocalAccount>[
          for (final acc in fixture.accounts)
            if (acc.id == V3AccountFixture.cardRegaliaId)
              stoppedRegalia
            else
              acc,
        ],
      );
      await withClock(Clock.fixed(fixture.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: stoppedFixture,
          home: const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
        );
        expect(find.byKey(V3StatementCheckCard.cardKey), findsNothing);
        expect(find.byKey(V3StatementCheckedLine.lineKey), findsNothing);
      });

      // 5. Once `12 Oct` is checked (`'matches'`), next month (`13 Nov`, after
      //    `12 Nov` closes) the Statement check card returns once for
      //    `"The 12 Nov statement is in."`:
      final octChecked = LocalStatementCheck(
        id: 'chk_oct_matched',
        accountId: V3AccountFixture.cardRegaliaId,
        statementOn: '2026-10-12',
        cycleFrom: '2026-09-13',
        cycleTo: '2026-10-12',
        coveTotal: 26872.0,
        spendCount: 11,
        emiCount: 2,
        result: StatementCheckResult.matches.wireValue,
        checkedAt: DateTime.utc(2026, 10, 14, 10),
        checkedBy: V3AccountFixture.viewerUserId,
      );
      final checkedFixture = _copyFixture(
        fixture,
        statementChecks: <LocalStatementCheck>[octChecked],
      );
      await withClock(Clock.fixed(DateTime(2026, 11, 13, 10)), () async {
        await _pumpFixtureApp(
          tester,
          fixture: checkedFixture,
          nowOverride: DateTime(2026, 11, 13, 10),
          home: const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
        );
        expect(find.byKey(V3StatementCheckCard.cardKey), findsOneWidget);
        expect(
          find.text('The 12 Nov statement is in.', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text(
            'Cove has ₹17,039 for it. Does it match?',
            findRichText: true,
          ),
          findsOneWidget,
        );
      });
    });
  });

  // ===========================================================================
  // 2. SHEET, "IT MATCHES", "CHECKED" LINE, AND UNDO (`V3.5f` items 2 & 3)
  // ===========================================================================
  group('V3.5f items 2 & 3: Statement check sheet, both buttons, Checked line & Undo', () {
    testWidgets(
        '"It matches" records check via V3.5a without touching spends, shows Saved. Checked · Undo, renders "12 Oct statement checked · matched", and Undo restores the card',
        (tester) async {
      final seed = V3AccountFixtures.today();
      await _withLiveEnv(tester, seed, (env) async {
        await withClock(Clock.fixed(seed.now), () async {
          final expensesBefore = (await tester.runAsync(
            () => env.db.select(env.db.localExpenses).get(),
          ))!;

          await _pumpLiveApp(
            tester,
            env: env,
            home: const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
          );

          expect(find.byKey(V3StatementCheckCard.cardKey), findsOneWidget);

          // Open Statement check sheet:
          await tester.tap(find.byKey(V3StatementCheckCard.checkItButtonKey));
          await tester.pumpAndSettle();

          expect(find.byKey(V3StatementCheckSheet.sheetKey), findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(V3StatementCheckSheet.sheetKey),
              matching: find.text('STATEMENT CHECK'),
            ),
            findsOneWidget,
          );
          expect(
            find.text('HDFC Regalia, 12 Oct', findRichText: true),
            findsOneWidget,
          );
          expect(find.text('IN COVE'), findsOneWidget);
          expect(
            find.text('13 SEP TO 12 OCT', findRichText: true),
            findsOneWidget,
          );
          final sheetHero = tester.widget<CoveAmount>(
            find.byKey(V3StatementCheckSheet.heroAmountKey),
          );
          expect(sheetHero.amount, 26872.0);
          expect(sheetHero.compact, isFalse);
          expect(
            find.text('11 spends and 2 EMIs.', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.text('Open your statement. Same total?'),
            findsOneWidget,
          );
          expect(
            find.byKey(V3StatementCheckSheet.matchesButtonKey),
            findsOneWidget,
          );
          expect(find.text('It matches'), findsOneWidget);
          expect(
            find.byKey(V3StatementCheckSheet.offButtonKey),
            findsOneWidget,
          );
          expect(find.text('Something’s off'), findsOneWidget);
          expect(
            find.text(
              'Off? Add what Cove is missing. Nothing changes on its own.',
            ),
            findsOneWidget,
          );

          // Tap "It matches":
          await tester.tap(find.byKey(V3StatementCheckSheet.matchesButtonKey));
          await tester.pumpAndSettle();

          // Sheet dismissed, toast shown with Undo, Checked line replaces card:
          expect(find.byKey(V3StatementCheckSheet.sheetKey), findsNothing);
          expect(find.text('Saved. Checked'), findsOneWidget);
          expect(find.text('Undo'), findsOneWidget);
          expect(find.byKey(V3StatementCheckCard.cardKey), findsNothing);
          expect(find.byKey(V3StatementCheckedLine.lineKey), findsOneWidget);
          expect(
            find.text('12 Oct statement checked · matched', findRichText: true),
            findsOneWidget,
          );

          // SQLite check row recorded; zero spend edits or deletions:
          final checksAfterMatch = (await tester.runAsync(
            () => env.db.getStatementChecks(V3AccountFixture.cardRegaliaId),
          ))!;
          expect(checksAfterMatch, hasLength(1));
          expect(checksAfterMatch.single.statementOn, '2026-10-12');
          expect(checksAfterMatch.single.result, 'matches');
          expect(checksAfterMatch.single.coveTotal, 26872.0);
          expect(checksAfterMatch.single.spendCount, 11);
          expect(checksAfterMatch.single.emiCount, 2);

          final expensesAfter = (await tester.runAsync(
            () => env.db.select(env.db.localExpenses).get(),
          ))!;
          expect(expensesAfter.length, expensesBefore.length);
          expect(
            expensesAfter.map((e) => '${e.id}:${e.amount}').toSet(),
            expensesBefore.map((e) => '${e.id}:${e.amount}').toSet(),
          );

          // Tap "Undo" -> deletes the check and brings back the Statement check card:
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();

          final checksAfterUndo = (await tester.runAsync(
            () => env.db.getStatementChecks(V3AccountFixture.cardRegaliaId),
          ))!;
          expect(checksAfterUndo, isEmpty);
          expect(find.byKey(V3StatementCheckedLine.lineKey), findsNothing);
          expect(find.byKey(V3StatementCheckCard.cardKey), findsOneWidget);
        });
      });
    });

    testWidgets(
        '"Something’s off" records off, opens Add a spend preselected to this card & 12 Oct, returns with new total after saving, replaces (never duplicates) the check on re-match, renders "· something was off, fixed", and supports Undo',
        (tester) async {
      final seed = V3AccountFixtures.today();
      await _withLiveEnv(tester, seed, (env) async {
        await withClock(Clock.fixed(seed.now), () async {
          final initialExpenseIds = (await tester.runAsync(
            () => env.db.select(env.db.localExpenses).get(),
          ))!
              .map((e) => e.id)
              .toSet();

          await _pumpLiveApp(
            tester,
            env: env,
            home: const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
          );

          // 1. Open Statement check sheet & tap "Something's off":
          await tester.tap(find.byKey(V3StatementCheckCard.checkItButtonKey));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3StatementCheckSheet.offButtonKey));
          await tester.pumpAndSettle();

          // Statement check sheet closed; 'off' recorded; Add a spend Step 1 opened:
          expect(find.byKey(V3StatementCheckSheet.sheetKey), findsNothing);
          expect(find.byKey(V3AddSpendStep1Sheet.sheetKey), findsOneWidget);

          final offChecks = (await tester.runAsync(
            () => env.db.getStatementChecks(V3AccountFixture.cardRegaliaId),
          ))!;
          expect(offChecks, hasLength(1));
          expect(offChecks.single.result, 'off');
          expect(offChecks.single.coveTotal, 26872.0);

          // 2. Enter missing ₹842 spend on Step 1 and advance to Step 2:
          await tester.tap(find.byKey(V3Keypad.digitKey(8)));
          await tester.pump();
          await tester.tap(find.byKey(V3Keypad.digitKey(4)));
          await tester.pump();
          await tester.tap(find.byKey(V3Keypad.digitKey(2)));
          await tester.pump();
          await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
          await tester.pumpAndSettle();

          // Verify Step 2 preselected `HDFC Regalia ··4821` and `12 Oct` (`cycleTo`):
          expect(find.byKey(V3AddSpendStep2Sheet.sheetKey), findsOneWidget);
          final regaliaChip = tester.widget<V3Chip>(
            find.descendant(
              of: find.byKey(
                V3AddSpendStep2Sheet.cardChipKey(V3AccountFixture.cardRegaliaId),
              ),
              matching: find.byType(V3Chip),
            ),
          );
          expect(regaliaChip.selected, isTrue);
          expect(
            find.descendant(
              of: find.byKey(V3AddSpendStep2Sheet.whenRowKey),
              matching: find.textContaining('12 Oct', findRichText: true),
            ),
            findsOneWidget,
          );

          // 3. Save the missing ₹842 spend:
          await tester.tap(find.byKey(V3AddSpendStep2Sheet.saveButtonKey));
          await tester.pumpAndSettle();

          // Dismiss the spend toast cleanly so we can test check Undo toast next:
          V3ToastHost.maybeOf(
            tester.element(find.byKey(V3CardPage.pageKey)),
          )?.dismiss();
          await tester.pump();

          // Verify prior spends were never edited/deleted; exactly 1 new spend on 12 Oct:
          final allExpenses = (await tester.runAsync(
            () => env.db.select(env.db.localExpenses).get(),
          ))!;
          expect(allExpenses.length, initialExpenseIds.length + 1);
          final addedSpend =
              allExpenses.singleWhere((e) => !initialExpenseIds.contains(e.id));
          expect(addedSpend.amount, 842.0);
          expect(addedSpend.accountRef, V3AccountFixture.cardRegaliaId);
          expect(addedSpend.expenseDate.year, 2026);
          expect(addedSpend.expenseDate.month, 10);
          expect(addedSpend.expenseDate.day, 12);

          // 4. Card page's Statement check card returns with new total ₹27,714 (26,872 + 842):
          expect(find.byKey(V3StatementCheckCard.cardKey), findsOneWidget);
          expect(find.byKey(V3StatementCheckedLine.lineKey), findsNothing);
          expect(
            find.text(
              'Cove has ₹27,714 for it. Does it match?',
              findRichText: true,
            ),
            findsOneWidget,
          );
          expect(find.text('Check it'), findsOneWidget);

          // 5. Tap "Check it" again -> sheet shows ₹27,714 and "12 spends and 2 EMIs.":
          await tester.tap(find.byKey(V3StatementCheckCard.checkItButtonKey));
          await tester.pumpAndSettle();
          final updatedHero = tester.widget<CoveAmount>(
            find.byKey(V3StatementCheckSheet.heroAmountKey),
          );
          expect(updatedHero.amount, 27714.0);
          expect(
            find.text('12 spends and 2 EMIs.', findRichText: true),
            findsOneWidget,
          );

          // Tap "It matches" -> replaces (NEVER duplicates!) the check for 2026-10-12:
          await tester.tap(find.byKey(V3StatementCheckSheet.matchesButtonKey));
          await tester.pumpAndSettle();

          final replacedChecks = (await tester.runAsync(
            () => env.db.getStatementChecks(V3AccountFixture.cardRegaliaId),
          ))!;
          expect(replacedChecks, hasLength(1));
          expect(replacedChecks.single.statementOn, '2026-10-12');
          expect(replacedChecks.single.result, 'matches');
          expect(replacedChecks.single.coveTotal, 27714.0);
          expect(replacedChecks.single.spendCount, 12);
          expect(replacedChecks.single.emiCount, 2);
          expect(isStatementCheckOffFixed(replacedChecks.single), isTrue);

          expect(find.byKey(V3StatementCheckCard.cardKey), findsNothing);
          expect(find.byKey(V3StatementCheckedLine.lineKey), findsOneWidget);
          expect(
            find.text(
              '12 Oct statement checked · something was off, fixed',
              findRichText: true,
            ),
            findsOneWidget,
          );

          // 6. Tap "Undo" -> restores the re-opened 'off' state so Statement check
          //    card returns with ₹27,714 (and the ₹842 spend stays untouched):
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();

          final restoredChecks = (await tester.runAsync(
            () => env.db.getStatementChecks(V3AccountFixture.cardRegaliaId),
          ))!;
          expect(restoredChecks, hasLength(1));
          expect(restoredChecks.single.result, 'off');
          expect(find.byKey(V3StatementCheckedLine.lineKey), findsNothing);
          expect(find.byKey(V3StatementCheckCard.cardKey), findsOneWidget);
          expect(
            find.text(
              'Cove has ₹27,714 for it. Does it match?',
              findRichText: true,
            ),
            findsOneWidget,
          );
          final persistedSpend = await tester.runAsync(
            () => env.db.getExpenseById(addedSpend.id),
          );
          expect(persistedSpend!.amount, 842.0);
        });
      });
    });
  });

  // ===========================================================================
  // 3. REMINDERS COPY, OWNER ROUTING, GATING, ZERO-AMOUNT & DEEP LINKS (`V3.5f` item 4)
  // ===========================================================================
  group('V3.5f item 4: Calm account & card reminders, gating, settings UI, and deep links', () {
    test('copy composers & composeNotification match exact calm wording, enforce owner filtering, and return null when amount <= 0', () {
      // 1. Card statement in:
      final stmtCopy = composeCardStatementInReminder(
        cardName: 'HDFC Regalia',
        amount: 26872,
        homeName: 'Our Cove',
        homeId: 'home_1',
        accountId: 'card_regalia',
        statementOn: '2026-10-12',
      );
      expect(stmtCopy, isNotNull);
      expect(
        stmtCopy!.body,
        "HDFC Regalia's statement is in. Does Cove's ₹26,872 match?",
      );
      expect(stmtCopy.module, NotificationModule.subscriptions);
      expect(stmtCopy.eventType, AccountReminderKind.cardStatementIn.eventType);
      _assertCalmCopy(stmtCopy.body);

      // 2. Card bill due tomorrow:
      final dueCopy = composeCardBillDueReminder(
        cardName: 'HDFC Regalia',
        amount: 26872,
        homeName: 'Our Cove',
        homeId: 'home_1',
        accountId: 'card_regalia',
        payByOn: '2026-11-02',
      );
      expect(dueCopy, isNotNull);
      expect(
        dueCopy!.body,
        "HDFC Regalia's bill is due tomorrow · ₹26,872",
      );
      expect(dueCopy.module, NotificationModule.subscriptions);
      expect(dueCopy.eventType, AccountReminderKind.cardBillDue.eventType);
      _assertCalmCopy(dueCopy.body);

      // 3. Bank top-up reminder (the frame's 19 / ₹1,14,459, which the fixture
      //    reaches since V3.6i counts auto-debit SIPs, the old Phase 5
      //    17 / ₹89,459 copy, and the singular 1 auto-debit):
      final promptTopUp = composeBankTopUpReminder(
        accountLabel: 'Bank ··7781',
        monthName: 'November',
        autoDebitCount: 19,
        amount: 114459,
        homeName: 'Our Cove',
        homeId: 'home_1',
        accountId: 'bank_7781',
        monthKey: '2026-11',
      );
      expect(promptTopUp, isNotNull);
      expect(
        promptTopUp!.body,
        "Top up Bank ··7781 for November's 19 auto-debits · ₹1,14,459",
      );
      _assertCalmCopy(promptTopUp.body);

      final v35aTopUp = composeBankTopUpReminder(
        accountLabel: 'Bank ··7781',
        monthName: 'November',
        autoDebitCount: 17,
        amount: 89459,
        homeName: 'Our Cove',
        homeId: 'home_1',
        accountId: 'bank_7781',
        monthKey: '2026-11',
      );
      expect(
        v35aTopUp!.body,
        "Top up Bank ··7781 for November's 17 auto-debits · ₹89,459",
      );

      final singularTopUp = composeBankTopUpReminder(
        accountLabel: 'Bank ··2290',
        monthName: 'November',
        autoDebitCount: 1,
        amount: 16511,
        homeName: 'Our Cove',
        homeId: 'home_1',
        accountId: 'bank_2290',
        monthKey: '2026-11',
      );
      expect(
        singularTopUp!.body,
        "Top up Bank ··2290 for November's 1 auto-debit · ₹16,511",
      );

      // 4. Zero-amount suppression (`none when the amount is zero`):
      expect(
        composeCardStatementInReminder(
          cardName: 'IndusInd ··6631',
          amount: 0,
        ),
        isNull,
      );
      expect(
        composeCardBillDueReminder(
          cardName: 'IndusInd ··6631',
          amount: 0,
        ),
        isNull,
      );
      expect(
        composeBankTopUpReminder(
          accountLabel: 'Bank ··7781',
          monthName: 'November',
          autoDebitCount: 17,
          amount: 0,
        ),
        isNull,
      );
      expect(
        composeBankTopUpReminder(
          accountLabel: 'Bank ··7781',
          monthName: 'November',
          autoDebitCount: 0,
          amount: 89459,
        ),
        isNull,
      );

      // 5. `composeNotification` enforces owner filtering (`viewerUserId == owner_user_id`):
      final reminderEvent = DecryptedEvent(
        id: 'evt_rem_1',
        homeId: 'home_1',
        eventType: AccountReminderKind.cardStatementIn.eventType,
        actorId: 'user_you',
        payload: const <String, dynamic>{
          'account_id': 'card_regalia',
          'card_name': 'HDFC Regalia',
          'owner_user_id': 'user_you',
          'amount': 26872,
          'statement_on': '2026-10-12',
        },
      );
      final forOwner = composeNotification(
        reminderEvent,
        NotificationContext(
          partnerName: 'Ancy',
          homeName: 'Our Cove',
          currencySymbol: '₹',
          today: DateTime(2026, 10, 13),
          viewerUserId: 'user_you',
        ),
      );
      expect(
        forOwner?.body,
        "HDFC Regalia's statement is in. Does Cove's ₹26,872 match?",
      );

      final forNonOwner = composeNotification(
        reminderEvent,
        NotificationContext(
          partnerName: 'Saba',
          homeName: 'Our Cove',
          currencySymbol: '₹',
          today: DateTime(2026, 10, 13),
          viewerUserId: 'user_ancy',
        ),
      );
      expect(forNonOwner, isNull);
    });

    test('evaluateAccountRemindersForViewer enforces owner routing, auto-debit SIPs in the top-up (V3.6i), explicit vs inferred due day, zero-amount omission, and checked-statement suppression', () {
      final fixture = V3AccountFixtures.today();

      // 1. On 13 Oct (day after `HDFC Regalia`'s `12 Oct` statement day),
      //    `You` gets `HDFC Regalia`'s statement-in reminder (`₹26,872`), `1 Nov`
      //    bill-due reminder (`₹26,872`), and `28 Oct` `Bank ··7781` top-up
      //    reminder (`19 auto-debits · ₹1,14,459`, the two auto-debit SIPs
      //    included since V3.6i; Phase 5 said 17 · ₹89,459):
      final youPlansOct13 = evaluateAccountRemindersForViewer(
        accounts: fixture.accounts,
        checks: fixture.statementChecks,
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        now: DateTime(2026, 10, 13, 8, 30),
        viewerUserId: V3AccountFixture.viewerUserId,
        partnerUserId: V3AccountFixture.partnerUserId,
        homeCreatorId: fixture.home.createdBy,
      );

      // Strictly `You`'s accounts only — never Ancy's cards or Ancy's Bank ··2290:
      expect(
        youPlansOct13
            .every((p) => p.account.ownerUserId == V3AccountFixture.viewerUserId),
        isTrue,
      );
      expect(
        youPlansOct13.any((p) => p.account.id == V3AccountFixture.bank2290Id),
        isFalse,
      );

      final regaliaStmtPlan = youPlansOct13.singleWhere(
        (p) =>
            p.account.id == V3AccountFixture.cardRegaliaId &&
            p.reminderKind == AccountReminderKind.cardStatementIn &&
            p.referenceKey == '2026-10-12',
      );
      expect(regaliaStmtPlan.scheduledAt, DateTime(2026, 10, 13, 9));
      expect(
        regaliaStmtPlan.copy.body,
        "HDFC Regalia's statement is in. Does Cove's ₹26,872 match?",
      );

      final regaliaBillDuePlan = youPlansOct13.singleWhere(
        (p) =>
            p.account.id == V3AccountFixture.cardRegaliaId &&
            p.reminderKind == AccountReminderKind.cardBillDue &&
            p.referenceKey == '2026-11-02',
      );
      expect(regaliaBillDuePlan.scheduledAt, DateTime(2026, 11, 1, 9));
      expect(regaliaBillDuePlan.isDueDayInferred, isFalse);
      expect(
        regaliaBillDuePlan.copy.body,
        "HDFC Regalia's bill is due tomorrow · ₹26,872",
      );

      final bank7781TopUpPlan = youPlansOct13.singleWhere(
        (p) =>
            p.account.id == V3AccountFixture.bank7781Id &&
            p.reminderKind == AccountReminderKind.bankTopUp &&
            p.referenceKey == '2026-11',
      );
      expect(bank7781TopUpPlan.scheduledAt, DateTime(2026, 10, 28, 9));
      expect(bank7781TopUpPlan.autoDebitCount, 19);
      expect(bank7781TopUpPlan.amount, 114459.0);
      expect(
        bank7781TopUpPlan.copy.body,
        "Top up Bank ··7781 for November's 19 auto-debits · ₹1,14,459",
      );

      // `IndusInd ··6631` has ₹0 in cycle -> zero reminders!
      expect(
        youPlansOct13.where(
          (p) => p.account.id == V3AccountFixture.cardIndusIndId,
        ),
        isEmpty,
      );

      // 2. For `Ancy` (`user_ancy`), she gets ONLY Ancy's accounts (`Amazon Pay ICICI`,
      //    `HDFC Millennia`, `Bank ··2290` with `1 auto-debit · ₹16,511`), never `You`'s:
      final ancyPlans = evaluateAccountRemindersForViewer(
        accounts: fixture.accounts,
        checks: fixture.statementChecks,
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        now: DateTime(2026, 10, 21, 8, 30),
        viewerUserId: V3AccountFixture.partnerUserId,
        partnerUserId: V3AccountFixture.viewerUserId,
        homeCreatorId: fixture.home.createdBy,
      );
      expect(
        ancyPlans
            .every((p) => p.account.ownerUserId == V3AccountFixture.partnerUserId),
        isTrue,
      );
      final bank2290Plan = ancyPlans.singleWhere(
        (p) =>
            p.account.id == V3AccountFixture.bank2290Id &&
            p.reminderKind == AccountReminderKind.bankTopUp &&
            p.referenceKey == '2026-11',
      );
      expect(bank2290Plan.scheduledAt, DateTime(2026, 10, 28, 9));
      expect(
        bank2290Plan.copy.body,
        "Top up Bank ··2290 for November's 1 auto-debit · ₹16,511",
      );

      // 3. Explicit vs inferred `dueDay` (`dueDay: null` -> `+20 days` = `1 Nov`,
      //    so day-before reminder fires `31 Oct` with `isDueDayInferred: true`
      //    when `allowInferredDueDay: true`, and is omitted when `false`):
      final inferredRegalia = fixture
          .accountById(V3AccountFixture.cardRegaliaId)!
          .copyWith(dueDay: const Value<int?>(null));
      final withInferred = evaluateAccountRemindersForViewer(
        accounts: <LocalAccount>[inferredRegalia],
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        now: DateTime(2026, 10, 21, 8),
        viewerUserId: V3AccountFixture.viewerUserId,
        allowInferredDueDay: true,
      );
      final inferredDuePlan = withInferred.firstWhere(
        (p) => p.reminderKind == AccountReminderKind.cardBillDue,
      );
      expect(inferredDuePlan.isDueDayInferred, isTrue);
      expect(inferredDuePlan.referenceKey, '2026-11-01');
      expect(inferredDuePlan.scheduledAt, DateTime(2026, 10, 31, 9));

      final withoutInferred = evaluateAccountRemindersForViewer(
        accounts: <LocalAccount>[inferredRegalia],
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        now: DateTime(2026, 10, 21, 8),
        viewerUserId: V3AccountFixture.viewerUserId,
        allowInferredDueDay: false,
      );
      expect(
        withoutInferred
            .where((p) => p.reminderKind == AccountReminderKind.cardBillDue),
        isEmpty,
      );

      // 4. Bank with ONLY savings commitments (SIPs) and no bills/loans:
      //    by-you SIPs never leave by auto-debit -> zero top-up reminders
      //    (`none when the amount is zero`); auto-debit SIPs -> one top-up for
      //    the two of them (`₹25,000`, V3.6i).
      final sipRows = fixture.subscriptions
          .where((s) => s.kind == null && s.accountRef == V3AccountFixture.bank7781Id)
          .toList(growable: false);
      expect(sipRows.map((s) => s.id).toSet(), <String>{'sav_1', 'sav_2'});
      final byYouSipBankPlans = evaluateAccountRemindersForViewer(
        accounts: <LocalAccount>[
          fixture.accountById(V3AccountFixture.bank7781Id)!,
        ],
        subscriptions: sipRows
            .map((s) => s.copyWith(markedHow: const Value<String?>('manual')))
            .toList(growable: false),
        now: DateTime(2026, 10, 21, 8),
        viewerUserId: V3AccountFixture.viewerUserId,
      );
      expect(byYouSipBankPlans, isEmpty);
      final autoSipBankPlans = evaluateAccountRemindersForViewer(
        accounts: <LocalAccount>[
          fixture.accountById(V3AccountFixture.bank7781Id)!,
        ],
        subscriptions: sipRows,
        now: DateTime(2026, 10, 21, 8),
        viewerUserId: V3AccountFixture.viewerUserId,
      );
      final sipTopUp = autoSipBankPlans.singleWhere(
        (p) =>
            p.reminderKind == AccountReminderKind.bankTopUp &&
            p.referenceKey == '2026-11',
      );
      expect(sipTopUp.autoDebitCount, 2);
      expect(sipTopUp.amount, 25000.0);

      // 5. Once `2026-10-12` has a `'matches'` check, its `cardStatementIn`
      //    reminder on `13 Oct` is omitted:
      final matchedCheck = LocalStatementCheck(
        id: 'chk_regalia_oct',
        accountId: V3AccountFixture.cardRegaliaId,
        statementOn: '2026-10-12',
        cycleFrom: '2026-09-13',
        cycleTo: '2026-10-12',
        coveTotal: 26872.0,
        spendCount: 11,
        emiCount: 2,
        result: 'matches',
        checkedAt: DateTime.utc(2026, 10, 13, 7),
        checkedBy: V3AccountFixture.viewerUserId,
      );
      final afterMatchedPlans = evaluateAccountRemindersForViewer(
        accounts: <LocalAccount>[
          fixture.accountById(V3AccountFixture.cardRegaliaId)!,
        ],
        checks: <LocalStatementCheck>[matchedCheck],
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        now: DateTime(2026, 10, 13, 8),
        viewerUserId: V3AccountFixture.viewerUserId,
      );
      expect(
        afterMatchedPlans.where(
          (p) =>
              p.reminderKind == AccountReminderKind.cardStatementIn &&
              p.referenceKey == '2026-10-12',
        ),
        isEmpty,
      );
    });

    test('NotificationService.syncAccountReminders schedules with calm non-red accent, deduplicates, and cancels when muted or switched off in settings', () async {
      final fixture = V3AccountFixtures.today();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final sink = _RecordingNotificationSink();

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.into(db.localHomes).insert(fixture.home);
      // Seed one enabled daily check-in reminder so `LocalCheckinReminders` gate is enabled:
      await db.into(db.localCheckinReminders).insert(
            LocalCheckinRemindersCompanion.insert(
              id: 'rem_1',
              homeId: fixture.home.id,
              hour: 20,
              minute: 0,
              message: 'Quiet evening check-in',
              isEnabled: const Value(true),
              createdAt: DateTime.utc(2026, 10, 1),
            ),
          );

      final service = NotificationService(
        notificationSink: sink,
        appDatabase: db,
        getCurrentUserId: () => V3AccountFixture.viewerUserId,
      );

      // 1. Initial sync on `13 Oct 08:00` schedules all 3 reminder kinds with calm `accentFill` (never red `statusAlert`):
      final scheduled = await service.syncAccountReminders(
        accounts: fixture.accounts,
        checks: fixture.statementChecks,
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        viewerUserId: V3AccountFixture.viewerUserId,
        partnerUserId: V3AccountFixture.partnerUserId,
        homeCreatorId: fixture.home.createdBy,
        homeId: fixture.home.id,
        homeName: fixture.home.name,
        now: DateTime(2026, 10, 13, 8, 0),
      );
      expect(scheduled, isNotEmpty);
      expect(sink.scheduled.length, scheduled.length);
      for (final item in sink.scheduled) {
        expect(item.notification.color, CoveTokens.light.accentFill);
        expect(item.notification.color, isNot(CoveTokens.light.statusAlert));
        _assertCalmCopy(item.notification.body);
      }

      // Repeat sync with identical state is a no-op (deduplicated):
      final repeat = await service.syncAccountReminders(
        accounts: fixture.accounts,
        checks: fixture.statementChecks,
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        viewerUserId: V3AccountFixture.viewerUserId,
        partnerUserId: V3AccountFixture.partnerUserId,
        homeCreatorId: fixture.home.createdBy,
        homeId: fixture.home.id,
        homeName: fixture.home.name,
        now: DateTime(2026, 10, 13, 8, 0),
      );
      expect(repeat, isEmpty);

      // 2. Turning off `Bank top-ups` individually cancels only bank top-up reminders:
      await const AccountReminderPreferences(bankTopUpEnabled: false).save(prefs);
      sink.cancelled.clear();
      await service.syncAccountReminders(
        accounts: fixture.accounts,
        checks: fixture.statementChecks,
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        viewerUserId: V3AccountFixture.viewerUserId,
        partnerUserId: V3AccountFixture.partnerUserId,
        homeCreatorId: fixture.home.createdBy,
        homeId: fixture.home.id,
        homeName: fixture.home.name,
        now: DateTime(2026, 10, 13, 8, 0),
      );
      expect(
        sink.cancelled.any((c) => (c.tag ?? '').startsWith('cove_bank_top_up_')),
        isTrue,
      );

      // 3. Muting `Bills and loans` (`muteSubscriptions = true`) cancels all remaining account reminders:
      await service.savePreferences(
        const NotificationPreferences(muteSubscriptions: true),
      );
      sink.cancelled.clear();
      final afterMute = await service.syncAccountReminders(
        accounts: fixture.accounts,
        checks: fixture.statementChecks,
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        viewerUserId: V3AccountFixture.viewerUserId,
        partnerUserId: V3AccountFixture.partnerUserId,
        homeCreatorId: fixture.home.createdBy,
        homeId: fixture.home.id,
        homeName: fixture.home.name,
        now: DateTime(2026, 10, 13, 8, 0),
      );
      expect(afterMute, isEmpty);
      expect(sink.cancelled, isNotEmpty);

      // 4. Turning off every `LocalCheckinReminders` switch also disables scheduling:
      await service.savePreferences(const NotificationPreferences());
      await const AccountReminderPreferences().save(prefs);
      await (db.update(db.localCheckinReminders)
            ..where((t) => t.id.equals('rem_1')))
          .write(const LocalCheckinRemindersCompanion(isEnabled: Value(false)));
      final afterAllRemindersOff = await service.syncAccountReminders(
        accounts: fixture.accounts,
        checks: fixture.statementChecks,
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        viewerUserId: V3AccountFixture.viewerUserId,
        partnerUserId: V3AccountFixture.partnerUserId,
        homeCreatorId: fixture.home.createdBy,
        homeId: fixture.home.id,
        homeName: fixture.home.name,
        now: DateTime(2026, 10, 13, 8, 0),
      );
      expect(afterAllRemindersOff, isEmpty);
    });

    testWidgets(
        'RemindersScreen lists individual Card statements, Card bills due, and Bank top-ups toggles under v3 and hides them when v3 is off',
        (tester) async {
      final seed = V3AccountFixtures.today();
      await _withLiveEnv(tester, seed, (env) async {
        // When `v3ShellEnabled == true`, all 3 rows render and toggle cleanly:
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1200),
          v3ShellEnabled: true,
          home: const RemindersScreen(),
        );

        expect(find.text('ACCOUNTS AND CARDS'), findsOneWidget);
        expect(
          find.byKey(RemindersScreen.cardStatementReminderRowKey),
          findsOneWidget,
        );
        expect(
          find.byKey(RemindersScreen.cardBillDueReminderRowKey),
          findsOneWidget,
        );
        expect(
          find.byKey(RemindersScreen.bankTopUpReminderRowKey),
          findsOneWidget,
        );

        final stmtToggle = find.descendant(
          of: find.byKey(RemindersScreen.cardStatementReminderRowKey),
          matching: find.byType(CoveToggleSwitch),
        );
        await tester.tap(stmtToggle);
        await tester.pumpAndSettle();

        final loadedAfterToggle =
            (await tester.runAsync(AccountReminderPreferences.load))!;
        expect(loadedAfterToggle.cardStatementInEnabled, isFalse);
        expect(loadedAfterToggle.cardBillDueEnabled, isTrue);
        expect(loadedAfterToggle.bankTopUpEnabled, isTrue);

        // When `v3ShellEnabled == false`, the v3 rows stay hidden:
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1200),
          v3ShellEnabled: false,
          home: const RemindersScreen(),
        );
        expect(find.text('ACCOUNTS AND CARDS'), findsNothing);
        expect(
          find.byKey(RemindersScreen.cardStatementReminderRowKey),
          findsNothing,
        );
      });
    });

    testWidgets(
        'tapping each of the 3 account/card reminder notifications opens the right V3CardPage or V3BankAccountPage',
        (tester) async {
      final seed = V3AccountFixtures.today();
      await _withLiveEnv(tester, seed, (env) async {
        final plans = evaluateAccountRemindersForViewer(
          accounts: seed.accounts,
          checks: seed.statementChecks,
          expenses: seed.expenses,
          subscriptions: seed.subscriptions,
          payments: seed.payments,
          now: DateTime(2026, 10, 13, 8),
          viewerUserId: V3AccountFixture.viewerUserId,
          partnerUserId: V3AccountFixture.partnerUserId,
          homeCreatorId: seed.home.createdBy,
        );

        final stmtPlan = plans.firstWhere(
          (p) =>
              p.account.id == V3AccountFixture.cardRegaliaId &&
              p.reminderKind == AccountReminderKind.cardStatementIn,
        );
        final billDuePlan = plans.firstWhere(
          (p) =>
              p.account.id == V3AccountFixture.cardRegaliaId &&
              p.reminderKind == AccountReminderKind.cardBillDue,
        );
        final bankPlan = plans.firstWhere(
          (p) =>
              p.account.id == V3AccountFixture.bank7781Id &&
              p.reminderKind == AccountReminderKind.bankTopUp,
        );

        await withClock(Clock.fixed(seed.now), () async {
          // 1. Card statement-in notification tap -> `V3CardPage` (`HDFC Regalia`):
          await _pumpLiveApp(
            tester,
            env: env,
            home: Consumer(
              builder: (ctx, ref, _) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const ValueKey<String>('tap_stmt_notif'),
                    onPressed: () {
                      unawaited(
                        NotificationDetailDispatcher.openDetailForNotification(
                          ctx,
                          ref,
                          CoveNotificationPayload(
                            homeId: seed.home.id,
                            module: stmtPlan.copy.module,
                            eventType: stmtPlan.copy.eventType,
                            title: stmtPlan.copy.title,
                            body: stmtPlan.copy.body,
                            payload: stmtPlan.toPayloadMap(),
                          ),
                          delay: Duration.zero,
                        ),
                      );
                    },
                    child: const Text('Open stmt'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.byKey(const ValueKey<String>('tap_stmt_notif')));
          await tester.pumpAndSettle();
          expect(find.byKey(V3CardPage.pageKey), findsOneWidget);
          expect(find.text('HDFC Regalia', findRichText: true), findsOneWidget);
          await tester.tap(find.byKey(V3CardPage.backButtonKey));
          await tester.pumpAndSettle();

          // 2. Card bill-due notification tap -> `V3CardPage` (`HDFC Regalia`):
          NotificationDetailDispatcher.resetState();
          await _pumpLiveApp(
            tester,
            env: env,
            home: Consumer(
              builder: (ctx, ref, _) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const ValueKey<String>('tap_due_notif'),
                    onPressed: () {
                      unawaited(
                        NotificationDetailDispatcher.openDetailForNotification(
                          ctx,
                          ref,
                          CoveNotificationPayload(
                            homeId: seed.home.id,
                            module: billDuePlan.copy.module,
                            eventType: billDuePlan.copy.eventType,
                            title: billDuePlan.copy.title,
                            body: billDuePlan.copy.body,
                            payload: billDuePlan.toPayloadMap(),
                          ),
                          delay: Duration.zero,
                        ),
                      );
                    },
                    child: const Text('Open due'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.byKey(const ValueKey<String>('tap_due_notif')));
          await tester.pumpAndSettle();
          expect(find.byKey(V3CardPage.pageKey), findsOneWidget);
          await tester.tap(find.byKey(V3CardPage.backButtonKey));
          await tester.pumpAndSettle();

          // 3. Bank top-up notification tap -> `V3BankAccountPage` (`Bank ··7781`):
          NotificationDetailDispatcher.resetState();
          await _pumpLiveApp(
            tester,
            env: env,
            home: Consumer(
              builder: (ctx, ref, _) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const ValueKey<String>('tap_bank_notif'),
                    onPressed: () {
                      unawaited(
                        NotificationDetailDispatcher.openDetailForNotification(
                          ctx,
                          ref,
                          CoveNotificationPayload(
                            homeId: seed.home.id,
                            module: bankPlan.copy.module,
                            eventType: bankPlan.copy.eventType,
                            title: bankPlan.copy.title,
                            body: bankPlan.copy.body,
                            payload: bankPlan.toPayloadMap(),
                          ),
                          delay: Duration.zero,
                        ),
                      );
                    },
                    child: const Text('Open bank'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.byKey(const ValueKey<String>('tap_bank_notif')));
          await tester.pumpAndSettle();
          expect(find.byKey(V3BankAccountPage.pageKey), findsOneWidget);
          expect(find.text('Bank ··7781', findRichText: true), findsOneWidget);
        });
      });
    });
  });

  // ===========================================================================
  // 4. TWO-DEVICE SYNC, V17 RECEIVER & A11Y (`V3.5f` item 5)
  // ===========================================================================
  group('V3.5f item 5: Two-device sync, v17 receiver, and 200% a11y', () {
    test('two-device encrypted sync of statement check ("off" -> missing spend -> "matches" replacement & Undo) converges with zero duplicates and preserves "something was off, fixed"', () async {
      final seed = V3AccountFixtures.today();
      final envA = await _createLiveEnv(seed);
      final envB = await _createLiveEnv(seed);
      addTearDown(envA.dispose);
      addTearDown(envB.dispose);

      // Share the exact same home encryption key between Device A and Device B:
      final sharedKey = (await envA.keyStore.getKey(seed.home.id))!;
      await envB.keyStore.saveKey(seed.home.id, sharedKey);

      final containerA = ProviderContainer(overrides: envA.overrides());
      addTearDown(containerA.dispose);

      final acctCtrlA = containerA.read(accountsControllerProvider);

      // 1. Device A records 'off' at 10:00, then re-checks 'matches' at 10:15
      //    after adding ₹842 spend:
      await acctCtrlA.recordStatementCheck(
        accountId: V3AccountFixture.cardRegaliaId,
        statementOn: '2026-10-12',
        result: StatementCheckResult.off,
        coveTotalOverride: 26872.0,
        spendCountOverride: 11,
        emiCountOverride: 2,
        nowOverride: DateTime.utc(2026, 10, 21, 10, 0),
      );
      final matchMutation = await acctCtrlA.recordStatementCheck(
        accountId: V3AccountFixture.cardRegaliaId,
        statementOn: '2026-10-12',
        result: StatementCheckResult.matches,
        coveTotalOverride: 27714.0,
        spendCountOverride: 12,
        emiCountOverride: 2,
        nowOverride: DateTime.utc(2026, 10, 21, 10, 15),
      );

      // Decrypt & apply Device A's outbox events onto Device B:
      final outboxA = await (envA.db.select(envA.db.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      final storeB = LocalStateStoreImpl(envB.db);
      for (final row in outboxA) {
        final enc = envB.crypto.deserializeFromTransportString(
          row.encryptedPayload,
        );
        final plain = await envB.crypto.decrypt(
          payload: enc,
          homeKey: sharedKey,
        );
        await storeB.applyEvent(
          eventId: row.id,
          homeId: row.homeId,
          eventType: row.eventType,
          payload: jsonDecode(plain) as Map<String, dynamic>,
          timestamp: row.createdAt,
          authorId: row.actorId,
        );
      }

      final checksB =
          await envB.db.getStatementChecks(V3AccountFixture.cardRegaliaId);
      expect(checksB, hasLength(1));
      expect(checksB.single.result, 'matches');
      expect(checksB.single.coveTotal, 27714.0);
      expect(isStatementCheckOffFixed(checksB.single), isTrue);

      // Verify Device B's `v3CardCycleProvider` resolves `"something was off, fixed"`
      // from the synced `checksB` row:
      final syncedContainerB = ProviderContainer(
        overrides: _copyFixture(seed, statementChecks: checksB)
            .providerOverrides(),
      );
      addTearDown(syncedContainerB.dispose);
      final detailsOnB = syncedContainerB.read(
        v3CardCycleProvider(V3AccountFixture.cardRegaliaId),
      )!;
      expect(detailsOnB.isStatementIn, isFalse);
      expect(
        V3AccountPageHelpers.resolveCardStatementCheckedLine(detailsOnB),
        '12 Oct statement checked · something was off, fixed',
      );

      // 2. Undo on Device A syncs cleanly to Device B (restoring 'off'):
      final prevOutboxCount = outboxA.length;
      await matchMutation.undo();
      final undoOutbox = await (envA.db.select(envA.db.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      for (final row in undoOutbox.skip(prevOutboxCount)) {
        final enc = envB.crypto.deserializeFromTransportString(
          row.encryptedPayload,
        );
        final plain = await envB.crypto.decrypt(
          payload: enc,
          homeKey: sharedKey,
        );
        await storeB.applyEvent(
          eventId: row.id,
          homeId: row.homeId,
          eventType: row.eventType,
          payload: jsonDecode(plain) as Map<String, dynamic>,
          timestamp: row.createdAt,
          authorId: row.actorId,
        );
      }
      final checksBAfterUndo =
          await envB.db.getStatementChecks(V3AccountFixture.cardRegaliaId);
      expect(checksBAfterUndo, hasLength(1));
      expect(checksBAfterUndo.single.result, 'off');
    });

    test('schema-v17 receiver ignores statement_checked ("off" & "matches") and statement_check_deleted cleanly, still projects missing spend, and converges on v18 upgrade', () async {
      final dbA = AppDatabase(NativeDatabase.memory());
      addTearDown(dbA.close);
      await dbA.into(dbA.localHomes).insert(
            LocalHomesCompanion.insert(
              id: 'home_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: DateTime.utc(2026, 1, 1),
              createdBy: 'user_saba',
            ),
          );

      final schema17 = await verifier.schemaAt(17);
      final dbB17 = v17.DatabaseAtV17(schema17.newConnection());
      await dbB17.into(dbB17.localHomes).insert(
            v17.LocalHomesCompanion.insert(
              id: 'home_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt:
                  DateTime.utc(2026, 1, 1).millisecondsSinceEpoch ~/ 1000,
              createdBy: 'user_saba',
            ),
          );

      final crypto = SodiumCryptoService();
      final sharedHomeKey = crypto.generateHomeKey();
      final keysA = _InMemoryHomeKeyStore();
      await keysA.saveKey('home_1', sharedHomeKey);

      final eventStoreA = EventStoreImpl(db: dbA, cryptoService: crypto);
      final stateStoreA = LocalStateStoreImpl(dbA);
      final engineA = SyncEngineImpl(
        eventStore: eventStoreA,
        localStateStore: stateStoreA,
        encryptionService: crypto,
        keyStore: keysA,
        getCurrentUserId: () => 'user_saba',
        getActiveHomeId: () => 'home_1',
      );
      final containerA = ProviderContainer(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(dbA),
          homeKeyStoreProvider.overrideWithValue(keysA),
          sodiumCryptoServiceProvider.overrideWithValue(crypto),
          eventStoreProvider.overrideWithValue(eventStoreA),
          localStateStoreProvider.overrideWithValue(stateStoreA),
          syncEngineProvider.overrideWithValue(engineA),
          activeHomeIdProvider.overrideWith(() => _FixedHomeId('home_1')),
          authProvider.overrideWith(
            () => _FixedAuth(
              const CoveUser(
                id: 'user_saba',
                email: 'saba@cove.app',
                displayName: 'Saba',
              ),
            ),
          ),
          partnerProfileProvider.overrideWith(
            () => _FixedPartnerProfile(
              const PartnerProfileState(
                userId: 'user_ancy',
                displayName: 'Ancy',
              ),
            ),
          ),
        ],
      );
      addTearDown(containerA.dispose);

      final acctCtrlA = containerA.read(accountsControllerProvider);
      await acctCtrlA.addAccount(
        id: 'card_regalia',
        kind: AccountKind.card,
        nickname: 'HDFC Regalia',
        last4: '4821',
        statementDay: 12,
        dueDay: 2,
        nowOverride: DateTime.utc(2026, 9, 1, 9),
      );
      final firstMatch = await acctCtrlA.recordStatementCheck(
        id: 'chk_temp',
        accountId: 'card_regalia',
        statementOn: '2026-10-12',
        result: StatementCheckResult.matches,
        coveTotalOverride: 26872.0,
        spendCountOverride: 11,
        emiCountOverride: 2,
        nowOverride: DateTime.utc(2026, 10, 14, 10),
      );
      // Emit `statement_check_deleted`, then `'off'`, then missing spend, then `'matches'`:
      await firstMatch.undo();
      await acctCtrlA.recordStatementCheck(
        accountId: 'card_regalia',
        statementOn: '2026-10-12',
        result: StatementCheckResult.off,
        coveTotalOverride: 26872.0,
        spendCountOverride: 11,
        emiCountOverride: 2,
        nowOverride: DateTime.utc(2026, 10, 14, 10, 5),
      );
      final missingExpId =
          await containerA.read(expenseControllerProvider).logExpense(
                title: 'Missing coffee',
                amount: 842.0,
                category: 'Eating out',
                paidBy: 'user_saba',
                expenseDate: DateTime(2026, 10, 12, 14),
                paymentMethod: 'card',
                accountRef: 'card_regalia',
              );
      await acctCtrlA.recordStatementCheck(
        accountId: 'card_regalia',
        statementOn: '2026-10-12',
        result: StatementCheckResult.matches,
        coveTotalOverride: 27714.0,
        spendCountOverride: 12,
        emiCountOverride: 2,
        nowOverride: DateTime.utc(2026, 10, 14, 10, 10),
      );

      final outboxA = await (dbA.select(dbA.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      final relayEvents = <Map<String, dynamic>>[
        for (final row in outboxA)
          <String, dynamic>{
            'id': row.id,
            'home_id': row.homeId,
            'actor_id': row.actorId,
            'event_type': row.eventType,
            'encrypted_payload': row.encryptedPayload,
            'created_at': row.createdAt.toUtc().toIso8601String(),
          },
      ];

      // Replay all events onto v17: zero crashes, and missing spend appears on v17:
      for (final record in relayEvents) {
        final enc = crypto.deserializeFromTransportString(
          record['encrypted_payload'] as String,
        );
        final plain =
            await crypto.decrypt(payload: enc, homeKey: sharedHomeKey);
        await _applyEventAsSimulatedV17Store(
          db17: dbB17,
          eventId: record['id'] as String,
          homeId: 'home_1',
          eventType: record['event_type'] as String,
          payload: jsonDecode(plain) as Map<String, dynamic>,
          timestamp: DateTime.parse(record['created_at'] as String),
          authorId: record['actor_id'] as String,
        );
      }

      final expOnV17 = await (dbB17.select(dbB17.localExpenses)
            ..where((t) => t.id.equals(missingExpId)))
          .getSingle();
      expect(expOnV17.title, 'Missing coffee');
      expect(expOnV17.amount, 842.0);

      await dbB17.close();

      // Upgrade v17 -> v18 and reconcile unprojected v18 events:
      final dbB18 = AppDatabase(schema17.newConnection());
      addTearDown(dbB18.close);
      final keysB = _InMemoryHomeKeyStore();
      await keysB.saveKey('home_1', sharedHomeKey);
      final engineB = SyncEngineImpl(
        eventStore: EventStoreImpl(db: dbB18, cryptoService: crypto),
        localStateStore: LocalStateStoreImpl(dbB18),
        encryptionService: crypto,
        keyStore: keysB,
        getCurrentUserId: () => 'user_ancy',
        getActiveHomeId: () => 'home_1',
        fetchRemoteV18AccountEvents: (_) async => relayEvents,
      );
      await engineB.reconcileUnprojectedV18AccountEvents(homeId: 'home_1');

      final checksOnB18 = await dbB18.getStatementChecks('card_regalia');
      expect(checksOnB18, hasLength(1));
      expect(checksOnB18.single.result, 'matches');
      expect(checksOnB18.single.coveTotal, 27714.0);
      expect(isStatementCheckOffFixed(checksOnB18.single), isTrue);
      expect(
        (await dbB18.getExpenseById(missingExpId))!.accountRef,
        'card_regalia',
      );
    });

    testWidgets(
        '320dp at 200% text scale renders Statement check card, Checked line, and Statement check sheet with zero overflows and >= 44x44dp tap targets',
        (tester) async {
      final fixture = V3AccountFixtures.today();
      await withClock(Clock.fixed(fixture.now), () async {
        await _pumpFixtureApp(
          tester,
          fixture: fixture,
          size: const Size(320, 1400),
          textScale: 2.0,
          home: const V3CardPage(accountId: V3AccountFixture.cardRegaliaId),
        );
        expect(tester.takeException(), isNull);

        final checkBtnSize = tester.getSize(
          find.byKey(V3StatementCheckCard.checkItButtonKey),
        );
        expect(checkBtnSize.width, greaterThanOrEqualTo(44.0));
        expect(checkBtnSize.height, greaterThanOrEqualTo(44.0));

        // Open Statement check sheet at 320dp & 200% text scale:
        await tester.tap(find.byKey(V3StatementCheckCard.checkItButtonKey));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(V3StatementCheckSheet.sheetKey), findsOneWidget);

        final matchesSize = tester.getSize(
          find.byKey(V3StatementCheckSheet.matchesButtonKey),
        );
        final offSize = tester.getSize(
          find.byKey(V3StatementCheckSheet.offButtonKey),
        );
        expect(matchesSize.width, greaterThanOrEqualTo(44.0));
        expect(matchesSize.height, greaterThanOrEqualTo(44.0));
        expect(offSize.width, greaterThanOrEqualTo(44.0));
        expect(offSize.height, greaterThanOrEqualTo(44.0));
      });
    });
  });
}
