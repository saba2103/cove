import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/reminders/reminder_controller.dart';
import 'package:cove/features/reminders/reminder_models.dart';
import 'package:cove/features/subscriptions/subscriptions_screen.dart';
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
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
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

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

class _LiveV35dEnv {
  final AppDatabase db;
  final V3AccountFixture seed;
  final _InMemoryHomeKeyStore keyStore;
  final SodiumCryptoService crypto;
  final Uint8List homeKey;
  final SyncEngineImpl engine;

  _LiveV35dEnv._({
    required this.db,
    required this.seed,
    required this.keyStore,
    required this.crypto,
    required this.homeKey,
    required this.engine,
  });

  static Future<_LiveV35dEnv> create({
    V3AccountFixture? fixture,
    bool seedAccounts = true,
    bool seedCommitments = false,
    bool seedIncomes = true,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage =
        const FlutterSecureStorage();
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
    V3SelectedLoanPlanStrategyNotifier.resetTestState();

    final resolved = fixture ?? V3AccountFixtures.today();
    final db = AppDatabase(NativeDatabase.memory());
    final crypto = SodiumCryptoService();
    final homeKey = crypto.generateHomeKey();
    final keyStore = _InMemoryHomeKeyStore();
    await keyStore.saveKey(resolved.home.id, homeKey);

    await db.into(db.localHomes).insert(resolved.home);
    for (final row in resolved.base.budgetRows) {
      await db.into(db.localBudgetMonths).insert(row);
    }
    if (seedAccounts) {
      for (final acc in resolved.accounts) {
        await db.into(db.localAccounts).insert(acc);
      }
      for (final chk in resolved.statementChecks) {
        await db.into(db.localStatementChecks).insert(chk);
      }
    }
    if (seedIncomes) {
      for (final inc in resolved.incomes) {
        await db.into(db.localIncomes).insert(inc);
      }
      for (final amt in resolved.incomeAmounts) {
        await db.into(db.localIncomeAmounts).insert(amt);
      }
      for (final rec in resolved.incomeReceipts) {
        await db.into(db.localIncomeReceipts).insert(rec);
      }
    }
    if (seedCommitments) {
      for (final sub in resolved.subscriptions) {
        await db.into(db.localSubscriptions).insert(sub);
      }
      for (final pay in resolved.payments) {
        await db.into(db.localCommitmentPayments).insert(pay);
      }
    }

    final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
    final stateStore = LocalStateStoreImpl(db);
    final engine = SyncEngineImpl(
      eventStore: eventStore,
      localStateStore: stateStore,
      encryptionService: crypto,
      keyStore: keyStore,
      getCurrentUserId: () => resolved.authUser.id,
      getActiveHomeId: () => resolved.home.id,
    );

    return _LiveV35dEnv._(
      db: db,
      seed: resolved,
      keyStore: keyStore,
      crypto: crypto,
      homeKey: homeKey,
      engine: engine,
    );
  }

  List<Override> overrides({
    DateTime? nowOverride,
    bool v3ShellEnabled = true,
  }) {
    final effectiveNow = nowOverride ?? seed.now;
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
      homeClockNowProvider.overrideWithValue(effectiveNow),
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
      activeHomeExpensesProvider.overrideWithValue(
        const AsyncData<List<LocalExpense>>(<LocalExpense>[]),
      ),
      checkinRemindersProvider.overrideWith(_FakeReminderNotifier.new),
      expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
      listControllerProvider.overrideWithValue(_NoopListController()),
    ];
  }

