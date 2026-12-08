import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/uuid_generator.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/subscriptions/subscription_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/db/local_state_store_impl.dart';
import '../../sync/local_state_store.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import 'saving_models.dart';

/// Outbox & blind-relay event type tags for Cove v3 Savings (`V3.6a` item 3,
/// Drift schema v19).
///
/// Older schema v18 (and earlier) builds ignore these event types cleanly via
/// `LocalStateStoreImpl`'s `default: break;` without crashing, while continuing
/// to show and mark bills, loans, spends, and pre-existing SIP commitments.
abstract final class SavingEventTypes {
  static const String kindUpserted = 'saving_kind_upserted';
  static const String kindArchived = 'saving_kind_archived';
  static const String goalAdded = 'saving_goal_added';
  static const String goalUpdated = 'saving_goal_updated';
  static const String goalClosed = 'saving_goal_closed';
  static const String goalDeleted = 'saving_goal_deleted';
  static const String goalReached = 'saving_goal_reached';
  static const String planUpserted = 'saving_plan_upserted';
  static const String planDeleted = 'saving_plan_deleted';
  static const String entryUpserted = 'saving_entry_upserted';
  static const String entryDeleted = 'saving_entry_deleted';
  static const String valuesUpdated = 'saving_values_updated';
  static const String valueDeleted = 'saving_value_deleted';
  static const String bringInRecorded = 'saving_bring_in_recorded';

  static const List<String> all = <String>[
    kindUpserted,
    kindArchived,
    goalAdded,
    goalUpdated,
    goalClosed,
    goalDeleted,
    goalReached,
    planUpserted,
    planDeleted,
    entryUpserted,
    entryDeleted,
    valuesUpdated,
    valueDeleted,
    bringInRecorded,
  ];
}

// =============================================================================
// 1. TOMBSTONE KEYS & SECOND-GRANULARITY LWW COMPARATORS (`V3.6a` item 3)
// =============================================================================

String savingKindTombstoneId(String homeId, String key) =>
    'saving_kind:$homeId:$key';
String savingGoalTombstoneId(String goalId) => 'saving_goal:$goalId';
String savingPlanTombstoneId(String subscriptionId) =>
    'saving_plan:$subscriptionId';
String savingEntryTombstoneId(String entryId) => 'saving_entry:$entryId';
String savingSipInstalmentEntryTombstoneId(
  String subscriptionRef,
  String dueOn,
) =>
    'saving_entry_sip:$subscriptionRef:$dueOn';
String savingValueTombstoneId(String valueId) => 'saving_value:$valueId';

/// Internal LWW metadata key stored in `LocalDeletedTombstones` (`entityType`:
/// `'saving_lww:<actorId>'`) for saving tables that do not carry a dedicated
/// `updatedAt` column (`LocalSavingKinds`, `LocalSavingPlans`,
/// `LocalSavingEntries`, `LocalSavingValues`). Never collides with entity IDs.
String savingLwwMetaKey(String entityNamespace, String id) =>
    'saving_lww:$entityNamespace:$id';

const String kSavingLwwEntityTypePrefix = 'saving_lww:';

int _savingEpochSeconds(DateTime dt) =>
    dt.toUtc().millisecondsSinceEpoch ~/ 1000;

/// Deterministic Last-Write-Wins comparator at whole-second SQLite granularity.
/// Ties break by lexicographic `updatedBy` (`>=` keeps identical replay idempotent).
bool shouldIncomingSavingWin({
  required DateTime? existingUpdatedAt,
  required String? existingUpdatedBy,
  required DateTime incomingUpdatedAt,
  required String incomingUpdatedBy,
}) {
  if (existingUpdatedAt == null) return true;
  final inSec = _savingEpochSeconds(incomingUpdatedAt);
  final exSec = _savingEpochSeconds(existingUpdatedAt);
  if (inSec != exSec) {
    return inSec > exSec;
  }
  return incomingUpdatedBy.compareTo(existingUpdatedBy ?? '') >= 0;
}

/// Returns `true` when an incoming upsert at [incomingUpdatedAt] is older than
/// or at the same second as [tombstoneDeletedAt] (`<=`), preventing stale
/// replays from resurrecting deleted records.
bool isSavingBlockedByTombstone({
  required DateTime tombstoneDeletedAt,
  required DateTime incomingUpdatedAt,
}) =>
    _savingEpochSeconds(incomingUpdatedAt) <=
    _savingEpochSeconds(tombstoneDeletedAt);

/// Returns `true` when an incoming delete at [incomingDeletedAt] is at or after
/// [existingUpdatedAt].
bool shouldSavingDeleteApply({
  required DateTime? existingUpdatedAt,
  required DateTime incomingDeletedAt,
}) {
  if (existingUpdatedAt == null) return true;
  return _savingEpochSeconds(incomingDeletedAt) >=
      _savingEpochSeconds(existingUpdatedAt);
}

// =============================================================================
// 2. DEVICE-LOCAL GOAL PHOTO STORE (`V3.6a` item 1)
// =============================================================================

/// Device-local-only store for goal photo paths (`V3.6a` item 1:
/// *"The photo is device-local only (a path in the local photo store, not a
/// column that syncs)."*).
class SavingGoalPhotoStore {
  static String prefKey(String homeId, String goalId) =>
      'v3_goal_photo_path_${homeId}_$goalId';

  static String _prefixForHome(String homeId) => 'v3_goal_photo_path_${homeId}_';

  static Future<String?> getPhotoPath({
    required String homeId,
    required String goalId,
    SharedPreferences? prefsOverride,
  }) async {
    if (homeId.isEmpty || goalId.isEmpty) return null;
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final raw = prefs.getString(prefKey(homeId, goalId))?.trim();
    return (raw != null && raw.isNotEmpty) ? raw : null;
  }

  static Future<Map<String, String>> getAllPhotoPathsForHome({
    required String homeId,
    SharedPreferences? prefsOverride,
  }) async {
    if (homeId.isEmpty) return const <String, String>{};
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final prefix = _prefixForHome(homeId);
    final map = <String, String>{};
    for (final k in prefs.getKeys()) {
      if (!k.startsWith(prefix)) continue;
      final goalId = k.substring(prefix.length);
      final val = prefs.getString(k)?.trim();
      if (goalId.isNotEmpty && val != null && val.isNotEmpty) {
        map[goalId] = val;
      }
    }
    return map;
  }

  /// Saves or clears a goal's local photo path without touching SQLite or the
  /// sync outbox.
  static Future<void> setPhotoPath({
    required String homeId,
    required String goalId,
    required String? localPath,
    SharedPreferences? prefsOverride,
  }) async {
    if (homeId.isEmpty || goalId.isEmpty) return;
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final key = prefKey(homeId, goalId);
    final clean = localPath?.trim();
    if (clean == null || clean.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, clean);
    }
  }
}

// =============================================================================
// 3. MUTATION INPUT & RESULT TYPES (`V3.6a` item 2)
// =============================================================================

typedef SavingEmitSyncEventFn = Future<void> Function({
  required String eventType,
  required Map<String, dynamic> payload,
  String? targetHomeId,
});

@immutable
class SavingMutationResult {
  final String id;
  final Future<void> Function() onUndo;

  const SavingMutationResult({
    required this.id,
    required this.onUndo,
  });

  Future<void> undo() => onUndo();
}

@immutable
class SavingGoalUsedResult {
  final String goalId;
  final String usedEntryId;
  final double usedAmount;
  final Future<void> Function() onUndo;

  const SavingGoalUsedResult({
    required this.goalId,
    required this.usedEntryId,
    required this.usedAmount,
    required this.onUndo,
  });

  Future<void> undo() => onUndo();
}

enum SipDeleteOutcome {
  deleted,
  hasHistoryOfferStop,
  notFound,
}

@immutable
class SipDeleteResult {
  final SipDeleteOutcome outcome;
  final String subscriptionId;
  final int dependentEntryCount;
  final Future<void> Function() onUndo;
  final Future<SavingMutationResult> Function({DateTime? nowOverride})?
      onStopInstead;

  const SipDeleteResult({
    required this.outcome,
    required this.subscriptionId,
    this.dependentEntryCount = 0,
    required this.onUndo,
    this.onStopInstead,
  });

  bool get didDelete => outcome == SipDeleteOutcome.deleted;
  bool get shouldOfferStop => outcome == SipDeleteOutcome.hasHistoryOfferStop;

  Future<void> undo() => onUndo();

  Future<SavingMutationResult> stopInstead({DateTime? nowOverride}) {
    final fn = onStopInstead;
    if (fn == null) {
      throw StateError(
        'stopInstead is only available when outcome == hasHistoryOfferStop.',
      );
    }
    return fn(nowOverride: nowOverride);
  }
}

enum GoalDeleteOutcome {
  deleted,
  hasDependentsOfferClose,
  notFound,
}

@immutable
class GoalDeleteResult {
  final GoalDeleteOutcome outcome;
  final String goalId;
  final int dependentCount;
  final Future<void> Function() onUndo;

  const GoalDeleteResult({
    required this.outcome,
    required this.goalId,
    this.dependentCount = 0,
    required this.onUndo,
  });

  bool get didDelete => outcome == GoalDeleteOutcome.deleted;
  Future<void> undo() => onUndo();
}

@immutable
class TypedKindValueInput {
  final String kindKey;
  final num worth;
  final String? id;

  const TypedKindValueInput({
    required this.kindKey,
    required this.worth,
    this.id,
  });
}

@immutable
class SavingTypedValuesResult {
  final List<String> valueIds;
  final String asOn;
  final Future<void> Function() onUndo;

  SavingTypedValuesResult({
    required Iterable<String> valueIds,
    required this.asOn,
    required this.onUndo,
  }) : valueIds = List<String>.unmodifiable(valueIds);

  Future<void> undo() => onUndo();
}

@immutable
class BringInKindInput {
  final String kindKey;
  final String heldWith;
  final num putInAmount;

  /// Required for typed-worth kinds; omitted (`null`) for rate-based kinds
  /// (`'ppf'`, `'fixed_deposit'`, or custom rate kinds) where [ratePct] is used.
  final num? worthToday;

  /// Annual rate percentage for rate-based kinds (`'ppf'`, `'fixed_deposit'`).
  final num? ratePct;
  final String? maturesOn;
  final SavingPutInBy putInBy;
  final String? goalRef;
  final String? note;

  const BringInKindInput({
    required this.kindKey,
    this.heldWith = '',
    required this.putInAmount,
    this.worthToday,
    this.ratePct,
    this.maturesOn,
    this.putInBy = SavingPutInBy.both,
    this.goalRef,
    this.note,
  });
}

@immutable
class BringInHoldingsResult {
  final List<String> entryIds;
  final List<String> valueIds;
  final List<String> updatedKindIds;
  final Future<void> Function() onUndo;

  BringInHoldingsResult({
    required Iterable<String> entryIds,
    required Iterable<String> valueIds,
    required Iterable<String> updatedKindIds,
    required this.onUndo,
  })  : entryIds = List<String>.unmodifiable(entryIds),
        valueIds = List<String>.unmodifiable(valueIds),
        updatedKindIds = List<String>.unmodifiable(updatedKindIds);

  Future<void> undo() => onUndo();
}

// =============================================================================
// 4. PAYLOAD ENCODERS (SHARED BY REPOSITORY & SYNC PROJECTION)
// =============================================================================

abstract final class SavingPayloadCodec {
  static Map<String, dynamic> encodeKind({
    required LocalSavingKind row,
    required DateTime updatedAtUtc,
    required String updatedBy,
    bool restoredAfterArchive = false,
  }) {
    return <String, dynamic>{
      'id': row.id,
      'home_id': row.homeId,
      'key': row.key,
      'name': row.name,
      'rate_pct': row.ratePct,
      'created_at': row.createdAt.toUtc().toIso8601String(),
      'created_by': row.createdBy,
      'archived_at': row.archivedAt?.toUtc().toIso8601String(),
      'updated_at': updatedAtUtc.toUtc().toIso8601String(),
      'updated_by': updatedBy,
      if (restoredAfterArchive) 'restored_after_delete': true,
    };
  }

  static Map<String, dynamic> encodeGoal({
    required LocalSavingGoal goal,
    required String updatedBy,
    bool restoredAfterDelete = false,
  }) {
    return <String, dynamic>{
      'id': goal.id,
      'home_id': goal.homeId,
      'name': goal.name,
      'target_amount': goal.targetAmount,
      'target_month': goal.targetMonth,
      'put_in_by': goal.putInBy,
      'is_emergency_fund': goal.isEmergencyFund,
      'started_on': goal.startedOn,
      'note': goal.note,
      'reached_on': goal.reachedOn,
      'used_on': goal.usedOn,
      'closed_at': goal.closedAt?.toUtc().toIso8601String(),
      'created_at': goal.createdAt.toUtc().toIso8601String(),
      'created_by': goal.createdBy,
      'updated_at': goal.updatedAt.toUtc().toIso8601String(),
      'updated_by': updatedBy,
      if (restoredAfterDelete) 'restored_after_delete': true,
    };
  }

  static Map<String, dynamic> encodePlan({
    required LocalSavingPlan plan,
    required String homeId,
    required DateTime updatedAtUtc,
    required String updatedBy,
    bool restoredAfterDelete = false,
  }) {
    return <String, dynamic>{
      'subscription_id': plan.subscriptionId,
      'home_id': homeId,
      'kind_key': plan.kindKey,
      'held_with': plan.heldWith,
      'goal_ref': plan.goalRef,
      'how_it_goes_in': plan.howItGoesIn,
      'starts_on': plan.startsOn,
      'fund_name': plan.fundName,
      'folio': plan.folio,
      'who_puts_in': plan.whoPutsIn,
      'updated_at': updatedAtUtc.toUtc().toIso8601String(),
      'updated_by': updatedBy,
      if (restoredAfterDelete) 'restored_after_delete': true,
    };
  }

  static Map<String, dynamic> encodeEntry({
    required LocalSavingEntry entry,
    required DateTime updatedAtUtc,
    required String updatedBy,
    bool restoredAfterDelete = false,
  }) {
    return <String, dynamic>{
      'id': entry.id,
      'home_id': entry.homeId,
      'kind_key': entry.kindKey,
      'held_with': entry.heldWith,
      'amount': entry.amount,
      'on_date': entry.onDate,
      'source': entry.source,
      'subscription_ref': entry.subscriptionRef,
      'due_on': entry.dueOn,
      'account_ref': entry.accountRef,
      'goal_ref': entry.goalRef,
      'put_in_by': entry.putInBy,
      'matures_on': entry.maturesOn,
      'note': entry.note,
      'created_at': entry.createdAt.toUtc().toIso8601String(),
      'created_by': entry.createdBy,
      'updated_at': updatedAtUtc.toUtc().toIso8601String(),
      'updated_by': updatedBy,
      if (restoredAfterDelete) 'restored_after_delete': true,
    };
  }

  static Map<String, dynamic> encodeValue({
    required LocalSavingValue value,
    required DateTime updatedAtUtc,
    required String updatedBy,
    bool restoredAfterDelete = false,
  }) {
    return <String, dynamic>{
      'id': value.id,
      'home_id': value.homeId,
      'kind_key': value.kindKey,
      'worth': value.worth,
      'as_on': value.asOn,
      'created_at': value.createdAt.toUtc().toIso8601String(),
      'created_by': value.createdBy,
      'updated_at': updatedAtUtc.toUtc().toIso8601String(),
      'updated_by': updatedBy,
      if (restoredAfterDelete) 'restored_after_delete': true,
    };
  }

