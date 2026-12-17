import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/notifications/notification_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart';
import '../savings/saving_providers.dart'
    show v3FilteredSavingGoalRowsProvider, v3FilteredSavingPlansProvider;
import 'account_maths.dart';
import 'account_reminders.dart';
import '../view/partner_words.dart';

// =============================================================================
// 1. BASE STREAM & FILTERED LIST PROVIDERS (`V3.5a` item 6)
// =============================================================================

/// Streams all [LocalAccount] rows (active and stopped) in the active home,
/// excluding accounts currently in the `3.2 s` deferred undo window
/// (`PendingDeleteKind.account`).
final activeHomeAccountsProvider = StreamProvider<List<LocalAccount>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalAccount>>.value(const <LocalAccount>[]);
  }
  final db = ref.watch(appDatabaseProvider);
  try {
    return watchWithoutPendingDeletes<LocalAccount>(
      ref: ref,
      kind: PendingDeleteKind.account,
      source: db.watchAccounts(activeId),
      idOf: (a) => a.id,
    );
  } on UnimplementedError {
    return Stream<List<LocalAccount>>.value(const <LocalAccount>[]);
  }
});

/// Streams all [LocalStatementCheck] rows belonging to accounts in the active
/// home.
final activeHomeStatementChecksProvider =
    StreamProvider<List<LocalStatementCheck>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalStatementCheck>>.value(
      const <LocalStatementCheck>[],
    );
  }
  final db = ref.watch(appDatabaseProvider);
  try {
    return db.watchStatementChecksForHome(activeId);
  } on UnimplementedError {
    return Stream<List<LocalStatementCheck>>.value(
      const <LocalStatementCheck>[],
    );
  }
});

/// Synchronous list of [LocalAccount] rows in the active home excluding
/// pending deletes.
final v3FilteredAccountsProvider = Provider<List<LocalAccount>>((ref) {
  final accounts =
      ref.watch(activeHomeAccountsProvider).value ?? const <LocalAccount>[];
  final pendingIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.account));
  if (pendingIds.isEmpty || accounts.isEmpty) {
    return accounts;
  }
  return accounts
      .where((a) => !pendingIds.contains(a.id))
      .toList(growable: false);
});

/// Synchronous list of [LocalStatementCheck] rows in the active home excluding
/// checks belonging to pending-deleted accounts.
final v3FilteredStatementChecksProvider =
    Provider<List<LocalStatementCheck>>((ref) {
  final checks = ref.watch(activeHomeStatementChecksProvider).value ??
      const <LocalStatementCheck>[];
  final pendingAccountIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.account));
  if (pendingAccountIds.isEmpty || checks.isEmpty) {
    return checks;
  }
  return checks
      .where((c) => !pendingAccountIds.contains(c.accountId))
      .toList(growable: false);
});

/// Filtered active-home expenses excluding `PendingDeleteKind.expense`.
final _v3AccountsFilteredExpensesProvider = Provider<List<LocalExpense>>((ref) {
  final expenses =
      ref.watch(activeHomeExpensesProvider).value ?? const <LocalExpense>[];
  final pendingIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.expense));
  if (pendingIds.isEmpty || expenses.isEmpty) {
    return expenses;
  }
  return expenses
      .where((e) => !pendingIds.contains(e.id))
      .toList(growable: false);
});

/// Filtered active-home incomes excluding `PendingDeleteKind.income`.
final _v3AccountsFilteredIncomesProvider = Provider<List<LocalIncome>>((ref) {
  final incomes =
      ref.watch(activeHomeIncomesProvider).value ?? const <LocalIncome>[];
  final pendingIds =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.income));
  if (pendingIds.isEmpty || incomes.isEmpty) {
    return incomes;
  }
  return incomes
      .where((i) => !pendingIds.contains(i.id))
      .toList(growable: false);
});

// =============================================================================
// 2. VIEW MODELS FOR ACCOUNTS LIST, ONE ACCOUNT & CARD CYCLE (`V3.5a` item 6)
// =============================================================================

/// Rich read model for a single bank account or credit card (`486:33983`,
/// `486:34073`, `486:34200`).
@immutable
class V3AccountListEntry {
  final LocalAccount account;
  final AccountKind kind;
  final String displayLabel;
  final bool isPartnerOwned;

