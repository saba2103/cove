// V3.12l item 4: the figure dump shared by 3.0.0 (1df0810d) and HEAD.
//
// This file must compile at both commits: it reads only providers, fields and
// helpers that exist with the same name and signature at 1df0810d. It is
// copied unchanged into a worktree of 1df0810d to write
// `test/v3/fixtures/phase12_figures_3_0_0.json`, and read at HEAD by
// `test/v3/v3_phase12_release_data_test.dart`.
//
// The data: V3.10i's lived-in phone (`seedV21Phone`: spends, budgets, bills,
// loans, SIPs, goals, incomes, papers, mood, lists, habits, plans, routines)
// plus a by-you bill, a by-you loan and a by-you SIP left unpaid (so bills,
// EMIs and savings are missed) and a sofa that puts November over budget,
// opened once by v22 (as a 3.0.0 phone holds it).
import 'dart:convert';
import 'dart:io';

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
import 'package:cove/v3/commitments/commitment_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_layout_controller.dart';
import 'package:cove/v3/home/v3_home_savings_data.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/savings/saving_providers.dart';
import 'package:cove/v3/spends/spend_providers.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw3;

import '../drift/generated/schema.dart';
import '../v3/v3_phase10_release_data_test.dart' show seedV21Phone;

const String p12Home = 'home_1'; // the home of seedV21Phone
const String p12Saba = 'user_saba'; // creates the home: the viewer is "you"
const String p12Ancy = 'user_ancy';
final Uint8List _homeKey =
    Uint8List.fromList(List<int>.generate(32, (i) => 90 + i));

/// The fixed clocks the figures are read at: July (bills marked missed),
/// late November (over budget), 5 Dec, 20 Dec (December's by-you bill, EMI
/// and SIP missed) and 20 Jan (two months of the by-you SIP missed).
final List<DateTime> p12Clocks = <DateTime>[
  DateTime(2026, 7, 20, 10),
  DateTime(2026, 11, 28, 10),
  DateTime(2026, 12, 5, 10),
  DateTime(2026, 12, 20, 10),
  DateTime(2027, 1, 20, 10),
];

int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
String _mm(int m) => m.toString().padLeft(2, '0');

