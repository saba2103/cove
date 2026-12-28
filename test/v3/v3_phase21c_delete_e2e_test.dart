// V3.21ac items 1 and 2: Delete everything end to end, with the server
// cleanup (V3.21aa SQL, V3.21ab app). Two phones (`user_saba`, `user_ancy`),
// each with its own database, keys and ask store; the real HomeController,
// pairing, sync engines, file sync and Delete everything steps; and one fake
// server that holds the tables the SQL functions touch (`homes`,
// `home_members`, `home_events`, `event_deliveries`, `pairing_codes`,
// `pairing_requests`, `invite_links`) plus `user_devices` and the `avatars`
// bucket, and behaves like `delete_home_server_data` and `_delete_home_rows`.
// Paths: ask, yes, no, cancel, both ask at once, an ask queued offline for 8
// days, an alpha.13 ask (no time), the function not installed, the function
// failing, and the phone killed at each step. Item 2: the call carries only
// the home id (also through a real SupabaseClient over a fake HTTP client),
// and nothing about the cleanup reaches a log, the activity log or the
// outbox. Never the live project.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/home/home_controller.dart';
import 'package:cove/features/profile/delete_data_dialog.dart'
    show cancelOpenInviteLinkBeforeWipe;
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/preferences_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/delete_ask.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/key_management/pairing_crypto.dart';
import 'package:cove/sync/key_management/pairing_payload.dart';
import 'package:cove/sync/key_management/pairing_relay.dart';
import 'package:cove/sync/key_management/invite_link.dart';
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
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/more/profile/server_cleanup.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../helpers/phase18_two_phones.dart';

const String _saba = 'user_saba';
const String _ancy = 'user_ancy';
const String _stranger = 'user_other';
const String _otherHome = 'home_of_someone_else';
final DateTime _t0 = DateTime.utc(2026, 12, 28, 9);

/// The one clock every test reads (moved by hand).
DateTime _clockNow = _t0;
Future<T> _at<T>(Future<T> Function() body) =>
    withClock(Clock(() => _clockNow), body);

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


// ---------------------------------------------------------------------------
// The server: the tables the V3.21aa functions touch, in memory.

/// One server, shared by both phones. `delete_home_server_data` and
/// `_delete_home_rows` behave as the SQL in
/// supabase/migrations/20261228000000_v3_delete_home_data.sql.
class _Server {
  _Server(this.relay);

  /// `pairing_codes`, `pairing_requests` and `invite_links` live here.
  final _Relay relay;

  final Set<String> homes = <String>{};
  final Map<String, Set<String>> members = <String, Set<String>>{};

  /// `home_events` rows, as the relay keeps them.
  final List<Map<String, dynamic>> events = <Map<String, dynamic>>[];

  /// `event_deliveries`: (event id, recipient).
  final List<(String, String)> deliveries = <(String, String)>[];

  /// `user_devices`: token -> user.
  final Map<String, String> devices = <String, String>{};

  /// `avatars` bucket: user -> object names under `<user>/`.
  final Map<String, Set<String>> avatars = <String, Set<String>>{};

  /// The sign-in user's photo address (auth metadata).
  final Map<String, String> photoUrl = <String, String>{};

  /// Rows of the relay's tables the cascade removed (the in-memory relay
  /// has no delete for invite links, so the cascade is kept here).
  final Set<String> _gone = <String>{};

  /// False: the function was never installed (PostgREST says PGRST202).
  bool installed = true;

  /// Thrown by the function when set (a failing server).
  Object? failWith;

  /// V3.21ae: the alone call reaches the V3.21aa function (no "alone" key).
  bool aloneKeyMissing = false;

  /// Every call to the function: its name and its parameters, as sent.
  final List<(String, Map<String, Object?>)> calls = [];

  bool isMember(String home, String user) =>
      homes.contains(home) && (members[home]?.contains(user) ?? false);

  static Map<String, Object> _zero() =>
      {'home': false, 'members': 0, 'events': 0, 'deliveries': 0};

  /// `public._delete_home_rows(p_home_id)`: the owner role only (the sweep).
  Map<String, Object> deleteHomeRows(String homeId) {
    if (!homes.contains(homeId)) return _zero();
    final ev = {
      for (final e in events)
        if (e['home_id'] == homeId) e['id'] as String,
    };
    final result = <String, Object>{
      'home': true,
      'members': members[homeId]?.length ?? 0,
      'events': ev.length,
      'deliveries': deliveries.where((d) => ev.contains(d.$1)).length,
    };
    // DELETE FROM homes; every other table cascades.
    homes.remove(homeId);
    members.remove(homeId);
    events.removeWhere((e) => e['home_id'] == homeId);
    deliveries.removeWhere((d) => ev.contains(d.$1));
    final codes = {
      for (final c in relay.codes.values)
        if (c.homeId == homeId) c.code,
    };
    for (final c in codes) {
      _gone.add('code:$c');
    }
    for (final r in relay.requests.values) {
      if (codes.contains(r.code)) _gone.add('request:${r.id}');
    }
    for (final l in relay.inviteLinks.values) {
      if (l.homeId == homeId) _gone.add('link:${l.id}');
    }
    return result;
  }

  /// `public.delete_home_server_data(p_home_id)`: a signed-in member only;
  /// anyone else gets the zero result and nothing changes.
  Map<String, Object> deleteHomeServerData(String? uid, String? homeId) {
    if (uid == null || homeId == null || !isMember(homeId, uid)) {
      return _zero();
    }
    return deleteHomeRows(homeId);
  }

  /// `public.delete_home_server_data_alone(p_home_id)` (V3.21ae): a signed-in
  /// member, and the home's only member, removes it; anyone else, or a home
  /// with two or more members, gets the zero result with `"alone": false`.
  Map<String, Object> deleteHomeServerDataAlone(String? uid, String? homeId) {
    if (uid == null || homeId == null || !isMember(homeId, uid)) {
      return {..._zero(), 'alone': false};
    }
    if ((members[homeId]?.length ?? 0) != 1) return {..._zero(), 'alone': false};
    return {...deleteHomeRows(homeId), 'alone': true};
  }

