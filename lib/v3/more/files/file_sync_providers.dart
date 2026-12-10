import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/providers/cove_sync_providers.dart';
import '../../documents/paper_file_downloads.dart';
import '../../documents/paper_file_store.dart';
import '../mood/mood_file_sync.dart';
import '../mood/mood_files.dart';
import '../more_files.dart';
import '../more_writer.dart';
import 'file_sync_service.dart';
import 'file_sync_storage.dart';
import 'file_transfers.dart';

/// The file sync engine while the app is open (`V3.18d`). Null on web (no
/// files) or when Supabase is not set up.
final fileSyncServiceProvider = Provider<FileSyncService?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (kIsWeb || client == null) return null;
  final db = ref.watch(appDatabaseProvider);
  final engine = ref.watch(syncEngineProvider);
  final service = FileSyncService(
    db: db,
    storage: SupabaseFileSyncStorage(client),
    writer: MoreWriter(db: db, dispatch: engine.dispatchLocalEvent),
    filesRoot: defaultMoreFilesRoot,
    placer: fileSyncPlacer(
      paper: PaperFileDownloads(
        db: db,
        store: PaperFileStore(db: db, keyStore: ref.watch(homeKeyStoreProvider)),
      ).place,
      mood: MoodFileDownloads(
        db: db,
        vault: MoodFileVault(keyStore: ref.watch(homeKeyStoreProvider)),
      ).place,
    ),
    retryTimers: true,
  );
  final store = ref.watch(localStateStoreProvider);
  store.onFileEvent = service.run;
  ref.onDispose(() {
    if (store.onFileEvent == service.run) store.onFileEvent = null;
    service.dispose();
  });
  return service;
});

/// The transfer queue; queueing a file starts the engine (`V3.18d`).
final fileTransfersProvider = Provider<FileTransfers>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return FileTransfers(
    db,
    onQueued: () => ref.read(fileSyncServiceProvider)?.run(),
  );
});
