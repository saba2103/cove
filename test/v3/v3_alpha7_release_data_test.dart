// V3.16k item 2: the 3.1.0-alpha.7 real-data check.
// The lived-in v22 phone (`phase16V22File`: V3.10i's seed of v2 and v3 data,
// Phase 12's missed items and Phase 16's skipped bill month, skipped EMI,
// skipped salary month and expected income; no phone database was read),
// opened by this build with the real `AppDatabase` on both phones: Saba's
// (he created the home) and Ancy's.
// 1. Nothing is lost: schema 22; both phones open Bills, Loans, Income,
//    Savings, Accounts and Spends in Together, Saba's view and Ancy's, at
//    28 Nov and 5 Dec; every row of every table is identical afterwards.
//    The totals above each list add up to its rows, and Saba + Ancy =
//    Together for Bills, Loans, Income, Savings and the card total.
// 2. Skip a bill and a loan EMI (the paths the sheets use), on Saba's
//    phone; Ancy's phone reads the same; undo both (the toast's Undo for the
//    bill, the Skipped list's Undo for the EMI): every figure and the
//    subscription and payment rows are back where they were.
// 3. A new spend typed as "milk", "petrol", "Toit" and an old name gets
//    Cove's guess; saved through the real writer, it reads back with it.
// 4. Get loan-free sooner with each chip: a date, months sooner and the
//    which-loan line; more extra is never later.
// 5. Stop tracking an account and track it again: it moves to Stopped and
//    back, and the totals return.
import 'dart:io';

import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/v3/accounts/account_data.dart';
import 'package:cove/v3/accounts/account_providers.dart';
import 'package:cove/v3/add/v3_spend_category_tiles.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_today.dart' show homeTimeZoneOffsetProvider;
import 'package:cove/v3/home/v3_home_data.dart' show v3HomeHeaderProvider;
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/loans/loan_page_helpers.dart'
    show computeLoanPageViewData;
import 'package:cove/v3/money/money_view_providers.dart';
import 'package:cove/v3/savings/saving_view.dart';
import 'package:cove/v3/spends/spend_category_guess.dart';
import 'package:cove/v3/spends/spend_maths.dart';
import 'package:cove/v3/spends/spend_providers.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase12_figures.dart';
import '../helpers/phase16_figures.dart';

final DateTime _nov28 = p12Clocks[1]; // 28 Nov 2026
final DateTime _dec5 = p12Clocks[2]; // 5 Dec 2026