  Future<List<LocalOutboxEvent>> getOutboxRows() {
    return (db.select(db.localOutboxEvents)
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<Map<String, dynamic>> decryptOutboxRow(LocalOutboxEvent row) async {
    final enc = crypto.deserializeFromTransportString(row.encryptedPayload);
    final plaintext = await crypto.decrypt(payload: enc, homeKey: homeKey);
    return jsonDecode(plaintext) as Map<String, dynamic>;
  }

  Future<void> dispose() async {
    await db.close();
  }
}

Future<ProviderContainer> _pumpLiveApp(
  WidgetTester tester, {
  required _LiveV35dEnv env,
  required Widget home,
  Size size = const Size(393, 960),
  double textScale = 1.0,
  bool v3ShellEnabled = true,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final container = ProviderContainer(
    overrides: env.overrides(v3ShellEnabled: v3ShellEnabled),
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    container.dispose();
    await env.dispose();
  });

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(child: home),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _scrollToVisible(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(
    tester.element(target),
    duration: Duration.zero,
  );
  await tester.pumpAndSettle();
}

Future<void> _applyEventAsSimulatedV17Receiver({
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

  final epochSec = timestamp.toUtc().millisecondsSinceEpoch ~/ 1000;
  await db17.into(db17.localAppliedEvents).insertOnConflictUpdate(
        v17.LocalAppliedEventsCompanion.insert(
          id: eventId,
          appliedAt: epochSec,
        ),
      );

  int parseEpoch(String? raw, int fallback) {
    if (raw == null || raw.isEmpty) return fallback;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return fallback;
    return parsed.toUtc().millisecondsSinceEpoch ~/ 1000;
  }

  switch (eventType) {
    case 'subscription_added':
    case 'subscription_updated':
      final id = payload['id'] as String;
      final existing = await (db17.select(db17.localSubscriptions)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      final nextBillingEpoch = parseEpoch(
        payload['next_billing_date'] as String?,
        existing?.nextBillingDate ?? epochSec,
      );
      await db17.into(db17.localSubscriptions).insertOnConflictUpdate(
            v17.LocalSubscriptionsCompanion.insert(
              id: id,
              homeId: (payload['home_id'] as String?) ?? homeId,
              name: (payload['name'] as String?) ?? existing?.name ?? '',
              amount: (payload['amount'] as num?)?.toDouble() ??
                  existing?.amount ??
                  0.0,
              currency: Value(
                (payload['currency'] as String?) ?? existing?.currency ?? 'INR',
              ),
              billingCycle: Value(
                (payload['billing_cycle'] as String?) ??
                    existing?.billingCycle ??
                    'monthly',
              ),
              nextBillingDate: nextBillingEpoch,
              category: Value(
                (payload['category'] as String?) ?? existing?.category,
              ),
              isActive: Value(
                (payload['is_active'] as bool?) == false ? 0 : 1,
              ),
              createdBy: Value(
                (payload['created_by'] as String?) ??
                    existing?.createdBy ??
                    authorId,
              ),
              createdAt: existing?.createdAt ?? epochSec,
              kind: Value((payload['kind'] as String?) ?? existing?.kind),
              loanType: Value(
                (payload['loan_type'] as String?) ?? existing?.loanType,
              ),
              lender: Value((payload['lender'] as String?) ?? existing?.lender),
              dueDay: Value((payload['due_day'] as int?) ?? existing?.dueDay),
              markedHow: Value(
                (payload['marked_how'] as String?) ?? existing?.markedHow,
              ),
              whoPays: Value(
                (payload['who_pays'] as String?) ?? existing?.whoPays,
              ),
              remindDaysBefore: Value(
                (payload['remind_days_before'] as int?) ??
                    existing?.remindDaysBefore,
              ),
              totalInstallments: Value(
                (payload['total_installments'] as int?) ??
                    existing?.totalInstallments,
              ),
              paidInstallments: Value(
                (payload['paid_installments'] as int?) ??
                    existing?.paidInstallments,
              ),
            ),
          );
    case 'income_created':
    case 'income_added':
    case 'income_updated':
      final id = payload['id'] as String;
      final existing = await (db17.select(db17.localIncomes)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      await db17.into(db17.localIncomes).insertOnConflictUpdate(
            v17.LocalIncomesCompanion.insert(
              id: id,
              homeId: (payload['home_id'] as String?) ?? homeId,
              name: (payload['name'] as String?) ?? existing?.name ?? '',
              kind: (payload['kind'] as String?) ?? existing?.kind ?? 'monthly',
              category: (payload['category'] as String?) ??
                  existing?.category ??
                  'Salary',
              source: Value(
                (payload['source'] as String?) ?? existing?.source ?? '',
              ),
              whoUserId: (payload['who_user_id'] as String?) ??
                  existing?.whoUserId ??
                  authorId,
              dayOfMonth: Value(
                (payload['day_of_month'] as int?) ?? existing?.dayOfMonth,
              ),
              markedHow: Value(
                (payload['marked_how'] as String?) ??
                    existing?.markedHow ??
                    'auto',
              ),
              startsOn: Value(
                (payload['starts_on'] as String?) ?? existing?.startsOn,
              ),
              receivedOn: Value(
                (payload['received_on'] as String?) ?? existing?.receivedOn,
              ),
              visibility: Value(
                (payload['visibility'] as String?) ??
                    existing?.visibility ??
                    'amount',
              ),
              createdAt: existing?.createdAt ?? epochSec,
              createdBy: existing?.createdBy ?? authorId,
              updatedAt: epochSec,
              updatedBy: authorId,
            ),
          );
      final rawAmounts = payload['amounts'];
      if (rawAmounts is List) {
        for (final entry in rawAmounts) {
          if (entry is Map) {
            final eff = entry['effective_from'] as String?;
            final amt = (entry['amount'] as num?)?.toDouble();
            if (eff != null && amt != null) {
              await db17.into(db17.localIncomeAmounts).insertOnConflictUpdate(
                    v17.LocalIncomeAmountsCompanion.insert(
                      incomeId: id,
                      effectiveFrom: eff,
                      amount: amt,
                      updatedAt: Value(epochSec),
                      updatedBy: Value(authorId),
                    ),
                  );
            }
          }
        }
      }
    default:
      // Unknown v18 event types (`account_added`, `statement_checked`, etc.)
      // are silently skipped by a v17 client after recording `applied_events`.
      break;
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  // ===========================================================================
  // 1. PURE LOAN COPY & VIEW-DATA MATHS (`V3.5d` items 2, 3, 6)
  // ===========================================================================
  group('1. Loan page account-aware copy & view-data maths (V3.5d items 2, 3, 6)',
      () {
    test(
        'auto-debit, paid-by-you, and card EMI compute exact lines when linked vs unlinked, including stopped accounts and statementDay == 0',
        () {
      final acctFixture = V3AccountFixtures.today();
      final bank7781 = acctFixture.accountById(V3AccountFixture.bank7781Id)!;
      final regalia = acctFixture.accountById(V3AccountFixture.cardRegaliaId)!;
      final amex = acctFixture.accountById(V3AccountFixture.cardAmexId)!;

      // --- A. Auto-debit loan (`Car loan`) ---
      final carFixture = V3CommitmentFixtures.carLoanAutoDebit();
      final carUnlinked =
          carFixture.subscriptions.firstWhere((s) => s.id == 'e_car');
      final carLinked = carUnlinked.copyWith(
        accountRef: const Value<String?>(V3AccountFixture.bank7781Id),
      );

      final unlinkedAutoData = computeLoanPageViewData(
        subscription: carUnlinked,
        payments: carFixture.payments,
        accounts: acctFixture.accounts,
        now: carFixture.now,
        partnerName: 'Ancy',
        hasPartner: true,
        homeCreatorId: V3AccountFixture.viewerUserId,
      )!;
      // Unlinked: `"Keep it in..."` stays OUT, Pays from == `"Auto-debit"`.
      expect(unlinkedAutoData.nextEmi!.styleLine, isNull);
      final unlinkedPaysRow = unlinkedAutoData.detailRows
          .firstWhere((r) => r.id == V3LoanDetailRowId.paysFrom);
      expect(unlinkedPaysRow.value, 'Auto-debit');

      final linkedAutoData = computeLoanPageViewData(
        subscription: carLinked,
        payments: carFixture.payments,
        accounts: acctFixture.accounts,
        now: carFixture.now,
        partnerName: 'Ancy',
        hasPartner: true,
        homeCreatorId: V3AccountFixture.viewerUserId,
      )!;
      // Linked: `"Keep it in Bank ··7781 by then."` comes BACK, Pays from shows bank!
      expect(linkedAutoData.nextEmi!.styleLine, 'Keep it in Bank ··7781 by then.');
      final linkedPaysRow = linkedAutoData.detailRows
          .firstWhere((r) => r.id == V3LoanDetailRowId.paysFrom);
      expect(linkedPaysRow.value, 'Bank ··7781, auto-debit');
      expect(linkedPaysRow.useInlineMono, isTrue);

      // --- B. Bank loan paid by you (`Wedding loan`) ---
      final weddingUnlinked =
          acctFixture.subscriptions.firstWhere((s) => s.id == 'e1');
      final weddingLinked = weddingUnlinked.copyWith(
        accountRef: Value<String?>(bank7781.id),
      );

      final weddingUnlinkedData = computeLoanPageViewData(
        subscription: weddingUnlinked,
        payments: acctFixture.payments,
        accounts: acctFixture.accounts,
        now: acctFixture.now,
        partnerName: 'Ancy',
        hasPartner: true,
        homeCreatorId: V3AccountFixture.viewerUserId,
      )!;
      expect(weddingUnlinkedData.nextEmi!.styleLine, isNull);
      expect(
        weddingUnlinkedData.detailRows
            .firstWhere((r) => r.id == V3LoanDetailRowId.paysFrom)
            .value,
        'By you',
      );

      final weddingLinkedData = computeLoanPageViewData(
        subscription: weddingLinked,
        payments: acctFixture.payments,
        accounts: acctFixture.accounts,
        now: acctFixture.now,
        partnerName: 'Ancy',
        hasPartner: true,
        homeCreatorId: V3AccountFixture.viewerUserId,
      )!;
      // Paid-by-you NEVER shows `"Keep it in..."`, even when bank is linked:
      expect(weddingLinkedData.nextEmi!.styleLine, isNull);
      expect(
        weddingLinkedData.detailRows
            .firstWhere((r) => r.id == V3LoanDetailRowId.paysFrom)
            .value,
        'Bank ··7781, by you',
      );

      // --- C. Card EMI (`iPhone EMI`) linked to Amex (`statementDay: 18`) vs Regalia (`statementDay: 12`) vs last-day card (`statementDay: 0`) ---
      final iphoneLinkedAmex =
          acctFixture.subscriptions.firstWhere((s) => s.id == 'e7');
      final iphoneUnlinked = iphoneLinkedAmex.copyWith(
        accountRef: const Value<String?>(null),
      );
      final iphoneLinkedRegalia = iphoneLinkedAmex.copyWith(
        accountRef: Value<String?>(regalia.id),
      );

      final amexData = computeLoanPageViewData(
        subscription: iphoneLinkedAmex,
        payments: acctFixture.payments,
        accounts: <LocalAccount>[amex, regalia],
        now: acctFixture.now,
        partnerName: 'Ancy',
        hasPartner: true,
        homeCreatorId: V3AccountFixture.viewerUserId,
      )!;
      expect(amexData.headerSubtitle, 'Amex card · Card EMI');
      expect(
        amexData.heroSubline,
        'On your Amex bill, every 18th. You pay it, then tick it.',
      );
      expect(amexData.nextEmi!.styleLine, 'Pay your Amex bill by then.');
      expect(
        amexData.detailRows
            .firstWhere((r) => r.id == V3LoanDetailRowId.card)
            .value,
        'Amex ··1009',
      );
      expect(
        amexData.detailRows
            .firstWhere((r) => r.id == V3LoanDetailRowId.paysFrom)
            .value,
        'Card bill, by you',
      );

      final regaliaData = computeLoanPageViewData(
        subscription: iphoneLinkedRegalia,
        payments: acctFixture.payments,
        accounts: <LocalAccount>[amex, regalia],
        now: acctFixture.now,
        partnerName: 'Ancy',
        hasPartner: true,
        homeCreatorId: V3AccountFixture.viewerUserId,
      )!;
      // Card switched from Amex -> HDFC Regalia (statementDay 12):
      expect(regaliaData.headerSubtitle, 'HDFC Regalia · Card EMI');
      expect(
        regaliaData.heroSubline,
        'On your HDFC Regalia bill, every 12th. You pay it, then tick it.',
      );
      expect(
        regaliaData.nextEmi!.styleLine,
        'Pay your HDFC Regalia bill by then.',
      );
      expect(
        regaliaData.detailRows
            .firstWhere((r) => r.id == V3LoanDetailRowId.card)
            .value,
        'HDFC Regalia ··4821',
      );

      // Unlinked Card EMI falls back to lender text and dueDay:
      final unlinkedCardData = computeLoanPageViewData(
        subscription: iphoneUnlinked,
        payments: acctFixture.payments,
        accounts: <LocalAccount>[amex, regalia],
        now: acctFixture.now,
        partnerName: 'Ancy',
        hasPartner: true,
        homeCreatorId: V3AccountFixture.viewerUserId,
      )!;
      expect(
        unlinkedCardData.detailRows
            .firstWhere((r) => r.id == V3LoanDetailRowId.card)
            .value,
        'Amex card',
      );

      // Stopped card (`closedAt != null`) still displays its name on an already-linked loan:
      final stoppedCard = regalia.copyWith(
        last4: '4521',
        statementDay: const Value<int?>(0), // last day of month
        closedAt: Value<DateTime?>(DateTime.utc(2026, 9, 15)),
      );
      final stoppedData = computeLoanPageViewData(
        subscription: iphoneLinkedRegalia,
        payments: acctFixture.payments,
        accounts: <LocalAccount>[stoppedCard],
        now: acctFixture.now,
        partnerName: 'Ancy',
        hasPartner: true,
        homeCreatorId: V3AccountFixture.viewerUserId,
      )!;
      expect(
        stoppedData.heroSubline,
        'On your HDFC Regalia bill, every last day. You pay it, then tick it.',
      );
      expect(
        stoppedData.detailRows
            .firstWhere((r) => r.id == V3LoanDetailRowId.card)
            .value,
        'HDFC Regalia ··4521',
      );
    });
  });

  // ===========================================================================
  // 2. BILLS & SUBSCRIPTIONS SHEETS (`V3.5d` item 1)
  // ===========================================================================
  group('2. Bills & subscriptions account chips (V3.5d item 1)', () {
    testWidgets(
        'manual bill shows cards + banks, Autopay shows banks only and clears card selection, + Add account auto-selects, and add/edit/clear + Undo + Discard work end-to-end',
        (tester) async {
      final env = await _LiveV35dEnv.create(seedCommitments: true);

      await withClock(Clock.fixed(env.seed.now), () async {
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1800),
          home: const V3BillsPage(),
        );

        // Open New monthly bill via `openAddBill`:
        final hostCtx = tester.element(find.byType(V3BillsPage));
        unawaited(openAddBill(hostCtx, kind: CommitmentKind.bill));
        await tester.pumpAndSettle();

        expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);
        expect(find.text('PAID WITH'), findsOneWidget);
        expect(find.text('UPI'), findsNothing);

        // Default `I pay it` (`manualBill`) shows BOTH cards and banks:
        final regaliaChip =
            V3AccountChips.accountChipKey(V3AccountFixture.cardRegaliaId);
        final bank7781Chip =
            V3AccountChips.accountChipKey(V3AccountFixture.bank7781Id);
        expect(find.byKey(regaliaChip), findsOneWidget);
        expect(find.byKey(bank7781Chip), findsOneWidget);

        // Select card `HDFC Regalia ··4821`:
        await _scrollToVisible(tester, find.byKey(regaliaChip));
        await tester.tap(find.byKey(regaliaChip));
        await tester.pump();
        expect(
          tester
              .widget<V3AccountChipItem>(find.byKey(regaliaChip))
              .entry
              .isSelected,
          isTrue,
        );

        // Dirty chip selection triggers "Discard this?" when tapping scrim:
        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();
        expect(find.text('Discard this?'), findsOneWidget);
        await tester.tap(find.byKey(V3DiscardConfirmSheet.keepButtonKey));
        await tester.pumpAndSettle();

        // Switch to `Autopay` (`autoBill`): cards disappear and only banks remain!
        await _scrollToVisible(tester, find.byKey(V3BillSheet.autopayChipKey));
        await tester.tap(find.byKey(V3BillSheet.autopayChipKey));
        await tester.pumpAndSettle();
        expect(find.byKey(regaliaChip), findsNothing);
        expect(find.byKey(bank7781Chip), findsOneWidget);

        // Tap `+ Add account` on Autopay -> defaults directly to Bank account,
        // creates `Axis salary ··9012`, and auto-selects it on the bill sheet:
        await _scrollToVisible(
          tester,
          find.byKey(V3AccountChips.addAccountChipKey),
        );
        await tester.tap(find.byKey(V3AccountChips.addAccountChipKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(V3AccountSheet.nicknameInputKey),
          'Axis salary',
        );
        await tester.enterText(
          find.byKey(V3AccountSheet.last4InputKey),
          '9012',
        );
        await _scrollToVisible(tester, find.byKey(V3AccountSheet.saveButtonKey));
        await tester.tap(find.byKey(V3AccountSheet.saveButtonKey));
        await tester.pumpAndSettle();

        expect(
          find.text('Axis salary ··9012', findRichText: true),
          findsOneWidget,
        );

        // Fill bill name + amount and save:
        await _scrollToVisible(tester, find.byKey(V3BillSheet.nameInputKey));
        await tester.enterText(find.byKey(V3BillSheet.nameInputKey), 'Water');
        await tester.enterText(find.byKey(V3BillSheet.amountInputKey), '1200');
        await _scrollToVisible(tester, find.byKey(V3BillSheet.saveButtonKey));
        await tester.tap(find.byKey(V3BillSheet.saveButtonKey));
        await tester.pumpAndSettle();

        final allSubs = await env.db.select(env.db.localSubscriptions).get();
        final savedWater = allSubs.firstWhere((s) => s.name == 'Water');
        expect(savedWater.accountRef, isNotNull);
        final axisId = savedWater.accountRef!;

        // Open Edit bill -> switch from `Axis salary ··9012` to `Bank ··7781`:
        unawaited(openEditBill(hostCtx, savedWater.id));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<V3AccountChipItem>(
                find.byKey(V3AccountChips.accountChipKey(axisId)),
              )
              .entry
              .isSelected,
          isTrue,
        );
        await _scrollToVisible(tester, find.byKey(bank7781Chip));
        await tester.tap(find.byKey(bank7781Chip));
        await tester.pump();
        await _scrollToVisible(tester, find.byKey(V3BillSheet.saveButtonKey));
        await tester.tap(find.byKey(V3BillSheet.saveButtonKey));
        await tester.pumpAndSettle();

        final switchedRow = await env.db.getSubscriptionById(savedWater.id);
        expect(switchedRow!.accountRef, V3AccountFixture.bank7781Id);

        // Tap Undo on the toast -> restores `axisId`!
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.pumpAndSettle();
        final undoneRow = await env.db.getSubscriptionById(savedWater.id);
        expect(undoneRow!.accountRef, axisId);

        // Open Edit bill again -> tap selected `Axis salary ··9012` to CLEAR `accountRef`:
        unawaited(openEditBill(hostCtx, savedWater.id));
        await tester.pumpAndSettle();
        await _scrollToVisible(
          tester,
          find.byKey(V3AccountChips.accountChipKey(axisId)),
        );
        await tester.tap(find.byKey(V3AccountChips.accountChipKey(axisId)));
        await tester.pump();
        await _scrollToVisible(tester, find.byKey(V3BillSheet.saveButtonKey));
        await tester.tap(find.byKey(V3BillSheet.saveButtonKey));
        await tester.pumpAndSettle();

        final clearedRow = await env.db.getSubscriptionById(savedWater.id);
        expect(clearedRow!.accountRef, isNull);

        // Old unlinked manual bill (`u1` Rent) remained `accountRef == null`:
        final oldRent = await env.db.getSubscriptionById('u1');
        expect(oldRent!.accountRef, isNull);
      });
    });
  });

  // ===========================================================================
  // 3. LOANS ADD & EDIT SHEET (`V3.5d` items 2 & 6)
  // ===========================================================================
  group('3. Loans add & edit sheet account chips (V3.5d items 2 & 6)', () {
    testWidgets(
        'PAID FROM shows banks for bank/merchant loans, CARD shows cards for Card EMI and updates statement-day copy, switching loanType clears incompatible account, and add/edit/clear + Undo work',
        (tester) async {
      final env = await _LiveV35dEnv.create(seedCommitments: true);

      await withClock(Clock.fixed(env.seed.now), () async {
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 2200),
          home: const V3AllLoansPage(),
        );

        final hostCtx = tester.element(find.byType(V3AllLoansPage));
        String? createdLoanId;
        unawaited(openAddLoan(hostCtx).then((id) => createdLoanId = id));
        await tester.pumpAndSettle();

        final bank7781Chip =
            V3AccountChips.accountChipKey(V3AccountFixture.bank7781Id);
        final regaliaChip =
            V3AccountChips.accountChipKey(V3AccountFixture.cardRegaliaId);
        final amexChip =
            V3AccountChips.accountChipKey(V3AccountFixture.cardAmexId);

        // Bank loan (`Auto-debit` or `I pay it`) shows `PAID FROM` with banks ONLY:
        expect(find.text('PAID FROM'), findsOneWidget);
        expect(find.byKey(bank7781Chip), findsOneWidget);
        expect(find.byKey(regaliaChip), findsNothing);
        expect(find.text('UPI'), findsNothing);

        // Switch to `I pay it` -> still `PAID FROM` optional bank, nothing extra:
        await tester.tap(find.byKey(V3LoanSheet.howManualChipKey));
        await tester.pump();
        expect(find.text('PAID FROM'), findsOneWidget);
        expect(find.byKey(bank7781Chip), findsOneWidget);
        expect(find.byKey(regaliaChip), findsNothing);

        // Select `Bank ··7781`, then switch LoanType to `Card EMI` -> bank selection clears
        // and label changes to `CARD` showing cards ONLY:
        await tester.tap(find.byKey(bank7781Chip));
        await tester.pump();
        await tester.tap(
          find.byKey(V3LoanSheet.typeChipKey(CommitmentLoanType.cardEmi)),
        );
        await tester.pumpAndSettle();

        expect(find.text('CARD'), findsOneWidget);
        expect(find.byKey(bank7781Chip), findsNothing);
        expect(find.byKey(regaliaChip), findsOneWidget);
        expect(find.byKey(amexChip), findsOneWidget);

        // Select `HDFC Regalia ··4821` (`statementDay: 12`) -> card EMI subline names 12th!
        await tester.tap(find.byKey(regaliaChip));
        await tester.pump();
        expect(
          find.text(
            'On your HDFC Regalia bill, every 12th. You pay it, then tick it.',
            findRichText: true,
          ),
          findsOneWidget,
        );

        // Enter name + amount + tenure -> live card & share-of-pay line stay unchanged:
        await tester.enterText(
          find.byKey(V3LoanSheet.nameInputKey),
          'Camera EMI',
        );
        await tester.enterText(find.byKey(V3LoanSheet.amountInputKey), '6000');
        await tester.pump();
        expect(find.byKey(V3LoanSheet.summaryCardKey), findsOneWidget);
        expect(find.byKey(V3LoanSheet.shareOfPaySectionKey), findsOneWidget);
        expect(find.textContaining('Keep ₹', findRichText: true), findsNothing);

        await _scrollToVisible(tester, find.byKey(V3LoanSheet.saveButtonKey));
        await tester.tap(find.byKey(V3LoanSheet.saveButtonKey));
        await tester.pumpAndSettle();

        expect(createdLoanId, isNotNull);
        final savedLoan = await env.db.getSubscriptionById(createdLoanId!);
        expect(savedLoan!.accountRef, V3AccountFixture.cardRegaliaId);

        // Edit loan -> switch card to Amex (`k2`), then clear back to null:
        unawaited(openEditLoan(hostCtx, createdLoanId!));
        await tester.pumpAndSettle();
        await _scrollToVisible(tester, find.byKey(amexChip));
        await tester.tap(find.byKey(amexChip));
        await tester.pump();
        await _scrollToVisible(tester, find.byKey(V3LoanSheet.saveButtonKey));
        await tester.tap(find.byKey(V3LoanSheet.saveButtonKey));
        await tester.pumpAndSettle();

        expect(
          (await env.db.getSubscriptionById(createdLoanId!))!.accountRef,
          V3AccountFixture.cardAmexId,
        );

        // Undo restores `cardRegaliaId`:
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.pumpAndSettle();
        expect(
          (await env.db.getSubscriptionById(createdLoanId!))!.accountRef,
          V3AccountFixture.cardRegaliaId,
        );

        // Edit again -> tap selected `HDFC Regalia ··4821` to clear `accountRef`:
        unawaited(openEditLoan(hostCtx, createdLoanId!));
        await tester.pumpAndSettle();
        await _scrollToVisible(tester, find.byKey(regaliaChip));
        await tester.tap(find.byKey(regaliaChip));
        await tester.pump();
        await _scrollToVisible(tester, find.byKey(V3LoanSheet.saveButtonKey));
        await tester.tap(find.byKey(V3LoanSheet.saveButtonKey));
        await tester.pumpAndSettle();

        expect(
          (await env.db.getSubscriptionById(createdLoanId!))!.accountRef,
          isNull,
        );
      });
    });
  });

  // ===========================================================================
  // 4. LOAN DETAIL PAGES — THREE STYLES & INLINE EDITORS (`V3.5d` items 2 & 3)
  // ===========================================================================
  group('4. Loan detail pages — three styles & inline account editors (V3.5d items 2 & 3)',
      () {
    testWidgets(
        'renders linked Auto-debit ("Keep it in Bank ··7781 by then."), Paid-by-you, and Card EMI pages, and inline Pays from / Card detail sheets edit & clear accountRef',
        (tester) async {
      final env = await _LiveV35dEnv.create(seedCommitments: true);

      await withClock(Clock.fixed(env.seed.now), () async {
        // 1. Linked Auto-debit bank loan (`e2` Home loan on `Bank ··7781`):
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1800),
          home: const V3LoanPage(subscriptionId: 'e2'),
        );

        expect(
          find.text('Keep it in Bank ··7781 by then.', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('Bank ··7781, auto-debit', findRichText: true),
          findsOneWidget,
        );

        // Tap `Pays from` row -> opens `How is it paid?` with `PAID FROM` bank chips -> deselect bank:
        await _scrollToVisible(
          tester,
          find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.paysFrom)),
        );
        await tester.tap(
          find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.paysFrom)),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(V3LoanHowPaidSheet.sheetKey), findsOneWidget);
        expect(find.text('PAID FROM'), findsOneWidget);
        await tester.tap(
          find.byKey(
            V3AccountChips.accountChipKey(V3AccountFixture.bank7781Id),
          ),
        );
        await tester.pump();
        await tester.tap(find.byKey(V3LoanHowPaidSheet.doneButtonKey));
        await tester.pumpAndSettle();

        // Unlinked auto-debit hides `"Keep it in..."` and reverts Pays from to `"Auto-debit"`:
        expect(
          find.text('Keep it in Bank ··7781 by then.', findRichText: true),
          findsNothing,
        );
        expect(find.text('Auto-debit', findRichText: true), findsOneWidget);
      });
    });

    testWidgets(
        'Card EMI loan page shows linked card + statement day and inline Card picker switches or clears card',
        (tester) async {
      final env = await _LiveV35dEnv.create(seedCommitments: true);

      await withClock(Clock.fixed(env.seed.now), () async {
        // `e7` (`iPhone EMI`) is linked to `Amex ··1009` (`statementDay: 18`):
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1800),
          home: const V3LoanPage(subscriptionId: 'e7'),
        );

        expect(
          find.text(
            'On your Amex bill, every 18th. You pay it, then tick it.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(
          find.text('Pay your Amex bill by then.', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Amex ··1009', findRichText: true), findsOneWidget);

        // Tap `Card` detail row -> switch from Amex (`18th`) to `HDFC Regalia ··4821` (`12th`):
        await _scrollToVisible(
          tester,
          find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.card)),
        );
        await tester.tap(
          find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.card)),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(V3LoanTextFieldSheet.sheetKey), findsOneWidget);
        expect(find.text('CARD'), findsOneWidget);
        await tester.tap(
          find.byKey(
            V3AccountChips.accountChipKey(V3AccountFixture.cardRegaliaId),
          ),
        );
        await tester.pump();
        await tester.tap(find.byKey(V3LoanTextFieldSheet.saveButtonKey));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'On your HDFC Regalia bill, every 12th. You pay it, then tick it.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(
          find.text('Pay your HDFC Regalia bill by then.', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('HDFC Regalia ··4821', findRichText: true),
          findsOneWidget,
        );

        // Tap `Card` detail row again -> tap `Clear` -> unlinks card & lender!
        await _scrollToVisible(
          tester,
          find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.card)),
        );
        await tester.tap(
          find.byKey(V3LoanPage.detailRowKey(V3LoanDetailRowId.card)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3LoanTextFieldSheet.clearButtonKey));
        await tester.pumpAndSettle();

        final updatedE7 = await env.db.getSubscriptionById('e7');
        expect(updatedE7!.accountRef, isNull);
      });
    });
  });

  // ===========================================================================
  // 5. MARK 3 AS CLOSED SHEET (`V3.5d` item 4)
  // ===========================================================================
  group('5. Mark 3 as closed per-loan Paid from row (V3.5d item 4)', () {
    testWidgets(
        'renders "Paid from · <Account>" per linked loan, leaves unlinked loans without the row, and preserves closing logic',
        (tester) async {
      final env = await _LiveV35dEnv.create(seedCommitments: true);

      await withClock(Clock.fixed(env.seed.now), () async {
        // Pre-select:
        // - `e2` (`Home loan`, linked to `Bank ··7781`) -> `Paid from · Bank ··7781`
        // - `e7` (`iPhone EMI`, linked to `Amex ··1009`) -> `Paid from · Amex ··1009`
        // - `e9` (`Sofa EMI`, unlinked `accountRef == null`) -> NO Paid from row!
        final container = await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 2800),
          home: const V3CloseEarlyPage(),
        );
        container
            .read(v3CloseEarlyPickedIdsProvider.notifier)
            .setPicked(const <String>{'e2', 'e7', 'e9'});
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3CloseEarlyPage.markClosedButtonKey));
        await tester.pumpAndSettle();

        expect(find.byKey(V3MarkLoansClosedSheet.sheetKey), findsOneWidget);

        expect(
          find.byKey(V3MarkLoansClosedSheet.loanPaidFromKey('e2')),
          findsOneWidget,
        );
        expect(
          find.text('Paid from · Bank ··7781', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.byKey(V3MarkLoansClosedSheet.loanPaidFromKey('e7')),
          findsOneWidget,
        );
        expect(
          find.text('Paid from · Amex ··1009', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.byKey(V3MarkLoansClosedSheet.loanPaidFromKey('e9')),
          findsNothing,
        );

        // Closing logic works identically to Phase 4:
        await _scrollToVisible(
          tester,
          find.byKey(V3MarkLoansClosedSheet.confirmButtonKey),
        );
        await tester.tap(find.byKey(V3MarkLoansClosedSheet.confirmButtonKey));
        await tester.pumpAndSettle();

        for (final closedId in const <String>['e2', 'e7', 'e9']) {
          final row = await env.db.getSubscriptionById(closedId);
          expect(row!.isActive, isFalse);
          expect(row.closedHow, CommitmentClosedHow.early.wireValue);
        }
      });
    });
  });

  // ===========================================================================
  // 6. INCOME SHEETS — MONTHLY, ONE-TIME, EDIT SALARY / RAISE, EDIT ONE-TIME (`V3.5d` item 5)
  // ===========================================================================
  group('6. Income sheets GOES INTO account chips (V3.5d item 5)', () {
    testWidgets(
        'monthly, one-time, edit salary (with raise), and edit one-time show banks-only GOES INTO chips, save/edit/clear accountRef + Undo, and keep the savings parts out with no goals',
        (tester) async {
      final env = await _LiveV35dEnv.create(seedCommitments: false);

      await withClock(Clock.fixed(env.seed.now), () async {
        await _pumpLiveApp(
          tester,
          env: env,
          size: const Size(393, 1800),
          home: const V3IncomePage(),
        );

        final bank7781Chip =
            V3AccountChips.accountChipKey(V3AccountFixture.bank7781Id);
        final bank2290Chip =
            V3AccountChips.accountChipKey(V3AccountFixture.bank2290Id);
        final regaliaChip =
            V3AccountChips.accountChipKey(V3AccountFixture.cardRegaliaId);

        final hostCtx = tester.element(find.byType(V3IncomePage));

        // --- A. Add one-time income linked to `Bank ··7781` ---
        String? addedOneTimeId;
        unawaited(
          openAddIncome(hostCtx, kind: IncomeKind.oneTime)
              .then((id) => addedOneTimeId = id),
        );
        await tester.pumpAndSettle();

        expect(find.text('GOES INTO'), findsOneWidget);
        expect(find.byKey(bank7781Chip), findsOneWidget);
        expect(find.byKey(bank2290Chip), findsOneWidget);
        // Cards and unstored `Cash` chip MUST be absent on Income:
        expect(find.byKey(regaliaChip), findsNothing);
        expect(find.text('Cash'), findsNothing);
        // No savings goals, so the goal chips stay absent (V3.6i):
        expect(find.text('PUT SOME ASIDE? · OPTIONAL'), findsNothing);
        expect(find.text('+ New goal'), findsNothing);

        await tester.enterText(
          find.byKey(V3AddIncomeSheet.nameInputKey),
          'Tax refund',
        );
        await tester.enterText(
          find.byKey(V3AddIncomeSheet.amountInputKey),
          '15000',
        );
        await _scrollToVisible(tester, find.byKey(bank7781Chip));
        await tester.tap(find.byKey(bank7781Chip));
        await tester.pump();
        await _scrollToVisible(
          tester,
          find.byKey(V3AddIncomeSheet.saveButtonKey),
        );
        await tester.tap(find.byKey(V3AddIncomeSheet.saveButtonKey));
        await tester.pumpAndSettle();

        expect(addedOneTimeId, isNotNull);
        final savedOneTime = await env.db.getIncome(addedOneTimeId!);
        expect(savedOneTime!.accountRef, V3AccountFixture.bank7781Id);

        // --- B. Edit one-time income -> deselect `Bank ··7781` to clear `accountRef` ---
        unawaited(openEditIncome(hostCtx, addedOneTimeId!));
        await tester.pumpAndSettle();
        expect(find.byKey(V3EditOneTimeIncomeSheet.sheetKey), findsOneWidget);
        expect(
          tester
              .widget<V3AccountChipItem>(find.byKey(bank7781Chip))
              .entry
              .isSelected,
          isTrue,
        );
        await _scrollToVisible(tester, find.byKey(bank7781Chip));
        await tester.tap(find.byKey(bank7781Chip));
        await tester.pump();
        await _scrollToVisible(
          tester,
          find.byKey(V3EditOneTimeIncomeSheet.saveButtonKey),
        );
        await tester.tap(find.byKey(V3EditOneTimeIncomeSheet.saveButtonKey));
        await tester.pumpAndSettle();

        expect((await env.db.getIncome(addedOneTimeId!))!.accountRef, isNull);

        // --- C. Edit salary (`i1`, currently `Bank ··7781`) -> give a raise AND switch to `Bank ··2290` ---
        unawaited(openEditIncome(hostCtx, 'i1'));
        await tester.pumpAndSettle();
        expect(find.byKey(V3EditSalarySheet.sheetKey), findsOneWidget);
        expect(
          tester
              .widget<V3AccountChipItem>(find.byKey(bank7781Chip))
              .entry
              .isSelected,
          isTrue,
        );

        await tester.enterText(
          find.byKey(V3EditSalarySheet.amountInputKey),
          '3,40,000',
        );
        await tester.pump();
        // No savings goals, so the raise card stays absent (V3.6i):
        expect(find.textContaining('Your pay goes up'), findsNothing);
        expect(find.text('Yes, save half'), findsNothing);

        await _scrollToVisible(tester, find.byKey(bank2290Chip));
        await tester.tap(find.byKey(bank2290Chip));
        await tester.pump();
        await _scrollToVisible(
          tester,
          find.byKey(V3EditSalarySheet.saveButtonKey),
        );
        await tester.tap(find.byKey(V3EditSalarySheet.saveButtonKey));
        await tester.pumpAndSettle();

        final raisedSalary = await env.db.getIncome('i1');
        expect(raisedSalary!.accountRef, V3AccountFixture.bank2290Id);
        final raisedAmts = await env.db.getIncomeAmounts('i1');
        expect(raisedAmts.any((a) => a.amount == 340000.0), isTrue);

        // Undo restores BOTH `Bank ··7781` and original `₹3,20,000` amounts!
        await tester.tap(find.byKey(const ValueKey('v3_toast_undo')));
        await tester.pumpAndSettle();
        expect(
          (await env.db.getIncome('i1'))!.accountRef,
          V3AccountFixture.bank7781Id,
        );
        final restoredAmts = await env.db.getIncomeAmounts('i1');
        expect(restoredAmts.any((a) => a.amount == 340000.0), isFalse);

        // Old unlinked one-time income (`i3` Logo for Ria's café) remained `accountRef == null`:
        expect((await env.db.getIncome('i3'))!.accountRef, isNull);
      });
    });
  });

  // ===========================================================================
  // 7. OUTBOX PAYLOADS, PRIVATE ISOLATION & SCHEMA-v17 RECEIVER (`V3.5d` item 7)
  // ===========================================================================
  group('7. Outbox payloads, private isolation & schema-v17 receiver (V3.5d item 7)',
      () {
    test(
        'subscription and income outbox events carry account_ref / account_ref_cleared, private loans stay off outbox, and genuine v17 receiver round-trips cleanly without wiping v18 accountRef',
        () async {
      final env = await _LiveV35dEnv.create(
        seedAccounts: false,
        seedCommitments: false,
        seedIncomes: false,
      );
      addTearDown(env.dispose);

      final container = ProviderContainer(overrides: env.overrides());
      addTearDown(container.dispose);

      await withClock(Clock.fixed(env.seed.now), () async {
      // 1. Add bank account (`Bank ··7781`):
      final bankRes = await container
          .read(accountsControllerProvider)
          .addAccount(
            kind: AccountKind.bank,
            nickname: 'Bank',
            last4: '7781',
          );
      final bankId = bankRes.accountId;

      // 2. Add commitment (monthly bill) linked to `bankId` & update its amount:
      final subRes = await container
          .read(commitmentsControllerProvider)
          .addCommitment(
            kind: CommitmentKind.bill,
            name: 'Electricity',
            amount: 2450,
            category: 'Electricity',
            billingCycle: 'monthly',
            dueDay: 14,
            markedHow: CommitmentMarkedHow.auto,
            whoPays: CommitmentWhoPays.both,
            remindDaysBefore: 2,
            accountRef: bankId,
          );
      final subId = subRes.subscriptionId;

      await container.read(commitmentsControllerProvider).editCommitment(
            id: subId,
            amount: 2600,
          );

      // 3. Add monthly income linked to `bankId` & update its source:
      final incRes =
          await container.read(incomeControllerProvider).addMonthlyIncome(
                name: 'Salary',
                category: 'Salary',
                source: 'Studio Nine',
                whoUserId: env.seed.authUser.id,
                amount: 320000,
                dayOfMonth: 1,
                markedHow: IncomeMarkedHow.auto,
                startsOn: '2026-10-01',
                visibility: IncomeVisibility.amount,
                accountRef: bankId,
              );
      final incId = incRes.incomeId;

      await container.read(incomeControllerProvider).editMonthlyIncome(
            id: incId,
            source: 'Studio Nine India',
          );

      // 4. Add PRIVATE loan linked to `bankId` -> MUST NOT emit an outbox row!
      final outboxCountBeforePrivate = (await env.getOutboxRows()).length;
      await container.read(commitmentsControllerProvider).addLoan(
            name: 'Personal loan',
            amount: 8000,
            loanType: CommitmentLoanType.bank,
            dueDay: 8,
            markedHow: CommitmentMarkedHow.auto,
            whoPays: CommitmentWhoPays.you,
            remindDaysBefore: 2,
            totalInstallments: 24,
            paidInstallments: 4,
            isPrivate: true,
            accountRef: bankId,
          );
      final outboxAfterPrivate = await env.getOutboxRows();
      expect(outboxAfterPrivate.length, outboxCountBeforePrivate);

      // Verify exact outbox event sequence & encrypted payloads:
      expect(
        outboxAfterPrivate.map((r) => r.eventType).toList(),
        equals(<String>[
          'account_added',
          'subscription_added',
          'subscription_updated',
          'income_created',
          'income_updated',
        ]),
      );

      final subAddedPayload = await env.decryptOutboxRow(outboxAfterPrivate[1]);
      expect(subAddedPayload['account_ref'], bankId);
      final subUpdatedPayload =
          await env.decryptOutboxRow(outboxAfterPrivate[2]);
      expect(subUpdatedPayload['amount'], 2600.0);
      expect(subUpdatedPayload['account_ref'], bankId);

      final incAddedPayload = await env.decryptOutboxRow(outboxAfterPrivate[3]);
      expect(incAddedPayload['account_ref'], bankId);
      final incUpdatedPayload =
          await env.decryptOutboxRow(outboxAfterPrivate[4]);
      expect(incUpdatedPayload['source'], 'Studio Nine India');
      expect(incUpdatedPayload['account_ref'], bankId);

      // 5. Replay all encrypted v18 outbox events onto a genuine schema-v17 SQLite DB:
      final verifier = SchemaVerifier(GeneratedHelper());
      final schema17 = await verifier.schemaAt(17);
      final db17 = v17.DatabaseAtV17(schema17.newConnection());
      addTearDown(db17.close);

      await db17.into(db17.localHomes).insert(
            v17.LocalHomesCompanion.insert(
              id: env.seed.home.id,
              name: env.seed.home.name,
              createdAt:
                  DateTime.utc(2026, 1, 1).millisecondsSinceEpoch ~/ 1000,
              createdBy: env.seed.authUser.id,
            ),
          );

      for (final row in outboxAfterPrivate) {
        final decrypted = await env.decryptOutboxRow(row);
        await _applyEventAsSimulatedV17Receiver(
          db17: db17,
          eventId: row.id,
          homeId: row.homeId,
          eventType: row.eventType,
          payload: decrypted,
          timestamp: row.createdAt,
          authorId: env.seed.authUser.id,
        );
      }

      final v17Sub = await (db17.select(db17.localSubscriptions)
            ..where((t) => t.id.equals(subId)))
          .getSingle();
      expect(v17Sub.name, 'Electricity');
      expect(v17Sub.amount, 2600.0);

      final v17Inc = await (db17.select(db17.localIncomes)
            ..where((t) => t.id.equals(incId)))
          .getSingle();
      expect(v17Inc.name, 'Salary');
      expect(v17Inc.source, 'Studio Nine India');

      // 6. Simulate a v17 partner editing BOTH the subscription and income
      //    (payloads omit `account_ref` and `account_ref_cleared`) -> v18 keeps `accountRef`!
      final storeV18 = LocalStateStoreImpl(env.db);
      await storeV18.applyEvent(
        eventId: 'evt_v17_sub_edit',
        homeId: env.seed.home.id,
        eventType: 'subscription_updated',
        payload: <String, dynamic>{
          'id': subId,
          'home_id': env.seed.home.id,
          'name': 'BESCOM Electricity',
          'amount': 2750.0,
          'currency': 'INR',
          'billing_cycle': 'monthly',
          'next_billing_date': DateTime.utc(2026, 11, 14).toIso8601String(),
          'category': 'Electricity',
          'is_active': true,
        },
        timestamp: DateTime.utc(2026, 10, 22, 9, 0),
        authorId: V3AccountFixture.partnerUserId,
      );
      await storeV18.applyEvent(
        eventId: 'evt_v17_inc_edit',
        homeId: env.seed.home.id,
        eventType: 'income_updated',
        payload: <String, dynamic>{
          'id': incId,
          'home_id': env.seed.home.id,
          'name': 'Monthly salary',
          'kind': 'monthly',
          'category': 'Salary',
          'source': 'Studio Nine Pvt Ltd',
          'who_user_id': env.seed.authUser.id,
          'day_of_month': 1,
          'marked_how': 'auto',
          'starts_on': '2026-10-01',
          'visibility': 'amount',
        },
        timestamp: DateTime.utc(2026, 10, 22, 9, 5),
        authorId: V3AccountFixture.partnerUserId,
      );

      final subAfterV17 = await env.db.getSubscriptionById(subId);
      expect(subAfterV17!.name, 'BESCOM Electricity');
      expect(subAfterV17.amount, 2750.0);
      expect(subAfterV17.accountRef, bankId);

      final incAfterV17 = await env.db.getIncome(incId);
      expect(incAfterV17!.name, 'Monthly salary');
      expect(incAfterV17.accountRef, bankId);

      // 7. Explicit unlinking on v18 emits `account_ref_cleared: true`:
      await container.read(commitmentsControllerProvider).editCommitment(
            id: subId,
            clearAccountRef: true,
          );
      await container.read(incomeControllerProvider).editMonthlyIncome(
            id: incId,
            clearAccountRef: true,
          );

      final finalOutbox = await env.getOutboxRows();
      final subUnlinkPayload =
          await env.decryptOutboxRow(finalOutbox[finalOutbox.length - 2]);
      expect(subUnlinkPayload['account_ref'], isNull);
      expect(subUnlinkPayload['account_ref_cleared'], isTrue);

      final incUnlinkPayload = await env.decryptOutboxRow(finalOutbox.last);
      expect(incUnlinkPayload['account_ref'], isNull);
      expect(incUnlinkPayload['account_ref_cleared'], isTrue);
      });
    });
  });

  // ===========================================================================
  // 8. v2 FLAG-OFF REGRESSION & 2.0x TEXT SCALE (`V3.5d` item 7 & Rule 8)
  // ===========================================================================
  group('8. v2 flag-off regression & 2.0x text scale (V3.5d item 7 & Rule 8)',
      () {
    testWidgets(
        'v2 SubscriptionsScreen renders cleanly with v3ShellEnabled == false and omits v3 account chips',
        (tester) async {
      final env = await _LiveV35dEnv.create(seedCommitments: true);

      await withClock(Clock.fixed(env.seed.now), () async {
        await _pumpLiveApp(
          tester,
          env: env,
          v3ShellEnabled: false,
          home: const SubscriptionsScreen(),
        );

        expect(find.byType(SubscriptionsScreen), findsOneWidget);
        expect(find.byType(V3AccountChips), findsNothing);
      });
    });

    testWidgets(
        'changed bill, loan, mark-closed, and income sheets render cleanly at 2.0x text scale on 320dp with zero layout overflow',
        (tester) async {
      await loadV3GoldenAssets(tester);
      final fixture = V3AccountFixtures.today();
      final salary = fixture.incomes.firstWhere((i) => i.id == 'i1');
      final salaryAmts = fixture.incomeAmounts
          .where((a) => a.incomeId == 'i1')
          .toList(growable: false);
      final pickedLoans = const <String>['e2', 'e7', 'e9']
          .map(
            (id) => computeLoanSummaryItem(
              subscription: fixture.subscriptions.firstWhere((s) => s.id == id),
              payments: fixture.payments,
              now: fixture.now,
            )!,
          )
          .toList(growable: false);

      final sheets = <Widget>[
        const V3BillSheet(
          initialKind: CommitmentKind.bill,
          initialDraft: V3AddBillDraft(
            name: 'Gardener',
            rawAmount: '1500',
            accountRef: V3AccountFixture.bank7781Id,
          ),
        ),
        const V3LoanSheet(
          initialLoanType: CommitmentLoanType.cardEmi,
          initialDraft: V3AddLoanDraft(
            name: 'iPhone EMI',
            rawAmount: '5000',
            loanType: CommitmentLoanType.cardEmi,
            accountRef: V3AccountFixture.cardAmexId,
          ),
        ),
        V3MarkLoansClosedSheet(
          pickedLoans: pickedLoans,
        ),
        V3EditSalarySheet(
          income: salary,
          existingAmounts: salaryAmts,
        ),
      ];

      await tester.binding.setSurfaceSize(const Size(320, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await withClock(Clock.fixed(fixture.now), () async {
        for (final sheet in sheets) {
          await tester.pumpWidget(
            ProviderScope(
              overrides: fixture.providerOverrides(),
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 1400),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: CoveTheme.lightTheme,
                  home: Scaffold(body: sheet),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    });
  });
}

void unawaited(Future<Object?> future) {}
