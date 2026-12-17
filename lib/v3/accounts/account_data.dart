import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/uuid_generator.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/expenses/expense_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../income/income_data.dart';
import 'account_maths.dart';

/// Outbox & relay event type tags for `LocalAccounts` and
/// `LocalStatementChecks` (`V3.5a` item 4, Drift schema v18).
///
/// Older schema v17 builds ignore these event types cleanly via
/// `LocalStateStoreImpl`'s `default: break;` and continue showing and marking
/// bills, loans, and spends without crashing.
abstract final class AccountEventTypes {
  static const String accountAdded = 'account_added';
  static const String accountUpdated = 'account_updated';
  static const String accountStopped = 'account_stopped';
  static const String accountDeleted = 'account_deleted';
  static const String statementChecked = 'statement_checked';
  static const String statementCheckDeleted = 'statement_check_deleted';

  static const List<String> all = <String>[
    accountAdded,
    accountUpdated,
    accountStopped,
    accountDeleted,
    statementChecked,
    statementCheckDeleted,
  ];
}

// =============================================================================
// TOMBSTONE KEYS & SECOND-GRANULARITY LWW COMPARATORS (`V3.5a` item 4)
// =============================================================================

/// Composite tombstone key for a deleted [LocalAccount] in
/// [LocalDeletedTombstones].
String accountTombstoneId(String accountId) => 'account:$accountId';

/// Composite tombstone key for a deleted/undone [LocalStatementCheck] in
/// [LocalDeletedTombstones] (`UNIQUE(account_id, statement_on)`).
String statementCheckTombstoneId(String accountId, String statementOn) =>
    'statement_check:${accountId}_$statementOn';

int _accountEpochSeconds(DateTime dt) =>
    dt.toUtc().millisecondsSinceEpoch ~/ 1000;

/// Deterministic Last-Write-Wins comparator for [LocalAccounts] rows (truncated
/// to whole seconds to match Drift SQLite `DateTime` storage). Ties break by
/// lexicographic `updatedBy` (`>=` makes identical-event replay idempotent).
bool shouldIncomingAccountWin({
  required DateTime? existingUpdatedAt,
  required String? existingUpdatedBy,
  required DateTime incomingUpdatedAt,
  required String incomingUpdatedBy,
}) {
  if (existingUpdatedAt == null) return true;
  final inSec = _accountEpochSeconds(incomingUpdatedAt);
  final exSec = _accountEpochSeconds(existingUpdatedAt);
  if (inSec != exSec) {
    return inSec > exSec;
  }
  return incomingUpdatedBy.compareTo(existingUpdatedBy ?? '') >= 0;
}

/// Returns `true` when an incoming account upsert at [incomingUpdatedAt] is
/// older than or at the same second as [tombstoneDeletedAt] (`<=`), preventing
/// stale out-of-order creates/edits from resurrecting a deleted account.
bool isAccountBlockedByTombstone({
  required DateTime tombstoneDeletedAt,
  required DateTime incomingUpdatedAt,
}) =>
    _accountEpochSeconds(incomingUpdatedAt) <=
    _accountEpochSeconds(tombstoneDeletedAt);

/// Returns `true` when an incoming `account_deleted` event at
/// [incomingDeletedAt] is at or after [existingUpdatedAt].
bool shouldAccountDeleteApply({
  required DateTime? existingUpdatedAt,
  required DateTime incomingDeletedAt,
}) {
  if (existingUpdatedAt == null) return true;
  return _accountEpochSeconds(incomingDeletedAt) >=
      _accountEpochSeconds(existingUpdatedAt);
}

/// Deterministic Last-Write-Wins comparator for [LocalStatementChecks] rows
/// (`UNIQUE(account_id, statement_on)`).
bool shouldIncomingStatementCheckWin({
  required DateTime? existingCheckedAt,
  required String? existingCheckedBy,
  required DateTime incomingCheckedAt,
  required String incomingCheckedBy,
}) {
  if (existingCheckedAt == null) return true;
  final inSec = _accountEpochSeconds(incomingCheckedAt);
  final exSec = _accountEpochSeconds(existingCheckedAt);
  if (inSec != exSec) {
    return inSec > exSec;
  }
  return incomingCheckedBy.compareTo(existingCheckedBy ?? '') >= 0;
}

/// Returns `true` when an incoming statement check at [incomingCheckedAt] is
/// blocked by a newer or same-second deletion tombstone.
bool isStatementCheckBlockedByTombstone({
  required DateTime tombstoneDeletedAt,
  required DateTime incomingCheckedAt,
}) =>
    _accountEpochSeconds(incomingCheckedAt) <=
    _accountEpochSeconds(tombstoneDeletedAt);

/// Returns `true` when an incoming `statement_check_deleted` event at
/// [incomingDeletedAt] should delete the existing check row.
bool shouldStatementCheckDeleteApply({
  required DateTime? existingCheckedAt,
  required DateTime incomingDeletedAt,
}) {
  if (existingCheckedAt == null) return true;
  return _accountEpochSeconds(incomingDeletedAt) >=
      _accountEpochSeconds(existingCheckedAt);
}

// =============================================================================
// MUTATION RESULT TYPES (`V3.5a` item 3)
// =============================================================================

/// Result of adding, editing, stopping, or resuming an account (`V3.5a` item 3).
@immutable
class AccountMutationResult {
  final String accountId;

  /// Optional non-mutating offer (`"Link N EMIs to <card>?"`) returned when a
  /// newly added card matches unlinked card EMIs (`V3.5a` item 3). Never links
  /// automatically; callers invoke [AccountsController.acceptEmiLinkOffer] only
  /// when the user confirms.
  final CardEmiLinkOffer? emiLinkOffer;

  final Future<void> Function() onUndo;

  const AccountMutationResult({
    required this.accountId,
    this.emiLinkOffer,
    required this.onUndo,
  });

  Future<void> undo() => onUndo();
}

/// Outcome of [AccountsController.deleteAccount] (`V3.5a` item 3:
/// *"delete (only when nothing links to it, otherwise offer stop tracking)"*).
enum AccountDeleteOutcome {
  deleted,
  offeredStopTracking,
  notFound,
}

/// Result returned by [AccountsController.deleteAccount].
@immutable
class AccountDeleteResult {
  final AccountDeleteOutcome outcome;
  final String accountId;
  final AccountLinkCounts linkCounts;
  final Future<void> Function() onUndo;
  final Future<AccountMutationResult> Function({DateTime? nowOverride})?
      onStopTrackingInstead;