  /// `'You'` for the viewer's accounts, or `"Ancy's"` / `"<Partner>'s"` for the
  /// partner's accounts (`486:33983`).
  final String ownerBadgeLabel;

  final AccountLinkCounts linkCounts;

  // Card-only fields (`kind == AccountKind.card`):
  final CardNextStatementSchedule? cardSchedule;
  final CardCycleSummary? currentCycleSummary;
  final CardStatementInStatus? statementInStatus;
  final CardCycleSummary? statementCycleSummary;

  // Bank-only fields (`kind == AccountKind.bank`):
  final String? bankPlanningMonth;
  final BankMonthAutoDebitsSummary? bankAutoDebits;

  const V3AccountListEntry({
    required this.account,
    required this.kind,
    required this.displayLabel,
    required this.isPartnerOwned,
    required this.ownerBadgeLabel,
    required this.linkCounts,
    this.cardSchedule,
    this.currentCycleSummary,
    this.statementInStatus,
    this.statementCycleSummary,
    this.bankPlanningMonth,
    this.bankAutoDebits,
  });

  String get id => account.id;
  bool get isBank => kind == AccountKind.bank;
  bool get isCard => kind == AccountKind.card;
  bool get isStopped => account.closedAt != null;

  /// V3.21r: a bank account held by both of you (`is_joint`, schema v25).
  bool get isJoint => isBank && account.isJoint == true;
  bool get isStatementIn => statementInStatus?.isIn ?? false;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3AccountListEntry &&
          account == other.account &&
          kind == other.kind &&
          displayLabel == other.displayLabel &&
          isPartnerOwned == other.isPartnerOwned &&
          ownerBadgeLabel == other.ownerBadgeLabel &&
          linkCounts == other.linkCounts &&
          cardSchedule == other.cardSchedule &&
          currentCycleSummary == other.currentCycleSummary &&
          statementInStatus == other.statementInStatus &&
          statementCycleSummary == other.statementCycleSummary &&
          bankPlanningMonth == other.bankPlanningMonth &&
          bankAutoDebits == other.bankAutoDebits;

  @override
  int get hashCode => Object.hash(
        account,
        kind,
        displayLabel,
        isPartnerOwned,
        ownerBadgeLabel,
        linkCounts,
        cardSchedule,
        currentCycleSummary,
        statementInStatus,
        statementCycleSummary,
        bankPlanningMonth,
        bankAutoDebits,
      );
}

/// Complete overview for `More -> Accounts and cards` (`486:33983`) and Home's
/// statement-in / bank top-up nudges.
@immutable
class V3AccountsOverview {
  final List<V3AccountListEntry> allEntries;
  final List<V3AccountListEntry> activeBankEntries;
  final List<V3AccountListEntry> activeCardEntries;
  final List<V3AccountListEntry> stoppedEntries;
  final int totalCardsSoFarPaise;

  V3AccountsOverview({
    required List<V3AccountListEntry> allEntries,
    required List<V3AccountListEntry> activeBankEntries,
    required List<V3AccountListEntry> activeCardEntries,
    required List<V3AccountListEntry> stoppedEntries,
    required this.totalCardsSoFarPaise,
  })  : allEntries = List<V3AccountListEntry>.unmodifiable(allEntries),
        activeBankEntries =
            List<V3AccountListEntry>.unmodifiable(activeBankEntries),
        activeCardEntries =
            List<V3AccountListEntry>.unmodifiable(activeCardEntries),
        stoppedEntries = List<V3AccountListEntry>.unmodifiable(stoppedEntries);

  bool get isEmpty => allEntries.isEmpty;
  bool get hasActiveBanks => activeBankEntries.isNotEmpty;
  bool get hasActiveCards => activeCardEntries.isNotEmpty;
  bool get hasStoppedAccounts => stoppedEntries.isNotEmpty;

  double get totalCardsSoFar => totalCardsSoFarPaise / 100.0;

  List<LocalAccount> get activeBanks =>
      activeBankEntries.map((e) => e.account).toList(growable: false);

