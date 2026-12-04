// V3.9i item 6: the way back to v2 and Delete everything on a database with
// real v2 data (the lived-in v20 phone from V3.8m, copied to a file and
// upgraded to v21 as a phone would be).
// - Flag off (the hidden switch) and on again: the same file opens with every
//   row of every table unchanged, the archived list and its to-dos included,
//   and v2's own readers see the same lists, spends and habits.
// - Delete everything empties every table and leaves no file behind.
import 'dart:io';

import 'package:cove/features/habits/habit_streak_calculator.dart';
import 'package:cove/features/profile/delete_data_dialog.dart';
import 'package:cove/core/storage/app_file_stores.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'v3_phase8_release_data_test.dart' show seedV20Home, v20Tables;

const String _home = 'home_1';

Future<Map<String, List<Map<String, Object?>>>> _dump(AppDatabase db) async {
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

/// What app start does with the database (as in the V3.9f test).
Future<AppDatabase> _open(File file) async {
  final db = AppDatabase(NativeDatabase(file));
  await db.purgeOrphanedAndArchivedListItems();
  return db;
}

/// The lived-in v20 phone, copied to [file] and opened once (v20 to v21).
Future<void> _realV2Copy(File file) async {
  final schema = await SchemaVerifier(GeneratedHelper()).schemaAt(20);
  final raw = schema.rawDatabase as dynamic;
  seedV20Home(raw);
  expect(v20Tables(raw), isNotEmpty);
  raw.execute("VACUUM INTO '${file.path}';");
  raw.close();
  final db = await _open(file);
  expect(db.schemaVersion, 21);
  await db.close();
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3ShellFlagNotifier.resetTestState();
  });

  test('the way back to v2 and forward again on real v2 data: nothing changes',
      () async {
    final dir = await Directory.systemTemp.createTemp('cove_v39i_back_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/cove_db.sqlite');
    await _realV2Copy(file);

    var db = await _open(file);
    final before = await _dump(db);
    final lists = (await db.getLists(_home)).map((l) => l.name).toList();
    final expenses = (await db.getExpenses(_home)).length;
    final habits = (await db.getHabits(_home)).length;
    final archived = await db.watchArchivedLists(_home).first;
    await db.close();
    expect(lists, isNotEmpty);
    expect(archived.single.$1.name, 'Wedding');
    expect(archived.single.$2, greaterThan(0), reason: 'its to-dos are kept');

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final flag = container.read(v3ShellProvider.notifier);
    await flag.setEnabled(true);

    // The hidden switch: flag off. v2 opens the same file.
    await flag.setEnabled(false);
    expect(container.read(v3ShellProvider), isFalse);
    expect(
      (await SharedPreferences.getInstance()).getBool(
        V3ShellFlagNotifier.prefKey,
      ),
      isFalse,
    );
    db = await _open(file);
    expect(await _dump(db), equals(before));
    expect((await db.getLists(_home)).map((l) => l.name), lists);
    expect(await db.getExpenses(_home), hasLength(expenses));
    expect(await db.getHabits(_home), hasLength(habits));
    final habit = await (db.select(db.localHabits)
          ..where((h) => h.id.equals('h_daily')))
        .getSingle();
    final checkins = await (db.select(db.localHabitCheckins)
          ..where((c) => c.habitId.equals('h_daily')))
        .get();
    expect(
      HabitStreakCalculator.calculate(
        habit: habit,
        checkins: checkins,
        referenceDate: DateTime(2026, 10, 21, 12),
      ).currentStreak,
      greaterThan(0),
    );
    await db.close();

    // "Try the new Cove": flag on. v3 reads the very same rows.
    await flag.setEnabled(true);
    db = await _open(file);
    expect(await _dump(db), equals(before));
    await db.close();
  });

  test('Delete everything on real v2 data: every table empty, no file left',
      () async {
    final dir = await Directory.systemTemp.createTemp('cove_v39i_wipe_');
    addTearDown(() => dir.delete(recursive: true));
    final docs = Directory('${dir.path}/documents')..createSync();
    final file = File('${docs.path}/cove_db.sqlite');
    await _realV2Copy(file);

    final roots = <AppFileRoot, Directory>{
      for (final r in AppFileRoot.values)
        r: r == AppFileRoot.documents
            ? docs
            : (Directory('${dir.path}/${r.name}')..createSync()),
    };
    // A file in every store the app writes to.
    for (final s in kAppFileStores) {
      if (s.folder.isEmpty) continue;
      final d = Directory('${roots[s.root]!.path}/${s.folder}')
        ..createSync(recursive: true);
      File('${d.path}/fixture.bin').writeAsBytesSync(const [1, 2, 3]);
    }
    final more = Directory('${dir.path}/more')..createSync();
    File('${more.path}/mood.enc').writeAsBytesSync(const [1]);

    final db = await _open(file);
    final before = await _dump(db);
    final rowsBefore = before.values.fold<int>(0, (n, t) => n + t.length);
    expect(rowsBefore, greaterThan(500));

    await wipeThisPhoneData(db, () async => more, roots: () async => roots);

    final after = await _dump(db);
    for (final e in after.entries) {
      expect(e.value, isEmpty, reason: e.key);
    }
    await db.close();
    for (final e in roots.entries) {
      final left = e.value
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last)
          .where((n) => !(e.key == AppFileRoot.documents && isDatabaseFile(n)))
          .toList();
      expect(left, isEmpty, reason: '${e.key.name} still has $left');
    }
    expect(more.existsSync() ? more.listSync() : const [], isEmpty);
    // The emptied database holds none of the old words.
    final bytes = String.fromCharCodes(file.readAsBytesSync());
    expect(bytes.contains('Goa packing'), isFalse);
    expect(bytes.contains('Wedding'), isFalse);
  });
}
