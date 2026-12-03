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
///
/// A v20 build ignores these through `LocalStateStoreImpl`'s `default: break;`
/// and replays them once after upgrading
/// (`SyncEngineImpl.reconcileUnprojectedV21MoreEvents`).
abstract final class MoreEventTypes {
  static const String moodEntrySaved = 'mood_entry_saved';
  static const String moodEntryWithdrawn = 'mood_entry_withdrawn';
  static const String paperSaved = 'paper_saved';
  static const String paperWithdrawn = 'paper_withdrawn';

  static const List<String> all = <String>[
    moodEntrySaved,
    moodEntryWithdrawn,
    paperSaved,
    paperWithdrawn,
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
