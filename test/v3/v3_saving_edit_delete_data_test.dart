// V3.10e: edit and delete SIPs and savings. Data rules: deleting a SIP keeps
// what it put in (Savings and the goal it fed keep that money), Undo restores
// the SIP and its paid months, both phones converge, and only event types a
// v21 phone already knows are sent.
import 'dart:convert';

import 'package:cove/features/auth/auth_controller.dart';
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
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

Future<void> _seedHome(AppDatabase db) async {
  await db.into(db.localHomes).insertOnConflictUpdate(
        LocalHomesCompanion.insert(
          id: 'home_1',
          name: 'Our Cove',
          currency: const Value('INR'),
          monthlyBudget: const Value(50000.0),
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: 'user_saba',
        ),
      );
}

ProviderContainer _buildContainer({
  required AppDatabase db,
  required HomeKeyStore keyStore,
  required SodiumCryptoService crypto,
  required String userId,
  required String partnerUserId,
  required String partnerName,
}) {
  final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
  final stateStore = LocalStateStoreImpl(db);
  final engine = SyncEngineImpl(
    eventStore: eventStore,
    localStateStore: stateStore,
    encryptionService: crypto,
    keyStore: keyStore,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => 'home_1',
  );
  return ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventStore),
      localStateStoreProvider.overrideWithValue(stateStore),
      syncEngineProvider.overrideWithValue(engine),
      activeHomeIdProvider.overrideWith(() => _TestActiveHomeNotifier('home_1')),
      authProvider.overrideWith(
        () => _TestAuthNotifier(
          CoveUser(id: userId, email: '$userId@cove.app', displayName: userId),
        ),
      ),
      partnerProfileProvider.overrideWith(
        () => _TestPartnerProfileNotifier(
          PartnerProfileState(userId: partnerUserId, displayName: partnerName),
        ),
      ),
    ],
  );
}

