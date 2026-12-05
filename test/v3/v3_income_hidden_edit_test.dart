// V3.11b (finding 19): an edited monthly income never disappears, and a
// repair for the ones that did.
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/income/income_repair.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/money_maths.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _home = 'home_v311b';
const _saba = 'user_saba';
const _ancy = 'user_ancy';
const _id = 'inc_salary';

/// Sat 5 Dec 2026 (what `homeClockNowProvider` gives; UTC so the stamps do
/// not depend on the machine's time zone).
final _today = DateTime.utc(2026, 12, 5, 10, 0);
final _realNow = _today;

const _months = <String>[
  '2026-09', '2026-10', '2026-11', '2026-12', //
  '2027-01', '2027-02', '2027-03',
];

class _Auth extends AuthNotifier {
  final String id;
  _Auth(this.id);
  @override
  AsyncValue<CoveUser?> build() =>
      AsyncValue.data(CoveUser(id: id, email: '$id@x', displayName: id));
}

class _Home extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _Keys extends HomeKeyStore {
  final Map<String, Uint8List> _k = <String, Uint8List>{};
  @override
  Future<void> saveKey(String homeId, Uint8List key) async => _k[homeId] = key;
  @override
  Future<Uint8List?> getKey(String homeId) async => _k[homeId];
  @override
  Future<List<String>> getAllHomeIds() async => _k.keys.toList();
}

Future<AppDatabase> _db() async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.into(db.localHomes).insert(
        LocalHomesCompanion.insert(
          id: _home,
          name: 'Our Cove',
          currency: const Value('INR'),
          createdAt: DateTime.utc(2026),
          createdBy: _saba,
        ),
      );
  return db;
}

/// One phone: a real [IncomeController] whose events are applied on this
/// phone (as `dispatchLocalEvent` does) and queued for the relay.
class _Phone {
  final String user;
  final AppDatabase db;
  final ProviderContainer container;
  final List<({String type, Map<String, dynamic> payload})> sent;
  _Phone(this.user, this.db, this.container, this.sent);

  static Future<_Phone> open(String user) async {
    final db = await _db();
    final sent = <({String type, Map<String, dynamic> payload})>[];
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        activeHomeIdProvider.overrideWith(_Home.new),
        authProvider.overrideWith(() => _Auth(user)),
        homeClockNowProvider.overrideWithValue(_today),
        coveEmitActionProvider.overrideWithValue(
          ({required eventType, required payload, targetHomeId}) async {
            final copy = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;
            await apply(db, eventType, copy, user);
            sent.add((type: eventType, payload: copy));
          },
        ),
      ],
    );
    return _Phone(user, db, container, sent);
  }

  IncomeController get income => container.read(incomeControllerProvider);

  /// The relay hands everything this phone sent to [other].
  Future<void> deliverTo(_Phone other) async {
    for (final e in sent) {
      await apply(other.db, e.type, e.payload, user);
    }
  }

  Future<void> close() async {
    container.dispose();
    await db.close();
  }
}

Future<void> apply(
  AppDatabase db,
  String type,
  Map<String, dynamic> payload,
  String author,
) {
  return LocalStateStoreImpl(db).applyEvent(
    homeId: _home,
    eventType: type,
    payload: payload,
    timestamp: clock.now().toUtc(),
    authorId: author,
  );
}

/// What a calendar month shows for the salary on this phone: the credit
/// month amount (`-` when it does not count).
Future<Map<String, String>> credits(AppDatabase db) async {
  final inc = (await db.getIncome(_id))!;
  final amts = await db.getIncomeAmounts(_id);
  return <String, String>{
    for (final m in _months)
      m: () {
        final r = resolveIncomeStatusForCreditMonth(
          income: inc,
          month: m,
          today: _today,
          amounts: amts,
        );
        return r.isActive ? '${r.scheduledAmount?.round()}' : '-';
      }(),
  };
}

