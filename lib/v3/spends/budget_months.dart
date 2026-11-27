import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/expenses/monthly_budget_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../home/home_headline.dart';
import '../shell/v3_shell_flag.dart';

/// Outbox / relay event types for per-month and per-category budgets (`V3.2a`).
abstract final class BudgetMonthEventTypes {
  static const String updated = 'budget_month_updated';
  static const String deleted = 'budget_month_deleted';

  static const List<String> all = <String>[
    updated,
    deleted,
  ];
}

final RegExp _budgetMonthKeyPattern = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');

/// Returns `true` when [month] is a valid canonical `'YYYY-MM'` month key.
bool isValidBudgetMonthKey(String month) =>
    _budgetMonthKeyPattern.hasMatch(month);

/// Formats [date] as a canonical `'YYYY-MM'` month key.
String formatBudgetMonthKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';

/// Deterministic tombstone key in [LocalDeletedTombstones] for `(homeId, month)`.
String budgetMonthTombstoneId(String homeId, String month) =>
    'budget_month:$homeId:$month';

/// Decodes a `categoryJson` map (`categoryId -> positive amount`) safely.
Map<String, double> decodeBudgetCategoryMap(String rawJson) {
  final trimmed = rawJson.trim();
  if (trimmed.isEmpty || trimmed == '{}') {
    return const <String, double>{};
  }
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map) {
      return const <String, double>{};
    }
    return _sanitizeCategoryEntries(decoded);
  } catch (_) {
    return const <String, double>{};
  }
}

/// Encodes [categories] as canonical sorted JSON (`'{}'` when empty).
///
/// Only non-empty keys with finite amounts `> 0` are stored; zero or empty
/// category entries mean "no budget" for that category.
String encodeBudgetCategoryMap(Map<String, double> categories) {
  final sanitized = _sanitizeCategoryEntries(categories);
  if (sanitized.isEmpty) {
    return '{}';
  }
  return jsonEncode(sanitized);
}

/// Extracts category budgets from an event payload, accepting either a typed
/// `'categories'` map or a serialized `'category_json'` string.
Map<String, double> decodeBudgetCategoriesFromPayload(
  Map<String, dynamic> payload,
) {
  final rawMap = payload['categories'];
  if (rawMap is Map) {
    return _sanitizeCategoryEntries(rawMap);
  }
  final rawJson = payload['category_json'];
  if (rawJson is String) {
    return decodeBudgetCategoryMap(rawJson);
  }
  return const <String, double>{};
}

Map<String, double> _sanitizeCategoryEntries(Map<Object?, Object?> raw) {
  if (raw.isEmpty) {
    return const <String, double>{};
  }
  final entries = <String, double>{};
  raw.forEach((key, value) {
    if (key is! String) return;
    final cleanKey = key.trim();
    if (cleanKey.isEmpty) return;
    final amount = (value is num)
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '');
    if (amount != null && amount.isFinite && amount > 0) {
      entries[cleanKey] = amount;
    }
  });
  if (entries.isEmpty) {
    return const <String, double>{};
  }
  final sortedKeys = entries.keys.toList()..sort();
  return Map<String, double>.unmodifiable(<String, double>{
    for (final k in sortedKeys) k: entries[k]!,
  });
}

/// Normalizes a raw budget total (`null` or `<= 0` means "no budget").
double? normalizeBudgetTotal(double? total) {
  if (total == null || !total.isFinite || total <= 0) {
    return null;
  }
  return total;
}

/// Last-write-wins comparator for `(homeId, month)` budget records.
///
/// Drift stores `DateTimeColumn` at whole-second Unix resolution. Comparing at
/// whole-second resolution ensures an incoming event yields the exact same
/// decision against an already-persisted SQLite row on every device:
/// - Newer second wins (`incomingSec > existingSec`).
/// - Same second + same author: sequential local edits / Undos apply (`true`).
/// - Same second + different authors: deterministic `updatedBy` tie-breaker so
///   both devices converge to the same state regardless of arrival order.
bool shouldIncomingBudgetMonthWin({
  required DateTime existingUpdatedAt,
  required String existingUpdatedBy,
  required DateTime incomingUpdatedAt,
  required String incomingUpdatedBy,
}) {
  final existingSec = existingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  final incomingSec = incomingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  if (incomingSec != existingSec) {
    return incomingSec > existingSec;
  }
  if (incomingUpdatedBy == existingUpdatedBy) {
    return true;
  }
  return incomingUpdatedBy.compareTo(existingUpdatedBy) >= 0;
}

