import 'dart:convert';

import '../../sync/db/app_database.dart';

/// Outbox and relay event kinds for Cove v3 More (`V3.8a`, schema v21).
///
/// Privacy rules (Phase 8 decisions 4 and 5):
/// - A mood entry produces an event only while it is shared. A private entry
///   never reaches the outbox, the applied-events ledger, the activity log or
///   a log line; it is written straight to the database by `MoreWriter`.
/// - A paper produces an event only while its visibility is `'both'`, and the
///   event carries its details only, never a file, a path or a version.
/// - Making a shared entry or paper private (or deleting it) sends one
///   `*_withdrawn` event that carries only the id, so the other phone drops
///   its copy.
/// - A file travels only as sealed bytes in Storage; the `file_*` kinds
///   (`V3.18c`) say what it belongs to and are only written while the parent
///   is shared. They never carry a file name or a path on the phone.
///
/// A v20 build ignores these through `LocalStateStoreImpl`'s `default: break;`
/// and replays them once after upgrading
/// (`SyncEngineImpl.reconcileUnprojectedV21MoreEvents`).
abstract final class MoreEventTypes {
  static const String moodEntrySaved = 'mood_entry_saved';
  static const String moodEntryWithdrawn = 'mood_entry_withdrawn';
  static const String paperSaved = 'paper_saved';
  static const String paperWithdrawn = 'paper_withdrawn';

  // File sync (`V3.18c`, schema v23). Silent for push. A v22 build ignores
  // them through the same `default: break;`.
  static const String fileStored = 'file_stored';
  static const String fileRemoved = 'file_removed';
  static const String fileReceived = 'file_received';

  static const List<String> fileKinds = <String>[
    fileStored,
    fileRemoved,
    fileReceived,
  ];

  static const List<String> all = <String>[
    moodEntrySaved,
    moodEntryWithdrawn,
    paperSaved,
    paperWithdrawn,
    ...fileKinds,
  ];

  /// Existing kinds that carry v21 fields (re-read once after upgrading).
  static const List<String> extendedV2Kinds = <String>[
    'list_created',
    'lists_reordered',
    'list_item_added',
    'list_item_updated',
  ];
}

/// Wire keys for the v21 columns on existing list kinds.
abstract final class MorePayloadKeys {
  static const String estimateMinutes = 'estimate_minutes';
  static const String sortOrder = 'sort_order';
}

/// Allowed values (`V3.8a`). Anything else on the wire is ignored.
abstract final class MoreValues {
  static const Set<String> paperVisibilities = {'both', 'justOwner'};
  static const Set<String> paperKinds = {'ends', 'renews'};
  static const Set<String> attachmentKinds = {'photo', 'voice'};
  static const int minLevel = 1;
  static const int maxLevel = 5;
  static const int maxFine = 100;
  static const int goodThingCount = 3;
}

String moodEntryTombstoneId(String entryId) => 'mood_entry:$entryId';
String paperTombstoneId(String paperId) => 'paper:$paperId';

/// Marker left by `file_removed` so a later `file_stored` for the same file
/// is ignored (`V3.18c`). A file id is never reused.
String fileTombstoneId(String fileId) => 'file:$fileId';

/// What a `file_stored` event says about one file (`V3.18c`): what it belongs
/// to, where the sealed copy is, and how to place it. Never a file name and
/// never a path on the phone.
class StoredFileFacts {
  const StoredFileFacts({
    required this.fileId,
    required this.owner,
    required this.parentId,
    required this.position,
    required this.bytes,
    required this.mime,
    required this.addedAt,
    this.versionId,
    this.versionAddedAt,
    this.versionEndsOn,
    this.isCurrent,
    this.kind,
  });

  final String fileId;
  final String owner; // 'paper' | 'mood'
  final String parentId; // paper id or mood entry id
  final int position;
  final int bytes;
  final String mime;
  final DateTime addedAt;
  // A paper's file only.
  final String? versionId;
  final DateTime? versionAddedAt;
  final String? versionEndsOn; // 'YYYY-MM-DD'
  final bool? isCurrent;
  // A mood file only: 'photo' | 'voice'.
  final String? kind;

  /// `<home_id>/<file_id>`, the stored copy's name in the bucket.
  String remoteName(String homeId) => '$homeId/$fileId';
}

/// Id of a good thing: one per entry and position.
String goodThingId(String entryId, int position) => '$entryId:$position';

/// Payload encoders shared by `MoreWriter` and the tests (`V3.8a`).
abstract final class MorePayloadCodec {
  static String? _iso(DateTime? d) => d?.toUtc().toIso8601String();

  /// A shared mood entry: the face, the slider, the feelings, the line and the
  /// three good things. Attachments are never part of it.
  static Map<String, dynamic> encodeMoodEntry(
    LocalMoodEntry e,
    List<LocalGoodThing> goodThings,
  ) =>
      <String, dynamic>{
        'id': e.id,
        'member_id': e.memberId,
        'date': e.date,
        'level': e.level,
        'fine': e.fine,
        'feelings': _decodeList(e.feelingsJson),
        'line': e.line,
        'good_things': [
          for (final g in goodThings)
            <String, dynamic>{'position': g.position, 'text': g.body},
        ],
        'created_at': _iso(e.createdAt),
        'updated_at': _iso(e.updatedAt),
      };