/// What Income, Money, Home and Reports read for budget [month] (they all
/// sum [computeMonthIncomeFigures]).
Future<double> regularPay(AppDatabase db, String month) async {
  final f = computeMonthIncomeFigures(
    month: month,
    today: _today,
    incomes: await db.getIncomes(_home),
    amounts: await db.getIncomeAmountsForHome(_home),
    currentUserId: _saba,
  );
  return f.regularPay;
}

Future<String> snapshot(AppDatabase db) async {
  final i = (await db.getIncome(_id))!;
  final a = await db.getIncomeAmounts(_id);
  return '${i.dayOfMonth}|${i.startsOn}|${i.stoppedOn}|${i.paidFor}|'
      '${i.paidForFrom}|${i.name}|${i.updatedAt.toUtc()}|'
      '${a.map((r) => '${r.effectiveFrom}=${r.amount}').join(',')}';
}

/// The exact `income_updated` a beta-2 phone sent when the day was moved
/// before the start (no V3.11b check): same keys as `editMonthlyIncome`.
Map<String, dynamic> beta2DayEdit(LocalIncome i, int day, DateTime at) {
  return <String, dynamic>{
    'id': i.id,
    'home_id': i.homeId,
    'name': i.name,
    'kind': 'monthly',
    'category': i.category,
    'source': i.source,
    'who_user_id': i.whoUserId,
    'day_of_month': day,
    'marked_how': i.markedHow,
    'starts_on': i.startsOn,
    'stopped_on': i.stoppedOn,
    'received_on': null,
    'visibility': i.visibility,
    'note': i.note,
    'account_ref': i.accountRef,
    'goal_ref': i.goalRef,
    'paid_for': i.paidFor,
    'paid_for_from': i.paidForFrom,
    'created_at': i.createdAt.toUtc().toIso8601String(),
    'created_by': i.createdBy,
    'updated_at': at.toUtc().toIso8601String(),
    'updated_by': _saba,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
  });

  group('V3.11b reproduce: each field alone and in pairs', () {
    // Starts from in the past, this month (today and later) and the future.
    const starts = <String>['2026-10-15', '2026-12-05', '2026-12-20', '2027-01-10'];
    const startDay = 25;
    final edits = <String, ({double? amount, bool customFrom, int? day, IncomePaidFor? paid})>{
      'amount': (amount: 90000, customFrom: false, day: null, paid: null),
      'amount, new amount from a picked date':
          (amount: 90000, customFrom: true, day: null, paid: null),
      'day later': (amount: null, customFrom: false, day: 28, paid: null),
      'day earlier': (amount: null, customFrom: false, day: 1, paid: null),
      'paid for next month':
          (amount: null, customFrom: false, day: null, paid: IncomePaidFor.nextMonth),
      'amount + day earlier': (amount: 90000, customFrom: false, day: 1, paid: null),
      'amount + day later': (amount: 90000, customFrom: false, day: 28, paid: null),
      'amount + paid for next month':
          (amount: 90000, customFrom: false, day: null, paid: IncomePaidFor.nextMonth),
      'day earlier + paid for next month':
          (amount: null, customFrom: false, day: 1, paid: IncomePaidFor.nextMonth),
      'day later + paid for next month':
          (amount: null, customFrom: false, day: 28, paid: IncomePaidFor.nextMonth),
    };

    for (final s in starts) {
      for (final e in edits.entries) {
        test('Starts from $s, ${e.key}', () async {
          await withClock(Clock.fixed(_realNow), () async {
            final saba = await _Phone.open(_saba);
            final ancy = await _Phone.open(_ancy);
            addTearDown(saba.close);
            addTearDown(ancy.close);

            await saba.income.addMonthlyIncome(
              id: _id,
              amount: 80000,
              dayOfMonth: startDay,
              startsOn: s,
              nowOverride: _today,
            );
            final before = await credits(saba.db);
            final v = e.value;
            final day = v.day ?? startDay;
            final amts = await saba.db.getIncomeAmounts(_id);
            // What the sheet sends: the default "new amount from" is the next
            // payday for the day on screen.
            final from = v.customFrom
                ? '2027-01-20'
                : formatIncomeDateKey(
                    computeDefaultNewAmountFromDate(
                      today: _today,
                      dayOfMonth: day,
                      existingAmounts: amts,
                    ),
                  );
            final startMonth = s.substring(0, 7);
            final expectBlocked = day < int.parse(s.substring(8));
            final rowsBefore = await snapshot(saba.db);

            Object? error;
            try {
              await saba.income.editMonthlyIncome(
                id: _id,
                dayOfMonth: day,
                amount: v.amount ?? 80000,
                newAmountFrom: from,
                paidFor: v.paid ?? IncomePaidFor.sameMonth,
                nowOverride: _today,
              );
            } catch (x) {
              error = x;
            }
            await saba.deliverTo(ancy);

            if (expectBlocked) {
              // The cause (beta 2): the first payday moves before Starts
              // from, so the first month stops counting. Now refused and
              // nothing is written or sent.
              expect(error, isA<IncomeEditHidesMonthsException>());
              expect(
                (error! as IncomeEditHidesMonthsException).months,
                <String>[startMonth],
              );
              expect(await snapshot(saba.db), rowsBefore);
              expect(saba.sent, hasLength(1)); // the add only
            } else {
              expect(error, isNull);
            }

            // No credit that counted before stops counting, every counting
            // month has an amount, and both phones read the same.
            final after = await credits(saba.db);
            for (final m in _months) {
              if (before[m] != '-') {
                expect(after[m], isNot('-'), reason: '$m was hidden');
              }
            }
            expect(after.values.where((x) => x == 'null'), isEmpty);
            expect(await credits(ancy.db), after);
            expect(await snapshot(ancy.db), await snapshot(saba.db));
          });
        });
      }
    }
  });

  group('V3.11b before the fix: the beta-2 edit hides the month', () {
    for (final s in <String>['2026-10-15', '2026-12-05', '2026-12-20']) {
      test('Starts from $s, a beta-2 phone moves the day to the 1st', () async {
        await withClock(Clock.fixed(_realNow), () async {
          final saba = await _Phone.open(_saba);
          final ancy = await _Phone.open(_ancy);
          addTearDown(saba.close);
          addTearDown(ancy.close);
          await saba.income.addMonthlyIncome(
            id: _id,
            amount: 80000,
            dayOfMonth: 25,
            startsOn: s,
            nowOverride: _today,
          );
          await saba.deliverTo(ancy);
          final startMonth = s.substring(0, 7);
          expect((await credits(saba.db))[startMonth], '80000');
          expect(await regularPay(saba.db, startMonth), 80000);

          final i = (await saba.db.getIncome(_id))!;
          final edit = beta2DayEdit(i, 1, _realNow.add(const Duration(minutes: 1)));
          await apply(saba.db, IncomeEventTypes.updated, edit, _saba);
          await apply(ancy.db, IncomeEventTypes.updated, edit, _saba);

          // Gone from that month on Income, Money, Home and Reports, on both
          // phones once the event is applied. The rows are identical.
          expect((await credits(saba.db))[startMonth], '-');
          expect(await regularPay(saba.db, startMonth), 0);
          expect(await snapshot(ancy.db), await snapshot(saba.db));
          // The months around it still count.
          expect(
            (await credits(saba.db))[shiftIncomeMonthKey(startMonth, 1)],
            '80000',
          );
        });
      });
    }
  });

  group('V3.11b the check', () {
    LocalIncome salary({int day = 25, String startsOn = '2026-12-20'}) =>
        LocalIncome(
          id: _id,
          homeId: _home,
          name: 'Salary',
          kind: 'monthly',
          category: 'Salary',
          source: '',
          whoUserId: _saba,
          dayOfMonth: day,
          markedHow: 'auto',
          startsOn: startsOn,
          visibility: 'amount',
          paidFor: 'same_month',
          createdAt: _realNow,
          createdBy: _saba,
          updatedAt: _realNow,
          updatedBy: _saba,
        );
    LocalIncomeAmount row(String from, double amount) =>
        LocalIncomeAmount(incomeId: _id, effectiveFrom: from, amount: amount);

    test('an amount row dated after the first payday leaves no amount', () {
      final hidden = monthsHiddenByMonthlyIncomeEdit(
        before: salary(),
        amountsBefore: <LocalIncomeAmount>[row('2026-12-20', 80000)],
        after: salary(),
        amountsAfter: <LocalIncomeAmount>[row('2027-01-26', 90000)],
        throughMonth: '2027-03',
      );
      expect(hidden, <String>['2026-12', '2027-01']);
    });

    test('a later day, a raise and the same edit hide nothing', () {
      final rows = <LocalIncomeAmount>[row('2026-12-20', 80000)];
      expect(
        monthsHiddenByMonthlyIncomeEdit(
          before: salary(),
          amountsBefore: rows,
          after: salary(day: 28),
          amountsAfter: <LocalIncomeAmount>[...rows, row('2027-01-28', 90000)],
          throughMonth: '2027-12',
        ),
        isEmpty,
      );
    });

    test('a salary that already started after its payday is not flagged', () {
      // Starts 20 Dec, paid on the 1st: first pay 1 Jan, set up that way.
      final rows = <LocalIncomeAmount>[row('2026-12-20', 80000)];
      expect(
        monthsHiddenByMonthlyIncomeEdit(
          before: salary(day: 1),
          amountsBefore: rows,
          after: salary(day: 1),
          amountsAfter: rows,
          throughMonth: '2027-12',
        ),
        isEmpty,
      );
    });

    test('the sheet line, in plain words (PROPOSED)', () {
      expect(
        formatIncomeEditHiddenLine(
          hiddenMonths: const <String>['2026-12'],
          income: salary(),
          dayOfMonth: 1,
          referenceYear: 2026,
        ),
        'With pay on the 1st, December would no longer count. '
        'Pick the 20th or later.',
      );
      expect(
        formatIncomeEditHiddenLine(
          hiddenMonths: const <String>['2026-12', '2027-01'],
          income: salary(),
          dayOfMonth: 25,
          referenceYear: 2026,
        ),
        'December and January 2027 would no longer count, so this can’t be saved.',
      );
      expect(
        formatIncomeEditHiddenLine(
          hiddenMonths: const <String>[],
          income: salary(),
          dayOfMonth: 1,
          referenceYear: 2026,
        ),
        isNull,
      );
    });
  });

  group('V3.11b repair', () {
    /// Saba adds a salary starting 20 Dec on the 25th, then a beta-2 phone
    /// moves the day to the 1st: December is hidden on both phones.
    Future<(_Phone, _Phone, List<Map<String, dynamic>>)> brokenState() async {
      final saba = await _Phone.open(_saba);
      final ancy = await _Phone.open(_ancy);
      addTearDown(saba.close);
      addTearDown(ancy.close);
      await saba.income.addMonthlyIncome(
        id: _id,
        amount: 80000,
        dayOfMonth: 25,
        startsOn: '2026-12-20',
        nowOverride: _today,
      );
      await saba.income.editMonthlyIncome(
        id: _id,
        amount: 85000,
        newAmountFrom: '2027-01-25',
        nowOverride: DateTime.utc(2026, 12, 5, 10, 1),
      );
      final i = (await saba.db.getIncome(_id))!;
      final edit = beta2DayEdit(i, 1, _realNow.add(const Duration(minutes: 2)));
      await apply(saba.db, IncomeEventTypes.updated, edit, _saba);
      saba.sent.add((type: IncomeEventTypes.updated, payload: edit));
      await saba.deliverTo(ancy);
      // Saba's outbox: the add, the raise and the beta-2 day edit.
      final history = await _payloadsFrom(saba);
      saba.sent.clear();
      expect((await credits(saba.db))['2026-12'], '-');
      expect((await credits(ancy.db))['2026-12'], '-');
      return (saba, ancy, history);
    }

    Future<IncomeRepairCounts> repairOn(
      _Phone phone,
      List<Map<String, dynamic>> history,
    ) {
      return repairHiddenMonthlyIncomes(
        db: phone.db,
        homeId: _home,
        history: history,
        actorId: phone.user,
        emit: (type, payload) async {
          final copy = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;
          await apply(phone.db, type, copy, phone.user);
          phone.sent.add((type: type, payload: copy));
        },
      );
    }

    /// The history the phone had: what it sent (add and both edits).
    List<Map<String, dynamic>> sentHistory(
      List<({String type, Map<String, dynamic> payload})> sent,
    ) =>
        <Map<String, dynamic>>[for (final e in sent) e.payload];

    test('brings the hidden month back with the amounts it had, once', () async {
      await withClock(Clock.fixed(_realNow.add(const Duration(days: 3))), () async {
        final (saba, ancy, history) = await brokenState();
        final amountsBefore = await saba.db.getIncomeAmounts(_id);

        final counts = await repairOn(saba, history);
        expect(counts.checked, 1);
        expect(counts.hidden, 1);
        expect(counts.repaired, 1);
        expect(counts.logLine,
            '[IncomeRepair] v3.11b checked=1 hidden=1 repaired=1 no_history=0');
        expect(counts.logLine, isNot(contains('80000')));
        expect(counts.logLine, isNot(contains('Salary')));

        final c = await credits(saba.db);
        expect(c['2026-12'], '80000');
        expect(c['2027-01'], '85000');
        expect(c['2027-02'], '85000');
        expect(await regularPay(saba.db, '2026-12'), 80000);
        final i = (await saba.db.getIncome(_id))!;
        expect(i.dayOfMonth, 25);
        expect(i.startsOn, '2026-12-20');
        // Deletes nothing, writes no amount row (the rows were fine).
        expect(await saba.db.getIncomeAmounts(_id), amountsBefore);

        // Syncs like an edit: Ancy's phone agrees.
        await saba.deliverTo(ancy);
        expect(await snapshot(ancy.db), await snapshot(saba.db));

        // Idempotent.
        saba.sent.clear();
        final again = await repairOn(saba, history);
        expect(again.repaired, 0);
        expect(saba.sent, isEmpty);
      });
    });

    test('a clean database: does nothing', () async {
      await withClock(Clock.fixed(_realNow), () async {
        final saba = await _Phone.open(_saba);
        addTearDown(saba.close);
        expect((await repairOn(saba, const [])).checked, 0);
        await saba.income.addMonthlyIncome(
          id: _id,
          amount: 80000,
          dayOfMonth: 25,
          startsOn: '2026-12-20',
          nowOverride: _today,
        );
        saba.sent.clear();
        final before = await snapshot(saba.db);
        final counts = await repairOn(saba, await _payloadsFrom(saba));
        expect(counts.repaired, 0);
        expect(saba.sent, isEmpty);
        expect(await snapshot(saba.db), before);
      });
    });

    test('a salary set up to start after its payday, with no history, is left alone',
        () async {
      await withClock(Clock.fixed(_realNow), () async {
        final saba = await _Phone.open(_saba);
        addTearDown(saba.close);
        await saba.income.addMonthlyIncome(
          id: _id,
          amount: 80000,
          dayOfMonth: 1,
          startsOn: '2026-12-20',
          nowOverride: _today,
        );
        saba.sent.clear();
        final counts = await repairOn(saba, const []);
        expect(counts.noHistory, 1);
        expect(counts.repaired, 0);
        // With history: it was always on the 1st, so nothing to put back.
        final withHistory = await repairOn(saba, await _payloadsFrom(saba));
        expect(withHistory.repaired, 0);
        expect(saba.sent, isEmpty);
      });
    });

    test('the other phone holds a stale copy: the repair (later) wins there',
        () async {
      await withClock(Clock.fixed(_realNow.add(const Duration(days: 3))), () async {
        final saba = await _Phone.open(_saba);
        final ancy = await _Phone.open(_ancy);
        addTearDown(saba.close);
        addTearDown(ancy.close);
        await saba.income.addMonthlyIncome(
          id: _id,
          amount: 80000,
          dayOfMonth: 25,
          startsOn: '2026-12-20',
          nowOverride: _today,
        );
        await saba.deliverTo(ancy); // Ancy has the add only (stale copy).
        final i = (await saba.db.getIncome(_id))!;
        final edit = beta2DayEdit(i, 1, _realNow.add(const Duration(minutes: 2)));
        await apply(saba.db, IncomeEventTypes.updated, edit, _saba);
        final history = <Map<String, dynamic>>[
          ...sentHistory(saba.sent),
          edit,
        ];
        saba.sent.clear();

        await repairOn(saba, history);
        // The edit that never reached Ancy arrives late, then the repair.
        await apply(ancy.db, IncomeEventTypes.updated, edit, _saba);
        await saba.deliverTo(ancy);
        expect(await snapshot(ancy.db), await snapshot(saba.db));
        expect((await credits(ancy.db))['2026-12'], '80000');
      });
    });

    test('the other phone has a newer edit: the repair never pushes over it',
        () async {
      await withClock(Clock.fixed(_realNow.add(const Duration(days: 3))), () async {
        final (saba, ancy, history) = await brokenState();

        // Ancy (beta 3) edits the name after the hidden edit and before the
        // repair reaches her; Saba's phone has not received it yet.
        await ancy.income.editMonthlyIncome(
          id: _id,
          name: 'Studio salary',
          dayOfMonth: 28,
          nowOverride: DateTime.utc(2026, 12, 6, 9),
        );
        await repairOn(saba, history);

        // Both directions of delivery, any order: the later stamp wins.
        await saba.deliverTo(ancy);
        await ancy.deliverTo(saba);
        expect(await snapshot(ancy.db), await snapshot(saba.db));
        final i = (await saba.db.getIncome(_id))!;
        expect(i.name, 'Studio salary');
        expect(i.dayOfMonth, 28);
        expect((await credits(saba.db))['2026-12'], '80000');
      });
    });

    test('a v22 (beta-2) phone receives the repair and agrees', () async {
      await withClock(Clock.fixed(_realNow.add(const Duration(days: 3))), () async {
        final (saba, ancy, history) = await brokenState();
        await repairOn(saba, history);
        // The repair is an ordinary income_updated: the v22 apply path, which
        // V3.11b does not change, takes it as it is.
        final repairEvent = saba.sent.single;
        expect(repairEvent.type, 'income_updated');
        expect(
          repairEvent.payload.keys.toSet().difference(<String>{
            'id', 'home_id', 'name', 'kind', 'category', 'source',
            'who_user_id', 'day_of_month', 'marked_how', 'starts_on',
            'stopped_on', 'received_on', 'visibility', 'note', 'account_ref',
            'goal_ref', 'paid_for', 'paid_for_from', 'created_at',
            'created_by', 'updated_at', 'updated_by', 'upserted_amounts',
          }),
          isEmpty,
        );
        await saba.deliverTo(ancy);
        expect(await snapshot(ancy.db), await snapshot(saba.db));
      });
    });
  });

  group('V3.11b mixed builds and the real sync engine', () {
    test('a beta-3 edit applies on a v22 phone and a v22 edit on a beta-3 phone',
        () async {
      await withClock(Clock.fixed(_realNow), () async {
        final saba = await _Phone.open(_saba);
        final ancy = await _Phone.open(_ancy);
        addTearDown(saba.close);
        addTearDown(ancy.close);
        await saba.income.addMonthlyIncome(
          id: _id,
          amount: 80000,
          dayOfMonth: 25,
          startsOn: '2026-10-15',
          nowOverride: _today,
        );
        // Beta 3 (Saba): a raise and a later day; the payload shape is the
        // v22 one, so the v22 apply path on Ancy's phone takes it.
        await saba.income.editMonthlyIncome(
          id: _id,
          amount: 90000,
          dayOfMonth: 28,
          newAmountFrom: '2026-12-28',
          paidFor: IncomePaidFor.nextMonth,
          nowOverride: _today,
        );
        await saba.deliverTo(ancy);
        expect(await snapshot(ancy.db), await snapshot(saba.db));

        // v22 (Ancy): an edit sent without the check reaches beta 3 and is
        // applied as sent; both phones agree (the repair is what fixes a
        // hiding one, once).
        final i = (await ancy.db.getIncome(_id))!;
        final edit = beta2DayEdit(i, 26, _realNow.add(const Duration(minutes: 5)))
          ..['updated_by'] = _ancy;
        await apply(ancy.db, IncomeEventTypes.updated, edit, _ancy);
        await apply(saba.db, IncomeEventTypes.updated, edit, _ancy);
        expect(await snapshot(ancy.db), await snapshot(saba.db));
        expect((await saba.db.getIncome(_id))!.dayOfMonth, 26);
      });
    });

    test('the repair runs once on start through SyncEngineImpl: outbox, relay, log',
        () async {
      await withClock(Clock.fixed(_realNow.add(const Duration(days: 3))), () async {
        final db = await _db();
        addTearDown(db.close);
        final crypto = SodiumCryptoService();
        final keys = _Keys();
        final key = crypto.generateHomeKey();
        await keys.saveKey(_home, key);
        final relay = <Map<String, dynamic>>[];

        // Ancy's phone sent the add, so Saba's outbox does not have it; the
        // relay does.
        final add = <String, dynamic>{
          ...beta2DayEdit(
            LocalIncome(
              id: _id,
              homeId: _home,
              name: 'Salary',
              kind: 'monthly',
              category: 'Salary',
              source: '',
              whoUserId: _saba,
              dayOfMonth: 25,
              markedHow: 'auto',
              startsOn: '2026-12-20',
              visibility: 'amount',
              paidFor: 'same_month',
              createdAt: _realNow,
              createdBy: _ancy,
              updatedAt: _realNow,
              updatedBy: _ancy,
            ),
            25,
            _realNow,
          ),
          'updated_by': _ancy,
          'upserted_amounts': <Map<String, dynamic>>[
            <String, dynamic>{
              'effective_from': '2026-12-20',
              'amount': 80000.0,
              'updated_at': _realNow.toIso8601String(),
              'updated_by': _ancy,
            },
          ],
        };
        await apply(db, IncomeEventTypes.created, add, _ancy);
        final enc = await crypto.encrypt(
          plaintextJson: jsonEncode(add),
          homeKey: key,
        );
        relay.add(<String, dynamic>{
          'id': 'evt_add',
          'home_id': _home,
          'actor_id': _ancy,
          'event_type': 'income_created',
          'encrypted_payload': crypto.serializeToTransportString(enc),
          'created_at': _realNow.toIso8601String(),
        });

        final engine = SyncEngineImpl(
          eventStore: EventStoreImpl(db: db, cryptoService: crypto),
          localStateStore: LocalStateStoreImpl(db),
          encryptionService: crypto,
          keyStore: keys,
          getCurrentUserId: () => _saba,
          getActiveHomeId: () => _home,
          fetchRemoteIncomeEvents: (_) async => relay,
        );
        addTearDown(engine.stop);

        // Saba's beta-2 phone moved the day to the 1st (in his outbox).
        final i = (await db.getIncome(_id))!;
        await engine.dispatchLocalEvent(
          eventType: IncomeEventTypes.updated,
          payload: beta2DayEdit(i, 1, _realNow.add(const Duration(minutes: 1))),
          homeId: _home,
        );
        expect((await credits(db))['2026-12'], '-');

        final logs = <String>[];
        final oldPrint = debugPrint;
        debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
        addTearDown(() => debugPrint = oldPrint);

        final counts = await engine.repairHiddenIncomesOnce(homeId: _home);
        expect(counts?.repaired, 1);
        expect((await credits(db))['2026-12'], '80000');
        expect(
          logs.where((l) => l.startsWith('[IncomeRepair]')),
          <String>['[IncomeRepair] v3.11b checked=1 hidden=1 repaired=1 no_history=0'],
        );
        // It went out like any edit.
        final outbox = await db.select(db.localOutboxEvents).get();
        expect(outbox.where((r) => r.eventType == 'income_updated'), hasLength(2));
        // Once only.
        expect(await engine.repairHiddenIncomesOnce(homeId: _home), isNull);
      });
    });
  });
}

/// Every income payload a [_Phone] has sent, oldest first (its outbox).
Future<List<Map<String, dynamic>>> _payloadsFrom(_Phone phone) async =>
    <Map<String, dynamic>>[for (final e in phone.sent) e.payload];
