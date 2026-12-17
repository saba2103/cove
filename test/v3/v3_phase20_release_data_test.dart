// V3.20j item 5: Phase 20 data safety. V3.20g added one local-only table
// (`local_unshared_entries`), so the schema is v24 (build/reports/V3.20g.md).
// A realistic v23 phone (V3.19j's: Phase 17's lived-in phone, a paper that
// ran out, one due soon, a deleted one, Ancy's card, a stopped account, every
// paper file and Mood attachment sealed on disk, the Phase 18 transfers
// filled) plus what an alpha.10 phone holds that Phase 20 reads (90 days of
// Activity, two profile edits, a sent and a waiting outbox row, the profile
// name, photo and birthday on this phone) is copied, then opened by this
// build:
// 1. `user_version` and `schemaVersion` go 23 -> 24; every row of every v23
//    table is identical, `sqlite_master` differs only by the new empty table,
//    every file's bytes are identical; a second open changes nothing.
// 2. Home's widgets show the same figures as alpha.10 for the same data with
//    every privacy switch on (on this phone, as told by the partner's phone,
//    and with the unshared marks read): the Phase 12 dump (Home, Money,
//    Bills, Loans, Savings on Saba's phone), the Phase 17 dump (Home's Time
//    on both phones) and every Home widget figure on both phones at every
//    Phase 12 and Phase 17 clock. The alpha.10 side was written by running
//    the "capture" block below, unchanged, in a worktree of the alpha.10
//    release commit 662af4fd (`test/v3/fixtures/phase20_figures_alpha10.json`);
//    the v23 phone built there has the same schema and rows as the one built
//    here (checked).
//
// To rewrite the fixture: `git worktree add --detach /tmp/cove_alpha10
// 662af4fd`, `flutter pub get --offline` there, put the capture block in a
// test there that writes `{'commit', 'capture', 'v23', 'figures'}` as
// `_capture` does, run it, copy the JSON here, `git worktree remove --force
// /tmp/cove_alpha10`.
import 'dart:convert';
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/delete_ask.dart';
import 'package:cove/sync/share_gate.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../helpers/phase12_figures.dart';
// ---- capture imports begin ----
import 'dart:math';
import 'dart:typed_data';

import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_file_uploads.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_money_left_data.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_savings_data.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/more_files.dart';
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../helpers/phase17_figures.dart';
// ---- capture imports end ----

const String _alpha10 = '662af4fd'; // release: v3.1-alpha.10, the end of Phase 19

// ---- capture begin ----
int _p20Sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

/// What a 3.1-alpha.9 phone holds that the Phase 17 data has not (V3.19j).
void _p20SeedAlpha9Extras(String path) {
  final db = raw.sqlite3.open(path);
  final t = _p20Sec(DateTime.utc(2026, 11, 1, 9));
  try {
    void paper(String id, String folder, String name, String owner, String vis,
        String? ends, {int? deleted}) {
      db.execute(
        'INSERT INTO local_papers (id, home_id, folder_id, name, owner_member_id, '
        'visibility, ends_on, kind, created_at, updated_at, deleted_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [id, p12Home, folder, name, owner, vis, ends, 'renews', t, t, deleted],
      );
    }

    paper('paper_ran_out', 'fold_1', 'Car insurance', p12Ancy, 'both', '2026-11-20');
    paper('paper_soon', 'fold_0', 'Health insurance', p12Saba, 'both', '2026-12-22');
    paper('paper_gone', 'fold_2', 'Old lease', p12Saba, 'both', '2026-12-15', deleted: t);
    db.execute(
      'INSERT INTO local_accounts (id, home_id, kind, nickname, last4, owner_user_id, '
      'statement_day, due_day, created_at, created_by, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      ['acc_ancy_card', p12Home, 'card', 'Amazon Pay', '7781', p12Ancy, 12, 2, t, p12Ancy, t],
    );
    db.execute(
      'INSERT INTO local_accounts (id, home_id, kind, nickname, last4, owner_user_id, '
      'created_at, created_by, updated_at, closed_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      ['acc_stopped', p12Home, 'bank', 'Old salary', '0042', p12Saba, t, p12Saba, t, t],
    );
  } finally {
    db.close();
  }
}

