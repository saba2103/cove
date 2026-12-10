// V3.11h item 2: the beta.3 real-data check. One copy of a lived-in v22 phone
// (V3.10i's v2 and v3 rows, with sealed paper photos on disk, a V3.10d Home
// photo, and a salary hidden by a beta-2 "Comes in on" edit) goes through
// what the phone does after `adb install -r`, in order, on the same file:
//   the repair brings the hidden salary back; a salary's start date is
//   edited; a monthly income is deleted and Undone; several Home photos are
//   added, reordered and one removed; a second start keeps every change and
//   nothing that was there before is lost.
// Then, on that copy, a paper page marks the window secure and its photo
// shows the loader before the picture.
import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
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
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/home_photo_image.dart';
import 'package:cove/v3/home/home_photo_store.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/more/more_files.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_photo_loading.dart';
import 'package:cove/v3/widgets/v3_secure_screen.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import '../golden/golden_harness.dart' show loadV3GoldenAssets;
import 'v3_phase10_release_data_test.dart' show seedV21Phone;
import 'paper_sheet_harness.dart';

const String _home = 'home_1';
const String _saba = 'user_saba';
const String _ancy = 'user_ancy';
final Uint8List _homeKey = Uint8List.fromList(List<int>.generate(32, (i) => 40 + i));
final DateTime _today = DateTime(2026, 12, 5, 10);

DateTime _t(int minute) => DateTime.utc(2026, 12, 5, 10, minute);
Future<T> _at<T>(int minute, Future<T> Function() body) => withClock(Clock.fixed(_t(minute)), body);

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
      const AsyncValue.data(CoveUser(id: _saba, email: 'saba@cove.app', displayName: 'Saba'));
}

class _HomeId extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

class _Partner extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() => const PartnerProfileState(userId: _ancy, displayName: 'Ancy');
}

class _Lock implements DeviceLock {
  @override
  Future<bool> hasScreenLock() async => true;
  @override
  Future<bool> authenticate(String reason) async => true;
}

/// The app on the copy: the real stores over the file database and folders.
class _App {
  final AppDatabase db;
  final SyncEngineImpl engine;
  final ProviderContainer c;
  final HomePhotoStore photos;
  _App(this.db, this.engine, this.c, this.photos);

  static Future<_App> open(File file, Directory docs, _Keys keys, {Future<void>? papersReady}) async {
    final db = AppDatabase(NativeDatabase(file));
    final crypto = SodiumCryptoService();
    final photos = HomePhotoStore(keyStore: keys, root: () async => Directory('${docs.path}/cove_private'));
    final store = LocalStateStoreImpl(db, homePhotoStore: photos);
    final events = EventStoreImpl(db: db, cryptoService: crypto);
    final engine = SyncEngineImpl(
      eventStore: events,
      localStateStore: store,
      encryptionService: crypto,
      keyStore: keys,
      getCurrentUserId: () => _saba,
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
      v3PaperFilesRootProvider.overrideWithValue(() async {
        // A slow phone: the paper's files open only when [papersReady] lands.
        if (papersReady != null) await papersReady;
        return Directory('${docs.path}/private');
      }),
      v3HomeHeaderProvider.overrideWithValue(const V3HomeHeaderData(
        viewer: V3AvatarPerson(name: 'Saba'),
        partner: V3AvatarPerson(name: 'Ancy'),
        currentUserId: _saba,
        partnerUserId: _ancy,
      )),
      deviceLockProvider.overrideWithValue(_Lock()),
      paperLockIsWebProvider.overrideWithValue(false),
    ]);
    c.listen(v3HomePhotoProvider, (_, _) {});
    return _App(db, engine, c, photos);
  }

  IncomeController get income => c.read(incomeControllerProvider);
  V3HomePhotoNotifier get photo => c.read(v3HomePhotoProvider.notifier);

  Future<void> close() async {
    await engine.stop();
    c.dispose();
    await db.close();
  }
}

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

Uint8List _jpeg(int seed, {int w = 160, int h = 120}) {
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    p
      ..r = (p.x + seed * 40) % 256
      ..g = (p.y + seed * 20) % 256
      ..b = (seed * 60) % 256;
  }
  return shrinkHomePhotoSync(img.encodeJpg(im, quality: 90))!;
}

