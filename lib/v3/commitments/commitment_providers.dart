import '../view/v3_view_scope.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/notifications/notification_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_actions.dart';
import '../home/v3_home_data.dart';
import '../bills/v3_all_bills_paid_celebration.dart';
import '../loans/v3_loan_celebrations.dart';
import '../money/money_providers.dart';
import '../shell/v3_shell_flag.dart';
import 'bills_celebration_maths.dart';
import 'bills_maths.dart';
import 'commitment_backfill.dart';
import 'commitment_data.dart';
import 'commitment_due_maths.dart';
import 'loans_maths.dart';

// =============================================================================
// 1. FILTERED PAYMENTS & SHARED DUE / MISSED PROVIDERS (`V3.4b` item 7)
// =============================================================================

/// Active-home [LocalCommitmentPayment] rows excluding commitments currently in
/// the `3.2 s` deferred undo window (`PendingDeleteKind.commitment`).
final v3FilteredCommitmentPaymentsProvider =
    Provider<List<LocalCommitmentPayment>>((ref) {
  final payments = ref.watch(activeHomeCommitmentPaymentsProvider).value ??
      const <LocalCommitmentPayment>[];
  final pendingSubIds = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.commitment),
  );
  if (pendingSubIds.isEmpty || payments.isEmpty) {
    return payments;
  }
  return payments
      .where((p) => !pendingSubIds.contains(p.subscriptionId))
      .toList(growable: false);
});

/// Safely reads `LocalHomes.createdBy` for the active home, returning `null`
/// on lightweight `Fake` test databases that do not implement SQLite `select`.
final v3SafeActiveHomeCreatorIdProvider = Provider<String?>((ref) {
  try {
    return ref.watch(activeHomeProvider.select((h) => h.value?.createdBy));
  } on UnimplementedError {
    return null;
  }
});

/// Resolves the current signed-in viewer's [CommitmentWhoPays] role (`'you'` vs
/// `'ancy'`) relative to `LocalHomes.createdBy`.
final v3ViewerCommitmentRoleProvider = Provider<CommitmentWhoPays>((ref) {
  final currentUserId = ref.watch(authProvider.select((a) => a.value?.id)) ??
      ref.watch(v3HomeHeaderProvider.select((h) => h.currentUserId));
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  if (currentUserId == null ||
      currentUserId.isEmpty ||
      homeCreatorId == null ||
      homeCreatorId.isEmpty) {
    return CommitmentWhoPays.you;
  }
  return currentUserId == homeCreatorId
      ? CommitmentWhoPays.you
      : CommitmentWhoPays.ancy;
});

/// Shared [CommitmentsDueSnapshot] (`V3.4b` item 7) read by Home's missed-payment
/// card, the Bills page, the Loans page, Reminders, and auto-marking.
final v3CommitmentsDueProvider = Provider<CommitmentsDueSnapshot>((ref) {
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);

  return evaluateCommitmentsDueAndMissed(
    subscriptions: subscriptions,
    payments: payments,
    now: now,
    timeZoneOffset: tzOffset,
    homeCreatorId: homeCreatorId,
  );
});

/// Viewer-scoped [CommitmentsDueSnapshot] where `missedItems` includes only
/// `'manual'` items payable by the local viewer (`'you'` or `'both'`).
final v3ViewerCommitmentsDueProvider = Provider<CommitmentsDueSnapshot>((ref) {
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final viewerRole = ref.watch(v3ViewerCommitmentRoleProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);

  return evaluateCommitmentsDueAndMissed(
    subscriptions: subscriptions,
    payments: payments,
    now: now,
    timeZoneOffset: tzOffset,
    viewerRole: viewerRole,
    onlyMissedWhenPayableByViewer: true,
    homeCreatorId: homeCreatorId,
  );
});

/// `true` when at least one active `'auto'` bill, subscription, or loan has an
/// unmarked due date on or before today (`V3.4b` item 8), excluding cycles
/// undone in this session.
final v3HasPendingAutoPaymentsProvider = Provider<bool>((ref) {
  final subsAsync = ref.watch(activeHomeSubscriptionsProvider);
  final paysAsync = ref.watch(activeHomeCommitmentPaymentsProvider);
  if (subsAsync.isLoading || paysAsync.isLoading) return false;
  final undoneKeys = ref.watch(v3UndoneAutoPaymentKeysProvider);
  final autoDue = ref.watch(
    v3CommitmentsDueProvider.select((s) => s.autoDueItems),
  );
  if (autoDue.isEmpty) return false;
  if (undoneKeys.isEmpty) return true;
  return autoDue.any(
    (i) => !undoneKeys.contains('${i.subscription.id}_${i.dueOn}'),
  );
});

// =============================================================================
// 2. BILLS PROVIDERS (`V3.4b` items 2 & 3)
// =============================================================================

