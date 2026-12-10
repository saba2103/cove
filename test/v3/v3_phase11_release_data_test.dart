// V3.11g item 4: Phase 11 data safety (schema stays v22; commits
// 7f6e5d03..HEAD).
// 1. A lived-in v22 phone (V3.10i's seed: hundreds of spends, bills, loans,
//    SIPs, papers, Mood with photos, monthly incomes with raises and Starts
//    from dates) holding one income hidden the way V3.11b found (a beta-2
//    phone moved "Comes in on" before the start) and a V3.10d Home photo is
//    opened by the beta-3 code: every row of every table is kept, the repair
//    brings the hidden income back, every figure on Income, Money, Reports
//    and Home is what it was before the hiding edit, and the V3.10d photo is
//    the first photo.
// 2. A start-date change and a complete delete (and their Undo) of one salary
//    leave every other income and every spend, bill, loan and saving row as
//    they were; the totals change by that salary only.
// 3. A beta-2-shaped phone and a beta-3 phone exchange income edits, a start
//    date, a delete and Home photo set, remove and order, both ways: nothing
//    throws and no spend, bill, loan, income or saving is lost.
// 4. Phase 11 relay files are exactly the known set (nothing applied here).
//
// The beta-2 side: its Home photo applier is the frozen beta-2 store
// (`test/helpers/beta2_home_photo_store.dart`); its income events are the
// exact keys beta 2 sent (V3.11b/V3.11c add no event type or key). Its income
// applier is today's `LocalStateStoreImpl` (beta 2's is not frozen in tests).
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/home_photo_image.dart';
import 'package:cove/v3/home/home_photo_store.dart';
import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import '../helpers/beta2_home_photo_store.dart';
import 'v3_phase10_release_data_test.dart' show seedV21Phone;

const String _home = 'home_1'; // the home of seedV21Phone
const String _saba = 'user_saba';
const String _ancy = 'user_ancy';
final Uint8List _homeKey = Uint8List.fromList(List<int>.generate(32, (i) => 90 + i));
final DateTime _today = DateTime(2026, 12, 5, 10);

DateTime _t(int minute) => DateTime.utc(2026, 12, 5, 10, minute);
Future<T> _at<T>(int minute, Future<T> Function() body) => withClock(Clock.fixed(_t(minute)), body);

// -----------------------------------------------------------------------------
// The phones
// -----------------------------------------------------------------------------

class _Keys extends HomeKeyStore {
  final Map<String, Uint8List> _k = {};
  @override
  Future<void> saveKey(String homeId, Uint8List key) async => _k[homeId] = key;
  @override
  Future<Uint8List?> getKey(String homeId) async => _k[homeId];
  @override
  Future<List<String>> getAllHomeIds() async => _k.keys.toList();
}

class _Auth extends AuthNotifier {
  final String id;
  _Auth(this.id);
  @override
  AsyncValue<CoveUser?> build() =>
      AsyncValue.data(CoveUser(id: id, email: '$id@cove.app', displayName: id));
}

class _HomeId extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _Partner extends PartnerProfileNotifier {
  final String id;
  _Partner(this.id);
  @override
  PartnerProfileState build() =>
      PartnerProfileState(userId: id, displayName: id == _ancy ? 'Ancy' : 'Saba');
}

/// A beta-2 phone's applier: only the two V3.10d kinds reach its frozen
/// store; `home_photo_order` fell to `default: break`.
class _Beta2Applier extends HomePhotoStore {
  final Beta2HomePhotoStore old;
  _Beta2Applier(this.old, HomeKeyStore keys) : super(keyStore: keys, root: old.root);

  @override
  Future<bool> applyInbound({
    required String homeId,
    required String eventType,
    required Map<String, dynamic> payload,
  }) async {
    if (!Beta2PhotoEventTypes.all.contains(eventType)) return false;
    return old.applyInbound(homeId: homeId, eventType: eventType, payload: payload);
  }
}

/// One phone over its own copy of the database file and its own folder.
class _Phone {
  final String user;
  final AppDatabase db;
  final Directory docs;
  final SyncEngineImpl engine;
  final ProviderContainer container;
  final HomePhotoStore photos;
  final Beta2HomePhotoStore? beta2;
  final Set<String> delivered = <String>{};

  _Phone._(this.user, this.db, this.docs, this.engine, this.container, this.photos, this.beta2);