String _monthOf(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

int _p(double rupees) => (rupees * 100).round();

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

Future<Map<String, List<Map<String, Object?>>>> _dump(
  AppDatabase db, [
  List<String>? only,
]) async {
  final tables =
      only ??
      [
        for (final r
            in await db
                .customSelect(
                  "SELECT name FROM sqlite_master WHERE type='table' "
                  "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name;",
                )
                .get())
          r.read<String>('name'),
      ];
  return {
    for (final t in tables)
      t: (await db.customSelect('SELECT * FROM "$t" ORDER BY rowid;').get())
          .map((r) => r.data)
          .toList(),
  };
}

enum _Phone { saba, ancy }

V3View _viewOf(String? person, _Phone phone) {
  if (person == null) return V3View.together;
  final owner = phone == _Phone.saba ? 'Saba' : 'Ancy';
  return person == owner ? V3View.viewer : V3View.partner;
}

Future<ProviderContainer> _open(
  AppDatabase db,
  _Phone phone,
  DateTime now, [
  V3View view = V3View.together,
]) async {
  final c = await phase12Container(
    db,
    now,
    onAncyPhone: phone == _Phone.ancy,
    extra: [v3ViewProvider.overrideWith(() => V3ViewController(view))],
  );
  final month = _monthOf(now);
  for (final p in <ProviderListenable<Object?>>[
    v3CurrentBillsPageOverviewProvider,
    v3ViewBillsForMonthProvider(month),
    v3ViewLoansOverviewProvider,
    v3ViewLoansForMonthProvider(month),
    v3ViewLoanPlanComparisonProvider,
    v3LoanPlanComparisonProvider,
    v3ViewIncomeFiguresForMonthProvider(month),
    v3ViewPayPlanForMonthProvider(month),
    v3ViewPortfolioSummaryProvider,
    v3ViewSavingHistoryGroupsProvider,
    v3AccountsOverviewProvider,
    v3MonthSpendsProvider(month),
    v3MonthSpendTotalsProvider(month),
    v3HomeMissedStackProvider,
    v3SpendNameIndexProvider,
    v3PickerCategoriesProvider,
  ]) {
    c.listen(p, (_, _) {});
  }
  await _settle();
  return c;
}

/// The Accounts page's overview in [view] (as `v3_accounts_and_cards_page`).
V3AccountsOverview _accounts(ProviderContainer c, V3View view) {
  final all = c.read(v3AccountsOverviewProvider);
  return view == V3View.together
      ? all
      : accountsInView(all, viewer: view == V3View.viewer);
}

/// Each list's header total against the sum of its rows, in paise; returns
/// the headline figures for the Saba + Ancy = Together check.
Map<String, int> _checkTotals(
  ProviderContainer c,
  DateTime now,
  V3View view,
  String where,
) {
  final month = _monthOf(now);
  int sum<T>(Iterable<T> xs, double Function(T) f) =>
      xs.fold<int>(0, (n, x) => n + _p(f(x)));

  // Bills.
  final b = c.read(v3CurrentBillsPageOverviewProvider);
  final toGo = [for (final g in b.stillToGoGroups) ...g.items];
  final paid = [for (final g in b.paidGroups) ...g.items];
  expect(
    sum(toGo, (i) => i.amount),
    _p(b.leftThisMonth),
    reason: '$where Bills left',
  );
  expect(
    sum(paid, (i) => i.amount),
    _p(b.paidSoFarThisMonth),
    reason: '$where Bills paid',
  );
  expect(
    _p(b.leftThisMonth) + _p(b.paidSoFarThisMonth),
    _p(b.totalThisMonth),
    reason: '$where Bills total',
  );
  for (final g in [...b.stillToGoGroups, ...b.paidGroups]) {
    expect(
      sum(g.items, (i) => i.amount),
      _p(g.dayTotal),
      reason: '$where Bills ${g.date}',
    );
  }
  expect(
    sum(b.skippedItems, (i) => i.amount),
    _p(b.skippedTotal),
    reason: '$where Bills skipped',
  );
  final money = c.read(v3ViewBillsForMonthProvider(month));
  expect(
    _p(money.left),
    _p(b.leftThisMonth),
    reason: '$where Money bills left',
  );

  // Loans.
  final l = c.read(v3ViewLoansOverviewProvider);
  expect(
    sum(l.runningLoans, (x) => x.leftToPay),
    _p(l.leftToPay),
    reason: '$where Loans left to pay',
  );
  expect(
    sum(l.skippedItems, (x) => x.loan.monthlyEmi),
    _p(l.skippedTotal),
    reason: '$where Loans skipped',
  );

  // Income.
  final inc = c.read(v3ViewIncomeFiguresForMonthProvider(month));
  expect(
    sum(inc.landedItems, (i) => i.resolution.effectiveAmount ?? 0),
    _p(inc.incomeThisMonth),
    reason: '$where Income this month',
  );
  expect(
    sum(inc.expectedItems, (i) => i.resolution.effectiveAmount ?? 0),
    _p(inc.expectedThisMonth),
    reason: '$where Money on the way',
  );

  // Savings.
  final port = c.read(v3ViewPortfolioSummaryProvider);
  expect(
    port.holdings.fold<int>(0, (n, h) => n + h.netPutInPaise),
    port.putInPaise,
    reason: '$where Savings put in',
  );
  expect(
    port.holdings.fold<int>(0, (n, h) => n + h.worthNowPaise),
    port.worthNowPaise,
    reason: '$where Savings worth now',
  );

  // Accounts and cards.
  final acc = _accounts(c, view);
  expect(
    acc.activeCardEntries.fold<int>(
      0,
      (n, e) => n + (e.currentCycleSummary?.totalPaise ?? 0),
    ),
    acc.totalCardsSoFarPaise,
    reason: '$where Cards so far',
  );
  expect(
    acc.allEntries.length,
    acc.activeBankEntries.length +
        acc.activeCardEntries.length +
        acc.stoppedEntries.length,
    reason: '$where Accounts lists',
  );

  // Spends (Together only: Spends has the Who spent pick, not the switch).
  final spends = c.read(v3MonthSpendsProvider(month));
  final st = c.read(v3MonthSpendTotalsProvider(month));
  expect(sum(spends, (e) => e.amount), _p(st.spent), reason: '$where Spends');
  expect(spends.length, st.spendCount, reason: '$where Spends count');

  return {
    'Bills a month': _p(b.billsPerMonth),
    'Bills left': _p(b.leftThisMonth),
    'Bills paid': _p(b.paidSoFarThisMonth),
    'Bills skipped': _p(b.skippedTotal),
    'Loans left to pay': _p(l.leftToPay),
    'Loans EMIs': _p(l.monthlyEmis),
    'Loans skipped': _p(l.skippedTotal),
    'Income this month': _p(inc.incomeThisMonth),
    'Income on the way': _p(inc.expectedThisMonth),
    'Income regular pay': _p(inc.regularPay),
    'Savings put in': port.putInPaise,
    'Savings worth now': port.worthNowPaise,
    'Cards so far': acc.totalCardsSoFarPaise,
  };
}

/// What a skip moves: Bills, Money, Loans, the loan-free date, the missed
/// stack and the plan.
Map<String, Object?> _skipFigures(ProviderContainer c, DateTime now) {
  final month = _monthOf(now);
  final b = c.read(v3CurrentBillsPageOverviewProvider);
  final l = c.read(v3ViewLoansOverviewProvider);
  final money = c.read(v3ViewBillsForMonthProvider(month));
  final mLoans = c.read(v3ViewLoansForMonthProvider(month));
  final plan = c.read(v3ViewLoanPlanComparisonProvider);
  return {
    'bills left': _p(b.leftThisMonth),
    'bills paid': _p(b.paidSoFarThisMonth),
    'bills to go': b.toGoCount,
    'bills skipped': [for (final i in b.skippedItems) i.subscription.id],
    'money bills left': _p(money.left),
    'loans left to pay': _p(l.leftToPay),
    'loans missed': l.missedLoanCount,
    'loan-free': l.loanFreeMonth,
    'loans skipped': [for (final i in l.skippedItems) i.loan.subscription.id],
    'loan ends': {
      for (final x in l.runningLoans) x.subscription.id: x.loanFreeMonth,
    },
    'loan paid EMIs': {
      for (final x in l.runningLoans) x.subscription.id: x.paidInstallments,
    },
    'money loan-free': mLoans.loanFreeDate?.toIso8601String(),
    'plan rolled': plan.rolledNoExtra.loanFreeMonth,
    'missed stack': [for (final m in c.read(v3HomeMissedStackProvider)) m.id],
  };
}

/// The due date the bill sheet's Skip this month targets
/// (`resolveBillActionDueOn`): the missed month, else the next one.
String _actionDueOn(ProviderContainer c, LocalSubscription s, DateTime now) {
  final evaluated = evaluateSingleCommitmentDue(
    subscription: s,
    now: now,
    payments: c.read(v3FilteredCommitmentPaymentsProvider),
    timeZoneOffset: c.read(homeTimeZoneOffsetProvider),
    homeCreatorId: c.read(v3SafeActiveHomeCreatorIdProvider),
  );
  return (evaluated.where((i) => i.isMissed).firstOrNull ?? evaluated.first)
      .dueOn;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v316k_');
    addTearDown(() => dir.delete(recursive: true));
  });

  test('1. nothing lost: both phones open every page in every view; the '
      'totals above each list add up; Saba + Ancy = Together', () async {
    expect(AppDatabase.currentSchemaVersion, 22);
    final file = await phase16V22File(dir, 'phone.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    final before = await _dump(db);
    expect(
      (await db.customSelect('PRAGMA user_version;').getSingle())
          .data
          .values
          .single,
      22,
    );

    for (final now in [_nov28, _dec5]) {
      for (final phone in _Phone.values) {
        final figs = <String?, Map<String, int>>{};
        for (final who in <String?>[null, 'Saba', 'Ancy']) {
          final view = _viewOf(who, phone);
          final c = await _open(db, phone, now, view);
          figs[who] = _checkTotals(
            c,
            now,
            view,
            '${phone.name}\'s phone, ${who ?? 'Together'}, ${_monthOf(now)}',
          );
          c.dispose();
        }
        for (final k in figs[null]!.keys) {
          expect(
            figs['Saba']![k]! + figs['Ancy']![k]!,
            figs[null]![k],
            reason: '$k on ${phone.name}\'s phone at ${_monthOf(now)}',
          );
        }
        expect(figs[null]!['Bills a month'], greaterThan(0));
        expect(figs[null]!['Loans left to pay'], greaterThan(0));
        expect(figs[null]!['Savings put in'], greaterThan(0));
        // At 5 Dec nothing has landed yet: December's pay is on the way.
        expect(
          figs[null]!['Income this month']! + figs[null]!['Income on the way']!,
          greaterThan(0),
        );
        expect(figs[null]!['Cards so far'], greaterThan(0));
      }
    }

    final after = await _dump(db);
    expect(after.keys, before.keys);
    for (final t in before.keys) {
      expect(after[t], before[t], reason: t);
    }
    await db.close();
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('2. skip a bill and a loan EMI on Saba\'s phone, read on Ancy\'s, and '
      'undo both: every figure and row is back', () async {
    final file = await phase16V22File(dir, 'phone.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    const watched = ['local_subscriptions', 'local_commitment_payments'];
    final rowsBefore = await _dump(db, watched);

    final saba = await _open(db, _Phone.saba, _dec5);
    final ancy = await _open(db, _Phone.ancy, _dec5);
    // Home's missed stack shows what the phone's owner pays, so it is
    // compared per phone; everything else reads the same on both.
    final before = _skipFigures(saba, _dec5);
    final beforeAncy = _skipFigures(ancy, _dec5);
    expect(
      Map.of(beforeAncy)..remove('missed stack'),
      Map.of(before)..remove('missed stack'),
    );

    // A bill still to go in December, and the Car loan's December EMI.
    final bills = saba.read(v3CurrentBillsPageOverviewProvider);
    final bill = bills.stillToGoGroups.first.items.first;
    expect(bill.subscription.id, 'bill_water'); // missed on 4 Dec, Saba's
    final loans = saba.read(v3ViewLoansOverviewProvider);
    final car = loans.runningLoans.firstWhere(
      (x) => x.subscription.id == 'loan_1',
    );
    final billDue = _actionDueOn(saba, bill.subscription, _dec5);
    // The loan sheet's own pick (`computeLoanPageViewData.actionDueOn`):
    // this month's EMI while it is still to pay.
    final loanDue = computeLoanPageViewData(
      subscription: car.subscription,
      payments: saba.read(v3FilteredCommitmentPaymentsProvider),
      now: _dec5,
      viewerRole: saba.read(v3ViewerCommitmentRoleProvider),
      timeZoneOffset: saba.read(homeTimeZoneOffsetProvider),
      homeCreatorId: saba.read(v3SafeActiveHomeCreatorIdProvider),
    )!.actionDueOn!;
    expect(billDue.startsWith('2026-12'), isTrue, reason: billDue);
    expect(loanDue, '2026-12-06');

    final ctl = saba.read(commitmentsControllerProvider);
    final billSkip = await ctl.skipCommitmentMonth(
      id: bill.subscription.id,
      dueOn: billDue,
      nowOverride: _dec5,
    );
    await ctl.skipCommitmentMonth(
      id: 'loan_1',
      dueOn: loanDue,
      nowOverride: _dec5,
    );
    await _settle();

    for (final (c, was) in [(saba, before), (ancy, beforeAncy)]) {
      final f = _skipFigures(c, _dec5);
      expect(f['bills left'], (before['bills left']! as int) - _p(bill.amount));
      expect(f['bills paid'], before['bills paid']);
      expect(f['bills to go'], (before['bills to go']! as int) - 1);
      expect(f['bills skipped'], contains(bill.subscription.id));
      expect(f['money bills left'], f['bills left']);
      // A skipped EMI is not paid: left to pay and paid count stay; the
      // Car loan's end moves out a month; nothing is missed.
      expect(f['loans left to pay'], before['loans left to pay']);
      expect(f['loan paid EMIs'], before['loan paid EMIs']);
      expect(f['loans missed'], before['loans missed']);
      expect(f['loans skipped'], contains('loan_1'));
      expect((f['loan ends']! as Map)['loan_1'], '2027-03');
      expect((before['loan ends']! as Map)['loan_1'], '2027-02');
      // The bill skipped is the missed one (Water, 4 Dec, Saba's): it
      // leaves his stack; nothing else on either stack moves.
      expect(f['missed stack'], [
        for (final id in was['missed stack']! as List<String>)
          if (!id.startsWith('${bill.subscription.id}|')) id,
      ]);
    }

    // Undo: the bill from its toast, the EMI from the Skipped list.
    await billSkip.undo();
    await saba
        .read(commitmentsControllerProvider)
        .undoSkipCommitmentMonth(
          id: 'loan_1',
          dueOn: loanDue,
          nowOverride: _dec5.add(const Duration(minutes: 5)),
        );
    await _settle();
    expect(_skipFigures(saba, _dec5), before);
    expect(_skipFigures(ancy, _dec5), beforeAncy);
    saba.dispose();
    ancy.dispose();

    // The rows. Every subscription is as before except, on the two rows
    // the skip wrote (through the same `subscription_updated` event a Mark
    // as paid writes):
    // - the next due date: the Skipped list's Undo has no snapshot (the
    //   toast is gone), so it writes it back as local midnight of the same
    //   day (`undoSkipCommitmentMonth`); the day is compared;
    // - an empty legacy `paid_by` is filled with the creator on apply;
    // - this seed's made-up loan words (`loan_type` 'car', `interest_kind`
    //   'reducing') are not wire values the app writes, so apply stores
    //   them as null. The app only writes bank / card_emi / merchant_emi
    //   and rate / no_cost, so a real phone keeps its values.
    final rowsAfter = await _dump(db, watched);
    final subsBefore = {
      for (final r in rowsBefore['local_subscriptions']!) r['id']: r,
    };
    final diffs = <String>{};
    for (final r in rowsAfter['local_subscriptions']!) {
      final b = subsBefore[r['id']]!;
      for (final k in r.keys) {
        if (r[k] == b[k]) continue;
        if (k == 'next_billing_date') {
          String day(Object? s) => formatCommitmentDateKey(
            DateTime.fromMillisecondsSinceEpoch((s! as int) * 1000),
          );
          expect(day(r[k]), day(b[k]), reason: '${r['id']} $k');
          continue;
        }
        diffs.add('${r['id']}.$k: ${b[k]} -> ${r[k]}');
      }
    }
    expect(diffs, {
      'bill_water.paid_by: null -> $p12Saba',
      'loan_1.paid_by: null -> $p12Ancy',
      'loan_1.loan_type: car -> null',
      'loan_1.interest_kind: reducing -> null',
    });
    expect(
      rowsAfter['local_subscriptions']!.length,
      rowsBefore['local_subscriptions']!.length,
    );
    final skipRows = rowsAfter['local_commitment_payments']!
        .where(
          (r) =>
              (r['subscription_id'] == bill.subscription.id &&
                  r['due_on'] == billDue) ||
              (r['subscription_id'] == 'loan_1' && r['due_on'] == loanDue),
        )
        .toList();
    expect(skipRows.where((r) => r['state'] == 'skipped'), isEmpty);
    await db.close();
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('3. a new spend gets Cove\'s guess and saves with it', () async {
    final file = await phase16V22File(dir, 'phone.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    final c = await _open(db, _Phone.saba, _dec5);
    final available = [
      for (final x in c.read(v3PickerCategoriesProvider)) x.label,
    ];
    final index = c.read(v3SpendNameIndexProvider);
    V3SpendCategoryGuess? guess(String name) => guessV3SpendCategoryFromIndex(
      name: name,
      index: index,
      available: available,
    );

    // An old name from the real history: the newest spend's own category.
    final history = c.read(v3AllDayToDaySpendsProvider).toList()
      ..sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
    final old = history.firstWhere(
      (e) =>
          e.title.trim().length >= 3 &&
          e.category != null &&
          available.any((l) => v3CategoryKey(l) == v3CategoryKey(e.category!)),
    );
    final oldGuess = guess(old.title)!;
    expect(oldGuess.reason, V3SpendCategoryGuessReason.name, reason: old.title);
    final sameName = {
      for (final e in history)
        if (normalizeSpendTitleForComparison(e.title) ==
                normalizeSpendTitleForComparison(old.title) &&
            e.category != null)
          v3CategoryKey(e.category!),
    };
    expect(sameName, contains(v3CategoryKey(oldGuess.category)));

    final want = <String, String>{
      'milk': 'Groceries',
      'petrol': 'Fuel',
      'Toit': 'Eating out',
      old.title: oldGuess.category,
    };
    final month = _monthOf(_dec5);
    final totalBefore = c.read(v3MonthSpendTotalsProvider(month)).spent;
    final userId = c.read(v3HomeHeaderProvider).currentUserId ?? p12Saba;
    final ids = <String, String>{};
    var amount = 0.0;
    for (final MapEntry(key: name, value: cat) in want.entries) {
      final g = guess(name);
      expect(g, isNotNull, reason: name);
      expect(v3CategoryKey(g!.category), v3CategoryKey(cat), reason: name);
      if (name != old.title) {
        expect(g.reason, V3SpendCategoryGuessReason.word, reason: name);
      }
      ids[name] = await c
          .read(expenseControllerProvider)
          .logExpense(
            title: name,
            amount: 120,
            currency: c.read(activeHomeProvider).value?.currency ?? 'INR',
            expenseDate: _dec5,
            paidBy: userId,
            category: g.category,
            paymentMethod: 'upi',
          );
      amount += 120;
    }
    await _settle();
    final spends = c.read(v3MonthSpendsProvider(month));
    for (final MapEntry(key: name, value: id) in ids.entries) {
      final e = spends.firstWhere((x) => x.id == id);
      expect(e.title, name);
      expect(v3CategoryKey(e.category!), v3CategoryKey(want[name]!));
    }
    expect(
      _p(c.read(v3MonthSpendTotalsProvider(month)).spent),
      _p(totalBefore + amount),
    );
    // The next "milk" now comes from the name, not the word list.
    final next = guessV3SpendCategoryFromIndex(
      name: 'milk',
      index: c.read(v3SpendNameIndexProvider),
      available: available,
    );
    expect(next!.reason, V3SpendCategoryGuessReason.name);
    _checkTotals(c, _dec5, V3View.together, 'after the spends');
    c.dispose();
    await db.close();
  });

  test('4. Get loan-free sooner with each chip, in every view', () async {
    final file = await phase16V22File(dir, 'phone.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    for (final now in [_nov28, _dec5]) {
      for (final who in <String?>[null, 'Saba', 'Ancy']) {
        final c = await _open(db, _Phone.saba, now, _viewOf(who, _Phone.saba));
        final where = '${who ?? 'Together'} ${_monthOf(now)}';
        String? last;
        for (final extra in p16Extras) {
          c.read(v3SelectedLoanExtraChipProvider.notifier).select(extra);
          await _settle();
          final p = c.read(v3ViewLoanPlanComparisonProvider);
          final free = p.activePlan.loanFreeMonth;
          expect(free, isNotEmpty, reason: '$where +$extra');
          expect(
            p.rolledNoExtra.loanFreeMonth.compareTo(p.baseline.loanFreeMonth),
            lessThanOrEqualTo(0),
            reason: '$where rolled',
          );
          if (last != null) {
            expect(
              free.compareTo(last),
              lessThanOrEqualTo(0),
              reason: '$where +$extra is never later',
            );
          }
          last = free;
          if (extra == 0) {
            expect(p.formatExtraImpactLine(), isNull);
            expect(p.formatWhichLoanLine(), isNull);
            expect(p.rolledMonthsSoonerLabel, endsWith('sooner'));
          } else {
            final impact = p.formatExtraImpactLine()!;
            expect(impact, isNot(contains('0 months sooner')), reason: impact);
            expect(impact, startsWith('+₹'));
            final running = c.read(v3ViewLoansOverviewProvider).runningLoans;
            if (running.length > 1) {
              final which = p.formatWhichLoanLine()!;
              final least = running.reduce(
                (a, b) => a.leftToPay <= b.leftToPay ? a : b,
              );
              expect(
                which,
                startsWith('Put it into ${least.subscription.name} first'),
                reason: '$where $which',
              );
            }
          }
        }
        c.dispose();
      }
    }
    // Together, 28 Nov (Car ₹31,000 least left; Gold loan's Nov EMI skipped).
    final c = await _open(db, _Phone.saba, _nov28);
    final want = {
      0: ('2027-09', null),
      2000: (
        '2027-08',
        '+₹2K a month: loan-free Aug ’27, 1 more month sooner.',
      ),
      5000: (
        '2027-07',
        '+₹5K a month: loan-free Jul ’27, 2 more months sooner.',
      ),
      10000: (
        '2027-06',
        '+₹10K a month: loan-free Jun ’27, 3 more months sooner.',
      ),
    };
    for (final MapEntry(key: extra, value: (free, line)) in want.entries) {
      c.read(v3SelectedLoanExtraChipProvider.notifier).select(extra);
      await _settle();
      final p = c.read(v3ViewLoanPlanComparisonProvider);
      expect(p.baseline.loanFreeMonth, '2029-03');
      expect(p.rolledMonthsSoonerLabel, '18 months sooner');
      expect(p.activePlan.loanFreeMonth, free);
      expect(p.formatExtraImpactLine(), line);
    }
    c.dispose();
    await db.close();
  });

  test('5. stop tracking an account and track it again', () async {
    final file = await phase16V22File(dir, 'phone.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    final before = await _dump(db, ['local_accounts']);
    final c = await _open(db, _Phone.saba, _nov28);
    final ancy = await _open(db, _Phone.ancy, _nov28);
    final all0 = c.read(v3AccountsOverviewProvider);
    final card = all0.activeCardEntries.single; // Amex, Saba's
    expect(all0.totalCardsSoFarPaise, greaterThan(0));
    final totals0 = {
      for (final v in V3View.values) v: _accounts(c, v).totalCardsSoFarPaise,
    };

    final ctl = c.read(accountsControllerProvider);
    await ctl.stopTrackingAccount(id: card.id, nowOverride: _nov28);
    await _settle();
    for (final p in [c, ancy]) {
      final o = p.read(v3AccountsOverviewProvider);
      expect(o.stoppedEntries.map((e) => e.id), [card.id]);
      expect(o.activeCardEntries, isEmpty);
      expect(o.totalCardsSoFarPaise, 0);
    }
    // Only in its owner's view: Saba's.
    expect(_accounts(c, V3View.viewer).stoppedEntries.map((e) => e.id), [
      card.id,
    ]);
    expect(_accounts(c, V3View.partner).stoppedEntries, isEmpty);
    expect(_accounts(ancy, V3View.partner).stoppedEntries.map((e) => e.id), [
      card.id,
    ]);
    _checkTotals(c, _nov28, V3View.together, 'stopped');

    await ctl.resumeTrackingAccount(
      id: card.id,
      nowOverride: _nov28.add(const Duration(minutes: 1)),
    );
    await _settle();
    for (final p in [c, ancy]) {
      final o = p.read(v3AccountsOverviewProvider);
      expect(o.stoppedEntries, isEmpty);
      expect(o.activeCardEntries.map((e) => e.id), [card.id]);
    }
    for (final v in V3View.values) {
      expect(_accounts(c, v).totalCardsSoFarPaise, totals0[v], reason: '$v');
    }
    c.dispose();
    ancy.dispose();
    // The row is back, but for its updated time.
    final after = await _dump(db, ['local_accounts']);
    Map<String, Object?> strip(Map<String, Object?> r) =>
        Map.of(r)..remove('updated_at');
    expect(
      after['local_accounts']!.map(strip).toList(),
      before['local_accounts']!.map(strip).toList(),
    );
    await db.close();
  });
}
