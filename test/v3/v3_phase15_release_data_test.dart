// V3.15j item 6: Phase 15 data safety (base 526a3721 is release
// 3.1.0-alpha.5). Phase 15 adds no migration: the schema stays 22.
// 1. A realistic v22 phone (`phase12V22File`) opened by today's code: still
//    22, no migration step runs, every row of every table identical.
// 2. Every figure on Home, Money, Spends, Bills, Loans, Savings, Accounts,
//    Time and Documents in Together (the household providers every page
//    opens on) equals what alpha.5 showed for the same data. The alpha.5 side
//    was written by running `test/helpers/phase15_figures.dart` unchanged in
//    a worktree of 526a3721 (`test/v3/fixtures/phase15_figures_alpha5.json`).
//    No figure differs, so the allow list is empty. What the change log
//    changes is what the page draws, not a figure (both are proved below):
//    - Share of your pay (entry 29): the Loans page no longer shows it; the
//      figure is still computed (the Add a loan sheet uses it) and equal.
//    - Who put it in (entries 22, 24): the household breakdown is equal; the
//      page cards now read each person's view (V3.15g), which adds up to the
//      same Put in.
// 3. A saved legacy custom split keeps its amounts, in the database and on
//    each person's view, after opening and after an unrelated edit; only a
//    Save through the Who pays form (which always clears it) makes it half
//    each.
//
// To rewrite the fixture: `git worktree add /tmp/cove-alpha5 526a3721`, copy
// test/helpers/phase15_figures.dart there with a test that writes
// `{'commit': '526a3721', 'figures': phase15Figures(file)}` as JSON, run it,
// copy the JSON here, `git worktree remove /tmp/cove-alpha5`.
import 'dart:convert';
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/savings/saving_providers.dart';
import 'package:cove/v3/savings/saving_view.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase12_figures.dart';
import '../helpers/phase15_figures.dart';

const String _base = '526a3721'; // release 3.1.0-alpha.5
// Pinned end (V3.18a): Phase 18 adds a Supabase migration.
const String _end = '219079e9'; // release 3.1.0-alpha.6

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

/// Figure paths the change log says change in Phase 15. Empty: see the
/// header (the changes are in what the pages draw, not in the figures).
const Set<String> _allowedChanges = <String>{};