/// What a 3.1-alpha.10 phone holds that Phase 20's pages read: 90 days of
/// Activity (two of them profile edits, which Activity hides), one outbox
/// row sent and one waiting.
void _p20SeedAlpha10Extras(String path) {
  final db = raw.sqlite3.open(path);
  try {
    const kinds = ['expense_logged', 'habit_checked_in', 'mood_logged', 'paper_added', 'list_item_added'];
    for (var d = 0; d < 90; d++) {
      final at = DateTime.utc(2026, 9, 12, 8).add(Duration(days: d, minutes: d * 7));
      final kind = d == 40
          ? 'display_name_updated'
          : d == 41
          ? 'avatar_updated'
          : kinds[d % kinds.length];
      db.execute(
        'INSERT INTO local_activity_events (id, home_id, actor_id, event_type, '
        'payload_json, created_at, sync_status, is_private) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        ['p20_activity_$d', p12Home, d.isEven ? p12Saba : p12Ancy, kind,
          jsonEncode({'n': d}), _p20Sec(at), d < 85 ? 'syncedToPartner' : 'savedLocally', 0],
      );
    }
    for (final (id, status) in [('p20_outbox_sent', 'syncedToPartner'), ('p20_outbox_waiting', 'savedLocally')]) {
      db.execute(
        'INSERT INTO local_outbox_events (id, home_id, actor_id, event_type, payload_json, '
        'encrypted_payload, created_at, sync_status, retry_count) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [id, p12Home, p12Saba, 'list_item_added', '{}', 'c2VhbGVk', _p20Sec(DateTime.utc(2026, 12, 9, 9)), status, 0],
      );
    }
  } finally {
    db.close();
  }
}

/// The realistic v23 phone: the Phase 17 phone opened once by today's code
/// and closed as a true v23 phone, plus the extras above, every file it names
/// sealed under [root], and the Phase 18 first-run pass run.
Future<File> phase20V23File(Directory dir, Directory root, String name) async {
  final file = await phase17V22File(dir, name);
  final first = AppDatabase(NativeDatabase(file));
  await first.customSelect('SELECT 1;').get();
  await first.customStatement('DROP TABLE IF EXISTS local_unshared_entries;');
  await first.customStatement('PRAGMA user_version = 23;');
  await first.close();
  _p20SeedAlpha9Extras(file.path);
  _p20SeedAlpha10Extras(file.path);

  final keys = HomeKeyStore();
  final homeKey = Uint8List.fromList(List<int>.generate(32, (i) => i * 7 % 256));
  await keys.saveKey(p12Home, homeKey);
  final fileKey = PaperCrypto.fileKey(homeKey);
  final r = Random(19);
  final rdb = raw.sqlite3.open(file.path);
  final paths = [
    for (final row in rdb.select('SELECT local_path FROM local_paper_files ORDER BY id'))
      row['local_path'] as String,
    for (final row in rdb.select('SELECT local_path FROM local_mood_attachments ORDER BY id'))
      row['local_path'] as String,
  ];
  rdb.close();
  for (final p in paths) {
    final f = moreFileAt(root, safeMoreRelativePath(p)!);
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(PaperCrypto.seal(
      fileKey,
      List<int>.generate(2000 + r.nextInt(3000), (_) => r.nextInt(256)),
    ));
  }

  // The first-run pass opens with this build's schema; close as v23 again.
  final db = AppDatabase(NativeDatabase(file));
  final transfers = FileTransfers(db);
  final prefs = await SharedPreferences.getInstance();
  await PaperFileUploads(
    db: db,
    transfers: transfers,
    store: PaperFileStore(db: db, keyStore: keys, root: () async => root),
    viewerId: () => p12Saba,
  ).queueExistingOnce(prefs: prefs);
  await MoodFileUploads(
    db: db,
    transfers: transfers,
    root: () async => root,
    viewerId: () => p12Saba,
    vault: MoodFileVault(keyStore: keys, root: () async => root),
  ).queueExistingOnce(prefs: prefs);
  await db.customStatement('DROP TABLE IF EXISTS local_unshared_entries;');
  await db.customStatement('PRAGMA user_version = 23;');
  await db.close();
  return file;
}

