import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/uuid_generator.dart';
import '../../features/auth/auth_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../income/income_data.dart';
import '../money/money_maths.dart';
import '../spends/budget_months.dart';

DateTime _nextUndoUtc(DateTime actionUtc, [DateTime? currentRowUtc]) {
  var minMs = actionUtc.toUtc().millisecondsSinceEpoch + 1000;
  if (currentRowUtc != null) {
    final rowNextMs = currentRowUtc.toUtc().millisecondsSinceEpoch + 1000;
    if (rowNextMs > minMs) {
      minMs = rowNextMs;
    }
  }
  final nowMs = clock.now().toUtc().millisecondsSinceEpoch;
  return DateTime.fromMillisecondsSinceEpoch(
    nowMs > minMs ? nowMs : minMs,
    isUtc: true,
  );
}

/// Outbox / blind-relay event types for per-person monthly report seen marks
/// ("Money date", `V3.3f`, schema v16).
abstract final class MoneyDateEventTypes {
  static const String updated = 'money_date_mark_updated';
  static const String deleted = 'money_date_mark_deleted';

  static const List<String> all = <String>[
    updated,
    deleted,
  ];
}

/// Outbox / blind-relay event types for monthly payday allocations
/// ("Give it a job", `V3.3f`, schema v16).
abstract final class PayAllocationEventTypes {
  static const String created = 'pay_allocation_created';
  static const String updated = 'pay_allocation_updated';
  static const String deleted = 'pay_allocation_deleted';

  static const List<String> all = <String>[
    created,
    updated,
    deleted,
  ];
}

/// Combined list of all schema v16 sync event types introduced in `V3.3f`.
abstract final class ReportSyncEventTypes {
  static const List<String> all = <String>[
    ...MoneyDateEventTypes.all,
    ...PayAllocationEventTypes.all,
  ];
}

/// Lifecycle status of a [LocalPayAllocation] row (`'active' | 'ended'`).
enum PayAllocationStatus {
  active('active'),
  ended('ended');

  final String wireValue;
  const PayAllocationStatus(this.wireValue);

  static PayAllocationStatus fromWire(String? raw) {
    if (raw == PayAllocationStatus.ended.wireValue) {
      return PayAllocationStatus.ended;
    }
    return PayAllocationStatus.active;
  }

  static PayAllocationStatus? tryFromWire(String? raw) {
    for (final s in PayAllocationStatus.values) {
      if (s.wireValue == raw) return s;
    }
    return null;
  }
}

/// Deterministic tombstone key in [LocalDeletedTombstones] for a per-person
/// Money date mark `(homeId, month, userId)`.
String moneyDateMarkTombstoneId(
  String homeId,
  String month,
  String userId,
) =>
    'money_date_mark:$homeId:$month:$userId';

/// Deterministic tombstone key in [LocalDeletedTombstones] for a
/// [LocalPayAllocation] row `id`.
String payAllocationTombstoneId(String id) => 'pay_allocation:$id';

int _epochSec(DateTime dt) => dt.toUtc().millisecondsSinceEpoch ~/ 1000;

/// Whole-second LWW comparator for `(homeId, month, userId)` Money date marks.
///
/// Newer or same-second marks win (`incomingSec >= existingSec`).
bool shouldIncomingMoneyDateMarkWin({
  required DateTime? existingSeenAt,
  required DateTime incomingSeenAt,
}) {
  if (existingSeenAt == null) return true;
  return _epochSec(incomingSeenAt) >= _epochSec(existingSeenAt);
}

/// Returns `true` when an existing tombstone for `(homeId, month, userId)` is
/// strictly newer than [incomingSeenAt] (`tombSec > incomingSec`).
///
/// Marks at or after `tombstoneDeletedAt` clear the tombstone so a person can
/// always mark a report as seen again after undoing.
bool isMoneyDateMarkBlockedByTombstone({
  required DateTime tombstoneDeletedAt,
  required DateTime incomingSeenAt,
}) {
  return _epochSec(tombstoneDeletedAt) > _epochSec(incomingSeenAt);
}

/// Returns `true` when an incoming delete at [incomingDeletedAt] should remove
/// and tombstone `(homeId, month, userId)`.
bool shouldMoneyDateMarkDeleteApply({
  required DateTime? existingSeenAt,
  required DateTime incomingDeletedAt,
}) {
  if (existingSeenAt == null) return true;
  return _epochSec(incomingDeletedAt) >= _epochSec(existingSeenAt);
}