  List<LocalAccount> get activeCards =>
      activeCardEntries.map((e) => e.account).toList(growable: false);

  List<LocalAccount> get stoppedAccounts =>
      stoppedEntries.map((e) => e.account).toList(growable: false);

  /// Active cards whose most recent past statement is `"in"` and awaiting check.
  List<V3AccountListEntry> get cardsWithStatementIn => activeCardEntries
      .where((e) => e.isStatementIn)
      .toList(growable: false);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3AccountsOverview &&
          totalCardsSoFarPaise == other.totalCardsSoFarPaise &&
          listEquals(allEntries, other.allEntries);

  @override
  int get hashCode => Object.hash(
        totalCardsSoFarPaise,
        Object.hashAll(allEntries),
      );
}

/// Complete cycle + statement-check read model for a single credit card
/// (`486:34073` & `486:34128`).
@immutable
class V3CardCycleDetails {
  final LocalAccount card;
  final CardNextStatementSchedule schedule;
  final CardCycleSummary currentCycle;
  final CardStatementInStatus statementInStatus;
  final CardCycleSummary lastPassedCycle;
  final List<LocalStatementCheck> checks;

  V3CardCycleDetails({
    required this.card,
    required this.schedule,
    required this.currentCycle,
    required this.statementInStatus,
    required this.lastPassedCycle,
    required List<LocalStatementCheck> checks,
  }) : checks = List<LocalStatementCheck>.unmodifiable(checks);

  bool get isStatementIn => statementInStatus.isIn;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3CardCycleDetails &&
          card == other.card &&
          schedule == other.schedule &&
          currentCycle == other.currentCycle &&
          statementInStatus == other.statementInStatus &&
          lastPassedCycle == other.lastPassedCycle &&
          listEquals(checks, other.checks);

  @override
  int get hashCode => Object.hash(
        card,
        schedule,
        currentCycle,
        statementInStatus,
        lastPassedCycle,
        Object.hashAll(checks),
      );
}

// =============================================================================
// 3. PUBLIC PROVIDERS FOR V3.5b–V3.5g (`V3.5a` item 6)
// =============================================================================

bool isPartnerOwnedAccount({
  required LocalAccount account,
  required String? currentUserId,
  required String? partnerUserId,
  required String? homeCreatorId,
}) {
  final owner = account.ownerUserId.trim();
  if (owner.isEmpty) return false;
  if (partnerUserId != null && partnerUserId.isNotEmpty && owner == partnerUserId) {
    return true;
  }
  final viewerId = currentUserId ?? homeCreatorId;
  if (viewerId != null && viewerId.isNotEmpty) {
    return owner != viewerId && owner != 'local_user';
  }
  return false;
}

/// Goal id to goal name, so a bank's SIP rows read as their goal
/// (`"Emergency fund · SIP"`, `486:34200`, `V3.6i` item 6).
final v3BankSavingGoalNamesProvider = Provider<Map<String, String>>((ref) {
  final goals = ref.watch(v3FilteredSavingGoalRowsProvider);
  return <String, String>{for (final g in goals) g.id: g.name};
});