  const AccountDeleteResult({
    required this.outcome,
    required this.accountId,
    required this.linkCounts,
    required this.onUndo,
    this.onStopTrackingInstead,
  });

  bool get didDelete => outcome == AccountDeleteOutcome.deleted;
  bool get shouldOfferStopTracking =>
      outcome == AccountDeleteOutcome.offeredStopTracking;

  Future<void> undo() => onUndo();

  /// Convenience action when [shouldOfferStopTracking] is `true` and the user
  /// chooses `"Stop tracking"` instead of deleting.
  Future<AccountMutationResult> stopTrackingInstead({DateTime? nowOverride}) {
    final fn = onStopTrackingInstead;
    if (fn == null) {
      throw StateError(
        'stopTrackingInstead is only available when outcome == offeredStopTracking.',
      );
    }
    return fn(nowOverride: nowOverride);
  }
}

/// Result of linking or unlinking an account on a spend, bill, loan, or income.
@immutable
class AccountLinkMutationResult {
  final String recordId;
  final String? accountId;
  final Future<void> Function() onUndo;

  const AccountLinkMutationResult({
    required this.recordId,
    required this.accountId,
    required this.onUndo,
  });

  Future<void> undo() => onUndo();
}

/// Result of confirming `"Link N EMIs to <card>?"` (`V3.5a` item 3).
@immutable
class EmiBatchLinkMutationResult {
  final String accountId;
  final List<String> linkedSubscriptionIds;
  final Future<void> Function() onUndo;

  EmiBatchLinkMutationResult({
    required this.accountId,
    required List<String> linkedSubscriptionIds,
    required this.onUndo,
  }) : linkedSubscriptionIds =
            List<String>.unmodifiable(linkedSubscriptionIds);

  int get count => linkedSubscriptionIds.length;
  bool get didLinkAny => linkedSubscriptionIds.isNotEmpty;

  Future<void> undo() => onUndo();
}

/// Result of recording or undoing a card statement check (`V3.5a` item 3).
@immutable
class StatementCheckMutationResult {
  final String checkId;
  final String accountId;
  final String statementOn;
  final StatementCheckResult result;
  final Future<void> Function() onUndo;

  const StatementCheckMutationResult({
    required this.checkId,
    required this.accountId,
    required this.statementOn,
    required this.result,
    required this.onUndo,
  });

  Future<void> undo() => onUndo();
}

// =============================================================================
// ACCOUNTS WRITE CONTROLLER (`V3.5a` items 3 & 4)
// =============================================================================

final accountsControllerProvider = Provider<AccountsController>((ref) {
  return AccountsController(ref);
});

class AccountsController {
  final Ref ref;
  final Map<String, DateTime> _lastEmittedUtcByKey = <String, DateTime>{};

  AccountsController(this.ref);

  AppDatabase get _db => ref.read(appDatabaseProvider);
  String? get _activeHomeId => ref.read(activeHomeIdProvider);
  CoveUser? get _currentUser => ref.read(authProvider).value;

  String _requireHomeId([String? fallbackHomeId]) {
    final homeId = _activeHomeId ?? fallbackHomeId;
    if (homeId == null || homeId.isEmpty) {
      throw StateError('No active home selected.');
    }
    return homeId;
  }

  String _resolveActorId() => _currentUser?.id ?? 'local_user';

  DateTime _monotonicTimestampAfter(
    DateTime? floorUtc, {
    DateTime? nowOverride,
    String? entityKey,
  }) {
    final candidate = (nowOverride ?? clock.now()).toUtc();
    DateTime? effectiveFloor = floorUtc?.toUtc();
    if (entityKey != null) {
      final lastForKey = _lastEmittedUtcByKey[entityKey];
      if (lastForKey != null &&
          (effectiveFloor == null || lastForKey.isAfter(effectiveFloor))) {
        effectiveFloor = lastForKey;
      }
    }
    if (effectiveFloor == null) return candidate;
    final floorSec = _accountEpochSeconds(effectiveFloor);
    final candSec = _accountEpochSeconds(candidate);
    if (candSec <= floorSec) {
      return DateTime.fromMillisecondsSinceEpoch(
        (floorSec + 1) * 1000,
        isUtc: true,
      );
    }
    return candidate;
  }