/// Returns `true` when an existing tombstone for `(homeId, month)` is strictly
/// newer than [incomingUpdatedAt] and should block an out-of-order replay.
///
/// Updates at or after `tombstoneDeletedAt` (`incomingSec >= tombSec`)
/// supersede and clear the tombstone so a month's budget can always be set
/// again after a deletion or Undo.
bool isBudgetMonthBlockedByTombstone({
  required DateTime tombstoneDeletedAt,
  required DateTime incomingUpdatedAt,
}) {
  final tombSec = tombstoneDeletedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  final incomingSec = incomingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  return tombSec > incomingSec;
}

/// Returns `true` when an incoming delete at [incomingDeletedAt] should delete
/// and tombstone `(homeId, month)` rather than losing to a newer LWW write.
bool shouldBudgetMonthDeleteApply({
  required DateTime? existingUpdatedAt,
  required DateTime incomingDeletedAt,
}) {
  if (existingUpdatedAt == null) return true;
  final existingSec = existingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  final deletedSec = incomingDeletedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  return deletedSec >= existingSec;
}

/// Origin of a resolved [MonthBudget] under the `V3.2a` reading rule.
enum BudgetMonthSource {
  /// Exact row found in [LocalBudgetMonths] for the requested month.
  exactMonth,

  /// Carried forward from the latest row strictly before the requested month.
  carriedForward,

  /// No row on or before the requested month; fell back to `LocalHomes.monthlyBudget`.
  legacyHomeFallback,

  /// No budget configured on or before the requested month and no legacy fallback.
  none,
}

/// Resolved household spend budget for a single `'YYYY-MM'` month (`V3.2a`).
@immutable
class MonthBudget {
  /// Requested month (`'YYYY-MM'`).
  final String month;

  /// How this month's budget was resolved.
  final BudgetMonthSource source;

  /// `'YYYY-MM'` of the [LocalBudgetMonth] row used, or `null` when resolved
  /// from [BudgetMonthSource.legacyHomeFallback] or [BudgetMonthSource.none].
  final String? sourceMonth;

  /// Overall monthly spend budget, or `null` when unset / cleared.
  final double? total;

  /// Per-category monthly budgets (`categoryId -> positive amount`).
  final Map<String, double> categories;

  MonthBudget({
    required this.month,
    required this.source,
    this.sourceMonth,
    this.total,
    Map<String, double> categories = const <String, double>{},
  }) : categories = Map<String, double>.unmodifiable(categories);

  /// Whether a positive overall monthly total budget is active.
  bool get hasTotal => total != null && total! > 0;

  /// Positive overall monthly total budget, or `null` when unset or zero.
  double? get effectiveTotal => hasTotal ? total : null;

  /// Returns the positive budget for [categoryId], or `null` if unbudgeted.
  double? categoryBudget(String categoryId) => categories[categoryId];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthBudget &&
          month == other.month &&
          source == other.source &&
          sourceMonth == other.sourceMonth &&
          total == other.total &&
          mapEquals(categories, other.categories);

