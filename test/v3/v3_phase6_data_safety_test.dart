// Phase 6 data safety (V3.6j item 3), the parts that need two phones or a
// full write path. The realistic v18 -> v19 migration and the v15..v19
// backup boundaries live in test/migration_test.dart ("V3.6j ...").
//
// 1. A v18 phone and a v19 phone exchange events in both directions: nothing
//    crashes, no spend, bill, loan, income or SIP is lost, the v19 SIP detail
//    survives a v18 edit, and no old SIP gains a kind or a goal by itself.
// 2. No stored text (any column of any table, the outbox plaintext, or the
//    backup export) has more than four digits of a folio or account number.
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart'
    show isSavingsCommitment;
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import '../drift/generated/schema_v18.dart' as v18;

const String _kHomeId = 'home_phase6';

class _MemoryKeyStore extends HomeKeyStore {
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

class _Auth extends AuthNotifier {
  final CoveUser _user;
  _Auth(this._user);

  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(_user);
}

class _Home extends ActiveHomeNotifier {
  @override
  String? build() => _kHomeId;
}

class _Partner extends PartnerProfileNotifier {
  final PartnerProfileState _profile;
  _Partner(this._profile);

  @override
  PartnerProfileState build() => _profile;
}

/// A phone running today's code (schema v19) with a real sync engine.
class _Phone {
  final AppDatabase db;
  final SyncEngineImpl engine;
  final ProviderContainer container;
  final Set<String> sent = <String>{};

  _Phone._(this.db, this.engine, this.container);

  static Future<_Phone> start({
    required String userId,
    required String name,
    required String partnerId,
    required String partnerName,
    required SodiumCryptoService crypto,
    required Uint8List homeKey,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.into(db.localHomes).insertOnConflictUpdate(
          LocalHomesCompanion.insert(
            id: _kHomeId,
            name: 'Our Cove',
            currency: const Value('INR'),
            monthlyBudget: const Value(50000.0),
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: 'user_saba',
          ),
        );
    final keys = _MemoryKeyStore();
    await keys.saveKey(_kHomeId, homeKey);
    final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
    final stateStore = LocalStateStoreImpl(db);
    final engine = SyncEngineImpl(
      eventStore: eventStore,
      localStateStore: stateStore,
      encryptionService: crypto,
      keyStore: keys,
      getCurrentUserId: () => userId,
      getActiveHomeId: () => _kHomeId,
    );
    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(db),
        homeKeyStoreProvider.overrideWithValue(keys),
        sodiumCryptoServiceProvider.overrideWithValue(crypto),
        eventStoreProvider.overrideWithValue(eventStore),
        localStateStoreProvider.overrideWithValue(stateStore),
        syncEngineProvider.overrideWithValue(engine),
        activeHomeIdProvider.overrideWith(_Home.new),
        partnerProfileProvider.overrideWith(
          () => _Partner(
            PartnerProfileState(userId: partnerId, displayName: partnerName),
          ),
        ),
        authProvider.overrideWith(
          () => _Auth(
            CoveUser(id: userId, email: '$userId@cove.app', displayName: name),
          ),
        ),
      ],
    );
    return _Phone._(db, engine, container);
  }

  SavingsRepository get savings => container.read(savingsRepositoryProvider);
  AccountsController get accounts => container.read(accountsControllerProvider);
  CommitmentsController get commitments =>
      container.read(commitmentsControllerProvider);
  IncomeController get income => container.read(incomeControllerProvider);
  ExpenseController get expenses => container.read(expenseControllerProvider);

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }
}

typedef _PlainEvent = ({
  String id,
  String eventType,
  Map<String, dynamic> payload,
  DateTime createdAt,
  String actorId,
  String encryptedPayload,
});

