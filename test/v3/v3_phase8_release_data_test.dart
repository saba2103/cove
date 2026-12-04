// V3.8m item 2: the real-data check. A copy of a v20 phone's database, with
// real v2 lists, items, habits (and check-ins), plans and routines, plus the
// v3 rows a v20 phone holds (spends, asks, ticks, rest days), is upgraded to
// v21. Every row of every table is still there with every value it had.
import 'dart:io';

import 'package:cove/features/habits/habit_streak_calculator.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../drift/generated/schema.dart';

const String _home = 'home_1';
const String _you = 'user_saba';
const String _ancy = 'user_ancy';

int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// A v20 home as it is lived in: about nine months of v2 data.
void seedV20Home(dynamic raw) {
  void ins(String sql, List<Object?> args) => raw.execute(sql, args);
  final made = DateTime(2026, 2, 1, 21);

  ins(
    'INSERT INTO local_homes (id, name, created_at, created_by) VALUES (?, ?, ?, ?)',
    [_home, 'Our Cove', _sec(made), _you],
  );

  // Lists: one archived, one empty, a long grocery list.
  final lists = [
    ('l_grocery', 'Grocery', false),
    ('l_goa', 'Goa packing', false),
    ('l_house', 'House', false),
    ('l_old', 'Wedding', true),
    ('l_empty', 'Someday', false),
  ];
  for (var i = 0; i < lists.length; i++) {
    final (id, name, archived) = lists[i];
    ins(
      'INSERT INTO local_lists (id, home_id, name, is_archived, created_at, created_by) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      [id, _home, name, archived ? 1 : 0, _sec(made.add(Duration(days: i * 9))), i.isEven ? _you : _ancy],
    );
  }
  for (var i = 0; i < 180; i++) {
    final list = lists[i % 4].$1;
    final created = made.add(Duration(hours: i * 31));
    final done = i % 3 == 0;
    ins(
      'INSERT INTO local_list_items (id, home_id, list_id, title, notes, due_date, '
      'is_completed, completed_at, completed_by, created_at, created_by, owner) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'item_${i.toString().padLeft(3, '0')}',
        _home,
        list,
        'Thing $i',
        i % 7 == 0 ? 'Ask at the shop' : null,
        i % 5 == 0 ? _sec(created.add(const Duration(days: 4))) : null,
        done ? 1 : 0,
        done ? _sec(created.add(const Duration(days: 1))) : null,
        done ? (i.isEven ? _you : _ancy) : null,
        _sec(created),
        i.isEven ? _you : _ancy,
        switch (i % 4) { 0 => _you, 1 => _ancy, 2 => 'both', _ => null },
      ],
    );
  }

  // Plans: every v2 recurrence and owner, a big day and a v20 reminder.
  for (var i = 0; i < 60; i++) {
    final start = DateTime(2026, 3, 1, 19).add(Duration(days: i * 4));
    ins(
      'INSERT INTO local_calendar_events (id, home_id, title, start_time, end_time, '
      'created_at, created_by, recurrence, owner, is_big_day, reminder_minutes) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'plan_${i.toString().padLeft(2, '0')}',
        _home,
        'Plan $i',
        _sec(start),
        _sec(start.add(const Duration(hours: 2))),
        _sec(made),
        i.isEven ? _you : _ancy,
        const [null, 'daily', 'weekly', 'monthly', 'yearly'][i % 5],
        const ['both', _you, _ancy][i % 3],
        i % 11 == 0 ? 1 : 0,
        i % 6 == 0 ? 30 : null,
      ],
    );
  }

  // Routines with 7, some, one and no days.
  final routines = [
    ('r_daily', '[1,2,3,4,5,6,7]'),
    ('r_some', '[1,3,5]'),
    ('r_one', '[6]'),
    ('r_none', '[]'),
  ];
  for (final (id, days) in routines) {
    ins(
      'INSERT INTO local_routines (id, home_id, name, days_json, created_at) VALUES (?, ?, ?, ?, ?)',
      [id, _home, id, days, _sec(made)],
    );
    ins(
      'INSERT INTO local_routine_events (id, routine_id, home_id, title, start_minutes, '
      'end_minutes, created_at, owner) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      ['ev_$id', id, _home, 'Walk $id', 1200, 1230, _sec(made), 'both'],
    );
  }

  // Habits: every v2 cadence, a private one, months of check-ins and acks.
  final habits = [
    ('h_daily', 'daily@07:00', 7),
    ('h_weekly', 'weekly:6', 1),
    ('h_custom', 'custom:1,3,5@08:00', 3),
    ('h_private', 'daily', -7),
  ];
  for (final (id, cadence, target) in habits) {
    ins(
      'INSERT INTO local_habits (id, home_id, name, cadence, target_days_per_week, '
      'created_at, created_by, started_on) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [id, _home, id, cadence, target, _sec(DateTime(2026, 8, 1, 9)), _you, '2026-08-01'],
    );
  }
  for (var x = DateTime(2026, 8, 1); x.isBefore(DateTime(2026, 10, 21)); x = DateTime(x.year, x.month, x.day + 1)) {
    if (x.day % 9 == 0) continue; // a missed day now and then
    for (final (id, _, _) in habits) {
      if (id == 'h_weekly' && x.weekday != DateTime.saturday) continue;
      if (id == 'h_custom' && !{1, 3, 5}.contains(x.weekday)) continue;
      ins(
        'INSERT INTO local_habit_checkins (id, home_id, habit_id, checkin_date, member_id, created_at) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        ['$id-${_iso(x)}-$_you', _home, id, _iso(x), _you, _sec(x.add(const Duration(hours: 8)))],
      );
    }
    if (x.day == 15) {
      ins(
        'INSERT INTO local_habit_checkins (id, home_id, habit_id, checkin_date, member_id, created_at) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        ['h_daily-${_iso(x)}-$_you-ack-$_ancy', _home, 'h_daily', _iso(x), 'ack:$_ancy', _sec(x)],
      );
    }
  }

  // Money from earlier phases, so the copy is a whole phone, not only Phase 8.
  for (var i = 0; i < 120; i++) {
    ins(
      'INSERT INTO local_expenses (id, home_id, title, amount, paid_by, expense_date, category, created_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'exp_$i',
        _home,
        'Spend $i',
        120.0 + i * 37.5,
        i.isEven ? _you : _ancy,
        _sec(DateTime(2026, 4, 1).add(Duration(days: i * 2))),
        const ['groceries', 'eatingOut', 'fuel', 'home'][i % 4],
        _sec(DateTime(2026, 4, 1).add(Duration(days: i * 2))),
      ],
    );
  }

  // v20 Time rows.
  ins(
    'INSERT INTO local_time_asks (id, home_id, kind, subject_id, from_member, to_member, created_at) '
    'VALUES (?, ?, ?, ?, ?, ?, ?)',
    ['ask_1', _home, 'plan', 'plan_01', _ancy, _you, _sec(DateTime(2026, 10, 19))],
  );
  ins(
    'INSERT INTO local_routine_ticks (home_id, routine_event_id, date, member_id, done_at) VALUES (?, ?, ?, ?, ?)',
    [_home, 'ev_r_daily', '2026-10-20', _you, _sec(DateTime(2026, 10, 20, 20))],
  );
  ins(
    'INSERT INTO local_routine_skips (home_id, routine_event_id, date, skipped_by, skipped_at) VALUES (?, ?, ?, ?, ?)',
    [_home, 'ev_r_some', '2026-10-19', _ancy, _sec(DateTime(2026, 10, 19, 18))],
  );
  ins(
    'INSERT INTO local_habit_rest_days (home_id, habit_id, member_id, date, used_at) VALUES (?, ?, ?, ?, ?)',
    [_home, 'h_daily', _you, '2026-10-09', _sec(DateTime(2026, 10, 10))],
  );
}