  @override
  int get hashCode => Object.hash(
        month,
        source,
        sourceMonth,
        total,
        Object.hashAll(
          categories.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );

  @override
  String toString() =>
      'MonthBudget(month: $month, source: ${source.name}, '
      'sourceMonth: $sourceMonth, total: $total, categories: $categories)';
}

/// Pure `V3.2a` reading rule for per-month and per-category budgets:
///
/// 1. The budget for [month] `M` is the row in [rows] for `M`.
/// 2. If none, the latest row strictly before `M` (budgets carry forward).
/// 3. If none, [legacyMonthlyBudget] (`LocalHomes.monthlyBudget`) as the total
///    with no category amounts.
///
/// Rows after `M` (`row.month > M`) are ignored, so past months are never
/// changed by editing a later month.
MonthBudget resolveBudgetForMonth({
  required String month,
  required Iterable<LocalBudgetMonth> rows,
  double? legacyMonthlyBudget,
}) {
  if (!isValidBudgetMonthKey(month)) {
    throw ArgumentError.value(
      month,
      'month',
      'Expected budget month key in YYYY-MM format.',
    );
  }

  LocalBudgetMonth? exactRow;
  LocalBudgetMonth? latestPriorRow;

  for (final row in rows) {
    if (!isValidBudgetMonthKey(row.month)) continue;
    final cmp = row.month.compareTo(month);
    if (cmp == 0) {
      if (exactRow == null ||
          shouldIncomingBudgetMonthWin(
            existingUpdatedAt: exactRow.updatedAt,
            existingUpdatedBy: exactRow.updatedBy,
            incomingUpdatedAt: row.updatedAt,
            incomingUpdatedBy: row.updatedBy,
          )) {
        exactRow = row;
      }
    } else if (cmp < 0) {
      if (latestPriorRow == null) {
        latestPriorRow = row;
      } else {
        final priorCmp = row.month.compareTo(latestPriorRow.month);
        if (priorCmp > 0 ||
            (priorCmp == 0 &&
                shouldIncomingBudgetMonthWin(
                  existingUpdatedAt: latestPriorRow.updatedAt,
                  existingUpdatedBy: latestPriorRow.updatedBy,
                  incomingUpdatedAt: row.updatedAt,
                  incomingUpdatedBy: row.updatedBy,
                ))) {
          latestPriorRow = row;
        }
      }
    }
  }

  if (exactRow != null) {
    return MonthBudget(
      month: month,
      source: BudgetMonthSource.exactMonth,
      sourceMonth: exactRow.month,
      total: exactRow.total,
      categories: decodeBudgetCategoryMap(exactRow.categoryJson),
    );
  }

  if (latestPriorRow != null) {
    return MonthBudget(
      month: month,
      source: BudgetMonthSource.carriedForward,
      sourceMonth: latestPriorRow.month,
      total: latestPriorRow.total,
      categories: decodeBudgetCategoryMap(latestPriorRow.categoryJson),
    );
  }

  final normalizedLegacy = normalizeBudgetTotal(legacyMonthlyBudget);
  if (normalizedLegacy != null) {
    return MonthBudget(
      month: month,
      source: BudgetMonthSource.legacyHomeFallback,
      sourceMonth: null,
      total: normalizedLegacy,
      categories: const <String, double>{},
    );
  }

  return MonthBudget(
    month: month,
    source: BudgetMonthSource.none,
    sourceMonth: null,
    total: null,
    categories: const <String, double>{},
  );
}

/// Streams all [LocalBudgetMonth] rows for the active home, ordered by `month`.
final activeHomeBudgetMonthsProvider =
    StreamProvider<List<LocalBudgetMonth>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalBudgetMonth>>.value(const <LocalBudgetMonth>[]);
  }
  final db = ref.watch(appDatabaseProvider);
  try {
    return db.watchBudgetMonths(activeId);
  } on UnimplementedError {
    return Stream<List<LocalBudgetMonth>>.value(const <LocalBudgetMonth>[]);
  }
});

/// Optimistic per-month budget override (`V3.2k`) so saving or undoing a budget
/// updates Spends, Home, Category detail, Month picker, and Add live notes on
/// the exact same frame (`0` flicker) before Drift's async SQLite stream emits.
///
/// Each entry records `(previous, updated)` keyed by `'homeId|month'`. As soon
/// as [activeHomeBudgetMonthsProvider] emits a row `!= previous` (the committed
/// local write or a newer remote sync), [v3EffectiveBudgetMonthsProvider]
/// automatically yields to the live stream row.
class V3OptimisticBudgetMonthsNotifier extends Notifier<
    Map<String, ({LocalBudgetMonth? previous, LocalBudgetMonth? updated})>> {
  @override
  Map<String, ({LocalBudgetMonth? previous, LocalBudgetMonth? updated})>
      build() => const <
          String,
          ({LocalBudgetMonth? previous, LocalBudgetMonth? updated})>{};

  static String _key(String homeId, String month) => '$homeId|$month';

  void recordMutation({
    required String homeId,
    required String month,
    required LocalBudgetMonth? previous,
    required LocalBudgetMonth? updated,
  }) {
    final next =
        <String, ({LocalBudgetMonth? previous, LocalBudgetMonth? updated})>{
      ...state,
      _key(homeId, month): (previous: previous, updated: updated),
    };
    state = Map<
        String,
        ({
          LocalBudgetMonth? previous,
          LocalBudgetMonth? updated,
        })>.unmodifiable(next);
  }

  void clearHome(String homeId) {
    final prefix = '$homeId|';
    if (!state.keys.any((k) => k.startsWith(prefix))) return;
    final next =
        <String, ({LocalBudgetMonth? previous, LocalBudgetMonth? updated})>{
      for (final entry in state.entries)
        if (!entry.key.startsWith(prefix)) entry.key: entry.value,
    };
    state = Map<
        String,
        ({
          LocalBudgetMonth? previous,
          LocalBudgetMonth? updated,
        })>.unmodifiable(next);
  }
}

