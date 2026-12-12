import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../money/money_providers.dart';
import '../privacy/share_providers.dart';
import '../reports/report_data.dart';
import '../spends/budget_months.dart';
import '../spends/spend_providers.dart';
import 'saving_data.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_put_in.dart';
import 'v3_bring_in_sheet.dart' show openBringInFlow;

// =============================================================================
// 1. BASE STREAM & FILTERED TABLE PROVIDERS (`V3.6a` item 5)
// =============================================================================

/// Streams all [LocalSavingKind] rows in the active home.
final activeHomeSavingKindsProvider =
    StreamProvider<List<LocalSavingKind>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalSavingKind>>.value(const <LocalSavingKind>[]);
  }
  final db = ref.watch(appDatabaseProvider);
  try {
    return db.watchSavingKinds(activeId);
  } on UnimplementedError {
    return Stream<List<LocalSavingKind>>.value(const <LocalSavingKind>[]);
  }
});

/// Streams all [LocalSavingGoal] rows in the active home, excluding goals in
/// the `3.2 s` deferred undo window (`PendingDeleteKind.savingGoal`).
final activeHomeSavingGoalsProvider =
    StreamProvider<List<LocalSavingGoal>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalSavingGoal>>.value(const <LocalSavingGoal>[]);
  }
  final db = ref.watch(appDatabaseProvider);
  try {
    return watchWithoutPendingDeletes<LocalSavingGoal>(
      ref: ref,
      kind: PendingDeleteKind.savingGoal,
      source: db.watchSavingGoals(activeId),
      idOf: (g) => g.id,
    );
  } on UnimplementedError {
    return Stream<List<LocalSavingGoal>>.value(const <LocalSavingGoal>[]);
  }
});

/// Streams all [LocalSavingPlan] rows visible to the current user in the active
/// home (respecting `LocalSubscriptions.isPrivate`).
final activeHomeSavingPlansProvider =
    StreamProvider<List<LocalSavingPlan>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalSavingPlan>>.value(const <LocalSavingPlan>[]);
  }
  final currentUserId = ref.watch(authProvider).value?.id;
  final db = ref.watch(appDatabaseProvider);
  try {
    return db.watchSavingPlansForHome(activeId, currentUserId: currentUserId);
  } on UnimplementedError {
    return Stream<List<LocalSavingPlan>>.value(const <LocalSavingPlan>[]);
  }
});

/// Streams all [LocalSavingEntry] rows visible to the current user in the
/// active home (excluding entries tied to another member's private SIP or held
/// in `PendingDeleteKind.savingEntry`).
final activeHomeSavingEntriesProvider =
    StreamProvider<List<LocalSavingEntry>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalSavingEntry>>.value(const <LocalSavingEntry>[]);
  }
  final currentUserId = ref.watch(authProvider).value?.id;
  final db = ref.watch(appDatabaseProvider);
  try {
    return watchWithoutPendingDeletes<LocalSavingEntry>(
      ref: ref,
      kind: PendingDeleteKind.savingEntry,
      source: db.watchSavingEntries(activeId, currentUserId: currentUserId),
      idOf: (e) => e.id,
    );
  } on UnimplementedError {
    return Stream<List<LocalSavingEntry>>.value(const <LocalSavingEntry>[]);
  }
});

/// Streams all [LocalSavingValue] worth snapshots in the active home.
final activeHomeSavingValuesProvider =
    StreamProvider<List<LocalSavingValue>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalSavingValue>>.value(const <LocalSavingValue>[]);
  }
  final db = ref.watch(appDatabaseProvider);
  try {
    return db.watchSavingValues(activeId);
  } on UnimplementedError {
    return Stream<List<LocalSavingValue>>.value(const <LocalSavingValue>[]);
  }
});

/// Synchronous list of [LocalSavingKind] rows in the active home.
final v3FilteredSavingKindRowsProvider = Provider<List<LocalSavingKind>>((ref) {
  return ref.watch(activeHomeSavingKindsProvider).value ??
      const <LocalSavingKind>[];
});

