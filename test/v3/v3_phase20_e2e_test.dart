// V3.20j item 1: Phase 20 end to end, on two phones (`user_saba`,
// `user_ancy`). Screens at widget level over the existing fakes
// (`joining_harness.dart`, the Profile fixtures); across phones at service
// level: the real HomeController over the in-memory pairing relay (fake
// clock), two real sync engines over a fake relay, and the Phase 18 fake
// bucket (`phase18_two_phones.dart`) for the files. Never the live project,
// never the wall clock for anything a test checks.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/core/widgets/cove_sync_tick.dart';
import 'package:cove/features/activity/activity_models.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/auth/auth_gate.dart';
import 'package:cove/features/auth/sign_in_screen.dart';
import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/changelog/changelog_screen.dart';
import 'package:cove/features/home/home_controller.dart';
import 'package:cove/features/profile/delete_data_dialog.dart'
    show InviteLinkBeforeWipe;
import 'package:cove/features/profile/edit_profile_dialog.dart'
    show profilePhotoUploaderProvider;
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/preferences_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/roadmap/roadmap_screen.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/delete_ask.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/key_management/pairing_code_rotator.dart';
import 'package:cove/sync/key_management/pairing_crypto.dart';
import 'package:cove/sync/key_management/pairing_payload.dart';
import 'package:cove/sync/key_management/pairing_relay.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/share_gate.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/documents/paper_file_downloads.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/paper_file_uploads.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/paper_share.dart';
import 'package:cove/v3/documents/papers_repository.dart';
import 'package:cove/v3/home/home_headline.dart' show homeClockNowProvider;
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/widgets/home_day_one_body.dart';
import 'package:cove/v3/joining/join_problem.dart';
import 'package:cove/v3/joining/v3_about_you_screen.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/joining/v3_joined_screen.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/export/v3_export_sheet.dart';
import 'package:cove/v3/more/files/file_sync_providers.dart';
import 'package:cove/v3/more/files/file_sync_service.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/mood/mood_file_sync.dart';
import 'package:cove/v3/more/mood/mood_files.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/more/profile/v3_about_page.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/more/profile/v3_delete_ask_pages.dart';
import 'package:cove/v3/more/profile/v3_more_settings_page.dart';
import 'package:cove/v3/more/profile/v3_old_cove_switch.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:cove/v3/privacy/v3_partner_share_note.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/spends/v3_budget_setup_sheet.dart';
import 'package:cove/v3/time/sheets/time_sheet_widgets.dart' show V3TimeSwitch;
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart'
    show ProfileTestUser, profileOverrides;
import '../helpers/phase18_two_phones.dart';
import 'joining_harness.dart';

const String _saba = 'user_saba';
const String _ancy = 'user_ancy';
final DateTime _t0 = DateTime.utc(2026, 12, 12, 9);

