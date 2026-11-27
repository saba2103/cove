import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/encryption_service.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/spends/budget_months.dart';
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

LocalBudgetMonth _row({
  String homeId = 'home_1',
  required String month,
  double? total,
  Map<String, double> categories = const <String, double>{},
  DateTime? updatedAt,
  String updatedBy = 'user_saba',
}) {
  return LocalBudgetMonth(
    homeId: homeId,
    month: month,
    total: total,
    categoryJson: encodeBudgetCategoryMap(categories),
    updatedAt: updatedAt ?? DateTime.utc(2026, 10, 1, 9, 0),
    updatedBy: updatedBy,
  );
}

Map<String, dynamic> _outboxRowToRelayRecord(
  LocalOutboxEvent row,
) {
  return <String, dynamic>{
    'id': row.id,
    'home_id': row.homeId,
    'actor_id': row.actorId,
    'event_type': row.eventType,
    'encrypted_payload': row.encryptedPayload,
    'created_at': row.createdAt.toUtc().toIso8601String(),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const homeId = 'home_budget_v3_2a';
  const saba = CoveUser(
    id: 'user_saba',
    email: 'saba@cove.app',
    displayName: 'Saba',
  );
  const ancy = CoveUser(
    id: 'user_ancy',
    email: 'ancy@cove.app',
    displayName: 'Ancy',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    MonthlyBudgetNotifier.storage = const FlutterSecureStorage();
    V3ShellFlagNotifier.resetTestState();
  });

  group('V3.2a — Pure reading rule (resolveBudgetForMonth)', () {
    test('returns exact month row when present (total + categories)', () {
      final rows = <LocalBudgetMonth>[
        _row(
          month: '2026-09',
          total: 42000,
          categories: const <String, double>{'groceries': 10000},
        ),
        _row(
          month: '2026-10',
          total: 50000,
          categories: const <String, double>{
            'groceries': 12000,
            'eatingOut': 4000,
          },
        ),
      ];

      final resolved = resolveBudgetForMonth(
        month: '2026-10',
        rows: rows,
        legacyMonthlyBudget: 35000,
      );

      expect(resolved.month, '2026-10');
      expect(resolved.source, BudgetMonthSource.exactMonth);
      expect(resolved.sourceMonth, '2026-10');
      expect(resolved.total, 50000);
      expect(resolved.effectiveTotal, 50000);
      expect(resolved.hasTotal, isTrue);
      expect(resolved.categories, <String, double>{
        'eatingOut': 4000,
        'groceries': 12000,
      });
      expect(resolved.categoryBudget('groceries'), 12000);
      expect(resolved.categoryBudget('travel'), isNull);
    });

    test('carries forward the latest row strictly before M when M has no row', () {
      // Unsorted input list including an older month, a closer prior month, and a future month.
      final rows = <LocalBudgetMonth>[
        _row(
          month: '2026-12',
          total: 65000,
          categories: const <String, double>{'gifts': 15000},
        ),
        _row(
          month: '2026-07',
          total: 38000,
          categories: const <String, double>{'groceries': 9000},
        ),
        _row(
          month: '2026-09',
          total: 48000,
          categories: const <String, double>{
            'groceries': 11000,
            'fuel': 3000,
          },
        ),
      ];

      final oct = resolveBudgetForMonth(
        month: '2026-10',
        rows: rows,
        legacyMonthlyBudget: 30000,
      );
      expect(oct.source, BudgetMonthSource.carriedForward);
      expect(oct.sourceMonth, '2026-09');
      expect(oct.total, 48000);
      expect(oct.categories, <String, double>{
        'fuel': 3000,
        'groceries': 11000,
      });

      final nov = resolveBudgetForMonth(
        month: '2026-11',
        rows: rows,
        legacyMonthlyBudget: 30000,
      );
      expect(nov.source, BudgetMonthSource.carriedForward);
      expect(nov.sourceMonth, '2026-09');
      expect(nov.total, 48000);
    });

    test(
        'falls back to LocalHomes.monthlyBudget with empty categories when no row exists on or before M',
        () {
      final rows = <LocalBudgetMonth>[
        _row(
          month: '2026-11',
          total: 55000,
          categories: const <String, double>{'groceries': 12000},
        ),
      ];

      final oct = resolveBudgetForMonth(
        month: '2026-10',
        rows: rows,
        legacyMonthlyBudget: 45000,
      );
      expect(oct.source, BudgetMonthSource.legacyHomeFallback);
      expect(oct.sourceMonth, isNull);
      expect(oct.total, 45000);
      expect(oct.categories, isEmpty);

      final noneWhenNull = resolveBudgetForMonth(
        month: '2026-10',
        rows: rows,
        legacyMonthlyBudget: null,
      );
      expect(noneWhenNull.source, BudgetMonthSource.none);
      expect(noneWhenNull.total, isNull);
      expect(noneWhenNull.hasTotal, isFalse);
      expect(noneWhenNull.categories, isEmpty);

      final noneWhenZero = resolveBudgetForMonth(
        month: '2026-10',
        rows: const <LocalBudgetMonth>[],
        legacyMonthlyBudget: 0,
      );
      expect(noneWhenZero.source, BudgetMonthSource.none);
      expect(noneWhenZero.total, isNull);
    });

    test('past months are never changed by editing a later month', () {
      final sepRow = _row(
        month: '2026-09',
        total: 44000,
        categories: const <String, double>{'groceries': 10000},
      );

      final beforeNovEdit = <LocalBudgetMonth>[sepRow];
      final sepBefore = resolveBudgetForMonth(
        month: '2026-09',
        rows: beforeNovEdit,
        legacyMonthlyBudget: 40000,
      );
      final octBefore = resolveBudgetForMonth(
        month: '2026-10',
        rows: beforeNovEdit,
        legacyMonthlyBudget: 40000,
      );

      // Now November is edited to a new budget and categories.
      final afterNovEdit = <LocalBudgetMonth>[
        sepRow,
        _row(
          month: '2026-11',
          total: 60000,
          categories: const <String, double>{
            'groceries': 14000,
            'gifts': 8000,
          },
        ),
      ];

      final sepAfter = resolveBudgetForMonth(
        month: '2026-09',
        rows: afterNovEdit,
        legacyMonthlyBudget: 40000,
      );
      final octAfter = resolveBudgetForMonth(
        month: '2026-10',
        rows: afterNovEdit,
        legacyMonthlyBudget: 40000,
      );
      final novAfter = resolveBudgetForMonth(
        month: '2026-11',
        rows: afterNovEdit,
        legacyMonthlyBudget: 40000,
      );

      expect(sepAfter, equals(sepBefore));
      expect(octAfter, equals(octBefore));
      expect(octAfter.total, 44000);
      expect(novAfter.total, 60000);
      expect(novAfter.categories['gifts'], 8000);
    });

    test(
        'explicit cleared row (total: null) stops prior month carry-forward and ignores legacy fallback',
        () {
      final rows = <LocalBudgetMonth>[
        _row(
          month: '2026-09',
          total: 50000,
          categories: const <String, double>{'groceries': 12000},
        ),
        _row(
          month: '2026-10',
          total: null,
          categories: const <String, double>{},
        ),
      ];

      final oct = resolveBudgetForMonth(
        month: '2026-10',
        rows: rows,
        legacyMonthlyBudget: 50000,
      );
      expect(oct.source, BudgetMonthSource.exactMonth);
      expect(oct.total, isNull);
      expect(oct.hasTotal, isFalse);
      expect(oct.categories, isEmpty);

      final nov = resolveBudgetForMonth(
        month: '2026-11',
        rows: rows,
        legacyMonthlyBudget: 50000,
      );
      expect(nov.source, BudgetMonthSource.carriedForward);
      expect(nov.sourceMonth, '2026-10');
      expect(nov.total, isNull);
      expect(nov.categories, isEmpty);
    });

    test('rejects invalid month keys', () {
      expect(
        () => resolveBudgetForMonth(
          month: '2026-13',
          rows: const <LocalBudgetMonth>[],
        ),
        throwsArgumentError,
      );
      expect(
        () => resolveBudgetForMonth(
          month: '2026-9',
          rows: const <LocalBudgetMonth>[],
        ),
        throwsArgumentError,
      );
    });
  });

  group('V3.2a — Writing, v3 flag gating, and LocalHomes.monthlyBudget mirror', () {
    Future<(
      AppDatabase,
      ProviderContainer,
      _InMemoryHomeKeyStore,
    )> createHarness({
      required bool v3Enabled,
      required DateTime fixedNow,
      double? initialHomeBudget = 40000.0,
    }) async {
      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
      await keyStore.saveKey(homeId, crypto.generateHomeKey());

      await db.into(db.localHomes).insert(
            LocalHomesCompanion.insert(
              id: homeId,
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: Value(initialHomeBudget),
              createdAt: DateTime.utc(2026, 1, 1),
              createdBy: saba.id,
            ),
          );

      SharedPreferences.setMockInitialValues(<String, Object>{
        V3ShellFlagNotifier.prefKey: v3Enabled,
      });
      V3ShellFlagNotifier.cachedInitialValue = v3Enabled;

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          homeKeyStoreProvider.overrideWithValue(keyStore),
          sodiumCryptoServiceProvider.overrideWithValue(crypto),
          activeHomeIdProvider.overrideWith(() => _ActiveHomeIdStub(homeId)),
          authProvider.overrideWith(() => _TestAuthNotifier(saba)),
          homeClockNowProvider.overrideWithValue(fixedNow),
        ],
      );
      return (db, container, keyStore);
    }

    test(
        'setting budget for M writes ONLY row M, mirrors current-month total to LocalHomes.monthlyBudget when v3 flag is on, and leaves past months intact',
        () async {
      await withClock(Clock.fixed(DateTime.utc(2026, 10, 15, 10, 30)), () async {
        final (db, container, _) = await createHarness(
          v3Enabled: true,
          fixedNow: DateTime(2026, 10, 15, 10, 30),
          initialHomeBudget: 40000.0,
        );
        addTearDown(() async {
          container.dispose();
          await db.close();
        });

        // Seed September row (₹42,000).
        await db.into(db.localBudgetMonths).insert(
              LocalBudgetMonthsCompanion.insert(
                homeId: homeId,
                month: '2026-09',
                total: const Value(42000.0),
                categoryJson: const Value('{"groceries":10000.0}'),
                updatedAt: DateTime.utc(2026, 9, 1),
                updatedBy: saba.id,
              ),
            );

        container.listen(activeHomeBudgetMonthsProvider, (_, _) {});
        container.listen(activeHomeProvider, (_, _) {});
        container.listen(monthlyBudgetProvider, (_, _) {});
        await pumpEventQueue();

        final controller = container.read(budgetMonthsControllerProvider);

        // 1. Set current month ('2026-10') total to ₹50,000 + categories.
        await controller.setMonthBudget(
          month: '2026-10',
          total: 50000.0,
          categories: const <String, double>{
            'groceries': 12000.0,
            'eatingOut': 4000.0,
          },
        );
        await pumpEventQueue();

        final rows = await db.getBudgetMonths(homeId);
        expect(rows.map((r) => r.month).toList(), <String>['2026-09', '2026-10']);
        expect(rows[0].total, 42000.0);
        expect(rows[0].categoryJson, '{"groceries":10000.0}');
        expect(rows[1].total, 50000.0);

        // Mirrored to LocalHomes.monthlyBudget, secure storage, and monthlyBudgetProvider!
        var homeRow = await (db.select(db.localHomes)
              ..where((t) => t.id.equals(homeId)))
            .getSingle();
        expect(homeRow.monthlyBudget, 50000.0);
        expect(container.read(monthlyBudgetProvider), 50000.0);
        expect(
          await MonthlyBudgetNotifier.storage.read(
            key: 'cove_monthly_budget_$homeId',
          ),
          '50000.0',
        );

        // Exact one outbox event emitted for the write.
        final outboxAfterFirst = await db.select(db.localOutboxEvents).get();
        expect(outboxAfterFirst, hasLength(1));
        expect(outboxAfterFirst.single.eventType, BudgetMonthEventTypes.updated);

        // 2. Editing a past month ('2026-09') while '2026-10' has its own ₹50,000
        //    row writes ONLY '2026-09' and leaves LocalHomes.monthlyBudget at ₹50,000.
        await controller.setMonthBudget(
          month: '2026-09',
          total: 39000.0,
          categories: const <String, double>{'groceries': 9500.0},
        );
        await pumpEventQueue();

        homeRow = await (db.select(db.localHomes)
              ..where((t) => t.id.equals(homeId)))
            .getSingle();
        expect(homeRow.monthlyBudget, 50000.0);
        expect(
          container.read(v3BudgetForMonthProvider('2026-09')).total,
          39000.0,
        );
        expect(
          container.read(v3CurrentMonthBudgetProvider).total,
          50000.0,
        );

        // 3. Clearing the current month ('2026-10') to 0 / empty sets total = null
        //    on '2026-10' and clears LocalHomes.monthlyBudget to null.
        await controller.setMonthBudget(
          month: '2026-10',
          total: 0,
          categories: const <String, double>{},
        );
        await pumpEventQueue();

        homeRow = await (db.select(db.localHomes)
              ..where((t) => t.id.equals(homeId)))
            .getSingle();
        expect(homeRow.monthlyBudget, isNull);
        expect(container.read(monthlyBudgetProvider), isNull);
        expect(container.read(v3CurrentMonthBudgetProvider).total, isNull);
        // September remains 39,000!
        expect(
          container.read(v3BudgetForMonthProvider('2026-09')).total,
          39000.0,
        );
      });
    });

    test(
        'when v3 flag is OFF, LocalHomes.monthlyBudget is not overwritten by v3 setMonthBudget and legacy v2 MonthlyBudgetNotifier keeps working',
        () async {
      await withClock(Clock.fixed(DateTime.utc(2026, 10, 15, 10, 30)), () async {
        final (db, container, _) = await createHarness(
          v3Enabled: false,
          fixedNow: DateTime(2026, 10, 15, 10, 30),
          initialHomeBudget: 35000.0,
        );
        addTearDown(() async {
          container.dispose();
          await db.close();
        });

        container.listen(activeHomeProvider, (_, _) {});
        container.listen(monthlyBudgetProvider, (_, _) {});
        await pumpEventQueue();

        expect(container.read(v3ShellProvider), isFalse);
        expect(container.read(monthlyBudgetProvider), 35000.0);

        await container.read(budgetMonthsControllerProvider).setMonthBudget(
              month: '2026-10',
              total: 60000.0,
              categories: const <String, double>{'groceries': 15000.0},
            );
        await pumpEventQueue();

        final homeRow = await (db.select(db.localHomes)
              ..where((t) => t.id.equals(homeId)))
            .getSingle();
        expect(homeRow.monthlyBudget, 35000.0);
        expect(container.read(monthlyBudgetProvider), 35000.0);

        // v2 MonthlyBudgetNotifier.setBudget still updates LocalHomes.monthlyBudget.
        await container.read(monthlyBudgetProvider.notifier).setBudget(41000.0);
        final updatedHome = await (db.select(db.localHomes)
              ..where((t) => t.id.equals(homeId)))
            .getSingle();
        expect(updatedHome.monthlyBudget, 41000.0);
      });
    });
  });

  group('V3.2a — Outbox round trip, tombstones, mixed builds & two-device LWW merge', () {
    Future<(
      AppDatabase,
      LocalStateStoreImpl,
      EventStoreImpl,
      SyncEngineImpl,
    )> createDevice({
      required String userId,
      required Uint8List sharedHomeKey,
      double? initialLegacyBudget,
    }) async {
      final db = AppDatabase(NativeDatabase.memory());
      await db.into(db.localHomes).insert(
            LocalHomesCompanion.insert(
              id: homeId,
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: Value(initialLegacyBudget),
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
        'encrypted outbox round trip syncs budget month & categories to partner phone, records applied event, and stays silent for push notifications',
        () async {
      await withClock(Clock.fixed(DateTime.utc(2026, 10, 15, 11, 0)), () async {
        final sharedKey = SodiumCryptoService().generateHomeKey();
        final (dbA, _, _, engineA) = await createDevice(
          userId: saba.id,
          sharedHomeKey: sharedKey,
        );
        final (dbB, _, _, engineB) = await createDevice(
          userId: ancy.id,
          sharedHomeKey: sharedKey,
        );
        addTearDown(() async {
          await engineA.stop();
          await engineB.stop();
          await dbA.close();
          await dbB.close();
        });

        await engineA.dispatchLocalEvent(
          eventType: BudgetMonthEventTypes.updated,
          homeId: homeId,
          payload: <String, dynamic>{
            'home_id': homeId,
            'month': '2026-10',
            'total': 50000.0,
            'categories': const <String, double>{
              'groceries': 12000.0,
              'eatingOut': 4000.0,
              'pets': 2500.0,
            },
            'updated_at': DateTime.utc(2026, 10, 15, 11, 0).toIso8601String(),
            'updated_by': saba.id,
            'mirror_legacy_monthly_budget': true,
            'legacy_monthly_budget': 50000.0,
            'legacy_monthly_budget_month': '2026-10',
          },
        );

        final outboxA = await dbA.select(dbA.localOutboxEvents).get();
        expect(outboxA, hasLength(1));
        final relayRecord = _outboxRowToRelayRecord(outboxA.single);
        // Transport payload is encrypted AEAD JSON, not plaintext category names.
        expect(
          relayRecord['encrypted_payload'].toString().contains('groceries'),
          isFalse,
        );

        // Partner device B receives and decrypts the relay record.
        await engineB.handleInboundEvent(relayRecord, isLiveEvent: true);

        final monthOnB = await dbB.getBudgetMonth(homeId, '2026-10');
        expect(monthOnB, isNotNull);
        expect(monthOnB!.total, 50000.0);
        expect(decodeBudgetCategoryMap(monthOnB.categoryJson), <String, double>{
          'eatingOut': 4000.0,
          'groceries': 12000.0,
          'pets': 2500.0,
        });
        expect(monthOnB.updatedBy, saba.id);
        expect(await dbB.hasAppliedEvent(outboxA.single.id), isTrue);

        final homeOnB = await (dbB.select(dbB.localHomes)
              ..where((t) => t.id.equals(homeId)))
            .getSingle();
        expect(homeOnB.monthlyBudget, 50000.0);

        // Budget events are silent in Quiet Ledger notifications (§3).
        final copy = composeNotification(
          DecryptedEvent(
            id: outboxA.single.id,
            homeId: homeId,
            eventType: BudgetMonthEventTypes.updated,
            actorId: saba.id,
            payload: const <String, dynamic>{
              'month': '2026-10',
              'total': 50000.0,
            },
          ),
          NotificationContext(
            partnerName: 'Saba',
            homeName: 'Our Cove',
            currencySymbol: '₹',
            today: DateTime(2026, 10, 15),
            viewerUserId: ancy.id,
          ),
        );
        expect(copy, isNull);
      });
    });

    test(
        'tombstone blocks older out-of-order budget_month_updated replay and clears cleanly when superseded by a newer update',
        () async {
      final sharedKey = SodiumCryptoService().generateHomeKey();
      final (db, store, _, _) = await createDevice(
        userId: ancy.id,
        sharedHomeKey: sharedKey,
      );
      addTearDown(db.close);

      final tCreate = DateTime.utc(2026, 10, 15, 10, 0, 0);
      final tDelete = DateTime.utc(2026, 10, 15, 10, 1, 0);
      final tRecreate = DateTime.utc(2026, 10, 15, 10, 5, 0);

      // 1. Delete arrives FIRST (out of order) at 10:01.
      await store.applyEvent(
        eventId: 'evt_del_1',
        homeId: homeId,
        eventType: BudgetMonthEventTypes.deleted,
        payload: <String, dynamic>{
          'home_id': homeId,
          'month': '2026-10',
          'deleted_at': tDelete.toIso8601String(),
        },
        timestamp: tDelete,
        authorId: saba.id,
      );

      expect(
        await db.isTombstoned(budgetMonthTombstoneId(homeId, '2026-10')),
        isTrue,
      );

      // 2. Older create from 10:00 arrives late -> blocked by tombstone!
      await store.applyEvent(
        eventId: 'evt_create_old',
        homeId: homeId,
        eventType: BudgetMonthEventTypes.updated,
        payload: <String, dynamic>{
          'home_id': homeId,
          'month': '2026-10',
          'total': 45000.0,
          'categories': const <String, double>{'groceries': 10000.0},
          'updated_at': tCreate.toIso8601String(),
        },
        timestamp: tCreate,
        authorId: saba.id,
      );
      expect(await db.getBudgetMonth(homeId, '2026-10'), isNull);

      // 3. Newer budget set at 10:05 supersedes and clears the tombstone!
      await store.applyEvent(
        eventId: 'evt_create_new',
        homeId: homeId,
        eventType: BudgetMonthEventTypes.updated,
        payload: <String, dynamic>{
          'home_id': homeId,
          'month': '2026-10',
          'total': 52000.0,
          'categories': const <String, double>{'groceries': 13000.0},
          'updated_at': tRecreate.toIso8601String(),
        },
        timestamp: tRecreate,
        authorId: saba.id,
      );

      final recreated = await db.getBudgetMonth(homeId, '2026-10');
      expect(recreated, isNotNull);
      expect(recreated!.total, 52000.0);
      expect(
        await db.isTombstoned(budgetMonthTombstoneId(homeId, '2026-10')),
        isFalse,
      );
    });

    test(
        'mixed builds do not crash on unknown event types, and first-launch v14 reconciliation replays budget_month_* events previously skipped by a v13 phone',
        () async {
      final crypto = SodiumCryptoService();
      final sharedKey = crypto.generateHomeKey();
      final (db, stateStore, eventStore, _) = await createDevice(
        userId: ancy.id,
        sharedHomeKey: sharedKey,
      );
      addTearDown(db.close);

      // 1. Unknown future event type arrives -> recorded in applied_events, zero crash.
      await stateStore.applyEvent(
        eventId: 'evt_future_v15_unknown',
        homeId: homeId,
        eventType: 'future_v15_budget_rule_updated',
        payload: const <String, dynamic>{'some_new_field': 123},
        timestamp: DateTime.utc(2026, 10, 15, 9, 0),
        authorId: saba.id,
      );
      expect(await db.hasAppliedEvent('evt_future_v15_unknown'), isTrue);

      // 2. Simulate what happened while Ancy's phone was still on v13:
      //    `evt_v14_from_saba` was recorded in `local_applied_events`, while
      //    `local_budget_months` did not exist yet (so it is empty after upgrade).
      await db.recordAppliedEvent('evt_v14_from_saba');
      expect(await db.getBudgetMonths(homeId), isEmpty);

      final plaintext = jsonEncode(<String, dynamic>{
        'home_id': homeId,
        'month': '2026-10',
        'total': 50000.0,
        'categories': const <String, double>{'groceries': 12000.0},
        'updated_at': DateTime.utc(2026, 10, 15, 9, 30).toIso8601String(),
        'updated_by': saba.id,
      });
      final enc = await crypto.encrypt(
        plaintextJson: plaintext,
        homeKey: sharedKey,
      );
      final transport = crypto.serializeToTransportString(
        EncryptedPayload(ciphertext: enc.ciphertext, nonce: enc.nonce),
      );

      final keyStore = _InMemoryHomeKeyStore();
      await keyStore.saveKey(homeId, sharedKey);

      var remoteFetchCount = 0;
      final upgradedEngine = SyncEngineImpl(
        eventStore: eventStore,
        localStateStore: stateStore,
        encryptionService: crypto,
        keyStore: keyStore,
        getCurrentUserId: () => ancy.id,
        getActiveHomeId: () => homeId,
        fetchRemoteBudgetMonthEvents: (hId) async {
          remoteFetchCount++;
          return <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'evt_v14_from_saba',
              'home_id': hId,
              'actor_id': saba.id,
              'event_type': BudgetMonthEventTypes.updated,
              'encrypted_payload': transport,
              'created_at': DateTime.utc(2026, 10, 15, 9, 30).toIso8601String(),
            },
          ];
        },
      );
      addTearDown(upgradedEngine.stop);

      final applied = await upgradedEngine.reconcileUnprojectedBudgetMonthEvents(
        homeId: homeId,
      );
      expect(applied, 1);
      expect(remoteFetchCount, 1);

      final reconciledRow = await db.getBudgetMonth(homeId, '2026-10');
      expect(reconciledRow, isNotNull);
      expect(reconciledRow!.total, 50000.0);
      expect(
        decodeBudgetCategoryMap(reconciledRow.categoryJson),
        <String, double>{'groceries': 12000.0},
      );

      // Second launch is a no-op because SharedPreferences flag is set.
      final secondRun =
          await upgradedEngine.reconcileUnprojectedBudgetMonthEvents(
        homeId: homeId,
      );
      expect(secondRun, 0);
      expect(remoteFetchCount, 1);
    });

    test(
        'two-device merge where both phones edit the same month offline converges to last-write-wins regardless of arrival order',
        () async {
      final t1 = DateTime.utc(2026, 10, 15, 10, 0, 0);
      final t2 = DateTime.utc(2026, 10, 15, 10, 5, 0);
      final sharedKey = SodiumCryptoService().generateHomeKey();

      final (dbSaba, _, _, engineSaba) = await createDevice(
        userId: saba.id,
        sharedHomeKey: sharedKey,
        initialLegacyBudget: 40000.0,
      );
      final (dbAncy, _, _, engineAncy) = await createDevice(
        userId: ancy.id,
        sharedHomeKey: sharedKey,
        initialLegacyBudget: 40000.0,
      );
      addTearDown(() async {
        await engineSaba.stop();
        await engineAncy.stop();
        await dbSaba.close();
        await dbAncy.close();
      });

      // Offline at 10:00: Saba sets 2026-10 to ₹48,000 on Phone A.
      await withClock(Clock.fixed(t1), () async {
        await engineSaba.dispatchLocalEvent(
          eventType: BudgetMonthEventTypes.updated,
          homeId: homeId,
          payload: <String, dynamic>{
            'home_id': homeId,
            'month': '2026-10',
            'total': 48000.0,
            'categories': const <String, double>{
              'groceries': 11000.0,
              'fuel': 3000.0,
            },
            'updated_at': t1.toIso8601String(),
            'updated_by': saba.id,
            'mirror_legacy_monthly_budget': true,
            'legacy_monthly_budget': 48000.0,
            'legacy_monthly_budget_month': '2026-10',
          },
        );
      });

      // Offline at 10:05: Ancy edits the SAME month (2026-10) to ₹54,000 on Phone B.
      await withClock(Clock.fixed(t2), () async {
        await engineAncy.dispatchLocalEvent(
          eventType: BudgetMonthEventTypes.updated,
          homeId: homeId,
          payload: <String, dynamic>{
            'home_id': homeId,
            'month': '2026-10',
            'total': 54000.0,
            'categories': const <String, double>{
              'groceries': 13000.0,
              'eatingOut': 5000.0,
            },
            'updated_at': t2.toIso8601String(),
            'updated_by': ancy.id,
            'mirror_legacy_monthly_budget': true,
            'legacy_monthly_budget': 54000.0,
            'legacy_monthly_budget_month': '2026-10',
          },
        );
      });

      final sabaOutbox = await dbSaba.select(dbSaba.localOutboxEvents).get();
      final ancyOutbox = await dbAncy.select(dbAncy.localOutboxEvents).get();
      expect(sabaOutbox, hasLength(1));
      expect(ancyOutbox, hasLength(1));

      // Both phones come online and exchange encrypted events in opposite orders:
      // - Phone A had t1 locally, now receives t2 (newer -> overwrites).
      // - Phone B had t2 locally, now receives t1 (older -> ignored!).
      await withClock(Clock.fixed(t2), () async {
        await engineSaba.handleInboundEvent(
          _outboxRowToRelayRecord(ancyOutbox.single),
          isLiveEvent: true,
        );
        await engineAncy.handleInboundEvent(
          _outboxRowToRelayRecord(sabaOutbox.single),
          isLiveEvent: true,
        );
      });

      final sabaRow = await dbSaba.getBudgetMonth(homeId, '2026-10');
      final ancyRow = await dbAncy.getBudgetMonth(homeId, '2026-10');
      expect(sabaRow, isNotNull);
      expect(ancyRow, isNotNull);

      expect(sabaRow!.total, 54000.0);
      expect(ancyRow!.total, 54000.0);
      expect(sabaRow.updatedBy, ancy.id);
      expect(ancyRow.updatedBy, ancy.id);
      expect(sabaRow.categoryJson, ancyRow.categoryJson);
      expect(decodeBudgetCategoryMap(sabaRow.categoryJson), <String, double>{
        'eatingOut': 5000.0,
        'groceries': 13000.0,
      });

      final sabaHome = await (dbSaba.select(dbSaba.localHomes)
            ..where((t) => t.id.equals(homeId)))
          .getSingle();
      final ancyHome = await (dbAncy.select(dbAncy.localHomes)
            ..where((t) => t.id.equals(homeId)))
          .getSingle();
      expect(sabaHome.monthlyBudget, 54000.0);
      expect(ancyHome.monthlyBudget, 54000.0);
    });

    test(
        'same-second concurrent edits on two devices still converge identically via deterministic tie-breaker',
        () async {
      final sameInstant = DateTime.utc(2026, 10, 15, 12, 0, 0);
      final sharedKey = SodiumCryptoService().generateHomeKey();

      final (dbSaba, storeSaba, _, _) = await createDevice(
        userId: saba.id,
        sharedHomeKey: sharedKey,
      );
      final (dbAncy, storeAncy, _, _) = await createDevice(
        userId: ancy.id,
        sharedHomeKey: sharedKey,
      );
      addTearDown(() async {
        await dbSaba.close();
        await dbAncy.close();
      });

      final payloadSaba = <String, dynamic>{
        'home_id': homeId,
        'month': '2026-10',
        'total': 49000.0,
        'categories': const <String, double>{'groceries': 11000.0},
        'updated_at': sameInstant.toIso8601String(),
        'updated_by': saba.id,
      };
      final payloadAncy = <String, dynamic>{
        'home_id': homeId,
        'month': '2026-10',
        'total': 51000.0,
        'categories': const <String, double>{'groceries': 12500.0},
        'updated_at': sameInstant.toIso8601String(),
        'updated_by': ancy.id,
      };

      // Device A applies Saba then Ancy; Device B applies Ancy then Saba.
      await storeSaba.applyEvent(
        eventId: 'evt_same_saba',
        homeId: homeId,
        eventType: BudgetMonthEventTypes.updated,
        payload: payloadSaba,
        timestamp: sameInstant,
        authorId: saba.id,
      );
      await storeSaba.applyEvent(
        eventId: 'evt_same_ancy',
        homeId: homeId,
        eventType: BudgetMonthEventTypes.updated,
        payload: payloadAncy,
        timestamp: sameInstant,
        authorId: ancy.id,
      );

      await storeAncy.applyEvent(
        eventId: 'evt_same_ancy',
        homeId: homeId,
        eventType: BudgetMonthEventTypes.updated,
        payload: payloadAncy,
        timestamp: sameInstant,
        authorId: ancy.id,
      );
      await storeAncy.applyEvent(
        eventId: 'evt_same_saba',
        homeId: homeId,
        eventType: BudgetMonthEventTypes.updated,
        payload: payloadSaba,
        timestamp: sameInstant,
        authorId: saba.id,
      );

      final rowOnSaba = await dbSaba.getBudgetMonth(homeId, '2026-10');
      final rowOnAncy = await dbAncy.getBudgetMonth(homeId, '2026-10');
      expect(rowOnSaba, equals(rowOnAncy));
    });
  });

  group('V3.2a — Encrypted backup & restore round trip', () {
    test(
        'BackupSnapshotService + BackupCrypto round-trips LocalBudgetMonths rows and wakes reactive streams',
        () async {
      final sourceDb = AppDatabase(NativeDatabase.memory());
      final targetDb = AppDatabase(NativeDatabase.memory());
      addTearDown(() async {
        await sourceDb.close();
        await targetDb.close();
      });

      await sourceDb.into(sourceDb.localHomes).insert(
            LocalHomesCompanion.insert(
              id: homeId,
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: DateTime.utc(2026, 1, 1),
              createdBy: saba.id,
            ),
          );
      await sourceDb.into(sourceDb.localBudgetMonths).insert(
            LocalBudgetMonthsCompanion.insert(
              homeId: homeId,
              month: '2026-09',
              total: const Value(45000.0),
              categoryJson: const Value('{"groceries":10500.0,"travel":6000.0}'),
              updatedAt: DateTime.utc(2026, 9, 2, 8, 0),
              updatedBy: saba.id,
            ),
          );
      await sourceDb.into(sourceDb.localBudgetMonths).insert(
            LocalBudgetMonthsCompanion.insert(
              homeId: homeId,
              month: '2026-10',
              total: const Value(50000.0),
              categoryJson: const Value(
                '{"eatingOut":4000.0,"gifts":3000.0,"groceries":12000.0}',
              ),
              updatedAt: DateTime.utc(2026, 10, 1, 9, 30),
              updatedBy: ancy.id,
            ),
          );

      final sourceKeys = HomeKeyStore();
      final keyBytes = BackupCrypto.randomBytes(32);
      await sourceKeys.saveKey(homeId, keyBytes);

      final exported = await BackupSnapshotService(
        db: sourceDb,
        keyStore: sourceKeys,
      ).export();
      expect(exported['schemaVersion'], AppDatabase.currentSchemaVersion);

      final kdf = BackupKdfParams.generate(memoryKiB: 64, iterations: 1);
      const pass = 'october calm budget';
      final kek = await BackupCrypto.deriveKey(pass, kdf);
      final sealed = BackupCrypto.seal(
        payload: exported,
        kek: kek,
        kdf: kdf,
        schemaVersion: sourceDb.schemaVersion,
        appVersion: '3.0.0-alpha.1+3',
        createdAt: DateTime.utc(2026, 10, 15),
      );

      // Listen on targetDb stream BEFORE restore to verify markTablesUpdated wakes it.
      final streamedSnapshots = <List<LocalBudgetMonth>>[];
      final sub = targetDb.watchBudgetMonths(homeId).listen(streamedSnapshots.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();

      final opened = await BackupCrypto.open(
        envelopeBytes: sealed,
        passphrase: pass,
      );
      final targetKeys = HomeKeyStore();
      await BackupSnapshotService(
        db: targetDb,
        keyStore: targetKeys,
      ).restore(opened.payload);
      await pumpEventQueue();

      final restoredRows = await targetDb.getBudgetMonths(homeId);
      expect(restoredRows, hasLength(2));
      expect(streamedSnapshots.last, hasLength(2));

      final octResolved = resolveBudgetForMonth(
        month: '2026-10',
        rows: restoredRows,
        legacyMonthlyBudget: 50000.0,
      );
      final novCarryForward = resolveBudgetForMonth(
        month: '2026-11',
        rows: restoredRows,
        legacyMonthlyBudget: 50000.0,
      );
      final sepHistory = resolveBudgetForMonth(
        month: '2026-09',
        rows: restoredRows,
        legacyMonthlyBudget: 50000.0,
      );

      expect(sepHistory.total, 45000.0);
      expect(sepHistory.categories['travel'], 6000.0);
      expect(octResolved.total, 50000.0);
      expect(octResolved.categories['eatingOut'], 4000.0);
      expect(novCarryForward.source, BudgetMonthSource.carriedForward);
      expect(novCarryForward.sourceMonth, '2026-10');
      expect(novCarryForward.total, 50000.0);
    });
  });
}
