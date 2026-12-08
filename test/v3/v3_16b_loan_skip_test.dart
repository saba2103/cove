// V3.16b: Skip this month on a loan EMI (PROPOSED rule). The data side:
// balance, paid count, left to pay, this month's due and missed, the
// loan-free date, Undo, the last EMI, views and both phones.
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
import 'package:cove/v3/loans/loan_page_helpers.dart';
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
final _missedNow = DateTime(2026, 10, 26, 10);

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

Future<LoansOverviewSummary> _overview(
  AppDatabase db, {
  DateTime? now,
  V3CommitmentShare? share,
}) async {
  final (subs, pays) = await _rows(db);
  return computeLoansOverview(
    subscriptions: subs,
    payments: pays,
    now: now ?? _now,
    homeCreatorId: _saba,
    share: share,
  );
}

Future<V3LoanPageViewData> _page(
  AppDatabase db,
  String id, {
  DateTime? now,
}) async {
  final (subs, pays) = await _rows(db);
  return computeLoanPageViewData(
    subscription: subs.firstWhere((s) => s.id == id),
    payments: pays,
    now: now ?? _now,
    homeCreatorId: _saba,
  )!;
}

LoanSummaryItem _loan(LoansOverviewSummary o, String id) =>
    o.runningLoans.firstWhere((l) => l.subscription.id == id);