  /// A paper shared with both: details only.
  static Map<String, dynamic> encodePaper(LocalPaper p) => <String, dynamic>{
        'id': p.id,
        'folder_id': p.folderId,
        'name': p.name,
        'owner_member_id': p.ownerMemberId,
        'visibility': p.visibility,
        'ends_on': p.endsOn,
        'kind': p.kind,
        'remind_days': _decodeList(p.remindDaysJson),
        'details': _decodeMap(p.detailsJson),
        'created_at': _iso(p.createdAt),
        'updated_at': _iso(p.updatedAt),
      };

  static Map<String, dynamic> encodeWithdrawn(String id) =>
      <String, dynamic>{'id': id};

  /// Upper bound for a stored copy: the bucket's 11 MB (10 MB plus the seal).
  static const int maxStoredBytes = 11 * 1024 * 1024;

  static final RegExp _safeId = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
  static final RegExp _mime = RegExp(r'^[a-z]+/[a-z0-9.+-]{1,40}$');
  static final RegExp _day = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static Map<String, dynamic> encodeFileStored(
    String homeId,
    StoredFileFacts f,
  ) =>
      <String, dynamic>{
        'file_id': f.fileId,
        'owner': f.owner,
        'parent_id': f.parentId,
        'position': f.position,
        'bytes': f.bytes,
        'mime': f.mime,
        'remote_name': f.remoteName(homeId),
        'added_at': _iso(f.addedAt),
        if (f.owner == 'paper') ...<String, dynamic>{
          'version_id': f.versionId,
          'version_added_at': _iso(f.versionAddedAt),
          'version_ends_on': f.versionEndsOn,
          'is_current': f.isCurrent ?? false,
        },
        if (f.owner == 'mood') 'kind': f.kind,
      };

  static Map<String, dynamic> encodeFileRemoved(
    String fileId, {
    String? versionId,
  }) =>
      <String, dynamic>{
        'file_id': fileId,
        'version_id': ?versionId,
      };

  static Map<String, dynamic> encodeFileReceived(String fileId) =>
      <String, dynamic>{'file_id': fileId};

  /// The id in a file event, or null when it is missing or not a safe id.
  static String? fileIdOf(Map<String, dynamic> payload) {
    final v = payload['file_id'];
    return (v is String && _safeId.hasMatch(v)) ? v : null;
  }

  /// The version id of a `file_removed`, when it names one.
  static String? versionIdOf(Map<String, dynamic> payload) {
    final v = payload['version_id'];
    return (v is String && _safeId.hasMatch(v)) ? v : null;
  }

  /// Reads a `file_stored` payload of [homeId]. Null when anything required
  /// is missing or out of shape (the event is then ignored). Unknown fields
  /// are dropped.
  static StoredFileFacts? decodeFileStored(
    Map<String, dynamic> p, {
    required String homeId,
  }) {
    final fileId = fileIdOf(p);
    final owner = p['owner'];
    final parentId = p['parent_id'];
    final position = p['position'];
    final bytes = p['bytes'];
    final mime = p['mime'];
    final addedAt = _parse(p['added_at']);
    if (fileId == null ||
        (owner != 'paper' && owner != 'mood') ||
        parentId is! String ||
        !_safeId.hasMatch(parentId) ||
        position is! int ||
        position < 0 ||
        position > 999 ||
        bytes is! int ||
        bytes < 1 ||
        bytes > maxStoredBytes ||
        mime is! String ||
        !_mime.hasMatch(mime) ||
        p['remote_name'] != '$homeId/$fileId' ||
        addedAt == null) {
      return null;
    }
    if (owner == 'paper') {
      final versionId = p['version_id'];
      final versionAddedAt = _parse(p['version_added_at']);
      final endsOn = p['version_ends_on'];
      if (versionId is! String ||
          !_safeId.hasMatch(versionId) ||
          versionAddedAt == null ||
          (endsOn != null && (endsOn is! String || !_day.hasMatch(endsOn)))) {
        return null;
      }
      return StoredFileFacts(
        fileId: fileId,
        owner: owner,
        parentId: parentId,
        position: position,
        bytes: bytes,
        mime: mime,
        addedAt: addedAt,
        versionId: versionId,
        versionAddedAt: versionAddedAt,
        versionEndsOn: endsOn as String?,
        isCurrent: p['is_current'] == true,
      );
    }
    final kind = p['kind'];
    if (kind is! String || !MoreValues.attachmentKinds.contains(kind)) {
      return null;
    }
    return StoredFileFacts(
      fileId: fileId,
      owner: owner,
      parentId: parentId,
      position: position,
      bytes: bytes,
      mime: mime,
      addedAt: addedAt,
      kind: kind,
    );
  }

  static DateTime? _parse(Object? raw) =>
      raw is String ? DateTime.tryParse(raw)?.toUtc() : null;

  static List<dynamic> _decodeList(String raw) {
    try {
      final v = jsonDecode(raw);
      return v is List ? v : const <dynamic>[];
    } on FormatException {
      return const <dynamic>[];
    }
  }

  static Map<String, dynamic> _decodeMap(String raw) {
    try {
      final v = jsonDecode(raw);
      return v is Map ? v.cast<String, dynamic>() : const <String, dynamic>{};
    } on FormatException {
      return const <String, dynamic>{};
    }
  }
}
