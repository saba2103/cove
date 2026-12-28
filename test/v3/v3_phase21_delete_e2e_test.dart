// V3.21k item 2: Delete everything with a partner, end to end on two phones
// (`user_saba`, `user_ancy`), since Saba has no spare phone to try it: ask,
// yes, no ("Ancy said no. Nothing was deleted."), cancel, expiry, "Delete
// only on this phone", an offline asker, an offline answerer and an open
// invite link. Real HomeController and pairing over the in-memory pairing
// relay, two real sync engines over a fake event relay (the `home_events`
// rows), the Phase 18 fake bucket for the stored files. And what the relay
// holds afterwards: only what Saba accepted for alpha (home, both member
// rows, events, deliveries, push tokens, avatar), nothing new. Never the
// live project, never the wall clock for anything a service test checks.
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/home/home_controller.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/profile/delete_data_dialog.dart'
    show InviteLinkBeforeWipe, cancelOpenInviteLinkBeforeWipe;
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/preferences_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/delete_ask.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/key_management/invite_link.dart';
import 'package:cove/sync/key_management/pairing_crypto.dart';
import 'package:cove/sync/key_management/pairing_payload.dart';
import 'package:cove/sync/key_management/pairing_relay.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/documents/paper_file_downloads.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_file_uploads.dart';
import 'package:cove/v3/documents/papers_repository.dart';
import 'package:cove/v3/joining/join_problem.dart' show JoinTryLimit;
import 'package:cove/v3/joining/v3_about_you_screen.dart' show kV3NewHomeName;
import 'package:cove/v3/more/files/file_sync_providers.dart';
import 'package:cove/v3/more/files/file_sync_service.dart';
import 'package:cove/v3/more/files/file_sync_storage.dart' show FileSyncStorage;
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/more/profile/v3_delete_ask_pages.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase18_two_phones.dart';
import 'joining_harness.dart';


const String _saba = 'user_saba';
const String _ancy = 'user_ancy';
final DateTime _t0 = DateTime.utc(2026, 12, 12, 9);

/// The one clock every service-level test reads (moved by hand).
DateTime _clockNow = _t0;

/// Ancy's phone, for the notification an ask makes.
NotificationContext get _notifyAncy => NotificationContext(
  partnerName: 'Saba',
  homeName: 'Cove',
  currencySymbol: '₹',
  today: _clockNow,
  viewerUserId: _ancy,
);
Future<T> _at<T>(Future<T> Function() body) =>
    withClock(Clock(() => _clockNow), body);

// ---------------------------------------------------------------------------
// Fakes for one phone's HomeController (as approved_code_invite_43c_test).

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

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _map.remove(key);
}

class _SignedIn extends AuthNotifier {
  _SignedIn(this.user);
  final CoveUser user;
  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
  @override
  Future<void> signOut() async {
    state = const AsyncData<CoveUser?>(null);
  }
}

class _Me extends UserProfileNotifier {
  _Me(this.name);
  final String name;
  @override
  UserProfileState build() =>
      UserProfileState(displayName: name, email: '$name@example.com');
}

class _PartnerSync extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() => const PartnerProfileState();
  @override
  Future<void> setPartnerFromSync({
    required String name,
    String? avatarUrl,
    String? userId,
  }) async {
    state = PartnerProfileState(
      displayName: name,
      avatarUrl: avatarUrl,
      hasCustomName: true,
      userId: userId,
    );
  }
}

class _Inr extends CurrencyNotifier {
  @override
  CurrencyOption build() =>
      supportedCurrencies.firstWhere((c) => c.code == 'INR');
}

class _Active extends ActiveHomeNotifier {
  _Active([this._id]);
  final String? _id;
  @override
  String? build() => _id;
  @override
  Future<void> setActiveHome(String homeId) async => state = homeId;
}

class _NoEngine extends Fake implements SyncEngineImpl {
  @override
  Future<void> start({String? activeHomeId, List<int>? activeHomeKey}) async {}
  @override
  Future<void> stop() async {}
}

class _Relay extends InMemoryPairingRelay {
  bool offline = false;
  int cancels = 0;

  @override
  Future<void> cancelInviteLinks({
    required String homeId,
    required String inviterId,
  }) async {
    cancels++;
    if (offline) throw const SocketException('offline');
    await super.cancelInviteLinks(homeId: homeId, inviterId: inviterId);
  }

  @override
  Stream<InviteLinkRecord?> watchOwnInviteLink({
    required String homeId,
    required String inviterId,
  }) {
    if (offline) return Stream.error(const SocketException('offline'));
    return super.watchOwnInviteLink(homeId: homeId, inviterId: inviterId);
  }
}

/// The event relay: the `home_events` rows, as the server keeps them (it
/// never deletes one; Saba accepted that for alpha).
class _Events {
  final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
}

// ---------------------------------------------------------------------------
// One phone: a real sync engine, the real HomeController, the Phase 18 file
// pieces over the shared fake bucket, and the Delete everything steps.

class _Phone {
  _Phone(this.userId, this.name, this.bucket, this.relay, this.server, this.root);

