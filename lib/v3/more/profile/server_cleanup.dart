// What Delete everything removes from the server (`V3.21ab`). One place: the
// home's rows (`delete_home_server_data`, V3.21aa; on the alone path
// `delete_home_server_data_alone`, V3.21ae), this phone's push token
// and this person's profile photo. Never throws, never logs: the result only
// decides one line on the done page.
import 'dart:async';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../sync/providers/cove_sync_providers.dart';

/// What became of the home's rows on the server.
enum ServerRemoval {
  /// The function ran (a second call, with nothing left, also counts).
  done,

  /// The function is not installed on the server.
  notInstalled,

  /// Not tried: no server, not signed in, no home id, or offline.
  skipped,

  /// The server answered with an error, or took longer than 8 seconds.
  failed,

  /// `V3.21ae`: the alone path, and the server counted another member. The
  /// home stays for them; nothing was removed.
  notAlone;

  /// Whether the done page says encrypted leftovers may remain. Not for
  /// [done], and not for [notAlone] (the home is still the partner's).
  bool get leftovers => this != done && this != notAlone;
}

/// The three server removals. Each never throws.
abstract class ServerCleanup {
  Future<ServerRemoval> removeHome(String homeId);

  /// `V3.21ae`: the alone path. The server removes the home only when the
  /// caller is its one member; otherwise [ServerRemoval.notAlone].
  Future<ServerRemoval> removeHomeIfAlone(String homeId);

  /// Deletes this phone's `user_devices` row. True when it is gone.
  Future<bool> removeOwnDevice();

  /// Removes this person's objects under `<userId>/` in `avatars` and clears
  /// the profile photo setting that points at them. True when done.
  Future<bool> removeOwnPhoto();

  /// Nothing server-side (the default for [DeleteSteps] built without one).
  static const ServerCleanup none = _NoServerCleanup();
}

class _NoServerCleanup implements ServerCleanup {
  const _NoServerCleanup();
  @override
  Future<ServerRemoval> removeHome(String homeId) async =>
      ServerRemoval.skipped;
  @override
  Future<ServerRemoval> removeHomeIfAlone(String homeId) async =>
      ServerRemoval.skipped;
  @override
  Future<bool> removeOwnDevice() async => false;
  @override
  Future<bool> removeOwnPhoto() async => false;
}

/// The bare server calls, so tests can stand in for the server.
abstract class ServerCleanupClient {
  /// The signed-in user's id, or null.
  String? get userId;

  Future<void> callDeleteHome(String homeId);

  /// `delete_home_server_data_alone`: its answer, as sent.
  Future<Object?> callDeleteHomeIfAlone(String homeId);

  /// Whether the `homes` row for [homeId] is still there.
  Future<bool> homeExists(String homeId);

  /// This phone's push token, read the way sign-out reads it.
  Future<String?> deviceToken();
  Future<void> deleteDevice(String token);

  /// Object names (without the folder) under [folder] in `avatars`.
  Future<List<String>> listPhotos(String folder);
  Future<void> removePhotos(List<String> paths);

  /// The profile photo address in the sign-in user's settings.
  String? get photoUrl;
  Future<void> clearPhotoUrl();
}

/// [ServerCleanupClient] over `supabase_flutter`.
class SupabaseServerCleanupClient implements ServerCleanupClient {
  SupabaseServerCleanupClient(this.client);
  final SupabaseClient client;

  @override
  String? get userId =>
      client.auth.currentSession == null ? null : client.auth.currentUser?.id;

  @override
  Future<void> callDeleteHome(String homeId) async {
    await client.rpc('delete_home_server_data', params: {'p_home_id': homeId});
  }

  @override
  Future<Object?> callDeleteHomeIfAlone(String homeId) => client.rpc(
    'delete_home_server_data_alone',
    params: {'p_home_id': homeId},
  );

