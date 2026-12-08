// V3.15j item 6: the figure dump shared by 3.1.0-alpha.5 (526a3721) and
// HEAD.
//
// This file must compile at both commits: it reads only providers and fields
// that exist with the same name at 526a3721. It is copied unchanged into a
// worktree of 526a3721 to write `test/v3/fixtures/phase15_figures_alpha5.json`
// and read at HEAD by `test/v3/v3_phase15_release_data_test.dart`.
//
// Every provider here is a household (Together) provider: the view switch of
// Phase 15 is memory-only and starts on Together, so these are the figures
// each page shows when it opens.
//
// It adds the two blocks Phase 15 touches to Phase 14's dump: the Loans
// page's share of pay and Savings' Who put it in (household breakdown).
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/commitment_providers.dart';
import 'package:cove/v3/savings/saving_providers.dart';
import 'package:drift/native.dart';

import 'phase12_figures.dart';
import 'phase14_figures.dart';

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

/// Phase 14's figures plus Loans' share of pay and Savings' Who put it in,
/// at every clock in [p12Clocks].
Future<Map<String, Object?>> phase15Figures(File file) async {
  final out = Map<String, Object?>.of(await phase14Figures(file));
  for (final now in p12Clocks) {
    final db = AppDatabase(NativeDatabase(file));
    final c = await phase12Container(db, now);
    c.listen(v3LoansOverviewProvider, (_, _) {});
    c.listen(v3SavingWhoPutInProvider, (_, _) {});
    await _settle();
    final at = Map<String, Object?>.of(
      out[now.toIso8601String()]! as Map<String, Object?>,
    );
    final share = c.read(v3LoansOverviewProvider).shareOfPay;
    final who = c.read(v3SavingWhoPutInProvider);
    at['loansShareOfPay'] = {
      'monthlyEmis': share.monthlyEmis,
      'regularPay': share.regularPay,
      'isKnown': share.isKnown,
      'percent': share.percent,
      'band': share.band.name,
      'statusLine': share.statusLine,
    };
    at['savingsWhoPutIn'] = {
      'youPaise': who.youPaise,
      'ancyPaise': who.ancyPaise,
      'totalPaise': who.totalPaise,
      'youSharePct': who.youSharePct,
      'ancySharePct': who.ancySharePct,
    };
    out[now.toIso8601String()] = at;
    c.dispose();
    await db.close();
  }
  return out;
}
