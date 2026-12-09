// V3.16j item 1: Skip, end to end.
//
// A bill, a subscription, a loan EMI, a savings put-in and a salary, each
// skipped for this month and for a past (missed) month, then undone. For
// every case the whole household is read through the same maths the
// screens use (Bills' Left card, Money's bills / loans / savings / income,
// Home's bills card, loan-free widget and missed stack, the commitment and
// saving reminders, Loans' left to pay and loan-free date, the paid counts,
// the savings totals and the income totals) before, after the skip and after
// Undo:
// - after the skip, exactly the figures the PROPOSED rules move change, and
//   no other;
// - after Undo, every figure is back exactly where it was.
// Two phones (Saba's and Ancy's, two viewer ids, the outbox relayed both
// ways): the phone that did not skip reads the same figures. Last, the
// skipped item comes back at its next due date and not before.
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
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/savings/v3_savings.dart';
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

class _Partner extends PartnerProfileNotifier {
  final PartnerProfileState _p;
  _Partner(this._p);

  @override
  PartnerProfileState build() => _p;
}

const _saba = 'user_saba';
const _ancy = 'user_ancy';

/// Wed 21 Oct 2026, the phase's Today.
final _now = DateTime(2026, 10, 21, 10);
const _oct = '2026-10';
const _sep = '2026-09';

// -----------------------------------------------------------------------------
// Two phones.
// -----------------------------------------------------------------------------

class _Phone {
  final String userId;
  final AppDatabase db;
  final ProviderContainer c;
  final LocalStateStoreImpl store;

  /// Outbox rows already relayed to the other phone.
  final Set<String> relayed = <String>{};

  _Phone(this.userId, this.db, this.c, this.store);

  CommitmentsController get commitments =>
      c.read(commitmentsControllerProvider);
  SavingsRepository get savings => c.read(savingsRepositoryProvider);
  IncomeController get income => c.read(incomeControllerProvider);
}