  Future<void> _emitAndEnsureApplied({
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

    final emit = ref.read(coveEmitActionProvider);
    await emit(
      eventType: eventType,
      payload: payload,
      targetHomeId: homeId,
    );

    // Fallback when isolated unit tests stub `coveEmitActionProvider` without
    // forwarding to `LocalStateStoreImpl`. In production, `SyncEngineImpl`
    // commits the SQLite projection and `LocalOutboxEvents` in one transaction.
    if (!await verifyApplied()) {
      await ref.read(localStateStoreProvider).applyEvent(
            homeId: homeId,
            eventType: eventType,
            payload: payload,
            timestamp: timestampUtc,
            authorId: actorId,
          );
    }
  }

  static String? _cleanAccountNote(String? note) {
    final clean = note?.trim();
    return clean == null || clean.isEmpty ? null : clean;
  }

  /// Encodes a [LocalAccount] payload for `account_added`, `account_updated`,
  /// or `account_stopped`.
  static Map<String, dynamic> encodeAccountPayload({
    required LocalAccount account,
    required String updatedBy,
    List<Map<String, dynamic>> restoredChecks = const <Map<String, dynamic>>[],
    bool restoredAfterDelete = false,
  }) {
    return <String, dynamic>{
      'id': account.id,
      'home_id': account.homeId,
      'kind': account.kind,
      'nickname': account.nickname,
      'last4': account.last4,
      'owner_user_id': account.ownerUserId,
      'statement_day': account.statementDay,
      'due_day': account.dueDay,
      'top_up_day': account.topUpDay,
      'created_at': account.createdAt.toUtc().toIso8601String(),
      'created_by': account.createdBy,
      'updated_at': account.updatedAt.toUtc().toIso8601String(),
      'updated_by': updatedBy,
      'closed_at': account.closedAt?.toUtc().toIso8601String(),
      // Schema v25 (`V3.21q`): always sent, so a cleared field clears on the
      // other phone too. Older builds read the keys above by name and skip
      // these.
      'account_type': account.accountType,
      'account_note': account.accountNote,
      'is_joint': account.isJoint,
      if (restoredChecks.isNotEmpty) 'restored_checks': restoredChecks,
      if (restoredAfterDelete) 'restored_after_delete': true,
    };
  }

  /// Encodes a [LocalStatementCheck] payload for `statement_checked`.
  static Map<String, dynamic> encodeStatementCheckPayload({
    required LocalStatementCheck check,
    required String homeId,
    bool restoreExactId = false,
  }) {
    return <String, dynamic>{
      'id': check.id,
      'home_id': homeId,
      'account_id': check.accountId,
      'statement_on': check.statementOn,
      'cycle_from': check.cycleFrom,
      'cycle_to': check.cycleTo,
      'cove_total': check.coveTotal,
      'spend_count': check.spendCount,
      'emi_count': check.emiCount,
      'result': check.result,
      'checked_at': check.checkedAt.toUtc().toIso8601String(),
      'checked_by': check.checkedBy,
      if (isStatementCheckOffFixed(check)) 'was_off_fixed': true,
      if (restoreExactId) 'restore_exact_id': true,
    };
  }

  Future<LocalAccount> _requireAccountInHome(
    String accountId,
    String homeId,
  ) async {
    final account = await _db.getAccountById(accountId);
    if (account == null || account.homeId != homeId) {
      throw StateError('Account $accountId not found in active home.');
    }
    return account;
  }

  // ---------------------------------------------------------------------------
  // 1. ADD, EDIT, STOP TRACKING & DELETE (`V3.5a` item 3)
  // ---------------------------------------------------------------------------

  /// Adds a new bank account (`kind == 'bank'`) or credit card (`kind == 'card'`).
  ///
  /// - Strictly validates `last4` as four ASCII digits (`0-9`) before touching
  ///   SQLite or the outbox (`Rule 7` & `V3.5a` item 1).
  /// - When adding a card, inspects active unlinked card EMIs in the home and
  ///   populates [AccountMutationResult.emiLinkOffer] if any match, **never**
  ///   linking them automatically (`V3.5a` item 3).
  Future<AccountMutationResult> addAccount({
    String? id,
    required AccountKind kind,
    required String nickname,
    required String last4,
    String? ownerUserId,
    int? statementDay,
    int? dueDay,
    int topUpDay = kDefaultBankTopUpDay,
    AccountType? accountType,
    String? accountNote,
    bool? isJoint,
    DateTime? nowOverride,
  }) async {
    final cleanNickname = nickname.trim();
    if (cleanNickname.isEmpty) {
      throw ArgumentError.value(
        nickname,
        'nickname',
        'Account nickname cannot be empty.',
      );
    }
    final cleanLast4 = validateAccountLast4(last4);

    int? resolvedStatementDay;
    int? resolvedDueDay;
    int resolvedTopUpDay = kDefaultBankTopUpDay;

    if (kind == AccountKind.card) {
      if (!isValidCardStatementDay(statementDay)) {
        throw ArgumentError.value(
          statementDay,
          'statementDay',
          'Card statementDay must be 0 (last day) or between 1 and 31.',
        );
      }
      if (!isValidCardDueDay(dueDay)) {
        throw ArgumentError.value(
          dueDay,
          'dueDay',
          'Card dueDay must be null, 0 (last day), or between 1 and 31.',
        );
      }
      resolvedStatementDay = statementDay;
      resolvedDueDay = dueDay;
    } else {
      if (!isValidBankTopUpDay(topUpDay)) {
        throw ArgumentError.value(
          topUpDay,
          'topUpDay',
          'Bank topUpDay must be between 1 and 31.',
        );
      }
      resolvedTopUpDay = topUpDay;
    }

    final homeId = _requireHomeId();
    final actorId = _resolveActorId();
    final nowUtc = (nowOverride ?? clock.now()).toUtc();
    final accountId = (id != null && id.trim().isNotEmpty)
        ? id.trim()
        : generateCoveUuid();
    final cleanOwner =
        (ownerUserId != null && ownerUserId.trim().isNotEmpty)
            ? ownerUserId.trim()
            : actorId;

    final accountRow = LocalAccount(
      id: accountId,
      homeId: homeId,
      kind: kind.wireValue,
      nickname: cleanNickname,
      last4: cleanLast4,
      ownerUserId: cleanOwner,
      statementDay: resolvedStatementDay,
      dueDay: resolvedDueDay,
      topUpDay: resolvedTopUpDay,
      createdAt: nowUtc,
      createdBy: actorId,
      updatedAt: nowUtc,
      closedAt: null,
      accountType: accountType?.wireValue,
      accountNote: _cleanAccountNote(accountNote),
      isJoint: isJoint,
    );

    final payload = encodeAccountPayload(
      account: accountRow,
      updatedBy: actorId,
    );

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: AccountEventTypes.accountAdded,
      payload: payload,
      timestampUtc: nowUtc,
      actorId: actorId,
      entityKey: 'account:$accountId',
      verifyApplied: () async =>
          (await _db.getAccountById(accountId)) != null,
    );

    CardEmiLinkOffer? offer;
    if (kind == AccountKind.card) {
      offer = await findEmiLinkOffer(accountId);
    }

    return AccountMutationResult(
      accountId: accountId,
      emiLinkOffer: offer,
      onUndo: () => _forceDeleteAccountForUndo(
        accountId: accountId,
        homeId: homeId,
        floorUtc: nowUtc,
      ),
    );
  }

