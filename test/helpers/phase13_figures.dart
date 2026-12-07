// V3.13h item 4: the figure dump shared by 3.1.0-alpha.3 (98d58160) and HEAD.
//
// This file must compile at both commits: it reads only providers and fields
// that exist with the same name at 98d58160. It is copied unchanged into a
// worktree of 98d58160 to write `test/v3/fixtures/phase13_figures_alpha3.json`
// and read at HEAD by `test/v3/v3_phase13_release_data_test.dart`.
//
// It adds the Spends page to Phase 12's dump (Home, Money, Bills, Loans,
// Savings): every spend of the month and the one before, in the page's day
// order with its stored date and time, the day totals, who spent, the
// categories, the daily series and the month list's rows.
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/spends/spend_providers.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import 'phase12_figures.dart';

String _mm(int m) => m.toString().padLeft(2, '0');
String _monthKey(DateTime d) => '${d.year}-${_mm(d.month)}';

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

List<ProviderListenable<Object?>> _watched(String month, String prev) => [
      v3AllDayToDaySpendsProvider,
      v3MonthPickerItemsProvider,
      for (final m in [month, prev]) ...[
        v3MonthSpendsProvider(m),
        v3MonthSpendTotalsProvider(m),
        v3DaySpendGroupsForMonthProvider(m),
        v3WhoSpentForMonthProvider(m),
        v3CategorySpendRowsForMonthProvider(m),
        v3DailySpendSeriesForMonthProvider(m),
      ],
    ];

Map<String, Object?> _spendsAt(ProviderContainer c, DateTime now) {
  final month = _monthKey(now);
  final prev = _monthKey(DateTime(now.year, now.month - 1));
  T r<T>(ProviderListenable<T> p) => c.read(p);

  Map<String, Object?> forMonth(String m) {
    final who = r(v3WhoSpentForMonthProvider(m));
    return {
      'days': [
        for (final g in r(v3DaySpendGroupsForMonthProvider(m)))
          {
            'date': g.date.toIso8601String(),
            'dayTotal': g.dayTotal,
            'spends': [
              for (final e in g.spends)
                [e.id, e.amount, e.expenseDate.toIso8601String(), e.category, e.paidBy],
            ],
          },
      ],
      'who': {
        'viewer': [who.viewer.label, who.viewer.amount, who.viewer.sharePercent],
        'partner': [who.partner.label, who.partner.amount, who.partner.sharePercent],
        'total': who.totalSpent,
      },
      'categories': [
        for (final row in r(v3CategorySpendRowsForMonthProvider(m)))
          [row.label, row.total, row.spendCount],
      ],
      'daily': {
        'dailyBudget': r(v3DailySpendSeriesForMonthProvider(m)).dailyBudget,
        'days': [
          for (final d in r(v3DailySpendSeriesForMonthProvider(m)).days) d.dayTotal,
        ],
      },
    };
  }

  return {
    month: forMonth(month),
    prev: forMonth(prev),
    'allSpends': r(v3AllDayToDaySpendsProvider).length,
    'monthList': [
      for (final i in r(v3MonthPickerItemsProvider))
        {
          'month': i.month,
          'title': i.title,
          'isCurrent': i.isCurrentMonth,
          'spent': i.spent,
          'statusLine': i.statusLine,
          'tone': i.statusTone.name,
        },
    ],
  };
}

/// Phase 12's figures plus the Spends page, at every clock in [p12Clocks].
Future<Map<String, Object?>> phase13Figures(File file) async {
  final out = Map<String, Object?>.of(await phase12Figures(file));
  for (final now in p12Clocks) {
    final db = AppDatabase(NativeDatabase(file));
    final c = await phase12Container(db, now);
    final month = _monthKey(now);
    final prev = _monthKey(DateTime(now.year, now.month - 1));
    for (final p in _watched(month, prev)) {
      c.listen(p, (_, _) {});
    }
    await _settle();
    final at = Map<String, Object?>.of(out[now.toIso8601String()]! as Map<String, Object?>);
    at['spendsPage'] = _spendsAt(c, now);
    out[now.toIso8601String()] = at;
    c.dispose();
    await db.close();
  }
  return out;
}