  static Future<_Phone> open(File file, Directory docs, String user, {bool beta2 = false}) async {
    final db = AppDatabase(NativeDatabase(file));
    final keys = _Keys();
    await keys.saveKey(_home, _homeKey);
    final crypto = SodiumCryptoService();
    Future<Directory> root() async => Directory('${docs.path}/cove_private');
    final photos = HomePhotoStore(keyStore: keys, root: root);
    final old = beta2 ? Beta2HomePhotoStore(keyStore: keys, root: root) : null;
    final store = LocalStateStoreImpl(db, homePhotoStore: old != null ? _Beta2Applier(old, keys) : photos);
    final events = EventStoreImpl(db: db, cryptoService: crypto);
    final engine = SyncEngineImpl(
      eventStore: events,
      localStateStore: store,
      encryptionService: crypto,
      keyStore: keys,
      getCurrentUserId: () => user,
      getActiveHomeId: () => _home,
    );
    final c = ProviderContainer(overrides: <Override>[
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keys),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(events),
      localStateStoreProvider.overrideWithValue(store),
      syncEngineProvider.overrideWithValue(engine),
      activeHomeIdProvider.overrideWith(_HomeId.new),
      authProvider.overrideWith(() => _Auth(user)),
      partnerProfileProvider.overrideWith(() => _Partner(user == _saba ? _ancy : _saba)),
      homeClockNowProvider.overrideWithValue(_today),
      v3PhotoDocumentsDirProvider.overrideWithValue(() async => docs),
    ]);
    if (old == null) c.listen(v3HomePhotoProvider, (_, _) {});
    return _Phone._(user, db, docs, engine, c, photos, old);
  }

  IncomeController get income => container.read(incomeControllerProvider);
  V3HomePhotoNotifier get photoNotifier => container.read(v3HomePhotoProvider.notifier);

  Future<void> close() async {
    await engine.stop();
    container.dispose();
    await db.close();
  }
}

/// Hands every outbox row [from] has not sent yet to [to], as the relay does.
Future<int> _deliver(_Phone from, _Phone to) async {
  final rows = (await from.db.select(from.db.localOutboxEvents).get())
      .where((e) => !from.delivered.contains(e.id))
      .toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  for (final e in rows) {
    from.delivered.add(e.id);
    await to.engine.handleInboundEvent(<String, dynamic>{
      'id': e.id,
      'home_id': e.homeId,
      'actor_id': e.actorId,
      'event_type': e.eventType,
      'encrypted_payload': e.encryptedPayload,
      'created_at': e.createdAt.toUtc().toIso8601String(),
    });
  }
  await _settle();
  return rows.length;
}

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// The lived-in phone (V3.10i's v21 seed) opened once by v22, as beta 2 left
/// it, copied to [dir]/[name].
Future<File> _v22Copy(Directory dir, String name) async {
  final file = File('${dir.path}/$name');
  final raw = (await SchemaVerifier(GeneratedHelper()).schemaAt(21)).rawDatabase as dynamic;
  seedV21Phone(raw);
  raw.execute("VACUUM INTO '${file.path}';");
  raw.close();
  final db = AppDatabase(NativeDatabase(file));
  expect((await db.customSelect('PRAGMA user_version;').getSingle()).read<int>('user_version'), 22);
  await db.close();
  return file;
}

/// The exact `income_updated` beta 2's `editMonthlyIncome` sent (V3.11b/c
/// add no key), with [day] and [name] as edited.
Map<String, dynamic> _beta2Edit(LocalIncome i, DateTime at, String by, {int? day, String? name}) =>
    <String, dynamic>{
      'id': i.id,
      'home_id': i.homeId,
      'name': name ?? i.name,
      'kind': 'monthly',
      'category': i.category,
      'source': i.source,
      'who_user_id': i.whoUserId,
      'day_of_month': day ?? i.dayOfMonth,
      'marked_how': i.markedHow,
      'starts_on': i.startsOn,
      'stopped_on': i.stoppedOn,
      'received_on': null,
      'visibility': i.visibility,
      'note': i.note,
      'account_ref': i.accountRef,
      'goal_ref': i.goalRef,
      'paid_for': i.paidFor,
      'paid_for_from': i.paidForFrom,
      'created_at': i.createdAt.toUtc().toIso8601String(),
      'created_by': i.createdBy,
      'updated_at': at.toUtc().toIso8601String(),
      'updated_by': by,
    };

