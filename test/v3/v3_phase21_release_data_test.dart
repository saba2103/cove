// V3.21k item 6: Phase 21 data safety. Phase 21 added no column and no table
// (V3.21i kept the birthday in this phone's preferences), so the schema stays
// v24. A realistic v24 phone (V3.20j's lived-in v23 phone opened once by
// alpha.11's schema: Phase 17's v2 and v3 data, the alpha.9 and alpha.10
// rows, 90 days of Activity, every paper file and Mood attachment sealed on
// disk) is copied, then opened by this build:
// 1. `user_version` stays 24; every row of every table, the schema and every
//    file's bytes are identical; a second open changes nothing.
// 2. The same figures as alpha.11 for the same data: every Home widget on
//    both phones at every Phase 12 and Phase 17 clock, the Mood week (Mood
//    insights' seven days), and Spends for every month with spends, with no
//    pick and with each Who spent pick: the hero totals, the Who spent cards
//    and Categories (who paid, all three), and in Together the Daily bars,
//    Biggest spends and the All tab's day groups. The alpha.11 side was
//    written by running the "capture" block below, unchanged, in a worktree
//    of the alpha.11 release commit 289bd87a
//    (`test/v3/fixtures/phase21_figures_alpha11.json`); the v24 phone built
//    there has the same schema and rows as the one built here (checked).
//    In a pick, the Daily bars, Biggest spends and the day groups now add
//    up the rows' parts (V3.21b, V3.21c): changed on purpose, not compared.
// 3. The view pill: Spends opened with the pill on "only mine" and "only
//    theirs" shows the alpha.11 who-paid figures of that person's pick;
//    Together shows the no-pick figures.
//
// To rewrite the fixture: `git worktree add --detach /tmp/cove_alpha11
// 289bd87a`, `flutter pub get --offline` there, put the capture imports and
// block in a test there that writes `{'commit', 'capture', 'v24', 'figures'}`
// (as test 2 reads them), run it, copy the JSON here, `git worktree remove
// --force /tmp/cove_alpha11`.
import 'dart:convert';
import 'dart:io';

import 'package:cove/v3/view/v3_view.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

// ---- capture imports begin ----
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/spends/spend_providers.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../helpers/phase12_figures.dart';
import 'v3_phase20_release_data_test.dart'
    show phase20Fingerprint, phase20HomeWidgets, phase20V23File;
// ---- capture imports end ----

const String _alpha11 = '289bd87a'; // release: v3.1-alpha.11, the end of Phase 20

// ---- capture begin ----
/// The realistic v24 phone: V3.20j's v23 phone opened once (v23 -> v24).
Future<File> phase21V24File(Directory dir, Directory root, String name) async {
  final file = await phase20V23File(dir, root, name);
  final db = AppDatabase(NativeDatabase(file));
  await db.customSelect('SELECT 1;').get();
  await db.close();
  return file;
}

const List<V3SpendsWhoPick?> _p21Picks = [
  null,
  V3SpendsWhoPick.viewer,
  V3SpendsWhoPick.partner,
];

/// The clocks Spends and Mood are read at: late November, the last Mood
/// evening (3 Dec), mid December and January.
final List<DateTime> _p21Clocks = [
  DateTime(2026, 11, 28, 10),
  DateTime(2026, 12, 3, 21),
  DateTime(2026, 12, 13, 21),
  DateTime(2027, 1, 20, 10),
];

/// A money figure, free of float noise from the order of a sum.
Object? _p21N(num? x) => x == null ? null : (x * 100).round();

