// V3.16j item 6: the figure dump shared by 3.1.0-alpha.6 (219079e9) and
// HEAD.
//
// This file must compile at both commits: it reads only providers and fields
// that exist with the same name at 219079e9. It is copied unchanged into a
// worktree of 219079e9 to write `test/v3/fixtures/phase16_figures_alpha6.json`
// and read at HEAD by `test/v3/v3_phase16_release_data_test.dart`.
//
// The data: Phase 12's realistic v22 phone plus what Phase 16 reads and the
// v22 schema already holds at alpha.6 (raw v22 columns only): a skipped bill
// month, a skipped loan EMI, a skipped salary month and an expected one-time
// income (a future received date).
//
// The figures: Phase 15's dump (Home, Money, Spends, Bills, Loans, Savings,
// Accounts, Time, Documents, share of pay, Who put it in) plus the two blocks
// Phase 16 touches: the loans plan (loan-free date for each Pay a bit more
// chip) and each income's state for the month (landed, expected, skipped).
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/commitment_providers.dart';
import 'package:cove/v3/income/income_data.dart';
import 'package:drift/native.dart';

import 'phase12_figures.dart';
import 'phase15_figures.dart';

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

String _mm(int m) => m.toString().padLeft(2, '0');
String _monthKey(DateTime d) => '${d.year}-${_mm(d.month)}';
int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

/// The Phase 16 rows, written straight into a v22 file (no migration runs).
Future<void> seedPhase16Extras(AppDatabase db) async {
  final at = _sec(DateTime.utc(2026, 11, 2, 9));
  // School bus (shared bill, due the 18th, paid to November): December
  // skipped, so its next due date moved to January (as skipCommitmentMonth
  // writes it).
  await db.customStatement(
    'INSERT INTO local_commitment_payments (id, subscription_id, due_on, '
    "state, paid_on, amount, source, marked_by, marked_at) VALUES "
    "('pay_bill_school_skip_12', 'bill_school', '2026-12-18', 'skipped', "
    "NULL, NULL, 'exact', '$p12Saba', $at);",
  );
  await db.customStatement(
    'UPDATE local_subscriptions SET next_billing_date = '
    "${_sec(DateTime.utc(2027, 1, 18))} WHERE id = 'bill_school';",
  );
  // Gold loan (by you, paid March to October): November's EMI skipped.
  await db.customStatement(
    'INSERT INTO local_commitment_payments (id, subscription_id, due_on, '
    "state, paid_on, amount, source, marked_by, marked_at) VALUES "
    "('pay_loan_gold_skip_11', 'loan_gold', '2026-11-11', 'skipped', "
    "NULL, NULL, 'exact', '$p12Saba', $at);",
  );
  // Ancy's salary (the 31st): December skipped.
  await db.customStatement(
    'INSERT INTO local_income_receipts (income_id, month, state, landed_on, '
    "amount, marked_by, updated_at) VALUES ('inc_m1', '2026-12', 'skipped', "
    "NULL, NULL, '$p12Ancy', $at);",
  );
  // An expected one-time income: a future received date (24 Dec).
  await db.customStatement(
    'INSERT INTO local_incomes (id, home_id, name, kind, category, source, '
    'who_user_id, received_on, visibility, created_at, created_by, '
    "updated_at, updated_by) VALUES ('inc_expected', '$p12Home', 'Logo job', "
    "'one_time', 'Freelance', 'Client X', '$p12Saba', '2026-12-24', "
    "'amount', $at, '$p12Saba', $at, '$p12Saba');",
  );
  await db.customStatement(
    'INSERT INTO local_income_amounts (income_id, effective_from, amount) '
    "VALUES ('inc_expected', '2026-12-24', 18000.0);",
  );
}

/// Phase 12's realistic v22 phone plus [seedPhase16Extras]. Returns the file
/// (closed).
Future<File> phase16V22File(Directory dir, String name) async {
  final file = await phase12V22File(dir, name);
  final db = AppDatabase(NativeDatabase(file));
  await seedPhase16Extras(db);
  await closeAsV22(db);
  return file;
}

/// The Pay a bit more chips.
const List<int> p16Extras = <int>[0, 2000, 5000, 10000];

/// Phase 15's figures plus the loans plan for each chip and each income's
/// state for this month and last, at every clock in [p12Clocks].
Future<Map<String, Object?>> phase16Figures(File file) async {
  final out = Map<String, Object?>.of(await phase15Figures(file));
  for (final now in p12Clocks) {
    final db = AppDatabase(NativeDatabase(file));
    final c = await phase12Container(db, now);
    final month = _monthKey(now);
    final prev = _monthKey(DateTime(now.year, now.month - 1));
    c.listen(v3LoanPlanComparisonProvider, (_, _) {});
    for (final m in [month, prev]) {
      c.listen(v3IncomeResolutionsForMonthProvider(m), (_, _) {});
    }
    await _settle();
    final at = Map<String, Object?>.of(
      out[now.toIso8601String()]! as Map<String, Object?>,
    );
    final plan = <String, Object?>{};
    for (final extra in p16Extras) {
      c.read(v3SelectedLoanExtraChipProvider.notifier).select(extra);
      await _settle();
      final p = c.read(v3LoanPlanComparisonProvider);
      plan['$extra'] = {
        'currentMonthlyEmis': p.currentMonthlyEmis,
        'baselineMonths': p.baseline.months,
        'baselineLoanFree': p.baseline.loanFreeMonth,
        'rolledMonths': p.rolledNoExtra.months,
        'rolledLoanFree': p.rolledNoExtra.loanFreeMonth,
        'activeMonths': p.activePlan.months,
        'activeLoanFree': p.activePlan.loanFreeMonth,
        'activeCloses': [
          for (final x in p.activePlan.closes) [x.id, x.closedInMonth],
        ],
      };
    }
    at['loansPlan'] = plan;
    at['incomeMonths'] = {
      for (final m in [month, prev])
        m: [
          for (final r in c.read(v3IncomeResolutionsForMonthProvider(m)))
            [
              r.incomeId,
              r.state.name,
              r.effectiveAmount,
              r.scheduledDate,
              r.landedOn,
            ],
        ],
    };
    out[now.toIso8601String()] = at;
    c.dispose();
    await db.close();
  }
  return out;
}
