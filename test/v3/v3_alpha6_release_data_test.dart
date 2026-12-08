// V3.15k item 2: the 3.1.0-alpha.6 real-data check.
// The lived-in v22 phone (`phase12V22File`: V3.10i's seed of v2 and v3 data
// plus Phase 12's missed items; no phone database was read), opened by this
// build on both phones: Saba's (he created the home) and Ancy's (she did
// not), with the real `AppDatabase` and the providers the pages watch.
// 1. Nothing is lost: schema 22, and every row of every table is identical
//    after both phones open every page in Together, Saba's view and Ancy's.
// 2. On each phone, Saba's view + Ancy's view = Together for every money
//    total on Money, Income, Bills, Loans, Savings and the Calendar; each
//    view reads the same on both phones, except a person's private (just
//    me) spends, which only their own phone counts.
// 3. A bill, a loan and a saving saved by each person, through the real
//    writers, as You, as the other and as Both, read as the same person on
//    both phones (both viewer ids), and land in that person's view on both.
// 4. A bill with a legacy custom split keeps its amounts on both phones; Who
//    pays the EMIs and Who put it in add up to the totals above them on both.
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/money/money_view_providers.dart';
import 'package:cove/v3/savings/saving_data.dart'
    show savingsRepositoryProvider;
import 'package:cove/v3/savings/saving_models.dart';
import 'package:cove/v3/savings/saving_providers.dart'
    show v3PortfolioSummaryProvider;
import 'package:cove/v3/savings/saving_view.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase12_figures.dart';

final DateTime _now = p12Clocks[1]; // 28 Nov 2026
const String _month = '2026-11';

int _p(double rupees) => (rupees * 100).round();

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

