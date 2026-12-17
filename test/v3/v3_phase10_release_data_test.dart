// V3.10i item 5: Phase 10 data safety (schema v21 -> v22, commits
// b0b0b2c2..67463436).
// 1. A lived-in v21 phone, copied to a file and opened by v22: every row of
//    every table kept, every salary reads 'same_month', and Income, Money,
//    Reports and Home show the same numbers before and after.
// 2. Backups made at v15..v21 restore on v22 with every row and value.
// 3. A v22 backup opened by a v21 build is refused with the "newer version"
//    message before anything on that phone changes.
// 4. A v21 phone and a v22 phone exchange every Phase 10 change (salary paid
//    for, Home photo, category rename and remove, SIP edit and delete) and
//    v21-shaped events: nothing throws, no spend, bill, loan, income or
//    saving is lost.
// 5. The Phase 10 relay files (migrations, Edge Function) are exactly the
//    known set.
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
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
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/home_photo_image.dart';
import 'package:cove/v3/home/home_photo_store.dart';
import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import '../helpers/phase12_figures.dart' show v25AccountColumns;
import 'v3_phase8_release_data_test.dart' show seedV20Home, v20Tables;

const String _home = 'home_1'; // the v20 home of seedV20Home
const String _you = 'user_saba';
const String _ancy = 'user_ancy';
const String _newer =
    'This backup was made by a newer version of Cove. Update the app to restore it.';