/// Whole-second LWW comparator for [LocalPayAllocation] rows:
/// - Newer second wins (`incomingSec > existingSec`).
/// - Same second + same author: sequential local edits / Undos apply (`true`).
/// - Same second + different authors: deterministic `updatedBy` tie-breaker so
///   both devices converge to the exact same state regardless of arrival order.
bool shouldIncomingPayAllocationWin({
  required DateTime? existingUpdatedAt,
  required String? existingUpdatedBy,
  required DateTime incomingUpdatedAt,
  required String incomingUpdatedBy,
}) {
  if (existingUpdatedAt == null) return true;
  final existingSec = _epochSec(existingUpdatedAt);
  final incomingSec = _epochSec(incomingUpdatedAt);
  if (incomingSec != existingSec) {
    return incomingSec > existingSec;
  }
  final cleanExistingBy = existingUpdatedBy ?? '';
  if (incomingUpdatedBy == cleanExistingBy) {
    return true;
  }
  return incomingUpdatedBy.compareTo(cleanExistingBy) >= 0;
}

/// Returns `true` when an existing tombstone for `pay_allocation:<id>` is
/// strictly newer than [incomingUpdatedAt] (`tombSec > incomingSec`).
bool isPayAllocationBlockedByTombstone({
  required DateTime tombstoneDeletedAt,
  required DateTime incomingUpdatedAt,
}) {
  return _epochSec(tombstoneDeletedAt) > _epochSec(incomingUpdatedAt);
}

/// Returns `true` when an incoming delete at [incomingDeletedAt] should delete
/// and tombstone a [LocalPayAllocation] row.
bool shouldPayAllocationDeleteApply({
  required DateTime? existingUpdatedAt,
  required DateTime incomingDeletedAt,
}) {
  if (existingUpdatedAt == null) return true;
  return _epochSec(incomingDeletedAt) >= _epochSec(existingUpdatedAt);
}

/// Pure reading rule: returns `true` when [allocation] contributes to the
/// monthly pay plan for [month] (`'YYYY-MM'`):
/// - `status == 'active'` (`'ended'` allocations do not count).
/// - `amountPerMonth > 0` (paise > 0).
/// - `allocation.month <= month` (an allocation set aside in `'2026-11'`
///   applies from `'2026-11'` onwards and never rewrites `'2026-10'` or earlier).
bool isPayAllocationActiveInMonth({
  required LocalPayAllocation allocation,
  required String month,
}) {
  if (!isValidIncomeMonthKey(month)) {
    throw ArgumentError.value(
      month,
      'month',
      'Expected canonical YYYY-MM month key.',
    );
  }
  if (!isValidIncomeMonthKey(allocation.month)) return false;
  if (PayAllocationStatus.fromWire(allocation.status) !=
      PayAllocationStatus.active) {
    return false;
  }
  if (!allocation.amountPerMonth.isFinite ||
      moneyAmountInPaise(allocation.amountPerMonth) <= 0) {
    return false;
  }
  return allocation.month.compareTo(month) <= 0;
}

/// Pure sum of active monthly pay allocations (`"Give it a job"`) in [month]
/// (`'YYYY-MM'`), excluding [deletedIds].
double computeExtraAllocatedForMonth({
  required String month,
  required Iterable<LocalPayAllocation> allocations,
  Set<String> deletedIds = const <String>{},
}) {
  if (!isValidIncomeMonthKey(month)) {
    throw ArgumentError.value(
      month,
      'month',
      'Expected canonical YYYY-MM month key.',
    );
  }
  var sumPaise = 0;
  for (final alloc in allocations) {
    if (deletedIds.contains(alloc.id)) continue;
    if (!isPayAllocationActiveInMonth(allocation: alloc, month: month)) {
      continue;
    }
    sumPaise += moneyAmountInPaise(alloc.amountPerMonth);
  }
  return paiseToRupees(sumPaise);
}

// =============================================================================
// PROVIDERS: MONEY DATE MARKS, PAY ALLOCATIONS & PER-PERSON "LATER" DISMISSALS
// =============================================================================

