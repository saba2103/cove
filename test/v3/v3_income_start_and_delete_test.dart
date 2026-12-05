// V3.11c (findings 18 and 20): edit a salary's start date, and delete a
// monthly income completely.
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/money_maths.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _home = 'home_v311c';
const _saba = 'user_saba';
const _ancy = 'user_ancy';
const _id = 'inc_salary';

/// Sat 5 Dec 2026 (what `homeClockNowProvider` gives; UTC so the stamps do
/// not depend on the machine's time zone).
final _today = DateTime.utc(2026, 12, 5, 10, 0);
final _realNow = _today;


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

/// Budget months 2026-06 to 2027-03.
final _range = <String>[
  for (var m = '2026-06'; m.compareTo('2027-03') <= 0; m = shiftIncomeMonthKey(m, 1))
    m,
];

/// What Income, Money, Home and Reports read (they all sum
/// [computeMonthIncomeFigures]): budget month -> regular pay, counted months
/// only.
Future<Map<String, int>> months(AppDatabase db) async {
  final incomes = await db.getIncomes(_home);
  final amounts = await db.getIncomeAmountsForHome(_home);
  final receipts = await db.getIncomeReceiptsForHome(_home);
  return <String, int>{
    for (final m in _range)
      m: computeMonthIncomeFigures(
        month: m,
        today: _today,
        incomes: incomes,
        amounts: amounts,
        receipts: receipts,
        currentUserId: _saba,
      ).regularPay.round(),
  }..removeWhere((_, v) => v == 0);
}

/// Every row of the salary without stamps (Undo must give these back).
Future<String> rows(AppDatabase db) async {
  final i = await db.getIncome(_id);
  if (i == null) {
    final a = await db.getIncomeAmounts(_id);
    final r = await db.getIncomeReceipts(_id);
    return 'none|${a.length}|${r.length}';
  }
  final a = await db.getIncomeAmounts(_id);
  final r = await db.getIncomeReceipts(_id);
  return '${i.startsOn}|${i.dayOfMonth}|${i.stoppedOn}|${i.paidFor}|'
      '${i.paidForFrom}|${i.name}|${i.goalRef}|${i.accountRef}|'
      '${a.map((x) => '${x.effectiveFrom}=${x.amount}').join(',')}|'
      '${r.map((x) => '${x.month}:${x.state}:${x.landedOn}:${x.amount}').join(',')}';
}

DateTime _at(int minutes) => _today.add(Duration(minutes: minutes));

/// A salary paid on the 25th from 10 Sep 2026 at 80,000, raised to 85,000
/// from 1 Nov and 90,000 from 1 Jan 2027.
Future<void> _seedSalary(_Phone p, {IncomePaidFor paidFor = IncomePaidFor.sameMonth}) async {
  await p.income.addMonthlyIncome(
    id: _id,
    amount: 80000,
    dayOfMonth: 25,
    startsOn: '2026-09-10',
    paidFor: paidFor,
    nowOverride: _at(-30),
  );
  await p.income.editMonthlyIncome(
    id: _id,
    amount: 85000,
    newAmountFrom: '2026-11-01',
    nowOverride: _at(-20),
  );
  await p.income.editMonthlyIncome(
    id: _id,
    amount: 90000,
    newAmountFrom: '2027-01-01',
    nowOverride: _at(-10),
  );
}

const _base = <String, int>{
  '2026-09': 80000,
  '2026-10': 80000,
  '2026-11': 85000,
  '2026-12': 85000,
  '2027-01': 90000,
  '2027-02': 90000,
  '2027-03': 90000,
};

/// The change the sheet previews for a new start, read from the same rows
/// the controller writes.
Future<IncomeStartChange> preview(AppDatabase db, String newStart) async {
  final inc = (await db.getIncome(_id))!;
  final amts = await db.getIncomeAmounts(_id);
  final row = monthlyIncomeStartRowFor(
    incomeId: _id,
    startsOn: newStart,
    amounts: amts,
  );
  return describeMonthlyIncomeStartChange(
    before: inc,
    amountsBefore: amts,
    after: inc.copyWith(startsOn: Value(newStart)),
    amountsAfter: <LocalIncomeAmount>[...amts, ?row],
    receipts: await db.getIncomeReceipts(_id),
  );
}