  @override
  Future<bool> homeExists(String homeId) async {
    final rows = await client
        .from('homes')
        .select('id')
        .eq('id', homeId)
        .limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<String?> deviceToken() => FirebaseMessaging.instance.getToken();

  @override
  Future<void> deleteDevice(String token) async {
    await client.from('user_devices').delete().eq('fcm_token', token);
  }

  @override
  Future<List<String>> listPhotos(String folder) async {
    final files = await client.storage
        .from('avatars')
        .list(path: folder, searchOptions: const SearchOptions(limit: 1000));
    return [for (final f in files) f.name];
  }

  @override
  Future<void> removePhotos(List<String> paths) async {
    await client.storage.from('avatars').remove(paths);
  }

  @override
  String? get photoUrl {
    final meta = client.auth.currentUser?.userMetadata ?? const {};
    final url = meta['avatar_url'] ?? meta['picture'];
    return url is String ? url : null;
  }

  @override
  Future<void> clearPhotoUrl() async {
    await client.auth.updateUser(
      UserAttributes(
        data: {'avatar_url': '', 'picture': '', 'use_custom_avatar': false},
      ),
    );
  }
}

/// [ServerCleanup] over a [ServerCleanupClient] (null: no server).
class ClientServerCleanup implements ServerCleanup {
  ClientServerCleanup(this.client, {this.timeout = const Duration(seconds: 8)});

  final ServerCleanupClient? client;

  /// The most any one removal may take, retry included.
  final Duration timeout;

  static bool isNetworkError(Object e) =>
      e is SocketException ||
      e is ClientException ||
      e is HandshakeException ||
      (e is AuthRetryableFetchException);

  /// PostgREST's "function not found" (PGRST202), or Postgres's (42883).
  static bool isNotInstalled(Object e) =>
      e is PostgrestException && (e.code == 'PGRST202' || e.code == '42883');

  @override
  Future<ServerRemoval> removeHome(String homeId) => _run(homeId, (c) async {
    await c.callDeleteHome(homeId);
    return ServerRemoval.done;
  });

  @override
  Future<ServerRemoval> removeHomeIfAlone(String homeId) =>
      _run(homeId, (c) async {
        final answer = await c.callDeleteHomeIfAlone(homeId);
        final alone = answer is Map ? answer['alone'] : null;
        // No `alone` key: an older function, which decides nothing.
        if (alone is! bool) return ServerRemoval.failed;
        if (alone) return ServerRemoval.done;
        // The zero result: another member, or the home already gone (a
        // second call after a kill). Unsure counts as not alone.
        try {
          return await c.homeExists(homeId)
              ? ServerRemoval.notAlone
              : ServerRemoval.done;
        } catch (_) {
          return ServerRemoval.notAlone;
        }
      });

  /// One removal: skipped without a client, a home id or a user; 8 seconds
  /// at most, retry included; never throws.
  Future<ServerRemoval> _run(
    String homeId,
    Future<ServerRemoval> Function(ServerCleanupClient c) call,
  ) async {
    final c = client;
    if (c == null || homeId.isEmpty) return ServerRemoval.skipped;
    try {
      if (c.userId == null) return ServerRemoval.skipped;
      return await _withRetry(() => call(c)).timeout(timeout);
    } catch (_) {
      return ServerRemoval.failed;
    }
  }

  Future<ServerRemoval> _withRetry(
    Future<ServerRemoval> Function() call,
  ) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await call();
      } catch (e) {
        if (isNotInstalled(e)) return ServerRemoval.notInstalled;
        if (!isNetworkError(e)) return ServerRemoval.failed;
      }
    }
    // A network error twice: offline.
    return ServerRemoval.skipped;
  }

  Future<bool> _guard(Future<bool> Function() run) async {
    try {
      return await run().timeout(timeout);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> removeOwnDevice() async {
    final c = client;
    if (c == null) return false;
    return _guard(() async {
      final token = await c.deviceToken();
      if (token == null || token.isEmpty) return true;
      await c.deleteDevice(token);
      return true;
    });
  }

  @override
  Future<bool> removeOwnPhoto() async {
    final c = client;
    if (c == null) return false;
    return _guard(() async {
      final uid = c.userId;
      if (uid == null || uid.isEmpty) return false;
      final names = await c.listPhotos(uid);
      if (names.isNotEmpty) {
        await c.removePhotos([for (final n in names) '$uid/$n']);
      }
      final url = c.photoUrl ?? '';
      if (url.contains('/avatars/$uid/')) await c.clearPhotoUrl();
      return true;
    });
  }
}

/// The real server removals on this phone.
final serverCleanupProvider = Provider<ServerCleanup>((ref) {
  final supabase = ref.read(supabaseClientProvider);
  return ClientServerCleanup(
    supabase == null ? null : SupabaseServerCleanupClient(supabase),
  );
});
