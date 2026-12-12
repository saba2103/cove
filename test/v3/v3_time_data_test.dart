import 'dart:convert';
import 'dart:io';

import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/habits/habit_streak_calculator.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/time/habit_maths.dart';
import 'package:cove/v3/time/time_data.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';

const String _home = 'home_1';
const String _you = 'user_saba';
const String _ancy = 'user_ancy';

/// Added in v21 (`V3.8a`); absent from the simulated v19 build.
const List<String> _v21Tables = <String>[
  'local_mood_entries',
  'local_good_things',
  'local_mood_attachments',
  'local_doc_folders',
  'local_papers',
  'local_paper_versions',
  'local_paper_files',
];

const List<String> _v20Tables = <String>[
  'local_time_asks',
  'local_routine_ticks',
  'local_routine_skips',
  'local_routine_owner_overrides',
  'local_habit_rest_days',
];

const Map<String, Set<String>> _v20Columns = <String, Set<String>>{
  'local_calendar_events': {'is_big_day', 'reminder_minutes', 'days_json'},
  'local_routine_events': {
    'frequency',
    'day_of_month',
    'reminder_minutes',
    'reminder_both',
    'show_on_calendar',
    'is_active',
  },
  'local_habits': {
    'when_kind',
    'when_minutes',
    'reminder_minutes',
    'with_both',
    'custom_days_json',
    'started_on',
    'paused_until',
    'stopped_at',
  },
  'local_subscriptions': {'time_bought_minutes_per_month'},
};

const List<String> _v2Tables = <String>[
  'local_homes',
  'local_calendar_events',
  'local_routines',
  'local_routine_events',
  'local_habits',
  'local_habit_checkins',
  'local_subscriptions',
];

int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

/// Real v2 shapes: plans with every v2 recurrence and owner, routines with 7,
/// several, one and no days, habits with every v2 cadence (including a
/// private one), check-ins and an `ack:` row, and a bill.
void _seedV2Rows(dynamic raw) {
  final created = _sec(DateTime(2026, 3, 14, 23, 30));
  void ins(String sql, List<Object?> args) => raw.execute(sql, args);

  ins(
    'INSERT INTO local_homes (id, name, created_at, created_by) VALUES (?, ?, ?, ?)',
    [_home, 'Our Cove', created, _you],
  );
  final plans = <List<Object?>>[
    ['p1', 'Dinner out', null, 'both'],
    ['p2', 'Gym class', 'weekly', _you],
    ['p3', 'Anniversary', 'yearly', 'both'],
    ['p4', 'Standup', 'daily', _ancy],
    ['p5', 'Rent', 'monthly', _you],
  ];
  for (final p in plans) {
    ins(
      'INSERT INTO local_calendar_events (id, home_id, title, start_time, end_time, '
      'created_at, created_by, recurrence, owner) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        p[0],
        _home,
        p[1],
        _sec(DateTime(2026, 10, 20, 19)),
        _sec(DateTime(2026, 10, 20, 20)),
        created,
        _you,
        p[2],
        p[3],
      ],
    );
  }
  final routines = <List<Object?>>[
    ['r_daily', '[1,2,3,4,5,6,7]'],
    ['r_some', '[1,3,5]'],
    ['r_one', '[6]'],
    ['r_none', '[]'],
  ];
  for (final r in routines) {
    ins(
      'INSERT INTO local_routines (id, home_id, name, days_json, created_at) VALUES (?, ?, ?, ?, ?)',
      [r[0], _home, r[0], r[1], created],
    );
  }
  final events = <List<Object?>>[
    ['e_daily', 'r_daily', 'both'],
    ['e_daily_2', 'r_daily', _you],
    ['e_some', 'r_some', _ancy],
    ['e_one', 'r_one', _you],
    ['e_none', 'r_none', 'both'],
    ['e_orphan', 'r_missing', 'both'],
  ];
  for (final e in events) {
    ins(
      'INSERT INTO local_routine_events (id, routine_id, home_id, title, start_minutes, '
      'end_minutes, created_at, owner) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [e[0], e[1], _home, e[0], 1200, 1230, created, e[2]],
    );
  }
  final habits = <List<Object?>>[
    ['h_daily', 'daily@07:00', 7],
    ['h_weekly', 'weekly:6', 1],
    ['h_custom', 'custom:1,3,5@08:00', 3],
    ['h_private', 'daily', -7],
  ];
  for (final h in habits) {
    ins(
      'INSERT INTO local_habits (id, home_id, name, cadence, target_days_per_week, '
      'created_at, created_by) VALUES (?, ?, ?, ?, ?, ?, ?)',
      [h[0], _home, h[0], h[1], h[2], created, _you],
    );
  }
  ins(
    'INSERT INTO local_habit_checkins (id, home_id, habit_id, checkin_date, member_id, created_at) '
    'VALUES (?, ?, ?, ?, ?, ?)',
    ['h_daily-2026-10-20-$_you', _home, 'h_daily', '2026-10-20', _you, created],
  );
  ins(
    'INSERT INTO local_habit_checkins (id, home_id, habit_id, checkin_date, member_id, created_at) '
    'VALUES (?, ?, ?, ?, ?, ?)',
    [
      'h_daily-2026-10-20-$_you-ack-$_ancy',
      _home,
      'h_daily',
      '2026-10-20',
      'ack:$_ancy',
      created,
    ],
  );
  ins(
    'INSERT INTO local_subscriptions (id, home_id, name, amount, next_billing_date, created_at) '
    'VALUES (?, ?, ?, ?, ?, ?)',
    ['u9', _home, 'Cook', 7500.0, _sec(DateTime(2026, 11, 7)), created],
  );
}

Future<Map<String, List<Map<String, Object?>>>> _dump(
  GeneratedDatabase db,
  Iterable<String> tables, {
  bool withV20Columns = true,
}) async {
  final out = <String, List<Map<String, Object?>>>{};
  for (final t in tables) {
    final hasId = db.allTables.isEmpty ||
        db.allTables
            .firstWhere((x) => x.actualTableName == t)
            .$columns
            .any((c) => c.name == 'id');
    final rows = await db
        .customSelect('SELECT * FROM "$t" ORDER BY ${hasId ? 'id' : 'rowid'};')
        .get();
    final hidden = withV20Columns ? const <String>{} : (_v20Columns[t] ?? {});
    out[t] = rows
        .map(
          (r) => Map<String, Object?>.from(r.data)
            ..removeWhere((k, _) => hidden.contains(k)),
        )
        .toList();
  }
  return out;
}