Future<AppDatabase> _db() async {
  final db = AppDatabase(NativeDatabase.memory());
  await db
      .into(db.localHomes)
      .insert(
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

Future<_Phone> _phone(
  String userId,
  HomeKeyStore keys,
  SodiumCryptoService crypto,
) async {
  final db = await _db();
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
  final other = userId == _saba ? _ancy : _saba;
  final c = ProviderContainer(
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
      partnerProfileProvider.overrideWith(
        () => _Partner(PartnerProfileState(userId: other, displayName: 'P')),
      ),
    ],
  );
  return _Phone(userId, db, c, stateStore);
}

/// Relays [from]'s new outbox events to [to], the way the server would.
Future<void> _relay(
  _Phone from,
  _Phone to,
  HomeKeyStore keys,
  SodiumCryptoService crypto,
) async {
  final homeKey = (await keys.getKey('home_1'))!;
  final outbox = await (from.db.select(
    from.db.localOutboxEvents,
  )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();
  for (final row in outbox) {
    if (!from.relayed.add(row.id)) continue;
    final plain = await crypto.decrypt(
      payload: crypto.deserializeFromTransportString(row.encryptedPayload),
      homeKey: homeKey,
    );
    await to.store.applyEvent(
      eventId: row.id,
      homeId: row.homeId,
      eventType: row.eventType,
      payload: jsonDecode(plain) as Map<String, dynamic>,
      timestamp: row.createdAt,
      authorId: row.actorId,
    );
  }
}

// -----------------------------------------------------------------------------
// The household (Saba's phone writes it; Ancy's gets it by the relay).
// -----------------------------------------------------------------------------
//
// This month (due later in October, nothing missed):
//   cook      bill          ₹7,500   on the 25th
//   netflix   subscription  ₹649     on the 26th
//   wedding   bank loan     ₹25,201  on the 25th, 14 of 48 paid, ends Jul ’29
//   gold      SIP           ₹4,000   on the 25th, Aug and Sep put in
//   sal       Saba's salary ₹3,20,000 on the 1st
// A past month (September, missed, never marked):
//   laundry   bill          ₹1,500   on the 20th, next due 20 Sep
//   spotify   subscription  ₹119     on the 12th, next due 12 Sep
//   car       bank loan     ₹18,400  on the 15th, 9 of 60 paid, next 15 Sep
//   mf        SIP           ₹2,000   on the 10th, Sep missed, Oct put in
//   asal      Ancy's salary ₹1,90,000 on the 1st (skipped for September)
// Every commitment is paid by both, so both phones see it on the missed stack
// and get its reminders.

Future<void> _household(_Phone p) async {
  final ctrl = p.commitments;
  final sep1 = DateTime(2026, 9, 1);
  final oct1 = DateTime(2026, 10, 1);
  Future<void> bill(
    String id,
    String name,
    double amount,
    DateTime next,
    CommitmentKind kind,
    DateTime createdOn,
  ) => ctrl.addCommitment(
    id: id,
    kind: kind,
    name: name,
    amount: amount,
    dueDay: next.day,
    nextBillingDate: next,
    category: 'Home',
    whoPays: CommitmentWhoPays.both,
    nowOverride: createdOn,
  );
  await bill(
    'cook',
    'Cook',
    7500,
    DateTime(2026, 10, 25),
    CommitmentKind.bill,
    oct1,
  );
  await bill(
    'netflix',
    'Netflix',
    649,
    DateTime(2026, 10, 26),
    CommitmentKind.subscription,
    oct1,
  );
  await bill(
    'laundry',
    'Laundry',
    1500,
    DateTime(2026, 9, 20),
    CommitmentKind.bill,
    sep1,
  );
  await bill(
    'spotify',
    'Spotify',
    119,
    DateTime(2026, 9, 12),
    CommitmentKind.subscription,
    sep1,
  );

  await ctrl.addLoan(
    id: 'wedding',
    name: 'Wedding loan',
    loanType: CommitmentLoanType.bank,
    lender: 'Cred',
    amount: 25201,
    dueDay: 25,
    nextBillingDate: DateTime(2026, 10, 25),
    whoPays: CommitmentWhoPays.both,
    totalInstallments: 48,
    paidInstallments: 14,
    firstEmiMonth: '2025-08',
    nowOverride: oct1,
  );
  await ctrl.addLoan(
    id: 'car',
    name: 'Car loan',
    loanType: CommitmentLoanType.bank,
    lender: 'HDFC',
    amount: 18400,
    dueDay: 15,
    nextBillingDate: DateTime(2026, 9, 15),
    whoPays: CommitmentWhoPays.both,
    totalInstallments: 60,
    paidInstallments: 9,
    firstEmiMonth: '2025-12',
    nowOverride: sep1,
  );

  final s = p.savings;
  await s.addSip(
    subscriptionId: 'gold',
    name: 'Gold SIP',
    kindKey: 'gold',
    amount: 4000,
    dueDay: 25,
    howItGoesIn: SavingHowItGoesIn.byYou,
    whoPutsIn: SavingPutInBy.both,
    startsOn: '2026-08-25',
    nowOverride: DateTime(2026, 8, 1),
  );
  await s.recordSipInstalmentPutIn(
    subscriptionId: 'gold',
    dueOn: '2026-08-25',
    paidOn: '2026-08-25',
    nowOverride: DateTime(2026, 8, 25, 9),
  );
  await s.recordSipInstalmentPutIn(
    subscriptionId: 'gold',
    dueOn: '2026-09-25',
    paidOn: '2026-09-25',
    nowOverride: DateTime(2026, 9, 25, 9),
  );
  await s.addSip(
    subscriptionId: 'mf',
    name: 'Index fund',
    kindKey: 'mutual_funds',
    amount: 2000,
    dueDay: 10,
    howItGoesIn: SavingHowItGoesIn.byYou,
    whoPutsIn: SavingPutInBy.both,
    startsOn: '2026-09-10',
    nowOverride: DateTime(2026, 9, 1),
  );
  await s.recordSipInstalmentPutIn(
    subscriptionId: 'mf',
    dueOn: '2026-10-10',
    paidOn: '2026-10-10',
    nowOverride: DateTime(2026, 10, 10, 9),
  );

  final inc = p.income;
  await inc.addMonthlyIncome(
    id: 'sal',
    name: 'Salary',
    whoUserId: _saba,
    amount: 320000,
    dayOfMonth: 1,
    startsOn: '2026-06-01',
    nowOverride: DateTime(2026, 6, 1),
  );
  await inc.addMonthlyIncome(
    id: 'asal',
    name: 'Salary',
    whoUserId: _ancy,
    amount: 190000,
    dayOfMonth: 1,
    startsOn: '2026-06-01',
    nowOverride: DateTime(2026, 6, 1),
  );
}

// -----------------------------------------------------------------------------
// Every figure, read the way the screens read it.
// -----------------------------------------------------------------------------

typedef _Snap = Map<String, String>;

String _ids(Iterable<String> ids) => (ids.toList()..sort()).join(', ');

Future<_Snap> _snap(AppDatabase db, {DateTime? now}) async {
  final at = now ?? _now;
  final month = formatCommitmentMonthKey(at);
  final subs = await db.select(db.localSubscriptions).get();
  final pays = await db.select(db.localCommitmentPayments).get();
  final plans = await db.select(db.localSavingPlans).get();
  final kinds = await db.select(db.localSavingKinds).get();
  final goals = await db.select(db.localSavingGoals).get();
  final entries = await db.select(db.localSavingEntries).get();
  final values = await db.select(db.localSavingValues).get();
  final incomes = await db.select(db.localIncomes).get();
  final amounts = await db.select(db.localIncomeAmounts).get();
  final receipts = await db.select(db.localIncomeReceipts).get();

  final out = <String, String>{};

  // Next due dates.
  for (final s in subs) {
    out['next.${s.id}'] = formatCommitmentDateKey(s.nextBillingDate.toLocal());
  }

  // Bills page: Left in <Month>, paid / to go counts, the Skipped list.
  for (final m in [month, _sep]) {
    final b = computeBillsOverview(
      subscriptions: subs,
      payments: pays,
      month: m,
      now: at,
      homeCreatorId: _saba,
    );
    out['bills.$m.left'] = '${b.leftThisMonth}';
    out['bills.$m.total'] = '${b.totalThisMonth}';
    out['bills.$m.paidSoFar'] = '${b.paidSoFarThisMonth}';
    out['bills.$m.toGo'] = '${b.toGoCount}';
    out['bills.$m.paid'] = '${b.paidCount}';
    out['bills.$m.scheduled'] = '${b.scheduledCount}';
    out['bills.$m.skipped'] = _ids(
      b.skippedItems.map((i) => i.subscription.id),
    );
    out['bills.$m.skippedTotal'] = '${b.skippedTotal}';

    // Money's Bills row.
    final mb = V3CommitmentsBillsSource(
      subscriptions: subs,
      payments: pays,
      homeCreatorId: _saba,
    ).billsForMonth(month: m, now: at);
    out['money.bills.$m.total'] = '${mb.total}';
    out['money.bills.$m.left'] = '${mb.left}';
    out['money.bills.$m.count'] = '${mb.billCount}';
  }

  // Home's bills card.
  final hb = computeV3HomeBillsFromV17(
    subscriptions: subs,
    payments: pays,
    now: at,
    homeCreatorId: _saba,
  );
  out['home.bills.state'] = hb.state.name;
  out['home.bills.left'] = '${hb.leftAmount}';
  out['home.bills.total'] = '${hb.totalMonthAmount}';
  out['home.bills.next'] = '${hb.nextCommitment?.id}';
  out['home.bills.count'] = '${hb.upcomingBillCount}';

  // Loans: left to pay, loan-free date, paid EMIs, missed, the Skipped list.
  final lo = computeLoansOverview(
    subscriptions: subs,
    payments: pays,
    now: at,
    homeCreatorId: _saba,
  );
  out['loans.leftToPay'] = '${lo.leftToPay}';
  out['loans.paidSoFar'] = '${lo.paidSoFar}';
  out['loans.monthlyEmis'] = '${lo.monthlyEmis}';
  out['loans.loanFree'] = '${lo.loanFreeMonth}';
  out['loans.missed'] = '${lo.missedLoanCount}';
  out['loans.skipped'] = _ids(
    lo.skippedItems.map((i) => i.loan.subscription.id),
  );
  out['loans.skippedTotal'] = '${lo.skippedTotal}';
  out['loans.dueThisMonth'] = _ids([
    for (final g in lo.comingUpGroups)
      for (final l in g.loans) l.subscription.id,
  ]);
  for (final l in lo.runningLoans) {
    final id = l.subscription.id;
    out['loan.$id.paid'] = '${l.paidInstallments}';
    out['loan.$id.left'] = '${l.leftInstallments}';
    out['loan.$id.leftToPay'] = '${l.leftToPay}';
    out['loan.$id.end'] = l.endMonth;
  }

  // Money's Loan-free in, and Home's loan-free widget.
  final ml = V3CommitmentsLoansSource(
    subscriptions: subs,
    payments: pays,
    homeCreatorId: _saba,
  ).loansForMonth(month: month, now: at);
  out['money.loans.loanFree'] = '${ml.loanFreeDate}';
  out['money.loans.emisLeft'] = '${ml.emisLeft}';
  out['money.loans.emis'] = '${ml.emisPerMonth}';
  out['money.loans.remaining'] = '${ml.remainingBalance}';
  final hl = computeV3HomeLoanFreeFromV17(
    subscriptions: subs,
    payments: pays,
    now: at,
    homeCreatorId: _saba,
  );
  out['home.loanFree.last'] = '${hl?.lastInstalmentMonth}';
  out['home.loanFree.remaining'] = '${hl?.remainingAmount}';

  // Savings.
  final sips = resolveAllSavingSips(
    subscriptions: subs,
    plans: plans,
    kindRows: kinds,
    homeCreatorId: _saba,
  );
  final coming = computeComingUpSummary(
    sips: sips,
    payments: pays,
    entries: entries,
    goals: goals,
    kindRows: kinds,
    now: at,
  );
  out['savings.thisMonthOpen'] = '${coming.thisMonthOpenTotalPaise}';
  out['savings.thisMonth'] = _ids(
    coming.thisMonthItems.map(
      (i) =>
          '${i.sip.subscriptionId}|${i.dueOn}|'
          '${i.isPutIn
              ? 'in'
              : i.isSkipped
              ? 'skipped'
              : i.isMissed
              ? 'missed'
              : 'open'}',
    ),
  );
  final missedSavings = computeMissedSavingItems(
    sips: sips,
    payments: pays,
    entries: entries,
    goals: goals,
    now: at,
  );
  out['savings.missed'] = _ids(
    missedSavings.map((i) => '${i.sip.subscriptionId}|${i.dueOn}'),
  );

  // Income (Money's income, Income's Skipped list).
  final figs = <String, MonthIncomeFigures>{};
  for (final m in {month, _oct, _sep}) {
    final f = computeMonthIncomeFigures(
      month: m,
      today: at,
      incomes: incomes,
      amounts: amounts,
      receipts: receipts,
      currentUserId: _saba,
      partnerUserId: _ancy,
    );
    figs[m] = f;
    out['income.$m.total'] = '${f.incomeThisMonth}';
    out['income.$m.regular'] = '${f.regularPay}';
    out['income.$m.skipped'] = _ids(f.skippedItems.map((i) => i.income.id));
  }

  // Money's savings figures, fed the way the provider feeds them.
  final moneyBills = V3CommitmentsBillsSource(
    subscriptions: subs,
    payments: pays,
    homeCreatorId: _saba,
  ).billsForMonth(month: month, now: at);
  final ms = computeMoneyPageSavingsFigures(
    month: month,
    now: at,
    sips: sips,
    payments: pays,
    goals: goals,
    kindRows: kinds,
    entries: entries,
    values: values,
    regularPay: figs[month]!.regularPay,
    bills: moneyBills.total,
    loans: ml.emisPerMonth,
  );
  out['money.savings.saved'] = '${ms.savedThisMonthPaise}';
  out['money.savings.savedSoFar'] = '${ms.savedSoFarPutInPaise}';
  out['money.savings.wherePayGoes'] = '${ms.wherePayGoesSavingsPaise}';
  out['money.savings.share'] = '${ms.wherePayGoesSharePct}';

  // Per phone: Home's missed stack and the reminders it schedules.
  for (final (who, role) in [
    ('saba', CommitmentWhoPays.you),
    ('ancy', CommitmentWhoPays.ancy),
  ]) {
    final due = evaluateCommitmentsDueAndMissed(
      subscriptions: subs,
      payments: pays,
      now: at,
      viewerRole: role,
      onlyMissedWhenPayableByViewer: true,
      homeCreatorId: _saba,
    );
    out['$who.stack'] = buildV3MissedStackItems(
      missedCommitments: due.missedItems,
      missedSavings: missedSavings,
    ).map((i) => i.id).join(', ');
    out['$who.dueToday'] = _ids(
      due.dueTodayItems.map((i) => '${i.subscription.id}|${i.dueOn}'),
    );
    out['$who.reminders'] = _ids(
      evaluateCommitmentRemindersForViewer(
        subscriptions: subs,
        payments: pays,
        now: at,
        viewerRole: role,
        homeCreatorId: _saba,
      ).map((p) => '${p.subscription.id}|${p.dueOn}|${p.reminderKind.name}'),
    );
    out['$who.savingReminders'] = _ids(
      evaluateSavingRemindersForViewer(
        sips: sips,
        payments: pays,
        entries: entries,
        goals: goals,
        now: at,
        viewerRole: role,
      ).map((p) => '${p.subscriptionId}|${p.dueOn}|${p.kind.name}'),
    );
  }
  return out;
}

/// The keys whose value differs, with before → after.
Map<String, String> _diff(_Snap a, _Snap b) => {
  for (final k in {...a.keys, ...b.keys})
    if (a[k] != b[k]) k: '${a[k]} → ${b[k]}',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HomeKeyStore keys;
  late SodiumCryptoService crypto;
  late _Phone saba;
  late _Phone ancy;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    keys = HomeKeyStore();
    crypto = SodiumCryptoService();
    await keys.saveKey('home_1', crypto.generateHomeKey());
    saba = await _phone(_saba, keys, crypto);
    ancy = await _phone(_ancy, keys, crypto);
    await _household(saba);
    await _relay(saba, ancy, keys, crypto);
  });

  tearDown(() async {
    saba.c.dispose();
    ancy.c.dispose();
    await saba.db.close();
    await ancy.db.close();
  });

  Future<void> sync() async {
    await _relay(saba, ancy, keys, crypto);
    await _relay(ancy, saba, keys, crypto);
  }

  test('the household reads the same on both phones before anything is '
      'skipped', () async {
    final s = await _snap(saba.db);
    expect(_diff(s, await _snap(ancy.db)), isEmpty);
    // The starting figures every case below moves from and back to.
    expect(s['bills.$_oct.left'], '9768.0');
    expect(s['bills.$_sep.left'], '1619.0');
    expect(s['loans.loanFree'], '2030-12');
    expect(s['loans.leftToPay'], '1795234.0');
    expect(s['savings.missed'], 'mf|2026-09-10');
    expect(s['income.$_oct.total'], '510000.0');
    expect(
      s['saba.stack'],
      'car|2026-09-15, mf|2026-09-10, spotify|2026-09-12, laundry|2026-09-20',
    );
    expect(s['ancy.stack'], s['saba.stack']);
  });

  for (final c in _cases) {
    for (final listUndo in [false, if (c.listUndo != null) true]) {
      final how = listUndo ? 'the Skipped list Undo' : 'the toast Undo';
      final phone = c.bySaba ? "Saba's" : "Ancy's";
      test(
        '${c.name}: skipped on $phone phone, only the rule\'s figures '
        'move, the other phone agrees; $how puts every figure back',
        () async {
          final p = c.bySaba ? saba : ancy;
          final before = await _snap(p.db);

          final toastUndo = await c.skip(p);
          await sync();
          final after = await _snap(p.db);
          final want = c.expect(before);
          final got = _diff(before, after);
          expect(got.keys.toSet(), want.keys.toSet(), reason: '$got');
          for (final e in want.entries) {
            expect(after[e.key], e.value, reason: e.key);
          }
          // The other phone reads exactly the same.
          final o = c.bySaba ? ancy : saba;
          expect(_diff(after, await _snap(o.db)), isEmpty);

          if (listUndo) {
            await c.listUndo!(p);
          } else {
            await toastUndo();
          }
          await sync();
          expect(_diff(before, await _snap(saba.db)), isEmpty);
          expect(_diff(before, await _snap(ancy.db)), isEmpty);
        },
      );
    }

    test('${c.name}: comes back at its next due date and not before', () async {
      final p = c.bySaba ? saba : ancy;
      await c.skip(p);
      await sync();
      for (final db in [saba.db, ancy.db]) {
        await c.comesBack(db);
      }
    });
  }
}