/// Selected filter chip on the Bills page (`All`, `Monthly bills`, `Subscriptions`).
class V3SelectedBillsTabNotifier extends Notifier<BillsTabFilter> {
  @override
  BillsTabFilter build() => BillsTabFilter.all;

  void select(BillsTabFilter tab) {
    if (state != tab) state = tab;
  }
}

final v3SelectedBillsTabProvider =
    NotifierProvider<V3SelectedBillsTabNotifier, BillsTabFilter>(
  V3SelectedBillsTabNotifier.new,
);

/// Full [BillsOverviewSummary] for `'YYYY-MM'` [month] under `All` bills & subscriptions.
final v3BillsOverviewForMonthProvider =
    Provider.family<BillsOverviewSummary, String>((ref, month) {
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  final hasMissedAny = ref.watch(
    v3CommitmentsDueProvider.select((d) => d.missedCount > 0),
  );

  return computeBillsOverview(
    subscriptions: subscriptions,
    payments: payments,
    month: month,
    now: now,
    tab: BillsTabFilter.all,
    timeZoneOffset: tzOffset,
    hasHigherPriorityNudge: hasMissedAny,
    homeCreatorId: homeCreatorId,
  );
});

/// Current-month [BillsOverviewSummary] filtered by [v3SelectedBillsTabProvider],
/// in the tab's view (`V3.15d`: a person's bills and their part of the joint
/// ones).
final v3CurrentBillsPageOverviewProvider =
    Provider<BillsOverviewSummary>((ref) {
  final scope = ref.watch(v3ViewScopeProvider);
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final today = resolveCommitmentToday(now, timeZoneOffset: tzOffset);
  final currentMonth = formatCommitmentMonthKey(today);
  final tab = ref.watch(v3SelectedBillsTabProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  final hasMissedAny = ref.watch(
    v3CommitmentsDueProvider.select((d) => d.missedCount > 0),
  );

  return computeBillsOverview(
    subscriptions: subscriptions,
    payments: payments,
    month: currentMonth,
    now: now,
    tab: tab,
    timeZoneOffset: tzOffset,
    hasHigherPriorityNudge: hasMissedAny,
    homeCreatorId: homeCreatorId,
    share: scope.isTogether ? null : scope.commitment,
  );
});

/// Active `"Still using?"` subscription check card (`null` when none due or
/// suppressed by a higher-priority missed payment).
final v3StillUsingSubscriptionNudgeProvider =
    Provider<SubscriptionStillUsingNudge?>((ref) {
  return ref.watch(
    v3CurrentBillsPageOverviewProvider.select((o) => o.stillUsingNudge),
  );
});

/// Current-month `"Yearly, set aside monthly"` summary.
final v3YearlyBillsSetAsideProvider =
    Provider<YearlyBillsSetAsideSummary>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final today = resolveCommitmentToday(now, timeZoneOffset: tzOffset);
  final currentMonth = formatCommitmentMonthKey(today);
  return ref.watch(
    v3BillsOverviewForMonthProvider(currentMonth)
        .select((o) => o.yearlySetAside),
  );
});

// =============================================================================
// 3. LOANS, PLAN & CLOSE EARLY PROVIDERS (`V3.4b` items 4, 5 & 6)
// =============================================================================

/// Device-local preference for All loans / Close early sort chip
/// (`By who / Ends first / Biggest`, `V3.4b` item 4 & `V3.4f` item 3).
class V3SelectedLoanSortNotifier extends Notifier<LoanSortMode> {
  static const String prefKeyPrefix = 'v3_loan_sort_mode_';
  static final Map<String, LoanSortMode> _cache = <String, LoanSortMode>{};

  static void resetTestState() => _cache.clear();

  @override
  LoanSortMode build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _cache[homeId];
    _hydrate(homeId);
    return cached ?? LoanSortMode.byWho;
  }

  Future<void> _hydrate(String homeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$prefKeyPrefix$homeId');
      if (raw == null) return;
      final parsed = LoanSortMode.values
          .where((m) => m.name == raw)
          .firstOrNull;
      if (parsed != null) {
        _cache[homeId] = parsed;
        if (ref.mounted && state != parsed) {
          state = parsed;
        }
      }
    } catch (_) {}
  }

  Future<void> select(LoanSortMode mode) async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    _cache[homeId] = mode;
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$prefKeyPrefix$homeId', mode.name);
    } catch (_) {}
  }
}

final v3SelectedLoanSortProvider =
    NotifierProvider<V3SelectedLoanSortNotifier, LoanSortMode>(
  V3SelectedLoanSortNotifier.new,
);