/// Decrypts every outbox row of [phone] not yet taken, oldest first.
Future<List<_PlainEvent>> _takeOutbox(
  _Phone phone,
  SodiumCryptoService crypto,
  Uint8List homeKey,
) async {
  final rows = await (phone.db.select(phone.db.localOutboxEvents)
        ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
      .get();
  final out = <_PlainEvent>[];
  for (final r in rows) {
    if (!phone.sent.add(r.id)) continue;
    final plain = await crypto.decrypt(
      payload: crypto.deserializeFromTransportString(r.encryptedPayload),
      homeKey: homeKey,
    );
    out.add((
      id: r.id,
      eventType: r.eventType,
      payload: jsonDecode(plain) as Map<String, dynamic>,
      createdAt: r.createdAt,
      actorId: r.actorId,
      encryptedPayload: r.encryptedPayload,
    ));
  }
  return out;
}

int _sec(DateTime d) => d.toUtc().millisecondsSinceEpoch ~/ 1000;

/// What a v18 build's state store does with an inbound event: it records the
/// event id, projects the record types it knows (spends, commitments, their
/// payments, incomes) into the v18 schema, and falls through `default:` for
/// every v19 `saving_*` event and every unknown key.
Future<void> _applyAsV18Phone(
  v18.DatabaseAtV18 db18,
  _PlainEvent e,
) async {
  final seen = await (db18.select(db18.localAppliedEvents)
        ..where((t) => t.id.equals(e.id)))
      .getSingleOrNull();
  if (seen != null) return;
  await db18.into(db18.localAppliedEvents).insert(
        v18.LocalAppliedEventsCompanion.insert(
          id: e.id,
          appliedAt: _sec(e.createdAt),
        ),
      );
  final p = e.payload;
  DateTime date(String key) =>
      DateTime.tryParse(p[key]?.toString() ?? '') ?? e.createdAt;
  switch (e.eventType) {
    case 'expense_logged':
    case 'expense_updated':
      await db18.into(db18.localExpenses).insertOnConflictUpdate(
            v18.LocalExpensesCompanion.insert(
              id: p['id'] as String,
              homeId: _kHomeId,
              title: (p['title'] as String?) ?? 'Spend',
              amount: (p['amount'] as num).toDouble(),
              paidBy: (p['paid_by'] as String?) ?? e.actorId,
              expenseDate: _sec(date('expense_date')),
              category: Value(p['category'] as String?),
              paymentMethod: Value(p['payment_method'] as String?),
              accountRef: Value(p['account_ref'] as String?),
              createdAt: _sec(date('created_at')),
            ),
          );
    case 'subscription_added':
    case 'subscription_updated':
      final id = p['id'] as String;
      final existing = await (db18.select(db18.localSubscriptions)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      await db18.into(db18.localSubscriptions).insertOnConflictUpdate(
            v18.LocalSubscriptionsCompanion.insert(
              id: id,
              homeId: _kHomeId,
              name: (p['name'] as String?) ?? existing?.name ?? 'Commitment',
              amount: (p['amount'] as num?)?.toDouble() ??
                  existing?.amount ??
                  0.0,
              billingCycle: Value((p['billing_cycle'] as String?) ?? 'monthly'),
              nextBillingDate: _sec(date('next_billing_date')),
              category: Value(
                p.containsKey('category')
                    ? p['category'] as String?
                    : existing?.category,
              ),
              isActive: Value((p['is_active'] as bool? ?? true) ? 1 : 0),
              createdBy: Value((p['created_by'] as String?) ?? e.actorId),
              createdAt: existing?.createdAt ?? _sec(e.createdAt),
              kind: Value((p['kind'] as String?) ?? existing?.kind),
              loanType: Value((p['loan_type'] as String?) ?? existing?.loanType),
              lender: Value((p['lender'] as String?) ?? existing?.lender),
              dueDay: Value((p['due_day'] as num?)?.toInt() ?? existing?.dueDay),
              markedHow:
                  Value((p['marked_how'] as String?) ?? existing?.markedHow),
              whoPays: Value((p['who_pays'] as String?) ?? existing?.whoPays),
              totalInstallments: Value(
                (p['total_installments'] as num?)?.toInt() ??
                    existing?.totalInstallments,
              ),
              paidInstallments: Value(
                (p['paid_installments'] as num?)?.toInt() ??
                    existing?.paidInstallments,
              ),
              accountRef:
                  Value((p['account_ref'] as String?) ?? existing?.accountRef),
            ),
          );
    case 'commitment_payment_updated':
      await db18.into(db18.localCommitmentPayments).insertOnConflictUpdate(
            v18.LocalCommitmentPaymentsCompanion.insert(
              id: p['id'] as String,
              subscriptionId: p['subscription_id'] as String,
              dueOn: p['due_on'] as String,
              state: (p['state'] as String?) ?? 'paid',
              paidOn: Value(p['paid_on'] as String?),
              amount: Value((p['amount'] as num?)?.toDouble()),
              source: (p['source'] as String?) ?? 'exact',
              markedBy: Value((p['marked_by'] as String?) ?? e.actorId),
              markedAt: _sec(date('marked_at')),
            ),
          );
    case 'income_created':
    case 'income_updated':
      await db18.into(db18.localIncomes).insertOnConflictUpdate(
            v18.LocalIncomesCompanion.insert(
              id: p['id'] as String,
              homeId: _kHomeId,
              name: (p['name'] as String?) ?? 'Income',
              kind: (p['kind'] as String?) ?? 'monthly',
              category: (p['category'] as String?) ?? 'Salary',
              whoUserId: (p['who_user_id'] as String?) ?? e.actorId,
              dayOfMonth: Value((p['day_of_month'] as num?)?.toInt()),
              startsOn: Value(p['starts_on'] as String?),
              receivedOn: Value(p['received_on'] as String?),
              goalRef: Value(p['goal_ref'] as String?),
              accountRef: Value(p['account_ref'] as String?),
              createdAt: _sec(date('created_at')),
              createdBy: (p['created_by'] as String?) ?? e.actorId,
              updatedAt: _sec(date('updated_at')),
              updatedBy: (p['updated_by'] as String?) ?? e.actorId,
            ),
          );
    default:
      // saving_kind_*, saving_goal_*, saving_plan_*, saving_entry_*,
      // saving_values_*, saving_bring_in_recorded and anything else new: a
      // v18 build has no case for them and moves on.
      break;
  }
}

/// Encrypts a v18-shaped payload and hands it to [to]'s real engine.
Future<void> _sendFromV18(
  _Phone to,
  SodiumCryptoService crypto,
  Uint8List homeKey, {
  required String id,
  required String eventType,
  required Map<String, dynamic> payload,
  required DateTime at,
}) async {
  final enc = crypto.serializeToTransportString(
    await crypto.encrypt(plaintextJson: jsonEncode(payload), homeKey: homeKey),
  );
  await to.engine.handleInboundEvent(<String, dynamic>{
    'id': id,
    'home_id': _kHomeId,
    'actor_id': 'user_ancy',
    'event_type': eventType,
    'encrypted_payload': enc,
    'created_at': at.toUtc().toIso8601String(),
  }, isLiveEvent: false);
}

Clock _ticking(DateTime start) {
  var n = 0;
  return Clock(() => start.add(Duration(seconds: n++)));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('V3.6j item 3: data safety across a v18 phone and a v19 phone', () {
    test(
        'v19 -> v18 and v18 -> v19: no crash, no lost spend, bill, loan, income or SIP; SIP detail survives a v18 edit; no old SIP gains a kind or a goal',
        () async {
      final crypto = SodiumCryptoService();
      final homeKey = crypto.generateHomeKey();
      final verifier = SchemaVerifier(GeneratedHelper());
      final schema18 = await verifier.schemaAt(18);
      final db18 = v18.DatabaseAtV18(schema18.newConnection());
      addTearDown(db18.close);

      await withClock(_ticking(DateTime.utc(2026, 10, 21, 9)), () async {
        final saba = await _Phone.start(
          userId: 'user_saba',
          name: 'Saba',
          partnerId: 'user_ancy',
          partnerName: 'Ancy',
          crypto: crypto,
          homeKey: homeKey,
        );
        addTearDown(saba.dispose);
        // Ancy's v18 build sends with the same Phase 2..5 code paths as
        // today's build, so a phone running today's code (with no Phase 6
        // writes) produces exactly her outbound events.
        final ancySender = await _Phone.start(
          userId: 'user_ancy',
          name: 'Ancy',
          partnerId: 'user_saba',
          partnerName: 'Saba',
          crypto: crypto,
          homeKey: homeKey,
        );
        addTearDown(ancySender.dispose);

        // Shared starting point: Rent, a car loan, the three old SIPs, a spend
        // and a salary, all created on Saba's phone before Phase 6.
        final rent = await saba.commitments.addCommitment(
          kind: CommitmentKind.bill,
          name: 'Rent',
          amount: 85000,
          category: 'Home',
          dueDay: 2,
          whoPays: CommitmentWhoPays.both,
        );
        final car = await saba.commitments.addCommitment(
          kind: CommitmentKind.loan,
          name: 'Car loan',
          amount: 18465,
          dueDay: 10,
          markedHow: CommitmentMarkedHow.auto,
          loanType: CommitmentLoanType.bank,
          lender: 'SBI',
          totalInstallments: 60,
          paidInstallments: 15,
        );
        final oldSipIds = <String>[];
        for (final (name, amount, category) in <(String, double, String)>[
          ('Emergency SIP', 15000, 'SIP'),
          ('Nifty 50 Mutual Fund', 10000, 'Mutual_Funds'),
          ('Gold SIP', 4000, 'Savings'),
        ]) {
          final id = 'old_${oldSipIds.length + 1}';
          oldSipIds.add(id);
          await saba.db.into(saba.db.localSubscriptions).insert(
                LocalSubscriptionsCompanion.insert(
                  id: id,
                  homeId: _kHomeId,
                  name: name,
                  amount: amount,
                  nextBillingDate: DateTime(2026, 10, 25),
                  category: Value(category),
                  createdAt: DateTime.utc(2026, 1, 1),
                  createdBy: const Value('user_saba'),
                ),
              );
          await db18.into(db18.localSubscriptions).insert(
                v18.LocalSubscriptionsCompanion.insert(
                  id: id,
                  homeId: _kHomeId,
                  name: name,
                  amount: amount,
                  nextBillingDate: _sec(DateTime(2026, 10, 25)),
                  category: Value(category),
                  createdAt: _sec(DateTime.utc(2026, 1, 1)),
                  createdBy: const Value('user_saba'),
                ),
              );
        }
        final spend = await saba.expenses.logExpense(
          title: 'Toit',
          amount: 620,
          currency: 'INR',
          expenseDate: DateTime(2026, 10, 10, 20),
          paidBy: 'user_saba',
          category: 'Eating out',
          paymentMethod: 'upi',
        );
        final salary = await saba.income.addMonthlyIncome(
          name: 'Salary',
          category: 'Salary',
          amount: 320000,
          whoUserId: 'user_saba',
          dayOfMonth: 1,
          startsOn: '2026-06-01',
        );
        await db18.into(db18.localHomes).insert(
              v18.LocalHomesCompanion.insert(
                id: _kHomeId,
                name: 'Our Cove',
                currency: const Value('INR'),
                monthlyBudget: const Value(50000.0),
                createdAt: _sec(DateTime.utc(2026, 1, 1)),
                createdBy: 'user_saba',
              ),
            );

        // ---- 1. Saba (v19) does every Phase 6 write. ----
        final ef = await saba.savings.addGoal(
          name: 'Emergency fund',
          targetAmount: 300000,
          isEmergencyFund: true,
          startedOn: '2025-11-01',
        );
        final goa = await saba.savings.addGoal(
          name: 'Goa trip',
          targetAmount: 50000,
          targetMonth: '2027-06',
        );
        // Saba opens the Emergency SIP and gives it a kind, a goal and a folio.
        await saba.savings.editSip(
          subscriptionId: 'old_1',
          kindKey: 'mutual_funds',
          heldWith: 'Groww',
          goalRef: ef.id,
          folio: '4829',
        );
        final goaSip = await saba.savings.addSip(
          name: 'Goa SIP',
          kindKey: 'mutual_funds',
          amount: 10000,
          dueDay: 25,
          howItGoesIn: SavingHowItGoesIn.byYou,
          startsOn: '2026-09-25',
          goalRef: goa.id,
        );
        await saba.savings.recordSipInstalmentPutIn(
          subscriptionId: 'old_1',
          dueOn: '2026-09-25',
          paidOn: '2026-09-25',
        );
        await saba.savings.recordSipInstalmentSkipped(
          subscriptionId: goaSip.id,
          dueOn: '2026-09-25',
        );
        await saba.savings.recordTypedValues(
          asOn: '2026-10-01',
          items: const <TypedKindValueInput>[
            TypedKindValueInput(kindKey: 'mutual_funds', worth: 242500),
          ],
        );
        await saba.savings.bringInHoldings(
          onDate: '2026-10-01',
          items: const <BringInKindInput>[
            BringInKindInput(
              kindKey: 'gold',
              putInAmount: 34000,
              worthToday: 40000,
            ),
          ],
        );
        final gift = await saba.savings.addGoal(
          name: 'Amma & Appa’s gift',
          targetAmount: 5000,
        );
        await saba.savings.addOneTimeSaving(
          kindKey: 'gold',
          amount: 5000,
          onDate: '2026-10-15',
          goalRef: gift.id,
        );
        await saba.savings.markGoalUsed(id: gift.id);
        await saba.savings.raiseEmergencyFundGoal(
          goalId: ef.id,
          newTargetAmount: 892000,
        );

        final fromSaba = await _takeOutbox(saba, crypto, homeKey);
        expect(
          fromSaba.where((e) => e.eventType.startsWith('saving_')),
          isNotEmpty,
        );
        for (final e in fromSaba) {
          await _applyAsV18Phone(db18, e); // must not throw
        }

        // Ancy's v18 phone lost nothing and still reads bills and loans.
        final subs18 = await db18.select(db18.localSubscriptions).get();
        expect(subs18.map((s) => s.id).toSet(), <String>{
          rent.subscriptionId,
          car.subscriptionId,
          ...oldSipIds,
          goaSip.id,
        });
        expect(
          (await db18.select(db18.localExpenses).get()).map((e) => e.id),
          contains(spend),
        );
        expect(
          (await db18.select(db18.localIncomes).get()).map((i) => i.id),
          contains(salary.incomeId),
        );
        final pays18 = await db18.select(db18.localCommitmentPayments).get();
        expect(
          pays18.where(
            (p) => p.subscriptionId == 'old_1' && p.dueOn == '2026-09-25',
          ),
          hasLength(1),
          reason: 'the v18 phone sees the SIP month as put in',
        );

        // ---- 2. Ancy (v18) sends back. ----
        final ancySpend = await ancySender.expenses.logExpense(
          title: 'Morning coffee',
          amount: 240,
          currency: 'INR',
          expenseDate: DateTime(2026, 10, 21, 8),
          paidBy: 'user_ancy',
          category: 'Eating out',
          paymentMethod: 'upi',
        );
        final ancyBill = await ancySender.commitments.addCommitment(
          kind: CommitmentKind.bill,
          name: 'Electricity',
          amount: 5736,
          category: 'Home',
          dueDay: 14,
          whoPays: CommitmentWhoPays.both,
        );
        final ancyLoan = await ancySender.commitments.addCommitment(
          kind: CommitmentKind.loan,
          name: 'Phone EMI',
          amount: 4999,
          dueDay: 5,
          loanType: CommitmentLoanType.merchantEmi,
          lender: 'HDFC',
          totalInstallments: 12,
          paidInstallments: 2,
        );
        final ancyIncome = await ancySender.income.addOneTimeIncome(
          name: 'Bonus',
          amount: 25000,
          whoUserId: 'user_ancy',
          receivedOn: '2026-10-20',
        );
        final fromAncy = await _takeOutbox(ancySender, crypto, homeKey);
        for (final e in fromAncy) {
          await _applyAsV18Phone(db18, e);
          await saba.engine.handleInboundEvent(<String, dynamic>{
            'id': e.id,
            'home_id': _kHomeId,
            'actor_id': e.actorId,
            'event_type': e.eventType,
            'encrypted_payload': e.encryptedPayload,
            'created_at': e.createdAt.toUtc().toIso8601String(),
          }, isLiveEvent: false);
        }

        // Her v2 savings screen edits the Emergency SIP (no plan keys at all)
        // and ticks its October month; she also adds a new SIP on v18.
        await _sendFromV18(
          saba,
          crypto,
          homeKey,
          id: 'ev_v18_sip_edit',
          eventType: 'subscription_updated',
          at: DateTime.utc(2026, 10, 22, 9),
          payload: <String, dynamic>{
            'id': 'old_1',
            'name': 'Emergency SIP',
            'amount': 16000.0,
            'currency': 'INR',
            'billing_cycle': 'monthly',
            'next_billing_date': DateTime(2026, 10, 25).toIso8601String(),
            'category': 'SIP',
            'is_active': true,
          },
        );
        await _sendFromV18(
          saba,
          crypto,
          homeKey,
          id: 'ev_v18_sip_tick',
          eventType: 'commitment_payment_updated',
          at: DateTime.utc(2026, 10, 25, 9),
          payload: <String, dynamic>{
            'id': 'cp_v18_old1_oct',
            'subscription_id': 'old_1',
            'due_on': '2026-10-25',
            'state': 'paid',
            'paid_on': '2026-10-25',
            'amount': 16000.0,
            'source': 'exact',
            'marked_by': 'user_ancy',
            'marked_at': DateTime.utc(2026, 10, 25, 9).toIso8601String(),
          },
        );
        await _sendFromV18(
          saba,
          crypto,
          homeKey,
          id: 'ev_v18_new_sip',
          eventType: 'subscription_added',
          at: DateTime.utc(2026, 10, 25, 10),
          payload: <String, dynamic>{
            'id': 'v18_silver_sip',
            'name': 'Silver SIP',
            'amount': 2000.0,
            'currency': 'INR',
            'billing_cycle': 'monthly',
            'next_billing_date': DateTime(2026, 11, 5).toIso8601String(),
            'category': 'SIP',
            'is_active': true,
            'created_by': 'user_ancy',
          },
        );

        // Saba's v19 phone: nothing lost.
        final subs19 = await saba.db.select(saba.db.localSubscriptions).get();
        expect(subs19.map((s) => s.id).toSet(), <String>{
          rent.subscriptionId,
          car.subscriptionId,
          ...oldSipIds,
          goaSip.id,
          ancyBill.subscriptionId,
          ancyLoan.subscriptionId,
          'v18_silver_sip',
        });
        final exps19 = await saba.db.select(saba.db.localExpenses).get();
        expect(exps19.map((e) => e.id), containsAll(<String>[spend, ancySpend]));
        final incs19 = await saba.db.select(saba.db.localIncomes).get();
        expect(
          incs19.map((i) => i.id),
          containsAll(<String>[salary.incomeId, ancyIncome.incomeId]),
        );

        // The v18 edit changed the amount and kept the v19 detail.
        final old1 = subs19.firstWhere((s) => s.id == 'old_1');
        expect(old1.amount, 16000.0);
        final plan1 = await saba.db.getSavingPlanBySubscriptionId('old_1');
        expect(plan1, isNotNull);
        expect(plan1!.kindKey, 'mutual_funds');
        expect(plan1.goalRef, ef.id);
        expect(plan1.folio, '4829');

        // No SIP gained a kind or a goal by itself: only the one Saba opened
        // and the one he added have plans.
        final plans = await saba.db.getSavingPlansForHome(_kHomeId);
        expect(
          plans.map((p) => p.subscriptionId).toSet(),
          <String>{'old_1', goaSip.id},
        );
        final sips = resolveAllSavingSips(
          subscriptions: subs19.where(isSavingsCommitment),
          plans: plans,
          homeCreatorId: 'user_saba',
        );
        for (final id in <String>['old_2', 'old_3', 'v18_silver_sip']) {
          final sip = sips.firstWhere((s) => s.subscription.id == id);
          expect(sip.kindKey, isNull, reason: id);
          expect(sip.goalRef, isNull, reason: id);
        }
        // SIPs stay out of Bills and Loans on both phones.
        for (final s in subs19.where(isSavingsCommitment)) {
          expect(
            resolveEffectiveCommitmentKind(s, homeCreatorId: 'user_saba'),
            isNull,
            reason: s.name,
          );
        }

        // Savings totals on v19: the September put in is counted once; the
        // gift's money left with Mark it used; the raise held.
        final entries = await saba.db.getSavingEntries(_kHomeId);
        expect(
          entries.where(
            (e) => e.subscriptionRef == 'old_1' && e.dueOn == '2026-09-25',
          ),
          hasLength(1),
        );
        final giftNet = entries
            .where((e) => e.goalRef == gift.id)
            .fold<double>(0, (s, e) => s + e.amount);
        expect(giftNet, 0.0);
        expect((await saba.db.getSavingGoalById(ef.id))!.targetAmount, 892000.0);
        expect((await saba.db.getSavingGoalById(gift.id))!.usedOn, isNotNull);

        // Ancy's own v18 phone also kept her new records.
        final subs18After = await db18.select(db18.localSubscriptions).get();
        expect(
          subs18After.map((s) => s.id),
          containsAll(<String>[ancyBill.subscriptionId, ancyLoan.subscriptionId]),
        );
      });
    });

    test(
        'no stored text anywhere (every column of every table, outbox plaintext, backup export) has more than four digits of a folio or account number',
        () async {
      final crypto = SodiumCryptoService();
      final homeKey = crypto.generateHomeKey();
      await withClock(_ticking(DateTime.utc(2026, 10, 21, 9)), () async {
        final phone = await _Phone.start(
          userId: 'user_saba',
          name: 'Saba',
          partnerId: 'user_ancy',
          partnerName: 'Ancy',
          crypto: crypto,
          homeKey: homeKey,
        );
        addTearDown(phone.dispose);

        const forbidden = <String>[
          '12345',
          '48291234',
          '123456789012',
          '4829 1234 5678',
          '4829-1234-5678',
          '91234567/89',
        ];
        final bank = await phone.accounts.addAccount(
          kind: AccountKind.bank,
          nickname: 'Bank',
          last4: '7781',
        );
        final sip = await phone.savings.addSip(
          name: 'Nifty 50 SIP',
          kindKey: 'mutual_funds',
          amount: 10000,
          dueDay: 25,
          startsOn: '2026-09-25',
          accountRef: bank.accountId,
          fundName: 'UTI Nifty 50 Index',
          folio: '4829',
        );

        // Every write path refuses a longer folio, and says nothing about it.
        for (final bad in forbidden) {
          expect(isValidSavingFolioLast4(bad), isFalse, reason: bad);
          await expectLater(
            () => phone.savings.addSip(
              name: 'Another SIP',
              kindKey: 'mutual_funds',
              amount: 5000,
              dueDay: 5,
              startsOn: '2026-10-05',
              folio: bad,
            ),
            throwsA(
              isA<ArgumentError>().having(
                (e) => e.invalidValue,
                'invalidValue',
                '<redacted>',
              ),
            ),
          );
          await expectLater(
            () => phone.savings.editSip(subscriptionId: sip.id, folio: bad),
            throwsA(isA<ArgumentError>()),
          );
        }
        // SQLite refuses it too, even if a write path were to forget.
        await expectLater(
          () => phone.db.customStatement(
            "UPDATE local_saving_plans SET folio = '12345' "
            "WHERE subscription_id = '${sip.id}'",
          ),
          throwsA(anything),
        );
        expect(
          (await phone.db.getSavingPlanBySubscriptionId(sip.id))!.folio,
          '4829',
        );

        await phone.savings.bringInHoldings(
          onDate: '2026-10-01',
          items: const <BringInKindInput>[
            BringInKindInput(
              kindKey: 'mutual_funds',
              heldWith: 'Groww',
              putInAmount: 165000,
              worthToday: 178000,
            ),
          ],
        );

        final fourDigits = RegExp(r'^\d{4}$');
        final longRun = RegExp(r'\d{5,}');
        final uuid = RegExp(
          r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
          caseSensitive: false,
        );
        const userText = <String>{
          'name',
          'nickname',
          'title',
          'notes',
          'note',
          'held_with',
          'fund_name',
          'lender',
          'source',
        };
        void checkText(String where, String col, Object? val) {
          if (val is! String) return;
          if (col == 'folio' || col == 'last4' || col == 'loan_account_last4') {
            expect(fourDigits.hasMatch(val), isTrue, reason: '$where.$col');
          }
          for (final bad in forbidden) {
            expect(val.contains(bad), isFalse, reason: '$where.$col: $val');
          }
          if (userText.contains(col)) {
            expect(
              longRun.hasMatch(val.replaceAll(uuid, '')),
              isFalse,
              reason: '$where.$col: $val',
            );
          }
        }

        for (final table in phone.db.allTables) {
          final rows = await phone.db
              .customSelect('SELECT * FROM "${table.actualTableName}"')
              .get();
          for (final row in rows) {
            for (final entry in row.data.entries) {
              checkText(table.actualTableName, entry.key, entry.value);
            }
          }
        }

        for (final e in await _takeOutbox(phone, crypto, homeKey)) {
          void walk(Map<String, dynamic> m) {
            for (final entry in m.entries) {
              final v = entry.value;
              if (v is Map<String, dynamic>) {
                walk(v);
              } else {
                checkText('outbox:${e.eventType}', entry.key, v);
              }
            }
          }

          walk(e.payload);
        }

        final backup = await BackupSnapshotService(
          db: phone.db,
          keyStore: _MemoryKeyStore()..saveKey(_kHomeId, homeKey),
        ).export();
        final tables = backup['tables'] as Map;
        for (final t in tables.entries) {
          for (final row in (t.value as List)) {
            for (final entry in (row as Map).entries) {
              checkText('backup:${t.key}', entry.key as String, entry.value);
            }
          }
        }
        expect((tables['local_saving_plans'] as List), hasLength(1));
      });
    });
  });
}