/// Synchronous list of [LocalSavingGoal] rows in the active home excluding
/// pending deletes.
final v3FilteredSavingGoalRowsProvider = Provider<List<LocalSavingGoal>>((ref) {
  final rows = ref.watch(activeHomeSavingGoalsProvider).value ??
      const <LocalSavingGoal>[];
  final pendingIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.savingGoal));
  if (pendingIds.isEmpty || rows.isEmpty) return rows;
  return rows
      .where((g) => !pendingIds.contains(g.id))
      .toList(growable: false);
});

/// Synchronous list of [LocalSavingPlan] rows in the active home excluding
/// plans belonging to pending-deleted commitments.
final v3FilteredSavingPlansProvider = Provider<List<LocalSavingPlan>>((ref) {
  final rows = ref.watch(activeHomeSavingPlansProvider).value ??
      const <LocalSavingPlan>[];
  final pendingSubIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.commitment));
  if (pendingSubIds.isEmpty || rows.isEmpty) return rows;
  return rows
      .where((p) => !pendingSubIds.contains(p.subscriptionId))
      .toList(growable: false);
});

/// Synchronous list of [LocalSavingEntry] rows in the active home excluding
/// pending-deleted entries, as Together counts them: without the put-ins
/// that never left this phone (`V3.20g`). The owner's own view reads
/// [v3FilteredSavingEntriesWithUnsharedProvider].
final v3FilteredSavingEntriesProvider = Provider<List<LocalSavingEntry>>((ref) {
  return withoutUnshared(
    ref.watch(v3FilteredSavingEntriesWithUnsharedProvider),
    ref.watch(v3UnsharedIdsProvider),
    (e) => e.id,
  );
});

/// Every put-in on this phone, the unshared ones too (`V3.20g`).
final v3FilteredSavingEntriesWithUnsharedProvider =
    Provider<List<LocalSavingEntry>>((ref) {
  final rows = ref.watch(activeHomeSavingEntriesProvider).value ??
      const <LocalSavingEntry>[];
  final pendingIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.savingEntry));
  if (pendingIds.isEmpty || rows.isEmpty) return rows;
  return rows
      .where((e) => !pendingIds.contains(e.id))
      .toList(growable: false);
});

/// Synchronous list of [LocalSavingValue] rows in the active home.
final v3FilteredSavingValuesProvider = Provider<List<LocalSavingValue>>((ref) {
  return ref.watch(activeHomeSavingValuesProvider).value ??
      const <LocalSavingValue>[];
});

/// Device-local-only goal photo paths (`goalId -> localPath`, never synced).
final v3GoalLocalPhotoPathsProvider =
    FutureProvider<Map<String, String>>((ref) async {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null || homeId.isEmpty) {
    return const <String, String>{};
  }
  return SavingGoalPhotoStore.getAllPhotoPathsForHome(homeId: homeId);
});

// =============================================================================
// 2. KINDS, SIPs, GOALS, ONE GOAL, ENTRIES, VALUES, HOLDINGS & WHO PUT IN
//    (`V3.6a` item 5)
// =============================================================================

/// Resolved saving kinds (the nine built-ins in canonical order + custom kinds).
final v3SavingKindsProvider = Provider<List<ResolvedSavingKind>>((ref) {
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  return resolveSavingKinds(kindRows);
});

/// Single resolved saving kind by `key`.
final v3SavingKindByKeyProvider =
    Provider.family<ResolvedSavingKind, String>((ref, kindKey) {
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  return resolveSavingKindForKey(kindKey, kindRows);
});

/// All SIP commitments in the active home (`ResolvedSavingSip`, including
/// pre-existing commitments without a `LocalSavingPlans` row which read as
/// `"SIP, kind not set"`).
final v3SavingSipsProvider = Provider<List<ResolvedSavingSip>>((ref) {
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final plans = ref.watch(v3FilteredSavingPlansProvider);
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  return resolveAllSavingSips(
    subscriptions: subscriptions,
    plans: plans,
    kindRows: kindRows,
    homeCreatorId: homeCreatorId,
  );
});