/// Per-session folded person groups on All loans (`486:18610` & `V3.4f` item 3:
/// *"fold state is per session"*). Kept strictly in-memory inside the active
/// [ProviderScope] (never persisted to `SharedPreferences`).
class V3FoldedLoanGroupsNotifier extends Notifier<Set<CommitmentWhoPays>> {
  final Map<String, Set<CommitmentWhoPays>> _byHome =
      <String, Set<CommitmentWhoPays>>{};

  @override
  Set<CommitmentWhoPays> build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    return _byHome[homeId] ?? const <CommitmentWhoPays>{};
  }

  void toggle(CommitmentWhoPays who) {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final next = Set<CommitmentWhoPays>.of(_byHome[homeId] ?? state);
    if (!next.remove(who)) {
      next.add(who);
    }
    final frozen = Set<CommitmentWhoPays>.unmodifiable(next);
    _byHome[homeId] = frozen;
    state = frozen;
  }

  void setFolded(Iterable<CommitmentWhoPays> folded) {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final frozen = Set<CommitmentWhoPays>.unmodifiable(folded);
    _byHome[homeId] = frozen;
    state = frozen;
  }
}

final v3FoldedLoanGroupsProvider =
    NotifierProvider<V3FoldedLoanGroupsNotifier, Set<CommitmentWhoPays>>(
  V3FoldedLoanGroupsNotifier.new,
);

/// Device-local plan order (`Smallest first` / `Costliest first`, `V3.4b`
/// item 5). V3.16c took its cards off Loans, so nothing sets it any more; the
/// loan-closed celebration still reads a saved pick.
class V3SelectedLoanPlanStrategyNotifier extends Notifier<LoanPlanStrategy> {
  static const String prefKeyPrefix = 'v3_loan_plan_strategy_';
  static final Map<String, LoanPlanStrategy> _cache =
      <String, LoanPlanStrategy>{};

  static void resetTestState() => _cache.clear();

  @override
  LoanPlanStrategy build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _cache[homeId];
    _hydrate(homeId);
    return cached ?? LoanPlanStrategy.smallestFirst;
  }

  Future<void> _hydrate(String homeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$prefKeyPrefix$homeId');
      if (raw == null) return;
      final parsed = LoanPlanStrategy.values
          .where((m) => m.name == raw)
          .firstOrNull;
      if (parsed != null) {
        _cache[homeId] = parsed;
        if (ref.mounted && state != parsed) {
          state = parsed;
        }
      }
    } catch (_) {}
  }

  Future<void> select(LoanPlanStrategy strategy) async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    _cache[homeId] = strategy;
    state = strategy;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$prefKeyPrefix$homeId', strategy.name);
    } catch (_) {}
  }
}

final v3SelectedLoanPlanStrategyProvider =
    NotifierProvider<V3SelectedLoanPlanStrategyNotifier, LoanPlanStrategy>(
  V3SelectedLoanPlanStrategyNotifier.new,
);

/// Selected `"PAY A BIT MORE"` extra chip (`0`, `2000`, `5000`, `10000`) on
/// the Loans overview (`V3.4b` item 5).
class V3SelectedLoanExtraChipNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void select(int extraRupees) {
    final clamped = extraRupees < 0 ? 0 : extraRupees;
    if (state != clamped) state = clamped;
  }
}

final v3SelectedLoanExtraChipProvider =
    NotifierProvider<V3SelectedLoanExtraChipNotifier, int>(
  V3SelectedLoanExtraChipNotifier.new,
);

/// Device-local plan-only rollover preference (`V3.4j` item 4:
/// *"'Put it on' is a plan setting only in the plan (rolls the freed EMI into
/// the next loan in the Loans overview's plan); it does not change a record"*).
class V3LoanPlanRolledClosedEmiNotifier extends Notifier<double> {
  static const String prefKeyPrefix = 'v3_loan_plan_rolled_emi_';
  static final Map<String, double> _cache = <String, double>{};

  static void resetTestState() => _cache.clear();

  @override
  double build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _cache[homeId];
    _hydrate(homeId);
    return cached ?? 0.0;
  }

  Future<void> _hydrate(String homeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getDouble('$prefKeyPrefix$homeId');
      if (raw == null) return;
      final clean = raw.isFinite && raw > 0 ? raw : 0.0;
      _cache[homeId] = clean;
      if (ref.mounted && state != clean) {
        state = clean;
      }
    } catch (_) {}
  }

  Future<void> setRolledEmi(double amount) async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final clean = amount.isFinite && amount > 0 ? amount : 0.0;
    _cache[homeId] = clean;
    state = clean;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (clean <= 0) {
        await prefs.remove('$prefKeyPrefix$homeId');
      } else {
        await prefs.setDouble('$prefKeyPrefix$homeId', clean);
      }
    } catch (_) {}
  }

  Future<void> addRolledEmi(double delta) {
    if (!delta.isFinite || delta <= 0) return Future<void>.value();
    return setRolledEmi(state + delta);
  }

  Future<void> subtractRolledEmi(double delta) {
    if (!delta.isFinite || delta <= 0) return Future<void>.value();
    return setRolledEmi(math.max(0.0, state - delta));
  }
}