Future<Map<String, List<Map<String, Object?>>>> _dumpAll(AppDatabase db) =>
    _dump(db, db.allTables.map((t) => t.actualTableName));

Future<void> _expectV20Values(AppDatabase db) async {
  final events = {
    for (final e in await db.select(db.localRoutineEvents).get()) e.id: e,
  };
  expect(events['e_daily']!.frequency, 'daily');
  expect(events['e_daily_2']!.frequency, 'daily');
  expect(events['e_some']!.frequency, 'days');
  expect(events['e_one']!.frequency, 'weekly');
  expect(events['e_none']!.frequency, 'days');
  expect(events['e_orphan']!.frequency, 'days');
  for (final e in events.values) {
    expect(e.showOnCalendar, isTrue);
    expect(e.isActive, isTrue);
    expect(e.reminderBoth, isFalse);
    expect(e.dayOfMonth, isNull);
    expect(e.reminderMinutes, isNull);
  }
  for (final h in await db.select(db.localHabits).get()) {
    expect(h.startedOn, formatTimeDateKey(h.createdAt.toLocal()));
    expect(h.whenKind, 'anytime');
    expect(h.withBoth, isFalse);
    expect(h.whenMinutes, isNull);
    expect(h.reminderMinutes, isNull);
    expect(h.pausedUntil, isNull);
    expect(h.stoppedAt, isNull);
  }
  for (final p in await db.select(db.localCalendarEvents).get()) {
    expect(p.isBigDay, isFalse);
    expect(p.reminderMinutes, isNull);
    expect(p.daysJson, isNull);
  }
  final bill = await db.getSubscriptionById('u9');
  expect(bill!.timeBoughtMinutesPerMonth, isNull);
  for (final t in _v20Tables) {
    final rows = await db.customSelect('SELECT * FROM "$t";').get();
    expect(rows, isEmpty, reason: t);
  }
}

class _Phone {
  final AppDatabase db;
  final LocalStateStoreImpl store;
  final SyncEngineImpl engine;
  _Phone(this.db, this.store, this.engine);

  Future<void> send(String type, Map<String, dynamic> payload) =>
      engine.dispatchLocalEvent(eventType: type, payload: payload, homeId: _home);
}

Future<_Phone> _phone({
  required String userId,
  required HomeKeyStore keys,
  required SodiumCryptoService crypto,
}) async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.into(db.localHomes).insert(
        LocalHomesCompanion.insert(
          id: _home,
          name: 'Our Cove',
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: _you,
        ),
      );
  final store = LocalStateStoreImpl(db);
  final engine = SyncEngineImpl(
    eventStore: EventStoreImpl(db: db, cryptoService: crypto),
    localStateStore: store,
    encryptionService: crypto,
    keyStore: keys,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => _home,
  );
  return _Phone(db, store, engine);
}