  /// Every row the server holds for [homeId], table by table.
  Map<String, int> rowsFor(String homeId) {
    final ev = {
      for (final e in events)
        if (e['home_id'] == homeId) e['id'] as String,
    };
    final codes = {
      for (final c in relay.codes.values)
        if (c.homeId == homeId && !_gone.contains('code:${c.code}')) c.code,
    };
    return {
      'homes': homes.contains(homeId) ? 1 : 0,
      'home_members': members[homeId]?.length ?? 0,
      'home_events': ev.length,
      'event_deliveries': deliveries.where((d) => ev.contains(d.$1)).length,
      'pairing_codes': codes.length,
      'pairing_requests': relay.requests.values
          .where((r) => codes.contains(r.code) && !_gone.contains('request:${r.id}'))
          .length,
      'invite_links': relay.inviteLinks.values
          .where((l) => l.homeId == homeId && !_gone.contains('link:${l.id}'))
          .length,
    };
  }

  int totalFor(String homeId) => rowsFor(homeId).values.fold(0, (a, b) => a + b);
}

/// One phone's signed-in server calls ([ServerCleanupClient]).
class _Client implements ServerCleanupClient {
  _Client(this.p);
  final _Phone p;
  _Server get s => p.server;

  @override
  String? get userId => p.signedOut ? null : p.userId;

  @override
  Future<void> callDeleteHome(String homeId) async {
    await p.killPoint('removeHome:before');
    s.calls.add(('delete_home_server_data', {'p_home_id': homeId}));
    if (!p.online) throw const SocketException('offline');
    if (!s.installed) {
      throw const PostgrestException(
        message: 'Could not find the function',
        code: 'PGRST202',
      );
    }
    final fail = s.failWith;
    if (fail != null) throw fail;
    p.lastResult = s.deleteHomeServerData(userId, homeId);
    // The server did it; the phone dies before it reads the answer.
    await p.killPoint('removeHome:after');
  }

  @override
  Future<Object?> callDeleteHomeIfAlone(String homeId) async {
    await p.killPoint('removeHomeIfAlone:before');
    s.calls.add(('delete_home_server_data_alone', {'p_home_id': homeId}));
    if (!p.online) throw const SocketException('offline');
    if (!s.installed) {
      throw const PostgrestException(
        message: 'Could not find the function',
        code: 'PGRST202',
      );
    }
    final fail = s.failWith;
    if (fail != null) throw fail;
    // An alpha.14 server before V3.21ae: the answer has no "alone" key.
    final result = s.aloneKeyMissing
        ? s.deleteHomeServerData(userId, homeId)
        : s.deleteHomeServerDataAlone(userId, homeId);
    p.lastResult = result;
    await p.killPoint('removeHomeIfAlone:after');
    return result;
  }

  @override
  Future<bool> homeExists(String homeId) async {
    if (!p.online) throw const SocketException('offline');
    // RLS on `homes` lets a signed-in user read the row.
    return s.homes.contains(homeId);
  }

  @override
  Future<String?> deviceToken() async => 'tok_${p.userId}';

  @override
  Future<void> deleteDevice(String token) async {
    await p.killPoint('device');
    if (!p.online) throw const SocketException('offline');
    // RLS: a user deletes only their own rows.
    if (s.devices[token] == p.userId) s.devices.remove(token);
  }

  @override
  Future<List<String>> listPhotos(String folder) async {
    await p.killPoint('photo');
    if (!p.online) throw const SocketException('offline');
    return (s.avatars[folder] ?? const <String>{}).toList();
  }

  @override
  Future<void> removePhotos(List<String> paths) async {
    for (final path in paths) {
      final i = path.indexOf('/');
      final owner = path.substring(0, i);
      // Storage RLS: only your own folder.
      if (owner == p.userId) s.avatars[owner]?.remove(path.substring(i + 1));
    }
  }

  @override
  String? get photoUrl => s.photoUrl[p.userId];

  @override
  Future<void> clearPhotoUrl() async => s.photoUrl[p.userId] = '';
}

// ---------------------------------------------------------------------------
// One phone (as v3_phase21_delete_e2e_test), with the server cleanup wired in.

class _Phone {
  _Phone(this.userId, this.name, this.bucket, this.server, this.root);

  final String userId;
  final String name;
  final P18Bucket bucket;
  final _Server server;
  _Relay get relay => server.relay;
  final Directory root;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final SodiumCryptoService crypto = SodiumCryptoService();
  late final EventStoreImpl events = EventStoreImpl(db: db, cryptoService: crypto);
  late final HomeKeyStore keys = HomeKeyStore(storage: _Storage());
  late final DeleteAskStore askStore = DeleteAskStore(
    prefix: 'cove_v321ac_ask_$userId',
  );
  String homeId = '';
  DateTime now = DateTime.utc(2026, 12, 28, 9);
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

  /// An alpha.13 phone: its ask has no time and it has no server cleanup.
  bool alpha13 = false;

  bool _online = true;
  bool get online => _online;
  set online(bool v) {
    _online = v;
    door.offline = !v;
  }

  late final P18Door door = service.storage as P18Door;
  bool keysGone = false;
  bool signedOut = false;
  final List<String> ran = <String>[];
  final Set<String> _seen = <String>{};
  Map<String, Object>? lastResult;

  /// The phone dies when it reaches this step: the step never finishes and
  /// nothing after it runs (a new [boot] plays the next open).
  String? killAt;
  Completer<void>? _killed;

  /// Completes when the phone has died at [killAt].
  Future<void> armKill(String step) {
    killAt = step;
    return (_killed = Completer<void>()).future;
  }

  Future<void> killPoint(String step) {
    if (killAt != step) return Future<void>.value();
    killAt = null;
    _killed?.complete();
    return Completer<void>().future; // never
  }

  /// The activity rows and outbox rows at the moment the wipe began.
  int? activityAtWipe;
  List<LocalOutboxEvent>? outboxAtWipe;

  late final ServerCleanup cleanup = ClientServerCleanup(
    _Client(this),
    // No timer may wake a dead phone's flow during the test.
    timeout: const Duration(days: 365),
  );

  late final DeleteSteps steps = DeleteSteps(
    store: askStore,
    removeStoredFiles: () async {
      await killPoint('files');
      ran.add('files');
      return service.deleteAllStoredForHome(homeId);
    },
    cancelLink: () async {
      await killPoint('link');
      ran.add('link');
      final was = relay.offline;
      relay.offline = !online;
      try {
        return await cancelOpenInviteLinkBeforeWipe(homes, homeId);
      } finally {
        relay.offline = was;
      }
    },
    wipeThisPhone: () async {
      await killPoint('wipe');
      ran.add('wipe');
      activityAtWipe ??= (await db.select(db.localActivityEvents).get()).length;
      outboxAtWipe ??= await outbox();
      for (final t in db.allTables) {
        await db.delete(t).go();
      }
      for (final e in root.listSync()) {
        e.deleteSync(recursive: true);
      }
    },
    deleteKeys: () async {
      await killPoint('keys');
      ran.add('keys');
      await keys.clearAll();
      keysGone = true;
    },
    signOut: () async {
      await killPoint('signOut');
      ran.add('signOut');
      signedOut = true;
    },
    server: alpha13 ? ServerCleanup.none : _Recorded(this, cleanup),
    homeId: () => homeId,
  );

