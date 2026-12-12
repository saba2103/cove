// V3.13h item 4: Phase 13 data safety (base 98d58160 is release
// 3.1.0-alpha.3). Phase 13 adds no migration: the schema stays 22.
// 1. A realistic v22 phone (`phase12V22File`) opened by today's code: still
//    22, no migration step runs, every row of every table identical.
// 2. Every figure on Home, Money, Spends, Bills, Loans and Savings at five
//    fixed clocks equals what alpha.3 showed for the same data. The alpha.3
//    side was written by running `test/helpers/phase13_figures.dart`
//    unchanged in a worktree of 98d58160
//    (`test/v3/fixtures/phase13_figures_alpha3.json`). Spends keep their
//    stored date and time; the month totals do not move. The one listed
//    Phase 13 change is checked value by value.
// 3. Old spends (from the realistic seed, months back) open on the Spend
//    page with the day only, and edit: the new amount is saved and the
//    stored date and time are kept.
//
// To rewrite the fixture: `git worktree add /tmp/cove-alpha3 98d58160`, copy
// test/helpers/phase13_figures.dart there with a test that writes
// `{'commit': '98d58160', 'figures': phase13Figures(file)}` as JSON, run it,
// copy the JSON here, `git worktree remove /tmp/cove-alpha3`.
import 'dart:convert';
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../helpers/phase12_figures.dart';
import '../helpers/phase13_figures.dart';
import 'item_sheet_harness.dart';