/// Full [V3AccountsOverview] for the active home.
final v3AccountsOverviewProvider = Provider<V3AccountsOverview>((ref) {
  final savingPlans = ref.watch(v3FilteredSavingPlansProvider);
  final savingGoalNames = ref.watch(v3BankSavingGoalNamesProvider);
  final accounts = ref.watch(v3FilteredAccountsProvider);
  final checks = ref.watch(v3FilteredStatementChecksProvider);
  final expenses = ref.watch(_v3AccountsFilteredExpensesProvider);
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final incomes = ref.watch(_v3AccountsFilteredIncomesProvider);
  final incomeAmounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final incomeReceipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
  final currentUserId = ref.watch(authProvider.select((a) => a.value?.id));
  final partnerProfile = ref.watch(partnerProfileProvider);
  final partnerName = partnerProfile.displayName.trim().isNotEmpty
      ? partnerProfile.displayName.trim()
      : kYourPartner;

  // Pre-group linked records once in O(N) so 15+ accounts never re-scan 400+
  // household rows repeatedly.
  final expensesByAccountId = <String, List<LocalExpense>>{};
  for (final exp in expenses) {
    final refId = exp.accountRef;
    if (refId != null && refId.isNotEmpty) {
      (expensesByAccountId[refId] ??= <LocalExpense>[]).add(exp);
    }
  }
  final subsByAccountId = <String, List<LocalSubscription>>{};
  for (final sub in subscriptions) {
    final refId = sub.accountRef;
    if (refId != null && refId.isNotEmpty) {
      (subsByAccountId[refId] ??= <LocalSubscription>[]).add(sub);
    }
  }
  final incomesByAccountId = <String, List<LocalIncome>>{};
  for (final inc in incomes) {
    final refId = inc.accountRef;
    if (refId != null && refId.isNotEmpty) {
      (incomesByAccountId[refId] ??= <LocalIncome>[]).add(inc);
    }
  }
  final checksByAccountId = <String, List<LocalStatementCheck>>{};
  for (final chk in checks) {
    (checksByAccountId[chk.accountId] ??= <LocalStatementCheck>[]).add(chk);
  }

  final allEntries = <V3AccountListEntry>[];
  final activeBanks = <V3AccountListEntry>[];
  final activeCards = <V3AccountListEntry>[];
  final stopped = <V3AccountListEntry>[];
  var cardsTotalPaise = 0;

  for (final acc in accounts) {
    final kind = AccountKind.tryFromWire(acc.kind);
    if (kind == null) continue;

    final accExpenses =
        expensesByAccountId[acc.id] ?? const <LocalExpense>[];
    final accSubs = subsByAccountId[acc.id] ?? const <LocalSubscription>[];
    final accIncomes = incomesByAccountId[acc.id] ?? const <LocalIncome>[];
    final accChecks =
        checksByAccountId[acc.id] ?? const <LocalStatementCheck>[];

    final partnerOwned = isPartnerOwnedAccount(
      account: acc,
      currentUserId: currentUserId,
      partnerUserId: partnerProfile.userId,
      homeCreatorId: homeCreatorId,
    );
    final ownerBadge = partnerOwned ? "$partnerName's" : 'You';
    final displayLabel = formatAccountDisplayLabel(
      nickname: acc.nickname,
      last4: acc.last4,
    );
    final linkCounts = computeAccountLinkCounts(
      accountId: acc.id,
      expenses: accExpenses,
      subscriptions: accSubs,
      incomes: accIncomes,
      homeCreatorId: homeCreatorId,
    );

    V3AccountListEntry entry;
    if (kind == AccountKind.card) {
      final stmtDay = (acc.statementDay ?? 1).clamp(0, 31);
      final schedule = computeCardNextStatement(
        statementDay: stmtDay,
        dueDay: acc.dueDay,
        today: now,
      );
      final currentSummary = computeCardCycleSummary(
        card: acc,
        cycle: schedule.currentCycle,
        expenses: accExpenses,
        subscriptions: accSubs,
        payments: payments,
        today: now,
        timeZoneOffset: tzOffset,
        homeCreatorId: homeCreatorId,
      );
      final stmtIn = evaluateCardStatementIn(
        card: acc,
        today: now,
        checks: accChecks,
        expenses: accExpenses,
        subscriptions: accSubs,
        payments: payments,
        timeZoneOffset: tzOffset,
      );
      final stmtSummary = stmtIn.statementCycle == null
          ? null
          : computeCardCycleSummary(
              card: acc,
              cycle: stmtIn.statementCycle!,
              expenses: accExpenses,
              subscriptions: accSubs,
              payments: payments,
              today: now,
              timeZoneOffset: tzOffset,
              homeCreatorId: homeCreatorId,
            );
      entry = V3AccountListEntry(
        account: acc,
        kind: kind,
        displayLabel: displayLabel,
        isPartnerOwned: partnerOwned,
        ownerBadgeLabel: ownerBadge,
        linkCounts: linkCounts,
        cardSchedule: schedule,
        currentCycleSummary: currentSummary,
        statementInStatus: stmtIn,
        statementCycleSummary: stmtSummary,
      );
      if (acc.closedAt == null) {
        cardsTotalPaise += currentSummary.totalPaise;
      }
    } else {
      final planMonth = resolveBankPlanningMonth(
        account: acc,
        subscriptions: accSubs,
        payments: payments,
        today: now,
        timeZoneOffset: tzOffset,
        homeCreatorId: homeCreatorId,
        savingPlans: savingPlans,
      );
      final bankSummary = computeBankAutoDebitsForMonth(
        account: acc,
        month: planMonth,
        subscriptions: accSubs,
        payments: payments,
        incomes: accIncomes,
        incomeAmounts: incomeAmounts,
        incomeReceipts: incomeReceipts,
        today: now,
        timeZoneOffset: tzOffset,
        homeCreatorId: homeCreatorId,
        savingPlans: savingPlans,
        savingGoalNames: savingGoalNames,
      );
      entry = V3AccountListEntry(
        account: acc,
        kind: kind,
        displayLabel: displayLabel,
        isPartnerOwned: partnerOwned,
        ownerBadgeLabel: ownerBadge,
        linkCounts: linkCounts,
        bankPlanningMonth: planMonth,
        bankAutoDebits: bankSummary,
      );
    }

    allEntries.add(entry);
    if (entry.isStopped) {
      stopped.add(entry);
    } else if (entry.isBank) {
      activeBanks.add(entry);
    } else {
      activeCards.add(entry);
    }
  }

  return V3AccountsOverview(
    allEntries: allEntries,
    activeBankEntries: activeBanks,
    activeCardEntries: activeCards,
    stoppedEntries: stopped,
    totalCardsSoFarPaise: cardsTotalPaise,
  );
});