/// [s] with [from] swapped for [to] (sorted lists stay sorted for the ids
/// used here).
String _swap(String? s, String from, String to) {
  final parts = s!.split(', ').map((x) => x.replaceAll(from, to)).toList()
    ..sort();
  return parts.join(', ');
}

String _drop(String? s, String prefix) =>
    s!.split(', ').where((x) => !x.startsWith(prefix)).join(', ');

typedef _Undo = Future<void> Function();

class _Case {
  final String name;
  final bool bySaba;
  final Future<_Undo> Function(_Phone p) skip;

  /// The Skipped list's Undo (after the toast is gone), if the kind has one.
  final Future<void> Function(_Phone p)? listUndo;

  /// Every figure the rule moves, with its value after the skip.
  final Map<String, String> Function(_Snap before) expect;

  /// Reads one phone at clocks around the next due date.
  final Future<void> Function(AppDatabase db) comesBack;

  const _Case(
    this.name,
    this.bySaba, {
    required this.skip,
    this.listUndo,
    required this.expect,
    required this.comesBack,
  });
}

Future<_Undo> _skipCommitment(_Phone p, String id, String dueOn) async {
  final r = await p.commitments.skipCommitmentMonth(
    id: id,
    dueOn: dueOn,
    nowOverride: _now,
  );
  return r.undo;
}