const _v22EventTypes = <String>{
  'income_created',
  'income_updated',
  'income_deleted',
  'income_amount_deleted',
  'income_receipt_updated',
  'income_receipt_deleted',
};

const _v22UpdateKeys = <String>{
  'id', 'home_id', 'name', 'kind', 'category', 'source', 'who_user_id',
  'day_of_month', 'marked_how', 'starts_on', 'stopped_on', 'received_on',
  'visibility', 'note', 'account_ref', 'account_ref_cleared', 'goal_ref',
  'paid_for', 'paid_for_from', 'created_at', 'created_by', 'updated_at',
  'updated_by', 'upserted_amounts', 'replace_amounts', 'restored_receipts',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
  });

  group('V3.11c Part 1: edit the start date', () {
    final cases = <({
      String name,
      String start,
      IncomePaidFor paidFor,
      Map<String, int> before,
      Map<String, int> after,
      List<String> added,
      List<String> removed,
      String line,
    })>[
      (
        name: 'earlier (several raises: the new months use the first amount)',
        start: '2026-07-01',
        paidFor: IncomePaidFor.sameMonth,
        before: _base,
        after: <String, int>{'2026-07': 80000, '2026-08': 80000, ..._base},
        added: <String>['2026-07', '2026-08'],
        removed: <String>[],
        line: 'July and August will start to count at ₹80K.',
      ),
      (
        name: 'later',
        start: '2026-10-26',
        paidFor: IncomePaidFor.sameMonth,
        before: _base,
        after: Map<String, int>.of(_base)
          ..remove('2026-09')
          ..remove('2026-10'),
        added: <String>[],
        removed: <String>['2026-09', '2026-10'],
        line: 'September and October will no longer count.',
      ),
      (
        name: 'same month, still on or before the payday',
        start: '2026-09-20',
        paidFor: IncomePaidFor.sameMonth,
        before: _base,
        after: _base,
        added: <String>[],
        removed: <String>[],
        line: 'No month changes.',
      ),
      (
        name: 'same month, after the payday',
        start: '2026-09-26',
        paidFor: IncomePaidFor.sameMonth,
        before: _base,
        after: Map<String, int>.of(_base)..remove('2026-09'),
        added: <String>[],
        removed: <String>['2026-09'],
        line: 'September will no longer count.',
      ),
      (
        name: 'after a "new amount from" row (the raise counts from the start)',
        start: '2026-12-01',
        paidFor: IncomePaidFor.sameMonth,
        before: _base,
        after: Map<String, int>.of(_base)
          ..remove('2026-09')
          ..remove('2026-10')
          ..remove('2026-11'),
        added: <String>[],
        removed: <String>['2026-09', '2026-10', '2026-11'],
        line: 'September to November will no longer count.',
      ),
      (
        name: 'in the future',
        start: '2027-02-10',
        paidFor: IncomePaidFor.sameMonth,
        before: _base,
        after: <String, int>{'2027-02': 90000, '2027-03': 90000},
        added: <String>[],
        removed: <String>[
          '2026-09', '2026-10', '2026-11', '2026-12', '2027-01', //
        ],
        line: 'September to January 2027 will no longer count.',
      ),
      (
        name: 'paid for the month after, earlier',
        start: '2026-08-01',
        paidFor: IncomePaidFor.nextMonth,
        before: <String, int>{
          '2026-10': 80000, '2026-11': 80000, '2026-12': 85000, //
          '2027-01': 85000, '2027-02': 90000, '2027-03': 90000,
        },
        after: <String, int>{
          '2026-09': 80000, '2026-10': 80000, '2026-11': 80000, //
          '2026-12': 85000, '2027-01': 85000, '2027-02': 90000,
          '2027-03': 90000,
        },
        added: <String>['2026-09'],
        removed: <String>[],
        line: 'September will start to count at ₹80K.',
      ),
      (
        name: 'paid for the month after, later',
        start: '2026-10-01',
        paidFor: IncomePaidFor.nextMonth,
        before: <String, int>{
          '2026-10': 80000, '2026-11': 80000, '2026-12': 85000, //
          '2027-01': 85000, '2027-02': 90000, '2027-03': 90000,
        },
        after: <String, int>{
          '2026-11': 80000, '2026-12': 85000, '2027-01': 85000, //
          '2027-02': 90000, '2027-03': 90000,
        },
        added: <String>[],
        removed: <String>['2026-10'],
        line: 'October will no longer count.',
      ),
    ];

    for (final c in cases) {
      test('${c.name}: months before and after, Undo, two phones', () async {
        await withClock(Clock.fixed(_realNow), () async {
          final saba = await _Phone.open(_saba);
          final ancy = await _Phone.open(_ancy);
          addTearDown(saba.close);
          addTearDown(ancy.close);
          await _seedSalary(saba, paidFor: c.paidFor);
          await saba.deliverTo(ancy);
          saba.sent.clear();

          expect(await months(saba.db), c.before);
          final rowsBefore = await rows(saba.db);
          final amountsBefore = await saba.db.getIncomeAmounts(_id);

          final change = await preview(saba.db, c.start);
          expect(change.addedMonths, c.added);
          expect(change.removedMonths, c.removed);
          expect(
            formatIncomeStartChangeLine(change, referenceYear: 2026),
            c.line,
          );

          final res = await saba.income.editMonthlyIncome(
            id: _id,
            startsOn: c.start,
            nowOverride: _at(0),
          );
          expect((await saba.db.getIncome(_id))!.startsOn, c.start);
          expect(await months(saba.db), c.after);

          // Never rewrite a later dated row: every old row is unchanged.
          final amountsAfter = await saba.db.getIncomeAmounts(_id);
          for (final old in amountsBefore) {
            final now = amountsAfter
                .firstWhere((r) => r.effectiveFrom == old.effectiveFrom);
            expect(now.amount, old.amount);
            expect(now.updatedAt, old.updatedAt);
          }
          if (c.added.isNotEmpty) {
            expect(
              amountsAfter.map((r) => r.effectiveFrom),
              contains(c.start),
            );
          } else {
            expect(amountsAfter, hasLength(amountsBefore.length));
          }

          // Both phones read the same; a beta-2 phone gets only events and
          // keys it already knows.
          await saba.deliverTo(ancy);
          expect(await rows(ancy.db), await rows(saba.db));
          expect(await months(ancy.db), c.after);
          for (final e in saba.sent) {
            expect(_v22EventTypes, contains(e.type));
            if (e.type == 'income_updated') {
              expect(_v22UpdateKeys.containsAll(e.payload.keys), isTrue);
            }
          }

          // Undo gives every row back, on both phones.
          saba.sent.clear();
          await res.undo();
          expect(await rows(saba.db), rowsBefore);
          expect(await months(saba.db), c.before);
          await saba.deliverTo(ancy);
          expect(await rows(ancy.db), rowsBefore);
          expect(await months(ancy.db), c.before);
        });
      });
    }

    test('a later start removes the marks in the months it drops; Undo puts '
        'them back', () async {
      await withClock(Clock.fixed(_realNow), () async {
        final saba = await _Phone.open(_saba);
        final ancy = await _Phone.open(_ancy);
        addTearDown(saba.close);
        addTearDown(ancy.close);
        await _seedSalary(saba);
        await saba.income.markIncomeLanded(
          incomeId: _id,
          month: '2026-09',
          landedOn: '2026-09-26',
          amount: 79500,
          nowOverride: _at(-5),
        );
        await saba.income.markIncomeSkipped(
          incomeId: _id,
          month: '2026-10',
          nowOverride: _at(-4),
        );
        await saba.deliverTo(ancy);
        saba.sent.clear();
        final rowsBefore = await rows(saba.db);
        final monthsBefore = await months(saba.db);
        expect(monthsBefore['2026-09'], isNotNull);

        final change = await preview(saba.db, '2026-11-10');
        expect(change.receiptsToRemove.map((r) => r.month), <String>[
          '2026-09',
          '2026-10',
        ]);
        expect(
          formatIncomeStartMarksConfirmBody(
            change.receiptsToRemove,
            income: (await saba.db.getIncome(_id))!,
            referenceYear: 2026,
          ),
          'September and October have marks that will be removed with the '
          'month. You can undo right after.',
        );

        final res = await saba.income.editMonthlyIncome(
          id: _id,
          startsOn: '2026-11-10',
          nowOverride: _at(0),
        );
        expect(await saba.db.getIncomeReceipts(_id), isEmpty);
        final after = await months(saba.db);
        expect(after.containsKey('2026-09'), isFalse);
        expect(after.containsKey('2026-10'), isFalse);
        await saba.deliverTo(ancy);
        expect(await rows(ancy.db), await rows(saba.db));
        expect(await months(ancy.db), after);

        saba.sent.clear();
        await res.undo();
        expect(await rows(saba.db), rowsBefore);
        expect(await months(saba.db), monthsBefore);
        await saba.deliverTo(ancy);
        expect(await rows(ancy.db), rowsBefore);
      });
    });

    test('a start on or after the stop date is refused and writes nothing',
        () async {
      await withClock(Clock.fixed(_realNow), () async {
        final saba = await _Phone.open(_saba);
        addTearDown(saba.close);
        await _seedSalary(saba);
        await saba.income.stopIncome(
          id: _id,
          stoppedOn: '2027-01-01',
          nowOverride: _at(-1),
        );
        final before = await rows(saba.db);
        final sent = saba.sent.length;
        await expectLater(
          saba.income.editMonthlyIncome(
            id: _id,
            startsOn: '2027-01-01',
            nowOverride: _at(0),
          ),
          throwsA(isA<IncomeStartAfterStopException>()),
        );
        expect(await rows(saba.db), before);
        expect(saba.sent, hasLength(sent));
        expect(
          formatIncomeStartAfterStopLine(
            stoppedOn: '2027-01-01',
            referenceYear: 2026,
          ),
          'It stopped on 1 Jan 2027, so it has to start before that.',
        );
      });
    });

    test('the V3.11b check still holds against the new start', () async {
      await withClock(Clock.fixed(_realNow), () async {
        final saba = await _Phone.open(_saba);
        addTearDown(saba.close);
        await _seedSalary(saba);
        // Start 20 Nov with pay on the 1st: November would not count.
        await expectLater(
          saba.income.editMonthlyIncome(
            id: _id,
            startsOn: '2026-11-20',
            dayOfMonth: 1,
            nowOverride: _at(0),
          ),
          throwsA(isA<IncomeEditHidesMonthsException>()),
        );
        // The same start with pay on the 25th is fine.
        await saba.income.editMonthlyIncome(
          id: _id,
          startsOn: '2026-11-20',
          nowOverride: _at(0),
        );
        expect((await months(saba.db)).keys.first, '2026-11');
      });
    });

    test('month list wording', () {
      expect(formatIncomeMonthList(<String>['2026-05'], referenceYear: 2026), 'May');
      expect(
        formatIncomeMonthList(<String>['2026-05', '2026-06'], referenceYear: 2026),
        'May and June',
      );
      expect(
        formatIncomeMonthList(
          <String>['2025-11', '2025-12', '2026-01'],
          referenceYear: 2026,
        ),
        'November 2025 to January',
      );
    });
  });

  group('V3.11c Part 2: delete a monthly income completely', () {
    Future<(_Phone, _Phone)> twoPhones({
      IncomePaidFor paidFor = IncomePaidFor.nextMonth,
    }) async {
      final saba = await _Phone.open(_saba);
      final ancy = await _Phone.open(_ancy);
      addTearDown(saba.close);
      addTearDown(ancy.close);
      await _seedSalary(saba, paidFor: paidFor);
      await saba.income.markIncomeLanded(
        incomeId: _id,
        month: '2026-10',
        landedOn: '2026-10-25',
        amount: 80000,
        nowOverride: _at(-5),
      );
      await saba.deliverTo(ancy);
      saba.sent.clear();
      return (saba, ancy);
    }

    test('delete then Undo (raises, paid for the month after, a mark)',
        () async {
      await withClock(Clock.fixed(_realNow), () async {
        final (saba, ancy) = await twoPhones();
        final rowsBefore = await rows(saba.db);
        final monthsBefore = await months(saba.db);
        expect(monthsBefore['2026-11'], 80000);

        final res = await saba.income.deleteMonthlyIncome(
          id: _id,
          nowOverride: _at(0),
        );
        expect(await saba.db.getIncome(_id), isNull);
        expect(await saba.db.getIncomeAmounts(_id), isEmpty);
        expect(await saba.db.getIncomeReceipts(_id), isEmpty);
        expect(await saba.db.isTombstoned(incomeTombstoneId(_id)), isTrue);
        expect(await months(saba.db), isEmpty);
        expect(saba.sent.single.type, 'income_deleted');

        await saba.deliverTo(ancy);
        expect(await rows(ancy.db), 'none|0|0');
        // Past-month totals drop the amount on the other phone too.
        expect(await months(ancy.db), isEmpty);

        saba.sent.clear();
        await res.undo();
        expect(await rows(saba.db), rowsBefore);
        expect(await months(saba.db), monthsBefore);
        expect(await saba.db.isTombstoned(incomeTombstoneId(_id)), isFalse);
        // The restore wins over the tombstone it replaced on the other phone.
        await saba.deliverTo(ancy);
        expect(await rows(ancy.db), rowsBefore);
        expect(await months(ancy.db), monthsBefore);
      });
    });

    test('a stale edit from the other phone after the delete is ignored',
        () async {
      await withClock(Clock.fixed(_realNow), () async {
        final (saba, ancy) = await twoPhones();
        // Ancy edits first (older stamp), then Saba deletes.
        await ancy.income.editMonthlyIncome(
          id: _id,
          name: 'Pay',
          nowOverride: _at(1),
        );
        await saba.income.deleteMonthlyIncome(id: _id, nowOverride: _at(2));
        await ancy.deliverTo(saba);
        await saba.deliverTo(ancy);
        expect(await rows(saba.db), 'none|0|0');
        expect(await rows(ancy.db), 'none|0|0');
      });
    });

    test('a newer edit made before the delete arrived still loses (the '
        'tombstone wins on both phones)', () async {
      await withClock(Clock.fixed(_realNow), () async {
        final (saba, ancy) = await twoPhones();
        await saba.income.deleteMonthlyIncome(id: _id, nowOverride: _at(1));
        await ancy.income.editMonthlyIncome(
          id: _id,
          name: 'Pay',
          dayOfMonth: 26,
          nowOverride: _at(2),
        );
        await ancy.income.markIncomeLanded(
          incomeId: _id,
          month: '2026-11',
          nowOverride: _at(3),
        );
        await ancy.deliverTo(saba);
        await saba.deliverTo(ancy);
        expect(await rows(saba.db), 'none|0|0');
        expect(await rows(ancy.db), 'none|0|0');
        expect(await months(saba.db), isEmpty);
        expect(await months(ancy.db), isEmpty);
      });
    });

    test('a delete on both phones at once', () async {
      await withClock(Clock.fixed(_realNow), () async {
        final (saba, ancy) = await twoPhones();
        await saba.income.deleteMonthlyIncome(id: _id, nowOverride: _at(1));
        await ancy.income.deleteMonthlyIncome(id: _id, nowOverride: _at(1));
        await saba.deliverTo(ancy);
        await ancy.deliverTo(saba);
        for (final p in <_Phone>[saba, ancy]) {
          expect(await rows(p.db), 'none|0|0');
          expect(await p.db.isTombstoned(incomeTombstoneId(_id)), isTrue);
        }
      });
    });

    test('totals in the months it counted in, before and after', () async {
      await withClock(Clock.fixed(_realNow), () async {
        final (saba, _) = await twoPhones(paidFor: IncomePaidFor.sameMonth);
        // A second income stays.
        await saba.income.addMonthlyIncome(
          id: 'inc_rent',
          name: 'Rent',
          category: 'Rent received',
          amount: 20000,
          dayOfMonth: 5,
          startsOn: '2026-10-01',
          nowOverride: _at(-1),
        );
        final before = await months(saba.db);
        expect(before['2026-09'], 80000);
        expect(before['2026-10'], 100000);
        expect(before['2026-12'], 105000);
        await saba.income.deleteMonthlyIncome(id: _id, nowOverride: _at(0));
        final after = await months(saba.db);
        expect(after.containsKey('2026-09'), isFalse);
        expect(after['2026-10'], 20000);
        expect(after['2026-12'], 20000);
      });
    });

    test('a goal it fed is not deleted; Undo restores the link', () async {
      await withClock(Clock.fixed(_realNow), () async {
        final (saba, ancy) = await twoPhones();
        await saba.db.into(saba.db.localSavingGoals).insert(
              LocalSavingGoalsCompanion.insert(
                id: 'goal_home',
                homeId: _home,
                name: 'Home',
                targetAmount: 500000,
                startedOn: '2026-09-01',
                createdAt: _today,
                createdBy: _saba,
                updatedAt: _today,
              ),
            );
        await (saba.db.update(saba.db.localIncomes)
              ..where((t) => t.id.equals(_id)))
            .write(const LocalIncomesCompanion(goalRef: Value('goal_home')));
        final rowsBefore = await rows(saba.db);

        final res = await saba.income.deleteMonthlyIncome(
          id: _id,
          nowOverride: _at(0),
        );
        expect(await saba.db.getIncome(_id), isNull);
        final goals = await saba.db.select(saba.db.localSavingGoals).get();
        expect(goals.single.id, 'goal_home');

        await res.undo();
        expect(await rows(saba.db), rowsBefore);
        expect((await saba.db.getIncome(_id))!.goalRef, 'goal_home');
        await saba.deliverTo(ancy);
        expect((await ancy.db.getIncome(_id))!.goalRef, 'goal_home');
      });
    });

    test('a v22 phone receives the delete as an income_deleted it knows',
        () async {
      await withClock(Clock.fixed(_realNow), () async {
        final (saba, ancy) = await twoPhones();
        await saba.income.deleteMonthlyIncome(id: _id, nowOverride: _at(0));
        final e = saba.sent.single;
        expect(e.type, 'income_deleted');
        expect(
          e.payload.keys.toSet(),
          <String>{'id', 'home_id', 'deleted_at', 'updated_by'},
        );
        await saba.deliverTo(ancy);
        expect(await rows(ancy.db), 'none|0|0');
        expect(await ancy.db.isTombstoned(incomeTombstoneId(_id)), isTrue);
      });
    });

    test('deleteMonthlyIncome refuses a one-time income', () async {
      await withClock(Clock.fixed(_realNow), () async {
        final saba = await _Phone.open(_saba);
        addTearDown(saba.close);
        await saba.income.addOneTimeIncome(
          id: 'one',
          amount: 5000,
          receivedOn: '2026-12-01',
          nowOverride: _at(0),
        );
        await expectLater(
          saba.income.deleteMonthlyIncome(id: 'one'),
          throwsStateError,
        );
      });
    });

    test('wording', () {
      final salary = LocalIncome(
        id: 'x',
        homeId: _home,
        name: 'Studio Nine pay',
        kind: 'monthly',
        category: 'Salary',
        source: '',
        whoUserId: _saba,
        markedHow: 'auto',
        visibility: 'amount',
        createdAt: _today,
        createdBy: _saba,
        updatedAt: _today,
        updatedBy: _saba,
      );
      expect(incomeDeleteNoun(salary), 'salary');
      expect(
        incomeDeleteNoun(salary.copyWith(category: 'Rent received')),
        'income',
      );
      expect(
        formatDeleteMonthlyIncomeBody(salary),
        'Studio Nine pay and all its past records go from Money, reports and '
        'both phones. The months it counted in will change. You can undo '
        'right after.',
      );
    });
  });
}
