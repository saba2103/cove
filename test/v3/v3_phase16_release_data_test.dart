// V3.16j item 6: Phase 16 data safety (base 219079e9 is release
// 3.1.0-alpha.6). Phase 16 adds no migration: the schema stays 22.
// 1. A realistic v22 phone (Phase 12's, plus a skipped bill month, a skipped
//    loan EMI, a skipped salary month and an expected one-time income, all
//    rows alpha.6 already holds) opened by today's code: still 22, no
//    migration step runs, every row of every table identical.
// 2. Every figure on Home, Money, Spends, Bills, Loans, Savings and Accounts
//    (plus Time and Documents) in Together equals what alpha.6 showed for the
//    same data, except the paths in [_allowed], each named by the change log.
//    The alpha.6 side was written by running `test/helpers/phase16_figures.dart`
//    unchanged in a worktree of 219079e9
//    (`test/v3/fixtures/phase16_figures_alpha6.json`).
//
// To rewrite the fixture: `git worktree add --detach /tmp/cove_alpha6
// 219079e9`, copy test/helpers/phase16_figures.dart there with a test that
// writes `{'commit': '219079e9', 'figures': phase16Figures(phase16V22File())}`
// as JSON, run it, copy the JSON here, `git worktree remove --force
// /tmp/cove_alpha6`.
import 'dart:convert';
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/income_data.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase12_figures.dart';
import '../helpers/phase16_figures.dart';

const String _base = '219079e9'; // release 3.1.0-alpha.6
// Pinned end (V3.18a): Phase 18 adds a Supabase migration.
const String _end = 'bcc42f68'; // release 3.1.0-alpha.7

typedef _Dump = Map<String, List<Map<String, Object?>>>;

