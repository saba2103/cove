// V3.21q: an account's Type, Note and Joint owner (schema v25), the data only.
//
// 1. The v25 step on a realistic v24 phone: every row of every table kept,
//    the three new columns null, a second open changes nothing.
// 2. Sync: account_added / account_updated carry the fields; a payload
//    without them (alpha.12) keeps what is there; unknown keys are ignored;
//    both phones end with the same values.
// 3. The passbook reads the stored Type, else works it out as before.
// 4. Backup: a v25 backup restores with the fields; a v24 backup restores
//    into v25 with nulls.
// 5. No log line names the fields; no migration goes to a live project.
import 'dart:convert';
import 'dart:io';

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../drift/generated/schema.dart';
import '../helpers/phase12_figures.dart'
    show asTrueV24, p12Home, v25AccountColumns;
import '../helpers/phase17_figures.dart' show phase17V22File;

const _home = 'home_1';
const _saba = 'user_saba';
const _ancy = 'user_ancy';

/// The alpha.12 release commit (`release: v3.1-alpha.12`).
const _alpha12 = '9a4f75d7';

class _Auth extends AuthNotifier {
  final CoveUser _user;
  _Auth(this._user);
  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(_user);
}

class _Home extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _Partner extends PartnerProfileNotifier {
  final String _id;
  _Partner(this._id);
  @override
  PartnerProfileState build() => PartnerProfileState(userId: _id);
}

/// A v24 build reading a v24 file: no migration, no v25 columns.
class _AppDatabaseAtV24 extends AppDatabase {
  _AppDatabaseAtV24(super.executor);
  @override
  int get schemaVersion => 24;
  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
}

/// One phone: its database, its sync engine and its account controller.
class _Phone {
  final AppDatabase db;
  final ProviderContainer c;
  _Phone(this.db, this.c);

  AccountsController get accounts => c.read(accountsControllerProvider);
  LocalStateStoreImpl get store => c.read(localStateStoreProvider);

  static Future<_Phone> open({
    required String me,
    required String partner,
    required SodiumCryptoService crypto,
    required HomeKeyStore keys,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.into(db.localHomes).insert(
          LocalHomesCompanion.insert(
            id: _home,
            name: 'Cove',
            createdAt: DateTime.utc(2026, 1, 1),
            createdBy: _saba,
          ),
        );
    final events = EventStoreImpl(db: db, cryptoService: crypto);
    final store = LocalStateStoreImpl(db);
    final engine = SyncEngineImpl(
      eventStore: events,
      localStateStore: store,
      encryptionService: crypto,
      keyStore: keys,
      getCurrentUserId: () => me,
      getActiveHomeId: () => _home,
    );
    final c = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keys),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(events),
      localStateStoreProvider.overrideWithValue(store),
      syncEngineProvider.overrideWithValue(engine),
      activeHomeIdProvider.overrideWith(_Home.new),
      authProvider.overrideWith(
        () => _Auth(CoveUser(id: me, email: '$me@cove.app', displayName: me)),
      ),
      partnerProfileProvider.overrideWith(() => _Partner(partner)),
    ]);
    return _Phone(db, c);
  }

  Future<void> close() async {
    c.dispose();
    await db.close();
  }
}