  final String userId;
  final String name;
  final P18Bucket bucket;
  final _Relay relay;
  final _Events server;
  final Directory root;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final SodiumCryptoService crypto = SodiumCryptoService();
  late final EventStoreImpl events = EventStoreImpl(db: db, cryptoService: crypto);
  late final HomeKeyStore keys = HomeKeyStore(storage: _Storage());
  late final DeleteAskStore askStore = DeleteAskStore(
    prefix: 'cove_v321k_ask_$userId',
  );
  String homeId = '';
  DateTime now = DateTime.utc(2026, 12, 14, 9);
  late final LocalStateStoreImpl store = LocalStateStoreImpl(
    db,
    storage: _Storage(),
    deleteAskStore: askStore,
    moreFilesRoot: () async => root,
  );
  late final SyncEngineImpl engine = SyncEngineImpl(
    eventStore: events,
    localStateStore: store,
    encryptionService: crypto,
    keyStore: keys,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => homeId,
  );
  late final MoreWriter writer = MoreWriter(
    db: db,
    dispatch: engine.dispatchLocalEvent,
    now: () => now,
  );
  late final FileTransfers transfers = FileTransfers(db, clock: () => now);
  late final PaperFileStore files = PaperFileStore(
    db: db,
    keyStore: keys,
    root: () async => root,
  );
  late final PapersRepository repo = PapersRepository(
    db: db,
    writer: writer,
    files: files,
    now: () => now,
    uploads: PaperFileUploads(
      db: db,
      transfers: transfers,
      store: files,
      viewerId: () => userId,
    ),
  );
  late final FileSyncService service = FileSyncService(
    db: db,
    storage: P18Door(bucket, userId),
    writer: writer,
    filesRoot: () async => root,
    transfers: transfers,
    clock: () => now,
    placer: fileSyncPlacer(
      paper: PaperFileDownloads(db: db, store: files).place,
      mood: MoodFileDownloads(
        db: db,
        vault: MoodFileVault(keyStore: keys, root: () async => root),
      ).place,
    ),
  );
  late final ProviderContainer container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keys),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      pairingRelayProvider.overrideWithValue(relay),
      syncEngineProvider.overrideWithValue(_NoEngine()),
      supabaseClientProvider.overrideWithValue(null),
      authProvider.overrideWith(
        () => _SignedIn(
          CoveUser(id: userId, email: '$userId@example.com', displayName: name),
        ),
      ),
      userProfileProvider.overrideWith(() => _Me(name)),
      partnerProfileProvider.overrideWith(_PartnerSync.new),
      currencyPreferenceProvider.overrideWith(_Inr.new),
      activeHomeIdProvider.overrideWith(_Active.new),
      coveEmitActionProvider.overrideWithValue(({
        required String eventType,
        required Map<String, dynamic> payload,
        String? targetHomeId,
      }) async {}),
      fileSyncServiceProvider.overrideWithValue(service),
    ],
  );
  HomeController get homes => container.read(homeControllerProvider);

  late _Phone other;

  /// This phone reaches the relay (events, pairing relay, bucket).
  bool _online = true;
  bool get online => _online;
  set online(bool v) {
    _online = v;
    relayOffline = !v;
    door.offline = !v;
  }

  bool relayOffline = false;
  late final P18Door door = service.storage as P18Door;
  bool keysGone = false;
  bool signedOut = false;
  final List<String> ran = <String>[];
  final Set<String> _seen = <String>{};

  late final DeleteSteps steps = DeleteSteps(
    store: askStore,
    removeStoredFiles: () async {
      ran.add('files');
      return service.deleteAllStoredForHome(homeId);
    },
    cancelLink: () async {
      ran.add('link');
      final was = relay.offline;
      relay.offline = relayOffline;
      try {
        // The real call the sheet makes (V3.11j).
        return await cancelOpenInviteLinkBeforeWipe(homes, homeId);
      } finally {
        relay.offline = was;
      }
    },
    wipeThisPhone: () async {
      ran.add('wipe');
      for (final t in db.allTables) {
        await db.delete(t).go();
      }
    },
    deleteKeys: () async {
      ran.add('keys');
      await keys.clearAll();
      keysGone = true;
    },
    signOut: () async {
      ran.add('signOut');
      signedOut = true;
    },
  );

  late final SyncDeleteAskTransport transport = SyncDeleteAskTransport(
    engine: engine,
    db: db,
    attempts: 2,
    pause: Duration.zero,
    flush: flush,
  );

  /// The engine's flush: this outbox goes up (when online), and the other
  /// phone, if it is online, takes what is new.
  Future<void> flush() async {
    if (!online) throw const SocketException('offline');
    ran.add('relay');
    await upload();
    await other.pull();
  }

  /// The outbox in the order it was written.
  Future<List<LocalOutboxEvent>> outbox() async {
    final rows = await db
        .customSelect(
          'SELECT * FROM local_outbox_events ORDER BY rowid',
          readsFrom: {db.localOutboxEvents},
        )
        .get();
    return [for (final r in rows) db.localOutboxEvents.map(r.data)];
  }

  /// Everything new in this outbox goes to the relay, in order; the relay
  /// stamps the time it took each event (the fake clock). First, as the
  /// engine's flush does (`V3.21z`), an ask 7 days old leaves the outbox;
  /// [dropExpired] false plays a phone that does not (a wrong clock).
  Future<void> upload({bool dropExpired = true}) async {
    if (!online) return;
    if (dropExpired) await dropExpiredDeleteAsks(db);
    for (final r in await outbox()) {
      if (r.syncStatus != 'savedLocally') continue;
      if (server.rows.any((e) => e['id'] == r.id)) continue;
      await events.markEventUploaded(r.id);
      server.rows.add({
        'id': r.id,
        'home_id': r.homeId,
        'actor_id': r.actorId,
        'event_type': r.eventType,
        'encrypted_payload': r.encryptedPayload,
        'created_at': clock.now().toUtc().toIso8601String(),
      });
    }
  }

  /// Takes what is new on the relay for this home (when online, with keys).
  Future<void> pull() async {
    if (!online || keysGone || homeId.isEmpty) return;
    for (final e in List.of(server.rows)) {
      if (e['actor_id'] == userId || e['home_id'] != homeId) continue;
      if (!_seen.add(e['id'] as String)) continue;
      await engine.handleInboundEvent(
        Map<String, dynamic>.from(e),
        isLiveEvent: false,
      );
    }
  }

  /// Up, then the other phone takes it.
  Future<void> relayTo(_Phone to) async {
    await upload();
    await to.pull();
  }

  /// The plain payloads of [type] this phone queued.
  Future<List<Map<String, dynamic>>> sent(String type) async => [
    for (final r in await outbox())
      if (r.eventType == type)
        jsonDecode(r.payloadJson) as Map<String, dynamic>,
  ];

  Future<LocalPaper> addPaper({int seed = 1}) => repo.addPaper(
    homeId: homeId,
    folderId: 'doc_folder:$homeId:insurance',
    name: 'Car insurance',
    ownerMemberId: userId,
    visibility: 'both',
    endsOn: '2027-06-01',
    uploads: [
      PaperUpload(p18Pdf(900, seed)),
      PaperUpload(p18Pdf(700, seed + 1)),
    ],
  );

  Future<void> spend(String id) => engine.dispatchLocalEvent(
    eventType: 'expense_logged',
    payload: {
      'id': id,
      'home_id': homeId,
      'title': 'Spend $id',
      'amount': 100.0,
      'currency': 'INR',
      'paid_by': userId,
      'split_ratio': 0.5,
      'expense_date': DateTime.utc(2026, 12, 10).toIso8601String(),
      'category': 'Groceries',
      'is_transfer': false,
    },
  );

  Future<Set<String>> spendIds() async =>
      {for (final e in await db.select(db.localExpenses).get()) e.id};

  Future<DeleteAsk> ask() =>
      DeleteAskFlow.ask(askerId: userId, transport: transport, store: askStore);

  Future<DeleteAskState> state() => askStore.load();

  /// Nothing of the wipe ran here (relay pushes aside).
  List<String> get wiped => ran.where((s) => s != 'relay').toList();
}