Future<void> Function(_Phone p) _undoCommitment(String id, String dueOn) =>
    (p) => p.commitments.undoSkipCommitmentMonth(
      id: id,
      dueOn: dueOn,
      nowOverride: _now.add(const Duration(minutes: 5)),
    );

/// A bill, subscription or EMI next due on [next]: the day before, it is not
/// due, not on the missed stack and the skipped month never comes back; on
/// [next] it is due today; the day after, it is on both phones' stacks.
Future<void> Function(AppDatabase db) _commitmentBack(
  String id,
  String skipped,
  DateTime next,
) => (db) async {
  final nextKey = formatCommitmentDateKey(next);
  final dayBefore = await _snap(
    db,
    now: next.subtract(const Duration(days: 1)),
  );
  final onDay = await _snap(db, now: next);
  final dayAfter = await _snap(db, now: next.add(const Duration(days: 1)));
  for (final who in ['saba', 'ancy']) {
    expect(dayBefore['$who.dueToday'], isNot(contains('$id|')));
    expect(dayBefore['$who.stack'], isNot(contains('$id|$nextKey')));
    expect(dayBefore['$who.stack'], isNot(contains('$id|$skipped')));
    expect(onDay['$who.dueToday'], contains('$id|$nextKey'));
    expect(dayAfter['$who.stack'], contains('$id|$nextKey'));
    expect(dayAfter['$who.stack'], isNot(contains('$id|$skipped')));
  }
  expect(dayBefore['next.$id'], nextKey);
};