bool _dueThisMonth(LoansOverviewSummary o, String id) => o.comingUpGroups.any(
  (g) => g.loans.any((l) => l.subscription.id == id),
);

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

  /// Wedding loan: 48 EMIs from Aug 2025 on the 25th, 14 paid (Aug 2025 to
  /// Sep 2026), October due. Last EMI Jul 2029, loan-free Aug 2029.
  Future<String> addWedding({
    String id = 'wedding',
    CommitmentLoanType type = CommitmentLoanType.bank,
    CommitmentMarkedHow markedHow = CommitmentMarkedHow.manual,
    CommitmentWhoPays whoPays = CommitmentWhoPays.you,
    double amount = 25201,
    int total = 48,
    int paid = 14,
    String first = '2025-08',
  }) async {
    final r = await ctrl.addLoan(
      id: id,
      name: id == 'wedding' ? 'Wedding loan' : id,
      loanType: type,
      lender: 'Cred',
      amount: amount,
      dueDay: 25,
      nextBillingDate: DateTime(2026, 10, 25),
      markedHow: markedHow,
      whoPays: whoPays,
      totalInstallments: total,
      paidInstallments: paid,
      firstEmiMonth: first,
      nowOverride: DateTime(2026, 10, 1),
    );
    return r.subscriptionId;
  }

  group('V3.16b skip a loan EMI this month', () {
    test('a bank loan: balance and paid count stay, it leaves this month, '
        'loan-free moves out a month; Undo restores all', () async {
      final id = await addWedding();
      final before = await _overview(db);
      expect(_loan(before, id).paidInstallments, 14);
      expect(_loan(before, id).endMonth, '2029-07');
      expect(before.loanFreeMonth, '2029-08');
      expect(_dueThisMonth(before, id), isTrue);
      expect((await _page(db, id)).actionDueOn, '2026-10-25');

      final r = await ctrl.skipCommitmentMonth(
        id: id,
        dueOn: '2026-10-25',
        nowOverride: _now,
      );
      final after = await _overview(db);
      final loan = _loan(after, id);
      expect(loan.paidInstallments, 14);
      expect(loan.leftInstallments, 34);
      expect(loan.leftToPay, before.leftToPay);
      expect(after.leftToPay, before.leftToPay);
      expect(loan.endMonth, '2029-08');
      expect(after.loanFreeMonth, '2029-09');
      expect(after.loanFreeShortLabel, 'Sep ’29');
      expect(after.payoffCurve.loanFreeMonth, '2029-09');
      expect(after.endsLastSubtitle, 'Wedding loan ends last. 34 EMIs to go.');
      expect(_dueThisMonth(after, id), isFalse);
      expect(after.skippedItems.single.loan.subscription.id, id);
      expect(after.skippedTotal, 25201.0);
      expect(loan.nextDueDate, DateTime(2026, 11, 25));
      expect(
        (await db.getSubscriptionById(id))!.nextBillingDate,
        DateTime(2026, 11, 25),
      );
      final page = await _page(db, id);
      expect(page.actionDueOn, isNull);
      expect(
        page.skippedLine,
        'Skipped for October. The last EMI moves out a month.',
      );
      expect(page.endMonthCaps, 'AUG 2029');
      expect(page.nextEmi!.dueOn, '2026-11-25');
      // Money's "Loan-free in" and Home's loan-free widget read the same date.
      final (subs, pays) = await _rows(db);
      final money = V3CommitmentsLoansSource(
        subscriptions: subs,
        payments: pays,
        homeCreatorId: _saba,
      ).loansForMonth(month: '2026-10', now: _now);
      expect(money.loanFreeDate, commitmentMonthToDateTime('2029-09'));
      expect(money.emisLeft, 34);
      final home = computeV3HomeLoanFreeFromV17(
        subscriptions: subs,
        payments: pays,
        now: _now,
        homeCreatorId: _saba,
      )!;
      expect(home.lastInstalmentMonth, commitmentMonthToDateTime('2029-09'));

      await r.undo();
      final undone = await _overview(db);
      expect(undone.loanFreeMonth, '2029-08');
      expect(_loan(undone, id).endMonth, '2029-07');
      expect(_dueThisMonth(undone, id), isTrue);
      expect(undone.skippedItems, isEmpty);
      expect((await _page(db, id)).skippedLine, isNull);
    });

    test('a card EMI skips the same way', () async {
      final id = await addWedding(
        id: 'iphone',
        type: CommitmentLoanType.cardEmi,
        amount: 6658,
        total: 12,
        paid: 5,
        first: '2026-05',
      );
      expect(_loan(await _overview(db), id).endMonth, '2027-04');
      await ctrl.skipCommitmentMonth(
        id: id,
        dueOn: '2026-10-25',
        nowOverride: _now,
      );
      final o = await _overview(db);
      expect(_loan(o, id).endMonth, '2027-05');
      expect(_loan(o, id).loanFreeMonth, '2027-06');
      expect(_loan(o, id).paidInstallments, 5);
      expect(o.skippedTotal, 6658.0);
    });

    test('a missed EMI: skipping it takes it off the missed card and the '
        'missed count', () async {
      final id = await addWedding();
      final before = await _overview(db, now: _missedNow);
      expect(before.missedLoanCount, 1);
      expect(before.oldestMissedLoan!.dueOn, '2026-10-25');
      final page = await _page(db, id, now: _missedNow);
      expect(page.missedItem!.dueOn, '2026-10-25');
      expect(page.actionDueOn, isNull, reason: 'the missed card acts');

      await ctrl.skipCommitmentMonth(
        id: id,
        dueOn: '2026-10-25',
        nowOverride: _missedNow,
      );
      final (subs, pays) = await _rows(db);
      final due = evaluateCommitmentsDueAndMissed(
        subscriptions: subs,
        payments: pays,
        now: _missedNow,
        homeCreatorId: _saba,
      );
      expect(due.missedLoans, isEmpty);
      final after = await _overview(db, now: _missedNow);
      expect(after.missedLoanCount, 0);
      expect(after.oldestMissedLoan, isNull);
      expect(after.loanFreeMonth, '2029-09');
      expect(_loan(after, id).paidInstallments, 14);
    });

    test('the last EMI: skipping it moves the end a month and it is due '
        'again in November', () async {
      final id = await addWedding(
        id: 'ac',
        amount: 3000,
        total: 12,
        paid: 11,
        first: '2025-11',
      );
      final before = _loan(await _overview(db), id);
      expect(before.endMonth, '2026-10');
      expect(before.leftInstallments, 1);
      await ctrl.skipCommitmentMonth(
        id: id,
        dueOn: '2026-10-25',
        nowOverride: _now,
      );
      final after = _loan(await _overview(db), id);
      expect(after.isRunning, isTrue);
      expect(after.leftInstallments, 1);
      expect(after.endMonth, '2026-11');
      expect(after.loanFreeMonth, '2026-12');
      expect(after.nextDueDate, DateTime(2026, 11, 25));
      final (subs, pays) = await _rows(db);
      final evaluated = evaluateSingleCommitmentDue(
        subscription: subs.single,
        now: _now,
        payments: pays,
        homeCreatorId: _saba,
      );
      expect(evaluated.map((e) => e.dueOn), contains('2026-11-25'));
      // Paying November closes it.
      await ctrl.markCommitmentPaid(
        id: id,
        dueOn: '2026-11-25',
        nowOverride: _now.add(const Duration(minutes: 1)),
      );
      final done = await _overview(db);
      expect(done.runningLoans.where((l) => l.subscription.id == id), isEmpty);
    });

    test('two loans, one skipped: only that one moves and lists', () async {
      final wedding = await addWedding();
      final car = await addWedding(
        id: 'car',
        amount: 18400,
        total: 60,
        paid: 10,
        first: '2025-12',
      );
      final before = await _overview(db);
      expect(before.loanFreeMonth, '2030-12');
      await ctrl.skipCommitmentMonth(
        id: wedding,
        dueOn: '2026-10-25',
        nowOverride: _now,
      );
      final after = await _overview(db);
      expect(_loan(after, car).endMonth, '2030-11');
      expect(_loan(after, wedding).endMonth, '2029-08');
      expect(after.loanFreeMonth, '2030-12', reason: 'the car ends last');
      expect(after.skippedItems.map((i) => i.loan.subscription.id), [wedding]);
      expect(_dueThisMonth(after, car), isTrue);
      expect(_dueThisMonth(after, wedding), isFalse);
      expect(after.leftToPay, before.leftToPay);
    });

    test("Saba's view: a joint loan skips at her half and her loan-free "
        'date moves', () async {
      final id = await addWedding(whoPays: CommitmentWhoPays.both);
      await ctrl.skipCommitmentMonth(
        id: id,
        dueOn: '2026-10-25',
        nowOverride: _now,
      );
      const sabaView = V3ViewScope(view: V3View.viewer, homeCreatorId: _saba);
      final mine = await _overview(db, share: sabaView.commitment);
      final together = await _overview(db);
      expect(together.skippedTotal, 25201.0);
      expect(mine.skippedTotal, 12600.5);
      expect(mine.loanFreeMonth, '2029-09');
      expect(_loan(mine, id).paidInstallments, 14);
    });

    test('an auto-debit loan: Skip shows before the app marks it, not after',
        () async {
      final id = await addWedding(markedHow: CommitmentMarkedHow.auto);
      expect((await _page(db, id)).actionDueOn, '2026-10-25');
      expect((await _page(db, id, now: _missedNow)).actionDueOn, isNull);
      await ctrl.skipCommitmentMonth(
        id: id,
        dueOn: '2026-10-25',
        nowOverride: _now,
      );
      final o = await _overview(db, now: _missedNow);
      expect(_loan(o, id).paidInstallments, 14);
      expect(_loan(o, id).endMonth, '2029-08');
    });

    test("the list's Undo after the toast puts the month back", () async {
      final id = await addWedding();
      await ctrl.skipCommitmentMonth(
        id: id,
        dueOn: '2026-10-25',
        nowOverride: _now,
      );
      await ctrl.undoSkipCommitmentMonth(
        id: id,
        dueOn: '2026-10-25',
        nowOverride: _now.add(const Duration(minutes: 1)),
      );
      final o = await _overview(db);
      expect(o.skippedItems, isEmpty);
      expect(o.loanFreeMonth, '2029-08');
      expect(_dueThisMonth(o, id), isTrue);
    });
  });

  group('V3.16b both phones agree', () {
    test("a skip on Saba's phone moves loan-free on Ancy's too", () async {
      await addWedding();
      await ctrl.skipCommitmentMonth(
        id: 'wedding',
        dueOn: '2026-10-25',
        nowOverride: _now,
      );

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
      expect(b.loanFreeMonth, a.loanFreeMonth);
      expect(b.loanFreeMonth, '2029-09');
      expect(b.leftToPay, a.leftToPay);
      expect(b.skippedTotal, 25201.0);
      expect(
        b.skippedItems.map((i) => i.loan.subscription.id).toList(),
        a.skippedItems.map((i) => i.loan.subscription.id).toList(),
      );
      expect((await _page(dbB, 'wedding')).skippedLine, isNotNull);
    });
  });
}