/// Carries every event in [from]'s outbox that [to] has not seen, decrypted
/// with the home key, the way the relay does. Returns the payloads carried.
Future<List<Map<String, dynamic>>> _relay(
  _Phone from,
  _Phone to,
  SodiumCryptoService crypto,
  List<int> key,
) async {
  final carried = <Map<String, dynamic>>[];
  final rows = await (from.db.select(from.db.localOutboxEvents)
        ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
      .get();
  for (final row in rows) {
    final seen = await (to.db.select(to.db.localAppliedEvents)
          ..where((t) => t.id.equals(row.id)))
        .getSingleOrNull();
    if (seen != null) continue;
    final plain = await crypto.decrypt(
      payload: crypto.deserializeFromTransportString(row.encryptedPayload),
      homeKey: Uint8List.fromList(key),
    );
    final payload = jsonDecode(plain) as Map<String, dynamic>;
    carried.add(payload);
    await to.store.applyEvent(
      eventId: row.id,
      homeId: row.homeId,
      eventType: row.eventType,
      payload: payload,
      timestamp: row.createdAt,
      authorId: row.actorId,
    );
  }
  return carried;
}

Map<String, Object?> _fields(LocalAccount a) => {
      'type': a.accountType,
      'note': a.accountNote,
      'joint': a.isJoint,
    };

/// Every table as name -> rows (column name -> value), from a closed file.
Map<String, List<Map<String, Object?>>> _dump(String path) {
  final r = raw.sqlite3.open(path);
  try {
    final tables = [
      for (final t in r.select("SELECT name FROM sqlite_master WHERE type='table' "
          "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name"))
        t['name'] as String,
    ];
    return {
      for (final t in tables)
        t: [
          for (final row in r.select('SELECT * FROM "$t" ORDER BY rowid'))
            Map<String, Object?>.of(row),
        ],
    };
  } finally {
    r.close();
  }
}

int _userVersion(String path) {
  final r = raw.sqlite3.open(path);
  try {
    return r.select('PRAGMA user_version').first.values.first as int;
  } finally {
    r.close();
  }
}

/// The realistic v24 phone (Phase 17's lived-in phone) with a closed bank
/// account, a closed card and two statement checks, closed as a true v24
/// phone (no v25 columns).
Future<File> _realisticV24(Directory dir, String name) async {
  final file = await phase17V22File(dir, name);
  final db = AppDatabase(NativeDatabase(file));
  await db.customSelect('SELECT 1;').get();
  final at = DateTime.utc(2026, 10, 15, 9).millisecondsSinceEpoch ~/ 1000;
  final closed = DateTime.utc(2026, 11, 5, 9).millisecondsSinceEpoch ~/ 1000;
  await db.customStatement(
    'INSERT INTO local_accounts (id, home_id, kind, nickname, last4, '
    'owner_user_id, statement_day, due_day, top_up_day, created_at, '
    "created_by, updated_at, closed_at) VALUES ('acc_old_bank', '$p12Home', "
    "'bank', 'Old SBI', '9911', '$_ancy', NULL, NULL, 5, $at, '$_ancy', "
    "$closed, $closed), ('acc_old_card', '$p12Home', 'card', 'Old Amex', "
    "'7001', '$_saba', 0, NULL, 28, $at, '$_saba', $closed, $closed);",
  );
  await db.customStatement(
    'INSERT INTO local_statement_checks (id, account_id, statement_on, '
    'cycle_from, cycle_to, cove_total, spend_count, emi_count, result, '
    "checked_at, checked_by) VALUES ('chk_1', 'acc_2', '2026-10-12', "
    "'2026-09-13', '2026-10-12', 26872.0, 14, 1, 'matches', $at, '$_saba'), "
    "('off_chk_2', 'acc_2', '2026-11-12', '2026-10-13', '2026-11-12', "
    "18120.5, 9, 1, 'off', $closed, '$_ancy');",
  );
  await db.close();
  asTrueV24(file.path);
  return file;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    PartnerProfileNotifier.resetCache();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('1. schema v25', () {
    test('a fresh database is v25 with three nullable account columns', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      expect(db.schemaVersion, 25);
      expect(AppDatabase.currentSchemaVersion, 25);
      final cols = {
        for (final r in await db.customSelect("PRAGMA table_info('local_accounts');").get())
          r.read<String>('name'): (r.read<String>('type'), r.read<int>('notnull')),
      };
      expect(cols['account_type'], ('TEXT', 0));
      expect(cols['account_note'], ('TEXT', 0));
      expect(cols['is_joint'], ('INTEGER', 0));
      expect(File('drift_schemas/drift_schema_v25.json').existsSync(), isTrue);
    });

    test('SchemaVerifier: v24 -> v25 and v18 -> v25 match the v25 snapshot', () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      for (final from in [18, 24]) {
        final schema = await verifier.schemaAt(from);
        final db = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(db, 25);
        await db.close();
      }
    });

    test('a realistic v24 phone (banks, cards, closed accounts, statement '
        'checks) upgrades: every row kept, the new fields null, a second open '
        'changes nothing', () async {
      final dir = Directory.systemTemp.createTempSync('v321q_up_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = await _realisticV24(dir, 'phone.sqlite');
      expect(_userVersion(file.path), 24);
      final before = _dump(file.path);
      expect(before['local_accounts']!.first.keys, isNot(contains('account_type')));
      final accounts = before['local_accounts']!;
      expect(accounts.where((a) => a['kind'] == 'bank'), hasLength(greaterThanOrEqualTo(2)));
      expect(accounts.where((a) => a['kind'] == 'card'), hasLength(greaterThanOrEqualTo(2)));
      expect(accounts.where((a) => a['closed_at'] != null), hasLength(2));
      expect(before['local_statement_checks'], hasLength(2));
      expect(before['local_expenses']!.length, greaterThan(400));

      final db = AppDatabase(NativeDatabase(file));
      final read = await db.getAccounts(p12Home);
      expect(read, isNotEmpty);
      expect(read.map(_fields), everyElement({'type': null, 'note': null, 'joint': null}));
      await db.close();

      expect(_userVersion(file.path), 25);
      final after = _dump(file.path);
      expect(after.keys, before.keys);
      for (final t in before.keys) {
        if (t == 'local_accounts') continue;
        expect(after[t], before[t], reason: t);
      }
      final upgraded = after['local_accounts']!;
      expect(upgraded, hasLength(accounts.length));
      for (var i = 0; i < accounts.length; i++) {
        final row = Map<String, Object?>.of(upgraded[i]);
        for (final c in v25AccountColumns) {
          expect(row.remove(c), isNull, reason: '${accounts[i]['id']}.$c');
        }
        expect(row, accounts[i]);
      }

      final again = AppDatabase(NativeDatabase(file));
      await again.customSelect('SELECT 1;').get();
      await again.close();
      expect(_userVersion(file.path), 25);
      expect(_dump(file.path), after);
    });
  });

  group('2. sync', () {
    late SodiumCryptoService crypto;
    late Uint8List key;
    late _Phone saba;
    late _Phone ancy;

    setUp(() async {
      crypto = SodiumCryptoService();
      key = crypto.generateHomeKey();
      final keysS = HomeKeyStore();
      await keysS.saveKey(_home, key);
      final keysA = HomeKeyStore();
      await keysA.saveKey(_home, key);
      saba = await _Phone.open(me: _saba, partner: _ancy, crypto: crypto, keys: keysS);
      ancy = await _Phone.open(me: _ancy, partner: _saba, crypto: crypto, keys: keysA);
    });

    tearDown(() async {
      await saba.close();
      await ancy.close();
    });

    test('added and edited on one phone, the other phone ends the same; a '
        'cleared field clears on both', () async {
      await saba.accounts.addAccount(
        id: 'bank_6015',
        kind: AccountKind.bank,
        nickname: 'Kotak',
        last4: '6015',
        accountType: AccountType.savings,
        accountNote: '  For the home  ',
        isJoint: true,
        nowOverride: DateTime.utc(2026, 12, 1, 9),
      );
      final carried = await _relay(saba, ancy, crypto, key);
      expect(carried.single['account_type'], 'savings');
      expect(carried.single['account_note'], 'For the home');
      expect(carried.single['is_joint'], true);
      expect(_fields((await ancy.db.getAccountById('bank_6015'))!),
          {'type': 'savings', 'note': 'For the home', 'joint': true});

      // Ancy edits: Salary, a new note. Saba's phone follows.
      await ancy.accounts.editAccount(
        id: 'bank_6015',
        accountType: AccountType.salary,
        accountNote: 'Salary lands here',
        nowOverride: DateTime.utc(2026, 12, 2, 9),
      );
      await _relay(ancy, saba, crypto, key);
      // Saba clears the note and the type, and makes it his own again.
      await saba.accounts.editAccount(
        id: 'bank_6015',
        clearAccountType: true,
        accountNote: '',
        isJoint: false,
        nowOverride: DateTime.utc(2026, 12, 3, 9),
      );
      await _relay(saba, ancy, crypto, key);
      final s = (await saba.db.getAccountById('bank_6015'))!;
      final a = (await ancy.db.getAccountById('bank_6015'))!;
      expect(_fields(s), {'type': null, 'note': null, 'joint': false});
      expect(_fields(a), _fields(s));
      expect(a.nickname, s.nickname);
      expect(a.updatedAt, s.updatedAt);

      // Stop tracking carries the fields too.
      await ancy.accounts.editAccount(
        id: 'bank_6015',
        accountType: AccountType.current,
        accountNote: 'Rent',
        nowOverride: DateTime.utc(2026, 12, 4, 9),
      );
      await ancy.accounts.stopTrackingAccount(
        id: 'bank_6015',
        nowOverride: DateTime.utc(2026, 12, 5, 9),
      );
      await _relay(ancy, saba, crypto, key);
      final stopped = (await saba.db.getAccountById('bank_6015'))!;
      expect(stopped.closedAt, isNotNull);
      expect(_fields(stopped), {'type': 'current', 'note': 'Rent', 'joint': false});
    });

    test('an alpha.12 payload (no new keys) adds with nulls and, on an edit, '
        'keeps what the account has', () async {
      final old = <String, dynamic>{
        'id': 'bank_7781',
        'home_id': _home,
        'kind': 'bank',
        'nickname': 'HDFC Bank',
        'last4': '7781',
        'owner_user_id': _saba,
        'statement_day': null,
        'due_day': null,
        'top_up_day': 28,
        'created_at': '2026-12-01T09:00:00.000Z',
        'created_by': _saba,
        'updated_at': '2026-12-01T09:00:00.000Z',
        'updated_by': _saba,
        'closed_at': null,
      };
      for (final phone in [saba, ancy]) {
        await phone.store.applyEvent(
          eventId: 'e_old_add',
          homeId: _home,
          eventType: AccountEventTypes.accountAdded,
          payload: old,
          timestamp: DateTime.utc(2026, 12, 1, 9),
          authorId: _saba,
        );
        expect(_fields((await phone.db.getAccountById('bank_7781'))!),
            {'type': null, 'note': null, 'joint': null});
      }

      // The new build sets the fields and both phones get them.
      await saba.accounts.editAccount(
        id: 'bank_7781',
        accountType: AccountType.salary,
        accountNote: 'Salary lands here',
        nowOverride: DateTime.utc(2026, 12, 2, 9),
      );
      await _relay(saba, ancy, crypto, key);

      // An alpha.12 phone renames it: its payload has none of the keys.
      final rename = {
        ...old,
        'nickname': 'HDFC',
        'updated_at': '2026-12-03T09:00:00.000Z',
        'updated_by': _ancy,
      };
      for (final phone in [saba, ancy]) {
        await phone.store.applyEvent(
          eventId: 'e_old_rename',
          homeId: _home,
          eventType: AccountEventTypes.accountUpdated,
          payload: rename,
          timestamp: DateTime.utc(2026, 12, 3, 9),
          authorId: _ancy,
        );
        final row = (await phone.db.getAccountById('bank_7781'))!;
        expect(row.nickname, 'HDFC');
        expect(_fields(row), {'type': 'salary', 'note': 'Salary lands here', 'joint': null});
      }
    });

    test('unknown keys are ignored; a type this build does not know keeps '
        'what is there', () async {
      await saba.accounts.addAccount(
        id: 'bank_2290',
        kind: AccountKind.bank,
        nickname: 'ICICI Bank',
        last4: '2290',
        ownerUserId: _ancy,
        accountType: AccountType.salary,
        nowOverride: DateTime.utc(2026, 12, 1, 9),
      );
      final payload = AccountsController.encodeAccountPayload(
        account: (await saba.db.getAccountById('bank_2290'))!.copyWith(
          updatedAt: DateTime.utc(2026, 12, 2, 9),
        ),
        updatedBy: _ancy,
      )
        ..['account_type'] = 'nre'
        ..['account_colour'] = 'teal'
        ..['future'] = {'nested': true};
      await saba.store.applyEvent(
        eventId: 'e_future',
        homeId: _home,
        eventType: AccountEventTypes.accountUpdated,
        payload: payload,
        timestamp: DateTime.utc(2026, 12, 2, 9),
        authorId: _ancy,
      );
      final row = (await saba.db.getAccountById('bank_2290'))!;
      expect(row.accountType, 'salary');
      expect(row.updatedAt.toUtc(), DateTime.utc(2026, 12, 2, 9));
    });

    test('both phones show the same passbook type for the old and the new '
        'payload', () async {
      await saba.accounts.addAccount(
        id: 'bank_a',
        kind: AccountKind.bank,
        nickname: 'SBI',
        last4: '4410',
        nowOverride: DateTime.utc(2026, 12, 1, 9),
      );
      await saba.accounts.addAccount(
        id: 'bank_b',
        kind: AccountKind.bank,
        nickname: 'Kotak',
        last4: '6015',
        accountType: AccountType.current,
        isJoint: true,
        nowOverride: DateTime.utc(2026, 12, 1, 9),
      );
      await _relay(saba, ancy, crypto, key);
      for (final id in ['bank_a', 'bank_b']) {
        final s = (await saba.db.getAccountById(id))!;
        final a = (await ancy.db.getAccountById(id))!;
        final onSaba = passbookAccountType(salaryGoesIn: false, storedType: s.accountType);
        final onAncy = passbookAccountType(salaryGoesIn: false, storedType: a.accountType);
        expect(onAncy, onSaba);
        expect(a.isJoint, s.isJoint);
      }
      final b = (await ancy.db.getAccountById('bank_b'))!;
      expect(passbookAccountType(salaryGoesIn: true, storedType: b.accountType),
          'Current account');
    });

    test('an alpha.12 phone ignores the new keys: its reader takes every key by '
        'name and never walks the payload', () {
      final res = Process.runSync(
        'git',
        ['show', '$_alpha12:lib/sync/db/local_state_store_impl.dart'],
      );
      expect(res.exitCode, 0, reason: '${res.stderr}');
      final src = res.stdout as String;
      final start = src.indexOf("case 'account_added':");
      final end = src.indexOf("case 'account_deleted':", start);
      expect(start, greaterThan(0));
      final block = src.substring(start, end);
      final read = {
        for (final m in RegExp(r"payload\['([a-z_0-9]+)'\]").allMatches(block)) m.group(1)!,
      };
      // Everything alpha.12 reads is still sent with the same meaning.
      final sent = AccountsController.encodeAccountPayload(
        account: LocalAccount(
          id: 'x',
          homeId: _home,
          kind: 'bank',
          nickname: 'N',
          last4: '1234',
          ownerUserId: _saba,
          topUpDay: 28,
          createdAt: DateTime.utc(2026),
          createdBy: _saba,
          updatedAt: DateTime.utc(2026),
          accountType: 'salary',
          accountNote: 'n',
          isJoint: true,
        ),
        updatedBy: _saba,
      ).keys.toSet();
      expect(sent.containsAll(read.difference({'restored_after_delete', 'restored_checks'})), isTrue,
          reason: '${read.difference(sent)}');
      expect(read.intersection({'account_type', 'account_note', 'is_joint'}), isEmpty);
      // It never walks the keys, so an extra key cannot fail it.
      expect(block, isNot(matches(RegExp(r'payload\.(keys|entries|forEach|length)'))));
      // Its write names its own columns only; the v24 table has no others.
      expect(block, contains('LocalAccountsCompanion.insert('));
    });
  });

  group('3. the passbook type', () {
    test('no stored Type: every result is as before', () {
      expect(passbookAccountType(salaryGoesIn: true), 'Salary account');
      expect(passbookAccountType(salaryGoesIn: false), 'Savings account');
      expect(passbookAccountType(salaryGoesIn: true, storedType: null), 'Salary account');
      expect(passbookAccountType(salaryGoesIn: false, storedType: null), 'Savings account');
      // A type this build does not know reads as no type.
      expect(passbookAccountType(salaryGoesIn: true, storedType: 'nre'), 'Salary account');
    });

    test('a stored Type wins over the worked-out one', () {
      expect(passbookAccountType(salaryGoesIn: true, storedType: 'savings'), 'Savings account');
      expect(passbookAccountType(salaryGoesIn: false, storedType: 'salary'), 'Salary account');
      expect(passbookAccountType(salaryGoesIn: true, storedType: 'current'), 'Current account');
      expect(AccountType.values.map((t) => t.wireValue), ['savings', 'salary', 'current']);
    });

    test('the Accounts page passes the stored Type to the passbook', () {
      final src = File('lib/v3/accounts/v3_accounts_and_cards_page.dart').readAsStringSync();
      expect(src, contains('storedType: entry.account.accountType'));
    });
  });

  group('4. backup and restore', () {
    Future<Map<String, dynamic>> roundTrip(Map<String, dynamic> payload) async =>
        jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;

    test('a v25 backup restores the Type, Note and Joint owner', () async {
      final crypto = SodiumCryptoService();
      final key = crypto.generateHomeKey();
      final keys = HomeKeyStore();
      await keys.saveKey(_home, key);
      final phone = await _Phone.open(me: _saba, partner: _ancy, crypto: crypto, keys: keys);
      addTearDown(phone.close);
      await phone.accounts.addAccount(
        id: 'bank_6015',
        kind: AccountKind.bank,
        nickname: 'Kotak',
        last4: '6015',
        accountType: AccountType.savings,
        accountNote: 'For the home',
        isJoint: true,
      );
      await phone.accounts.addAccount(
        id: 'bank_4410',
        kind: AccountKind.bank,
        nickname: 'SBI',
        last4: '4410',
      );
      final payload = await roundTrip(
        await BackupSnapshotService(db: phone.db, keyStore: keys).export(),
      );
      expect(payload['schemaVersion'], 25);

      final fresh = AppDatabase(NativeDatabase.memory());
      addTearDown(fresh.close);
      await BackupSnapshotService(db: fresh, keyStore: HomeKeyStore()).restore(payload);
      expect(_fields((await fresh.getAccountById('bank_6015'))!),
          {'type': 'savings', 'note': 'For the home', 'joint': true});
      expect(_fields((await fresh.getAccountById('bank_4410'))!),
          {'type': null, 'note': null, 'joint': null});
    });

    test('a v24 backup (the realistic phone) restores into v25 with nulls and '
        'every row', () async {
      final dir = Directory.systemTemp.createTempSync('v321q_bk_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = await _realisticV24(dir, 'phone.sqlite');
      final v24 = _AppDatabaseAtV24(NativeDatabase(file));
      final payload = await roundTrip(
        await BackupSnapshotService(db: v24, keyStore: HomeKeyStore()).export(),
      );
      await v24.close();
      expect(payload['schemaVersion'], 24);
      final rows = (payload['tables'] as Map)['local_accounts'] as List;
      expect((rows.first as Map).keys, isNot(contains('account_type')));

      final fresh = AppDatabase(NativeDatabase.memory());
      addTearDown(fresh.close);
      await BackupSnapshotService(db: fresh, keyStore: HomeKeyStore()).restore(payload);
      final restored = await fresh.select(fresh.localAccounts).get();
      expect(restored, hasLength(rows.length));
      expect(restored.map(_fields), everyElement({'type': null, 'note': null, 'joint': null}));
      expect(restored.where((a) => a.closedAt != null), hasLength(2));
      expect(await fresh.select(fresh.localStatementChecks).get(), hasLength(2));
      expect(await fresh.select(fresh.localExpenses).get(),
          hasLength(((payload['tables'] as Map)['local_expenses'] as List).length));
    });
  });

  group('5. privacy and the live project', () {
    // The log, analytics and crash-report grep is in
    // test/v3/v3_log_privacy_test.dart (V3.21q).
    final field = RegExp(r'accountNote|account_note|accountType|account_type|isJoint|is_joint');

    test('no notification, Activity line or server function reads them', () {
      final hits = <String>[];
      for (final dir in [
        'lib/features/notifications',
        'lib/features/activity',
        'supabase/functions',
      ]) {
        for (final f in Directory(dir).listSync(recursive: true)) {
          if (f is! File || !(f.path.endsWith('.dart') || f.path.endsWith('.ts'))) continue;
          if (field.hasMatch(f.readAsStringSync())) hits.add(f.path);
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('V3.21q adds no Supabase migration and runs nothing against a live '
        'project', () {
      final res = Process.runSync('git', ['diff', '--name-only', _alpha12, '--', 'supabase/']);
      expect(res.exitCode, 0);
      final changed = (res.stdout as String)
          .split('\n')
          .where((l) => l.trim().isNotEmpty && l.contains('migrations/'))
          .where((l) => !l.endsWith(_v321aaMigration))
          .toList();
      expect(changed, isEmpty);
      final untracked = Process.runSync(
        'git',
        ['ls-files', '--others', '--exclude-standard', 'supabase/migrations'],
      ).stdout as String;
      expect(
        untracked.split('\n').where((l) => l.trim().isNotEmpty && !l.endsWith(_v321aaMigration)),
        isEmpty,
      );
      for (final f in [
        'lib/sync/db/app_database.dart',
        'lib/v3/accounts/account_data.dart',
        'lib/v3/accounts/account_label_format.dart',
        'lib/sync/db/local_state_store_impl.dart',
      ]) {
        final src = File(f).readAsStringSync();
        expect(src, isNot(matches(RegExp(r'supabase\s+(db\s+push|migration\s+up)'))), reason: f);
        expect(src, isNot(contains('.rpc(')), reason: f);
      }
    });
  });
}

// V3.21aa (Saba, 28 Dec) adds the one server cleanup migration, not applied.
const _v321aaMigration = '20261228000000_v3_delete_home_data.sql';
