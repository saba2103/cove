// V3.16a: Skip this month on a bill (change 21). The data side: Left, the
// missed list, reminders, the next due date, Undo, views, the legacy bill
// and both phones.
import 'dart:convert';

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/commitments/view_share.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_scope.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends AuthNotifier {
  final CoveUser _user;
  _Auth(this._user);

  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(_user);
}

class _Home extends ActiveHomeNotifier {
  @override
  String? build() => 'home_1';
}

const _saba = 'user_saba';
final _now = DateTime(2026, 10, 21, 10);
const _oct = '2026-10';

Future<AppDatabase> _db() async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.into(db.localHomes).insert(
        LocalHomesCompanion.insert(
          id: 'home_1',
          name: 'Our Cove',
          currency: const Value('INR'),
          monthlyBudget: const Value(50000.0),
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: _saba,
        ),
      );
  return db;
}

ProviderContainer _container(
  AppDatabase db,
  HomeKeyStore keys,
  SodiumCryptoService crypto, {
  String userId = _saba,
}) {
  final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
  final stateStore = LocalStateStoreImpl(db);
  final engine = SyncEngineImpl(
    eventStore: eventStore,
    localStateStore: stateStore,
    encryptionService: crypto,
    keyStore: keys,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => 'home_1',
  );
  return ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keys),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventStore),
      localStateStoreProvider.overrideWithValue(stateStore),
      syncEngineProvider.overrideWithValue(engine),
      activeHomeIdProvider.overrideWith(_Home.new),
      authProvider.overrideWith(
        () => _Auth(
          CoveUser(id: userId, email: '$userId@cove.app', displayName: 'S'),
        ),
      ),
    ],
  );
}

Future<(List<LocalSubscription>, List<LocalCommitmentPayment>)> _rows(
  AppDatabase db,
) async =>
    (
      await db.select(db.localSubscriptions).get(),
      await db.select(db.localCommitmentPayments).get(),
    );

Future<BillsOverviewSummary> _overview(
  AppDatabase db, {
  V3CommitmentShare? share,
}) async {
  final (subs, pays) = await _rows(db);
  return computeBillsOverview(
    subscriptions: subs,
    payments: pays,
    month: _oct,
    now: _now,
    homeCreatorId: _saba,
    share: share,
  );
}

Future<CommitmentsDueSnapshot> _due(AppDatabase db) async {
  final (subs, pays) = await _rows(db);
  return evaluateCommitmentsDueAndMissed(
    subscriptions: subs,
    payments: pays,
    now: _now,
    homeCreatorId: _saba,
  );
}