/// Streams all [LocalMoneyDateMark] rows for the active home.
final activeHomeMoneyDateMarksProvider =
    StreamProvider<List<LocalMoneyDateMark>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalMoneyDateMark>>.value(
      const <LocalMoneyDateMark>[],
    );
  }
  final db = ref.watch(appDatabaseProvider);
  try {
    return db.watchMoneyDateMarks(activeId);
  } on UnimplementedError {
    return Stream<List<LocalMoneyDateMark>>.value(
      const <LocalMoneyDateMark>[],
    );
  }
});

/// Optimistic per-`(homeId, month, userId)` override so tapping `"Mark as seen"`
/// or `"Undo"` updates the report sheet and Home state on the same frame before
/// Drift's async stream emits.
class V3OptimisticMoneyDateMarksNotifier extends Notifier<
    Map<String, ({LocalMoneyDateMark? previous, LocalMoneyDateMark? updated})>> {
  @override
  Map<String, ({LocalMoneyDateMark? previous, LocalMoneyDateMark? updated})>
      build() => const <
          String,
          ({LocalMoneyDateMark? previous, LocalMoneyDateMark? updated})>{};

  static String _key(String homeId, String month, String userId) =>
      '$homeId|$month|$userId';

  void recordMutation({
    required String homeId,
    required String month,
    required String userId,
    required LocalMoneyDateMark? previous,
    required LocalMoneyDateMark? updated,
  }) {
    final next = <
        String,
        ({LocalMoneyDateMark? previous, LocalMoneyDateMark? updated})>{
      ...state,
      _key(homeId, month, userId): (previous: previous, updated: updated),
    };
    state = Map<
        String,
        ({
          LocalMoneyDateMark? previous,
          LocalMoneyDateMark? updated,
        })>.unmodifiable(next);
  }
}

final v3OptimisticMoneyDateMarksProvider = NotifierProvider<
    V3OptimisticMoneyDateMarksNotifier,
    Map<String, ({LocalMoneyDateMark? previous, LocalMoneyDateMark? updated})>>(
  V3OptimisticMoneyDateMarksNotifier.new,
);

bool _sameMoneyDateMarkRow(LocalMoneyDateMark? a, LocalMoneyDateMark? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return false;
  return a.homeId == b.homeId &&
      a.month == b.month &&
      a.userId == b.userId &&
      _epochSec(a.seenAt) == _epochSec(b.seenAt);
}

/// Active-home [LocalMoneyDateMark] rows merged with optimistic mutations.
final v3EffectiveMoneyDateMarksProvider =
    Provider<List<LocalMoneyDateMark>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  final rawRows = ref.watch(activeHomeMoneyDateMarksProvider).value ??
      const <LocalMoneyDateMark>[];
  final optimistic = ref.watch(v3OptimisticMoneyDateMarksProvider);
  if (activeId == null || activeId.isEmpty || optimistic.isEmpty) {
    return rawRows;
  }

  final byComposite = <String, LocalMoneyDateMark>{
    for (final r in rawRows) '${r.month}|${r.userId}': r,
  };
  final prefix = '$activeId|';
  for (final entry in optimistic.entries) {
    if (!entry.key.startsWith(prefix)) continue;
    final suffix = entry.key.substring(prefix.length);
    final current = byComposite[suffix];
    if (_sameMoneyDateMarkRow(current, entry.value.previous)) {
      final updated = entry.value.updated;
      if (updated == null) {
        byComposite.remove(suffix);
      } else {
        byComposite[suffix] = updated;
      }
    }
  }

  final merged = byComposite.values.toList()
    ..sort((a, b) {
      final mCmp = a.month.compareTo(b.month);
      return mCmp != 0 ? mCmp : a.userId.compareTo(b.userId);
    });
  return List<LocalMoneyDateMark>.unmodifiable(merged);
});

/// Streams all [LocalPayAllocation] rows for the active home.
final activeHomePayAllocationsProvider =
    StreamProvider<List<LocalPayAllocation>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalPayAllocation>>.value(
      const <LocalPayAllocation>[],
    );
  }
  final db = ref.watch(appDatabaseProvider);
  try {
    return db.watchPayAllocations(activeId);
  } on UnimplementedError {
    return Stream<List<LocalPayAllocation>>.value(
      const <LocalPayAllocation>[],
    );
  }
});