final v3OptimisticBudgetMonthsProvider = NotifierProvider<
    V3OptimisticBudgetMonthsNotifier,
    Map<String, ({LocalBudgetMonth? previous, LocalBudgetMonth? updated})>>(
  V3OptimisticBudgetMonthsNotifier.new,
);

bool _sameBudgetMonthRow(LocalBudgetMonth? a, LocalBudgetMonth? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return false;
  return a.homeId == b.homeId &&
      a.month == b.month &&
      normalizeBudgetTotal(a.total) == normalizeBudgetTotal(b.total) &&
      a.categoryJson == b.categoryJson &&
      a.updatedBy == b.updatedBy &&
      a.updatedAt.toUtc().millisecondsSinceEpoch ~/ 1000 ==
          b.updatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
}

/// Active-home [LocalBudgetMonth] rows merged with [v3OptimisticBudgetMonthsProvider],
/// sorted ascending by `month`.
final v3EffectiveBudgetMonthsProvider = Provider<List<LocalBudgetMonth>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  final rawRows = ref.watch(activeHomeBudgetMonthsProvider).value ??
      const <LocalBudgetMonth>[];
  final optimistic = ref.watch(v3OptimisticBudgetMonthsProvider);
  if (activeId == null || activeId.isEmpty || optimistic.isEmpty) {
    return rawRows;
  }

  final byMonth = <String, LocalBudgetMonth>{
    for (final row in rawRows) row.month: row,
  };
  final prefix = '$activeId|';
  for (final entry in optimistic.entries) {
    if (!entry.key.startsWith(prefix)) continue;
    final month = entry.key.substring(prefix.length);
    final raw = byMonth[month];
    if (_sameBudgetMonthRow(raw, entry.value.previous)) {
      final updated = entry.value.updated;
      if (updated == null) {
        byMonth.remove(month);
      } else {
        byMonth[month] = updated;
      }
    }
  }

  final merged = byMonth.values.toList()
    ..sort((a, b) => a.month.compareTo(b.month));
  return List<LocalBudgetMonth>.unmodifiable(merged);
});

/// Resolves the [MonthBudget] for a given `'YYYY-MM'` month in the active home.
final v3BudgetForMonthProvider =
    Provider.family<MonthBudget, String>((ref, month) {
  final rows = ref.watch(v3EffectiveBudgetMonthsProvider);
  final homeBudget = ref.watch(
    activeHomeProvider.select((h) => h.value?.monthlyBudget),
  );
  final fallbackBudget = ref.watch(monthlyBudgetProvider);
  return resolveBudgetForMonth(
    month: month,
    rows: rows,
    legacyMonthlyBudget: homeBudget ?? fallbackBudget,
  );
});

/// Resolves the [MonthBudget] for the active home's current calendar month.
final v3CurrentMonthBudgetProvider = Provider<MonthBudget>((ref) {
  final currentMonth = formatBudgetMonthKey(ref.watch(homeClockNowProvider));
  return ref.watch(v3BudgetForMonthProvider(currentMonth));
});

final budgetMonthsControllerProvider = Provider<BudgetMonthsController>((ref) {
  return BudgetMonthsController(ref);
});

/// Controller for writing per-month and per-category household budgets (`V3.2a`).
///
/// - Setting a budget for [month] `M` writes **only** `M` in [LocalBudgetMonths]
///   (past months are never rewritten).
/// - When `v3ShellProvider` is enabled and the resolved total of the current
///   month changes, also mirrors the new current-month total to
///   `LocalHomes.monthlyBudget` (and `MonthlyBudgetNotifier` / secure storage)
///   so legacy v2 screens and widgets remain accurate.
class BudgetMonthsController {
  final Ref ref;

  BudgetMonthsController(this.ref);

  AppDatabase get _db => ref.read(appDatabaseProvider);
  String? get _activeHomeId => ref.read(activeHomeIdProvider);
  CoveUser? get _currentUser => ref.read(authProvider).value;

