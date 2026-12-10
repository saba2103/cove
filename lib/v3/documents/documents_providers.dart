import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../features/auth/auth_controller.dart';
import '../../features/notifications/notification_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../home/home_headline.dart' show homeClockNowProvider, homeNowFrom;
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../more/files/file_sync_providers.dart' show fileTransfersProvider;
import '../more/more_files.dart';
import '../more/more_page_providers.dart' show v3MorePapersProvider;
import '../more/mood/mood_providers.dart' show v3MoodWriterProvider;
import 'paper_file_store.dart';
import 'paper_file_uploads.dart';
import 'paper_reminders.dart';
import 'papers_repository.dart';

// Read models and writers for Documents (`V3.8g`). No screens.

/// The app's private folder for paper files (tests use a temp one).
final v3PaperFilesRootProvider = Provider<MoreFilesRoot>((ref) => defaultMoreFilesRoot);

final v3PaperFileStoreProvider = Provider<PaperFileStore>((ref) => PaperFileStore(
      db: ref.watch(appDatabaseProvider),
      keyStore: ref.watch(homeKeyStoreProvider),
      root: ref.watch(v3PaperFilesRootProvider),
    ));

final v3PapersRepositoryProvider = Provider<PapersRepository>((ref) => PapersRepository(
      db: ref.watch(appDatabaseProvider),
      writer: ref.watch(v3MoodWriterProvider),
      files: ref.watch(v3PaperFileStoreProvider),
      onPapersChanged: () => syncPaperReminders(<T>(ProviderListenable<T> p) => ref.read(p)),
      uploads: ref.watch(v3PaperFileUploadsProvider),
    ));

/// Queues a shared paper's files to go up (`V3.18e`). Null on web.
final v3PaperFileUploadsProvider = Provider<PaperFileUploads?>((ref) => kIsWeb
    ? null
    : PaperFileUploads(
        db: ref.watch(appDatabaseProvider),
        transfers: ref.watch(fileTransfersProvider),
        store: ref.watch(v3PaperFileStoreProvider),
        viewerId: () => ref.read(v3PaperViewerIdProvider),
      ));

/// The person using this phone.
final v3PaperViewerIdProvider = Provider<String>(
  (ref) => ref.watch(authProvider.select((a) => a.value?.id)) ?? 'local_user',
);

/// The active home's folders, in order.
final v3DocFoldersProvider = StreamProvider<List<LocalDocFolder>>((ref) {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null || homeId.isEmpty) return Stream.value(const <LocalDocFolder>[]);
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.localDocFolders)
        ..where((t) => t.homeId.equals(homeId))
        ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.id)]))
      .watch();
});

/// Papers the viewer can see (their own and shared ones).
final v3VisiblePapersProvider = Provider<AsyncValue<List<LocalPaper>>>((ref) {
  final viewer = ref.watch(v3PaperViewerIdProvider);
  return ref
      .watch(v3MorePapersProvider)
      .whenData((papers) => papers.where((p) => paperVisibleTo(p, viewer)).toList());
});

/// "4 papers · 1 private" per folder id.
final v3PaperFolderCountsProvider = Provider<AsyncValue<Map<String, PaperFolderCount>>>((ref) {
  final viewer = ref.watch(v3PaperViewerIdProvider);
  return ref.watch(v3MorePapersProvider).whenData((p) => paperCountsByFolder(p, viewer));
});

/// "Coming up": within 90 days or past, soonest first.
final v3PapersComingUpProvider = Provider<AsyncValue<List<LocalPaper>>>((ref) {
  final viewer = ref.watch(v3PaperViewerIdProvider);
  final now = ref.watch(homeClockNowProvider);
  return ref.watch(v3MorePapersProvider).whenData(
        (p) => papersComingUp(p, viewerId: viewer, today: now),
      );
});

/// Plans and holds this phone's paper reminders from the papers on it, and
/// sweeps the files of papers sync removed. Called on app resume (`V3Shell`),
/// after every write through [PapersRepository], and while More is open
/// when the papers change (a shared paper arriving or withdrawn). Never
/// throws.
Future<void> syncPaperReminders(T Function<T>(ProviderListenable<T> p) read) async {
  try {
    final homeId = read(activeHomeIdProvider);
    if (homeId == null || homeId.isEmpty) return;
    final papers = await read(appDatabaseProvider).getPapers(homeId);
    await read(notificationServiceProvider).syncPaperReminders(planPaperReminders(
      papers: papers,
      viewerId: read(v3PaperViewerIdProvider),
      now: homeNowFrom(read),
    ));
    await read(v3PaperFileStoreProvider).sweepOrphans();
  } catch (_) {}
}

Future<void> syncPaperRemindersFromWidget(WidgetRef ref) =>
    syncPaperReminders(<T>(ProviderListenable<T> p) => ref.read(p));

// --- for the pages (`V3.8h`) ------------------------------------------------

/// A paper the viewer can see, by id (null once deleted or hidden).
final v3PaperByIdProvider = Provider.family<AsyncValue<LocalPaper?>, String>((ref, id) {
  return ref
      .watch(v3VisiblePapersProvider)
      .whenData((papers) => papers.where((p) => p.id == id).firstOrNull);
});

/// Every version of a paper on this phone, newest first.
final v3PaperVersionsProvider =
    StreamProvider.family<List<LocalPaperVersion>, String>((ref, paperId) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.localPaperVersions)
        ..where((t) => t.paperId.equals(paperId))
        ..orderBy([(t) => OrderingTerm.desc(t.addedAt), (t) => OrderingTerm.asc(t.id)]))
      .watch();
});

/// The files (pages) of a version, in order.
final v3PaperVersionFilesProvider =
    StreamProvider.family<List<LocalPaperFile>, String>((ref, versionId) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.localPaperFiles)
        ..where((t) => t.versionId.equals(versionId))
        ..orderBy([(t) => OrderingTerm.asc(t.position)]))
      .watch();
});

/// The other person's first name ("Ancy"), for "added by" and "The file is
/// on Saba's phone."
final v3PaperPartnerNameProvider = Provider<String>((ref) {
  return ref.watch(v3HomeHeaderProvider.select((h) => h.partner?.name)) ?? 'your partner';
});
