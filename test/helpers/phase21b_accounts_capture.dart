// V3.21t item 5: the Accounts page's figures for one phone file, in a form
// that compiles on alpha.12 (9a4f75d7) and on this build, so the same code
// reads a v24 phone before (alpha.12, in a temporary worktree) and after
// (this build, upgraded to v25). Every figure is in paise or a count.
import 'dart:convert';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/account_page_helpers.dart';
import 'package:cove/v3/accounts/account_providers.dart';
import 'package:cove/v3/view/v3_view.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import 'phase12_figures.dart';

/// The two clocks the figures are read at (before and after a statement).
final phase21bAccountClocks = <DateTime>[
  DateTime(2026, 11, 28, 10),
  DateTime(2026, 12, 5, 10),
];

/// Adds two closed accounts and two statement checks (as V3.21q's realistic
/// v24 phone). Raw SQL, so it runs on a v24 and a v25 database alike.
Future<void> phase21bAddClosedAccounts(AppDatabase db) async {
  final at = DateTime.utc(2026, 10, 15, 9).millisecondsSinceEpoch ~/ 1000;
  final closed = DateTime.utc(2026, 11, 5, 9).millisecondsSinceEpoch ~/ 1000;
  await db.customStatement(
    'INSERT INTO local_accounts (id, home_id, kind, nickname, last4, '
    'owner_user_id, statement_day, due_day, top_up_day, created_at, '
    "created_by, updated_at, closed_at) VALUES ('acc_old_bank', '$p12Home', "
    "'bank', 'Old SBI', '9911', '$p12Ancy', NULL, NULL, 5, $at, '$p12Ancy', "
    "$closed, $closed), ('acc_old_card', '$p12Home', 'card', 'Old Amex', "
    "'7001', '$p12Saba', 0, NULL, 28, $at, '$p12Saba', $closed, $closed);",
  );
  await db.customStatement(
    'INSERT INTO local_statement_checks (id, account_id, statement_on, '
    'cycle_from, cycle_to, cove_total, spend_count, emi_count, result, '
    "checked_at, checked_by) VALUES ('chk_1', 'acc_2', '2026-10-12', "
    "'2026-09-13', '2026-10-12', 26872.0, 14, 1, 'matches', $at, '$p12Saba'), "
    "('off_chk_2', 'acc_2', '2026-11-12', '2026-10-13', '2026-11-12', "
    "18120.5, 9, 1, 'off', $closed, '$p12Ancy');",
  );
}

Map<String, Object?> _entry(V3AccountListEntry e) => {
      'id': e.account.id,
      'label': e.displayLabel,
      'owner': e.ownerBadgeLabel,
      'partnerOwned': e.isPartnerOwned,
      'links': [
        e.linkCounts.spendCount,
        e.linkCounts.billCount,
        e.linkCounts.loanCount,
        e.linkCounts.savingsCount,
        e.linkCounts.incomeCount,
      ],
      'cycle': e.currentCycleSummary == null
          ? null
          : [
              e.currentCycleSummary!.spendTotalPaise,
              e.currentCycleSummary!.emiTotalPaise,
              e.currentCycleSummary!.totalPaise,
            ],
      'keep': e.bankAutoDebits?.keepInHerePaise,
      'covered': e.bankAutoDebits?.isCovered,
    };

/// Both phones, both clocks, every view: the lists, each row's figures and
/// the page totals.
Future<Map<String, Object?>> phase21bCaptureAccounts(AppDatabase db) async {
  final out = <String, Object?>{};
  for (final ancy in [false, true]) {
    for (final now in phase21bAccountClocks) {
      for (final view in V3View.values) {
        final c = await phase12Container(
          db,
          now,
          onAncyPhone: ancy,
          extra: [v3ViewProvider.overrideWith(() => V3ViewController(view))],
        );
        c.listen(v3AccountsOverviewProvider, (_, _) {});
        for (var i = 0; i < 12; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        final all = c.read(v3AccountsOverviewProvider);
        final o = view == V3View.together
            ? all
            : accountsInView(all, viewer: view == V3View.viewer);
        out['${ancy ? 'ancy' : 'saba'} ${now.toIso8601String()} ${view.name}'] =
            {
          'banks': [for (final e in o.activeBankEntries) _entry(e)],
          'cards': [for (final e in o.activeCardEntries) _entry(e)],
          'stopped': [for (final e in o.stoppedEntries) _entry(e)],
          'cardsSoFar': o.totalCardsSoFarPaise,
          'keepForAutoDebits':
              V3AccountPageHelpers.keepForAutoDebitsPaise(o.activeBankEntries),
        };
        c.dispose();
      }
    }
  }
  return out;
}

/// Every row of every table of the closed file at [path] (values only, in
/// rowid order), and its user_version: what a v24 phone holds.
Map<String, Object?> phase21bRows(String path) {
  final r = raw.sqlite3.open(path);
  try {
    final tables = [
      for (final t in r.select("SELECT name FROM sqlite_master WHERE type='table' "
          "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name"))
        t['name'] as String,
    ];
    return {
      'user_version': r.select('PRAGMA user_version').first.values.first,
      for (final t in tables)
        t: [
          for (final row in r.select('SELECT * FROM "$t" ORDER BY rowid'))
            jsonEncode(row.values),
        ],
    };
  } finally {
    r.close();
  }
}