  /// Edits an existing bank account or card (`V3.5a` item 3).
  Future<AccountMutationResult> editAccount({
    required String id,
    String? nickname,
    String? last4,
    String? ownerUserId,
    int? statementDay,
    int? dueDay,
    bool clearDueDay = false,
    int? topUpDay,
    AccountType? accountType,
    bool clearAccountType = false,
    String? accountNote,
    bool? isJoint,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getAccountById(id);
    if (existing == null) {
      throw StateError('Account $id not found.');
    }
    final homeId = _requireHomeId(existing.homeId);
    final kind = AccountKind.tryFromWire(existing.kind);
    if (kind == null) {
      throw StateError('Account $id has invalid kind "${existing.kind}".');
    }

    final nextNickname = nickname != null ? nickname.trim() : existing.nickname;
    if (nextNickname.isEmpty) {
      throw ArgumentError.value(
        nickname,
        'nickname',
        'Account nickname cannot be empty.',
      );
    }
    final nextLast4 =
        last4 != null ? validateAccountLast4(last4) : existing.last4;
    final nextOwner = ownerUserId != null
        ? (ownerUserId.trim().isNotEmpty
            ? ownerUserId.trim()
            : existing.ownerUserId)
        : existing.ownerUserId;

    int? nextStatementDay = existing.statementDay;
    int? nextDueDay = existing.dueDay;
    int nextTopUpDay = existing.topUpDay;

    if (kind == AccountKind.card) {
      nextStatementDay = statementDay ?? existing.statementDay;
      if (!isValidCardStatementDay(nextStatementDay)) {
        throw ArgumentError.value(
          statementDay,
          'statementDay',
          'Card statementDay must be 0 (last day) or between 1 and 31.',
        );
      }
      nextDueDay = clearDueDay ? null : (dueDay ?? existing.dueDay);
      if (!isValidCardDueDay(nextDueDay)) {
        throw ArgumentError.value(
          dueDay,
          'dueDay',
          'Card dueDay must be null, 0 (last day), or between 1 and 31.',
        );
      }
    } else {
      nextTopUpDay = topUpDay ?? existing.topUpDay;
      if (!isValidBankTopUpDay(nextTopUpDay)) {
        throw ArgumentError.value(
          topUpDay,
          'topUpDay',
          'Bank topUpDay must be between 1 and 31.',
        );
      }
    }

    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: nowOverride,
      entityKey: 'account:$id',
    );

    final updatedRow = LocalAccount(
      id: existing.id,
      homeId: homeId,
      kind: existing.kind,
      nickname: nextNickname,
      last4: nextLast4,
      ownerUserId: nextOwner,
      statementDay: nextStatementDay,
      dueDay: nextDueDay,
      topUpDay: nextTopUpDay,
      createdAt: existing.createdAt,
      createdBy: existing.createdBy,
      updatedAt: nowUtc,
      closedAt: existing.closedAt,
      accountType: clearAccountType
          ? null
          : (accountType?.wireValue ?? existing.accountType),
      // An empty note clears it; null leaves it as it is.
      accountNote: accountNote != null
          ? _cleanAccountNote(accountNote)
          : existing.accountNote,
      isJoint: isJoint ?? existing.isJoint,
    );

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: AccountEventTypes.accountUpdated,
      payload: encodeAccountPayload(account: updatedRow, updatedBy: actorId),
      timestampUtc: nowUtc,
      actorId: actorId,
      entityKey: 'account:$id',
      verifyApplied: () async {
        final row = await _db.getAccountById(id);
        return row != null &&
            row.nickname == nextNickname &&
            row.last4 == nextLast4 &&
            row.ownerUserId == nextOwner &&
            row.statementDay == nextStatementDay &&
            row.dueDay == nextDueDay &&
            row.topUpDay == nextTopUpDay &&
            row.accountType == updatedRow.accountType &&
            row.accountNote == updatedRow.accountNote &&
            row.isJoint == updatedRow.isJoint;
      },
    );