List<String> v20Tables(dynamic raw) => [
      for (final r in raw.select(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name;",
      ) as Iterable)
        (r as Map)['name'] as String,
    ];

void main() {
  final verifier = SchemaVerifier(GeneratedHelper());

  test(
      'V3.8m real-data check: a copy of a lived-in v20 phone upgrades to v21 '
      'with every row and every value of every table', () async {
    final tempDir = await Directory.systemTemp.createTemp('cove_v38m_');
    addTearDown(() => tempDir.delete(recursive: true));
    final file = File('${tempDir.path}/cove_db.sqlite');

    final schema = await verifier.schemaAt(20);
    final raw = schema.rawDatabase as dynamic;
    seedV20Home(raw);
    final tables = v20Tables(raw);
    final before = <String, List<Map<String, Object?>>>{
      for (final t in tables)
        t: [
          for (final r in raw.select('SELECT * FROM "$t" ORDER BY rowid;') as Iterable)
            Map<String, Object?>.from(r as Map),
        ],
    };
    // The copy: what `adb backup` or a restore-to-file would hand us.
    raw.execute("VACUUM INTO '${file.path}';");
    raw.close();

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(
      (await db.customSelect('PRAGMA user_version;').getSingle()).read<int>('user_version'),
      21,
    );

    var rowsChecked = 0;
    for (final t in tables) {
      final after = (await db.customSelect('SELECT * FROM "$t" ORDER BY rowid;').get())
          .map((r) => r.data)
          .toList();
      expect(after, hasLength(before[t]!.length), reason: t);
      for (var i = 0; i < after.length; i++) {
        final kept = {for (final k in before[t]![i].keys) k: after[i][k]};
        expect(kept, equals(before[t]![i]), reason: '$t row $i');
        rowsChecked++;
      }
    }
    expect(rowsChecked, greaterThan(500));
    // ignore: avoid_print
    print("V3.8m real-data check: $rowsChecked rows in ${tables.length} tables kept");

    // Spot checks through the app's own readers.
    expect(await db.select(db.localLists).get(), hasLength(5));
    final items = await db.select(db.localListItems).get();
    expect(items, hasLength(180));
    expect(items.where((i) => i.isCompleted), hasLength(60));
    expect(items.map((i) => i.estimateMinutes).toSet(), {null});
    expect(await db.select(db.localCalendarEvents).get(), hasLength(60));
    expect(await db.select(db.localRoutineEvents).get(), hasLength(4));
    expect(await db.select(db.localExpenses).get(), hasLength(120));

    // A habit's v2 streak reads the same after the upgrade.
    final habit = await (db.select(db.localHabits)..where((h) => h.id.equals('h_daily'))).getSingle();
    final checkins = await (db.select(db.localHabitCheckins)..where((c) => c.habitId.equals('h_daily'))).get();
    final streak = HabitStreakCalculator.calculate(
      habit: habit,
      checkins: checkins,
      referenceDate: DateTime(2026, 10, 21, 12),
    );
    expect(streak.currentStreak, greaterThan(0));

    // The new v21 tables start empty except the default folders.
    for (final t in ['local_mood_entries', 'local_good_things', 'local_mood_attachments', 'local_papers', 'local_paper_versions', 'local_paper_files']) {
      expect((await db.customSelect('SELECT COUNT(*) AS n FROM "$t";').getSingle()).read<int>('n'), 0, reason: t);
    }
    expect(await db.select(db.localDocFolders).get(), hasLength(8));
  });
}