final v3LoanPlanRolledClosedEmiProvider =
    NotifierProvider<V3LoanPlanRolledClosedEmiNotifier, double>(
  V3LoanPlanRolledClosedEmiNotifier.new,
);

/// Everything in [LoansOverviewSummary] that does not depend on the sort, the
/// plan strategy, the extra chip or the EMI rolled on from a closed loan. It is
/// the heavy part (every loan's schedule and what is due), so it is worked out
/// again only when the records, the clock or the pay change.
final v3LoansBaseOverviewProvider = Provider<LoansOverviewSummary>((ref) {
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final regularPay = ref.watch(
    v3CurrentMonthIncomeFiguresProvider.select((f) => f.regularPay),
  );
  final header = ref.watch(v3HomeHeaderProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : 'Ancy';

  return computeLoansOverview(
    subscriptions: subscriptions,
    payments: payments,
    now: now,
    regularPay: regularPay,
    viewerLabel: 'You',
    partnerLabel: partnerLabel,
    viewerRole: ref.watch(v3ViewerCommitmentRoleProvider),
    timeZoneOffset: tzOffset,
    homeCreatorId: homeCreatorId,
  );
});

/// Complete [LoansOverviewSummary] reading v17 commitments, payments, and
/// regular pay from `V3.3b` ([v3CurrentMonthIncomeFiguresProvider]). The sort,
/// the plan strategy, the extra chip and the rolled EMI are applied on top of
/// the heavy base, so changing them is cheap.
final v3LoansOverviewProvider = Provider<LoansOverviewSummary>((ref) {
  final base = ref.watch(v3LoansBaseOverviewProvider);
  final sortMode = ref.watch(v3SelectedLoanSortProvider);
  final extra = ref.watch(v3SelectedLoanExtraChipProvider);
  final rolledClosedEmi = ref.watch(v3LoanPlanRolledClosedEmiProvider);
  return base.withSortAndPlan(
    sortMode: sortMode,
    // Get loan-free sooner always pays least left first (V3.16c).
    planStrategy: LoanPlanStrategy.smallestFirst,
    selectedExtra: extra.toDouble(),
    rolledClosedEmi: rolledClosedEmi,
  );
});

/// Live [LoanPlanComparison] from [v3LoansOverviewProvider].
final v3LoanPlanComparisonProvider = Provider<LoanPlanComparison>((ref) {
  return ref.watch(v3LoansOverviewProvider.select((o) => o.plan));
});

/// [v3LoansBaseOverviewProvider] in the tab's view (`V3.15e`, change log 16):
/// a person's loans and their part of the joint ones, so Left to pay, the
/// lists, the charts and loan-free are that person's. The household one in
/// Together. Loans and All loans read this; Home, Close early and the sheets
/// keep the household one.
final v3ViewLoansBaseOverviewProvider = Provider<LoansOverviewSummary>((ref) {
  final scope = ref.watch(v3ViewScopeProvider);
  if (scope.isTogether) return ref.watch(v3LoansBaseOverviewProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : 'Ancy';
  return computeLoansOverview(
    subscriptions: ref.watch(v3FilteredSubscriptionsProvider),
    payments: ref.watch(v3FilteredCommitmentPaymentsProvider),
    now: ref.watch(homeClockNowProvider),
    regularPay: ref.watch(
      v3CurrentMonthIncomeFiguresProvider.select((f) => f.regularPay),
    ),
    viewerLabel: 'You',
    partnerLabel: partnerLabel,
    viewerRole: ref.watch(v3ViewerCommitmentRoleProvider),
    timeZoneOffset: ref.watch(homeTimeZoneOffsetProvider),
    homeCreatorId: ref.watch(v3SafeActiveHomeCreatorIdProvider),
    share: scope.commitment,
  );
});

/// [v3LoansOverviewProvider] in the tab's view. The sort, the folded groups,
/// the plan and the extra chip do not depend on the view, so they hold when it
/// changes (`V3.15e` item 4).
final v3ViewLoansOverviewProvider = Provider<LoansOverviewSummary>((ref) {
  if (ref.watch(v3ViewScopeProvider).isTogether) {
    return ref.watch(v3LoansOverviewProvider);
  }
  return ref.watch(v3ViewLoansBaseOverviewProvider).withSortAndPlan(
        sortMode: ref.watch(v3SelectedLoanSortProvider),
        planStrategy: LoanPlanStrategy.smallestFirst,
        selectedExtra: ref.watch(v3SelectedLoanExtraChipProvider).toDouble(),
        rolledClosedEmi: ref.watch(v3LoanPlanRolledClosedEmiProvider),
      );
});

/// [v3LoanPlanComparisonProvider] in the tab's view.
final v3ViewLoanPlanComparisonProvider = Provider<LoanPlanComparison>((ref) {
  return ref.watch(v3ViewLoansOverviewProvider.select((o) => o.plan));
});

/// Picked loan IDs on the Close early flow (`V3.4b` item 6 & `V3.4j`).
class V3CloseEarlyPickedIdsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  void setPicked(Iterable<String> ids) {
    state = Set<String>.unmodifiable(ids);
  }

  void toggle(String loanId) {
    final next = Set<String>.of(state);
    if (!next.remove(loanId)) {
      next.add(loanId);
    }
    state = Set<String>.unmodifiable(next);
  }

  void clear() {
    if (state.isNotEmpty) state = const <String>{};
  }
}

final v3CloseEarlyPickedIdsProvider =
    NotifierProvider<V3CloseEarlyPickedIdsNotifier, Set<String>>(
  V3CloseEarlyPickedIdsNotifier.new,
);

/// Live [CloseEarlySummary] recomputed as [v3CloseEarlyPickedIdsProvider] changes.
final v3CloseEarlySummaryProvider = Provider<CloseEarlySummary>((ref) {
  final runningLoans = ref.watch(
    v3ViewLoansOverviewProvider.select((o) => o.runningLoans),
  );
  final pickedIds = ref.watch(v3CloseEarlyPickedIdsProvider);
  final regularPay = ref.watch(
    v3CurrentMonthIncomeFiguresProvider.select((f) => f.regularPay),
  );
  return computeCloseEarlySummary(
    runningLoans: runningLoans,
    pickedLoanIds: pickedIds,
    regularPay: regularPay,
  );
});

/// Family provider computing [CloseEarlySummary] for any explicit set of loan IDs.
final v3CloseEarlyForIdsProvider =
    Provider.family<CloseEarlySummary, Set<String>>((ref, pickedIds) {
  final runningLoans = ref.watch(
    v3ViewLoansOverviewProvider.select((o) => o.runningLoans),
  );
  final regularPay = ref.watch(
    v3CurrentMonthIncomeFiguresProvider.select((f) => f.regularPay),
  );
  return computeCloseEarlySummary(
    runningLoans: runningLoans,
    pickedLoanIds: pickedIds,
    regularPay: regularPay,
  );
});

/// Device-local seen-set for the `"Loan closed"` whole-page celebration
/// (`V3.4j` item 4: shown at most once per closed loan).
class V3SeenLoanClosedIdsNotifier extends Notifier<Set<String>> {
  static const String prefKeyPrefix = 'v3_seen_loan_closed_ids_';
  static final Map<String, Set<String>> _cache = <String, Set<String>>{};

  static void resetTestState() => _cache.clear();

  @override
  Set<String> build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _cache[homeId];
    unawaited(_hydrate(homeId));
    return cached ?? const <String>{};
  }

  Future<Set<String>> ensureHydrated() async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    return _hydrate(homeId);
  }

  Future<Set<String>> _hydrate(String homeId) async {
    final existing = _cache[homeId];
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('$prefKeyPrefix$homeId');
      final merged = Set<String>.unmodifiable(<String>{
        ...?existing,
        ...?saved,
      });
      _cache[homeId] = merged;
      if (ref.mounted && state.length != merged.length) {
        state = merged;
      }
      return merged;
    } catch (_) {
      return existing ?? const <String>{};
    }
  }

  Future<void> markAllSeen(Iterable<String> loanIds) async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final next = Set<String>.unmodifiable(<String>{
      ...(_cache[homeId] ?? state),
      ...loanIds.where((id) => id.isNotEmpty),
    });
    _cache[homeId] = next;
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        '$prefKeyPrefix$homeId',
        next.toList(growable: false),
      );
    } catch (_) {}
  }
}