/// Active-home [LocalPayAllocation] rows excluding any allocation held in the
/// `3.2 s` deferred undo window (`PendingDeleteKind.payAllocation`).
final v3FilteredPayAllocationsProvider =
    Provider<List<LocalPayAllocation>>((ref) {
  final allocations = ref.watch(activeHomePayAllocationsProvider).value ??
      const <LocalPayAllocation>[];
  final pendingIds = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.payAllocation),
  );
  if (pendingIds.isEmpty || allocations.isEmpty) {
    return allocations;
  }
  return allocations
      .where((a) => !pendingIds.contains(a.id))
      .toList(growable: false);
});

/// Monthly extra pay allocation total (`"Give it a job"`) for a `'YYYY-MM'`
/// [month], read by `v3PayPlanForMonthProvider`.
final v3ExtraAllocatedForMonthProvider =
    Provider.family<double, String>((ref, month) {
  final allocations = ref.watch(v3FilteredPayAllocationsProvider);
  return computeExtraAllocatedForMonth(
    month: month,
    allocations: allocations,
  );
});

/// Device-local per-`(homeId, userId)` set of `'YYYY-MM'` months whose
/// auto-opened report sheet was dismissed without marking seen (`"Later"`,
/// `V3.3f` item 3 & `V3.3g` item 6).
///
/// Dismissing without marking suppresses auto-reopening the report sheet for
/// that person while keeping `LocalMoneyDateMarks` unseen (`"Ancy: Not yet"` /
/// `"Mark as seen"`) and keeping the Home report-ready card until either marked
/// seen or explicitly dismissed on Home.
class V3ReportAutoOpenDismissedNotifier extends Notifier<Set<String>> {
  static const String _kPrefPrefix = 'v3_report_later_';
  static final Map<String, Set<String>> _memoryCache = <String, Set<String>>{};

  /// Clears in-memory state between isolated tests.
  static void resetTestState() {
    _memoryCache.clear();
  }

  static String _scopeKey(String homeId, String userId) => '$homeId|$userId';

  String _currentScopeKey() {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final userId = ref.read(authProvider).value?.id ?? 'local_user';
    return _scopeKey(homeId, userId);
  }

  @override
  Set<String> build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final userId = ref.watch(
          authProvider.select((a) => a.value?.id),
        ) ??
        'local_user';
    final scope = _scopeKey(homeId, userId);
    final cached = _memoryCache[scope];
    ensureHydrated();
    return cached != null ? Set<String>.unmodifiable(cached) : const <String>{};
  }

  Future<Set<String>> ensureHydrated() async {
    final scope = _currentScopeKey();
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('$_kPrefPrefix$scope');
      final merged = <String>{
        ...?_memoryCache[scope],
        if (list != null) ...list.where(isValidBudgetMonthKey),
      };
      _memoryCache[scope] = merged;
      if (ref.mounted &&
          (merged.length != state.length || !state.containsAll(merged))) {
        state = Set<String>.unmodifiable(merged);
      }
      return Set<String>.unmodifiable(merged);
    } catch (_) {
      return state;
    }
  }

  /// Dismisses [month] (`'YYYY-MM'`) without marking it seen (`"Later"`).
  Future<void> dismissLater(String month) async {
    if (!isValidBudgetMonthKey(month)) return;
    final scope = _currentScopeKey();
    final next = <String>{
      ...?_memoryCache[scope],
      ...state,
      month,
    };
    _memoryCache[scope] = next;
    state = Set<String>.unmodifiable(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = next.toList()..sort();
      await prefs.setStringList('$_kPrefPrefix$scope', sorted);
    } catch (_) {}
  }

  /// Restores auto-open eligibility for [month] (e.g. Undo of `"Later"`).
  Future<void> undoLater(String month) async {
    if (!isValidBudgetMonthKey(month)) return;
    final scope = _currentScopeKey();
    final next = <String>{
      for (final m in <String>{...?_memoryCache[scope], ...state})
        if (m != month) m,
    };
    _memoryCache[scope] = next;
    state = Set<String>.unmodifiable(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = next.toList()..sort();
      await prefs.setStringList('$_kPrefPrefix$scope', sorted);
    } catch (_) {}
  }
}

