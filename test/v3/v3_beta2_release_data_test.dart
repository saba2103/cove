// V3.10j item 2: the beta.2 real-data check. A copy of a lived-in v21 phone
// (real v2 and v3 rows from V3.10i's fixture, plus sealed paper photos on
// disk) is opened by v22, as the phone will be after `adb install -r`. Then,
// on that copy: the shared Home photo, a salary paid for the month after, a
// renamed and a removed category, an edited SIP and a paper preview. Nothing
// that was there before is lost, and a second start keeps every change.
import 'dart:io';
import 'dart:typed_data';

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
import 'package:cove/v3/documents/documents_providers.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/home_photo_image.dart';
import 'package:cove/v3/home/home_photo_store.dart';
import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/more/more_files.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import 'v3_phase10_release_data_test.dart' show seedV21Phone;

const String _home = 'home_1';
const String _you = 'user_saba';
const String _ancy = 'user_ancy';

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
      t: (await db.customSelect('SELECT * FROM "$t" ORDER BY rowid;').get())
          .map((r) => r.data)
          .toList(),
  };
}

/// A row's primary key (the whole row for a table without one).
Future<String Function(Map<String, Object?>)> _keyOf(AppDatabase db, String table) async {
  final pk = [
    for (final c in await db.customSelect("PRAGMA table_info('$table');").get())
      if (c.read<int>('pk') > 0) c.read<String>('name'),
  ];
  return (Map<String, Object?> r) => (pk.isEmpty ? r.keys : pk).map((k) => '$k=${r[k]}').join('|');
}

Uint8List _jpeg(int seed, {int w = 320, int h = 240}) {
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    p
      ..r = (p.x + seed) % 256
      ..g = p.y % 256
      ..b = 90;
  }
  return img.encodeJpg(im, quality: 90);
}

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
  @override
  AsyncValue<CoveUser?> build() =>
      const AsyncValue.data(CoveUser(id: _you, email: 'saba@cove.app', displayName: 'Saba'));
}

class _HomeId extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _Partner extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() => const PartnerProfileState(userId: _ancy, displayName: 'Ancy');
}

final DateTime _today = DateTime(2026, 12, 5, 10);

Future<T> _at<T>(int minute, Future<T> Function() body) =>
    withClock(Clock.fixed(DateTime.utc(2026, 12, 5, 10, minute)), body);

