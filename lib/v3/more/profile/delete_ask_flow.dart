import '../../../features/notifications/notification_controller.dart';
import 'birthday.dart' show PartnerBirthdayNotifier;
import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/utils/uuid_generator.dart';
import '../../../features/auth/auth_controller.dart';
import '../../../features/home/home_controller.dart';
import '../../../features/profile/partner_profile_controller.dart';
import '../../../features/profile/delete_data_dialog.dart'
    show
        InviteLinkBeforeWipe,
        appFileRootsProvider,
        cancelOpenInviteLinkBeforeWipe,
        deleteAllStoredFiles,
        wipeThisPhoneData;
import '../../../sync/providers/active_home_provider.dart';
import '../../documents/documents_providers.dart' show v3PaperFilesRootProvider;
import '../../home/v3_home_photo_controller.dart' show v3HomePhotoProvider;
import '../files/file_sync_providers.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/delete_ask.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../../../sync/sync_engine_impl.dart';
import '../files/file_sync_service.dart' show StoredFilesRemoval;
import 'server_cleanup.dart';

// The steps of Delete everything with a partner (`V3.20i`), apart from the
// pages so their order is tested on its own. Every step can run twice: a
// phone killed half way runs the rest the next time it opens.

/// The wipe, one step at a time (the order is the caller's).
class DeleteSteps {
  /// Removes the stored copies of files this phone uploaded (`V3.18h`).
  final Future<StoredFilesRemoval> Function() removeStoredFiles;

  /// Cancels this phone's open invite link (`V3.11j`).
  final Future<InviteLinkBeforeWipe> Function() cancelLink;

  /// Empties every table and every file on this phone (`V3.9e`).
  final Future<void> Function() wipeThisPhone;

  /// Deletes the keys.
  final Future<void> Function() deleteKeys;

  /// Clears the active home and signs out.
  final Future<void> Function() signOut;

  /// This phone's ask state, forgotten after the keys.
  final DeleteAskStore store;

  /// What the server keeps (`V3.21ab`); nothing when not given.
  final ServerCleanup server;

  /// The home id, read when [cleanServer] runs (before the wipe).
  final String Function() homeId;

  DeleteSteps({
    required this.removeStoredFiles,
    required this.cancelLink,
    required this.wipeThisPhone,
    required this.deleteKeys,
    required this.signOut,
    DeleteAskStore? store,
    this.server = ServerCleanup.none,
    String Function()? homeId,
  }) : store = store ?? DeleteAskStore.shared,
       homeId = homeId ?? _noHome;

  static String _noHome() => '';

  /// `V3.21ab`: this phone's push token, then this person's profile photo.
  /// Never throws; a failure never blocks the wipe.
  Future<void> removeOwnServerTraces() async {
    try {
      await server.removeOwnDevice();
    } catch (_) {}
    try {
      await server.removeOwnPhoto();
    } catch (_) {}
  }

  /// `V3.21ab`: the home's rows on the server, then [removeOwnServerTraces].
  /// Only the asker runs it (the alone path: [wipeEverywhere]). Never throws.
  Future<ServerRemoval> cleanServer() async {
    var result = ServerRemoval.failed;
    try {
      result = await server.removeHome(homeId());
    } catch (_) {}
    await removeOwnServerTraces();
    return result;
  }

  /// Delete everything alone (`V3.21ab`): stored files, the server, then
  /// [wipeAndSignOut]. The link is cancelled before, by the sheet.
  /// `V3.21ae`: the server removes the home only when this person is its
  /// one member. When it counts another ([ServerRemoval.notAlone]) this is
  /// Delete only on this phone: no token or photo removal beyond sign-out.
  Future<(StoredFilesRemoval, ServerRemoval)> wipeEverywhere() async {
    final files = await removeStoredFiles();
    var removal = ServerRemoval.failed;
    try {
      removal = await server.removeHomeIfAlone(homeId());
    } catch (_) {}
    if (removal != ServerRemoval.notAlone) await removeOwnServerTraces();
    await wipeAndSignOut(filesAlreadyRemoved: true);
    return (files, removal);
  }

  /// What Delete everything did before Phase 20, after the link: files,
  /// tables, keys, then sign out. Nothing reaches the other phone.
  Future<StoredFilesRemoval> wipeAndSignOut({
    bool filesAlreadyRemoved = false,
  }) async {
    final files = filesAlreadyRemoved
        ? StoredFilesRemoval.none
        : await removeStoredFiles();
    await wipeThisPhone();
    await deleteKeys();
    await store.clearAll();
    await signOut();
    return files;
  }
}

