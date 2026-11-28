import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/features/activity/activity_formatter.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/encryption_service.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/spends/budget_months.dart';
import 'package:cove/v3/spends/spend_fixtures.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

LocalExpense _spend({
  required String id,
  String homeId = V3SpendFixture.homeId,
  required String title,
  required double amount,
  required String category,
  required DateTime date,
  String paidBy = V3SpendFixture.viewerUserId,
  String paymentMethod = 'upi',
}) {
  return LocalExpense(
    id: id,
    homeId: homeId,
    title: title,
    amount: amount,
    currency: 'INR',
    paidBy: paidBy,
    splitRatio: 0.5,
    expenseDate: date,
    category: category,
    paymentMethod: paymentMethod,
    isTransfer: false,
    createdAt: date,
  );
}

LocalBudgetMonth _budgetRow({
  String homeId = V3SpendFixture.homeId,
  required String month,
  double? total,
  Map<String, double> byCategory = const <String, double>{},
}) {
  return LocalBudgetMonth(
    homeId: homeId,
    month: month,
    total: total,
    categoryJson: encodeBudgetCategoryMap(byCategory),
    updatedAt: DateTime.utc(2026, 10, 1, 9, 0),
    updatedBy: V3SpendFixture.viewerUserId,
  );
}

class _FixedBillsSource implements MoneyBillsSource {
  final double total;
  const _FixedBillsSource([this.total = 0.0]);

  @override
  MoneyBillsSnapshot billsForMonth({
    required String month,
    required DateTime now,
  }) {
    return MoneyBillsSnapshot(
      month: month,
      total: total,
      left: 0,
      nextBill: null,
      billCount: total > 0 ? 1 : 0,
    );
  }
}

class _FixedLoansSource implements MoneyLoansSource {
  final double emisPerMonth;
  final double remainingBalance;
  const _FixedLoansSource({
    this.emisPerMonth = 0.0,
    this.remainingBalance = 0.0,
  });

  @override
  MoneyLoansSnapshot loansForMonth({
    required String month,
    required DateTime now,
  }) {
    return MoneyLoansSnapshot(
      month: month,
      emisPerMonth: emisPerMonth,
      emisLeft: remainingBalance > 0 ? 12 : 0,
      loanFreeDate: null,
      activeLoanCount: remainingBalance > 0 ? 1 : 0,
      remainingBalance: remainingBalance,
      totalBalance: remainingBalance,
    );
  }
}

class _FixedSavingsSource implements MoneySavingsSource {
  final MoneySavingsSnapshot snapshot;
  const _FixedSavingsSource(
    this.snapshot,
  );