// -----------------------------------------------------------------------------
// What Income, Money, Reports and Home show
// -----------------------------------------------------------------------------

typedef _Dump = Map<String, List<Map<String, Object?>>>;

Future<_Dump> _dump(AppDatabase db) async {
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
      t: (await db.customSelect('SELECT * FROM "$t" ORDER BY rowid;').get()).map((r) => r.data).toList(),
  };
}

Future<String Function(Map<String, Object?>)> _keyOf(AppDatabase db, String table) async {
  final pk = [
    for (final c in await db.customSelect("PRAGMA table_info('$table');").get())
      if (c.read<int>('pk') > 0) c.read<String>('name'),
  ];
  return (Map<String, Object?> r) => (pk.isEmpty ? r.keys : pk).map((k) => '$k=${r[k]}').join('|');
}

/// Tables a Phase 11 income or photo change may write besides the incomes.
const _bookkeeping = <String>{
  'local_outbox_events',
  'local_applied_events',
  'local_activity_events',
  'local_deleted_tombstones',
};

class _Rows {
  final List<LocalExpense> expenses;
  final List<LocalSubscription> subs;
  final List<LocalCommitmentPayment> payments;
  final List<LocalBudgetMonth> budgets;
  final List<LocalIncome> incomes;
  final List<LocalIncomeAmount> amounts;
  final List<LocalIncomeReceipt> receipts;
  _Rows(this.expenses, this.subs, this.payments, this.budgets, this.incomes, this.amounts, this.receipts);

  /// The same rows without income [id].
  _Rows without(String id) => _Rows(
        expenses,
        subs,
        payments,
        budgets,
        [for (final i in incomes) if (i.id != id) i],
        [for (final a in amounts) if (a.incomeId != id) a],
        [for (final r in receipts) if (r.incomeId != id) r],
      );
}

Future<_Rows> _rows(AppDatabase db) async => _Rows(
      await db.select(db.localExpenses).get(),
      await db.select(db.localSubscriptions).get(),
      await db.select(db.localCommitmentPayments).get(),
      await db.select(db.localBudgetMonths).get(),
      await db.select(db.localIncomes).get(),
      await db.select(db.localIncomeAmounts).get(),
      await db.select(db.localIncomeReceipts).get(),
    );

/// Every figure Income, Money, Reports and Home show, January 2026 to March
/// 2027 (the same readers as V3.10i).
List<Object?> _figures(_Rows r) {
  final out = <Object?>[];
  for (var m = 0; m < 15; m++) {
    final month = formatIncomeMonthKey(DateTime(2026, 1 + m));
    final f = computeMonthIncomeFigures(
      month: month,
      today: _today,
      incomes: r.incomes,
      amounts: r.amounts,
      receipts: r.receipts,
      currentUserId: _saba,
      partnerUserId: _ancy,
      partnerLabel: 'Ancy',
    );
    out.addAll([
      month,
      f.incomeThisMonth,
      f.expectedThisMonth,
      f.regularPay,
      f.countLine,
      f.whoEarnsWhat,
      [for (final i in f.landedItems) (i.titleLabel, i.subtitleLabel, i.visibleAmount, i.paidForLabel)],
      [for (final i in f.expectedItems) (i.titleLabel, i.subtitleLabel, i.visibleAmount, i.paidForLabel)],
      computePayPlan(regularPay: f.regularPay, bills: 42000, loans: 63800, spendBudget: 60000, savings: 20000),
    ]);
    final rep = reportFor(
      month: month,
      now: DateTime(2027, 4, 3),
      expenses: r.expenses,
      budgetRows: r.budgets,
      incomes: r.incomes,
      incomeAmounts: r.amounts,
      incomeReceipts: r.receipts,
      subscriptions: r.subs,
      currentUserId: _saba,
      partnerUserId: _ancy,
    );
    final ie = rep.incomeAndExpenses;
    out.addAll([ie.income, ie.incomeSubtitle, ie.expenses, ie.spends, ie.bills, ie.loans, ie.left, rep.leftOverAmount]);
    final bills = computeBillsOverview(subscriptions: r.subs, payments: r.payments, month: month, now: _today);
    out.addAll([
      bills.billsPerMonth, bills.leftThisMonth, bills.paidSoFarThisMonth,
      bills.totalThisMonth, bills.toGoCount, bills.paidCount,
      formatGiveItAJobPaydayStamp(month: month, now: _today, incomes: r.incomes),
    ]);
  }
  out.add(computePayday(
    today: _today,
    incomes: r.incomes,
    amounts: r.amounts,
    receipts: r.receipts,
    currentUserId: _saba,
    partnerUserId: _ancy,
  ));
  return out;
}