    return AccountMutationResult(
      accountId: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(
          nowUtc,
          entityKey: 'account:$id',
        );
        final undoActor = _resolveActorId();
        final restored = existing.copyWith(updatedAt: undoNow);
        await _emitAndEnsureApplied(
          homeId: homeId,
          eventType: AccountEventTypes.accountUpdated,
          payload: encodeAccountPayload(account: restored, updatedBy: undoActor),
          timestampUtc: undoNow,
          actorId: undoActor,
          entityKey: 'account:$id',
          verifyApplied: () async {
            final row = await _db.getAccountById(id);
            return row != null &&
                row.nickname == existing.nickname &&
                row.last4 == existing.last4 &&
                row.ownerUserId == existing.ownerUserId &&
                row.statementDay == existing.statementDay &&
                row.dueDay == existing.dueDay &&
                row.topUpDay == existing.topUpDay &&
                row.closedAt == existing.closedAt;
          },
        );
      },
    );
  }

  /// Stops tracking an account or card (`V3.5a` item 3):
  /// - Sets `closedAt` and emits `account_stopped`.
  /// - Leaves `accountRef` on every linked spend, bill, loan, and income intact
  ///   so historical records continue displaying the account as stopped.
  Future<AccountMutationResult> stopTrackingAccount({
    required String id,
    DateTime? closedAtOverride,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getAccountById(id);
    if (existing == null) {
      throw StateError('Account $id not found.');
    }
    final homeId = _requireHomeId(existing.homeId);
    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: nowOverride,
      entityKey: 'account:$id',
    );
    final effectiveClosedAt = (closedAtOverride ?? nowUtc).toUtc();

    final stoppedRow = existing.copyWith(
      updatedAt: nowUtc,
      closedAt: Value<DateTime?>(effectiveClosedAt),
    );

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: AccountEventTypes.accountStopped,
      payload: encodeAccountPayload(account: stoppedRow, updatedBy: actorId),
      timestampUtc: nowUtc,
      actorId: actorId,
      entityKey: 'account:$id',
      verifyApplied: () async =>
          (await _db.getAccountById(id))?.closedAt != null,
    );

    return AccountMutationResult(
      accountId: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(
          nowUtc,
          entityKey: 'account:$id',
        );
        final undoActor = _resolveActorId();
        final restored = existing.copyWith(
          updatedAt: undoNow,
          closedAt: Value<DateTime?>(existing.closedAt),
        );
        final undoEventType = existing.closedAt == null
            ? AccountEventTypes.accountUpdated
            : AccountEventTypes.accountStopped;
        await _emitAndEnsureApplied(
          homeId: homeId,
          eventType: undoEventType,
          payload: encodeAccountPayload(account: restored, updatedBy: undoActor),
          timestampUtc: undoNow,
          actorId: undoActor,
          entityKey: 'account:$id',
          verifyApplied: () async =>
              (await _db.getAccountById(id))?.closedAt == existing.closedAt,
        );
      },
    );
  }

  /// Resumes tracking a previously stopped account (`closedAt = null`).
  Future<AccountMutationResult> resumeTrackingAccount({
    required String id,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getAccountById(id);
    if (existing == null) {
      throw StateError('Account $id not found.');
    }
    final homeId = _requireHomeId(existing.homeId);
    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: nowOverride,
      entityKey: 'account:$id',
    );

    final resumedRow = existing.copyWith(
      updatedAt: nowUtc,
      closedAt: const Value<DateTime?>(null),
    );

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: AccountEventTypes.accountUpdated,
      payload: encodeAccountPayload(account: resumedRow, updatedBy: actorId),
      timestampUtc: nowUtc,
      actorId: actorId,
      entityKey: 'account:$id',
      verifyApplied: () async =>
          (await _db.getAccountById(id))?.closedAt == null,
    );

    return AccountMutationResult(
      accountId: id,
      onUndo: () => stopTrackingAccount(
        id: id,
        closedAtOverride: existing.closedAt ?? nowUtc,
        nowOverride: _monotonicTimestampAfter(
          nowUtc,
          entityKey: 'account:$id',
        ),
      ),
    );
  }

  /// Counts every spend, commitment (shared or private), and income linking to
  /// [accountId].
  Future<AccountLinkCounts> getAccountLinkCounts(String accountId) async {
    final account = await _db.getAccountById(accountId);
    final homeId = _activeHomeId ?? account?.homeId;
    if (homeId == null || homeId.isEmpty) {
      return AccountLinkCounts.zero;
    }

    final expenses = await (_db.select(_db.localExpenses)
          ..where((t) => t.homeId.equals(homeId)))
        .get();
    final subscriptions = await (_db.select(_db.localSubscriptions)
          ..where((t) => t.homeId.equals(homeId)))
        .get();
    final incomes = await (_db.select(_db.localIncomes)
          ..where((t) => t.homeId.equals(homeId)))
        .get();
    final savingEntries = await (_db.select(_db.localSavingEntries)
          ..where((t) => t.homeId.equals(homeId)))
        .get();
    final homeRow = await (_db.select(_db.localHomes)
          ..where((t) => t.id.equals(homeId)))
        .getSingleOrNull();

    return computeAccountLinkCounts(
      accountId: accountId,
      expenses: expenses,
      subscriptions: subscriptions,
      incomes: incomes,
      savingEntries: savingEntries,
      homeCreatorId: homeRow?.createdBy,
    );
  }

  /// Deletes an account **only** when zero spends, commitments, or incomes link
  /// to it (`V3.5a` item 3).
  ///
  /// When one or more records link to [id], writes **nothing** to SQLite or the
  /// sync outbox and returns [AccountDeleteResult] with
  /// `outcome == AccountDeleteOutcome.offeredStopTracking` so the UI offers
  /// `"Stop tracking"` instead.
  Future<AccountDeleteResult> deleteAccount({
    required String id,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getAccountById(id);
    if (existing == null) {
      return AccountDeleteResult(
        outcome: AccountDeleteOutcome.notFound,
        accountId: id,
        linkCounts: AccountLinkCounts.zero,
        onUndo: () async {},
      );
    }

    final linkCounts = await getAccountLinkCounts(id);
    if (linkCounts.hasLinks) {
      return AccountDeleteResult(
        outcome: AccountDeleteOutcome.offeredStopTracking,
        accountId: id,
        linkCounts: linkCounts,
        onUndo: () async {},
        onStopTrackingInstead: ({DateTime? nowOverride}) =>
            stopTrackingAccount(id: id, nowOverride: nowOverride),
      );
    }

    final homeId = _requireHomeId(existing.homeId);
    final snapshotChecks = await _db.getStatementChecks(id);
    final actorId = _resolveActorId();
    final deletedAtUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: nowOverride,
      entityKey: 'account:$id',
    );

    final deletePayload = <String, dynamic>{
      'id': id,
      'home_id': homeId,
      'deleted_at': deletedAtUtc.toIso8601String(),
      'updated_by': actorId,
    };

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: AccountEventTypes.accountDeleted,
      payload: deletePayload,
      timestampUtc: deletedAtUtc,
      actorId: actorId,
      entityKey: 'account:$id',
      verifyApplied: () async =>
          (await _db.getAccountById(id)) == null &&
          await _db.isTombstoned(accountTombstoneId(id)),
    );

    return AccountDeleteResult(
      outcome: AccountDeleteOutcome.deleted,
      accountId: id,
      linkCounts: AccountLinkCounts.zero,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(
          deletedAtUtc,
          entityKey: 'account:$id',
        );
        final undoActor = _resolveActorId();
        final restoredAccount = existing.copyWith(updatedAt: undoNow);
        final restoredChecks = <Map<String, dynamic>>[
          for (final check in snapshotChecks)
            encodeStatementCheckPayload(
              check: check.copyWith(checkedAt: undoNow),
              homeId: homeId,
            ),
        ];
        await _emitAndEnsureApplied(
          homeId: homeId,
          eventType: AccountEventTypes.accountAdded,
          payload: encodeAccountPayload(
            account: restoredAccount,
            updatedBy: undoActor,
            restoredChecks: restoredChecks,
            restoredAfterDelete: true,
          ),
          timestampUtc: undoNow,
          actorId: undoActor,
          entityKey: 'account:$id',
          verifyApplied: () async => (await _db.getAccountById(id)) != null,
        );
      },
    );
  }

  Future<void> _forceDeleteAccountForUndo({
    required String accountId,
    required String homeId,
    required DateTime floorUtc,
  }) async {
    final existing = await _db.getAccountById(accountId);
    final actorId = _resolveActorId();
    final deletedAtUtc = _monotonicTimestampAfter(
      existing?.updatedAt ?? floorUtc,
      entityKey: 'account:$accountId',
    );
    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: AccountEventTypes.accountDeleted,
      payload: <String, dynamic>{
        'id': accountId,
        'home_id': homeId,
        'deleted_at': deletedAtUtc.toIso8601String(),
        'updated_by': actorId,
      },
      timestampUtc: deletedAtUtc,
      actorId: actorId,
      entityKey: 'account:$accountId',
      verifyApplied: () async =>
          (await _db.getAccountById(accountId)) == null &&
          await _db.isTombstoned(accountTombstoneId(accountId)),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. LINK & UNLINK FOR SPEND, BILL, LOAN & INCOME (`V3.5a` item 3)
  // ---------------------------------------------------------------------------

  /// Links a spend (`LocalExpenses.accountRef`) to a card or bank account.
  Future<AccountLinkMutationResult> linkSpendAccount({
    required String expenseId,
    required String accountId,
    DateTime? nowOverride,
  }) async {
    final existingExp = await _db.getExpenseById(expenseId);
    if (existingExp == null) {
      throw StateError('Spend $expenseId not found.');
    }
    final homeId = _requireHomeId(existingExp.homeId);
    final account = await _requireAccountInHome(accountId, homeId);
    final kind = AccountKind.tryFromWire(account.kind);
    if (kind == null || !AccountChipPlace.spend.acceptsKind(kind)) {
      throw ArgumentError.value(
        accountId,
        'accountId',
        'Account $accountId cannot be linked to a spend.',
      );
    }

    final previousAccountRef = existingExp.accountRef;
    await ref.read(expenseControllerProvider).setExpenseAccount(
          id: expenseId,
          accountRef: account.id,
          nowOverride: nowOverride,
        );

    return AccountLinkMutationResult(
      recordId: expenseId,
      accountId: account.id,
      onUndo: () => ref.read(expenseControllerProvider).setExpenseAccount(
            id: expenseId,
            accountRef: previousAccountRef,
          ),
    );
  }

  /// Unlinks any account (`accountRef = null`) from a spend.
  Future<AccountLinkMutationResult> unlinkSpendAccount({
    required String expenseId,
    DateTime? nowOverride,
  }) async {
    final existingExp = await _db.getExpenseById(expenseId);
    if (existingExp == null) {
      throw StateError('Spend $expenseId not found.');
    }
    final previousAccountRef = existingExp.accountRef;
    await ref.read(expenseControllerProvider).setExpenseAccount(
          id: expenseId,
          accountRef: null,
          nowOverride: nowOverride,
        );

    return AccountLinkMutationResult(
      recordId: expenseId,
      accountId: null,
      onUndo: () => ref.read(expenseControllerProvider).setExpenseAccount(
            id: expenseId,
            accountRef: previousAccountRef,
          ),
    );
  }

  /// Links a bill or subscription (`LocalSubscriptions.accountRef`) to a bank
  /// account (or a card when `markedHow == 'manual'`).
  Future<AccountLinkMutationResult> linkBillAccount({
    required String subscriptionId,
    required String accountId,
    DateTime? nowOverride,
  }) async {
    final sub = await _db.getSubscriptionById(subscriptionId);
    if (sub == null) {
      throw StateError('Bill or subscription $subscriptionId not found.');
    }
    final homeId = _requireHomeId(sub.homeId);
    final subKind = resolveEffectiveCommitmentKind(sub);
    if (subKind != CommitmentKind.bill &&
        subKind != CommitmentKind.subscription) {
      throw ArgumentError.value(
        subscriptionId,
        'subscriptionId',
        'Record $subscriptionId is not a bill or subscription.',
      );
    }
    final account = await _requireAccountInHome(accountId, homeId);
    final accKind = AccountKind.tryFromWire(account.kind);
    final markedHow = resolveEffectiveMarkedHow(sub);
    final place = markedHow == CommitmentMarkedHow.auto
        ? AccountChipPlace.autoBill
        : AccountChipPlace.manualBill;
    if (accKind == null || !place.acceptsKind(accKind)) {
      throw ArgumentError.value(
        accountId,
        'accountId',
        markedHow == CommitmentMarkedHow.auto
            ? 'Auto-pay bills and subscriptions can only pay from a bank account.'
            : 'Account $accountId is not eligible for this bill.',
      );
    }

    final mutation = await ref.read(commitmentsControllerProvider).editCommitment(
          id: subscriptionId,
          accountRef: account.id,
          nowOverride: nowOverride,
        );

    return AccountLinkMutationResult(
      recordId: subscriptionId,
      accountId: account.id,
      onUndo: mutation.undo,
    );
  }

  /// Unlinks any account (`accountRef = null`) from a bill or subscription.
  Future<AccountLinkMutationResult> unlinkBillAccount({
    required String subscriptionId,
    DateTime? nowOverride,
  }) async {
    final sub = await _db.getSubscriptionById(subscriptionId);
    if (sub == null) {
      throw StateError('Bill or subscription $subscriptionId not found.');
    }
    final subKind = resolveEffectiveCommitmentKind(sub);
    if (subKind != CommitmentKind.bill &&
        subKind != CommitmentKind.subscription) {
      throw ArgumentError.value(
        subscriptionId,
        'subscriptionId',
        'Record $subscriptionId is not a bill or subscription.',
      );
    }

    final mutation = await ref.read(commitmentsControllerProvider).editCommitment(
          id: subscriptionId,
          clearAccountRef: true,
          nowOverride: nowOverride,
        );

    return AccountLinkMutationResult(
      recordId: subscriptionId,
      accountId: null,
      onUndo: mutation.undo,
    );
  }

  /// Links a loan or EMI (`LocalSubscriptions.accountRef`) to a card (for
  /// `'card_emi'`) or a bank account (for `'bank'` / `'merchant'` loans).
  Future<AccountLinkMutationResult> linkLoanAccount({
    required String subscriptionId,
    required String accountId,
    DateTime? nowOverride,
  }) async {
    final sub = await _db.getSubscriptionById(subscriptionId);
    if (sub == null) {
      throw StateError('Loan $subscriptionId not found.');
    }
    final homeId = _requireHomeId(sub.homeId);
    final subKind = resolveEffectiveCommitmentKind(sub);
    if (subKind != CommitmentKind.loan) {
      throw ArgumentError.value(
        subscriptionId,
        'subscriptionId',
        'Record $subscriptionId is not a loan or EMI.',
      );
    }
    final account = await _requireAccountInHome(accountId, homeId);
    final accKind = AccountKind.tryFromWire(account.kind);
    final loanType = resolveEffectiveLoanType(sub);
    final place = loanType == CommitmentLoanType.cardEmi
        ? AccountChipPlace.cardEmi
        : AccountChipPlace.bankLoan;
    if (accKind == null || !place.acceptsKind(accKind)) {
      throw ArgumentError.value(
        accountId,
        'accountId',
        loanType == CommitmentLoanType.cardEmi
            ? 'Card EMIs can only link to a credit card.'
            : 'Bank and merchant loans can only link to a bank account.',
      );
    }

    final mutation = await ref.read(commitmentsControllerProvider).editCommitment(
          id: subscriptionId,
          accountRef: account.id,
          nowOverride: nowOverride,
        );

    return AccountLinkMutationResult(
      recordId: subscriptionId,
      accountId: account.id,
      onUndo: mutation.undo,
    );
  }

  /// Unlinks any account (`accountRef = null`) from a loan or EMI.
  Future<AccountLinkMutationResult> unlinkLoanAccount({
    required String subscriptionId,
    DateTime? nowOverride,
  }) async {
    final sub = await _db.getSubscriptionById(subscriptionId);
    if (sub == null) {
      throw StateError('Loan $subscriptionId not found.');
    }
    final subKind = resolveEffectiveCommitmentKind(sub);
    if (subKind != CommitmentKind.loan) {
      throw ArgumentError.value(
        subscriptionId,
        'subscriptionId',
        'Record $subscriptionId is not a loan or EMI.',
      );
    }

    final mutation = await ref.read(commitmentsControllerProvider).editCommitment(
          id: subscriptionId,
          clearAccountRef: true,
          nowOverride: nowOverride,
        );

    return AccountLinkMutationResult(
      recordId: subscriptionId,
      accountId: null,
      onUndo: mutation.undo,
    );
  }

  /// Links a monthly or one-time income (`LocalIncomes.accountRef`) to a bank
  /// account (`Goes into`).
  Future<AccountLinkMutationResult> linkIncomeAccount({
    required String incomeId,
    required String accountId,
    DateTime? nowOverride,
  }) async {
    final income = await _db.getIncome(incomeId);
    if (income == null) {
      throw StateError('Income $incomeId not found.');
    }
    final homeId = _requireHomeId(income.homeId);
    final account = await _requireAccountInHome(accountId, homeId);
    final accKind = AccountKind.tryFromWire(account.kind);
    if (accKind == null || !AccountChipPlace.income.acceptsKind(accKind)) {
      throw ArgumentError.value(
        accountId,
        'accountId',
        'Incomes can only go into a bank account.',
      );
    }

    final mutation = await ref.read(incomeControllerProvider).setIncomeAccount(
          id: incomeId,
          accountRef: account.id,
          nowOverride: nowOverride,
        );

    return AccountLinkMutationResult(
      recordId: incomeId,
      accountId: account.id,
      onUndo: mutation.undo,
    );
  }

  /// Unlinks any bank account (`accountRef = null`) from an income.
  Future<AccountLinkMutationResult> unlinkIncomeAccount({
    required String incomeId,
    DateTime? nowOverride,
  }) async {
    final mutation = await ref.read(incomeControllerProvider).setIncomeAccount(
          id: incomeId,
          accountRef: null,
          nowOverride: nowOverride,
        );

    return AccountLinkMutationResult(
      recordId: incomeId,
      accountId: null,
      onUndo: mutation.undo,
    );
  }

  // ---------------------------------------------------------------------------
  // 3. "LINK N EMIs TO <CARD>?" OFFER & CONFIRMATION (`V3.5a` item 3)
  // ---------------------------------------------------------------------------

  /// Inspects active unlinked card EMIs in the home and returns a non-mutating
  /// [CardEmiLinkOffer] when one or more match [cardAccountId], or `null` when
  /// none match (`V3.5a` item 3).
  Future<CardEmiLinkOffer?> findEmiLinkOffer(String cardAccountId) async {
    final card = await _db.getAccountById(cardAccountId);
    if (card == null ||
        card.kind != AccountKind.card.wireValue ||
        card.closedAt != null) {
      return null;
    }
    final homeId = _activeHomeId ?? card.homeId;
    if (homeId.isEmpty) return null;

    final userId = _currentUser?.id;
    final subscriptions = await _db.getSubscriptions(
      homeId,
      currentUserId: userId,
    );
    final homeRow = await (_db.select(_db.localHomes)
          ..where((t) => t.id.equals(homeId)))
        .getSingleOrNull();
    String? partnerUserId;
    try {
      partnerUserId = ref.read(partnerProfileProvider).userId;
    } catch (_) {}

    return findMatchingCardEmisForOffer(
      card: card,
      subscriptions: subscriptions,
      homeCreatorId: homeRow?.createdBy,
      viewerUserId: userId,
      partnerUserId: partnerUserId,
    );
  }

  /// Links the matching card EMIs to [cardAccountId] **only** when explicitly
  /// called by the user confirming `"Link them"` (`V3.5a` item 3).
  ///
  /// When [subscriptionIds] is omitted, links every EMI in
  /// `findEmiLinkOffer(cardAccountId)`. Calling `.undo()` unlinks all linked
  /// EMIs in reverse order.
  Future<EmiBatchLinkMutationResult> acceptEmiLinkOffer({
    required String cardAccountId,
    List<String>? subscriptionIds,
    DateTime? nowOverride,
  }) async {
    final homeId = _requireHomeId();
    final card = await _requireAccountInHome(cardAccountId, homeId);
    if (card.kind != AccountKind.card.wireValue) {
      throw ArgumentError.value(
        cardAccountId,
        'cardAccountId',
        'Only credit cards can link card EMIs.',
      );
    }

    final List<String> targetIds;
    if (subscriptionIds != null) {
      targetIds = subscriptionIds;
    } else {
      final offer = await findEmiLinkOffer(cardAccountId);
      targetIds = offer?.subscriptionIds ?? const <String>[];
    }

    if (targetIds.isEmpty) {
      return EmiBatchLinkMutationResult(
        accountId: cardAccountId,
        linkedSubscriptionIds: const <String>[],
        onUndo: () async {},
      );
    }

    final seen = <String>{};
    final linkedIds = <String>[];
    final mutations = <AccountLinkMutationResult>[];

    for (final subId in targetIds) {
      if (subId.isEmpty || !seen.add(subId)) continue;
      final sub = await _db.getSubscriptionById(subId);
      if (sub == null || sub.homeId != homeId) continue;
      final mut = await linkLoanAccount(
        subscriptionId: subId,
        accountId: cardAccountId,
        nowOverride: nowOverride,
      );
      mutations.add(mut);
      linkedIds.add(subId);
    }

    return EmiBatchLinkMutationResult(
      accountId: cardAccountId,
      linkedSubscriptionIds: linkedIds,
      onUndo: () async {
        for (var i = mutations.length - 1; i >= 0; i--) {
          await mutations[i].undo();
        }
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 4. RECORD & UNDO STATEMENT CHECK (`V3.5a` items 3 & 4)
  // ---------------------------------------------------------------------------

  /// Records a statement reconciliation check (`'matches'` or `'off'`) for a
  /// card's statement cycle (`V3.5a` item 3 & `486:34128`).
  ///
  /// - Enforces `UNIQUE(account_id, statement_on)`: if a check already exists
  ///   for `(accountId, statementOn)`, updates that row in place (reusing its
  ///   `id`) and restores the previous check on `.undo()`.
  /// - Snapshots `cycleFrom`, `cycleTo`, `coveTotal`, `spendCount`, and
  ///   `emiCount` from [computeCardCycleSummary] unless explicitly overridden.
  Future<StatementCheckMutationResult> recordStatementCheck({
    String? id,
    required String accountId,
    String? statementOn,
    DateTime? statementDate,
    required StatementCheckResult result,
    double? coveTotalOverride,
    int? spendCountOverride,
    int? emiCountOverride,
    DateTime? nowOverride,
    Duration? timeZoneOffset,
  }) async {
    final card = await _db.getAccountById(accountId);
    if (card == null) {
      throw StateError('Card $accountId not found.');
    }
    if (card.kind != AccountKind.card.wireValue ||
        card.statementDay == null ||
        !isValidCardStatementDay(card.statementDay)) {
      throw ArgumentError.value(
        accountId,
        'accountId',
        'Statement checks can only be recorded for credit cards.',
      );
    }

    final homeId = _requireHomeId(card.homeId);
    final nowLocal = nowOverride ?? clock.now();
    final todayDate = resolveCommitmentToday(
      nowLocal,
      timeZoneOffset: timeZoneOffset,
    );

    final CardCycleWindow targetCycle;
    if (statementOn != null) {
      final parsedStmt = parseAccountDateKey(statementOn);
      targetCycle = computeCardCycleForDate(
        statementDay: card.statementDay!,
        date: parsedStmt,
      );
      if (targetCycle.statementOnKey != statementOn) {
        throw ArgumentError.value(
          statementOn,
          'statementOn',
          'Date $statementOn does not match card ${card.id} statementDay ${card.statementDay}.',
        );
      }
    } else if (statementDate != null) {
      targetCycle = computeCardCycleForDate(
        statementDay: card.statementDay!,
        date: statementDate,
      );
    } else {
      targetCycle = computeLastPassedCardCycle(
        statementDay: card.statementDay!,
        today: todayDate,
      );
    }

    final userId = _currentUser?.id;
    final expenses = await _db.getExpenses(homeId, currentUserId: userId);
    final subscriptions = await _db.getSubscriptions(
      homeId,
      currentUserId: userId,
    );
    final payments = await _db.getCommitmentPaymentsForHome(
      homeId,
      currentUserId: userId,
    );
    final homeRow = await (_db.select(_db.localHomes)
          ..where((t) => t.id.equals(homeId)))
        .getSingleOrNull();

    final summary = computeCardCycleSummary(
      card: card,
      cycle: targetCycle,
      expenses: expenses,
      subscriptions: subscriptions,
      payments: payments,
      today: todayDate,
      timeZoneOffset: timeZoneOffset,
      homeCreatorId: homeRow?.createdBy,
    );

    final existingCheck = await _db.getStatementCheckByStatementOn(
      accountId,
      targetCycle.statementOnKey,
    );
    final String checkId;
    if (existingCheck != null) {
      final priorWasOff =
          existingCheck.result == StatementCheckResult.off.wireValue ||
              isStatementCheckOffFixedId(existingCheck.id);
      if (result == StatementCheckResult.matches &&
          priorWasOff &&
          !isStatementCheckOffFixedId(existingCheck.id)) {
        checkId = '$kStatementCheckOffFixedIdPrefix${existingCheck.id}';
      } else {
        checkId = existingCheck.id;
      }
    } else if (id != null && id.trim().isNotEmpty) {
      checkId = id.trim();
    } else if (result == StatementCheckResult.off) {
      checkId = '$kStatementCheckOffFixedIdPrefix${generateCoveUuid()}';
    } else {
      checkId = generateCoveUuid();
    }
    final entityKey =
        'statement_check:${accountId}_${targetCycle.statementOnKey}';
    final actorId = _resolveActorId();
    final checkedAtUtc = _monotonicTimestampAfter(
      existingCheck?.checkedAt,
      nowOverride: nowLocal,
      entityKey: entityKey,
    );

    final checkRow = LocalStatementCheck(
      id: checkId,
      accountId: accountId,
      statementOn: targetCycle.statementOnKey,
      cycleFrom: targetCycle.cycleFromKey,
      cycleTo: targetCycle.cycleToKey,
      coveTotal: coveTotalOverride ?? summary.total,
      spendCount: spendCountOverride ?? summary.spendCount,
      emiCount: emiCountOverride ?? summary.emiCount,
      result: result.wireValue,
      checkedAt: checkedAtUtc,
      checkedBy: actorId,
    );

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: AccountEventTypes.statementChecked,
      payload: encodeStatementCheckPayload(check: checkRow, homeId: homeId),
      timestampUtc: checkedAtUtc,
      actorId: actorId,
      entityKey: entityKey,
      verifyApplied: () async {
        final stored = await _db.getStatementCheckByStatementOn(
          accountId,
          targetCycle.statementOnKey,
        );
        return stored != null &&
            stored.result == result.wireValue &&
            _accountEpochSeconds(stored.checkedAt) >=
                _accountEpochSeconds(checkedAtUtc);
      },
    );

    return StatementCheckMutationResult(
      checkId: checkId,
      accountId: accountId,
      statementOn: targetCycle.statementOnKey,
      result: result,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(
          checkedAtUtc,
          entityKey: entityKey,
        );
        final undoActor = _resolveActorId();
        if (existingCheck != null) {
          final restored = existingCheck.copyWith(checkedAt: undoNow);
          await _emitAndEnsureApplied(
            homeId: homeId,
            eventType: AccountEventTypes.statementChecked,
            payload: encodeStatementCheckPayload(
              check: restored,
              homeId: homeId,
              restoreExactId: true,
            ),
            timestampUtc: undoNow,
            actorId: undoActor,
            entityKey: entityKey,
            verifyApplied: () async =>
                (await _db.getStatementCheckByStatementOn(
                  accountId,
                  targetCycle.statementOnKey,
                ))
                    ?.result ==
                existingCheck.result,
          );
        } else {
          await deleteStatementCheck(
            accountId: accountId,
            statementOn: targetCycle.statementOnKey,
            nowOverride: undoNow,
          );
        }
      },
    );
  }

  /// Deletes a statement check row for `(accountId, statementOn)` and records a
  /// tombstone so out-of-order replays do not resurrect it.
  Future<void> deleteStatementCheck({
    required String accountId,
    required String statementOn,
    DateTime? nowOverride,
  }) async {
    if (!isValidAccountDateKey(statementOn)) {
      throw ArgumentError.value(
        statementOn,
        'statementOn',
        'Expected valid statementOn date in YYYY-MM-DD format.',
      );
    }
    final card = await _db.getAccountById(accountId);
    final homeId = _requireHomeId(card?.homeId);
    final existing = await _db.getStatementCheckByStatementOn(
      accountId,
      statementOn,
    );
    final entityKey = 'statement_check:${accountId}_$statementOn';
    final actorId = _resolveActorId();
    final deletedAtUtc = _monotonicTimestampAfter(
      existing?.checkedAt,
      nowOverride: nowOverride,
      entityKey: entityKey,
    );

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: AccountEventTypes.statementCheckDeleted,
      payload: <String, dynamic>{
        'home_id': homeId,
        'account_id': accountId,
        'statement_on': statementOn,
        'deleted_at': deletedAtUtc.toIso8601String(),
        'checked_by': actorId,
      },
      timestampUtc: deletedAtUtc,
      actorId: actorId,
      entityKey: entityKey,
      verifyApplied: () async =>
          (await _db.getStatementCheckByStatementOn(accountId, statementOn)) ==
              null &&
          await _db.isTombstoned(
            statementCheckTombstoneId(accountId, statementOn),
          ),
    );
  }
}