/// What Phase 12 adds to the lived-in phone so something is missed and a
/// month is over budget. Raw v21 columns only.
void seedPhase12Extras(dynamic raw) {
  void ins(String table, Map<String, Object?> row) => raw.execute(
        'INSERT INTO "$table" (${row.keys.map((k) => '"$k"').join(', ')}) '
        'VALUES (${List.filled(row.length, '?').join(', ')})',
        row.values.toList(),
      );
  final made = DateTime.utc(2026, 1, 3, 9);

  // November goes over budget (65,500).
  ins('local_expenses', {
    'id': 'sp_sofa', 'home_id': p12Home, 'title': 'Sofa', 'amount': 48000.0,
    'paid_by': p12Saba, 'split_ratio': 0.5,
    'expense_date': _sec(DateTime.utc(2026, 11, 14, 11)), 'category': 'home',
    'is_transfer': 0, 'created_at': _sec(DateTime.utc(2026, 11, 14, 11)),
  });

  // A by-you bill paid by hand to October; one shared bill paid to November.
  for (final (id, name, amount, who, day, lastPaid) in [
    ('bill_water', 'Water', 800.0, 'you', 4, 10),
    ('bill_school', 'School bus', 3200.0, 'both', 18, 11),
  ]) {
    ins('local_subscriptions', {
      'id': id, 'home_id': p12Home, 'name': name, 'amount': amount,
      'currency': 'INR', 'billing_cycle': 'monthly',
      'next_billing_date': _sec(DateTime.utc(2026, 12, day)),
      'category': 'utilities', 'is_active': 1, 'is_private': 0,
      'created_by': p12Saba, 'created_at': _sec(made), 'kind': 'bill',
      'due_day': day, 'marked_how': 'manual', 'who_pays': who,
      'remind_days_before': 1,
    });
    for (var m = 1; m <= lastPaid; m++) {
      final due = '2026-${_mm(m)}-${_mm(day)}';
      ins('local_commitment_payments', {
        'id': 'pay_${id}_$m', 'subscription_id': id, 'due_on': due,
        'state': 'paid', 'paid_on': due, 'amount': amount, 'source': 'exact',
        'marked_by': p12Saba, 'marked_at': _sec(DateTime.parse('${due}T20:00:00Z')),
      });
    }
  }

  // A by-you gold loan paid by hand from March to October.
  ins('local_subscriptions', {
    'id': 'loan_gold', 'home_id': p12Home, 'name': 'Gold loan', 'amount': 5600.0,
    'currency': 'INR', 'billing_cycle': 'monthly',
    'next_billing_date': _sec(DateTime.utc(2026, 12, 11)), 'category': 'loan',
    'is_active': 1, 'is_private': 0, 'created_by': p12Saba,
    'created_at': _sec(made), 'kind': 'loan', 'loan_type': 'bank',
    'lender': 'Muthoot', 'due_day': 11, 'marked_how': 'manual',
    'who_pays': 'you', 'first_emi_month': '2026-03', 'total_installments': 24,
    'paid_installments': 0, 'loan_amount': 120000.0, 'interest_rate': 11.0,
    'interest_kind': 'reducing',
  });
  for (var m = 3; m <= 10; m++) {
    final due = '2026-${_mm(m)}-11';
    ins('local_commitment_payments', {
      'id': 'pay_loan_gold_$m', 'subscription_id': 'loan_gold', 'due_on': due,
      'state': 'paid', 'paid_on': due, 'amount': 5600.0, 'source': 'exact',
      'marked_by': p12Saba, 'marked_at': _sec(DateTime.parse('${due}T20:00:00Z')),
    });
  }

  // A by-you SIP for the Goa trip, put in by hand to September.
  ins('local_subscriptions', {
    'id': 'sip_byyou', 'home_id': p12Home, 'name': 'Goa RD', 'amount': 3000.0,
    'currency': 'INR', 'billing_cycle': 'monthly',
    'next_billing_date': _sec(DateTime.utc(2026, 12, 8)), 'category': 'SIP',
    'is_active': 1, 'is_private': 0, 'created_by': p12Saba,
    'created_at': _sec(made), 'paid_by': 'you', 'lender': 'SBI', 'due_day': 8,
    'marked_how': 'manual', 'who_pays': 'you',
  });
  ins('local_saving_plans', {
    'subscription_id': 'sip_byyou', 'kind_key': 'fixed_deposit',
    'held_with': 'SBI', 'goal_ref': 'goal_0', 'how_it_goes_in': 'by_you',
    'starts_on': '2026-01-08', 'who_puts_in': 'you',
  });
  for (var m = 1; m <= 9; m++) {
    final due = '2026-${_mm(m)}-08';
    ins('local_commitment_payments', {
      'id': 'pay_sip_byyou_$m', 'subscription_id': 'sip_byyou', 'due_on': due,
      'state': 'paid', 'paid_on': due, 'amount': 3000.0, 'source': 'exact',
      'marked_by': p12Saba, 'marked_at': _sec(DateTime.parse('${due}T12:00:00Z')),
    });
    ins('local_saving_entries', {
      'id': 'put_sip_byyou_$m', 'home_id': p12Home,
      'kind_key': 'fixed_deposit', 'held_with': 'SBI', 'amount': 3000.0,
      'on_date': due, 'source': 'sip', 'subscription_ref': 'sip_byyou',
      'due_on': due, 'goal_ref': 'goal_0', 'put_in_by': 'you',
      'created_at': _sec(DateTime.parse('${due}T12:00:00Z')),
      'created_by': p12Saba,
    });
  }
}

/// The realistic phone as a 3.0.0 phone holds it: seeded at v21, opened once
/// by v22, copied to [dir]/[name]. Returns the file (closed).
Future<File> phase12V22File(Directory dir, String name) async {
  final file = File('${dir.path}/$name');
  final raw = (await SchemaVerifier(GeneratedHelper()).schemaAt(21))
      .rawDatabase as dynamic;
  seedV21Phone(raw);
  seedPhase12Extras(raw);
  raw.execute("VACUUM INTO '${file.path}';");
  raw.close();
  final db = AppDatabase(NativeDatabase(file));
  await db.customSelect('SELECT 1;').get(); // runs v21 -> today's schema once
  await closeAsV22(db);
  return file;
}

/// The columns schema v25 (`V3.21q`) added to `local_accounts`.
const List<String> v25AccountColumns = <String>[
  'account_type',
  'account_note',
  'is_joint',
];

