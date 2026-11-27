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

LocalIncome _monthlyIncome({
  String id = 'inc_salary_1',
  String homeId = 'home_1',
  String name = 'Salary',
  String category = 'Salary',
  String source = 'Studio Nine',
  String whoUserId = 'user_saba',
  int dayOfMonth = 1,
  String markedHow = 'auto',
  String startsOn = '2026-06-01',
  String? stoppedOn,
  String visibility = 'amount',
  String? note,
  DateTime? createdAt,
  String createdBy = 'user_saba',
  DateTime? updatedAt,
  String updatedBy = 'user_saba',
}) {
  final ts = createdAt ?? DateTime.utc(2026, 6, 1, 9, 0);
  return LocalIncome(
    id: id,
    homeId: homeId,
    name: name,
    kind: 'monthly',
    category: category,
    source: source,
    whoUserId: whoUserId,
    dayOfMonth: dayOfMonth,
    markedHow: markedHow,
    startsOn: startsOn,
    stoppedOn: stoppedOn,
    receivedOn: null,
    visibility: visibility,
    note: note,
    accountRef: null,
    goalRef: null,
    createdAt: ts,
    createdBy: createdBy,
    updatedAt: updatedAt ?? ts,
    updatedBy: updatedBy,
  );
}

LocalIncome _oneTimeIncome({
  String id = 'inc_freelance_1',
  String homeId = 'home_1',
  String name = 'Logo for Ria’s café',
  String category = 'Freelance',
  String source = 'Ria’s café',
  String whoUserId = 'user_saba',
  String markedHow = 'auto',
  required String receivedOn,
  String visibility = 'amount',
  String? note,
  DateTime? createdAt,
  String createdBy = 'user_saba',
  DateTime? updatedAt,
  String updatedBy = 'user_saba',
}) {
  final ts = createdAt ?? DateTime.utc(2026, 10, 21, 10, 0);
  return LocalIncome(
    id: id,
    homeId: homeId,
    name: name,
    kind: 'one_time',
    category: category,
    source: source,
    whoUserId: whoUserId,
    dayOfMonth: null,
    markedHow: markedHow,
    startsOn: null,
    stoppedOn: null,
    receivedOn: receivedOn,
    visibility: visibility,
    note: note,
    accountRef: null,
    goalRef: null,
    createdAt: ts,
    createdBy: createdBy,
    updatedAt: updatedAt ?? ts,
    updatedBy: updatedBy,
  );
}

LocalIncomeAmount _amt({
  String incomeId = 'inc_salary_1',
  required String effectiveFrom,
  required double amount,
  DateTime? updatedAt,
  String updatedBy = 'user_saba',
}) {
  return LocalIncomeAmount(
    incomeId: incomeId,
    effectiveFrom: effectiveFrom,
    amount: amount,
    updatedAt: updatedAt,
    updatedBy: updatedBy,
  );
}