int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
String _day(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

typedef _Dump = Map<String, List<Map<String, Object?>>>;

/// Every row of every table of a raw `sqlite3` database.
_Dump _rawDump(dynamic raw) => {
      for (final t in v20Tables(raw))
        t: [
          for (final r in raw.select('SELECT * FROM "$t" ORDER BY rowid;') as Iterable)
            Map<String, Object?>.from(r as Map),
        ],
    };

Future<_Dump> _dbDump(AppDatabase db) async {
  final tables = [
    for (final r in await db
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

int _rows(_Dump d) => d.values.fold<int>(0, (n, t) => n + t.length);

/// Columns a build before v22 never had. The generated v15..v20 snapshots
/// carry them (`createTable` there uses today's table), a real phone did not.
const Set<String> _v22IncomeColumns = {'paid_for', 'paid_for_from'};

_Dump _withoutV22Columns(_Dump d) => {
      for (final e in d.entries)
        e.key: e.key != 'local_incomes'
            ? e.value
            : [
                for (final r in e.value)
                  {
                    for (final c in r.entries)
                      if (!_v22IncomeColumns.contains(c.key)) c.key: c.value,
                  },
              ],
    };

/// Empty values the restore of a pre-v20 / pre-v21 backup fills in, as the
/// v20 and v21 migrations do (`BackupSnapshotService.restore`).
const Map<String, Set<String>> _restoreBackfills = {
  'local_routine_events': {'frequency'},
  'local_habits': {'started_on'},
  'local_lists': {'sort_order'},
  'local_list_items': {'sort_order'},
};

/// [after] holds every row of [before], in order, with every value it had.
/// Columns [after] has and [before] did not are ignored (new defaults), and
/// so are empty [backfilled] values.
int _expectKept(
  _Dump before,
  _Dump after, {
  Set<String> grown = const {},
  Map<String, Set<String>> backfilled = const {},
}) {
  var n = 0;
  for (final t in before.keys) {
    expect(after.containsKey(t), isTrue, reason: '$t is gone');
    final b = before[t]!;
    final a = after[t]!;
    if (grown.contains(t)) {
      expect(a.length, greaterThanOrEqualTo(b.length), reason: t);
    } else {
      expect(a, hasLength(b.length), reason: t);
    }
    for (var i = 0; i < b.length; i++) {
      for (final k in b[i].keys) {
        expect(a[i].containsKey(k), isTrue, reason: '$t.$k dropped');
      }
      final filled = backfilled[t] ?? const <String>{};
      bool skip(String k) =>
          filled.contains(k) && (b[i][k] == null || b[i][k] == '' || b[i][k] == 0);
      expect(
        {for (final k in b[i].keys) if (!skip(k)) k: a[i][k]},
        equals({for (final k in b[i].keys) if (!skip(k)) k: b[i][k]}),
        reason: '$t row $i',
      );
      n++;
    }
  }
  return n;
}

// -----------------------------------------------------------------------------
// The lived-in v21 phone
// -----------------------------------------------------------------------------

const List<String> _spendCats = [
  'groceries', 'Books', 'Books • Novel', 'Pets', 'Gifts', 'eatingOut', 'fuel', 'home',
];

/// A v21 phone after a year of use: the v20 home of V3.8m (lists, habits,
/// plans, routines, 120 spends) plus Phase 3..9 money and More rows, custom
/// categories on spends, bills and budgets, and Mood photos.
void seedV21Phone(dynamic raw) {
  seedV20Home(raw);
  void ins(String table, Map<String, Object?> row) => raw.execute(
        'INSERT INTO "$table" (${row.keys.map((k) => '"$k"').join(', ')}) '
        'VALUES (${List.filled(row.length, '?').join(', ')})',
        row.values.toList(),
      );
  final made = DateTime.utc(2026, 1, 3, 9);

  // Accounts.
  for (var i = 0; i < 3; i++) {
    ins('local_accounts', {
      'id': 'acc_$i', 'home_id': _home, 'kind': i == 2 ? 'card' : 'bank',
      'nickname': ['HDFC', 'SBI', 'Amex'][i], 'last4': '${4321 + i}',
      'owner_user_id': i.isEven ? _you : _ancy, 'statement_day': i == 2 ? 12 : null,
      'due_day': i == 2 ? 2 : null, 'created_at': _sec(made), 'created_by': _you,
      'updated_at': _sec(made),
    });
  }

  // 300 more spends across the year: custom categories, private and
  // transfers among them.
  for (var i = 0; i < 300; i++) {
    final at = DateTime.utc(2026, 1, 1, 10).add(Duration(hours: i * 27));
    ins('local_expenses', {
      'id': 'sp_${i.toString().padLeft(3, '0')}', 'home_id': _home, 'title': 'Shop $i',
      'amount': 85.0 + (i * 53) % 4200, 'paid_by': i % 3 == 0 ? _ancy : _you,
      'split_ratio': i % 17 == 0 ? -1.0 : (i % 5 == 0 ? 0.0 : 0.5),
      'expense_date': _sec(at), 'category': _spendCats[i % _spendCats.length],
      'payment_method': i.isEven ? 'upi' : null, 'is_transfer': i % 41 == 0 ? 1 : 0,
      'created_at': _sec(at), 'account_ref': i % 4 == 0 ? 'acc_${i % 3}' : null,
    });
  }

  // Budgets with custom categories, every month.
  for (var m = 1; m <= 12; m++) {
    ins('local_budget_months', {
      'home_id': _home, 'month': '2026-${m.toString().padLeft(2, '0')}',
      'total': 60000.0 + m * 500,
      'category_json': encodeBudgetCategoryMap({'Books': 2000.0 + m, 'Pets': 1500.0, 'groceries': 9000.0}),
      'updated_at': _sec(made), 'updated_by': _you,
    });
  }

  // Bills and subscriptions (some in custom categories), loans, SIPs.
  final bills = [
    ('bill_rent', 'Rent', 32000.0, 'bill', 'home', 1),
    ('bill_power', 'Power', 2400.0, 'bill', 'utilities', 6),
    ('bill_net', 'Internet', 999.0, 'bill', 'utilities', 9),
    ('bill_phone', 'Phone', 599.0, 'bill', 'utilities', 12),
    ('bill_maid', 'Help', 6000.0, 'bill', 'home', 3),
    ('sub_kindle', 'Kindle', 169.0, 'subscription', 'Books', 15),
    ('sub_audible', 'Audible', 199.0, 'subscription', 'Books', 18),
    ('sub_vet', 'Vet plan', 499.0, 'subscription', 'Pets', 20),
    ('sub_music', 'Music', 119.0, 'subscription', 'entertainment', 22),
    ('sub_gym', 'Gym', 1500.0, 'subscription', 'health', 25),
  ];
  for (final (id, name, amount, kind, cat, day) in bills) {
    ins('local_subscriptions', {
      'id': id, 'home_id': _home, 'name': name, 'amount': amount, 'currency': 'INR',
      'billing_cycle': 'monthly', 'next_billing_date': _sec(DateTime.utc(2026, 12, day)),
      'category': cat, 'is_active': 1, 'is_private': 0, 'created_by': _you,
      'created_at': _sec(made), 'kind': kind, 'due_day': day, 'marked_how': 'auto',
      'who_pays': 'both', 'remind_days_before': 2, 'account_ref': 'acc_0',
    });
  }
  for (var i = 0; i < 4; i++) {
    ins('local_subscriptions', {
      'id': 'loan_$i', 'home_id': _home, 'name': ['Home loan', 'Car', 'Phone EMI', 'Sofa'][i],
      'amount': [42000.0, 15500.0, 4200.0, 2100.0][i], 'currency': 'INR',
      'billing_cycle': 'monthly', 'next_billing_date': _sec(DateTime.utc(2026, 12, 5 + i)),
      'category': 'loan', 'is_active': 1, 'is_private': 0, 'created_by': _ancy,
      'created_at': _sec(made), 'kind': 'loan', 'loan_type': ['home', 'car', 'emi', 'emi'][i],
      'lender': ['HDFC', 'ICICI', 'Bajaj', 'Bajaj'][i], 'due_day': 5 + i, 'marked_how': 'auto',
      'who_pays': 'both', 'first_emi_month': '2025-0${i + 1}', 'total_installments': 12 * (i + 1),
      'paid_installments': 10, 'loan_amount': [4000000.0, 700000.0, 48000.0, 24000.0][i],
      'interest_rate': 8.5 + i, 'interest_kind': 'reducing',
    });
  }
  ins('local_saving_kinds', {
    'id': 'kind_chit', 'home_id': _home, 'key': 'custom_chit', 'name': 'Chit fund',
    'rate_pct': 7.0, 'created_at': _sec(made), 'created_by': _you,
  });
  for (var g = 0; g < 3; g++) {
    ins('local_saving_goals', {
      'id': 'goal_$g', 'home_id': _home, 'name': ['Goa trip', 'Emergency', 'New car'][g],
      'target_amount': [80000.0, 300000.0, 900000.0][g], 'target_month': '2027-0${g + 3}',
      'put_in_by': 'both', 'is_emergency_fund': g == 1 ? 1 : 0, 'started_on': '2026-01-01',
      'created_at': _sec(made), 'created_by': _you, 'updated_at': _sec(made),
    });
  }
  for (var s = 0; s < 5; s++) {
    final id = 'sip_$s';
    ins('local_subscriptions', {
      'id': id, 'home_id': _home, 'name': 'SIP $s', 'amount': 2000.0 + s * 1500,
      'currency': 'INR', 'billing_cycle': 'monthly',
      'next_billing_date': _sec(DateTime.utc(2026, 12, 10 + s)), 'category': 'SIP',
      'is_active': 1, 'is_private': 0, 'created_by': _you, 'created_at': _sec(made),
      'paid_by': 'split', 'financed_through': 'Groww', 'lender': 'Groww',
      'due_day': 10 + s, 'marked_how': 'auto', 'who_pays': 'both',
    });
    ins('local_saving_plans', {
      'subscription_id': id, 'kind_key': s == 4 ? 'custom_chit' : 'mutual_funds',
      'held_with': 'Groww', 'goal_ref': s < 3 ? 'goal_$s' : null, 'how_it_goes_in': 'auto',
      'starts_on': '2026-01-${10 + s}', 'fund_name': 'Fund $s',
      'folio': s.isEven ? '${1000 + s}' : null, 'who_puts_in': 'both',
    });
    for (var m = 1; m <= 11; m++) {
      final due = '2026-${m.toString().padLeft(2, '0')}-${10 + s}';
      ins('local_commitment_payments', {
        'id': 'pay_${id}_$m', 'subscription_id': id, 'due_on': due, 'state': 'paid',
        'paid_on': due, 'amount': 2000.0 + s * 1500, 'source': 'auto', 'marked_by': _you,
        'marked_at': _sec(DateTime.parse('${due}T12:00:00Z')),
      });
      ins('local_saving_entries', {
        'id': 'put_${id}_$m', 'home_id': _home, 'kind_key': s == 4 ? 'custom_chit' : 'mutual_funds',
        'held_with': 'Groww', 'amount': 2000.0 + s * 1500, 'on_date': due, 'source': 'sip',
        'subscription_ref': id, 'due_on': due, 'goal_ref': s < 3 ? 'goal_$s' : null,
        'put_in_by': 'both', 'created_at': _sec(DateTime.parse('${due}T12:00:00Z')),
        'created_by': _you,
      });
    }
  }
  // Bills and loans paid through the year.
  for (final (id, _, amount, _, _, day) in bills.take(5)) {
    for (var m = 1; m <= 11; m++) {
      final due = '2026-${m.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      ins('local_commitment_payments', {
        'id': 'pay_${id}_$m', 'subscription_id': id, 'due_on': due,
        'state': m == 7 ? 'missed' : 'paid', 'paid_on': m == 7 ? null : due,
        'amount': m == 7 ? null : amount, 'source': 'exact', 'marked_by': _ancy,
        'marked_at': _sec(DateTime.parse('${due}T20:00:00Z')),
      });
    }
  }
  for (var i = 0; i < 40; i++) {
    final on = _day(DateTime.utc(2026, 1, 4).add(Duration(days: i * 8)));
    ins('local_saving_entries', {
      'id': 'one_$i', 'home_id': _home, 'kind_key': ['fixed_deposit', 'gold', 'ppf', 'custom_chit'][i % 4],
      'held_with': 'SBI', 'amount': 5000.0 + i * 250, 'on_date': on,
      'source': i % 10 == 9 ? 'used' : 'one_time', 'account_ref': 'acc_1',
      'goal_ref': i % 3 == 0 ? 'goal_${i % 3}' : null, 'put_in_by': i.isEven ? 'you' : 'both',
      'matures_on': i % 4 == 0 ? '2028-01-01' : null, 'note': i % 6 == 0 ? 'Bonus' : null,
      'created_at': _sec(DateTime.parse('${on}T09:00:00Z')), 'created_by': _you,
    });
  }
  for (var i = 0; i < 12; i++) {
    ins('local_saving_values', {
      'id': 'val_$i', 'home_id': _home, 'kind_key': i.isEven ? 'mutual_funds' : 'gold',
      'worth': 40000.0 + i * 3100, 'as_on': '2026-${(i + 1).toString().padLeft(2, '0')}-28',
      'created_at': _sec(made), 'created_by': _you,
    });
  }

  // Incomes: salaries (one stopped, one manual, one on the 31st) and one-time.
  final salaries = [
    ('inc_m0', _you, 28, '2026-01-28', null, 'auto', 'amount', 320000.0),
    ('inc_m1', _ancy, 31, '2026-01-31', null, 'auto', 'total', 190000.0),
    ('inc_m2', _you, 1, '2026-01-01', '2026-06-15', 'auto', 'amount', 90000.0),
    ('inc_m3', _ancy, 5, '2026-02-05', null, 'manual', 'amount', 25000.0),
    ('inc_m4', _you, 15, '2026-04-15', null, 'auto', 'amount', 12000.0),
  ];
  for (final (id, who, day, starts, stopped, how, vis, amount) in salaries) {
    ins('local_incomes', {
      'id': id, 'home_id': _home, 'name': id == 'inc_m3' ? 'Rent in' : 'Salary',
      'kind': 'monthly', 'category': id == 'inc_m3' ? 'Rent' : 'Salary',
      'source': 'Studio $id', 'who_user_id': who, 'day_of_month': day, 'marked_how': how,
      'starts_on': starts, 'stopped_on': stopped, 'visibility': vis,
      'account_ref': 'acc_0', 'goal_ref': id == 'inc_m4' ? 'goal_0' : null,
      'created_at': _sec(made), 'created_by': who, 'updated_at': _sec(made), 'updated_by': who,
    });
    ins('local_income_amounts', {'income_id': id, 'effective_from': starts, 'amount': amount});
    if (id == 'inc_m0') {
      ins('local_income_amounts', {
        'income_id': id, 'effective_from': '2026-09-01', 'amount': 345000.0,
        'updated_at': _sec(made), 'updated_by': _you,
      });
    }
  }
  for (var m = 2; m <= 11; m++) {
    final month = '2026-${m.toString().padLeft(2, '0')}';
    ins('local_income_receipts', {
      'income_id': 'inc_m3', 'month': month, 'state': m == 4 ? 'skipped' : 'landed',
      'landed_on': m == 4 ? null : '$month-0${m % 3 + 5}', 'amount': m == 4 ? null : 25000.0 + m * 100,
      'marked_by': _ancy, 'updated_at': _sec(made),
    });
  }
  ins('local_income_receipts', {
    'income_id': 'inc_m0', 'month': '2026-11', 'state': 'landed', 'landed_on': '2026-11-26',
    'amount': 346000.0, 'marked_by': _you,
  });
  for (var i = 0; i < 20; i++) {
    final on = _day(DateTime.utc(2026, 1, 9).add(Duration(days: i * 17)));
    final id = 'inc_o$i';
    ins('local_incomes', {
      'id': id, 'home_id': _home, 'name': 'Gig $i', 'kind': 'one_time',
      'category': i.isEven ? 'Freelance' : 'Gift', 'source': 'Client $i',
      'who_user_id': i % 3 == 0 ? _ancy : _you, 'received_on': on,
      'visibility': i % 5 == 0 ? 'total' : 'amount', 'note': i % 4 == 0 ? 'Logo' : null,
      'created_at': _sec(made), 'created_by': _you, 'updated_at': _sec(made), 'updated_by': _you,
    });
    ins('local_income_amounts', {'income_id': id, 'effective_from': on, 'amount': 4000.0 + i * 900});
  }

  // Documents: default folders (v20 -> v21 adds them), papers with files.
  const folders = ['IDs', 'Home', 'Car', 'Health', 'Money', 'Work', 'Pets', 'Other'];
  for (var f = 0; f < folders.length; f++) {
    ins('local_doc_folders', {
      'id': 'fold_$f', 'home_id': _home, 'name': folders[f], 'sort_order': f, 'is_default': 1,
    });
  }
  for (var p = 0; p < 12; p++) {
    final at = _sec(DateTime.utc(2026, 3, 1 + p));
    ins('local_papers', {
      'id': 'paper_$p', 'home_id': _home, 'folder_id': 'fold_${p % 8}', 'name': 'Paper $p',
      'owner_member_id': p.isEven ? _you : _ancy, 'visibility': p % 3 == 0 ? 'justOwner' : 'both',
      'ends_on': p % 4 == 0 ? '2027-0${p % 9 + 1}-01' : null, 'created_at': at, 'updated_at': at,
    });
    ins('local_paper_versions', {
      'id': 'ver_$p', 'paper_id': 'paper_$p', 'is_current': 1, 'added_at': at,
    });
    for (var i = 0; i < 2; i++) {
      ins('local_paper_files', {
        'id': 'pf_${p}_$i', 'version_id': 'ver_$p', 'position': i,
        'local_path': 'papers/$_home/paper_$p/pf_${p}_$i.cvf', 'bytes': 120000 + p * 10 + i,
        'mime': 'image/jpeg',
      });
    }
  }

  // Mood: two people, 45 days, photos and voice notes.
  for (var d = 0; d < 45; d++) {
    for (final who in [_you, _ancy]) {
      final date = DateTime.utc(2026, 10, 20).add(Duration(days: d));
      final id = 'mood_${who}_$d';
      ins('local_mood_entries', {
        'id': id, 'home_id': _home, 'member_id': who, 'date': _day(date),
        'level': 1 + (d + who.length) % 5, 'fine': 30 + d, 'feelings_json': '["calm","tired"]',
        'line': d % 3 == 0 ? 'Day $d' : null, 'is_shared': d % 4 == 0 ? 1 : 0,
        'created_at': _sec(date), 'updated_at': _sec(date),
      });
      if (d % 2 == 0) {
        ins('local_mood_attachments', {
          'id': 'ph_${who}_$d', 'entry_id': id, 'kind': 'photo',
          'local_path': 'mood/$id/ph_${who}_$d.jpg',
        });
      }
      if (d % 9 == 0) {
        ins('local_mood_attachments', {
          'id': 'vo_${who}_$d', 'entry_id': id, 'kind': 'voice',
          'local_path': 'mood/$id/vo_${who}_$d.m4a',
        });
      }
    }
  }
}

/// A raw v21 database holding [seedV21Phone].
Future<dynamic> _v21Raw() async {
  final schema = await SchemaVerifier(GeneratedHelper()).schemaAt(21);
  final raw = schema.rawDatabase as dynamic;
  seedV21Phone(raw);
  return raw;
}

// -----------------------------------------------------------------------------
// What Income, Money, Reports and Home show
// -----------------------------------------------------------------------------

class _MoneyRows {
  final List<LocalExpense> expenses;
  final List<LocalSubscription> subs;
  final List<LocalCommitmentPayment> payments;
  final List<LocalBudgetMonth> budgets;
  final List<LocalIncome> incomes;
  final List<LocalIncomeAmount> amounts;
  final List<LocalIncomeReceipt> receipts;
  _MoneyRows(this.expenses, this.subs, this.payments, this.budgets, this.incomes,
      this.amounts, this.receipts);
}

/// The v21 rows as today's readers would see them: missing columns are null.
Future<_MoneyRows> _rowsFromRaw(dynamic raw, AppDatabase shape) async {
  Future<List<T>> read<T>(TableInfo<Table, T> t) async => [
        for (final r in raw.select('SELECT * FROM "${t.actualTableName}" ORDER BY rowid;')
            as Iterable)
          await t.map(Map<String, dynamic>.from(r as Map)),
      ];
  return _MoneyRows(
    await read(shape.localExpenses),
    await read(shape.localSubscriptions),
    await read(shape.localCommitmentPayments),
    await read(shape.localBudgetMonths),
    await read(shape.localIncomes),
    await read(shape.localIncomeAmounts),
    await read(shape.localIncomeReceipts),
  );
}

Future<_MoneyRows> _rowsFromDb(AppDatabase db) async => _MoneyRows(
      await db.select(db.localExpenses).get(),
      await db.select(db.localSubscriptions).get(),
      await db.select(db.localCommitmentPayments).get(),
      await db.select(db.localBudgetMonths).get(),
      await db.select(db.localIncomes).get(),
      await db.select(db.localIncomeAmounts).get(),
      await db.select(db.localIncomeReceipts).get(),
    );

final DateTime _today = DateTime(2026, 12, 5, 10);

List<Object?> _figures(_MoneyRows r) {
  final out = <Object?>[];
  for (var m = 1; m <= 12; m++) {
    final month = formatIncomeMonthKey(DateTime(2026, m));
    // Income and Money.
    final f = computeMonthIncomeFigures(
      month: month,
      today: _today,
      incomes: r.incomes,
      amounts: r.amounts,
      receipts: r.receipts,
      currentUserId: _you,
      partnerUserId: _ancy,
      partnerLabel: 'Ancy',
    );
    out.addAll([
      month,
      f.incomeThisMonth,
      f.expectedThisMonth,
      f.regularPay,
      f.countLine,
      f.whoEarnsWhat,
      [for (final i in f.landedItems) (i.titleLabel, i.subtitleLabel, i.visibleAmount, i.paidForLabel)],
      [for (final i in f.expectedItems) (i.titleLabel, i.subtitleLabel, i.visibleAmount, i.paidForLabel)],
      computePayPlan(regularPay: f.regularPay, bills: 42000, loans: 63800, spendBudget: 60000, savings: 20000),
    ]);
    // Reports.
    final rep = reportFor(
      month: month,
      now: DateTime(2027, 1, 3),
      expenses: r.expenses,
      budgetRows: r.budgets,
      incomes: r.incomes,
      incomeAmounts: r.amounts,
      incomeReceipts: r.receipts,
      subscriptions: r.subs,
      currentUserId: _you,
      partnerUserId: _ancy,
    );
    final ie = rep.incomeAndExpenses;
    out.addAll([
      ie.income, ie.incomeSubtitle, ie.expenses, ie.spends, ie.bills, ie.loans, ie.left,
      rep.leftOverAmount,
    ]);
    // Bills and loans (Money's commitments).
    final bills = computeBillsOverview(
      subscriptions: r.subs,
      payments: r.payments,
      month: month,
      now: _today,
    );
    out.addAll([
      bills.billsPerMonth, bills.leftThisMonth, bills.paidSoFarThisMonth,
      bills.totalThisMonth, bills.toGoCount, bills.paidCount,
      // Home: the Give-it-a-job stamp.
      formatGiveItAJobPaydayStamp(month: month, now: _today, incomes: r.incomes),
    ]);
  }
  // Home: the payday countdown.
  out.add(computePayday(
    today: _today,
    incomes: r.incomes,
    amounts: r.amounts,
    receipts: r.receipts,
    currentUserId: _you,
    partnerUserId: _ancy,
  ));
  return out;
}

// -----------------------------------------------------------------------------
// Backups at older versions
// -----------------------------------------------------------------------------

/// Three rows in every table of a raw database at any version, every column
/// filled, so every column of every table is carried by the backup.
void _fillEveryTable(dynamic raw, int version) {
  for (final t in v20Tables(raw)) {
    final cols = [
      for (final c in raw.select("PRAGMA table_info('$t');") as Iterable)
        Map<String, Object?>.from(c as Map),
    ];
    for (var i = 0; i < 3; i++) {
      final row = <String, Object?>{};
      for (final c in cols) {
        final name = c['name'] as String;
        final type = (c['type'] as String).toUpperCase();
        final pk = (c['pk'] as int) > 0;
        row[name] = switch (name) {
          'last4' || 'folio' || 'loan_account_last4' => '${7000 + i}',
          _ when type.contains('INT') => pk ? 9000 + i : i % 2,
          _ when type.contains('REAL') => 100.5 + i * 7,
          _ when type.contains('BLOB') => Uint8List.fromList([version, i, 255]),
          _ => 'v${version}_${t}_${name}_$i',
        };
      }
      raw.execute(
        'INSERT INTO "$t" (${row.keys.map((k) => '"$k"').join(', ')}) '
        'VALUES (${List.filled(row.length, '?').join(', ')})',
        row.values.toList(),
      );
    }
  }
}

/// The payload a vN build's `BackupSnapshotService.export()` writes: every
/// table's raw rows (blobs tagged), the schema version, keys and prefs.
Map<String, dynamic> _payloadFrom(_Dump tables, int version) => {
      'payloadVersion': version >= 21 ? 2 : 1,
      'schemaVersion': version,
      'tables': {
        for (final e in tables.entries)
          e.key: [
            for (final r in e.value)
              r.map((k, v) => MapEntry(k, v is Uint8List ? {r'$b64': base64Encode(v)} : v)),
          ],
      },
      'homeKeys': <String, String>{},
      'prefs': <String, String>{},
      if (version >= 21) 'fileList': <Object>[],
    };

final BackupKdfParams _fastKdf = BackupKdfParams(
  salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
  memoryKiB: 64,
  iterations: 1,
  parallelism: 1,
);
const String _pass = 'correct horse battery staple';

/// Sealed and opened again, as Drive would hand it back.
Future<Map<String, dynamic>> _throughEnvelope(Map<String, dynamic> payload, int version) async {
  final kek = await BackupCrypto.deriveKey(_pass, _fastKdf);
  final sealed = BackupCrypto.seal(
    payload: payload,
    kek: kek,
    kdf: _fastKdf,
    schemaVersion: version,
    appVersion: 'v$version',
  );
  final opened = await BackupCrypto.open(envelopeBytes: sealed, passphrase: _pass);
  expect(opened.envelope.schemaVersion, version);
  return opened.payload;
}

BackupSnapshotService _snapshots(AppDatabase db, HomeKeyStore keys) =>
    BackupSnapshotService(db: db, keyStore: keys, filesRoot: () async => null);

/// A v21 build: same tables, `schemaVersion` 21 (as beta.1 reports it).
class _V21Build extends AppDatabase {
  _V21Build(super.executor);
  @override
  int get schemaVersion => 21;
}

// -----------------------------------------------------------------------------
// Two phones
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
  final String id;
  _Auth(this.id);
  @override
  AsyncValue<CoveUser?> build() =>
      AsyncValue.data(CoveUser(id: id, email: '$id@cove.app', displayName: id));
}

class _HomeId extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _Partner extends PartnerProfileNotifier {
  final String id;
  _Partner(this.id);
  @override
  PartnerProfileState build() => PartnerProfileState(userId: id, displayName: id);
}

/// What a v21 (beta.1) applier does with a v22 event: it reads none of the
/// v22-only keys (`git show bf4b7e91:lib/sync/db/local_state_store_impl.dart`
/// has no `paid_for`), and has no case for the Home photo kinds
/// (`homePhotoStore: null`, the documented stand-in for v21).
class _V21Applier extends LocalStateStoreImpl {
  _V21Applier(super.db);

  @override
  Future<void> applyEvent({
    String? eventId,
    required String homeId,
    required String eventType,
    required Map<String, dynamic> payload,
    required DateTime timestamp,
    required String authorId,
  }) =>
      super.applyEvent(
        eventId: eventId,
        homeId: homeId,
        eventType: eventType,
        payload: Map<String, dynamic>.of(payload)
          ..removeWhere((k, _) => _v22IncomeColumns.contains(k)),
        timestamp: timestamp,
        authorId: authorId,
      );
}

/// Every outbox row of [from] not yet in [sent], decrypted and applied on
/// [to] directly (so a throw would fail the test). Returns the event types.
Future<List<String>> _relay(
  AppDatabase from,
  LocalStateStoreImpl to,
  SodiumCryptoService crypto,
  Uint8List key,
  Set<String> sent,
) async {
  final rows = await (from.select(from.localOutboxEvents)
        ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
      .get();
  final types = <String>[];
  for (final row in rows) {
    if (!sent.add(row.id)) continue;
    final plain = jsonDecode(await crypto.decrypt(
      payload: crypto.deserializeFromTransportString(row.encryptedPayload),
      homeKey: key,
    )) as Map<String, dynamic>;
    await to.applyEvent(
      eventId: row.id,
      homeId: row.homeId,
      eventType: row.eventType,
      payload: plain,
      timestamp: row.createdAt,
      authorId: row.actorId,
    );
    types.add(row.eventType);
  }
  return types;
}

Uint8List _jpeg() {
  final im = img.Image(width: 320, height: 240);
  for (final p in im) {
    p
      ..r = p.x % 256
      ..g = p.y % 256
      ..b = 90;
  }
  return shrinkHomePhotoSync(img.encodeJpg(im, quality: 90))!;
}

Future<T> _at<T>(int minute, Future<T> Function() body) =>
    withClock(Clock.fixed(DateTime.utc(2026, 12, 5, 10, minute)), body);

/// Ids per kind, for "nothing lost".
Future<Map<String, Set<String>>> _ids(AppDatabase db) async {
  final subs = await db.select(db.localSubscriptions).get();
  return {
    'spends': {for (final e in await db.select(db.localExpenses).get()) e.id},
    'bills': {for (final s in subs) if (s.kind != 'loan' && s.category != 'SIP') s.id},
    'loans': {for (final s in subs) if (s.kind == 'loan') s.id},
    'sips': {for (final s in subs) if (s.category == 'SIP') s.id},
    'incomes': {for (final i in await db.select(db.localIncomes).get()) i.id},
    'income_amounts': {
      for (final a in await db.select(db.localIncomeAmounts).get()) '${a.incomeId}@${a.effectiveFrom}',
    },
    'saving_entries': {for (final e in await db.select(db.localSavingEntries).get()) e.id},
    'saving_goals': {for (final g in await db.select(db.localSavingGoals).get()) g.id},
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3CategorySettingsNotifier.resetTestState();
  });

  test('1. a lived-in v21 phone opened by v22: every row of every table kept, '
      'salaries read same_month, Income, Money, Reports and Home unchanged', () async {
    final dir = await Directory.systemTemp.createTemp('cove_v310i_real_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/cove_db.sqlite');

    final raw = await _v21Raw();
    final before = _rawDump(raw);
    expect(before['local_incomes']!.first.containsKey('paid_for'), isFalse,
        reason: 'the v21 snapshot has no paid_for');
    final shape = AppDatabase(NativeDatabase.memory());
    addTearDown(shape.close);
    final figuresBefore = _figures(await _rowsFromRaw(raw, shape));
    raw.execute("VACUUM INTO '${file.path}';");
    raw.close();

    final counts = {for (final e in before.entries) if (e.value.isNotEmpty) e.key: e.value.length};
    // ignore: avoid_print
    print('V3.10i fixture rows: ${_rows(before)} in ${counts.length} tables: $counts');
    expect(counts['local_expenses'], 420);
    expect(_rows(before), greaterThan(1300));

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(
      (await db.customSelect('PRAGMA user_version;').getSingle()).read<int>('user_version'),
      25,
    );
    final after = await _dbDump(db);
    expect(after.keys.toSet(), {...before.keys, 'local_file_transfers', 'local_unshared_entries'},
        reason: 'v22 adds no table; v23 adds only the transfer table (V3.18b)');
    final kept = _expectKept(before, after);
    expect(kept, _rows(before));

    // The only new columns, with the documented default on every income.
    for (final t in before.keys) {
      final added = after[t]!.isEmpty
          ? <String>{}
          : after[t]!.first.keys.toSet().difference(before[t]!.first.keys.toSet());
      if (before[t]!.isEmpty) continue;
      expect(
        added,
        t == 'local_incomes'
            ? _v22IncomeColumns
            // V3.21q: v25 adds the account Type, Note and Joint owner (null).
            : (t == 'local_accounts' ? v25AccountColumns.toSet() : isEmpty),
        reason: t,
      );
    }
    final incomes = await db.select(db.localIncomes).get();
    expect(incomes, hasLength(25));
    for (final i in incomes) {
      expect((i.paidFor, i.paidForFrom), ('same_month', null), reason: i.id);
    }

    // Every number the pages show is the same.
    final figuresAfter = _figures(await _rowsFromDb(db));
    expect(figuresAfter, equals(figuresBefore));
    expect(figuresBefore.whereType<double>().any((v) => v > 0), isTrue);

    // A second start changes nothing.
    await db.close();
    final again = AppDatabase(NativeDatabase(file));
    addTearDown(again.close);
    expect(await _dbDump(again), equals(after));
  });

  test('2. backups made at v15, v16, v17, v18, v19, v20 and v21 restore on v22 '
      'with every row and value', () async {
    final verifier = SchemaVerifier(GeneratedHelper());
    final current = AppDatabase(NativeDatabase.memory());
    addTearDown(current.close);
    final v22Tables = {for (final t in current.allTables) t.actualTableName};

    for (var v = 15; v <= 21; v++) {
      final raw = (await verifier.schemaAt(v)).rawDatabase as dynamic;
      _fillEveryTable(raw, v);
      if (v == 20) seedV20Home(raw);
      if (v == 21) seedV21Phone(raw);
      final tables = _withoutV22Columns(_rawDump(raw));
      raw.close();
      expect(v22Tables.containsAll(tables.keys), isTrue,
          reason: 'v$v has a table v22 drops: ${tables.keys.toSet().difference(v22Tables)}');

      final payload = await _throughEnvelope(_payloadFrom(tables, v), v);
      final db = AppDatabase(NativeDatabase.memory());
      final keys = _Keys();
      await _snapshots(db, keys).restore(payload);
      final after = await _dbDump(db);

      final homes = tables['local_homes']!.length;
      final kept = _expectKept(
        tables,
        after,
        grown: {if (v < 21) 'local_doc_folders'},
        // v20+ restores always run the two v20 fills (only empty values).
        backfilled: v < 21
            ? _restoreBackfills
            : const {'local_routine_events': {'frequency'}, 'local_habits': {'started_on'}},
      );
      expect(kept, _rows(tables), reason: 'v$v');
      if (v < 21) {
        // The v21 back-fill: the default folders for every home.
        expect(after['local_doc_folders'], hasLength(8 * homes), reason: 'v$v');
      }
      // Today's readers read every income, with today's behaviour.
      final incomes = await db.select(db.localIncomes).get();
      expect(incomes, hasLength(tables['local_incomes']!.length), reason: 'v$v');
      for (final i in incomes) {
        expect((i.paidFor, i.paidForFrom), ('same_month', null), reason: 'v$v ${i.id}');
      }
      // ignore: avoid_print
      print('V3.10i v$v backup: $kept rows in ${tables.length} tables restored on v22');
      await db.close();
    }
  });

  test('3. a v22 backup opened by a v21 build is refused with the newer-version '
      'message and that phone keeps every row', () async {
    final raw = await _v21Raw();
    final v21Payload = _payloadFrom(_rawDump(raw), 21);
    raw.close();

    // A v22 phone with a v22-only value, and its real backup.
    final v22 = AppDatabase(NativeDatabase.memory());
    addTearDown(v22.close);
    await _snapshots(v22, _Keys()).restore(await _throughEnvelope(v21Payload, 21));
    await (v22.update(v22.localIncomes)..where((t) => t.id.equals('inc_m0'))).write(
      const LocalIncomesCompanion(paidFor: Value('next_month'), paidForFrom: Value('2026-12')),
    );
    final keys = _Keys();
    await keys.saveKey(_home, BackupCrypto.randomBytes(32));
    final v22Payload = await _snapshots(v22, keys).export();
    expect(v22Payload['schemaVersion'], 25);
    final opened = await _throughEnvelope(v22Payload, 23);

    // The v21 phone, with its own data.
    final old = _V21Build(NativeDatabase.memory());
    addTearDown(old.close);
    expect(old.schemaVersion, 21);
    await _snapshots(old, _Keys()).restore(await _throughEnvelope(v21Payload, 21));
    final before = await _dbDump(old);
    expect(_rows(before), greaterThan(1300));

    // The envelope opens (its format did not change); the restore refuses.
    final oldKeys = _Keys();
    await expectLater(
      () => _snapshots(old, oldKeys).restore(opened),
      throwsA(isA<BackupFormatException>().having((e) => e.message, 'message', _newer)),
    );
    expect(await _dbDump(old), equals(before), reason: 'nothing on the v21 phone changed');
    expect(await oldKeys.getAllHomeIds(), isEmpty, reason: 'no key was written');

    // beta.1 itself (schema v21) has the same check in the same place.
    final beta1 = await Process.run(
      'git',
      ['show', 'bf4b7e91:lib/features/backup/backup_snapshot_service.dart'],
    );
    if (beta1.exitCode == 0) {
      final src = beta1.stdout as String;
      expect(src, contains('if (payloadSchema > db.schemaVersion)'));
      expect(src, contains(_newer));
    }
  });

  test('4. a v21 phone and a v22 phone exchange every Phase 10 change and '
      'v21-shaped events: nothing throws, nothing is lost', () async {
    final raw = await _v21Raw();
    final payload = await _throughEnvelope(_payloadFrom(_rawDump(raw), 21), 21);
    raw.close();

    final crypto = SodiumCryptoService();
    final key = crypto.generateHomeKey();

    // The v22 phone (Saba): today's app, Home photo store and all.
    final dbNew = AppDatabase(NativeDatabase.memory());
    final docs = await Directory.systemTemp.createTemp('cove_v310i_docs_');
    final keysNew = _Keys();
    await keysNew.saveKey(_home, key);
    await _snapshots(dbNew, keysNew).restore(payload);
    final storeNew = LocalStateStoreImpl(
      dbNew,
      homePhotoStore: HomePhotoStore(
        keyStore: keysNew,
        root: () async => Directory('${docs.path}/cove_private'),
      ),
    );
    final eventsNew = EventStoreImpl(db: dbNew, cryptoService: crypto);
    final engineNew = SyncEngineImpl(
      eventStore: eventsNew,
      localStateStore: storeNew,
      encryptionService: crypto,
      keyStore: keysNew,
      getCurrentUserId: () => _you,
      getActiveHomeId: () => _home,
    );
    final c = ProviderContainer(overrides: <Override>[
      appDatabaseProvider.overrideWithValue(dbNew),
      homeKeyStoreProvider.overrideWithValue(keysNew),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventsNew),
      localStateStoreProvider.overrideWithValue(storeNew),
      syncEngineProvider.overrideWithValue(engineNew),
      activeHomeIdProvider.overrideWith(_HomeId.new),
      authProvider.overrideWith(() => _Auth(_you)),
      partnerProfileProvider.overrideWith(() => _Partner(_ancy)),
      homeClockNowProvider.overrideWithValue(_today),
      v3PhotoDocumentsDirProvider.overrideWithValue(() async => docs),
    ]);
    c.listen(v3HomePhotoProvider, (_, _) {});

    // The v21 phone (Ancy).
    final dbOld = AppDatabase(NativeDatabase.memory());
    final keysOld = _Keys();
    await keysOld.saveKey(_home, key);
    await _snapshots(dbOld, keysOld).restore(payload);
    final storeOld = _V21Applier(dbOld);
    final engineOld = SyncEngineImpl(
      eventStore: EventStoreImpl(db: dbOld, cryptoService: crypto),
      localStateStore: storeOld,
      encryptionService: crypto,
      keyStore: keysOld,
      getCurrentUserId: () => _ancy,
      getActiveHomeId: () => _home,
    );
    addTearDown(() async {
      await engineNew.stop();
      await engineOld.stop();
      c.dispose();
      await dbNew.close();
      await dbOld.close();
      if (await docs.exists()) await docs.delete(recursive: true);
    });

    final seeded = await _ids(dbNew);
    expect(await _ids(dbOld), equals(seeded));
    final shared = {for (final e in await dbOld.select(dbOld.localExpenses).get()) if (e.splitRatio >= 0) e.id};

    // --- v22 -> v21: every Phase 10 change. ---
    await _at(1, () async {
      final incomes = c.read(incomeControllerProvider);
      await incomes.addMonthlyIncome(
        id: 'inc_new', amount: 50000, dayOfMonth: 28, startsOn: '2026-11-28',
        paidFor: IncomePaidFor.nextMonth, nowOverride: DateTime.utc(2026, 12, 5, 10, 1),
      );
      await incomes.editMonthlyIncome(
        id: 'inc_m0', paidFor: IncomePaidFor.nextMonth,
        nowOverride: DateTime.utc(2026, 12, 5, 10, 2),
      );
    });
    await _at(3, () async {
      final editor = c.read(v3CategoryEditorProvider);
      await editor.rename('Books', 'Novels');
    });
    await _at(4, () async {
      await c.read(v3CategoryEditorProvider).remove('Pets', moveTo: 'Gifts');
    });
    await _at(5, () async {
      final savings = c.read(savingsRepositoryProvider);
      await savings.editSip(subscriptionId: 'sip_0', amount: 7000,
          nowOverride: DateTime.utc(2026, 12, 5, 10, 5));
      final del = await savings.deleteSip(subscriptionId: 'sip_1', keepPutIns: true,
          nowOverride: DateTime.utc(2026, 12, 5, 10, 6));
      expect(del.didDelete, isTrue);
    });
    await _at(7, () => c.read(v3HomePhotoProvider.notifier).savePhotoBytes(_jpeg()));
    await _at(8, () => c.read(v3HomePhotoProvider.notifier).removePhoto());

    final sentToOld = <String>{};
    final types = await _relay(dbNew, storeOld, crypto, key, sentToOld);
    expect(types, containsAll(<String>[
      IncomeEventTypes.created, IncomeEventTypes.updated, 'expense_updated',
      'subscription_updated', 'budget_month_updated', 'subscription_deleted',
      HomePhotoEventTypes.set, HomePhotoEventTypes.removed,
    ]));
    // A kind and a key from some later version: accepted, ignored.
    for (final store in <LocalStateStoreImpl>[storeOld, storeNew]) {
      await store.applyEvent(
        eventId: 'future_${store.hashCode}', homeId: _home, eventType: 'phase11_new_kind',
        payload: {'id': 'x', 'whatever': [1, 2]}, timestamp: DateTime.utc(2026, 12, 5, 11),
        authorId: _you,
      );
    }

    final afterNew = await _ids(dbNew);
    final afterOld = await _ids(dbOld);
    expect(afterOld, equals(afterNew), reason: 'both phones hold the same records');
    expect(afterOld['spends'], seeded['spends']);
    expect(afterOld['bills'], seeded['bills']);
    expect(afterOld['loans'], seeded['loans']);
    expect(afterOld['incomes'], {...seeded['incomes']!, 'inc_new'});
    expect(afterOld['sips'], seeded['sips']!.difference({'sip_1'}), reason: 'deleted on purpose');
    expect(afterOld['saving_entries'], seeded['saving_entries'], reason: 'its put-ins stay');
    expect(afterOld['saving_goals'], seeded['saving_goals']);
    // The rename and the move reached the v21 phone on every shared spend.
    final oldSpends = {for (final e in await dbOld.select(dbOld.localExpenses).get()) e.id: e};
    for (final id in shared) {
      expect(oldSpends[id]!.category, isNot(anyOf('Books', 'Pets')), reason: id);
    }
    expect((await dbOld.getSubscriptionById('sip_0'))?.amount, 7000);
    // The v21 phone reads the salary as before: it has no paid_for to store.
    expect((await dbOld.getIncome('inc_m0'))!.paidFor, 'same_month');
    expect((await dbNew.getIncome('inc_m0'))!.paidFor, 'next_month');
    // The v21 phone recorded the photo events as seen and did nothing else.
    final applied = {for (final e in await dbOld.select(dbOld.localAppliedEvents).get()) e.id};
    expect(applied, containsAll(sentToOld));

    // --- v21 -> v22: the shapes a v21 phone sends. ---
    final m0 = (await dbOld.getIncome('inc_m0'))!;
    await engineOld.dispatchLocalEvent(
      eventType: IncomeEventTypes.updated,
      homeId: _home,
      payload: {
        'id': m0.id, 'home_id': _home, 'name': m0.name, 'kind': m0.kind,
        'category': m0.category, 'source': 'Studio Ten', 'who_user_id': m0.whoUserId,
        'day_of_month': m0.dayOfMonth, 'marked_how': m0.markedHow, 'starts_on': m0.startsOn,
        'stopped_on': m0.stoppedOn, 'received_on': m0.receivedOn, 'visibility': m0.visibility,
        'note': m0.note, 'account_ref': m0.accountRef, 'goal_ref': m0.goalRef,
        'created_at': m0.createdAt.toUtc().toIso8601String(), 'created_by': m0.createdBy,
        'updated_at': DateTime.utc(2026, 12, 5, 12).toIso8601String(), 'updated_by': _ancy,
      },
    );
    await engineOld.dispatchLocalEvent(
      eventType: 'expense_logged', // what v2..v21 send for a new spend
      homeId: _home,
      payload: {
        'id': 'sp_from_v21', 'home_id': _home, 'title': 'Chai', 'amount': 40.0,
        'currency': 'INR', 'expense_date': DateTime.utc(2026, 12, 5, 12).toIso8601String(),
        'paid_by': _ancy, 'split_ratio': 0.5, 'created_by': _ancy, 'is_transfer': false,
        'category': 'Novels', 'notes': null, 'visibility': 'shared',
      },
    );
    await _relay(dbOld, storeNew, crypto, key, <String>{});

    final m0New = (await dbNew.getIncome('inc_m0'))!;
    expect((m0New.source, m0New.paidFor, m0New.paidForFrom), ('Studio Ten', 'next_month', '2026-12'),
        reason: 'a v21 edit keeps the v22 choice');
    final finalNew = await _ids(dbNew);
    expect(finalNew['spends'], {...seeded['spends']!, 'sp_from_v21'});
    expect(finalNew['bills'], seeded['bills']);
    expect(finalNew['loans'], seeded['loans']);
    expect(finalNew['incomes'], {...seeded['incomes']!, 'inc_new'});
    expect(finalNew['income_amounts'], containsAll(seeded['income_amounts']!));
    expect(finalNew['saving_entries'], seeded['saving_entries']);
  });

  test('5. Phase 10 relay files are exactly the known set (none applied to the '
      'live project)', () async {
    // Checked in, NOT applied to live Supabase (supabase/README.md lists the
    // migration under "not applied"; notify-partner needs a redeploy). A new
    // migration or function change in this phase fails here until it is
    // added below and to the release notes.
    final committed = await Process.run(
      'git',
      // Pinned to the alpha.8 release (V3.18a): Phase 18 adds its own
      // migration, checked by v3_file_sync_migration_test.dart.
      ['diff', '--name-only', '71e8c1ef', 'f5473cd8', '--', 'supabase'],
    );
    expect(committed.exitCode, 0, reason: '${committed.stderr}');
    expect(
      (committed.stdout as String).trim().split('\n').where((l) => l.isNotEmpty).toSet(),
      {
        'supabase/README.md',
        'supabase/functions/notify-partner/index.ts',
        'supabase/migrations/20261206000000_v3_invite_links.sql',
      },
    );
    // Nothing more waiting in the working tree.
    final pending = await Process.run(
      'git',
      ['status', '--porcelain', '--untracked-files=all', '--',
        'supabase/migrations/20261206000000_v3_invite_links.sql'],
    );
    expect((pending.stdout as String).trim(), isEmpty);

    final sql = File('supabase/migrations/20261206000000_v3_invite_links.sql').readAsStringSync();
    expect(sql, contains('NOT APPLIED'));
    expect(sql.toUpperCase(), isNot(contains('DROP TABLE')));
    expect(sql.toUpperCase(), isNot(contains('DELETE FROM PUBLIC.EVENTS')));
    final readme = File('supabase/README.md').readAsStringSync();
    expect(readme, contains('20261206000000_v3_invite_links.sql'));
  });
}