/// The real steps on this phone.
final deleteStepsProvider = Provider<DeleteSteps>((ref) {
  return DeleteSteps(
    removeStoredFiles: () => deleteAllStoredFiles(
      ref.read(appDatabaseProvider),
      ref.read(fileSyncServiceProvider),
    ),
    cancelLink: () async {
      try {
        return await cancelOpenInviteLinkBeforeWipe(
          ref.read(homeControllerProvider),
          ref.read(activeHomeIdProvider) ?? '',
        );
      } catch (_) {
        return InviteLinkBeforeWipe.none;
      }
    },
    wipeThisPhone: () async {
      await wipeThisPhoneData(
        ref.read(appDatabaseProvider),
        ref.read(v3PaperFilesRootProvider),
        roots: ref.read(appFileRootsProvider),
      );
      ref.invalidate(v3HomePhotoProvider);
      // V3.21i: no birthday reminder outlives the wipe.
      try {
        await ref
            .read(notificationServiceProvider)
            .cancelPartnerBirthdayReminder();
      } catch (_) {}
    },
    deleteKeys: () async {
      try {
        await const FlutterSecureStorage().deleteAll();
      } catch (_) {}
      // The partner's birthday was in secure storage; the copy here goes too.
      PartnerBirthdayNotifier.refreshAll();
    },
    signOut: () async {
      ref.read(activeHomeIdProvider.notifier).setActiveHome('');
      await ref.read(authProvider.notifier).signOut();
    },
    store: ref.read(deleteAskStoreProvider),
    server: ref.read(serverCleanupProvider),
    homeId: () => ref.read(activeHomeIdProvider) ?? '',
  );
});

/// Sends the three events. [sendConfirmed] waits until the relay has the
/// event; if it never does, the event is taken back out of the outbox.
abstract class DeleteAskTransport {
  /// Queues the event once (a second call for the same ask does nothing).
  Future<void> send(String eventType, Map<String, dynamic> payload);

  /// Queues the event once, then returns true when the relay accepted it.
  /// False leaves nothing queued.
  Future<bool> sendConfirmed(String eventType, Map<String, dynamic> payload);
}

/// [DeleteAskTransport] over the sync engine's outbox.
class SyncDeleteAskTransport implements DeleteAskTransport {
  final SyncEngineImpl engine;
  final AppDatabase db;

  /// Pushes the outbox to the relay (the engine's flush; tests use a fake
  /// relay).
  final Future<void> Function() flush;
  final int attempts;
  final Duration pause;

  SyncDeleteAskTransport({
    required this.engine,
    required this.db,
    Future<void> Function()? flush,
    this.attempts = 10,
    this.pause = const Duration(milliseconds: 500),
  }) : flush = flush ?? engine.flushOutbox;

  Future<LocalOutboxEvent?> _queued(String eventType, String askId) async {
    final rows = await (db.select(
      db.localOutboxEvents,
    )..where((t) => t.eventType.equals(eventType))).get();
    for (final r in rows) {
      try {
        final p = jsonDecode(r.payloadJson);
        if (p is Map && p['ask_id'] == askId) return r;
      } catch (_) {}
    }
    return null;
  }

  @override
  Future<void> send(String eventType, Map<String, dynamic> payload) async {
    final askId = payload['ask_id'] as String;
    if (await _queued(eventType, askId) != null) return;
    await engine.dispatchLocalEvent(eventType: eventType, payload: payload);
  }

  @override
  Future<bool> sendConfirmed(
    String eventType,
    Map<String, dynamic> payload,
  ) async {
    final askId = payload['ask_id'] as String;
    try {
      await send(eventType, payload);
    } catch (_) {
      return false;
    }
    for (var i = 0; i < attempts; i++) {
      final row = await _queued(eventType, askId);
      if (row == null) return false;
      if (row.syncStatus != 'savedLocally') return true;
      try {
        await flush();
      } catch (_) {}
      final after = await _queued(eventType, askId);
      if (after != null && after.syncStatus != 'savedLocally') return true;
      if (i < attempts - 1) await Future<void>.delayed(pause);
    }
    // Never reached the relay: take it back so it never goes later.
    final row = await _queued(eventType, askId);
    if (row == null) return false;
    if (row.syncStatus != 'savedLocally') return true;
    await (db.delete(db.localOutboxEvents)..where(
          (t) => t.id.equals(row.id) & t.syncStatus.equals('savedLocally'),
        ))
        .go();
    return false;
  }
}

final deleteAskTransportProvider = Provider<DeleteAskTransport>((ref) {
  return SyncDeleteAskTransport(
    engine: ref.watch(syncEngineProvider),
    db: ref.watch(appDatabaseProvider),
  );
});

/// This phone's ask store.
final deleteAskStoreProvider = Provider<DeleteAskStore>(
  (ref) => DeleteAskStore.shared,
);

/// This phone's ask state, read again on every change.
final deleteAskStateProvider = StreamProvider<DeleteAskState>((ref) async* {
  final store = ref.watch(deleteAskStoreProvider);
  yield await store.load();
  await for (final _ in DeleteAskStore.changes) {
    yield await store.load();
  }
});

/// The steps, in order, for each side.
abstract final class DeleteAskFlow {
  static Map<String, dynamic> askPayload(DeleteAsk a) => {
    'ask_id': a.id,
    'asker_id': a.askerId,
    // V3.21z: the time it was made, so a late arrival is ignored.
    'asked_at': a.at.toUtc().millisecondsSinceEpoch,
  };