Future<void> _relay({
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
    final plain = jsonDecode(
      await crypto.decrypt(payload: enc, homeKey: homeKey),
    ) as Map<String, dynamic>;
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

Future<List<LocalSavingEntry>> _entriesFor(AppDatabase db, String subId) =>
    (db.select(db.localSavingEntries)
          ..where((t) => t.subscriptionRef.equals(subId)))
        .get();

Future<List<LocalCommitmentPayment>> _paidFor(AppDatabase db, String subId) async =>
    (await db.getCommitmentPayments(subId))
        .where((p) => p.state == CommitmentPaymentState.paid.wireValue)
        .toList();

void main() {
  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  test('the delete line says what happens to put-ins and to a goal it feeds', () {
    expect(formatDeleteSipConfirmBody(putInCount: 0), isNull);
    expect(
      formatDeleteSipConfirmBody(putInCount: 2),
      'What it put in stays in Savings.',
    );
    expect(
      formatDeleteSipConfirmBody(putInCount: 2, goalName: 'Goa trip'),
      'What it put in stays in Savings and in Goa trip.',
    );
  });

  group('V3.10e two phones: edit, delete with put-ins, Undo', () {
    late AppDatabase dbSaba;
    late AppDatabase dbAncy;
    late SodiumCryptoService crypto;
    late Uint8List key;
    late ProviderContainer saba;
    late LocalStateStoreImpl storeAncy;
    late LocalStateStoreImpl storeSaba;

    setUp(() async {
      dbSaba = AppDatabase(NativeDatabase.memory());
      dbAncy = AppDatabase(NativeDatabase.memory());
      await _seedHome(dbSaba);
      await _seedHome(dbAncy);
      crypto = SodiumCryptoService();
      key = crypto.generateHomeKey();
      final keysSaba = HomeKeyStore();
      await keysSaba.saveKey('home_1', key);
      saba = _buildContainer(
        db: dbSaba,
        keyStore: keysSaba,
        crypto: crypto,
        userId: 'user_saba',
        partnerUserId: 'user_ancy',
        partnerName: 'Ancy',
      );
      storeAncy = LocalStateStoreImpl(dbAncy);
      storeSaba = LocalStateStoreImpl(dbSaba);
    });

    tearDown(() async {
      saba.dispose();
      await dbSaba.close();
      await dbAncy.close();
    });

    Future<String> seedSipFeedingGoalWithPutIns() async {
      final repo = saba.read(savingsRepositoryProvider);
      await repo.addGoal(
        id: 'goal_goa',
        name: 'Goa trip',
        targetAmount: 80000,
        targetMonth: '2027-05',
        startedOn: '2026-08-01',
        nowOverride: DateTime.utc(2026, 8, 1, 9),
      );
      final sip = await repo.addSip(
        subscriptionId: 'sip_goa',
        name: 'Goa SIP',
        kindKey: 'mutual_funds',
        heldWith: 'Groww',
        amount: 5000,
        dueDay: 10,
        startsOn: '2026-08-10',
        goalRef: 'goal_goa',
        nowOverride: DateTime.utc(2026, 8, 1, 9, 5),
      );
      for (final due in ['2026-08-10', '2026-09-10']) {
        await repo.recordSipInstalmentPutIn(
          subscriptionId: sip.id,
          dueOn: due,
          paidOn: due,
          nowOverride: DateTime.parse('${due}T10:00:00Z'),
        );
      }
      return sip.id;
    }

    test('deleting a SIP with put-ins keeps them in Savings and in its goal, on both phones; Undo brings the SIP and its paid months back', () async {
      final subId = await seedSipFeedingGoalWithPutIns();
      await _relay(fromDb: dbSaba, toStore: storeAncy, crypto: crypto, homeKey: key);
      expect(await _entriesFor(dbAncy, subId), hasLength(2));

      final repo = saba.read(savingsRepositoryProvider);
      // Without keepPutIns the V3.6a rule still refuses (Stop is offered).
      final refused = await repo.deleteSip(subscriptionId: subId);
      expect(refused.shouldOfferStop, isTrue);

      final res = await repo.deleteSip(
        subscriptionId: subId,
        keepPutIns: true,
        nowOverride: DateTime.utc(2026, 9, 20, 9),
      );
      expect(res.didDelete, isTrue);
      await _relay(fromDb: dbSaba, toStore: storeAncy, crypto: crypto, homeKey: key);

      for (final db in [dbSaba, dbAncy]) {
        expect(await db.getSubscriptionById(subId), isNull);
        expect(await db.getSavingPlanBySubscriptionId(subId), isNull);
        final kept = await _entriesFor(db, subId);
        expect(kept, hasLength(2), reason: 'put-ins stay in Savings');
        expect(kept.every((e) => e.goalRef == 'goal_goa'), isTrue,
            reason: 'and still count for the goal it fed');
        expect(kept.fold<double>(0, (s, e) => s + e.amount), 10000);
        expect(await db.getSavingGoalById('goal_goa'), isNotNull);
      }

      await res.undo();
      await _relay(fromDb: dbSaba, toStore: storeAncy, crypto: crypto, homeKey: key);
      for (final db in [dbSaba, dbAncy]) {
        expect((await db.getSubscriptionById(subId))?.amount, 5000);
        expect((await db.getSavingPlanBySubscriptionId(subId))?.goalRef,
            'goal_goa');
        expect(await _paidFor(db, subId), hasLength(2));
        expect(await _entriesFor(db, subId), hasLength(2));
      }
    });

    test('an edit of every field reaches the other phone; a delete without put-ins too', () async {
      final repo = saba.read(savingsRepositoryProvider);
      final sip = await repo.addSip(
        subscriptionId: 'sip_edit',
        name: 'Index SIP',
        kindKey: 'mutual_funds',
        amount: 3000,
        dueDay: 5,
        startsOn: '2026-11-05',
        nowOverride: DateTime.utc(2026, 10, 1, 9),
      );
      await repo.editSip(
        subscriptionId: sip.id,
        amount: 4500,
        dueDay: 12,
        kindKey: 'gold',
        heldWith: 'Tanishq',
        howItGoesIn: SavingHowItGoesIn.auto,
        startsOn: '2026-11-12',
        remindDaysBefore: 3,
        nowOverride: DateTime.utc(2026, 10, 2, 9),
      );
      final one = await repo.addOneTimeSaving(
        id: 'one_fd',
        kindKey: 'fixed_deposit',
        amount: 25000,
        onDate: '2026-10-01',
        nowOverride: DateTime.utc(2026, 10, 1, 10),
      );
      await repo.editOneTimeSaving(
        id: one.id,
        amount: 30000,
        kindKey: 'ppf',
        nowOverride: DateTime.utc(2026, 10, 2, 10),
      );
      await _relay(fromDb: dbSaba, toStore: storeAncy, crypto: crypto, homeKey: key);

      final subB = await dbAncy.getSubscriptionById(sip.id);
      final planB = await dbAncy.getSavingPlanBySubscriptionId(sip.id);
      expect(subB?.amount, 4500);
      expect(subB?.dueDay, 12);
      expect(subB?.remindDaysBefore, 3);
      expect(planB?.kindKey, 'gold');
      expect(planB?.heldWith, 'Tanishq');
      final oneB = await dbAncy.getSavingEntryById(one.id);
      expect(oneB?.amount, 30000);
      expect(oneB?.kindKey, 'ppf');

      // Delete both (no put-ins) and relay; Undo of the one-time comes back.
      final del = await repo.deleteSip(
        subscriptionId: sip.id,
        keepPutIns: true,
        nowOverride: DateTime.utc(2026, 10, 3, 9),
      );
      final delOne = await repo.deleteSavingEntry(
        id: one.id,
        nowOverride: DateTime.utc(2026, 10, 3, 9, 1),
      );
      await _relay(fromDb: dbSaba, toStore: storeAncy, crypto: crypto, homeKey: key);
      expect(del.didDelete, isTrue);
      expect(await dbAncy.getSubscriptionById(sip.id), isNull);
      expect(await dbAncy.getSavingEntryById(one.id), isNull);

      await delOne.undo();
      await _relay(fromDb: dbSaba, toStore: storeAncy, crypto: crypto, homeKey: key);
      expect((await dbAncy.getSavingEntryById(one.id))?.amount, 30000);

      // Replaying everything into Saba's own phone changes nothing.
      await _relay(fromDb: dbSaba, toStore: storeSaba, crypto: crypto, homeKey: key);
      expect(await dbSaba.getSubscriptionById(sip.id), isNull);
    });

    test('a v21 phone already knows every event type an edit, delete and Undo sends', () async {
      final subId = await seedSipFeedingGoalWithPutIns();
      final repo = saba.read(savingsRepositoryProvider);
      final before = (await dbSaba.select(dbSaba.localOutboxEvents).get()).length;
      await repo.editSip(subscriptionId: subId, amount: 6000);
      final res = await repo.deleteSip(subscriptionId: subId, keepPutIns: true);
      await res.undo();
      final sent = (await dbSaba.select(dbSaba.localOutboxEvents).get())
          .skip(before)
          .map((e) => e.eventType)
          .toSet();
      final v21Known = <String>{
        ...SyncEngineImpl.v17CommitmentEventTypes,
        ...SyncEngineImpl.v19SavingsEventTypes,
        'subscription_deleted',
      };
      expect(sent, isNotEmpty);
      expect(sent.difference(v21Known), isEmpty,
          reason: 'no new event type: a beta 1 (v21) phone applies all of them');
      expect(sent, containsAll(<String>[
        'subscription_deleted',
        'saving_plan_deleted',
        'commitment_payment_updated',
      ]));
    });
  });
}