final v3ReportDismissedLaterMonthsProvider =
    NotifierProvider<V3ReportAutoOpenDismissedNotifier, Set<String>>(
  V3ReportAutoOpenDismissedNotifier.new,
);

// =============================================================================
// CONTROLLERS: MONEY DATE MARKS & PAY ALLOCATIONS (WITH ONE-CALL UNDO)
// =============================================================================

/// Result of marking or unmarking a month's report seen (`V3.3f` / `V3.3g`).
@immutable
class MoneyDateWriteResult {
  final String homeId;
  final String month;
  final String userId;
  final DateTime timestamp;
  final Future<void> Function() undo;

  const MoneyDateWriteResult({
    required this.homeId,
    required this.month,
    required this.userId,
    required this.timestamp,
    required this.undo,
  });
}

final moneyDateControllerProvider = Provider<MoneyDateController>((ref) {
  return MoneyDateController(ref);
});

/// Controller for writing and undoing [LocalMoneyDateMarks] (`V3.3f`, synced).
class MoneyDateController {
  final Ref ref;

  MoneyDateController(this.ref);

  AppDatabase get _db => ref.read(appDatabaseProvider);
  String? get _activeHomeId => ref.read(activeHomeIdProvider);
  CoveUser? get _currentUser => ref.read(authProvider).value;

  /// Marks [month] (`'YYYY-MM'`) as seen for [userIdOverride] (defaulting to
  /// the active signed-in user) and emits `money_date_mark_updated`.
  Future<MoneyDateWriteResult> markSeen({
    required String month,
    String? userIdOverride,
    DateTime? nowOverride,
  }) async {
    if (!isValidBudgetMonthKey(month)) {
      throw ArgumentError.value(
        month,
        'month',
        'Expected report month key in YYYY-MM format.',
      );
    }
    final homeId = _activeHomeId;
    if (homeId == null || homeId.isEmpty) {
      throw StateError('No active home selected.');
    }
    final userId = (userIdOverride != null && userIdOverride.trim().isNotEmpty)
        ? userIdOverride.trim()
        : (_currentUser?.id ?? 'local_user');
    final seenAtUtc = (nowOverride ?? clock.now()).toUtc();

    final previous = await _db.getMoneyDateMark(homeId, month, userId);
    final simulated = LocalMoneyDateMark(
      homeId: homeId,
      month: month,
      userId: userId,
      seenAt: seenAtUtc,
    );
    ref.read(v3OptimisticMoneyDateMarksProvider.notifier).recordMutation(
          homeId: homeId,
          month: month,
          userId: userId,
          previous: previous,
          updated: simulated,
        );

    final payload = <String, dynamic>{
      'home_id': homeId,
      'month': month,
      'user_id': userId,
      'seen_at': seenAtUtc.toIso8601String(),
    };

    final emit = ref.read(coveEmitActionProvider);
    await emit(
      eventType: MoneyDateEventTypes.updated,
      payload: payload,
      targetHomeId: homeId,
    );

    final persisted = await _db.getMoneyDateMark(homeId, month, userId);
    if (persisted == null || _epochSec(persisted.seenAt) < _epochSec(seenAtUtc)) {
      await ref.read(localStateStoreProvider).applyEvent(
            homeId: homeId,
            eventType: MoneyDateEventTypes.updated,
            payload: payload,
            timestamp: seenAtUtc,
            authorId: userId,
          );
    }

    return MoneyDateWriteResult(
      homeId: homeId,
      month: month,
      userId: userId,
      timestamp: seenAtUtc,
      undo: () async {
        final current = await _db.getMoneyDateMark(homeId, month, userId);
        final undoAt = _nextUndoUtc(seenAtUtc, current?.seenAt);
        if (previous != null) {
          await markSeen(
            month: month,
            userIdOverride: userId,
            nowOverride: undoAt,
          );
        } else {
          await unmarkSeen(
            month: month,
            userIdOverride: userId,
            nowOverride: undoAt,
          );
        }
      },
    );
  }