/// Drops what v25 (`V3.21q`) added from the closed file at [path], so a phone
/// built by today's code is a true v24 (or older) phone again.
void dropV25AccountColumns(String path) {
  final r = raw3.sqlite3.open(path);
  try {
    final have = {
      for (final row in r.select("PRAGMA table_info('local_accounts');"))
        row['name'] as String,
    };
    for (final c in v25AccountColumns) {
      if (have.contains(c)) r.execute('ALTER TABLE local_accounts DROP COLUMN $c;');
    }
  } finally {
    r.close();
  }
}

/// Raw `local_accounts` rows (JSON lists of values) as the v25 step leaves
/// them: every value kept, the three new columns appended as null.
List<String> withV25AccountNulls(List<String> rows) => [
      for (final r in rows)
        jsonEncode([...(jsonDecode(r) as List), null, null, null]),
    ];

/// A raw `sqlite_master` dump (JSON lists starting type, name) without the
/// `local_accounts` table row, the one row the v25 step changes.
List<String> withoutAccountsTableSql(List<String> schema) => [
      for (final s in schema)
        if (!s.startsWith('["table","local_accounts"')) s,
    ];

/// Makes the closed file at [path] a true v24 phone (alpha.11, alpha.12).
void asTrueV24(String path) {
  dropV25AccountColumns(path);
  final r = raw3.sqlite3.open(path);
  r.execute('PRAGMA user_version = 24;');
  r.close();
}

/// Closes [db] as a v22 phone: drops what v23 (`V3.18b`) and v24
/// (`V3.20g`) added, so the next open runs the real 22 -> 24 steps. The v25
/// account columns (`V3.21q`) stay (all null), so the v25 step adds nothing
/// here; [dropV25AccountColumns] makes a file a true pre-v25 phone.
Future<void> closeAsV22(AppDatabase db) async {
  await db.customStatement('DROP TABLE IF EXISTS local_file_transfers;');
  await db.customStatement('DROP TABLE IF EXISTS local_unshared_entries;');
  await db.customStatement('PRAGMA user_version = 22;');
  await db.close();
}

// -----------------------------------------------------------------------------
// The container (the same providers the pages watch)
// -----------------------------------------------------------------------------

class _Keys extends HomeKeyStore {
  final Map<String, Uint8List> _k = {};
  @override
  Future<void> saveKey(String homeId, Uint8List key) async => _k[homeId] = key;
  @override
  Future<Uint8List?> getKey(String homeId) async => _k[homeId];
  @override
  Future<List<String>> getAllHomeIds() async => _k.keys.toList();
}

class _Auth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(
        CoveUser(id: p12Saba, email: 'saba@cove.app', displayName: 'Saba'),
      );
}

class _HomeId extends ActiveHomeNotifier {
  @override
  String? build() => p12Home;
}

class _Partner extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() =>
      PartnerProfileState(userId: p12Ancy, displayName: 'Ancy');
}

// Ancy's phone (V3.15k): she is signed in, Saba is her partner.
class _AncyAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(
        CoveUser(id: p12Ancy, email: 'ancy@cove.app', displayName: 'Ancy'),
      );
}

class _AncyPartner extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() =>
      PartnerProfileState(userId: p12Saba, displayName: 'Saba');
}

/// Saba's phone over [db] with the clock pinned at [now], plus [extra].
/// [onAncyPhone] signs Ancy in instead (Saba is her partner).
Future<ProviderContainer> phase12Container(AppDatabase db, DateTime now,
    {List<Override> extra = const <Override>[],
    bool onAncyPhone = false}) async {
  final me = onAncyPhone ? p12Ancy : p12Saba;
  final keys = _Keys();
  await keys.saveKey(p12Home, _homeKey);
  final crypto = SodiumCryptoService();
  final store = LocalStateStoreImpl(db);
  final events = EventStoreImpl(db: db, cryptoService: crypto);
  final engine = SyncEngineImpl(
    eventStore: events,
    localStateStore: store,
    encryptionService: crypto,
    keyStore: keys,
    getCurrentUserId: () => me,
    getActiveHomeId: () => p12Home,
  );
  return ProviderContainer(overrides: <Override>[
    appDatabaseProvider.overrideWithValue(db),
    homeKeyStoreProvider.overrideWithValue(keys),
    sodiumCryptoServiceProvider.overrideWithValue(crypto),
    eventStoreProvider.overrideWithValue(events),
    localStateStoreProvider.overrideWithValue(store),
    syncEngineProvider.overrideWithValue(engine),
    activeHomeIdProvider.overrideWith(_HomeId.new),
    authProvider.overrideWith(onAncyPhone ? _AncyAuth.new : _Auth.new),
    partnerProfileProvider
        .overrideWith(onAncyPhone ? _AncyPartner.new : _Partner.new),
    homeClockNowProvider.overrideWithValue(now),
    ...extra,
  ]);
}

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

