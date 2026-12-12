// V3.14j item 5: Phase 14 data safety (base 810705e7 is release
// 3.1.0-alpha.4). Phase 14 adds no migration: the schema stays 22.
// 1. A realistic v22 phone (`phase12V22File`) opened by today's code: still
//    22, no migration step runs, every row of every table identical.
// 2. Every figure on Home, Money, Spends, Bills, Loans, Savings, Accounts,
//    Time and Documents at five fixed clocks equals what alpha.4 showed for
//    the same data. The alpha.4 side was written by running
//    `test/helpers/phase14_figures.dart` unchanged in a worktree of 810705e7
//    (`test/v3/fixtures/phase14_figures_alpha4.json`).
// 3. Deleting and undoing a category (with spends moved), a bill, a plan and
//    a goal on Saba's phone restores everything: the rows, every figure, and
//    what Ancy sees (her copy of the same phone, fed Saba's outbox, ends with
//    the same figures).
//
// To rewrite the fixture: `git worktree add /tmp/cove-alpha4 810705e7`, copy
// test/helpers/phase14_figures.dart there with a test that writes
// `{'commit': '810705e7', 'figures': phase14Figures(file)}` as JSON, run it,
// copy the JSON here, `git worktree remove /tmp/cove-alpha4`.
import 'dart:convert';
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/category_edits.dart';
import 'package:cove/v3/time/sheets/time_sheet_writer.dart';
import 'package:drift/drift.dart' show OrderingTerm, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase12_figures.dart';
import '../helpers/phase14_figures.dart';

const String _base = '810705e7'; // release 3.1.0-alpha.4
// Pinned end (V3.18a): Phase 18 adds a Supabase migration.
const String _end = '526a3721'; // release 3.1.0-alpha.5

typedef _Dump = Map<String, List<Map<String, Object?>>>;

/// Sync bookkeeping, not what a person sees.
const Set<String> _bookkeeping = {
  'local_outbox_events',
  'local_applied_events',
  'local_sync_state',
  'local_tombstones',
  'local_event_log',
};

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

