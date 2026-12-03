import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';

import '../../../features/auth/auth_controller.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../../home/v3_home_data.dart';
import '../../widgets/v3_avatar_stack.dart' show V3AvatarPerson;
import '../more_files.dart';
import '../more_page_providers.dart';
import '../more_writer.dart';
import 'mood_data.dart';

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

/// The only writer of mood rows: a private entry never reaches the outbox.
final v3MoodWriterProvider = Provider<MoreWriter>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final engine = ref.watch(syncEngineProvider);
  return MoreWriter(db: db, dispatch: engine.dispatchLocalEvent);
});

/// The app's private folder for photos and voice notes (tests use a temp one).
final v3MoodFilesRootProvider = Provider<MoreFilesRoot>(
  (ref) => defaultMoreFilesRoot,
);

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
  Stream<void> get playbackDone => _done.stream;
}

final v3MoodMediaProvider = Provider<V3MoodMedia>((ref) => _PluginMoodMedia());