String _monthKey(DateTime d) => '${d.year}-${_mm(d.month)}';
String? _iso(DateTime? d) => d?.toIso8601String();

/// Every provider the dump reads, so their streams are open before reading.
List<ProviderListenable<Object?>> _watched(String month, String prev) => [
      homeSignalsProvider,
      homeHeadlineProvider,
      v3HomeHeaderProvider,
      v3SpentWidgetDataProvider,
      v3BillsWidgetDataProvider,
      v3LoanFreeWidgetDataProvider,
      v3SavingsWidgetDataProvider,
      v3GoalWidgetDataProvider,
      v3HomeMissedPaymentProvider,
      v3HomeMissedSavingProvider,
      v3HomePaydayGiveItAJobProvider,
      v3HomeDataProvider,
      v3PaydayProvider,
      v3ViewerCommitmentsDueProvider,
      v3LoansOverviewProvider,
      v3PortfolioSummaryProvider,
      v3ActiveGoalsMathsProvider,
      v3ComingUpSummaryProvider,
      v3MissedSavingItemsProvider,
      v3CurrentMonthSavedFromPayProvider,
      v3EmergencyFundSummaryProvider,
      for (final m in [month, prev]) ...[
        v3MoneyBillsForMonthProvider(m),
        v3MoneyLoansForMonthProvider(m),
        v3MoneySavingsForMonthProvider(m),
        v3IncomeFiguresForMonthProvider(m),
        v3MoneyOverviewSplitForMonthProvider(m),
        v3PayPlanForMonthProvider(m),
        v3MonthSpendTotalsProvider(m),
        v3BillsOverviewForMonthProvider(m),
      ],
    ];

Map<String, Object?> _evaluated(dynamic i) => {
      'id': i.subscription.id,
      'name': i.subscription.name,
      'kind': (i.kind as Enum).name,
      'dueOn': i.dueOn,
      'amount': i.amount,
    };

Map<String, Object?> _sipItem(dynamic i) => {
      'sip': i.sip.subscriptionId,
      'dueOn': i.dueOn,
      'amountPaise': i.amountPaise,
      'goal': i.goalName,
      'isMissed': i.isMissed,
      'isPutIn': i.isPutIn,
      'isSkipped': i.isSkipped,
    };