/// The rows a person sees, by id, without when or by whom they were last
/// written (an Undo writes the row back; a payment's `marked_at` is that
/// stamp too). A spend's `created_at` is left out
/// too: the sync handler for `expense_updated` (unchanged since 3.0) stamps
/// it with the event's time on every edit, so moving a spend and moving it
/// back rewrites it. No screen shows it; the figures below prove that.
/// A bill's empty `paid_by` (only the raw seed leaves it empty; every app
/// write fills it) reads as its `created_by`, as the 3.0 handler does.
Map<String, Map<String, Object?>> _rows(_Dump d, String table) => {
  for (final r in d[table]!)
    '${r['id'] ?? r.values.first}': {
      for (final e in r.entries)
        if (!{
              'updated_at',
              'updated_by',
              'deleted_at',
              'marked_at',
            }.contains(e.key) &&
            !(table == 'local_expenses' && e.key == 'created_at'))
          e.key: e.key == 'paid_by' && table == 'local_subscriptions'
              ? e.value ?? r['created_by']
              : e.value,
    },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v314j_');
    addTearDown(() => dir.delete(recursive: true));
  });

  test(
    '1. no migration in Phase 14: schema 22 at alpha.4 and HEAD; a realistic '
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
        reason: 'Phase 14 touches no database schema or Supabase migration',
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
      expect(
        (await db.customSelect('PRAGMA user_version;').getSingle()).read<int>(
          'user_version',
        ),
        24,
      );
      final c = await phase12Container(db, p12Clocks[3]);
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

  test(
    '2. every figure on Home, Money, Spends, Bills, Loans, Savings, '
    'Accounts, Time and Documents equals alpha.4 for the same data',
    () async {
      final fixture =
          jsonDecode(
                File(
                  'test/v3/fixtures/phase14_figures_alpha4.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      expect(fixture['commit'], _base);
      final old = fixture['figures'] as Map<String, dynamic>;
      final file = await phase12V22File(dir, 'phone.sqlite');
      final now = _json(await phase14Figures(file)) as Map<String, dynamic>;
      expect(now.keys, old.keys);

      // The data really has accounts, papers, habits and plans.
      final dec = old['2026-12-20T10:00:00.000'] as Map<String, dynamic>;
      expect((dec['accountsPage']['all'] as List), isNotEmpty);
      expect((dec['documentsPage']['papers'] as List), isNotEmpty);
      expect(dec['timePage']['habits'], greaterThan(0));

      final diffs = <String, (Object?, Object?)>{};
      _diff(old, now, '', diffs);
      expect(
        diffs.entries.map((e) => '${e.key}: ${e.value.$1} -> ${e.value.$2}'),
        isEmpty,
        reason: 'a figure changed in Phase 14',
      );
    },
  );

  test('3. delete and Undo of a category, a bill, a plan and a goal restores '
      'every row and figure, on Saba\'s phone and on Ancy\'s', () async {
    final now = p12Clocks[3];
    final seed = await phase12V22File(dir, 'seed.sqlite');
    // A goal with nothing in it yet (a goal with put-ins offers Close).
    final s = AppDatabase(NativeDatabase(seed));
    await s.customStatement(
      "INSERT INTO local_saving_goals (id, home_id, name, target_amount, "
      "target_month, put_in_by, is_emergency_fund, started_on, created_at, "
      "created_by, updated_at) VALUES ('goal_new', 'home_1', 'Sofa', 40000.0, "
      "'2027-06', 'both', 0, '2026-12-01', 1764000000, 'user_saba', "
      "1764000000);",
    );
    await s.close();
    final sabaFile = await seed.copy('${dir.path}/saba.sqlite');
    final ancyFile = await seed.copy('${dir.path}/ancy.sqlite');
    final before = _json(await phase14Figures(seed)) as Map<String, dynamic>;

    final saba = AppDatabase(NativeDatabase(sabaFile));
    final c = await phase12Container(saba, now);
    c.listen(v3CategoryEditorProvider, (_, _) {});
    await _settle();
    final rowsBefore = await _dump(saba);
    final sentBefore = {
      for (final r in await saba.select(saba.localOutboxEvents).get()) r.id,
    };

    // Category: Pets goes, its spends move to Gifts; then Undo.
    final petsSpends = rowsBefore['local_expenses']!
        .where((r) => r['category'] == 'Pets')
        .length;
    expect(petsSpends, greaterThan(0));
    final catUndo = await c
        .read(v3CategoryEditorProvider)
        .remove('Pets', moveTo: 'Gifts');
    await _settle();
    final moved = await _dump(saba);
    expect(
      moved['local_expenses']!.where((r) => r['category'] == 'Pets'),
      isEmpty,
      reason: 'the spends moved',
    );
    await catUndo.undo();
    await _settle();

    // Bill: Rent deleted (tombstone, event) then Undo.
    final bill = await c
        .read(commitmentsControllerProvider)
        .deleteCommitment(id: 'bill_rent', nowOverride: now);
    expect(await saba.getSubscriptionById('bill_rent'), isNull);
    await bill.undo();
    await _settle();

    // Plan: cancelled (waits for its Undo) then Undo.
    final writer = c.read(v3TimeSheetWriterProvider);
    await writer.cancelPlan('plan_00');
    await writer.undoCancelPlan('plan_00');
    await _settle();

    // Goal: deleted then Undo.
    final goal = await c
        .read(savingsRepositoryProvider)
        .deleteGoal(id: 'goal_new', nowOverride: now);
    expect(goal.didDelete, isTrue);
    await goal.undo();
    await _settle();

    final rowsAfter = await _dump(saba);
    for (final t in [
      'local_expenses',
      'local_subscriptions',
      'local_commitment_payments',
      'local_calendar_events',
      'local_saving_goals',
      'local_budget_months',
    ]) {
      expect(_rows(rowsAfter, t), equals(_rows(rowsBefore, t)), reason: t);
    }
    expect(
      rowsAfter.keys.where((t) => !_bookkeeping.contains(t)).toSet(),
      rowsBefore.keys.where((t) => !_bookkeeping.contains(t)).toSet(),
    );

    // What Saba sent, in order, as Ancy's phone receives it.
    final outbox = await (saba.select(
      saba.localOutboxEvents,
    )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();
    final sent = [
      for (final r in outbox)
        if (!sentBefore.contains(r.id)) r,
    ];
    expect(sent, isNotEmpty, reason: 'the bill and the moved spends were sent');
    expect(
      sent.where((r) => r.eventType.startsWith('calendar_event')),
      isEmpty,
      reason: 'an undone plan cancel never reaches Ancy',
    );
    c.dispose();
    await saba.close();

    final ancy = AppDatabase(NativeDatabase(ancyFile));
    final ac = await phase12Container(ancy, now);
    final engine = ac.read(syncEngineProvider);
    for (final e in sent) {
      await engine.handleInboundEvent(<String, dynamic>{
        'id': e.id,
        'home_id': p12Home,
        'actor_id': e.actorId,
        'event_type': e.eventType,
        'encrypted_payload': e.encryptedPayload,
        'created_at': e.createdAt.toUtc().toIso8601String(),
      }, isLiveEvent: false);
    }
    await _settle();
    ac.dispose();
    await ancy.close();

    for (final (who, file) in [('Saba', sabaFile), ('Ancy', ancyFile)]) {
      final after = _json(await phase14Figures(file)) as Map<String, dynamic>;
      final diffs = <String, (Object?, Object?)>{};
      _diff(before, after, '', diffs);
      expect(
        diffs.entries.map((e) => '${e.key}: ${e.value.$1} -> ${e.value.$2}'),
        isEmpty,
        reason: '$who sees a change after delete and Undo',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}