/// Relays phone [from]'s outbox (encrypted, as the relay carries it) to [to],
/// skipping events already relayed.
Future<void> _relay(
  _Phone from,
  _Phone to,
  SodiumCryptoService crypto,
  Uint8List key,
  Set<String> done,
) async {
  final outbox = await (from.db.select(from.db.localOutboxEvents)
        ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
      .get();
  for (final row in outbox) {
    if (!done.add(row.id)) continue;
    final plain = await crypto.decrypt(
      payload: crypto.deserializeFromTransportString(row.encryptedPayload),
      homeKey: key,
    );
    await to.store.applyEvent(
      eventId: row.id,
      homeId: row.homeId,
      eventType: row.eventType,
      payload: jsonDecode(plain) as Map<String, dynamic>,
      timestamp: row.createdAt,
      authorId: row.actorId,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  final verifier = SchemaVerifier(GeneratedHelper());

  group('V3.7a schema v20 migration', () {
    test('schema is v20 with 39 tables and a v20 snapshot', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      expect(db.schemaVersion, AppDatabase.currentSchemaVersion);
      expect(db.allTables.length, 48,
          reason: 'v21 added 7 tables (V3.8a), v23 one (V3.18b), v24 one (V3.20g)');
      expect(File('drift_schemas/drift_schema_v20.json').existsSync(), isTrue);
      expect(GeneratedHelper.versions, contains(20));
    });

    for (var from = 12; from <= 19; from++) {
      test('SchemaVerifier validates v$from -> v20', () async {
        final db = AppDatabase(await verifier.startAt(from));
        addTearDown(db.close);
        await verifier.migrateAndValidate(
          db,
          AppDatabase.currentSchemaVersion,
          options: const ValidationOptions(validateDropped: true),
        );
      });

      test(
          'v$from database with real v2 plans, routines and habits -> v20 keeps every row, '
          'runs both back-fills, and a second run of the v20 step changes nothing',
          () async {
        final tempDir = await Directory.systemTemp.createTemp('cove_v20_');
        addTearDown(() => tempDir.delete(recursive: true));
        final file = File('${tempDir.path}/cove_db.sqlite');

        final schema = await verifier.schemaAt(from);
        _seedV2Rows(schema.rawDatabase);
        final before = <String, List<Map<String, Object?>>>{};
        for (final t in _v2Tables) {
          final rows = schema.rawDatabase
              .select('SELECT * FROM "$t" ORDER BY id;') as Iterable;
          before[t] = [
            for (final r in rows) Map<String, Object?>.from(r as Map),
          ];
        }
        schema.rawDatabase.execute("VACUUM INTO '${file.path}';");
        schema.rawDatabase.close();

        final db = AppDatabase(NativeDatabase(file));
        final version =
            await db.customSelect('PRAGMA user_version;').getSingle();
        expect(version.read<int>('user_version'), 24);
        final after = await _dump(db, _v2Tables);
        for (final t in _v2Tables) {
          expect(after[t], hasLength(before[t]!.length), reason: t);
          for (var i = 0; i < before[t]!.length; i++) {
            final kept = {
              for (final k in before[t]![i].keys) k: after[t]![i][k],
            };
            expect(kept, equals(before[t]![i]), reason: '$t row $i');
          }
        }
        expect(after['local_habit_checkins'], hasLength(2));
        expect(
          after['local_habit_checkins']!.map((r) => r['member_id']),
          contains('ack:$_ancy'),
        );
        await _expectV20Values(db);
        final firstRun = await _dumpAll(db);
        await db.customStatement('PRAGMA user_version = 19;');
        await db.close();

        // Run the v20 step again on the already-migrated file.
        final again = AppDatabase(NativeDatabase(file));
        addTearDown(again.close);
        expect(
          (await again.customSelect('PRAGMA user_version;').getSingle())
              .read<int>('user_version'),
          24,
        );
        expect(await _dumpAll(again), equals(firstRun));
      });
    }
  });

  group('V3.7a back-fills', () {
    test('routine frequency from days: 7 daily, one weekly, else days', () {
      expect(routineFrequencyFromDaysJson('[1,2,3,4,5,6,7]'), 'daily');
      expect(routineFrequencyFromDaysJson('[7,6,5,4,3,2,1,1]'), 'daily');
      expect(routineFrequencyFromDaysJson('[6]'), 'weekly');
      expect(routineFrequencyFromDaysJson('[1,3,5]'), 'days');
      expect(routineFrequencyFromDaysJson('[]'), 'days');
      expect(routineFrequencyFromDaysJson('not json'), 'days');
      expect(routineFrequencyFromDaysJson(null), 'days');
    });

    test('both back-fills are idempotent and never overwrite a set value',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final created = DateTime(2026, 3, 14, 23, 30);
      await db.into(db.localRoutines).insert(
            LocalRoutinesCompanion.insert(
              id: 'r1',
              homeId: _home,
              name: 'r1',
              daysJson: '[1,2,3,4,5,6,7]',
              createdAt: created,
            ),
          );
      for (final id in ['e_null', 'e_set']) {
        await db.into(db.localRoutineEvents).insert(
              LocalRoutineEventsCompanion.insert(
                id: id,
                routineId: 'r1',
                homeId: _home,
                title: id,
                startMinutes: 60,
                endMinutes: 90,
                createdAt: created,
                frequency: Value(id == 'e_set' ? 'monthly' : null),
              ),
            );
      }
      for (final id in ['h_null', 'h_set']) {
        await db.into(db.localHabits).insert(
              LocalHabitsCompanion.insert(
                id: id,
                homeId: _home,
                name: id,
                createdAt: created,
                createdBy: _you,
                startedOn: Value(id == 'h_set' ? '2026-01-01' : null),
              ),
            );
      }

      expect(await db.backfillRoutineFrequenciesV20(), 1);
      expect(await db.backfillHabitStartedOnV20(), 1);
      expect(await db.backfillRoutineFrequenciesV20(), 0);
      expect(await db.backfillHabitStartedOnV20(), 0);

      final events = {
        for (final e in await db.select(db.localRoutineEvents).get())
          e.id: e.frequency,
      };
      expect(events, {'e_null': 'daily', 'e_set': 'monthly'});
      final habits = {
        for (final h in await db.select(db.localHabits).get()) h.id: h.startedOn,
      };
      expect(habits, {'h_null': '2026-03-14', 'h_set': '2026-01-01'});
    });
  });

  group('V3.7a outbox and applied-event round trips', () {
    late SodiumCryptoService crypto;
    late Uint8List key;
    late _Phone saba;
    late _Phone ancy;
    final relayed = <String>{};

    setUp(() async {
      relayed.clear();
      crypto = SodiumCryptoService();
      key = crypto.generateHomeKey();
      final keysSaba = HomeKeyStore();
      await keysSaba.saveKey(_home, key);
      saba = await _phone(userId: _you, keys: keysSaba, crypto: crypto);
      ancy = await _phone(userId: _ancy, keys: keysSaba, crypto: crypto);
    });

    tearDown(() async {
      await saba.db.close();
      await ancy.db.close();
    });

    Future<void> sync() => _relay(saba, ancy, crypto, key, relayed);

    test('every new event kind goes through the encrypted outbox', () async {
      for (final type in TimeEventTypes.all) {
        expect(type, isNot(contains(' ')));
      }
      // Ask: created, answered.
      final ask = {
        'id': 'ask_1',
        'kind': 'handover',
        'subject_id': 're_walk',
        'from_member': _you,
        'to_member': _ancy,
        'scope': 'tonight',
        'proposed_start': DateTime.utc(2026, 10, 21, 15, 30).toIso8601String(),
        'proposed_end': DateTime.utc(2026, 10, 21, 16).toIso8601String(),
        'status': 'waiting',
        'created_at': DateTime.utc(2026, 10, 21, 11).toIso8601String(),
      };
      await saba.send(TimeEventTypes.askCreated, ask);
      await sync();
      var got = await ancy.db.getTimeAskById('ask_1');
      expect(got!.status, 'waiting');
      expect(got.scope, 'tonight');
      expect(got.proposedStart?.toUtc(), DateTime.utc(2026, 10, 21, 15, 30));
      expect(got.answeredAt, isNull);

      await saba.send(TimeEventTypes.askAnswered, {
        ...ask,
        'status': 'accepted',
        'answered_at': DateTime.utc(2026, 10, 21, 11, 20).toIso8601String(),
      });
      await sync();
      got = await ancy.db.getTimeAskById('ask_1');
      expect(got!.status, 'accepted');
      expect(got.answeredAt?.toUtc(), DateTime.utc(2026, 10, 21, 11, 20));

      // An answered ask never reopens or changes.
      await saba.send(TimeEventTypes.askClosed, {...ask, 'status': 'closed'});
      await saba.send(TimeEventTypes.askCreated, ask);
      await sync();
      expect((await ancy.db.getTimeAskById('ask_1'))!.status, 'accepted');

      // A stale ask closes; then it is deleted and cannot come back.
      final stale = {...ask, 'id': 'ask_2', 'kind': 'plan', 'scope': null};
      await saba.send(TimeEventTypes.askCreated, stale);
      await saba.send(TimeEventTypes.askClosed, {...stale, 'status': 'closed'});
      await sync();
      expect((await ancy.db.getTimeAskById('ask_2'))!.status, 'closed');
      await saba.send(TimeEventTypes.askDeleted, {'id': 'ask_2'});
      await saba.send(TimeEventTypes.askCreated, stale);
      await sync();
      expect(await ancy.db.getTimeAskById('ask_2'), isNull);

      // Tick, skip, owner override, rest day: set then clear.
      final tick = {
        'routine_event_id': 're_walk',
        'date': '2026-10-21',
        'member_id': _you,
        'done_at': DateTime.utc(2026, 10, 21, 15, 35).toIso8601String(),
      };
      await saba.send(TimeEventTypes.routineTickSet, tick);
      final skip = {
        'routine_event_id': 're_dinner',
        'date': '2026-10-21',
        'skipped_by': _you,
        'skipped_at': DateTime.utc(2026, 10, 21, 11).toIso8601String(),
      };
      await saba.send(TimeEventTypes.routineSkipSet, skip);
      final override = {
        'routine_event_id': 're_walk',
        'date': '2026-10-21',
        'member_id': _ancy,
        'set_at': DateTime.utc(2026, 10, 21, 11, 20).toIso8601String(),
      };
      await saba.send(TimeEventTypes.routineOwnerOverrideSet, override);
      final rest = {
        'habit_id': 'h_read',
        'member_id': _you,
        'date': '2026-10-08',
        'used_at': DateTime.utc(2026, 10, 8, 18, 35).toIso8601String(),
      };
      await saba.send(TimeEventTypes.habitRestDayUsed, rest);
      await sync();

      for (final db in [saba.db, ancy.db]) {
        final ticks = await db.getRoutineTicks(_home);
        expect(ticks.single.memberId, _you);
        expect(ticks.single.doneAt.toUtc(), DateTime.utc(2026, 10, 21, 15, 35));
        expect((await db.getRoutineSkips(_home)).single.routineEventId,
            're_dinner');
        expect((await db.getRoutineOwnerOverrides(_home)).single.memberId,
            _ancy);
        final restDays = await db.getHabitRestDays(_home);
        expect(restDays.single.habitId, 'h_read');
        expect(restDays.single.date, '2026-10-08');
      }

      await saba.send(TimeEventTypes.routineTickCleared, tick);
      await saba.send(TimeEventTypes.routineSkipCleared, skip);
      await saba.send(TimeEventTypes.routineOwnerOverrideCleared, override);
      await saba.send(TimeEventTypes.habitRestDayCleared, rest);
      await sync();
      for (final db in [saba.db, ancy.db]) {
        expect(await db.getRoutineTicks(_home), isEmpty);
        expect(await db.getRoutineSkips(_home), isEmpty);
        expect(await db.getRoutineOwnerOverrides(_home), isEmpty);
        expect(await db.getHabitRestDays(_home), isEmpty);
      }

      // An old tick replayed after the clear stays cleared.
      await saba.send(TimeEventTypes.routineTickSet, tick);
      await sync();
      expect(await ancy.db.getRoutineTicks(_home), isEmpty);

      // Every event above is in the outbox, encrypted, and none recorded
      // activity rows (all silent).
      final outbox = await saba.db.select(saba.db.localOutboxEvents).get();
      expect(
        outbox.map((e) => e.eventType).toSet(),
        containsAll(TimeEventTypes.all),
      );
      for (final row in outbox) {
        expect(row.encryptedPayload, isNot(contains('re_walk')));
      }
      expect(await ancy.db.select(ancy.db.localActivityEvents).get(), isEmpty);
    });

    test('a newer clear wins over an older set, and a tick on a deleted routine is ignored',
        () async {
      final db = ancy.db;
      Future<void> apply(String type, Map<String, dynamic> p, DateTime at) =>
          ancy.store.applyEvent(
            homeId: _home,
            eventType: type,
            payload: p,
            timestamp: at,
            authorId: _you,
          );
      final t1 = DateTime.utc(2026, 10, 21, 10);
      final t2 = DateTime.utc(2026, 10, 21, 11);
      final tick = {
        'routine_event_id': 'e1',
        'date': '2026-10-21',
        'member_id': _you,
      };
      await apply(TimeEventTypes.routineTickSet, {...tick, 'done_at': t2.toIso8601String()}, t2);
      await apply(TimeEventTypes.routineTickCleared, tick, t1);
      expect(await db.getRoutineTicks(_home), hasLength(1), reason: 'older clear loses');
      await apply(TimeEventTypes.routineTickCleared, tick, t2);
      expect(await db.getRoutineTicks(_home), isEmpty);
      await apply(TimeEventTypes.routineTickSet, {...tick, 'done_at': t2.toIso8601String()}, t2);
      expect(await db.getRoutineTicks(_home), hasLength(1),
          reason: 'same second: the later arrival wins');

      await apply('routine_event_deleted', {'id': 'e1'}, t2);
      expect(await db.getRoutineTicks(_home), isEmpty, reason: 'deleted with its routine');
      await apply(TimeEventTypes.routineSkipSet, {
        'routine_event_id': 'e1',
        'date': '2026-10-22',
        'skipped_at': DateTime.utc(2026, 10, 22).toIso8601String(),
      }, DateTime.utc(2026, 10, 22));
      expect(await db.getRoutineSkips(_home), isEmpty);

      // Bad values are ignored.
      await apply(TimeEventTypes.askCreated, {
        'id': 'bad',
        'kind': 'something',
        'subject_id': 'x',
        'from_member': _you,
        'to_member': _ancy,
      }, t1);
      await apply(TimeEventTypes.routineTickSet, {
        'routine_event_id': 'e2',
        'date': '21 Oct',
      }, t1);
      expect(await db.getTimeAskById('bad'), isNull);
      expect(await db.getRoutineTicks(_home), isEmpty);
    });

    test('v20 fields travel on plans, routines, habits and bills; a v2 event without them keeps them',
        () async {
      await saba.send('calendar_event_added', {
        'id': 'plan_1',
        'title': "Riya's birthday",
        'start_time': DateTime(2026, 10, 23).toIso8601String(),
        'end_time': DateTime(2026, 10, 23, 23, 59).toIso8601String(),
        'is_all_day': true,
        'recurrence': 'weekly',
        'owner': 'both',
        TimePayloadKeys.isBigDay: true,
        TimePayloadKeys.planReminderMinutes: 30,
        TimePayloadKeys.planDaysJson: '[5,1,3,3]',
      });
      await saba.send('routine_created', {
        'id': 'r1',
        'name': 'Gas',
        'days_json': '[]',
      });
      await saba.send('routine_event_created', {
        'id': 'e1',
        'routine_id': 'r1',
        'title': 'Book the gas cylinder',
        'start_minutes': 600,
        'end_minutes': 605,
        'owner': _you,
        TimePayloadKeys.frequency: 'monthly',
        TimePayloadKeys.dayOfMonth: 1,
        TimePayloadKeys.routineReminderMinutes: 10,
        TimePayloadKeys.reminderBoth: true,
        TimePayloadKeys.showOnCalendar: false,
        TimePayloadKeys.isActive: true,
      });
      await saba.send('habit_created', {
        'id': 'h1',
        'name': 'Stretch',
        'cadence': 'custom:1,3,5@07:00',
        'target_days_per_week': 3,
        TimePayloadKeys.whenKind: 'morning',
        TimePayloadKeys.whenMinutes: 420,
        TimePayloadKeys.habitReminderMinutes: 0,
        TimePayloadKeys.withBoth: true,
        TimePayloadKeys.customDaysJson: '[1,3,5]',
        TimePayloadKeys.startedOn: '2026-10-23',
        TimePayloadKeys.pausedUntil: '2026-11-01',
      });
      await saba.send('subscription_added', {
        'id': 'u9',
        'name': 'Cook',
        'amount': 7500,
        'kind': 'bill',
        'next_billing_date': DateTime(2026, 11, 7).toIso8601String(),
        TimePayloadKeys.timeBoughtMinutesPerMonth: 1320,
      });
      await sync();

      for (final db in [saba.db, ancy.db]) {
        final plan = (await db.select(db.localCalendarEvents).get()).single;
        expect(plan.isBigDay, isTrue);
        expect(plan.reminderMinutes, 30);
        expect(plan.daysJson, '[1,3,5]');
        final r = (await db.select(db.localRoutineEvents).get()).single;
        expect(r.frequency, 'monthly');
        expect(r.dayOfMonth, 1);
        expect(r.reminderMinutes, 10);
        expect(r.reminderBoth, isTrue);
        expect(r.showOnCalendar, isFalse);
        final h = (await db.select(db.localHabits).get()).single;
        expect(h.whenKind, 'morning');
        expect(h.whenMinutes, 420);
        expect(h.reminderMinutes, 0);
        expect(h.withBoth, isTrue);
        expect(h.customDaysJson, '[1,3,5]');
        expect(h.startedOn, '2026-10-23');
        expect(h.pausedUntil, '2026-11-01');
        expect((await db.getSubscriptionById('u9'))!.timeBoughtMinutesPerMonth,
            1320);
      }

      // A v2 phone edits each record without the v20 keys: they are kept.
      await saba.send('calendar_event_updated', {
        'id': 'plan_1',
        'title': "Riya's birthday party",
        'start_time': DateTime(2026, 10, 23).toIso8601String(),
        'end_time': DateTime(2026, 10, 23, 23, 59).toIso8601String(),
      });
      await saba.send('routine_event_updated', {
        'id': 'e1',
        'routine_id': 'r1',
        'title': 'Book the gas',
        'start_minutes': 600,
        'end_minutes': 610,
      });
      await saba.send('habit_updated', {'id': 'h1', 'name': 'Stretch more'});
      await saba.send('subscription_updated', {
        'id': 'u9',
        'name': 'Cook',
        'amount': 8000,
      });
      // And a v3 edit clears a reminder with an explicit null.
      await saba.send('habit_updated', {
        'id': 'h1',
        TimePayloadKeys.habitReminderMinutes: null,
      });
      await sync();
      for (final db in [saba.db, ancy.db]) {
        final plan = (await db.select(db.localCalendarEvents).get()).single;
        expect(plan.title, "Riya's birthday party");
        expect(plan.isBigDay, isTrue);
        expect(plan.daysJson, '[1,3,5]');
        final r = (await db.select(db.localRoutineEvents).get()).single;
        expect(r.endMinutes, 610);
        expect(r.frequency, 'monthly');
        expect(r.showOnCalendar, isFalse);
        final h = (await db.select(db.localHabits).get()).single;
        expect(h.name, 'Stretch more');
        expect(h.whenKind, 'morning');
        expect(h.reminderMinutes, isNull);
        final bill = await db.getSubscriptionById('u9');
        expect(bill!.amount, 8000);
        expect(bill.timeBoughtMinutesPerMonth, 1320);
      }
    });

    test('a routine or habit a v2 phone adds after the upgrade gets the back-fill values',
        () async {
      await saba.send('routine_created', {
        'id': 'r7',
        'name': 'Every day',
        'days_json': '[1,2,3,4,5,6,7]',
      });
      await saba.send('routine_event_created', {
        'id': 'e7',
        'routine_id': 'r7',
        'title': 'Coffee',
        'start_minutes': 360,
        'end_minutes': 390,
      });
      await saba.send('habit_created', {'id': 'h7', 'name': 'Walk'});
      await sync();
      for (final db in [saba.db, ancy.db]) {
        final e = (await db.select(db.localRoutineEvents).get()).single;
        expect(e.frequency, 'daily');
        expect(e.showOnCalendar, isTrue);
        final h = (await db.select(db.localHabits).get()).single;
        expect(h.startedOn, formatTimeDateKey(h.createdAt.toLocal()));
      }
    });

    test('a v19 phone that ignored the time events catches up once after upgrading',
        () async {
      await saba.send('habit_created', {
        'id': 'h1',
        'name': 'Gym',
        TimePayloadKeys.whenKind: 'evening',
      });
      await saba.send(TimeEventTypes.habitRestDayUsed, {
        'member_id': _you,
        'date': '2026-10-08',
      });
      await saba.send(TimeEventTypes.askCreated, {
        'id': 'ask_9',
        'kind': 'plan',
        'subject_id': 'plan_1',
        'from_member': _you,
        'to_member': _ancy,
        'status': 'waiting',
      });

      // What a v19 phone kept: the habit without its v20 keys, nothing else.
      final outbox = await (saba.db.select(saba.db.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      final remote = <Map<String, dynamic>>[];
      for (final row in outbox) {
        final plain = jsonDecode(
          await crypto.decrypt(
            payload: crypto.deserializeFromTransportString(row.encryptedPayload),
            homeKey: key,
          ),
        ) as Map<String, dynamic>;
        if (row.eventType == 'habit_created') {
          await ancy.store.applyEvent(
            eventId: row.id,
            homeId: _home,
            eventType: row.eventType,
            payload: Map.of(plain)..remove(TimePayloadKeys.whenKind),
            timestamp: row.createdAt,
            authorId: row.actorId,
          );
        }
        remote.add({
          'id': row.id,
          'home_id': row.homeId,
          'actor_id': row.actorId,
          'event_type': row.eventType,
          'encrypted_payload': row.encryptedPayload,
          'created_at': row.createdAt.toIso8601String(),
        });
      }
      expect((await ancy.db.select(ancy.db.localHabits).get()).single.whenKind,
          'anytime');

      final keysAncy = HomeKeyStore();
      await keysAncy.saveKey(_home, key);
      final engine = SyncEngineImpl(
        eventStore: EventStoreImpl(db: ancy.db, cryptoService: crypto),
        localStateStore: ancy.store,
        encryptionService: crypto,
        keyStore: keysAncy,
        getCurrentUserId: () => _ancy,
        getActiveHomeId: () => _home,
        fetchRemoteV20TimeEvents: (_) async => remote,
      );
      expect(await engine.reconcileUnprojectedV20TimeEvents(homeId: _home), 3);
      expect(await engine.reconcileUnprojectedV20TimeEvents(homeId: _home), 0,
          reason: 'runs once');

      expect((await ancy.db.select(ancy.db.localHabits).get()).single.whenKind,
          'evening');
      expect(await ancy.db.getHabitRestDays(_home), hasLength(1));
      expect((await ancy.db.getTimeAskById('ask_9'))!.status, 'waiting');
    });
  });

  group('V3.7a backup', () {
    test('every new table and column survives backup and restore; a v20 backup is refused by a v19 build',
        () async {
      final source = AppDatabase(NativeDatabase.memory());
      addTearDown(source.close);
      await source.into(source.localHomes).insert(
            LocalHomesCompanion.insert(
              id: V3TimeFixture.homeId,
              name: 'Our Cove',
              createdAt: DateTime.utc(2026, 1, 1),
              createdBy: V3TimeFixture.youId,
            ),
          );
      final fixture = V3TimeFixture.today();
      await fixture.seed(source);
      final keys = HomeKeyStore();
      await keys.saveKey(V3TimeFixture.homeId, BackupCryptoKey.random());

      final payload =
          await BackupSnapshotService(db: source, keyStore: keys).export();
      expect(payload['schemaVersion'], 24);
      for (final t in _v20Tables) {
        expect((payload['tables'] as Map)[t], isNotEmpty, reason: t);
      }

      final target = AppDatabase(NativeDatabase.memory());
      addTearDown(target.close);
      await BackupSnapshotService(db: target, keyStore: HomeKeyStore())
          .restore(payload);
      expect(await _dumpAll(target), equals(await _dumpAll(source)));

      final v19 = _AppDatabaseAtV19(
        (await verifier.schemaAt(19)).newConnection(),
      );
      addTearDown(v19.close);
      await expectLater(
        BackupSnapshotService(db: v19, keyStore: HomeKeyStore())
            .restore(payload),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('a v19 backup restores on v20 with the back-fills applied', () async {
      final schema = await verifier.schemaAt(19);
      _seedV2Rows(schema.rawDatabase);
      final v19 = _AppDatabaseAtV19(schema.newConnection());
      addTearDown(v19.close);
      final keys = HomeKeyStore();
      await keys.saveKey(_home, BackupCryptoKey.random());
      final payload = await BackupSnapshotService(db: v19, keyStore: keys)
          .export();
      expect(payload['schemaVersion'], 19);

      final target = AppDatabase(NativeDatabase.memory());
      addTearDown(target.close);
      await BackupSnapshotService(db: target, keyStore: HomeKeyStore())
          .restore(payload);
      await _expectV20Values(target);
      expect(await target.select(target.localHabitCheckins).get(), hasLength(2));
    });
  });

  group('V3.7n data safety', () {
    // Wed 21 Oct 2026. A realistic v19 home: the streak table's v2 habits
    // with their check-ins. Rules decided by Saba on 4 Dec 2026.
    final today = DateTime.utc(2026, 10, 21);
    DateTime d(int m, int day) => DateTime(2026, m, day);
    List<DateTime> span(DateTime a, DateTime b, {int step = 1}) => [
          for (var x = a; !x.isAfter(b); x = DateTime(x.year, x.month, x.day + step)) x,
        ];
    // id, cadence, target, created, ticks.
    final table = <(String, String, int, DateTime, List<DateTime>)>[
      ('A_weekly6_sundays', 'weekly:6', 1, d(8, 1), span(d(8, 2), d(10, 18), step: 7)),
      ('C_custom135_everyday', 'custom:1,3,5', 3, d(10, 15), span(d(10, 15), d(10, 21))),
      ('D_plain_weekly', 'weekly', 1, d(8, 1), span(d(8, 10), d(10, 19), step: 7)),
      ('daily_everyday', 'daily@07:00', 7, d(9, 1), span(d(9, 1), d(10, 21))),
      ('daily_gap', 'daily', 7, d(9, 1), [...span(d(9, 1), d(10, 10)), ...span(d(10, 12), d(10, 20))]),
      ('weekly6_saturdays', 'weekly:6@09:00', 1, d(8, 1), span(d(8, 1), d(10, 17), step: 7)),
      ('private_daily', 'daily', -7, d(9, 20), span(d(9, 20), d(10, 21))),
    ];

    void seedTable(dynamic raw) {
      for (final (id, cadence, target, created, ticks) in table) {
        raw.execute(
          'INSERT INTO local_habits (id, home_id, name, cadence, target_days_per_week, '
          'created_at, created_by) VALUES (?, ?, ?, ?, ?, ?, ?)',
          [id, _home, id, cadence, target, _sec(DateTime(created.year, created.month, created.day, 9)), _you],
        );
        for (final t in ticks) {
          final iso = formatTimeDateKey(t);
          raw.execute(
            'INSERT INTO local_habit_checkins (id, home_id, habit_id, checkin_date, member_id, created_at) '
            'VALUES (?, ?, ?, ?, ?, ?)',
            ['$id-$iso-$_you', _home, id, iso, _you, _sec(DateTime(t.year, t.month, t.day, 8))],
          );
        }
      }
    }

    test('a realistic v19 home upgrades to v20 with every row intact and every streak the same or larger',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('cove_v37n_');
      addTearDown(() => tempDir.delete(recursive: true));
      final file = File('${tempDir.path}/cove_db.sqlite');
      final schema = await verifier.schemaAt(19);
      _seedV2Rows(schema.rawDatabase);
      seedTable(schema.rawDatabase);
      final before = <String, int>{
        for (final t in _v2Tables)
          t: (schema.rawDatabase.select('SELECT COUNT(*) AS n FROM "$t";') as dynamic)
              .first['n'] as int,
      };
      schema.rawDatabase.execute("VACUUM INTO '${file.path}';");
      schema.rawDatabase.close();

      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final after = await _dump(db, _v2Tables);
      for (final t in _v2Tables) {
        expect(after[t], hasLength(before[t]), reason: t);
      }
      final habits = {for (final h in await db.select(db.localHabits).get()) h.id: h};
      final checkins = await db.select(db.localHabitCheckins).get();
      final keeps = HabitKeeps.fromCheckins(checkins);
      final inputs = [
        for (final h in habits.values)
          if (HabitInput.fromRow(h) case final HabitInput i) i,
      ];
      final rest = resolveRestDays(habits: inputs, member: _you, keeps: keeps, today: today);
      for (final (id, _, _, _, _) in table) {
        final v2 = HabitStreakCalculator.calculate(
          habit: habits[id]!,
          checkins: checkins.where((c) => c.habitId == id).toList(),
          referenceDate: DateTime(2026, 10, 21, 12),
        );
        final v3 = habitStreak(
          habit: inputs.firstWhere((h) => h.id == id),
          member: _you,
          today: today,
          keeps: keeps,
          rest: rest,
        );
        expect(v2.currentStreak, greaterThan(0), reason: id);
        expect(v3.current, greaterThanOrEqualTo(v2.currentStreak), reason: '$id current');
        expect(v3.best, greaterThanOrEqualTo(v2.bestStreak), reason: '$id best');
      }
      // (d) rest days are derived, never written by the upgrade.
      expect(await db.getHabitRestDays(_home), isEmpty);
    });

    for (var from = 15; from <= 18; from++) {
      test('a v$from backup restores on v20 with every row and the back-fills', () async {
        final schema = await verifier.schemaAt(from);
        _seedV2Rows(schema.rawDatabase);
        seedTable(schema.rawDatabase);
        final raw = schema.rawDatabase as dynamic;
        final names = [
          for (final r in raw.select("SELECT name FROM sqlite_master WHERE type = 'table' "
              "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%';") as Iterable)
            (r as Map)['name'] as String,
        ];
        final tables = <String, dynamic>{
          for (final n in names)
            n: [
              for (final r in raw.select('SELECT * FROM "$n";') as Iterable)
                Map<String, Object?>.from(r as Map),
            ],
        };
        final payload = {'payloadVersion': 1, 'schemaVersion': from, 'tables': tables};
        schema.rawDatabase.close();
        expect(names, isNot(contains('local_time_asks')));

        final target = AppDatabase(NativeDatabase.memory());
        addTearDown(target.close);
        await BackupSnapshotService(db: target, keyStore: HomeKeyStore()).restore(payload);
        for (final t in _v2Tables) {
          expect(
            await target.customSelect('SELECT * FROM "$t";').get(),
            hasLength((tables[t] as List).length),
            reason: 'v$from $t',
          );
        }
        final routineEvents = {
          for (final e in await target.select(target.localRoutineEvents).get()) e.id: e,
        };
        expect(routineEvents['e_daily']!.frequency, 'daily');
        expect(routineEvents['e_one']!.frequency, 'weekly');
        for (final h in await target.select(target.localHabits).get()) {
          expect(h.startedOn, isNotNull, reason: h.id);
        }
        for (final t in _v20Tables) {
          expect(await target.customSelect('SELECT * FROM "$t";').get(), isEmpty, reason: t);
        }
      });
    }

    test('two phones syncing plans, asks, ticks, rest days and a handed-over routine end the same',
        () async {
      final crypto = SodiumCryptoService();
      final key = crypto.generateHomeKey();
      final keys = HomeKeyStore();
      await keys.saveKey(_home, key);
      final saba = await _phone(userId: _you, keys: keys, crypto: crypto);
      final ancy = await _phone(userId: _ancy, keys: keys, crypto: crypto);
      addTearDown(saba.db.close);
      addTearDown(ancy.db.close);
      final toAncy = <String>{};
      final toSaba = <String>{};
      Future<void> sync() async {
        await _relay(saba, ancy, crypto, key, toAncy);
        await _relay(ancy, saba, crypto, key, toSaba);
      }

      // Plans from each phone, one a big day.
      await saba.send('calendar_event_added', {
        'id': 'plan_dinner',
        'title': 'Dinner for both',
        'start_time': DateTime(2026, 10, 23, 20).toIso8601String(),
        'end_time': DateTime(2026, 10, 23, 22).toIso8601String(),
        'owner': 'both',
      });
      await ancy.send('calendar_event_added', {
        'id': 'plan_team',
        'title': 'Team dinner',
        'start_time': DateTime(2026, 10, 23, 19, 30).toIso8601String(),
        'end_time': DateTime(2026, 10, 23, 22).toIso8601String(),
        'owner': _ancy,
        TimePayloadKeys.isBigDay: true,
      });
      // A routine of Saba's and a habit each.
      await saba.send('routine_created', {'id': 'r_walk', 'name': 'Evening walk', 'days_json': '[]'});
      await saba.send('routine_event_created', {
        'id': 're_walk',
        'routine_id': 'r_walk',
        'title': 'Evening walk',
        'start_minutes': 1260,
        'end_minutes': 1290,
        'owner': _you,
        TimePayloadKeys.frequency: 'daily',
      });
      await saba.send('routine_event_created', {
        'id': 're_bins',
        'routine_id': 'r_walk',
        'title': 'Bins out',
        'start_minutes': 1320,
        'end_minutes': 1325,
        'owner': _you,
        TimePayloadKeys.frequency: 'daily',
      });
      await saba.send('habit_created', {
        'id': 'h_walk',
        'name': 'Morning walk',
        'cadence': 'daily',
        'target_days_per_week': 7,
        TimePayloadKeys.withBoth: true,
        TimePayloadKeys.startedOn: '2026-10-01',
      });
      await sync();

      // An ask from Saba, answered on Ancy's phone.
      final ask = {
        'id': 'ask_dinner',
        'kind': 'plan',
        'subject_id': 'plan_dinner',
        'from_member': _you,
        'to_member': _ancy,
        'status': 'waiting',
        'created_at': DateTime.utc(2026, 10, 21, 11).toIso8601String(),
      };
      await saba.send(TimeEventTypes.askCreated, ask);
      await sync();
      await ancy.send(TimeEventTypes.askAnswered, {
        ...ask,
        'status': 'accepted',
        'answered_at': DateTime.utc(2026, 10, 21, 11, 20).toIso8601String(),
      });

      // Hand-overs: Bins from now on (owner changes), the walk just tonight.
      final handover = {
        'id': 'ask_bins',
        'kind': 'handover',
        'subject_id': 're_bins',
        'from_member': _you,
        'to_member': _ancy,
        'scope': 'fromNowOn',
        'status': 'waiting',
        'created_at': DateTime.utc(2026, 10, 21, 12).toIso8601String(),
      };
      await saba.send(TimeEventTypes.askCreated, handover);
      await sync();
      await ancy.send(TimeEventTypes.askAnswered, {
        ...handover,
        'status': 'accepted',
        'answered_at': DateTime.utc(2026, 10, 21, 12, 5).toIso8601String(),
      });
      await ancy.send('routine_event_updated', {
        'id': 're_bins',
        'routine_id': 'r_walk',
        'title': 'Bins out',
        'start_minutes': 1320,
        'end_minutes': 1325,
        'owner': _ancy,
      });
      await saba.send(TimeEventTypes.routineOwnerOverrideSet, {
        'routine_event_id': 're_walk',
        'date': '2026-10-21',
        'member_id': _ancy,
        'set_at': DateTime.utc(2026, 10, 21, 12, 10).toIso8601String(),
      });

      // Ticks on both phones, habit check-ins by both, a rest day.
      await ancy.send(TimeEventTypes.routineTickSet, {
        'routine_event_id': 're_walk',
        'date': '2026-10-21',
        'member_id': _ancy,
        'done_at': DateTime.utc(2026, 10, 21, 15, 35).toIso8601String(),
      });
      await saba.send(TimeEventTypes.routineSkipSet, {
        'routine_event_id': 're_bins',
        'date': '2026-10-20',
        'skipped_by': _you,
        'skipped_at': DateTime.utc(2026, 10, 20, 11).toIso8601String(),
      });
      for (final p in [saba, ancy]) {
        await p.send('habit_checkin_toggled', {'habit_id': 'h_walk', 'checkin_date': '2026-10-21', 'checked': true});
      }
      await ancy.send(TimeEventTypes.habitRestDayUsed, {
        'habit_id': 'h_walk',
        'member_id': _ancy,
        'date': '2026-10-08',
        'used_at': DateTime.utc(2026, 10, 8, 18, 35).toIso8601String(),
      });
      await sync();
      await sync();

      const synced = <String>[
        'local_calendar_events',
        'local_routines',
        'local_routine_events',
        'local_habits',
        'local_habit_checkins',
        ..._v20Tables,
      ];
      final a = await _dump(saba.db, synced);
      final b = await _dump(ancy.db, synced);
      for (final t in synced) {
        expect(b[t], equals(a[t]), reason: t);
      }
      expect(a['local_calendar_events'], hasLength(2));
      expect((await saba.db.getTimeAskById('ask_dinner'))!.status, 'accepted');
      expect((await saba.db.getTimeAskById('ask_bins'))!.status, 'accepted');
      final bins = (await saba.db.select(saba.db.localRoutineEvents).get())
          .firstWhere((e) => e.id == 're_bins');
      expect(bins.owner, _ancy);
      expect((await saba.db.getRoutineOwnerOverrides(_home)).single.memberId, _ancy);
      expect((await saba.db.getRoutineTicks(_home)).single.memberId, _ancy);
      expect((await saba.db.getRoutineSkips(_home)).single.routineEventId, 're_bins');
      expect(
        (await saba.db.select(saba.db.localHabitCheckins).get()).map((c) => c.memberId).toSet(),
        {_you, _ancy},
      );
      expect((await saba.db.getHabitRestDays(_home)).single.memberId, _ancy);
    });
  });

  group('V3.7a fixture', () {
    test('covers every frequency, habit kind, ask state, a rest day and time bought',
        () {
      final f = V3TimeFixture.today();
      expect(
        f.routineEvents.map((e) => e.frequency).toSet(),
        TimeValues.routineFrequencies,
      );
      expect(f.routineEvents, hasLength(11));
      expect(f.routineEvents.where((e) => e.owner == 'both'), hasLength(3));
      expect(f.routineEvents.where((e) => e.owner == V3TimeFixture.youId),
          hasLength(4));
      expect(f.routineEvents.where((e) => e.owner == V3TimeFixture.ancyId),
          hasLength(4));
      for (final e in f.routineEvents) {
        expect(
          routineFrequencyFromDaysJson(
            f.routines.firstWhere((r) => r.id == e.routineId).daysJson,
          ),
          e.frequency == 'monthly' ? 'days' : e.frequency,
          reason: e.id,
        );
      }
      expect(f.habits.map((h) => h.whenKind).toSet(), TimeValues.habitWhenKinds);
      expect(f.asks.map((a) => a.status).toSet(), TimeValues.askStatuses);
      expect(f.asks.map((a) => a.kind).toSet(), TimeValues.askKinds);
      expect(f.restDays, hasLength(1));
      expect(
        f.bills.fold<int>(0, (s, b) => s + (b.timeBoughtMinutesPerMonth ?? 0)),
        40 * 60,
      );
      expect(f.plans.where((p) => p.isBigDay == true), hasLength(1));
      expect(f.plans.map((p) => p.daysJson).whereType<String>().toSet(),
          {'[1,2,3,4,5]', '[2,4]'});
      expect(V3TimeFixture.dayOne().plans, isEmpty);
    });
  });
}

/// A v19 build: schema 19, without the v20 tables, and no migrations.
class _AppDatabaseAtV19 extends AppDatabase {
  _AppDatabaseAtV19(super.executor);

  @override
  int get schemaVersion => 19;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => super
      .allTables
      .where((t) => !_v20Tables.contains(t.actualTableName))
      .where((t) => !_v21Tables.contains(t.actualTableName))
      .where((t) => t.actualTableName != 'local_unshared_entries');

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
}

abstract final class BackupCryptoKey {
  static Uint8List random() =>
      Uint8List.fromList(List<int>.generate(32, (i) => (i * 7 + 3) % 256));
}