  /// Removes `(homeId, month, userId)` from [LocalMoneyDateMarks], records a
  /// tombstone, and emits `money_date_mark_deleted`.
  Future<MoneyDateWriteResult> unmarkSeen({
    required String month,
    String? userIdOverride,
    DateTime? nowOverride,
  }) async {
    if (!isValidBudgetMonthKey(month)) {
      throw ArgumentError.value(
        month,
        'month',
        'Expected report month key in YYYY-MM format.',
      );
    }
    final homeId = _activeHomeId;
    if (homeId == null || homeId.isEmpty) {
      throw StateError('No active home selected.');
    }
    final userId = (userIdOverride != null && userIdOverride.trim().isNotEmpty)
        ? userIdOverride.trim()
        : (_currentUser?.id ?? 'local_user');
    final deletedAtUtc = (nowOverride ?? clock.now()).toUtc();

    final previous = await _db.getMoneyDateMark(homeId, month, userId);
    ref.read(v3OptimisticMoneyDateMarksProvider.notifier).recordMutation(
          homeId: homeId,
          month: month,
          userId: userId,
          previous: previous,
          updated: null,
        );

    final payload = <String, dynamic>{
      'home_id': homeId,
      'month': month,
      'user_id': userId,
      'deleted_at': deletedAtUtc.toIso8601String(),
    };

    final emit = ref.read(coveEmitActionProvider);
    await emit(
      eventType: MoneyDateEventTypes.deleted,
      payload: payload,
      targetHomeId: homeId,
    );

    final stillPresent = await _db.getMoneyDateMark(homeId, month, userId);
    if (stillPresent != null &&
        _epochSec(deletedAtUtc) >= _epochSec(stillPresent.seenAt)) {
      await ref.read(localStateStoreProvider).applyEvent(
            homeId: homeId,
            eventType: MoneyDateEventTypes.deleted,
            payload: payload,
            timestamp: deletedAtUtc,
            authorId: userId,
          );
    }

    return MoneyDateWriteResult(
      homeId: homeId,
      month: month,
      userId: userId,
      timestamp: deletedAtUtc,
      undo: () async {
        final current = await _db.getMoneyDateMark(homeId, month, userId);
        final restoreAt = _nextUndoUtc(deletedAtUtc, current?.seenAt);
        await markSeen(
          month: month,
          userIdOverride: userId,
          nowOverride: restoreAt,
        );
      },
    );
  }
}

/// Result of creating, updating, ending, or deleting a [LocalPayAllocation].
@immutable
class PayAllocationWriteResult {
  final String id;
  final String homeId;
  final String month;
  final Future<void> Function() undo;

  const PayAllocationWriteResult({
    required this.id,
    required this.homeId,
    required this.month,
    required this.undo,
  });
}

final payAllocationsControllerProvider =
    Provider<PayAllocationsController>((ref) {
  return PayAllocationsController(ref);
});

/// Controller for writing and undoing [LocalPayAllocations] (`V3.3f` / `V3.3h`).
class PayAllocationsController {
  final Ref ref;

  PayAllocationsController(this.ref);

  AppDatabase get _db => ref.read(appDatabaseProvider);
  String? get _activeHomeId => ref.read(activeHomeIdProvider);
  CoveUser? get _currentUser => ref.read(authProvider).value;