Future<Directory> _dir() async {
  final d = await Directory.systemTemp.createTemp('cove_v321k_');
  addTearDown(() async {
    if (await d.exists()) await d.delete(recursive: true);
  });
  return d;
}

/// Two phones in one Cove, paired by a typed code.
Future<(_Phone, _Phone)> _paired() async {
  final bucket = P18Bucket();
  final relay = _Relay();
  final server = _Events();
  final saba = _Phone(_saba, 'Saba', bucket, relay, server, await _dir());
  final ancy = _Phone(_ancy, 'Ancy', bucket, relay, server, await _dir());
  saba.other = ancy;
  ancy.other = saba;
  addTearDown(() async {
    saba.container.dispose();
    ancy.container.dispose();
    await saba.db.close();
    await ancy.db.close();
  });
  final PairingPayload payload =
      await saba.homes.createHome(name: kV3NewHomeName);
  saba.homeId = payload.homeId;
  bucket.members[payload.homeId] = {_saba, _ancy};
  final code = await saba.homes.mintRotatingPairingCode(homeId: saba.homeId);
  final session = await ancy.homes.submitPairingJoinRequest(code.code);
  final onSaba =
      (await relay.listPendingRequestsForCode(session.request.code)).single;
  await saba.homes.approvePairingRequest(
    request: onSaba,
    shownPublicKey: Uint8List.fromList(onSaba.joinerPublicKeyBytes),
  );
  await ancy.homes.completeApprovedPairingJoin(session);
  ancy.homeId = saba.homeId;
  expect(await ancy.keys.getKey(saba.homeId), await saba.keys.getKey(saba.homeId));
  return (saba, ancy);
}

/// One round of the relay and both file engines, three times.
Future<void> _settle(_Phone a, _Phone b) async {
  for (var i = 0; i < 3; i++) {
    await a.relayTo(b);
    await b.relayTo(a);
    await a.service.run();
    await b.service.run();
  }
}

/// A shared paper's files arrive byte for byte on the other phone.
Future<void> _fileArrives(_Phone from, _Phone to, {int seed = 1}) async {
  final p = await from.addPaper(seed: seed);
  await _settle(from, to);
  final mine = await from.db.getPapers(from.homeId);
  final theirs = await to.db.getPapers(to.homeId);
  expect(theirs.map((x) => x.id), contains(p.id));
  expect(mine.map((x) => x.id), contains(p.id));
  expect(from.bucket.refused, isEmpty);
}

/// Uploads a shared paper's files and stops there (not yet received).
Future<int> _storeOnly(_Phone p, {int seed = 5}) async {
  await p.addPaper(seed: seed);
  await p.service.run();
  return p.bucket.uploader.values.where((u) => u == p.userId).length;
}

// ---------------------------------------------------------------------------
// Widget level: one phone's Delete everything pages over its real steps.