final v3SeenLoanClosedIdsProvider =
    NotifierProvider<V3SeenLoanClosedIdsNotifier, Set<String>>(
  V3SeenLoanClosedIdsNotifier.new,
);

/// Device-local seen-set for the `"Loan-free"` whole-page celebration
/// (`V3.4j` item 5: shown once when the last running loan closes).
class V3SeenLoanFreeKeysNotifier extends Notifier<Set<String>> {
  static const String prefKeyPrefix = 'v3_seen_loan_free_keys_';
  static final Map<String, Set<String>> _cache = <String, Set<String>>{};

  static void resetTestState() => _cache.clear();

  @override
  Set<String> build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _cache[homeId];
    unawaited(_hydrate(homeId));
    return cached ?? const <String>{};
  }

  Future<Set<String>> ensureHydrated() async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    return _hydrate(homeId);
  }

  Future<Set<String>> _hydrate(String homeId) async {
    final existing = _cache[homeId];
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('$prefKeyPrefix$homeId');
      final merged = Set<String>.unmodifiable(<String>{
        ...?existing,
        ...?saved,
      });
      _cache[homeId] = merged;
      if (ref.mounted && state.length != merged.length) {
        state = merged;
      }
      return merged;
    } catch (_) {
      return existing ?? const <String>{};
    }
  }

  Future<void> markSeen(String milestoneKey) async {
    if (milestoneKey.isEmpty) return;
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final next = Set<String>.unmodifiable(<String>{
      ...(_cache[homeId] ?? state),
      milestoneKey,
    });
    _cache[homeId] = next;
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        '$prefKeyPrefix$homeId',
        next.toList(growable: false),
      );
    } catch (_) {}
  }
}