Future<List<CommitmentReminderPlan>> _reminders(AppDatabase db) async {
  final (subs, pays) = await _rows(db);
  return evaluateCommitmentRemindersForViewer(
    subscriptions: subs,
    payments: pays,
    now: _now,
    viewerRole: CommitmentWhoPays.you,
    homeCreatorId: _saba,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late HomeKeyStore keys;
  late SodiumCryptoService crypto;
  late ProviderContainer container;
  late CommitmentsController ctrl;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    db = await _db();
    keys = HomeKeyStore();
    crypto = SodiumCryptoService();
    await keys.saveKey('home_1', crypto.generateHomeKey());
    container = _container(db, keys, crypto);
    ctrl = container.read(commitmentsControllerProvider);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<String> addBill(
    String id,
    String name,
    double amount,
    int day, {
    CommitmentKind kind = CommitmentKind.bill,
    CommitmentWhoPays whoPays = CommitmentWhoPays.you,
  }) async {
    final r = await ctrl.addCommitment(
      id: id,
      kind: kind,
      name: name,
      amount: amount,
      dueDay: day,
      nextBillingDate: DateTime(2026, 10, day),
      category: 'Home',
      whoPays: whoPays,
      nowOverride: DateTime(2026, 10, 1),
    );
    return r.subscriptionId;
  }

  group('V3.16a skip a bill this month', () {
    test('Left drops by its amount, it leaves the missed list and the '
        'reminders, the next due date is a month later; Undo restores all',
        () async {
      final cook = await addBill('cook', 'Cook', 7500, 25);
      await addBill('wifi', 'Wi-Fi', 1178, 28);

      final before = await _overview(db);
      expect(before.leftThisMonth, 8678.0);
      expect(before.toGoCount, 2);
      expect(
        (await _reminders(db)).where((p) => p.subscription.id == cook),
        isNotEmpty,
      );

      final res = await ctrl.skipCommitmentMonth(
        id: cook,
        dueOn: '2026-10-25',
        nowOverride: _now,
      );
      final after = await _overview(db);
      expect(after.leftThisMonth, 1178.0);
      expect(after.toGoCount, 1);
      expect(after.paidCount, 0, reason: 'skipped is not paid');
      expect(after.scheduledCount, 1);
      expect(after.skippedItems.single.subscription.id, cook);
      expect(after.skippedTotal, 7500.0);
      expect(
        (await db.getSubscriptionById(cook))!.nextBillingDate,
        DateTime(2026, 11, 25),
      );
      expect((await _due(db)).allDueFromToday.map((i) => i.dueOn),
          isNot(contains('2026-10-25')));
      expect(
        (await _reminders(db))
            .where((p) => p.subscription.id == cook && p.dueOn == '2026-10-25'),
        isEmpty,
      );

      await res.undo();
      final undone = await _overview(db);
      expect(undone.leftThisMonth, 8678.0);
      expect(undone.skippedItems, isEmpty);
      expect(
        (await db.getSubscriptionById(cook))!.nextBillingDate,
        DateTime(2026, 10, 25),
      );
      expect(
        (await _reminders(db)).where((p) => p.subscription.id == cook),
        isNotEmpty,
      );
    });

    test('a missed bill: skipped, it leaves the missed list and Left, and '
        'is not counted as missed or paid', () async {
      final laundry = await addBill('laundry', 'Laundry', 1500, 20);
      expect((await _due(db)).missedBills.single.subscription.id, laundry);
      expect((await _overview(db)).leftThisMonth, 1500.0);

      await ctrl.skipCommitmentMonth(
        id: laundry,
        dueOn: '2026-10-20',
        nowOverride: _now,
      );
      final due = await _due(db);
      expect(due.missedBills, isEmpty);
      expect(due.missedCount, 0);
      final o = await _overview(db);
      expect(o.leftThisMonth, 0.0);
      expect(o.paidCount, 0);
      expect(o.skippedItems.single.subscription.id, laundry);
      expect(
        (await db.getSubscriptionById(laundry))!.nextBillingDate,
        DateTime(2026, 11, 20),
      );
    });

    test('a subscription skips the same way and lists under Subscriptions',
        () async {
      final netflix = await addBill(
        'netflix',
        'Netflix',
        649,
        26,
        kind: CommitmentKind.subscription,
      );
      await ctrl.skipCommitmentMonth(id: netflix, nowOverride: _now);
      final (subs, pays) = await _rows(db);
      final subsTab = computeBillsOverview(
        subscriptions: subs,
        payments: pays,
        month: _oct,
        now: _now,
        tab: BillsTabFilter.subscriptions,
        homeCreatorId: _saba,
      );
      expect(subsTab.skippedItems.single.subscription.id, netflix);
      expect(subsTab.leftThisMonth, 0.0);
      final billsTab = computeBillsOverview(
        subscriptions: subs,
        payments: pays,
        month: _oct,
        now: _now,
        tab: BillsTabFilter.monthlyBills,
        homeCreatorId: _saba,
      );
      expect(billsTab.skippedItems, isEmpty);
    });

    test('November is due again: the skip is for October only', () async {
      final cook = await addBill('cook', 'Cook', 7500, 25);
      await ctrl.skipCommitmentMonth(id: cook, nowOverride: _now);
      final (subs, pays) = await _rows(db);
      final nov = computeBillsOverview(
        subscriptions: subs,
        payments: pays,
        month: '2026-11',
        now: _now,
        homeCreatorId: _saba,
      );
      expect(nov.skippedItems, isEmpty);
      expect(nov.leftThisMonth, 7500.0);
    });

    test("Saba's view and Together: a joint bill skips at Saba's half in "
        'her view and in full in Together', () async {
      final rent = await addBill(
        'rent',
        'Rent',
        9000,
        27,
        whoPays: CommitmentWhoPays.both,
      );
      await ctrl.skipCommitmentMonth(id: rent, nowOverride: _now);
      const sabaView = V3ViewScope(view: V3View.viewer, homeCreatorId: _saba);
      final mine = await _overview(db, share: sabaView.commitment);
      final together = await _overview(db);
      expect(together.skippedTotal, 9000.0);
      expect(mine.skippedTotal, 4500.0);
      expect(mine.skippedItems.single.viewPartLabel, 'Half of ₹9,000');
      expect(mine.leftThisMonth, 0.0);
      expect(together.leftThisMonth, 0.0);
    });

    test('the legacy bill with no payments rows skips and undoes', () async {
      await db.into(db.localSubscriptions).insert(
            LocalSubscription(
              id: 'legacy',
              homeId: 'home_1',
              name: 'Milk',
              amount: 2700,
              currency: 'INR',
              billingCycle: 'monthly',
              nextBillingDate: DateTime(2026, 10, 24),
              category: 'Home',
              isActive: true,
              isPrivate: false,
              createdAt: DateTime(2026, 6, 1),
              createdBy: _saba,
            ),
          );
      expect((await _overview(db)).leftThisMonth, 2700.0);
      final res = await ctrl.skipCommitmentMonth(id: 'legacy', nowOverride: _now);
      expect(res.dueOn, '2026-10-24');
      final o = await _overview(db);
      expect(o.leftThisMonth, 0.0);
      expect(o.skippedItems.single.subscription.id, 'legacy');
      // September, before the skip, still reads paid (the legacy rule).
      final (subs, pays) = await _rows(db);
      final sep = computeBillsOverview(
        subscriptions: subs,
        payments: pays,
        month: '2026-09',
        now: _now,
        homeCreatorId: _saba,
      );
      expect(sep.paidCount, 1);
      await res.undo();
      expect((await _overview(db)).leftThisMonth, 2700.0);
    });
  });

  group('V3.16a the Skipped list Undo (undoSkipCommitmentMonth)', () {
    test('puts back the next due date and removes the skip', () async {
      final cook = await addBill('cook', 'Cook', 7500, 25);
      await ctrl.skipCommitmentMonth(id: cook, nowOverride: _now);
      await ctrl.undoSkipCommitmentMonth(
        id: cook,
        dueOn: '2026-10-25',
        nowOverride: _now.add(const Duration(minutes: 5)),
      );
      expect(await db.getCommitmentPaymentByDueOn(cook, '2026-10-25'), isNull);
      expect(
        (await db.getSubscriptionById(cook))!.nextBillingDate,
        DateTime(2026, 10, 25),
      );
      expect((await _overview(db)).leftThisMonth, 7500.0);
    });

    test('after a later month is marked paid, the month comes back as '
        'missed, never as paid', () async {
      final laundry = await addBill('laundry', 'Laundry', 1500, 20);
      await ctrl.skipCommitmentMonth(id: laundry, nowOverride: _now);
      await ctrl.markCommitmentPaid(
        id: laundry,
        dueOn: '2026-11-20',
        nowOverride: _now.add(const Duration(minutes: 1)),
      );
      await ctrl.undoSkipCommitmentMonth(
        id: laundry,
        dueOn: '2026-10-20',
        nowOverride: _now.add(const Duration(minutes: 2)),
      );
      expect(
        (await db.getCommitmentPaymentByDueOn(laundry, '2026-10-20'))!.state,
        'missed',
      );
      expect((await _due(db)).missedBills.single.subscription.id, laundry);
      expect((await _overview(db)).paidCount, 0);
    });
  });

  group('V3.16a both phones agree', () {
    test("a skip on Saba's phone shows on Ancy's as skipped, with the same "
        'Left and Skipped list', () async {
      await addBill('cook', 'Cook', 7500, 25);
      await addBill('wifi', 'Wi-Fi', 1178, 28);
      await ctrl.skipCommitmentMonth(id: 'cook', nowOverride: _now);

      final dbB = await _db();
      addTearDown(dbB.close);
      final storeB = LocalStateStoreImpl(dbB);
      final homeKey = await keys.getKey('home_1');
      final outbox = await (db.select(db.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      for (final row in outbox) {
        final plain = await crypto.decrypt(
          payload: crypto.deserializeFromTransportString(row.encryptedPayload),
          homeKey: homeKey!,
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

      final a = await _overview(db);
      final b = await _overview(dbB);
      expect(b.leftThisMonth, a.leftThisMonth);
      expect(b.leftThisMonth, 1178.0);
      expect(
        b.skippedItems.map((i) => i.subscription.id).toList(),
        a.skippedItems.map((i) => i.subscription.id).toList(),
      );
      expect(b.skippedTotal, 7500.0);
      expect(
        (await dbB.getSubscriptionById('cook'))!.nextBillingDate,
        DateTime(2026, 11, 25),
      );
    });
  });
}