  /// Sets (or clears, when [total] is `null` or `<= 0` and [categories] is
  /// empty) the budget row for [month] (`'YYYY-MM'`) only.
  Future<void> setMonthBudget({
    required String month,
    required double? total,
    Map<String, double> categories = const <String, double>{},
    DateTime? nowOverride,
  }) async {
    if (!isValidBudgetMonthKey(month)) {
      throw ArgumentError.value(
        month,
        'month',
        'Expected budget month key in YYYY-MM format.',
      );
    }
    final homeId = _activeHomeId;
    if (homeId == null || homeId.isEmpty) {
      throw StateError('No active home selected.');
    }

    final actorId = _currentUser?.id ?? 'local_user';
    final updatedAtUtc = (nowOverride ?? clock.now()).toUtc();
    final effectiveTotal = normalizeBudgetTotal(total);
    final encodedCategories = encodeBudgetCategoryMap(categories);
    final cleanCategories = decodeBudgetCategoryMap(encodedCategories);

    final isV3Enabled = ref.read(v3ShellProvider);
    final currentMonth = formatBudgetMonthKey(
      nowOverride ?? ref.read(homeClockNowProvider),
    );

    final homeRow = await (_db.select(_db.localHomes)
          ..where((t) => t.id.equals(homeId)))
        .getSingleOrNull();
    final existingRows = await _db.getBudgetMonths(homeId);
    final previousRow =
        existingRows.where((r) => r.month == month).firstOrNull;
    final legacyFallback = homeRow?.monthlyBudget ??
        ref.read(monthlyBudgetProvider);

    final beforeCurrentTotal = resolveBudgetForMonth(
      month: currentMonth,
      rows: existingRows,
      legacyMonthlyBudget: legacyFallback,
    ).effectiveTotal;

    final simulatedRow = LocalBudgetMonth(
      homeId: homeId,
      month: month,
      total: effectiveTotal,
      categoryJson: encodedCategories,
      updatedAt: updatedAtUtc,
      updatedBy: actorId,
    );
    ref.read(v3OptimisticBudgetMonthsProvider.notifier).recordMutation(
          homeId: homeId,
          month: month,
          previous: previousRow,
          updated: simulatedRow,
        );
    final simulatedRows = <LocalBudgetMonth>[
      for (final r in existingRows)
        if (r.month != month) r,
      simulatedRow,
    ];
    final afterCurrentTotal = resolveBudgetForMonth(
      month: currentMonth,
      rows: simulatedRows,
      legacyMonthlyBudget: legacyFallback,
    ).effectiveTotal;

    final shouldMirrorLegacy =
        isV3Enabled && (afterCurrentTotal != beforeCurrentTotal);

    final payload = <String, dynamic>{
      'home_id': homeId,
      'month': month,
      'total': effectiveTotal,
      'categories': cleanCategories,
      'category_json': encodedCategories,
      'updated_at': updatedAtUtc.toIso8601String(),
      'updated_by': actorId,
      if (shouldMirrorLegacy) ...<String, dynamic>{
        'mirror_legacy_monthly_budget': true,
        'legacy_monthly_budget': afterCurrentTotal,
        'legacy_monthly_budget_month': currentMonth,
      },
    };

    final emit = ref.read(coveEmitActionProvider);
    await emit(
      eventType: BudgetMonthEventTypes.updated,
      payload: payload,
      targetHomeId: homeId,
    );

    // Fallback for isolated unit tests that stub `coveEmitActionProvider`
    // without forwarding to `LocalStateStoreImpl`. In production,
    // `SyncEngineImpl.dispatchLocalEvent` has already committed both the row
    // and outbox event in one SQLite transaction.
    final persisted = await _db.getBudgetMonth(homeId, month);
    final expectedSec = updatedAtUtc.millisecondsSinceEpoch ~/ 1000;
    final persistedSec =
        persisted == null ? -1 : persisted.updatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
    if (persisted == null ||
        persistedSec < expectedSec ||
        (persistedSec == expectedSec &&
            (persisted.total != effectiveTotal ||
                persisted.categoryJson != encodedCategories))) {
      await ref.read(localStateStoreProvider).applyEvent(
            homeId: homeId,
            eventType: BudgetMonthEventTypes.updated,
            payload: payload,
            timestamp: updatedAtUtc,
            authorId: actorId,
          );
    }
  }

