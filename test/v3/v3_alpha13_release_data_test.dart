// V3.21u item 2: the 3.1.0-alpha.13 real-data check. No phone database was
// read: the realistic v24 phone of V3.21k (`phase21V24File`: Phase 17's
// lived-in v2 and v3 data, the alpha.9 and alpha.10 rows, 90 days of
// Activity and Mood, 80 sealed files), made a true v24 phone, is copied and
// opened by this build.
// 1. v24 -> v25 with nothing lost: every row of every table kept (the three
//    account columns added as null), the rest of the schema and every file
//    unchanged, a second open changes nothing.
// 2. The same figures as alpha.12 for the same phone: Home's widgets and the
//    headline (every Phase 12 and Phase 17 clock), the Accounts page (both
//    phones, both clocks, every view), and the headline and Free together's
//    week through 10 Dec. The alpha.12 side was written by running
//    `test/helpers/phase21b_release_capture.dart`, unchanged, in a temporary
//    detached worktree of the alpha.12 release commit 9a4f75d7
//    (`test/v3/fixtures/phase21b_release_alpha12.json`); the v24 phone built
//    there has the same rows as the one built here (checked). Free
//    together's range (V3.21o) is new: it is checked against the rule.
// 3. The bell with Activity on old data: the dot, opening Activity clears
//    it, nothing written to the database or sent.
// 4. Export in CSV and PDF, everything, with the word Documents.
// 5. Home's widgets after 3 and 4: the same, every row unchanged.
//
// To rewrite the fixture: `git worktree add --detach /tmp/cove_alpha12
// 9a4f75d7`, `flutter pub get --offline` there, copy
// `test/helpers/phase21b_release_capture.dart` and
// `phase21b_accounts_capture.dart` into its test/helpers, add a test that
// writes `{'commit', 'capture', 'v24', 'readOnly', 'figures'}` (as test 2
// reads them), run it, copy the JSON here, then `git worktree remove
// --force /tmp/cove_alpha12`.
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/more/profile/v3_activity_seen.dart';
import 'package:cove/v3/time/time_format.dart' show formatClockRange;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../helpers/phase12_figures.dart';
import '../helpers/phase21b_accounts_capture.dart' show phase21bRows;
import '../helpers/phase21b_release_capture.dart';
import 'v3_phase20_release_data_test.dart' show phase20HomeWidgets;
import 'v3_phase21_release_data_test.dart' show phase21V24File;