  static Map<String, dynamic> encodeSipSubscription({
    required LocalSubscription sub,
    required DateTime updatedAtUtc,
    required String updatedBy,
    bool clearAccountRef = false,
    bool restoredAfterDelete = false,
  }) {
    return <String, dynamic>{
      'id': sub.id,
      'home_id': sub.homeId,
      'name': sub.name,
      'amount': sub.amount,
      'currency': sub.currency,
      'billing_cycle': sub.billingCycle,
      'next_billing_date': sub.nextBillingDate.toUtc().toIso8601String(),
      'category': sub.category ?? 'SIP',
      'is_active': sub.isActive,
      'is_private': sub.isPrivate,
      'created_by': sub.createdBy,
      'created_at': sub.createdAt.toUtc().toIso8601String(),
      'end_date': sub.endDate?.toUtc().toIso8601String(),
      'paid_by': sub.paidBy,
      'financed_through': sub.financedThrough,
      'kind': null,
      'due_day': sub.dueDay,
      'marked_how': sub.markedHow,
      'who_pays': sub.whoPays,
      'remind_days_before': sub.remindDaysBefore,
      'account_ref': sub.accountRef,
      if (clearAccountRef) 'account_ref_cleared': true,
      'closed_at': sub.closedAt?.toUtc().toIso8601String(),
      'updated_at': updatedAtUtc.toUtc().toIso8601String(),
      'updated_by': updatedBy,
      if (restoredAfterDelete) 'restored_after_delete': true,
    };
  }
}

// =============================================================================
// 5. PURE SAVINGS REPOSITORY (`V3.6a` items 2 & 3)
// =============================================================================

final savingsRepositoryProvider = Provider<SavingsRepository>((ref) {
  return SavingsRepository(
    db: ref.watch(appDatabaseProvider),
    localStateStore: ref.watch(localStateStoreProvider),
    resolveHomeId: () => ref.read(activeHomeIdProvider),
    resolveActorId: () => ref.read(authProvider).value?.id ?? 'local_user',
    resolvePartnerId: () => ref.read(partnerProfileProvider).userId,
    emitSyncEvent: ({
      required String eventType,
      required Map<String, dynamic> payload,
      String? targetHomeId,
    }) =>
        ref.read(coveEmitActionProvider)(
          eventType: eventType,
          payload: payload,
          targetHomeId: targetHomeId,
        ),
  );
});

/// Pure, dependency-injected repository for Cove v3 Savings (`V3.6a` item 2).
///
/// Can be instantiated directly in unit/sync tests against an [AppDatabase]
/// (with or without a `SyncEngine` emit hook) or read via
/// [savingsRepositoryProvider] in UI sheets.
class SavingsRepository {
  final AppDatabase db;
  final LocalStateStore localStateStore;
  final String? Function()? _resolveHomeId;
  final String Function()? _resolveActorId;
  final String? Function()? _resolvePartnerId;
  final SavingEmitSyncEventFn? _emitSyncEvent;
  final Map<String, DateTime> _lastEmittedUtcByKey = <String, DateTime>{};

  SavingsRepository({
    required this.db,
    LocalStateStore? localStateStore,
    String? Function()? resolveHomeId,
    String Function()? resolveActorId,
    String? Function()? resolvePartnerId,
    SavingEmitSyncEventFn? emitSyncEvent,
  })  : localStateStore = localStateStore ?? LocalStateStoreImpl(db),
        // ignore: prefer_initializing_formals
        _resolveHomeId = resolveHomeId,
        // ignore: prefer_initializing_formals
        _resolveActorId = resolveActorId,
        // ignore: prefer_initializing_formals
        _resolvePartnerId = resolvePartnerId,
        // ignore: prefer_initializing_formals
        _emitSyncEvent = emitSyncEvent;

  String _requireHomeId([String? explicitHomeId]) {
    final h = (explicitHomeId != null && explicitHomeId.trim().isNotEmpty)
        ? explicitHomeId.trim()
        : _resolveHomeId?.call()?.trim();
    if (h == null || h.isEmpty) {
      throw StateError('No active home selected for Savings write.');
    }
    return h;
  }

  /// The id of the person who puts in a SIP (`V3.15a`): [who] is the
  /// household's word (`you` = the home creator), the id is what is stored.
  Future<String> _sipPaidBy(
    SavingPutInBy who, {
    required String homeId,
    required String actorId,
  }) async {
    if (who == SavingPutInBy.both) return 'split';
    String? creator;
    try {
      final home = await (db.select(db.localHomes)
            ..where((t) => t.id.equals(homeId)))
          .getSingleOrNull();
      final c = home?.createdBy.trim();
      creator = (c == null || c.isEmpty) ? null : c;
    } catch (_) {}
    if (creator == null) {
      return who == SavingPutInBy.you ? actorId : 'partner';
    }
    if (who == SavingPutInBy.you) return creator;
    if (actorId != creator) return actorId;
    String? partner;
    try {
      partner = _resolvePartnerId?.call()?.trim();
    } catch (_) {}
    return (partner != null && partner.isNotEmpty && partner != creator)
        ? partner
        : 'partner';
  }

  String _actor([String? explicitActorId]) {
    final a = explicitActorId?.trim();
    if (a != null && a.isNotEmpty) return a;
    final fromHook = _resolveActorId?.call().trim();
    return (fromHook != null && fromHook.isNotEmpty) ? fromHook : 'local_user';
  }

  DateTime _monotonicTimestampAfter(
    DateTime? floorUtc, {
    DateTime? nowOverride,
    String? entityKey,
  }) {
    final candidate = (nowOverride ?? clock.now()).toUtc();
    DateTime? effectiveFloor = floorUtc?.toUtc();
    if (entityKey != null) {
      final last = _lastEmittedUtcByKey[entityKey];
      if (last != null &&
          (effectiveFloor == null || last.isAfter(effectiveFloor))) {
        effectiveFloor = last;
      }
    }
    if (effectiveFloor == null) return candidate;
    final floorSec = _savingEpochSeconds(effectiveFloor);
    final candSec = _savingEpochSeconds(candidate);
    if (candSec <= floorSec) {
      return DateTime.fromMillisecondsSinceEpoch(
        (floorSec + 1) * 1000,
        isUtc: true,
      );
    }
    return candidate;
  }

  Future<void> _emitSharedAndEnsureApplied({
    required String homeId,
    required String eventType,
    required Map<String, dynamic> payload,
    required DateTime timestampUtc,
    required String actorId,
    String? entityKey,
    required Future<bool> Function() verifyApplied,
  }) async {
    if (entityKey != null && entityKey.isNotEmpty) {
      final prev = _lastEmittedUtcByKey[entityKey];
      if (prev == null || timestampUtc.isAfter(prev)) {
        _lastEmittedUtcByKey[entityKey] = timestampUtc.toUtc();
      }
    }

    if (_emitSyncEvent != null) {
      await _emitSyncEvent(
        eventType: eventType,
        payload: payload,
        targetHomeId: homeId,
      );
    }

    if (!await verifyApplied()) {
      await localStateStore.applyEvent(
        homeId: homeId,
        eventType: eventType,
        payload: payload,
        timestamp: timestampUtc,
        authorId: actorId,
      );
    }
  }

