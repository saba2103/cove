// V3.12l item 4: Phase 12 data safety (commits 2ec2132e..HEAD; base
// 1df0810d is release 3.0.0). Phase 12 adds no migration: the schema stays 22.
// 1. A realistic v22 phone (`phase12V22File`: V3.10i's lived-in seed plus a
//    missed by-you bill, EMI and SIP and an over-budget November) opened by
//    today's code: still 22, no migration step runs, every row of every
//    table identical before and after.
// 2. A Home layout saved by 3.0.0 (the default, and one edited with the real
//    Edit Home calls) loads with the same widgets, in the same places, at the
//    same sizes; none of the four new kinds appears until added.
// 3. Every figure on Home, Money, Bills, Loans and Savings at five fixed
//    clocks equals what 3.0.0 showed for the same data. The 3.0.0 side was
//    written by running `test/helpers/phase12_figures.dart` unchanged in a
//    worktree of 1df0810d (`test/v3/fixtures/phase12_figures_3_0_0.json`);
//    deliberate Phase 12 changes are listed one by one below.
// 4. Home's missed stack and the pages it opens (Bills, Loans, Savings) agree
//    on the realistic seed (ids and amounts).
//
// To rewrite the fixture: `git worktree add /tmp/cove-300 1df0810d`, copy
// test/helpers/phase12_figures.dart there with a test that writes
// `{'figures': phase12Figures(file), 'layouts': phase12Layouts(file)}` as
// JSON, run it, copy the JSON here, `git worktree remove /tmp/cove-300`.
import 'dart:convert';
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/commitments/commitment_providers.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_layout_controller.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/savings/saving_providers.dart';
import 'package:cove/v3/spends/category_settings.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import '../helpers/phase12_figures.dart';

const String _base = '1df0810d'; // release 3.0.0

typedef _Dump = Map<String, List<Map<String, Object?>>>;