Future<_Dump> _dump(AppDatabase db) async {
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

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

String _git(List<String> args) {
  final r = Process.runSync('git', args);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return r.stdout as String;
}

Object? _json(Object? x) => jsonDecode(jsonEncode(x));

void _diff(
  Object? a,
  Object? b,
  String path,
  Map<String, (Object?, Object?)> out,
) {
  if (a is Map && b is Map) {
    for (final k in {...a.keys, ...b.keys}) {
      _diff(a[k], b[k], '$path/$k', out);
    }
  } else if (a is List && b is List && a.length == b.length) {
    for (var i = 0; i < a.length; i++) {
      _diff(a[i], b[i], '$path[$i]', out);
    }
  } else if (jsonEncode(a) != jsonEncode(b)) {
    out[path] = (a, b);
  }
}

/// Figure paths the change log says change in Phase 16, each with its
/// reason. A path matches when the pattern matches the diff path
/// (`/<clock>/<block>/...`). Anything else that differs fails the test.
///
/// The realistic data has one skipped loan EMI (Gold loan, Nov 2026). Test
/// 2b proves every allowed difference comes from it: with that one row
/// removed, HEAD's loan figures equal alpha.6's exactly.
final Map<RegExp, String> _allowed = <RegExp, String>{
  RegExp(r'/loansPage/running\[\d+\]\[5\]$'):
      "V3.16b (decision 'Skip this month' on loans, PROPOSED rule 2): a "
      "skipped EMI moves that loan's last-EMI month out by one month. Its "
      'balance, paid count, left to pay and next due stay equal.',
  RegExp(r'/loansPlan/\d+/(rolled|active)(Months|LoanFree)$'):
      'Change log 17 / V3.16b-c: Get loan-free sooner reads a skipped EMI '
      'as moved out a month, so the plan’s loan-free month and its months '
      'count move out by one when the skipped loan is the last to close.',
  RegExp(r'/loansPlan/\d+/activeCloses\[\d+\]\[[01]\]$'):
      'Change log 17 / V3.16c: computeLoanPlan pays no EMI in a skipped '
      'month, so the skipped loan closes a month later (and can swap order '
      'with the loan that closes next).',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v316j_');
    addTearDown(() => dir.delete(recursive: true));
  });

  test(
    '1. no migration in Phase 16: schema 22 at alpha.6 and HEAD; a realistic '
    'v22 phone with skipped months and an expected income opens with every '
    'row of every table identical',
    () async {
      expect(_git(['show', '$_end:lib/sync/db/app_database.dart']), contains('static const int currentSchemaVersion = 22;'));
      expect(
        _git(['show', '$_base:lib/sync/db/app_database.dart']),
        contains('static const int currentSchemaVersion = 22;'),
      );
      expect(
        _git([
          'diff',
          '--name-only',
          _base,
          _end,
          '--',
          'lib/sync/db',
          'drift_schemas',
          'test/drift',
          'supabase',
        ]).trim(),
        isEmpty,
        reason: 'Phase 16 touches no database schema or Supabase migration',
      );

      final file = await phase16V22File(dir, 'phone.sqlite');
      // Read the v22 copy as it is, before v23 (V3.18b) opens it.
      final ro = AppDatabase.readOnly(file: file);
      final before = await _dump(ro);
      await ro.close();
      expect(before['local_expenses']!.length, greaterThan(400));
      expect(
        before['local_commitment_payments']!.where(
          (r) => r['state'] == 'skipped',
        ),
        hasLength(2),
      );
      expect(
        before['local_income_receipts']!.where((r) => r['state'] == 'skipped'),
        hasLength(2),
      );
      expect(
        before['local_incomes']!.where((r) => r['id'] == 'inc_expected'),
        hasLength(1),
      );

      final logs = <String>[];
      final old = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
      addTearDown(() => debugPrint = old);

      final db = AppDatabase(NativeDatabase(file));
      expect(
        (await db.customSelect('PRAGMA user_version;').getSingle()).read<int>(
          'user_version',
        ),
        24,
      );
      final c = await phase12Container(db, p12Clocks[3]);
      // Open what Phase 16 reads: Bills (Skipped in), Loans (Get loan-free
      // sooner) and Income (expected, skipped).
      c.listen(v3CurrentBillsPageOverviewProvider, (_, _) {});
      c.listen(v3LoansOverviewProvider, (_, _) {});
      c.listen(v3IncomeResolutionsForMonthProvider('2026-12'), (_, _) {});
      await _settle();
      final after = await _dump(db);
      c.dispose();
      await db.close();
      expect(
        logs.where((l) => l.contains('migrated')),
        ['[AppDatabase] schema user_version migrated 22 -> 24'],
        reason: 'only the v23 step (V3.18b) ran',
      );
      expect(after.keys.toSet(), {...before.keys, 'local_file_transfers', 'local_unshared_entries'});
      expect(after['local_file_transfers'], isEmpty);
      for (final t in before.keys) {
        expect(after[t], equals(before[t]), reason: t);
      }
    },
  );

  test('2. every figure on Home, Money, Spends, Bills, Loans, Savings and '
      'Accounts in Together equals alpha.6 for the same data, except what the '
      'change log changes', () async {
    final fixture =
        jsonDecode(
              File(
                'test/v3/fixtures/phase16_figures_alpha6.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    expect(fixture['commit'], _base);
    final old = fixture['figures'] as Map<String, dynamic>;
    final file = await phase16V22File(dir, 'phone.sqlite');
    final now = _json(await phase16Figures(file)) as Map<String, dynamic>;
    expect(now.keys, old.keys);

    final diffs = <String, (Object?, Object?)>{};
    _diff(old, now, '', diffs);
    // ignore: avoid_print
    print('compared ${_count(old)} figures; ${diffs.length} differ');
    for (final e in diffs.entries) {
      // ignore: avoid_print
      print(
        'DIFF ${e.key}: ${jsonEncode(e.value.$1)} -> ${jsonEncode(e.value.$2)}',
      );
    }
    diffs.removeWhere((k, _) => _allowed.keys.any((a) => a.hasMatch(k)));
    expect(
      diffs.entries.map((e) => '${e.key}: ${e.value.$1} -> ${e.value.$2}'),
      isEmpty,
      reason:
          'a Together figure changed in Phase 16 that the change log '
          'does not name',
    );
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('2b. every allowed difference comes from the skipped EMI: without '
      'that one row, the end months and the plan equal alpha.6', () async {
    final old =
        (jsonDecode(
                  File(
                    'test/v3/fixtures/phase16_figures_alpha6.json',
                  ).readAsStringSync(),
                )
                as Map<String, dynamic>)['figures']
            as Map<String, dynamic>;
    final file = await phase16V22File(dir, 'phone.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    await db.customStatement(
      "DELETE FROM local_commitment_payments WHERE id = 'pay_loan_gold_skip_11';",
    );
    await db.close();
    final now = _json(await phase16Figures(file)) as Map<String, dynamic>;
    final diffs = <String, (Object?, Object?)>{};
    for (final clock in old.keys) {
      for (final block in ['loansPage', 'loansPlan']) {
        _diff(old[clock][block], now[clock][block], '/$clock/$block', diffs);
      }
    }
    // Without the skip, November is simply missed (so the missed count and
    // next due differ, as they would at alpha.6 too); what must vanish is
    // every allowed path: the end month and the plan.
    expect(
      diffs.keys.where((k) => _allowed.keys.any((a) => a.hasMatch(k))),
      isEmpty,
      reason: 'an allowed difference is not caused by the skipped EMI',
    );
    expect(diffs.keys.where((k) => k.contains('/loansPlan/')), isEmpty);
  }, timeout: const Timeout(Duration(minutes: 4)));
}

int _count(Object? x) => x is Map
    ? x.values.fold(0, (s, v) => s + _count(v))
    : x is List
    ? x.fold(0, (s, v) => s + _count(v))
    : 1;
