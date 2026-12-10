import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_init.dart';
import '../../../sync/crypto/sodium_crypto_service.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/db/local_state_store_impl.dart';
import '../../../sync/event_store_impl.dart';
import '../../../sync/key_management/home_key_store.dart';
import '../../../sync/key_management/pairing_crypto.dart';
import '../../../sync/sync_engine_impl.dart';
import '../../documents/paper_file_downloads.dart';
import '../../documents/paper_file_store.dart';
import '../../home/home_photo_store.dart';
import '../mood/mood_file_sync.dart';
import '../mood/mood_files.dart';
import '../more_files.dart';
import '../more_writer.dart';
import 'file_sync_service.dart';
import 'file_sync_storage.dart';

/// One file sync run from the nightly background task (PROPOSED 6,
/// `V3.18d`). Never throws; a run that does not finish in [budget] is left
/// for the app.
abstract final class FileSyncBackground {
  static const Duration budget = Duration(minutes: 5);

  static Future<void> runOnce(AppDatabase db) async {
    if (kIsWeb) return;
    try {
      await ensureCoveSupabaseInitialized();
      await PairingCrypto.ensureInitialized();
      final SupabaseClient client;
      try {
        client = Supabase.instance.client;
      } catch (_) {
        return;
      }
      final userId = client.auth.currentUser?.id;
      if (userId == null) return;
      final keyStore = HomeKeyStore();
      final crypto = SodiumCryptoService();
      final engine = SyncEngineImpl(
        eventStore: EventStoreImpl(db: db, cryptoService: crypto),
        localStateStore: LocalStateStoreImpl(
          db,
          homePhotoStore: HomePhotoStore(keyStore: keyStore),
          moreFilesRoot: defaultMoreFilesRoot,
        ),
        encryptionService: crypto,
        keyStore: keyStore,
        supabaseClient: client,
        getCurrentUserId: () => userId,
      );
      final service = FileSyncService(
        db: db,
        storage: SupabaseFileSyncStorage(client),
        writer: MoreWriter(db: db, dispatch: engine.dispatchLocalEvent),
        filesRoot: defaultMoreFilesRoot,
        placer: fileSyncPlacer(
          paper: PaperFileDownloads(
            db: db,
            store: PaperFileStore(db: db, keyStore: keyStore),
          ).place,
          mood: MoodFileDownloads(
            db: db,
            vault: MoodFileVault(keyStore: keyStore),
          ).place,
        ),
      );
      await service.run().timeout(budget);
      await engine.flushOutbox().timeout(const Duration(seconds: 30));
    } catch (_) {
      // Left for the app; nothing is logged.
    }
  }
}