final v3SeenLoanFreeKeysProvider =
    NotifierProvider<V3SeenLoanFreeKeysNotifier, Set<String>>(
  V3SeenLoanFreeKeysNotifier.new,
);

/// Device-local seen-set (one `'YYYY-MM'` key per month) for the `"All bills
/// paid"` whole-page celebration (`V3.4k` item 1: shown once, when the month's
/// last bill is marked paid, and never again for that month, even after Undo).
class V3SeenAllBillsPaidMonthsNotifier extends Notifier<Set<String>> {
  static const String prefKeyPrefix = 'v3_seen_all_bills_paid_months_';
  static final Map<String, Set<String>> _cache = <String, Set<String>>{};

  static void resetTestState() => _cache.clear();

  @override
  Set<String> build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _cache[homeId];
    unawaited(_hydrate(homeId));
    return cached ?? const <String>{};
  }

  Future<Set<String>> ensureHydrated() async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    return _hydrate(homeId);
  }

  Future<Set<String>> _hydrate(String homeId) async {
    final existing = _cache[homeId];
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('$prefKeyPrefix$homeId');
      final merged = Set<String>.unmodifiable(<String>{
        ...?existing,
        ...?saved,
      });
      _cache[homeId] = merged;
      if (ref.mounted && state.length != merged.length) {
        state = merged;
      }
      return merged;
    } catch (_) {
      return existing ?? const <String>{};
    }
  }

  Future<void> markSeen(String month) async {
    if (month.isEmpty) return;
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final next = Set<String>.unmodifiable(<String>{
      ...(_cache[homeId] ?? state),
      month,
    });
    _cache[homeId] = next;
    if (ref.mounted) state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        '$prefKeyPrefix$homeId',
        next.toList(growable: false),
      );
    } catch (_) {}
  }
}

final v3SeenAllBillsPaidMonthsProvider =
    NotifierProvider<V3SeenAllBillsPaidMonthsNotifier, Set<String>>(
  V3SeenAllBillsPaidMonthsNotifier.new,
);

/// Device-local map of actual payoff figures entered in `"Mark N as closed"`
/// (`V3.4j` item 2: *"asks what you really paid for each, defaulting to left to pay"*),
/// cleared on Undo / Reopen without writing skipped-month payment rows.
class V3LoanEarlyPayoffAmountsNotifier extends Notifier<Map<String, double>> {
  static const String prefKeyPrefix = 'v3_loan_early_payoff_amounts_';
  static final Map<String, Map<String, double>> _cache =
      <String, Map<String, double>>{};

  static void resetTestState() => _cache.clear();

  @override
  Map<String, double> build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _cache[homeId];
    unawaited(_hydrate(homeId));
    return cached ?? const <String, double>{};
  }

  Future<void> _hydrate(String homeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$prefKeyPrefix$homeId');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final parsed = <String, double>{};
      decoded.forEach((k, v) {
        final d = (v as num?)?.toDouble();
        if (k is String && d != null && d.isFinite && d > 0) {
          parsed[k] = d;
        }
      });
      final merged = Map<String, double>.unmodifiable(<String, double>{
        ...parsed,
        ...?_cache[homeId],
      });
      _cache[homeId] = merged;
      if (ref.mounted && state.length != merged.length) {
        state = merged;
      }
    } catch (_) {}
  }

  Future<void> recordPayoffs(Map<String, double> payoffs) async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final next = <String, double>{...(_cache[homeId] ?? state)};
    payoffs.forEach((id, amount) {
      if (id.isNotEmpty && amount.isFinite && amount > 0) {
        next[id] = amount;
      }
    });
    final frozen = Map<String, double>.unmodifiable(next);
    _cache[homeId] = frozen;
    state = frozen;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$prefKeyPrefix$homeId', jsonEncode(frozen));
    } catch (_) {}
  }

  Future<void> removeIds(Iterable<String> ids) async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final next = <String, double>{...(_cache[homeId] ?? state)};
    for (final id in ids) {
      next.remove(id);
    }
    final frozen = Map<String, double>.unmodifiable(next);
    _cache[homeId] = frozen;
    state = frozen;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (frozen.isEmpty) {
        await prefs.remove('$prefKeyPrefix$homeId');
      } else {
        await prefs.setString('$prefKeyPrefix$homeId', jsonEncode(frozen));
      }
    } catch (_) {}
  }
}

