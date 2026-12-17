// V3.17j item 5: Phase 17 data safety (base bcc42f68 is release
// 3.1.0-alpha.7). Phase 17 adds no migration: the schema stays 22.
// 1. A realistic v22 phone (Phase 16's, plus plans with a waiting ask, a move
//    ask and a hand-over ask, routines with ticks and a skip, habits with
//    rest days, a habit kept with both and a stopped habit, all rows alpha.7
//    already holds) opened by today's code: still 22, no migration step
//    runs, every row of every table identical.
// 2. Every figure Home shows about Time (Next plan, Habit, Big days,
//    Routines, Free together, the ask and clash cards, the headline's busy
//    spans and habit counts) on Saba's and Ancy's phones equals what alpha.7
//    showed for the same data, except the paths in [_allowed], each named by
//    the Phase 17 prompts and the change log. The alpha.7 side was written by
//    running `test/helpers/phase17_figures.dart` unchanged in a worktree of
//    bcc42f68 (`test/v3/fixtures/phase17_figures_alpha7.json`).
//
// To rewrite the fixture: `git worktree add --detach /tmp/cove_alpha7
// bcc42f68`, copy test/helpers/phase17_figures.dart there with a test that
// writes `{'commit': 'bcc42f68', 'figures': phase17Figures(phase17V22File())}`
// as JSON, run it, copy the JSON here, `git worktree remove --force
// /tmp/cove_alpha7`.
import 'dart:convert';
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase12_figures.dart';
import '../helpers/phase17_figures.dart';

const String _base = 'bcc42f68'; // release 3.1.0-alpha.7
// Pinned end (V3.18a): Phase 18 adds a Supabase migration.
const String _end = 'f5473cd8'; // release 3.1.0-alpha.8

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

/// Figure paths that change in Phase 17, each with its reason. A path
/// matches when the pattern matches the diff path
/// (`/<clock> <phone>/<block>/...`). Anything else that differs fails.
final Map<RegExp, String> _allowed = <RegExp, String>{
  RegExp(r'/askCards\[\d+\]/semantics$'):
      'V3.17h items 4 and 7 (change log 54, "Ask cards"): a move or a '
      'hand-over ask reads as one question ("Move Movie night to Sat, '
      '7 PM?", "Take Lyla and Cabo’s dinner tonight?") with its line, in '
      'place of the name, time and free line. Only move and hand-over cards '
      'change; a join card, or a move with no time, reads as before.',
  RegExp(r'/freeTogether/(windows(\[\d+\])?|big|line|semantics)$'):
      'V3.21o (Ancy, 14 Dec): Free together shows the current or next '
      'window as a range, from its real start; the line counts that window '
      'and the ones after it. The week label is unchanged.',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v317j_');
    addTearDown(() => dir.delete(recursive: true));
  });

  test(
    '1. no migration in Phase 17: schema 22 at alpha.7 and HEAD; a realistic '
    'v22 phone with asks, ticks, rest days and a stopped habit opens with '
    'every row of every table identical',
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
        reason: 'Phase 17 touches no database schema or Supabase migration',
      );

      final file = await phase17V22File(dir, 'phone.sqlite');
      // Read the v22 copy as it is, before v23 (V3.18b) opens it.
      final ro = AppDatabase.readOnly(file: file);
      final before = await _dump(ro);
      await ro.close();
      expect(before['local_expenses']!.length, greaterThan(400));
      expect(
        before['local_time_asks']!.where((r) => r['status'] == 'waiting'),
        hasLength(4),
      );
      expect(
        before['local_routine_ticks']!.where(
          (r) => (r['routine_event_id'] as String).startsWith('ev_p17_'),
        ),
        hasLength(19),
      );
      expect(before['local_habit_rest_days'], hasLength(4));
      expect(
        before['local_habits']!.where((r) => r['stopped_at'] != null),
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
      final now = p17Clocks[1];
      final c = await phase12Container(db, now);
      // Open what Home reads from Time.
      c.listen(v3NextPlanWidgetDataProvider, (_, _) {});
      c.listen(v3HabitWidgetDataProvider, (_, _) {});
      c.listen(v3RoutinesWidgetDataProvider, (_, _) {});
      c.listen(v3FreeTogetherWidgetDataProvider, (_, _) {});
      c.listen(v3AskCardsProvider, (_, _) {});
      c.listen(
        v3ClashCardProvider(DateTime(now.year, now.month, now.day)),
        (_, _) {},
      );
      await _settle();
      expect(c.read(v3AskCardsProvider), isNotEmpty);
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

  test('2. every figure Home shows about Time, on both phones, equals '
      'alpha.7 for the same data, except what Phase 17 changes', () async {
    final fixture =
        jsonDecode(
              File(
                'test/v3/fixtures/phase17_figures_alpha7.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    expect(fixture['commit'], _base);
    final old = fixture['figures'] as Map<String, dynamic>;
    final file = await phase17V22File(dir, 'phone.sqlite');
    final now = _json(await phase17Figures(file)) as Map<String, dynamic>;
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
    // Only move and hand-over cards may read differently; a join card (Ask
    // Ancy first, on Ancy's phone) reads as before.
    for (final k in diffs.keys.where((k) => k.endsWith('/semantics'))) {
      final m = RegExp(r'^/(.+)/askCards\[(\d+)\]').firstMatch(k);
      if (m == null) continue;
      final card =
          ((now[m[1]!] as Map)['askCards'] as List)[int.parse(m[2]!)] as Map;
      expect(card['type'], isIn(['move', 'handover']), reason: k);
    }
    diffs.removeWhere((k, _) => _allowed.keys.any((a) => a.hasMatch(k)));
    expect(
      diffs.entries.map((e) => '${e.key}: ${e.value.$1} -> ${e.value.$2}'),
      isEmpty,
      reason:
          'a Home Time figure changed in Phase 17 that the change log '
          'does not name',
    );
  }, timeout: const Timeout(Duration(minutes: 4)));
}

int _count(Object? x) => x is Map
    ? x.values.fold(0, (s, v) => s + _count(v))
    : x is List
    ? x.fold(0, (s, v) => s + _count(v))
    : 1;