/// The overview as a person's view shows it (`V3.15f`, change 36): that
/// person's accounts and cards. The data has no joint accounts yet (every
/// account has one owner), so there are no shared ones to add. [viewer] is
/// `true` for the phone owner's view. Card totals follow.
V3AccountsOverview accountsInView(
  V3AccountsOverview overview, {
  required bool viewer,
}) {
  // V3.21r (change 09): a joint account shows in both people's views.
  bool keep(V3AccountListEntry e) => e.isJoint || e.isPartnerOwned != viewer;
  final cards = overview.activeCardEntries.where(keep).toList();
  return V3AccountsOverview(
    allEntries: overview.allEntries.where(keep).toList(),
    activeBankEntries: overview.activeBankEntries.where(keep).toList(),
    activeCardEntries: cards,
    stoppedEntries: overview.stoppedEntries.where(keep).toList(),
    totalCardsSoFarPaise: cards.fold<int>(
      0,
      (sum, e) => sum + (e.currentCycleSummary?.totalPaise ?? 0),
    ),
  );
}

/// Ordered list of all [V3AccountListEntry] items in the active home (`V3.5a`
/// item 6: *"accounts list"*).
final v3AccountsListProvider = Provider<List<V3AccountListEntry>>((ref) {
  return ref.watch(v3AccountsOverviewProvider.select((o) => o.allEntries));
});

/// Looks up a single [V3AccountListEntry] by `accountId` (`V3.5a` item 6:
/// *"one account"*).
final v3AccountByIdProvider =
    Provider.family<V3AccountListEntry?, String>((ref, accountId) {
  final all = ref.watch(v3AccountsListProvider);
  for (final entry in all) {
    if (entry.id == accountId) return entry;
  }
  return null;
});

/// Looks up the raw [LocalAccount] row by `accountId` (active or stopped).
final v3RawAccountByIdProvider =
    Provider.family<LocalAccount?, String>((ref, accountId) {
  final accounts = ref.watch(v3FilteredAccountsProvider);
  for (final acc in accounts) {
    if (acc.id == accountId) return acc;
  }
  return null;
});