double _regularPay(_Rows r, String month) => computeMonthIncomeFigures(
      month: month,
      today: _today,
      incomes: r.incomes,
      amounts: r.amounts,
      receipts: r.receipts,
      currentUserId: _saba,
      partnerUserId: _ancy,
      partnerLabel: 'Ancy',
    ).regularPay;

/// Ids per kind, for "nothing lost".
Future<Map<String, Set<String>>> _ids(AppDatabase db) async {
  final subs = await db.select(db.localSubscriptions).get();
  return {
    'spends': {for (final e in await db.select(db.localExpenses).get()) e.id},
    'bills': {for (final s in subs) if (s.kind != 'loan' && s.category != 'SIP') s.id},
    'loans': {for (final s in subs) if (s.kind == 'loan') s.id},
    'sips': {for (final s in subs) if (s.category == 'SIP') s.id},
    'incomes': {for (final i in await db.select(db.localIncomes).get()) i.id},
    'saving_entries': {for (final e in await db.select(db.localSavingEntries).get()) e.id},
    'saving_goals': {for (final g in await db.select(db.localSavingGoals).get()) g.id},
  };
}

Uint8List _jpeg(int seed, {int w = 120, int h = 90}) {
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    p
      ..r = (p.x + seed * 40) % 256
      ..g = (p.y + seed * 20) % 256
      ..b = (seed * 60) % 256;
  }
  return shrinkHomePhotoSync(img.encodeJpg(im, quality: 90))!;
}