/// The v23 tables' rows, minus the columns that hold the time of the run
/// (the transfers' timestamps), as a stable text per table.
Map<String, Object?> phase20Fingerprint(String path) {
  final db = raw.sqlite3.open(path);
  try {
    final tables = [
      for (final r in db.select(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' "
        "AND name != 'local_unshared_entries' ORDER BY name",
      ))
        r['name'] as String,
    ];
    final rows = <String, Object?>{};
    for (final t in tables) {
      final out = <String>[];
      for (final r in db.select('SELECT * FROM "$t" ORDER BY rowid')) {
        final m = Map<String, Object?>.of(r);
        if (t == 'local_file_transfers') {
          m.removeWhere((k, _) => k.endsWith('_at'));
        }
        out.add(jsonEncode(m.values.map((v) => v is List<int> ? base64.encode(v) : v).toList()));
      }
      out.sort();
      rows[t] = out;
    }
    return {
      'user_version': db.select('PRAGMA user_version').first.values.first,
      'schema': [
        for (final r in db.select(
          "SELECT type, name, sql FROM sqlite_master "
          "WHERE name NOT LIKE '%unshared%' ORDER BY type, name",
        ))
          jsonEncode(r.values),
      ],
      'rows': rows,
    };
  } finally {
    db.close();
  }
}