  /// Asks: the ask is kept here first, then queued (a kill in between is
  /// mended by [resumeAsk]).
  static Future<DeleteAsk> ask({
    required String askerId,
    required DeleteAskTransport transport,
    required DeleteAskStore store,
    DateTime? now,
  }) async {
    // Kept to the millisecond, as the store and the relay keep it.
    final ms = (now ?? clock.now()).toUtc().millisecondsSinceEpoch;
    final ask = DeleteAsk(
      id: generateCoveUuid(),
      askerId: askerId,
      at: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
    );
    await store.saveMine(ask);
    try {
      await transport.send(DeleteAskEvents.asked, askPayload(ask));
    } catch (_) {}
    return ask;
  }

  /// Makes sure a waiting ask is queued (after a kill between keep and send).
  static Future<void> resumeAsk(
    DeleteAskState state,
    DeleteAskTransport transport,
  ) async {
    final mine = state.mine;
    if (mine == null || state.answer != DeleteAskAnswer.waiting) return;
    try {
      await transport.send(DeleteAskEvents.asked, askPayload(mine));
    } catch (_) {}
  }

  /// Cancel the ask: the other phone's confirm closes.
  static Future<void> cancel(
    DeleteAsk mine,
    DeleteAskTransport transport,
    DeleteAskStore store,
  ) async {
    await store.clearMine();
    try {
      await transport.send(DeleteAskEvents.cancelled, {'ask_id': mine.id});
    } catch (_) {}
  }

  /// Keep it all: the no goes, the ask is forgotten here.
  static Future<void> answerNo(
    DeleteAsk theirs,
    DeleteAskTransport transport,
    DeleteAskStore store,
  ) async {
    await store.clearTheirs();
    try {
      await transport.send(DeleteAskEvents.answered, {
        'ask_id': theirs.id,
        'yes': false,
      });
    } catch (_) {}
  }

  /// Delete everything on the other phone: stored files, then the yes, which
  /// must reach the relay before anything else goes; then the wipe. Returns
  /// false (and wipes nothing) when the yes could not be sent.
  static Future<bool> answerYes(
    DeleteAsk theirs,
    DeleteSteps steps,
    DeleteAskTransport transport,
  ) async {
    final store = steps.store;
    final before = await store.load();
    final resumed = before.answeringId == theirs.id && before.relayed;
    if (!resumed) {
      await store.markAnswering(theirs.id);
      await steps.removeStoredFiles();
      final sent = await transport.sendConfirmed(DeleteAskEvents.answered, {
        'ask_id': theirs.id,
        'yes': true,
      });
      if (!sent) {
        await store.clearAnswering();
        return false;
      }
      await store.markRelayed();
    }
    // V3.21ab: its own token and photo; never the home's rows, which the
    // asker's phone still needs to read this yes.
    await steps.removeOwnServerTraces();
    await steps.wipeAndSignOut(filesAlreadyRemoved: true);
    return true;
  }

  /// The asker, on yes: its own ask must be on the relay (when both asked,
  /// it is the other phone's yes), then stored files, the link, the
  /// server's rows with its token and photo (`V3.21ab`), the wipe.
  /// Null when the ask could not be confirmed: nothing is wiped and the yes
  /// stays here for the next try.
  static Future<(StoredFilesRemoval, InviteLinkBeforeWipe, ServerRemoval)?>
  finishAsker(
    DeleteAsk mine,
    DeleteSteps steps,
    DeleteAskTransport transport,
  ) async {
    final state = await steps.store.load();
    if (!state.relayed) {
      final onRelay = await transport.sendConfirmed(
        DeleteAskEvents.asked,
        askPayload(mine),
      );
      if (!onRelay) return null;
      await steps.store.markRelayed();
    }
    final files = await steps.removeStoredFiles();
    final link = await steps.cancelLink();
    // After the yes was read: the other phone needed the rows to send it.
    // When both asked, the other phone may not have read this ask yet and
    // still needs the rows to read it: they stay (`V3.21ac`).
    final ServerRemoval server;
    if (state.bothAsked) {
      await steps.removeOwnServerTraces();
      server = ServerRemoval.skipped;
    } else {
      server = await steps.cleanServer();
    }
    await steps.wipeAndSignOut(filesAlreadyRemoved: true);
    return (files, link, server);
  }
}

/// Who this phone's person is (their user id; empty before sign-in).
final deleteAskViewerIdProvider = Provider<String>(
  (ref) => ref.watch(authProvider).value?.id ?? '',
);

/// The partner's user id from `home_members` (empty: alone, or they left).
final deleteAskPartnerIdProvider = Provider<String>(
  (ref) => ref.watch(partnerProfileProvider).userId ?? '',
);

/// Fetches what arrived while the app was closed (the asker's phone reads
/// the answer before Home shows).
final deleteAskPullProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    try {
      await ref
          .read(syncEngineProvider)
          .pullLatestEvents(homeId: ref.read(activeHomeIdProvider));
    } catch (_) {}
  };
});