String _p21Key(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Who paid (the hero, the Who spent cards, Categories) for the pick in [c].
Map<String, Object?> p21WhoPaid(ProviderContainer c, String month) {
  final t = c.read(v3MonthSpendTotalsProvider(month));
  final w = c.read(v3ActiveWhoSpentProvider);
  final cats = c.read(v3ActiveCategorySpendRowsProvider);
  return {
    'hero': [t.spendCount, _p21N(t.spent), _p21N(t.budget), _p21N(t.left), _p21N(t.overBy), t.pace, t.keepTo, t.isOverBudget],
    'who': [
      for (final p in [w.viewer, w.partner]) [p.label, _p21N(p.amount), p.sharePercent, p.spendCount],
      _p21N(w.totalSpent),
    ],
    'categories': [
      for (final r in cats) [r.label, r.spendCount, _p21N(r.total), r.sharePercent, _p21N(r.budget), _p21N(r.left), _p21N(r.overAmount), r.isOverBudget],
    ],
  };
}

/// Together only: the Daily bars, Biggest spends and the All tab's days.
Map<String, Object?> _p21Together(ProviderContainer c) {
  final d = c.read(v3ActiveDailySpendSeriesProvider);
  final b = c.read(v3ActiveBiggestSpendsProvider);
  final g = c.read(v3ActiveDaySpendGroupsProvider);
  return {
    'daily': [d.dailyBudget, for (final p in d.days) [p.day, _p21N(p.dayTotal), _p21N(p.cumulativeTotal), p.spendCount, p.isOverDailyBudget]],
    'biggest': [_p21N(b.topThreeTotal), _p21N(b.monthTotal), b.topThreeSharePercent, [for (final e in b.topThree) e.id], b.allByAmount.length],
    'days': [for (final x in g) [x.day, _p21N(x.dayTotal), [for (final e in x.spends) e.id]]],
  };
}

/// Mood insights' seven days: both rows of dots, the level it mostly was,
/// the check-ins and how many were Good or Great.
Object? _p21MoodWeek(ProviderContainer c) {
  final m = c.read(v3MoodInsightsProvider).value;
  if (m == null) return 'loading';
  return [
    [for (final d in m.week.days) _p21Key(d)],
    [for (final d in m.week.you) d.level],
    [for (final d in m.week.partner) d.level],
    m.week.mostly,
    m.checkIns,
    m.goodOrGreat,
    m.mostly,
  ];
}

/// The months that hold a spend.
Future<List<String>> p21SpendMonths(File file) async {
  final db = AppDatabase(NativeDatabase(file));
  final months = {
    for (final e in await db.select(db.localExpenses).get())
      '${e.expenseDate.toLocal().year}-${e.expenseDate.toLocal().month.toString().padLeft(2, '0')}',
  }.toList()..sort();
  await db.close();
  return months;
}

/// Opens [file] as one phone at [now] with Spends and Mood listened to.
Future<(AppDatabase, ProviderContainer)> p21Open(File file, DateTime now, bool ancy) async {
  final db = AppDatabase(NativeDatabase(file));
  final c = await phase12Container(db, now, onAncyPhone: ancy);
  for (final p in <ProviderListenable<Object?>>[
    v3SpendsWhoPickProvider, v3MonthSpendsProvider('2026-12'),
    v3ActiveWhoSpentProvider, v3ActiveCategorySpendRowsProvider,
    v3ActiveDailySpendSeriesProvider, v3ActiveBiggestSpendsProvider,
    v3ActiveDaySpendGroupsProvider, v3MoodInsightsProvider,
  ]) {
    c.listen(p, (_, _) {});
  }
  for (var i = 0; i < 16; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
  return (db, c);
}

/// Spends (every month, every pick) and the Mood week on both phones at
/// every clock in [_p21Clocks].
Future<Map<String, Object?>> phase21SpendsAndMood(File file) async {
  final months = await p21SpendMonths(file);
  final out = <String, Object?>{};
  for (final now in _p21Clocks) {
    for (final ancy in [false, true]) {
      final (db, c) = await p21Open(file, now, ancy);
      final phone = <String, Object?>{'mood': _p21MoodWeek(c)};
      for (final month in months) {
        c.read(v3SelectedSpendMonthProvider.notifier).selectMonth(month);
        for (final pick in _p21Picks) {
          final had = c.read(v3SpendsWhoPickProvider);
          if (had != null) c.read(v3SpendsWhoPickProvider.notifier).toggle(had);
          if (pick != null) c.read(v3SpendsWhoPickProvider.notifier).toggle(pick);
          expect(c.read(v3SpendsWhoPickProvider), pick);
          phone['$month ${pick?.name ?? 'both'}'] = {
            ...p21WhoPaid(c, month),
            if (pick == null) ..._p21Together(c),
          };
        }
      }
      out['${now.toIso8601String()} ${ancy ? 'ancy' : 'saba'}'] = phone;
      c.dispose();
      await db.close();
    }
  }
  return out;
}

/// Everything compared: Home's widgets, and Spends and the Mood week.
Future<Map<String, Object?>> phase21Figures(File file) async => {
  'home': await phase20HomeWidgets(file),
  'spends': await phase21SpendsAndMood(file),
};
// ---- capture end ----

typedef _Dump = Map<String, List<String>>;

_Dump _rawDump(File file) {
  final db = raw.sqlite3.open(file.path);
  try {
    final tables = [
      for (final r in db.select(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name",
      ))
        r['name'] as String,
    ];
    return {
      for (final t in tables)
        t: [
          for (final r in db.select('SELECT * FROM "$t" ORDER BY rowid'))
            jsonEncode(r.values.map((v) => v is List<int> ? base64.encode(v) : v).toList()),
        ],
    };
  } finally {
    db.close();
  }
}

List<String> _schema(File file) {
  final db = raw.sqlite3.open(file.path);
  try {
    return [
      for (final r in db.select('SELECT type, name, tbl_name, sql FROM sqlite_master ORDER BY type, name'))
        jsonEncode(r.values),
    ];
  } finally {
    db.close();
  }
}

int _userVersion(File file) {
  final db = raw.sqlite3.open(file.path);
  try {
    return db.select('PRAGMA user_version').first.values.first as int;
  } finally {
    db.close();
  }
}

Map<String, String> _filesUnder(Directory root) => {
  for (final f in root.listSync(recursive: true).whereType<File>())
    f.path.substring(root.path.length + 1): base64.encode(f.readAsBytesSync()),
};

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

int _count(Object? x) => x is Map
    ? x.values.fold(0, (s, v) => s + _count(v))
    : x is List
    ? x.fold(0, (s, v) => s + _count(v))
    : 1;

String _block(String src, String begin, String end) {
  final a = src.indexOf(begin);
  final b = src.indexOf(end);
  expect(a, isNot(-1));
  expect(b, greaterThan(a));
  return src.substring(a, b + end.length);
}

/// V3.21g: "documents", not "papers", is the only wording change allowed.
bool _papersToDocuments((Object?, Object?) v) =>
    v.$1 is String &&
    v.$2 ==
        (v.$1 as String).replaceAllMapped(
          RegExp(r'\bpaper(s?)\b'),
          (m) => 'document${m[1]}',
        );

const Map<String, Object> _alpha11Profile = {
  'cove_user_display_name': 'Saba',
  'cove_user_avatar_url': 'https://cdn.invalid/avatars/user_saba.jpg',
  'cove_user_use_initials': false,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  late Directory root;
  late File v24;
  late Map<String, dynamic> fixture;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(Map<String, Object>.of(_alpha11Profile));
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v321k_data_');
    root = Directory('${dir.path}/cove_private')..createSync();
    v24 = await phase21V24File(dir, root, 'v24.sqlite');
    // V3.21q: today's code opened it at v25; make it a true v24 phone again.
    asTrueV24(v24.path);
    fixture = jsonDecode(
      File('test/v3/fixtures/phase21_figures_alpha11.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  tearDownAll(() => dir.delete(recursive: true));

  // V3.21q: the v24 phone now takes the v25 step (three null account
  // columns); everything else is as Phase 21 left it.
  test('1. a realistic v24 phone opens at v25: every row, the schema and '
      'every file kept; a second open changes nothing', () async {
    final copy = v24.copySync('${dir.path}/open.sqlite');
    expect(_userVersion(copy), 24);
    final before = _rawDump(copy);
    final schemaBefore = _schema(copy);
    final filesBefore = _filesUnder(root);
    // Realistic: every area holds data.
    expect(before['local_expenses']!.length, greaterThan(400));
    expect(before['local_saving_entries'], isNotEmpty);
    expect(before['local_habit_checkins'], isNotEmpty);
    expect(before['local_papers'], hasLength(15));
    expect(before['local_paper_files'], hasLength(24));
    expect(before['local_mood_entries'], hasLength(90));
    expect(before['local_mood_attachments'], hasLength(56));
    expect(before['local_accounts'], hasLength(5));
    expect(before['local_activity_events']!.length, greaterThanOrEqualTo(90));
    expect(before.containsKey('local_unshared_entries'), isTrue);
    expect(filesBefore, hasLength(80));

    final db = AppDatabase(NativeDatabase(copy));
    expect(db.schemaVersion, 25, reason: 'Phase 21 added no column or table');
    expect(await db.select(db.localExpenses).get(),
        hasLength(before['local_expenses']!.length));
    expect(await db.select(db.localMoodEntries).get(), hasLength(90));
    await db.close();

    expect(_userVersion(copy), 25);
    final schemaAfter = _schema(copy);
    expect(withoutAccountsTableSql(schemaAfter), withoutAccountsTableSql(schemaBefore));
    final after = {...before, 'local_accounts': withV25AccountNulls(before['local_accounts']!)};
    expect(_rawDump(copy), after);
    expect(_filesUnder(root), filesBefore);

    final again = AppDatabase(NativeDatabase(copy));
    await again.customSelect('SELECT 1;').get();
    await again.close();
    expect(_userVersion(copy), 25);
    expect(_schema(copy), schemaAfter);
    expect(_rawDump(copy), after);
    expect(_filesUnder(root), filesBefore);

    File('build/reports/V3.21k_data_tables.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({
        'user_version': [24, 25],
        'files': filesBefore.length,
        'tables': {for (final e in before.entries) e.key: e.value.length},
      }));
  });

  test("2. Home's widgets, the Mood week and Spends totals show the alpha.11 "
      'figures for the same data, on both phones', () async {
    expect(fixture['commit'], _alpha11);
    final src = File('test/v3/v3_phase21_release_data_test.dart').readAsStringSync();
    expect(fixture['capture'], _block(src, '// ---- capture begin ----', '// ---- capture end ----'));
    expect(_json(phase20Fingerprint(v24.path)), fixture['v24']);

    final copy = v24.copySync('${dir.path}/figures.sqlite');
    final now = _json(await phase21Figures(copy)) as Map<String, dynamic>;
    expect(_userVersion(copy), 25);
    final old = fixture['figures'] as Map<String, dynamic>;
    expect(now.keys, old.keys);
    final diffs = <String, (Object?, Object?)>{};
    _diff(old, now, '', diffs);
    diffs.removeWhere((_, v) => _papersToDocuments(v));
    // ignore: avoid_print
    print('compared ${_count(old)} figures; ${diffs.length} differ');
    expect(
      diffs.entries.map((e) => '${e.key}: ${jsonEncode(e.value.$1)} -> ${jsonEncode(e.value.$2)}'),
      isEmpty,
      reason: 'a figure changed between alpha.11 and this build',
    );

    // The figures exercised what they claim: spends in each pick, a Both
    // spend counted to whoever paid, and both Mood rows.
    final spends = now['spends'] as Map<String, dynamic>;
    final phones = spends.values.cast<Map<String, dynamic>>();
    final picked = [
      for (final p in phones)
        for (final e in p.entries)
          if (e.key.endsWith(' viewer') || e.key.endsWith(' partner')) e.value as Map<String, dynamic>,
    ];
    expect(picked.any((f) => (f['categories'] as List).isNotEmpty), isTrue);
    expect(phones.any((p) => p['mood'] is List && ((p['mood'] as List)[2] as List).any((l) => l != null)), isTrue);

    final report = StringBuffer(
      'V3.21k item 6: alpha.11 ($_alpha11) vs this build, same v24 phone. '
      '${_count(old)} figures compared (Home widgets at ${(now['home'] as Map).length} '
      'phone/clock points; Spends and the Mood week at ${spends.length}); '
      '${diffs.length} differ.\n'
      'phone at clock | month pick | hero spent | You card | partner card | categories | same as alpha.11\n',
    );
    for (final k in spends.keys) {
      final p = spends[k] as Map<String, dynamic>;
      final o = (old['spends'] as Map<String, dynamic>)[k] as Map<String, dynamic>;
      report.writeln('$k | mood week ${jsonEncode(p['mood'])} | same: ${jsonEncode(o['mood']) == jsonEncode(p['mood']) ? 'yes' : 'NO'}');
      for (final m in p.keys.where((m) => m != 'mood' && m.startsWith('2026-12'))) {
        final f = p[m] as Map<String, dynamic>;
        final who = f['who'] as List;
        report.writeln(
          '$k | $m | ${((f['hero'] as List)[1] as num) / 100} | '
          '${((who[0] as List)[1] as num) / 100} | ${((who[1] as List)[1] as num) / 100} | '
          '${(f['categories'] as List).length} | ${jsonEncode(o[m]) == jsonEncode(f) ? 'yes' : 'NO'}',
        );
      }
    }
    File('build/reports/V3.21k_figures.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(report.toString());
  }, timeout: const Timeout(Duration(minutes: 8)));

  test('3. the view pill: "only mine" and "only theirs" show the alpha.11 '
      "who-paid figures of that person's pick; Together the no-pick ones",
      () async {
    final copy = v24.copySync('${dir.path}/pill.sqlite');
    final months = await p21SpendMonths(copy);
    final old = (fixture['figures'] as Map<String, dynamic>)['spends'] as Map<String, dynamic>;
    var compared = 0;
    for (final now in [DateTime(2026, 12, 13, 21)]) {
      for (final ancy in [false, true]) {
        final key = '${now.toIso8601String()} ${ancy ? 'ancy' : 'saba'}';
        final (db, c) = await p21Open(copy, now, ancy);
        for (final (view, pick) in [
          (V3View.viewer, V3SpendsWhoPick.viewer),
          (V3View.partner, V3SpendsWhoPick.partner),
          (V3View.together, null),
        ]) {
          c.read(v3ViewProvider.notifier).pick(view);
          for (final month in months) {
            c.read(v3SelectedSpendMonthProvider.notifier).selectMonth(month);
            expect(c.read(v3SpendsWhoPickProvider), pick, reason: '$view $month');
            final want = (old[key] as Map<String, dynamic>)['$month ${pick?.name ?? 'both'}'] as Map<String, dynamic>;
            final got = _json(p21WhoPaid(c, month)) as Map<String, dynamic>;
            for (final part in ['hero', 'who', 'categories']) {
              expect(got[part], want[part], reason: '$key $view $month $part');
              compared++;
            }
          }
        }
        c.dispose();
        await db.close();
      }
    }
    expect(compared, greaterThan(0));
  }, timeout: const Timeout(Duration(minutes: 4)));
}