Future<_Dump> _dump(AppDatabase db) async {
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

List<String> _captureLogs() {
  final logs = <String>[];
  final old = debugPrint;
  debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
  addTearDown(() => debugPrint = old);
  return logs;
}

Map<String, dynamic> _fixture() => jsonDecode(
      File('test/v3/fixtures/phase12_figures_3_0_0.json').readAsStringSync(),
    ) as Map<String, dynamic>;

/// [x] as it reads back from JSON (the fixture's types).
Object? _json(Object? x) => jsonDecode(jsonEncode(x));

/// V3.12p: Money left left the default order; a 3.0.0 layout's `moneyLeft`
/// (seeded from the old default, never added by anyone) is dropped on read.
List<dynamic> _noMoneyLeft(Object? items) => [
      for (final i in items as List)
        if ((i is List ? i.first : i is Map ? i['kind'] : i) != 'moneyLeft') i,
    ];

/// Every leaf where [a] and [b] differ, as `path -> (a, b)`.
void _diff(Object? a, Object? b, String path, Map<String, (Object?, Object?)> out) {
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3CategorySettingsNotifier.resetTestState();
    V3HomeLayoutNotifier.resetTestState();
    dir = await Directory.systemTemp.createTemp('cove_v312l_');
    addTearDown(() => dir.delete(recursive: true));
  });

  test('1. a realistic v22 phone opened by today\'s code: schema still 22, no '
      'migration runs, every row of every table identical', () async {
    // No migration in Phase 12: the version is 22 at 3.0.0 and at HEAD, and
    // nothing under the database code or the drift schemas changed.
    expect(_git(['show', '98d58160:lib/sync/db/app_database.dart']), contains('static const int currentSchemaVersion = 22;')); // release 3.1.0-alpha.3
    expect(
      _git(['show', '$_base:lib/sync/db/app_database.dart']),
      contains('static const int currentSchemaVersion = 22;'),
    );
    expect(
      _git(['diff', '--name-only', _base, '98d58160', '--', 'lib/sync', 'drift_schemas', 'test/drift']).trim(),
      isEmpty,
      reason: 'Phase 12 touches no database code or schema',
    );

    final file = await phase12V22File(dir, 'phone.sqlite');

    // Before: read-only, migrations off, and only if user_version is 22.
    // Read the v22 copy as it is, before v23 (V3.18b) opens it.
      final ro = AppDatabase.readOnly(file: file);
    final before = await _dump(ro);
    await ro.close();
    expect(before.values.fold<int>(0, (n, t) => n + t.length), greaterThan(1300));
    for (final t in [
      'local_expenses', 'local_subscriptions', 'local_commitment_payments',
      'local_budget_months', 'local_incomes', 'local_saving_entries',
      'local_saving_goals', 'local_saving_plans', 'local_papers',
      'local_paper_files', 'local_mood_entries', 'local_mood_attachments',
      'local_routines', 'local_calendar_events', 'local_habits', 'local_list_items',
    ]) {
      expect(before[t], isNotEmpty, reason: t);
    }

    // Today's code opens it the way the app does, and Home, Money, Bills,
    // Loans and Savings read it.
    final logs = _captureLogs();
    final db = AppDatabase(NativeDatabase(file));
    expect((await db.customSelect('PRAGMA user_version;').getSingle()).read<int>('user_version'), 25);
    final c = await phase12Container(db, p12Clocks[3]);
    for (final p in [v3HomeDataProvider, v3HomeMissedStackProvider, v3LoansOverviewProvider]) {
      c.listen(p, (_, _) {});
    }
    await _settle();
    expect(c.read(v3HomeMissedStackProvider), isNotEmpty);
    final after = await _dump(db);
    c.dispose();
    await db.close();
    expect(
        logs.where((l) => l.contains('migrated')),
        ['[AppDatabase] schema user_version migrated 22 -> 25'],
        reason: 'only the v23 step (V3.18b) ran',
      );

    expect(after.keys.toSet(), {...before.keys, 'local_file_transfers', 'local_unshared_entries'});
      expect(after['local_file_transfers'], isEmpty);
    for (final t in before.keys) {
      expect(after[t], equals(before[t]), reason: t);
    }

    // The schema is exactly the generated v22 one (validated on a copy).
    final copy = file.copySync('${dir.path}/validate.sqlite');
    dropV25AccountColumns(copy.path); // V3.21q: v22 has no v25 columns.
    final vdb = AppDatabase(NativeDatabase(copy));
    await SchemaVerifier(GeneratedHelper()).migrateAndValidate(vdb, 22);
    await vdb.close();
  });

  group('2. a Home layout saved by 3.0.0', () {
    final layouts = _fixture()['layouts'] as Map<String, dynamic>;
    const newKinds = {
      HomeWidgetKind.mood, HomeWidgetKind.documents,
      HomeWidgetKind.routines, HomeWidgetKind.freeTogether,
    };

    test('the default (no saved row) is the same widgets, places and sizes', () async {
      expect(_json(layoutItems(HomeLayoutState.defaults())), _noMoneyLeft(layouts['defaultItems']));
      expect([for (final k in HomeWidgetRegistry.defaultOrder) k.name], _noMoneyLeft(layouts['registryDefaultOrder']));
      for (final k in HomeWidgetRegistry.defaultOrder) {
        expect(HomeWidgetRegistry.specFor(k).size.name, layouts['registrySizes'][k.name], reason: k.name);
      }
      final file = await phase12V22File(dir, 'phone.sqlite');
      final db = AppDatabase(NativeDatabase(file));
      final c = await phase12Container(db, p12Clocks[2]);
      c.listen(v3HomeLayoutProvider, (_, _) {});
      await _settle();
      final s = c.read(v3HomeLayoutProvider);
      expect(s.hasPersistedRow, isFalse);
      expect(_json(layoutItems(s)), _noMoneyLeft(layouts['defaultItems']));
      expect(s.orderedKinds, isNot(contains(HomeWidgetKind.moneyLeft)));
      expect(s.orderedKinds.toSet().intersection(newKinds), isEmpty);
      c.dispose();
      await db.close();
    });

    test('an edited layout (moved, removed, a habit picked) loads the same, '
        'saves back byte for byte, and new kinds appear only once added', () async {
      final stored = layouts['customStoredJson'] as String;
      final file = await phase12V22File(dir, 'phone.sqlite');
      final db = AppDatabase(NativeDatabase(file));
      // The row exactly as 3.0.0 wrote it.
      await db.upsertHomeLayout(
        id: V3HomeLayoutNotifier.deterministicRowId(p12Home, p12Saba),
        homeId: p12Home,
        memberId: p12Saba,
        layoutJson: stored,
        updatedAt: DateTime.utc(2026, 12, 5),
      );
      final c = await phase12Container(db, p12Clocks[2]);
      c.listen(v3HomeLayoutProvider, (_, _) {});
      c.listen(v3HomeDataProvider, (_, _) {});
      await _settle();
      final s = c.read(v3HomeLayoutProvider);
      expect(s.hasPersistedRow, isTrue);
      expect(_json(layoutItems(s)), _noMoneyLeft(layouts['customItems']));
      expect(s.orderedKinds, isNot(contains(HomeWidgetKind.moneyLeft)));
      expect(s.orderedKinds.first, HomeWidgetKind.bills);
      expect(s.orderedKinds, isNot(contains(HomeWidgetKind.todo)));
      expect(s.selectedHabitId, 'h_walk');
      expect(s.toLayoutJson(), jsonEncode(_noMoneyLeft(jsonDecode(stored))),
          reason: 'saving it again writes the same row, minus the old Money left');
      expect(s.orderedKinds.toSet().intersection(newKinds), isEmpty);
      expect(c.read(v3HomeOrderedKindsProvider).kinds, s.orderedKinds);
      // The four new kinds are offered in Add a widget, not placed.
      expect(s.addableKindsFor(c.read(v3HomeDataProvider)), containsAll(<HomeWidgetKind>[
        HomeWidgetKind.mood, HomeWidgetKind.routines, HomeWidgetKind.freeTogether,
        if (!kIsWeb) HomeWidgetKind.documents,
      ]));

      // Adding Mood puts it last and moves nothing else.
      await c.read(v3HomeLayoutProvider.notifier).addWidgetAtEnd(HomeWidgetKind.mood);
      await _settle();
      final added = c.read(v3HomeLayoutProvider);
      expect(_json(layoutItems(added).take(s.items.length).toList()), _noMoneyLeft(layouts['customItems']));
      expect(added.orderedKinds.last, HomeWidgetKind.mood);
      c.dispose();
      await db.close();
    });

    test('stored sizes that differ from the registry are kept', () {
      // 3.0.0 reads a stored `size` as written (same `tryFromJson`); so does HEAD.
      final raw = jsonEncode([
        {'kind': 'photo', 'size': 'wide', 'options': {}},
        {'kind': 'goal', 'size': 'half', 'options': {}},
        {'kind': 'spent', 'size': 'half', 'options': {}},
      ]);
      final s = HomeLayoutState.fromLayoutJson(raw);
      expect(_json(layoutItems(s)), [
        ['photo', 'wide', {}],
        ['goal', 'half', {}],
        ['spent', 'half', {}],
      ]);
      expect(s.toLayoutJson(), raw);
    });

    // An unknown kind in a stored layout (a newer build's, from a backup) is
    // skipped without dropping the others: covered by V3.12i in
    // test/v3/v3_home_mood_documents_widgets_test.dart ("a saved layout with
    // an unknown kind: no crash, the others kept").
  });

  test('3. every figure on Home, Money, Bills, Loans and Savings equals 3.0.0 '
      'for the same data, except the listed Phase 12 decisions', () async {
    final old = _fixture()['figures'] as Map<String, dynamic>;
    final file = await phase12V22File(dir, 'phone.sqlite');
    final now = _json(await phase12Figures(file)) as Map<String, dynamic>;
    expect(now.keys, old.keys);

    // The data covers what matters: an over-budget month and missed bills,
    // EMIs and savings.
    final nov = old['2026-11-28T10:00:00.000'] as Map<String, dynamic>;
    expect(nov['home']['spent']['isOverBudget'], isTrue);
    expect(nov['money']['2026-11']['spends']['isOverBudget'], isTrue);
    final dec20 = old['2026-12-20T10:00:00.000'] as Map<String, dynamic>;
    expect(dec20['home']['spent']['isOverBudget'], isFalse);
    expect(dec20['billsPage']['missedBills'], hasLength(2));
    expect(dec20['billsPage']['missedLoans'], hasLength(1));
    expect(dec20['savingsPage']['missed'], hasLength(3));

    final diffs = <String, (Object?, Object?)>{};
    _diff(old, now, '', diffs);
    final unexplained = <String>[];
    for (final MapEntry(key: path, value: (was, isNow)) in diffs.entries) {
      final clock = path.split('/')[1];
      final at = now[clock] as Map<String, dynamic>;
      final missedSips = {for (final i in at['savingsPage']['missed'] as List) i['sip']}.length;
      final total = at['home']['signals']['totalSlippedCount'] as int;

      if (path.endsWith('/home/namesLabel')) {
        // V3.12c (build/reports/V3.12c.md, item 2): the names row draws the
        // loop and its label reads "Saba and Ancy", not "Saba & Ancy".
        expect((was, isNow), ('Saba & Ancy', 'Saba and Ancy'), reason: path);
      } else if (path.endsWith('/home/signals/totalSlippedCount')) {
        // V3.12k (build/reports/V3.12k.md, decisions 2 and 3): missed savings
        // join the headline count, one per SIP.
        expect(isNow, (was as int) + missedSips, reason: path);
      } else if (RegExp(r'/home/headline\[[01]\]$').hasMatch(path)) {
        // V3.12k: one item names what slipped ("Sort it today."); two or more
        // count payments ("Sort them today.").
        final line = at['home']['headline'] as List;
        if (total >= 2) {
          expect(line, [HomeHeadlineCopy.manyPaymentsSlippedLine1(total), HomeHeadlineCopy.paymentsSlippedLine2], reason: path);
        } else {
          expect(line[1], HomeHeadlineCopy.paymentSlippedLine2, reason: path);
        }
      } else if (RegExp(r'/billsPage/\d{4}-\d{2}/stillToGo\[\d+\]/status$').hasMatch(path)) {
        // V3.12k (build/reports/V3.12k.md, "What was built"): a day holding a
        // missed bill reads "20 OCT · MISSED" (was no word). Same bills, same
        // amounts.
        expect((was, isNow), (null, 'MISSED'), reason: path);
        final group = path.substring(0, path.length - '/status'.length);
        final parts = group.split('/');
        final items = ((now[clock]['billsPage'][parts[3]]['stillToGo'] as List)[
                int.parse(RegExp(r'\[(\d+)\]').firstMatch(parts[4])!.group(1)!)]
            as Map)['items'] as List;
        expect(items.any((i) => (i as List)[3] == true), isTrue, reason: path);
      } else {
        unexplained.add('$path: $was -> $isNow');
      }
    }
    expect(unexplained, isEmpty, reason: 'a figure changed in Phase 12 without a decision');
    // Each listed decision really shows on this data.
    expect(diffs.keys.where((p) => p.endsWith('/namesLabel')), hasLength(p12Clocks.length));
    expect(diffs.keys.where((p) => p.endsWith('/totalSlippedCount')), isNotEmpty);
    expect(diffs.keys.where((p) => p.endsWith('/status')), isNotEmpty);
  });

  test('3b. over budget is decided in paise (V3.12f)', () {
    // build/reports/V3.12f.md: Home's Spent widget now uses the Spends rule
    // (`spendAmountInPaise(budget - spent) < 0`). 3.0.0 used `spent > budget`,
    // which only differs below a paisa; on the seed both agree (test 3).
    expect(const V3SpentWidgetData(spent: 1000.004, budget: 1000).isOverBudget, isFalse,
        reason: '3.0.0 said over (1000.004 > 1000); less than a paisa is not over');
    expect(const V3SpentWidgetData(spent: 1000, budget: 1000).isOverBudget, isFalse,
        reason: 'exactly on budget is not over (as in 3.0.0)');
    expect(const V3SpentWidgetData(spent: 1000.01, budget: 1000).isOverBudget, isTrue);
  });

  test('4. on the realistic seed, the missed stack agrees with Bills, Loans and '
      'Savings at every clock', () async {
    final file = await phase12V22File(dir, 'phone.sqlite');
    var sawAllThree = false;
    for (final now in p12Clocks) {
      final db = AppDatabase(NativeDatabase(file));
      final c = await phase12Container(db, now);
      for (final p in [
        v3HomeMissedStackProvider, v3ViewerCommitmentsDueProvider, v3LoansOverviewProvider,
        v3MissedSavingItemsProvider, homeSignalsProvider, v3HomeMissedPaymentProvider,
      ]) {
        c.listen(p, (_, _) {});
      }
      await _settle();
      final stack = c.read(v3HomeMissedStackProvider);
      final due = c.read(v3ViewerCommitmentsDueProvider);
      final savings = oneMissedSavingPerSip(c.read(v3MissedSavingItemsProvider));
      List<(String, double)> of(V3MissedStackKind k) => [
            for (final i in stack.where((i) => i.kind == k)) (i.id, i.amount),
          ];
      final at = '$now';

      // Bills: the Bills page's missed bills (All tab).
      expect(of(V3MissedStackKind.bill),
          [for (final i in due.missedBills) ('${i.subscription.id}|${i.dueOn}', i.amount)], reason: at);
      // EMIs: the Loans page's missed card list, and its overview.
      expect(of(V3MissedStackKind.emi),
          [for (final i in due.missedLoans) ('${i.subscription.id}|${i.dueOn}', i.amount)], reason: at);
      final loans = c.read(v3LoansOverviewProvider);
      expect(loans.missedLoanCount, of(V3MissedStackKind.emi).length, reason: at);
      if (loans.oldestMissedLoan != null) {
        expect(of(V3MissedStackKind.emi).first.$1,
            '${loans.oldestMissedLoan!.subscription.id}|${loans.oldestMissedLoan!.dueOn}', reason: at);
      }
      // Savings: one per SIP, its oldest; the Savings page's card is the first.
      expect(of(V3MissedStackKind.saving).toSet(),
          {for (final i in savings) ('${i.sip.subscriptionId}|${i.dueOn}', i.amount)}, reason: at);
      final first = c.read(v3MissedSavingItemsProvider).firstOrNull;
      if (first != null) {
        expect(of(V3MissedStackKind.saving).map((e) => e.$1),
            contains('${first.sip.subscriptionId}|${first.dueOn}'), reason: at);
      }
      // Home's headline counts the stack; the old card counts its bills and EMIs.
      expect(c.read(homeSignalsProvider).totalSlippedCount, stack.length, reason: at);
      expect(c.read(v3HomeMissedPaymentProvider)?.totalCount ?? 0,
          due.missedBills.length + due.missedLoans.length, reason: at);

      if (now == p12Clocks[3]) {
        // 20 Dec: Gold loan, the Goa RD (oldest of three months) and two bills.
        expect([for (final i in stack) (i.kind, i.id, i.amount)], [
          (V3MissedStackKind.emi, 'loan_gold|2026-11-11', 5600.0),
          (V3MissedStackKind.saving, 'sip_byyou|2026-10-08', 3000.0),
          (V3MissedStackKind.bill, 'bill_water|2026-12-04', 800.0),
          (V3MissedStackKind.bill, 'bill_school|2026-12-18', 3200.0),
        ]);
        sawAllThree = true;
      }
      c.dispose();
      await db.close();
    }
    expect(sawAllThree, isTrue);
  });
}