/// A SIP next due on [next]: not missed the day before, open in its month,
/// missed the day after; the skipped instalment is never missed.
Future<void> Function(AppDatabase db) _sipBack(
  String id,
  String skipped,
  DateTime next,
) => (db) async {
  final nextKey = formatCommitmentDateKey(next);
  final dayBefore = await _snap(
    db,
    now: next.subtract(const Duration(days: 1)),
  );
  final dayAfter = await _snap(db, now: next.add(const Duration(days: 1)));
  expect(dayBefore['savings.missed'], isNot(contains('$id|')));
  expect(dayBefore['savings.thisMonth'], contains('$id|$nextKey|open'));
  expect(dayAfter['savings.missed'], contains('$id|$nextKey'));
  expect(dayAfter['savings.missed'], isNot(contains('$id|$skipped')));
  for (final who in ['saba', 'ancy']) {
    expect(dayBefore['$who.stack'], isNot(contains('$id|')));
    expect(dayAfter['$who.stack'], contains('$id|$nextKey'));
  }
};

final _cases = <_Case>[
  _Case(
    'a bill, this month',
    true,
    skip: (p) => _skipCommitment(p, 'cook', '2026-10-25'),
    listUndo: _undoCommitment('cook', '2026-10-25'),
    expect: (b) => {
      'next.cook': '2026-11-25',
      // Bills' Left, Money's Bills, Home's bills card: ₹7,500 less.
      'bills.$_oct.left': '2268.0',
      'bills.$_oct.total': '2268.0',
      'bills.$_oct.toGo': '3',
      'bills.$_oct.scheduled': '3',
      'bills.$_oct.skipped': 'cook',
      'bills.$_oct.skippedTotal': '7500.0',
      'money.bills.$_oct.total': '2268.0',
      'money.bills.$_oct.left': '2268.0',
      'home.bills.left': '2268.0',
      'home.bills.total': '2268.0',
      // No reminder for 25 Oct; November's comes instead.
      for (final who in ['saba', 'ancy'])
        '$who.reminders': _swap(
          b['$who.reminders'],
          'cook|2026-10-25',
          'cook|2026-11-25',
        ),
    },
    comesBack: _commitmentBack('cook', '2026-10-25', DateTime(2026, 11, 25)),
  ),
  _Case(
    'a bill, a past (missed) month',
    false,
    skip: (p) => _skipCommitment(p, 'laundry', '2026-09-20'),
    listUndo: _undoCommitment('laundry', '2026-09-20'),
    expect: (b) => {
      'next.laundry': '2026-10-20',
      'bills.$_sep.left': '119.0',
      'bills.$_sep.total': '119.0',
      'bills.$_sep.toGo': '1',
      'bills.$_sep.scheduled': '1',
      'bills.$_sep.skipped': 'laundry',
      'bills.$_sep.skippedTotal': '1500.0',
      'money.bills.$_sep.total': '119.0',
      // September leaves the stack; October's 20th (also unpaid) is next.
      for (final who in ['saba', 'ancy'])
        '$who.stack':
            'car|2026-09-15, mf|2026-09-10, spotify|2026-09-12, laundry|2026-10-20',
    },
    comesBack: _commitmentBack('laundry', '2026-09-20', DateTime(2026, 10, 20)),
  ),
  _Case(
    'a subscription, this month',
    true,
    skip: (p) => _skipCommitment(p, 'netflix', '2026-10-26'),
    listUndo: _undoCommitment('netflix', '2026-10-26'),
    expect: (b) => {
      'next.netflix': '2026-11-26',
      'bills.$_oct.left': '9119.0',
      'bills.$_oct.total': '9119.0',
      'bills.$_oct.toGo': '3',
      'bills.$_oct.scheduled': '3',
      'bills.$_oct.skipped': 'netflix',
      'bills.$_oct.skippedTotal': '649.0',
      'money.bills.$_oct.total': '9119.0',
      'money.bills.$_oct.left': '9119.0',
      'home.bills.left': '9119.0',
      'home.bills.total': '9119.0',
      for (final who in ['saba', 'ancy'])
        '$who.reminders': _swap(
          b['$who.reminders'],
          'netflix|2026-10-26',
          'netflix|2026-11-26',
        ),
    },
    comesBack: _commitmentBack('netflix', '2026-10-26', DateTime(2026, 11, 26)),
  ),
  _Case(
    'a subscription, a past (missed) month',
    false,
    skip: (p) => _skipCommitment(p, 'spotify', '2026-09-12'),
    listUndo: _undoCommitment('spotify', '2026-09-12'),
    expect: (b) => {
      'next.spotify': '2026-10-12',
      'bills.$_sep.left': '1500.0',
      'bills.$_sep.total': '1500.0',
      'bills.$_sep.toGo': '1',
      'bills.$_sep.scheduled': '1',
      'bills.$_sep.skipped': 'spotify',
      'bills.$_sep.skippedTotal': '119.0',
      'money.bills.$_sep.total': '1500.0',
      for (final who in ['saba', 'ancy'])
        '$who.stack':
            'car|2026-09-15, mf|2026-09-10, laundry|2026-09-20, spotify|2026-10-12',
    },
    comesBack: _commitmentBack('spotify', '2026-09-12', DateTime(2026, 10, 12)),
  ),
  _Case(
    'a loan EMI, this month',
    true,
    skip: (p) => _skipCommitment(p, 'wedding', '2026-10-25'),
    listUndo: _undoCommitment('wedding', '2026-10-25'),
    // Balance, paid EMIs and left to pay stay; the EMI leaves this month;
    // its last EMI moves out a month (the car still ends last, so the
    // household's loan-free date stays).
    expect: (b) => {
      'next.wedding': '2026-11-25',
      'loans.skipped': 'wedding',
      'loans.skippedTotal': '25201.0',
      'loans.dueThisMonth': '',
      'loan.wedding.end': '2029-08',
      for (final who in ['saba', 'ancy'])
        '$who.reminders': _swap(
          b['$who.reminders'],
          'wedding|2026-10-25',
          'wedding|2026-11-25',
        ),
    },
    comesBack: _commitmentBack('wedding', '2026-10-25', DateTime(2026, 11, 25)),
  ),
  _Case(
    'a loan EMI, a past (missed) month',
    false,
    skip: (p) => _skipCommitment(p, 'car', '2026-09-15'),
    listUndo: _undoCommitment('car', '2026-09-15'),
    // The car ends last, so Loans', Money's and Home's loan-free date all
    // move out a month. October's EMI (also unpaid) is now the missed one.
    expect: (b) => {
      'next.car': '2026-10-15',
      'loan.car.end': '2030-12',
      'loans.loanFree': '2031-01',
      'money.loans.loanFree': '${DateTime(2031)}',
      'home.loanFree.last': '${DateTime(2031)}',
      for (final who in ['saba', 'ancy'])
        '$who.stack':
            'car|2026-10-15, mf|2026-09-10, spotify|2026-09-12, laundry|2026-09-20',
    },
    comesBack: _commitmentBack('car', '2026-09-15', DateTime(2026, 10, 15)),
  ),
  _Case(
    'a savings put-in, this month',
    true,
    skip: (p) async {
      final r = await p.savings.recordSipInstalmentSkipped(
        subscriptionId: 'gold',
        dueOn: '2026-10-25',
        nowOverride: _now,
      );
      return r.undo;
    },
    // Nothing is put in and nothing is invented: October's ₹4,000 leaves
    // Coming up, Money's Saved and Where the pay goes; no reminder for it.
    expect: (b) => {
      'savings.thisMonthOpen': '0',
      'savings.thisMonth': '',
      'money.savings.saved': '200000',
      'money.savings.wherePayGoes': '200000',
      'money.savings.share': '0',
      for (final who in ['saba', 'ancy'])
        '$who.savingReminders': _drop(
          b['$who.savingReminders'],
          'gold|2026-10-25',
        ),
    },
    comesBack: _sipBack('gold', '2026-10-25', DateTime(2026, 11, 25)),
  ),
  _Case(
    'a savings put-in, a past (missed) month',
    false,
    skip: (p) async {
      final r = await p.savings.recordSipInstalmentSkipped(
        subscriptionId: 'mf',
        dueOn: '2026-09-10',
        nowOverride: _now,
      );
      return r.undo;
    },
    expect: (b) => {
      'savings.missed': '',
      for (final who in ['saba', 'ancy'])
        '$who.stack': 'car|2026-09-15, spotify|2026-09-12, laundry|2026-09-20',
    },
    comesBack: _sipBack('mf', '2026-09-10', DateTime(2026, 11, 10)),
  ),
  _Case(
    "Saba's salary, this month",
    true,
    skip: (p) async {
      final r = await p.income.markIncomeSkipped(
        incomeId: 'sal',
        month: _oct,
        nowOverride: _now,
      );
      return r.undo;
    },
    listUndo: (p) => p.income.clearIncomeReceipt(
      incomeId: 'sal',
      month: _oct,
      nowOverride: _now.add(const Duration(minutes: 5)),
    ),
    expect: (b) => {
      'income.$_oct.total': '190000.0',
      'income.$_oct.regular': '190000.0',
      'income.$_oct.skipped': 'sal',
      // Savings' share of a smaller pay.
      'money.savings.share': '3',
    },
    comesBack: (db) async {
      // 31 Oct: November's pay is not in yet; 1 Nov: it is, and October
      // stays skipped.
      final oct31 = await _snap(db, now: DateTime(2026, 10, 31, 10));
      final nov1 = await _snap(db, now: DateTime(2026, 11, 1, 10));
      expect(oct31['income.$_oct.skipped'], 'sal');
      expect(nov1['income.2026-11.total'], '510000.0');
      expect(nov1['income.2026-11.skipped'], '');
      expect(nov1['income.$_oct.total'], '190000.0');
      final incomes = await db.select(db.localIncomes).get();
      final amounts = await db.select(db.localIncomeAmounts).get();
      final receipts = await db.select(db.localIncomeReceipts).get();
      final nov = computeMonthIncomeFigures(
        month: '2026-11',
        today: DateTime(2026, 10, 31, 10),
        incomes: incomes,
        amounts: amounts,
        receipts: receipts,
        currentUserId: _saba,
        partnerUserId: _ancy,
      );
      expect(nov.incomeThisMonth, 0.0, reason: 'not before 1 Nov');
    },
  ),
  _Case(
    "Ancy's salary, a past month",
    false,
    skip: (p) async {
      final r = await p.income.markIncomeSkipped(
        incomeId: 'asal',
        month: _sep,
        nowOverride: _now,
      );
      return r.undo;
    },
    listUndo: (p) => p.income.clearIncomeReceipt(
      incomeId: 'asal',
      month: _sep,
      nowOverride: _now.add(const Duration(minutes: 5)),
    ),
    expect: (b) => {
      'income.$_sep.total': '320000.0',
      'income.$_sep.regular': '320000.0',
      'income.$_sep.skipped': 'asal',
    },
    comesBack: (db) async {
      // October (already paid on the 1st) still counts Ancy's salary.
      final s = await _snap(db);
      expect(s['income.$_oct.total'], '510000.0');
      expect(s['income.$_oct.skipped'], '');
    },
  ),
];