final v3LoanEarlyPayoffAmountsProvider =
    NotifierProvider<V3LoanEarlyPayoffAmountsNotifier, Map<String, double>>(
  V3LoanEarlyPayoffAmountsNotifier.new,
);

/// Active post-close confirmation card entry on All loans (`Figma 486:19708` /
/// `486:19825` `"3 loans closed"` with `"Close more"` + `"Undo"`).
@immutable
class V3JustClosedLoansBannerEntry {
  final JustClosedLoansNotice notice;
  final Future<void> Function()? onUndo;

  const V3JustClosedLoansBannerEntry({
    required this.notice,
    this.onUndo,
  });
}

class V3JustClosedLoansNoticeNotifier
    extends Notifier<V3JustClosedLoansBannerEntry?> {
  @override
  V3JustClosedLoansBannerEntry? build() => null;

  void show(JustClosedLoansNotice notice, {Future<void> Function()? onUndo}) {
    state = V3JustClosedLoansBannerEntry(notice: notice, onUndo: onUndo);
  }

  void clear() {
    if (state != null) state = null;
  }

  void clearIfLoanReopened(String loanId) {
    final current = state;
    if (current == null) return;
    if (current.notice.closedIds.contains(loanId)) {
      state = null;
    }
  }
}

final v3JustClosedLoansNoticeProvider = NotifierProvider<
    V3JustClosedLoansNoticeNotifier, V3JustClosedLoansBannerEntry?>(
  V3JustClosedLoansNoticeNotifier.new,
);

/// Per-session newly-added loan ID (`V3.4h` item 4 & Figma `486:21703`
/// `"JUST ADDED"` badge next to the new loan title on All loans / Loans).
class V3JustAddedLoanIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void markJustAdded(String? loanId) {
    if (state != loanId) state = loanId;
  }

  void clearIfMatches(String loanId) {
    if (state == loanId) state = null;
  }
}

final v3JustAddedLoanIdProvider =
    NotifierProvider<V3JustAddedLoanIdNotifier, String?>(
  V3JustAddedLoanIdNotifier.new,
);

// =============================================================================
// 4. AUTO-MARKING ON APP OPEN GATE (`V3.4b` item 8)
// =============================================================================

/// Runs [markDueAutoPayments] idempotently when the v3 shell opens (and when
/// the app resumes to foreground on a new day), showing a `3.2 s` Undo toast
/// (`"Marked N as paid · Undo"`) the first time auto-marking fires on a given
/// calendar day (`V3.4b` item 8 & Phase 4 decision 7).
abstract final class V3AutoPaymentOpenGate {
  static const String _kToastShownDayPrefix = 'v3_auto_paid_toast_day_';
  static final Set<String> _shownDayKeysMemory = <String>{};
  static bool _inFlight = false;

  /// Clears in-memory state between isolated widget tests.
  static void resetTestState() {
    _shownDayKeysMemory.clear();
    _inFlight = false;
  }