  late final SyncDeleteAskTransport transport = SyncDeleteAskTransport(
    engine: engine,
    db: db,
    attempts: 2,
    pause: Duration.zero,
    flush: flush,
  );

  Future<void> flush() async {
    await killPoint('relay');
    if (!online) throw const SocketException('offline');
    ran.add('relay');
    await upload();
    await other.pull();
  }

  Future<List<LocalOutboxEvent>> outbox() async {
    final rows = await db
        .customSelect(
          'SELECT * FROM local_outbox_events ORDER BY rowid',
          readsFrom: {db.localOutboxEvents},
        )
        .get();
    return [for (final r in rows) db.localOutboxEvents.map(r.data)];
  }

  /// Up to the server: `home_events` rows (RLS: members of a home that
  /// exists), one delivery per other member. An expired ask leaves first.
  Future<void> upload() async {
    if (!online) return;
    if (!alpha13) await dropExpiredDeleteAsks(db);
    for (final r in await outbox()) {
      if (r.syncStatus != 'savedLocally') continue;
      if (server.events.any((e) => e['id'] == r.id)) continue;
      if (!server.isMember(r.homeId, userId)) continue;
      await events.markEventUploaded(r.id);
      server.events.add({
        'id': r.id,
        'home_id': r.homeId,
        'actor_id': r.actorId,
        'event_type': r.eventType,
        'encrypted_payload': r.encryptedPayload,
        'created_at': clock.now().toUtc().toIso8601String(),
      });
      for (final m in server.members[r.homeId] ?? const <String>{}) {
        if (m != userId) server.deliveries.add((r.id, m));
      }
    }
  }

  /// Down from the server: what a member may read.
  Future<void> pull() async {
    if (!online || keysGone || homeId.isEmpty) return;
    if (!server.isMember(homeId, userId)) return;
    for (final e in List.of(server.events)) {
      if (e['actor_id'] == userId || e['home_id'] != homeId) continue;
      if (!_seen.add(e['id'] as String)) continue;
      await engine.handleInboundEvent(
        Map<String, dynamic>.from(e),
        isLiveEvent: false,
      );
    }
  }

  Future<void> relayTo(_Phone to) async {
    await upload();
    await to.pull();
  }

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
    uploads: [PaperUpload(p18Pdf(900, seed))],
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
      'expense_date': DateTime.utc(2026, 12, 20).toIso8601String(),
      'category': 'Groceries',
      'is_transfer': false,
    },
  );

  /// Asks. An alpha.13 phone sends `{ask_id, asker_id}` only.
  Future<DeleteAsk> ask() async {
    if (!alpha13) {
      return DeleteAskFlow.ask(
        askerId: userId,
        transport: transport,
        store: askStore,
      );
    }
    final ms = clock.now().toUtc().millisecondsSinceEpoch;
    final a = DeleteAsk(
      id: 'a13_$userId',
      askerId: userId,
      at: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    );
    await askStore.saveMine(a);
    await transport.send(DeleteAskEvents.asked, {
      'ask_id': a.id,
      'asker_id': a.askerId,
    });
    return a;
  }

  Future<DeleteAskState> state() => askStore.load();

  /// What the app does when it opens (`V3DeleteAskHost._boot`): resume a
  /// waiting ask and read what arrived; carry on a yes being said; finish
  /// the asker's side after a yes. Returns the asker's result, if any.
  Future<ServerRemoval?> boot() async {
    var st = await state();
    if (st.mine != null && st.answer == DeleteAskAnswer.waiting) {
      await DeleteAskFlow.resumeAsk(st, transport);
      await pull();
      st = await state();
    }
    final theirs = st.theirs;
    if (st.answeringId != null && theirs != null) {
      await DeleteAskFlow.answerYes(theirs, steps, transport);
      return null;
    }
    if (st.answer == DeleteAskAnswer.yes && st.mine != null) {
      return (await DeleteAskFlow.finishAsker(st.mine!, steps, transport))?.$3;
    }
    return null;
  }

  /// This phone holds nothing: every table empty, no file, no key, no ask.
  Future<void> expectEmpty({bool signedOutToo = true}) async {
    for (final t in db.allTables) {
      expect(await db.select(t).get(), isEmpty, reason: '$userId ${t.actualTableName}');
    }
    expect(root.listSync(), isEmpty, reason: '$userId files');
    expect(await keys.getAllHomeIds(), isEmpty, reason: '$userId keys');
    expect((await state()).isEmpty, isTrue, reason: '$userId ask');
    if (signedOutToo) expect(signedOut, isTrue, reason: '$userId signed out');
  }

  /// The Delete everything sheet when the app knows no partner (V3.21ae):
  /// the link, then [DeleteSteps.wipeEverywhere], as
  /// `V3DeleteEverythingSheet._delete` with `purgeEverythingAndServer`.
  Future<ServerRemoval> aloneSheet() async {
    await steps.cancelLink();
    final (_, removal) = await steps.wipeEverywhere();
    return removal;
  }

  /// Nothing of the wipe ran here.
  List<String> get wiped => ran.where((s) => s != 'relay').toList();
}

/// Records each server step in the phone's step list.
class _Recorded implements ServerCleanup {
  _Recorded(this.p, this.inner);
  final _Phone p;
  final ServerCleanup inner;

  @override
  Future<ServerRemoval> removeHome(String homeId) async {
    p.ran.add('removeHome');
    return inner.removeHome(homeId);
  }

  @override
  Future<ServerRemoval> removeHomeIfAlone(String homeId) async {
    p.ran.add('removeHomeIfAlone');
    return inner.removeHomeIfAlone(homeId);
  }

  @override
  Future<bool> removeOwnDevice() async {
    p.ran.add('device');
    return inner.removeOwnDevice();
  }

  @override
  Future<bool> removeOwnPhoto() async {
    p.ran.add('photo');
    return inner.removeOwnPhoto();
  }
}