  /// Creates a new monthly [LocalPayAllocation] (`status = 'active'`) and emits
  /// `pay_allocation_created`.
  Future<PayAllocationWriteResult> addAllocation({
    required String month,
    required String label,
    required double amountPerMonth,
    String? goalRef,
    PayAllocationStatus status = PayAllocationStatus.active,
    String? idOverride,
    DateTime? nowOverride,
  }) async {
    if (!isValidIncomeMonthKey(month)) {
      throw ArgumentError.value(
        month,
        'month',
        'Expected canonical YYYY-MM month key.',
      );
    }
    final cleanLabel = label.trim();
    if (cleanLabel.isEmpty) {
      throw ArgumentError.value(label, 'label', 'Label must not be empty.');
    }
    if (!amountPerMonth.isFinite || moneyAmountInPaise(amountPerMonth) <= 0) {
      throw ArgumentError.value(
        amountPerMonth,
        'amountPerMonth',
        'Monthly allocation amount must be positive.',
      );
    }
    final homeId = _activeHomeId;
    if (homeId == null || homeId.isEmpty) {
      throw StateError('No active home selected.');
    }

    final actorId = _currentUser?.id ?? 'local_user';
    final createdAtUtc = (nowOverride ?? clock.now()).toUtc();
    final id = (idOverride != null && idOverride.trim().isNotEmpty)
        ? idOverride.trim()
        : generateCoveUuid();
    final cleanGoalRef =
        (goalRef != null && goalRef.trim().isNotEmpty) ? goalRef.trim() : null;
    final cleanAmount = paiseToRupees(moneyAmountInPaise(amountPerMonth));

    final payload = <String, dynamic>{
      'id': id,
      'home_id': homeId,
      'month': month,
      'goal_ref': cleanGoalRef,
      'label': cleanLabel,
      'amount_per_month': cleanAmount,
      'status': status.wireValue,
      'created_at': createdAtUtc.toIso8601String(),
      'created_by': actorId,
      'updated_at': createdAtUtc.toIso8601String(),
      'updated_by': actorId,
    };

    final emit = ref.read(coveEmitActionProvider);
    await emit(
      eventType: PayAllocationEventTypes.created,
      payload: payload,
      targetHomeId: homeId,
    );

    final persisted = await _db.getPayAllocation(id);
    if (persisted == null) {
      await ref.read(localStateStoreProvider).applyEvent(
            homeId: homeId,
            eventType: PayAllocationEventTypes.created,
            payload: payload,
            timestamp: createdAtUtc,
            authorId: actorId,
          );
    }

    return PayAllocationWriteResult(
      id: id,
      homeId: homeId,
      month: month,
      undo: () async {
        final current = await _db.getPayAllocation(id);
        final undoAt = _nextUndoUtc(
          createdAtUtc,
          current?.updatedAt ?? current?.createdAt,
        );
        await deleteAllocation(id: id, nowOverride: undoAt);
      },
    );
  }