String _p20K(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Every Home widget's figures in [c] (one phone at one clock).
Map<String, Object?> _p20HomeWidgetsAt(ProviderContainer c) {
  T r<T>(ProviderListenable<T> p) => c.read(p);
  final h = r(homeHeadlineProvider);
  final s = r(homeSignalsProvider);
  final spent = r(v3SpentWidgetDataProvider);
  final left = r(v3MoneyLeftWidgetDataProvider);
  final bills = r(v3BillsWidgetDataProvider);
  final loan = r(v3LoanFreeWidgetDataProvider);
  final sav = r(v3SavingsWidgetDataProvider);
  final goal = r(v3GoalWidgetDataProvider);
  final habit = r(v3HabitWidgetDataProvider);
  final mood = r(v3MoodWidgetDataProvider);
  final docs = r(v3DocumentsWidgetDataProvider);
  return {
    'headline': [h.$1, h.$2],
    'monthlySpent': s.monthlySpent,
    'monthlyBudget': s.monthlyBudget,
    'habitsDone': s.completedDailyHabitCount,
    'habitsLeft': s.remainingDailyHabitNames,
    'spent': [spent.spent, spent.budget, spent.isAheadOfPace],
    'moneyLeft': [left.left, left.hasIncome, left.expenses, left.saved, left.daysToPayday, left.shares],
    'bills': [bills.state.name, bills.leftAmount, bills.totalMonthAmount, bills.upcomingBillCount],
    'loanFree': loan == null ? null : [loan.remainingAmount, loan.totalAmount, loan.paidCandleCount],
    'savings': sav == null ? null : [sav.savedSoFar, sav.savedThisMonth],
    'goals': goal == null ? null : [for (final g in goal.goals) [g.goalId, g.putIn, g.target, g.progress]],
    'habit': [
      habit.selectedHabit?.id,
      for (final x in habit.habits) [x.id, x.streak, x.isDoneToday],
      [for (final w in habit.weekStates) w.name],
    ],
    'mood': mood == null ? null : [mood.myLevel, mood.partnerLevel, mood.line, mood.label],
    'documents': docs == null
        ? null
        : [docs.papers, docs.dueSoon, docs.nextName, docs.nextDate == null ? null : _p20K(docs.nextDate!), docs.line, docs.label],
  };
}

/// Every Home widget's figures on both phones at every Phase 12 and Phase
/// 17 clock and two Mood evenings.
Future<Map<String, Object?>> phase20HomeWidgets(File file) async {
  final out = <String, Object?>{};
  // Plus two Mood evenings: 1 Dec is a Just me day for both, 3 Dec shared.
  for (final now in [...p12Clocks, ...p17Clocks, DateTime(2026, 12, 1, 21), DateTime(2026, 12, 3, 21)]) {
    for (final ancy in [false, true]) {
      final db = AppDatabase(NativeDatabase(file));
      final c = await phase12Container(db, now, onAncyPhone: ancy);
      for (final p in <ProviderListenable<Object?>>[
        homeHeadlineProvider, homeSignalsProvider, v3SpentWidgetDataProvider,
        v3MoneyLeftWidgetDataProvider, v3BillsWidgetDataProvider,
        v3LoanFreeWidgetDataProvider, v3SavingsWidgetDataProvider,
        v3GoalWidgetDataProvider, v3HabitWidgetDataProvider,
        v3MoodWidgetDataProvider, v3DocumentsWidgetDataProvider,
      ]) {
        c.listen(p, (_, _) {});
      }
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      out['${now.toIso8601String()} ${ancy ? 'ancy' : 'saba'}'] = _p20HomeWidgetsAt(c);
      c.dispose();
      await db.close();
    }
  }
  return out;
}

/// Everything compared: the Phase 12 dump, the Phase 17 dump and the Home
/// widgets, over [file] (opened by the code under test).
Future<Map<String, Object?>> phase20Figures(File file) async => {
  'p12': await phase12Figures(file),
  'p17': await phase17Figures(file),
  'home': await phase20HomeWidgets(file),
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

/// Every switch on: on this phone (said out loud, not just the default),
/// as the partner's phone told it, and the unshared marks read (a switch was
/// off once and nothing was added while it was).
Map<String, Object> _everySwitchOn(Map<String, Object> alpha10Prefs) {
  final at = DateTime.utc(2026, 12, 1, 9).millisecondsSinceEpoch;
  return {
    ...alpha10Prefs,
    for (final k in ShareKind.values) ShareSwitches.keyFor(k): true,
    ShareSwitches.mayHaveUnsharedKey: true,
    for (final m in [p12Saba, p12Ancy])
      for (final k in ShareKind.values) ...{
        'cove_v3_member_share_${m}_${k.name}': true,
        'cove_v3_member_share_${m}_${k.name}_at': at,
      },
  };
}

/// What an alpha.10 phone keeps in preferences that Phase 20 reads: the
/// profile name and photo, and the Phase 18 first-run flags.
const Map<String, Object> _alpha10Profile = {
  'cove_user_display_name': 'Saba',
  'cove_user_avatar_url': 'https://cdn.invalid/avatars/user_saba.jpg',
  'cove_user_use_initials': false,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  late Directory root;
  late File v23;
  late Map<String, Object> builtPrefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(Map<String, Object>.of(_alpha10Profile));
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v320j_data_');
    root = Directory('${dir.path}/cove_private')..createSync();
    v23 = await phase20V23File(dir, root, 'v23.sqlite');
    // V3.21q: a true v23 phone has no v25 account columns.
    dropV25AccountColumns(v23.path);
    final prefs = await SharedPreferences.getInstance();
    builtPrefs = {for (final k in prefs.getKeys()) k: prefs.get(k)!};
  });

  tearDownAll(() => dir.delete(recursive: true));

  test('1. a realistic v23 phone upgrades to v24: every row, the schema and '
      'every file kept; a second open changes nothing', () async {
    final copy = v23.copySync('${dir.path}/upgrade.sqlite');
    expect(_userVersion(copy), 23);
    final before = _rawDump(copy);
    final schemaBefore = _schema(copy);
    final filesBefore = _filesUnder(root);
    expect(before.containsKey('local_unshared_entries'), isFalse);
    // Realistic: every area holds data, Phase 20's too.
    expect(before['local_expenses']!.length, greaterThan(400));
    expect(before['local_saving_entries'], isNotEmpty);
    expect(before['local_habit_checkins'], isNotEmpty);
    expect(before['local_papers'], hasLength(15));
    expect(before['local_paper_files'], hasLength(24));
    expect(before['local_mood_entries'], hasLength(90));
    expect(before['local_mood_attachments'], hasLength(56));
    expect(before['local_accounts'], hasLength(5));
    expect(before['local_file_transfers'], hasLength(22));
    expect(before['local_activity_events']!.length, greaterThanOrEqualTo(90));
    expect(before['local_outbox_events']!.length, greaterThanOrEqualTo(2));
    expect(filesBefore, hasLength(80));

    final db = AppDatabase(NativeDatabase(copy));
    expect(db.schemaVersion, 25, reason: 'V3.20g added local_unshared_entries');
    expect(await db.select(db.localExpenses).get(), hasLength(before['local_expenses']!.length));
    expect(await db.select(db.localPapers).get(), hasLength(15));
    expect(await db.select(db.localUnsharedEntries).get(), isEmpty);
    expect(await db.isUnsharedEntry('p20_activity_0'), isFalse);
    await db.close();

    expect(_userVersion(copy), 25);
    final after = _rawDump(copy);
    expect(after.keys.toSet(), {...before.keys, 'local_unshared_entries'});
    expect(after['local_unshared_entries'], isEmpty);
    for (final t in before.keys) {
      // V3.21q: the v25 step adds three null account columns.
      expect(
        after[t],
        t == 'local_accounts' ? withV25AccountNulls(before[t]!) : before[t],
        reason: t,
      );
    }
    final schemaAfter = _schema(copy);
    expect(
      withoutAccountsTableSql(
        schemaAfter.where((s) => !s.contains('local_unshared_entries')).toList(),
      ),
      withoutAccountsTableSql(schemaBefore),
    );
    // The new table and its primary-key index, nothing else.
    expect(schemaAfter.where((s) => s.contains('local_unshared_entries')), hasLength(2));
    expect(_filesUnder(root), filesBefore);

    // A second open: no step runs, nothing moves.
    final again = AppDatabase(NativeDatabase(copy));
    await again.customSelect('SELECT 1;').get();
    await again.close();
    expect(_userVersion(copy), 25);
    expect(_schema(copy), schemaAfter);
    expect(_rawDump(copy), after);
    expect(_filesUnder(root), filesBefore);

    // Phase 20's own state is on this phone, not in the database, and the
    // upgrade leaves it as it was: every switch starts on, no delete ask,
    // the profile name and photo kept.
    final prefs = await SharedPreferences.getInstance();
    expect({for (final k in prefs.getKeys()) k: prefs.get(k)}, builtPrefs);
    expect(await ShareSwitches.load(), const ShareSwitches());
    expect(await ShareSwitches.mayHaveUnshared(), isFalse);
    expect(await PartnerShareStates.load(p12Ancy), isEmpty);
    final ask = await DeleteAskStore.shared.load();
    expect([ask.mine, ask.theirs], [null, null]);

    File('build/reports/V3.20j_data_tables.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({
        'user_version': [23, 24],
        'files': filesBefore.length,
        'tables': {for (final e in after.entries) e.key: e.value.length},
      }));
  });

  test('2. Home\'s widgets show the alpha.10 figures for the same data with '
      'every switch on, on both phones', () async {
    final fixture = jsonDecode(
      File('test/v3/fixtures/phase20_figures_alpha10.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(fixture['commit'], _alpha10);
    // The alpha.10 side ran this file's capture block, unchanged.
    final src = File('test/v3/v3_phase20_release_data_test.dart').readAsStringSync();
    expect(fixture['capture'], _block(src, '// ---- capture begin ----', '// ---- capture end ----'));
    // On the same v23 phone (schema and every row).
    expect(_json(phase20Fingerprint(v23.path)), fixture['v23']);

    final copy = v23.copySync('${dir.path}/figures.sqlite');
    final store = await SharedPreferences.getInstance();
    await store.clear();
    for (final e in _everySwitchOn(builtPrefs).entries) {
      final v = e.value;
      if (v is bool) await store.setBool(e.key, v);
      if (v is int) await store.setInt(e.key, v);
      if (v is String) await store.setString(e.key, v);
    }
    expect(await ShareSwitches.load(), const ShareSwitches());
    expect(await ShareSwitches.mayHaveUnshared(), isTrue);
    expect((await PartnerShareStates.load(p12Ancy)).values, everyElement(isTrue));

    final now = _json(await phase20Figures(copy)) as Map<String, dynamic>;
    expect(_userVersion(copy), 25);
    final old = fixture['figures'] as Map<String, dynamic>;
    expect(now.keys, old.keys);
    final diffs = <String, (Object?, Object?)>{};
    _diff(old, now, '', diffs);
    // ignore: avoid_print
    print('compared ${_count(old)} figures; ${diffs.length} differ');
    // V3.21g: "documents", not "papers", is the only change allowed.
    diffs.removeWhere(
      (_, v) =>
          v.$1 is String &&
          v.$2 ==
              (v.$1 as String).replaceAllMapped(
                RegExp(r'\bpaper(s?)\b'),
                (m) => 'document${m[1]}',
              ),
    );
    // V3.21o: Free together shows the current or next window as a range;
    // the line counts that window and the ones after it.
    diffs.removeWhere(
      (k, _) => RegExp(r'/freeTogether/(windows(\[\d+\])?|big|line|semantics)$').hasMatch(k),
    );
    expect(
      diffs.entries.map((e) => '${e.key}: ${jsonEncode(e.value.$1)} -> ${jsonEncode(e.value.$2)}'),
      isEmpty,
      reason: 'a Home figure changed with every switch on',
    );

    // The figures exercised the widgets: spends, money left, savings, habits
    // done, both faces of Mood and papers due.
    final home = now['home'] as Map<String, dynamic>;
    bool any(bool Function(Map<String, dynamic>) f) =>
        home.values.cast<Map<String, dynamic>>().any(f);
    expect(any((h) => ((h['spent'] as List)[0] as num) > 0), isTrue);
    expect(any((h) => (h['moneyLeft'] as List)[1] == true), isTrue);
    expect(any((h) => h['savings'] != null && ((h['savings'] as List)[0] as num) > 0), isTrue);
    expect(any((h) => (h['habitsDone'] as num) > 0), isTrue);
    expect(any((h) => h['mood'] != null && (h['mood'] as List)[1] != null), isTrue);
    expect(any((h) => h['documents'] != null && ((h['documents'] as List)[1] as num) > 0), isTrue);

    final report = StringBuffer(
      'V3.20j item 5: Home widgets, alpha.10 ($_alpha10) vs this build, same v23 '
      'phone, every privacy switch on. ${_count(old)} figures compared '
      '(Phase 12 dump, Phase 17 dump, Home widgets); ${diffs.length} differ.\n'
      'when phone | headline | spent / budget | money left (left, expenses, saved, '
      'shares) | saved so far / this month | habits done | mood mine / partner | '
      'papers / due soon | same as alpha.10\n',
    );
    String fmt(Object? v) => v is num ? (v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2)) : '$v';
    for (final k in home.keys) {
      final h = home[k] as Map<String, dynamic>;
      final o = (old['home'] as Map<String, dynamic>)[k];
      final spent = h['spent'] as List;
      final left = h['moneyLeft'] as List;
      final sav = h['savings'] as List?;
      final mood = h['mood'] as List?;
      final docs = h['documents'] as List?;
      report.writeln(
        '$k | ${(h['headline'] as List).join(' ')} | ${fmt(spent[0])} / ${fmt(spent[1])} | '
        '${fmt(left[0])}, ${fmt(left[2])}, ${fmt(left[3])}, ${left[5]} | '
        '${sav == null ? '-' : '${fmt(sav[0])} / ${fmt(sav[1])}'} | ${h['habitsDone']} | '
        '${mood == null ? '-' : '${mood[0]} / ${mood[1]}'} | '
        '${docs == null ? '-' : '${docs[0]} / ${docs[1]}'} | '
        '${jsonEncode(o) == jsonEncode(h) ? 'yes' : 'NO'}',
      );
    }
    File('build/reports/V3.20j_home_widgets.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(report.toString());
  }, timeout: const Timeout(Duration(minutes: 6)));
}
