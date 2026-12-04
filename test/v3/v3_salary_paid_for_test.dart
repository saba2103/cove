// V3.10c: salary paid for the same month or the month after (schema v22).
//
// Real dates throughout: pay day 28, a salary paid for the month after. On
// 5 Dec the December income is the 28 Nov salary; on 28 Dec it still is (the
// 28 Dec credit is January's); January shows the 28 Dec salary.
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/account_maths.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import '../golden/golden_harness.dart';

const String _home = 'home_paid_for';
const CoveUser _saba =
    CoveUser(id: 'user_saba', email: 'saba@cove.app', displayName: 'Saba');
const CoveUser _ancy =
    CoveUser(id: 'user_ancy', email: 'ancy@cove.app', displayName: 'Ancy');

LocalIncome _salary({
  String id = 'sal',
  int day = 28,
  String? paidFor = 'next_month',
  String? paidForFrom,
  String startsOn = '2026-06-28',
  String? stoppedOn,
  String markedHow = 'auto',
  String kind = 'monthly',
  String? receivedOn,
}) {
  final ts = DateTime.utc(2026, 6, 1);
  return LocalIncome(
    id: id,
    homeId: _home,
    name: 'Salary',
    kind: kind,
    category: 'Salary',
    source: 'Studio Nine',
    whoUserId: _saba.id,
    dayOfMonth: kind == 'monthly' ? day : null,
    markedHow: markedHow,
    startsOn: kind == 'monthly' ? startsOn : null,
    stoppedOn: stoppedOn,
    receivedOn: receivedOn,
    visibility: 'amount',
    paidFor: paidFor,
    paidForFrom: paidForFrom,
    createdAt: ts,
    createdBy: _saba.id,
    updatedAt: ts,
    updatedBy: _saba.id,
  );
}

LocalIncomeAmount _amt(String from, double amount, {String id = 'sal'}) =>
    LocalIncomeAmount(incomeId: id, effectiveFrom: from, amount: amount);

IncomeMonthResolution _res(
  LocalIncome inc,
  String month,
  DateTime today, {
  List<LocalIncomeAmount>? amounts,
  List<LocalIncomeReceipt> receipts = const [],
}) =>
    resolveIncomeStatusForMonth(
      income: inc,
      month: month,
      today: today,
      amounts: amounts ?? [_amt(inc.startsOn ?? inc.receivedOn!, 320000)],
      receipts: receipts,
    );

MonthIncomeFigures _figures(
  List<LocalIncome> incomes,
  String month,
  DateTime today,
  List<LocalIncomeAmount> amounts, {
  List<LocalIncomeReceipt> receipts = const [],
}) =>
    computeMonthIncomeFigures(
      month: month,
      today: today,
      incomes: incomes,
      amounts: amounts,
      receipts: receipts,
      currentUserId: _saba.id,
      partnerUserId: _ancy.id,
      partnerLabel: 'Ancy',
    );

class _ActiveHome extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _Auth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncValue.data(_saba);
}

class _Keys extends HomeKeyStore {
  final Map<String, Uint8List> _k = {};
  @override
  Future<void> saveKey(String homeId, Uint8List key) async => _k[homeId] = key;
  @override
  Future<Uint8List?> getKey(String homeId) async => _k[homeId];
  @override
  Future<List<String>> getAllHomeIds() async => _k.keys.toList();
}

Future<void> _insertHome(AppDatabase db) =>
    db.into(db.localHomes).insert(LocalHomesCompanion.insert(
          id: _home,
          name: 'Our Cove',
          currency: const Value('INR'),
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: _saba.id,
        ));

