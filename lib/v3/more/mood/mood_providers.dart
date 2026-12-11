import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/foundation.dart' show immutable, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';

import '../../../features/auth/auth_controller.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../../home/home_headline.dart' show homeClockNowProvider;
import '../../home/v3_home_data.dart';
import '../../view/v3_view.dart';
import '../../widgets/v3_avatar_stack.dart' show V3AvatarPerson;
import '../files/file_sync_providers.dart' show fileTransfersProvider;
import '../more_files.dart';
import '../more_page_providers.dart';
import '../more_writer.dart';
import 'mood_data.dart';
import 'mood_file_sync.dart';
import 'mood_files.dart';
import 'mood_insights.dart';

/// The viewer and their partner, for Mood (`V3.8e`).
@immutable
class V3MoodPeople {
  final String viewerId;
  final String? partnerId;
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;

  const V3MoodPeople({
    required this.viewerId,
    required this.partnerId,
    required this.viewer,
    required this.partner,
  });

  String get partnerName => partner?.name ?? '';
  bool get hasPartner => partnerId != null && partner != null;

  @override
  bool operator ==(Object other) =>
      other is V3MoodPeople &&
      other.viewerId == viewerId &&
      other.partnerId == partnerId &&
      other.viewer == viewer &&
      other.partner == partner;

  @override
  int get hashCode => Object.hash(viewerId, partnerId, viewer, partner);
}

final v3MoodPeopleProvider = Provider<V3MoodPeople>((ref) {
  final header = ref.watch(v3HomeHeaderProvider);
  final viewerId =
      ref.watch(authProvider.select((a) => a.value?.id)) ??
      header.currentUserId ??
      'local_user';
  final partner = header.partner;
  return V3MoodPeople(
    viewerId: viewerId,
    partnerId: partner == null ? null : header.partnerUserId,
    viewer: header.viewer,
    partner: partner,
  );
});

/// Every mood entry of the home on this phone (the viewer's, and the
/// partner's shared ones as they arrive).
final v3MoodEntriesProvider = v3MoreMoodEntriesProvider;

final v3MoodGoodThingsProvider =
    StreamProvider.family<List<LocalGoodThing>, String>((ref, entryId) {
      final db = ref.watch(appDatabaseProvider);
      return (db.select(db.localGoodThings)
            ..where((t) => t.entryId.equals(entryId))
            ..orderBy([(t) => OrderingTerm.asc(t.position)]))
          .watch();
    });

final v3MoodAttachmentsProvider =
    StreamProvider.family<List<LocalMoodAttachment>, String>((ref, entryId) {
      final db = ref.watch(appDatabaseProvider);
      return (db.select(
        db.localMoodAttachments,
      )..where((t) => t.entryId.equals(entryId))).watch();
    });

/// The good things of the counted entries (`V3.8f`): yours and your
/// partner's shared ones.
final v3MoodInsightGoodThingsProvider =
    StreamProvider.family<List<LocalGoodThing>, String>((ref, idsKey) {
      final ids = idsKey.isEmpty ? const <String>[] : idsKey.split('|');
      if (ids.isEmpty) return Stream.value(const <LocalGoodThing>[]);
      final db = ref.watch(appDatabaseProvider);
      return (db.select(
        db.localGoodThings,
      )..where((t) => t.entryId.isIn(ids))).watch();
    });

/// Mood insights for the last 7 days (`V3.8f`, Figma 486:33348).
final v3MoodInsightsProvider = Provider<AsyncValue<MoodInsights>>((ref) {
  final people = ref.watch(v3MoodPeopleProvider);
  final today = moodDay(ref.watch(homeClockNowProvider));
  final entriesAsync = ref.watch(v3MoodEntriesProvider);
  final entries = entriesAsync.value;
  if (entries == null) {
    return entriesAsync.hasError
        ? AsyncValue.error(entriesAsync.error!, entriesAsync.stackTrace!)
        : const AsyncValue.loading();
  }
  final from = moodDateKey(DateTime(today.year, today.month, today.day - 6));
  final to = moodDateKey(today);
  final ids = [
    for (final e in entries)
      if (e.date.compareTo(from) >= 0 && e.date.compareTo(to) <= 0) e.id,
  ]..sort();
  final goods = ref.watch(v3MoodInsightGoodThingsProvider(ids.join('|')));
  if (!goods.hasValue) return const AsyncValue.loading();
  final habits = ref.watch(activeHomeHabitsProvider).value;
  final checkins = ref.watch(activeHomeAllHabitCheckinsProvider).value;
  // V3.15f: your view counts only yours; the partner's view only their
  // shared check-ins (a "Just me" day never crosses).
  final view = people.hasPartner ? ref.watch(v3ViewProvider) : V3View.together;
  final partnerView = view == V3View.partner;
  return AsyncValue.data(
    buildMoodInsights(
      entries: partnerView
          ? [
              for (final e in entries)
                if (e.memberId == people.partnerId && e.isShared) e,
            ]
          : entries,
      goodThings: goods.value!,
      viewerId: people.viewerId,
      partnerId: people.hasPartner && view != V3View.viewer
          ? people.partnerId
          : null,
      partnerName: people.partnerName,
      bestDayOf: partnerView ? people.partnerName : null,
      today: today,
      habitsKept: habits == null || checkins == null
          ? null
          : moodHabitsKeptFrom(
              habits: habits,
              checkins: checkins,
              today: today,
            ),
    ),
  );
});