  /// Schedules a post-frame auto-mark pass when [v3ShellProvider] is enabled
  /// and [v3HasPendingAutoPaymentsProvider] reports due `'auto'` items.
  static void maybePresentPostFrame({
    required BuildContext context,
    required WidgetRef ref,
  }) {
    if (_inFlight) return;
    if (!ref.read(v3ShellProvider)) return;
    if (!ref.read(v3HasPendingAutoPaymentsProvider)) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      unawaited(runIfDue(context: context, ref: ref));
    });
  }

  /// Executes [markDueAutoPayments] and displays the Undo toast at most once
  /// per `(homeId, YYYY-MM-DD)` day.
  static Future<AutoMarkResult> runIfDue({
    required BuildContext context,
    required WidgetRef ref,
  }) async {
    if (_inFlight) return AutoMarkResult.empty();
    if (!ref.read(v3ShellProvider)) return AutoMarkResult.empty();
    final homeId = ref.read(activeHomeIdProvider);
    if (homeId == null || homeId.isEmpty) return AutoMarkResult.empty();

    _inFlight = true;
    try {
      final now = ref.homeNow();
      final tzOffset = ref.read(homeTimeZoneOffsetProvider);
      final pendingDeletes = ref.read(
        pendingDeleteIdsProvider(PendingDeleteKind.commitment),
      );
      final controller = ref.read(commitmentsControllerProvider);

      final result = await controller.markDueAutoPayments(
        now,
        homeIdOverride: homeId,
        timeZoneOffset: tzOffset,
        pendingDeleteIds: pendingDeletes,
      );

      // Keep upcoming commitment reminders in sync for the active viewer.
      try {
        final subs = ref.read(v3FilteredSubscriptionsProvider);
        final payments = ref.read(v3FilteredCommitmentPaymentsProvider);
        final viewerRole = ref.read(v3ViewerCommitmentRoleProvider);
        final creatorId = ref.read(v3SafeActiveHomeCreatorIdProvider);
        final symbol = ref.read(currencyPreferenceProvider).symbol;
        unawaited(
          ref.read(notificationServiceProvider).syncCommitmentReminders(
                subscriptions: subs,
                payments: payments,
                viewerRole: viewerRole,
                now: now,
                timeZoneOffset: tzOffset,
                homeCreatorId: creatorId,
                homeId: homeId,
                currencySymbol: symbol,
              ),
        );
      } catch (_) {}

      if (!result.didMarkAny || !context.mounted) {
        return result;
      }

      final today = resolveCommitmentToday(now, timeZoneOffset: tzOffset);
      final dayKey = '$homeId|${formatCommitmentDateKey(today)}';
      var alreadyToastedToday = _shownDayKeysMemory.contains(dayKey);
      if (!alreadyToastedToday) {
        try {
          final prefs = await SharedPreferences.getInstance();
          final savedDay = prefs.getString('$_kToastShownDayPrefix$homeId');
          if (savedDay == formatCommitmentDateKey(today)) {
            alreadyToastedToday = true;
            _shownDayKeysMemory.add(dayKey);
          } else {
            _shownDayKeysMemory.add(dayKey);
            await prefs.setString(
              '$_kToastShownDayPrefix$homeId',
              formatCommitmentDateKey(today),
            );
          }
        } catch (_) {
          _shownDayKeysMemory.add(dayKey);
        }
      }

      if (!alreadyToastedToday && context.mounted) {
        final cycleKeysToSkipOnUndo = <String>[
          for (final m in result.markedItems) '${m.subscriptionId}_${m.dueOn}',
        ];
        final undoneNotifier = ref.read(v3UndoneAutoPaymentKeysProvider.notifier);
        showV3OrLegacyUndoToast(
          context,
          message: result.countToastMessage,
          onUndo: () async {
            undoneNotifier.addAll(cycleKeysToSkipOnUndo);
            await result.undo();
          },
        );
      }

      final finishedLoanIds = <String>[
        for (final m in result.markedItems)
          if (m.didFinishLoan) m.subscriptionId,
      ];
      // Auto bills that settle the month's last bill: "Every bill is paid"
      // (once, queued behind any loan celebration; loans are filtered out).
      if (result.markedItems.isNotEmpty && context.mounted) {
        final billsContainer = ProviderScope.containerOf(context, listen: false);
        unawaited(
          V3BillsCelebrationPresenter.presentAfterBillsPaid(
            context: context,
            container: billsContainer,
            marks: <BillPaidMark>[
              for (final m in result.markedItems)
                (subscriptionId: m.subscriptionId, dueOn: m.dueOn),
            ],
          ),
        );
      }
      if (finishedLoanIds.isNotEmpty && context.mounted) {
        final container = ProviderScope.containerOf(context, listen: false);
        unawaited(
          V3LoanCelebrationPresenter.presentAfterLoanClose(
            context: context,
            container: container,
            closedLoanIds: finishedLoanIds,
          ),
        );
      }

      return result;
    } finally {
      _inFlight = false;
    }
  }
}

/// One person's EMIs a month and what is left on their part of the loans.
typedef V3LoansWhoPaysSide = ({double monthlyEmis, double leftToPay});

/// Who pays the EMIs, a month (`V3.15g`, change log 29): the phone owner's and
/// the partner's part of the household's loans, a joint loan half each (the
/// share rule of `V3.15e`), so the two add up to Together. Null without a
/// partner; the Loans page shows it in Together only.
final v3LoansWhoPaysProvider =
    Provider<({V3LoansWhoPaysSide viewer, V3LoansWhoPaysSide partner})?>(
        (ref) {
  final scopes = ref.watch(v3PersonViewScopesProvider);
  if (scopes == null) return null;
  final subs = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final now = ref.watch(homeClockNowProvider);
  final offset = ref.watch(homeTimeZoneOffsetProvider);
  final creatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  V3LoansWhoPaysSide side(V3ViewScope scope) {
    final o = computeLoansOverview(
      subscriptions: subs,
      payments: payments,
      now: now,
      timeZoneOffset: offset,
      homeCreatorId: creatorId,
      share: scope.commitment,
    );
    return (monthlyEmis: o.monthlyEmis, leftToPay: o.leftToPay);
  }

  return (viewer: side(scopes.viewer), partner: side(scopes.partner));
});