/// Full cycle & statement-check details for card `accountId` (`V3.5a` item 6:
/// *"a card's cycle"*).
final v3CardCycleProvider =
    Provider.family<V3CardCycleDetails?, String>((ref, accountId) {
  final card = ref.watch(v3RawAccountByIdProvider(accountId));
  if (card == null || card.kind != AccountKind.card.wireValue) {
    return null;
  }
  final checks = ref.watch(v3FilteredStatementChecksProvider);
  final expenses = ref.watch(_v3AccountsFilteredExpensesProvider);
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);

  final cardExpenses =
      expenses.where((e) => e.accountRef == card.id).toList(growable: false);
  final cardSubs = subscriptions
      .where((s) => s.accountRef == card.id)
      .toList(growable: false);
  final cardChecks =
      checks.where((c) => c.accountId == card.id).toList(growable: false);

  final stmtDay = (card.statementDay ?? 1).clamp(0, 31);
  final schedule = computeCardNextStatement(
    statementDay: stmtDay,
    dueDay: card.dueDay,
    today: now,
  );
  final currentCycle = computeCardCycleSummary(
    card: card,
    cycle: schedule.currentCycle,
    expenses: cardExpenses,
    subscriptions: cardSubs,
    payments: payments,
    today: now,
    timeZoneOffset: tzOffset,
    homeCreatorId: homeCreatorId,
  );
  final lastWindow = computeLastPassedCardCycle(
    statementDay: stmtDay,
    today: now,
  );
  final lastSummary = computeCardCycleSummary(
    card: card,
    cycle: lastWindow,
    expenses: cardExpenses,
    subscriptions: cardSubs,
    payments: payments,
    today: now,
    timeZoneOffset: tzOffset,
    homeCreatorId: homeCreatorId,
  );
  final stmtIn = evaluateCardStatementIn(
    card: card,
    today: now,
    checks: cardChecks,
    expenses: cardExpenses,
    subscriptions: cardSubs,
    payments: payments,
    timeZoneOffset: tzOffset,
  );

  return V3CardCycleDetails(
    card: card,
    schedule: schedule,
    currentCycle: currentCycle,
    statementInStatus: stmtIn,
    lastPassedCycle: lastSummary,
    checks: cardChecks,
  );
});

/// Computes a card's [CardCycleSummary] for the cycle containing an arbitrary
/// [date].
final v3CardCycleForDateProvider = Provider.family<CardCycleSummary?,
    ({String accountId, DateTime date})>((ref, args) {
  final card = ref.watch(v3RawAccountByIdProvider(args.accountId));
  if (card == null || card.kind != AccountKind.card.wireValue) {
    return null;
  }
  final expenses = ref.watch(_v3AccountsFilteredExpensesProvider);
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);

  final cardExpenses =
      expenses.where((e) => e.accountRef == card.id).toList(growable: false);
  final cardSubs = subscriptions
      .where((s) => s.accountRef == card.id)
      .toList(growable: false);
  final cycle = computeCardCycleForDate(
    statementDay: (card.statementDay ?? 1).clamp(0, 31),
    date: args.date,
  );
  return computeCardCycleSummary(
    card: card,
    cycle: cycle,
    expenses: cardExpenses,
    subscriptions: cardSubs,
    payments: payments,
    today: now,
    timeZoneOffset: tzOffset,
    homeCreatorId: homeCreatorId,
  );
});

/// Computes a bank account's [BankMonthAutoDebitsSummary] in its upcoming
/// planning month (`V3.5a` item 6: *"a bank's auto-debits"*).
final v3BankAutoDebitsProvider =
    Provider.family<BankMonthAutoDebitsSummary?, String>((ref, accountId) {
  final bank = ref.watch(v3RawAccountByIdProvider(accountId));
  if (bank == null || bank.kind != AccountKind.bank.wireValue) return null;
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final incomes = ref.watch(_v3AccountsFilteredIncomesProvider);
  final incomeAmounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final incomeReceipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);

  final bankSubs = subscriptions
      .where((s) => s.accountRef == bank.id)
      .toList(growable: false);
  final bankIncomes =
      incomes.where((i) => i.accountRef == bank.id).toList(growable: false);
  final savingPlans = ref.watch(v3FilteredSavingPlansProvider);
  final planMonth = resolveBankPlanningMonth(
    account: bank,
    subscriptions: bankSubs,
    payments: payments,
    today: now,
    timeZoneOffset: tzOffset,
    homeCreatorId: homeCreatorId,
    savingPlans: savingPlans,
  );
  return computeBankAutoDebitsForMonth(
    account: bank,
    month: planMonth,
    subscriptions: bankSubs,
    payments: payments,
    incomes: bankIncomes,
    incomeAmounts: incomeAmounts,
    incomeReceipts: incomeReceipts,
    today: now,
    timeZoneOffset: tzOffset,
    homeCreatorId: homeCreatorId,
    savingPlans: savingPlans,
    savingGoalNames: ref.watch(v3BankSavingGoalNamesProvider),
  );
});