/// Every figure on Home, Money, Bills, Loans and Savings at [now].
Map<String, Object?> _figuresAt(ProviderContainer c, DateTime now) {
  final month = _monthKey(now);
  final prev = _monthKey(DateTime(now.year, now.month - 1));
  T r<T>(ProviderListenable<T> p) => c.read(p);

  final s = r(homeSignalsProvider);
  final headline = r(homeHeadlineProvider);
  final spent = r(v3SpentWidgetDataProvider);
  final billsW = r(v3BillsWidgetDataProvider);
  final loanW = r(v3LoanFreeWidgetDataProvider);
  final savW = r(v3SavingsWidgetDataProvider);
  final goalW = r(v3GoalWidgetDataProvider);
  final missedCard = r(v3HomeMissedPaymentProvider);
  final missedSaving = r(v3HomeMissedSavingProvider);
  final job = r(v3HomePaydayGiveItAJobProvider);
  final home = {
    'headline': [headline.$1, headline.$2],
    'namesLabel': r(v3HomeHeaderProvider).namesLabel,
    'signals': {
      'slippedEmiCount': s.slippedEmiCount,
      'slippedPaymentCount': s.slippedPaymentCount,
      'totalSlippedCount': s.totalSlippedCount,
      'monthlyBudget': s.monthlyBudget,
      'monthlySpent': s.monthlySpent,
      'isOverBudget': s.isOverBudget,
      'isDayOne': s.isDayOne,
      'hasUnseenMonthReport': s.hasUnseenMonthReport,
      'isPaydayToday': s.isPaydayToday,
      'noJobYetAmount': s.noJobYetAmount,
    },
    'spent': {
      'spent': spent.spent,
      'budget': spent.budget,
      'isOverBudget': spent.isOverBudget,
      'filledShare': spent.filledShare,
    },
    'bills': {
      'state': billsW.state.name,
      'leftAmount': billsW.leftAmount,
      'totalMonthAmount': billsW.totalMonthAmount,
      'monthName': billsW.monthName,
      'next': billsW.nextCommitment?.id,
      'dueDate': _iso(billsW.dueDate),
      'upcomingBillCount': billsW.upcomingBillCount,
      'firstUpcomingBillName': billsW.firstUpcomingBillName,
    },
    'loanFree': loanW == null
        ? null
        : {
            'remainingAmount': loanW.remainingAmount,
            'totalAmount': loanW.totalAmount,
            'lastInstalmentMonth': _iso(loanW.lastInstalmentMonth),
            'candleCounts': loanW.candleCounts,
            'paidCandleCount': loanW.paidCandleCount,
          },
    'savings': savW == null
        ? null
        : {'savedSoFar': savW.savedSoFar, 'savedThisMonth': savW.savedThisMonth},
    'goals': goalW == null
        ? null
        : [
            for (final g in goalW.goals)
              {
                'goalId': g.goalId, 'name': g.name, 'putIn': g.putIn,
                'target': g.target, 'progress': g.progress,
                'nextShare': g.nextShare, 'byWhen': g.byWhenLabel,
              },
          ],
    'missedPayment': missedCard == null
        ? null
        : {
            'id': missedCard.oldestCommitment.id,
            'dueDate': _iso(missedCard.dueDate),
            'totalCount': missedCard.totalCount,
          },
    'missedSaving': missedSaving == null ? null : _sipItem(missedSaving),
    'giveItAJob': job == null
        ? null
        : {'month': job.month, 'unplanned': job.unplannedAmount},
  };

  Map<String, Object?> moneyFor(String m) {
    final b = r(v3MoneyBillsForMonthProvider(m));
    final l = r(v3MoneyLoansForMonthProvider(m));
    final sv = r(v3MoneySavingsForMonthProvider(m));
    final inc = r(v3IncomeFiguresForMonthProvider(m));
    final split = r(v3MoneyOverviewSplitForMonthProvider(m));
    final plan = r(v3PayPlanForMonthProvider(m));
    final t = r(v3MonthSpendTotalsProvider(m));
    return {
      'bills': {
        'total': b.total, 'left': b.left, 'billCount': b.billCount,
        'next': b.nextBill == null
            ? null
            : [b.nextBill!.id, b.nextBill!.amount, _iso(b.nextBill!.dueDate)],
        'nextUpcomingDueDate': _iso(b.nextUpcomingDueDate),
        'isAllPaid': b.isAllPaid,
      },
      'loans': {
        'emisPerMonth': l.emisPerMonth, 'emisLeft': l.emisLeft,
        'loanFreeDate': _iso(l.loanFreeDate), 'activeLoanCount': l.activeLoanCount,
        'remainingBalance': l.remainingBalance, 'totalBalance': l.totalBalance,
      },
      'savings': {
        'savedThisMonth': sv.savedThisMonth, 'savedSoFar': sv.savedSoFar,
        'hasData': sv.hasData,
      },
      'income': {
        'incomeThisMonth': inc.incomeThisMonth,
        'expectedThisMonth': inc.expectedThisMonth,
        'regularPay': inc.regularPay,
        'countLine': inc.countLine,
      },
      'split': {
        'incomeLanded': split.incomeLanded, 'left': split.left,
        'saved': split.saved, 'others': split.others, 'loans': split.loans,
        'bills': split.bills, 'expenses': split.expenses,
        'billsShare': split.billsSharePercent,
        'loansShare': split.loansSharePercent,
        'otherShare': split.otherSharePercent,
      },
      'payPlan': {
        'regularPay': plan.regularPay, 'bills': plan.bills, 'loans': plan.loans,
        'spendBudget': plan.spendBudget, 'savings': plan.savings,
        'plannedTotal': plan.plannedTotal, 'noJobYet': plan.noJobYet,
        'overshoot': plan.overshoot,
      },
      'spends': {
        'spendCount': t.spendCount, 'spent': t.spent, 'budget': t.budget,
        'left': t.left, 'overBy': t.overBy, 'isOverBudget': t.isOverBudget,
        'isHeadingOver': t.isHeadingOver, 'pace': t.pace, 'keepTo': t.keepTo,
        'dailyBudget': t.dailyBudget,
        'isAheadOfProRataPace': t.isAheadOfProRataPace,
        'runsOutDate': _iso(t.runsOutDate), 'ranOutDate': _iso(t.ranOutDate),
      },
    };
  }

  final payday = r(v3PaydayProvider);

  Map<String, Object?> billsFor(String m) {
    final o = r(v3BillsOverviewForMonthProvider(m));
    List<Object?> groups(List<dynamic> gs) => [
          for (final g in gs)
            {
              'date': g.dateCapsPrefix,
              'status': g.statusCapsSuffix,
              'dayTotal': g.dayTotal,
              'items': [
                for (final i in g.items)
                  [i.subscription.id, i.amount, i.isPaid, i.isMissed],
              ],
            },
        ];
    return {
      'billsPerMonth': o.billsPerMonth,
      'leftThisMonth': o.leftThisMonth,
      'paidSoFarThisMonth': o.paidSoFarThisMonth,
      'totalThisMonth': o.totalThisMonth,
      'toGoCount': o.toGoCount,
      'paidCount': o.paidCount,
      'scheduledCount': o.scheduledCount,
      'nextBillLabel': o.nextBillLabel,
      'heroSubline': o.heroSubline,
      'stillToGo': groups(o.stillToGoGroups),
      'paid': groups(o.paidGroups),
    };
  }

  final due = r(v3ViewerCommitmentsDueProvider);
  final loans = r(v3LoansOverviewProvider);
  final portfolio = r(v3PortfolioSummaryProvider);
  final goals = r(v3ActiveGoalsMathsProvider);
  final comingUp = r(v3ComingUpSummaryProvider);
  final fromPay = r(v3CurrentMonthSavedFromPayProvider);
  final ef = r(v3EmergencyFundSummaryProvider);

  return {
    'now': now.toIso8601String(),
    'home': home,
    'money': {
      month: moneyFor(month),
      prev: moneyFor(prev),
      'payday': {
        'kind': payday.kind.name, 'label': payday.label, 'days': payday.days,
        'nextDate': _iso(payday.nextDate), 'valueLabel': payday.valueLabel,
        'countsForMonth': payday.countsForMonth,
      },
    },
    'billsPage': {
      month: billsFor(month),
      prev: billsFor(prev),
      'missedBills': [for (final i in due.missedBills) _evaluated(i)],
      'missedLoans': [for (final i in due.missedLoans) _evaluated(i)],
    },
    'loansPage': {
      'activeLoanCount': loans.activeLoanCount,
      'monthlyEmis': loans.monthlyEmis,
      'leftToPay': loans.leftToPay,
      'totalPayable': loans.totalPayable,
      'paidSoFar': loans.paidSoFar,
      'paidBackPercent': loans.paidBackPercent,
      'latestEndMonth': loans.latestEndMonth,
      'loanFreeMonth': loans.loanFreeMonth,
      'maxEmisLeft': loans.maxEmisLeft,
      'missedLoanCount': loans.missedLoanCount,
      'oldestMissedLoan':
          loans.oldestMissedLoan == null ? null : _evaluated(loans.oldestMissedLoan),
      'running': [
        for (final l in loans.runningLoans)
          [
            l.subscription.id, l.paidInstallments, l.leftInstallments,
            l.leftToPay, l.paidSoFar, l.endMonth, _iso(l.nextDueDate),
          ],
      ],
    },
    'savingsPage': {
      'portfolio': {
        'grossPutInPaise': portfolio.grossPutInPaise,
        'usedPaise': portfolio.usedPaise,
        'putInPaise': portfolio.putInPaise,
        'worthNowPaise': portfolio.worthNowPaise,
        'grownPaise': portfolio.grownPaise,
        'grownPctRounded': portfolio.grownPctRounded,
        'activeKindCount': portfolio.activeKindCount,
      },
      'goals': [
        for (final g in goals)
          {
            'id': g.id, 'putInPaise': g.putInPaise, 'targetPaise': g.targetPaise,
            'leftPaise': g.leftToPutInPaise, 'percent': g.percentThere,
            'everyMonthPaise': g.everyMonthPaise, 'monthsLeft': g.monthsLeft,
            'doneBy': g.doneByMonthKey, 'behind': g.behindCount,
            'isReached': g.isReached,
          },
      ],
      'comingUp': {
        'thisMonthOpenTotalPaise': comingUp.thisMonthOpenTotalPaise,
        'nextMonthTotalPaise': comingUp.nextMonthTotalPaise,
        'display': [for (final i in comingUp.displayItems) _sipItem(i)],
        'missedThisMonth': [
          for (final i in comingUp.missedThisMonthItems) _sipItem(i),
        ],
      },
      'missed': [for (final i in r(v3MissedSavingItemsProvider)) _sipItem(i)],
      'savedFromPay': {
        'savedPaise': fromPay.savedPaise,
        'shareOfPayPct': fromPay.shareOfPayPct,
        'line': fromPay.line,
      },
      'emergencyFund': ef == null
          ? null
          : {
              'savedPaise': ef.savedPaise,
              'goalTargetPaise': ef.goalTargetPaise,
              'coverageLabel': ef.coverageLabel,
            },
    },
  };
}

