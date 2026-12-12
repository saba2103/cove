import 'dart:convert';

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/money/money_sources.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import '../drift/generated/schema_v18.dart' as v18;

class _TestAuthNotifier extends AuthNotifier {
  final CoveUser? _user;
  _TestAuthNotifier(this._user);

  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(_user);
}

class _TestActiveHomeNotifier extends ActiveHomeNotifier {
  final String? _homeId;
  _TestActiveHomeNotifier(this._homeId);

  @override
  String? build() => _homeId;
}

class _TestPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState _profile;
  _TestPartnerProfileNotifier(this._profile);

  @override
  PartnerProfileState build() => _profile;
}

/// Simulates a schema-v18 `AppDatabase` (`schemaVersion == 18`, 29 tables) so
/// `BackupSnapshotService.restore` can be exercised on a v18 build.
class _SimulatedAppDatabaseAtV18 extends AppDatabase {
  _SimulatedAppDatabaseAtV18(super.executor);

  static const Set<String> _postV18Tables = <String>{
    'local_saving_kinds',
    'local_saving_goals',
    'local_saving_plans',
    'local_saving_entries',
    'local_saving_values',
    'local_time_asks',
    'local_routine_ticks',
    'local_routine_skips',
    'local_routine_owner_overrides',
    'local_habit_rest_days',
    'local_mood_entries',
    'local_good_things',
    'local_mood_attachments',
    'local_doc_folders',
    'local_papers',
    'local_paper_versions',
    'local_paper_files',
    'local_file_transfers',
    'local_unshared_entries',
  };

  @override
  int get schemaVersion => 18;

  /// Reads subscriptions without naming the v20 column the v18 file lacks.
  Future<List<LocalSubscription>> v18Subscriptions() async {
    final rows =
        await customSelect('SELECT * FROM local_subscriptions;').get();
    return rows.map((r) => localSubscriptions.map(r.data)).toList();
  }

  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      super.allTables.where((t) => !_postV18Tables.contains(t.actualTableName));

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
}

Future<void> _seedHome(
  AppDatabase db, {
  String homeId = 'home_1',
  String createdBy = 'user_saba',
}) async {
  await db.into(db.localHomes).insertOnConflictUpdate(
        LocalHomesCompanion.insert(
          id: homeId,
          name: 'Our Cove',
          currency: const Value('INR'),
          monthlyBudget: const Value(50000.0),
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: createdBy,
        ),
      );
}

ProviderContainer _buildContainer({
  required AppDatabase db,
  required HomeKeyStore keyStore,
  required SodiumCryptoService crypto,
  String homeId = 'home_1',
  String userId = 'user_saba',
  String userName = 'Saba',
  String partnerUserId = 'user_ancy',
  String partnerName = 'Ancy',
  DateTime? clockNow,
}) {
  final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
  final stateStore = LocalStateStoreImpl(db);
  final engine = SyncEngineImpl(
    eventStore: eventStore,
    localStateStore: stateStore,
    encryptionService: crypto,
    keyStore: keyStore,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => homeId,
  );

  return ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventStore),
      localStateStoreProvider.overrideWithValue(stateStore),
      syncEngineProvider.overrideWithValue(engine),
      activeHomeIdProvider.overrideWith(() => _TestActiveHomeNotifier(homeId)),
      authProvider.overrideWith(
        () => _TestAuthNotifier(
          CoveUser(
            id: userId,
            email: '$userId@cove.app',
            displayName: userName,
          ),
        ),
      ),
      partnerProfileProvider.overrideWith(
        () => _TestPartnerProfileNotifier(
          PartnerProfileState(
            userId: partnerUserId,
            displayName: partnerName,
          ),
        ),
      ),
      if (clockNow != null) homeClockNowProvider.overrideWithValue(clockNow),
    ],
  );
}