final DateTime _now = DateTime(2026, 12, 18, 21);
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

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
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
  late File v24;
  late Map<String, List<String>> v24Rows;
  late List<String> v24Schema;
  late Map<String, String> v24Files;
  late File upgraded; // tests 2 to 5 share it
  late Map<String, dynamic> fixture;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'cove_user_display_name': 'Saba',
      'cove_user_avatar_url': 'https://cdn.invalid/avatars/user_saba.jpg',
      'cove_user_use_initials': false,
    });
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v321u_');
    root = Directory('${dir.path}/cove_private')..createSync();
    v24 = await phase21V24File(dir, root, 'v24.sqlite');
    asTrueV24(v24.path); // today's code opened it at v25
    expect(_userVersion(v24), 24);
    v24Rows = _rawDump(v24);
    v24Schema = _schema(v24);
    v24Files = _filesUnder(root);
    upgraded = v24.copySync('${dir.path}/upgraded.sqlite');
    fixture = jsonDecode(
      File('test/v3/fixtures/phase21b_release_alpha12.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  tearDownAll(() async {
    File('build/reports/V3.21u_real_data.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('V3.21u real-data check (realistic v24 phone, '
          'opened by 3.1.0-alpha.13)\n\n$_report');
    await dir.delete(recursive: true);
  });

  test('1. v24 -> v25: every row and every file kept', () async {
    // The same v24 phone alpha.12 built.
    final alpha12 = (fixture['v24'] as Map).cast<String, Object?>();
    expect(alpha12['user_version'], 24);
    final here = phase21bRows(v24.path);
    expect(jsonEncode(here), jsonEncode(alpha12), reason: 'same v24 phone as alpha.12');

    await _open(upgraded);
    expect(_userVersion(upgraded), 25);
    final after = _rawDump(upgraded);
    expect(after.keys.toList(), v24Rows.keys.toList(), reason: 'no table added or lost');
    var rows = 0;
    for (final t in v24Rows.keys) {
      final want = t == 'local_accounts' ? withV25AccountNulls(v24Rows[t]!) : v24Rows[t]!;
      expect(after[t], want, reason: t);
      rows += want.length;
    }
    final cols = raw.sqlite3.open(upgraded.path);
    final names = [
      for (final r in cols.select("PRAGMA table_info('local_accounts');")) r['name'] as String,
    ];
    cols.close();
    expect(names.sublist(names.length - 3), v25AccountColumns);
    expect(withoutAccountsTableSql(_schema(upgraded)), withoutAccountsTableSql(v24Schema));
    expect(_filesUnder(root), v24Files);
    expect(v24Files, hasLength(80));

    // A second open changes nothing.
    final once = _rawDump(upgraded);
    final schemaOnce = _schema(upgraded);
    await _open(upgraded);
    expect(_rawDump(upgraded), once);
    expect(_schema(upgraded), schemaOnce);
    expect(_userVersion(upgraded), 25);
    _report
      ..writeln('== 1. v24 -> v25 ==')
      ..writeln('same v24 phone as alpha.12 (every row equal to the fixture); '
          'opened at 25; ${v24Rows.length} tables, $rows rows kept; '
          '${v24Rows['local_accounts']!.length} accounts with '
          '${v25AccountColumns.join(', ')} added as null; schema otherwise '
          'identical; 80 files byte-identical; second open changes nothing')
      ..writeln();
  });

  test('2. the same figures as alpha.12: Home, the headline, the accounts and '
      'Free together', () async {
    expect(fixture['commit'], '9a4f75d7');
    expect(fixture['readOnly'], isTrue);
    expect(
      fixture['capture'],
      File('test/helpers/phase21b_release_capture.dart').readAsStringSync(),
      reason: 'the fixture was written by this capture, unchanged',
    );
    final before = fixture['figures'];
    final after = jsonDecode(jsonEncode(await phase21bReleaseFigures(upgraded)));
    final differ = <String, (Object?, Object?)>{};
    _diff(before, after, '', differ);
    expect(differ, isEmpty, reason: differ.entries.take(10).join('\n'));
    final counts = {for (final k in ['home', 'accounts', 'day']) k: _count((before as Map)[k])};

    // Free together's range (new in V3.21o): the window containing now or
    // the next one today, at least 30 minutes, ending after now.
    final ranges = <String>[];
    for (final now in phase21bDayClocks) {
      for (final ancy in [false, true]) {
        final db = AppDatabase(NativeDatabase(upgraded));
        final c = await phase12Container(db, now, onAncyPhone: ancy);
        c.listen(v3FreeTogetherWidgetDataProvider, (_, _) {});
        await _settle();
        final f = c.read(v3FreeTogetherWidgetDataProvider)!;
        final minute = now.hour * 60 + now.minute;
        if (f.hasWindow) {
          expect(f.endMinute! - f.startMinute!, greaterThanOrEqualTo(30));
          expect(f.endMinute!, greaterThan(minute));
          expect(f.big(), formatClockRange(f.startMinute!, f.endMinute!));
        } else {
          expect(f.big(), '0 min');
        }
        if (!ancy) {
          ranges.add('${now.hour.toString().padLeft(2, '0')}:'
              '${now.minute.toString().padLeft(2, '0')} ${f.big()} (${f.line})');
        }
        c.dispose();
        await db.close();
      }
    }
    _report
      ..writeln('== 2. Figures before (alpha.12) and after (alpha.13) ==')
      ..writeln('compared ${counts.values.fold(0, (a, b) => a + b)} values '
          '(home ${counts['home']}, accounts ${counts['accounts']}, headline and '
          'Free together week ${counts['day']}): 0 differ')
      ..writeln('Free together on 10 Dec (Saba): ${ranges.join('; ')}')
      ..writeln();
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('3. the bell with Activity on old data', () async {
    final before = _rawDump(upgraded);
    final db = AppDatabase(NativeDatabase(upgraded));
    final c = await phase12Container(db, _now);
    await withClock(Clock.fixed(_now), () async {
      c.listen(v3ActivityHasNewProvider, (_, _) {});
      c.listen(v3ActivityItemsProvider, (_, _) {});
      await c.read(v3ActivitySeenProvider.future);
      await _settle();
      final items = c.read(v3ActivityItemsProvider).value!;
      final partner = items.where((i) => !i.isLocalActor).length;
      expect(items, isNotEmpty);
      expect(partner, greaterThan(0));
      expect(c.read(v3ActivitySeenProvider).value, isNull);
      expect(c.read(v3ActivityHasNewProvider), isTrue, reason: 'never opened: dot');
      await c.read(v3ActivitySeenProvider.notifier).markOpened();
      await _settle();
      expect(c.read(v3ActivityHasNewProvider), isFalse, reason: 'opened: no dot');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(kV3ActivitySeenKey), _now.millisecondsSinceEpoch);
      _report
        ..writeln('== 3. The bell ==')
        ..writeln('Activity: ${items.length} rows in 90 days ($partner by '
            'Ancy); never opened: dot; opened: no dot; only '
            '$kV3ActivitySeenKey written (to preferences); no row changed, '
            'nothing in the outbox')
        ..writeln();
    });
    c.dispose();
    await db.close();
    expect(_rawDump(upgraded), before);
  });

  test('4. Export in CSV and PDF, everything, with the word Documents', () async {
    await pdfrxInitialize();
    final db = AppDatabase(NativeDatabase(upgraded));
    final b = CoveExportBuilder(
      db: db,
      homeId: p12Home,
      viewerId: p12Saba,
      now: _now,
      names: const {p12Saba: 'Saba', p12Ancy: 'Ancy'},
      pack: (e) async => packZip(e),
    );
    final kinds = ExportKind.values.toSet();
    final csv = await b.csvFiles(ExportRange.everything, kinds: kinds);
    final rows = {for (final e in csv.entries) e.key: csvRowCount(e.value)};
    expect(rows[ExportFiles.spends], greaterThan(400));
    expect(rows[ExportFiles.papers], greaterThan(0));
    for (final withFiles in [false, true]) {
      final readme = b.readme(ExportRange.everything, withPaperFiles: withFiles);
      expect(readme.toLowerCase(), isNot(contains('paper')));
    }
    final zip = await b.make(ExportRange.everything, kinds);
    expect(zip!.name, endsWith('.zip'));
    final pdf = await b.make(ExportRange.everything, kinds, format: ExportFormat.pdf);
    expect(pdf!.name, endsWith('.pdf'));
    final doc = await PdfDocument.openData(pdf.bytes);
    final text = StringBuffer();
    for (final p in doc.pages) {
      text.writeln((await p.loadText())?.fullText ?? '');
    }
    final pages = doc.pages.length;
    await doc.dispose();
    final words = text.toString().replaceAll(RegExp(r'\s+'), ' ');
    for (final h in ['Spends', 'Bills', 'Savings', 'Plans', 'Documents']) {
      expect(words, contains(h));
    }
    // The people's own document names ("Paper 3" in this fixture) are data,
    // not Cove's words: take them out first.
    var appWords = words;
    final named = await db.customSelect('SELECT name FROM local_papers').get();
    for (final n in named.map((r) => r.read<String>('name')).toList()
      ..sort((a, b) => b.length.compareTo(a.length))) {
      appWords = appWords.replaceAll(n, ' ');
    }
    expect(RegExp(r'\b[Pp]apers?\b').hasMatch(appWords), isFalse,
        reason: 'neither "paper" nor "papers" in Cove\'s words in the PDF');
    await db.close();
    _report
      ..writeln('== 4. Export ==')
      ..writeln('CSV rows: ${jsonEncode(rows)}; README has no "paper"; zip '
          '${zip.bytes.length} bytes; PDF $pages pages, ${pdf.bytes.length} '
          'bytes, headings Spends, Bills, Savings, Plans, Documents; no '
          '"paper" or "papers" in Cove\'s words in the PDF (the data\'s own '
          'document names, ${named.length} rows such as "Paper 3", taken out '
          'first). File names inside the zip keep '
          '${ExportFiles.papers} and ${ExportFiles.paperFilesFolder}/ (V3.21s: '
          'data names unchanged)')
      ..writeln();
  }, timeout: const Timeout(Duration(minutes: 3)));

  test("5. Home's widgets after 3 and 4: the same, every row unchanged", () async {
    final rows = _rawDump(upgraded);
    final after = jsonDecode(jsonEncode(await phase20HomeWidgets(upgraded)));
    expect(after, (fixture['figures'] as Map)['home']);
    expect(_rawDump(upgraded), rows);
    expect(_userVersion(upgraded), 25);
    _report
      ..writeln("== 5. Home's widgets after the bell and Export ==")
      ..writeln('${(after as Map).length} phone/clock points equal to '
          "alpha.12's; every row unchanged; user_version 25")
      ..writeln();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
