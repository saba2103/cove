// V3.21ad item 2: the 3.1.0-alpha.14 real-data check. No phone database was
// read: the realistic v25 phone of V3.21k (`phase21V24File`: Phase 17's
// lived-in v2 and v3 data, the alpha.9 and alpha.10 rows, 90 days of
// Activity and Mood, 80 sealed files, opened at v25) is copied and opened by
// this build.
// 1. v25 opens with nothing lost: every row of every table, the schema and
//    every file unchanged; a second open changes nothing.
// 2. The same figures as alpha.13 for the same phone: Home's widgets and the
//    headline (every Phase 12 and Phase 17 clock), the Accounts page, the
//    headline and Free together through 10 Dec, and the missed stack on both
//    phones. The alpha.13 side was written by running
//    `test/helpers/phase21c_release_capture.dart`, unchanged, in a temporary
//    detached worktree of the alpha.13 release commit 3c5f4e5c
//    (`test/v3/fixtures/phase21c_release_alpha13.json`).
// 3. Home and the missed stack again after a second open: the same.
// Export (CSV and PDF) and Backup and restore on the same phone are V3.21ac's
// `v3_phase21c_data_safety_test.dart`.
//
// To rewrite the fixture: `git worktree add --detach /tmp/cove_alpha13
// 3c5f4e5c`, `flutter pub get --offline` there, copy
// `test/helpers/phase21c_release_capture.dart` into its test/helpers, add a
// test that writes `{'commit', 'capture', 'figures'}` (as test 2 reads them;
// `capture` is the helper's source), run it, copy the JSON here, then
// `git worktree remove --force /tmp/cove_alpha13`.
import 'dart:convert';
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../helpers/phase21c_release_capture.dart';
import 'v3_phase21_release_data_test.dart' show phase21V24File;

final StringBuffer _report = StringBuffer();

Map<String, List<String>> _rawDump(File file) {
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
    f.path.substring(root.path.length): base64.encode(f.readAsBytesSync()),
};

Future<void> _open(File file) async {
  final db = AppDatabase(NativeDatabase(file));
  await db.customSelect('SELECT 1;').get();
  await db.close();
}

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  late Directory root;
  late File v25;
  late Map<String, List<String>> v25Rows;
  late List<String> v25Schema;
  late Map<String, String> v25Files;
  late File copy; // tests 1 to 3 share it
  late Map<String, dynamic> fixture;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'cove_user_display_name': 'Saba',
      'cove_user_avatar_url': 'https://cdn.invalid/avatars/user_saba.jpg',
      'cove_user_use_initials': false,
    });
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v321ad_');
    root = Directory('${dir.path}/cove_private')..createSync();
    v25 = await phase21V24File(dir, root, 'v25.sqlite');
    expect(_userVersion(v25), 25);
    v25Rows = _rawDump(v25);
    v25Schema = _schema(v25);
    v25Files = _filesUnder(root);
    copy = v25.copySync('${dir.path}/copy.sqlite');
    fixture = jsonDecode(
      File('test/v3/fixtures/phase21c_release_alpha13.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  tearDownAll(() async {
    File('build/reports/V3.21ad_real_data.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('V3.21ad real-data check (realistic v25 phone, '
          'opened by 3.1.0-alpha.14, against alpha.13 3c5f4e5c)\n\n$_report');
    await dir.delete(recursive: true);
  });

  test('1. a v25 phone opens with nothing lost', () async {
    await _open(copy);
    expect(_userVersion(copy), 25);
    expect(_rawDump(copy), v25Rows);
    expect(_schema(copy), v25Schema);
    expect(_filesUnder(root), v25Files);
    expect(v25Files, hasLength(80));
    await _open(copy);
    expect(_rawDump(copy), v25Rows, reason: 'a second open changes nothing');
    expect(_userVersion(copy), 25);
    final rows = v25Rows.values.fold<int>(0, (s, t) => s + t.length);
    _report
      ..writeln('== 1. v25 opens ==')
      ..writeln('user_version 25 before and after; ${v25Rows.length} tables, '
          '$rows rows, schema (${v25Schema.length} objects) and 80 files '
          'identical; a second open changes nothing')
      ..writeln();
  });

  test('2. the same figures as alpha.13: Home, the headline, the accounts, '
      'Free together and the missed stack', () async {
    expect(fixture['commit'], '3c5f4e5c');
    expect(
      fixture['capture'],
      File('test/helpers/phase21c_release_capture.dart').readAsStringSync(),
      reason: 'the fixture was written by this capture, unchanged',
    );
    final before = fixture['figures'] as Map;
    final after = jsonDecode(jsonEncode(await phase21cReleaseFigures(copy))) as Map;
    final differ = <String, (Object?, Object?)>{};
    _diff(before, after, '', differ);
    expect(differ, isEmpty, reason: differ.entries.take(10).join('\n'));

    final missed = (after['missed'] as Map).cast<String, List<dynamic>>();
    final cards = missed.values.fold<int>(0, (s, l) => s + l.length);
    final tallest = missed.values.fold<int>(0, (m, l) => l.length > m ? l.length : m);
    final kinds = {
      for (final l in missed.values)
        for (final m in l) (m as Map)['kind'] as String,
    };
    expect(cards, greaterThan(0), reason: 'the phone has missed payments');
    final headlines = <String>{
      for (final v in ((after['release'] as Map)['home'] as Map).values)
        ((v as Map)['headline'] as List).join(' '),
      for (final v in ((after['release'] as Map)['day'] as Map).values)
        ((v as Map)['headline'] as List).join(' '),
    };
    final release = (before['release'] as Map);
    _report
      ..writeln('== 2. Before (alpha.13) and after (alpha.14) ==')
      ..writeln('${_count(before)} values compared, 0 differ: '
          'home ${_count(release['home'])}, accounts ${_count(release['accounts'])}, '
          'day ${_count(release['day'])}, missed ${_count(before['missed'])}')
      ..writeln('missed stack: ${missed.length} phone and clock points, $cards cards, '
          'up to $tallest at once, kinds ${kinds.toList()..sort()}')
      ..writeln('headlines seen: ${headlines.toList()..sort()}')
      ..writeln('(the missed line wins at every clock on this phone, so the '
          'V3.21y Free together headline does not show here; '
          'v3_phase21c_fixes_matrix_test covers it every half hour)')
      ..writeln();
  });

  test('3. Home and the missed stack after a second open: the same', () async {
    await _open(copy);
    final again = jsonDecode(jsonEncode(await phase21cReleaseFigures(copy)));
    final differ = <String, (Object?, Object?)>{};
    _diff(fixture['figures'], again, '', differ);
    expect(differ, isEmpty, reason: differ.entries.take(10).join('\n'));
    expect(_rawDump(copy), v25Rows, reason: 'reading figures writes nothing');
    _report
      ..writeln('== 3. After a second open ==')
      ..writeln('every figure equal to alpha.13; every row unchanged; v25')
      ..writeln();
  });
}