Future<void> _relayEncryptedOutbox({
  required AppDatabase fromDb,
  required LocalStateStoreImpl toStore,
  required SodiumCryptoService crypto,
  required Uint8List homeKey,
}) async {
  final outbox = await (fromDb.select(fromDb.localOutboxEvents)
        ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
      .get();
  for (final row in outbox) {
    final enc = crypto.deserializeFromTransportString(row.encryptedPayload);
    final plainStr = await crypto.decrypt(payload: enc, homeKey: homeKey);
    final plain = jsonDecode(plainStr) as Map<String, dynamic>;
    await toStore.applyEvent(
      eventId: row.id,
      homeId: row.homeId,
      eventType: row.eventType,
      payload: plain,
      timestamp: row.createdAt,
      authorId: row.actorId,
    );
  }
}

/// Simulates a schema-v18 `LocalStateStore` receiving inbound relay events from
/// a schema-v19 partner phone:
/// - Records every inbound `eventId` in `local_applied_events`.
/// - Ignores unknown `saving_*` events cleanly via `default: break;` without crashing.
/// - Projects `expense_logged`, `subscription_added`, `subscription_updated`,
///   `subscription_deleted`, `commitment_payment_updated`, and
///   `commitment_payment_deleted` into v18's schema so bills, loans, spends,
///   and SIP commitments keep working.
Future<void> _applyEventAsSimulatedV18Store({
  required v18.DatabaseAtV18 db18,
  required String eventId,
  required String homeId,
  required String eventType,
  required Map<String, dynamic> payload,
  required DateTime timestamp,
  required String authorId,
}) async {
  final already = await (db18.select(db18.localAppliedEvents)
        ..where((t) => t.id.equals(eventId)))
      .getSingleOrNull();
  if (already != null) return;

  await db18.into(db18.localAppliedEvents).insertOnConflictUpdate(
        v18.LocalAppliedEventsCompanion.insert(
          id: eventId,
          appliedAt: timestamp.toUtc().millisecondsSinceEpoch ~/ 1000,
        ),
      );

  final tombstones = await db18.select(db18.localDeletedTombstones).get();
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
      await db18.into(db18.localExpenses).insertOnConflictUpdate(
            v18.LocalExpensesCompanion.insert(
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
              accountRef: Value(payload['account_ref'] as String?),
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
      final closedAt =
          DateTime.tryParse(payload['closed_at']?.toString() ?? '');
      await db18.into(db18.localSubscriptions).insertOnConflictUpdate(
            v18.LocalSubscriptionsCompanion.insert(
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
              kind: Value(payload['kind'] as String?),
              loanType: Value(payload['loan_type'] as String?),
              lender: Value(payload['lender'] as String?),
              dueDay: Value((payload['due_day'] as num?)?.toInt()),
              markedHow: Value(payload['marked_how'] as String?),
              whoPays: Value(payload['who_pays'] as String?),
              accountRef: Value(payload['account_ref'] as String?),
              closedAt: Value(
                closedAt == null
                    ? null
                    : closedAt.toUtc().millisecondsSinceEpoch ~/ 1000,
              ),
            ),
          );
      break;

    case 'commitment_payment_updated':
      final payId = payload['id'] as String?;
      final subId = payload['subscription_id'] as String?;
      final dueOn = payload['due_on'] as String?;
      if (payId == null || subId == null || dueOn == null) break;
      final markedAt =
          DateTime.tryParse(payload['marked_at']?.toString() ?? '') ??
              timestamp;
      await db18.into(db18.localCommitmentPayments).insertOnConflictUpdate(
            v18.LocalCommitmentPaymentsCompanion.insert(
              id: payId,
              subscriptionId: subId,
              dueOn: dueOn,
              state: (payload['state'] as String?) ?? 'paid',
              paidOn: Value(payload['paid_on'] as String?),
              amount: Value((payload['amount'] as num?)?.toDouble()),
              source: (payload['source'] as String?) ?? 'exact',
              markedBy: Value((payload['marked_by'] as String?) ?? authorId),
              markedAt: markedAt.toUtc().millisecondsSinceEpoch ~/ 1000,
            ),
          );
      break;

    default:
      // All v19 `saving_*` events hit `default: break;` on a v18 build!
      break;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  // ===========================================================================
  // 1. LEGACY SIP READING RULE & BILLS / LOANS ISOLATION (`V3.6a` item 1)
  // ===========================================================================
  group('V3.6a item 1: legacy savings commitments reading rule & Bills/Loans isolation', () {
    test(
        'existing savings commitments without LocalSavingPlans read as "SIP, kind not set", count in Saved from pay & Coming up, stay out of Bills & Loans, and gain a plan row only when opened/edited',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db, homeId: V3SavingsFixture.homeId);

      // Seed the full 44 commitments from V3CommitmentFixtures.today() (22 bills,
      // 19 loans, and the 3 legacy savings commitments sav_1, sav_2, sav_3) with
      // ZERO LocalSavingPlans rows.
      final fixture = V3CommitmentFixtures.today();
      await db.batch((b) {
        b.insertAll(db.localSubscriptions, fixture.subscriptions);
        b.insertAll(db.localCommitmentPayments, fixture.payments);
      });

      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey(V3SavingsFixture.homeId, crypto.generateHomeKey());
      final container = _buildContainer(
        db: db,
        keyStore: keys,
        crypto: crypto,
        homeId: V3SavingsFixture.homeId,
        clockNow: DateTime(2026, 10, 21, 18, 30),
      );
      addTearDown(container.dispose);

      // Attach listeners (matching widget ref.watch in Riverpod 3) and wait for
      // live SQLite stream providers to emit their initial snapshot.
      final plansSub = container.listen(activeHomeSavingPlansProvider, (_, _) {});
      final entriesSub =
          container.listen(activeHomeSavingEntriesProvider, (_, _) {});
      addTearDown(plansSub.close);
      addTearDown(entriesSub.close);
      await container.read(activeHomeSavingPlansProvider.future);
      await container.read(activeHomeSavingEntriesProvider.future);

      expect(await db.getSavingPlansForHome(V3SavingsFixture.homeId), isEmpty);

      final subs = await db.select(db.localSubscriptions).get();
      final sips = resolveAllSavingSips(
        subscriptions: subs,
        plans: const <LocalSavingPlan>[],
        kindRows: const <LocalSavingKind>[],
        homeCreatorId: 'user_saba',
      );
      expect(sips.map((s) => s.subscriptionId).toList(), <String>[
        'sav_1',
        'sav_2',
        'sav_3',
      ]);
      for (final sip in sips) {
        expect(sip.isKindUnset, isTrue);
        expect(sip.kindKey, isNull);
        expect(sip.kindDisplayLabel, 'SIP, kind not set');
      }

      // Still counts in "Saved from pay" (15,000 + 10,000 + 4,000 = ₹29,000)
      // and "Coming up":
      final savedPaise = computeSavedFromPayMonthPaise(
        month: '2026-10',
        sips: sips,
        payments: fixture.payments,
        entries: const <LocalSavingEntry>[],
      );
      expect(savedPaise, 2900000);
      final upcoming = computeUpcomingSipItems(
        sips: sips,
        payments: fixture.payments,
        entries: const <LocalSavingEntry>[],
        goals: const <LocalSavingGoal>[],
        now: DateTime(2026, 10, 21, 18, 30),
      );
      expect(upcoming, hasLength(3));
      expect(
        upcoming.every((u) => u.subtitleKindLabel == 'SIP, kind not set'),
        isTrue,
      );

      // Bills & Loans strictly exclude all 3 SIPs:
      final bills = computeBillsOverview(
        subscriptions: subs,
        payments: fixture.payments,
        month: '2026-10',
        now: DateTime(2026, 10, 21, 18, 30),
        homeCreatorId: 'user_saba',
      );
      expect(bills.totalThisMonth, closeTo(145907, 0.01));
      final loans = computeLoansOverview(
        subscriptions: subs,
        payments: fixture.payments,
        now: DateTime(2026, 10, 21, 18, 30),
        regularPay: 510000,
        viewerLabel: 'You',
        partnerLabel: 'Ancy',
        homeCreatorId: 'user_saba',
      );
      expect(loans.activeLoanCount, 19);

      // Opening/editing sav_1 writes a LocalSavingPlans row ONLY for sav_1;
      // sav_2 and sav_3 remain unconfigured until opened.
      final repo = container.read(savingsRepositoryProvider);
      final editRes = await repo.editSip(
        subscriptionId: 'sav_1',
        kindKey: 'mutual_funds',
        heldWith: 'Groww',
        fundName: 'Liquid fund',
        folio: '4829',
        howItGoesIn: SavingHowItGoesIn.auto,
        whoPutsIn: SavingPutInBy.both,
        startsOn: '2025-12-25',
      );
      final plansAfter =
          await db.getSavingPlansForHome(V3SavingsFixture.homeId);
      expect(plansAfter, hasLength(1));
      expect(plansAfter.single.subscriptionId, 'sav_1');
      expect(plansAfter.single.kindKey, 'mutual_funds');
      expect(plansAfter.single.folio, '4829');

      final sipsAfter = resolveAllSavingSips(
        subscriptions: await db.select(db.localSubscriptions).get(),
        plans: plansAfter,
        homeCreatorId: 'user_saba',
      );
      expect(
        sipsAfter.firstWhere((s) => s.subscriptionId == 'sav_1').isKindUnset,
        isFalse,
      );
      expect(
        sipsAfter
            .firstWhere((s) => s.subscriptionId == 'sav_1')
            .kindDisplayLabel,
        'Mutual funds',
      );
      expect(
        sipsAfter
            .firstWhere((s) => s.subscriptionId == 'sav_2')
            .kindDisplayLabel,
        'SIP, kind not set',
      );
      expect(
        sipsAfter
            .firstWhere((s) => s.subscriptionId == 'sav_3')
            .kindDisplayLabel,
        'SIP, kind not set',
      );

      // Undo removes the newly created plan row and returns sav_1 to "SIP, kind not set":
      await editRes.undo();
      expect(await db.getSavingPlansForHome(V3SavingsFixture.homeId), isEmpty);
    });
  });

  // ===========================================================================
  // 2. VALIDATION: POSITIVE PAISES & STRICT 4-DIGIT FOLIO (`V3.6a` items 1, 2 & 6)
  // ===========================================================================
  group('V3.6a items 1, 2 & 6: strict positive-amount & four-digit folio rules', () {
    test('rejects zero, negative, sub-half-paisa, NaN, and infinite amounts on every repository write', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db);
      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey('home_1', crypto.generateHomeKey());
      final container = _buildContainer(db: db, keyStore: keys, crypto: crypto);
      addTearDown(container.dispose);

      final repo = container.read(savingsRepositoryProvider);
      await repo.addGoal(
        id: 'g_valid',
        name: 'Goa trip',
        targetAmount: 40000,
      );
      await repo.addOneTimeSaving(
        id: 'e_valid',
        kindKey: 'gold',
        amount: 5000,
        onDate: '2026-10-10',
      );
      await repo.addSip(
        subscriptionId: 'sip_valid',
        kindKey: 'mutual_funds',
        amount: 10000,
        dueDay: 5,
        startsOn: '2026-01-05',
      );

      const badAmounts = <double>[
        0,
        -0.01,
        -500,
        0.004,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ];

      for (final bad in badAmounts) {
        await expectLater(
          () => repo.addGoal(name: 'Bad goal', targetAmount: bad),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.addGoal(
            name: 'Bad already saved',
            targetAmount: 10000,
            alreadySavedAmount: bad,
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.editGoal(id: 'g_valid', targetAmount: bad),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.markGoalUsed(id: 'g_valid', amount: bad),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.addOneTimeSaving(
            kindKey: 'gold',
            amount: bad,
            onDate: '2026-10-10',
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.addOneTimeSaving(
            kindKey: 'gold',
            amount: 1000,
            worthNow: bad,
            onDate: '2026-10-10',
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.editOneTimeSaving(id: 'e_valid', amount: bad),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.addSip(
            kindKey: 'mutual_funds',
            amount: bad,
            dueDay: 5,
            startsOn: '2026-01-05',
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.addSip(
            kindKey: 'mutual_funds',
            amount: 5000,
            worthNow: bad,
            dueDay: 5,
            startsOn: '2026-01-05',
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.editSip(subscriptionId: 'sip_valid', amount: bad),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.recordSipInstalmentPutIn(
            subscriptionId: 'sip_valid',
            dueOn: '2026-10-05',
            amount: bad,
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.recordTypedValues(
            asOn: '2026-10-21',
            items: <TypedKindValueInput>[
              TypedKindValueInput(kindKey: 'gold', worth: bad),
            ],
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.bringInHoldings(
            onDate: '2026-10-21',
            items: <BringInKindInput>[
              BringInKindInput(
                kindKey: 'gold',
                putInAmount: bad,
                worthToday: 1000,
              ),
            ],
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.bringInHoldings(
            onDate: '2026-10-21',
            items: <BringInKindInput>[
              BringInKindInput(
                kindKey: 'gold',
                putInAmount: 1000,
                worthToday: bad,
              ),
            ],
          ),
          throwsArgumentError,
        );
      }

      // Paise-safe rounding works cleanly for exact 2-decimal precision:
      await repo.addOneTimeSaving(
        id: 'e_paise',
        kindKey: 'gold',
        amount: 1234.567,
        onDate: '2026-10-12',
      );
      expect((await db.getSavingEntryById('e_paise'))?.amount, 1234.57);
    });

    test('enforces the four-digit folio rule at validator, repository, sync projection, and SQLite CHECK layers', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db);
      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey('home_1', crypto.generateHomeKey());
      final container = _buildContainer(db: db, keyStore: keys, crypto: crypto);
      addTearDown(container.dispose);

      final repo = container.read(savingsRepositoryProvider);

      // Layer 1: validator
      expect(sanitizeSavingFolioLast4(null), isNull);
      expect(sanitizeSavingFolioLast4('   '), isNull);
      expect(sanitizeSavingFolioLast4('0042'), '0042');
      expect(sanitizeSavingFolioLast4(' 4829 '), '4829');

      const invalidFolios = <String>[
        '1',
        '12',
        '123',
        '12345',
        '1234567890',
        'abcd',
        '12a4',
        '••4829',
        '12 34',
        '١٢٣٤',
      ];
      for (final bad in invalidFolios) {
        expect(() => sanitizeSavingFolioLast4(bad), throwsArgumentError);
      }

      // Layer 2: repository addSip & editSip
      await repo.addSip(
        subscriptionId: 'sip_folio_ok',
        kindKey: 'mutual_funds',
        amount: 10000,
        dueDay: 5,
        startsOn: '2026-01-05',
        folio: '0042',
      );
      expect(
        (await db.getSavingPlanBySubscriptionId('sip_folio_ok'))?.folio,
        '0042',
      );
      for (final bad in invalidFolios) {
        await expectLater(
          () => repo.addSip(
            kindKey: 'mutual_funds',
            amount: 5000,
            dueDay: 10,
            startsOn: '2026-01-10',
            folio: bad,
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => repo.editSip(subscriptionId: 'sip_folio_ok', folio: bad),
          throwsArgumentError,
        );
      }

      // Layer 3: inbound sync projection rejects malformed remote folios
      // without inserting a rogue plan or mutating an existing valid folio!
      final store = LocalStateStoreImpl(db);
      await store.applyEvent(
        eventId: 'evt_tampered_folio_new',
        homeId: 'home_1',
        eventType: SavingEventTypes.planUpserted,
        payload: <String, dynamic>{
          'subscription_id': 'sip_remote_bad',
          'home_id': 'home_1',
          'kind_key': 'mutual_funds',
          'held_with': 'Zerodha Coin',
          'how_it_goes_in': 'auto',
          'starts_on': '2026-01-05',
          'fund_name': 'UTI Nifty 50',
          'folio': '9988776655', // full folio in tampered payload!
          'who_puts_in': 'both',
          'updated_at': DateTime.utc(2028, 1, 1).toIso8601String(),
          'updated_by': 'user_ancy',
        },
        timestamp: DateTime.utc(2028, 1, 1),
        authorId: 'user_ancy',
      );
      await store.applyEvent(
        eventId: 'evt_tampered_folio_upd',
        homeId: 'home_1',
        eventType: SavingEventTypes.planUpserted,
        payload: <String, dynamic>{
          'subscription_id': 'sip_folio_ok',
          'home_id': 'home_1',
          'kind_key': 'mutual_funds',
          'held_with': 'Zerodha Coin',
          'how_it_goes_in': 'auto',
          'starts_on': '2026-01-05',
          'fund_name': 'UTI Nifty 50',
          'folio': '9988776655', // full folio in tampered payload!
          'who_puts_in': 'both',
          'updated_at': DateTime.utc(2028, 1, 1).toIso8601String(),
          'updated_by': 'user_ancy',
        },
        timestamp: DateTime.utc(2028, 1, 1),
        authorId: 'user_ancy',
      );
      expect(
        await db.getSavingPlanBySubscriptionId('sip_remote_bad'),
        isNull,
      );
      expect(
        (await db.getSavingPlanBySubscriptionId('sip_folio_ok'))?.folio,
        '0042',
      );
    });
  });

  // ===========================================================================
  // 3. REPOSITORY WRITES, UNIQUE SIP INSTALMENTS, DELETE & STOP RULES (`V3.6a` items 2 & 6)
  // ===========================================================================
  group('V3.6a items 2 & 6: repository writes, unique SIP instalments, stop vs delete rules, and Undo', () {
    test('goals (add, alreadySaved, edit target clearing reachedOn, close, markGoalUsed negative entry, delete guard, device-local photo)', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db);
      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey('home_1', crypto.generateHomeKey());
      final container = _buildContainer(
        db: db,
        keyStore: keys,
        crypto: crypto,
        clockNow: DateTime(2026, 10, 21, 12, 0),
      );
      addTearDown(container.dispose);

      final repo = container.read(savingsRepositoryProvider);

      // 1. Add goal with alreadySavedAmount -> creates goal + 'bring_in' entry:
      final addRes = await repo.addGoal(
        id: 'goal_gift',
        name: 'Amma & Appa gift',
        targetAmount: 40000,
        targetMonth: '2027-01',
        putInBy: SavingPutInBy.both,
        startedOn: '2026-05-01',
        note: 'Anniversary',
        alreadySavedAmount: 40000,
        alreadySavedKindKey: 'gold',
        alreadySavedHeldWith: 'Tanishq',
      );
      expect((await db.getSavingGoalById('goal_gift'))?.targetAmount, 40000);
      final entriesAfterAdd = await db.getSavingEntries('home_1');
      expect(entriesAfterAdd, hasLength(1));
      expect(entriesAfterAdd.single.source, 'bring_in');
      expect(entriesAfterAdd.single.goalRef, 'goal_gift');

      // Device-local photo store writes zero outbox events!
      final outboxCountBeforePhoto =
          (await db.select(db.localOutboxEvents).get()).length;
      await SavingGoalPhotoStore.setPhotoPath(
        homeId: 'home_1',
        goalId: 'goal_gift',
        localPath: '/local/photos/goal_gift.jpg',
      );
      expect(
        (await db.select(db.localOutboxEvents).get()).length,
        outboxCountBeforePhoto,
      );
      expect(
        await SavingGoalPhotoStore.getPhotoPath(
          homeId: 'home_1',
          goalId: 'goal_gift',
        ),
        '/local/photos/goal_gift.jpg',
      );

      // 2. Mark reached (`closeGoalNow: false`) -> sets reachedOn without closing:
      await repo.closeGoal(
        id: 'goal_gift',
        reachedOn: '2026-10-20',
        closeGoalNow: false,
      );
      expect((await db.getSavingGoalById('goal_gift'))?.reachedOn, '2026-10-20');
      expect((await db.getSavingGoalById('goal_gift'))?.closedAt, isNull);

      // 3. Raising targetAmount above put-in on an open goal clears reachedOn:
      final editTargetRes = await repo.editGoal(
        id: 'goal_gift',
        targetAmount: 55000,
      );
      expect((await db.getSavingGoalById('goal_gift'))?.targetAmount, 55000);
      expect((await db.getSavingGoalById('goal_gift'))?.reachedOn, isNull);
      await editTargetRes.undo();
      expect((await db.getSavingGoalById('goal_gift'))?.targetAmount, 40000);
      expect((await db.getSavingGoalById('goal_gift'))?.reachedOn, '2026-10-20');

      // 4. deleteGoal refuses when entries depend on the goal:
      final refusedDel = await repo.deleteGoal(id: 'goal_gift');
      expect(refusedDel.outcome, GoalDeleteOutcome.hasDependentsOfferClose);
      expect(refusedDel.dependentCount, 1);
      expect(await db.getSavingGoalById('goal_gift'), isNotNull);

      // 5. markGoalUsed writes negative 'used' entry and closes goal; Undo restores both:
      final usedRes = await repo.markGoalUsed(
        id: 'goal_gift',
        usedEntryId: 'entry_gift_used',
        usedOn: '2026-10-21',
        note: 'Bought gold bangles',
      );
      final usedEntry = await db.getSavingEntryById('entry_gift_used');
      expect(usedEntry, isNotNull);
      expect(usedEntry!.amount, -40000.0);
      expect(usedEntry.source, 'used');
      final closedGoal = await db.getSavingGoalById('goal_gift');
      expect(closedGoal?.usedOn, '2026-10-21');
      expect(closedGoal?.closedAt, isNotNull);

      await usedRes.undo();
      expect(await db.getSavingEntryById('entry_gift_used'), isNull);
      expect((await db.getSavingGoalById('goal_gift'))?.closedAt, isNull);

      // 6. Undo of initial addGoal removes both the bring_in entry and the goal:
      await addRes.undo();
      expect(await db.getSavingGoalById('goal_gift'), isNull);
      expect(await db.getSavingEntries('home_1'), isEmpty);

      // 7. Empty goal deletes cleanly and supports Undo:
      await repo.addGoal(
        id: 'goal_empty',
        name: 'Laptop',
        targetAmount: 90000,
      );
      final cleanDel = await repo.deleteGoal(id: 'goal_empty');
      expect(cleanDel.outcome, GoalDeleteOutcome.deleted);
      expect(await db.getSavingGoalById('goal_empty'), isNull);
      await cleanDel.undo();
      expect((await db.getSavingGoalById('goal_empty'))?.name, 'Laptop');
    });

    test('one-time saving, custom kinds, multi-kind typed values, and bringInHoldings (rate-based kinds need no value snapshot)', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db);
      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey('home_1', crypto.generateHomeKey());
      final container = _buildContainer(
        db: db,
        keyStore: keys,
        crypto: crypto,
        clockNow: DateTime(2026, 10, 21, 18, 30),
      );
      addTearDown(container.dispose);

      final repo = container.read(savingsRepositoryProvider);

      // 1. Custom kind + rate override + archive + Undo:
      final customRes = await repo.addCustomKind(
        id: 'kind_reits',
        name: 'REITs',
      );
      expect(
        (await db.getSavingKindByKey('home_1', 'kind_reits'))?.name,
        'REITs',
      );
      final archiveRes = await repo.archiveSavingKind(key: 'kind_reits');
      expect(
        (await db.getSavingKindByKey('home_1', 'kind_reits'))?.archivedAt,
        isNotNull,
      );
      await archiveRes.undo();
      expect(
        (await db.getSavingKindByKey('home_1', 'kind_reits'))?.archivedAt,
        isNull,
      );
      await customRes.undo();
      expect(
        (await db.getSavingKindByKey('home_1', 'kind_reits'))?.archivedAt,
        isNotNull,
      );

      // 2. Bring in what you have: 2 typed-worth kinds + 1 rate-based kind (PPF)
      //    in a single atomic write & outbox event:
      final outboxBeforeBringIn =
          (await db.select(db.localOutboxEvents).get()).length;
      final bringInRes = await repo.bringInHoldings(
        onDate: '2026-10-01',
        items: const <BringInKindInput>[
          BringInKindInput(
            kindKey: 'mutual_funds',
            heldWith: 'Groww',
            putInAmount: 120000,
            worthToday: 135000,
          ),
          BringInKindInput(
            kindKey: 'gold',
            heldWith: 'SGB',
            putInAmount: 40000,
            worthToday: 46500,
            putInBy: SavingPutInBy.ancy,
          ),
          BringInKindInput(
            kindKey: 'ppf',
            heldWith: 'SBI',
            putInAmount: 70000,
            ratePct: 7.1, // no worthToday needed!
            putInBy: SavingPutInBy.you,
          ),
        ],
      );
      final outboxAfterBringIn = await db.select(db.localOutboxEvents).get();
      expect(outboxAfterBringIn.length, outboxBeforeBringIn + 1);
      expect(
        outboxAfterBringIn.last.eventType,
        SavingEventTypes.bringInRecorded,
      );
      expect(bringInRes.entryIds, hasLength(3));
      expect(bringInRes.valueIds, hasLength(2)); // PPF needs no LocalSavingValues row!
      expect((await db.getSavingKindByKey('home_1', 'ppf'))?.ratePct, 7.1);

      // 3. One-time saving after the typed value date adds to worthNow (`latestValue + putInAfter`):
      final oneTimeRes = await repo.addOneTimeSaving(
        id: 'ot_mf_oct15',
        kindKey: 'mutual_funds',
        heldWith: 'Groww',
        amount: 10000,
        onDate: '2026-10-15',
        putInBy: SavingPutInBy.you,
        note: 'Diwali top-up',
      );
      final holdings = computeHoldingsByKind(
        kindRows: await db.getSavingKinds('home_1'),
        entries: await db.getSavingEntries('home_1'),
        values: await db.getSavingValues('home_1'),
        sips: const <ResolvedSavingSip>[],
        now: DateTime(2026, 10, 21),
      );
      final mf = holdings.firstWhere((h) => h.kindKey == 'mutual_funds');
      // Put in: 1,20,000 + 10,000 = 1,30,000; Worth now: 1,35,000 (1 Oct) + 10,000 (15 Oct) = 1,45,000!
      expect(mf.netPutInPaise, 13000000);
      expect(mf.worthNowPaise, 14500000);

      // Edit one-time saving & Undo:
      final editOt = await repo.editOneTimeSaving(
        id: 'ot_mf_oct15',
        amount: 15000,
      );
      expect((await db.getSavingEntryById('ot_mf_oct15'))?.amount, 15000.0);
      await editOt.undo();
      expect((await db.getSavingEntryById('ot_mf_oct15'))?.amount, 10000.0);

      // 4. Multi-kind typed values in a single write (`saving_values_updated`):
      final outboxBeforeVals =
          (await db.select(db.localOutboxEvents).get()).length;
      final valsRes = await repo.recordTypedValues(
        asOn: '2026-10-21',
        items: const <TypedKindValueInput>[
          TypedKindValueInput(kindKey: 'mutual_funds', worth: 148200),
          TypedKindValueInput(kindKey: 'gold', worth: 47900),
        ],
      );
      final outboxAfterVals = await db.select(db.localOutboxEvents).get();
      expect(outboxAfterVals.length, outboxBeforeVals + 1);
      expect(outboxAfterVals.last.eventType, SavingEventTypes.valuesUpdated);
      expect(valsRes.valueIds, hasLength(2));

      await valsRes.undo();
      await oneTimeRes.undo();
      await bringInRes.undo();
      expect(await db.getSavingEntries('home_1'), isEmpty);
      expect(await db.getSavingValues('home_1'), isEmpty);
    });

    test('SIP lifecycle: unique instalment per dueOn, skip & catch-up, missed, stop keeps history, and delete refuses when history exists', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db);
      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey('home_1', crypto.generateHomeKey());
      final container = _buildContainer(
        db: db,
        keyStore: keys,
        crypto: crypto,
        clockNow: DateTime(2026, 10, 26, 10, 0),
      );
      addTearDown(container.dispose);

      final repo = container.read(savingsRepositoryProvider);

      await repo.addSip(
        subscriptionId: 'sip_gold',
        name: 'Gold SIP',
        kindKey: 'gold',
        heldWith: 'Tanishq',
        amount: 4000,
        dueDay: 25,
        howItGoesIn: SavingHowItGoesIn.byYou,
        whoPutsIn: SavingPutInBy.ancy,
        startsOn: '2026-08-25',
        folio: '7744',
      );

      // 1. Put in Aug 25 instalment twice -> updates in place, strictly 1 entry & 1 payment!
      await repo.recordSipInstalmentPutIn(
        subscriptionId: 'sip_gold',
        dueOn: '2026-08-25',
        paidOn: '2026-08-25',
      );
      await repo.recordSipInstalmentPutIn(
        subscriptionId: 'sip_gold',
        dueOn: '2026-08-25',
        paidOn: '2026-08-26',
        amount: 4500,
      );
      final augEntries = (await db.getSavingEntries('home_1'))
          .where((e) => e.subscriptionRef == 'sip_gold' && e.dueOn == '2026-08-25')
          .toList();
      expect(augEntries, hasLength(1));
      expect(augEntries.single.amount, 4500.0);
      expect(augEntries.single.onDate, '2026-08-26');

      // 2. Skip Sep 25 -> state == 'skipped', zero entry invented; then catch up!
      await repo.recordSipInstalmentSkipped(
        subscriptionId: 'sip_gold',
        dueOn: '2026-09-25',
      );
      expect(
        (await db.getCommitmentPaymentByDueOn('sip_gold', '2026-09-25'))?.state,
        'skipped',
      );
      expect(
        await db.getSavingEntryBySipDueOn('sip_gold', '2026-09-25'),
        isNull,
      );

      final catchUpRes = await repo.recordSipInstalmentPutIn(
        subscriptionId: 'sip_gold',
        dueOn: '2026-09-25',
        paidOn: '2026-10-02',
      );
      expect(
        (await db.getCommitmentPaymentByDueOn('sip_gold', '2026-09-25'))?.state,
        'paid',
      );
      expect(
        (await db.getSavingEntryBySipDueOn('sip_gold', '2026-09-25'))?.amount,
        4000.0,
      );

      // Undo catch-up returns Sep 25 cleanly to 'skipped' with zero entry!
      await catchUpRes.undo();
      expect(
        (await db.getCommitmentPaymentByDueOn('sip_gold', '2026-09-25'))?.state,
        'skipped',
      );
      expect(
        await db.getSavingEntryBySipDueOn('sip_gold', '2026-09-25'),
        isNull,
      );

      // 3. Missed Oct 25 -> state == 'missed', zero entry:
      await repo.recordSipInstalmentMissed(
        subscriptionId: 'sip_gold',
        dueOn: '2026-10-25',
      );
      expect(
        (await db.getCommitmentPaymentByDueOn('sip_gold', '2026-10-25'))?.state,
        'missed',
      );

      // 4. deleteSip refuses because Aug 25 has put-in history, offering stopInstead():
      final refusedDelete = await repo.deleteSip(subscriptionId: 'sip_gold');
      expect(refusedDelete.outcome, SipDeleteOutcome.hasHistoryOfferStop);
      expect(refusedDelete.dependentEntryCount, greaterThan(0));
      expect((await db.getSubscriptionById('sip_gold'))?.isActive, isTrue);

      // Calling stopInstead() stops the SIP while keeping its plan & Aug 25 history!
      final stopRes = await refusedDelete.stopInstead();
      final stoppedSub = await db.getSubscriptionById('sip_gold');
      expect(stoppedSub?.isActive, isFalse);
      expect(stoppedSub?.closedAt, isNotNull);
      expect(await db.getSavingPlanBySubscriptionId('sip_gold'), isNotNull);
      expect(
        await db.getSavingEntryBySipDueOn('sip_gold', '2026-08-25'),
        isNotNull,
      );

      await stopRes.undo();
      expect((await db.getSubscriptionById('sip_gold'))?.isActive, isTrue);

      // 5. A brand-new SIP with zero put-in history CAN be deleted cleanly:
      await repo.addSip(
        subscriptionId: 'sip_brand_new',
        kindKey: 'mutual_funds',
        amount: 5000,
        dueDay: 10,
        startsOn: '2026-11-10',
      );
      final cleanDel = await repo.deleteSip(subscriptionId: 'sip_brand_new');
      expect(cleanDel.outcome, SipDeleteOutcome.deleted);
      expect(await db.getSubscriptionById('sip_brand_new'), isNull);
      expect(
        await db.getSavingPlanBySubscriptionId('sip_brand_new'),
        isNull,
      );
      await cleanDel.undo();
      expect(await db.getSubscriptionById('sip_brand_new'), isNotNull);
      expect(
        await db.getSavingPlanBySubscriptionId('sip_brand_new'),
        isNotNull,
      );
    });
  });

  // ===========================================================================
  // 4. PRIVATE-COMMITMENT RULE (`V3.6a` items 3 & 6)
  // ===========================================================================
  group('V3.6a items 3 & 6: private SIP commitments remain strictly local', () {
    test('adding, editing, ticking/skipping/missing instalments, stopping, and deleting a private SIP emit ZERO outbox events and stay hidden from partner queries', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db);
      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey('home_1', crypto.generateHomeKey());
      final container = _buildContainer(
        db: db,
        keyStore: keys,
        crypto: crypto,
        userId: 'user_saba',
      );
      addTearDown(container.dispose);

      final repo = container.read(savingsRepositoryProvider);

      await repo.addSip(
        subscriptionId: 'sip_private_1',
        name: 'Personal SIP',
        kindKey: 'mutual_funds',
        heldWith: 'Zerodha',
        amount: 8000,
        dueDay: 15,
        howItGoesIn: SavingHowItGoesIn.byYou,
        whoPutsIn: SavingPutInBy.you,
        startsOn: '2026-09-15',
        folio: '1199',
        isPrivate: true,
      );
      await repo.editSip(
        subscriptionId: 'sip_private_1',
        amount: 9000,
        folio: '2288',
      );
      final putInRes = await repo.recordSipInstalmentPutIn(
        subscriptionId: 'sip_private_1',
        dueOn: '2026-09-15',
      );
      await repo.recordSipInstalmentSkipped(
        subscriptionId: 'sip_private_1',
        dueOn: '2026-10-15',
      );
      await repo.stopSip(subscriptionId: 'sip_private_1');

      // Visible to creator ('user_saba'), hidden from partner ('user_ancy'):
      expect(
        await db.getSavingPlansForHome('home_1', currentUserId: 'user_saba'),
        hasLength(1),
      );
      expect(
        await db.getSavingEntries('home_1', currentUserId: 'user_saba'),
        hasLength(1),
      );
      expect(
        await db.getSavingPlansForHome('home_1', currentUserId: 'user_ancy'),
        isEmpty,
      );
      expect(
        await db.getSavingEntries('home_1', currentUserId: 'user_ancy'),
        isEmpty,
      );

      // Remove put-in via Undo and delete private SIP:
      await putInRes.undo();
      final delRes = await repo.deleteSip(subscriptionId: 'sip_private_1');
      expect(delRes.outcome, SipDeleteOutcome.deleted);

      // STRICT INVARIANT: ZERO outbox events were written across the entire lifecycle!
      expect(await db.select(db.localOutboxEvents).get(), isEmpty);
    });
  });

  // ===========================================================================
  // 5. ENCRYPTED OUTBOX ROUND-TRIP, TWO-DEVICE MERGE & V18 RECEIVER (`V3.6a` items 3, 4 & 6)
  // ===========================================================================
  group('V3.6a items 3, 4 & 6: outbox round-trip, two-device merge, and v18 phone receiving v19 events', () {
    test('XChaCha20-Poly1305 encrypted outbox round-trip & concurrent two-device offline merge converge identically on both phones', () async {
      final dbSaba = AppDatabase(NativeDatabase.memory());
      final dbAncy = AppDatabase(NativeDatabase.memory());
      addTearDown(dbSaba.close);
      addTearDown(dbAncy.close);
      await _seedHome(dbSaba);
      await _seedHome(dbAncy);

      final crypto = SodiumCryptoService();
      final sharedKey = crypto.generateHomeKey();
      final keysSaba = HomeKeyStore();
      final keysAncy = HomeKeyStore();
      await keysSaba.saveKey('home_1', sharedKey);
      await keysAncy.saveKey('home_1', sharedKey);

      final containerSaba = _buildContainer(
        db: dbSaba,
        keyStore: keysSaba,
        crypto: crypto,
        userId: 'user_saba',
      );
      final containerAncy = _buildContainer(
        db: dbAncy,
        keyStore: keysAncy,
        crypto: crypto,
        userId: 'user_ancy',
        userName: 'Ancy',
        partnerUserId: 'user_saba',
        partnerName: 'Saba',
      );
      addTearDown(containerSaba.dispose);
      addTearDown(containerAncy.dispose);

      final repoSaba = containerSaba.read(savingsRepositoryProvider);
      final repoAncy = containerAncy.read(savingsRepositoryProvider);

      // Saba creates a custom kind, a goal, a SIP, a one-time saving, and typed values:
      await repoSaba.addCustomKind(
        id: 'kind_bonds',
        name: 'RBI Bonds',
        ratePct: 8.05,
        nowOverride: DateTime.utc(2026, 10, 1, 9),
      );
      await repoSaba.addGoal(
        id: 'goal_emergency',
        name: 'Emergency fund',
        targetAmount: 300000,
        targetMonth: '2027-05',
        isEmergencyFund: true,
        startedOn: '2025-11-01',
        nowOverride: DateTime.utc(2026, 10, 1, 9, 5),
      );
      await repoSaba.addSip(
        subscriptionId: 'sip_shared_1',
        name: 'Liquid fund SIP',
        kindKey: 'mutual_funds',
        heldWith: 'Groww',
        amount: 15000,
        dueDay: 25,
        howItGoesIn: SavingHowItGoesIn.byYou,
        whoPutsIn: SavingPutInBy.both,
        startsOn: '2026-09-25',
        goalRef: 'goal_emergency',
        folio: '4829',
        nowOverride: DateTime.utc(2026, 10, 1, 9, 10),
      );
      await repoSaba.bringInHoldings(
        onDate: '2026-10-01',
        items: const <BringInKindInput>[
          BringInKindInput(
            kindKey: 'mutual_funds',
            heldWith: 'Groww',
            putInAmount: 165000,
            worthToday: 178000,
            goalRef: 'goal_emergency',
          ),
        ],
        nowOverride: DateTime.utc(2026, 10, 1, 9, 15),
      );

      // Relay Saba -> Ancy so both phones know 'sip_shared_1' & 'goal_emergency':
      final storeSaba = LocalStateStoreImpl(dbSaba);
      final storeAncy = LocalStateStoreImpl(dbAncy);
      await _relayEncryptedOutbox(
        fromDb: dbSaba,
        toStore: storeAncy,
        crypto: crypto,
        homeKey: sharedKey,
      );

      expect(await dbAncy.getSavingGoalById('goal_emergency'), isNotNull);
      expect(
        (await dbAncy.getSavingPlanBySubscriptionId('sip_shared_1'))?.folio,
        '4829',
      );
      expect(
        (await dbAncy.getSavingKindByKey('home_1', 'kind_bonds'))?.ratePct,
        8.05,
      );

      // Offline concurrent edits:
      // - Both Saba (at 10:00) and Ancy (at 10:05) tick the SAME Oct 25 SIP instalment
      //   offline (Ancy enters ₹16,000 at 10:05).
      // - Saba edits goal target to ₹3,20,000 at 10:02; Ancy edits goal target to ₹3,50,000 at 10:06.
      await repoSaba.recordSipInstalmentPutIn(
        subscriptionId: 'sip_shared_1',
        dueOn: '2026-10-25',
        paidOn: '2026-10-25',
        amount: 15000,
        nowOverride: DateTime.utc(2026, 10, 25, 10, 0),
      );
      await repoSaba.editGoal(
        id: 'goal_emergency',
        targetAmount: 320000,
        nowOverride: DateTime.utc(2026, 10, 25, 10, 2),
      );

      await repoAncy.recordSipInstalmentPutIn(
        subscriptionId: 'sip_shared_1',
        dueOn: '2026-10-25',
        paidOn: '2026-10-25',
        amount: 16000,
        nowOverride: DateTime.utc(2026, 10, 25, 10, 5),
      );
      await repoAncy.editGoal(
        id: 'goal_emergency',
        targetAmount: 350000,
        nowOverride: DateTime.utc(2026, 10, 25, 10, 6),
      );
      await repoAncy.recordTypedValues(
        asOn: '2026-10-25',
        items: const <TypedKindValueInput>[
          TypedKindValueInput(
            id: 'val_oct25_mf',
            kindKey: 'mutual_funds',
            worth: 195400,
          ),
        ],
        nowOverride: DateTime.utc(2026, 10, 25, 10, 7),
      );

      // Cross-relay both directions (and replay a second time to prove idempotency):
      await _relayEncryptedOutbox(
        fromDb: dbSaba,
        toStore: storeAncy,
        crypto: crypto,
        homeKey: sharedKey,
      );
      await _relayEncryptedOutbox(
        fromDb: dbAncy,
        toStore: storeSaba,
        crypto: crypto,
        homeKey: sharedKey,
      );
      await _relayEncryptedOutbox(
        fromDb: dbSaba,
        toStore: storeAncy,
        crypto: crypto,
        homeKey: sharedKey,
      );

      // Both phones converge to the exact same state: 1 SIP entry for 2026-10-25
      // at ₹16,000 (Ancy's 10:05 LWW win), goal target ₹3,50,000, and typed value ₹1,95,400!
      final sabaSipEntries = (await dbSaba.getSavingEntries('home_1'))
          .where((e) => e.subscriptionRef == 'sip_shared_1')
          .toList();
      final ancySipEntries = (await dbAncy.getSavingEntries('home_1'))
          .where((e) => e.subscriptionRef == 'sip_shared_1')
          .toList();
      expect(sabaSipEntries, hasLength(1));
      expect(ancySipEntries, hasLength(1));
      expect(sabaSipEntries.single.amount, 16000.0);
      expect(ancySipEntries.single.amount, 16000.0);

      expect(
        (await dbSaba.getSavingGoalById('goal_emergency'))?.targetAmount,
        350000.0,
      );
      expect(
        (await dbAncy.getSavingGoalById('goal_emergency'))?.targetAmount,
        350000.0,
      );
      expect(
        (await dbSaba.getSavingValueById('val_oct25_mf'))?.worth,
        195400.0,
      );
      expect(
        (await dbAncy.getSavingValueById('val_oct25_mf'))?.worth,
        195400.0,
      );
    });

    test('a v18 phone receiving v19 savings events never crashes, keeps showing and marking bills, loans, spends & SIPs, and catches up upon upgrading to v19', () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      final schema18 = await verifier.schemaAt(18);

      // Seed Ancy's v18 phone with a bill, a loan, a spend, and an existing SIP ('sav_1'):
      final db18 = v18.DatabaseAtV18(schema18.newConnection());
      final t1Sec = DateTime.utc(2026, 9, 1).millisecondsSinceEpoch ~/ 1000;
      await db18.into(db18.localHomes).insert(
            v18.LocalHomesCompanion.insert(
              id: 'home_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: t1Sec,
              createdBy: 'user_saba',
            ),
          );
      await db18.into(db18.localSubscriptions).insert(
            v18.LocalSubscriptionsCompanion.insert(
              id: 'bill_rent',
              homeId: 'home_1',
              name: 'Rent',
              amount: 85000.0,
              nextBillingDate:
                  DateTime.utc(2026, 11, 2).millisecondsSinceEpoch ~/ 1000,
              category: const Value('Home'),
              createdAt: t1Sec,
              kind: const Value('bill'),
              dueDay: const Value(2),
              markedHow: const Value('manual'),
              whoPays: const Value('both'),
            ),
          );
      await db18.into(db18.localSubscriptions).insert(
            v18.LocalSubscriptionsCompanion.insert(
              id: 'loan_car',
              homeId: 'home_1',
              name: 'Car loan',
              amount: 18400.0,
              nextBillingDate:
                  DateTime.utc(2026, 11, 5).millisecondsSinceEpoch ~/ 1000,
              category: const Value('EMI'),
              createdAt: t1Sec,
              kind: const Value('loan'),
              loanType: const Value('bank'),
              lender: const Value('HDFC Bank'),
              dueDay: const Value(5),
              markedHow: const Value('auto'),
              whoPays: const Value('you'),
            ),
          );
      await db18.into(db18.localSubscriptions).insert(
            v18.LocalSubscriptionsCompanion.insert(
              id: 'sav_1',
              homeId: 'home_1',
              name: 'Liquid fund SIP',
              amount: 15000.0,
              nextBillingDate:
                  DateTime.utc(2026, 10, 25).millisecondsSinceEpoch ~/ 1000,
              category: const Value('SIP'),
              createdAt: t1Sec,
            ),
          );

      // Saba on v19 emits every new saving_* event + edits sav_1 + adds a new SIP 'sav_new':
      final dbSaba = AppDatabase(NativeDatabase.memory());
      addTearDown(dbSaba.close);
      await _seedHome(dbSaba);
      await dbSaba.into(dbSaba.localSubscriptions).insert(
            LocalSubscriptionsCompanion.insert(
              id: 'sav_1',
              homeId: 'home_1',
              name: 'Liquid fund SIP',
              amount: 15000.0,
              nextBillingDate: DateTime.utc(2026, 10, 25),
              category: const Value('SIP'),
              createdAt: DateTime.utc(2026, 9, 1),
            ),
          );

      final crypto = SodiumCryptoService();
      final sharedKey = crypto.generateHomeKey();
      final keysSaba = HomeKeyStore();
      await keysSaba.saveKey('home_1', sharedKey);
      final containerSaba = _buildContainer(
        db: dbSaba,
        keyStore: keysSaba,
        crypto: crypto,
        userId: 'user_saba',
      );
      addTearDown(containerSaba.dispose);
      final repoSaba = containerSaba.read(savingsRepositoryProvider);

      await repoSaba.addGoal(
        id: 'goal_ef',
        name: 'Emergency fund',
        targetAmount: 300000,
        isEmergencyFund: true,
        nowOverride: DateTime.utc(2026, 10, 10, 9),
      );
      await repoSaba.editSip(
        subscriptionId: 'sav_1',
        kindKey: 'mutual_funds',
        heldWith: 'Groww',
        goalRef: 'goal_ef',
        folio: '4829',
        nowOverride: DateTime.utc(2026, 10, 10, 9, 5),
      );
      await repoSaba.addSip(
        subscriptionId: 'sav_new',
        name: 'Nifty 50 SIP',
        kindKey: 'mutual_funds',
        heldWith: 'Zerodha',
        amount: 10000,
        dueDay: 12,
        startsOn: '2026-10-12',
        nowOverride: DateTime.utc(2026, 10, 10, 9, 10),
      );
      await repoSaba.recordSipInstalmentPutIn(
        subscriptionId: 'sav_1',
        dueOn: '2026-10-25',
        paidOn: '2026-10-25',
        nowOverride: DateTime.utc(2026, 10, 25, 10),
      );
      await repoSaba.addOneTimeSaving(
        id: 'ot_gold_1',
        kindKey: 'gold',
        amount: 12000,
        onDate: '2026-10-18',
        worthNow: 45000,
        nowOverride: DateTime.utc(2026, 10, 18, 12),
      );

      // Deliver every encrypted outbox event to Ancy's simulated v18 phone:
      final outboxSaba = await (dbSaba.select(dbSaba.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      final relayEvents = <({
        String id,
        String homeId,
        String eventType,
        Map<String, dynamic> payload,
        DateTime createdAt,
        String authorId,
      })>[];

      for (final row in outboxSaba) {
        final enc = crypto.deserializeFromTransportString(row.encryptedPayload);
        final plainStr = await crypto.decrypt(payload: enc, homeKey: sharedKey);
        final plain = jsonDecode(plainStr) as Map<String, dynamic>;
        relayEvents.add((
          id: row.id,
          homeId: row.homeId,
          eventType: row.eventType,
          payload: plain,
          createdAt: row.createdAt,
          authorId: row.actorId,
        ));
        await _applyEventAsSimulatedV18Store(
          db18: db18,
          eventId: row.id,
          homeId: row.homeId,
          eventType: row.eventType,
          payload: plain,
          timestamp: row.createdAt,
          authorId: row.actorId,
        );
      }
      await db18.close();

      // Open Ancy's v18 SQLite DB via `_SimulatedAppDatabaseAtV18` and verify
      // bills, loans, and SIP commitments still read & mark cleanly without
      // any SIP leaking into Bills or Loans!
      final appV18 = _SimulatedAppDatabaseAtV18(schema18.newConnection());
      final v18Subs = await appV18.v18Subscriptions();
      expect(v18Subs, hasLength(4)); // Rent, Car loan, sav_1, sav_new
      final v18Payments = await appV18.getCommitmentPaymentsForHome('home_1');

      final v18Bills = computeBillsOverview(
        subscriptions: v18Subs,
        payments: v18Payments,
        month: '2026-10',
        now: DateTime(2026, 10, 26),
        homeCreatorId: 'user_saba',
      );
      expect(v18Bills.totalThisMonth, closeTo(85000, 0.01));
      final v18Loans = computeLoansOverview(
        subscriptions: v18Subs,
        payments: v18Payments,
        now: DateTime(2026, 10, 26),
        regularPay: 300000,
        viewerLabel: 'Ancy',
        partnerLabel: 'Saba',
        homeCreatorId: 'user_saba',
      );
      expect(v18Loans.activeLoanCount, 1);

      // Ancy marks Rent paid on her v18 phone — works without issue:
      await appV18.into(appV18.localCommitmentPayments).insert(
            LocalCommitmentPaymentsCompanion.insert(
              id: 'cp_rent_oct',
              subscriptionId: 'bill_rent',
              dueOn: '2026-10-02',
              state: 'paid',
              paidOn: const Value('2026-10-02'),
              amount: const Value(85000.0),
              source: 'exact',
              markedBy: const Value('user_ancy'),
              markedAt: DateTime.utc(2026, 10, 26, 11),
            ),
          );
      await appV18.close();

      // Now Ancy upgrades her app from v18 -> v19, and `reconcileUnprojectedV19SavingsEvents`
      // replays the previously ignored `saving_*` events so her phone catches up!
      final upgradedAncy = AppDatabase(schema18.newConnection());
      addTearDown(upgradedAncy.close);
      expect(upgradedAncy.schemaVersion, 24);
      expect(await upgradedAncy.getSavingGoals('home_1'), isEmpty);

      final upgradedStore = LocalStateStoreImpl(upgradedAncy);
      for (final evt in relayEvents) {
        if (evt.eventType.startsWith('saving_')) {
          // Matches `SyncEngineImpl.reconcileUnprojectedV19SavingsEvents`: clear
          // applied marker for unprojected v19 saving_* events and re-project!
          await (upgradedAncy.delete(upgradedAncy.localAppliedEvents)
                ..where((t) => t.id.equals(evt.id)))
              .go();
          await upgradedStore.applyEvent(
            eventId: evt.id,
            homeId: evt.homeId,
            eventType: evt.eventType,
            payload: evt.payload,
            timestamp: evt.createdAt,
            authorId: evt.authorId,
          );
        }
      }

      expect((await upgradedAncy.getSavingGoalById('goal_ef'))?.name, 'Emergency fund');
      expect(
        (await upgradedAncy.getSavingPlanBySubscriptionId('sav_1'))?.folio,
        '4829',
      );
      expect(
        (await upgradedAncy.getSavingPlanBySubscriptionId('sav_new'))?.kindKey,
        'mutual_funds',
      );
      expect(
        (await upgradedAncy.getSavingEntryBySipDueOn('sav_1', '2026-10-25'))
            ?.amount,
        15000.0,
      );
      expect(
        (await upgradedAncy.getSavingEntryById('ot_gold_1'))?.amount,
        12000.0,
      );
      expect(await upgradedAncy.getSavingValues('home_1'), hasLength(1));
    });

    test('encrypted .covebackup round-trips all 5 new v19 savings tables and refuses cleanly on a v18 build', () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'savings backup round trip';

      final sourceDb = AppDatabase(NativeDatabase.memory());
      addTearDown(sourceDb.close);
      await _seedHome(sourceDb);
      final crypto = SodiumCryptoService();
      final homeKey = crypto.generateHomeKey();
      final sourceKeys = HomeKeyStore();
      await sourceKeys.saveKey('home_1', homeKey);

      final container = _buildContainer(
        db: sourceDb,
        keyStore: sourceKeys,
        crypto: crypto,
      );
      addTearDown(container.dispose);
      final repo = container.read(savingsRepositoryProvider);

      await repo.addCustomKind(id: 'kind_sbs', name: 'Sovereign Gold', ratePct: 2.5);
      await repo.addGoal(id: 'goal_sofa', name: 'Sofa', targetAmount: 65000);
      await repo.addSip(
        subscriptionId: 'sip_bak_1',
        kindKey: 'mutual_funds',
        heldWith: 'Groww',
        amount: 12000,
        dueDay: 10,
        startsOn: '2026-09-10',
        goalRef: 'goal_sofa',
        folio: '3344',
      );
      await repo.recordSipInstalmentPutIn(
        subscriptionId: 'sip_bak_1',
        dueOn: '2026-10-10',
        paidOn: '2026-10-10',
      );
      await repo.recordTypedValues(
        asOn: '2026-10-21',
        items: const <TypedKindValueInput>[
          TypedKindValueInput(
            id: 'val_bak_mf',
            kindKey: 'mutual_funds',
            worth: 12800,
          ),
        ],
      );

      final exported = await BackupSnapshotService(
        db: sourceDb,
        keyStore: sourceKeys,
      ).export();
      expect(exported['schemaVersion'], 24);

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealed = BackupCrypto.seal(
        payload: exported,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 20,
        appVersion: '3.0.0-alpha.5+7',
        createdAt: DateTime.utc(2026, 10, 21, 18),
      );
      final opened = await BackupCrypto.open(
        envelopeBytes: sealed,
        passphrase: passphrase,
      );

      final restoredDb = AppDatabase(NativeDatabase.memory());
      addTearDown(restoredDb.close);
      final restoredKeys = HomeKeyStore();
      await BackupSnapshotService(
        db: restoredDb,
        keyStore: restoredKeys,
      ).restore(opened.payload);

      expect(
        (await restoredDb.getSavingKindByKey('home_1', 'kind_sbs'))?.name,
        'Sovereign Gold',
      );
      expect((await restoredDb.getSavingGoalById('goal_sofa'))?.name, 'Sofa');
      expect(
        (await restoredDb.getSavingPlanBySubscriptionId('sip_bak_1'))?.folio,
        '3344',
      );
      expect(
        (await restoredDb.getSavingEntryBySipDueOn('sip_bak_1', '2026-10-10'))
            ?.amount,
        12000.0,
      );
      expect(
        (await restoredDb.getSavingValueById('val_bak_mf'))?.worth,
        12800.0,
      );
      expect(await restoredKeys.getKey('home_1'), equals(homeKey));

      // Refused on a v18 build with BackupFormatException before touching SQLite or keys:
      final verifier = SchemaVerifier(GeneratedHelper());
      final schema18 = await verifier.schemaAt(18);
      final v18Guard = _SimulatedAppDatabaseAtV18(schema18.newConnection());
      addTearDown(v18Guard.close);
      final v18Keys = HomeKeyStore();
      final oldKey = BackupCrypto.randomBytes(32);
      await v18Keys.saveKey('home_1', oldKey);

      await expectLater(
        () => BackupSnapshotService(
          db: v18Guard,
          keyStore: v18Keys,
        ).restore(opened.payload),
        throwsA(isA<BackupFormatException>()),
      );
      expect(await v18Keys.getKey('home_1'), equals(oldKey));
    });
  });

  // ===========================================================================
  // 6. PROVIDERS EQUAL ALL 12 FIXTURES & OVERRIDE COMPATIBILITY (`V3.6a` items 5 & 6)
  // ===========================================================================
  group('V3.6a items 5 & 6: providers equal fixtures across all 12 scenarios & overrides keep working', () {
    test('household fixture (today) matches frames 486-24091, 486-23678 & 486-24469', () {
      final fixture = V3SavingsFixtures.household();
      final container = ProviderContainer(
        overrides: fixture.providerOverrides(),
      );
      addTearDown(container.dispose);

      // 1. Nine kinds in canonical order; PPF (7.1%) and Fixed deposit (7%) have
      //    ratePct set and ZERO LocalSavingValues rows!
      final kinds = container.read(v3SavingKindsProvider);
      expect(kinds, hasLength(9));
      expect(container.read(v3SavingKindByKeyProvider('ppf')).ratePct, 7.1);
      expect(
        container.read(v3SavingKindByKeyProvider('fixed_deposit')).ratePct,
        7.0,
      );
      final values = container.read(v3SavingValuesProvider);
      expect(values, hasLength(7));
      expect(
        values.any((v) => v.kindKey == 'ppf' || v.kindKey == 'fixed_deposit'),
        isFalse,
      );

      // 2. Three active goals: Emergency fund (₹1.8L / ₹3L), Amma & Appa’s gift (₹27.5K / ₹40K), Goa trip (₹0 / ₹50K)
      final goals = container.read(v3ActiveSavingGoalReadModelsProvider);
      expect(goals, hasLength(3));
      final ef = container.read(
        v3SavingGoalByIdProvider(V3SavingsFixture.emergencyGoalId),
      )!;
      expect(ef.savedAmount, 180000.0);
      expect(ef.targetAmount, 300000.0);

      final gift = container.read(
        v3SavingGoalByIdProvider(V3SavingsFixture.giftGoalId),
      )!;
      expect(gift.savedAmount, 27500.0);
      expect(gift.targetAmount, 40000.0);

      final goa = container.read(
        v3SavingGoalByIdProvider(V3SavingsFixture.goaGoalId),
      )!;
      expect(goa.savedAmount, 0.0);
      expect(goa.targetAmount, 50000.0);

      // 3. Three SIPs + Coming up on 21 Oct (25 Oct ₹4,000 By you & 25 Oct ₹15,000 Auto, plus 25 Nov ₹10,000 Auto):
      final sips = container.read(v3SavingSipsProvider);
      expect(sips, hasLength(3));
      final upcoming = container.read(v3UpcomingSavingSipsProvider);
      expect(upcoming, hasLength(3));
      expect(upcoming[0].sip.subscriptionId, 'sav_3'); // manual before auto on 25 Oct!
      expect(upcoming[0].dueOn, '2026-10-25');
      expect(upcoming[1].sip.subscriptionId, 'sav_1');
      expect(upcoming[1].dueOn, '2026-10-25');
      expect(upcoming[2].sip.subscriptionId, 'sav_2');
      expect(upcoming[2].dueOn, '2026-11-25');

      // 4. Holdings across all 9 kinds sum to ₹6,01,000 put in:
      final holdings = container.read(v3HoldingsByKindProvider);
      expect(holdings, hasLength(9));
      final totalPutInPaise =
          holdings.fold<int>(0, (s, h) => s + h.netPutInPaise);
      expect(totalPutInPaise, 60100000); // ₹6,01,000

      // 5. Who put it in: You ₹3,32,000 (55%), Ancy ₹2,69,000 (45%):
      final who = container.read(v3SavingWhoPutInProvider);
      expect(who.youPaise, 33200000);
      expect(who.ancyPaise, 26900000);
      expect(who.youSharePct, 55);
      expect(who.ancySharePct, 45);

      // 6. September & October history in frame 486-24091:
      final entries = container.read(v3SavingEntriesProvider);
      final octEntries =
          entries.where((e) => e.onDate.startsWith('2026-10')).toList();
      expect(octEntries, hasLength(1));
      expect(octEntries.single.amount, 10000.0); // 2 Oct Fixed deposit
      final sepEntries =
          entries.where((e) => e.onDate.startsWith('2026-09')).toList();
      expect(sepEntries, hasLength(3));
      expect(
        sepEntries.fold<double>(0, (s, e) => s + e.amount),
        39000.0, // 15,000 + 4,000 + 20,000 = ₹39,000
      );

      // 7. Replaced Money providers (`v3MoneySavingsSourceProvider` & `v3SavingsGoalsProvider`):
      final moneySnap = container.read(v3CurrentMonthSavingsProvider);
      expect(moneySnap.hasData, isTrue);
      expect(moneySnap.savedThisMonth, 19000.0); // 15,000 + 4,000 in Oct (Goa starts Nov)
      expect(moneySnap.savedSoFar, greaterThan(600000.0));

      final moneyGoals = container.read(v3SavingsGoalsProvider);
      expect(moneyGoals, hasLength(3));
      expect(
        moneyGoals.firstWhere((g) => g.id == 'g1').savedAmount,
        180000.0,
      );
    });

    test('all 12 V3SavingsFixtures scenarios match provider outputs, and abstract MoneySavingsSource / v3SavingsGoalsProvider overrides still work', () {
      for (final fixture in V3SavingsFixtures.allFixtures()) {
        final container = ProviderContainer(
          overrides: fixture.providerOverrides(),
        );
        addTearDown(container.dispose);

        expect(
          container.read(v3SavingKindsProvider),
          equals(fixture.resolvedKinds),
          reason: '${fixture.scenario} kinds',
        );
        expect(
          container.read(v3SavingSipsProvider),
          equals(fixture.resolvedSips),
          reason: '${fixture.scenario} sips',
        );
        expect(
          container.read(v3SavingEntriesProvider),
          equals(fixture.entries),
          reason: '${fixture.scenario} entries',
        );
        expect(
          container.read(v3SavingValuesProvider),
          equals(fixture.values),
          reason: '${fixture.scenario} values',
        );
      }

      // Specific scenario checks required by V3.6a item 5:
      // - none & dayOne -> MoneySavingsSnapshot.noData & empty goals
      for (final emptyFixture in <V3SavingsFixture>[
        V3SavingsFixtures.none(),
        V3SavingsFixtures.dayOne(),
      ]) {
        final c = ProviderContainer(overrides: emptyFixture.providerOverrides());
        addTearDown(c.dispose);
        expect(c.read(v3CurrentMonthSavingsProvider).isNoData, isTrue);
        expect(c.read(v3SavingsGoalsProvider), isEmpty);
        expect(c.read(v3HoldingsByKindProvider), isEmpty);
      }

      // - goalsOnly -> 3 goals, 0 SIPs, 0 holdings
      {
        final c = ProviderContainer(
          overrides: V3SavingsFixtures.goalsOnly().providerOverrides(),
        );
        addTearDown(c.dispose);
        expect(c.read(v3SavingsGoalsProvider), hasLength(3));
        expect(c.read(v3SavingSipsProvider), isEmpty);
        expect(c.read(v3HoldingsByKindProvider), isEmpty);
        expect(c.read(v3CurrentMonthSavingsProvider).hasData, isTrue);
        expect(c.read(v3CurrentMonthSavingsProvider).savedThisMonth, 0.0);
      }

      // - sipsOnly -> 0 goals, 3 SIPs
      {
        final c = ProviderContainer(
          overrides: V3SavingsFixtures.sipsOnly().providerOverrides(),
        );
        addTearDown(c.dispose);
        expect(c.read(v3SavingsGoalsProvider), isEmpty);
        expect(c.read(v3SavingSipsProvider), hasLength(3));
        expect(c.read(v3CurrentMonthSavingsProvider).savedThisMonth, 19000.0);
      }

      // - broughtInOnly -> 0 goals, 0 SIPs, 4 holdings (₹3,20,000 put in, ₹2,85,000 worth)
      {
        final c = ProviderContainer(
          overrides: V3SavingsFixtures.broughtInOnly().providerOverrides(),
        );
        addTearDown(c.dispose);
        expect(c.read(v3SavingsGoalsProvider), isEmpty);
        expect(c.read(v3SavingSipsProvider), isEmpty);
        final h = c.read(v3HoldingsByKindProvider);
        expect(h, hasLength(4));
        expect(h.fold<int>(0, (s, x) => s + x.netPutInPaise), 32000000);
        expect(h.fold<int>(0, (s, x) => s + x.worthNowPaise), 28500000);
      }

      // - missedPayment -> You ₹3,39,500 (55%), Ancy ₹2,76,500 (45%), sav_3 missed
      {
        final c = ProviderContainer(
          overrides: V3SavingsFixtures.missedPayment().providerOverrides(),
        );
        addTearDown(c.dispose);
        final who = c.read(v3SavingWhoPutInProvider);
        expect(who.youPaise, 33950000);
        expect(who.ancyPaise, 27650000);
        final up = c.read(v3UpcomingSavingSipsProvider);
        expect(up.where((u) => u.isMissed).single.sip.subscriptionId, 'sav_3');
      }

      // - monthEnd ('2026-11') -> all 3 SIPs active = ₹29,000 saved from pay
      {
        final c = ProviderContainer(
          overrides: V3SavingsFixtures.monthEnd().providerOverrides(),
        );
        addTearDown(c.dispose);
        expect(c.read(v3CurrentMonthSavingsProvider).savedThisMonth, 29000.0);
      }

      // - oneGoalReached -> Amma & Appa’s gift at ₹40,000 (You 19% / Ancy 81%), reachedOn '2027-01-25'
      {
        final c = ProviderContainer(
          overrides: V3SavingsFixtures.oneGoalReached().providerOverrides(),
        );
        addTearDown(c.dispose);
        final gift = c.read(
          v3SavingGoalByIdProvider(V3SavingsFixture.giftGoalId),
        )!;
        expect(gift.savedAmount, 40000.0);
        expect(gift.isReached, isTrue);
        expect(gift.goal.reachedOn, '2027-01-25');
        expect(gift.whoPutIn.youSharePct, 19);
        expect(gift.whoPutIn.ancySharePct, 81);
      }

      // - oneFundFull -> Emergency fund at ₹3,00,000, reachedOn '2027-05-25'
      {
        final c = ProviderContainer(
          overrides: V3SavingsFixtures.oneFundFull().providerOverrides(),
        );
        addTearDown(c.dispose);
        final ef = c.read(
          v3SavingGoalByIdProvider(V3SavingsFixture.emergencyGoalId),
        )!;
        expect(ef.savedAmount, 300000.0);
        expect(ef.isReached, isTrue);
        expect(ef.goal.reachedOn, '2027-05-25');
      }

      // - Abstract overrides (`ZeroMoneySavingsSource` & `v3SavingsGoalsProvider`) keep working:
      final overrideContainer = ProviderContainer(
        overrides: V3SavingsFixtures.household().providerOverrides(
          savingsSourceOverride: const ZeroMoneySavingsSource(),
          savingsGoalsOverride: const <MoneyGoalSummary>[
            MoneyGoalSummary(id: 'custom_g', name: 'Custom', targetAmount: 1000),
          ],
        ),
      );
      addTearDown(overrideContainer.dispose);
      expect(
        overrideContainer.read(v3CurrentMonthSavingsProvider).isNoData,
        isTrue,
      );
      expect(overrideContainer.read(v3SavingsGoalsProvider), hasLength(1));
      expect(
        overrideContainer.read(v3SavingsGoalsProvider).single.id,
        'custom_g',
      );
    });
  });

  group('V3.6f: a put in and a skip travel to the partner', () {
    test('two devices: Saba puts in October and skips September; Ancy sees the same months, no missed card, and the goal-reached notice says who', () async {
      final dbSaba = AppDatabase(NativeDatabase.memory());
      final dbAncy = AppDatabase(NativeDatabase.memory());
      addTearDown(dbSaba.close);
      addTearDown(dbAncy.close);
      await _seedHome(dbSaba);
      await _seedHome(dbAncy);
      final crypto = SodiumCryptoService();
      final key = crypto.generateHomeKey();
      final keysSaba = HomeKeyStore();
      await keysSaba.saveKey('home_1', key);
      final c = _buildContainer(db: dbSaba, keyStore: keysSaba, crypto: crypto);
      addTearDown(c.dispose);
      final repo = c.read(savingsRepositoryProvider);

      await repo.addGoal(
        id: 'goal_gift',
        name: 'Amma & Appa’s gift',
        targetAmount: 8000,
        startedOn: '2026-08-01',
        nowOverride: DateTime.utc(2026, 8, 1, 9),
      );
      await repo.addSip(
        subscriptionId: 'sip_gift',
        name: 'Gold SIP',
        kindKey: 'gold',
        heldWith: '',
        amount: 4000,
        dueDay: 25,
        howItGoesIn: SavingHowItGoesIn.byYou,
        whoPutsIn: SavingPutInBy.both,
        startsOn: '2026-08-25',
        goalRef: 'goal_gift',
        nowOverride: DateTime.utc(2026, 8, 1, 9, 5),
      );
      await repo.recordSipInstalmentPutIn(
        subscriptionId: 'sip_gift',
        dueOn: '2026-08-25',
        putInBy: SavingPutInBy.you,
        nowOverride: DateTime.utc(2026, 8, 25, 9),
      );
      await repo.recordSipInstalmentSkipped(
        subscriptionId: 'sip_gift',
        dueOn: '2026-09-25',
        nowOverride: DateTime.utc(2026, 9, 26, 9),
      );
      await repo.recordSipInstalmentPutIn(
        subscriptionId: 'sip_gift',
        dueOn: '2026-10-25',
        putInBy: SavingPutInBy.you,
        nowOverride: DateTime.utc(2026, 10, 25, 9),
      );
      await repo.closeGoal(
        id: 'goal_gift',
        closeGoalNow: false,
        reachedOn: '2026-10-25',
        reachedPutInAmount: 8000,
        nowOverride: DateTime.utc(2026, 10, 25, 9, 1),
      );

      await _relayEncryptedOutbox(
        fromDb: dbSaba,
        toStore: LocalStateStoreImpl(dbAncy),
        crypto: crypto,
        homeKey: key,
      );

      for (final db in [dbSaba, dbAncy]) {
        final aug = await db.getCommitmentPaymentByDueOn('sip_gift', '2026-08-25');
        final sep = await db.getCommitmentPaymentByDueOn('sip_gift', '2026-09-25');
        final oct = await db.getCommitmentPaymentByDueOn('sip_gift', '2026-10-25');
        expect(aug?.state, 'paid');
        expect(sep?.state, 'skipped');
        expect(oct?.state, 'paid');
        expect(await db.getSavingEntryBySipDueOn('sip_gift', '2026-09-25'), isNull);
        expect(
          (await db.getSavingEntryBySipDueOn('sip_gift', '2026-10-25'))?.putInBy,
          'you',
        );
        expect((await db.getSavingGoalById('goal_gift'))?.reachedOn, '2026-10-25');
      }

      // Ancy's phone: no missed card for the skipped month.
      final subs = await dbAncy.getSubscriptions('home_1');
      final plans = await dbAncy.getSavingPlansForHome('home_1');
      final sips = resolveAllSavingSips(subscriptions: subs, plans: plans);
      final missed = computeMissedSavingItems(
        sips: sips,
        payments: await dbAncy.getCommitmentPaymentsForHome('home_1'),
        entries: await dbAncy.getSavingEntries('home_1'),
        goals: await dbAncy.getSavingGoals('home_1'),
        now: DateTime(2026, 10, 26, 10),
      );
      expect(missed, isEmpty);

      // The goal-reached event carries the amount; Ancy's copy says who.
      final reachedRow = (await (dbSaba.select(dbSaba.localOutboxEvents)
                ..where((t) => t.eventType.equals('saving_goal_reached')))
              .get())
          .single;
      final plain = jsonDecode(
        await crypto.decrypt(
          payload: crypto.deserializeFromTransportString(reachedRow.encryptedPayload),
          homeKey: key,
        ),
      ) as Map<String, dynamic>;
      expect(plain['put_in_amount'], 8000);
      final ctxAncy = NotificationContext(
        partnerName: 'Saba',
        homeName: 'Our Cove',
        currencySymbol: '₹',
        today: DateTime(2026, 10, 25),
        viewerUserId: 'user_ancy',
      );
      final copy = composeNotification(
        DecryptedEvent(
          id: reachedRow.id,
          homeId: 'home_1',
          eventType: 'saving_goal_reached',
          actorId: 'user_saba',
          payload: plain,
        ),
        ctxAncy,
      );
      expect(copy?.body, 'Amma & Appa’s gift is ready. Saba put in the last of the ₹8,000.');
      // Saba's own event never notifies Saba's other phone.
      expect(
        composeNotification(
          DecryptedEvent(
            eventType: 'saving_goal_reached',
            actorId: 'user_saba',
            payload: plain,
          ),
          NotificationContext(
            partnerName: 'Ancy',
            homeName: 'Our Cove',
            currencySymbol: '₹',
            today: DateTime(2026, 10, 25),
            viewerUserId: 'user_saba',
          ),
        ),
        isNull,
      );
    });

    test('a v18 phone receiving a put in, a skip and a goal reached keeps its SIP months and ignores the rest', () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      final schema18 = await verifier.schemaAt(18);
      final db18 = v18.DatabaseAtV18(schema18.newConnection());
      final t1 = DateTime.utc(2026, 9, 1).millisecondsSinceEpoch ~/ 1000;
      await db18.into(db18.localHomes).insert(
            v18.LocalHomesCompanion.insert(
              id: 'home_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: t1,
              createdBy: 'user_saba',
            ),
          );
      await db18.into(db18.localSubscriptions).insert(
            v18.LocalSubscriptionsCompanion.insert(
              id: 'sav_1',
              homeId: 'home_1',
              name: 'Gold SIP',
              amount: 4000.0,
              nextBillingDate:
                  DateTime.utc(2026, 10, 25).millisecondsSinceEpoch ~/ 1000,
              category: const Value('SIP'),
              createdAt: t1,
            ),
          );

      final dbSaba = AppDatabase(NativeDatabase.memory());
      addTearDown(dbSaba.close);
      await _seedHome(dbSaba);
      await dbSaba.into(dbSaba.localSubscriptions).insert(
            LocalSubscriptionsCompanion.insert(
              id: 'sav_1',
              homeId: 'home_1',
              name: 'Gold SIP',
              amount: 4000.0,
              nextBillingDate: DateTime.utc(2026, 10, 25),
              category: const Value('SIP'),
              createdAt: DateTime.utc(2026, 9, 1),
            ),
          );
      final crypto = SodiumCryptoService();
      final key = crypto.generateHomeKey();
      final keys = HomeKeyStore();
      await keys.saveKey('home_1', key);
      final c = _buildContainer(db: dbSaba, keyStore: keys, crypto: crypto);
      addTearDown(c.dispose);
      final repo = c.read(savingsRepositoryProvider);
      await repo.addGoal(
        id: 'goal_gift',
        name: 'Gift',
        targetAmount: 4000,
        nowOverride: DateTime.utc(2026, 9, 2),
      );
      await repo.recordSipInstalmentSkipped(
        subscriptionId: 'sav_1',
        dueOn: '2026-09-25',
        nowOverride: DateTime.utc(2026, 9, 26),
      );
      await repo.recordSipInstalmentPutIn(
        subscriptionId: 'sav_1',
        dueOn: '2026-10-25',
        nowOverride: DateTime.utc(2026, 10, 25, 9),
      );
      await repo.closeGoal(
        id: 'goal_gift',
        closeGoalNow: false,
        reachedOn: '2026-10-25',
        reachedPutInAmount: 4000,
        nowOverride: DateTime.utc(2026, 10, 25, 9, 1),
      );

      final outbox = await (dbSaba.select(dbSaba.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      for (final row in outbox) {
        final plain = jsonDecode(
          await crypto.decrypt(
            payload: crypto.deserializeFromTransportString(row.encryptedPayload),
            homeKey: key,
          ),
        ) as Map<String, dynamic>;
        await _applyEventAsSimulatedV18Store(
          db18: db18,
          eventId: row.id,
          homeId: row.homeId,
          eventType: row.eventType,
          payload: plain,
          timestamp: row.createdAt,
          authorId: row.actorId,
        );
      }
      await db18.close();

      final appV18 = _SimulatedAppDatabaseAtV18(schema18.newConnection());
      addTearDown(appV18.close);
      final pays = await appV18.getCommitmentPaymentsForHome('home_1');
      expect(
        pays.firstWhere((p) => p.dueOn == '2026-09-25').state,
        'skipped',
      );
      expect(pays.firstWhere((p) => p.dueOn == '2026-10-25').state, 'paid');
      expect(await appV18.v18Subscriptions(), hasLength(1));
    });
  });
}