/// Single SIP by `subscriptionId` (`null` if not found or not a SIP).
final v3SavingSipByIdProvider =
    Provider.family<ResolvedSavingSip?, String>((ref, subscriptionId) {
  final sips = ref.watch(v3SavingSipsProvider);
  for (final s in sips) {
    if (s.subscriptionId == subscriptionId) return s;
  }
  return null;
});

/// Upcoming / due SIP instalments for `"Coming up"` (`V3.6a` items 1 & 5).
final v3UpcomingSavingSipsProvider =
    Provider<List<SavingUpcomingSipItem>>((ref) {
  final sips = ref.watch(v3SavingSipsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  final now = ref.watch(homeClockNowProvider);
  return computeUpcomingSipItems(
    sips: sips,
    payments: payments,
    entries: entries,
    goals: goals,
    now: now,
  );
});

/// All visible saving entries in the active home, ordered newest `onDate` first.
final v3SavingEntriesProvider = Provider<List<LocalSavingEntry>>((ref) {
  return ref.watch(v3FilteredSavingEntriesProvider);
});

/// Saving entries filtered to a single `kindKey`.
final v3SavingEntriesForKindProvider =
    Provider.family<List<LocalSavingEntry>, String>((ref, kindKey) {
  final entries = ref.watch(v3SavingEntriesProvider);
  return entries
      .where((e) => e.kindKey == kindKey)
      .toList(growable: false);
});

/// Saving entries filtered to a single `goalId`.
final v3SavingEntriesForGoalProvider =
    Provider.family<List<LocalSavingEntry>, String>((ref, goalId) {
  final entries = ref.watch(v3SavingEntriesProvider);
  return entries
      .where((e) => e.goalRef == goalId)
      .toList(growable: false);
});

/// All typed-worth snapshots in the active home, ordered newest `asOn` first.
final v3SavingValuesProvider = Provider<List<LocalSavingValue>>((ref) {
  return ref.watch(v3FilteredSavingValuesProvider);
});

/// Latest typed-worth snapshot per `kindKey` as of `homeClockNowProvider`.
final v3LatestSavingValuesByKindProvider =
    Provider<Map<String, LocalSavingValue>>((ref) {
  final values = ref.watch(v3SavingValuesProvider);
  final now = ref.watch(homeClockNowProvider);
  final todayKey = formatSavingDateKey(DateTime(now.year, now.month, now.day));
  final latest = <String, LocalSavingValue>{};
  for (final v in values) {
    if (v.asOn.compareTo(todayKey) > 0) continue;
    final prev = latest[v.kindKey];
    if (prev == null ||
        v.asOn.compareTo(prev.asOn) > 0 ||
        (v.asOn == prev.asOn && v.createdAt.isAfter(prev.createdAt))) {
      latest[v.kindKey] = v;
    }
  }
  return Map<String, LocalSavingValue>.unmodifiable(latest);
});

/// All goals (open and closed) enriched with put-in totals, linked SIPs,
/// entries, `Who put in`, and device-local photo paths (`V3.6a` item 5).
final v3SavingGoalReadModelsProvider = Provider<List<V3GoalReadModel>>((ref) {
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final sips = ref.watch(v3SavingSipsProvider);
  final now = ref.watch(homeClockNowProvider);
  final photos =
      ref.watch(v3GoalLocalPhotoPathsProvider).value ?? const <String, String>{};
  return computeGoalReadModels(
    goals: goals,
    entries: entries,
    sips: sips,
    localPhotoPathsByGoalId: photos,
    now: now,
    includeClosed: true,
  );
});

/// Open (`closedAt == null`) savings goals (`Goals` tab & `"Give it a job"`).
final v3ActiveSavingGoalReadModelsProvider =
    Provider<List<V3GoalReadModel>>((ref) {
  return ref
      .watch(v3SavingGoalReadModelsProvider)
      .where((g) => !g.isClosed)
      .toList(growable: false);
});

/// Single goal read model by `goalId` (`One goal` page, `V3.6a` item 5).
final v3SavingGoalByIdProvider =
    Provider.family<V3GoalReadModel?, String>((ref, goalId) {
  final goals = ref.watch(v3SavingGoalReadModelsProvider);
  for (final g in goals) {
    if (g.id == goalId) return g;
  }
  return null;
});

/// Holdings per saving kind (`Portfolio` tab, sorted by worth descending,
/// `V3.6a` item 5).
final v3HoldingsByKindProvider = Provider<List<V3HoldingByKind>>((ref) {
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final values = ref.watch(v3FilteredSavingValuesProvider);
  final sips = ref.watch(v3SavingSipsProvider);
  final now = ref.watch(homeClockNowProvider);
  return computeHoldingsByKind(
    kindRows: kindRows,
    entries: entries,
    values: values,
    sips: sips,
    now: now,
  );
});

/// Single holding read model by `kindKey` (`One kind up close` page, `V3.6a`
/// item 5 — returns an empty `V3HoldingByKind` when the kind exists with ₹0).
/// The growth line under a holding's Worth now (V3.16h); follows the view
/// through the filtered values and the holding.
final v3HoldingGrowthForKindProvider =
    Provider.family<V3HoldingGrowth, String>((ref, kindKey) {
  return computeHoldingGrowth(
    holding: ref.watch(v3HoldingForKindProvider(kindKey)),
    values: ref.watch(v3FilteredSavingValuesProvider),
    now: ref.watch(homeClockNowProvider),
  );
});

final v3HoldingForKindProvider =
    Provider.family<V3HoldingByKind, String>((ref, kindKey) {
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final values = ref.watch(v3FilteredSavingValuesProvider);
  final sips = ref.watch(v3SavingSipsProvider);
  final now = ref.watch(homeClockNowProvider);
  final all = computeHoldingsByKind(
    kindRows: kindRows,
    entries: entries,
    values: values,
    sips: sips,
    now: now,
    includeEmptyKinds: true,
  );
  for (final h in all) {
    if (h.kindKey == kindKey) return h;
  }
  final resolved = resolveSavingKindForKey(kindKey, kindRows);
  return V3HoldingByKind(
    kind: resolved,
    grossPutInPaise: 0,
    usedPaise: 0,
    netPutInPaise: 0,
    worthNowPaise: 0,
    grownPaise: 0,
    grownPct: 0.0,
    latestTypedValue: null,
    worthFallsBackToPutIn: false,
    heldWithSummary: '',
    entries: const <LocalSavingEntry>[],
    activeSips: const <ResolvedSavingSip>[],
  );
});

/// Household `Who put it in` split (`You` vs `Ancy`) across all visible saving
/// entries (`V3.6a` item 5).
final v3SavingWhoPutInProvider = Provider<V3WhoPutInBreakdown>((ref) {
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final now = ref.watch(homeClockNowProvider);
  // From the viewer's side: `you` is the person holding the phone (`V3.15a`).
  return computeWhoPutInBreakdown(entries: entries, now: now)
      .forViewerRole(ref.watch(v3ViewerCommitmentRoleProvider));
});

/// Per-goal `Who put it in` split (`You` vs `Ancy`), from the viewer's side.
final v3GoalWhoPutInProvider =
    Provider.family<V3WhoPutInBreakdown, String>((ref, goalId) {
  final goalModel = ref.watch(v3SavingGoalByIdProvider(goalId));
  return (goalModel?.whoPutIn ?? V3WhoPutInBreakdown.zero)
      .forViewerRole(ref.watch(v3ViewerCommitmentRoleProvider));
});

// =============================================================================
// 3. V3.6b SAVINGS MATHS PROVIDERS (`Portfolio`, `Saved from pay`, `Projection`,
//    `Goals`, `Emergency fund`, `Coming up`, `History`, `Money figures`)
// =============================================================================

/// Complete [V3PortfolioSummary] (put in, used, worth now, grown, active kind
/// count, `"Values from ..."`).
final v3PortfolioSummaryProvider = Provider<V3PortfolioSummary>((ref) {
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final values = ref.watch(v3FilteredSavingValuesProvider);
  final sips = ref.watch(v3SavingSipsProvider);
  final now = ref.watch(homeClockNowProvider);
  return computePortfolioSummary(
    kindRows: kindRows,
    entries: entries,
    values: values,
    sips: sips,
    now: now,
  );
});

/// Monthly [V3SavedFromPaySummary] (`"4% of pay. 10% would be ₹51K a month."` /
/// `"no pay set"`) for a `'YYYY-MM'` [month].
final v3SavedFromPayForMonthProvider =
    Provider.family<V3SavedFromPaySummary, String>((ref, month) {
  final income = ref.watch(v3IncomeFiguresForMonthProvider(month));
  final sips = ref.watch(v3SavingSipsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final extra = ref.watch(v3ExtraAllocatedForMonthProvider(month));
  return computeSavedFromPay(
    month: month,
    regularPay: income.regularPay,
    sips: sips,
    payments: payments,
    entries: entries,
    extraAllocatedPerMonth: extra,
  );
});

/// Current calendar month's [V3SavedFromPaySummary].
final v3CurrentMonthSavedFromPayProvider = Provider<V3SavedFromPaySummary>((ref) {
  final month = formatSavingMonthKey(ref.watch(homeClockNowProvider));
  return ref.watch(v3SavedFromPayForMonthProvider(month));
});

/// Long-horizon 8% monthly compounding [V3SavingsProjection] to the December
/// four years on (`"₹20.3L by Dec ’30"`).
final v3SavingsProjectionProvider = Provider<V3SavingsProjection>((ref) {
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final values = ref.watch(v3FilteredSavingValuesProvider);
  final sips = ref.watch(v3SavingSipsProvider);
  final now = ref.watch(homeClockNowProvider);
  return computeSavingsProjection(
    kindRows: kindRows,
    entries: entries,
    values: values,
    sips: sips,
    now: now,
  );
});

/// Complete worked-out [V3GoalMaths] across all goals (open and closed).
final v3GoalsMathsProvider = Provider<List<V3GoalMaths>>((ref) {
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final sips = ref.watch(v3SavingSipsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final now = ref.watch(homeClockNowProvider);
  final photos =
      ref.watch(v3GoalLocalPhotoPathsProvider).value ?? const <String, String>{};
  return computeAllGoalsMaths(
    goals: goals,
    entries: entries,
    sips: sips,
    payments: payments,
    now: now,
    localPhotoPathsByGoalId: photos,
    includeClosed: true,
  );
});

/// Open (`closedAt == null`) [V3GoalMaths] items for the `Goals` tab.
final v3ActiveGoalsMathsProvider = Provider<List<V3GoalMaths>>((ref) {
  return ref
      .watch(v3GoalsMathsProvider)
      .where((g) => !g.isClosed)
      .toList(growable: false);
});

/// Single [V3GoalMaths] by `goalId`.
final v3GoalMathsByIdProvider =
    Provider.family<V3GoalMaths?, String>((ref, goalId) {
  final all = ref.watch(v3GoalsMathsProvider);
  for (final g in all) {
    if (g.id == goalId) return g;
  }
  return null;
});

/// Household [V3MonthlyEssentials] (`bills + EMIs + Groceries budget / 3-month avg`).
final v3MonthlyEssentialsProvider = Provider<V3MonthlyEssentials>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final currentMonth = formatSavingMonthKey(now);
  final bills = ref.watch(v3MoneyBillsForMonthProvider(currentMonth));
  final loans = ref.watch(v3MoneyLoansForMonthProvider(currentMonth));
  final monthBudget = ref.watch(v3BudgetForMonthProvider(currentMonth));
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  return computeMonthlyEssentials(
    billsPerMonth: bills.total,
    emisPerMonth: loans.emisPerMonth,
    monthBudget: monthBudget,
    allDayToDaySpends: allSpends,
    now: now,
    timeZoneOffset: tzOffset,
  );
});

/// Worked-out [V3EmergencyFundSummary] (`null` when no open emergency fund goal exists).
final v3EmergencyFundSummaryProvider = Provider<V3EmergencyFundSummary?>((ref) {
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final essentials = ref.watch(v3MonthlyEssentialsProvider);
  final now = ref.watch(homeClockNowProvider);
  final hasPartner = ref.watch(activeHomeHasPartnerProvider);
  return computeEmergencyFundSummary(
    goals: goals,
    entries: entries,
    essentials: essentials,
    now: now,
    hasPartner: hasPartner,
  );
});

/// Enriched [V3ComingUpSummary] for this month and next (`"Wed 25 Nov · ₹29,000"`).
final v3ComingUpSummaryProvider = Provider<V3ComingUpSummary>((ref) {
  final sips = ref.watch(v3SavingSipsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final now = ref.watch(homeClockNowProvider);
  return computeComingUpSummary(
    sips: sips,
    payments: payments,
    entries: entries,
    goals: goals,
    kindRows: kindRows,
    now: now,
  );
});

/// Enriched [V3ComingUpSummary] scoped to a single saving `kindKey`.
final v3ComingUpForKindProvider =
    Provider.family<V3ComingUpSummary, String>((ref, kindKey) {
  final sips = ref.watch(v3SavingSipsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final now = ref.watch(homeClockNowProvider);
  return computeComingUpSummary(
    sips: sips,
    payments: payments,
    entries: entries,
    goals: goals,
    kindRows: kindRows,
    now: now,
    kindKeyFilter: kindKey,
  );
});

/// One-time / brought-in savings maturing inside `'YYYY-MM'` [month].
final v3MaturingSavingsForMonthProvider =
    Provider.family<List<V3MaturingSavingItem>, String>((ref, month) {
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  return computeMaturingSavingsInMonth(
    month: month,
    entries: entries,
    kindRows: kindRows,
    goals: goals,
  );
});

/// Newest-first monthly [V3SavingHistoryMonthGroup] list across all of Savings.
final v3SavingHistoryGroupsProvider =
    Provider<List<V3SavingHistoryMonthGroup>>((ref) {
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final sips = ref.watch(v3SavingSipsProvider);
  final now = ref.watch(homeClockNowProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final partnerName = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : 'Ancy';
  return computeSavingHistoryByMonth(
    entries: entries,
    goals: goals,
    kindRows: kindRows,
    sips: sips,
    now: now,
    partnerName: partnerName,
  );
});

/// Newest-first monthly [V3SavingHistoryMonthGroup] list filtered to a single `kindKey`.
final v3SavingHistoryGroupsForKindProvider =
    Provider.family<List<V3SavingHistoryMonthGroup>, String>((ref, kindKey) {
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final sips = ref.watch(v3SavingSipsProvider);
  final now = ref.watch(homeClockNowProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final partnerName = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : 'Ancy';
  return computeSavingHistoryByMonth(
    entries: entries,
    goals: goals,
    kindRows: kindRows,
    sips: sips,
    now: now,
    kindKeyFilter: kindKey,
    partnerName: partnerName,
  );
});

/// Complete [V3MoneyPageSavingsFigures] (`Saved`, `Where the pay goes`,
/// `Saved so far`) for `'YYYY-MM'` [month] (`V3.6b` item 9).
final v3MoneyPageSavingsFiguresForMonthProvider =
    Provider.family<V3MoneyPageSavingsFigures, String>((ref, month) {
  final now = ref.watch(homeClockNowProvider);
  final sips = ref.watch(v3SavingSipsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  final kindRows = ref.watch(v3FilteredSavingKindRowsProvider);
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  final values = ref.watch(v3FilteredSavingValuesProvider);
  final income = ref.watch(v3IncomeFiguresForMonthProvider(month));
  final bills = ref.watch(v3MoneyBillsForMonthProvider(month));
  final loans = ref.watch(v3MoneyLoansForMonthProvider(month));
  final budget = ref.watch(v3BudgetForMonthProvider(month));
  final extra = ref.watch(v3ExtraAllocatedForMonthProvider(month));

  return computeMoneyPageSavingsFigures(
    month: month,
    now: now,
    sips: sips,
    payments: payments,
    goals: goals,
    kindRows: kindRows,
    entries: entries,
    values: values,
    regularPay: income.regularPay,
    bills: bills.total,
    loans: loans.emisPerMonth,
    spendBudget: budget.effectiveTotal,
    extraAllocatedPerMonth: extra,
  );
});

/// Launcher for `V3.6g`'s `"Bring in what you have"` 3-step flow (Savings
/// day one card 01, the Portfolio tab's last row, and `"Already investing?
/// Bring it all in →"` on `V3SavingSheet`). Tests override it.
typedef V3BringInFlowLauncher = Future<void> Function(BuildContext context);

final v3BringInFlowLauncherProvider = Provider<V3BringInFlowLauncher?>((ref) {
  return (context) => openBringInFlow(context);
});

/// Deduplicated recent `'one_time'` saving entries (newest `onDate` first) for
/// the `+` picker's `"Add again"` section (`486:11897` & `time.js:556`).
final v3RepeatableOneTimeSavingsProvider =
    Provider<List<LocalSavingEntry>>((ref) {
  final entries = ref.watch(v3FilteredSavingEntriesProvider);
  if (entries.isEmpty) return const <LocalSavingEntry>[];

  final seenKeys = <String>{};
  final repeatable = <LocalSavingEntry>[];
  for (final e in entries) {
    if (e.source != SavingEntrySource.oneTime.wireValue) continue;
    if (savingAmountInPaise(e.amount) <= 0) continue;
    final dedupeKey = (e.goalRef != null && e.goalRef!.trim().isNotEmpty)
        ? 'goal:${e.goalRef!.trim()}'
        : 'kind:${e.kindKey.trim().toLowerCase()}:${e.heldWith.trim().toLowerCase()}';
    if (seenKeys.add(dedupeKey)) {
      repeatable.add(e);
    }
  }
  return List<LocalSavingEntry>.unmodifiable(repeatable);
});

/// Every missed by-you SIP instalment, oldest first (`V3.6f` item 2). The
/// missed-saving card shows the first; the next takes its place once acted on.
final v3MissedSavingItemsProvider = Provider<List<V3ComingUpSipItem>>((ref) {
  return computeMissedSavingItems(
    sips: ref.watch(v3SavingSipsProvider),
    payments: ref.watch(v3FilteredCommitmentPaymentsProvider),
    entries: ref.watch(v3FilteredSavingEntriesProvider),
    goals: ref.watch(v3FilteredSavingGoalRowsProvider),
    now: ref.watch(homeClockNowProvider),
  );
});

/// The instalment of SIP [subscriptionId] due on [dueOn] as of now, for a
/// notification tap (`V3.6f` item 4), or `null` when the SIP is gone.
V3ComingUpSipItem? findSavingSipItem(
  WidgetRef ref, {
  required String subscriptionId,
  required String dueOn,
}) {
  if (!isValidCommitmentDateKey(dueOn)) return null;
  final sip = ref
      .read(v3SavingSipsProvider)
      .where((s) => s.subscriptionId == subscriptionId)
      .firstOrNull;
  if (sip == null) return null;
  final now = ref.homeNow();
  final today = DateTime(now.year, now.month, now.day);
  final thisMonth = formatSavingMonthKey(today);
  final goals = ref.read(v3FilteredSavingGoalRowsProvider);
  return buildSavingSipItemForMonth(
    sip: sip,
    month: dueOn.substring(0, 7),
    todayKey: formatSavingDateKey(today),
    thisMonth: thisMonth,
    nextMonth: addCommitmentMonths(thisMonth, 1),
    paymentByKey: <String, LocalCommitmentPayment>{
      for (final p in ref.read(v3FilteredCommitmentPaymentsProvider))
        '${p.subscriptionId}|${p.dueOn}': p,
    },
    sipEntryByKey: <String, LocalSavingEntry>{
      for (final e in ref.read(v3FilteredSavingEntriesProvider))
        if (e.subscriptionRef != null && e.dueOn != null)
          '${e.subscriptionRef}|${e.dueOn}': e,
    },
    goalNameById: <String, String>{for (final g in goals) g.id: g.name},
  );
}