Future<Directory> _dir() async {
  final d = await Directory.systemTemp.createTemp('cove_v321ac_');
  addTearDown(() async {
    if (await d.exists()) await d.delete(recursive: true);
  });
  return d;
}

/// Two phones in one home, paired by a typed code, with spends, a shared
/// document, an open invite link and some other person's home on the
/// same server.
Future<(_Phone, _Phone, _Server)> _paired({
  bool sabaAlpha13 = false,
  bool ancyAlpha13 = false,
}) async {
  final bucket = P18Bucket();
  final server = _Server(_Relay());
  final saba = _Phone(_saba, 'Saba', bucket, server, await _dir())
    ..alpha13 = sabaAlpha13;
  final ancy = _Phone(_ancy, 'Ancy', bucket, server, await _dir())
    ..alpha13 = ancyAlpha13;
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
  final home = payload.homeId;
  saba.homeId = home;
  server.homes.add(home);
  server.members[home] = {_saba};
  bucket.members[home] = {_saba, _ancy};
  final code = await saba.homes.mintRotatingPairingCode(homeId: home);
  final session = await ancy.homes.submitPairingJoinRequest(code.code);
  final onSaba =
      (await server.relay.listPendingRequestsForCode(session.request.code)).single;
  await saba.homes.approvePairingRequest(
    request: onSaba,
    shownPublicKey: Uint8List.fromList(onSaba.joinerPublicKeyBytes),
  );
  await ancy.homes.completeApprovedPairingJoin(session);
  ancy.homeId = home;
  server.members[home]!.add(_ancy);

  // What each person has on the server outside the home.
  for (final u in [_saba, _ancy, _stranger]) {
    server.devices['tok_$u'] = u;
    server.avatars[u] = {'avatar_1.jpg', 'avatar_2.jpg'};
    server.photoUrl[u] =
        'https://x.supabase.co/storage/v1/object/public/avatars/$u/avatar_2.jpg';
  }
  // Someone else's home, which nothing here may touch.
  server.homes.add(_otherHome);
  server.members[_otherHome] = {_stranger, 'user_other_2'};
  server.events.add({'id': 'ev_other', 'home_id': _otherHome});
  server.deliveries.add(('ev_other', 'user_other_2'));

  // A lived-in home: spends both ways, a shared document, an open link.
  await saba.spend('s1');
  await ancy.spend('a1');
  await saba.addPaper();
  for (var i = 0; i < 3; i++) {
    await saba.relayTo(ancy);
    await ancy.relayTo(saba);
    await saba.service.run();
    await ancy.service.run();
  }
  await saba.homes.createInviteLink(homeId: home);
  // An open code with someone's pending request on it.
  final open = await saba.homes.mintRotatingPairingCode(homeId: home);
  await server.relay.submitJoinRequest(
    code: open.code,
    joinerId: 'user_joiner',
    joinerName: 'Someone',
    joinerPublicKey: base64.encode(List<int>.filled(32, 7)),
  );
  expect(await ancy.db.getPapers(home), hasLength(1));
  final rows = server.rowsFor(home);
  for (final t in ['homes', 'home_members', 'home_events', 'event_deliveries',
      'pairing_codes', 'pairing_requests', 'invite_links']) {
    expect(rows[t], greaterThan(0), reason: 'the server holds $t');
  }
  return (saba, ancy, server);
}

/// The other person's things on the server are untouched.
void _strangerUntouched(_Server s) {
  expect(s.rowsFor(_otherHome)['homes'], 1);
  expect(s.rowsFor(_otherHome)['home_members'], 2);
  expect(s.rowsFor(_otherHome)['home_events'], 1);
  expect(s.rowsFor(_otherHome)['event_deliveries'], 1);
  expect(s.devices['tok_$_stranger'], _stranger);
  expect(s.avatars[_stranger], hasLength(2));
  expect(s.photoUrl[_stranger], isNotEmpty);
}

/// Neither phone's token or own photo is left on the server.
void _ownTracesGone(_Server s, List<_Phone> phones) {
  for (final p in phones) {
    expect(s.devices.containsKey('tok_${p.userId}'), isFalse, reason: p.userId);
    expect(s.avatars[p.userId], isEmpty, reason: p.userId);
    expect(s.photoUrl[p.userId], '', reason: p.userId);
  }
}