  @override
  MoneySavingsSnapshot savingsForMonth({
    required String month,
    required DateTime now,
  }) =>
      snapshot;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const homeId = V3SpendFixture.homeId;
  const saba = CoveUser(
    id: V3SpendFixture.viewerUserId,
    email: 'saba@cove.app',
    displayName: 'Saba',
  );
  const ancy = CoveUser(
    id: V3SpendFixture.partnerUserId,
    email: 'ancy@cove.app',
    displayName: 'Ancy',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
  });

  Future<(AppDatabase, ProviderContainer)> createHarness({
    CoveUser viewer = saba,
    required DateTime fixedNow,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.into(db.localHomes).insert(
          LocalHomesCompanion.insert(
            id: homeId,
            name: 'Our Cove',
            currency: const Value('INR'),
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: saba.id,
          ),
        );
    final crypto = SodiumCryptoService();
    final keyStore = _InMemoryHomeKeyStore();
    await keyStore.saveKey(homeId, crypto.generateHomeKey());

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        homeKeyStoreProvider.overrideWithValue(keyStore),
        sodiumCryptoServiceProvider.overrideWithValue(crypto),
        activeHomeIdProvider.overrideWith(() => _ActiveHomeIdStub(homeId)),
        authProvider.overrideWith(() => _TestAuthNotifier(viewer)),
        homeClockNowProvider.overrideWithValue(fixedNow),
      ],
    );
    return (db, container);
  }

  group('V3.3f — Schema v16 controllers, Undo, sync, two-device merge & backup', () {
    test(
        'MoneyDateController markSeen / unmarkSeen + Undo keeps composite PK (homeId, month, userId) per person',
        () async {
      var now = DateTime.utc(2026, 11, 1, 9, 0, 0);
      await withClock(Clock(() => now), () async {
        final (db, container) = await createHarness(
          fixedNow: DateTime(2026, 11, 1, 9, 0),
        );
        addTearDown(() async {
          container.dispose();
          await db.close();
        });

        final controller = container.read(moneyDateControllerProvider);

        // 1. Saba marks October seen.
        final marked1 = await controller.markSeen(month: '2026-10');
        final row1 = await db.getMoneyDateMark(homeId, '2026-10', saba.id);
        expect(row1, isNotNull);
        expect(row1!.seenAt.toUtc(), DateTime.utc(2026, 11, 1, 9, 0, 0));
        expect(
          container.read(v3EffectiveMoneyDateMarksProvider).single.userId,
          saba.id,
        );

        // 2. Ancy also has an independent row for the same (homeId, month).
        await controller.markSeen(
          month: '2026-10',
          userIdOverride: ancy.id,
          nowOverride: DateTime.utc(2026, 11, 1, 10, 0, 0),
        );
        final bothMarks = await db.getMoneyDateMarksForMonth(homeId, '2026-10');
        expect(bothMarks, hasLength(2));

        // 3. Saba re-marking updates her row in place without duplicating.
        now = DateTime.utc(2026, 11, 1, 11, 0, 0);
        final marked2 = await controller.markSeen(month: '2026-10');
        expect(
          await db.getMoneyDateMarksForMonth(homeId, '2026-10'),
          hasLength(2),
        );
        expect(
          (await db.getMoneyDateMark(homeId, '2026-10', saba.id))!
              .seenAt
              .toUtc(),
          DateTime.utc(2026, 11, 1, 11, 0, 0),
        );

        // 4. Undo second mark restores Saba's row while keeping composite PK intact.
        now = DateTime.utc(2026, 11, 1, 11, 0, 2);
        await marked2.undo();
        expect(
          await db.getMoneyDateMark(homeId, '2026-10', saba.id),
          isNotNull,
        );

        // 5. Undo first mark deletes Saba's row and writes tombstone while Ancy's stays.
        now = DateTime.utc(2026, 11, 1, 11, 0, 10);
        await marked1.undo();
        expect(await db.getMoneyDateMark(homeId, '2026-10', saba.id), isNull);
        expect(await db.getMoneyDateMark(homeId, '2026-10', ancy.id), isNotNull);
        expect(
          await db.isTombstoned(
            moneyDateMarkTombstoneId(homeId, '2026-10', saba.id),
          ),
          isTrue,
        );

        // 6. Unmark Ancy -> deletes Ancy's row; Undo restores it and clears tombstone.
        now = DateTime.utc(2026, 11, 1, 11, 1, 0);
        final unmarkedAncy = await controller.unmarkSeen(
          month: '2026-10',
          userIdOverride: ancy.id,
        );
        expect(await db.getMoneyDateMark(homeId, '2026-10', ancy.id), isNull);
        now = DateTime.utc(2026, 11, 1, 11, 1, 2);
        await unmarkedAncy.undo();
        expect(
          await db.getMoneyDateMark(homeId, '2026-10', ancy.id),
          isNotNull,
        );
        expect(
          await db.isTombstoned(
            moneyDateMarkTombstoneId(homeId, '2026-10', ancy.id),
          ),
          isFalse,
        );
      });
    });

    test(
        'PayAllocationsController CRUD + Undo, PendingDeleteService, and live pay-plan integration',
        () async {
      var now = DateTime.utc(2026, 10, 21, 10, 0, 0);
      await withClock(Clock(() => now), () async {
        final (db, container) = await createHarness(
          fixedNow: DateTime(2026, 10, 21, 10, 0),
        );
        addTearDown(() async {
          container.dispose();
          await db.close();
        });

        // Keep Riverpod autoDispose streams warm while assertions run.
        final subAllocs =
            container.listen(activeHomePayAllocationsProvider, (_, _) {});
        final subIncomes =
            container.listen(activeHomeIncomesProvider, (_, _) {});
        final subAmounts =
            container.listen(activeHomeIncomeAmountsProvider, (_, _) {});
        final subBudgets =
            container.listen(activeHomeBudgetMonthsProvider, (_, _) {});
        addTearDown(() {
          subAllocs.close();
          subIncomes.close();
          subAmounts.close();
          subBudgets.close();
        });

        // Seed household monthly salaries (₹3.2L + ₹1.9L = ₹5.1L) and ₹50K budget.
        final incomeCtrl = container.read(incomeControllerProvider);
        await incomeCtrl.addMonthlyIncome(
          id: 'inc_saba',
          name: 'Salary',
          category: 'Salary',
          source: 'Studio Nine',
          amount: 320000.0,
          dayOfMonth: 1,
          startsOn: '2026-06-01',
        );
        await incomeCtrl.addMonthlyIncome(
          id: 'inc_ancy',
          name: 'Salary',
          category: 'Salary',
          source: 'City Lab',
          whoUserId: ancy.id,
          amount: 190000.0,
          dayOfMonth: 1,
          startsOn: '2026-06-01',
        );
        await container.read(budgetMonthsControllerProvider).setMonthBudget(
              month: '2026-10',
              total: 50000.0,
            );
        await pumpEventQueue();

        final allocCtrl = container.read(payAllocationsControllerProvider);

        // Rejects non-positive amounts and blank labels.
        await expectLater(
          () => allocCtrl.addAllocation(
            month: '2026-10',
            label: 'Emergency buffer',
            amountPerMonth: 0,
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => allocCtrl.addAllocation(
            month: '2026-10',
            label: '   ',
            amountPerMonth: 10000,
          ),
          throwsArgumentError,
        );

        final planBefore = container.read(v3PayPlanForMonthProvider('2026-10'));
        expect(planBefore.regularPay, 510000.0);
        expect(planBefore.extraAllocatedPerMonth, 0.0);
        expect(planBefore.noJobYet, 460000.0);

        // 1. Add active allocation with nullable goalRef (Phase 3 before Phase 6 goals).
        final added = await allocCtrl.addAllocation(
          idOverride: 'alloc_buffer_1',
          month: '2026-10',
          goalRef: null,
          label: 'Emergency buffer',
          amountPerMonth: 25000.0,
        );
        await pumpEventQueue();

        final stored = await db.getPayAllocation('alloc_buffer_1');
        expect(stored, isNotNull);
        expect(stored!.goalRef, isNull);
        expect(stored.status, PayAllocationStatus.active.wireValue);
        expect(stored.amountPerMonth, 25000.0);

        // Pay plan reads LocalPayAllocations in '2026-10' and '2026-11', NOT '2026-09'!
        final planOct = container.read(v3PayPlanForMonthProvider('2026-10'));
        expect(planOct.extraAllocatedPerMonth, 25000.0);
        expect(
          planOct.visibleSlices
              .firstWhere((s) => s.kind == PayPlanSliceKind.savings)
              .amount,
          25000.0,
        );
        expect(planOct.noJobYet, 435000.0);
        final planNov = container.read(v3PayPlanForMonthProvider('2026-11'));
        expect(planNov.extraAllocatedPerMonth, 25000.0);
        final planSep = container.read(v3PayPlanForMonthProvider('2026-09'));
        expect(planSep.extraAllocatedPerMonth, 0.0);

        // 2. Update allocation with goalRef and higher amount, then Undo.
        now = DateTime.utc(2026, 10, 21, 10, 2, 0);
        final updated = await allocCtrl.updateAllocation(
          id: 'alloc_buffer_1',
          goalRef: 'goal_japan_trip',
          label: 'Japan trip',
          amountPerMonth: 35000.0,
        );
        await pumpEventQueue();
        expect(
          container
              .read(v3PayPlanForMonthProvider('2026-10'))
              .extraAllocatedPerMonth,
          35000.0,
        );

        now = DateTime.utc(2026, 10, 21, 10, 2, 2);
        await updated.undo();
        await pumpEventQueue();
        final reverted = await db.getPayAllocation('alloc_buffer_1');
        expect(reverted!.goalRef, isNull);
        expect(reverted.label, 'Emergency buffer');
        expect(reverted.amountPerMonth, 25000.0);

        // 3. End allocation -> status = 'ended', stops counting in pay plan; Undo reactivates.
        now = DateTime.utc(2026, 10, 21, 10, 3, 0);
        final ended = await allocCtrl.endAllocation(id: 'alloc_buffer_1');
        await pumpEventQueue();
        expect(
          (await db.getPayAllocation('alloc_buffer_1'))!.status,
          PayAllocationStatus.ended.wireValue,
        );
        expect(
          container
              .read(v3PayPlanForMonthProvider('2026-10'))
              .extraAllocatedPerMonth,
          0.0,
        );

        now = DateTime.utc(2026, 10, 21, 10, 3, 2);
        await ended.undo();
        await pumpEventQueue();
        expect(
          container
              .read(v3PayPlanForMonthProvider('2026-10'))
              .extraAllocatedPerMonth,
          25000.0,
        );

        // 4. Deferred delete via PendingDeleteService hides immediately; Undo restores.
        final pending = container.read(pendingDeleteServiceProvider);
        await pending.scheduleDelete(
          kind: PendingDeleteKind.payAllocation,
          id: 'alloc_buffer_1',
          duration: const Duration(seconds: 10),
        );
        await pumpEventQueue();
        expect(container.read(v3FilteredPayAllocationsProvider), isEmpty);
        expect(
          container
              .read(v3PayPlanForMonthProvider('2026-10'))
              .extraAllocatedPerMonth,
          0.0,
        );
        await pending.undoDelete(
          kind: PendingDeleteKind.payAllocation,
          id: 'alloc_buffer_1',
        );
        await pumpEventQueue();
        expect(
          container
              .read(v3PayPlanForMonthProvider('2026-10'))
              .extraAllocatedPerMonth,
          25000.0,
        );

        // 5. Direct delete writes tombstone; Undo clears tombstone and restores;
        //    original add Undo also cleans up cleanly.
        now = DateTime.utc(2026, 10, 21, 10, 4, 0);
        final deleted = await allocCtrl.deleteAllocation(id: 'alloc_buffer_1');
        await pumpEventQueue();
        expect(await db.getPayAllocation('alloc_buffer_1'), isNull);
        expect(
          await db.isTombstoned(payAllocationTombstoneId('alloc_buffer_1')),
          isTrue,
        );

        now = DateTime.utc(2026, 10, 21, 10, 4, 2);
        await deleted.undo();
        await pumpEventQueue();
        expect(await db.getPayAllocation('alloc_buffer_1'), isNotNull);
        expect(
          await db.isTombstoned(payAllocationTombstoneId('alloc_buffer_1')),
          isFalse,
        );

        now = DateTime.utc(2026, 10, 21, 10, 4, 10);
        await added.undo();
        await pumpEventQueue();
        expect(await db.getPayAllocation('alloc_buffer_1'), isNull);
      });
    });

    Future<(
      AppDatabase,
      LocalStateStoreImpl,
      EventStoreImpl,
      SyncEngineImpl,
    )> createDevice({
      required String userId,
      required Uint8List sharedHomeKey,
    }) async {
      final db = AppDatabase(NativeDatabase.memory());
      await db.into(db.localHomes).insert(
            LocalHomesCompanion.insert(
              id: homeId,
              name: 'Our Cove',
              currency: const Value('INR'),
              createdAt: DateTime.utc(2026, 1, 1),
              createdBy: saba.id,
            ),
          );
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
      await keyStore.saveKey(homeId, sharedHomeKey);
      final stateStore = LocalStateStoreImpl(db);
      final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
      final engine = SyncEngineImpl(
        eventStore: eventStore,
        localStateStore: stateStore,
        encryptionService: crypto,
        keyStore: keyStore,
        getCurrentUserId: () => userId,
        getActiveHomeId: () => homeId,
      );
      return (db, stateStore, eventStore, engine);
    }

    test(
        'encrypted outbox round trip syncs LocalMoneyDateMarks and LocalPayAllocations, respects tombstones, reconciles v15->v16 skipped events, and stays silent for push',
        () async {
      final t1 = DateTime.utc(2026, 11, 1, 9, 0, 0);
      final t2 = DateTime.utc(2026, 11, 1, 9, 5, 0);
      final crypto = SodiumCryptoService();
      final sharedKey = crypto.generateHomeKey();

      final (dbSaba, _, _, engineSaba) = await createDevice(
        userId: saba.id,
        sharedHomeKey: sharedKey,
      );
      final (dbAncy, storeAncy, eventStoreAncy, engineAncy) =
          await createDevice(
        userId: ancy.id,
        sharedHomeKey: sharedKey,
      );
      addTearDown(() async {
        await engineSaba.stop();
        await engineAncy.stop();
        await dbSaba.close();
        await dbAncy.close();
      });

      await engineSaba.dispatchLocalEvent(
        eventType: MoneyDateEventTypes.updated,
        homeId: homeId,
        payload: <String, dynamic>{
          'home_id': homeId,
          'month': '2026-10',
          'user_id': saba.id,
          'seen_at': t1.toIso8601String(),
        },
      );
      await engineSaba.dispatchLocalEvent(
        eventType: PayAllocationEventTypes.created,
        homeId: homeId,
        payload: <String, dynamic>{
          'id': 'alloc_sync_1',
          'home_id': homeId,
          'month': '2026-11',
          'goal_ref': null,
          'label': 'Emergency buffer',
          'amount_per_month': 25000.0,
          'status': 'active',
          'created_at': t1.toIso8601String(),
          'created_by': saba.id,
          'updated_at': t1.toIso8601String(),
          'updated_by': saba.id,
        },
      );

      final outbox = await (dbSaba.select(dbSaba.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      expect(outbox, hasLength(2));
      expect(
        outbox[1].encryptedPayload.contains('Emergency buffer'),
        isFalse,
      );
      expect(outbox[1].encryptedPayload.contains('25000'), isFalse);

      for (final row in outbox) {
        await engineAncy.handleInboundEvent(
          _outboxRowToRelayRecord(row),
          isLiveEvent: true,
        );
        expect(await dbAncy.hasAppliedEvent(row.id), isTrue);

        // Push notification composer keeps v16 report & allocation sync silent.
        expect(
          composeNotification(
            DecryptedEvent(
              id: row.id,
              homeId: homeId,
              eventType: row.eventType,
              actorId: saba.id,
              payload: jsonDecode(row.payloadJson) as Map<String, dynamic>,
            ),
            NotificationContext(
              partnerName: 'Saba',
              homeName: 'Our Cove',
              currencySymbol: '₹',
              today: DateTime(2026, 11, 1),
              viewerUserId: ancy.id,
            ),
          ),
          isNull,
        );
      }

      final markOnAncy =
          await dbAncy.getMoneyDateMark(homeId, '2026-10', saba.id);
      expect(markOnAncy, isNotNull);
      expect(markOnAncy!.seenAt.toUtc(), t1);

      final allocOnAncy = await dbAncy.getPayAllocation('alloc_sync_1');
      expect(allocOnAncy, isNotNull);
      expect(allocOnAncy!.label, 'Emergency buffer');
      expect(allocOnAncy.amountPerMonth, 25000.0);
      expect(allocOnAncy.goalRef, isNull);

      // Activity formatter uses Indian numbering via formatCoveAmount.
      final formattedAlloc = ActivityFormatter.format(
        rawEvent: LocalActivityEvent(
          id: 'act_alloc_1',
          homeId: homeId,
          actorId: saba.id,
          eventType: PayAllocationEventTypes.created,
          payloadJson: outbox[1].payloadJson,
          createdAt: t1,
          syncStatus: 'syncedToPartner',
          isPrivate: false,
        ),
        currentUserId: ancy.id,
        partnerName: 'Saba',
        preferredCurrencySymbol: '₹',
      );
      expect(formattedAlloc.actionText, contains('₹25,000'));

      // Out-of-order tombstone blocks stale replays for both tables.
      await storeAncy.applyEvent(
        eventId: 'evt_alloc_del_1',
        homeId: homeId,
        eventType: PayAllocationEventTypes.deleted,
        payload: <String, dynamic>{
          'id': 'alloc_stale',
          'home_id': homeId,
          'deleted_at': t2.toIso8601String(),
        },
        timestamp: t2,
        authorId: saba.id,
      );
      await storeAncy.applyEvent(
        eventId: 'evt_alloc_create_stale',
        homeId: homeId,
        eventType: PayAllocationEventTypes.created,
        payload: <String, dynamic>{
          'id': 'alloc_stale',
          'home_id': homeId,
          'month': '2026-11',
          'label': 'Stale goal',
          'amount_per_month': 10000.0,
          'status': 'active',
          'created_at': t1.toIso8601String(),
          'created_by': saba.id,
          'updated_at': t1.toIso8601String(),
          'updated_by': saba.id,
        },
        timestamp: t1,
        authorId: saba.id,
      );
      expect(await dbAncy.getPayAllocation('alloc_stale'), isNull);

      await storeAncy.applyEvent(
        eventId: 'evt_md_del_1',
        homeId: homeId,
        eventType: MoneyDateEventTypes.deleted,
        payload: <String, dynamic>{
          'home_id': homeId,
          'month': '2026-09',
          'user_id': saba.id,
          'deleted_at': t2.toIso8601String(),
        },
        timestamp: t2,
        authorId: saba.id,
      );
      await storeAncy.applyEvent(
        eventId: 'evt_md_upd_stale',
        homeId: homeId,
        eventType: MoneyDateEventTypes.updated,
        payload: <String, dynamic>{
          'home_id': homeId,
          'month': '2026-09',
          'user_id': saba.id,
          'seen_at': t1.toIso8601String(),
        },
        timestamp: t1,
        authorId: saba.id,
      );
      expect(
        await dbAncy.getMoneyDateMark(homeId, '2026-09', saba.id),
        isNull,
      );

      // First-launch v16 reconciliation replays events skipped while on v15.
      await dbAncy.recordAppliedEvent('evt_v16_skipped_on_v15');
      final skippedPlain = jsonEncode(<String, dynamic>{
        'id': 'alloc_reconciled_v16',
        'home_id': homeId,
        'month': '2026-10',
        'goal_ref': null,
        'label': 'Home deposit',
        'amount_per_month': 40000.0,
        'status': 'active',
        'created_at': t2.toIso8601String(),
        'created_by': saba.id,
        'updated_at': t2.toIso8601String(),
        'updated_by': saba.id,
      });
      final enc = await crypto.encrypt(
        plaintextJson: skippedPlain,
        homeKey: sharedKey,
      );
      final transport = crypto.serializeToTransportString(
        EncryptedPayload(ciphertext: enc.ciphertext, nonce: enc.nonce),
      );
      final keyStore = _InMemoryHomeKeyStore();
      await keyStore.saveKey(homeId, sharedKey);

      var fetchCount = 0;
      final upgradedEngine = SyncEngineImpl(
        eventStore: eventStoreAncy,
        localStateStore: storeAncy,
        encryptionService: crypto,
        keyStore: keyStore,
        getCurrentUserId: () => ancy.id,
        getActiveHomeId: () => homeId,
        fetchRemoteV16ReportEvents: (hId) async {
          fetchCount++;
          return <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'evt_v16_skipped_on_v15',
              'home_id': hId,
              'actor_id': saba.id,
              'event_type': PayAllocationEventTypes.created,
              'encrypted_payload': transport,
              'created_at': t2.toIso8601String(),
            },
          ];
        },
      );
      addTearDown(upgradedEngine.stop);

      expect(
        await upgradedEngine.reconcileUnprojectedV16ReportEvents(
          homeId: homeId,
        ),
        1,
      );
      expect(fetchCount, 1);
      expect(
        (await dbAncy.getPayAllocation('alloc_reconciled_v16'))!.amountPerMonth,
        40000.0,
      );
      expect(
        await upgradedEngine.reconcileUnprojectedV16ReportEvents(
          homeId: homeId,
        ),
        0,
      );
      expect(fetchCount, 1);
    });

    test(
        'two-device merge: concurrent offline writes on LocalMoneyDateMarks and LocalPayAllocations converge regardless of arrival order',
        () async {
      final t0 = DateTime.utc(2026, 11, 1, 8, 0, 0);
      final t1 = DateTime.utc(2026, 11, 1, 9, 0, 0);
      final t2 = DateTime.utc(2026, 11, 1, 9, 5, 0);
      final sharedKey = SodiumCryptoService().generateHomeKey();

      final (dbSaba, _, _, engineSaba) = await createDevice(
        userId: saba.id,
        sharedHomeKey: sharedKey,
      );
      final (dbAncy, _, _, engineAncy) = await createDevice(
        userId: ancy.id,
        sharedHomeKey: sharedKey,
      );
      addTearDown(() async {
        await engineSaba.stop();
        await engineAncy.stop();
        await dbSaba.close();
        await dbAncy.close();
      });

      // Seed shared allocation at t0 on both phones.
      await engineSaba.dispatchLocalEvent(
        eventType: PayAllocationEventTypes.created,
        homeId: homeId,
        payload: <String, dynamic>{
          'id': 'alloc_shared_1',
          'home_id': homeId,
          'month': '2026-10',
          'goal_ref': null,
          'label': 'Travel fund',
          'amount_per_month': 15000.0,
          'status': 'active',
          'created_at': t0.toIso8601String(),
          'created_by': saba.id,
          'updated_at': t0.toIso8601String(),
          'updated_by': saba.id,
        },
      );
      final seedEvent = (await dbSaba.select(dbSaba.localOutboxEvents).get())
          .single;
      await engineAncy.handleInboundEvent(_outboxRowToRelayRecord(seedEvent));

      // Offline on Phone A (Saba) at t1: marks Saba seen + updates allocation to ₹20,000.
      await engineSaba.dispatchLocalEvent(
        eventType: MoneyDateEventTypes.updated,
        homeId: homeId,
        payload: <String, dynamic>{
          'home_id': homeId,
          'month': '2026-10',
          'user_id': saba.id,
          'seen_at': t1.toIso8601String(),
        },
      );
      await engineSaba.dispatchLocalEvent(
        eventType: PayAllocationEventTypes.updated,
        homeId: homeId,
        payload: <String, dynamic>{
          'id': 'alloc_shared_1',
          'home_id': homeId,
          'month': '2026-10',
          'goal_ref': null,
          'label': 'Travel fund',
          'amount_per_month': 20000.0,
          'status': 'active',
          'created_at': t0.toIso8601String(),
          'created_by': saba.id,
          'updated_at': t1.toIso8601String(),
          'updated_by': saba.id,
        },
      );

      // Offline on Phone B (Ancy) at t2: marks Ancy seen + updates allocation to ₹28,000 + creates second allocation.
      await engineAncy.dispatchLocalEvent(
        eventType: MoneyDateEventTypes.updated,
        homeId: homeId,
        payload: <String, dynamic>{
          'home_id': homeId,
          'month': '2026-10',
          'user_id': ancy.id,
          'seen_at': t2.toIso8601String(),
        },
      );
      await engineAncy.dispatchLocalEvent(
        eventType: PayAllocationEventTypes.updated,
        homeId: homeId,
        payload: <String, dynamic>{
          'id': 'alloc_shared_1',
          'home_id': homeId,
          'month': '2026-10',
          'goal_ref': 'goal_holiday',
          'label': 'Holiday fund',
          'amount_per_month': 28000.0,
          'status': 'active',
          'created_at': t0.toIso8601String(),
          'created_by': saba.id,
          'updated_at': t2.toIso8601String(),
          'updated_by': ancy.id,
        },
      );
      await engineAncy.dispatchLocalEvent(
        eventType: PayAllocationEventTypes.created,
        homeId: homeId,
        payload: <String, dynamic>{
          'id': 'alloc_ancy_2',
          'home_id': homeId,
          'month': '2026-11',
          'goal_ref': null,
          'label': 'Emergency cushion',
          'amount_per_month': 12000.0,
          'status': 'active',
          'created_at': t2.toIso8601String(),
          'created_by': ancy.id,
          'updated_at': t2.toIso8601String(),
          'updated_by': ancy.id,
        },
      );

      final sabaOffline = (await dbSaba.select(dbSaba.localOutboxEvents).get())
          .where((e) => e.id != seedEvent.id)
          .toList();
      final ancyOffline = await dbAncy.select(dbAncy.localOutboxEvents).get();

      // Phone A receives Ancy's newer events AFTER its own; Phone B receives Saba's older events AFTER its own.
      for (final row in ancyOffline) {
        await engineSaba.handleInboundEvent(_outboxRowToRelayRecord(row));
      }
      for (final row in sabaOffline) {
        await engineAncy.handleInboundEvent(_outboxRowToRelayRecord(row));
      }

      final marksSaba = await dbSaba.getMoneyDateMarksForMonth(homeId, '2026-10');
      final marksAncy = await dbAncy.getMoneyDateMarksForMonth(homeId, '2026-10');
      expect(marksSaba, equals(marksAncy));
      expect(marksSaba, hasLength(2));

      final allocsSaba = await dbSaba.getPayAllocations(homeId);
      final allocsAncy = await dbAncy.getPayAllocations(homeId);
      expect(allocsSaba, equals(allocsAncy));
      expect(allocsSaba, hasLength(2));
      final mergedShared =
          allocsSaba.firstWhere((a) => a.id == 'alloc_shared_1');
      expect(mergedShared.label, 'Holiday fund');
      expect(mergedShared.goalRef, 'goal_holiday');
      expect(mergedShared.amountPerMonth, 28000.0);
      expect(mergedShared.updatedBy, ancy.id);
    });

    test(
        'BackupSnapshotService + BackupCrypto round-trips LocalMoneyDateMarks and LocalPayAllocations and wakes streams',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'money date together';
      final t1 = DateTime.utc(2026, 11, 1, 9, 30, 0);

      final sourceDb = AppDatabase(NativeDatabase.memory());
      addTearDown(sourceDb.close);
      await sourceDb.into(sourceDb.localHomes).insert(
            LocalHomesCompanion.insert(
              id: homeId,
              name: 'Our Cove',
              createdAt: t1,
              createdBy: saba.id,
            ),
          );
      await sourceDb.into(sourceDb.localMoneyDateMarks).insert(
            LocalMoneyDateMarksCompanion.insert(
              homeId: homeId,
              month: '2026-10',
              userId: saba.id,
              seenAt: t1,
            ),
          );
      await sourceDb.into(sourceDb.localPayAllocations).insert(
            LocalPayAllocationsCompanion.insert(
              id: 'alloc_backup_1',
              homeId: homeId,
              month: '2026-10',
              goalRef: const Value(null),
              label: 'Emergency buffer',
              amountPerMonth: 25000.0,
              status: const Value('active'),
              createdAt: t1,
              createdBy: saba.id,
              updatedAt: Value(t1),
              updatedBy: Value(saba.id),
            ),
          );

      final keyStore = _InMemoryHomeKeyStore();
      await keyStore.saveKey(homeId, BackupCrypto.randomBytes(32));
      final payload = await BackupSnapshotService(
        db: sourceDb,
        keyStore: keyStore,
      ).export();
      expect(payload['schemaVersion'], AppDatabase.currentSchemaVersion);

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealed = BackupCrypto.seal(
        payload: payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: AppDatabase.currentSchemaVersion,
        appVersion: '3.0.0-alpha.2+4',
        createdAt: t1,
      );
      final opened = await BackupCrypto.open(
        envelopeBytes: sealed,
        passphrase: passphrase,
      );

      final targetDb = AppDatabase(NativeDatabase.memory());
      addTearDown(targetDb.close);
      final markEvents = <List<LocalMoneyDateMark>>[];
      final allocEvents = <List<LocalPayAllocation>>[];
      final markSub =
          targetDb.watchMoneyDateMarks(homeId).listen(markEvents.add);
      final allocSub =
          targetDb.watchPayAllocations(homeId).listen(allocEvents.add);
      addTearDown(() async {
        await markSub.cancel();
        await allocSub.cancel();
      });
      await pumpEventQueue();

      await BackupSnapshotService(
        db: targetDb,
        keyStore: _InMemoryHomeKeyStore(),
      ).restore(opened.payload);
      await pumpEventQueue();

      expect(markEvents.last, hasLength(1));
      expect(markEvents.last.single.month, '2026-10');
      expect(allocEvents.last, hasLength(1));
      expect(allocEvents.last.single.label, 'Emergency buffer');
      expect(allocEvents.last.single.goalRef, isNull);
    });
  });

  group('V3.3f — reportFor(month) pure report model & fixtures', () {
    test(
        'October 2026 report (frame 486:14738, month went over) matches every figure and word',
        () {
      // 1. With Phase 6 historical savings + goals enabled (matching full Figma frame 486:14738):
      final fixtureWithGoals = V3ReportFixtures.octoberOverBudget(
        includePhase6SavingsAndGoals: true,
      );
      final report = fixtureWithGoals.computeReport();

      expect(report.month, '2026-10');
      expect(report.header.stampLabel, '1 NOV 2026');
      expect(report.header.title, 'October report');
      expect(report.header.spentEyebrow, 'SPENT IN OCTOBER');
      expect(report.header.spent, 52340.0);
      expect(report.header.budget, 50000.0);
      expect(report.header.budgetLabel, 'BUDGET ₹50,000');
      expect(report.header.isOverBudget, isTrue);
      expect(report.header.overBudgetBy, 2340.0);
      expect(report.header.budgetStatusLine, '₹2,340 over budget');
      expect(report.header.differenceFromPreviousMonth, 6160.0);
      expect(
        report.header.previousMonthComparisonLine,
        '₹6,160 more than September',
      );
      expect(report.header.budgetBar, isNotNull);
      expect(report.header.budgetBar!.isOverBudget, isTrue);
      expect(
        report.header.budgetBar!.baseFraction,
        closeTo(50000.0 / 52340.0, 1e-6),
      );
      expect(
        report.header.budgetBar!.tailFraction,
        closeTo(2340.0 / 52340.0, 1e-6),
      );

      // What moved: down is good for loans, up is good for saved, spent direction depends on budget.
      expect(report.whatMoved.loansLeft.formattedAmount, '₹23.3L');
      expect(report.whatMoved.loansLeft.arrow, ReportChangeArrow.down);
      expect(report.whatMoved.loansLeft.isGood, isTrue);
      expect(report.whatMoved.loansLeft.deltaLabel, '₹1.39L');

      expect(report.whatMoved.saved.formattedAmount, '₹6.49L');
      expect(report.whatMoved.saved.arrow, ReportChangeArrow.up);
      expect(report.whatMoved.saved.isGood, isTrue);
      expect(report.whatMoved.saved.deltaLabel, '₹47.5K');

      expect(report.whatMoved.spent.formattedAmount, '₹52.3K');
      expect(report.whatMoved.spent.arrow, ReportChangeArrow.up);
      expect(report.whatMoved.spent.isGood, isFalse);
      expect(report.whatMoved.spent.deltaLabel, '₹2,340 over');
      expect(report.whatMoved.spent.changeFromPreviousMonth, 6160.0);

      // Income and expenses: ₹5,50,000 income, ₹3,37,557 expenses, ₹19,000 saved, Left ₹1,93,443 · 35% (61% / 4% / 35%).
      expect(report.incomeAndExpenses.income, 550000.0);
      expect(report.incomeAndExpenses.incomeSubtitle, '2 salaries · 1 freelance job');
      expect(report.incomeAndExpenses.expenses, 337557.0);
      expect(report.incomeAndExpenses.saved, 19000.0);
      expect(report.incomeAndExpenses.left, 193443.0);
      expect(
        report.incomeAndExpenses.leftLegendLabel,
        'Left ₹1,93,443 · 35%',
      );
      expect(report.incomeAndExpenses.expensesPercent, 61);
      expect(report.incomeAndExpenses.savedPercent, 4);
      expect(report.incomeAndExpenses.leftPercent, 35);

      // Who spent: You ₹28,900 · 55% · 27; Ancy ₹23,440 · 45% · 30.
      expect(report.whoSpent.viewer.label, 'You');
      expect(report.whoSpent.viewer.amount, 28900.0);
      expect(report.whoSpent.viewer.sharePercent, 55);
      expect(report.whoSpent.viewer.spendCount, 27);
      expect(report.whoSpent.partner.label, 'Ancy');
      expect(report.whoSpent.partner.amount, 23440.0);
      expect(report.whoSpent.partner.sharePercent, 45);
      expect(report.whoSpent.partner.spendCount, 30);

      // Where it went: 8 categories, Groceries #1 (22%, 14 spends, repeating titles), rest sorted by amount.
      expect(report.whereItWent.categoryCount, 8);
      expect(report.whereItWent.countLabel, '8 categories');
      final biggestCat = report.whereItWent.topCategory!;
      expect(biggestCat.label, 'Groceries');
      expect(biggestCat.total, 11480.0);
      expect(biggestCat.sharePercent, 22);
      expect(biggestCat.spendCount, 14);
      expect(biggestCat.topRepeatedTitles, <String>['Blinkit', "Namdhari's"]);
      expect(biggestCat.mostPhrase, "Blinkit and Namdhari's most");
      expect(
        report.whereItWent.restCategories.map((c) => c.label).toList(),
        <String>[
          'Travel',
          'Eating out',
          'Home',
          'Gifts',
          'Health',
          'Fuel',
          'Pets',
        ],
      );

      // Biggest spends: top 3 (no "Worth it?" chips or "Next month's budget idea uses your answers.").
      expect(report.biggestSpends.items, hasLength(3));
      expect(report.biggestSpends.items[0].title, 'Flight tickets to Chennai');
      expect(report.biggestSpends.items[0].amount, 9200.0);
      expect(report.biggestSpends.items[1].title, 'Dentist, both of us');
      expect(report.biggestSpends.items[1].amount, 4480.0);
      expect(report.biggestSpends.items[2].title, 'Monthly stock-up');
      expect(report.biggestSpends.items[2].amount, 2860.0);
      expect(report.biggestSpends.topThreeSharePercent, 32);
      expect(report.biggestSpends.shareLabel, '32% of all spends');

      // Over budget: 3 categories (Eating out ₹3,850 over; Home ₹720 over; Pets ₹600 over).
      expect(
        report.categoryBudgets.kind,
        ReportCategoryBudgetsKind.overBudget,
      );
      expect(report.categoryBudgets.title, 'Over budget');
      expect(report.categoryBudgets.countLabel, '3 categories');
      expect(report.categoryBudgets.rows, hasLength(3));
      expect(report.categoryBudgets.rows[0].label, 'Eating out');
      expect(report.categoryBudgets.rows[0].statusLabel, '₹3,850 over');
      expect(report.categoryBudgets.rows[1].label, 'Home');
      expect(report.categoryBudgets.rows[1].statusLabel, '₹720 over');
      expect(report.categoryBudgets.rows[2].label, 'Pets');
      expect(report.categoryBudgets.rows[2].statusLabel, '₹600 over');

      // Next-month suggestion (inferred rule: Eating out 7850/4000 = 1.9625 > 1.25 -> (4000+7850)/2 = 5925 -> ₹6,000).
      expect(report.nextMonthSuggestion, isNotNull);
      expect(report.nextMonthSuggestion!.eyebrow, 'FOR NOVEMBER');
      expect(report.nextMonthSuggestion!.categoryLabel, 'Eating out');
      expect(report.nextMonthSuggestion!.suggestedCategoryBudget, 6000.0);
      expect(
        report.nextMonthSuggestion!.headline,
        'Eating out was nearly twice its budget.',
      );
      expect(
        report.nextMonthSuggestion!.body,
        'Cove suggests ₹6,000 for it in November. Everything else can stay as it is.',
      );
      expect(report.nextMonthSuggestion!.isRuleInferred, isTrue);

      expect(report.leftOverAmount, 0.0);
      expect(report.leftOverCard, isNull);

      // Money date: unseen default -> "You" (Mark as seen) & "Ancy: Not yet".
      expect(report.moneyDate.canViewerMarkSeen, isTrue);
      expect(report.moneyDate.viewer.badgeLabel, isNull);
      expect(report.moneyDate.viewer.summaryLabel, 'You');
      expect(report.moneyDate.partner!.label, 'Ancy');
      expect(report.moneyDate.partner!.badgeLabel, 'Not yet');
      expect(report.moneyDate.partner!.summaryLabel, 'Ancy: Not yet');

      // 2. Also verify Phase 3 default ZeroMoneySavingsSource via v3ReportForMonthProvider:
      final container = ProviderContainer(
        overrides: V3ReportFixtures.octoberOverBudget().providerOverrides(),
      );
      addTearDown(container.dispose);
      final phase3Report = container.read(v3ReportForMonthProvider('2026-10'));
      expect(phase3Report.whatMoved.saved.hasData, isFalse);
      expect(phase3Report.whatMoved.saved.formattedAmount, '₹0');
      expect(phase3Report.whatMoved.saved.arrow, ReportChangeArrow.none);
      expect(phase3Report.incomeAndExpenses.saved, 0.0);
      expect(phase3Report.incomeAndExpenses.left, 212443.0);
    });

    test(
        'September 2026 report (frame 486:15058, month held) matches every figure, Namdhari’s and Blinkit most, and gates leftOverCard on goals',
        () {
      // Phase 3 savings overridden to historical savings while goals stay empty -> leftOverCard.isVisible == false.
      final fixtureWithoutGoals = V3ReportFixtures.septemberHeld(
        includePhase6SavingsAndGoals: false,
      );
      final report = fixtureWithoutGoals.computeReport(
        savingsOverride: HistoricalFixtureSavingsSource.standard2026(),
      );

      expect(report.header.stampLabel, '1 OCT 2026');
      expect(report.header.title, 'September report');
      expect(report.header.spent, 46180.0);
      expect(report.header.budget, 50000.0);
      expect(report.header.isOverBudget, isFalse);
      expect(report.header.isBudgetHeld, isTrue);
      expect(report.header.underBudgetBy, 3820.0);
      expect(report.header.budgetStatusLine, '₹3,820 under budget');
      expect(
        report.header.previousMonthComparisonLine,
        '₹5,020 less than August',
      );
      expect(
        report.header.budgetBar!.baseFraction,
        closeTo(46180.0 / 50000.0, 1e-6),
      );
      expect(
        report.header.budgetBar!.tailFraction,
        closeTo(3820.0 / 50000.0, 1e-6),
      );

      expect(report.whatMoved.loansLeft.formattedAmount, '₹24.7L');
      expect(report.whatMoved.loansLeft.arrow, ReportChangeArrow.down);
      expect(report.whatMoved.loansLeft.deltaLabel, '₹1.39L');
      expect(report.whatMoved.saved.formattedAmount, '₹6.01L');
      expect(report.whatMoved.saved.arrow, ReportChangeArrow.up);
      expect(report.whatMoved.saved.deltaLabel, '₹31K');
      expect(report.whatMoved.spent.formattedAmount, '₹46.2K');
      expect(report.whatMoved.spent.arrow, ReportChangeArrow.down);
      expect(report.whatMoved.spent.isGood, isTrue);
      expect(report.whatMoved.spent.deltaLabel, '₹3,820 under');

      expect(report.incomeAndExpenses.income, 510000.0);
      expect(report.incomeAndExpenses.expenses, 331397.0);
      expect(report.incomeAndExpenses.saved, 19000.0);
      expect(
        report.incomeAndExpenses.leftLegendLabel,
        'Left ₹1,59,603 · 31%',
      );
      expect(report.incomeAndExpenses.expensesPercent, 65);
      expect(report.incomeAndExpenses.savedPercent, 4);
      expect(report.incomeAndExpenses.leftPercent, 31);

      expect(report.whoSpent.viewer.amount, 24600.0);
      expect(report.whoSpent.viewer.sharePercent, 53);
      expect(report.whoSpent.viewer.spendCount, 25);
      expect(report.whoSpent.partner.amount, 21580.0);
      expect(report.whoSpent.partner.sharePercent, 47);
      expect(report.whoSpent.partner.spendCount, 24);

      expect(
        report.whereItWent.topCategory!.mostPhrase,
        "Namdhari's and Blinkit most",
      );
      expect(
        report.whereItWent.restCategories.map((c) => c.label).toList(),
        <String>[
          'Travel',
          'Home',
          'Gifts',
          'Fuel',
          'Health',
          'Eating out',
          'Pets',
        ],
      );

      expect(report.biggestSpends.items[0].title, 'Goa trip stay');
      expect(report.biggestSpends.items[1].title, 'Monthly stock-up');
      expect(report.biggestSpends.items[2].title, 'Ganesh Chaturthi gifts');
      expect(report.biggestSpends.topThreeSharePercent, 28);

      // Budgets held: All 5 held, showing top 3 tightest margins.
      expect(
        report.categoryBudgets.kind,
        ReportCategoryBudgetsKind.budgetsHeld,
      );
      expect(report.categoryBudgets.title, 'Budgets');
      expect(report.categoryBudgets.countLabel, 'All 5 held');
      expect(report.categoryBudgets.allBudgetedItems, hasLength(5));
      expect(report.categoryBudgets.rows, hasLength(3));
      expect(report.categoryBudgets.rows[0].label, 'Home');
      expect(report.categoryBudgets.rows[0].statusLabel, '₹100 left');
      expect(report.categoryBudgets.rows[1].label, 'Pets');
      expect(report.categoryBudgets.rows[1].statusLabel, '₹140 left');
      expect(report.categoryBudgets.rows[2].label, 'Groceries');
      expect(report.categoryBudgets.rows[2].statusLabel, '₹600 left');

      expect(report.nextMonthSuggestion, isNull);
      expect(report.leftOverAmount, 3820.0);
      expect(report.leftOverCard, isNotNull);
      expect(report.leftOverCard!.title, '₹3,820 left over.');
      expect(report.leftOverCard!.isVisible, isFalse);

      // Once Phase 6 supplies goals (includePhase6SavingsAndGoals: true), the card turns visible.
      final reportWithGoals = V3ReportFixtures.septemberHeld(
        includePhase6SavingsAndGoals: true,
      ).computeReport();
      expect(reportWithGoals.leftOverCard!.isVisible, isTrue);
    });

    test('month with no spends returns zeroed spend sections and full remaining budgets', () {
      final report = reportFor(
        month: '2026-10',
        now: DateTime(2026, 11, 1),
        expenses: const <LocalExpense>[],
        budgetRows: <LocalBudgetMonth>[
          _budgetRow(
            month: '2026-10',
            total: 50000.0,
            byCategory: const <String, double>{'groceries': 12000.0},
          ),
        ],
        billsSource: const _FixedBillsSource(0),
        loansSource: const _FixedLoansSource(),
        savingsSource: const ZeroMoneySavingsSource(),
        currentUserId: saba.id,
        partnerUserId: ancy.id,
        partnerLabel: 'Ancy',
      );

      expect(report.header.spent, 0.0);
      expect(report.header.budgetStatusLine, '₹50,000 under budget');
      expect(report.whereItWent.categoryCount, 0);
      expect(report.whereItWent.topCategory, isNull);
      expect(report.whereItWent.restCategories, isEmpty);
      expect(report.biggestSpends.items, isEmpty);
      expect(
        report.categoryBudgets.kind,
        ReportCategoryBudgetsKind.budgetsHeld,
      );
      expect(report.categoryBudgets.rows.single.statusLabel, '₹12,000 left');
      expect(report.leftOverAmount, 50000.0);
    });

    test('first month with no previous month omits every comparison line and delta arrow', () {
      final report = reportFor(
        month: '2026-06',
        now: DateTime(2026, 7, 1),
        expenses: <LocalExpense>[
          _spend(
            id: 'sp_1',
            title: 'Blinkit',
            amount: 1200.0,
            category: 'Groceries',
            date: DateTime(2026, 6, 10, 12, 0),
          ),
        ],
        budgetRows: <LocalBudgetMonth>[
          _budgetRow(month: '2026-06', total: 20000.0),
        ],
        billsSource: const _FixedBillsSource(0),
        loansSource: const _FixedLoansSource(
          emisPerMonth: 15000,
          remainingBalance: 180000,
        ),
        savingsSource: const _FixedSavingsSource(
          MoneySavingsSnapshot(
            savedThisMonth: 5000,
            savedSoFar: 5000,
            hasData: true,
          ),
        ),
        currentUserId: saba.id,
        partnerUserId: ancy.id,
        partnerLabel: 'Ancy',
      );

      expect(report.header.hasPreviousMonth, isFalse);
      expect(report.header.differenceFromPreviousMonth, isNull);
      expect(report.header.previousMonthComparisonLine, isNull);
      expect(report.whatMoved.loansLeft.arrow, ReportChangeArrow.none);
      expect(report.whatMoved.loansLeft.deltaLabel, isNull);
      expect(report.whatMoved.saved.arrow, ReportChangeArrow.none);
      expect(report.whatMoved.saved.deltaLabel, isNull);
      expect(report.whatMoved.spent.changeFromPreviousMonth, isNull);
    });

    test('month with no budget set omits budget status, bar, category budgets, suggestion, and leftover', () {
      final report = reportFor(
        month: '2026-10',
        now: DateTime(2026, 11, 1),
        expenses: <LocalExpense>[
          _spend(
            id: 'sp_sep',
            title: 'Rent top-up',
            amount: 8000.0,
            category: 'Home',
            date: DateTime(2026, 9, 14, 12, 0),
          ),
          _spend(
            id: 'sp_oct',
            title: 'Groceries run',
            amount: 10500.0,
            category: 'Groceries',
            date: DateTime(2026, 10, 14, 12, 0),
          ),
        ],
        budgetRows: const <LocalBudgetMonth>[],
        billsSource: const _FixedBillsSource(0),
        loansSource: const _FixedLoansSource(),
        savingsSource: const ZeroMoneySavingsSource(),
        currentUserId: saba.id,
        partnerUserId: ancy.id,
        partnerLabel: 'Ancy',
      );

      expect(report.header.budget, isNull);
      expect(report.header.budgetLabel, isNull);
      expect(report.header.budgetStatusLine, isNull);
      expect(report.header.budgetBar, isNull);
      expect(
        report.header.previousMonthComparisonLine,
        '₹2,500 more than September',
      );
      expect(report.whatMoved.spent.arrow, ReportChangeArrow.up);
      expect(report.whatMoved.spent.isGood, isFalse);
      expect(report.whatMoved.spent.deltaLabel, '₹2.5K');
      expect(report.categoryBudgets.hasSection, isFalse);
      expect(report.nextMonthSuggestion, isNull);
      expect(report.leftOverAmount, 0.0);
      expect(report.leftOverCard, isNull);
    });

    test(
        'Where it went sorts strictly by amount (custom category beats canonical-8), omits non-repeating titles, handles single repeating title, and breaks ties deterministically',
        () {
      // 1. Custom category 'Weddings' (₹15,000, no repeating titles) beats canonical 'Groceries' & 'Health' (tied at ₹5,000).
      final report = reportFor(
        month: '2026-10',
        now: DateTime(2026, 11, 1),
        expenses: <LocalExpense>[
          _spend(
            id: 'w1',
            title: 'Saree gift',
            amount: 9000.0,
            category: 'Weddings',
            date: DateTime(2026, 10, 5),
          ),
          _spend(
            id: 'w2',
            title: 'Florist',
            amount: 6000.0,
            category: 'Weddings',
            date: DateTime(2026, 10, 6),
          ),
          _spend(
            id: 'g1',
            title: 'Blinkit',
            amount: 2500.0,
            category: 'Groceries',
            date: DateTime(2026, 10, 7),
          ),
          _spend(
            id: 'g2',
            title: 'Blinkit',
            amount: 2500.0,
            category: 'Groceries',
            date: DateTime(2026, 10, 8),
          ),
          _spend(
            id: 'h1',
            title: 'Dental checkup',
            amount: 5000.0,
            category: 'Health',
            date: DateTime(2026, 10, 9),
          ),
        ],
        billsSource: const _FixedBillsSource(0),
        loansSource: const _FixedLoansSource(),
        savingsSource: const ZeroMoneySavingsSource(),
        currentUserId: saba.id,
      );

      expect(report.whereItWent.topCategory!.label, 'Weddings');
      expect(report.whereItWent.topCategory!.total, 15000.0);
      expect(report.whereItWent.topCategory!.topRepeatedTitles, isEmpty);
      expect(report.whereItWent.topCategory!.mostPhrase, isNull);
      expect(report.whereItWent.topCategory!.subtitle, '60% · 2 spends');

      // Tied ₹5,000 categories break tie by spendCount desc (Groceries 2 > Health 1).
      expect(report.whereItWent.restCategories, hasLength(2));
      expect(report.whereItWent.restCategories[0].label, 'Groceries');
      expect(report.whereItWent.restCategories[1].label, 'Health');
      expect(
        report.whereItWent.topCategory!.sharePercent +
            report.whereItWent.restCategories[0].sharePercent +
            report.whereItWent.restCategories[1].sharePercent,
        100,
      );

      // 2. When the biggest category has exactly one repeating title, mostPhrase reads "<Title> most".
      final singleRepeat = computeReportWhereItWent(
        monthSpends: <LocalExpense>[
          _spend(
            id: 'g1',
            title: 'Blinkit, bread',
            amount: 600.0,
            category: 'Groceries',
            date: DateTime(2026, 10, 1),
          ),
          _spend(
            id: 'g2',
            title: 'Blinkit, milk',
            amount: 400.0,
            category: 'Groceries',
            date: DateTime(2026, 10, 2),
          ),
          _spend(
            id: 'g3',
            title: 'Vegetables',
            amount: 300.0,
            category: 'Groceries',
            date: DateTime(2026, 10, 3),
          ),
        ],
        monthBudget: resolveBudgetForMonth(
          month: '2026-10',
          rows: const <LocalBudgetMonth>[],
        ),
      );
      expect(singleRepeat.topCategory!.mostPhrase, 'Blinkit most');
    });

    test(
        'two categories over budget sorts Over budget by rupee overage while nextMonthSuggestion picks highest ratio > 1.25',
        () {
      // Home: spent ₹12,000 on ₹10,000 budget -> ₹2,000 over (ratio 1.20 <= 1.25).
      // Eating out: spent ₹5,500 on ₹4,000 budget -> ₹1,500 over (ratio 1.375 > 1.25).
      final report = reportFor(
        month: '2026-10',
        now: DateTime(2026, 11, 1),
        expenses: <LocalExpense>[
          _spend(
            id: 'o1',
            title: 'Sofa repair',
            amount: 12000.0,
            category: 'Home',
            date: DateTime(2026, 10, 12),
          ),
          _spend(
            id: 'o2',
            title: 'Dinner out',
            amount: 5500.0,
            category: 'Eating out',
            date: DateTime(2026, 10, 18),
          ),
        ],
        budgetRows: <LocalBudgetMonth>[
          _budgetRow(
            month: '2026-10',
            total: 15000.0,
            byCategory: const <String, double>{
              'Home': 10000.0,
              'Eating out': 4000.0,
            },
          ),
        ],
        billsSource: const _FixedBillsSource(0),
        loansSource: const _FixedLoansSource(),
        savingsSource: const ZeroMoneySavingsSource(),
        currentUserId: saba.id,
      );

      expect(
        report.categoryBudgets.kind,
        ReportCategoryBudgetsKind.overBudget,
      );
      expect(report.categoryBudgets.countLabel, '2 categories');
      expect(report.categoryBudgets.rows[0].label, 'Home');
      expect(report.categoryBudgets.rows[0].statusLabel, '₹2,000 over');
      expect(report.categoryBudgets.rows[1].label, 'Eating out');
      expect(report.categoryBudgets.rows[1].statusLabel, '₹1,500 over');

      // Suggestion picks Eating out (1.375 > 1.25), midpoint (4000+5500)/2 = 4750 -> ₹5,000!
      expect(report.nextMonthSuggestion, isNotNull);
      expect(report.nextMonthSuggestion!.categoryLabel, 'Eating out');
      expect(report.nextMonthSuggestion!.suggestedCategoryBudget, 5000.0);

      // When both over-budget categories are <= 1.25x, suggestion is omitted cleanly.
      final mildOver = reportFor(
        month: '2026-10',
        now: DateTime(2026, 11, 1),
        expenses: <LocalExpense>[
          _spend(
            id: 'm1',
            title: 'Sofa repair',
            amount: 12000.0,
            category: 'Home',
            date: DateTime(2026, 10, 12),
          ),
          _spend(
            id: 'm2',
            title: 'Dinner out',
            amount: 4800.0,
            category: 'Eating out',
            date: DateTime(2026, 10, 18),
          ),
        ],
        budgetRows: <LocalBudgetMonth>[
          _budgetRow(
            month: '2026-10',
            total: 15000.0,
            byCategory: const <String, double>{
              'Home': 10000.0,
              'Eating out': 4000.0,
            },
          ),
        ],
        billsSource: const _FixedBillsSource(0),
        loansSource: const _FixedLoansSource(),
        savingsSource: const ZeroMoneySavingsSource(),
        currentUserId: saba.id,
      );
      expect(
        mildOver.categoryBudgets.kind,
        ReportCategoryBudgetsKind.overBudget,
      );
      expect(mildOver.nextMonthSuggestion, isNull);
    });

    test('paise precision, 28-day Feb, 29-day leap Feb, 31-day Dec rollover, and Money date states', () {
      // 1. Paise precision + 28-day Feb boundary + dayOfMonth=31 clamping.
      final paiseReport = reportFor(
        month: '2026-02',
        now: DateTime(2026, 3, 1),
        expenses: <LocalExpense>[
          _spend(
            id: 'p1',
            title: 'Milk',
            amount: 100.33,
            category: 'Groceries',
            date: DateTime(2026, 2, 28, 23, 59),
          ),
          _spend(
            id: 'p2',
            title: 'Bread',
            amount: 100.33,
            category: 'Groceries',
            paidBy: ancy.id,
            date: DateTime(2026, 2, 14, 9, 0),
          ),
          _spend(
            id: 'p3',
            title: 'Auto',
            amount: 99.84,
            category: 'Fuel',
            date: DateTime(2026, 2, 1, 8, 0),
          ),
          // 1 Mar is outside 28-day Feb!
          _spend(
            id: 'p_mar',
            title: 'March coffee',
            amount: 250.0,
            category: 'Eating out',
            date: DateTime(2026, 3, 1, 8, 0),
          ),
        ],
        budgetRows: <LocalBudgetMonth>[
          _budgetRow(month: '2026-02', total: 300.0),
        ],
        incomes: <LocalIncome>[
          LocalIncome(
            id: 'inc_31',
            homeId: homeId,
            name: 'Salary',
            kind: 'monthly',
            category: 'Salary',
            source: 'Studio Nine',
            whoUserId: saba.id,
            dayOfMonth: 31, // Clamps to 28 Feb in 28-day month!
            markedHow: 'auto',
            startsOn: '2026-01-01',
            receivedOn: null,
            stoppedOn: null,
            visibility: 'amount',
            note: null,
            accountRef: null,
            goalRef: null,
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: saba.id,
            updatedAt: DateTime.utc(2026, 1, 1),
            updatedBy: saba.id,
          ),
        ],
        incomeAmounts: <LocalIncomeAmount>[
          LocalIncomeAmount(
            incomeId: 'inc_31',
            effectiveFrom: '2026-01-01',
            amount: 1000.50,
            updatedAt: DateTime.utc(2026, 1, 1),
            updatedBy: saba.id,
          ),
        ],
        billsSource: const _FixedBillsSource(0),
        loansSource: const _FixedLoansSource(),
        savingsSource: const ZeroMoneySavingsSource(),
        currentUserId: saba.id,
        partnerUserId: ancy.id,
        partnerLabel: 'Ancy',
        moneyDateMarks: <LocalMoneyDateMark>[
          LocalMoneyDateMark(
            homeId: homeId,
            month: '2026-02',
            userId: saba.id,
            seenAt: DateTime.utc(2026, 3, 1, 9, 0),
          ),
        ],
      );

      expect(paiseReport.header.daysInMonth, 28);
      expect(paiseReport.header.stampLabel, '1 MAR 2026');
      expect(paiseReport.header.spent, 300.50);
      expect(paiseReport.header.overBudgetBy, 0.50);
      expect(paiseReport.header.budgetStatusLine, '₹0.50 over budget');
      expect(paiseReport.incomeAndExpenses.income, 1000.50);
      expect(paiseReport.incomeAndExpenses.left, 700.0);
      expect(
        paiseReport.whoSpent.viewer.sharePercent +
            paiseReport.whoSpent.partner.sharePercent,
        100,
      );
      expect(paiseReport.moneyDate.viewer.hasSeen, isTrue);
      expect(paiseReport.moneyDate.viewer.badgeLabel, 'Seen');
      expect(paiseReport.moneyDate.canViewerMarkSeen, isFalse);
      expect(paiseReport.moneyDate.partner!.badgeLabel, 'Not yet');
      expect(
        paiseReport.moneyDate.afterViewerSeenFootnote,
        'Cove nudges Ancy tonight. Next money date: 1 Apr.',
      );

      // 2. Leap-year 29-day February ('2028-02') + 31-day December rollover ('2026-12').
      final leapFeb = reportFor(
        month: '2028-02',
        now: DateTime(2028, 3, 1),
        expenses: <LocalExpense>[
          _spend(
            id: 'lf29',
            title: 'Leap day dinner',
            amount: 900.0,
            category: 'Eating out',
            date: DateTime(2028, 2, 29, 20, 0),
          ),
        ],
        billsSource: const _FixedBillsSource(0),
        loansSource: const _FixedLoansSource(),
        savingsSource: const ZeroMoneySavingsSource(),
        currentUserId: saba.id,
      );
      expect(leapFeb.header.daysInMonth, 29);
      expect(leapFeb.header.spent, 900.0);

      final decReport = reportFor(
        month: '2026-12',
        now: DateTime(2027, 1, 1),
        expenses: <LocalExpense>[
          _spend(
            id: 'd31',
            title: 'NYE dinner',
            amount: 8000.0,
            category: 'Eating out',
            date: DateTime(2026, 12, 31, 22, 30),
          ),
        ],
        budgetRows: <LocalBudgetMonth>[
          _budgetRow(
            month: '2026-12',
            total: 5000.0,
            byCategory: const <String, double>{'Eating out': 4000.0},
          ),
        ],
        billsSource: const _FixedBillsSource(0),
        loansSource: const _FixedLoansSource(),
        savingsSource: const ZeroMoneySavingsSource(),
        currentUserId: saba.id,
        partnerUserId: ancy.id,
        partnerLabel: 'Ancy',
        moneyDateMarks: <LocalMoneyDateMark>[
          LocalMoneyDateMark(
            homeId: homeId,
            month: '2026-12',
            userId: saba.id,
            seenAt: DateTime.utc(2027, 1, 1, 10, 0),
          ),
          LocalMoneyDateMark(
            homeId: homeId,
            month: '2026-12',
            userId: ancy.id,
            seenAt: DateTime.utc(2027, 1, 1, 10, 5),
          ),
        ],
      );
      expect(decReport.header.daysInMonth, 31);
      expect(decReport.header.stampLabel, '1 JAN 2027');
      expect(decReport.nextMonthSuggestion!.eyebrow, 'FOR JANUARY');
      expect(decReport.moneyDate.bothSeen, isTrue);
    });
  });

  group('V3.3f — reportToOpenOnce & reachableReportMonths', () {
    test(
        'opens the month that just ended on or after the 1st per person until marked seen or dismissed ("Later"), while past reports stay reachable',
        () async {
      final fixture = V3ReportFixtures.octoberOverBudget();
      final base = fixture.moneyBase;

      // 1. On 1 Nov 2026 (and on 9 Nov 2026 if first open is after the 1st), returns '2026-10'.
      expect(
        reportToOpenOnce(
          now: DateTime(2026, 11, 1, 9, 0),
          userId: saba.id,
          moneyDateMarks: const <LocalMoneyDateMark>[],
          dismissedLaterMonths: const <String>{},
          expenses: base.expenses,
          budgetRows: base.budgetRows,
          incomes: base.incomes,
          incomeAmounts: base.incomeAmounts,
        ),
        '2026-10',
      );
      expect(
        reportToOpenOnce(
          now: DateTime(2026, 11, 9, 20, 0),
          userId: saba.id,
          moneyDateMarks: const <LocalMoneyDateMark>[],
          dismissedLaterMonths: const <String>{},
          expenses: base.expenses,
          budgetRows: base.budgetRows,
          incomes: base.incomes,
          incomeAmounts: base.incomeAmounts,
        ),
        '2026-10',
      );

      // 2. Saba marks '2026-10' seen -> suppressed for Saba, STILL opens for Ancy!
      final sabaSeen = <LocalMoneyDateMark>[
        LocalMoneyDateMark(
          homeId: homeId,
          month: '2026-10',
          userId: saba.id,
          seenAt: DateTime.utc(2026, 11, 1, 9, 15),
        ),
      ];
      expect(
        reportToOpenOnce(
          now: DateTime(2026, 11, 2),
          userId: saba.id,
          moneyDateMarks: sabaSeen,
          dismissedLaterMonths: const <String>{},
          expenses: base.expenses,
          budgetRows: base.budgetRows,
          incomes: base.incomes,
          incomeAmounts: base.incomeAmounts,
        ),
        isNull,
      );
      expect(
        reportToOpenOnce(
          now: DateTime(2026, 11, 2),
          userId: ancy.id,
          moneyDateMarks: sabaSeen,
          dismissedLaterMonths: const <String>{},
          expenses: base.expenses,
          budgetRows: base.budgetRows,
          incomes: base.incomes,
          incomeAmounts: base.incomeAmounts,
        ),
        '2026-10',
      );

      // 3. "Later" dismiss via V3ReportAutoOpenDismissedNotifier suppresses auto-open
      //    for Saba WITHOUT marking Money date seen, and keeps past reports reachable.
      final container = ProviderContainer(
        overrides: [
          ...base.providerOverrides(
            selectedMonth: '2026-10',
            loansSource: fixture.loansSource,
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(v3ReportToOpenOnceProvider), '2026-10');
      expect(container.read(v3PendingAutoOpenReportProvider), isNotNull);

      await container
          .read(v3ReportDismissedLaterMonthsProvider.notifier)
          .dismissLater('2026-10');

      expect(container.read(v3ReportToOpenOnceProvider), isNull);
      expect(container.read(v3PendingAutoOpenReportProvider), isNull);
      // Money date mark is still unseen!
      expect(
        container
            .read(v3ReportForMonthProvider('2026-10'))
            .moneyDate
            .canViewerMarkSeen,
        isTrue,
      );
      // Past reports stay reachable from the month picker!
      expect(
        container.read(v3ReachableReportMonthsProvider),
        containsAll(<String>['2026-10', '2026-09']),
      );

      // 4. Day-one household with zero activity in the ended month never auto-opens an empty report.
      expect(
        reportToOpenOnce(
          now: DateTime(2026, 11, 1),
          userId: saba.id,
          moneyDateMarks: const <LocalMoneyDateMark>[],
          dismissedLaterMonths: const <String>{},
          expenses: const <LocalExpense>[],
          budgetRows: const <LocalBudgetMonth>[],
          incomes: const <LocalIncome>[],
        ),
        isNull,
      );
    });
  });
}