LocalIncomeReceipt _rec({
  String incomeId = 'inc_salary_1',
  required String month,
  required String state,
  String? landedOn,
  double? amount,
  String markedBy = 'user_saba',
  DateTime? updatedAt,
}) {
  return LocalIncomeReceipt(
    incomeId: incomeId,
    month: month,
    state: state,
    landedOn: landedOn,
    amount: amount,
    markedBy: markedBy,
    updatedAt: updatedAt,
  );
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const homeId = 'home_income_v3_3a';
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
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
  });

  group('V3.3a — Canonical & custom income categories (one list from one source)', () {
    test('returns the six frame categories in exact order plus deduplicated custom ones', () {
      expect(kCanonicalIncomeCategories, const <String>[
        'Salary',
        'Freelance',
        'Rent received',
        'Bonus',
        'Interest',
        'Gift',
      ]);

      final list = buildIncomeCategoryList(
        customCategories: const <String>[
          'Dividends',
          'salary', // case-insensitive duplicate of canonical
          '  Side   project  ',
        ],
        incomes: <LocalIncome>[
          _oneTimeIncome(
            id: 'inc_1',
            category: 'Royalties',
            receivedOn: '2026-10-10',
          ),
          _oneTimeIncome(
            id: 'inc_2',
            category: 'dividends', // duplicate of custom
            receivedOn: '2026-10-12',
          ),
        ],
      );

      expect(list, const <String>[
        'Salary',
        'Freelance',
        'Rent received',
        'Bonus',
        'Interest',
        'Gift',
        'Dividends',
        'Side project',
        'Royalties',
      ]);
    });
  });

  group('V3.3a — Pure reading rules (amount, active window, landed vs expected)', () {
    test(
        'raise from a date applies from that payday onwards and leaves past months untouched',
        () {
      final salary = _monthlyIncome(
        dayOfMonth: 1,
        startsOn: '2026-06-01',
      );
      // Deliberately unsorted: initial ₹3.2L, Nov raise ₹3.4L, Apr raise ₹3.75L.
      final amounts = <LocalIncomeAmount>[
        _amt(effectiveFrom: '2027-04-01', amount: 375000.0),
        _amt(effectiveFrom: '2026-06-01', amount: 320000.0),
        _amt(effectiveFrom: '2026-11-01', amount: 340000.0),
      ];

      expect(
        resolveIncomeAmountForMonth(
          income: salary,
          month: '2026-05',
          amounts: amounts,
        ),
        isNull,
      );
      expect(
        resolveIncomeAmountForMonth(
          income: salary,
          month: '2026-06',
          amounts: amounts,
        ),
        320000.0,
      );
      expect(
        resolveIncomeAmountForMonth(
          income: salary,
          month: '2026-10',
          amounts: amounts,
        ),
        320000.0,
      );
      expect(
        resolveIncomeAmountForMonth(
          income: salary,
          month: '2026-11',
          amounts: amounts,
        ),
        340000.0,
      );
      expect(
        resolveIncomeAmountForMonth(
          income: salary,
          month: '2027-03',
          amounts: amounts,
        ),
        340000.0,
      );
      expect(
        resolveIncomeAmountForMonth(
          income: salary,
          month: '2027-04',
          amounts: amounts,
        ),
        375000.0,
      );

      // Mid-month raise ('2026-11-10'):
      // - For payday on the 1st ('2026-11-01' < '2026-11-10'), Nov stays ₹3.2L and Dec gets ₹3.4L.
      // - For payday on the 25th ('2026-11-25' >= '2026-11-10'), Nov gets ₹3.4L while Oct stays ₹3.2L.
      final midMonthRaiseAmounts = <LocalIncomeAmount>[
        _amt(effectiveFrom: '2026-06-01', amount: 320000.0),
        _amt(effectiveFrom: '2026-11-10', amount: 340000.0),
      ];
      expect(
        resolveIncomeAmountForMonth(
          income: salary,
          month: '2026-11',
          amounts: midMonthRaiseAmounts,
        ),
        320000.0,
      );
      expect(
        resolveIncomeAmountForMonth(
          income: salary,
          month: '2026-12',
          amounts: midMonthRaiseAmounts,
        ),
        340000.0,
      );

      final salary25th = _monthlyIncome(
        dayOfMonth: 25,
        startsOn: '2026-06-01',
      );
      expect(
        resolveIncomeAmountForMonth(
          income: salary25th,
          month: '2026-10',
          amounts: midMonthRaiseAmounts,
        ),
        320000.0,
      );
      expect(
        resolveIncomeAmountForMonth(
          income: salary25th,
          month: '2026-11',
          amounts: midMonthRaiseAmounts,
        ),
        340000.0,
      );
    });

    test('stopped salary keeps history for past paydays and is inactive afterwards', () {
      // Stopped on 21 Oct after 1 Oct payday already happened: Oct stays active, Nov is inactive.
      final stoppedMidOct = _monthlyIncome(
        dayOfMonth: 1,
        startsOn: '2026-06-01',
        stoppedOn: '2026-10-21',
      );
      final amounts = <LocalIncomeAmount>[
        _amt(effectiveFrom: '2026-06-01', amount: 320000.0),
      ];

      expect(
        isMonthlyIncomeActiveInMonth(income: stoppedMidOct, month: '2026-09'),
        isTrue,
      );
      expect(
        isMonthlyIncomeActiveInMonth(income: stoppedMidOct, month: '2026-10'),
        isTrue,
      );
      expect(
        resolveIncomeAmountForMonth(
          income: stoppedMidOct,
          month: '2026-10',
          amounts: amounts,
        ),
        320000.0,
      );
      expect(
        isMonthlyIncomeActiveInMonth(income: stoppedMidOct, month: '2026-11'),
        isFalse,
      );
      expect(
        resolveIncomeAmountForMonth(
          income: stoppedMidOct,
          month: '2026-11',
          amounts: amounts,
        ),
        isNull,
      );

      // Stopped on exact boundary '2026-11-01' ("Salary stopped from November"):
      final stoppedFromNov = _monthlyIncome(
        dayOfMonth: 1,
        startsOn: '2026-06-01',
        stoppedOn: '2026-11-01',
      );
      expect(
        isMonthlyIncomeActiveInMonth(income: stoppedFromNov, month: '2026-10'),
        isTrue,
      );
      expect(
        isMonthlyIncomeActiveInMonth(income: stoppedFromNov, month: '2026-11'),
        isFalse,
      );

      // Salary due on the 25th stopped on 21 Oct (before Oct payday): Sep stays, Oct is inactive.
      final stoppedBefore25th = _monthlyIncome(
        dayOfMonth: 25,
        startsOn: '2026-06-01',
        stoppedOn: '2026-10-21',
      );
      expect(
        isMonthlyIncomeActiveInMonth(income: stoppedBefore25th, month: '2026-09'),
        isTrue,
      );
      expect(
        isMonthlyIncomeActiveInMonth(income: stoppedBefore25th, month: '2026-10'),
        isFalse,
      );
    });

    test('salary starting mid-month activates in that month iff payday is on or after startsOn', () {
      final amounts = <LocalIncomeAmount>[
        _amt(effectiveFrom: '2026-10-15', amount: 190000.0),
      ];

      // 1. Payday on the 25th, startsOn 15 Oct -> active in Oct (payday 25 Oct >= 15 Oct).
      final startsBeforePayday = _monthlyIncome(
        dayOfMonth: 25,
        startsOn: '2026-10-15',
      );
      expect(
        isMonthlyIncomeActiveInMonth(
          income: startsBeforePayday,
          month: '2026-09',
        ),
        isFalse,
      );
      expect(
        isMonthlyIncomeActiveInMonth(
          income: startsBeforePayday,
          month: '2026-10',
        ),
        isTrue,
      );
      final octOn21 = resolveIncomeStatusForMonth(
        income: startsBeforePayday,
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        amounts: amounts,
      );
      expect(octOn21.state, IncomeMonthState.expected);
      expect(octOn21.effectiveAmount, 190000.0);
      expect(octOn21.scheduledDate, '2026-10-25');

      final octOn25 = resolveIncomeStatusForMonth(
        income: startsBeforePayday,
        month: '2026-10',
        today: DateTime(2026, 10, 25),
        amounts: amounts,
      );
      expect(octOn25.state, IncomeMonthState.landed);
      expect(octOn25.landedOn, '2026-10-25');

      // 2. Payday on the 1st, startsOn 15 Oct -> inactive in Oct (1 Oct < 15 Oct), active in Nov.
      final startsAfterPayday = _monthlyIncome(
        dayOfMonth: 1,
        startsOn: '2026-10-15',
      );
      expect(
        isMonthlyIncomeActiveInMonth(
          income: startsAfterPayday,
          month: '2026-10',
        ),
        isFalse,
      );
      expect(
        resolveIncomeStatusForMonth(
          income: startsAfterPayday,
          month: '2026-10',
          today: DateTime(2026, 10, 21),
          amounts: amounts,
        ).state,
        IncomeMonthState.inactive,
      );
      expect(
        isMonthlyIncomeActiveInMonth(
          income: startsAfterPayday,
          month: '2026-11',
        ),
        isTrue,
      );
      expect(
        resolveIncomeAmountForMonth(
          income: startsAfterPayday,
          month: '2026-11',
          amounts: amounts,
        ),
        190000.0,
      );
    });

    test('day 31 (and 29/30) clamps cleanly to the last day in February (28 & leap 29) and 30-day months', () {
      final lastDaySalary = _monthlyIncome(
        dayOfMonth: 31,
        startsOn: '2026-01-01',
      );
      final amounts = <LocalIncomeAmount>[
        _amt(effectiveFrom: '2026-01-01', amount: 250000.0),
        _amt(effectiveFrom: '2026-02-28', amount: 270000.0),
      ];

      // Non-leap February 2026 (28 days):
      expect(
        resolveMonthlyPaydayDateKey(month: '2026-02', dayOfMonth: 31),
        '2026-02-28',
      );
      expect(
        resolveMonthlyPaydayDateKey(month: '2026-02', dayOfMonth: 30),
        '2026-02-28',
      );
      expect(
        resolveMonthlyPaydayDateKey(month: '2026-02', dayOfMonth: 29),
        '2026-02-28',
      );

      final feb27 = resolveIncomeStatusForMonth(
        income: lastDaySalary,
        month: '2026-02',
        today: DateTime(2026, 2, 27),
        amounts: amounts,
      );
      expect(feb27.state, IncomeMonthState.expected);
      expect(feb27.scheduledDate, '2026-02-28');
      expect(feb27.effectiveAmount, 270000.0);

      final feb28 = resolveIncomeStatusForMonth(
        income: lastDaySalary,
        month: '2026-02',
        today: DateTime(2026, 2, 28),
        amounts: amounts,
      );
      expect(feb28.state, IncomeMonthState.landed);
      expect(feb28.landedOn, '2026-02-28');
      expect(feb28.effectiveAmount, 270000.0);

      // Leap February 2028 (29 days):
      expect(
        resolveMonthlyPaydayDateKey(month: '2028-02', dayOfMonth: 31),
        '2028-02-29',
      );
      final leapFeb28 = resolveIncomeStatusForMonth(
        income: lastDaySalary,
        month: '2028-02',
        today: DateTime(2028, 2, 28),
        amounts: amounts,
      );
      expect(leapFeb28.state, IncomeMonthState.expected);

      final leapFeb29 = resolveIncomeStatusForMonth(
        income: lastDaySalary,
        month: '2028-02',
        today: DateTime(2028, 2, 29),
        amounts: amounts,
      );
      expect(leapFeb29.state, IncomeMonthState.landed);
      expect(leapFeb29.landedOn, '2028-02-29');

      // 30-day April vs 31-day October:
      expect(
        resolveMonthlyPaydayDateKey(month: '2026-04', dayOfMonth: 31),
        '2026-04-30',
      );
      expect(
        resolveMonthlyPaydayDateKey(month: '2026-10', dayOfMonth: 31),
        '2026-10-31',
      );
    });

    test('manual vs auto monthly income and explicit receipt overrides', () {
      final amounts = <LocalIncomeAmount>[
        _amt(effectiveFrom: '2026-01-01', amount: 320000.0),
      ];

      // Auto salary on the 5th: expected before 5th, landed on and after 5th.
      final autoSal = _monthlyIncome(
        dayOfMonth: 5,
        markedHow: 'auto',
        startsOn: '2026-01-01',
      );
      expect(
        resolveIncomeStatusForMonth(
          income: autoSal,
          month: '2026-10',
          today: DateTime(2026, 10, 4),
          amounts: amounts,
        ).state,
        IncomeMonthState.expected,
      );
      final autoOnDay = resolveIncomeStatusForMonth(
        income: autoSal,
        month: '2026-10',
        today: DateTime(2026, 10, 5),
        amounts: amounts,
      );
      expect(autoOnDay.state, IncomeMonthState.landed);
      expect(autoOnDay.isAutoLanded, isTrue);
      expect(autoOnDay.landedOn, '2026-10-05');

      // Explicit receipt with custom landed amount overrides auto amount.
      final customLanded = resolveIncomeStatusForMonth(
        income: autoSal,
        month: '2026-10',
        today: DateTime(2026, 10, 8),
        amounts: amounts,
        receipts: <LocalIncomeReceipt>[
          _rec(
            month: '2026-10',
            state: 'landed',
            landedOn: '2026-10-07',
            amount: 315500.0,
          ),
        ],
      );
      expect(customLanded.state, IncomeMonthState.landed);
      expect(customLanded.isAutoLanded, isFalse);
      expect(customLanded.scheduledAmount, 320000.0);
      expect(customLanded.effectiveAmount, 315500.0);
      expect(customLanded.landedOn, '2026-10-07');

      // Manual salary on the 5th: stays expected even on 21 Oct until ticked!
      final manualSal = _monthlyIncome(
        dayOfMonth: 5,
        markedHow: 'manual',
        startsOn: '2026-01-01',
      );
      final manualUnticked = resolveIncomeStatusForMonth(
        income: manualSal,
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        amounts: amounts,
      );
      expect(manualUnticked.state, IncomeMonthState.expected);
      expect(manualUnticked.isLanded, isFalse);
      expect(manualUnticked.effectiveAmount, 320000.0);

      final manualTicked = resolveIncomeStatusForMonth(
        income: manualSal,
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        amounts: amounts,
        receipts: <LocalIncomeReceipt>[
          _rec(
            month: '2026-10',
            state: 'landed',
            landedOn: '2026-10-06',
            amount: 320000.0,
          ),
        ],
      );
      expect(manualTicked.state, IncomeMonthState.landed);
      expect(manualTicked.landedOn, '2026-10-06');
      expect(manualTicked.effectiveAmount, 320000.0);
    });

    test('one-time income with receivedOn in the future is expected, and landed on/after receivedOn', () {
      final futureFreelance = _oneTimeIncome(
        id: 'inc_future_1',
        receivedOn: '2026-10-28',
      );
      final amounts = <LocalIncomeAmount>[
        _amt(
          incomeId: 'inc_future_1',
          effectiveFrom: '2026-10-28',
          amount: 40000.0,
        ),
      ];

      // Inactive in September & November.
      expect(
        resolveIncomeStatusForMonth(
          income: futureFreelance,
          month: '2026-09',
          today: DateTime(2026, 10, 21),
          amounts: amounts,
        ).state,
        IncomeMonthState.inactive,
      );
      expect(
        resolveIncomeStatusForMonth(
          income: futureFreelance,
          month: '2026-11',
          today: DateTime(2026, 10, 21),
          amounts: amounts,
        ).state,
        IncomeMonthState.inactive,
      );

      // On 21 Oct (before 28 Oct): expected!
      final onOct21 = resolveIncomeStatusForMonth(
        income: futureFreelance,
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        amounts: amounts,
      );
      expect(onOct21.state, IncomeMonthState.expected);
      expect(onOct21.isExpected, isTrue);
      expect(onOct21.isLanded, isFalse);
      expect(onOct21.effectiveAmount, 40000.0);

      // On 28 Oct (on receivedOn): landed!
      final onOct28 = resolveIncomeStatusForMonth(
        income: futureFreelance,
        month: '2026-10',
        today: DateTime(2026, 10, 28),
        amounts: amounts,
      );
      expect(onOct28.state, IncomeMonthState.landed);
      expect(onOct28.landedOn, '2026-10-28');
      expect(onOct28.effectiveAmount, 40000.0);
    });
  });

  group('V3.3a — Writing & Undo (add, dated raise, stop, delete one-time, mark landed)', () {
    Future<(AppDatabase, ProviderContainer)> createHarness({
      required DateTime fixedNow,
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
              createdAt: DateTime.utc(2026, 1, 1),
              createdBy: saba.id,
            ),
          );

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
      return (db, container);
    }

    test(
        'add monthly salary, apply dated raise without touching older LocalIncomeAmounts row, stop keeping history, and Undo every step',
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

        final controller = container.read(incomeControllerProvider);

        // 1. Add monthly salary (blank name defaults to category 'Salary'; reserved columns null).
        final added = await controller.addMonthlyIncome(
          id: 'inc_saba_sal',
          name: '   ',
          category: 'Salary',
          source: 'Studio Nine',
          amount: 320000.0,
          dayOfMonth: 1,
          markedHow: IncomeMarkedHow.auto,
          startsOn: '2026-06-01',
          visibility: IncomeVisibility.amount,
        );
        final createdIncome = await db.getIncome(added.incomeId);
        expect(createdIncome, isNotNull);
        expect(createdIncome!.name, 'Salary');
        expect(createdIncome.accountRef, isNull);
        expect(createdIncome.goalRef, isNull);

        var amtRows = await db.getIncomeAmounts(added.incomeId);
        expect(amtRows, hasLength(1));
        expect(amtRows.single.effectiveFrom, '2026-06-01');
        expect(amtRows.single.amount, 320000.0);

        // 2. Edit salary with a raise to ₹3,40,000 from '2026-11-01'.
        now = DateTime.utc(2026, 10, 21, 10, 5, 0);
        final editedRaise = await controller.editMonthlyIncome(
          id: added.incomeId,
          amount: 340000.0,
          newAmountFrom: '2026-11-01',
          note: 'Annual appraisal',
        );

        amtRows = await db.getIncomeAmounts(added.incomeId);
        expect(amtRows, hasLength(2));
        // Older row is NEVER edited!
        expect(amtRows[0].effectiveFrom, '2026-06-01');
        expect(amtRows[0].amount, 320000.0);
        // New row added for 2026-11-01:
        expect(amtRows[1].effectiveFrom, '2026-11-01');
        expect(amtRows[1].amount, 340000.0);

        final updatedIncome = await db.getIncome(added.incomeId);
        expect(
          resolveIncomeAmountForMonth(
            income: updatedIncome!,
            month: '2026-10',
            amounts: amtRows,
          ),
          320000.0,
        );
        expect(
          resolveIncomeAmountForMonth(
            income: updatedIncome,
            month: '2026-11',
            amounts: amtRows,
          ),
          340000.0,
        );

        // 3. Undo the raise -> removes '2026-11-01' row and restores note to null!
        now = DateTime.utc(2026, 10, 21, 10, 5, 2);
        await editedRaise.undo();
        amtRows = await db.getIncomeAmounts(added.incomeId);
        expect(amtRows, hasLength(1));
        expect(amtRows.single.effectiveFrom, '2026-06-01');
        expect(amtRows.single.amount, 320000.0);
        expect((await db.getIncome(added.incomeId))!.note, isNull);

        // 4. Re-apply raise, then stop the salary from '2026-12-01' -> history stays!
        now = DateTime.utc(2026, 10, 21, 10, 10, 0);
        await controller.editMonthlyIncome(
          id: added.incomeId,
          amount: 340000.0,
          newAmountFrom: '2026-11-01',
        );
        now = DateTime.utc(2026, 10, 21, 10, 15, 0);
        final stopped = await controller.stopIncome(
          id: added.incomeId,
          stoppedOn: '2026-12-01',
        );

        final stoppedRow = await db.getIncome(added.incomeId);
        final stoppedAmts = await db.getIncomeAmounts(added.incomeId);
        expect(stoppedRow!.stoppedOn, '2026-12-01');
        expect(stoppedAmts, hasLength(2));
        expect(
          resolveIncomeAmountForMonth(
            income: stoppedRow,
            month: '2026-10',
            amounts: stoppedAmts,
          ),
          320000.0,
        );
        expect(
          resolveIncomeAmountForMonth(
            income: stoppedRow,
            month: '2026-11',
            amounts: stoppedAmts,
          ),
          340000.0,
        );
        expect(
          resolveIncomeAmountForMonth(
            income: stoppedRow,
            month: '2026-12',
            amounts: stoppedAmts,
          ),
          isNull,
        );

        // 5. Undo stop -> clears stoppedOn and Dec becomes active again!
        now = DateTime.utc(2026, 10, 21, 10, 15, 2);
        await stopped.undo();
        final unstoppedRow = await db.getIncome(added.incomeId);
        expect(unstoppedRow!.stoppedOn, isNull);
        expect(
          resolveIncomeAmountForMonth(
            income: unstoppedRow,
            month: '2026-12',
            amounts: stoppedAmts,
          ),
          340000.0,
        );
      });
    });

    test(
        'one-time income add, edit (keeps single LocalIncomeAmounts row), tombstone delete, Undo, and PendingDeleteService integration',
        () async {
      var now = DateTime.utc(2026, 10, 21, 11, 0, 0);
      await withClock(Clock(() => now), () async {
        final (db, container) = await createHarness(
          fixedNow: DateTime(2026, 10, 21, 11, 0),
        );
        addTearDown(() async {
          container.dispose();
          await db.close();
        });

        container.listen(activeHomeIncomesProvider, (_, _) {});
        await pumpEventQueue();

        final controller = container.read(incomeControllerProvider);

        // 1. Add one-time income with custom category ("Advisory").
        final added = await controller.addOneTimeIncome(
          id: 'inc_ria_logo',
          name: 'Logo for Ria’s café',
          category: 'Advisory',
          source: 'Ria’s café',
          amount: 40000.0,
          receivedOn: '2026-10-21',
        );
        expect(added.incomeId, 'inc_ria_logo');
        await pumpEventQueue();

        expect(
          container.read(v3IncomeCategoriesProvider),
          contains('Advisory'),
        );
        expect(await db.getIncomeAmounts('inc_ria_logo'), hasLength(1));

        // 2. Edit amount AND receivedOn date -> still strictly 1 row in LocalIncomeAmounts!
        now = DateTime.utc(2026, 10, 21, 11, 2, 0);
        final edited = await controller.editOneTimeIncome(
          id: 'inc_ria_logo',
          amount: 45000.0,
          receivedOn: '2026-10-24',
        );
        var amts = await db.getIncomeAmounts('inc_ria_logo');
        expect(amts, hasLength(1));
        expect(amts.single.effectiveFrom, '2026-10-24');
        expect(amts.single.amount, 45000.0);

        // Undo edit -> back to 40,000 on 2026-10-21!
        now = DateTime.utc(2026, 10, 21, 11, 2, 2);
        await edited.undo();
        amts = await db.getIncomeAmounts('inc_ria_logo');
        expect(amts, hasLength(1));
        expect(amts.single.effectiveFrom, '2026-10-21');
        expect(amts.single.amount, 40000.0);

        // 3. Deferred delete via PendingDeleteService hides immediately and Undo restores with 0 DB writes.
        final pendingService = container.read(pendingDeleteServiceProvider);
        await pendingService.scheduleDelete(
          kind: PendingDeleteKind.income,
          id: 'inc_ria_logo',
          duration: const Duration(seconds: 10),
        );
        await pumpEventQueue();
        expect(
          container.read(activeHomeIncomesProvider).value,
          isEmpty,
        );
        expect(await db.getIncome('inc_ria_logo'), isNotNull);

        await pendingService.undoDelete(
          kind: PendingDeleteKind.income,
          id: 'inc_ria_logo',
        );
        await pumpEventQueue();
        expect(
          container.read(activeHomeIncomesProvider).value,
          hasLength(1),
        );

        // 4. Direct delete writes tombstone and removes row; Undo clears tombstone and restores!
        now = DateTime.utc(2026, 10, 21, 11, 5, 0);
        final deleted = await controller.deleteOneTimeIncome(id: 'inc_ria_logo');
        expect(await db.getIncome('inc_ria_logo'), isNull);
        expect(await db.getIncomeAmounts('inc_ria_logo'), isEmpty);
        expect(
          await db.isTombstoned(incomeTombstoneId('inc_ria_logo')),
          isTrue,
        );

        now = DateTime.utc(2026, 10, 21, 11, 5, 2);
        await deleted.undo();
        final restored = await db.getIncome('inc_ria_logo');
        expect(restored, isNotNull);
        expect(restored!.id, 'inc_ria_logo');
        expect(restored.name, 'Logo for Ria’s café');
        expect(await db.getIncomeAmounts('inc_ria_logo'), hasLength(1));
        expect(
          await db.isTombstoned(incomeTombstoneId('inc_ria_logo')),
          isFalse,
        );
      });
    });

    test('mark landed (with custom landed amount) and Undo, plus auto-mark Undo', () async {
      var now = DateTime.utc(2026, 10, 21, 12, 0, 0);
      await withClock(Clock(() => now), () async {
        final (db, container) = await createHarness(
          fixedNow: DateTime(2026, 10, 21, 12, 0),
        );
        addTearDown(() async {
          container.dispose();
          await db.close();
        });

        final controller = container.read(incomeControllerProvider);

        // Manual monthly income: expected until ticked.
        await controller.addMonthlyIncome(
          id: 'inc_manual_rent',
          name: 'Rent received',
          category: 'Rent received',
          source: 'Tenant',
          amount: 25000.0,
          dayOfMonth: 5,
          markedHow: IncomeMarkedHow.manual,
          startsOn: '2026-09-01',
        );

        var income = (await db.getIncome('inc_manual_rent'))!;
        var amts = await db.getIncomeAmounts('inc_manual_rent');
        var recs = await db.getIncomeReceipts('inc_manual_rent');
        expect(
          resolveIncomeStatusForMonth(
            income: income,
            month: '2026-10',
            today: DateTime(2026, 10, 21),
            amounts: amts,
            receipts: recs,
          ).state,
          IncomeMonthState.expected,
        );

        // Tick landed with ₹24,500 (maintenance deducted) on 2026-10-08:
        now = DateTime.utc(2026, 10, 21, 12, 1, 0);
        final marked = await controller.markIncomeLanded(
          incomeId: 'inc_manual_rent',
          month: '2026-10',
          landedOn: '2026-10-08',
          amount: 24500.0,
        );
        recs = await db.getIncomeReceipts('inc_manual_rent');
        final landedStatus = resolveIncomeStatusForMonth(
          income: income,
          month: '2026-10',
          today: DateTime(2026, 10, 21),
          amounts: amts,
          receipts: recs,
        );
        expect(landedStatus.state, IncomeMonthState.landed);
        expect(landedStatus.scheduledAmount, 25000.0);
        expect(landedStatus.effectiveAmount, 24500.0);
        expect(landedStatus.landedOn, '2026-10-08');

        // Undo -> deletes receipt row and returns manual income to expected!
        now = DateTime.utc(2026, 10, 21, 12, 1, 2);
        await marked.undo();
        recs = await db.getIncomeReceipts('inc_manual_rent');
        expect(recs, isEmpty);
        expect(
          resolveIncomeStatusForMonth(
            income: income,
            month: '2026-10',
            today: DateTime(2026, 10, 21),
            amounts: amts,
            receipts: recs,
          ).state,
          IncomeMonthState.expected,
        );
      });
    });

    test('validation rejects non-positive amounts and dayOfMonth outside 1..31', () async {
      final (db, container) = await createHarness(
        fixedNow: DateTime(2026, 10, 21),
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });

      final controller = container.read(incomeControllerProvider);
      await expectLater(
        () => controller.addMonthlyIncome(
          amount: 0,
          dayOfMonth: 1,
          startsOn: '2026-10-01',
        ),
        throwsArgumentError,
      );
      await expectLater(
        () => controller.addMonthlyIncome(
          amount: 100000,
          dayOfMonth: 0,
          startsOn: '2026-10-01',
        ),
        throwsArgumentError,
      );
      await expectLater(
        () => controller.addMonthlyIncome(
          amount: 100000,
          dayOfMonth: 32,
          startsOn: '2026-10-01',
        ),
        throwsArgumentError,
      );
    });
  });

  group('V3.3a — Outbox round trip, privacy flag, mixed builds & two-device LWW merge', () {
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
        'encrypted outbox round trip syncs LocalIncomes, LocalIncomeAmounts, LocalIncomeReceipts & visibility="total" to partner phone, records applied events, and stays silent for push',
        () async {
      final t1 = DateTime.utc(2026, 10, 21, 9, 0, 0);
      final t2 = DateTime.utc(2026, 10, 21, 9, 5, 0);
      final t3 = DateTime.utc(2026, 10, 21, 9, 10, 0);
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

      // 1. Saba creates a salary with visibility: 'total' ("Ancy sees: Only the total").
      await engineSaba.dispatchLocalEvent(
        eventType: IncomeEventTypes.created,
        homeId: homeId,
        payload: <String, dynamic>{
          'id': 'inc_saba_priv_total',
          'home_id': homeId,
          'name': 'Salary',
          'kind': 'monthly',
          'category': 'Salary',
          'source': 'Studio Nine',
          'who_user_id': saba.id,
          'day_of_month': 1,
          'marked_how': 'manual',
          'starts_on': '2026-06-01',
          'visibility': 'total',
          'note': 'Direct deposit',
          'account_ref': null,
          'goal_ref': null,
          'created_at': t1.toIso8601String(),
          'created_by': saba.id,
          'updated_at': t1.toIso8601String(),
          'updated_by': saba.id,
          'upserted_amounts': <Map<String, dynamic>>[
            <String, dynamic>{
              'effective_from': '2026-06-01',
              'amount': 320000.0,
              'updated_at': t1.toIso8601String(),
              'updated_by': saba.id,
            },
          ],
        },
      );

      // 2. Saba adds a raise from '2026-11-01' and marks October landed.
      await engineSaba.dispatchLocalEvent(
        eventType: IncomeEventTypes.updated,
        homeId: homeId,
        payload: <String, dynamic>{
          'id': 'inc_saba_priv_total',
          'home_id': homeId,
          'name': 'Salary',
          'kind': 'monthly',
          'category': 'Salary',
          'source': 'Studio Nine',
          'who_user_id': saba.id,
          'day_of_month': 1,
          'marked_how': 'manual',
          'starts_on': '2026-06-01',
          'visibility': 'total',
          'note': 'Direct deposit',
          'created_at': t1.toIso8601String(),
          'created_by': saba.id,
          'updated_at': t2.toIso8601String(),
          'updated_by': saba.id,
          'upserted_amounts': <Map<String, dynamic>>[
            <String, dynamic>{
              'effective_from': '2026-11-01',
              'amount': 340000.0,
              'updated_at': t2.toIso8601String(),
              'updated_by': saba.id,
            },
          ],
        },
      );
      await engineSaba.dispatchLocalEvent(
        eventType: IncomeEventTypes.receiptUpdated,
        homeId: homeId,
        payload: <String, dynamic>{
          'home_id': homeId,
          'income_id': 'inc_saba_priv_total',
          'month': '2026-10',
          'state': 'landed',
          'landed_on': '2026-10-01',
          'amount': 320000.0,
          'marked_by': saba.id,
          'updated_at': t3.toIso8601String(),
        },
      );

      final outbox = await (dbSaba.select(dbSaba.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      expect(outbox, hasLength(3));

      // Relay ciphertext hides plaintext strings like 'Studio Nine' and '320000'.
      expect(
        outbox.first.encryptedPayload.contains('Studio Nine'),
        isFalse,
      );
      expect(
        outbox.first.encryptedPayload.contains('320000'),
        isFalse,
      );

      for (final row in outbox) {
        await engineAncy.handleInboundEvent(
          _outboxRowToRelayRecord(row),
          isLiveEvent: true,
        );
        expect(await dbAncy.hasAppliedEvent(row.id), isTrue);
      }

      // Full record + amounts + receipts synced to Ancy's phone, with visibility='total' preserved!
      final incOnAncy = await dbAncy.getIncome('inc_saba_priv_total');
      expect(incOnAncy, isNotNull);
      expect(incOnAncy!.visibility, 'total');
      expect(incOnAncy.source, 'Studio Nine');

      final amtsOnAncy = await dbAncy.getIncomeAmounts('inc_saba_priv_total');
      expect(amtsOnAncy, hasLength(2));
      expect(amtsOnAncy[0].amount, 320000.0);
      expect(amtsOnAncy[1].amount, 340000.0);

      final recOnAncy =
          await dbAncy.getIncomeReceipt('inc_saba_priv_total', '2026-10');
      expect(recOnAncy, isNotNull);
      expect(recOnAncy!.state, 'landed');
      expect(recOnAncy.amount, 320000.0);

      // ActivityFormatter withholds the amount for partner when visibility == 'total'.
      final formattedForAncy = ActivityFormatter.format(
        rawEvent: LocalActivityEvent(
          id: 'act_inc_1',
          homeId: homeId,
          actorId: saba.id,
          eventType: IncomeEventTypes.created,
          payloadJson: outbox.first.payloadJson,
          createdAt: t1,
          syncStatus: 'syncedToPartner',
          isPrivate: false,
        ),
        currentUserId: ancy.id,
        partnerName: 'Saba',
        preferredCurrencySymbol: '₹',
      );
      expect(formattedForAncy.actionText, isNot(contains('3,20,000')));

      // Push notification composer keeps income sync events silent.
      expect(
        composeNotification(
          DecryptedEvent(
            id: outbox.first.id,
            homeId: homeId,
            eventType: IncomeEventTypes.created,
            actorId: saba.id,
            payload: jsonDecode(outbox.first.payloadJson) as Map<String, dynamic>,
          ),
          NotificationContext(
            partnerName: 'Saba',
            homeName: 'Our Cove',
            currencySymbol: '₹',
            today: DateTime(2026, 10, 21),
            viewerUserId: ancy.id,
          ),
        ),
        isNull,
      );
    });

    test(
        'out-of-order tombstone blocks stale income_created replay, and first-launch v15 reconciliation replays income_* events skipped on v14',
        () async {
      final crypto = SodiumCryptoService();
      final sharedKey = crypto.generateHomeKey();
      final (db, store, eventStore, _) = await createDevice(
        userId: ancy.id,
        sharedHomeKey: sharedKey,
      );
      addTearDown(db.close);

      final tCreate = DateTime.utc(2026, 10, 21, 10, 0, 0);
      final tDelete = DateTime.utc(2026, 10, 21, 10, 2, 0);

      // 1. Delete arrives FIRST at 10:02 -> records tombstone.
      await store.applyEvent(
        eventId: 'evt_inc_del_1',
        homeId: homeId,
        eventType: IncomeEventTypes.deleted,
        payload: <String, dynamic>{
          'id': 'inc_stale_1',
          'home_id': homeId,
          'deleted_at': tDelete.toIso8601String(),
        },
        timestamp: tDelete,
        authorId: saba.id,
      );
      expect(await db.isTombstoned(incomeTombstoneId('inc_stale_1')), isTrue);

      // 2. Stale create from 10:00 arrives late -> blocked by tombstone!
      await store.applyEvent(
        eventId: 'evt_inc_create_old',
        homeId: homeId,
        eventType: IncomeEventTypes.created,
        payload: <String, dynamic>{
          'id': 'inc_stale_1',
          'home_id': homeId,
          'name': 'Bonus',
          'kind': 'one_time',
          'category': 'Bonus',
          'received_on': '2026-10-21',
          'updated_at': tCreate.toIso8601String(),
          'upserted_amounts': <Map<String, dynamic>>[
            <String, dynamic>{
              'effective_from': '2026-10-21',
              'amount': 50000.0,
            },
          ],
        },
        timestamp: tCreate,
        authorId: saba.id,
      );
      expect(await db.getIncome('inc_stale_1'), isNull);

      // 3. Unknown future event on older build is ignored cleanly without crashing.
      await store.applyEvent(
        eventId: 'evt_future_v16_pay_alloc',
        homeId: homeId,
        eventType: 'future_v16_unknown_event',
        payload: const <String, dynamic>{'x': 1},
        timestamp: tDelete,
        authorId: saba.id,
      );
      expect(await db.hasAppliedEvent('evt_future_v16_pay_alloc'), isTrue);

      // 4. First-launch v15 reconciliation replays `income_created` whose ID was
      //    recorded in `local_applied_events` while Ancy's phone was still on v14.
      await db.recordAppliedEvent('evt_v15_skipped_on_v14');
      final plaintext = jsonEncode(<String, dynamic>{
        'id': 'inc_reconciled_1',
        'home_id': homeId,
        'name': 'Salary',
        'kind': 'monthly',
        'category': 'Salary',
        'source': 'Studio Nine',
        'who_user_id': saba.id,
        'day_of_month': 1,
        'marked_how': 'auto',
        'starts_on': '2026-10-01',
        'visibility': 'amount',
        'created_at': tCreate.toIso8601String(),
        'created_by': saba.id,
        'updated_at': tCreate.toIso8601String(),
        'updated_by': saba.id,
        'upserted_amounts': <Map<String, dynamic>>[
          <String, dynamic>{
            'effective_from': '2026-10-01',
            'amount': 320000.0,
          },
        ],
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

      var fetchCount = 0;
      final upgradedEngine = SyncEngineImpl(
        eventStore: eventStore,
        localStateStore: store,
        encryptionService: crypto,
        keyStore: keyStore,
        getCurrentUserId: () => ancy.id,
        getActiveHomeId: () => homeId,
        fetchRemoteIncomeEvents: (hId) async {
          fetchCount++;
          return <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'evt_v15_skipped_on_v14',
              'home_id': hId,
              'actor_id': saba.id,
              'event_type': IncomeEventTypes.created,
              'encrypted_payload': transport,
              'created_at': tCreate.toIso8601String(),
            },
          ];
        },
      );
      addTearDown(upgradedEngine.stop);

      final count = await upgradedEngine.reconcileUnprojectedIncomeEvents(
        homeId: homeId,
      );
      expect(count, 1);
      expect(fetchCount, 1);
      expect(await db.getIncome('inc_reconciled_1'), isNotNull);
      expect(
        (await db.getIncomeAmounts('inc_reconciled_1')).single.amount,
        320000.0,
      );

      // Second invocation is a no-op.
      expect(
        await upgradedEngine.reconcileUnprojectedIncomeEvents(homeId: homeId),
        0,
      );
      expect(fetchCount, 1);
    });

    test(
        'two-device merge: concurrent offline edits to LocalIncomes, LocalIncomeAmounts, and LocalIncomeReceipts converge to last-write-wins regardless of arrival order',
        () async {
      final t0 = DateTime.utc(2026, 10, 1, 9, 0, 0);
      final t1 = DateTime.utc(2026, 10, 21, 10, 0, 0);
      final t2 = DateTime.utc(2026, 10, 21, 10, 5, 0);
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

      // Seed the same starting monthly salary on both phones.
      await engineSaba.dispatchLocalEvent(
        eventType: IncomeEventTypes.created,
        homeId: homeId,
        payload: <String, dynamic>{
          'id': 'inc_shared_merge',
          'home_id': homeId,
          'name': 'Salary',
          'kind': 'monthly',
          'category': 'Salary',
          'source': 'Studio Nine',
          'who_user_id': saba.id,
          'day_of_month': 1,
          'marked_how': 'manual',
          'starts_on': '2026-06-01',
          'visibility': 'amount',
          'created_at': t0.toIso8601String(),
          'created_by': saba.id,
          'updated_at': t0.toIso8601String(),
          'updated_by': saba.id,
          'upserted_amounts': <Map<String, dynamic>>[
            <String, dynamic>{
              'effective_from': '2026-06-01',
              'amount': 320000.0,
              'updated_at': t0.toIso8601String(),
              'updated_by': saba.id,
            },
          ],
        },
      );
      final seedOutbox = await dbSaba.select(dbSaba.localOutboxEvents).get();
      await engineAncy.handleInboundEvent(
        _outboxRowToRelayRecord(seedOutbox.single),
      );

      // Offline at 10:00 on Phone A (Saba): sets Nov raise ₹3,40,000, source 'Studio Nine LLP',
      // and marks October receipt landed at ₹3,20,000.
      await engineSaba.dispatchLocalEvent(
        eventType: IncomeEventTypes.updated,
        homeId: homeId,
        payload: <String, dynamic>{
          'id': 'inc_shared_merge',
          'home_id': homeId,
          'name': 'Salary',
          'kind': 'monthly',
          'category': 'Salary',
          'source': 'Studio Nine LLP',
          'who_user_id': saba.id,
          'day_of_month': 1,
          'marked_how': 'manual',
          'starts_on': '2026-06-01',
          'visibility': 'amount',
          'created_at': t0.toIso8601String(),
          'created_by': saba.id,
          'updated_at': t1.toIso8601String(),
          'updated_by': saba.id,
          'upserted_amounts': <Map<String, dynamic>>[
            <String, dynamic>{
              'effective_from': '2026-11-01',
              'amount': 340000.0,
              'updated_at': t1.toIso8601String(),
              'updated_by': saba.id,
            },
          ],
        },
      );
      await engineSaba.dispatchLocalEvent(
        eventType: IncomeEventTypes.receiptUpdated,
        homeId: homeId,
        payload: <String, dynamic>{
          'home_id': homeId,
          'income_id': 'inc_shared_merge',
          'month': '2026-10',
          'state': 'landed',
          'landed_on': '2026-10-01',
          'amount': 320000.0,
          'marked_by': saba.id,
          'updated_at': t1.toIso8601String(),
        },
      );

      // Offline at 10:05 on Phone B (Ancy): sets Nov raise ₹3,55,000, source 'Studio Nine India',
      // and marks October receipt landed at ₹3,25,000 (with Diwali bonus).
      await engineAncy.dispatchLocalEvent(
        eventType: IncomeEventTypes.updated,
        homeId: homeId,
        payload: <String, dynamic>{
          'id': 'inc_shared_merge',
          'home_id': homeId,
          'name': 'Salary',
          'kind': 'monthly',
          'category': 'Salary',
          'source': 'Studio Nine India',
          'who_user_id': saba.id,
          'day_of_month': 1,
          'marked_how': 'manual',
          'starts_on': '2026-06-01',
          'visibility': 'amount',
          'created_at': t0.toIso8601String(),
          'created_by': saba.id,
          'updated_at': t2.toIso8601String(),
          'updated_by': ancy.id,
          'upserted_amounts': <Map<String, dynamic>>[
            <String, dynamic>{
              'effective_from': '2026-11-01',
              'amount': 355000.0,
              'updated_at': t2.toIso8601String(),
              'updated_by': ancy.id,
            },
          ],
        },
      );
      await engineAncy.dispatchLocalEvent(
        eventType: IncomeEventTypes.receiptUpdated,
        homeId: homeId,
        payload: <String, dynamic>{
          'home_id': homeId,
          'income_id': 'inc_shared_merge',
          'month': '2026-10',
          'state': 'landed',
          'landed_on': '2026-10-02',
          'amount': 325000.0,
          'marked_by': ancy.id,
          'updated_at': t2.toIso8601String(),
        },
      );

      final sabaEvents = (await dbSaba.select(dbSaba.localOutboxEvents).get())
          .where((e) => e.id != seedOutbox.single.id)
          .toList();
      final ancyEvents = await dbAncy.select(dbAncy.localOutboxEvents).get();

      // Exchange events in opposite arrival orders!
      for (final e in ancyEvents) {
        await engineSaba.handleInboundEvent(_outboxRowToRelayRecord(e));
      }
      for (final e in sabaEvents) {
        await engineAncy.handleInboundEvent(_outboxRowToRelayRecord(e));
      }

      // Both phones converge to Ancy's newer 10:05 edit across all 3 tables,
      // while keeping the historical '2026-06-01' ₹3,20,000 row untouched!
      final incOnSaba = await dbSaba.getIncome('inc_shared_merge');
      final incOnAncy = await dbAncy.getIncome('inc_shared_merge');
      expect(incOnSaba, equals(incOnAncy));
      expect(incOnSaba!.source, 'Studio Nine India');
      expect(incOnSaba.updatedBy, ancy.id);

      final amtsOnSaba = await dbSaba.getIncomeAmounts('inc_shared_merge');
      final amtsOnAncy = await dbAncy.getIncomeAmounts('inc_shared_merge');
      expect(amtsOnSaba, equals(amtsOnAncy));
      expect(amtsOnSaba, hasLength(2));
      expect(amtsOnSaba[0].effectiveFrom, '2026-06-01');
      expect(amtsOnSaba[0].amount, 320000.0);
      expect(amtsOnSaba[1].effectiveFrom, '2026-11-01');
      expect(amtsOnSaba[1].amount, 355000.0);

      final recOnSaba =
          await dbSaba.getIncomeReceipt('inc_shared_merge', '2026-10');
      final recOnAncy =
          await dbAncy.getIncomeReceipt('inc_shared_merge', '2026-10');
      expect(recOnSaba, equals(recOnAncy));
      expect(recOnSaba!.amount, 325000.0);
      expect(recOnSaba.landedOn, '2026-10-02');
      expect(recOnSaba.markedBy, ancy.id);
    });
  });

  group('V3.3a — Encrypted backup & restore round trip', () {
    test(
        'BackupSnapshotService + BackupCrypto round-trips LocalIncomes, LocalIncomeAmounts, LocalIncomeReceipts & custom categories, and wakes reactive streams',
        () async {
      final sourceDb = AppDatabase(NativeDatabase.memory());
      final targetDb = AppDatabase(NativeDatabase.memory());
      addTearDown(() async {
        await sourceDb.close();
        await targetDb.close();
      });

      final t1 = DateTime.utc(2026, 6, 1, 9, 0);
      final t2 = DateTime.utc(2026, 10, 21, 10, 0);

      await sourceDb.into(sourceDb.localHomes).insert(
            LocalHomesCompanion.insert(
              id: homeId,
              name: 'Our Cove',
              currency: const Value('INR'),
              createdAt: t1,
              createdBy: saba.id,
            ),
          );
      await sourceDb.into(sourceDb.localIncomes).insert(
            LocalIncomesCompanion.insert(
              id: 'inc_sal_1',
              homeId: homeId,
              name: 'Salary',
              kind: 'monthly',
              category: 'Salary',
              source: const Value('Studio Nine'),
              whoUserId: saba.id,
              dayOfMonth: const Value(1),
              markedHow: const Value('auto'),
              startsOn: const Value('2026-06-01'),
              visibility: const Value('total'),
              createdAt: t1,
              createdBy: saba.id,
              updatedAt: t2,
              updatedBy: saba.id,
            ),
          );
      await sourceDb.into(sourceDb.localIncomeAmounts).insert(
            LocalIncomeAmountsCompanion.insert(
              incomeId: 'inc_sal_1',
              effectiveFrom: '2026-06-01',
              amount: 320000.0,
              updatedAt: Value(t1),
              updatedBy: Value(saba.id),
            ),
          );
      await sourceDb.into(sourceDb.localIncomeAmounts).insert(
            LocalIncomeAmountsCompanion.insert(
              incomeId: 'inc_sal_1',
              effectiveFrom: '2026-11-01',
              amount: 340000.0,
              updatedAt: Value(t2),
              updatedBy: Value(saba.id),
            ),
          );
      await sourceDb.into(sourceDb.localIncomeReceipts).insert(
            LocalIncomeReceiptsCompanion.insert(
              incomeId: 'inc_sal_1',
              month: '2026-10',
              state: 'landed',
              landedOn: const Value('2026-10-01'),
              amount: const Value(320000.0),
              markedBy: Value(saba.id),
              updatedAt: Value(t2),
            ),
          );

      const prefsStorage = FlutterSecureStorage();
      await prefsStorage.write(
        key: CustomIncomeCategoriesNotifier.storageKey,
        value: '["Royalties"]',
      );

      final sourceKeys = HomeKeyStore();
      final keyBytes = BackupCrypto.randomBytes(32);
      await sourceKeys.saveKey(homeId, keyBytes);

      final exported = await BackupSnapshotService(
        db: sourceDb,
        keyStore: sourceKeys,
        prefsStorage: prefsStorage,
      ).export();
      expect(exported['schemaVersion'], AppDatabase.currentSchemaVersion);

      final kdf = BackupKdfParams.generate(memoryKiB: 64, iterations: 1);
      const pass = 'october income backup';
      final kek = await BackupCrypto.deriveKey(pass, kdf);
      final sealed = BackupCrypto.seal(
        payload: exported,
        kek: kek,
        kdf: kdf,
        schemaVersion: sourceDb.schemaVersion,
        appVersion: '3.0.0-alpha.2+4',
        createdAt: t2,
      );

      final streamedIncomes = <List<LocalIncome>>[];
      final streamedAmounts = <List<LocalIncomeAmount>>[];
      final streamedReceipts = <List<LocalIncomeReceipt>>[];
      final subInc = targetDb.watchIncomes(homeId).listen(streamedIncomes.add);
      final subAmt = targetDb
          .watchIncomeAmountsForHome(homeId)
          .listen(streamedAmounts.add);
      final subRec = targetDb
          .watchIncomeReceiptsForHome(homeId)
          .listen(streamedReceipts.add);
      addTearDown(() async {
        await subInc.cancel();
        await subAmt.cancel();
        await subRec.cancel();
      });
      await pumpEventQueue();

      // Clear mock storage before restore to prove prefs round-trip too.
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      final opened = await BackupCrypto.open(
        envelopeBytes: sealed,
        passphrase: pass,
      );
      await BackupSnapshotService(
        db: targetDb,
        keyStore: HomeKeyStore(),
        prefsStorage: prefsStorage,
      ).restore(opened.payload);
      await pumpEventQueue();

      expect(streamedIncomes.last, hasLength(1));
      expect(streamedIncomes.last.single.visibility, 'total');
      expect(streamedAmounts.last, hasLength(2));
      expect(streamedReceipts.last, hasLength(1));
      expect(
        await prefsStorage.read(key: CustomIncomeCategoriesNotifier.storageKey),
        '["Royalties"]',
      );
    });
  });
}