  String? _cleanOptionalText(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String _requireNonEmptyText(String raw, String fieldName) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(raw, fieldName, '$fieldName cannot be empty.');
    }
    return trimmed;
  }

  DateTime _computeNextSipBillingDate({
    required int dueDay,
    required String startsOn,
    required DateTime nowLocal,
  }) {
    final startDt = parseCommitmentDateKey(startsOn);
    final today = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
    final anchor = startDt.isAfter(today) ? startDt : today;
    final thisMonthStr = formatCommitmentMonthKey(anchor);
    final dueThisMonth = resolveCommitmentDueDate(
      month: thisMonthStr,
      dueDay: dueDay,
    );
    if (!dueThisMonth.isBefore(anchor)) {
      return dueThisMonth;
    }
    final nextMonthStr = addCommitmentMonths(thisMonthStr, 1);
    return resolveCommitmentDueDate(month: nextMonthStr, dueDay: dueDay);
  }

  // ---------------------------------------------------------------------------
  // A. CUSTOM KINDS & BUILT-IN RATE OVERRIDES (`V3.6a` item 2)
  // ---------------------------------------------------------------------------

  /// Adds a custom saving kind (`"+ New"`) with its own `id` and `key` (`V3.6a`
  /// items 1 & 2).
  Future<SavingMutationResult> addCustomKind({
    String? id,
    String? homeId,
    String? actorId,
    required String name,
    num? ratePct,
    DateTime? nowOverride,
  }) async {
    final cleanName = _requireNonEmptyText(name, 'name');
    final cleanRate = sanitizeSavingRatePct(ratePct);
    final resolvedHomeId = _requireHomeId(homeId);
    final resolvedActor = _actor(actorId);
    final nowUtc = (nowOverride ?? clock.now()).toUtc();
    final kindId = (id != null && id.trim().isNotEmpty)
        ? id.trim()
        : generateCoveUuid();

    if (BuiltInSavingKind.isBuiltInKey(kindId)) {
      throw ArgumentError.value(
        id,
        'id',
        'Custom saving kind id cannot collide with a built-in kind key.',
      );
    }

    final row = LocalSavingKind(
      id: kindId,
      homeId: resolvedHomeId,
      key: kindId,
      name: cleanName,
      ratePct: cleanRate,
      createdAt: nowUtc,
      createdBy: resolvedActor,
      archivedAt: null,
    );

    final entityKey = 'saving_kind:$resolvedHomeId:$kindId';
    await _emitSharedAndEnsureApplied(
      homeId: resolvedHomeId,
      eventType: SavingEventTypes.kindUpserted,
      payload: SavingPayloadCodec.encodeKind(
        row: row,
        updatedAtUtc: nowUtc,
        updatedBy: resolvedActor,
      ),
      timestampUtc: nowUtc,
      actorId: resolvedActor,
      entityKey: entityKey,
      verifyApplied: () async =>
          (await db.getSavingKindByKey(resolvedHomeId, kindId)) != null,
    );

    return SavingMutationResult(
      id: kindId,
      onUndo: () => archiveSavingKind(
        key: kindId,
        homeId: resolvedHomeId,
        actorId: resolvedActor,
        nowOverride: _monotonicTimestampAfter(nowUtc, entityKey: entityKey),
      ),
    );
  }

  /// Sets or updates `ratePct` (and/or `name` for custom kinds) on a built-in
  /// or custom saving kind.
  Future<SavingMutationResult> upsertSavingKindRate({
    required String key,
    String? homeId,
    String? actorId,
    String? name,
    required num? ratePct,
    DateTime? nowOverride,
  }) async {
    final cleanKey = _requireNonEmptyText(key, 'key');
    final cleanRate = sanitizeSavingRatePct(ratePct);
    final resolvedHomeId = _requireHomeId(homeId);
    final resolvedActor = _actor(actorId);
    final existing = await db.getSavingKindByKey(resolvedHomeId, cleanKey);
    final builtIn = BuiltInSavingKind.tryFromKey(cleanKey);

    if (existing == null && builtIn == null) {
      throw StateError('Saving kind "$cleanKey" not found in active home.');
    }

    final entityKey = 'saving_kind:$resolvedHomeId:$cleanKey';
    final nowUtc = _monotonicTimestampAfter(
      existing?.archivedAt ?? existing?.createdAt,
      nowOverride: nowOverride,
      entityKey: entityKey,
    );

    final resolvedId =
        existing?.id ?? builtInSavingKindRowId(resolvedHomeId, cleanKey);
    final resolvedName = builtIn != null
        ? builtIn.defaultName
        : (_cleanOptionalText(name) ?? existing!.name);

    final row = LocalSavingKind(
      id: resolvedId,
      homeId: resolvedHomeId,
      key: cleanKey,
      name: resolvedName,
      ratePct: cleanRate,
      createdAt: existing?.createdAt ?? nowUtc,
      createdBy: existing?.createdBy ?? resolvedActor,
      archivedAt: null,
    );

    await _emitSharedAndEnsureApplied(
      homeId: resolvedHomeId,
      eventType: SavingEventTypes.kindUpserted,
      payload: SavingPayloadCodec.encodeKind(
        row: row,
        updatedAtUtc: nowUtc,
        updatedBy: resolvedActor,
      ),
      timestampUtc: nowUtc,
      actorId: resolvedActor,
      entityKey: entityKey,
      verifyApplied: () async {
        final saved = await db.getSavingKindByKey(resolvedHomeId, cleanKey);
        return saved != null && saved.ratePct == cleanRate;
      },
    );

    return SavingMutationResult(
      id: resolvedId,
      onUndo: () async {
        if (existing == null) {
          await archiveSavingKind(
            key: cleanKey,
            homeId: resolvedHomeId,
            actorId: resolvedActor,
          );
          return;
        }
        final undoNow = _monotonicTimestampAfter(nowUtc, entityKey: entityKey);
        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: SavingEventTypes.kindUpserted,
          payload: SavingPayloadCodec.encodeKind(
            row: existing,
            updatedAtUtc: undoNow,
            updatedBy: resolvedActor,
          ),
          timestampUtc: undoNow,
          actorId: resolvedActor,
          entityKey: entityKey,
          verifyApplied: () async =>
              (await db.getSavingKindByKey(resolvedHomeId, cleanKey))
                  ?.ratePct ==
              existing.ratePct,
        );
      },
    );
  }

  /// Archives a custom saving kind (`archivedAt = nowUtc`), keeping historical
  /// entries intact. Built-in kinds cannot be archived unless clearing an
  /// override row.
  Future<SavingMutationResult> archiveSavingKind({
    required String key,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) async {
    final cleanKey = _requireNonEmptyText(key, 'key');
    final resolvedHomeId = _requireHomeId(homeId);
    final resolvedActor = _actor(actorId);
    final existing = await db.getSavingKindByKey(resolvedHomeId, cleanKey);
    if (existing == null) {
      throw StateError('Saving kind "$cleanKey" not found in active home.');
    }

    final entityKey = 'saving_kind:$resolvedHomeId:$cleanKey';
    final nowUtc = _monotonicTimestampAfter(
      existing.archivedAt ?? existing.createdAt,
      nowOverride: nowOverride,
      entityKey: entityKey,
    );
    final archivedRow = existing.copyWith(
      archivedAt: Value<DateTime?>(nowUtc),
    );

    await _emitSharedAndEnsureApplied(
      homeId: resolvedHomeId,
      eventType: SavingEventTypes.kindArchived,
      payload: SavingPayloadCodec.encodeKind(
        row: archivedRow,
        updatedAtUtc: nowUtc,
        updatedBy: resolvedActor,
      ),
      timestampUtc: nowUtc,
      actorId: resolvedActor,
      entityKey: entityKey,
      verifyApplied: () async =>
          (await db.getSavingKindByKey(resolvedHomeId, cleanKey))?.archivedAt !=
          null,
    );

    return SavingMutationResult(
      id: existing.id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc, entityKey: entityKey);
        final restored = existing.copyWith(
          archivedAt: const Value<DateTime?>(null),
        );
        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: SavingEventTypes.kindUpserted,
          payload: SavingPayloadCodec.encodeKind(
            row: restored,
            updatedAtUtc: undoNow,
            updatedBy: resolvedActor,
            restoredAfterArchive: true,
          ),
          timestampUtc: undoNow,
          actorId: resolvedActor,
          entityKey: entityKey,
          verifyApplied: () async =>
              (await db.getSavingKindByKey(resolvedHomeId, cleanKey))
                  ?.archivedAt ==
              null,
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // B. GOALS: ADD, EDIT, CLOSE, MARK USED & DELETE (`V3.6a` item 2)
  // ---------------------------------------------------------------------------

  /// Adds a new household savings goal (`LocalSavingGoals`).
  ///
  /// When optional [alreadySavedAmount] is provided (`"Already saved for it"`),
  /// validates it (`> 0`) and writes a companion `'bring_in'` entry against the
  /// new goal.
  Future<SavingMutationResult> addGoal({
    String? id,
    String? homeId,
    String? actorId,
    required String name,
    required num targetAmount,
    String? targetMonth,
    SavingPutInBy putInBy = SavingPutInBy.both,
    bool isEmergencyFund = false,
    String? startedOn,
    String? note,
    num? alreadySavedAmount,
    String alreadySavedKindKey = 'mutual_funds',
    String alreadySavedHeldWith = '',
    DateTime? nowOverride,
  }) async {
    final cleanName = _requireNonEmptyText(name, 'name');
    final cleanTarget = requirePositiveSavingAmount(
      targetAmount,
      fieldName: 'targetAmount',
    );
    final cleanTargetMonth = targetMonth != null && targetMonth.trim().isNotEmpty
        ? validateSavingMonthKey(targetMonth, fieldName: 'targetMonth')
        : null;
    final cleanAlreadySaved = alreadySavedAmount != null
        ? requirePositiveSavingAmount(
            alreadySavedAmount,
            fieldName: 'alreadySavedAmount',
          )
        : null;

    final resolvedHomeId = _requireHomeId(homeId);
    final resolvedActor = _actor(actorId);
    final now = nowOverride ?? clock.now();
    final nowUtc = now.toUtc();
    final cleanStartedOn = startedOn != null && startedOn.trim().isNotEmpty
        ? validateSavingDateKey(startedOn, fieldName: 'startedOn')
        : formatSavingDateKey(now.toLocal());
    final goalId = (id != null && id.trim().isNotEmpty)
        ? id.trim()
        : generateCoveUuid();

    final goalRow = LocalSavingGoal(
      id: goalId,
      homeId: resolvedHomeId,
      name: cleanName,
      targetAmount: cleanTarget,
      targetMonth: cleanTargetMonth,
      putInBy: putInBy.wireValue,
      isEmergencyFund: isEmergencyFund,
      startedOn: cleanStartedOn,
      note: _cleanOptionalText(note),
      reachedOn: null,
      usedOn: null,
      closedAt: null,
      createdAt: nowUtc,
      createdBy: resolvedActor,
      updatedAt: nowUtc,
    );

    final entityKey = 'saving_goal:$goalId';
    await _emitSharedAndEnsureApplied(
      homeId: resolvedHomeId,
      eventType: SavingEventTypes.goalAdded,
      payload: SavingPayloadCodec.encodeGoal(
        goal: goalRow,
        updatedBy: resolvedActor,
      ),
      timestampUtc: nowUtc,
      actorId: resolvedActor,
      entityKey: entityKey,
      verifyApplied: () async => (await db.getSavingGoalById(goalId)) != null,
    );

    SavingMutationResult? bringInRes;
    if (cleanAlreadySaved != null) {
      bringInRes = await _insertSharedSavingEntry(
        homeId: resolvedHomeId,
        actorId: resolvedActor,
        kindKey: _requireNonEmptyText(alreadySavedKindKey, 'alreadySavedKindKey'),
        heldWith: alreadySavedHeldWith.trim(),
        amount: cleanAlreadySaved,
        onDate: cleanStartedOn,
        source: SavingEntrySource.bringIn,
        goalRef: goalId,
        putInBy: putInBy,
        note: _cleanOptionalText(note),
        nowUtc: nowUtc,
      );
    }

    return SavingMutationResult(
      id: goalId,
      onUndo: () async {
        if (bringInRes != null) {
          await bringInRes.undo();
        }
        await _forceDeleteGoal(
          goalId: goalId,
          homeId: resolvedHomeId,
          actorId: resolvedActor,
          floorUtc: nowUtc,
        );
      },
    );
  }

  /// Edits an existing savings goal (`LocalSavingGoals`).
  ///
  /// Note: raising `targetAmount` above current put-in clears `reachedOn` when
  /// the goal is not closed so it can be reached again (`V3.6h` item 2).
  Future<SavingMutationResult> editGoal({
    required String id,
    String? homeId,
    String? actorId,
    String? name,
    num? targetAmount,
    String? targetMonth,
    bool clearTargetMonth = false,
    SavingPutInBy? putInBy,
    bool? isEmergencyFund,
    String? startedOn,
    String? note,
    bool clearNote = false,
    DateTime? nowOverride,
  }) async {
    final existing = await db.getSavingGoalById(id);
    if (existing == null) {
      throw StateError('Saving goal $id not found.');
    }

    final resolvedHomeId = _requireHomeId(homeId ?? existing.homeId);
    final resolvedActor = _actor(actorId);
    final nextName =
        name != null ? _requireNonEmptyText(name, 'name') : existing.name;
    final nextTarget = targetAmount != null
        ? requirePositiveSavingAmount(targetAmount, fieldName: 'targetAmount')
        : existing.targetAmount;
    final nextTargetMonth = clearTargetMonth
        ? null
        : (targetMonth != null
            ? (targetMonth.trim().isEmpty
                ? null
                : validateSavingMonthKey(targetMonth, fieldName: 'targetMonth'))
            : existing.targetMonth);
    final nextPutInBy = putInBy?.wireValue ?? existing.putInBy;
    final nextIsEf = isEmergencyFund ?? existing.isEmergencyFund;
    final nextStartedOn = startedOn != null
        ? validateSavingDateKey(startedOn, fieldName: 'startedOn')
        : existing.startedOn;
    final nextNote = clearNote
        ? null
        : (note != null ? _cleanOptionalText(note) : existing.note);

    // If targetAmount was raised and the goal is still open, clear reachedOn if
    // put-in is now below nextTarget.
    var nextReachedOn = existing.reachedOn;
    if (existing.closedAt == null &&
        savingAmountInPaise(nextTarget) >
            savingAmountInPaise(existing.targetAmount)) {
      final homeEntries = await db.getSavingEntries(resolvedHomeId);
      var goalNetPaise = 0;
      for (final e in homeEntries) {
        if (e.goalRef == id) {
          goalNetPaise += savingAmountInPaise(e.amount);
        }
      }
      if (goalNetPaise < savingAmountInPaise(nextTarget)) {
        nextReachedOn = null;
      }
    }

    final entityKey = 'saving_goal:$id';
    final nowUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: nowOverride,
      entityKey: entityKey,
    );

    final updatedGoal = existing.copyWith(
      name: nextName,
      targetAmount: nextTarget,
      targetMonth: Value<String?>(nextTargetMonth),
      putInBy: nextPutInBy,
      isEmergencyFund: nextIsEf,
      startedOn: nextStartedOn,
      note: Value<String?>(nextNote),
      reachedOn: Value<String?>(nextReachedOn),
      updatedAt: nowUtc,
    );

    await _emitSharedAndEnsureApplied(
      homeId: resolvedHomeId,
      eventType: SavingEventTypes.goalUpdated,
      payload: SavingPayloadCodec.encodeGoal(
        goal: updatedGoal,
        updatedBy: resolvedActor,
      ),
      timestampUtc: nowUtc,
      actorId: resolvedActor,
      entityKey: entityKey,
      verifyApplied: () async {
        final saved = await db.getSavingGoalById(id);
        return saved != null &&
            saved.name == nextName &&
            savingAmountInPaise(saved.targetAmount) ==
                savingAmountInPaise(nextTarget) &&
            saved.targetMonth == nextTargetMonth &&
            saved.putInBy == nextPutInBy &&
            saved.isEmergencyFund == nextIsEf &&
            saved.startedOn == nextStartedOn &&
            saved.note == nextNote;
      },
    );

    return SavingMutationResult(
      id: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc, entityKey: entityKey);
        final restored = existing.copyWith(updatedAt: undoNow);
        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: SavingEventTypes.goalUpdated,
          payload: SavingPayloadCodec.encodeGoal(
            goal: restored,
            updatedBy: resolvedActor,
          ),
          timestampUtc: undoNow,
          actorId: resolvedActor,
          entityKey: entityKey,
          verifyApplied: () async {
            final saved = await db.getSavingGoalById(id);
            return saved != null &&
                saved.name == existing.name &&
                savingAmountInPaise(saved.targetAmount) ==
                    savingAmountInPaise(existing.targetAmount) &&
                saved.targetMonth == existing.targetMonth &&
                saved.reachedOn == existing.reachedOn;
          },
        );
      },
    );
  }

  /// Raises an emergency fund goal's `targetAmount` to [newTargetAmount]
  /// (`V3.6b` item 6: *"'Raise the goal to' changes the goal amount only when
  /// tapped (writes through V3.6a)"*), leaving every other field unchanged so
  /// `computeGoalMaths` automatically moves its finish month at the current SIP
  /// pace, with full single-step `undo()`.
  Future<SavingMutationResult> raiseEmergencyFundGoal({
    required String goalId,
    required num newTargetAmount,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) {
    final validatedTarget = requirePositiveSavingAmount(
      newTargetAmount,
      fieldName: 'newTargetAmount',
    );
    return editGoal(
      id: goalId,
      homeId: homeId,
      actorId: actorId,
      targetAmount: validatedTarget,
      nowOverride: nowOverride,
    );
  }

  /// Closes or marks reached on a goal (`reachedOn`, `usedOn`, `closedAt`,
  /// `V3.6a` item 2). Closing without using (`usedOn == null`, `closedAt != null`)
  /// leaves money in Savings unassigned.
  Future<SavingMutationResult> closeGoal({
    required String id,
    String? homeId,
    String? actorId,
    String? reachedOn,
    String? usedOn,
    DateTime? closedAt,
    bool closeGoalNow = true,
    num? reachedPutInAmount,
    DateTime? nowOverride,
  }) async {
    final existing = await db.getSavingGoalById(id);
    if (existing == null) {
      throw StateError('Saving goal $id not found.');
    }
    final resolvedHomeId = _requireHomeId(homeId ?? existing.homeId);
    final resolvedActor = _actor(actorId);
    final cleanReachedOn = reachedOn != null
        ? validateSavingDateKey(reachedOn, fieldName: 'reachedOn')
        : existing.reachedOn;
    final cleanUsedOn = usedOn != null
        ? validateSavingDateKey(usedOn, fieldName: 'usedOn')
        : existing.usedOn;

    final entityKey = 'saving_goal:$id';
    final nowUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: nowOverride,
      entityKey: entityKey,
    );
    final effectiveClosedAt = closeGoalNow
        ? (closedAt?.toUtc() ?? nowUtc)
        : existing.closedAt;

    final closedRow = existing.copyWith(
      reachedOn: Value<String?>(cleanReachedOn),
      usedOn: Value<String?>(cleanUsedOn),
      closedAt: Value<DateTime?>(effectiveClosedAt),
      updatedAt: nowUtc,
    );

    final eventType = closeGoalNow
        ? SavingEventTypes.goalClosed
        : SavingEventTypes.goalReached;

    await _emitSharedAndEnsureApplied(
      homeId: resolvedHomeId,
      eventType: eventType,
      payload: <String, dynamic>{
        ...SavingPayloadCodec.encodeGoal(
          goal: closedRow,
          updatedBy: resolvedActor,
        ),
        // The partner's "<goal> is ready. ₹40,000 put in." notice (`V3.6f`
        // item 4) reads this; older builds ignore the extra field.
        if (!closeGoalNow && reachedPutInAmount != null)
          'put_in_amount': reachedPutInAmount,
      },
      timestampUtc: nowUtc,
      actorId: resolvedActor,
      entityKey: entityKey,
      verifyApplied: () async {
        final saved = await db.getSavingGoalById(id);
        return saved != null &&
            saved.reachedOn == cleanReachedOn &&
            saved.usedOn == cleanUsedOn &&
            (closeGoalNow ? saved.closedAt != null : true);
      },
    );

    return SavingMutationResult(
      id: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc, entityKey: entityKey);
        final restored = existing.copyWith(updatedAt: undoNow);
        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: SavingEventTypes.goalUpdated,
          payload: SavingPayloadCodec.encodeGoal(
            goal: restored,
            updatedBy: resolvedActor,
          ),
          timestampUtc: undoNow,
          actorId: resolvedActor,
          entityKey: entityKey,
          verifyApplied: () async {
            final saved = await db.getSavingGoalById(id);
            return saved != null &&
                saved.closedAt == existing.closedAt &&
                saved.usedOn == existing.usedOn &&
                saved.reachedOn == existing.reachedOn;
          },
        );
      },
    );
  }

  /// Marks a goal used (`V3.6a` item 2):
  /// - Validates the positive magnitude (`> 0`, defaulting to the goal's net
  ///   put-in or `targetAmount`).
  /// - Writes a negative `LocalSavingEntries` row (`amount: -usedAmount`,
  ///   `source: 'used'`, `goalRef: id`).
  /// - Closes the goal (`reachedOn`, `usedOn`, `closedAt`).
  Future<SavingGoalUsedResult> markGoalUsed({
    required String id,
    String? usedEntryId,
    String? homeId,
    String? actorId,
    num? amount,
    String? usedOn,
    String? kindKey,
    String? heldWith,
    SavingPutInBy? putInBy,
    String? note,
    DateTime? nowOverride,
  }) async {
    final existing = await db.getSavingGoalById(id);
    if (existing == null) {
      throw StateError('Saving goal $id not found.');
    }
    final resolvedHomeId = _requireHomeId(homeId ?? existing.homeId);
    final resolvedActor = _actor(actorId);
    final now = nowOverride ?? clock.now();
    final nowUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: now.toUtc(),
      entityKey: 'saving_goal:$id',
    );
    final cleanUsedOn = usedOn != null && usedOn.trim().isNotEmpty
        ? validateSavingDateKey(usedOn, fieldName: 'usedOn')
        : formatSavingDateKey(now.toLocal());

    final allEntries = await db.getSavingEntries(resolvedHomeId);
    final goalEntries =
        allEntries.where((e) => e.goalRef == id).toList(growable: false);
    var goalNetPaise = 0;
    final kindTotals = <String, int>{};
    final kindHeldWith = <String, String>{};
    String? dominantHeldWith;
    for (final e in goalEntries) {
      final p = savingAmountInPaise(e.amount);
      goalNetPaise += p;
      if (p > 0 && e.kindKey != kUnsetSavingKindKey) {
        kindTotals[e.kindKey] = (kindTotals[e.kindKey] ?? 0) + p;
        if (dominantHeldWith == null && e.heldWith.trim().isNotEmpty) {
          dominantHeldWith = e.heldWith.trim();
        }
        if (!kindHeldWith.containsKey(e.kindKey) &&
            e.heldWith.trim().isNotEmpty) {
          kindHeldWith[e.kindKey] = e.heldWith.trim();
        }
      }
    }

    final defaultAmount = goalNetPaise > 0
        ? paiseToSavingRupees(goalNetPaise)
        : existing.targetAmount;
    final positiveMagnitude = requirePositiveSavingAmount(
      amount ?? defaultAmount,
      fieldName: 'amount',
    );

    final explicitKindKey = (kindKey ?? '').trim();
    String resolvedKindKey = explicitKindKey;
    if (resolvedKindKey.isEmpty) {
      if (kindTotals.isNotEmpty) {
        final top = kindTotals.entries.reduce(
          (a, b) => a.value >= b.value ? a : b,
        );
        resolvedKindKey = top.key;
      } else {
        final plans = await db.getSavingPlansForHome(resolvedHomeId);
        final linkedPlan = plans.where((p) => p.goalRef == id).firstOrNull;
        resolvedKindKey = linkedPlan?.kindKey ?? 'mutual_funds';
      }
    }

    final resolvedHeldWith = heldWith?.trim() ?? dominantHeldWith ?? '';
    final resolvedPutInBy =
        putInBy ?? SavingPutInBy.fromWire(existing.putInBy);
    final entryId = (usedEntryId != null && usedEntryId.trim().isNotEmpty)
        ? usedEntryId.trim()
        : generateCoveUuid();

    // The money leaves each kind it sits in (`V3.6j`): one negative entry per
    // kind, split by what the goal put in there (largest remainder, in
    // paise). One entry against the largest kind alone would overdraw it
    // and leave the rest counted in Savings.
    final magnitudePaise = savingAmountInPaise(positiveMagnitude);
    final splits = <(String, int)>[];
    if (explicitKindKey.isNotEmpty || kindTotals.length <= 1) {
      splits.add((resolvedKindKey, magnitudePaise));
    } else {
      final kinds = kindTotals.entries.toList()
        ..sort((a, b) {
          final c = b.value.compareTo(a.value);
          return c != 0 ? c : a.key.compareTo(b.key);
        });
      final totalPaise = kinds.fold<int>(0, (t, k) => t + k.value);
      final shares = <String, int>{};
      final remainders = <(String, int)>[];
      var given = 0;
      for (final k in kinds) {
        final exact = magnitudePaise * k.value;
        shares[k.key] = exact ~/ totalPaise;
        given += shares[k.key]!;
        remainders.add((k.key, exact % totalPaise));
      }
      remainders.sort((a, b) => b.$2.compareTo(a.$2));
      for (var r = 0; r < magnitudePaise - given; r++) {
        final key = remainders[r % remainders.length].$1;
        shares[key] = shares[key]! + 1;
      }
      for (final k in kinds) {
        if (shares[k.key]! > 0) splits.add((k.key, shares[k.key]!));
      }
    }

    final usedEntryIds = <String>[];
    for (var n = 0; n < splits.length; n++) {
      final (splitKindKey, splitPaise) = splits[n];
      final splitId = n == 0 ? entryId : generateCoveUuid();
      usedEntryIds.add(splitId);
      final usedEntry = LocalSavingEntry(
        id: splitId,
        homeId: resolvedHomeId,
        kindKey: splitKindKey,
        heldWith: splits.length == 1
            ? resolvedHeldWith
            : (heldWith?.trim() ?? kindHeldWith[splitKindKey] ?? ''),
        amount: -paiseToSavingRupees(splitPaise),
        onDate: cleanUsedOn,
        source: SavingEntrySource.used.wireValue,
        subscriptionRef: null,
        dueOn: null,
        accountRef: null,
        goalRef: id,
        putInBy: resolvedPutInBy.wireValue,
        maturesOn: null,
        note: _cleanOptionalText(note),
        createdAt: nowUtc,
        createdBy: resolvedActor,
      );
      await _emitSharedAndEnsureApplied(
        homeId: resolvedHomeId,
        eventType: SavingEventTypes.entryUpserted,
        payload: SavingPayloadCodec.encodeEntry(
          entry: usedEntry,
          updatedAtUtc: nowUtc,
          updatedBy: resolvedActor,
        ),
        timestampUtc: nowUtc,
        actorId: resolvedActor,
        entityKey: 'saving_entry:$splitId',
        verifyApplied: () async =>
            (await db.getSavingEntryById(splitId)) != null,
      );
    }

    final closedGoal = existing.copyWith(
      reachedOn: Value<String?>(existing.reachedOn ?? cleanUsedOn),
      usedOn: Value<String?>(cleanUsedOn),
      closedAt: Value<DateTime?>(nowUtc),
      updatedAt: nowUtc,
    );

    final goalEntityKey = 'saving_goal:$id';
    await _emitSharedAndEnsureApplied(
      homeId: resolvedHomeId,
      eventType: SavingEventTypes.goalClosed,
      payload: SavingPayloadCodec.encodeGoal(
        goal: closedGoal,
        updatedBy: resolvedActor,
      ),
      timestampUtc: nowUtc,
      actorId: resolvedActor,
      entityKey: goalEntityKey,
      verifyApplied: () async {
        final g = await db.getSavingGoalById(id);
        return g != null && g.usedOn == cleanUsedOn && g.closedAt != null;
      },
    );

    return SavingGoalUsedResult(
      goalId: id,
      usedEntryId: entryId,
      usedAmount: positiveMagnitude,
      onUndo: () async {
        for (final usedId in usedEntryIds) {
          await deleteSavingEntry(
            id: usedId,
            homeId: resolvedHomeId,
            actorId: resolvedActor,
            nowOverride: _monotonicTimestampAfter(
              nowUtc,
              entityKey: 'saving_entry:$usedId',
            ),
          );
        }
        final undoGoalNow = _monotonicTimestampAfter(
          nowUtc,
          entityKey: goalEntityKey,
        );
        final restoredGoal = existing.copyWith(updatedAt: undoGoalNow);
        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: SavingEventTypes.goalUpdated,
          payload: SavingPayloadCodec.encodeGoal(
            goal: restoredGoal,
            updatedBy: resolvedActor,
          ),
          timestampUtc: undoGoalNow,
          actorId: resolvedActor,
          entityKey: goalEntityKey,
          verifyApplied: () async {
            final g = await db.getSavingGoalById(id);
            return g != null &&
                g.usedOn == existing.usedOn &&
                g.closedAt == existing.closedAt;
          },
        );
      },
    );
  }

  /// Deletes a goal **only** when nothing depends on it (zero entries, zero
  /// SIP plans, zero incomes, zero pay allocations); otherwise returns
  /// [GoalDeleteOutcome.hasDependentsOfferClose] so the caller offers closing
  /// the goal instead (`V3.6c` item 4 & `V3.6a` item 6).
  Future<GoalDeleteResult> deleteGoal({
    required String id,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) async {
    final existing = await db.getSavingGoalById(id);
    if (existing == null) {
      return GoalDeleteResult(
        outcome: GoalDeleteOutcome.notFound,
        goalId: id,
        onUndo: () async {},
      );
    }
    final resolvedHomeId = _requireHomeId(homeId ?? existing.homeId);
    final resolvedActor = _actor(actorId);

    final entries = await (db.select(db.localSavingEntries)
          ..where((t) => t.goalRef.equals(id)))
        .get();
    final plans = await (db.select(db.localSavingPlans)
          ..where((t) => t.goalRef.equals(id)))
        .get();
    final incomes = await (db.select(db.localIncomes)
          ..where((t) => t.goalRef.equals(id)))
        .get();
    final allocations = await (db.select(db.localPayAllocations)
          ..where((t) => t.goalRef.equals(id)))
        .get();

    final depCount =
        entries.length + plans.length + incomes.length + allocations.length;
    if (depCount > 0) {
      return GoalDeleteResult(
        outcome: GoalDeleteOutcome.hasDependentsOfferClose,
        goalId: id,
        dependentCount: depCount,
        onUndo: () async {},
      );
    }

    final deletedAtUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: nowOverride,
      entityKey: 'saving_goal:$id',
    );
    await _forceDeleteGoal(
      goalId: id,
      homeId: resolvedHomeId,
      actorId: resolvedActor,
      floorUtc: existing.updatedAt,
      exactDeletedAtUtc: deletedAtUtc,
    );

    return GoalDeleteResult(
      outcome: GoalDeleteOutcome.deleted,
      goalId: id,
      onUndo: () async {
        final entityKey = 'saving_goal:$id';
        final undoNow =
            _monotonicTimestampAfter(deletedAtUtc, entityKey: entityKey);
        final restored = existing.copyWith(updatedAt: undoNow);
        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: SavingEventTypes.goalAdded,
          payload: SavingPayloadCodec.encodeGoal(
            goal: restored,
            updatedBy: resolvedActor,
            restoredAfterDelete: true,
          ),
          timestampUtc: undoNow,
          actorId: resolvedActor,
          entityKey: entityKey,
          verifyApplied: () async => (await db.getSavingGoalById(id)) != null,
        );
      },
    );
  }

  Future<void> _forceDeleteGoal({
    required String goalId,
    required String homeId,
    required String actorId,
    DateTime? floorUtc,
    DateTime? exactDeletedAtUtc,
  }) async {
    final entityKey = 'saving_goal:$goalId';
    final deletedAtUtc = exactDeletedAtUtc ??
        _monotonicTimestampAfter(floorUtc, entityKey: entityKey);
    await _emitSharedAndEnsureApplied(
      homeId: homeId,
      eventType: SavingEventTypes.goalDeleted,
      payload: <String, dynamic>{
        'id': goalId,
        'home_id': homeId,
        'deleted_at': deletedAtUtc.toIso8601String(),
        'updated_by': actorId,
      },
      timestampUtc: deletedAtUtc,
      actorId: actorId,
      entityKey: entityKey,
      verifyApplied: () async =>
          (await db.getSavingGoalById(goalId)) == null &&
          await db.isTombstoned(savingGoalTombstoneId(goalId)),
    );
  }

  // ---------------------------------------------------------------------------
  // C. ONE-TIME SAVINGS (`V3.6a` item 2)
  // ---------------------------------------------------------------------------

  /// Adds a one-time saving (`source == 'one_time'`) and optional typed
  /// [worthNow] snapshot.
  Future<SavingMutationResult> addOneTimeSaving({
    String? id,
    String? homeId,
    String? actorId,
    required String kindKey,
    String heldWith = '',
    required num amount,
    required String onDate,
    String? accountRef,
    String? goalRef,
    SavingPutInBy putInBy = SavingPutInBy.both,
    String? maturesOn,
    String? note,
    num? worthNow,
    DateTime? nowOverride,
  }) async {
    final cleanKindKey = _requireNonEmptyText(kindKey, 'kindKey');
    final cleanAmount = requirePositiveSavingAmount(amount, fieldName: 'amount');
    final cleanOnDate = validateSavingDateKey(onDate, fieldName: 'onDate');
    final cleanMaturesOn = maturesOn != null && maturesOn.trim().isNotEmpty
        ? validateSavingDateKey(maturesOn, fieldName: 'maturesOn')
        : null;
    final cleanWorthNow = worthNow != null
        ? requirePositiveSavingAmount(worthNow, fieldName: 'worthNow')
        : null;

    final resolvedHomeId = _requireHomeId(homeId);
    final resolvedActor = _actor(actorId);
    final nowUtc = (nowOverride ?? clock.now()).toUtc();

    final entryRes = await _insertSharedSavingEntry(
      id: id,
      homeId: resolvedHomeId,
      actorId: resolvedActor,
      kindKey: cleanKindKey,
      heldWith: heldWith.trim(),
      amount: cleanAmount,
      onDate: cleanOnDate,
      source: SavingEntrySource.oneTime,
      accountRef: _cleanOptionalText(accountRef),
      goalRef: _cleanOptionalText(goalRef),
      putInBy: putInBy,
      maturesOn: cleanMaturesOn,
      note: _cleanOptionalText(note),
      nowUtc: nowUtc,
    );

    SavingTypedValuesResult? worthRes;
    if (cleanWorthNow != null) {
      worthRes = await recordTypedValues(
        homeId: resolvedHomeId,
        actorId: resolvedActor,
        asOn: cleanOnDate,
        items: <TypedKindValueInput>[
          TypedKindValueInput(kindKey: cleanKindKey, worth: cleanWorthNow),
        ],
        nowOverride: nowUtc,
      );
    }

    return SavingMutationResult(
      id: entryRes.id,
      onUndo: () async {
        if (worthRes != null) {
          await worthRes.undo();
        }
        await entryRes.undo();
      },
    );
  }

  /// Edits an existing one-time (or bring-in) saving entry.
  Future<SavingMutationResult> editOneTimeSaving({
    required String id,
    String? homeId,
    String? actorId,
    String? kindKey,
    String? heldWith,
    num? amount,
    String? onDate,
    String? accountRef,
    bool clearAccountRef = false,
    String? goalRef,
    bool clearGoalRef = false,
    SavingPutInBy? putInBy,
    String? maturesOn,
    bool clearMaturesOn = false,
    String? note,
    bool clearNote = false,
    DateTime? nowOverride,
  }) async {
    final existing = await db.getSavingEntryById(id);
    if (existing == null) {
      throw StateError('Saving entry $id not found.');
    }
    if (existing.source == SavingEntrySource.used.wireValue) {
      throw StateError('Cannot edit a goal-used withdrawal entry as one-time.');
    }

    final resolvedHomeId = _requireHomeId(homeId ?? existing.homeId);
    final resolvedActor = _actor(actorId);
    final nextKindKey = kindKey != null
        ? _requireNonEmptyText(kindKey, 'kindKey')
        : existing.kindKey;
    final nextHeldWith =
        heldWith != null ? heldWith.trim() : existing.heldWith;
    final nextAmount = amount != null
        ? requirePositiveSavingAmount(amount, fieldName: 'amount')
        : existing.amount;
    final nextOnDate = onDate != null
        ? validateSavingDateKey(onDate, fieldName: 'onDate')
        : existing.onDate;
    final nextAccountRef = clearAccountRef
        ? null
        : (accountRef != null
            ? _cleanOptionalText(accountRef)
            : existing.accountRef);
    final nextGoalRef = clearGoalRef
        ? null
        : (goalRef != null ? _cleanOptionalText(goalRef) : existing.goalRef);
    final nextPutInBy = putInBy?.wireValue ?? existing.putInBy;
    final nextMaturesOn = clearMaturesOn
        ? null
        : (maturesOn != null
            ? (maturesOn.trim().isEmpty
                ? null
                : validateSavingDateKey(maturesOn, fieldName: 'maturesOn'))
            : existing.maturesOn);
    final nextNote = clearNote
        ? null
        : (note != null ? _cleanOptionalText(note) : existing.note);

    final entityKey = 'saving_entry:$id';
    final lwwTomb = await db.getTombstone(savingLwwMetaKey('entry', id));
    final nowUtc = _monotonicTimestampAfter(
      lwwTomb?.deletedAt ?? existing.createdAt,
      nowOverride: nowOverride,
      entityKey: entityKey,
    );

    final updatedEntry = existing.copyWith(
      kindKey: nextKindKey,
      heldWith: nextHeldWith,
      amount: nextAmount,
      onDate: nextOnDate,
      accountRef: Value<String?>(nextAccountRef),
      goalRef: Value<String?>(nextGoalRef),
      putInBy: nextPutInBy,
      maturesOn: Value<String?>(nextMaturesOn),
      note: Value<String?>(nextNote),
    );

    await _emitSharedAndEnsureApplied(
      homeId: resolvedHomeId,
      eventType: SavingEventTypes.entryUpserted,
      payload: SavingPayloadCodec.encodeEntry(
        entry: updatedEntry,
        updatedAtUtc: nowUtc,
        updatedBy: resolvedActor,
      ),
      timestampUtc: nowUtc,
      actorId: resolvedActor,
      entityKey: entityKey,
      verifyApplied: () async {
        final saved = await db.getSavingEntryById(id);
        return saved != null &&
            saved.kindKey == nextKindKey &&
            saved.heldWith == nextHeldWith &&
            savingAmountInPaise(saved.amount) ==
                savingAmountInPaise(nextAmount) &&
            saved.onDate == nextOnDate &&
            saved.accountRef == nextAccountRef &&
            saved.goalRef == nextGoalRef &&
            saved.putInBy == nextPutInBy &&
            saved.maturesOn == nextMaturesOn &&
            saved.note == nextNote;
      },
    );

    return SavingMutationResult(
      id: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc, entityKey: entityKey);
        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: SavingEventTypes.entryUpserted,
          payload: SavingPayloadCodec.encodeEntry(
            entry: existing,
            updatedAtUtc: undoNow,
            updatedBy: resolvedActor,
          ),
          timestampUtc: undoNow,
          actorId: resolvedActor,
          entityKey: entityKey,
          verifyApplied: () async {
            final saved = await db.getSavingEntryById(id);
            return saved != null &&
                savingAmountInPaise(saved.amount) ==
                    savingAmountInPaise(existing.amount) &&
                saved.kindKey == existing.kindKey &&
                saved.onDate == existing.onDate &&
                saved.goalRef == existing.goalRef;
          },
        );
      },
    );
  }

  /// Deletes a saving entry (`one_time`, `bring_in`, or `used`) and records a
  /// tombstone.
  Future<SavingMutationResult> deleteSavingEntry({
    required String id,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) async {
    final existing = await db.getSavingEntryById(id);
    if (existing == null) {
      return SavingMutationResult(id: id, onUndo: () async {});
    }
    final resolvedHomeId = _requireHomeId(homeId ?? existing.homeId);
    final resolvedActor = _actor(actorId);
    final entityKey = 'saving_entry:$id';
    final lwwTomb = await db.getTombstone(savingLwwMetaKey('entry', id));
    final deletedAtUtc = _monotonicTimestampAfter(
      lwwTomb?.deletedAt ?? existing.createdAt,
      nowOverride: nowOverride,
      entityKey: entityKey,
    );

    // Check if tied to a private SIP commitment -> strictly local!
    var isPrivateSip = false;
    if (existing.subscriptionRef != null) {
      final sub = await db.getSubscriptionById(existing.subscriptionRef!);
      if (sub != null && sub.isPrivate) {
        isPrivateSip = true;
      }
    }

    if (isPrivateSip) {
      await db.transaction(() async {
        await db.recordTombstone(
          savingEntryTombstoneId(id),
          'saving_entry',
          deletedAt: deletedAtUtc,
        );
        if (existing.subscriptionRef != null && existing.dueOn != null) {
          await db.recordTombstone(
            savingSipInstalmentEntryTombstoneId(
              existing.subscriptionRef!,
              existing.dueOn!,
            ),
            'saving_entry_sip',
            deletedAt: deletedAtUtc,
          );
        }
        await (db.delete(db.localSavingEntries)
              ..where((t) => t.id.equals(id)))
            .go();
      });
    } else {
      await _emitSharedAndEnsureApplied(
        homeId: resolvedHomeId,
        eventType: SavingEventTypes.entryDeleted,
        payload: <String, dynamic>{
          'id': id,
          'home_id': resolvedHomeId,
          if (existing.subscriptionRef != null)
            'subscription_ref': existing.subscriptionRef,
          if (existing.dueOn != null) 'due_on': existing.dueOn,
          'deleted_at': deletedAtUtc.toIso8601String(),
          'updated_by': resolvedActor,
        },
        timestampUtc: deletedAtUtc,
        actorId: resolvedActor,
        entityKey: entityKey,
        verifyApplied: () async =>
            (await db.getSavingEntryById(id)) == null &&
            await db.isTombstoned(savingEntryTombstoneId(id)),
      );
    }

    return SavingMutationResult(
      id: id,
      onUndo: () async {
        final undoNow =
            _monotonicTimestampAfter(deletedAtUtc, entityKey: entityKey);
        if (isPrivateSip) {
          await db.transaction(() async {
            await db.clearTombstone(savingEntryTombstoneId(id));
            if (existing.subscriptionRef != null && existing.dueOn != null) {
              await db.clearTombstone(
                savingSipInstalmentEntryTombstoneId(
                  existing.subscriptionRef!,
                  existing.dueOn!,
                ),
              );
            }
            await db.into(db.localSavingEntries).insertOnConflictUpdate(existing);
          });
          return;
        }
        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: SavingEventTypes.entryUpserted,
          payload: SavingPayloadCodec.encodeEntry(
            entry: existing,
            updatedAtUtc: undoNow,
            updatedBy: resolvedActor,
            restoredAfterDelete: true,
          ),
          timestampUtc: undoNow,
          actorId: resolvedActor,
          entityKey: entityKey,
          verifyApplied: () async => (await db.getSavingEntryById(id)) != null,
        );
      },
    );
  }

  Future<SavingMutationResult> _insertSharedSavingEntry({
    String? id,
    required String homeId,
    required String actorId,
    required String kindKey,
    required String heldWith,
    required double amount,
    required String onDate,
    required SavingEntrySource source,
    String? subscriptionRef,
    String? dueOn,
    String? accountRef,
    String? goalRef,
    required SavingPutInBy putInBy,
    String? maturesOn,
    String? note,
    required DateTime nowUtc,
  }) async {
    final entryId = (id != null && id.trim().isNotEmpty)
        ? id.trim()
        : generateCoveUuid();
    final entry = LocalSavingEntry(
      id: entryId,
      homeId: homeId,
      kindKey: kindKey,
      heldWith: heldWith,
      amount: amount,
      onDate: onDate,
      source: source.wireValue,
      subscriptionRef: subscriptionRef,
      dueOn: dueOn,
      accountRef: accountRef,
      goalRef: goalRef,
      putInBy: putInBy.wireValue,
      maturesOn: maturesOn,
      note: note,
      createdAt: nowUtc,
      createdBy: actorId,
    );

    final entityKey = 'saving_entry:$entryId';
    await _emitSharedAndEnsureApplied(
      homeId: homeId,
      eventType: SavingEventTypes.entryUpserted,
      payload: SavingPayloadCodec.encodeEntry(
        entry: entry,
        updatedAtUtc: nowUtc,
        updatedBy: actorId,
      ),
      timestampUtc: nowUtc,
      actorId: actorId,
      entityKey: entityKey,
      verifyApplied: () async => (await db.getSavingEntryById(entryId)) != null,
    );

    return SavingMutationResult(
      id: entryId,
      onUndo: () => deleteSavingEntry(
        id: entryId,
        homeId: homeId,
        actorId: actorId,
        nowOverride: _monotonicTimestampAfter(nowUtc, entityKey: entityKey),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // D. SIPs: ADD, EDIT, STOP, DELETE & INSTALMENTS (`V3.6a` item 2)
  // ---------------------------------------------------------------------------

  /// Adds a new SIP (`LocalSubscriptions` with `isSavingsCommitment == true`
  /// and `kind == null` + `LocalSavingPlans` row).
  ///
  /// - Enforces the strict four-digit `folio` rule (`^\d{4}$` or `null`).
  /// - Rejects any `amount <= 0`.
  /// - Keeps `isPrivate == true` commitments strictly local (zero outbox events).
  Future<SavingMutationResult> addSip({
    String? subscriptionId,
    String? homeId,
    String? actorId,
    String? name,
    required String kindKey,
    String heldWith = '',
    required num amount,
    required int dueDay,
    SavingHowItGoesIn howItGoesIn = SavingHowItGoesIn.auto,
    String? accountRef,
    SavingPutInBy whoPutsIn = SavingPutInBy.both,
    required String startsOn,
    int? remindDaysBefore,
    String? goalRef,
    String fundName = '',
    String? folio,
    num? worthNow,
    bool isPrivate = false,
    DateTime? nowOverride,
  }) async {
    final cleanKindKey = _requireNonEmptyText(kindKey, 'kindKey');
    final cleanAmount = requirePositiveSavingAmount(amount, fieldName: 'amount');
    if (!isValidCommitmentDueDay(dueDay)) {
      throw ArgumentError.value(
        dueDay,
        'dueDay',
        'SIP dueDay must be between 1 and 31.',
      );
    }
    final cleanStartsOn = validateSavingDateKey(startsOn, fieldName: 'startsOn');
    final cleanFolio = sanitizeSavingFolioLast4(folio);
    final cleanWorthNow = worthNow != null
        ? requirePositiveSavingAmount(worthNow, fieldName: 'worthNow')
        : null;
    if (remindDaysBefore != null &&
        (remindDaysBefore < 0 || remindDaysBefore > 7)) {
      throw ArgumentError.value(
        remindDaysBefore,
        'remindDaysBefore',
        'remindDaysBefore must be between 0 and 7.',
      );
    }

    final resolvedHomeId = _requireHomeId(homeId);
    final resolvedActor = _actor(actorId);
    final now = nowOverride ?? clock.now();
    final nowUtc = now.toUtc();
    final subId = (subscriptionId != null && subscriptionId.trim().isNotEmpty)
        ? subscriptionId.trim()
        : generateCoveUuid();

    final cleanFundName = fundName.trim();
    final kindRows = await db.getSavingKinds(resolvedHomeId);
    final resolvedKind = resolveSavingKindForKey(cleanKindKey, kindRows);
    final rawSubName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : (cleanFundName.isNotEmpty
            ? (cleanFundName.contains('SIP')
                ? cleanFundName
                : '$cleanFundName SIP')
            : '${resolvedKind.name} SIP');

    final homeRow = await (db.select(db.localHomes)
          ..where((t) => t.id.equals(resolvedHomeId)))
        .getSingleOrNull();
    final currency = (homeRow != null && homeRow.currency.isNotEmpty)
        ? homeRow.currency
        : 'INR';

    final nextBilling = _computeNextSipBillingDate(
      dueDay: dueDay,
      startsOn: cleanStartsOn,
      nowLocal: now.toLocal(),
    );

    final subRow = LocalSubscription(
      id: subId,
      homeId: resolvedHomeId,
      name: rawSubName,
      amount: cleanAmount,
      currency: currency,
      billingCycle: 'monthly',
      nextBillingDate: nextBilling,
      category: 'SIP',
      isActive: true,
      isPrivate: isPrivate,
      createdBy: resolvedActor,
      createdAt: nowUtc,
      endDate: null,
      paidBy: await _sipPaidBy(
        whoPutsIn,
        homeId: resolvedHomeId,
        actorId: resolvedActor,
      ),
      financedThrough: _cleanOptionalText(heldWith),
      totalInstallments: null,
      paidInstallments: null,
      kind: null,
      loanType: null,
      lender: _cleanOptionalText(heldWith),
      dueDay: dueDay,
      markedHow: howItGoesIn.toCommitmentMarkedHow.wireValue,
      whoPays: whoPutsIn.wireValue,
      splitJson: null,
      remindDaysBefore: remindDaysBefore,
      firstEmiMonth: null,
      loanAmount: null,
      interestRate: null,
      interestKind: null,
      boughtFor: null,
      loanAccountLast4: null,
      orderNumber: null,
      lastCheckedAt: null,
      lastAmount: null,
      accountRef: _cleanOptionalText(accountRef),
      closedAt: null,
      closedHow: null,
    );

    // Guarantee `isSavingsCommitment(subRow)` is true so v18 & Bills/Loans
    // never misclassify it as a bill or subscription.
    final ensuredSub = isSavingsCommitment(subRow)
        ? subRow
        : subRow.copyWith(category: const Value<String?>('SIP'));

    final planRow = LocalSavingPlan(
      subscriptionId: subId,
      kindKey: cleanKindKey,
      heldWith: heldWith.trim(),
      goalRef: _cleanOptionalText(goalRef),
      howItGoesIn: howItGoesIn.wireValue,
      startsOn: cleanStartsOn,
      fundName: cleanFundName,
      folio: cleanFolio,
      whoPutsIn: whoPutsIn.wireValue,
    );

    if (isPrivate) {
      await db.transaction(() async {
        await db.into(db.localSubscriptions).insertOnConflictUpdate(ensuredSub);
        await db.into(db.localSavingPlans).insertOnConflictUpdate(planRow);
      });
    } else {
      final subKey = 'subscription:$subId';
      await _emitSharedAndEnsureApplied(
        homeId: resolvedHomeId,
        eventType: CommitmentEventTypes.subscriptionAdded,
        payload: SavingPayloadCodec.encodeSipSubscription(
          sub: ensuredSub,
          updatedAtUtc: nowUtc,
          updatedBy: resolvedActor,
        ),
        timestampUtc: nowUtc,
        actorId: resolvedActor,
        entityKey: subKey,
        verifyApplied: () async =>
            (await db.getSubscriptionById(subId)) != null,
      );

      final planKey = 'saving_plan:$subId';
      await _emitSharedAndEnsureApplied(
        homeId: resolvedHomeId,
        eventType: SavingEventTypes.planUpserted,
        payload: SavingPayloadCodec.encodePlan(
          plan: planRow,
          homeId: resolvedHomeId,
          updatedAtUtc: nowUtc,
          updatedBy: resolvedActor,
        ),
        timestampUtc: nowUtc,
        actorId: resolvedActor,
        entityKey: planKey,
        verifyApplied: () async =>
            (await db.getSavingPlanBySubscriptionId(subId)) != null,
      );
    }

    SavingTypedValuesResult? worthRes;
    if (cleanWorthNow != null && !isPrivate) {
      worthRes = await recordTypedValues(
        homeId: resolvedHomeId,
        actorId: resolvedActor,
        asOn: formatSavingDateKey(now.toLocal()),
        items: <TypedKindValueInput>[
          TypedKindValueInput(kindKey: cleanKindKey, worth: cleanWorthNow),
        ],
        nowOverride: nowUtc,
      );
    }

    return SavingMutationResult(
      id: subId,
      onUndo: () async {
        if (worthRes != null) {
          await worthRes.undo();
        }
        await _forceDeleteSip(
          subscriptionId: subId,
          homeId: resolvedHomeId,
          actorId: resolvedActor,
          isPrivate: isPrivate,
          floorUtc: nowUtc,
        );
      },
    );
  }

  /// Edits an existing SIP (`LocalSubscriptions` + `LocalSavingPlans`).
  ///
  /// When called on one of the three legacy savings commitments (`sav_1`,
  /// `sav_2`, `sav_3`) that had no `LocalSavingPlans` row yet, creates its
  /// `LocalSavingPlans` row (`V3.6a` item 1). Respects `existingSub.isPrivate`
  /// (`isPrivate == true` stays strictly local with zero outbox events).
  Future<SavingMutationResult> editSip({
    required String subscriptionId,
    String? homeId,
    String? actorId,
    String? name,
    String? kindKey,
    String? heldWith,
    num? amount,
    int? dueDay,
    SavingHowItGoesIn? howItGoesIn,
    String? accountRef,
    bool clearAccountRef = false,
    SavingPutInBy? whoPutsIn,
    String? startsOn,
    int? remindDaysBefore,
    bool clearRemindDaysBefore = false,
    String? goalRef,
    bool clearGoalRef = false,
    String? fundName,
    String? folio,
    bool clearFolio = false,
    DateTime? nowOverride,
  }) async {
    final existingSub = await db.getSubscriptionById(subscriptionId);
    if (existingSub == null) {
      throw StateError('SIP subscription $subscriptionId not found.');
    }
    if (CommitmentKind.tryFromWire(existingSub.kind) != null) {
      throw StateError(
        'Subscription $subscriptionId is a ${existingSub.kind}, not a SIP.',
      );
    }

    final existingPlan =
        await db.getSavingPlanBySubscriptionId(subscriptionId);
    final resolvedHomeId = _requireHomeId(homeId ?? existingSub.homeId);
    final resolvedActor = _actor(actorId);
    final now = nowOverride ?? clock.now();

    final resolvedKindKey = kindKey != null
        ? _requireNonEmptyText(kindKey, 'kindKey')
        : (existingPlan?.kindKey ?? '');
    if (resolvedKindKey.isEmpty) {
      throw ArgumentError.value(
        kindKey,
        'kindKey',
        'Editing an unconfigured SIP requires choosing a saving kind.',
      );
    }

    final nextAmount = amount != null
        ? requirePositiveSavingAmount(amount, fieldName: 'amount')
        : existingSub.amount;
    final nextDueDay = dueDay ??
        existingSub.dueDay ??
        existingSub.nextBillingDate.toLocal().day;
    if (!isValidCommitmentDueDay(nextDueDay)) {
      throw ArgumentError.value(
        dueDay,
        'dueDay',
        'SIP dueDay must be between 1 and 31.',
      );
    }

    final nextHow = howItGoesIn ??
        (existingPlan != null
            ? SavingHowItGoesIn.fromWire(existingPlan.howItGoesIn)
            : (existingSub.markedHow == CommitmentMarkedHow.auto.wireValue
                ? SavingHowItGoesIn.auto
                : SavingHowItGoesIn.byYou));
    final nextWho = whoPutsIn ??
        (existingPlan != null
            ? SavingPutInBy.fromWire(existingPlan.whoPutsIn)
            : SavingPutInBy.both);
    final nextStartsOn = startsOn != null
        ? validateSavingDateKey(startsOn, fieldName: 'startsOn')
        : (existingPlan?.startsOn ??
            formatSavingDateKey(existingSub.createdAt.toLocal()));
    final nextHeldWith =
        heldWith != null ? heldWith.trim() : (existingPlan?.heldWith ?? '');
    final nextFundName =
        fundName != null ? fundName.trim() : (existingPlan?.fundName ?? '');
    final nextFolio = clearFolio
        ? null
        : (folio != null
            ? sanitizeSavingFolioLast4(folio)
            : existingPlan?.folio);
    final nextGoalRef = clearGoalRef
        ? null
        : (goalRef != null
            ? _cleanOptionalText(goalRef)
            : existingPlan?.goalRef);
    final nextAccountRef = clearAccountRef
        ? null
        : (accountRef != null
            ? _cleanOptionalText(accountRef)
            : existingSub.accountRef);
    final nextRemind = clearRemindDaysBefore
        ? null
        : (remindDaysBefore ?? existingSub.remindDaysBefore);
    if (nextRemind != null && (nextRemind < 0 || nextRemind > 7)) {
      throw ArgumentError.value(
        remindDaysBefore,
        'remindDaysBefore',
        'remindDaysBefore must be between 0 and 7.',
      );
    }

    final nextSubName = name != null && name.trim().isNotEmpty
        ? name.trim()
        : existingSub.name;
    final nextBilling = _computeNextSipBillingDate(
      dueDay: nextDueDay,
      startsOn: nextStartsOn,
      nowLocal: now.toLocal(),
    );

    final planKey = 'saving_plan:$subscriptionId';
    final lwwTomb =
        await db.getTombstone(savingLwwMetaKey('plan', subscriptionId));
    final nowUtc = _monotonicTimestampAfter(
      lwwTomb?.deletedAt ?? existingSub.createdAt,
      nowOverride: now.toUtc(),
      entityKey: planKey,
    );

    final updatedSub = existingSub.copyWith(
      name: nextSubName,
      amount: nextAmount,
      nextBillingDate: nextBilling,
      category: Value<String?>(existingSub.category ?? 'SIP'),
      dueDay: Value<int?>(nextDueDay),
      markedHow: Value<String?>(nextHow.toCommitmentMarkedHow.wireValue),
      whoPays: Value<String?>(nextWho.wireValue),
      paidBy: whoPutsIn == null
          ? Value<String?>(existingSub.paidBy)
          : Value<String?>(
              await _sipPaidBy(
                nextWho,
                homeId: existingSub.homeId,
                actorId: resolvedActor,
              ),
            ),
      lender: Value<String?>(_cleanOptionalText(nextHeldWith)),
      financedThrough: Value<String?>(_cleanOptionalText(nextHeldWith)),
      remindDaysBefore: Value<int?>(nextRemind),
      accountRef: Value<String?>(nextAccountRef),
    );
    final ensuredSub = isSavingsCommitment(updatedSub)
        ? updatedSub
        : updatedSub.copyWith(category: const Value<String?>('SIP'));

    final updatedPlan = LocalSavingPlan(
      subscriptionId: subscriptionId,
      kindKey: resolvedKindKey,
      heldWith: nextHeldWith,
      goalRef: nextGoalRef,
      howItGoesIn: nextHow.wireValue,
      startsOn: nextStartsOn,
      fundName: nextFundName,
      folio: nextFolio,
      whoPutsIn: nextWho.wireValue,
    );

    if (existingSub.isPrivate) {
      await db.transaction(() async {
        await db.into(db.localSubscriptions).insertOnConflictUpdate(ensuredSub);
        await db.into(db.localSavingPlans).insertOnConflictUpdate(updatedPlan);
      });
    } else {
      await _emitSharedAndEnsureApplied(
        homeId: resolvedHomeId,
        eventType: CommitmentEventTypes.subscriptionUpdated,
        payload: SavingPayloadCodec.encodeSipSubscription(
          sub: ensuredSub,
          updatedAtUtc: nowUtc,
          updatedBy: resolvedActor,
          clearAccountRef: clearAccountRef && nextAccountRef == null,
        ),
        timestampUtc: nowUtc,
        actorId: resolvedActor,
        entityKey: 'subscription:$subscriptionId',
        verifyApplied: () async {
          final s = await db.getSubscriptionById(subscriptionId);
          return s != null &&
              savingAmountInPaise(s.amount) ==
                  savingAmountInPaise(nextAmount) &&
              s.dueDay == nextDueDay &&
              s.accountRef == nextAccountRef;
        },
      );

      await _emitSharedAndEnsureApplied(
        homeId: resolvedHomeId,
        eventType: SavingEventTypes.planUpserted,
        payload: SavingPayloadCodec.encodePlan(
          plan: updatedPlan,
          homeId: resolvedHomeId,
          updatedAtUtc: nowUtc,
          updatedBy: resolvedActor,
        ),
        timestampUtc: nowUtc,
        actorId: resolvedActor,
        entityKey: planKey,
        verifyApplied: () async {
          final p = await db.getSavingPlanBySubscriptionId(subscriptionId);
          return p != null &&
              p.kindKey == resolvedKindKey &&
              p.heldWith == nextHeldWith &&
              p.goalRef == nextGoalRef &&
              p.howItGoesIn == nextHow.wireValue &&
              p.startsOn == nextStartsOn &&
              p.fundName == nextFundName &&
              p.folio == nextFolio &&
              p.whoPutsIn == nextWho.wireValue;
        },
      );
    }

    return SavingMutationResult(
      id: subscriptionId,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc, entityKey: planKey);
        if (existingSub.isPrivate) {
          await db.transaction(() async {
            await db
                .into(db.localSubscriptions)
                .insertOnConflictUpdate(existingSub);
            if (existingPlan == null) {
              await (db.delete(db.localSavingPlans)
                    ..where((t) => t.subscriptionId.equals(subscriptionId)))
                  .go();
            } else {
              await db
                  .into(db.localSavingPlans)
                  .insertOnConflictUpdate(existingPlan);
            }
          });
          return;
        }

        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: CommitmentEventTypes.subscriptionUpdated,
          payload: SavingPayloadCodec.encodeSipSubscription(
            sub: existingSub,
            updatedAtUtc: undoNow,
            updatedBy: resolvedActor,
            clearAccountRef: existingSub.accountRef == null,
          ),
          timestampUtc: undoNow,
          actorId: resolvedActor,
          entityKey: 'subscription:$subscriptionId',
          verifyApplied: () async {
            final s = await db.getSubscriptionById(subscriptionId);
            return s != null &&
                savingAmountInPaise(s.amount) ==
                    savingAmountInPaise(existingSub.amount);
          },
        );

        if (existingPlan == null) {
          await _emitSharedAndEnsureApplied(
            homeId: resolvedHomeId,
            eventType: SavingEventTypes.planDeleted,
            payload: <String, dynamic>{
              'subscription_id': subscriptionId,
              'home_id': resolvedHomeId,
              'deleted_at': undoNow.toIso8601String(),
              'updated_by': resolvedActor,
            },
            timestampUtc: undoNow,
            actorId: resolvedActor,
            entityKey: planKey,
            verifyApplied: () async =>
                (await db.getSavingPlanBySubscriptionId(subscriptionId)) ==
                null,
          );
        } else {
          await _emitSharedAndEnsureApplied(
            homeId: resolvedHomeId,
            eventType: SavingEventTypes.planUpserted,
            payload: SavingPayloadCodec.encodePlan(
              plan: existingPlan,
              homeId: resolvedHomeId,
              updatedAtUtc: undoNow,
              updatedBy: resolvedActor,
            ),
            timestampUtc: undoNow,
            actorId: resolvedActor,
            entityKey: planKey,
            verifyApplied: () async =>
                (await db.getSavingPlanBySubscriptionId(subscriptionId))
                    ?.kindKey ==
                existingPlan.kindKey,
          );
        }
      },
    );
  }

  /// Stops a SIP (`isActive = false`, `closedAt = stoppedAtUtc`) while keeping
  /// its `LocalSavingPlans` row, `LocalCommitmentPayments`, and all historical
  /// `LocalSavingEntries` intact (`V3.6a` item 2: *"stopping keeps the history"*).
  Future<SavingMutationResult> stopSip({
    required String subscriptionId,
    String? homeId,
    String? actorId,
    DateTime? stoppedAtOverride,
    DateTime? nowOverride,
  }) async {
    final existingSub = await db.getSubscriptionById(subscriptionId);
    if (existingSub == null) {
      throw StateError('SIP subscription $subscriptionId not found.');
    }
    final resolvedHomeId = _requireHomeId(homeId ?? existingSub.homeId);
    final resolvedActor = _actor(actorId);
    final subKey = 'subscription:$subscriptionId';
    final nowUtc = _monotonicTimestampAfter(
      existingSub.closedAt ?? existingSub.createdAt,
      nowOverride: nowOverride,
      entityKey: subKey,
    );
    final closedAtUtc = (stoppedAtOverride ?? nowUtc).toUtc();

    final stoppedSub = existingSub.copyWith(
      isActive: false,
      closedAt: Value<DateTime?>(closedAtUtc),
    );

    if (existingSub.isPrivate) {
      await db.into(db.localSubscriptions).insertOnConflictUpdate(stoppedSub);
    } else {
      await _emitSharedAndEnsureApplied(
        homeId: resolvedHomeId,
        eventType: CommitmentEventTypes.subscriptionUpdated,
        payload: SavingPayloadCodec.encodeSipSubscription(
          sub: stoppedSub,
          updatedAtUtc: nowUtc,
          updatedBy: resolvedActor,
        ),
        timestampUtc: nowUtc,
        actorId: resolvedActor,
        entityKey: subKey,
        verifyApplied: () async {
          final s = await db.getSubscriptionById(subscriptionId);
          return s != null && !s.isActive && s.closedAt != null;
        },
      );
    }

    return SavingMutationResult(
      id: subscriptionId,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc, entityKey: subKey);
        if (existingSub.isPrivate) {
          await db
              .into(db.localSubscriptions)
              .insertOnConflictUpdate(existingSub);
          return;
        }
        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: CommitmentEventTypes.subscriptionUpdated,
          payload: SavingPayloadCodec.encodeSipSubscription(
            sub: existingSub,
            updatedAtUtc: undoNow,
            updatedBy: resolvedActor,
          ),
          timestampUtc: undoNow,
          actorId: resolvedActor,
          entityKey: subKey,
          verifyApplied: () async {
            final s = await db.getSubscriptionById(subscriptionId);
            return s != null &&
                s.isActive == existingSub.isActive &&
                s.closedAt == existingSub.closedAt;
          },
        );
      },
    );
  }

  /// Deletes a SIP **only** when zero put-in history depends on it (`V3.6a`
  /// items 2 & 6, `V3.6c` item 4). When the SIP already has put-in entries or
  /// paid commitment payments, refuses deletion and returns
  /// [SipDeleteOutcome.hasHistoryOfferStop] with [SipDeleteResult.stopInstead].
  ///
  /// With [keepPutIns] (`V3.10e`), a SIP that already has put-ins is deleted
  /// anyway: its plan and schedule go, while every `LocalSavingEntries` row it
  /// put in stays (kind, goal and amount untouched), so Savings, Saved so far
  /// and any goal it fed keep that money. Undo restores the SIP, its plan and
  /// its paid months.
  Future<SipDeleteResult> deleteSip({
    required String subscriptionId,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
    bool keepPutIns = false,
  }) async {
    final existingSub = await db.getSubscriptionById(subscriptionId);
    if (existingSub == null) {
      return SipDeleteResult(
        outcome: SipDeleteOutcome.notFound,
        subscriptionId: subscriptionId,
        onUndo: () async {},
      );
    }

    final existingPlan =
        await db.getSavingPlanBySubscriptionId(subscriptionId);
    final sipEntries = await (db.select(db.localSavingEntries)
          ..where((t) => t.subscriptionRef.equals(subscriptionId)))
        .get();
    final paidPayments = (await db.getCommitmentPayments(subscriptionId))
        .where((p) => p.state == CommitmentPaymentState.paid.wireValue)
        .toList(growable: false);

    final depCount = sipEntries.length + paidPayments.length;
    if (depCount > 0 && !keepPutIns) {
      return SipDeleteResult(
        outcome: SipDeleteOutcome.hasHistoryOfferStop,
        subscriptionId: subscriptionId,
        dependentEntryCount: depCount,
        onUndo: () async {},
        onStopInstead: ({DateTime? nowOverride}) => stopSip(
          subscriptionId: subscriptionId,
          homeId: homeId,
          actorId: actorId,
          nowOverride: nowOverride,
        ),
      );
    }

    final resolvedHomeId = _requireHomeId(homeId ?? existingSub.homeId);
    final resolvedActor = _actor(actorId);
    final allPayments = await db.getCommitmentPayments(subscriptionId);
    final deletedAtUtc = _monotonicTimestampAfter(
      existingSub.createdAt,
      nowOverride: nowOverride,
      entityKey: 'subscription:$subscriptionId',
    );

    await _forceDeleteSip(
      subscriptionId: subscriptionId,
      homeId: resolvedHomeId,
      actorId: resolvedActor,
      isPrivate: existingSub.isPrivate,
      exactDeletedAtUtc: deletedAtUtc,
    );

    return SipDeleteResult(
      outcome: SipDeleteOutcome.deleted,
      subscriptionId: subscriptionId,
      onUndo: () async {
        final subKey = 'subscription:$subscriptionId';
        final planKey = 'saving_plan:$subscriptionId';
        final undoNow = _monotonicTimestampAfter(deletedAtUtc, entityKey: subKey);
        if (existingSub.isPrivate) {
          await db.transaction(() async {
            await db.clearTombstone(subscriptionId);
            await db.clearTombstone(savingPlanTombstoneId(subscriptionId));
            await db
                .into(db.localSubscriptions)
                .insertOnConflictUpdate(existingSub);
            if (existingPlan != null) {
              await db
                  .into(db.localSavingPlans)
                  .insertOnConflictUpdate(existingPlan);
            }
            for (final p in allPayments) {
              await db
                  .into(db.localCommitmentPayments)
                  .insertOnConflictUpdate(p);
            }
          });
          return;
        }

        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: CommitmentEventTypes.subscriptionAdded,
          payload: SavingPayloadCodec.encodeSipSubscription(
            sub: existingSub,
            updatedAtUtc: undoNow,
            updatedBy: resolvedActor,
            restoredAfterDelete: true,
          ),
          timestampUtc: undoNow,
          actorId: resolvedActor,
          entityKey: subKey,
          verifyApplied: () async =>
              (await db.getSubscriptionById(subscriptionId)) != null,
        );

        if (existingPlan != null) {
          await _emitSharedAndEnsureApplied(
            homeId: resolvedHomeId,
            eventType: SavingEventTypes.planUpserted,
            payload: SavingPayloadCodec.encodePlan(
              plan: existingPlan,
              homeId: resolvedHomeId,
              updatedAtUtc: undoNow,
              updatedBy: resolvedActor,
              restoredAfterDelete: true,
            ),
            timestampUtc: undoNow,
            actorId: resolvedActor,
            entityKey: planKey,
            verifyApplied: () async =>
                (await db.getSavingPlanBySubscriptionId(subscriptionId)) !=
                null,
          );
        }

        for (final p in allPayments) {
          await _emitSharedAndEnsureApplied(
            homeId: resolvedHomeId,
            eventType: CommitmentEventTypes.paymentUpdated,
            payload: <String, dynamic>{
              'id': p.id,
              'subscription_id': subscriptionId,
              'due_on': p.dueOn,
              'state': p.state,
              'paid_on': p.paidOn,
              'amount': p.amount,
              'source': p.source,
              'marked_by': p.markedBy,
              'marked_at': undoNow.toIso8601String(),
            },
            timestampUtc: undoNow,
            actorId: resolvedActor,
            entityKey: 'sip_inst:$subscriptionId:${p.dueOn}',
            verifyApplied: () async =>
                (await db.getCommitmentPaymentByDueOn(
                  subscriptionId,
                  p.dueOn,
                )) !=
                null,
          );
        }
      },
    );
  }

  Future<void> _forceDeleteSip({
    required String subscriptionId,
    required String homeId,
    required String actorId,
    required bool isPrivate,
    DateTime? floorUtc,
    DateTime? exactDeletedAtUtc,
  }) async {
    final subKey = 'subscription:$subscriptionId';
    final planKey = 'saving_plan:$subscriptionId';
    final deletedAtUtc =
        exactDeletedAtUtc ?? _monotonicTimestampAfter(floorUtc, entityKey: subKey);

    if (isPrivate) {
      await db.transaction(() async {
        await db.recordTombstone(
          subscriptionId,
          'subscription',
          deletedAt: deletedAtUtc,
        );
        await db.recordTombstone(
          savingPlanTombstoneId(subscriptionId),
          'saving_plan',
          deletedAt: deletedAtUtc,
        );
        await (db.delete(db.localSavingPlans)
              ..where((t) => t.subscriptionId.equals(subscriptionId)))
            .go();
        await (db.delete(db.localCommitmentPayments)
              ..where((t) => t.subscriptionId.equals(subscriptionId)))
            .go();
        await (db.delete(db.localSubscriptions)
              ..where((t) => t.id.equals(subscriptionId)))
            .go();
      });
      return;
    }

    await _emitSharedAndEnsureApplied(
      homeId: homeId,
      eventType: SavingEventTypes.planDeleted,
      payload: <String, dynamic>{
        'subscription_id': subscriptionId,
        'home_id': homeId,
        'deleted_at': deletedAtUtc.toIso8601String(),
        'updated_by': actorId,
      },
      timestampUtc: deletedAtUtc,
      actorId: actorId,
      entityKey: planKey,
      verifyApplied: () async =>
          (await db.getSavingPlanBySubscriptionId(subscriptionId)) == null &&
          await db.isTombstoned(savingPlanTombstoneId(subscriptionId)),
    );

    await _emitSharedAndEnsureApplied(
      homeId: homeId,
      eventType: CommitmentEventTypes.subscriptionDeleted,
      payload: <String, dynamic>{
        'id': subscriptionId,
        'home_id': homeId,
        'deleted_at': deletedAtUtc.toIso8601String(),
        'updated_by': actorId,
      },
      timestampUtc: deletedAtUtc,
      actorId: actorId,
      entityKey: subKey,
      verifyApplied: () async =>
          (await db.getSubscriptionById(subscriptionId)) == null &&
          await db.isTombstoned(subscriptionId),
    );
  }

  /// Records a SIP instalment as **put in** (`V3.6a` item 2), including
  /// catching up a previously `'skipped'` or `'missed'` due date:
  /// - Validates `amount > 0` (defaults to `sub.amount`, paise-safe).
  /// - Upserts `LocalCommitmentPayments(subscriptionId, dueOn)` as `'paid'`.
  /// - Upserts the unique `LocalSavingEntries(subscriptionRef, dueOn)` row
  ///   (`source: 'sip'`), guaranteeing at most one SIP entry per `(subscriptionRef, dueOn)`.
  /// - Keeps `sub.isPrivate == true` strictly local (zero outbox events).
  Future<SavingMutationResult> recordSipInstalmentPutIn({
    required String subscriptionId,
    required String dueOn,
    String? paidOn,
    num? amount,
    SavingPutInBy? putInBy,
    CommitmentPaymentSource paymentSource = CommitmentPaymentSource.exact,
    String? note,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) async {
    final sub = await db.getSubscriptionById(subscriptionId);
    if (sub == null) {
      throw StateError('SIP subscription $subscriptionId not found.');
    }
    final cleanDueOn = validateSavingDateKey(dueOn, fieldName: 'dueOn');
    final now = nowOverride ?? clock.now();
    final cleanPaidOn = paidOn != null && paidOn.trim().isNotEmpty
        ? validateSavingDateKey(paidOn, fieldName: 'paidOn')
        : formatSavingDateKey(now.toLocal());
    final cleanAmount = requirePositiveSavingAmount(
      amount ?? sub.amount,
      fieldName: 'amount',
    );

    final resolvedHomeId = _requireHomeId(homeId ?? sub.homeId);
    final resolvedActor = _actor(actorId);
    final plan = await db.getSavingPlanBySubscriptionId(subscriptionId);
    final priorPayment =
        await db.getCommitmentPaymentByDueOn(subscriptionId, cleanDueOn);
    final priorEntry =
        await db.getSavingEntryBySipDueOn(subscriptionId, cleanDueOn);

    final entityKey = 'sip_inst:$subscriptionId:$cleanDueOn';
    final nowUtc = _monotonicTimestampAfter(
      priorPayment?.markedAt ?? priorEntry?.createdAt,
      nowOverride: now.toUtc(),
      entityKey: entityKey,
    );

    final resolvedPutInBy = putInBy ??
        (plan != null
            ? SavingPutInBy.fromWire(plan.whoPutsIn)
            : SavingPutInBy.both);
    final resolvedKindKey = plan?.kindKey ?? kUnsetSavingKindKey;
    final resolvedHeldWith = plan?.heldWith ?? (sub.lender ?? '');
    final resolvedGoalRef = plan?.goalRef;
    final entryId = priorEntry?.id ?? 'se_${subscriptionId}_$cleanDueOn';
    final paymentId = priorPayment?.id ?? 'cp_${subscriptionId}_$cleanDueOn';

    final entryRow = LocalSavingEntry(
      id: entryId,
      homeId: resolvedHomeId,
      kindKey: resolvedKindKey,
      heldWith: resolvedHeldWith,
      amount: cleanAmount,
      onDate: cleanPaidOn,
      source: SavingEntrySource.sip.wireValue,
      subscriptionRef: subscriptionId,
      dueOn: cleanDueOn,
      accountRef: sub.accountRef,
      goalRef: resolvedGoalRef,
      putInBy: resolvedPutInBy.wireValue,
      maturesOn: null,
      note: _cleanOptionalText(note) ?? priorEntry?.note,
      createdAt: priorEntry?.createdAt ?? nowUtc,
      createdBy: priorEntry?.createdBy ?? resolvedActor,
    );

    final paymentRow = LocalCommitmentPayment(
      id: paymentId,
      subscriptionId: subscriptionId,
      dueOn: cleanDueOn,
      state: CommitmentPaymentState.paid.wireValue,
      paidOn: cleanPaidOn,
      amount: cleanAmount,
      source: paymentSource.wireValue,
      markedBy: resolvedActor,
      markedAt: nowUtc,
    );

    if (sub.isPrivate) {
      await db.transaction(() async {
        await db.clearTombstone(
          commitmentPaymentTombstoneId(subscriptionId, cleanDueOn),
        );
        await db.clearTombstone(savingEntryTombstoneId(entryId));
        await db.clearTombstone(
          savingSipInstalmentEntryTombstoneId(subscriptionId, cleanDueOn),
        );
        await db
            .into(db.localCommitmentPayments)
            .insertOnConflictUpdate(paymentRow);
        await db.into(db.localSavingEntries).insertOnConflictUpdate(entryRow);
      });
    } else {
      await _emitSharedAndEnsureApplied(
        homeId: resolvedHomeId,
        eventType: CommitmentEventTypes.paymentUpdated,
        payload: <String, dynamic>{
          'id': paymentId,
          'subscription_id': subscriptionId,
          'due_on': cleanDueOn,
          'state': CommitmentPaymentState.paid.wireValue,
          'paid_on': cleanPaidOn,
          'amount': cleanAmount,
          'source': paymentSource.wireValue,
          'marked_by': resolvedActor,
          'marked_at': nowUtc.toIso8601String(),
        },
        timestampUtc: nowUtc,
        actorId: resolvedActor,
        entityKey: entityKey,
        verifyApplied: () async {
          final p =
              await db.getCommitmentPaymentByDueOn(subscriptionId, cleanDueOn);
          return p != null &&
              p.state == CommitmentPaymentState.paid.wireValue &&
              savingAmountInPaise(p.amount ?? 0) ==
                  savingAmountInPaise(cleanAmount);
        },
      );

      await _emitSharedAndEnsureApplied(
        homeId: resolvedHomeId,
        eventType: SavingEventTypes.entryUpserted,
        payload: SavingPayloadCodec.encodeEntry(
          entry: entryRow,
          updatedAtUtc: nowUtc,
          updatedBy: resolvedActor,
          restoredAfterDelete: true,
        ),
        timestampUtc: nowUtc,
        actorId: resolvedActor,
        entityKey: 'saving_entry:$entryId',
        verifyApplied: () async {
          final e =
              await db.getSavingEntryBySipDueOn(subscriptionId, cleanDueOn);
          return e != null &&
              savingAmountInPaise(e.amount) == savingAmountInPaise(cleanAmount);
        },
      );
    }

    return SavingMutationResult(
      id: entryId,
      onUndo: () => _restorePriorSipInstalmentState(
        sub: sub,
        dueOn: cleanDueOn,
        priorPayment: priorPayment,
        priorEntry: priorEntry,
        currentEntryId: entryId,
        homeId: resolvedHomeId,
        actorId: resolvedActor,
        floorUtc: nowUtc,
      ),
    );
  }

  /// Records a SIP instalment as **skipped** (`LocalCommitmentPayments.state == 'skipped'`,
  /// removing any `'sip'` entry for `(subscriptionId, dueOn)` and never
  /// inventing a put-in, `V3.6a` item 2).
  Future<SavingMutationResult> recordSipInstalmentSkipped({
    required String subscriptionId,
    required String dueOn,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) =>
      _recordNonPutInSipInstalmentState(
        subscriptionId: subscriptionId,
        dueOn: dueOn,
        targetState: CommitmentPaymentState.skipped,
        homeId: homeId,
        actorId: actorId,
        nowOverride: nowOverride,
      );

  /// Records a SIP instalment as **missed** (`LocalCommitmentPayments.state == 'missed'`,
  /// removing any `'sip'` entry for `(subscriptionId, dueOn)`).
  Future<SavingMutationResult> recordSipInstalmentMissed({
    required String subscriptionId,
    required String dueOn,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) =>
      _recordNonPutInSipInstalmentState(
        subscriptionId: subscriptionId,
        dueOn: dueOn,
        targetState: CommitmentPaymentState.missed,
        homeId: homeId,
        actorId: actorId,
        nowOverride: nowOverride,
      );

  Future<SavingMutationResult> _recordNonPutInSipInstalmentState({
    required String subscriptionId,
    required String dueOn,
    required CommitmentPaymentState targetState,
    String? homeId,
    String? actorId,
    DateTime? nowOverride,
  }) async {
    final sub = await db.getSubscriptionById(subscriptionId);
    if (sub == null) {
      throw StateError('SIP subscription $subscriptionId not found.');
    }
    final cleanDueOn = validateSavingDateKey(dueOn, fieldName: 'dueOn');
    final resolvedHomeId = _requireHomeId(homeId ?? sub.homeId);
    final resolvedActor = _actor(actorId);
    final priorPayment =
        await db.getCommitmentPaymentByDueOn(subscriptionId, cleanDueOn);
    final priorEntry =
        await db.getSavingEntryBySipDueOn(subscriptionId, cleanDueOn);

    final entityKey = 'sip_inst:$subscriptionId:$cleanDueOn';
    final nowUtc = _monotonicTimestampAfter(
      priorPayment?.markedAt ?? priorEntry?.createdAt,
      nowOverride: nowOverride?.toUtc(),
      entityKey: entityKey,
    );
    final paymentId = priorPayment?.id ?? 'cp_${subscriptionId}_$cleanDueOn';

    final paymentRow = LocalCommitmentPayment(
      id: paymentId,
      subscriptionId: subscriptionId,
      dueOn: cleanDueOn,
      state: targetState.wireValue,
      paidOn: null,
      amount: null,
      source: CommitmentPaymentSource.exact.wireValue,
      markedBy: resolvedActor,
      markedAt: nowUtc,
    );

    if (sub.isPrivate) {
      await db.transaction(() async {
        await db.clearTombstone(
          commitmentPaymentTombstoneId(subscriptionId, cleanDueOn),
        );
        await db
            .into(db.localCommitmentPayments)
            .insertOnConflictUpdate(paymentRow);
        if (priorEntry != null) {
          await db.recordTombstone(
            savingEntryTombstoneId(priorEntry.id),
            'saving_entry',
            deletedAt: nowUtc,
          );
          await db.recordTombstone(
            savingSipInstalmentEntryTombstoneId(subscriptionId, cleanDueOn),
            'saving_entry_sip',
            deletedAt: nowUtc,
          );
          await (db.delete(db.localSavingEntries)
                ..where((t) => t.id.equals(priorEntry.id)))
              .go();
        }
      });
    } else {
      await _emitSharedAndEnsureApplied(
        homeId: resolvedHomeId,
        eventType: CommitmentEventTypes.paymentUpdated,
        payload: <String, dynamic>{
          'id': paymentId,
          'subscription_id': subscriptionId,
          'due_on': cleanDueOn,
          'state': targetState.wireValue,
          'paid_on': null,
          'amount': null,
          'source': CommitmentPaymentSource.exact.wireValue,
          'marked_by': resolvedActor,
          'marked_at': nowUtc.toIso8601String(),
        },
        timestampUtc: nowUtc,
        actorId: resolvedActor,
        entityKey: entityKey,
        verifyApplied: () async {
          final p =
              await db.getCommitmentPaymentByDueOn(subscriptionId, cleanDueOn);
          return p != null && p.state == targetState.wireValue;
        },
      );

      if (priorEntry != null) {
        await _emitSharedAndEnsureApplied(
          homeId: resolvedHomeId,
          eventType: SavingEventTypes.entryDeleted,
          payload: <String, dynamic>{
            'id': priorEntry.id,
            'home_id': resolvedHomeId,
            'subscription_ref': subscriptionId,
            'due_on': cleanDueOn,
            'deleted_at': nowUtc.toIso8601String(),
            'updated_by': resolvedActor,
          },
          timestampUtc: nowUtc,
          actorId: resolvedActor,
          entityKey: 'saving_entry:${priorEntry.id}',
          verifyApplied: () async =>
              (await db.getSavingEntryBySipDueOn(subscriptionId, cleanDueOn)) ==
              null,
        );
      }
    }

    return SavingMutationResult(
      id: paymentId,
      onUndo: () => _restorePriorSipInstalmentState(
        sub: sub,
        dueOn: cleanDueOn,
        priorPayment: priorPayment,
        priorEntry: priorEntry,
        currentEntryId: priorEntry?.id,
        homeId: resolvedHomeId,
        actorId: resolvedActor,
        floorUtc: nowUtc,
      ),
    );
  }

  Future<void> _restorePriorSipInstalmentState({
    required LocalSubscription sub,
    required String dueOn,
    required LocalCommitmentPayment? priorPayment,
    required LocalSavingEntry? priorEntry,
    required String? currentEntryId,
    required String homeId,
    required String actorId,
    required DateTime floorUtc,
  }) async {
    final entityKey = 'sip_inst:${sub.id}:$dueOn';
    final undoNow = _monotonicTimestampAfter(floorUtc, entityKey: entityKey);

    if (sub.isPrivate) {
      await db.transaction(() async {
        if (priorPayment == null) {
          await db.recordTombstone(
            commitmentPaymentTombstoneId(sub.id, dueOn),
            'commitment_payment',
            deletedAt: undoNow,
          );
          await (db.delete(db.localCommitmentPayments)
                ..where(
                  (t) =>
                      t.subscriptionId.equals(sub.id) & t.dueOn.equals(dueOn),
                ))
              .go();
        } else {
          await db.clearTombstone(commitmentPaymentTombstoneId(sub.id, dueOn));
          await db.into(db.localCommitmentPayments).insertOnConflictUpdate(
                priorPayment.copyWith(markedAt: undoNow),
              );
        }

        if (priorEntry == null) {
          if (currentEntryId != null) {
            await db.recordTombstone(
              savingEntryTombstoneId(currentEntryId),
              'saving_entry',
              deletedAt: undoNow,
            );
          }
          await db.recordTombstone(
            savingSipInstalmentEntryTombstoneId(sub.id, dueOn),
            'saving_entry_sip',
            deletedAt: undoNow,
          );
          await (db.delete(db.localSavingEntries)
                ..where(
                  (t) =>
                      t.subscriptionRef.equals(sub.id) & t.dueOn.equals(dueOn),
                ))
              .go();
        } else {
          await db.clearTombstone(savingEntryTombstoneId(priorEntry.id));
          await db.clearTombstone(
            savingSipInstalmentEntryTombstoneId(sub.id, dueOn),
          );
          await db
              .into(db.localSavingEntries)
              .insertOnConflictUpdate(priorEntry);
        }
      });
      return;
    }

    if (priorPayment == null) {
      await _emitSharedAndEnsureApplied(
        homeId: homeId,
        eventType: CommitmentEventTypes.paymentDeleted,
        payload: <String, dynamic>{
          'subscription_id': sub.id,
          'due_on': dueOn,
          'deleted_at': undoNow.toIso8601String(),
          'marked_by': actorId,
        },
        timestampUtc: undoNow,
        actorId: actorId,
        entityKey: entityKey,
        verifyApplied: () async =>
            (await db.getCommitmentPaymentByDueOn(sub.id, dueOn)) == null,
      );
    } else {
      await _emitSharedAndEnsureApplied(
        homeId: homeId,
        eventType: CommitmentEventTypes.paymentUpdated,
        payload: <String, dynamic>{
          'id': priorPayment.id,
          'subscription_id': sub.id,
          'due_on': dueOn,
          'state': priorPayment.state,
          'paid_on': priorPayment.paidOn,
          'amount': priorPayment.amount,
          'source': priorPayment.source,
          'marked_by': priorPayment.markedBy ?? actorId,
          'marked_at': undoNow.toIso8601String(),
        },
        timestampUtc: undoNow,
        actorId: actorId,
        entityKey: entityKey,
        verifyApplied: () async =>
            (await db.getCommitmentPaymentByDueOn(sub.id, dueOn))?.state ==
            priorPayment.state,
      );
    }

    if (priorEntry == null) {
      final targetEntryId = currentEntryId ??
          (await db.getSavingEntryBySipDueOn(sub.id, dueOn))?.id;
      if (targetEntryId != null) {
        await _emitSharedAndEnsureApplied(
          homeId: homeId,
          eventType: SavingEventTypes.entryDeleted,
          payload: <String, dynamic>{
            'id': targetEntryId,
            'home_id': homeId,
            'subscription_ref': sub.id,
            'due_on': dueOn,
            'deleted_at': undoNow.toIso8601String(),
            'updated_by': actorId,
          },
          timestampUtc: undoNow,
          actorId: actorId,
          entityKey: 'saving_entry:$targetEntryId',
          verifyApplied: () async =>
              (await db.getSavingEntryBySipDueOn(sub.id, dueOn)) == null,
        );
      }
    } else {
      await _emitSharedAndEnsureApplied(
        homeId: homeId,
        eventType: SavingEventTypes.entryUpserted,
        payload: SavingPayloadCodec.encodeEntry(
          entry: priorEntry,
          updatedAtUtc: undoNow,
          updatedBy: actorId,
          restoredAfterDelete: true,
        ),
        timestampUtc: undoNow,
        actorId: actorId,
        entityKey: 'saving_entry:${priorEntry.id}',
        verifyApplied: () async =>
            (await db.getSavingEntryBySipDueOn(sub.id, dueOn)) != null,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // E. TYPED WORTH SNAPSHOTS FOR SEVERAL KINDS IN ONE WRITE (`V3.6a` item 2)
  // ---------------------------------------------------------------------------

  /// Records typed worth snapshots across one or more saving kinds in a single
  /// atomic write and outbox event (`saving_values_updated`, `V3.6a` item 2).
  ///
  /// Rejects empty lists and rejects any `worth <= 0` before touching SQLite.
  Future<SavingTypedValuesResult> recordTypedValues({
    String? homeId,
    String? actorId,
    required String asOn,
    required List<TypedKindValueInput> items,
    DateTime? nowOverride,
  }) async {
    if (items.isEmpty) {
      throw ArgumentError.value(
        items,
        'items',
        'recordTypedValues requires at least one kind value.',
      );
    }
    final cleanAsOn = validateSavingDateKey(asOn, fieldName: 'asOn');
    final resolvedHomeId = _requireHomeId(homeId);
    final resolvedActor = _actor(actorId);
    final nowUtc = (nowOverride ?? clock.now()).toUtc();

    final seenKinds = <String>{};
    final rows = <LocalSavingValue>[];
    for (final item in items) {
      final cleanKindKey = _requireNonEmptyText(item.kindKey, 'kindKey');
      if (!seenKinds.add(cleanKindKey)) {
        throw ArgumentError.value(
          item.kindKey,
          'kindKey',
          'Duplicate kindKey "$cleanKindKey" in recordTypedValues.',
        );
      }
      final cleanWorth =
          requirePositiveSavingAmount(item.worth, fieldName: 'worth');
      final valId = (item.id != null && item.id!.trim().isNotEmpty)
          ? item.id!.trim()
          : generateCoveUuid();
      rows.add(
        LocalSavingValue(
          id: valId,
          homeId: resolvedHomeId,
          kindKey: cleanKindKey,
          worth: cleanWorth,
          asOn: cleanAsOn,
          createdAt: nowUtc,
          createdBy: resolvedActor,
        ),
      );
    }

    final batchKey = 'saving_values:$resolvedHomeId:$cleanAsOn';
    await _emitSharedAndEnsureApplied(
      homeId: resolvedHomeId,
      eventType: SavingEventTypes.valuesUpdated,
      payload: <String, dynamic>{
        'home_id': resolvedHomeId,
        'as_on': cleanAsOn,
        'updated_at': nowUtc.toIso8601String(),
        'updated_by': resolvedActor,
        'values': <Map<String, dynamic>>[
          for (final r in rows)
            SavingPayloadCodec.encodeValue(
              value: r,
              updatedAtUtc: nowUtc,
              updatedBy: resolvedActor,
            ),
        ],
      },
      timestampUtc: nowUtc,
      actorId: resolvedActor,
      entityKey: batchKey,
      verifyApplied: () async {
        for (final r in rows) {
          if ((await db.getSavingValueById(r.id)) == null) return false;
        }
        return true;
      },
    );

    return SavingTypedValuesResult(
      valueIds: rows.map((r) => r.id),
      asOn: cleanAsOn,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc, entityKey: batchKey);
        for (final r in rows) {
          await _emitSharedAndEnsureApplied(
            homeId: resolvedHomeId,
            eventType: SavingEventTypes.valueDeleted,
            payload: <String, dynamic>{
              'id': r.id,
              'home_id': resolvedHomeId,
              'deleted_at': undoNow.toIso8601String(),
              'updated_by': resolvedActor,
            },
            timestampUtc: undoNow,
            actorId: resolvedActor,
            entityKey: 'saving_value:${r.id}',
            verifyApplied: () async =>
                (await db.getSavingValueById(r.id)) == null &&
                await db.isTombstoned(savingValueTombstoneId(r.id)),
          );
        }
      },
    );
  }

  // ---------------------------------------------------------------------------
  // F. BRING IN WHAT YOU HAVE (`V3.6a` item 2)
  // ---------------------------------------------------------------------------

  /// Records `"Bring in what you have"` (`V3.6a` item 2):
  /// - Validates every `putInAmount > 0` and every `worthToday > 0` (or
  ///   `ratePct > 0` on rate-based kinds).
  /// - Writes one `LocalSavingEntries` (`source == 'bring_in'`) per item and
  ///   one `LocalSavingValues` (`worth: worthToday`, `asOn: onDate`) per
  ///   typed-worth item (plus `LocalSavingKinds` rate rows when `ratePct` is
  ///   supplied) in a single `saving_bring_in_recorded` event.
  /// - Single-step `undo()` removes every entry, value snapshot, and rate
  ///   override written by this run.
  Future<BringInHoldingsResult> bringInHoldings({
    String? homeId,
    String? actorId,
    required String onDate,
    required List<BringInKindInput> items,
    DateTime? nowOverride,
  }) async {
    if (items.isEmpty) {
      throw ArgumentError.value(
        items,
        'items',
        'bringInHoldings requires at least one kind.',
      );
    }
    final cleanOnDate = validateSavingDateKey(onDate, fieldName: 'onDate');
    final resolvedHomeId = _requireHomeId(homeId);
    final resolvedActor = _actor(actorId);
    final nowUtc = (nowOverride ?? clock.now()).toUtc();
    final existingKindRows = await db.getSavingKinds(resolvedHomeId);

    final entriesToWrite = <LocalSavingEntry>[];
    final valuesToWrite = <LocalSavingValue>[];
    final kindsToWrite = <LocalSavingKind>[];
    final priorKindsByKey = <String, LocalSavingKind?>{};
    // One value snapshot per kind (`V3.6g` item 3): several entries for the
    // same kind ("Add funds one by one") share it, in first-seen order.
    final worthPaiseByKind = <String, int>{};

    for (final item in items) {
      final cleanKindKey = _requireNonEmptyText(item.kindKey, 'kindKey');
      final cleanPutIn = requirePositiveSavingAmount(
        item.putInAmount,
        fieldName: 'putInAmount',
      );
      final cleanMaturesOn =
          item.maturesOn != null && item.maturesOn!.trim().isNotEmpty
              ? validateSavingDateKey(item.maturesOn!, fieldName: 'maturesOn')
              : null;

      final resolvedKind =
          resolveSavingKindForKey(cleanKindKey, existingKindRows);
      final cleanRate = sanitizeSavingRatePct(item.ratePct);
      final isRateKind = resolvedKind.isRateBased || cleanRate != null;

      double? cleanWorth;
      if (item.worthToday != null) {
        cleanWorth = requirePositiveSavingAmount(
          item.worthToday,
          fieldName: 'worthToday',
        );
      } else if (!isRateKind) {
        throw ArgumentError.value(
          item.worthToday,
          'worthToday',
          'Non-rate kind "$cleanKindKey" requires a positive worthToday.',
        );
      }

      if (cleanRate != null && !priorKindsByKey.containsKey(cleanKindKey)) {
        final existingKind = existingKindRows
            .where((k) => k.key == cleanKindKey)
            .firstOrNull;
        priorKindsByKey[cleanKindKey] = existingKind;
        final builtIn = BuiltInSavingKind.tryFromKey(cleanKindKey);
        kindsToWrite.add(
          LocalSavingKind(
            id: existingKind?.id ??
                builtInSavingKindRowId(resolvedHomeId, cleanKindKey),
            homeId: resolvedHomeId,
            key: cleanKindKey,
            name: builtIn?.defaultName ??
                existingKind?.name ??
                resolvedKind.name,
            ratePct: cleanRate,
            createdAt: existingKind?.createdAt ?? nowUtc,
            createdBy: existingKind?.createdBy ?? resolvedActor,
            archivedAt: null,
          ),
        );
      }

      entriesToWrite.add(
        LocalSavingEntry(
          id: generateCoveUuid(),
          homeId: resolvedHomeId,
          kindKey: cleanKindKey,
          heldWith: item.heldWith.trim(),
          amount: cleanPutIn,
          onDate: cleanOnDate,
          source: SavingEntrySource.bringIn.wireValue,
          subscriptionRef: null,
          dueOn: null,
          accountRef: null,
          goalRef: _cleanOptionalText(item.goalRef),
          putInBy: item.putInBy.wireValue,
          maturesOn: cleanMaturesOn,
          note: _cleanOptionalText(item.note),
          createdAt: nowUtc,
          createdBy: resolvedActor,
        ),
      );

      if (cleanWorth != null) {
        worthPaiseByKind[cleanKindKey] =
            (worthPaiseByKind[cleanKindKey] ?? 0) +
                savingAmountInPaise(cleanWorth);
      }
    }

    if (worthPaiseByKind.isNotEmpty) {
      // A kind that already has money keeps it (`V3.6g` item 4, "Add to
      // what's there?"): the new snapshot is its worth on [onDate] plus what
      // this run brings in, so nothing already there is replaced.
      final existingHoldings = computeHoldingsByKind(
        kindRows: existingKindRows,
        entries: await db.getSavingEntries(resolvedHomeId),
        values: await db.getSavingValues(resolvedHomeId),
        sips: const <ResolvedSavingSip>[],
        now: parseCommitmentDateKey(cleanOnDate),
      );
      final existingWorthByKind = <String, int>{
        for (final h in existingHoldings) h.kindKey: h.worthNowPaise,
      };
      worthPaiseByKind.forEach((kindKey, paise) {
        valuesToWrite.add(
          LocalSavingValue(
            id: generateCoveUuid(),
            homeId: resolvedHomeId,
            kindKey: kindKey,
            worth: paiseToSavingRupees(
              paise + (existingWorthByKind[kindKey] ?? 0),
            ),
            asOn: cleanOnDate,
            createdAt: nowUtc,
            createdBy: resolvedActor,
          ),
        );
      });
    }

    final batchKey = 'saving_bring_in:$resolvedHomeId:$cleanOnDate';
    await _emitSharedAndEnsureApplied(
      homeId: resolvedHomeId,
      eventType: SavingEventTypes.bringInRecorded,
      payload: <String, dynamic>{
        'home_id': resolvedHomeId,
        'on_date': cleanOnDate,
        'updated_at': nowUtc.toIso8601String(),
        'updated_by': resolvedActor,
        'entries': <Map<String, dynamic>>[
          for (final e in entriesToWrite)
            SavingPayloadCodec.encodeEntry(
              entry: e,
              updatedAtUtc: nowUtc,
              updatedBy: resolvedActor,
            ),
        ],
        'values': <Map<String, dynamic>>[
          for (final v in valuesToWrite)
            SavingPayloadCodec.encodeValue(
              value: v,
              updatedAtUtc: nowUtc,
              updatedBy: resolvedActor,
            ),
        ],
        if (kindsToWrite.isNotEmpty)
          'kinds': <Map<String, dynamic>>[
            for (final k in kindsToWrite)
              SavingPayloadCodec.encodeKind(
                row: k,
                updatedAtUtc: nowUtc,
                updatedBy: resolvedActor,
              ),
          ],
      },
      timestampUtc: nowUtc,
      actorId: resolvedActor,
      entityKey: batchKey,
      verifyApplied: () async {
        for (final e in entriesToWrite) {
          if ((await db.getSavingEntryById(e.id)) == null) return false;
        }
        for (final v in valuesToWrite) {
          if ((await db.getSavingValueById(v.id)) == null) return false;
        }
        return true;
      },
    );

    return BringInHoldingsResult(
      entryIds: entriesToWrite.map((e) => e.id),
      valueIds: valuesToWrite.map((v) => v.id),
      updatedKindIds: kindsToWrite.map((k) => k.id),
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc, entityKey: batchKey);
        for (final e in entriesToWrite) {
          await deleteSavingEntry(
            id: e.id,
            homeId: resolvedHomeId,
            actorId: resolvedActor,
            nowOverride: undoNow,
          );
        }
        for (final v in valuesToWrite) {
          await _emitSharedAndEnsureApplied(
            homeId: resolvedHomeId,
            eventType: SavingEventTypes.valueDeleted,
            payload: <String, dynamic>{
              'id': v.id,
              'home_id': resolvedHomeId,
              'deleted_at': undoNow.toIso8601String(),
              'updated_by': resolvedActor,
            },
            timestampUtc: undoNow,
            actorId: resolvedActor,
            entityKey: 'saving_value:${v.id}',
            verifyApplied: () async =>
                (await db.getSavingValueById(v.id)) == null,
          );
        }
        for (final entry in priorKindsByKey.entries) {
          final prior = entry.value;
          if (prior != null) {
            await _emitSharedAndEnsureApplied(
              homeId: resolvedHomeId,
              eventType: SavingEventTypes.kindUpserted,
              payload: SavingPayloadCodec.encodeKind(
                row: prior,
                updatedAtUtc: undoNow,
                updatedBy: resolvedActor,
              ),
              timestampUtc: undoNow,
              actorId: resolvedActor,
              entityKey: 'saving_kind:$resolvedHomeId:${entry.key}',
              verifyApplied: () async =>
                  (await db.getSavingKindByKey(resolvedHomeId, entry.key))
                      ?.ratePct ==
                  prior.ratePct,
            );
          }
        }
      },
    );
  }
}
