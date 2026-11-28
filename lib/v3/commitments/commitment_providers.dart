import 'dart:async';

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
import '../money/money_providers.dart';
import '../shell/v3_shell_flag.dart';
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

/// Current-month [BillsOverviewSummary] filtered by [v3SelectedBillsTabProvider].
final v3CurrentBillsPageOverviewProvider =
    Provider<BillsOverviewSummary>((ref) {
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

/// Device-local preference for `"Your plan"` radio choice (`Smallest first` /
/// `Costliest first`, `V3.4b` item 5 & `V3.4e` item 5).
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

/// Complete [LoansOverviewSummary] reading v17 commitments, payments, and
/// regular pay from `V3.3b` ([v3CurrentMonthIncomeFiguresProvider]).
final v3LoansOverviewProvider = Provider<LoansOverviewSummary>((ref) {
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final regularPay = ref.watch(
    v3CurrentMonthIncomeFiguresProvider.select((f) => f.regularPay),
  );
  final sortMode = ref.watch(v3SelectedLoanSortProvider);
  final planStrategy = ref.watch(v3SelectedLoanPlanStrategyProvider);
  final extra = ref.watch(v3SelectedLoanExtraChipProvider);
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
    sortMode: sortMode,
    planStrategy: planStrategy,
    selectedExtra: extra.toDouble(),
    viewerLabel: 'You',
    partnerLabel: partnerLabel,
    timeZoneOffset: tzOffset,
    homeCreatorId: homeCreatorId,
  );
});

/// Live [LoanPlanComparison] from [v3LoansOverviewProvider].
final v3LoanPlanComparisonProvider = Provider<LoanPlanComparison>((ref) {
  return ref.watch(v3LoansOverviewProvider.select((o) => o.plan));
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
    v3LoansOverviewProvider.select((o) => o.runningLoans),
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
    v3LoansOverviewProvider.select((o) => o.runningLoans),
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
      final now = ref.read(homeClockNowProvider);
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

      return result;
    } finally {
      _inFlight = false;
    }
  }
}