const String _base = '98d58160'; // release 3.1.0-alpha.3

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
      t: (await db.customSelect('SELECT * FROM "$t" ORDER BY rowid;').get()).map((r) => r.data).toList(),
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
  });

  group('database and figures', () {
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('cove_v313h_');
      addTearDown(() => dir.delete(recursive: true));
    });

    test('1. no migration in Phase 13: schema 22 at alpha.3 and HEAD; a realistic '
        'v22 phone opens with every row of every table identical', () async {
      expect(_git(['show', '810705e7:lib/sync/db/app_database.dart']), contains('static const int currentSchemaVersion = 22;')); // release 3.1.0-alpha.4
      expect(
        _git(['show', '$_base:lib/sync/db/app_database.dart']),
        contains('static const int currentSchemaVersion = 22;'),
      );
      expect(
        _git(['diff', '--name-only', _base, '810705e7', '--', 'lib/sync', 'drift_schemas', 'test/drift', 'supabase']).trim(),
        isEmpty,
        reason: 'Phase 13 touches no database code, schema or Supabase migration',
      );

      final file = await phase12V22File(dir, 'phone.sqlite');
      // Read the v22 copy as it is, before v23 (V3.18b) opens it.
      final ro = AppDatabase.readOnly(file: file);
      final before = await _dump(ro);
      await ro.close();
      expect(before['local_expenses']!.length, greaterThan(400));

      final logs = <String>[];
      final old = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
      addTearDown(() => debugPrint = old);

      final db = AppDatabase(NativeDatabase(file));
      expect((await db.customSelect('PRAGMA user_version;').getSingle()).read<int>('user_version'), 24);
      final c = await phase12Container(db, p12Clocks[3]);
      c.listen(v3HomeDataProvider, (_, _) {});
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
    });

    test('2. every figure on Home, Money, Spends, Bills, Loans and Savings equals '
        'alpha.3 for the same data, except the one listed Phase 13 decision', () async {
      final fixture = jsonDecode(File('test/v3/fixtures/phase13_figures_alpha3.json').readAsStringSync())
          as Map<String, dynamic>;
      expect(fixture['commit'], _base);
      final old = fixture['figures'] as Map<String, dynamic>;
      final file = await phase12V22File(dir, 'phone.sqlite');
      final now = _json(await phase13Figures(file)) as Map<String, dynamic>;
      expect(now.keys, old.keys);

      // The data really has spends at their own times, in months with and
      // without a budget.
      final nov = old['2026-11-28T10:00:00.000'] as Map<String, dynamic>;
      final days = nov['spendsPage']['2026-11']['days'] as List;
      expect(days.length, greaterThan(20));
      final times = {
        for (final d in days)
          for (final s in d['spends'] as List) (s as List)[2].toString().substring(11),
      };
      expect(times.length, greaterThan(1), reason: 'spends carry different times of day');

      final diffs = <String, (Object?, Object?)>{};
      _diff(old, now, '', diffs);
      final unexplained = <String>[];
      for (final MapEntry(key: path, value: (was, isNow)) in diffs.entries) {
        if (RegExp(r'/spendsPage/monthList\[\d+\]/statusLine$').hasMatch(path)) {
          // V3.13d, PROPOSED (build/reports/V3.13d.md): a past month with no
          // budget shows only its total in the month menu, no "n spends".
          expect(was, matches(RegExp(r'^\d+ spends?$')), reason: path);
          expect(isNow, '', reason: path);
          final row = path.substring(0, path.length - '/statusLine'.length);
          final clock = path.split('/')[1];
          final i = int.parse(RegExp(r'\[(\d+)\]$').firstMatch(row)!.group(1)!);
          final item = (now[clock]['spendsPage']['monthList'] as List)[i] as Map;
          expect(item['tone'], 'neutral', reason: path);
          expect(item['isCurrent'], isFalse, reason: path);
        } else {
          unexplained.add('$path: $was -> $isNow');
        }
      }
      expect(unexplained, isEmpty, reason: 'a figure changed in Phase 13 without a decision:\n${unexplained.join('\n')}');
      // Spends' dates, times, totals and order are among the compared leaves.
      expect(diffs.keys.where((p) => p.contains('/days[')), isEmpty);
      expect(diffs.keys.where((p) => p.contains('/spends/')), isEmpty);
    });
  });

  testWidgets('3. an old spend opens with the day only, and an edit keeps its stored date and time',
      (tester) async {
    await loadV3GoldenAssets(tester);
    tester.view
      ..physicalSize = const Size(393, 852) * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final (db, c, spend) = (await tester.runAsync(() async {
      final d = await Directory.systemTemp.createTemp('cove_v313h_ui_');
      final file = await phase12V22File(d, 'phone.sqlite');
      final db = AppDatabase(NativeDatabase(file));
      // An old spend: July, months before the clock, at its own time of day.
      final row = (await db
              .customSelect(
                "SELECT id FROM local_expenses WHERE id LIKE 'sp_%' AND is_transfer = 0 "
                'AND expense_date < ? ORDER BY expense_date LIMIT 1;',
                variables: [Variable<int>(DateTime.utc(2026, 8).millisecondsSinceEpoch ~/ 1000)],
              )
              .getSingle())
          .read<String>('id');
      final spend = await (db.select(db.localExpenses)..where((e) => e.id.equals(row))).getSingle();
      final c = await phase12Container(db, p12Clocks[2]);
      return (db, c, spend);
    }))!;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
      await tester.runAsync(db.close);
    });
    expect(spend.expenseDate.isBefore(DateTime(2026, 8)), isTrue);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        home: ItemSheetHost(page: V3SpendSheet.pageById(spend.id)),
      ),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(V3SpendSheet.pageKey), findsOneWidget);
    final whenLabel = formatSpendDetailWhenLabel(spend.expenseDate, now: p12Clocks[2]);
    expect(whenLabel, isNot(contains(':')), reason: 'the day only, no time');
    expect(find.textContaining(whenLabel, findRichText: true), findsWidgets);

    // Edit: amount + 1, through the real sheet and the real writer.
    await tester.tap(find.byKey(V3SpendSheet.editButtonKey));
    await tester.pumpAndSettle();
    expect(find.byKey(V3EditSpendSheet.sheetKey), findsOneWidget);
    // The When row of an old spend keeps its own date (PROPOSED 3).
    expect(
      find.descendant(of: find.byKey(V3EditSpendSheet.whenRowKey), matching: find.textContaining(whenLabel, findRichText: true)),
      findsWidgets,
    );
    await tester.tap(find.byKey(V3EditSpendSheet.amountCategoryButtonKey));
    await tester.pumpAndSettle();
    final digits = spend.amount.toInt().toString().length;
    for (var i = 0; i < digits + 2; i++) {
      await tester.tap(find.byKey(V3Keypad.backspaceKey));
      await tester.pump();
    }
    for (final d in '${spend.amount.toInt() + 1}'.split('')) {
      await tester.tap(find.byKey(V3Keypad.digitKey(int.parse(d))));
      await tester.pump();
    }
    await tester.tap(find.byKey(V3EditSpendSheet.amountDoneButtonKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(V3ItemSheet.saveKey));
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);

    final saved = (await tester.runAsync(
      () => (db.select(db.localExpenses)..where((e) => e.id.equals(spend.id))).getSingle(),
    ))!;
    expect(saved.amount, spend.amount.toInt() + 1);
    expect(saved.expenseDate, spend.expenseDate, reason: 'the stored date and time are kept');
    // created_at is re-stamped by the sync layer's expense_updated apply
    // (lib/sync, untouched since alpha.3; pre-existing v2 behaviour, listed in
    // build/reports/V3.13h.md). The day's order is by expense_date first.
  });
}