  /// Deletes the explicit row for [month] (`'YYYY-MM'`), records a tombstone,
  /// and emits `budget_month_deleted` (e.g. Undo when [month] previously
  /// carried forward from an earlier month).
  ///
  /// When [previousLegacyMonthlyBudget] is supplied (for example, by Undo when
  /// restoring the exact pre-save `LocalHomes.monthlyBudget`), it is used as
  /// the fallback if deleting [month] leaves no rows on or before the current
  /// month. Otherwise, if the deleted row's total had been mirrored onto
  /// `LocalHomes.monthlyBudget` and no prior month row exists, the mirrored
  /// value is cleared back to `null`.
  Future<void> deleteMonthBudget({
    required String month,
    DateTime? nowOverride,
    double? previousLegacyMonthlyBudget,
    bool hasPreviousLegacyMonthlyBudget = false,
  }) async {
    if (!isValidBudgetMonthKey(month)) {
      throw ArgumentError.value(
        month,
        'month',
        'Expected budget month key in YYYY-MM format.',
      );
    }
    final homeId = _activeHomeId;
    if (homeId == null || homeId.isEmpty) {
      throw StateError('No active home selected.');
    }

    final actorId = _currentUser?.id ?? 'local_user';
    final deletedAtUtc = (nowOverride ?? clock.now()).toUtc();
    final isV3Enabled = ref.read(v3ShellProvider);
    final currentMonth = formatBudgetMonthKey(
      nowOverride ?? ref.read(homeClockNowProvider),
    );

    final homeRow = await (_db.select(_db.localHomes)
          ..where((t) => t.id.equals(homeId)))
        .getSingleOrNull();
    final existingRows = await _db.getBudgetMonths(homeId);
    final deletedRow = existingRows.where((r) => r.month == month).firstOrNull;
    ref.read(v3OptimisticBudgetMonthsProvider.notifier).recordMutation(
          homeId: homeId,
          month: month,
          previous: deletedRow,
          updated: null,
        );
    final legacyFallback = homeRow?.monthlyBudget;

    final beforeCurrentTotal = resolveBudgetForMonth(
      month: currentMonth,
      rows: existingRows,
      legacyMonthlyBudget: legacyFallback,
    ).effectiveTotal;

    final simulatedRows = <LocalBudgetMonth>[
      for (final r in existingRows)
        if (r.month != month) r,
    ];
    final hasPriorOrExactAfterDelete = simulatedRows.any(
      (r) => isValidBudgetMonthKey(r.month) && r.month.compareTo(currentMonth) <= 0,
    );
    final double? afterLegacyFallback;
    if (hasPreviousLegacyMonthlyBudget) {
      afterLegacyFallback = previousLegacyMonthlyBudget;
    } else if (!hasPriorOrExactAfterDelete &&
        deletedRow != null &&
        normalizeBudgetTotal(deletedRow.total) ==
            normalizeBudgetTotal(legacyFallback)) {
      afterLegacyFallback = null;
    } else {
      afterLegacyFallback = legacyFallback;
    }

    final afterCurrentTotal = resolveBudgetForMonth(
      month: currentMonth,
      rows: simulatedRows,
      legacyMonthlyBudget: afterLegacyFallback,
    ).effectiveTotal;

    final shouldMirrorLegacy =
        isV3Enabled && (afterCurrentTotal != beforeCurrentTotal);

    final payload = <String, dynamic>{
      'home_id': homeId,
      'month': month,
      'deleted_at': deletedAtUtc.toIso8601String(),
      'updated_by': actorId,
      if (shouldMirrorLegacy) ...<String, dynamic>{
        'mirror_legacy_monthly_budget': true,
        'legacy_monthly_budget': afterCurrentTotal,
        'legacy_monthly_budget_month': currentMonth,
      },
    };

    final emit = ref.read(coveEmitActionProvider);
    await emit(
      eventType: BudgetMonthEventTypes.deleted,
      payload: payload,
      targetHomeId: homeId,
    );

    final stillPresent = await _db.getBudgetMonth(homeId, month);
    if (stillPresent != null) {
      final stillSec = stillPresent.updatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
      final delSec = deletedAtUtc.millisecondsSinceEpoch ~/ 1000;
      if (delSec >= stillSec) {
        await ref.read(localStateStoreProvider).applyEvent(
              homeId: homeId,
              eventType: BudgetMonthEventTypes.deleted,
              payload: payload,
              timestamp: deletedAtUtc,
              authorId: actorId,
            );
      }
    }
  }
}