/// The one clock every service-level test reads (moved by hand).
DateTime _clockNow = _t0;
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
  _SignedIn(this.user, [this.onSignOut]);
  final CoveUser user;
  final void Function()? onSignOut;
  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
  @override
  Future<void> signOut() async {
    onSignOut?.call();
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

// ---------------------------------------------------------------------------
// One phone: a real sync engine, the real HomeController, the Phase 18 file
// pieces over the shared fake bucket, and the Delete everything steps.

class _Phone {
  _Phone(this.userId, this.name, this.bucket, this.relay, this.root);

  final String userId;
  final String name;
  final P18Bucket bucket;
  final InMemoryPairingRelay relay;
  final Directory root;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final SodiumCryptoService crypto = SodiumCryptoService();
  late final EventStoreImpl events = EventStoreImpl(db: db, cryptoService: crypto);
  late final HomeKeyStore keys = HomeKeyStore(storage: _Storage());
  late final DeleteAskStore askStore = DeleteAskStore(
    prefix: 'cove_v320j_ask_$userId',
  );
  ShareSwitches switches = const ShareSwitches();
  String homeId = '';
  DateTime now = DateTime.utc(2026, 12, 12, 9);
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
    loadShareSwitches: () async => switches,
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
  bool online = true;
  bool keysGone = false;
  bool signedOut = false;
  final List<String> ran = <String>[];
  final Set<String> _relayed = <String>{};

  late final DeleteSteps steps = DeleteSteps(
    store: askStore,
    removeStoredFiles: () async {
      ran.add('files');
      return service.deleteAllStoredForHome(homeId);
    },
    cancelLink: () async {
      ran.add('link');
      return InviteLinkBeforeWipe.none;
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

  Future<void> flush() async {
    if (!online) return;
    ran.add('relay');
    await relayTo(other);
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

  /// The fake relay: everything new in this outbox, in order, accepted here
  /// and handed to [to] (unless its keys are gone).
  Future<void> relayTo(_Phone to) async {
    for (final r in await outbox()) {
      if (!_relayed.add(r.id)) continue;
      await events.markEventUploaded(r.id);
      if (to.keysGone) continue;
      await to.engine.handleInboundEvent({
        'id': r.id,
        'home_id': r.homeId,
        'actor_id': r.actorId,
        'event_type': r.eventType,
        'encrypted_payload': r.encryptedPayload,
        // The relay stamps the time it took the event (the fake clock).
        'created_at': clock.now().toUtc().toIso8601String(),
      }, isLiveEvent: false);
    }
  }

  /// The plain payloads of [type] this phone put on the relay.
  Future<List<Map<String, dynamic>>> sent(String type) async => [
    for (final r in await outbox())
      if (r.eventType == type)
        jsonDecode(r.payloadJson) as Map<String, dynamic>,
  ];

  Future<LocalPaper> addPaper({int seed = 1, String visibility = 'both'}) =>
      repo.addPaper(
        homeId: homeId,
        folderId: 'doc_folder:$homeId:insurance',
        name: 'Car insurance',
        ownerMemberId: userId,
        visibility: visibility,
        endsOn: '2027-06-01',
        uploads: [
          PaperUpload(p18Pdf(900, seed)),
          PaperUpload(p18Pdf(700, seed + 1)),
        ],
      );

  Future<List<LocalPaperFile>> filesOf(String paperId) async {
    final rows = await db.customSelect(
      'SELECT f.* FROM local_paper_files f JOIN local_paper_versions v '
      'ON v.id = f.version_id WHERE v.paper_id = ? ORDER BY v.added_at, f.position',
      variables: [Variable.withString(paperId)],
      readsFrom: {db.localPaperFiles, db.localPaperVersions},
    ).get();
    return [for (final r in rows) db.localPaperFiles.map(r.data)];
  }

  Uint8List bytesAt(String rel) => File('${root.path}/$rel').readAsBytesSync();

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

  Future<void> putIn(String id) => engine.dispatchLocalEvent(
    eventType: 'saving_entry_upserted',
    payload: {
      'id': id,
      'home_id': homeId,
      'kind_key': 'mutual_fund',
      'held_with': '',
      'amount': 500.0,
      'on_date': '2026-12-10',
      'source': 'one_time',
      // The home's maker (Saba) is "you" on the wire.
      'put_in_by': userId == _saba ? 'you' : 'ancy',
      'created_at': DateTime.utc(2026, 12, 10).toIso8601String(),
      'created_by': userId,
      'updated_at': DateTime.utc(2026, 12, 10).toIso8601String(),
      'updated_by': userId,
    },
  );

  Future<void> habit(String id) => engine.dispatchLocalEvent(
    eventType: 'habit_created',
    payload: {
      'id': id,
      'home_id': homeId,
      'name': 'Habit $id',
      'cadence': 'daily',
      'target_days_per_week': 7,
      'when_kind': 'anytime',
      'with_both': false,
      'started_on': '2026-12-01',
      'created_by': userId,
      'created_at': DateTime.utc(2026, 12, 1).toIso8601String(),
    },
  );

  Future<void> moodDay(String date, {required bool shared}) =>
      writer.saveMoodEntry(
        LocalMoodEntry(
          id: 'mood:$homeId:$userId:$date',
          homeId: homeId,
          memberId: userId,
          date: date,
          level: 4,
          fine: 70,
          feelingsJson: '["Calm"]',
          line: null,
          isShared: shared,
          createdAt: now,
          updatedAt: now,
        ),
      );

  Future<Set<String>> spendIds() async =>
      {for (final e in await db.select(db.localExpenses).get()) e.id};
  Future<Set<String>> savingIds() async =>
      {for (final e in await db.select(db.localSavingEntries).get()) e.id};
  Future<Set<String>> habitIds() async =>
      {for (final h in await db.select(db.localHabits).get()) h.id};
  Future<Set<String>> moodIds() async =>
      {for (final m in await db.select(db.localMoodEntries).get()) m.id};

  Future<DeleteAsk> ask() =>
      DeleteAskFlow.ask(askerId: userId, transport: transport, store: askStore);
}

Future<Directory> _dir() async {
  final d = await Directory.systemTemp.createTemp('cove_v320j_');
  addTearDown(() async {
    if (await d.exists()) await d.delete(recursive: true);
  });
  return d;
}

/// Two phones, signed in, with no Cove yet.
Future<(_Phone, _Phone)> _phones() async {
  final bucket = P18Bucket();
  final relay = InMemoryPairingRelay();
  final saba = _Phone(_saba, 'Saba', bucket, relay, await _dir());
  final ancy = _Phone(_ancy, 'Ancy', bucket, relay, await _dir());
  saba.other = ancy;
  ancy.other = saba;
  addTearDown(() async {
    saba.container.dispose();
    ancy.container.dispose();
    await saba.db.close();
    await ancy.db.close();
  });
  return (saba, ancy);
}

/// About you's Continue on Saba's phone: the home "Cove" with a new key.
Future<PairingPayload> _makeCove(_Phone saba) async {
  final payload = await saba.homes.createHome(name: kV3NewHomeName);
  saba.homeId = payload.homeId;
  saba.bucket.members[payload.homeId] = {_saba, _ancy};
  return payload;
}

/// Saba's phone shows the two words for the request on [code]; they match
/// Ancy's; Let them in; Ancy's phone opens the sealed key.
Future<void> _letIn(
  _Phone saba,
  _Phone ancy,
  PendingPairingJoinSession session,
) async {
  final onSaba =
      (await saba.relay.listPendingRequestsForCode(session.request.code)).single;
  final shown = Uint8List.fromList(onSaba.joinerPublicKeyBytes);
  final words = PairingCrypto.deriveVerificationWords(
    joinerPublicKey: shown,
    code: onSaba.code,
  );
  expect(words.shown, session.verificationWords.shown);
  expect(words.shown, words.shown.toLowerCase());
  await saba.homes.approvePairingRequest(request: onSaba, shownPublicKey: shown);
  await ancy.homes.completeApprovedPairingJoin(session);
  ancy.homeId = saba.homeId;
  expect(await ancy.keys.getKey(saba.homeId), await saba.keys.getKey(saba.homeId));
  expect(ancy.container.read(activeHomeIdProvider), saba.homeId);
}

/// Two phones in one Cove, paired by a typed code.
Future<(_Phone, _Phone)> _paired() async {
  final (saba, ancy) = await _phones();
  await _makeCove(saba);
  final code = await saba.homes.mintRotatingPairingCode(homeId: saba.homeId);
  final session = await ancy.homes.submitPairingJoinRequest(code.code);
  await _letIn(saba, ancy, session);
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

/// Phase 18 still works: a shared paper's files arrive byte for byte on the
/// other phone, and the stored copies are gone once received.
Future<void> _fileArrives(_Phone from, _Phone to, {int seed = 1}) async {
  final p = await from.addPaper(seed: seed);
  await _settle(from, to);
  final mine = await from.filesOf(p.id);
  final theirs = await to.filesOf(p.id);
  expect(mine, hasLength(2));
  expect(theirs.map((f) => f.id), mine.map((f) => f.id));
  for (var i = 0; i < mine.length; i++) {
    expect(
      to.bytesAt(theirs[i].localPath),
      from.bytesAt(mine[i].localPath),
      reason: 'byte-identical, still sealed',
    );
  }
  for (final name in from.bucket.stored.keys) {
    expect(name.startsWith('${from.homeId}/'), isFalse, reason: '$name left');
  }
  expect(from.bucket.refused, isEmpty);
}

/// Uploads a shared paper's files and stops there (not yet received).
Future<int> _storeOnly(_Phone p, {int seed = 5}) async {
  await p.addPaper(seed: seed);
  await p.service.run();
  return p.bucket.uploader.values.where((u) => u == p.userId).length;
}

// ---------------------------------------------------------------------------
// Widget-level fixtures.

class _Shell extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

/// Google sign-in, faked: the button signs Saba in.
class _Google extends AuthNotifier {
  int signIns = 0;
  int signOuts = 0;
  @override
  AsyncValue<CoveUser?> build() => const AsyncData<CoveUser?>(null);
  @override
  Future<void> signInWithGoogle() async {
    signIns++;
    state = const AsyncData<CoveUser?>(
      CoveUser(id: _saba, email: 'saba@example.com', displayName: 'Saba Google'),
    );
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    state = const AsyncData<CoveUser?>(null);
  }
}

class _Profile extends UserProfileNotifier {
  _Profile(this.log);
  final List<String> log;
  @override
  UserProfileState build() => const UserProfileState(
    displayName: 'Saba Google',
    email: 'saba@example.com',
  );
  @override
  Future<void> saveProfile({
    required String displayName,
    String? avatarUrl,
    required bool useInitials,
  }) async {
    log.add('save:$displayName');
    state = UserProfileState(
      displayName: displayName,
      avatarUrl: avatarUrl,
      email: state.email,
      hasCustomName: true,
    );
  }
}

/// The joining fake, which also makes the home (About you) and leaves it.
class _Homes extends FakeHomeController {
  _Homes(super.ref, super.script, this.log, [this.leave]);
  final List<String> log;
  final StoredFilesRemoval Function()? leave;

  @override
  Future<PairingPayload> createHome({
    required String name,
    String? description,
    String? currency,
  }) async {
    log.add('createHome:$name');
    return PairingPayload(
      homeId: 'home_new',
      homeName: name,
      symmetricKey: kJoinPayload.symmetricKey,
      inviterId: _saba,
      inviterName: 'Saba',
      createdAt: _t0,
    );
  }

  @override
  Future<StoredFilesRemoval?> leaveHome(String homeId) async {
    log.add('leave:$homeId');
    return leave?.call() ?? StoredFilesRemoval.none;
  }
}

class _Backup extends DriveBackupController {
  @override
  DriveBackupState build() => const DriveBackupState(isSupported: true);
}

const ValueKey<String> _firstKey = ValueKey<String>('first_route');

Future<void> _tapKey(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pump();
  await tester.tap(find.byKey(key));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// A joining page pushed over a first route, as the gate would show it.
Future<(List<String>, JoinScript)> _pumpJoin(
  WidgetTester tester,
  Widget page, {
  JoinScript? script,
}) async {
  final log = <String>[];
  final s = script ?? JoinScript();
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = const Size(393, 852) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        homeControllerProvider.overrideWith((ref) => _Homes(ref, s, log)),
        joiningOverrides(s)[1],
        driveBackupProvider.overrideWith(_Backup.new),
        userProfileProvider.overrideWith(() => _Profile(log)),
      ],
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            key: _firstKey,
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(builder: (_) => page),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return (log, s);
}

// --- Profile and settings ---------------------------------------------------

class _ExportFake extends CoveExportBuilder {
  _ExportFake() : super(db: _NoDb.instance, homeId: 'home_profile', viewerId: _saba, now: _profileNow);
  int rows = 12;
  bool fail = false;
  Completer<void>? gate;

  @override
  Future<int> rowCount(ExportRange range, {Set<ExportKind>? kinds}) async =>
      rows;

  @override
  Future<ExportFile?> make(
    ExportRange range,
    Set<ExportKind> kinds, {
    ExportFormat format = ExportFormat.csv,
    bool includePaperFiles = false,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    onProgress?.call(3, 10);
    await gate?.future;
    if (isCancelled?.call() ?? false) throw const ExportCancelledException();
    if (fail) throw StateError('disk full');
    if (rows == 0) return null;
    return ExportFile(
      'cove-dec-2026.csv',
      Uint8List.fromList(List<int>.filled(2048, 97)),
      'text/csv',
    );
  }
}

abstract final class _NoDb {
  static final AppDatabase instance = AppDatabase(NativeDatabase.memory());
}

class _Share implements PaperShare {
  PaperShareFile? shared;
  @override
  Future<void> share(List<PaperShareFile> files, {required String title}) async {
    shared = files.single;
  }
}

class _Lock implements DeviceLock {
  @override
  Future<bool> hasScreenLock() async => true;
  @override
  Future<bool> authenticate(String reason) async => true;
}

final DateTime _profileNow = DateTime(2026, 12, 12, 10, 30);

class _ProfileRig {
  final log = <String>[];
  final saved = <String>[];
  final shareSent = <(ShareKind, bool)>[];
  final script = JoinScript();
  final export = _ExportFake();
  final share = _Share();
  int signOuts = 0;
  StoredFilesRemoval leaveResult = StoredFilesRemoval.none;
  List<FormattedActivityItem> activity = const [];
}

List<Override> _profile(_ProfileRig rig, {DriveBackupState? backup}) => [
  ...profileOverrides(
    user: () => ProfileTestUser(saved: rig.saved),
    backup:
        backup ??
        DriveBackupState(
          isLoaded: true,
          isConnected: true,
          accountEmail: 'saba@example.com',
          hasPassphrase: true,
          lastBackupAt: DateTime(2026, 12, 12, 2, 14),
        ),
  ),
  homeControllerProvider.overrideWith(
    (ref) => _Homes(ref, rig.script, rig.log, () => rig.leaveResult),
  ),
  joiningOverrides(rig.script)[1],
  authProvider.overrideWith(
    () => _SignedIn(
      const CoveUser(id: _saba, email: 'saba@example.com', displayName: 'Saba'),
      () => rig.signOuts++,
    ),
  ),
  activeHomeIdProvider.overrideWith(() => _Active('home_profile')),
  profilePhotoUploaderProvider.overrideWithValue(
    (_, source) async => 'https://example.invalid/${source.name}.jpg',
  ),
  shareSettingWriterProvider.overrideWithValue(
    (k, on) async => rig.shareSent.add((k, on)),
  ),
  v3ActivityItemsProvider.overrideWith((ref) => Stream.value(rig.activity)),
  v3ExportBuilderProvider.overrideWithValue(rig.export),
  v3PaperShareProvider.overrideWithValue(rig.share),
  deviceLockProvider.overrideWithValue(_Lock()),
  paperLockIsWebProvider.overrideWithValue(false),
  homeClockNowProvider.overrideWithValue(_profileNow),
];

Future<void> _pumpProfile(
  WidgetTester tester,
  List<Override> overrides, {
  Widget home = const V3ProfilePage(),
  Size size = const Size(393, 1400),
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await withClock(Clock.fixed(_profileNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MediaQuery(
          data: MediaQueryData(size: size, disableAnimations: true),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: CoveTheme.lightTheme,
            home: V3ToastHost(autoDismiss: false, child: home),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> _row(WidgetTester tester, V3ProfileRow row) async {
  final f = find.byKey(V3ProfilePage.rowKey(row));
  await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

bool _on(WidgetTester tester, Key rowKey) => tester
    .widget<V3TimeSwitch>(
      find.descendant(of: find.byKey(rowKey), matching: find.byType(V3TimeSwitch)),
    )
    .on;

FormattedActivityItem _item(String id, DateTime at, String type) =>
    FormattedActivityItem(
      id: id,
      homeId: 'home_profile',
      actorId: _ancy,
      actorName: 'Ancy',
      actionText: 'logged',
      eventType: type,
      module: ActivityModule.all,
      icon: Icons.circle,
      timestamp: at,
      timeAgo: '',
      syncStatus: CoveSyncStatus.syncedToPartner,
      isPrivate: false,
      isLocalActor: false,
      rawPayload: type == kDevicePairedEventType
          ? const <String, dynamic>{}
          : const {
              'title': 'Toit',
              'category': 'Eating out',
              'amount': 2491,
              'currency': 'INR',
            },
    );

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

  // =========================================================================
  group('1. first open: Google, Welcome, About you, Invite, the two words', () {
    Future<(_Google, List<String>, JoinScript)> signUp(WidgetTester tester) async {
      final log = <String>[];
      final script = JoinScript()..nextCodes.addAll(['482913', '615204', '730118', '904417']);
      late _Google auth;
      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 852) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            v3ShellProvider.overrideWith(_Shell.new),
            authProvider.overrideWith(() => auth = _Google()),
            userHomesProvider.overrideWith(
              (ref) => Stream<List<LocalHome>>.value(const <LocalHome>[]),
            ),
            homeControllerProvider.overrideWith((ref) => _Homes(ref, script, log)),
            joiningOverrides(script, partner: null)[1],
            driveBackupProvider.overrideWith(_Backup.new),
            userProfileProvider.overrideWith(() => _Profile(log)),
          ],
          child: MaterialApp(theme: buildV3GoldenTheme(), home: const AuthGate()),
        ),
      );
      await tester.pumpAndSettle();
      // Signed out: Google sign-in.
      expect(find.byType(SignInScreen), findsOneWidget);
      await tester.tap(find.text('Sign in with Google'));
      await tester.pumpAndSettle();
      expect(auth.signIns, 1);
      // No Cove yet: the Welcome wheel, then About you.
      expect(find.byKey(V3WelcomeScreen.pageKey), findsOneWidget);
      await _tapKey(tester, V3WelcomeScreen.startKey);
      expect(find.byKey(V3AboutYouScreen.pageKey), findsOneWidget);
      expect(find.text('Saba Google'), findsOneWidget);
      for (final f in tester.widgetList<TextField>(find.byType(TextField))) {
        expect(f.key, V3AboutYouScreen.nameKey, reason: 'only the name is asked');
      }
      await tester.enterText(find.byKey(V3AboutYouScreen.nameKey), 'Saba');
      await tester.pump();
      await _tapKey(tester, V3AboutYouScreen.continueKey);
      await tester.pump(const Duration(milliseconds: 600));
      expect(log, ['save:Saba', 'createHome:Cove']);
      // Invite your partner, name-free, with the code.
      expect(find.byType(V3InviteScreen), findsOneWidget);
      expect(find.text('Invite your partner'), findsOneWidget);
      expect(find.text('482 913'), findsOneWidget);
      expect(find.byKey(V3InviteScreen.qrKey), findsOneWidget);
      expect(find.textContaining('Bring'), findsNothing);
      return (auth, log, script);
    }

    testWidgets('Let them in: a code typed at second 29 shows its two words, '
        'they stay past its 30, and "On Cove, both of you" leads home', (
      tester,
    ) async {
      final (_, _, script) = await signUp(tester);
      // The page rotates: the second code is on screen at 10 s.
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(find.text('615 204'), findsOneWidget);
      // Ancy claims the first code in its last second (made at 0 s).
      await tester.pump(const Duration(seconds: 19));
      script.requests.add([joinRequest()]);
      await tester.pumpAndSettle();
      expect(find.text('Ancy is joining'), findsOneWidget);
      final words = PairingCrypto.deriveVerificationWords(
        joinerPublicKey: joinRequest().joinerPublicKeyBytes,
        code: kJoinCode,
      );
      expect(tester.widget<Text>(find.byKey(V3InviteScreen.wordsKey)).data, words.shown);
      // Checking the words takes a while: past the code's 30 s they stay,
      // and no new code is made meanwhile.
      final made = script.calls.where((c) => c == 'createPairingCode').length;
      await tester.pump(const Duration(seconds: 15));
      expect(find.byKey(V3InviteScreen.wordsKey), findsOneWidget);
      expect(script.calls.where((c) => c == 'createPairingCode').length, made);
      await tester.tap(find.byKey(V3InviteScreen.letInKey));
      await tester.pumpAndSettle();
      expect(script.calls, contains('approve:req_1'));
      expect(find.byKey(V3JoinedScreen.pageKey), findsOneWidget);
      expect(find.text('Ancy is in'), findsOneWidget);
      expect(find.text('ON COVE, BOTH OF YOU'), findsOneWidget);
      await tester.tap(find.byKey(V3JoinedScreen.laterKey));
      await tester.pumpAndSettle();
      // Back on the gate's own route: the sign-up pages are gone and every
      // code the page made was ended.
      expect(find.byType(V3JoinedScreen), findsNothing);
      expect(find.byType(V3InviteScreen), findsNothing);
      expect(find.byType(V3AboutYouScreen), findsNothing);
      expect(script.expired, containsAll(['615204', '730118']));
    });

    testWidgets('Not them: nobody joins, the code is ended, a new one shows',
        (tester) async {
      final (_, _, script) = await signUp(tester);
      script.requests.add([joinRequest()]);
      await tester.pumpAndSettle();
      expect(find.text('Ancy is joining'), findsOneWidget);
      script.requests.add(const []);
      await tester.tap(find.byKey(V3InviteScreen.notThemKey));
      await tester.pumpAndSettle();
      expect(script.calls, contains('decline:req_1'));
      expect(script.calls.where((c) => c.startsWith('approve')), isEmpty);
      expect(script.expired, contains(kJoinCode));
      expect(find.byKey(V3JoinedScreen.pageKey), findsNothing);
      expect(find.byType(V3InviteScreen), findsOneWidget);
      expect(find.text('615 204'), findsOneWidget);
      // Later (sign-up): leaves for home; the codes end.
      await _tapKey(tester, V3InviteScreen.doneKey);
      await tester.pumpAndSettle();
      expect(find.byType(V3InviteScreen), findsNothing);
    });

    testWidgets('Home day one: three steps, no invite step', (tester) async {
      await loadV3GoldenAssets(tester);
      const fresh = V3HomeDayOneState(
        hasIncome: false,
        hasPlan: false,
        hasOtherRecords: false,
        hasBudget: false,
      );
      // A Cove with a partner and nothing in it is still day one.
      expect(fresh.showDayOneBody, isTrue);
      final taps = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildV3GoldenTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: V3HomeDayOneBody(
                  state: fresh,
                  onAddIncome: () => taps.add('income'),
                  onSetBudget: () => taps.add('budget'),
                  onAddFirstPlan: () => taps.add('plan'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('STEP 1 OF 3', findRichText: true), findsOneWidget);
      expect(find.textContaining('nvite'), findsNothing);
      expect(find.textContaining('partner'), findsNothing);
      for (final k in [
        V3HomeDayOneBody.stepIncomeKey,
        V3HomeDayOneBody.stepBudgetKey,
        V3HomeDayOneBody.stepPlanKey,
      ]) {
        await tester.tap(find.byKey(k));
      }
      expect(taps, ['income', 'budget', 'plan']);
    });
  });

  // =========================================================================
  group("2. the partner's phone: by link, by QR, by typed code", () {
    Future<void> intoTheCove(WidgetTester tester, List<String> log, JoinScript s) async {
      s.approval.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(V3AboutYouScreen.pageKey), findsOneWidget);
      expect(find.text('JOINING SABA'), findsOneWidget);
      await tester.enterText(find.byKey(V3AboutYouScreen.nameKey), 'Ancy');
      await tester.pump();
      await _tapKey(tester, V3AboutYouScreen.continueKey);
      await tester.pumpAndSettle();
      // The joiner's name is saved; no home is made.
      expect(log, ['save:Ancy']);
      expect(find.byKey(_firstKey), findsOneWidget);
    }

    testWidgets('by link: Join Saba on Cove, then About you, then home', (
      tester,
    ) async {
      final (log, s) = await _pumpJoin(
        tester,
        const V3JoinScreen(inviteToken: kLinkToken),
      );
      expect(find.text('Join Saba on Cove'), findsNWidgets(2));
      await _tapKey(tester, V3JoinScreen.joinKey);
      expect(s.calls, containsAllInOrder(['previewLink', 'redeemLink']));
      await intoTheCove(tester, log, s);
    });

    testWidgets('by QR: the six digits read, then Join', (tester) async {
      final (log, s) = await _pumpJoin(
        tester,
        const V3JoinScreen(debugScanned: kJoinCode),
      );
      expect(s.calls, ['preview:$kJoinCode']);
      expect(find.text('Join Saba on Cove'), findsNWidgets(2));
      await _tapKey(tester, V3JoinScreen.joinKey);
      expect(s.calls.last, 'joinCode:$kJoinCode');
      await intoTheCove(tester, log, s);
    });

    testWidgets('by typed code: Join claims it at once and waits', (tester) async {
      final (log, s) = await _pumpJoin(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
      );
      await typeJoinCode(tester);
      expect(s.calls, ['preview:$kJoinCode', 'joinCode:$kJoinCode']);
      expect(find.text('Join Saba on Cove'), findsOneWidget);
      await intoTheCove(tester, log, s);
    });

    testWidgets('Not them on the other phone: the joiner hears no, and stays '
        'out', (tester) async {
      final s = JoinScript()
        ..joinError = StateError('Join request was declined by the home owner.');
      await _pumpJoin(
        tester,
        const V3JoinScreen(initialShowManualInput: true),
        script: s,
      );
      await typeJoinCode(tester);
      await tester.pumpAndSettle();
      expect(find.text('Join request was declined by the home owner.'), findsOneWidget);
      expect(find.byKey(V3AboutYouScreen.pageKey), findsNothing);
    });
  });

  // =========================================================================
  group('3. pairing across two phones (real HomeController, fake relay and '
      'clock), then a shared paper arrives', () {
    test('typed code: same words, same key, the file arrives', () => _at(() async {
      final (saba, ancy) = await _phones();
      final payload = await _makeCove(saba);
      expect(payload.homeName, 'Cove');
      final code = await saba.homes.mintRotatingPairingCode(homeId: saba.homeId);
      expect(code.expiresAt, _t0.add(const Duration(seconds: 30)));
      final who = await ancy.homes.previewPairingCode(code.code);
      expect(who.inviterName, 'Saba');
      final session = await ancy.homes.submitPairingJoinRequest(code.code);
      await _letIn(saba, ancy, session);
      // Activity on Saba's phone only, with no code in it.
      final paired = await (saba.db.select(saba.db.localActivityEvents)
            ..where((t) => t.eventType.equals(kDevicePairedEventType)))
          .get();
      expect(paired.single.payloadJson, isNot(contains(code.code)));
      await _fileArrives(saba, ancy);
      await _fileArrives(ancy, saba, seed: 7);
    }));

    test('QR: the QR carries the bare six digits (never the key); the scanned '
        'text joins like a typed code', () => _at(() async {
      final (saba, ancy) = await _phones();
      await _makeCove(saba);
      final code = await saba.homes.mintRotatingPairingCode(homeId: saba.homeId);
      // The Invite page draws `QrImageView(data: code)`.
      final scanned = code.code;
      expect(scanned, matches(RegExp(r'^\d{6}$')));
      final key = base64UrlEncode((await saba.keys.getKey(saba.homeId))!);
      expect(scanned, isNot(contains(key)));
      await ancy.homes.previewPairingCode(scanned);
      final session = await ancy.homes.submitPairingJoinRequest(scanned);
      await _letIn(saba, ancy, session);
      await _fileArrives(saba, ancy);
    }));

    test('link: previewed without spending it, redeemed for a code, then the '
        'words; the link works once', () => _at(() async {
      final (saba, ancy) = await _phones();
      await _makeCove(saba);
      final link = await saba.homes.createInviteLink(homeId: saba.homeId);
      expect(link.expiresAt, _t0.add(const Duration(days: 7)));
      final who = await ancy.homes.previewInviteLink(link.token);
      expect(who.inviterName, 'Saba');
      final code = await ancy.homes.redeemInviteLink(link.token);
      final session = await ancy.homes.submitPairingJoinRequest(code);
      await _letIn(saba, ancy, session);
      await expectLater(
        ancy.homes.previewInviteLink(link.token),
        throwsA(isA<Exception>()),
      );
      await _fileArrives(saba, ancy);
    }));

    test('a code typed in the last second of its 30 joins on that code, with '
        'the same two words on both phones, even when Let them in comes '
        'after the 30', () => _at(() async {
      final (saba, ancy) = await _phones();
      await _makeCove(saba);
      final first = await saba.homes.mintRotatingPairingCode(homeId: saba.homeId);
      _clockNow = _t0.add(const Duration(seconds: 10));
      final second = await saba.homes.mintRotatingPairingCode(homeId: saba.homeId);
      _clockNow = _t0.add(const Duration(seconds: 20));
      final third = await saba.homes.mintRotatingPairingCode(homeId: saba.homeId);
      expect({first.code, second.code, third.code}, hasLength(3));
      _clockNow = _t0.add(const Duration(seconds: 29, milliseconds: 900));
      final session = await ancy.homes.submitPairingJoinRequest(first.code);
      expect(session.request.code, first.code);
      // The words of the code on screen now are not these.
      expect(
        PairingCrypto.deriveVerificationWords(
          joinerPublicKey: session.keyPair.publicKey,
          code: third.code,
        ).shown,
        isNot(session.verificationWords.shown),
      );
      // Saba reads the words for a while.
      _clockNow = _t0.add(const Duration(seconds: 45));
      await _letIn(saba, ancy, session);
      await _fileArrives(saba, ancy);
    }));

    test('a code one moment past its 30 is refused', () => _at(() async {
      final (saba, ancy) = await _phones();
      await _makeCove(saba);
      final code = await saba.homes.mintRotatingPairingCode(homeId: saba.homeId);
      _clockNow = _t0.add(const Duration(seconds: 30));
      await expectLater(
        ancy.homes.previewPairingCode(code.code),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        ancy.homes.submitPairingJoinRequest(code.code),
        throwsA(
          isA<StateError>().having((e) => e.message, 'message', contains('expired')),
        ),
      );
      expect(await ancy.keys.getKey(saba.homeId), isNull);
    }));

    test('Not them: Ancy never gets the key; a new code then joins and the '
        'file arrives', () => _at(() async {
      final (saba, ancy) = await _phones();
      await _makeCove(saba);
      final code = await saba.homes.mintRotatingPairingCode(homeId: saba.homeId);
      final session = await ancy.homes.submitPairingJoinRequest(code.code);
      await saba.homes.declinePairingRequest(session.request.id);
      await saba.homes.expirePairingCodes([code.code]);
      await expectLater(
        ancy.homes.completeApprovedPairingJoin(session),
        throwsA(
          isA<StateError>().having((e) => e.message, 'message', contains('declined')),
        ),
      );
      expect(await ancy.keys.getKey(saba.homeId), isNull);
      // The code is dead.
      await expectLater(
        ancy.homes.submitPairingJoinRequest(code.code),
        throwsA(isA<StateError>()),
      );
      _clockNow = _t0.add(const Duration(seconds: 10));
      final again = await saba.homes.mintRotatingPairingCode(homeId: saba.homeId);
      await _letIn(
        saba,
        ancy,
        await ancy.homes.submitPairingJoinRequest(again.code),
      );
      await _fileArrives(saba, ancy);
    }));
  });

  // =========================================================================
  group('4. Profile: edit from the photo, every row, Sign out, Leave', () {
    testWidgets('the photo and the name open Edit profile; Save keeps the '
        'name', (tester) async {
      final rig = _ProfileRig();
      await _pumpProfile(tester, _profile(rig));
      expect(find.byKey(V3ProfilePhoto.pencilKey), findsOneWidget);
      await tester.tap(find.byKey(V3ProfilePage.nameKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditProfileSheet.sheetKey), findsOneWidget);
      await tester.tap(find.byKey(V3EditProfileSheet.backKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ProfilePage.editKey));
      await tester.pumpAndSettle();
      expect(find.text('Ancy sees your name and photo.'), findsOneWidget);
      await tester.enterText(find.byKey(V3EditProfileSheet.nameKey), 'Sabu');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3EditProfileSheet.changePhotoKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3PickerRows.rowKey(V3EditProfileSheet.pickLabel)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3EditProfileSheet.saveKey));
      await tester.pumpAndSettle();
      expect(rig.saved, ['Sabu|https://example.invalid/gallery.jpg|false']);
      expect(find.byKey(V3EditProfileSheet.sheetKey), findsNothing);
    });

    testWidgets('every row opens what it should', (tester) async {
      final rig = _ProfileRig();
      await _pumpProfile(tester, _profile(rig), size: const Size(393, 2400));
      final pages = <V3ProfileRow, Finder>{
        V3ProfileRow.home: find.byType(V3InviteScreen),
        V3ProfileRow.privacy: find.byKey(V3PrivacyPage.pageKey),
        V3ProfileRow.reminders: find.byKey(V3RemindersPage.pageKey),
        V3ProfileRow.categories: find.byKey(V3CategoriesPage.pageKey),
        V3ProfileRow.moreSettings: find.byKey(V3MoreSettingsPage.pageKey),
      };
      for (final e in pages.entries) {
        await _row(tester, e.key);
        expect(e.value, findsOneWidget, reason: e.key.name);
        await _back(tester);
        expect(e.value, findsNothing, reason: e.key.name);
      }
      // The pop-ups: Month, Export, Sign out, Leave, Delete everything.
      await _row(tester, V3ProfileRow.month);
      expect(find.byKey(V3BudgetSetupSheet.sheetKey), findsOneWidget);
      await _back(tester);
      await _row(tester, V3ProfileRow.export);
      expect(find.byKey(V3ExportSheet.sheetKey), findsOneWidget);
      await _back(tester);
      for (final (row, q) in [
        (V3ProfileRow.signOut, 'SIGN OUT?'),
        (V3ProfileRow.leaveHome, 'LEAVE THIS COVE?'),
      ]) {
        await _row(tester, row);
        expect(find.text(q), findsOneWidget, reason: row.name);
        await tester.tap(find.byKey(V3ProfileConfirmSheet.keepKey));
        await tester.pumpAndSettle();
      }
      await _row(tester, V3ProfileRow.deleteEverything);
      expect(find.byKey(V3DeleteEverythingSheet.sheetKey), findsOneWidget);
      await tester.tap(find.byKey(V3DeleteEverythingSheet.keepKey));
      await tester.pumpAndSettle();
      // Keep changed nothing.
      expect(rig.signOuts, 0);
      expect(rig.log, isEmpty);
    });

    testWidgets('Sign out: "Sign back in with Google", then signed out', (
      tester,
    ) async {
      final rig = _ProfileRig();
      await _pumpProfile(tester, _profile(rig), size: const Size(393, 2400));
      await _row(tester, V3ProfileRow.signOut);
      expect(
        find.text('Your Cove stays on Ancy’s phone. Sign back in with Google.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(V3ProfileConfirmSheet.confirmKey));
      await tester.pumpAndSettle();
      expect(rig.signOuts, 1);
    });

    testWidgets('Leave this Cove: leaves the active Cove; a copy left on the '
        'server is said once', (tester) async {
      final rig = _ProfileRig();
      await _pumpProfile(tester, _profile(rig), size: const Size(393, 2400));
      rig.leaveResult = const StoredFilesRemoval(removed: 1, unreachable: 1);
      await _row(tester, V3ProfileRow.leaveHome);
      expect(find.text(V3LeaveHomeSheet.lineFor('Ancy')), findsOneWidget);
      await tester.tap(find.byKey(V3ProfileConfirmSheet.confirmKey));
      await tester.pumpAndSettle();
      expect(rig.log, ['leave:home_profile']);
      expect(find.byKey(V3FilesLeftPopup.popupKey), findsOneWidget);
    });

    test('Leave this Cove across phones: the leaver\'s stored copies go, its '
        'key and Cove go; the other phone keeps what arrived', () => _at(() async {
      final (saba, ancy) = await _paired();
      await _fileArrives(ancy, saba);
      final stored = await _storeOnly(saba);
      expect(stored, 2);
      final res = await saba.homes.leaveHome(saba.homeId);
      expect(res!.removed, 2);
      expect(res.allReached, isTrue);
      expect(saba.bucket.stored, isEmpty);
      expect(await saba.keys.getKey(saba.homeId), isNull);
      expect(await saba.db.select(saba.db.localHomes).get(), isEmpty);
      expect(await ancy.keys.getKey(saba.homeId), isNotNull);
      expect(await ancy.db.getPapers(ancy.homeId), isNotEmpty);
    }));
  });

  // =========================================================================
  group('5. More settings: every page and state (V3.20f)', () {
    testWidgets('each row from Profile: Notifications, Currency, Pair a '
        'device, Activity, Backup, About, Roadmap, How private', (tester) async {
      final rig = _ProfileRig();
      await _pumpProfile(tester, _profile(rig), size: const Size(393, 2400));
      await _row(tester, V3ProfileRow.moreSettings);
      final opens = <V3MoreSettingsRow, Finder>{
        V3MoreSettingsRow.notifications: find.byKey(V3NotificationsPage.pageKey),
        V3MoreSettingsRow.pairDevice: find.byType(V3InviteScreen),
        V3MoreSettingsRow.activity: find.byKey(V3ActivityPage.pageKey),
        V3MoreSettingsRow.backup: find.byKey(V3BackupPage.pageKey),
        V3MoreSettingsRow.about: find.byKey(V3AboutPage.pageKey),
        V3MoreSettingsRow.roadmap: find.byType(RoadmapScreen),
        V3MoreSettingsRow.howPrivate: find.byKey(V3HowPrivatePage.pageKey),
      };
      for (final e in opens.entries) {
        final row = find.byKey(V3MoreSettingsPage.rowKey(e.key));
        if (e.key == V3MoreSettingsRow.roadmap) {
          // The old Roadmap page keeps a spinner going: no settle.
          await tester.scrollUntilVisible(
            row,
            200,
            scrollable: find.byType(Scrollable).last,
          );
          await tester.tap(row);
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(e.value, findsOneWidget, reason: e.key.name);
          await tester.binding.handlePopRoute();
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          continue;
        }
        await _tap(tester, row);
        expect(e.value, findsOneWidget, reason: e.key.name);
        await _back(tester);
      }
      // Pair a device opens the one name-free Invite page.
      expect(rig.script.calls, contains('createPairingCode'));
      await _tap(
        tester,
        find.byKey(V3MoreSettingsPage.rowKey(V3MoreSettingsRow.currency)),
      );
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.text('CURRENCY'), findsOneWidget);
    });

    testWidgets('Notifications: every area off, then on again', (tester) async {
      final rig = _ProfileRig();
      await _pumpProfile(tester, _profile(rig), home: const V3NotificationsPage());
      for (final a in V3NotifArea.values) {
        final k = V3NotificationsPage.toggleKey(a);
        expect(_on(tester, k), isTrue, reason: a.name);
        await _tap(tester, find.byKey(k));
        expect(_on(tester, k), isFalse, reason: a.name);
      }
      for (final a in V3NotifArea.values) {
        final k = V3NotificationsPage.toggleKey(a);
        await _tap(tester, find.byKey(k));
        expect(_on(tester, k), isTrue, reason: a.name);
      }
      expect(find.text('Asks from Ancy always come through.'), findsOneWidget);
    });

    testWidgets('Reminders: quiet hours, and each check-in off and on', (
      tester,
    ) async {
      final rig = _ProfileRig();
      await _pumpProfile(tester, _profile(rig), home: const V3RemindersPage());
      expect(find.text('Till'), findsOneWidget);
      for (final k in [
        V3RemindersPage.billsKey,
        V3RemindersPage.sipsKey,
        V3RemindersPage.plansKey,
      ]) {
        expect(_on(tester, k), isTrue);
        await _tap(tester, find.byKey(k));
        expect(_on(tester, k), isFalse);
        await _tap(tester, find.byKey(k));
        expect(_on(tester, k), isTrue);
      }
      expect(_on(tester, V3RemindersPage.moodKey), isFalse);
      await _tap(tester, find.byKey(V3RemindersPage.moodKey));
      expect(_on(tester, V3RemindersPage.moodKey), isTrue);
    });

    testWidgets('Activity: none yet, then many days with a pairing', (
      tester,
    ) async {
      final rig = _ProfileRig();
      await _pumpProfile(tester, _profile(rig), home: const V3ActivityPage());
      expect(find.byKey(V3ActivityPage.emptyKey), findsOneWidget);
      rig.activity = [
        _item('a', _profileNow.subtract(const Duration(minutes: 2)), 'expense_logged'),
        _item('b', DateTime(2026, 12, 11, 18), kDevicePairedEventType),
        _item('c', DateTime(2026, 12, 2, 8), 'expense_logged'),
      ];
      await _pumpProfile(tester, _profile(rig), home: const V3ActivityPage());
      expect(find.byKey(V3ActivityPage.emptyKey), findsNothing);
      for (final d in ['Today', 'Yesterday', 'Wed, 2 Dec']) {
        expect(find.byKey(V3ActivityPage.dayKey(d)), findsOneWidget, reason: d);
      }
      expect(find.text('Ancy paired a new phone'), findsOneWidget);
      expect(find.text('Ancy added Toit'), findsNWidgets(2));
    });

    testWidgets('Backup and restore: backed up, not yet, and the web', (
      tester,
    ) async {
      final rig = _ProfileRig();
      var backUps = 0;
      var restores = 0;
      await _pumpProfile(
        tester,
        _profile(rig),
        home: V3BackupPage(
          onBackUp: (_, _) async => backUps++,
          onRestore: (_) async => restores++,
        ),
      );
      expect(find.text('BACKED UP'), findsOneWidget);
      expect(find.textContaining('Today, 2:14 AM', findRichText: true), findsOneWidget);
      await _tap(tester, find.byKey(V3BackupPage.backUpNowKey));
      await _tap(tester, find.byKey(V3BackupPage.restoreKey));
      expect((backUps, restores), (1, 1));

      await _pumpProfile(
        tester,
        _profile(
          rig,
          backup: const DriveBackupState(isLoaded: true, isConnected: true),
        ),
        home: const V3BackupPage(),
      );
      expect(find.textContaining('No backups yet', findRichText: true), findsOneWidget);

      await _pumpProfile(
        tester,
        _profile(rig, backup: const DriveBackupState(isSupported: false)),
        home: const V3BackupPage(),
      );
      expect(find.text(V3BackupPage.webLine), findsOneWidget);
      expect(find.byKey(V3BackupPage.backUpNowKey), findsNothing);
    });

    testWidgets("About: the version, What's new, Terms, Privacy policy, and "
        'Use the old Cove', (tester) async {
      final rig = _ProfileRig();
      await _pumpProfile(tester, _profile(rig), home: const V3AboutPage());
      expect(find.byKey(V3AboutPage.logoKey), findsOneWidget);
      expect(find.textContaining('Version v3.1-alpha.', findRichText: true), findsOneWidget);
      await _tap(tester, find.byKey(V3AboutPage.rowKey(V3AboutRow.whatsNew)));
      expect(find.byType(ChangelogScreen), findsOneWidget);
      await _back(tester);
      for (final r in [V3AboutRow.terms, V3AboutRow.privacy]) {
        await _tap(tester, find.byKey(V3AboutPage.rowKey(r)));
        expect(find.byKey(V3TermsPage.pageKey), findsOneWidget, reason: r.name);
        await _back(tester);
      }
      await _tap(tester, find.byKey(V3AboutPage.oldCoveKey));
      expect(find.text(V3OldCoveSwitch.line), findsOneWidget);
    });

    testWidgets('Export: ready and shared, failed then tried again, empty, '
        'cancelled', (tester) async {
      final rig = _ProfileRig();
      Future<void> open() async {
        await _pumpProfile(
          tester,
          _profile(rig),
          home: Builder(
            builder: (c) => Center(
              child: TextButton(
                onPressed: () => V3ExportSheet.show(c),
                child: const Text('export'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('export'));
        await tester.pumpAndSettle();
      }

      Future<void> tapKey(Key k) => _tap(tester, find.byKey(k));

      await open();
      await tapKey(V3ExportSheet.makeKey);
      expect(find.text(ExportCopy.ready), findsOneWidget);
      await tapKey(V3ExportSheet.shareKey);
      expect(rig.share.shared!.name, 'cove-dec-2026.csv');

      rig.export.fail = true;
      await open();
      await tapKey(V3ExportSheet.makeKey);
      expect(find.text(ExportCopy.failed), findsOneWidget);
      rig.export.fail = false;
      await tapKey(V3ExportSheet.makeKey);
      expect(find.byKey(V3ExportSheet.shareKey), findsOneWidget);

      rig.export.rows = 0;
      await open();
      await tapKey(V3ExportSheet.makeKey);
      expect(find.text(ExportCopy.empty), findsOneWidget);

      rig.export
        ..rows = 12
        ..gate = Completer<void>();
      await open();
      await tapKey(V3ExportSheet.makeKey);
      expect(find.byKey(V3ExportSheet.progressKey), findsOneWidget);
      await tapKey(V3ExportSheet.stopKey);
      rig.export.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text(ExportCopy.cancelled), findsOneWidget);
    });
  });

  // =========================================================================
  group('6. privacy switches (V3.20g, V3.20h): every switch off and on', () {
    testWidgets('the page: each of the four off, its words, one silent event; '
        'then on again', (tester) async {
      final rig = _ProfileRig();
      await _pumpProfile(tester, _profile(rig), home: const V3PrivacyPage());
      const offWords = {
        ShareKind.spends: V3ShareCopy.spendsOff,
        ShareKind.savings: V3ShareCopy.savingsOff,
        ShareKind.mood: V3ShareCopy.moodOff,
        ShareKind.habits: V3ShareCopy.habitsOff,
      };
      for (final k in ShareKind.values) {
        await _tap(tester, find.byKey(V3PrivacyPage.switchKey(k)));
        expect(find.text(offWords[k]!), findsOneWidget, reason: k.name);
      }
      final prefs = await SharedPreferences.getInstance();
      for (final k in ShareKind.values) {
        expect(prefs.getBool(ShareSwitches.keyFor(k)), isFalse, reason: k.name);
      }
      for (final k in ShareKind.values) {
        await _tap(tester, find.byKey(V3PrivacyPage.switchKey(k)));
        expect(find.text(offWords[k]!), findsNothing, reason: k.name);
      }
      expect(rig.shareSent, [
        for (final k in ShareKind.values) (k, false),
        for (final k in ShareKind.values) (k, true),
      ]);
      expect(find.byKey(V3PrivacyPage.topLineKey), findsNothing);
    });

    test('across phones: each switch off keeps what is new here; on again it '
        'flows; the other phone hears only {kind, on}; files keep '
        'arriving', () => _at(() async {
      final (saba, ancy) = await _paired();
      Future<void> tell(ShareKind k, bool on) async {
        saba.switches = saba.switches.withKind(k, on);
        await saba.engine.dispatchLocalEvent(
          eventType: ShareGate.settingChangedEvent,
          payload: {'kind': k.wire, 'on': on},
        );
      }

      // Every switch off.
      for (final k in ShareKind.values) {
        await tell(k, false);
      }
      await saba.spend('s_off');
      await saba.putIn('p_off');
      await saba.habit('h_off');
      // Mood off: a new day starts Just me (the add sheet's default).
      await saba.moodDay('2026-12-11', shared: false);
      await _settle(saba, ancy);
      expect(await ancy.spendIds(), isNot(contains('s_off')));
      expect(await ancy.savingIds(), isNot(contains('p_off')));
      expect(await ancy.habitIds(), isNot(contains('h_off')));
      expect(await ancy.moodIds(), isEmpty);
      expect(await saba.spendIds(), contains('s_off'));
      final told = await PartnerShareStates.load(_saba);
      expect(told, {for (final k in ShareKind.values) k: false});
      for (final p in await saba.sent(ShareGate.settingChangedEvent)) {
        expect(p.keys.toSet(), {'kind', 'on'});
      }
      // Papers have no switch: a shared paper's files still arrive.
      await _fileArrives(saba, ancy);

      // Every switch on again: what is new flows, what was made while off
      // stays here.
      for (final k in ShareKind.values) {
        await tell(k, true);
      }
      await saba.spend('s_on');
      await saba.putIn('p_on');
      await saba.habit('h_on');
      await saba.moodDay('2026-12-12', shared: true);
      await _settle(saba, ancy);
      expect(await ancy.spendIds(), containsAll(['s_on']));
      expect(await ancy.spendIds(), isNot(contains('s_off')));
      expect(await ancy.savingIds(), {'p_on'});
      expect(await ancy.habitIds(), {'h_on'});
      expect(await ancy.moodIds(), hasLength(1));
      expect(
        await PartnerShareStates.load(_saba),
        {for (final k in ShareKind.values) k: true},
      );
      await _fileArrives(saba, ancy, seed: 9);
    }));

    testWidgets("what the other phone says: Ancy's spends off shows the line "
        "in Saba's Together, and goes when it is on", (tester) async {
      final phones = await tester.runAsync(() => _at(_paired));
      final (saba, ancy) = phones!;
      Future<void> ancyTells(bool on) async {
        await tester.runAsync(() => _at(() async {
          await ancy.engine.dispatchLocalEvent(
            eventType: ShareGate.settingChangedEvent,
            payload: {'kind': ShareKind.spends.wire, 'on': on},
          );
          await ancy.relayTo(saba);
        }));
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            v3HomeHeaderProvider.overrideWithValue(
              const V3HomeHeaderData(
                viewer: V3AvatarPerson(name: 'Saba'),
                partner: V3AvatarPerson(name: 'Ancy'),
                currentUserId: _saba,
                partnerUserId: _ancy,
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: V3PartnerShareNote(
                view: V3View.together,
                kinds: [ShareKind.spends, ShareKind.savings, ShareKind.habits],
                header: Text('Money'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('isn’t sharing'), findsNothing);
      await ancyTells(false);
      expect(
        find.text('Ancy isn’t sharing spends. Together leaves them out.'),
        findsOneWidget,
      );
      await ancyTells(true);
      expect(find.textContaining('isn’t sharing'), findsNothing);
    });
  });

  // =========================================================================
  group('7. Delete everything (V3.20i); the stored copies go with it', () {
    test('alone: link, files, wipe, keys, sign out; nothing is sent; the '
        'stored copies are removed', () => _at(() async {
      final (saba, _) = await _phones();
      await _makeCove(saba);
      expect(await _storeOnly(saba), 2);
      final before = (await saba.outbox()).length;
      await saba.steps.cancelLink();
      final res = await saba.steps.wipeAndSignOut();
      expect(saba.ran, ['link', 'files', 'wipe', 'keys', 'signOut']);
      expect(res.removed, 2);
      expect(saba.bucket.stored, isEmpty);
      expect(saba.bucket.refused, isEmpty);
      expect(before, greaterThan(0));
      expect(await saba.outbox(), isEmpty);
      expect(await saba.keys.getAllHomeIds(), isEmpty);
    }));

    test('with a partner, yes: the ask crosses, Ancy removes her stored '
        'copies and wipes once her yes is accepted, then Saba wipes and '
        'removes his', () => _at(() async {
      final (saba, ancy) = await _paired();
      await _fileArrives(saba, ancy);
      expect(await _storeOnly(saba, seed: 11), 2);
      expect(await _storeOnly(ancy, seed: 21), 2);
      expect(saba.bucket.stored, hasLength(4));
      final ask = await saba.ask();
      await saba.relayTo(ancy);
      expect(await saba.sent(DeleteAskEvents.asked), [
        {
          'ask_id': ask.id,
          'asker_id': _saba,
          'asked_at': ask.at.millisecondsSinceEpoch,
        },
      ]);
      expect((await ancy.askStore.load()).theirs?.id, ask.id);
      expect(
        await DeleteAskFlow.answerYes(
          (await ancy.askStore.load()).theirs!,
          ancy.steps,
          ancy.transport,
        ),
        isTrue,
      );
      expect(ancy.ran, ['files', 'relay', 'wipe', 'keys', 'signOut']);
      expect(
        saba.bucket.stored.keys.where((n) => saba.bucket.uploader[n] == _ancy),
        isEmpty,
      );
      final state = await saba.askStore.load();
      expect(state.answer, DeleteAskAnswer.yes);
      expect(
        await DeleteAskFlow.finishAsker(state.mine!, saba.steps, saba.transport),
        isNotNull,
      );
      expect(saba.ran, ['files', 'link', 'wipe', 'keys', 'signOut']);
      expect(saba.bucket.stored, isEmpty);
      expect(saba.bucket.refused, isEmpty);
      for (final p in [saba, ancy]) {
        expect(await p.db.getPapers(p.homeId), isEmpty, reason: p.userId);
        expect(p.keysGone && p.signedOut, isTrue, reason: p.userId);
      }
    }));

    test('no: nothing is deleted on either phone; files keep arriving',
        () => _at(() async {
      final (saba, ancy) = await _paired();
      await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.answerNo(
        (await ancy.askStore.load()).theirs!,
        ancy.transport,
        ancy.askStore,
      );
      await ancy.relayTo(saba);
      expect((await saba.askStore.load()).answer, DeleteAskAnswer.no);
      expect(saba.ran.where((s) => s != 'relay'), isEmpty);
      expect(ancy.ran.where((s) => s != 'relay'), isEmpty);
      await _fileArrives(saba, ancy);
      await _fileArrives(ancy, saba, seed: 3);
    }));

    test('cancel: the other phone forgets the ask; files keep arriving',
        () => _at(() async {
      final (saba, ancy) = await _paired();
      final ask = await saba.ask();
      await saba.relayTo(ancy);
      expect((await ancy.askStore.load()).theirs?.id, ask.id);
      await DeleteAskFlow.cancel(ask, saba.transport, saba.askStore);
      await saba.relayTo(ancy);
      expect((await saba.askStore.load()).mine, isNull);
      expect((await ancy.askStore.load()).theirs, isNull);
      expect(await saba.sent(DeleteAskEvents.cancelled), [
        {'ask_id': ask.id},
      ]);
      await _fileArrives(saba, ancy);
    }));

    test('expiry: an ask lives 7 days, then both phones forget it; files '
        'keep arriving', () => _at(() async {
      final (saba, ancy) = await _paired();
      await saba.ask();
      await saba.relayTo(ancy);
      _clockNow = _t0.add(const Duration(days: 6, hours: 23));
      expect((await saba.askStore.load()).mine, isNotNull);
      expect((await ancy.askStore.load()).theirs, isNotNull);
      _clockNow = _t0.add(const Duration(days: 7, minutes: 1));
      expect((await saba.askStore.load()).mine, isNull);
      expect((await ancy.askStore.load()).theirs, isNull);
      await _fileArrives(saba, ancy);
    }));

    test('Delete only on this phone: Saba wipes and removes his stored '
        'copies; nothing is sent; Ancy keeps everything and can still '
        'answer', () => _at(() async {
      final (saba, ancy) = await _paired();
      await _fileArrives(saba, ancy);
      await saba.ask();
      await saba.relayTo(ancy);
      expect(await _storeOnly(saba, seed: 31), 2);
      final sentBefore = (await saba.outbox()).map((r) => r.eventType).toList();
      await saba.steps.cancelLink();
      await saba.steps.wipeAndSignOut();
      expect(saba.ran, containsAllInOrder(['link', 'files', 'wipe', 'keys', 'signOut']));
      expect(saba.bucket.stored, isEmpty);
      expect(sentBefore, isNot(contains(DeleteAskEvents.cancelled)));
      expect(await saba.outbox(), isEmpty);
      // Ancy's phone: the home, its papers and files, and the ask.
      expect(ancy.ran.where((s) => s != 'relay'), isEmpty);
      expect(await ancy.db.getPapers(ancy.homeId), hasLength(1));
      expect(await ancy.keys.getKey(ancy.homeId), isNotNull);
      expect((await ancy.askStore.load()).theirs, isNotNull);
    }));

    testWidgets('the pages: Delete everything with a partner asks and waits; '
        'Cancel the ask; Delete only on this phone wipes here only', (
      tester,
    ) async {
      final phones = await tester.runAsync(() => _at(_paired));
      final (saba, ancy) = phones!;
      Widget app(Widget child) => ProviderScope(
        overrides: [
          deleteAskStoreProvider.overrideWithValue(saba.askStore),
          deleteStepsProvider.overrideWithValue(saba.steps),
          deleteAskTransportProvider.overrideWithValue(saba.transport),
          deleteAskViewerIdProvider.overrideWithValue(_saba),
          deleteAskPartnerIdProvider.overrideWithValue(_ancy),
          deleteAskPullProvider.overrideWithValue(() async {}),
          joiningOverrides(JoinScript())[1],
        ],
        child: MaterialApp(home: Scaffold(body: child)),
      );
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(
        app(
          Builder(
            builder: (c) => TextButton(
              onPressed: () => V3Popup.show<void>(
                context: c,
                builder: (_) => V3DeleteEverythingSheet(
                  onDelete: (_) async => fail('not wiped with a partner'),
                  hasOpenLink: (_) async => false,
                  onAsk: (_) async {
                    await saba.ask();
                    await saba.relayTo(ancy);
                  },
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ancy has to say yes first.'), findsOneWidget);
      await tester.enterText(find.byKey(V3DeleteEverythingSheet.fieldKey), 'DELETE');
      await tester.pump();
      await tester.tap(find.byKey(V3DeleteEverythingSheet.deleteKey));
      await settle();
      expect(find.byKey(V3DeleteAskWaitingPage.pageKey), findsOneWidget);
      expect(find.text('Waiting for Ancy'), findsOneWidget);
      expect((await tester.runAsync(ancy.askStore.load))!.theirs, isNotNull);

      // Cancel the ask: both phones forget it.
      await tester.tap(find.byKey(V3DeleteAskWaitingPage.cancelKey));
      await settle();
      expect(find.byKey(V3DeleteAskWaitingPage.pageKey), findsNothing);
      await tester.runAsync(() => saba.relayTo(ancy));
      expect((await tester.runAsync(saba.askStore.load))!.mine, isNull);
      expect((await tester.runAsync(ancy.askStore.load))!.theirs, isNull);

      // Ask again, then Delete only on this phone.
      // Asked on the page's own clock, like the first ask.
      await tester.runAsync(() async {
        await saba.ask();
        await saba.relayTo(ancy);
      });
      await tester.pumpWidget(
        app(
          Builder(
            builder: (c) => TextButton(
              onPressed: () => V3DeleteAskWaitingPage.show(c),
              child: const Text('waiting'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('waiting'));
      await settle();
      saba.ran.clear();
      await tester.tap(find.byKey(V3DeleteAskWaitingPage.onlyHereKey));
      await tester.pumpAndSettle();
      expect(find.text('DELETE ONLY ON THIS PHONE?'), findsOneWidget);
      await tester.tap(find.byKey(V3ProfileConfirmSheet.confirmKey));
      await settle();
      expect(saba.ran, ['link', 'files', 'wipe', 'keys', 'signOut']);
      expect(saba.bucket.stored, isEmpty);
      expect(await tester.runAsync(() => ancy.keys.getKey(ancy.homeId)), isNotNull);
      expect((await tester.runAsync(ancy.askStore.load))!.theirs, isNotNull);
    });
  });

  test('signing out ends every open code of every Invite page (stopAll)', () {
    fakeAsync((async) {
      final ended = <String>[];
      var n = 0;
      PairingCodeRotator make() => PairingCodeRotator(
        mint: () async {
          final now = clock.now().toUtc();
          n++;
          return RotatingCode(
            code: '${500000 + n}',
            shownAt: now,
            expiresAt: now.add(PairingCodeRotator.defaultLifetime),
          );
        },
        expire: (codes) async => ended.addAll(codes),
      );
      final a = make()..start();
      final b = make()..start();
      async.elapse(const Duration(seconds: 21));
      final open = {...a.trackedCodes, ...b.trackedCodes};
      expect(open, isNotEmpty);
      PairingCodeRotator.stopAll();
      async.flushMicrotasks();
      expect(ended.toSet(), containsAll(open));
      expect(a.running || b.running, isFalse);
      final made = n;
      async.elapse(const Duration(seconds: 30));
      expect(n, made, reason: 'no code is made after sign-out');
      a.dispose();
      b.dispose();
    });
  });
}
