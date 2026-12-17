// V3.21t item 5: accounts end to end on two phones (Saba's and Ancy's, each
// with its own database and sync engine; the relay carries the encrypted
// outbox rows): create, edit, close and delete a bank account and a card,
// with and without the new fields; a joint account; an alpha.12 phone's
// event form (no new keys) on a v25 phone. Then a realistic v24 phone
// upgrades to v25 with every row kept and the Accounts page's figures equal
// to alpha.12's for the same phone (captured by alpha.12's own code, see
// test/helpers/phase21b_accounts_capture.dart), and its v24 backup restores
// into v25 with the same figures.
//
// To rewrite the fixture: `git worktree add --detach /tmp/cove_alpha12
// 9a4f75d7`, copy test/helpers/phase21b_accounts_capture.dart there, run a
// test that builds `phase17V22File`, opens it, calls
// `phase21bAddClosedAccounts`, closes it, writes `{'commit', 'v24':
// phase21bRows(path), 'figures': phase21bCaptureAccounts(db)}` after a
// reopen, copy the JSON to test/v3/fixtures/phase21b_accounts_alpha12.json,
// then `git worktree remove --force /tmp/cove_alpha12`.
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
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase12_figures.dart' show asTrueV24, v25AccountColumns;
import '../helpers/phase17_figures.dart' show phase17V22File;
import '../helpers/phase21b_accounts_capture.dart';

const _home = 'home_1';
const _saba = 'user_saba';
const _ancy = 'user_ancy';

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


/// Both phones hold the same account rows (every column).
Future<void> _same(_Phone a, _Phone b) async {
  final x = await a.db.select(a.db.localAccounts).get();
  final y = await b.db.select(b.db.localAccounts).get();
  expect(y.map((r) => r.toJson()).toList(), x.map((r) => r.toJson()).toList());
}

/// The realistic v24 phone built by this build, closed as a true v24 phone.
Future<File> _v24Phone(Directory dir) async {
  final file = await phase17V22File(dir, 'phone.sqlite');
  final db = AppDatabase(NativeDatabase(file));
  await db.customSelect('SELECT 1;').get();
  await phase21bAddClosedAccounts(db);
  await db.close();
  asTrueV24(file.path);
  return file;
}

