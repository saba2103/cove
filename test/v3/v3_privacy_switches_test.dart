// V3.20g: the privacy switches for spends and savings, on two phones.
//
// Two real sync engines (user_saba, user_ancy), each with its own in-memory
// database and the same home key; the fake relay carries what is in one
// phone's outbox to the other. A switch off: a new spend or put-in is saved
// on the phone, marked unshared, never written to the outbox, and Together
// leaves it out on both phones while the owner's own view counts it.
import 'dart:convert';
import 'dart:io';

import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/share_gate.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../helpers/phase17_figures.dart' show phase17V22File;

const _home = 'home_privacy';
const _saba = 'user_saba';
const _ancy = 'user_ancy';

class _Storage extends FlutterSecureStorage {
  final Map<String, String> _map = {};
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _map.remove(key);
    } else {
      _map[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _map[key];
}

class _Phone {
  final String userId;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final crypto = SodiumCryptoService();
  late final EventStoreImpl events = EventStoreImpl(db: db, cryptoService: crypto);
  late final HomeKeyStore keys = HomeKeyStore(storage: _Storage());
  ShareSwitches switches = const ShareSwitches();
  late final SyncEngineImpl engine = SyncEngineImpl(
    eventStore: events,
    localStateStore: LocalStateStoreImpl(db, storage: _Storage()),
    encryptionService: crypto,
    keyStore: keys,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => _home,
    loadShareSwitches: () async => switches,
  );
  int _relayed = 0;

  _Phone(this.userId);

  /// What this phone has put in its outbox (what the relay would carry).
  Future<List<LocalOutboxEvent>> outbox() async =>
      (await db.select(db.localOutboxEvents).get())
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  /// The fake relay: everything new in this outbox, in order, to [to].
  Future<void> relayTo(_Phone to) async {
    final rows = await outbox();
    for (final r in rows.skip(_relayed)) {
      await to.engine.handleInboundEvent({
        'id': r.id,
        'home_id': r.homeId,
        'actor_id': r.actorId,
        'event_type': r.eventType,
        'encrypted_payload': r.encryptedPayload,
        'created_at': r.createdAt.toIso8601String(),
      }, isLiveEvent: false);
    }
    _relayed = rows.length;
  }

  Future<void> spend(String id, double amount, {String? paidBy}) =>
      engine.dispatchLocalEvent(
        eventType: 'expense_logged',
        payload: {
          'id': id,
          'home_id': _home,
          'title': 'Spend $id',
          'amount': amount,
          'currency': 'INR',
          'paid_by': paidBy ?? userId,
          'split_ratio': 0.5,
          'expense_date': DateTime.utc(2026, 12, 10).toIso8601String(),
          'category': 'Groceries',
          'is_transfer': false,
        },
      );

  Future<void> putIn(String id, double amount, {String who = 'you'}) =>
      engine.dispatchLocalEvent(
        eventType: 'saving_entry_upserted',
        payload: {
          'id': id,
          'home_id': _home,
          'kind_key': 'mutual_fund',
          'held_with': '',
          'amount': amount,
          'on_date': '2026-12-10',
          'source': 'one_time',
          'put_in_by': who,
          'created_at': DateTime.utc(2026, 12, 10).toIso8601String(),
          'created_by': userId,
          'updated_at': DateTime.utc(2026, 12, 10).toIso8601String(),
          'updated_by': userId,
        },
      );

  Future<Set<String>> spendIds() async =>
      {for (final e in await db.select(db.localExpenses).get()) e.id};
  Future<Set<String>> entryIds() async =>
      {for (final e in await db.select(db.localSavingEntries).get()) e.id};
  Future<Set<String>> unshared() async =>
      db.watchUnsharedEntryIds(_home).first;

  /// Together's total of spends on this phone: every spend but the
  /// unshared ones (the rule `v3AllDayToDaySpendsProvider` applies).
  Future<double> togetherSpent() async {
    final all = await db.select(db.localExpenses).get();
    final out = withoutUnshared(all, await unshared(), (e) => e.id);
    return out.fold<double>(0, (s, e) => s + e.amount);
  }

  /// The owner's own view: their spends, the unshared ones too.
  Future<double> ownSpent() async {
    final all = await db.select(db.localExpenses).get();
    return all
        .where((e) => e.paidBy == userId)
        .fold<double>(0, (s, e) => s + e.amount);
  }
}

Future<(_Phone, _Phone)> _twoPhones() async {
  final saba = _Phone(_saba);
  final ancy = _Phone(_ancy);
  final key = saba.crypto.generateHomeKey();
  await saba.keys.saveKey(_home, key);
  await ancy.keys.saveKey(_home, key);
  for (final p in [saba, ancy]) {
    await p.db.into(p.db.localHomes).insert(
          LocalHomesCompanion.insert(
            id: _home,
            name: 'Cove',
            createdAt: DateTime.utc(2026, 6, 1),
            createdBy: _saba,
            currency: const Value('INR'),
          ),
        );
  }
  addTearDown(() async {
    await saba.db.close();
    await ancy.db.close();
  });
  return (saba, ancy);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('spends', () {
    test('switch off then add a spend: no event, nothing on the other phone, '
        'Together leaves it out on both phones, the owner\'s view counts it',
        () async {
      final (saba, ancy) = await _twoPhones();
      await saba.spend('shared_1', 500);
      saba.switches = const ShareSwitches(spends: false);
      await saba.spend('mine_off', 1200);
      await saba.relayTo(ancy);

      final out = await saba.outbox();
      expect(out.map((e) => e.eventType), ['expense_logged']);
      expect(out.single.payloadJson, contains('shared_1'));
      expect(await saba.spendIds(), {'shared_1', 'mine_off'});
      expect(await ancy.spendIds(), {'shared_1'});
      expect(await saba.unshared(), {'mine_off'});

      expect(await saba.togetherSpent(), 500);
      expect(await ancy.togetherSpent(), 500);
      expect(await saba.ownSpent(), 1700);
    });

    test('switch on again: the next spend flows; the ones made while off '
        'stay, their edits and deletes too', () async {
      final (saba, ancy) = await _twoPhones();
      saba.switches = const ShareSwitches(spends: false);
      await saba.spend('off_1', 300);
      saba.switches = const ShareSwitches();
      await saba.spend('on_1', 400);
      await saba.spend('off_1', 350); // an edit of the unshared one
      await saba.engine.dispatchLocalEvent(
        eventType: 'expense_deleted',
        payload: {'id': 'off_1', 'home_id': _home},
      );
      await saba.relayTo(ancy);

      expect((await saba.outbox()).length, 1);
      expect(await ancy.spendIds(), {'on_1'});
      expect(await saba.spendIds(), {'on_1'});
      expect(await saba.togetherSpent(), await ancy.togetherSpent());
    });

    test('turning a switch off leaves what is already shared untouched: '
        'its edits and its delete still flow', () async {
      final (saba, ancy) = await _twoPhones();
      await saba.spend('s1', 100);
      await saba.relayTo(ancy);
      saba.switches = const ShareSwitches(spends: false);
      await saba.spend('s1', 150);
      await saba.relayTo(ancy);
      expect(
        (await ancy.db.getExpenseById('s1'))!.amount,
        150,
        reason: 'an edit of a shared spend is not a new entry',
      );
      await saba.engine.dispatchLocalEvent(
        eventType: 'expense_deleted',
        payload: {'id': 's1', 'home_id': _home},
      );
      await saba.relayTo(ancy);
      expect(await ancy.spendIds(), isEmpty);
      expect(await saba.unshared(), isEmpty);
    });

    test('a spend Saba logs for Ancy is Ancy\'s, so Saba\'s switch does not '
        'hold it back', () async {
      final (saba, ancy) = await _twoPhones();
      saba.switches = const ShareSwitches(spends: false);
      await saba.spend('for_ancy', 90, paidBy: _ancy);
      await saba.relayTo(ancy);
      expect(await ancy.spendIds(), {'for_ancy'});
    });

    test('money is never held back: an income goes whatever the switches say',
        () async {
      final (saba, _) = await _twoPhones();
      saba.switches = const ShareSwitches(spends: false, savings: false);
      await saba.engine.dispatchLocalEvent(
        eventType: 'budget_month_updated',
        payload: {'id': 'b1', 'home_id': _home, 'month': '2026-12'},
      );
      expect((await saba.outbox()).single.eventType, 'budget_month_updated');
    });
  });

  group('savings', () {
    test('a put-in while off stays; on again, the next flows; a joint one '
        'always flows', () async {
      final (saba, ancy) = await _twoPhones();
      saba.switches = const ShareSwitches(savings: false);
      await saba.putIn('p_off', 5000);
      await saba.putIn('p_joint', 2000, who: 'both');
      saba.switches = const ShareSwitches();
      await saba.putIn('p_on', 1000);
      await saba.relayTo(ancy);

      expect(await saba.entryIds(), {'p_off', 'p_joint', 'p_on'});
      expect(await ancy.entryIds(), {'p_joint', 'p_on'});
      expect(await saba.unshared(), {'p_off'});
    });

    test('Ancy\'s own put-in (ancy in household words) is hers to hold back',
        () async {
      final (saba, ancy) = await _twoPhones();
      ancy.switches = const ShareSwitches(savings: false);
      await ancy.putIn('a_off', 700, who: 'ancy');
      await ancy.putIn('a_for_saba', 800, who: 'you');
      await ancy.relayTo(saba);
      expect(await saba.entryIds(), {'a_for_saba'});
      expect(await ancy.unshared(), {'a_off'});
    });
  });

  group('share_setting_changed', () {
    test('carries only the kind and the state, is stored on the other '
        'phone, and is never in the activity log', () async {
      final (saba, ancy) = await _twoPhones();
      await saba.engine.dispatchLocalEvent(
        eventType: ShareGate.settingChangedEvent,
        payload: {'kind': 'spends', 'on': false},
      );
      final row = (await saba.outbox()).single;
      expect(jsonDecode(row.payloadJson), {'kind': 'spends', 'on': false});
      await saba.relayTo(ancy);
      expect(await PartnerShareStates.load(_saba), {ShareKind.spends: false});
      expect(await ancy.db.select(ancy.db.localActivityEvents).get(), isEmpty);
      expect(await saba.db.select(saba.db.localActivityEvents).get(), isEmpty);
    });

    test('made offline, the changes go later in order and the last one wins',
        () async {
      final (saba, ancy) = await _twoPhones();
      for (final on in [false, true, false]) {
        await saba.engine.dispatchLocalEvent(
          eventType: ShareGate.settingChangedEvent,
          payload: {'kind': 'savings', 'on': on},
        );
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      final pending = await saba.events.getPendingUploadEvents();
      expect(pending.length, 3, reason: 'queued while offline');
      expect(
        pending.map((e) => e.createdAt).toList(),
        [...pending.map((e) => e.createdAt)]..sort(),
      );
      await saba.relayTo(ancy);
      expect(await PartnerShareStates.load(_saba), {ShareKind.savings: false});
    });

    test('an older phone ignores the unknown kind: recorded as seen, '
        'nothing else changes', () async {
      final (saba, ancy) = await _twoPhones();
      await saba.engine.dispatchLocalEvent(
        eventType: ShareGate.settingChangedEvent,
        payload: {'kind': 'mood', 'on': false},
      );
      // An older phone's store has no case for it; the default branch takes
      // it. Shown here by a kind this phone does not know either.
      await saba.engine.dispatchLocalEvent(
        eventType: 'share_setting_from_the_future',
        payload: {'kind': 'x'},
      );
      await saba.relayTo(ancy);
      expect(await ancy.spendIds(), isEmpty);
      expect(await ancy.entryIds(), isEmpty);
      expect(
        (await ancy.db.select(ancy.db.localAppliedEvents).get()).length,
        2,
      );
    });

    test('is silent in the app and in notify-partner, and never named in a '
        'log line', () {
      expect(
        NotificationPipeline.unconditionallySilentEventTypes,
        contains(ShareGate.settingChangedEvent),
      );
      final ts =
          File('supabase/functions/notify-partner/index.ts').readAsStringSync();
      final start = ts.indexOf('export const SILENT_SYNC_EVENTS');
      final silent = ts.substring(start, ts.indexOf(']);', start));
      expect(silent, contains('"share_setting_changed"'));
      expect(
        SyncEngineImpl.loggableEventType(ShareGate.settingChangedEvent),
        'private',
      );
    });
  });

  group('schema v24', () {
    test('v23 -> v24: the unshared table is added and every row is kept; '
        'a second open changes nothing', () async {
      final dir = Directory.systemTemp.createTempSync('v320g_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/phone.sqlite');
      var db = AppDatabase(NativeDatabase(file));
      await db.into(db.localHomes).insert(
            LocalHomesCompanion.insert(
              id: _home,
              name: 'Cove',
              createdAt: DateTime.utc(2026, 6, 1),
              createdBy: _saba,
            ),
          );
      for (var i = 0; i < 30; i++) {
        await db.into(db.localExpenses).insert(
              LocalExpensesCompanion.insert(
                id: 'e$i',
                homeId: _home,
                title: 'Spend $i',
                amount: 100.0 + i,
                paidBy: i.isEven ? _saba : _ancy,
                expenseDate: DateTime.utc(2026, 12, 1 + i % 10),
                createdAt: DateTime.utc(2026, 12, 1),
              ),
            );
      }
      Future<Map<String, int>> counts(AppDatabase d) async => {
            for (final t in d.allTables)
              if (t.actualTableName != 'local_unshared_entries')
                t.actualTableName: (await d
                        .customSelect(
                          'SELECT COUNT(*) AS c FROM "${t.actualTableName}"',
                        )
                        .getSingle())
                    .read<int>('c'),
          };
      final before = await counts(db);
      // Close it as a true v23 phone.
      await db.customStatement('DROP TABLE local_unshared_entries;');
      await db.customStatement('PRAGMA user_version = 23;');
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      expect(await counts(db), before);
      expect(
        (await db.customSelect('PRAGMA user_version;').getSingle())
            .read<int>('user_version'),
        24,
      );
      await db.markUnsharedEntry(id: 'e1', homeId: _home, kind: 'spends');
      expect(await db.isUnsharedEntry('e1'), isTrue);
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      expect(await counts(db), before);
      expect(await db.isUnsharedEntry('e1'), isTrue);
      await db.close();
    });
  });

  group('schema v24 on a lived-in phone', () {
    test('the realistic Phase 17 phone as a v23 phone: every row of every '
        'table is kept by the 23 -> 24 step', () async {
      final dir = Directory.systemTemp.createTempSync('v320g_real_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = await phase17V22File(dir, 'phone.sqlite');
      // Opened once, then closed as a true v23 phone (alpha.10).
      var db = AppDatabase(NativeDatabase(file));
      await db.customSelect('SELECT 1;').get();
      await db.customStatement('DROP TABLE local_unshared_entries;');
      await db.customStatement('PRAGMA user_version = 23;');
      await db.close();

      Map<String, List<String>> dump() {
        final r = raw.sqlite3.open(file.path);
        try {
          final tables = r
              .select("SELECT name FROM sqlite_master WHERE type='table' "
                  "AND name NOT LIKE 'sqlite_%' ORDER BY name")
              .map((row) => row['name'] as String);
          return {
            for (final t in tables)
              t: [
                for (final row in r.select('SELECT * FROM "$t"'))
                  jsonEncode(row.values.map((v) => '$v').toList()),
              ]..sort(),
          };
        } finally {
          r.close();
        }
      }

      final before = dump();
      expect(before['local_expenses']!.length, greaterThan(400));
      expect(before.containsKey('local_unshared_entries'), isFalse);

      db = AppDatabase(NativeDatabase(file));
      await db.customSelect('SELECT 1;').get();
      await db.close();
      final after = dump();
      expect(after.keys.toSet(), {...before.keys, 'local_unshared_entries'});
      expect(after['local_unshared_entries'], isEmpty);
      for (final t in before.keys) {
        expect(after[t], before[t], reason: t);
      }
      final r = raw.sqlite3.open(file.path);
      expect(r.select('PRAGMA user_version').first.values.first, 24);
      r.close();
    });
  });

  group('switches', () {
    test('every switch starts on and is kept on this phone', () async {
      expect(await ShareSwitches.load(), const ShareSwitches());
      await const ShareSwitches(spends: false).save();
      final p = await SharedPreferences.getInstance();
      expect(p.getBool('cove_v3_share_spends'), isFalse);
      expect((await ShareSwitches.load()).spends, isFalse);
      expect((await ShareSwitches.load()).savings, isTrue);
    });
  });
}