Future<Map<String, List<Map<String, Object?>>>> _dump(AppDatabase db) async {
  final tables = [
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

/// "Saba" or "Ancy": whose phone. A view is named by the person it shows.
enum _Phone { saba, ancy }

/// The view that shows [person] on [phone] (null: Together).
V3View _viewOf(String? person, _Phone phone) {
  if (person == null) return V3View.together;
  final owner = phone == _Phone.saba ? 'Saba' : 'Ancy';
  return person == owner ? V3View.viewer : V3View.partner;
}

Future<ProviderContainer> _open(
  AppDatabase db,
  _Phone phone, [
  V3View view = V3View.together,
]) async {
  final c = await phase12Container(
    db,
    _now,
    onAncyPhone: phone == _Phone.ancy,
    extra: [v3ViewProvider.overrideWith(() => V3ViewController(view))],
  );
  for (final p in <ProviderListenable<Object?>>[
    v3ViewOverviewSplitForMonthProvider(_month),
    v3ViewBillsForMonthProvider(_month),
    v3ViewSavingsForMonthProvider(_month),
    v3ViewIncomeFiguresForMonthProvider(_month),
    v3ViewPayPlanForMonthProvider(_month),
    v3CurrentBillsPageOverviewProvider,
    v3ViewLoansOverviewProvider,
    v3LoansOverviewProvider,
    v3LoansWhoPaysProvider,
    v3ViewPortfolioSummaryProvider,
    v3PortfolioSummaryProvider,
    v3SavingWhoPutInSidesProvider,
    v3CalendarDayDataProvider(DateTime.utc(2026, 11, 28)),
    v3CalendarWeekDataProvider(DateTime.utc(2026, 11, 28)),
  ]) {
    c.listen(p, (_, _) {});
  }
  await _settle();
  return c;
}

/// Every money figure a page shows, in one view.
Map<String, int> _figures(ProviderContainer c) {
  final split = c.read(v3ViewOverviewSplitForMonthProvider(_month));
  final bills = c.read(v3ViewBillsForMonthProvider(_month));
  final sav = c.read(v3ViewSavingsForMonthProvider(_month));
  final inc = c.read(v3ViewIncomeFiguresForMonthProvider(_month));
  final plan = c.read(v3ViewPayPlanForMonthProvider(_month));
  final bp = c.read(v3CurrentBillsPageOverviewProvider);
  final loans = c.read(v3ViewLoansOverviewProvider);
  final port = c.read(v3ViewPortfolioSummaryProvider);
  final day = c.read(v3CalendarDayDataProvider(DateTime.utc(2026, 11, 28)));
  final week = c.read(v3CalendarWeekDataProvider(DateTime.utc(2026, 11, 28)));
  return {
    'Money income landed': _p(split.incomeLanded),
    'Money saved': _p(split.saved),
    'Money loans': _p(split.loans),
    'Money bills': _p(split.bills),
    'Money spends': _p(split.expenses),
    'Money bills total': _p(bills.total),
    'Money bills left': _p(bills.left),
    'Money saved so far': _p(sav.savedSoFar),
    'Money saved this month': _p(sav.savedThisMonth),
    'Income this month': _p(inc.incomeThisMonth),
    'Income regular pay': _p(inc.regularPay),
    'Income expected': _p(inc.expectedThisMonth),
    'Where the pay goes: bills': _p(plan.bills),
    'Where the pay goes: loans': _p(plan.loans),
    'Bills a month': _p(bp.billsPerMonth),
    'Bills left': _p(bp.leftThisMonth),
    'Bills paid': _p(bp.paidSoFarThisMonth),
    'Loans left to pay': _p(loans.leftToPay),
    'Loans EMIs a month': _p(loans.monthlyEmis),
    'Savings put in': port.putInPaise,
    'Savings worth now': port.worthNowPaise,
    'Calendar Day spent': _p(day.requireValue.spent ?? 0),
    'Calendar Week due': _p(week.requireValue.dueTotal),
  };
}

/// November's private (just me) day-to-day spends, by person, in paise.
Future<Map<String, int>> _privateSpends(AppDatabase db) async {
  final out = {'Saba': 0, 'Ancy': 0};
  for (final r
      in await db
          .customSelect(
            'SELECT paid_by, amount, expense_date FROM local_expenses '
            'WHERE split_ratio < 0 AND is_transfer = 0;',
          )
          .get()) {
    final at = DateTime.fromMillisecondsSinceEpoch(
      r.read<int>('expense_date') * 1000,
    );
    if (at.year != 2026 || at.month != 11) continue;
    final who = r.read<String>('paid_by') == p12Saba ? 'Saba' : 'Ancy';
    out[who] = out[who]! + _p(r.read<double>('amount'));
  }
  return out;
}

Set<String> _billIds(ProviderContainer c) {
  final o = c.read(v3CurrentBillsPageOverviewProvider);
  return {
    for (final g in [...o.stillToGoGroups, ...o.paidGroups])
      for (final i in g.items) i.subscription.id,
  };
}

Set<String> _loanIds(ProviderContainer c) => {
  for (final l in c.read(v3ViewLoansOverviewProvider).runningLoans)
    l.subscription.id,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v315k_');
    addTearDown(() => dir.delete(recursive: true));
  });

  test('1 and 2. nothing lost; on both phones Saba + Ancy = Together on every '
      'page, and a person\'s view is the same on both phones', () async {
    expect(AppDatabase.currentSchemaVersion, 22);
    final file = await phase12V22File(dir, 'phone.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    final before = await _dump(db);
    expect(
      (await db.customSelect('PRAGMA user_version;').getSingle())
          .data
          .values
          .single,
      22,
    );

    final figs = <(_Phone, String?), Map<String, int>>{};
    for (final phone in _Phone.values) {
      for (final who in <String?>[null, 'Saba', 'Ancy']) {
        final c = await _open(db, phone, _viewOf(who, phone));
        if (who == null) {
          expect(c.read(v3SafeActiveHomeCreatorIdProvider), p12Saba);
          expect(
            c.read(v3ViewerCommitmentRoleProvider),
            phone == _Phone.saba
                ? CommitmentWhoPays.you
                : CommitmentWhoPays.ancy,
          );
        }
        figs[(phone, who)] = _figures(c);
        c.dispose();
      }
    }

    for (final phone in _Phone.values) {
      final t = figs[(phone, null)]!;
      final s = figs[(phone, 'Saba')]!;
      final a = figs[(phone, 'Ancy')]!;
      for (final k in t.keys) {
        expect(s[k]! + a[k]!, t[k], reason: '$k on ${phone.name}\'s phone');
      }
    }
    expect(figs[(_Phone.saba, null)]!['Bills a month'], greaterThan(0));
    expect(figs[(_Phone.saba, null)]!['Loans EMIs a month'], greaterThan(0));
    expect(figs[(_Phone.saba, null)]!['Savings put in'], greaterThan(0));
    // A view reads the same on both phones, except each person's private
    // (just me) spends, which only their own phone counts.
    final private = await _privateSpends(db);
    expect(private['Saba'], 470300, reason: "Saba's two private spends");
    for (final who in <String?>[null, 'Saba', 'Ancy']) {
      final onSaba = Map.of(figs[(_Phone.saba, who)]!);
      final onAncy = Map.of(figs[(_Phone.ancy, who)]!);
      final sabaOnly = who == 'Ancy' ? 0 : private['Saba']!;
      final ancyOnly = who == 'Saba' ? 0 : private['Ancy']!;
      expect(
        onSaba.remove('Money spends')! - sabaOnly,
        onAncy.remove('Money spends')! - ancyOnly,
        reason: '${who ?? 'Together'} spends, private ones aside',
      );
      expect(
        onAncy,
        onSaba,
        reason: '${who ?? 'Together'} reads the same on both phones',
      );
    }

    // Opening every page in every view on both phones wrote nothing.
    final after = await _dump(db);
    expect(after.keys, before.keys);
    for (final t in before.keys) {
      expect(after[t], before[t], reason: t);
    }
    await db.close();
  }, timeout: const Timeout(Duration(minutes: 4)));

  test(
    '3. a bill, a loan and a saving saved by each person read as the same '
    'person on both phones and land in that person\'s view on both',
    () async {
      final file = await phase12V22File(dir, 'phone.sqlite');
      final db = AppDatabase(NativeDatabase(file));

      // Saved through the real writers: on [by]'s phone, the form's pick is
      // [chip] (You = the person holding the phone).
      final rows = <(String id, String by, String savedAs, String truth)>[];
      var n = 0;
      for (final by in _Phone.values) {
        final c = await _open(db, by);
        final role = c.read(v3ViewerCommitmentRoleProvider);
        final owner = by == _Phone.saba ? 'Saba' : 'Ancy';
        final other = by == _Phone.saba ? 'Ancy' : 'Saba';
        for (final (chip, savedAs, truth) in [
          (CommitmentWhoPays.you, 'You', owner),
          (CommitmentWhoPays.ancy, other, other),
          (CommitmentWhoPays.both, 'Both', 'Both'),
        ]) {
          n++;
          final bill = 'k_bill_${by.name}_${chip.name}';
          final loan = 'k_loan_${by.name}_${chip.name}';
          final save = 'k_save_${by.name}_${chip.name}';
          final ctl = c.read(commitmentsControllerProvider);
          await ctl.addBill(
            id: bill,
            name: 'K bill $n',
            amount: 1000.0 + n * 100,
            // Still to go in November (the month the Bills page opens on).
            dueDay: 30,
            whoPays: chip,
            nowOverride: _now,
          );
          await ctl.addLoan(
            id: loan,
            name: 'K loan $n',
            loanType: CommitmentLoanType.bank,
            lender: 'HDFC',
            amount: 2000.0 + n * 100,
            dueDay: 20,
            whoPays: chip,
            totalInstallments: 24,
            paidInstallments: 1,
            firstEmiMonth: '2026-10',
            nowOverride: _now,
          );
          // The Savings form turns its chip into the household word.
          await c
              .read(savingsRepositoryProvider)
              .addOneTimeSaving(
                id: save,
                homeId: p12Home,
                actorId: by == _Phone.saba ? p12Saba : p12Ancy,
                kindKey: 'fixed_deposit',
                heldWith: 'SBI',
                amount: 3000 + n * 100,
                onDate: '2026-11-20',
                putInBy: savingPutInByForViewerRole(switch (chip) {
                  CommitmentWhoPays.you => SavingPutInBy.you,
                  CommitmentWhoPays.ancy => SavingPutInBy.ancy,
                  CommitmentWhoPays.both => SavingPutInBy.both,
                }, role),
                nowOverride: _now,
              );
          await _settle();
          rows.add((bill, owner, savedAs, truth));
          rows.add((loan, owner, savedAs, truth));
          rows.add((save, owner, savedAs, truth));
        }
        c.dispose();
      }
      expect(rows.length, 18);

      // Each phone, each view: which of the new rows it shows.
      final inView = <(_Phone, String), Set<String>>{};
      final putIn = <(_Phone, String), int>{};
      for (final phone in _Phone.values) {
        for (final who in ['Saba', 'Ancy']) {
          final c = await _open(db, phone, _viewOf(who, phone));
          inView[(phone, who)] = {..._billIds(c), ..._loanIds(c)};
          putIn[(phone, who)] = c
              .read(v3ViewPortfolioSummaryProvider)
              .putInPaise;
          c.dispose();
        }
      }

      String person(Object who, _Phone phone) {
        final owner = phone == _Phone.saba ? 'Saba' : 'Ancy';
        final other = phone == _Phone.saba ? 'Ancy' : 'Saba';
        return switch (who) {
          CommitmentWhoPays.you || SavingPutInBy.you => owner,
          CommitmentWhoPays.ancy || SavingPutInBy.ancy => other,
          _ => 'Both',
        };
      }

      for (final (id, by, savedAs, truth) in rows) {
        final label = '$id (saved by $by as $savedAs)';
        if (id.startsWith('k_save_')) {
          final e = await (db.select(
            db.localSavingEntries,
          )..where((t) => t.id.equals(id))).getSingle();
          for (final phone in _Phone.values) {
            final role = phone == _Phone.saba
                ? CommitmentWhoPays.you
                : CommitmentWhoPays.ancy;
            expect(
              person(
                savingPutInByForViewerRole(
                  SavingPutInBy.fromWire(e.putInBy),
                  role,
                ),
                phone,
              ),
              truth,
              reason: '$label on ${phone.name}\'s phone',
            );
          }
          continue;
        }
        final sub = (await db.getSubscriptionById(id))!;
        for (final phone in _Phone.values) {
          final who = resolveWhoPaysForViewer(
            whoPays: sub.whoPays,
            paidBy: sub.paidBy,
            createdBy: sub.createdBy,
            viewerId: phone == _Phone.saba ? p12Saba : p12Ancy,
            homeCreatorId: p12Saba,
          );
          expect(person(who, phone), truth, reason: '$label on ${phone.name}');
          for (final p in ['Saba', 'Ancy']) {
            expect(
              inView[(phone, p)]!.contains(id),
              truth == p || truth == 'Both',
              reason: '$label in $p\'s view on ${phone.name}\'s phone',
            );
          }
        }
      }
      // Savings: each person's view puts in the same on both phones.
      for (final p in ['Saba', 'Ancy']) {
        expect(putIn[(_Phone.ancy, p)], putIn[(_Phone.saba, p)], reason: p);
      }
      await db.close();
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );

  test(
    '4. a legacy custom split keeps its amounts on both phones; Who pays the '
    'EMIs and Who put it in add up to the totals above them on both',
    () async {
      final file = await phase12V22File(dir, 'phone.sqlite');
      final db = AppDatabase(NativeDatabase(file));
      const split = '{"you":20000,"ancy":12000}';
      await db.customStatement(
        "UPDATE local_subscriptions SET who_pays = 'both', paid_by = 'split', "
        "split_json = '$split' WHERE id = 'bill_rent';",
      );
      double? rent(ProviderContainer c) {
        final o = c.read(v3CurrentBillsPageOverviewProvider);
        for (final g in [...o.stillToGoGroups, ...o.paidGroups]) {
          for (final i in g.items) {
            if (i.subscription.id == 'bill_rent') return i.amount;
          }
        }
        return null;
      }

      for (final phone in _Phone.values) {
        for (final (who, want) in <(String?, double)>[
          (null, 32000),
          ('Saba', 20000),
          ('Ancy', 12000),
        ]) {
          final c = await _open(db, phone, _viewOf(who, phone));
          expect(
            rent(c),
            want,
            reason: '${who ?? 'Together'} on ${phone.name}',
          );
          if (who == null) {
            final loans = c.read(v3LoansOverviewProvider);
            final emis = c.read(v3LoansWhoPaysProvider)!;
            expect(
              _p(emis.viewer.monthlyEmis) + _p(emis.partner.monthlyEmis),
              _p(loans.monthlyEmis),
            );
            expect(
              _p(emis.viewer.leftToPay) + _p(emis.partner.leftToPay),
              _p(loans.leftToPay),
            );
            final sides = c.read(v3SavingWhoPutInSidesProvider)!;
            expect(
              _p(sides.viewer) + _p(sides.partner),
              c.read(v3PortfolioSummaryProvider).putInPaise,
            );
          }
          c.dispose();
        }
      }
      expect((await db.getSubscriptionById('bill_rent'))!.splitJson, split);
      await db.close();
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