Map<String, dynamic> _alpha12() => jsonDecode(
      File('test/v3/fixtures/phase21b_accounts_alpha12.json').readAsStringSync(),
    ) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  setUp(() {
    PartnerProfileNotifier.resetCache();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('1. two phones', () {
    late SodiumCryptoService crypto;
    late Uint8List key;
    late _Phone saba;
    late _Phone ancy;
    var day = 0;
    DateTime next() => DateTime.utc(2026, 12, 1, 9).add(Duration(hours: day++));

    setUp(() async {
      day = 0;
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

    Future<void> s2a() async => _relay(saba, ancy, crypto, key);
    Future<void> a2s() async => _relay(ancy, saba, crypto, key);

    test('a bank account without the new fields: create, edit, close, '
        'delete; the fields stay empty on both phones', () async {
      await saba.accounts.addAccount(
        id: 'b1', kind: AccountKind.bank, nickname: 'SBI', last4: '4410',
        nowOverride: next(),
      );
      // Add starts with no Type through the controller (the sheet picks
      // Savings itself, V3.21r); here nothing is passed.
      await s2a();
      await _same(saba, ancy);
      expect(_fields((await ancy.db.getAccountById('b1'))!),
          {'type': null, 'note': null, 'joint': null});
      await ancy.accounts.editAccount(id: 'b1', nickname: 'SBI Bank', nowOverride: next());
      await a2s();
      await _same(saba, ancy);
      expect((await saba.db.getAccountById('b1'))!.nickname, 'SBI Bank');
      expect(_fields((await saba.db.getAccountById('b1'))!),
          {'type': null, 'note': null, 'joint': null});
      await saba.accounts.stopTrackingAccount(id: 'b1', nowOverride: next());
      await s2a();
      await _same(saba, ancy);
      expect((await ancy.db.getAccountById('b1'))!.closedAt, isNotNull);
      final del = await ancy.accounts.deleteAccount(id: 'b1', nowOverride: next());
      expect(del.outcome, AccountDeleteOutcome.deleted);
      await a2s();
      expect(await saba.db.getAccountById('b1'), isNull);
      expect(await ancy.db.getAccountById('b1'), isNull);
    });

    test('a bank account with Type, Note and Joint owner: create, edit, '
        'close, delete', () async {
      await ancy.accounts.addAccount(
        id: 'b2', kind: AccountKind.bank, nickname: 'Kotak', last4: '6015',
        accountType: AccountType.savings, isJoint: true, nowOverride: next(),
      );
      await a2s();
      await _same(saba, ancy);
      expect(_fields((await saba.db.getAccountById('b2'))!),
          {'type': 'savings', 'note': null, 'joint': true});
      await saba.accounts.editAccount(
        id: 'b2', accountType: AccountType.salary, accountNote: 'For the home',
        nowOverride: next(),
      );
      await s2a();
      await _same(saba, ancy);
      expect(_fields((await ancy.db.getAccountById('b2'))!),
          {'type': 'salary', 'note': 'For the home', 'joint': true});
      expect((await ancy.db.getAccountById('b2'))!.ownerUserId, _ancy,
          reason: 'a joint account keeps its owner for reminders');
      await ancy.accounts.stopTrackingAccount(id: 'b2', nowOverride: next());
      await a2s();
      await _same(saba, ancy);
      final stopped = (await saba.db.getAccountById('b2'))!;
      expect(stopped.closedAt, isNotNull);
      expect(_fields(stopped), {'type': 'salary', 'note': 'For the home', 'joint': true});
      await ancy.accounts.resumeTrackingAccount(id: 'b2', nowOverride: next());
      await a2s();
      await _same(saba, ancy);
      expect((await saba.db.getAccountById('b2'))!.closedAt, isNull);
      final del = await saba.accounts.deleteAccount(id: 'b2', nowOverride: next());
      expect(del.outcome, AccountDeleteOutcome.deleted);
      await s2a();
      expect(await ancy.db.getAccountById('b2'), isNull);
      // Undo puts it back, fields and all, on both phones.
      await del.onUndo();
      await s2a();
      await _same(saba, ancy);
      expect(_fields((await ancy.db.getAccountById('b2'))!),
          {'type': 'salary', 'note': 'For the home', 'joint': true});
    });

    test('a card: create, edit, close, delete; cards never carry Type, Note '
        'or Joint owner', () async {
      await saba.accounts.addAccount(
        id: 'c1', kind: AccountKind.card, nickname: 'Regalia', last4: '9012',
        statementDay: 12, dueDay: 2, nowOverride: next(),
      );
      await s2a();
      await _same(saba, ancy);
      await ancy.accounts.editAccount(id: 'c1', statementDay: 15, nowOverride: next());
      await a2s();
      await _same(saba, ancy);
      expect((await saba.db.getAccountById('c1'))!.statementDay, 15);
      await saba.accounts.stopTrackingAccount(id: 'c1', nowOverride: next());
      await s2a();
      await _same(saba, ancy);
      final del = await ancy.accounts.deleteAccount(id: 'c1', nowOverride: next());
      expect(del.outcome, AccountDeleteOutcome.deleted);
      await a2s();
      expect(await saba.db.getAccountById('c1'), isNull);
      // Every card row the test saw had empty fields.
      for (final phone in [saba, ancy]) {
        for (final a in await phone.db.select(phone.db.localAccounts).get()) {
          if (a.kind == 'card') {
            expect(_fields(a), {'type': null, 'note': null, 'joint': null});
          }
        }
      }
    });

    test('a joint account made on one phone, edited on the other, ends the '
        'same; the cleared Note clears on both', () async {
      await saba.accounts.addAccount(
        id: 'j1', kind: AccountKind.bank, nickname: 'ICICI', last4: '2290',
        accountType: AccountType.current, accountNote: 'Rent', isJoint: true,
        nowOverride: next(),
      );
      await s2a();
      await ancy.accounts.editAccount(id: 'j1', accountNote: '', nowOverride: next());
      await a2s();
      await _same(saba, ancy);
      expect(_fields((await saba.db.getAccountById('j1'))!),
          {'type': 'current', 'note': null, 'joint': true});
      await saba.accounts.editAccount(id: 'j1', isJoint: false, nowOverride: next());
      await s2a();
      await _same(saba, ancy);
      expect((await ancy.db.getAccountById('j1'))!.isJoint, isFalse);
    });

    test("an alpha.12 phone's event form (no new keys) on a v25 phone: add, "
        'update, stop and delete, and the fields set here are kept', () async {
      await saba.accounts.addAccount(
        id: 'o1', kind: AccountKind.bank, nickname: 'HDFC', last4: '7781',
        accountType: AccountType.salary, accountNote: 'Salary lands here',
        isJoint: true, nowOverride: next(),
      );
      // Ancy's phone runs alpha.12: what it sends lacks the three keys.
      final carried = await _relay(saba, ancy, crypto, key);
      final old = Map<String, dynamic>.of(carried.single)
        ..removeWhere((k, _) => const ['account_type', 'account_note', 'is_joint'].contains(k));
      expect(old.keys, containsAll(['id', 'nickname', 'last4', 'owner_user_id', 'closed_at']));
      Future<void> fromOld(String type, Map<String, dynamic> p, String id) =>
          saba.store.applyEvent(
            eventId: id, homeId: _home, eventType: type, payload: p,
            timestamp: next(), authorId: _ancy,
          );
      await fromOld(AccountEventTypes.accountUpdated,
          {...old, 'nickname': 'HDFC Bank', 'updated_at': '2026-12-02T09:00:00.000Z'}, 'old_u');
      var row = (await saba.db.getAccountById('o1'))!;
      expect(row.nickname, 'HDFC Bank');
      expect(_fields(row), {'type': 'salary', 'note': 'Salary lands here', 'joint': true});
      await fromOld(AccountEventTypes.accountStopped,
          {...old, 'closed_at': '2026-12-03T09:00:00.000Z', 'updated_at': '2026-12-03T09:00:00.000Z'}, 'old_s');
      row = (await saba.db.getAccountById('o1'))!;
      expect(row.closedAt, isNotNull);
      expect(_fields(row), {'type': 'salary', 'note': 'Salary lands here', 'joint': true});
      await fromOld(AccountEventTypes.accountDeleted, {
        'id': 'o1',
        'home_id': _home,
        'deleted_at': '2026-12-04T09:00:00.000Z',
        'updated_by': _ancy,
      }, 'old_d');
      expect(await saba.db.getAccountById('o1'), isNull);
      // A brand-new account from the old form reads with empty fields.
      await fromOld(AccountEventTypes.accountAdded, {...old, 'id': 'o2', 'last4': '1111'}, 'old_a');
      expect(_fields((await saba.db.getAccountById('o2'))!),
          {'type': null, 'note': null, 'joint': null});
    });
  });

  group('2. a v24 phone upgrades to v25', () {
    test('the same phone alpha.12 read: every row kept, and the Accounts '
        "page's figures equal alpha.12's (both phones, two clocks, every "
        'view)', () async {
      final fixture = _alpha12();
      final dir = Directory.systemTemp.createTempSync('v321t_up_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = await _v24Phone(dir);
      final before = phase21bRows(file.path);
      expect(before['user_version'], 24);
      expect(jsonDecode(jsonEncode(before)), fixture['v24'],
          reason: 'this build makes the same v24 phone alpha.12 made');

      final db = AppDatabase(NativeDatabase(file));
      final figures = await phase21bCaptureAccounts(db);
      await db.close();
      final after = phase21bRows(file.path);
      expect(after['user_version'], 25);
      for (final t in before.keys) {
        if (t == 'user_version' || t == 'local_accounts') continue;
        expect(after[t], before[t], reason: t);
      }
      final accounts = [
        for (final r in after['local_accounts']! as List)
          jsonDecode(r as String) as List,
      ];
      final old = [
        for (final r in before['local_accounts']! as List)
          jsonDecode(r as String) as List,
      ];
      expect(accounts, hasLength(old.length));
      for (var i = 0; i < old.length; i++) {
        expect(accounts[i].sublist(0, old[i].length), old[i]);
        expect(accounts[i].sublist(old[i].length),
            List.filled(v25AccountColumns.length, null));
      }
      final want = fixture['figures'] as Map<String, dynamic>;
      expect(figures.keys, want.keys);
      for (final k in want.keys) {
        expect(jsonDecode(jsonEncode(figures[k])), want[k], reason: k);
      }
      // Real-looking: banks, cards, closed accounts and linked spends.
      final t = want.values.first as Map<String, dynamic>;
      expect((t['banks'] as List), isNotEmpty);
      expect((t['cards'] as List), isNotEmpty);
      expect((t['stopped'] as List), hasLength(2));
      expect(t['cardsSoFar'], greaterThan(0));
    });

    test('its v24 backup restores into v25 with every row and the same '
        'figures', () async {
      final fixture = _alpha12();
      final dir = Directory.systemTemp.createTempSync('v321t_bk_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = await _v24Phone(dir);
      final v24 = _AppDatabaseAtV24(NativeDatabase(file));
      final payload = jsonDecode(jsonEncode(
        await BackupSnapshotService(db: v24, keyStore: HomeKeyStore()).export(),
      )) as Map<String, dynamic>;
      await v24.close();
      expect(payload['schemaVersion'], 24);
      final tables = payload['tables'] as Map<String, dynamic>;

      final restoredFile = File('${dir.path}/restored.sqlite');
      final fresh = AppDatabase(NativeDatabase(restoredFile));
      await BackupSnapshotService(db: fresh, keyStore: HomeKeyStore()).restore(payload);
      for (final t in ['local_accounts', 'local_expenses', 'local_statement_checks',
          'local_subscriptions', 'local_incomes']) {
        final n = (await fresh.customSelect('SELECT COUNT(*) AS n FROM "$t"').getSingle())
            .read<int>('n');
        expect(n, (tables[t] as List).length, reason: t);
      }
      expect((await fresh.select(fresh.localAccounts).get()).map(_fields),
          everyElement({'type': null, 'note': null, 'joint': null}));
      final figures = await phase21bCaptureAccounts(fresh);
      await fresh.close();
      final want = fixture['figures'] as Map<String, dynamic>;
      for (final k in want.keys) {
        expect(jsonDecode(jsonEncode(figures[k])), want[k], reason: k);
      }
    });
  });
}