/// Captures debugPrint for the test; returns the lines.
List<String> _captureLogs() {
  final logs = <String>[];
  final old = debugPrint;
  debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
  addTearDown(() => debugPrint = old);
  return logs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3CategorySettingsNotifier.resetTestState();
    V3HomePhotoNotifier.resetTestState();
    dir = await Directory.systemTemp.createTemp('cove_v311g_');
    addTearDown(() => dir.delete(recursive: true));
  });

  test('1. a lived-in v22 phone with a hidden income and a V3.10d Home photo, '
      'opened by beta 3: nothing lost, the income is back, every figure right, '
      'the photo is first', () async {
    final file = await _v22Copy(dir, 'saba.sqlite');
    final docs = Directory('${dir.path}/docs')..createSync();

    // --- On beta 2: a salary from 20 Nov paid on the 25th, a raise, then a
    //     beta-2 edit moves "Comes in on" to the 1st: November is hidden.
    var p = await _Phone.open(file, docs, _saba);
    await p.income.addMonthlyIncome(
      id: 'inc_new', name: 'Studio salary', amount: 150000, dayOfMonth: 25,
      startsOn: '2026-11-20', nowOverride: _t(1),
    );
    await p.income.editMonthlyIncome(
      id: 'inc_new', amount: 160000, newAmountFrom: '2027-01-01', nowOverride: _t(2),
    );
    final good = _figures(await _rows(p.db));
    expect(_regularPay(await _rows(p.db), '2026-11'), greaterThan(150000));
    final hiddenRow = (await p.db.getIncome('inc_new'))!;
    await _at(3, () => p.engine.dispatchLocalEvent(
          eventType: IncomeEventTypes.updated,
          payload: _beta2Edit(hiddenRow, _t(3), _saba, day: 1),
          homeId: _home,
        ));
    final hidden = await _rows(p.db);
    expect(_figures(hidden), isNot(equals(good)), reason: 'November is hidden on beta 2');
    expect(
      _regularPay(hidden, '2026-11'),
      _regularPay((await _rows(p.db)).without('inc_new'), '2026-11'),
      reason: 'the salary does not count in November',
    );
    // The Home photo as V3.10d left it: one sealed file, no order.
    final photoBytes = _jpeg(7);
    final photoDir = Directory('${docs.path}/cove_private/home/$_home')..createSync(recursive: true);
    File('${photoDir.path}/photo_5000_legacyid.cvf')
        .writeAsBytesSync(PaperCrypto.seal(PaperCrypto.fileKey(_homeKey), photoBytes));
    await p.close();

    // --- The install: beta 3 opens the same file.
    p = await _Phone.open(file, docs, _saba);
    final before = await _dump(p.db);
    final rowsBefore = before.values.fold<int>(0, (n, t) => n + t.length);
    expect(rowsBefore, greaterThan(1300));
    expect(before['local_expenses']!.length, greaterThan(300));
    expect(before['local_mood_attachments'], isNotEmpty);
    expect(before['local_paper_files'], isNotEmpty);

    final logs = _captureLogs();
    final counts = await _at(10, () => p.engine.repairHiddenIncomesOnce(homeId: _home));
    expect(counts?.repaired, 1);
    expect(counts?.hidden, 1);
    final repairLines = logs.where((l) => l.startsWith('[IncomeRepair]')).toList();
    expect(repairLines, hasLength(1));
    for (final l in repairLines) {
      expect(l, isNot(contains('Studio')));
      expect(l, isNot(contains('150000')));
      expect(l, isNot(contains('inc_new')));
    }

    // Every row of every table kept; only the hidden income's row changed.
    final after = await _dump(p.db);
    expect(after.keys.toSet(), before.keys.toSet());
    for (final t in before.keys) {
      final key = await _keyOf(p.db, t);
      final a = {for (final r in after[t]!) key(r)};
      final b = {for (final r in before[t]!) key(r)};
      expect(a.containsAll(b), isTrue, reason: '$t lost ${b.difference(a).take(3)}');
      if (before[t].toString() == after[t].toString()) continue;
      expect({'local_incomes', ..._bookkeeping}, contains(t), reason: '$t moved');
    }
    final incBefore = {for (final r in before['local_incomes']!) r['id']: r};
    for (final r in after['local_incomes']!) {
      final was = incBefore[r['id']]!;
      if (r['id'] != 'inc_new') {
        expect(r.toString(), was.toString(), reason: '${r['id']} untouched');
        continue;
      }
      expect(r['day_of_month'], 25, reason: 'the day it had before the beta-2 edit');
      expect(r['starts_on'], '2026-11-20');
      for (final k in r.keys.where((k) => !{'day_of_month', 'updated_at', 'updated_by'}.contains(k))) {
        expect(r[k], was[k], reason: 'inc_new.$k');
      }
    }

    // Every figure on Income, Money, Reports and Home as before the hiding edit.
    expect(_figures(await _rows(p.db)), equals(good));

    // The V3.10d photo reads as the first photo, unchanged.
    final held = await p.photos.photos(_home);
    expect(held.first.id, 'legacyid');
    expect(await p.photos.readBytes(_home), photoBytes);
    await _settle();
    expect(p.container.read(v3HomePhotoProvider).photos.first.id, 'legacyid');

    // Once only, and a second start changes nothing more.
    expect(await p.engine.repairHiddenIncomesOnce(homeId: _home), isNull);
    await p.close();
    p = await _Phone.open(file, docs, _saba);
    expect(await _dump(p.db), equals(after));
    await p.close();
  });

  test('2. a start-date change and a complete delete (and Undo) of one salary '
      'leave every other figure and row identical', () async {
    final file = await _v22Copy(dir, 'saba.sqlite');
    final docs = Directory('${dir.path}/docs')..createSync();
    final p = await _Phone.open(file, docs, _saba);
    addTearDown(p.close);
    const id = 'inc_m0'; // from 28 Jan 2026 at 3.2L, raised to 3.45L from Sep
    const untouched = <String>{
      'local_expenses', 'local_subscriptions', 'local_commitment_payments',
      'local_budget_months', 'local_saving_entries', 'local_saving_goals',
      'local_saving_plans', 'local_saving_values', 'local_accounts',
    };
    final dump0 = await _dump(p.db);
    final rows0 = await _rows(p.db);
    final all0 = _figures(rows0);
    final others0 = _figures(rows0.without(id));
    final ids0 = await _ids(p.db);

    Future<void> otherRowsSame() async {
      final d = await _dump(p.db);
      for (final t in untouched) {
        expect(d[t].toString(), dump0[t].toString(), reason: t);
      }
      final rows = await _rows(p.db);
      expect(
        [for (final i in rows.incomes) if (i.id != id) '${i.id}|${i.dayOfMonth}|${i.startsOn}|${i.stoppedOn}|${i.name}'],
        [for (final i in rows0.incomes) if (i.id != id) '${i.id}|${i.dayOfMonth}|${i.startsOn}|${i.stoppedOn}|${i.name}'],
      );
      expect(
        [for (final a in rows.amounts) if (a.incomeId != id) '${a.incomeId}@${a.effectiveFrom}=${a.amount}'],
        [for (final a in rows0.amounts) if (a.incomeId != id) '${a.incomeId}@${a.effectiveFrom}=${a.amount}'],
      );
      expect(_figures(rows.without(id)), equals(others0), reason: 'every other income reads the same');
    }

    // Later start: January and February drop, nothing else.
    final later = await p.income.editMonthlyIncome(id: id, startsOn: '2026-03-28', nowOverride: _t(1));
    await otherRowsSame();
    var rows = await _rows(p.db);
    expect(_regularPay(rows0, '2026-01') - _regularPay(rows, '2026-01'), 320000);
    expect(_regularPay(rows0, '2026-02') - _regularPay(rows, '2026-02'), 320000);
    for (final m in ['2026-03', '2026-09', '2026-12', '2027-02']) {
      expect(_regularPay(rows, m), _regularPay(rows0, m), reason: m);
    }
    await later.undo();
    expect(_figures(await _rows(p.db)), equals(all0));
    await otherRowsSame();

    // Earlier start: December 2025 starts to count at the first amount.
    final earlier = await p.income.editMonthlyIncome(id: id, startsOn: '2025-12-28', nowOverride: _t(2));
    await otherRowsSame();
    await earlier.undo();
    expect(_figures(await _rows(p.db)), equals(all0));

    // Delete completely: every total is the home without this salary.
    final del = await p.income.deleteMonthlyIncome(id: id, nowOverride: _t(3));
    expect(await p.db.getIncome(id), isNull);
    expect(await p.db.getIncomeAmounts(id), isEmpty);
    expect(await p.db.getIncomeReceipts(id), isEmpty);
    expect(_figures(await _rows(p.db)), equals(others0));
    await otherRowsSame();
    final idsDel = await _ids(p.db);
    expect(idsDel['incomes'], ids0['incomes']!.difference({id}));
    for (final k in ids0.keys.where((k) => k != 'incomes')) {
      expect(idsDel[k], ids0[k], reason: k);
    }

    // Undo: everything back.
    await del.undo();
    rows = await _rows(p.db);
    expect(_figures(rows), equals(all0));
    expect(
      [for (final a in rows.amounts) if (a.incomeId == id) '${a.effectiveFrom}=${a.amount}'],
      [for (final a in rows0.amounts) if (a.incomeId == id) '${a.effectiveFrom}=${a.amount}'],
    );
    expect(
      [for (final r in rows.receipts) if (r.incomeId == id) '${r.month}:${r.state}:${r.amount}'],
      [for (final r in rows0.receipts) if (r.incomeId == id) '${r.month}:${r.state}:${r.amount}'],
    );
    await otherRowsSame();
    expect(await _ids(p.db), equals(ids0));
  });

  test('3. a beta-2 phone and a beta-3 phone exchange income edits, a start '
      'date, a delete and Home photo set, remove and order, both ways: no '
      'crash, nothing lost', () async {
    final seed = await _v22Copy(dir, 'seed.sqlite');
    final sFile = seed.copySync('${dir.path}/saba.sqlite');
    final aFile = seed.copySync('${dir.path}/ancy.sqlite');
    final s = await _Phone.open(sFile, Directory('${dir.path}/s')..createSync(), _saba);
    final a = await _Phone.open(aFile, Directory('${dir.path}/a')..createSync(), _ancy, beta2: true);
    addTearDown(s.close);
    addTearDown(a.close);
    final logs = _captureLogs();
    final seeded = await _ids(s.db);
    expect(await _ids(a.db), equals(seeded));

    // beta 3 -> beta 2: a raise, a start date and a complete delete.
    await s.income.editMonthlyIncome(
      id: 'inc_m1', amount: 200000, newAmountFrom: '2027-01-01', nowOverride: _t(1),
    );
    await s.income.editMonthlyIncome(id: 'inc_m4', startsOn: '2026-06-15', nowOverride: _t(2));
    await s.income.deleteMonthlyIncome(id: 'inc_m2', nowOverride: _t(3));
    // beta 2 -> beta 3: a rename as beta 2 sent it, and a late edit to the
    // salary the other phone deleted (made before it heard).
    final m3 = (await a.db.getIncome('inc_m3'))!;
    final m2 = (await a.db.getIncome('inc_m2'))!;
    await _at(4, () => a.engine.dispatchLocalEvent(
          eventType: IncomeEventTypes.updated,
          payload: _beta2Edit(m3, _t(4), _ancy, name: 'Flat rent'),
          homeId: _home,
        ));
    await _at(5, () => a.engine.dispatchLocalEvent(
          eventType: IncomeEventTypes.updated,
          payload: _beta2Edit(m2, _t(5), _ancy, name: 'Old job'),
          homeId: _home,
        ));

    // Home photos: three on beta 3, reordered, one removed; one set and then
    // removed on beta 2.
    await _at(6, () => s.photoNotifier.addPhotoBytes([_jpeg(1), _jpeg(2), _jpeg(3)]));
    await _settle();
    final ids = [for (final x in await s.photos.photos(_home)) x.id];
    expect(ids, hasLength(3));
    await _at(7, () => s.photoNotifier.reorder(ids.reversed.toList()));
    await _at(8, () => s.photoNotifier.remove(ids[1]));

    await _at(9, () => _deliver(s, a));
    await _at(9, () => _deliver(a, s));

    // The beta-2 phone shows one photo (the last change) and never crashed.
    final b2 = (await a.beta2!.saveLocal(_home, _jpeg(9)))!;
    for (final payload in Beta2HomePhotoStore.setPayloads(b2.$1, b2.$2)) {
      await _at(10, () => a.engine.dispatchLocalEvent(
            eventType: HomePhotoEventTypes.set, payload: payload, homeId: _home));
    }
    await _at(11, () => _deliver(a, s));
    await _settle();
    final withB2 = [for (final x in await s.photos.photos(_home)) x.id];
    expect(withB2, contains(b2.$1.id), reason: "beta 2's photo shows on beta 3");
    expect(withB2.toSet(), {ids[0], ids[2], b2.$1.id});
    final removed = (await _at(12, () => a.beta2!.removeLocal(_home)))!;
    await _at(12, () => a.engine.dispatchLocalEvent(
          eventType: HomePhotoEventTypes.removed,
          payload: Beta2HomePhotoStore.removedPayload(removed),
          homeId: _home,
        ));
    await _at(13, () => _deliver(a, s));
    await _settle();
    // A beta-2 removal names its own stamp id, not a beta-3 photo: beta 3
    // keeps its photos (none is lost to a removal it never made).
    final afterRemove = [for (final x in await s.photos.photos(_home)) x.id];
    expect(afterRemove, containsAll([ids[0], ids[2]]));

    // No inbound event failed on either phone.
    expect(logs.where((l) => l.contains('Error')), isEmpty, reason: logs.join('\n'));

    // Nothing lost: both phones hold the same records; only the deleted
    // salary is gone.
    final sIds = await _ids(s.db);
    final aIds = await _ids(a.db);
    expect(aIds, equals(sIds));
    expect(sIds['incomes'], seeded['incomes']!.difference({'inc_m2'}));
    for (final k in seeded.keys.where((k) => k != 'incomes')) {
      expect(sIds[k], seeded[k], reason: k);
    }
    // The delete holds over the later beta-2 edit on both phones.
    expect(await s.db.getIncome('inc_m2'), isNull);
    expect(await a.db.getIncome('inc_m2'), isNull);
    // Each change arrived on the other phone.
    for (final db in [s.db, a.db]) {
      expect((await db.getIncome('inc_m3'))!.name, 'Flat rent');
      expect((await db.getIncome('inc_m4'))!.startsOn, '2026-06-15');
      expect(
        [for (final x in await db.getIncomeAmounts('inc_m1')) '${x.effectiveFrom}=${x.amount}'],
        contains('2027-01-01=200000.0'),
      );
    }
    // Both phones read the same figures.
    expect(_figures(await _rows(a.db)), equals(_figures(await _rows(s.db))));
  });

  test('4. Phase 11 relay files: no migration; notify-partner changed for '
      'home_photo_order (none applied from here)', () {
    final r = Process.runSync('git', [
      // Pinned to the alpha.8 release (V3.18a adds a Phase 18 migration).
      'diff', '--name-only', '7f6e5d03', 'f5473cd8', '--', 'supabase/migrations', 'supabase/functions',
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    final changed = (r.stdout as String).split('\n').where((l) => l.trim().isNotEmpty).toSet();
    expect(changed, {'supabase/functions/notify-partner/index.ts'});
    final fn = File('supabase/functions/notify-partner/index.ts').readAsStringSync();
    expect(fn, contains('"home_photo_order"'));
  });
}