/// The only writer of mood rows: a private entry never reaches the outbox.
final v3MoodWriterProvider = Provider<MoreWriter>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final engine = ref.watch(syncEngineProvider);
  final uploads = ref.watch(v3MoodFileUploadsProvider);
  return MoreWriter(
    db: db,
    dispatch: engine.dispatchLocalEvent,
    afterMoodSaved: uploads?.entrySaved,
  );
});

/// Queues a shared entry's photo and voice note to go up (`V3.18g`). Null
/// on web.
final v3MoodFileUploadsProvider = Provider<MoodFileUploads?>(
  (ref) => kIsWeb
      ? null
      : MoodFileUploads(
          db: ref.watch(appDatabaseProvider),
          transfers: ref.watch(fileTransfersProvider),
          root: ref.watch(v3MoodFilesRootProvider),
          vault: ref.watch(v3MoodFileVaultProvider),
          viewerId: () => ref.read(v3MoodPeopleProvider).viewerId,
        ),
);

/// The app's private folder for photos and voice notes (tests use a temp one).
final v3MoodFilesRootProvider = Provider<MoreFilesRoot>(
  (ref) => defaultMoreFilesRoot,
);

/// The scratch folder for playback and the recorder (tests use a temp one).
final v3MoodScratchRootProvider = Provider<MoodScratchRoot>(
  (ref) => defaultMoodScratchRoot,
);

/// Sealed Mood photos and voice notes (`V3.9e`).
final v3MoodFileVaultProvider = Provider<MoodFileVault>(
  (ref) => MoodFileVault(
    keyStore: ref.watch(homeKeyStoreProvider),
    root: ref.watch(v3MoodFilesRootProvider),
    scratch: ref.watch(v3MoodScratchRootProvider),
  ),
);

/// App start and resume: removes any decrypted scratch file left behind,
/// then seals Mood attachments that are still plain. Never throws.
Future<void> tidyMoodFiles(
  MoodFileVault vault,
  AppDatabase db, {
  bool clearScratch = true,
}) async {
  try {
    if (clearScratch) await vault.clearScratch();
    await vault.migrate(db);
  } catch (_) {}
}

/// The phone's camera, photos, microphone and speaker, behind one seam so the
/// tests never touch a plugin. Permissions are asked by the plugins on first
/// use, which is only ever a tap on the photo or voice icon.
abstract class V3MoodMedia {
  /// A photo from the camera or the gallery, shrunk to
  /// [kMoodPhotoMaxSide] on its long side, as JPEG bytes. Null if cancelled.
  Future<List<int>?> photo({required bool camera});

  /// Starts recording to [path]. False when the microphone is not allowed.
  Future<bool> startRecording(String path);

  /// Stops recording; the file at the path given to [startRecording].
  Future<void> stopRecording();

  Future<void> play(String path);
  Future<void> stopPlaying();

  /// How long the recording at [path] is; null when it cannot say.
  Future<Duration?> lengthOf(String path);

  /// Fires when a playback reaches its end.
  Stream<void> get playbackDone;
}

class _PluginMoodMedia implements V3MoodMedia {
  AudioRecorder? _recorder;
  AudioPlayer? _player;
  final StreamController<void> _done = StreamController<void>.broadcast();

  @override
  Future<List<int>?> photo({required bool camera}) async {
    final picked = await ImagePicker().pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: kMoodPhotoMaxSide,
      maxHeight: kMoodPhotoMaxSide,
      imageQuality: 85,
      requestFullMetadata: false,
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    // The picker's own copy sits in the cache; only ours is kept.
    try {
      await File(picked.path).delete();
    } catch (_) {}
    return bytes;
  }

  @override
  Future<bool> startRecording(String path) async {
    final r = _recorder ??= AudioRecorder();
    if (!await r.hasPermission()) return false;
    await r.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    return true;
  }

  @override
  Future<void> stopRecording() async {
    await _recorder?.stop();
  }

  @override
  Future<void> play(String path) async {
    final p = _player ??= AudioPlayer()
      ..onPlayerComplete.listen((_) => _done.add(null));
    await p.play(DeviceFileSource(path));
  }

  @override
  Future<void> stopPlaying() async {
    await _player?.stop();
  }

  @override
  Future<Duration?> lengthOf(String path) async {
    final p = AudioPlayer();
    try {
      await p.setSource(DeviceFileSource(path));
      return await p.getDuration();
    } catch (_) {
      return null;
    } finally {
      unawaited(p.dispose());
    }
  }

  @override
  Stream<void> get playbackDone => _done.stream;
}

final v3MoodMediaProvider = Provider<V3MoodMedia>((ref) => _PluginMoodMedia());
