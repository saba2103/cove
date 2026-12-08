// V3.14j item 5: the figure dump shared by 3.1.0-alpha.4 (810705e7) and
// HEAD.
//
// This file must compile at both commits: it reads only providers and fields
// that exist with the same name at 810705e7. It is copied unchanged into a
// worktree of 810705e7 to write `test/v3/fixtures/phase14_figures_alpha4.json`
// and read at HEAD by `test/v3/v3_phase14_release_data_test.dart`.
//
// It adds Accounts, Time and Documents to Phase 13's dump (Home, Money,
// Spends, Bills, Loans, Savings).
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/account_providers.dart';
import 'package:cove/v3/documents/documents_providers.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import 'phase12_figures.dart';
import 'phase13_figures.dart';

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

final List<ProviderListenable<Object?>> _watched = [
  v3AccountsOverviewProvider,
  v3TimePageDataProvider,
  v3DocFoldersProvider,
  v3VisiblePapersProvider,
  v3PaperFolderCountsProvider,
  v3PapersComingUpProvider,
];

Map<String, Object?> _accountsAt(ProviderContainer c) {
  final o = c.read(v3AccountsOverviewProvider);
  List<Object?> entries(List<V3AccountListEntry> list) => [
    for (final e in list)
      {
        'account': e.account.toJson(),
        'kind': e.kind.name,
        'label': e.displayLabel,
        'partner': e.isPartnerOwned,
        'badge': e.ownerBadgeLabel,
        'cycleTotal': e.currentCycleSummary?.totalPaise,
        'cycleSpends': e.currentCycleSummary?.spendTotalPaise,
        'cycleEmis': e.currentCycleSummary?.emiTotalPaise,
        'statementTotal': e.statementCycleSummary?.totalPaise,
        'bankMonth': e.bankPlanningMonth,
      },
  ];
  return {
    'all': entries(o.allEntries),
    'banks': [for (final e in o.activeBankEntries) e.account.id],
    'cards': [for (final e in o.activeCardEntries) e.account.id],
    'stopped': [for (final e in o.stoppedEntries) e.account.id],
    'cardsSoFar': o.totalCardsSoFarPaise,
  };
}

Map<String, Object?> _timeAt(ProviderContainer c) {
  final d = c.read(v3TimePageDataProvider).value;
  if (d == null) return {'loaded': false};
  return {
    'today': d.today.toIso8601String(),
    'nowMinute': d.nowMinute,
    'isDayOne': d.isDayOne,
    'slots': [for (final s in d.slots) s.name],
    'nowIndex': d.nowIndex,
    'freeFrom': d.free.fromMinute,
    'freeEnd': d.free.dayEndMinute,
    'freeWindows': d.free.windows.length,
    'routinesLeft': d.routinesLeft.length,
    'routinesDone': d.routinesDoneToday,
    'plansToday': d.plansToday,
    'bigDay': d.bigDayTitle,
    'bigDayDate': d.bigDayDate?.toIso8601String(),
    'jobsAtHome': d.jobsAtHome,
    'habits': d.habitsCount,
    'habitsLeft': d.habitsLeftToday,
    'streak': d.habitStreak,
  };
}

Map<String, Object?> _documentsAt(ProviderContainer c) {
  final papers = c.read(v3VisiblePapersProvider).value ?? const [];
  final counts = c.read(v3PaperFolderCountsProvider).value ?? const {};
  final coming = c.read(v3PapersComingUpProvider).value ?? const [];
  final folders = c.read(v3DocFoldersProvider).value ?? const [];
  return {
    'folders': [for (final f in folders) f.toJson()],
    'papers': [for (final p in papers) p.toJson()],
    'counts': {
      for (final e in counts.entries) e.key: [e.value.papers, e.value.private],
    },
    'comingUp': [for (final p in coming) p.id],
  };
}

/// Phase 13's figures plus Accounts, Time and Documents, at every clock in
/// [p12Clocks].
Future<Map<String, Object?>> phase14Figures(File file) async {
  final out = Map<String, Object?>.of(await phase13Figures(file));
  for (final now in p12Clocks) {
    final db = AppDatabase(NativeDatabase(file));
    final c = await phase12Container(db, now);
    for (final p in _watched) {
      c.listen(p, (_, _) {});
    }
    await _settle();
    final at = Map<String, Object?>.of(
      out[now.toIso8601String()]! as Map<String, Object?>,
    );
    at['accountsPage'] = _accountsAt(c);
    at['timePage'] = _timeAt(c);
    at['documentsPage'] = _documentsAt(c);
    out[now.toIso8601String()] = at;
    c.dispose();
    await db.close();
  }
  return out;
}