/// The happy path from the ask to both phones wiped. Returns the asker's
/// server result.
Future<ServerRemoval?> _askAndYes(_Phone saba, _Phone ancy) async {
  await saba.ask();
  await saba.relayTo(ancy);
  final theirs = (await ancy.state()).theirs!;
  expect(await DeleteAskFlow.answerYes(theirs, ancy.steps, ancy.transport), isTrue);
  await saba.pull();
  expect((await saba.state()).answer, DeleteAskAnswer.yes);
  return saba.boot();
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

  group('1. Delete everything end to end, with the server cleanup', () {
    test('ask, yes: Ancy wipes after her yes is on the server; Saba reads '
        'it, removes the home on the server, then wipes. The server holds no '
        'row for the home and each phone holds nothing', () => _at(() async {
      final (saba, ancy, server) = await _paired();
      final home = saba.homeId;
      final result = await _askAndYes(saba, ancy);
      expect(result, ServerRemoval.done, reason: 'no leftovers line');
      expect(ancy.ran, ['files', 'relay', 'device', 'photo', 'wipe', 'keys', 'signOut']);
      expect(saba.ran.where((s) => s != 'relay'),
          ['files', 'link', 'removeHome', 'device', 'photo', 'wipe', 'keys', 'signOut']);
      expect(server.calls, hasLength(1));
      expect(saba.lastResult!['home'], isTrue);
      expect(server.rowsFor(home), {
        'homes': 0,
        'home_members': 0,
        'home_events': 0,
        'event_deliveries': 0,
        'pairing_codes': 0,
        'pairing_requests': 0,
        'invite_links': 0,
      });
      expect(saba.bucket.stored.keys.where((k) => k.startsWith(home)), isEmpty);
      _ownTracesGone(server, [saba, ancy]);
      _strangerUntouched(server);
      await saba.expectEmpty();
      await ancy.expectEmpty();
    }));

    test('no: nothing is deleted on either phone or on the server', () => _at(() async {
      final (saba, ancy, server) = await _paired();
      final before = server.rowsFor(saba.homeId);
      await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.answerNo((await ancy.state()).theirs!, ancy.transport, ancy.askStore);
      await ancy.relayTo(saba);
      expect((await saba.state()).answer, DeleteAskAnswer.no);
      expect(await saba.boot(), isNull);
      expect(saba.wiped, isEmpty);
      expect(ancy.wiped, isEmpty);
      expect(server.calls, isEmpty);
      final after = server.rowsFor(saba.homeId);
      expect(after['homes'], 1);
      expect(after['home_members'], before['home_members']);
      expect(after['home_events'], before['home_events']! + 2, reason: 'the ask and the no');
      expect(server.devices, hasLength(3));
      await saba.spend('after_no');
      await saba.relayTo(ancy);
      expect((await ancy.db.select(ancy.db.localExpenses).get()).map((e) => e.id),
          contains('after_no'));
    }));

    test('cancel: nothing is deleted; a later yes for it wipes nothing', () => _at(() async {
      final (saba, ancy, server) = await _paired();
      final ask = await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.cancel(ask, saba.transport, saba.askStore);
      await saba.relayTo(ancy);
      expect((await ancy.state()).theirs, isNull);
      await saba.askStore.apply(
        eventType: DeleteAskEvents.answered,
        payload: {'ask_id': ask.id, 'yes': true},
        authorId: _ancy,
        at: _clockNow,
      );
      expect(await saba.boot(), isNull);
      expect(await ancy.boot(), isNull);
      expect(saba.wiped, isEmpty);
      expect(ancy.wiped, isEmpty);
      expect(server.calls, isEmpty);
      expect(server.rowsFor(saba.homeId)['homes'], 1);
    }));

    test('both ask at once, both online: each reads the other\'s ask as a '
        'yes; both wipe; neither removes the home (the other may not have '
        'read its ask yet), so both done pages show the leftovers line and '
        'the rows stay until the sweep', () => _at(() async {
      final (saba, ancy, server) = await _paired();
      final home = saba.homeId;
      saba.online = false;
      ancy.online = false;
      await saba.ask();
      await ancy.ask();
      saba.online = true;
      ancy.online = true;
      await saba.upload();
      await ancy.upload();
      await saba.pull();
      await ancy.pull();
      expect((await saba.state()).answer, DeleteAskAnswer.yes);
      expect((await ancy.state()).answer, DeleteAskAnswer.yes);
      expect((await saba.state()).bothAsked, isTrue);
      expect(await saba.boot(), ServerRemoval.skipped);
      expect(await ancy.boot(), ServerRemoval.skipped);
      expect(server.calls, isEmpty);
      expect(server.rowsFor(home)['homes'], 1);
      expect(server.deleteHomeRows(home)['home'], isTrue, reason: 'the sweep');
      expect(server.totalFor(home), 0);
      _ownTracesGone(server, [saba, ancy]);
      _strangerUntouched(server);
      await saba.expectEmpty();
      await ancy.expectEmpty();
    }));

    test('both ask at once, Ancy closes Cove before she reads Saba\'s ask: '
        'Saba\'s phone must not remove the rows she still needs; her phone '
        'reads his ask later and wipes too (found by this harness: before '
        'the fix her phone was never wiped)', () => _at(() async {
      final (saba, ancy, server) = await _paired();
      final home = saba.homeId;
      saba.online = false;
      await saba.ask();
      await ancy.ask();
      await ancy.upload(); // on the server; she then closes Cove
      ancy.online = false;
      saba.online = true;
      await saba.upload();
      await saba.pull(); // reads Ancy's ask: both asked, so a yes
      expect((await saba.state()).answer, DeleteAskAnswer.yes);
      final first = await saba.boot();
      await saba.expectEmpty();
      // Later, Ancy opens Cove.
      ancy.online = true;
      _clockNow = _clockNow.add(const Duration(hours: 3));
      final second = await ancy.boot();
      await ancy.expectEmpty();
      expect([first, second], [ServerRemoval.skipped, ServerRemoval.skipped]);
      expect(server.rowsFor(home)['homes'], 1);
      expect(server.deleteHomeRows(home)['home'], isTrue, reason: 'the sweep');
      expect(server.totalFor(home), 0);
      _ownTracesGone(server, [saba, ancy]);
    }));

    test('an ask queued offline for 8 days is never sent: nothing is deleted '
        'anywhere, the server keeps the home', () => _at(() async {
      final (saba, ancy, server) = await _paired();
      saba.online = false;
      await saba.ask();
      _clockNow = _t0.add(const Duration(days: 8));
      saba.online = true;
      await saba.relayTo(ancy);
      expect(await saba.sent(DeleteAskEvents.asked), isEmpty);
      expect(server.events.where((e) => e['event_type'] == DeleteAskEvents.asked), isEmpty);
      expect((await saba.state()).isEmpty, isTrue);
      expect((await ancy.state()).isEmpty, isTrue);
      expect(await saba.boot(), isNull);
      expect(await ancy.boot(), isNull);
      expect(saba.wiped, isEmpty);
      expect(ancy.wiped, isEmpty);
      expect(server.calls, isEmpty);
      expect(server.rowsFor(saba.homeId)['homes'], 1);
    }));

    test('an alpha.13 asker (no time in the ask, no server cleanup): Ancy '
        'sees it with the server\'s time, says yes, both wipe; the alpha.13 '
        'phone never calls the function, so the home\'s rows stay until the '
        'sweep', () => _at(() async {
      final (saba, ancy, server) = await _paired(sabaAlpha13: true);
      final home = saba.homeId;
      _clockNow = _t0.add(const Duration(minutes: 5));
      await saba.ask();
      expect(await saba.sent(DeleteAskEvents.asked), [
        {'ask_id': 'a13_$_saba', 'asker_id': _saba},
      ]);
      _clockNow = _t0.add(const Duration(minutes: 9));
      await saba.relayTo(ancy);
      expect((await ancy.state()).theirs!.at, _clockNow, reason: 'the server\'s time');
      expect(await DeleteAskFlow.answerYes((await ancy.state()).theirs!, ancy.steps, ancy.transport), isTrue);
      await saba.pull();
      expect(await saba.boot(), ServerRemoval.skipped);
      expect(server.calls, isEmpty);
      await saba.expectEmpty();
      await ancy.expectEmpty();
      expect(server.rowsFor(home)['homes'], 1, reason: 'alpha.13 has no cleanup');
      expect(server.devices.containsKey('tok_$_ancy'), isFalse);
      expect(server.devices.containsKey('tok_$_saba'), isTrue);
      // Saba's sweep (Part B, by hand) removes them.
      expect(server.deleteHomeRows(home)['home'], isTrue);
      expect(server.totalFor(home), 0);
      _strangerUntouched(server);
    }));

    test('an alpha.13 answerer: the alpha.14 asker still cleans the server',
        () => _at(() async {
      final (saba, ancy, server) = await _paired(ancyAlpha13: true);
      expect(await _askAndYes(saba, ancy), ServerRemoval.done);
      expect(server.totalFor(saba.homeId), 0);
      expect(server.devices.containsKey('tok_$_saba'), isFalse);
      expect(server.devices.containsKey('tok_$_ancy'), isTrue,
          reason: 'alpha.13 removes its token only at sign-out, as before');
      await saba.expectEmpty();
      await ancy.expectEmpty();
    }));

    for (final (name, setUp, want) in <(String, void Function(_Server), ServerRemoval)>[
      ('not installed', (s) => s.installed = false, ServerRemoval.notInstalled),
      ('failing', (s) => s.failWith = const PostgrestException(message: 'boom', code: 'XX000'),
          ServerRemoval.failed),
    ]) {
      test('the function $name: both phones still wipe, the done page shows '
          'the leftovers line, tokens and photos go; the rows stay until '
          'the sweep', () => _at(() async {
        final (saba, ancy, server) = await _paired();
        final home = saba.homeId;
        setUp(server);
        expect(await _askAndYes(saba, ancy), want);
        expect(server.calls, hasLength(1), reason: 'no retry on a server answer');
        await saba.expectEmpty();
        await ancy.expectEmpty();
        _ownTracesGone(server, [saba, ancy]);
        expect(server.rowsFor(home)['homes'], 1);
        expect(server.deleteHomeRows(home)['home'], isTrue);
        expect(server.totalFor(home), 0);
        _strangerUntouched(server);
      }));
    }

    test('the asker offline at the server step: skipped after one retry, '
        'the phone still wipes', () => _at(() async {
      final (saba, ancy, server) = await _paired();
      await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.answerYes((await ancy.state()).theirs!, ancy.steps, ancy.transport);
      await saba.pull();
      saba.online = false;
      expect(await saba.boot(), ServerRemoval.skipped);
      expect(server.calls, hasLength(2));
      await saba.expectEmpty();
      await ancy.expectEmpty();
      expect(server.rowsFor(saba.homeId)['homes'], 1);
    }));

    test('a non-member or a signed-out caller changes nothing', () {
      final s = _Server(_Relay())
        ..homes.add('h')
        ..members['h'] = {'a', 'b'};
      expect(s.deleteHomeServerData(null, 'h')['home'], isFalse);
      expect(s.deleteHomeServerData(_stranger, 'h')['home'], isFalse);
      expect(s.homes, contains('h'));
      expect(s.deleteHomeServerData('a', 'h'),
          {'home': true, 'members': 2, 'events': 0, 'deliveries': 0});
      expect(s.deleteHomeServerData('a', 'h')['home'], isFalse, reason: 'twice is safe');
    });
  });

  group('1. the phone killed at each step, then opened again', () {
    // The asker's own ask is on the server before any yes can come, so its
    // finish never flushes ('relay' is not a step there).
    for (final step in [
      'files',
      'link',
      'removeHome:before',
      'removeHome:after',
      'device',
      'photo',
      'wipe',
      'keys',
      'signOut',
    ]) {
      test('the asker killed at $step', () => _at(() async {
        final (saba, ancy, server) = await _paired();
        final home = saba.homeId;
        await saba.ask();
        await saba.relayTo(ancy);
        await DeleteAskFlow.answerYes((await ancy.state()).theirs!, ancy.steps, ancy.transport);
        await saba.pull();
        final died = saba.armKill(step);
        unawaited(saba.boot());
        await Future.any([died, Future<void>.delayed(const Duration(seconds: 5))]);
        expect(saba.killAt, isNull, reason: 'died at $step');
        final result = await saba.boot();
        final calls = server.calls.length;
        expect(calls, lessThanOrEqualTo(2));
        if (step != 'signOut') {
          expect(result, ServerRemoval.done);
        }
        await saba.expectEmpty(signedOutToo: step != 'signOut');
        await ancy.expectEmpty();
        expect(server.totalFor(home), 0);
        _ownTracesGone(server, [saba, ancy]);
        _strangerUntouched(server);
      }));
    }

    for (final step in ['files', 'relay', 'device', 'photo', 'wipe', 'keys', 'signOut']) {
      test('the answerer killed at $step', () => _at(() async {
        final (saba, ancy, server) = await _paired();
        final home = saba.homeId;
        await saba.ask();
        await saba.relayTo(ancy);
        final theirs = (await ancy.state()).theirs!;
        await ancy.askStore.markAnswering(theirs.id);
        final died = ancy.armKill(step);
        unawaited(DeleteAskFlow.answerYes(theirs, ancy.steps, ancy.transport));
        await Future.any([died, Future<void>.delayed(const Duration(seconds: 5))]);
        expect(ancy.killAt, isNull, reason: 'died at $step');
        expect(server.calls, isEmpty, reason: 'the answerer never removes the home');
        await ancy.boot();
        await saba.pull();
        expect(await saba.boot(), ServerRemoval.done);
        expect(server.calls, hasLength(1));
        await saba.expectEmpty();
        await ancy.expectEmpty(signedOutToo: step != 'signOut');
        expect(server.totalFor(home), 0);
        _ownTracesGone(server, [saba, ancy]);
      }));
    }
  });

  group('3. V3.21ae: the alone sheet asks the server whether you are alone',
      () {
    const alone = [
      'link',
      'files',
      'removeHomeIfAlone',
      'device',
      'photo',
      'wipe',
      'keys',
      'signOut',
    ];

    test('the only member (Ancy left): the home goes, every row with it',
        () => _at(() async {
      final (saba, ancy, server) = await _paired();
      final home = saba.homeId;
      server.members[home]!.remove(_ancy);
      expect(await saba.aloneSheet(), ServerRemoval.done);
      expect(saba.ran, alone);
      expect(server.calls.single.$1, 'delete_home_server_data_alone');
      expect(server.calls.single.$2, {'p_home_id': home});
      expect(saba.lastResult!['alone'], isTrue);
      expect(server.totalFor(home), 0);
      await saba.expectEmpty();
      _ownTracesGone(server, [saba]);
      _strangerUntouched(server);
    }));

    test('paired phones, partner not loaded, alone sheet: the server counts '
        'two members and touches nothing; Saba is wiped; Ancy keeps the home '
        'and still syncs', () => _at(() async {
      final (saba, ancy, server) = await _paired();
      final home = saba.homeId;
      final before = server.rowsFor(home);
      expect(await saba.aloneSheet(), ServerRemoval.notAlone);
      expect(ServerRemoval.notAlone.leftovers, isFalse, reason: 'no line');
      expect(saba.ran, ['link', 'files', 'removeHomeIfAlone', 'wipe', 'keys', 'signOut']);
      expect(saba.ran, isNot(contains('removeHome')));
      expect(server.calls.single.$1, 'delete_home_server_data_alone');
      expect(saba.lastResult!['alone'], isFalse);
      expect(server.rowsFor(home), before);
      expect(server.isMember(home, _ancy), isTrue);
      expect(server.isMember(home, _saba), isTrue);
      // As Delete only on this phone: the token and photo stay.
      expect(server.devices['tok_$_saba'], _saba);
      expect(server.avatars[_saba], hasLength(2));
      expect(server.photoUrl[_saba], isNotEmpty);
      await saba.expectEmpty();
      expect(ancy.wiped, isEmpty);
      expect(await ancy.db.getPapers(home), hasLength(1));
      final events = server.rowsFor(home)['home_events']!;
      await ancy.spend('a2');
      await ancy.upload();
      expect(server.rowsFor(home)['home_events'], events + 1);
      _strangerUntouched(server);
    }));

    for (final (name, setUp, want) in <(String, void Function(_Server), ServerRemoval)>[
      ('not installed', (s) => s.installed = false, ServerRemoval.notInstalled),
      ('failing', (s) => s.failWith = const PostgrestException(message: 'boom', code: 'XX000'),
          ServerRemoval.failed),
      ('the V3.21aa function only (no "alone" key)', (s) => s.aloneKeyMissing = true,
          ServerRemoval.failed),
    ]) {
      test('alone, the function $name: the phone wipes, the token and photo '
          'go, the leftovers line stays', () => _at(() async {
        final (saba, ancy, server) = await _paired();
        server.members[saba.homeId]!.remove(_ancy);
        setUp(server);
        final r = await saba.aloneSheet();
        expect(r, want);
        expect(r.leftovers, isTrue);
        expect(saba.ran, alone);
        await saba.expectEmpty();
        _ownTracesGone(server, [saba]);
        _strangerUntouched(server);
      }));
    }

    test('alone and offline: skipped after one retry, the phone wipes',
        () => _at(() async {
      final (saba, ancy, server) = await _paired();
      server.members[saba.homeId]!.remove(_ancy);
      saba.online = false;
      final r = await saba.aloneSheet();
      expect(r, ServerRemoval.skipped);
      expect(r.leftovers, isTrue);
      expect(server.calls, hasLength(2));
      await saba.expectEmpty();
      expect(server.rowsFor(saba.homeId)['homes'], 1);
    }));

    for (final members in [1, 2]) {
      for (final step in ['removeHomeIfAlone:before', 'removeHomeIfAlone:after', 'device', 'wipe']) {
        if (members == 2 && step == 'device') continue; // never reached
        test('$members member(s), killed at $step, then the sheet again',
            () => _at(() async {
          final (saba, ancy, server) = await _paired();
          final home = saba.homeId;
          if (members == 1) server.members[home]!.remove(_ancy);
          final before = server.rowsFor(home);
          final died = saba.armKill(step);
          unawaited(saba.aloneSheet());
          await Future.any([died, Future<void>.delayed(const Duration(seconds: 5))]);
          expect(saba.killAt, isNull, reason: 'died at $step');
          final r = await saba.aloneSheet();
          expect(server.calls.length, lessThanOrEqualTo(2));
          await saba.expectEmpty();
          if (members == 1) {
            expect(r, ServerRemoval.done);
            expect(server.totalFor(home), 0);
            _ownTracesGone(server, [saba]);
          } else {
            expect(r, ServerRemoval.notAlone);
            expect(server.rowsFor(home), before);
            expect(server.devices['tok_$_saba'], _saba);
            expect(ancy.wiped, isEmpty);
          }
          _strangerUntouched(server);
        }));
      }
    }

    test('the asker and the answerer never ask whether they are alone',
        () => _at(() async {
      final (saba, ancy, server) = await _paired();
      await _askAndYes(saba, ancy);
      expect(saba.ran, isNot(contains('removeHomeIfAlone')));
      expect(ancy.ran, isNot(contains('removeHomeIfAlone')));
      expect(server.calls.map((c) => c.$1), ['delete_home_server_data']);
    }));

    test('the server function: a non-member, a signed-out caller or a home '
        'of two changes nothing; the only member removes it; twice is safe',
        () {
      final s = _Server(_Relay())
        ..homes.addAll(['h', 'one'])
        ..members['h'] = {'a', 'b'}
        ..members['one'] = {'a'};
      final zero = {'home': false, 'members': 0, 'events': 0, 'deliveries': 0, 'alone': false};
      expect(s.deleteHomeServerDataAlone(null, 'one'), zero);
      expect(s.deleteHomeServerDataAlone(_stranger, 'one'), zero);
      expect(s.deleteHomeServerDataAlone('a', 'h'), zero);
      expect(s.homes, containsAll(['h', 'one']));
      expect(s.deleteHomeServerDataAlone('a', 'one'),
          {'home': true, 'members': 1, 'events': 0, 'deliveries': 0, 'alone': true});
      expect(s.deleteHomeServerDataAlone('a', 'one'), zero, reason: 'twice is safe');
    });
  });

  group('2. what the server can see', () {
    test('the cleanup call carries only the home id', () => _at(() async {
      final (saba, ancy, server) = await _paired();
      await _askAndYes(saba, ancy);
      expect(server.calls.single.$1, 'delete_home_server_data');
      expect(server.calls.single.$2, {'p_home_id': saba.homeId});
    }));

    test('through a real SupabaseClient: one POST to the function with the '
        'body {"p_home_id": <home id>} and nothing else; never the live '
        'project', () async {
      final seen = <http.Request>[];
      final fake = MockClient((r) async {
        seen.add(r);
        return http.Response(
          '{"home":true,"members":2,"events":9,"deliveries":9}',
          200,
          headers: {'content-type': 'application/json'},
          request: r,
        );
      });
      final client = SupabaseClient(
        'https://cove-test.invalid',
        'anon-key-for-tests',
        httpClient: fake,
      );
      addTearDown(client.dispose);
      await SupabaseServerCleanupClient(client).callDeleteHome('home_abc');
      final r = seen.single;
      expect(r.method, 'POST');
      expect(r.url.host, 'cove-test.invalid');
      expect(r.url.path, '/rest/v1/rpc/delete_home_server_data');
      expect(r.url.query, isEmpty);
      expect(jsonDecode(r.body), {'p_home_id': 'home_abc'});
      final extra = r.headers.entries
          .where((h) => h.value.contains('home_abc') || h.value.contains(_saba))
          .toList();
      expect(extra, isEmpty, reason: 'no id in a header');
    });

    test('through a real SupabaseClient: the alone call is one POST to its '
        'function with {"p_home_id": <home id>}; never the live project',
        () async {
      final seen = <http.Request>[];
      final fake = MockClient((r) async {
        seen.add(r);
        return http.Response(
          '{"home":false,"members":0,"events":0,"deliveries":0,"alone":false}',
          200,
          headers: {'content-type': 'application/json'},
          request: r,
        );
      });
      final client = SupabaseClient(
        'https://cove-test.invalid',
        'anon-key-for-tests',
        httpClient: fake,
      );
      addTearDown(client.dispose);
      final answer =
          await SupabaseServerCleanupClient(client).callDeleteHomeIfAlone('home_abc');
      expect((answer as Map)['alone'], isFalse);
      final r = seen.single;
      expect(r.method, 'POST');
      expect(r.url.host, 'cove-test.invalid');
      expect(r.url.path, '/rest/v1/rpc/delete_home_server_data_alone');
      expect(r.url.query, isEmpty);
      expect(jsonDecode(r.body), {'p_home_id': 'home_abc'});
    });

    test('the alone path: no log line or outbox event carries a home id, a '
        'user id, a count or the answer', () => _at(() async {
      for (final members in [1, 2]) {
        final (saba, ancy, server) = await _paired();
        final home = saba.homeId;
        if (members == 1) server.members[home]!.remove(_ancy);
        final lines = <String>[];
        final was = debugPrint;
        debugPrint = (String? m, {int? wrapWidth}) => lines.add(m ?? '');
        try {
          await runZoned(
            saba.aloneSheet,
            zoneSpecification: ZoneSpecification(
              print: (_, _, _, line) => lines.add(line),
            ),
          );
        } finally {
          debugPrint = was;
        }
        for (final l in lines) {
          expect(l.contains(home), isFalse, reason: l);
          expect(l.contains(_saba) || l.contains(_ancy), isFalse, reason: l);
          expect(RegExp(r'"(members|events|deliveries|alone)"').hasMatch(l), isFalse, reason: l);
          expect(RegExp(r'ServerRemoval|removeHome|delete_home|notAlone').hasMatch(l),
              isFalse, reason: l);
        }
        for (final r in saba.outboxAtWipe!) {
          expect(r.payloadJson.contains('"alone"'), isFalse);
          expect(r.payloadJson.contains('delete_home_server_data'), isFalse);
        }
      }
    }));

    test('no log line, activity row or outbox event carries a home id, a '
        'user id or a count from the cleanup', () => _at(() async {
      final (saba, ancy, server) = await _paired();
      final home = saba.homeId;
      final lines = <String>[];
      final was = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => lines.add(m ?? '');
      try {
        await runZoned(
          () => _askAndYes(saba, ancy),
          zoneSpecification: ZoneSpecification(
            print: (_, _, _, line) => lines.add(line),
          ),
        );
      } finally {
        debugPrint = was;
      }
      final result = saba.lastResult!;
      final counts = [for (final k in ['members', 'events', 'deliveries']) '"$k"'];
      for (final l in lines) {
        expect(l.contains(home), isFalse, reason: l);
        expect(l.contains(_saba) || l.contains(_ancy), isFalse, reason: l);
        for (final c in counts) {
          expect(l.contains(c), isFalse, reason: l);
        }
        expect(l.contains(jsonEncode(result)), isFalse, reason: l);
        expect(RegExp(r'ServerRemoval|removeHome|delete_home').hasMatch(l), isFalse, reason: l);
      }
      // The cleanup wrote no activity row and queued no event on the way to
      // the wipe (both are read the moment the wipe begins).
      for (final p in [saba, ancy]) {
        expect(p.outboxAtWipe, isNotNull);
        for (final r in p.outboxAtWipe!) {
          expect(DeleteAskEvents.all.contains(r.eventType) ||
              r.eventType == 'expense_logged' ||
              r.eventType.startsWith('paper') ||
              r.eventType.contains('file') ||
              r.eventType.contains('home') ||
              r.eventType.contains('member'), isTrue, reason: r.eventType);
          expect(r.payloadJson.contains('"home":true'), isFalse);
          expect(r.payloadJson.contains('delete_home_server_data'), isFalse);
        }
      }
      expect(server.calls, hasLength(1));
    }));

    test('the activity log gains no row from the cleanup', () => _at(() async {
      final (saba, ancy, _) = await _paired();
      final before = (await saba.db.select(saba.db.localActivityEvents).get()).length;
      await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.answerYes((await ancy.state()).theirs!, ancy.steps, ancy.transport);
      await saba.pull();
      final beforeFinish = (await saba.db.select(saba.db.localActivityEvents).get()).length;
      expect(beforeFinish, before, reason: 'the three events are never activity');
      await saba.boot();
      expect(saba.activityAtWipe, beforeFinish, reason: 'nothing from the cleanup');
    }));

    test('no analytics or crash-report SDK, and the cleanup file has no log, '
        'report or activity call', () {
      final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
      for (final sdk in ['firebase_analytics', 'firebase_crashlytics', 'sentry',
          'mixpanel', 'amplitude', 'posthog', 'bugsnag', 'datadog']) {
        expect(pubspec.contains(sdk), isFalse, reason: sdk);
      }
      final src = File('lib/v3/more/profile/server_cleanup.dart').readAsStringSync();
      for (final call in ['debugPrint(', 'print(', 'log(', 'recordError', 'logEvent',
          'ActivityEvent', 'dispatchLocalEvent']) {
        expect(src.contains(call), isFalse, reason: call);
      }
    });
  });
}