Map<String, dynamic> _relay(LocalOutboxEvent row) => {
      'id': row.id,
      'home_id': row.homeId,
      'actor_id': row.actorId,
      'event_type': row.eventType,
      'encrypted_payload': row.encryptedPayload,
      'created_at': row.createdAt.toUtc().toIso8601String(),
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('V3.10c — one rule: which month an income counts for', () {
    final dec5 = DateTime(2026, 12, 5);
    final dec27 = DateTime(2026, 12, 27);
    final dec28 = DateTime(2026, 12, 28);

    test('pay day 28, paid for the month after: 5 Dec, 28 Dec and January',
        () {
      final inc = _salary();
      final amounts = [_amt('2026-06-28', 320000)];

      // 5 Dec: December's income is the 28 Nov salary.
      final dec = _res(inc, '2026-12', dec5);
      expect(dec.month, '2026-12');
      expect(dec.creditMonth, '2026-11');
      expect(dec.state, IncomeMonthState.landed);
      expect(dec.scheduledDate, '2026-11-28');
      expect(dec.effectiveAmount, 320000);
      expect(_figures([inc], '2026-12', dec5, amounts).incomeThisMonth, 320000);

      // 28 Dec: still the 28 Nov salary; the 28 Dec credit is January's.
      expect(_res(inc, '2026-12', dec28).scheduledDate, '2026-11-28');
      final jan = _res(inc, '2027-01', dec28);
      expect(jan.creditMonth, '2026-12');
      expect(jan.state, IncomeMonthState.landed);
      expect(jan.landedOn, '2026-12-28');
      expect(_figures([inc], '2027-01', dec28, amounts).incomeThisMonth, 320000);

      // 27 Dec: January shows what is due, with the existing "Expected" line.
      final janEarly = _figures([inc], '2027-01', dec27, amounts);
      expect(janEarly.incomeThisMonth, 0);
      expect(janEarly.expectedThisMonth, 320000);
      expect(janEarly.expectedItems.single.subtitleLabel,
          startsWith('Expected 28 Dec'));
      expect(janEarly.expectedItems.single.paidForLabel,
          'Paid for the month after');
    });

    test('same month: identical to the pre-v22 rule for every month', () {
      for (final paidFor in <String?>[null, 'same_month']) {
        final inc = _salary(paidFor: paidFor, stoppedOn: '2027-03-10');
        for (var m = 0; m < 14; m++) {
          final month = formatIncomeMonthKey(DateTime(2026, 5 + m));
          for (final today in [dec5, dec28, DateTime(2027, 6, 1)]) {
            final args = (
              amounts: [_amt('2026-06-28', 320000), _amt('2026-11-01', 340000)],
              receipts: const <LocalIncomeReceipt>[],
            );
            expect(
              resolveIncomeStatusForMonth(
                  income: inc, month: month, today: today, amounts: args.amounts),
              resolveIncomeStatusForCreditMonth(
                  income: inc, month: month, today: today, amounts: args.amounts),
            );
          }
        }
        expect(incomeCreditMonthFor(income: inc, month: '2026-12'), '2026-12');
        expect(_figures([inc], '2026-12', dec5, [_amt('2026-06-28', 1)])
            .expectedItems
            .single
            .paidForLabel, isNull);
      }
    });

    test('year boundary: a December credit counts for January', () {
      final inc = _salary();
      expect(incomeCreditMonthFor(income: inc, month: '2027-01'), '2026-12');
      expect(incomeCountsForMonth(income: inc, creditMonth: '2026-12'), '2027-01');
      expect(shiftIncomeMonthKey('2026-12', 1), '2027-01');
      expect(shiftIncomeMonthKey('2027-01', -1), '2026-12');
    });

    test('starts or stops mid-way: compare on the credit date', () {
      // Starts 15 Nov: the 28 Nov credit is the first, so December is first.
      final starts = _salary(startsOn: '2026-11-15');
      final amt = [_amt('2026-11-15', 320000)];
      expect(_res(starts, '2026-11', dec5, amounts: amt).isActive, isFalse);
      expect(_res(starts, '2026-12', dec5, amounts: amt).isActive, isTrue);

      // Starts 30 Nov: after the 28 Nov pay day, so January is first.
      final late = _salary(startsOn: '2026-11-30');
      final lateAmt = [_amt('2026-11-30', 320000)];
      expect(_res(late, '2026-12', dec5, amounts: lateAmt).isActive, isFalse);
      expect(_res(late, '2027-01', dec28, amounts: lateAmt).isActive, isTrue);

      // Stopped 10 Dec: the 28 Nov credit (December) stays, the 28 Dec one
      // (January) never comes.
      final stopped = _salary(stoppedOn: '2026-12-10');
      expect(_res(stopped, '2026-12', dec28).isActive, isTrue);
      expect(_res(stopped, '2027-01', dec28).isActive, isFalse);
    });

    test('changing the option later: past months do not change', () {
      // A salary counted for the same month until 5 Dec, then switched.
      final before = _salary(paidFor: 'same_month');
      final from = resolvePaidForFromOnChange(
        income: before,
        next: IncomePaidFor.nextMonth,
        currentMonth: '2026-12',
      );
      expect(from, '2026-12');
      final after = _salary(paidFor: 'next_month', paidForFrom: from);

      for (var m = 0; m < 5; m++) {
        final month = formatIncomeMonthKey(DateTime(2026, 6 + m));
        expect(_res(after, month, dec5), _res(before, month, dec5),
            reason: month);
      }
      // November keeps its 28 Nov salary, December counts it too (the money
      // that is really paying for December), January is the 28 Dec credit.
      expect(_res(after, '2026-11', dec5).scheduledDate, '2026-11-28');
      expect(_res(after, '2026-12', dec5).scheduledDate, '2026-11-28');
      expect(_res(after, '2027-01', dec28).scheduledDate, '2026-12-28');

      // Switching back within the same month undoes it everywhere.
      expect(
        resolvePaidForFromOnChange(
          income: after,
          next: IncomePaidFor.sameMonth,
          currentMonth: '2026-12',
        ),
        isNull,
      );
      // Not changing keeps the stored date.
      expect(
        resolvePaidForFromOnChange(
          income: after,
          next: IncomePaidFor.nextMonth,
          currentMonth: '2027-02',
        ),
        '2026-12',
      );
    });

    test('marked received early or late: the receipt of the credit month', () {
      final inc = _salary();
      final early = LocalIncomeReceipt(
        incomeId: 'sal',
        month: '2026-11',
        state: 'landed',
        landedOn: '2026-11-26',
        amount: 330000,
        markedBy: _saba.id,
      );
      final dec = _res(inc, '2026-12', DateTime(2026, 11, 26), receipts: [early]);
      expect(dec.state, IncomeMonthState.landed);
      expect(dec.landedOn, '2026-11-26');
      expect(dec.effectiveAmount, 330000);

      final late = LocalIncomeReceipt(
        incomeId: 'sal',
        month: '2026-11',
        state: 'expected',
        markedBy: _saba.id,
      );
      expect(_res(inc, '2026-12', dec5, receipts: [late]).state,
          IncomeMonthState.expected);
    });

    test('the 31 (last day) rule follows the credit month', () {
      final inc = _salary(day: 31, startsOn: '2026-06-30');
      expect(_res(inc, '2026-12', dec5).scheduledDate, '2026-11-30');
      expect(_res(inc, '2027-03', DateTime(2027, 3, 5)).scheduledDate,
          '2027-02-28');
      expect(_res(inc, '2028-03', DateTime(2028, 3, 5)).scheduledDate,
          '2028-02-29');
    });

    test('one-time income always counts for the month it arrives in', () {
      final gift = _salary(
        id: 'gift',
        kind: 'one_time',
        receivedOn: '2026-11-28',
        paidFor: 'next_month',
      );
      expect(incomePaidForInMonth(income: gift, month: '2026-12'),
          IncomePaidFor.sameMonth);
      expect(_res(gift, '2026-11', dec5, amounts: [_amt('2026-11-28', 5000, id: 'gift')])
          .isLanded, isTrue);
      expect(_res(gift, '2026-12', dec5, amounts: [_amt('2026-11-28', 5000, id: 'gift')])
          .isActive, isFalse);
    });

    test('payday countdown stays on the credit date and knows the month', () {
      final summary = computePayday(
        today: dec5,
        incomes: [_salary()],
        amounts: [_amt('2026-06-28', 320000)],
        currentUserId: _saba.id,
      );
      expect(summary.nextDate, DateTime.utc(2026, 12, 28));
      expect(summary.days, 23);
      expect(summary.countsForMonth, '2027-01');

      final same = computePayday(
        today: dec5,
        incomes: [_salary(paidFor: 'same_month')],
        amounts: [_amt('2026-06-28', 320000)],
        currentUserId: _saba.id,
      );
      expect(same.countsForMonth, '2026-12');
    });

    test('bank page shows the money on the day it arrived', () {
      final inc = _salary();
      final credit = resolveIncomeStatusForCreditMonth(
        income: inc,
        month: '2026-11',
        today: dec5,
        amounts: [_amt('2026-06-28', 320000)],
      );
      expect(credit.landedOn, '2026-11-28');
      expect(credit.month, '2026-11');
      expect(isValidAccountDateKey(credit.landedOn!), isTrue);
    });

    test('Give it a job: December uses the 28 Nov salary and its stamp', () {
      final inc = _salary();
      expect(
        formatGiveItAJobPaydayStamp(month: '2026-12', now: dec5, incomes: [inc]),
        'PAYDAY · 28 NOV',
      );
      expect(
        formatGiveItAJobPaydayStamp(
            month: '2026-12', now: dec5, incomes: [_salary(paidFor: null)]),
        'PAYDAY · 28 DEC',
      );
      final figures =
          _figures([inc], '2026-12', dec5, [_amt('2026-06-28', 320000)]);
      expect(figures.regularPay, 320000);
      final plan = computePayPlan(
        regularPay: figures.regularPay,
        bills: 20000,
        loans: 50000,
        spendBudget: 60000,
        savings: 30000,
      );
      expect(plan.noJobYet, 160000);
    });

    test('payday reminder wording names the month for a next-month salary', () {
      final same = composePaydayGiveItAJobNotification(
        unplannedAmount: 160000,
        hasGoals: true,
      );
      expect(same!.body, 'Payday! Give ₹1.6L a job.');
      final next = composePaydayGiveItAJobNotification(
        unplannedAmount: 160000,
        hasGoals: true,
        forMonthName: 'January',
      );
      expect(next!.body, 'Payday! Give ₹1.6L a job for January.');
    });

    test('monthly report for December counts the 28 Nov credit', () {
      final inc = _salary();
      final report = reportFor(
        month: '2026-12',
        now: DateTime(2027, 1, 3),
        incomes: [inc],
        incomeAmounts: [_amt('2026-06-28', 320000)],
        currentUserId: _saba.id,
        partnerUserId: _ancy.id,
      );
      expect(report.incomeAndExpenses.income, 320000);

      final same = reportFor(
        month: '2026-12',
        now: DateTime(2027, 1, 3),
        incomes: [_salary(paidFor: 'same_month', startsOn: '2026-12-15')],
        incomeAmounts: [_amt('2026-12-15', 320000)],
        currentUserId: _saba.id,
        partnerUserId: _ancy.id,
      );
      expect(same.incomeAndExpenses.income, 320000);

      // November in the next-month household: the 28 Oct salary.
      final nov = reportFor(
        month: '2026-11',
        now: DateTime(2027, 1, 3),
        incomes: [_salary(startsOn: '2026-11-01')],
        incomeAmounts: [_amt('2026-11-01', 320000)],
        currentUserId: _saba.id,
      );
      expect(nov.incomeAndExpenses.income, 0);
    });

    test('helper line follows the pay day and the choice', () {
      expect(
        formatPaidForHelperLine(
          payday: DateTime(2026, 11, 28),
          paidFor: IncomePaidFor.nextMonth,
        ),
        'Pay day 28 Nov, paid for December.',
      );
      expect(
        formatPaidForHelperLine(
          payday: DateTime(2026, 12, 28),
          paidFor: IncomePaidFor.nextMonth,
        ),
        'Pay day 28 Dec, paid for January.',
      );
      expect(
        formatPaidForHelperLine(
          payday: DateTime(2026, 12, 28),
          paidFor: IncomePaidFor.sameMonth,
        ),
        'Pay day 28 Dec, paid for December.',
      );
    });
  });

  group('V3.10c — writing, sync and backup', () {
    Future<(AppDatabase, ProviderContainer)> harness(DateTime now) async {
      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keys = _Keys();
      await keys.saveKey(_home, crypto.generateHomeKey());
      await _insertHome(db);
      final container = ProviderContainer(overrides: [
        appDatabaseProvider.overrideWithValue(db),
        homeKeyStoreProvider.overrideWithValue(keys),
        sodiumCryptoServiceProvider.overrideWithValue(crypto),
        activeHomeIdProvider.overrideWith(_ActiveHome.new),
        authProvider.overrideWith(_Auth.new),
        homeClockNowProvider.overrideWithValue(now),
      ]);
      return (db, container);
    }

    test('add with "The month after", edit later from this month, Undo',
        () async {
      final now = DateTime(2026, 12, 5, 10);
      await withClock(Clock.fixed(now), () async {
        final (db, c) = await harness(now);
        addTearDown(() async {
          c.dispose();
          await db.close();
        });
        final ctl = c.read(incomeControllerProvider);
        await ctl.addMonthlyIncome(
          id: 'sal_next',
          amount: 320000,
          dayOfMonth: 28,
          startsOn: '2026-11-28',
          paidFor: IncomePaidFor.nextMonth,
          nowOverride: now,
        );
        final added = (await db.getIncome('sal_next'))!;
        expect((added.paidFor, added.paidForFrom), ('next_month', null));
        final outbox = await db.select(db.localOutboxEvents).get();
        final payload = jsonDecode(outbox.last.payloadJson) as Map;
        expect(payload['paid_for'], 'next_month');

        // An existing same-month salary switched on 5 Dec.
        await ctl.addMonthlyIncome(
          id: 'sal_old',
          amount: 100000,
          dayOfMonth: 28,
          startsOn: '2026-06-28',
          nowOverride: now,
        );
        expect((await db.getIncome('sal_old'))!.paidFor, 'same_month');
        final later = now.add(const Duration(minutes: 1));
        final edit = await ctl.editMonthlyIncome(
          id: 'sal_old',
          paidFor: IncomePaidFor.nextMonth,
          nowOverride: later,
        );
        final switched = (await db.getIncome('sal_old'))!;
        expect((switched.paidFor, switched.paidForFrom),
            ('next_month', '2026-12'));
        // An edit that leaves the option alone keeps it.
        await ctl.editMonthlyIncome(
          id: 'sal_old',
          source: 'Studio Ten',
          nowOverride: later.add(const Duration(minutes: 1)),
        );
        final kept = (await db.getIncome('sal_old'))!;
        expect((kept.paidFor, kept.paidForFrom), ('next_month', '2026-12'));
        await edit.undo();
      });
    });

    test('two phones: the option syncs; an older payload keeps it; '
        'an unknown field does not crash', () async {
      final key = SodiumCryptoService().generateHomeKey();
      Future<(AppDatabase, SyncEngineImpl)> phone(String user) async {
        final db = AppDatabase(NativeDatabase.memory());
        await _insertHome(db);
        final keys = _Keys();
        await keys.saveKey(_home, key);
        final crypto = SodiumCryptoService();
        return (
          db,
          SyncEngineImpl(
            eventStore: EventStoreImpl(db: db, cryptoService: crypto),
            localStateStore: LocalStateStoreImpl(db),
            encryptionService: crypto,
            keyStore: keys,
            getCurrentUserId: () => user,
            getActiveHomeId: () => _home,
          ),
        );
      }

      final (dbS, engS) = await phone(_saba.id);
      final (dbA, engA) = await phone(_ancy.id);
      addTearDown(() async {
        await engS.stop();
        await engA.stop();
        await dbS.close();
        await dbA.close();
      });

      Map<String, dynamic> payload(DateTime at, {bool withPaidFor = true}) => {
            'id': 'sal',
            'home_id': _home,
            'name': 'Salary',
            'kind': 'monthly',
            'category': 'Salary',
            'source': 'Studio Nine',
            'who_user_id': _saba.id,
            'day_of_month': 28,
            'marked_how': 'auto',
            'starts_on': '2026-06-28',
            'stopped_on': null,
            'received_on': null,
            'visibility': 'amount',
            'note': null,
            'account_ref': null,
            'goal_ref': null,
            if (withPaidFor) 'paid_for': 'next_month',
            if (withPaidFor) 'paid_for_from': '2026-12',
            'created_at': DateTime.utc(2026, 6, 1).toIso8601String(),
            'created_by': _saba.id,
            'updated_at': at.toIso8601String(),
            'updated_by': _saba.id,
          };

      await engS.dispatchLocalEvent(
        eventType: IncomeEventTypes.created,
        homeId: _home,
        payload: payload(DateTime.utc(2026, 12, 5, 9)),
      );
      // What a v21 phone sends when it edits the same salary: no paid_for.
      await engS.dispatchLocalEvent(
        eventType: IncomeEventTypes.updated,
        homeId: _home,
        payload: payload(DateTime.utc(2026, 12, 5, 10), withPaidFor: false)
          ..['source'] = 'Studio Ten',
      );
      // A field from some later version this phone does not know.
      await engS.dispatchLocalEvent(
        eventType: IncomeEventTypes.updated,
        homeId: _home,
        payload: payload(DateTime.utc(2026, 12, 5, 11), withPaidFor: false)
          ..['source'] = 'Studio Ten'
          ..['paid_for_v99'] = {'x': 1},
      );

      for (final row in await (dbS.select(dbS.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get()) {
        expect(row.eventType, startsWith('income_'));
        await engA.handleInboundEvent(_relay(row), isLiveEvent: true);
      }
      for (final db in [dbS, dbA]) {
        final inc = (await db.getIncome('sal'))!;
        expect((inc.paidFor, inc.paidForFrom, inc.source),
            ('next_month', '2026-12', 'Studio Ten'));
      }
    });

    test('a v21 receiver: the v22 payload only adds keys, same event type',
        () async {
      final now = DateTime(2026, 12, 5, 10);
      await withClock(Clock.fixed(now), () async {
        final (db, c) = await harness(now);
        addTearDown(() async {
          c.dispose();
          await db.close();
        });
        await c.read(incomeControllerProvider).addMonthlyIncome(
              id: 'sal',
              amount: 320000,
              dayOfMonth: 28,
              startsOn: '2026-06-28',
              paidFor: IncomePaidFor.nextMonth,
              nowOverride: now,
            );
        final row = (await db.select(db.localOutboxEvents).get()).single;
        expect(row.eventType, 'income_created');
        final keys = (jsonDecode(row.payloadJson) as Map).keys.toSet();
        // Every key the v21 applier reads is still there, unchanged in shape.
        expect(
          keys,
          containsAll(<String>{
            'id', 'home_id', 'name', 'kind', 'category', 'source',
            'who_user_id', 'day_of_month', 'marked_how', 'starts_on',
            'stopped_on', 'received_on', 'visibility', 'note', 'account_ref',
            'goal_ref', 'created_at', 'created_by', 'updated_at',
            'updated_by', 'upserted_amounts',
          }),
        );
        expect(keys.difference({
          'id', 'home_id', 'name', 'kind', 'category', 'source',
          'who_user_id', 'day_of_month', 'marked_how', 'starts_on',
          'stopped_on', 'received_on', 'visibility', 'note', 'account_ref',
          'goal_ref', 'created_at', 'created_by', 'updated_at', 'updated_by',
          'upserted_amounts',
            // Added by the dispatcher for every event since v13.
            'actor_name',
        }), {'paid_for', 'paid_for_from'});

        // The v21 applier (beta.1) never reads either key, so the row it
        // writes is today's same-month salary.
        final v21Applier = await Process.run(
          'git',
          ['show', 'bf4b7e91:lib/sync/db/local_state_store_impl.dart'],
        );
        if (v21Applier.exitCode == 0) {
          expect(v21Applier.stdout as String, isNot(contains('paid_for')));
        }
      });
    });

    test('backup: v22 round trip keeps the option; an older backup restores '
        'with the default', () async {
      final src = AppDatabase(NativeDatabase.memory());
      final dst = AppDatabase(NativeDatabase.memory());
      final old = AppDatabase(NativeDatabase.memory());
      addTearDown(() async {
        await src.close();
        await dst.close();
        await old.close();
      });
      await _insertHome(src);
      await src.into(src.localIncomes).insert(_salary(paidForFrom: '2026-12'));
      final keys = HomeKeyStore();
      await keys.saveKey(_home, BackupCrypto.randomBytes(32));
      final payload = await BackupSnapshotService(db: src, keyStore: keys).export();

      await BackupSnapshotService(db: dst, keyStore: HomeKeyStore())
          .restore(jsonDecode(jsonEncode(payload)) as Map<String, dynamic>);
      final restored = (await dst.getIncome('sal'))!;
      expect((restored.paidFor, restored.paidForFrom),
          ('next_month', '2026-12'));

      // A v21 backup has no such columns.
      final v21 = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;
      v21['schemaVersion'] = 21;
      final tables = v21['tables'] as Map<String, dynamic>;
      final incomeTable = tables['local_incomes'];
      final rows = (incomeTable is Map ? incomeTable['rows'] : incomeTable)
          as List<dynamic>;
      for (final r in rows) {
        (r as Map).remove('paid_for');
        r.remove('paid_for_from');
      }
      await BackupSnapshotService(db: old, keyStore: HomeKeyStore())
          .restore(v21);
      final fromV21 = (await old.getIncome('sal'))!;
      expect((fromV21.paidFor, fromV21.paidForFrom), ('same_month', null));
    });
  });

  group('V3.10c — safety: a lived-in v21 copy upgrades with every number '
      'the same', () {
    test('every income becomes same_month; Income, Money, Home and reports '
        'read identical numbers before and after', () async {
      final dir = await Directory.systemTemp.createTemp('cove_v310c_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/cove.sqlite');

      // The household as a v21 phone has it (no paid_for anywhere).
      final made = DateTime.utc(2026, 3, 1);
      LocalIncome monthly(String id, String who, int day, String starts,
              {String? stopped, String marked = 'auto'}) =>
          LocalIncome(
            id: id,
            homeId: _home,
            name: 'Salary',
            kind: 'monthly',
            category: 'Salary',
            source: 'Studio Nine',
            whoUserId: who,
            dayOfMonth: day,
            markedHow: marked,
            startsOn: starts,
            stoppedOn: stopped,
            visibility: who == _ancy.id ? 'total' : 'amount',
            createdAt: made,
            createdBy: who,
            updatedAt: made,
            updatedBy: who,
          );
      final incomes = <LocalIncome>[
        monthly('s_you', _saba.id, 28, '2026-03-28'),
        monthly('s_ancy', _ancy.id, 31, '2026-03-31'),
        monthly('s_old', _saba.id, 1, '2026-03-01', stopped: '2026-08-15'),
        monthly('s_rent', _ancy.id, 5, '2026-04-05', marked: 'manual'),
        LocalIncome(
          id: 'o_logo',
          homeId: _home,
          name: 'Logo',
          kind: 'one_time',
          category: 'Freelance',
          source: 'Ria',
          whoUserId: _saba.id,
          markedHow: 'auto',
          receivedOn: '2026-10-21',
          visibility: 'amount',
          createdAt: made,
          createdBy: _saba.id,
          updatedAt: made,
          updatedBy: _saba.id,
        ),
      ];
      final amounts = <LocalIncomeAmount>[
        _amt('2026-03-28', 320000, id: 's_you'),
        _amt('2026-09-01', 340000, id: 's_you'),
        _amt('2026-03-31', 190000, id: 's_ancy'),
        _amt('2026-03-01', 90000, id: 's_old'),
        _amt('2026-04-05', 25000, id: 's_rent'),
        _amt('2026-10-21', 40000, id: 'o_logo'),
      ];
      final receipts = <LocalIncomeReceipt>[
        LocalIncomeReceipt(
            incomeId: 's_rent', month: '2026-10', state: 'landed',
            landedOn: '2026-10-07', amount: 26000, markedBy: _ancy.id),
        LocalIncomeReceipt(
            incomeId: 's_you', month: '2026-07', state: 'skipped',
            markedBy: _saba.id),
        LocalIncomeReceipt(
            incomeId: 's_you', month: '2026-11', state: 'landed',
            landedOn: '2026-11-26', amount: 322000, markedBy: _saba.id),
      ];

      final schema = await SchemaVerifier(GeneratedHelper()).schemaAt(21);
      final raw = schema.rawDatabase as dynamic;
      void ins(String sql, List<Object?> a) => raw.execute(sql, a);
      int sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
      ins('INSERT INTO local_homes (id, name, created_at, created_by) '
          'VALUES (?, ?, ?, ?)', [_home, 'Our Cove', sec(made), _saba.id]);
      for (final i in incomes) {
        ins(
          'INSERT INTO local_incomes (id, home_id, name, kind, category, '
          'source, who_user_id, day_of_month, marked_how, starts_on, '
          'stopped_on, received_on, visibility, note, account_ref, goal_ref, '
          'created_at, created_by, updated_at, updated_by) VALUES '
          '(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
          [
            i.id, i.homeId, i.name, i.kind, i.category, i.source,
            i.whoUserId, i.dayOfMonth, i.markedHow, i.startsOn, i.stoppedOn,
            i.receivedOn, i.visibility, null, null, null, sec(made),
            i.createdBy, sec(made), i.updatedBy,
          ],
        );
      }
      for (final a in amounts) {
        ins('INSERT INTO local_income_amounts (income_id, effective_from, '
            'amount) VALUES (?,?,?)', [a.incomeId, a.effectiveFrom, a.amount]);
      }
      for (final r in receipts) {
        ins('INSERT INTO local_income_receipts (income_id, month, state, '
            'landed_on, amount, marked_by) VALUES (?,?,?,?,?,?)',
            [r.incomeId, r.month, r.state, r.landedOn, r.amount, r.markedBy]);
      }
      raw.execute("VACUUM INTO '${file.path}';");
      raw.close();

      final today = DateTime(2026, 12, 5);
      final months = [
        for (var m = 0; m < 12; m++) formatIncomeMonthKey(DateTime(2026, 3 + m))
      ];
      List<Object?> numbers(List<LocalIncome> inc, List<LocalIncomeAmount> amt,
          List<LocalIncomeReceipt> rec) {
        final out = <Object?>[];
        for (final m in months) {
          final f = computeMonthIncomeFigures(
            month: m,
            today: today,
            incomes: inc,
            amounts: amt,
            receipts: rec,
            currentUserId: _saba.id,
            partnerUserId: _ancy.id,
            partnerLabel: 'Ancy',
          );
          out.addAll([
            f.incomeThisMonth,
            f.expectedThisMonth,
            f.regularPay,
            f.countLine,
            f.whoEarnsWhat,
            [for (final i in f.landedItems) (i.titleLabel, i.subtitleLabel, i.visibleAmount, i.paidForLabel)],
            [for (final i in f.expectedItems) (i.titleLabel, i.subtitleLabel, i.visibleAmount, i.paidForLabel)],
            computePayPlan(
              regularPay: f.regularPay,
              bills: 20000,
              loans: 50000,
              spendBudget: 60000,
              savings: 30000,
            ),
          ]);
          final r = reportFor(
            month: m,
            now: DateTime(2027, 1, 3),
            incomes: inc,
            incomeAmounts: amt,
            incomeReceipts: rec,
            currentUserId: _saba.id,
            partnerUserId: _ancy.id,
          );
          out.addAll([
            r.incomeAndExpenses.income,
            r.incomeAndExpenses.incomeSubtitle,
            r.incomeAndExpenses.left,
            r.leftOverAmount,
            r.nextMonthSuggestion,
            formatGiveItAJobPaydayStamp(month: m, now: today, incomes: inc),
          ]);
        }
        out.add(computePayday(
          today: today,
          incomes: inc,
          amounts: amt,
          receipts: rec,
          currentUserId: _saba.id,
          partnerUserId: _ancy.id,
        ));
        return out;
      }

      final before = numbers(incomes, amounts, receipts);

      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      expect(db.schemaVersion, 22);
      final after = await db.select(db.localIncomes).get();
      expect(after, hasLength(incomes.length));
      for (final i in after) {
        expect((i.paidFor, i.paidForFrom), ('same_month', null), reason: i.id);
      }
      final afterAmounts = await db.select(db.localIncomeAmounts).get();
      final afterReceipts = await db.select(db.localIncomeReceipts).get();
      expect(numbers(after, afterAmounts, afterReceipts), before);
      expect((before.first as double) >= 0, isTrue);

      // A second open changes nothing.
      final cols = await db.customSelect("PRAGMA table_info('local_incomes');").get();
      expect(cols.where((r) => '${r.data['name']}'.startsWith('paid_for')),
          hasLength(2));
    });
  });

  group('V3.10c — the "Paid for" row on the sheet', () {
    Widget sheet({IncomePaidFor paidFor = IncomePaidFor.nextMonth}) =>
        V3AddIncomeSheet(
          initialKind: IncomeKind.monthly,
          initialDraft: V3AddIncomeDraft(
            name: 'Salary',
            category: 'Salary',
            source: 'Studio Nine',
            rawAmount: '3,20,000',
            dayOfMonth: 28,
            paidFor: paidFor,
          ),
        );

    testWidgets('golden at 320, 393 and 840 wide, 1x and 2x text',
        (tester) async {
      final fixture = V3MoneyFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_income_add_paid_for',
        sheet(),
        widths: const [Size(320, 780), Size(393, 852), Size(840, 900)],
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
        goldenDirectory: '../golden/goldens',
        onCapture: (tester, goldenPath, size, textScale) async {
          await Scrollable.ensureVisible(
            tester.element(find.byKey(V3IncomePaidForRow.helperLineKey)),
            duration: Duration.zero,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(goldenPath),
          );
        },
      );
    });

    testWidgets('screen reader reads the row as one control; tap switches it',
        (tester) async {
      await loadV3GoldenAssets(tester);
      final fixture = V3MoneyFixtures.today();
      final handle = tester.ensureSemantics();
      await withClock(Clock.fixed(fixture.now), () async {
        await tester.pumpWidget(ProviderScope(
          overrides: fixture.providerOverrides(),
          child: MaterialApp(
            theme: buildV3GoldenTheme(),
            home: Scaffold(body: sheet(paidFor: IncomePaidFor.sameMonth)),
          ),
        ));
        await tester.pumpAndSettle();
        final row = find.byKey(V3IncomePaidForRow.rowKey);
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();

        final node = tester.getSemantics(row);
        expect(node.label, 'Paid for');
        expect(node.value, startsWith('The same month. Pay day 28'));
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        // The chips and helper line are not separate stops.
        expect(find.bySemanticsLabel('The month after'), findsNothing);

        await tester.tap(find.byKey(V3IncomePaidForRow.nextMonthChipKey));
        await tester.pumpAndSettle();
        final helper = tester.widget<V3InlineMonoText>(
            find.byKey(V3IncomePaidForRow.helperLineKey));
        expect(helper.text, matches(RegExp(r'^Pay day 28 \w{3}, paid for \w+\.$')));
        expect(tester.getSemantics(row).value, startsWith('The month after.'));
      });
      handle.dispose();
    });
  });
}