/// Every figure at every clock in [p12Clocks], over the database [file].
Future<Map<String, Object?>> phase12Figures(File file) async {
  final out = <String, Object?>{};
  for (final now in p12Clocks) {
    final db = AppDatabase(NativeDatabase(file));
    final c = await phase12Container(db, now);
    final month = _monthKey(now);
    final prev = _monthKey(DateTime(now.year, now.month - 1));
    for (final p in _watched(month, prev)) {
      c.listen(p, (_, _) {});
    }
    await _settle();
    out[now.toIso8601String()] = _figuresAt(c, now);
    c.dispose();
    await db.close();
  }
  return out;
}

// -----------------------------------------------------------------------------
// Home layouts
// -----------------------------------------------------------------------------

List<Object?> layoutItems(HomeLayoutState s) =>
    [for (final i in s.items) [i.kind.name, i.size.name, i.options]];

/// The Home layouts a 3.0.0 phone holds: the default (no row) and one made
/// with the real Edit Home calls (Spent moved down twice, To-do and Big days
/// removed, a habit picked). Returns the default items, the stored
/// `layout_json` exactly as written and the items it reads back as.
Future<Map<String, Object?>> phase12Layouts(File file) async {
  final db = AppDatabase(NativeDatabase(file));
  final c = await phase12Container(db, p12Clocks[2]);
  c.listen(v3HomeLayoutProvider, (_, _) {});
  c.listen(v3HomeDataProvider, (_, _) {});
  await _settle();
  final defaults = c.read(v3HomeLayoutProvider);
  final n = c.read(v3HomeLayoutProvider.notifier);
  // One edit at a time, as a person makes them (each lands before the next).
  await n.moveWidgetLater(HomeWidgetKind.spent, c.read(v3HomeDataProvider));
  await _settle();
  await n.moveWidgetLater(HomeWidgetKind.spent, c.read(v3HomeDataProvider));
  await _settle();
  await n.removeWidget(HomeWidgetKind.todo);
  await _settle();
  await n.removeWidget(HomeWidgetKind.bigDays);
  await _settle();
  await n.setWidgetOption(HomeWidgetKind.habit, 'habitId', 'h_walk');
  await _settle();
  final row = await db.watchHomeLayout(p12Home, p12Saba).first;
  final custom = c.read(v3HomeLayoutProvider);
  c.dispose();
  await db.close();
  return {
    'defaultItems': layoutItems(defaults),
    'defaultHasRow': defaults.hasPersistedRow,
    'customStoredJson': row?.layoutJson,
    'customItems': layoutItems(custom),
    'registryDefaultOrder': [
      for (final k in HomeWidgetRegistry.defaultOrder) k.name,
    ],
    'registrySizes': {
      for (final k in HomeWidgetRegistry.defaultOrder)
        k.name: HomeWidgetRegistry.specFor(k).size.name,
    },
  };
}