Widget _app(_Phone p, Widget child, {String partner = 'Ancy'}) =>
    ProviderScope(
      overrides: [
        deleteAskStoreProvider.overrideWithValue(p.askStore),
        deleteStepsProvider.overrideWithValue(p.steps),
        deleteAskTransportProvider.overrideWithValue(p.transport),
        deleteAskViewerIdProvider.overrideWithValue(p.userId),
        deleteAskPartnerIdProvider.overrideWithValue(p.other.userId),
        deleteAskPullProvider.overrideWithValue(() async {}),
        joiningOverrides(JoinScript(), partner: partner)[1],
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    );

Future<void> _settleUi(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Widget _opener(String label, Future<void> Function(BuildContext) open) =>
    Builder(
      builder: (c) =>
          TextButton(onPressed: () => open(c), child: Text(label)),
    );

/// The server tables and buckets the app's code names, read from lib/.
({Set<String> tables, Set<String> buckets}) _serverNames() {
  final tables = <String>{};
  final buckets = <String>{};
  final from = RegExp(r"""\.from\(\s*'([a-z_\-]+)'\s*\)""");
  final storage = RegExp(r"""storage\s*\.from\(\s*([^)]+)\)""");
  for (final f in Directory('lib').listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    final src = f.readAsStringSync();
    for (final m in storage.allMatches(src)) {
      final arg = m.group(1)!.trim();
      buckets.add(
        arg == 'FileSyncStorage.bucket'
            ? FileSyncStorage.bucket
            : arg.replaceAll("'", ''),
      );
    }
    for (final m in from.allMatches(src)) {
      final before = src.substring(0, m.start);
      if (before.trimRight().endsWith('storage')) continue;
      tables.add(m.group(1)!);
    }
  }
  return (tables: tables, buckets: buckets);
}

// ---------------------------------------------------------------------------
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUpAll(() async {
    await PairingCrypto.ensureInitialized();
  });

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PartnerProfileNotifier.resetCache();
    JoinTryLimit.instance.resetForTest();
    _clockNow = _t0;
  });

  group('V3.21k 2a. the ask, yes, no, cancel, expiry (service level)', () {
    test('ask: kept here first, then one event with the ask id and the '
        "asker only; Ancy's phone holds it; Saba's waits", () => _at(() async {
      final (saba, ancy) = await _paired();
      final ask = await saba.ask();
      expect((await saba.state()).mine?.id, ask.id);
      expect((await saba.state()).answer, DeleteAskAnswer.waiting);
      await saba.relayTo(ancy);
      expect(await saba.sent(DeleteAskEvents.asked), [
        {
          'ask_id': ask.id,
          'asker_id': _saba,
          'asked_at': ask.at.millisecondsSinceEpoch,
        },
      ]);
      expect((await ancy.state()).theirs?.id, ask.id);
      expect((await ancy.state()).theirs?.askerId, _saba);
      // The relay row carries the type tag and ciphertext only.
      final row = saba.server.rows.singleWhere(
        (e) => e['event_type'] == DeleteAskEvents.asked,
      );
      expect(row['encrypted_payload'].toString(), isNot(contains(ask.id)));
      expect(SyncEngineImpl.loggableEventType(DeleteAskEvents.asked), 'private');
      // Asking twice queues it once.
      await DeleteAskFlow.resumeAsk(await saba.state(), saba.transport);
      expect(await saba.sent(DeleteAskEvents.asked), hasLength(1));
    }));

    test('yes: Ancy removes her stored copies, the yes reaches the relay, '
        'she wipes; Saba reads yes, removes his, cancels his link, wipes; '
        'both phones end empty and signed out', () => _at(() async {
      final (saba, ancy) = await _paired();
      await _fileArrives(saba, ancy);
      await saba.spend('s1');
      await _settle(saba, ancy);
      expect(await ancy.spendIds(), contains('s1'));
      expect(await _storeOnly(saba, seed: 11), 2);
      expect(await _storeOnly(ancy, seed: 21), 2);
      await saba.homes.createInviteLink(homeId: saba.homeId);
      expect(await saba.homes.hasOpenInviteLink(saba.homeId), isTrue);

      final ask = await saba.ask();
      await saba.relayTo(ancy);
      final theirs = (await ancy.state()).theirs!;
      expect(theirs.id, ask.id);
      expect(
        await DeleteAskFlow.answerYes(theirs, ancy.steps, ancy.transport),
        isTrue,
      );
      expect(ancy.ran, ['files', 'relay', 'wipe', 'keys', 'signOut']);
      expect(await ancy.sent(DeleteAskEvents.answered), isEmpty,
          reason: 'the outbox went with the wipe');
      expect(
        saba.bucket.stored.keys.where((n) => saba.bucket.uploader[n] == _ancy),
        isEmpty,
      );
      // The yes was on the relay before Ancy wiped; Saba takes it.
      await saba.pull();
      final st = await saba.state();
      expect(st.answer, DeleteAskAnswer.yes);
      final done = await DeleteAskFlow.finishAsker(
        st.mine!,
        saba.steps,
        saba.transport,
      );
      expect(done, isNotNull);
      expect(done!.$2, InviteLinkBeforeWipe.cancelled);
      expect(saba.ran, ['files', 'link', 'wipe', 'keys', 'signOut']);
      expect(saba.bucket.stored, isEmpty);
      for (final p in [saba, ancy]) {
        expect(await p.db.getPapers(p.homeId), isEmpty, reason: p.userId);
        expect(await p.spendIds(), isEmpty, reason: p.userId);
        expect(await p.keys.getAllHomeIds(), isEmpty, reason: p.userId);
        expect(p.signedOut, isTrue, reason: p.userId);
        final s = await p.state();
        expect(s.mine == null && s.theirs == null, isTrue, reason: p.userId);
      }
    }));

    test('no: "Keep it all" sends a no; Saba reads no; nothing is deleted on '
        'either phone; spends and files keep arriving', () => _at(() async {
      final (saba, ancy) = await _paired();
      final ask = await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.answerNo(
        (await ancy.state()).theirs!,
        ancy.transport,
        ancy.askStore,
      );
      expect(await ancy.sent(DeleteAskEvents.answered), [
        {'ask_id': ask.id, 'yes': false},
      ]);
      expect((await ancy.state()).theirs, isNull);
      await ancy.relayTo(saba);
      expect((await saba.state()).answer, DeleteAskAnswer.no);
      expect(saba.wiped, isEmpty);
      expect(ancy.wiped, isEmpty);
      await saba.spend('after_no');
      await _settle(saba, ancy);
      expect(await ancy.spendIds(), contains('after_no'));
      await _fileArrives(saba, ancy);
      await _fileArrives(ancy, saba, seed: 3);
    }));

    test('cancel: the other phone forgets the ask; a yes typed after the '
        'cancel arrived is never asked for', () => _at(() async {
      final (saba, ancy) = await _paired();
      final ask = await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.cancel(ask, saba.transport, saba.askStore);
      await saba.relayTo(ancy);
      expect((await saba.state()).mine, isNull);
      expect((await ancy.state()).theirs, isNull);
      expect(await saba.sent(DeleteAskEvents.cancelled), [
        {'ask_id': ask.id},
      ]);
      expect(saba.wiped, isEmpty);
      expect(ancy.wiped, isEmpty);
      await _fileArrives(saba, ancy);
    }));

    test('expiry: an ask lives 7 days on both phones, then both forget it; '
        'a late answer changes nothing', () => _at(() async {
      final (saba, ancy) = await _paired();
      final ask = await saba.ask();
      await saba.relayTo(ancy);
      _clockNow = _t0.add(const Duration(days: 6, hours: 23));
      expect((await saba.state()).mine, isNotNull);
      expect((await ancy.state()).theirs, isNotNull);
      _clockNow = _t0.add(const Duration(days: 7, minutes: 1));
      expect((await saba.state()).mine, isNull);
      expect((await ancy.state()).theirs, isNull);
      // A yes for the forgotten ask (an old phone) is not applied.
      await saba.askStore.apply(
        eventType: DeleteAskEvents.answered,
        payload: {'ask_id': ask.id, 'yes': true},
        authorId: _ancy,
        at: _clockNow,
      );
      expect((await saba.state()).mine, isNull);
      expect(saba.wiped, isEmpty);
      await _fileArrives(saba, ancy);
    }));

    test('Delete only on this phone: Saba cancels his link, removes his '
        'stored copies, wipes; nothing is sent; Ancy keeps everything and '
        'the ask', () => _at(() async {
      final (saba, ancy) = await _paired();
      await _fileArrives(saba, ancy);
      await saba.homes.createInviteLink(homeId: saba.homeId);
      await saba.ask();
      await saba.relayTo(ancy);
      expect(await _storeOnly(saba, seed: 31), 2);
      final rowsBefore = saba.server.rows.length;
      await saba.askStore.clearMine();
      expect(await saba.steps.cancelLink(), InviteLinkBeforeWipe.cancelled);
      await saba.steps.wipeAndSignOut();
      expect(saba.ran, ['link', 'files', 'wipe', 'keys', 'signOut']);
      expect(saba.bucket.stored, isEmpty);
      expect(await saba.outbox(), isEmpty);
      expect(saba.server.rows, hasLength(rowsBefore), reason: 'nothing sent');
      expect(ancy.wiped, isEmpty);
      expect(await ancy.db.getPapers(ancy.homeId), hasLength(1));
      expect(await ancy.keys.getKey(ancy.homeId), isNotNull);
      expect((await ancy.state()).theirs, isNotNull);
    }));
  });

  group('V3.21z the ask carries the time it was made', () {
    final eight = const Duration(days: 8);

    Future<List<Map<String, dynamic>>> relayedAsks(_Phone p) async => [
      for (final e in p.server.rows)
        if (e['event_type'] == DeleteAskEvents.asked) e,
    ];

    test('an ask sent at once is shown, with its own time; it notifies',
        () => _at(() async {
      final (saba, ancy) = await _paired();
      _clockNow = _t0.add(const Duration(minutes: 3));
      final ask = await saba.ask();
      await saba.relayTo(ancy);
      final theirs = (await ancy.state()).theirs!;
      expect(theirs.id, ask.id);
      expect(theirs.at, ask.at);
      // The time is only inside the ciphertext.
      final onRelay = (await relayedAsks(saba)).single;
      expect(onRelay.keys.toSet(), {
        'id',
        'home_id',
        'actor_id',
        'event_type',
        'encrypted_payload',
        'created_at',
      });
      expect(
        onRelay.values.join(' '),
        isNot(contains('${ask.at.millisecondsSinceEpoch}')),
      );
      final row = (await saba.outbox()).single;
      final copy = composeNotification(
        DecryptedEvent(
          eventType: DeleteAskEvents.asked,
          actorId: _saba,
          payload: jsonDecode(row.payloadJson) as Map<String, dynamic>,
          createdAt: _clockNow,
        ),
        _notifyAncy,
      );
      expect(copy?.body, 'Saba asked to delete everything.');
    }));

    test('an ask carrying a time 8 days old is ignored on arrival: nothing '
        'kept, no answer, no notification', () => _at(() async {
      final (saba, ancy) = await _paired();
      // Saba's phone with a clock 8 days behind writes it.
      final payload = {
        'ask_id': 'stale',
        'asker_id': _saba,
        'asked_at': _t0.subtract(eight).millisecondsSinceEpoch,
      };
      await saba.engine.dispatchLocalEvent(
        eventType: DeleteAskEvents.asked,
        payload: payload,
      );
      await saba.upload(dropExpired: false);
      await ancy.pull();
      expect(await relayedAsks(saba), hasLength(1));
      expect((await ancy.state()).isEmpty, isTrue);
      expect(await ancy.outbox(), isEmpty, reason: 'no answer sent');
      expect(
        composeNotification(
          DecryptedEvent(
            eventType: DeleteAskEvents.asked,
            actorId: _saba,
            payload: payload,
            createdAt: _clockNow,
          ),
          _notifyAncy,
        ),
        isNull,
      );
      expect(ancy.wiped, isEmpty);
    }));

    test('an ask queued offline for 8 days leaves the outbox and is never '
        'sent; the asker forgets it; a late yes wipes nothing', () => _at(() async {
      final (saba, ancy) = await _paired();
      saba.online = false;
      final ask = await saba.ask();
      expect(await saba.sent(DeleteAskEvents.asked), hasLength(1));
      _clockNow = _t0.add(const Duration(days: 6, hours: 23));
      expect(await dropExpiredDeleteAsks(saba.db), 0);
      expect(await saba.sent(DeleteAskEvents.asked), hasLength(1));
      _clockNow = _t0.add(eight);
      saba.online = true;
      await saba.relayTo(ancy);
      expect(await saba.sent(DeleteAskEvents.asked), isEmpty);
      expect(await relayedAsks(saba), isEmpty);
      expect((await saba.state()).mine, isNull);
      expect((await ancy.state()).isEmpty, isTrue);
      // A yes for it (an old phone that saw it some other way): nothing.
      await saba.askStore.apply(
        eventType: DeleteAskEvents.answered,
        payload: {'ask_id': ask.id, 'yes': true},
        authorId: _ancy,
        at: _clockNow,
      );
      expect((await saba.state()).isEmpty, isTrue);
      expect(saba.wiped, isEmpty);
      expect(ancy.wiped, isEmpty);
    }));

    test('an alpha.13 ask (no time) queued 8 days leaves the outbox by the '
        'time it was queued', () => _at(() async {
      final (saba, _) = await _paired();
      saba.online = false;
      await saba.engine.dispatchLocalEvent(
        eventType: DeleteAskEvents.asked,
        payload: {'ask_id': 'old13', 'asker_id': _saba},
      );
      final queuedAt = (await saba.outbox()).single.createdAt;
      expect(
        await dropExpiredDeleteAsks(
          saba.db,
          now: queuedAt.add(const Duration(days: 6)),
        ),
        0,
      );
      expect(await dropExpiredDeleteAsks(saba.db, now: queuedAt.add(eight)), 1);
      expect(await saba.outbox(), isEmpty);
    }));

    test('the engine\'s flush takes expired asks out before it sends', () {
      final src = File('lib/sync/sync_engine_impl.dart').readAsStringSync();
      final body = src.substring(src.indexOf('Future<void> flushOutbox()'));
      final drop = body.indexOf('dropExpiredDeleteAsks(');
      expect(drop, greaterThan(0));
      expect(drop, lessThan(body.indexOf('getPendingUploadEvents(')));
    });

    test('an old-format ask (no time) is shown with the relay\'s time',
        () => _at(() async {
      final (saba, ancy) = await _paired();
      saba.online = false;
      await saba.engine.dispatchLocalEvent(
        eventType: DeleteAskEvents.asked,
        payload: {'ask_id': 'a13', 'asker_id': _saba},
      );
      _clockNow = _t0.add(const Duration(hours: 2));
      saba.online = true;
      await saba.relayTo(ancy);
      final theirs = (await ancy.state()).theirs!;
      expect(theirs.id, 'a13');
      expect(theirs.at, _clockNow);
    }));

    test('a time in the future: more than a day ahead counts as now; less '
        'is kept', () => _at(() async {
      final (saba, ancy) = await _paired();
      for (final (id, ahead) in [
        ('far', const Duration(days: 3)),
        ('near', const Duration(hours: 12)),
      ]) {
        await saba.engine.dispatchLocalEvent(
          eventType: DeleteAskEvents.asked,
          payload: {
            'ask_id': id,
            'asker_id': _saba,
            'asked_at': _clockNow.add(ahead).millisecondsSinceEpoch,
          },
        );
        await saba.relayTo(ancy);
        final theirs = (await ancy.state()).theirs!;
        expect(theirs.id, id);
        expect(theirs.at, id == 'far' ? _clockNow : _clockNow.add(ahead));
        await ancy.askStore.clearTheirs();
      }
      // A time that is not an integer: the relay's.
      final at = DeleteAsk.askedAt(
        {'asked_at': '1765530000000'},
        relayAt: _t0,
        now: _clockNow,
      );
      expect(at, _t0);
    }));

    test('a yes for an unknown ask wipes nothing', () => _at(() async {
      final (saba, ancy) = await _paired();
      await saba.askStore.apply(
        eventType: DeleteAskEvents.answered,
        payload: {'ask_id': 'nobody', 'yes': true},
        authorId: _ancy,
        at: _clockNow,
      );
      expect((await saba.state()).isEmpty, isTrue);
      expect(saba.wiped, isEmpty);
      expect(ancy.wiped, isEmpty);
    }));

    test('a payload with a key this build does not know still decodes',
        () => _at(() async {
      final (_, ancy) = await _paired();
      await ancy.askStore.apply(
        eventType: DeleteAskEvents.asked,
        payload: {
          'ask_id': 'x',
          'asker_id': _saba,
          'asked_at': _clockNow.millisecondsSinceEpoch,
          'later_key': true,
        },
        authorId: _saba,
        at: _clockNow,
      );
      expect((await ancy.state()).theirs?.id, 'x');
    }));
  });

  group('V3.21k 2b. offline phones and the open invite link', () {
    test('offline asker: the ask is kept and queued; it goes out when the '
        'phone is back; Ancy answers; Saba finishes', () => _at(() async {
      final (saba, ancy) = await _paired();
      saba.online = false;
      final ask = await saba.ask();
      expect((await saba.state()).mine?.id, ask.id);
      await saba.relayTo(ancy);
      expect((await ancy.state()).theirs, isNull, reason: 'not sent yet');
      expect(
        (await saba.outbox()).where(
          (r) =>
              r.eventType == DeleteAskEvents.asked &&
              r.syncStatus == 'savedLocally',
        ),
        hasLength(1),
      );
      _clockNow = _t0.add(const Duration(hours: 5));
      saba.online = true;
      await saba.relayTo(ancy);
      expect((await ancy.state()).theirs?.id, ask.id);
      expect(
        await DeleteAskFlow.answerYes(
          (await ancy.state()).theirs!,
          ancy.steps,
          ancy.transport,
        ),
        isTrue,
      );
      await saba.pull();
      final st = await saba.state();
      expect(st.answer, DeleteAskAnswer.yes);
      expect(
        await DeleteAskFlow.finishAsker(st.mine!, saba.steps, saba.transport),
        isNotNull,
      );
      expect(saba.signedOut && ancy.signedOut, isTrue);
    }));

    test('offline asker who asks and cancels before coming back: both go '
        'in order; Ancy is never asked', () => _at(() async {
      final (saba, ancy) = await _paired();
      saba.online = false;
      final ask = await saba.ask();
      await DeleteAskFlow.cancel(ask, saba.transport, saba.askStore);
      saba.online = true;
      await saba.relayTo(ancy);
      expect((await ancy.state()).theirs, isNull);
      expect(ancy.wiped, isEmpty);
    }));

    test('offline asker at yes time: the wipe waits until its own ask is '
        'confirmed on the relay; nothing is wiped meanwhile', () => _at(() async {
      final (saba, ancy) = await _paired();
      // Saba's phone holds an ask it never managed to send, and Ancy's yes
      // for it (both asked at once: the later ask counts as a yes).
      final mine = DeleteAsk(id: 'k1', askerId: _saba, at: _t0);
      await saba.askStore.saveMine(mine);
      await saba.askStore.setAnswer(DeleteAskAnswer.yes);
      saba.online = false;
      expect(
        await DeleteAskFlow.finishAsker(mine, saba.steps, saba.transport),
        isNull,
      );
      expect(saba.wiped, isEmpty);
      expect(await saba.keys.getKey(saba.homeId), isNotNull);
      expect((await saba.state()).answer, DeleteAskAnswer.yes,
          reason: 'the yes stays for the next try');
      saba.online = true;
      expect(
        await DeleteAskFlow.finishAsker(mine, saba.steps, saba.transport),
        isNotNull,
      );
      expect(saba.wiped, ['files', 'link', 'wipe', 'keys', 'signOut']);
      expect(ancy.wiped, isEmpty);
    }));

    test('offline answerer, yes: nothing is wiped and nothing stays queued; '
        'back online, yes again works', () => _at(() async {
      final (saba, ancy) = await _paired();
      await saba.ask();
      await saba.relayTo(ancy);
      final theirs = (await ancy.state()).theirs!;
      ancy.online = false;
      expect(
        await DeleteAskFlow.answerYes(theirs, ancy.steps, ancy.transport),
        isFalse,
      );
      expect(ancy.wiped, ['files'], reason: 'stored copies only, then stop');
      expect(await ancy.keys.getKey(ancy.homeId), isNotNull);
      expect(await ancy.sent(DeleteAskEvents.answered), isEmpty,
          reason: 'a yes that never reached the relay is taken back');
      expect((await ancy.state()).theirs?.id, theirs.id);
      expect((await ancy.state()).answeringId, isNull);
      expect((await saba.state()).answer, DeleteAskAnswer.waiting);

      ancy.online = true;
      ancy.ran.clear();
      expect(
        await DeleteAskFlow.answerYes(theirs, ancy.steps, ancy.transport),
        isTrue,
      );
      expect(ancy.ran, ['files', 'relay', 'wipe', 'keys', 'signOut']);
      await saba.pull();
      expect((await saba.state()).answer, DeleteAskAnswer.yes);
    }));

    test('offline answerer, no: the no waits in the outbox and reaches Saba '
        'when Ancy is back; nothing is deleted', () => _at(() async {
      final (saba, ancy) = await _paired();
      await saba.ask();
      await saba.relayTo(ancy);
      ancy.online = false;
      await DeleteAskFlow.answerNo(
        (await ancy.state()).theirs!,
        ancy.transport,
        ancy.askStore,
      );
      await ancy.relayTo(saba);
      expect((await saba.state()).answer, DeleteAskAnswer.waiting);
      ancy.online = true;
      await ancy.relayTo(saba);
      expect((await saba.state()).answer, DeleteAskAnswer.no);
      expect(saba.wiped, isEmpty);
      expect(ancy.wiped, isEmpty);
    }));

    test('the open invite link: cancelled before the wipe; it no longer '
        'works for anyone afterwards', () => _at(() async {
      final (saba, ancy) = await _paired();
      final link = await saba.homes.createInviteLink(homeId: saba.homeId);
      await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.answerYes(
        (await ancy.state()).theirs!,
        ancy.steps,
        ancy.transport,
      );
      await saba.pull();
      final cancelsBefore = saba.relay.cancels;
      final done = await DeleteAskFlow.finishAsker(
        (await saba.state()).mine!,
        saba.steps,
        saba.transport,
      );
      expect(done!.$2, InviteLinkBeforeWipe.cancelled);
      expect(saba.relay.cancels, cancelsBefore + 1);
      await expectLater(
        saba.relay.redeemInviteLink(token: link.token, callerUserId: 'user_x'),
        throwsA(isA<InviteLinkException>()),
      );
    }));

    test('the open invite link, offline: the cancel fails, the wipe still '
        'runs and says the link may work until it expires', () => _at(() async {
      final (saba, ancy) = await _paired();
      await saba.homes.createInviteLink(homeId: saba.homeId);
      await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.answerYes(
        (await ancy.state()).theirs!,
        ancy.steps,
        ancy.transport,
      );
      await saba.pull();
      final mine = (await saba.state()).mine!;
      // The ask is already on the relay; only the link call fails.
      saba.relayOffline = true;
      final done = await DeleteAskFlow.finishAsker(
        mine,
        saba.steps,
        saba.transport,
      );
      expect(done!.$2, InviteLinkBeforeWipe.failed);
      expect(saba.wiped, ['files', 'link', 'wipe', 'keys', 'signOut']);
    }));
  });

  group('V3.21k 2c. the pages on both phones', () {
    testWidgets('no: Ancy taps Keep it all on her confirm; Saba\'s waiting '
        'page reads "Ancy said no." and "Nothing was deleted."; Done closes '
        'it', (tester) async {
      final (saba, ancy) = (await tester.runAsync(() => _at(_paired)))!;
      final ask = (await tester.runAsync(() async {
        final a = await saba.ask();
        await saba.relayTo(ancy);
        return a;
      }))!;
      // Ancy's phone: the confirm.
      await tester.pumpWidget(
        _app(
          ancy,
          _opener('confirm', (c) => V3DeleteAskConfirm.show(c, ask)),
          partner: 'Saba',
        ),
      );
      await tester.tap(find.text('confirm'));
      await _settleUi(tester);
      expect(find.byKey(V3DeleteAskConfirm.popupKey), findsOneWidget);
      await tester.tap(find.byKey(V3DeleteAskConfirm.noKey));
      await _settleUi(tester);
      expect(find.byKey(V3DeleteAskConfirm.popupKey), findsNothing);
      await tester.runAsync(() => ancy.relayTo(saba));

      // Saba's phone: the waiting page, now the no.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        _app(saba, _opener('waiting', V3DeleteAskWaitingPage.show)),
      );
      await tester.tap(find.text('waiting'));
      await _settleUi(tester);
      expect(find.text('Ancy said no.'), findsOneWidget);
      expect(find.text('Nothing was deleted.'), findsOneWidget);
      expect(find.textContaining('kept'), findsNothing);
      await tester.tap(find.byKey(V3DeleteAskWaitingPage.doneKey));
      await _settleUi(tester);
      expect(find.byKey(V3DeleteAskWaitingPage.pageKey), findsNothing);
      expect((await tester.runAsync(saba.state))!.mine, isNull);
      expect(saba.wiped, isEmpty);
      expect(ancy.wiped, isEmpty);
    });

    testWidgets('yes, offline then online: Ancy types DELETE; offline it '
        'says "Couldn’t reach Cove. Try again." and wipes nothing; online it '
        'wipes and closes', (tester) async {
      final (saba, ancy) = (await tester.runAsync(() => _at(_paired)))!;
      final ask = (await tester.runAsync(() async {
        final a = await saba.ask();
        await saba.relayTo(ancy);
        return a;
      }))!;
      await tester.pumpWidget(
        _app(
          ancy,
          _opener('confirm', (c) => V3DeleteAskConfirm.show(c, ask)),
          partner: 'Saba',
        ),
      );
      await tester.tap(find.text('confirm'));
      await _settleUi(tester);
      await tester.enterText(find.byKey(V3DeleteAskConfirm.fieldKey), 'DELETE');
      await tester.pump();
      ancy.online = false;
      await tester.tap(find.byKey(V3DeleteAskConfirm.yesKey));
      await _settleUi(tester);
      expect(find.byKey(V3DeleteAskConfirm.errorKey), findsOneWidget);
      expect(find.text('Couldn’t reach Cove. Try again.'), findsOneWidget);
      expect(ancy.keysGone, isFalse);
      expect(ancy.wiped, ['files']);

      ancy.online = true;
      await tester.tap(find.byKey(V3DeleteAskConfirm.yesKey));
      await _settleUi(tester);
      expect(find.byKey(V3DeleteAskConfirm.popupKey), findsNothing);
      expect(ancy.keysGone && ancy.signedOut, isTrue);
      await tester.runAsync(saba.pull);
      expect((await tester.runAsync(saba.state))!.answer, DeleteAskAnswer.yes);
    });

    testWidgets('Delete only on this phone with an open link that cannot be '
        'cancelled: the wipe runs here only, then the link line', (
      tester,
    ) async {
      final (saba, ancy) = (await tester.runAsync(() => _at(_paired)))!;
      await tester.runAsync(() async {
        await saba.homes.createInviteLink(homeId: saba.homeId);
        await saba.ask();
        await saba.relayTo(ancy);
      });
      saba.relayOffline = true;
      await tester.pumpWidget(
        _app(saba, _opener('waiting', V3DeleteAskWaitingPage.show)),
      );
      await tester.tap(find.text('waiting'));
      await _settleUi(tester);
      expect(find.text('Waiting for Ancy'), findsOneWidget);
      await tester.tap(find.byKey(V3DeleteAskWaitingPage.onlyHereKey));
      await tester.pumpAndSettle();
      expect(find.text('DELETE ONLY ON THIS PHONE?'), findsOneWidget);
      await tester.tap(find.byKey(V3ProfileConfirmSheet.confirmKey));
      await _settleUi(tester);
      expect(saba.wiped, ['link', 'files', 'wipe', 'keys', 'signOut']);
      expect(find.text(V3DeleteEverythingSheet.linkMayWorkLine), findsOneWidget);
      expect(ancy.wiped, isEmpty);
      expect(
        await tester.runAsync(() => ancy.keys.getKey(ancy.homeId)),
        isNotNull,
      );
      expect((await tester.runAsync(ancy.state))!.theirs, isNotNull);
    });
  });

  group('V3.21k 2d. what the relay holds afterwards', () {
    test('after a yes on both phones: the events (ordinary rows, type tag '
        'and ciphertext), the cancelled link row, no stored file; the ask '
        'carries no name, amount or word', () => _at(() async {
      final (saba, ancy) = await _paired();
      await _fileArrives(saba, ancy);
      await saba.spend('s1');
      await _settle(saba, ancy);
      await saba.homes.createInviteLink(homeId: saba.homeId);
      final writesBefore = saba.relay.writeLog.length;
      final ask = await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.answerYes(
        (await ancy.state()).theirs!,
        ancy.steps,
        ancy.transport,
      );
      await saba.pull();
      await DeleteAskFlow.finishAsker(
        (await saba.state()).mine!,
        saba.steps,
        saba.transport,
      );
      // Storage: no stored copy is left (cove-files).
      expect(saba.bucket.stored, isEmpty);
      // The pairing relay: the delete wrote only the link's cancel.
      expect(
        [
          for (final w in saba.relay.writeLog.skip(writesBefore))
            '${w.table}.${w.operation}',
        ],
        ['invite_links.cancel'],
      );
      // home_events: the delete added exactly the ask and the yes, each a
      // plain type tag over ciphertext.
      final deleteRows = [
        for (final e in saba.server.rows)
          if (DeleteAskEvents.all.contains(e['event_type'])) e,
      ];
      expect(
        deleteRows.map((e) => e['event_type']),
        [DeleteAskEvents.asked, DeleteAskEvents.answered],
      );
      expect(deleteRows.map((e) => e['actor_id']), [_saba, _ancy]);
      for (final e in saba.server.rows) {
        expect(
          e.keys.toSet(),
          {'id', 'home_id', 'actor_id', 'event_type', 'encrypted_payload',
            'created_at'},
        );
        final blob = e['encrypted_payload'].toString();
        for (final plain in [ask.id, 'Saba', 'Ancy', 'Spend s1', 'Groceries',
          'Car insurance', 'DELETE']) {
          expect(blob.contains(plain), isFalse, reason: '$plain in the clear');
        }
      }
    }));

    test('the app names the same server tables and buckets as alpha.11 '
        '(nothing new for Delete everything or Phase 21)', () {
      final n = _serverNames();
      expect(n.tables, {
        'homes',
        'home_members',
        'home_events',
        'event_deliveries',
        'user_devices',
        'pairing_codes',
        'pairing_requests',
        'invite_links',
        'sync_events',
      });
      expect(n.buckets, {'avatars', 'cove-files'});
      // The delete code never talks to the server itself: only through the
      // event outbox, the file engine, the invite-link call and (V3.21ab)
      // lib/v3/more/profile/server_cleanup.dart.
      for (final path in [
        'lib/sync/delete_ask.dart',
        'lib/v3/more/profile/delete_ask_flow.dart',
        'lib/v3/more/profile/v3_delete_ask_pages.dart',
      ]) {
        final src = File(path).readAsStringSync();
        expect(src.contains('.from('), isFalse, reason: path);
        expect(src.contains('Supabase.instance'), isFalse, reason: path);
        expect(src.contains('.rpc('), isFalse, reason: path);
      }
      // The only migration since V3.18's file sync is V3.21aa's server
      // cleanup (Saba, 28 Dec), written and not applied.
      final migrations = [
        for (final f in Directory('supabase/migrations').listSync())
          f.uri.pathSegments.last,
      ]..sort();
      expect(migrations.sublist(migrations.length - 2), [
        '20261210000000_v3_file_sync.sql',
        '20261228000000_v3_delete_home_data.sql',
      ]);
    });
  });
}