/// The app on the copy: the real stores over the file database and folders.
ProviderContainer _app(AppDatabase db, _Keys keys, Directory docs) {
  final crypto = SodiumCryptoService();
  final store = LocalStateStoreImpl(
    db,
    homePhotoStore: HomePhotoStore(
      keyStore: keys,
      root: () async => Directory('${docs.path}/cove_private'),
    ),
  );
  final events = EventStoreImpl(db: db, cryptoService: crypto);
  final engine = SyncEngineImpl(
    eventStore: events,
    localStateStore: store,
    encryptionService: crypto,
    keyStore: keys,
    getCurrentUserId: () => _you,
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
    authProvider.overrideWith(_Auth.new),
    partnerProfileProvider.overrideWith(_Partner.new),
    homeClockNowProvider.overrideWithValue(_today),
    v3PhotoDocumentsDirProvider.overrideWithValue(() async => docs),
    v3PaperFilesRootProvider.overrideWithValue(() async => Directory('${docs.path}/private')),
  ]);
  addTearDown(() async {
    await engine.stop();
    c.dispose();
  });
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3CategorySettingsNotifier.resetTestState();
  });

  test('a lived-in v21 copy opened by v22 loses nothing, and the Phase 10 '
      'changes work on it', () async {
    final dir = await Directory.systemTemp.createTemp('cove_v310j_real_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/cove_db.sqlite');
    final docs = Directory('${dir.path}/docs')..createSync();
    final papersRoot = Directory('${docs.path}/private')..createSync();

    final crypto = SodiumCryptoService();
    final keys = _Keys();
    await keys.saveKey(_home, crypto.generateHomeKey());

    // The v21 phone, with paper_0's two photos sealed on disk as V3.8g wrote
    // them, copied to a file.
    final raw = (await SchemaVerifier(GeneratedHelper()).schemaAt(21)).rawDatabase as dynamic;
    seedV21Phone(raw);
    final fileKey = PaperCrypto.fileKey((await keys.getKey(_home))!);
    final pagePhotos = <String, Uint8List>{};
    for (final r in raw.select("SELECT * FROM local_paper_files WHERE version_id = 'ver_0';")
        as Iterable) {
      final row = Map<String, Object?>.from(r as Map);
      final bytes = _jpeg(row['position'] as int);
      final f = moreFileAt(papersRoot, row['local_path'] as String);
      await f.parent.create(recursive: true);
      await f.writeAsBytes(await PaperCrypto.sealInBackground(fileKey, bytes));
      pagePhotos[row['id'] as String] = bytes;
    }
    expect(pagePhotos, hasLength(2));
    raw.execute("VACUUM INTO '${file.path}';");
    raw.close();

    // The install: v22 opens the copy.
    var db = AppDatabase(NativeDatabase(file));
    expect(
      (await db.customSelect('PRAGMA user_version;').getSingle()).read<int>('user_version'),
      22,
    );
    final before = await _dump(db);
    final rowsBefore = before.values.fold<int>(0, (n, t) => n + t.length);
    expect(rowsBefore, greaterThan(1300));
    final spendsBefore = {for (final e in await db.select(db.localExpenses).get()) e.id: e};
    var c = _app(db, keys, docs);
    c.listen(v3HomePhotoProvider, (_, _) {});

    // 1. The Home photo: set, sealed on this phone, sent to the other.
    final photo = shrinkHomePhotoSync(_jpeg(9, w: 1200, h: 900))!;
    final path = await _at(1, () => c.read(v3HomePhotoProvider.notifier).savePhotoBytes(photo));
    expect(path, isNotNull);
    expect(PaperCrypto.isSealed(await File(path!).readAsBytes()), isTrue);
    expect(await c.read(v3HomePhotoStoreProvider).readBytes(_home), photo);
    final outbox = {for (final o in await db.select(db.localOutboxEvents).get()) o.eventType};
    expect(outbox, contains(HomePhotoEventTypes.set));

    // 2. A salary paid for the month after: 28 Dec counts for January.
    await _at(2, () => c.read(incomeControllerProvider).addMonthlyIncome(
          id: 'inc_beta2', amount: 160000, dayOfMonth: 28, startsOn: '2026-11-28',
          paidFor: IncomePaidFor.nextMonth, nowOverride: DateTime.utc(2026, 12, 5, 10, 2),
        ));
    final salary = (await db.getIncome('inc_beta2'))!;
    expect(salary.paidFor, 'next_month');
    expect(incomeCreditMonthFor(income: salary, month: '2027-01'), '2026-12');
    Future<MonthIncomeFigures> figures(String month, DateTime now) async => computeMonthIncomeFigures(
          month: month,
          today: now,
          incomes: await db.select(db.localIncomes).get(),
          amounts: await db.select(db.localIncomeAmounts).get(),
          receipts: await db.select(db.localIncomeReceipts).get(),
          currentUserId: _you,
          partnerUserId: _ancy,
          partnerLabel: 'Ancy',
        );
    final jan = await figures('2027-01', _today);
    final janSalary = jan.expectedItems.where((i) => i.paidForLabel != null).toList();
    expect(janSalary, isNotEmpty, reason: 'January expects the salary paid for it');
    // The old salaries still read the same month.
    for (final i in await db.select(db.localIncomes).get()) {
      if (i.id != 'inc_beta2') expect(i.paidFor, 'same_month', reason: i.id);
    }

    // 3. Rename a category with spends, a bill and a budget; remove another
    //    with its spends moved.
    final books = spendsBefore.values.where((e) => e.category == 'Books').map((e) => e.id).toSet();
    final pets = spendsBefore.values.where((e) => e.category == 'Pets').map((e) => e.id).toSet();
    expect(books, isNotEmpty);
    expect(pets, isNotEmpty);
    await _at(3, () => c.read(v3CategoryEditorProvider).rename('Books', 'Reading'));
    await _at(4, () => c.read(v3CategoryEditorProvider).remove('Pets', moveTo: 'Gifts'));
    final spendsAfter = {for (final e in await db.select(db.localExpenses).get()) e.id: e};
    for (final id in books) {
      expect(spendsAfter[id]!.category, 'Reading', reason: id);
    }
    for (final id in pets) {
      expect(spendsAfter[id]!.category, 'Gifts', reason: id);
    }
    expect((await db.getSubscriptionById('sub_kindle'))!.category, 'Reading');

    // 4. Edit a SIP.
    final sipBefore = (await db.getSubscriptionById('sip_0'))!;
    final edit = await _at(5, () => c.read(savingsRepositoryProvider).editSip(
          subscriptionId: 'sip_0', amount: 7500, nowOverride: DateTime.utc(2026, 12, 5, 10, 5),
        ));
    expect(edit, isNotNull);
    final sipAfter = (await db.getSubscriptionById('sip_0'))!;
    expect((sipAfter.amount, sipAfter.name, sipAfter.category), (7500, sipBefore.name, 'SIP'));

    // 5. A paper's preview: the page's own reader opens both photos.
    final files = await (db.select(db.localPaperFiles)..where((t) => t.versionId.equals('ver_0'))).get();
    for (final f in files) {
      final bytes = await c.read(v3PaperFileStoreProvider).read(f, homeId: _home);
      expect(bytes, pagePhotos[f.id], reason: f.id);
      expect(img.decodeJpg(bytes), isNotNull, reason: '${f.id} shows as a photo');
    }

    // Nothing lost: every row that was there is still there. Only the rows
    // the steps above meant to change differ.
    final after = await _dump(db);
    expect(after.keys.toSet(), before.keys.toSet());
    final changedTables = <String>{};
    for (final t in before.keys) {
      final key = await _keyOf(db, t);
      final a = {for (final r in after[t]!) key(r)};
      final b = {for (final r in before[t]!) key(r)};
      expect(a.containsAll(b), isTrue, reason: '$t lost ${b.difference(a).take(3)}');
      if (before[t].toString() != after[t].toString()) {
        changedTables.add(t);
      }
    }
    expect(
      changedTables.difference({
        'local_expenses', 'local_subscriptions', 'local_budget_months', 'local_incomes',
        'local_income_amounts', 'local_outbox_events', 'local_applied_events',
        'local_activity_events', // the feed lines for these changes
        'local_deleted_tombstones', // the SIP edit's last-writer stamp
      }),
      isEmpty,
      reason: 'no other table moved',
    );
    for (final e in spendsBefore.values) {
      final now = spendsAfter[e.id]!;
      expect((now.amount, now.title, now.expenseDate, now.paidBy, now.splitRatio),
          (e.amount, e.title, e.expenseDate, e.paidBy, e.splitRatio),
          reason: e.id);
    }

    // A second start keeps every change and changes nothing more.
    c.dispose();
    await db.close();
    db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(await _dump(db), equals(after));
    c = _app(db, keys, docs);
    expect(await c.read(v3HomePhotoStoreProvider).readBytes(_home), photo);
    expect((await db.getIncome('inc_beta2'))!.paidFor, 'next_month');
    expect((await db.getSubscriptionById('sip_0'))!.amount, 7500);
    expect(papersRoot.listSync(recursive: true).where((f) => f.path.endsWith('.part')), isEmpty);
  });
}