  /// Updates an existing [LocalPayAllocation] (`label`, `amountPerMonth`,
  /// `goalRef`, or `status`) and emits `pay_allocation_updated`.
  Future<PayAllocationWriteResult> updateAllocation({
    required String id,
    String? month,
    String? label,
    double? amountPerMonth,
    String? goalRef,
    bool clearGoalRef = false,
    PayAllocationStatus? status,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getPayAllocation(id);
    if (existing == null) {
      throw StateError('Pay allocation $id not found.');
    }
    final nextMonth = month ?? existing.month;
    if (!isValidIncomeMonthKey(nextMonth)) {
      throw ArgumentError.value(
        nextMonth,
        'month',
        'Expected canonical YYYY-MM month key.',
      );
    }
    final nextLabel = label != null ? label.trim() : existing.label;
    if (nextLabel.isEmpty) {
      throw ArgumentError.value(label, 'label', 'Label must not be empty.');
    }
    final rawAmt = amountPerMonth ?? existing.amountPerMonth;
    if (!rawAmt.isFinite || moneyAmountInPaise(rawAmt) <= 0) {
      throw ArgumentError.value(
        amountPerMonth,
        'amountPerMonth',
        'Monthly allocation amount must be positive.',
      );
    }

    final actorId = _currentUser?.id ?? 'local_user';
    final updatedAtUtc = (nowOverride ?? clock.now()).toUtc();
    final nextGoalRef = clearGoalRef
        ? null
        : (goalRef != null
            ? (goalRef.trim().isNotEmpty ? goalRef.trim() : null)
            : existing.goalRef);
    final nextStatus =
        status ?? PayAllocationStatus.fromWire(existing.status);
    final cleanAmount = paiseToRupees(moneyAmountInPaise(rawAmt));

    final payload = <String, dynamic>{
      'id': existing.id,
      'home_id': existing.homeId,
      'month': nextMonth,
      'goal_ref': nextGoalRef,
      'label': nextLabel,
      'amount_per_month': cleanAmount,
      'status': nextStatus.wireValue,
      'created_at': existing.createdAt.toUtc().toIso8601String(),
      'created_by': existing.createdBy,
      'updated_at': updatedAtUtc.toIso8601String(),
      'updated_by': actorId,
    };

    final emit = ref.read(coveEmitActionProvider);
    await emit(
      eventType: PayAllocationEventTypes.updated,
      payload: payload,
      targetHomeId: existing.homeId,
    );

    final after = await _db.getPayAllocation(id);
    final afterSec =
        after == null ? -1 : _epochSec(after.updatedAt ?? after.createdAt);
    if (after == null || afterSec < _epochSec(updatedAtUtc)) {
      await ref.read(localStateStoreProvider).applyEvent(
            homeId: existing.homeId,
            eventType: PayAllocationEventTypes.updated,
            payload: payload,
            timestamp: updatedAtUtc,
            authorId: actorId,
          );
    }

    return PayAllocationWriteResult(
      id: existing.id,
      homeId: existing.homeId,
      month: nextMonth,
      undo: () async {
        final current = await _db.getPayAllocation(existing.id);
        final restoreAt = _nextUndoUtc(
          updatedAtUtc,
          current?.updatedAt ?? current?.createdAt,
        );
        await updateAllocation(
          id: existing.id,
          month: existing.month,
          label: existing.label,
          amountPerMonth: existing.amountPerMonth,
          goalRef: existing.goalRef,
          clearGoalRef: existing.goalRef == null,
          status: PayAllocationStatus.fromWire(existing.status),
          nowOverride: restoreAt,
        );
      },
    );
  }

  /// Marks an active [LocalPayAllocation] as `'ended'` while preserving its record.
  Future<PayAllocationWriteResult> endAllocation({
    required String id,
    DateTime? nowOverride,
  }) {
    return updateAllocation(
      id: id,
      status: PayAllocationStatus.ended,
      nowOverride: nowOverride,
    );
  }

  /// Deletes a [LocalPayAllocation], records a tombstone, and emits
  /// `pay_allocation_deleted` (with one-call `.undo()` restoring the exact `id`).
  Future<PayAllocationWriteResult> deleteAllocation({
    required String id,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getPayAllocation(id);
    final homeId = existing?.homeId ?? _activeHomeId;
    if (homeId == null || homeId.isEmpty) {
      throw StateError('No active home selected.');
    }
    final actorId = _currentUser?.id ?? 'local_user';
    final deletedAtUtc = (nowOverride ?? clock.now()).toUtc();

    final payload = <String, dynamic>{
      'id': id,
      'home_id': homeId,
      if (existing != null) 'label': existing.label,
      if (existing != null) 'amount_per_month': existing.amountPerMonth,
      'deleted_at': deletedAtUtc.toIso8601String(),
      'updated_by': actorId,
    };

    final emit = ref.read(coveEmitActionProvider);
    await emit(
      eventType: PayAllocationEventTypes.deleted,
      payload: payload,
      targetHomeId: homeId,
    );

    final stillPresent = await _db.getPayAllocation(id);
    if (stillPresent != null) {
      final existingTs = stillPresent.updatedAt ?? stillPresent.createdAt;
      if (_epochSec(deletedAtUtc) >= _epochSec(existingTs)) {
        await ref.read(localStateStoreProvider).applyEvent(
              homeId: homeId,
              eventType: PayAllocationEventTypes.deleted,
              payload: payload,
              timestamp: deletedAtUtc,
              authorId: actorId,
            );
      }
    }

    return PayAllocationWriteResult(
      id: id,
      homeId: homeId,
      month: existing?.month ?? '',
      undo: () async {
        if (existing == null) return;
        final current = await _db.getPayAllocation(existing.id);
        final restoreAt = _nextUndoUtc(
          deletedAtUtc,
          current?.updatedAt ?? current?.createdAt,
        );
        final restorePayload = <String, dynamic>{
          'id': existing.id,
          'home_id': existing.homeId,
          'month': existing.month,
          'goal_ref': existing.goalRef,
          'label': existing.label,
          'amount_per_month': existing.amountPerMonth,
          'status': existing.status,
          'created_at': existing.createdAt.toUtc().toIso8601String(),
          'created_by': existing.createdBy,
          'updated_at': restoreAt.toIso8601String(),
          'updated_by': actorId,
        };
        await emit(
          eventType: PayAllocationEventTypes.created,
          payload: restorePayload,
          targetHomeId: existing.homeId,
        );
        if (await _db.getPayAllocation(existing.id) == null) {
          await ref.read(localStateStoreProvider).applyEvent(
                homeId: existing.homeId,
                eventType: PayAllocationEventTypes.created,
                payload: restorePayload,
                timestamp: restoreAt,
                authorId: actorId,
              );
        }
      },
    );
  }
}