/// Computes a bank account's [BankMonthAutoDebitsSummary] for any explicit
/// `'YYYY-MM'` `month`.
final v3BankAutoDebitsForMonthProvider = Provider.family<
    BankMonthAutoDebitsSummary?,
    ({String accountId, String month})>((ref, args) {
  final account = ref.watch(v3RawAccountByIdProvider(args.accountId));
  if (account == null || account.kind != AccountKind.bank.wireValue) {
    return null;
  }
  if (!isValidAccountMonthKey(args.month)) {
    return null;
  }
  final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
  final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
  final incomes = ref.watch(_v3AccountsFilteredIncomesProvider);
  final incomeAmounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final incomeReceipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);

  return computeBankAutoDebitsForMonth(
    account: account,
    month: args.month,
    subscriptions: subscriptions,
    payments: payments,
    incomes: incomes,
    incomeAmounts: incomeAmounts,
    incomeReceipts: incomeReceipts,
    today: now,
    timeZoneOffset: tzOffset,
    homeCreatorId: homeCreatorId,
    savingPlans: ref.watch(v3FilteredSavingPlansProvider),
    savingGoalNames: ref.watch(v3BankSavingGoalNamesProvider),
  );
});

/// Builds the ordered account/card chip row for `(place, selectedAccountId)`,
/// always ending with the trailing `"+ Add account"` chip (`V3.5a` item 6).
final v3AccountChipsProvider = Provider.family<List<V3AccountChipEntry>,
    ({AccountChipPlace place, String? selectedAccountId})>((ref, args) {
  final accounts = ref.watch(v3FilteredAccountsProvider);
  return buildAccountChipsForPlace(
    place: args.place,
    accounts: accounts,
    selectedAccountId: args.selectedAccountId,
  );
});

/// Synchronizes scheduled local account & card reminders for the active viewer
/// (`V3.5f` item 4). Safe no-op in isolated tests without a live DB/service.
Future<void> syncActiveHomeAccountReminders(WidgetRef ref) async {
  try {
    final homeId = ref.read(activeHomeIdProvider);
    if (homeId == null || homeId.isEmpty) return;
    final header = ref.read(v3HomeHeaderProvider);
    final authUserId = ref.read(authProvider).value?.id;
    final creatorId = ref.read(v3SafeActiveHomeCreatorIdProvider);
    final viewerUserId = header.currentUserId ?? authUserId ?? creatorId ?? '';
    if (viewerUserId.isEmpty) return;
    final partnerUserId =
        header.partnerUserId ?? ref.read(partnerProfileProvider).userId;
    final homeName = ref.read(activeHomeProvider).value?.name ?? 'Home';
    final symbol = ref.read(currencyPreferenceProvider).symbol;
    final now = ref.homeNow();
    final tzOffset = ref.read(homeTimeZoneOffsetProvider);
    final prefs = ref.read(accountReminderPreferencesProvider);

    await ref.read(notificationServiceProvider).syncAccountReminders(
          accounts: ref.read(v3FilteredAccountsProvider),
          checks: ref.read(v3FilteredStatementChecksProvider),
          expenses: ref.read(_v3AccountsFilteredExpensesProvider),
          subscriptions: ref.read(v3FilteredSubscriptionsProvider),
          payments: ref.read(v3FilteredCommitmentPaymentsProvider),
          savingPlans: ref.read(v3FilteredSavingPlansProvider),
          viewerUserId: viewerUserId,
          partnerUserId: partnerUserId,
          homeCreatorId: creatorId,
          now: now,
          timeZoneOffset: tzOffset,
          homeId: homeId,
          homeName: homeName,
          currencySymbol: symbol,
          preferencesOverride: prefs,
        );
  } catch (_) {}
}