int _p(double rupees) => (rupees * 100).round();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v315j_');
    addTearDown(() => dir.delete(recursive: true));
  });

  test(
    '1. no migration in Phase 15: schema 22 at alpha.5 and HEAD; a realistic '
    'v22 phone opens with every row of every table identical',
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
        reason: 'Phase 15 touches no database schema or Supabase migration',
      );

      final file = await phase12V22File(dir, 'phone.sqlite');
      // Read the v22 copy as it is, before v23 (V3.18b) opens it.
      final ro = AppDatabase.readOnly(file: file);
      final before = await _dump(ro);
      await ro.close();
      expect(before['local_expenses']!.length, greaterThan(400));
      expect(before['local_subscriptions']!, isNotEmpty);
      expect(before['local_saving_entries']!, isNotEmpty);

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
      // Open the Phase 15 providers too: the view and the who cards.
      c.listen(v3LoansWhoPaysProvider, (_, _) {});
      c.listen(v3SavingWhoPutInSidesProvider, (_, _) {});
      c.listen(v3CurrentBillsPageOverviewProvider, (_, _) {});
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

  test('2. every figure on Home, Money, Spends, Bills, Loans, Savings, '
      'Accounts, Time and Documents in Together equals alpha.5 for the same '
      'data', () async {
    final fixture =
        jsonDecode(
              File(
                'test/v3/fixtures/phase15_figures_alpha5.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    expect(fixture['commit'], _base);
    final old = fixture['figures'] as Map<String, dynamic>;
    final file = await phase12V22File(dir, 'phone.sqlite');
    final now = _json(await phase15Figures(file)) as Map<String, dynamic>;
    expect(now.keys, old.keys);

    // The data really has accounts, papers, habits, loans and put-ins.
    final dec = old['2026-12-20T10:00:00.000'] as Map<String, dynamic>;
    expect((dec['accountsPage']['all'] as List), isNotEmpty);
    expect((dec['documentsPage']['papers'] as List), isNotEmpty);
    expect(dec['timePage']['habits'], greaterThan(0));
    expect(dec['loansShareOfPay']['monthlyEmis'], greaterThan(0));
    expect(dec['savingsWhoPutIn']['totalPaise'], greaterThan(0));

    final diffs = <String, (Object?, Object?)>{};
    _diff(old, now, '', diffs);
    diffs.removeWhere((k, _) => _allowedChanges.any((a) => k.endsWith(a)));
    expect(
      diffs.entries.map((e) => '${e.key}: ${e.value.$1} -> ${e.value.$2}'),
      isEmpty,
      reason: 'a Together figure changed in Phase 15',
    );
  }, timeout: const Timeout(Duration(minutes: 4)));

  test(
    '2b. the new Together cards add up to the figures above them: Who pays '
    'the EMIs to Every month and Left to pay, Who put it in to Put in',
    () async {
      final file = await phase12V22File(dir, 'phone.sqlite');
      for (final at in p12Clocks) {
        final db = AppDatabase(NativeDatabase(file));
        final c = await phase12Container(db, at);
        c.listen(v3LoansWhoPaysProvider, (_, _) {});
        c.listen(v3LoansOverviewProvider, (_, _) {});
        c.listen(v3SavingWhoPutInSidesProvider, (_, _) {});
        c.listen(v3PortfolioSummaryProvider, (_, _) {});
        await _settle();
        final loans = c.read(v3LoansOverviewProvider);
        final who = c.read(v3LoansWhoPaysProvider)!;
        expect(
          _p(who.viewer.monthlyEmis) + _p(who.partner.monthlyEmis),
          _p(loans.monthlyEmis),
          reason: '$at EMIs',
        );
        expect(
          _p(who.viewer.leftToPay) + _p(who.partner.leftToPay),
          _p(loans.leftToPay),
          reason: '$at left',
        );
        final sides = c.read(v3SavingWhoPutInSidesProvider)!;
        expect(
          _p(sides.viewer) + _p(sides.partner),
          c.read(v3PortfolioSummaryProvider).putInPaise,
          reason: '$at put in',
        );
        c.dispose();
        await db.close();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    '3. a saved custom split keeps its amounts after opening and after an '
    'unrelated edit; only a Save through Who pays makes it half each',
    () async {
      final now = p12Clocks[3];
      final file = await phase12V22File(dir, 'phone.sqlite');
      const split = '{"you":20000,"ancy":12000}';
      final seed = AppDatabase(NativeDatabase(file));
      final rent = (await seed.getSubscriptionById('bill_rent'))!;
      expect(rent.amount, 32000);
      await seed.customStatement(
        "UPDATE local_subscriptions SET who_pays = 'both', paid_by = 'split', "
        "split_json = '$split' WHERE id = 'bill_rent';",
      );
      await seed.close();

      Future<double?> rentIn(AppDatabase db, V3View view) async {
        final c = await phase12Container(
          db,
          now,
          extra: [v3ViewProvider.overrideWith(() => V3ViewController(view))],
        );
        c.listen(v3CurrentBillsPageOverviewProvider, (_, _) {});
        await _settle();
        final o = c.read(v3CurrentBillsPageOverviewProvider);
        final rows = [
          for (final g in [...o.stillToGoGroups, ...o.paidGroups]) ...g.items,
        ];
        final hit = rows.where((i) => i.subscription.id == 'bill_rent');
        c.dispose();
        return hit.isEmpty ? null : hit.first.amount;
      }

      // Opened: nothing written, and each view reads its saved amount.
      var db = AppDatabase(NativeDatabase(file));
      expect(await rentIn(db, V3View.viewer), 20000);
      expect(await rentIn(db, V3View.partner), 12000);
      expect(await rentIn(db, V3View.together), 32000);
      expect((await db.getSubscriptionById('bill_rent'))!.splitJson, split);

      // An edit that does not touch who pays keeps the split.
      final c = await phase12Container(db, now);
      await _settle();
      await c
          .read(commitmentsControllerProvider)
          .editCommitment(
            id: 'bill_rent',
            name: 'House rent',
            nowOverride: now,
          );
      await _settle();
      c.dispose();
      final edited = (await db.getSubscriptionById('bill_rent'))!;
      expect(edited.name, 'House rent');
      expect(edited.splitJson, split);
      expect(edited.whoPays, 'both');
      expect(await rentIn(db, V3View.viewer), 20000);
      expect(await rentIn(db, V3View.partner), 12000);

      // Save through the Who pays form: it always passes clearCustomSplit
      // (V3.15c), so Both becomes half each.
      final c2 = await phase12Container(db, now);
      await _settle();
      await c2
          .read(commitmentsControllerProvider)
          .editCommitment(
            id: 'bill_rent',
            whoPays: CommitmentWhoPays.both,
            clearCustomSplit: true,
            nowOverride: now,
          );
      await _settle();
      c2.dispose();
      final saved = (await db.getSubscriptionById('bill_rent'))!;
      expect(saved.splitJson, isNull);
      expect(saved.whoPays, 'both');
      expect(saved.amount, 32000);
      expect(await rentIn(db, V3View.viewer), 16000);
      expect(await rentIn(db, V3View.partner), 16000);
      await db.close();
      db = AppDatabase(NativeDatabase(file));
      expect((await db.getSubscriptionById('bill_rent'))!.splitJson, isNull);
      await db.close();
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