double _regularPay(List<LocalIncome> incomes, List<LocalIncomeAmount> amounts,
        List<LocalIncomeReceipt> receipts, String month) =>
    computeMonthIncomeFigures(
      month: month,
      today: _today,
      incomes: incomes,
      amounts: amounts,
      receipts: receipts,
      currentUserId: _saba,
      partnerUserId: _ancy,
      partnerLabel: 'Ancy',
    ).regularPay;

Future<double> _pay(AppDatabase db, String month, {String? without}) async {
  final inc = [for (final i in await db.select(db.localIncomes).get()) if (i.id != without) i];
  final am = [for (final a in await db.select(db.localIncomeAmounts).get()) if (a.incomeId != without) a];
  final rc = [for (final r in await db.select(db.localIncomeReceipts).get()) if (r.incomeId != without) r];
  return _regularPay(inc, am, rc, month);
}

/// The lived-in v21 seed with paper_2's two photos sealed on disk, opened
/// once by v22 (as beta 2 left it), at [file].
Future<Map<String, Uint8List>> _v22Phone(File file, Directory docs) async {
  final papersRoot = Directory('${docs.path}/private')..createSync(recursive: true);
  final raw = (await SchemaVerifier(GeneratedHelper()).schemaAt(21)).rawDatabase as dynamic;
  seedV21Phone(raw);
  final fileKey = PaperCrypto.fileKey(_homeKey);
  final pages = <String, Uint8List>{};
  for (final r in raw.select("SELECT * FROM local_paper_files WHERE version_id = 'ver_2';") as Iterable) {
    final row = Map<String, Object?>.from(r as Map);
    final bytes = _jpeg(10 + (row['position'] as int), w: 400, h: 300);
    final f = moreFileAt(papersRoot, row['local_path'] as String);
    await f.parent.create(recursive: true);
    await f.writeAsBytes(PaperCrypto.seal(fileKey, bytes));
    pages[row['id'] as String] = bytes;
  }
  raw.execute("VACUUM INTO '${file.path}';");
  raw.close();
  final db = AppDatabase(NativeDatabase(file));
  expect((await db.customSelect('PRAGMA user_version;').getSingle()).read<int>('user_version'), 23);
  await db.close();
  return pages;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3CategorySettingsNotifier.resetTestState();
    V3HomePhotoNotifier.resetTestState();
  });

  test('a lived-in v22 copy after the beta-3 install: the hidden salary is '
      'repaired, a start date edits, a delete Undoes, several Home photos '
      'work, and nothing is lost', () async {
    final dir = await Directory.systemTemp.createTemp('cove_v311h_real_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/cove_db.sqlite');
    final docs = Directory('${dir.path}/docs')..createSync();
    final keys = _Keys();
    await keys.saveKey(_home, _homeKey);
    await _v22Phone(file, docs);

    // --- Beta 2 on this phone: a salary from 20 Nov paid on the 25th, then
    //     a beta-2 "Comes in on the 1st" edit hides November (V3.11b).
    var app = await _App.open(file, docs, keys);
    await app.income.addMonthlyIncome(
      id: 'inc_new', name: 'Studio salary', amount: 150000, dayOfMonth: 25,
      startsOn: '2026-11-20', nowOverride: _t(1),
    );
    final novGood = await _pay(app.db, '2026-11');
    final row = (await app.db.getIncome('inc_new'))!;
    await _at(2, () => app.engine.dispatchLocalEvent(
          eventType: IncomeEventTypes.updated,
          payload: <String, dynamic>{
            'id': row.id, 'home_id': row.homeId, 'name': row.name, 'kind': 'monthly',
            'category': row.category, 'source': row.source, 'who_user_id': row.whoUserId,
            'day_of_month': 1, 'marked_how': row.markedHow, 'starts_on': row.startsOn,
            'stopped_on': row.stoppedOn, 'received_on': null, 'visibility': row.visibility,
            'note': row.note, 'account_ref': row.accountRef, 'goal_ref': row.goalRef,
            'paid_for': row.paidFor, 'paid_for_from': row.paidForFrom,
            'created_at': row.createdAt.toUtc().toIso8601String(), 'created_by': row.createdBy,
            'updated_at': _t(2).toUtc().toIso8601String(), 'updated_by': _saba,
          },
          homeId: _home,
        ));
    expect(await _pay(app.db, '2026-11'), await _pay(app.db, '2026-11', without: 'inc_new'),
        reason: 'hidden on beta 2');
    // The V3.10d Home photo: one sealed file.
    final legacy = _jpeg(7);
    final photoDir = Directory('${docs.path}/cove_private/home/$_home')..createSync(recursive: true);
    File('${photoDir.path}/photo_5000_legacyid.cvf')
        .writeAsBytesSync(PaperCrypto.seal(PaperCrypto.fileKey(_homeKey), legacy));
    await app.close();

    // --- Beta 3 opens the same file.
    app = await _App.open(file, docs, keys);
    final before = await _dump(app.db);
    expect(before.values.fold<int>(0, (n, t) => n + t.length), greaterThan(1300));
    expect(before['local_expenses']!.length, greaterThan(300));
    expect(before['local_paper_files'], isNotEmpty);
    expect(before['local_mood_attachments'], isNotEmpty);

    // 1. The hidden income is repaired.
    final counts = await _at(10, () => app.engine.repairHiddenIncomesOnce(homeId: _home));
    expect(counts?.hidden, 1);
    expect(counts?.repaired, 1);
    expect((await app.db.getIncome('inc_new'))!.dayOfMonth, 25);
    expect(await _pay(app.db, '2026-11'), novGood, reason: 'November counts again');

    // 2. A monthly salary's start date edits (later start drops Jan and Feb).
    const m0 = 'inc_m0';
    final jan0 = await _pay(app.db, '2026-01');
    final mar0 = await _pay(app.db, '2026-03');
    await app.income.editMonthlyIncome(id: m0, startsOn: '2026-03-28', nowOverride: _t(11));
    expect((await app.db.getIncome(m0))!.startsOn, '2026-03-28');
    expect(jan0 - await _pay(app.db, '2026-01'), 320000);
    expect(await _pay(app.db, '2026-03'), mar0);

    // 3. A monthly income is deleted completely, then Undone.
    const m1 = 'inc_m1';
    final amounts1 = [for (final a in await app.db.getIncomeAmounts(m1)) '${a.effectiveFrom}=${a.amount}'];
    final receipts1 = [for (final r in await app.db.getIncomeReceipts(m1)) '${r.month}:${r.state}:${r.amount}'];
    final dec0 = await _pay(app.db, '2026-12');
    final del = await app.income.deleteMonthlyIncome(id: m1, nowOverride: _t(12));
    expect(await app.db.getIncome(m1), isNull);
    expect(await app.db.getIncomeAmounts(m1), isEmpty);
    expect(await app.db.getIncomeReceipts(m1), isEmpty);
    await del.undo();
    expect(await app.db.getIncome(m1), isNotNull);
    expect([for (final a in await app.db.getIncomeAmounts(m1)) '${a.effectiveFrom}=${a.amount}'], amounts1);
    expect([for (final r in await app.db.getIncomeReceipts(m1)) '${r.month}:${r.state}:${r.amount}'], receipts1);
    expect(await _pay(app.db, '2026-12'), dec0);

    // 4. Several Home photos: the V3.10d photo is first; add four, reorder,
    //    remove one.
    final shots = [_jpeg(1), _jpeg(2), _jpeg(3), _jpeg(4)];
    final added = await _at(13, () => app.photo.addPhotoBytes(shots));
    expect(added.added, 4);
    var held = [for (final p in await app.photos.photos(_home)) p.id];
    expect(held, hasLength(5));
    expect(held.first, 'legacyid');
    final order = held.reversed.toList();
    await _at(14, () => app.photo.reorder(order));
    await _at(15, () => app.photo.remove(order[1]));
    final kept = [for (final id in order) if (id != order[1]) id];
    expect([for (final p in await app.photos.photos(_home)) p.id], kept);
    final bytesKept = {for (final id in kept) id: await app.photos.readBytes(_home, id: id)};
    expect(bytesKept['legacyid'], legacy);
    final outbox = (await app.db.select(app.db.localOutboxEvents).get()).map((e) => e.eventType).toSet();
    expect(outbox, containsAll(<String>[HomePhotoEventTypes.set, HomePhotoEventTypes.order, HomePhotoEventTypes.removed]));

    // Nothing lost: every row that was there is still there (the deleted
    // income came back with Undo).
    final after = await _dump(app.db);
    for (final t in before.keys) {
      final key = await _keyOf(app.db, t);
      final a = {for (final r in after[t]!) key(r)};
      final b = {for (final r in before[t]!) key(r)};
      expect(a.containsAll(b), isTrue, reason: '$t lost ${b.difference(a).take(3)}');
    }
    for (final t in ['local_expenses', 'local_subscriptions', 'local_commitment_payments',
        'local_budget_months', 'local_saving_entries', 'local_saving_goals', 'local_papers',
        'local_paper_files', 'local_mood_entries', 'local_mood_attachments']) {
      expect(after[t].toString(), before[t].toString(), reason: '$t untouched');
    }
    await app.close();

    // --- Second start: every change kept.
    app = await _App.open(file, docs, keys);
    expect(await _dump(app.db), equals(after));
    expect(await app.engine.repairHiddenIncomesOnce(homeId: _home), isNull, reason: 'once only');
    expect([for (final p in await app.photos.photos(_home)) p.id], kept);
    for (final id in kept) {
      expect(await app.photos.readBytes(_home, id: id), bytesKept[id], reason: id);
    }
    expect(docs.listSync(recursive: true).where((f) => f.path.endsWith('.part')), isEmpty);
    await app.close();
  });

  testWidgets('on the same kind of copy, a paper page is secure and its photo '
      'shows the loader before the picture', (tester) async {
    late Directory dir;
    late _App app;
    late Map<String, Uint8List> pages;
    final keys = _Keys();
    final slow = Completer<void>();
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('cove_v311h_paper_');
      final docs = Directory('${dir.path}/docs')..createSync();
      final file = File('${dir.path}/cove_db.sqlite');
      await keys.saveKey(_home, _homeKey);
      pages = await _v22Phone(file, docs);
      app = await _App.open(file, docs, keys, papersReady: slow.future);
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        await app.close();
        await dir.delete(recursive: true);
      });
    });
    expect(pages, hasLength(2));

    final calls = <Object?>[];
    V3SecureScreen.instance = V3SecureScreen();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(V3SecureScreen.defaultChannel, (call) async {
      calls.add(call.arguments);
      return true;
    });
    addTearDown(() =>
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(V3SecureScreen.defaultChannel, null));

    await loadV3GoldenAssets(tester);
    tester.view
      ..physicalSize = const Size(393, 852)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: app.c,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: CoveTheme.lightTheme,
        home: V3ToastHost(
          autoDismiss: false,
          child: paperSheetPreview('paper_2'),
        ),
      ),
    ));

    // The page is up and the window is secure.
    // The Documents lock (V3.8g): Unlock with the phone's lock.
    for (var i = 0; i < 20 && find.byKey(V3DocumentsLockGate.unlockKey).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 1));
    }
    if (find.byKey(V3DocumentsLockGate.unlockKey).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(V3DocumentsLockGate.unlockKey));
    }
    for (var i = 0; i < 60 && find.byKey(V3PaperView.pageKey).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(find.byKey(V3PaperView.pageKey), findsOneWidget,
        reason: [for (final t in tester.widgetList<Text>(find.byType(Text))) t.data].join(' | '));
    expect(calls, [true]);
    expect(V3SecureScreen.instance.isSecure, isTrue);

    // The files are still opening: nothing for the first 120 ms, then the
    // loader over the thumbnail's own box.
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(V3PhotoLoading), findsNothing, reason: 'a fast load never flashes');
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.byType(V3PhotoLoading), findsWidgets);

    // Once the bytes land, the picture replaces the loader.
    slow.complete();
    for (var i = 0; i < 60 && find.byType(Image).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(Image), findsWidgets);
    expect(find.byKey(V3PaperView.photoPreviewKey), findsOneWidget);

    // Leaving clears it.
    await tester.pumpWidget(const SizedBox());
    expect(calls, [true, false]);
  });
}
