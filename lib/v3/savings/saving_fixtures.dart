import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../sync/db/app_database.dart';
import '../accounts/account_fixtures.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_fixtures.dart';
import '../money/money_sources.dart';
import 'saving_models.dart';

/// All 12 deterministic savings scenarios required by `V3.6a` item 5 & Rule 5:
/// - Five canonical household states: [today], [dayOne], [missedPayment],
///   [overBudget], [monthEnd].
/// - Seven savings-specific states: [none], [goalsOnly], [sipsOnly],
///   [legacyUnconfiguredSips], [broughtInOnly], [oneGoalReached], [oneFundFull].
enum V3SavingsScenario {
  today,
  dayOne,
  missedPayment,
  overBudget,
  monthEnd,
  none,
  goalsOnly,
  sipsOnly,
  legacyUnconfiguredSips,
  broughtInOnly,
  oneGoalReached,
  oneFundFull,
}

/// Complete schema-v19 deterministic fixture for Savings, Goals, Portfolio,
/// Money, and Home (`V3.6a` item 5).
@immutable
class V3SavingsFixture {
  static const String homeId = V3CommitmentFixture.homeId;
  static const String viewerUserId = V3CommitmentFixture.viewerUserId;
  static const String partnerUserId = V3CommitmentFixture.partnerUserId;

  static const String emergencyGoalId = 'g1';
  static const String giftGoalId = 'g2';
  static const String goaGoalId = 'g3';

  static const String emergencySipId = 'sav_1';
  static const String goaSipId = 'sav_2';
  static const String giftSipId = 'sav_3';

  final V3SavingsScenario scenario;
  final V3AccountFixture accountBase;
  final List<LocalSavingKind> kindRows;
  final List<LocalSavingGoal> goals;
  final List<LocalSavingPlan> plans;
  final List<LocalSavingEntry> entries;
  final List<LocalSavingValue> values;
  final List<LocalSubscription> subscriptions;
  final List<LocalCommitmentPayment> payments;
  final Map<String, String> localGoalPhotoPaths;

  V3SavingsFixture({
    required this.scenario,
    required this.accountBase,
    required List<LocalSavingKind> kindRows,
    required List<LocalSavingGoal> goals,
    required List<LocalSavingPlan> plans,
    required List<LocalSavingEntry> entries,
    required List<LocalSavingValue> values,
    required List<LocalSubscription> subscriptions,
    required List<LocalCommitmentPayment> payments,
    Map<String, String> localGoalPhotoPaths = const <String, String>{},
  })  : kindRows = List<LocalSavingKind>.unmodifiable(kindRows),
        goals = List<LocalSavingGoal>.unmodifiable(goals),
        plans = List<LocalSavingPlan>.unmodifiable(plans),
        entries = List<LocalSavingEntry>.unmodifiable(entries),
        values = List<LocalSavingValue>.unmodifiable(values),
        subscriptions = List<LocalSubscription>.unmodifiable(subscriptions),
        payments = List<LocalCommitmentPayment>.unmodifiable(payments),
        localGoalPhotoPaths =
            Map<String, String>.unmodifiable(localGoalPhotoPaths);

  DateTime get now => accountBase.base.now;
  String get activeMonth => accountBase.base.activeMonth;
  LocalHome get home => accountBase.base.home;

  List<ResolvedSavingKind> get resolvedKinds => resolveSavingKinds(kindRows);

  List<ResolvedSavingSip> get resolvedSips => resolveAllSavingSips(
        subscriptions: subscriptions,
        plans: plans,
        kindRows: kindRows,
        homeCreatorId: home.createdBy,
      );

  List<V3GoalReadModel> get goalReadModels => computeGoalReadModels(
        goals: goals,
        entries: entries,
        sips: resolvedSips,
        localPhotoPathsByGoalId: localGoalPhotoPaths,
        now: now,
      );

  List<V3HoldingByKind> get holdingsByKind => computeHoldingsByKind(
        kindRows: kindRows,
        entries: entries,
        values: values,
        sips: resolvedSips,
        now: now,
      );

  V3WhoPutInBreakdown get whoPutIn =>
      computeWhoPutInBreakdown(entries: entries, now: now);

  V3SavingsMoneySource get savingsSource => V3SavingsMoneySource(
        sips: resolvedSips,
        payments: payments,
        goals: goals,
        kindRows: kindRows,
        entries: entries,
        values: values,
      );

  /// Self-contained Riverpod [Override]s that feed the raw Drift table stream
  /// providers directly so `v3SavingKindsProvider`, `v3SavingGoalReadModelsProvider`,
  /// `v3SavingSipsProvider`, `v3HoldingsByKindProvider`, `v3SavingWhoPutInProvider`,
  /// `v3MoneySavingsSourceProvider`, and `v3SavingsGoalsProvider` all run their
  /// real production logic without touching SQLite or platform channels.
  List<Override> providerOverrides({
    bool v3ShellEnabled = true,
    String? selectedMonth,
    MoneySavingsSource? savingsSourceOverride,
    List<MoneyGoalSummary>? savingsGoalsOverride,
    Set<String> pendingDeleteGoalIds = const <String>{},
    Set<String> pendingDeleteEntryIds = const <String>{},
    Set<String> pendingDeleteCommitmentIds = const <String>{},
    Set<String> pendingDeleteExpenseIds = const <String>{},
    Set<String> pendingDeleteAccountIds = const <String>{},
  }) {
    final adaptedCommitmentBase = V3CommitmentFixture(
      scenario: accountBase.base.scenario,
      now: accountBase.base.now,
      activeMonth: accountBase.base.activeMonth,
      home: accountBase.base.home,
      authUser: accountBase.base.authUser,
      viewerProfile: accountBase.base.viewerProfile,
      partnerProfile: accountBase.base.partnerProfile,
      hasPartner: accountBase.base.hasPartner,
      viewerAvatar: accountBase.base.viewerAvatar,
      partnerAvatar: accountBase.base.partnerAvatar,
      budgetRows: accountBase.base.budgetRows,
      expenses: accountBase.expenses,
      subscriptions: subscriptions,
      payments: payments,
      incomes: accountBase.incomes,
      incomeAmounts: accountBase.incomeAmounts,
      incomeReceipts: accountBase.incomeReceipts,
    );

    final filteredGoals = pendingDeleteGoalIds.isEmpty
        ? goals
        : goals
            .where((g) => !pendingDeleteGoalIds.contains(g.id))
            .toList(growable: false);
    final filteredEntries = pendingDeleteEntryIds.isEmpty
        ? entries
        : entries
            .where((e) => !pendingDeleteEntryIds.contains(e.id))
            .toList(growable: false);

    return adaptedCommitmentBase.providerOverrides(
      v3ShellEnabled: v3ShellEnabled,
      selectedMonth: selectedMonth,
      accounts: accountBase.accounts,
      statementChecks: accountBase.statementChecks,
      savingKinds: kindRows,
      savingGoalRows: filteredGoals,
      savingPlans: plans,
      savingEntries: filteredEntries,
      savingValues: values,
      localGoalPhotoPaths: localGoalPhotoPaths,
      overrideSavingsProviders: false,
      savingsSourceOverride: savingsSourceOverride,
      savingsGoalsOverride: savingsGoalsOverride,
      pendingDeleteExpenseIds: pendingDeleteExpenseIds,
      pendingDeleteCommitmentIds: pendingDeleteCommitmentIds,
      pendingDeleteAccountIds: pendingDeleteAccountIds,
      pendingDeleteSavingGoalIds: pendingDeleteGoalIds,
      pendingDeleteSavingEntryIds: pendingDeleteEntryIds,
    );
  }
}

/// Deterministic fixture factory for schema-v19 Savings (`V3.6a` item 5 &
/// Rule 5).
abstract final class V3SavingsFixtures {
  static V3SavingsFixture forScenario(V3SavingsScenario scenario) {
    return switch (scenario) {
      V3SavingsScenario.today => today(),
      V3SavingsScenario.dayOne => dayOne(),
      V3SavingsScenario.missedPayment => missedPayment(),
      V3SavingsScenario.overBudget => overBudget(),
      V3SavingsScenario.monthEnd => monthEnd(),
      V3SavingsScenario.none => none(),
      V3SavingsScenario.goalsOnly => goalsOnly(),
      V3SavingsScenario.sipsOnly => sipsOnly(),
      V3SavingsScenario.legacyUnconfiguredSips => legacyUnconfiguredSips(),
      V3SavingsScenario.broughtInOnly => broughtInOnly(),
      V3SavingsScenario.oneGoalReached => oneGoalReached(),
      V3SavingsScenario.oneFundFull => oneFundFull(),
    };
  }

  /// Five canonical household states (`Rule 5`).
  static List<V3SavingsFixture> allFiveStates() => <V3SavingsFixture>[
        today(),
        dayOne(),
        missedPayment(),
        overBudget(),
        monthEnd(),
      ];

  /// All 12 scenarios (`V3.6a` item 5).
  static List<V3SavingsFixture> allFixtures() =>
      V3SavingsScenario.values.map(forScenario).toList(growable: false);

  /// Alias for [today]: the household in frames `486:24091`, `486:23678`, and
  /// `486:24469` on `Wed 21 Oct 2026`:
  /// - `9` kinds (`Mutual funds ₹2,20,000 put in / ₹2,42,500 worth`,
  ///   `Indian stocks ₹1,00,000 / ₹1,10,000`, `PPF ₹70,000 @ 7.1%`,
  ///   `Fixed deposit ₹57,000 @ 7% · SBI`, `NPS ₹50,000 / ₹56,000`,
  ///   `International stocks ₹48,000 / ₹45,000`, `Gold ₹34,000 / ₹40,000`,
  ///   `Silver ₹10,000 / ₹12,000`, `Crypto ₹12,000 / ₹8,000`; `₹6,01,000` total
  ///   put in, zero `LocalSavingValues` rows on PPF or Fixed deposit).
  /// - `3` goals: `Emergency fund` (`₹1,80,000 / ₹3,00,000`, `60%`, `By May 2027`),
  ///   `Amma & Appa’s gift` (`₹27,500 / ₹40,000`, `69%`, `By Jan 2027`),
  ///   `Goa trip` (`₹0 / ₹50,000`, `0%`, `Starts 25 Nov`).
  /// - `3` SIPs: `sav_1` (`₹15,000` Auto, `Liquid fund`, `Emergency fund`),
  ///   `sav_2` (`₹10,000` Auto, `Nifty 50 index fund`, `Goa trip`, starts `25 Nov`),
  ///   `sav_3` (`₹4,000` By you, `Gold SIP`, `Amma & Appa’s gift`).
  /// - `10` months of SIP instalments (`Dec 2025`..`Sep 2026`) plus initial
  ///   holdings (`Nov 2025`), `10 Apr` (`₹7,500`), `9 Jul` (`₹20,000`), and the
  ///   exact September (`₹39,000`: `25 Sep ₹15K + 25 Sep ₹4K + 12 Sep ₹20K`)
  ///   and October (`₹10,000`: `2 Oct FD`) history in `486:24091`.
  /// - `Who put it in`: `You ₹3,32,000 (55%)`, `Ancy ₹2,69,000 (45%)`.
  static V3SavingsFixture household() => today();

  /// 1. **Today / Household** (`Wed 21 Oct 2026, 18:30`).
  static V3SavingsFixture today() {
    final accountBase = V3AccountFixtures.today();
    return _buildHouseholdAtState(
      scenario: V3SavingsScenario.today,
      accountBase: accountBase,
      includeOct25AutoSip: false,
      oct25GiftState: null,
    );
  }

  /// 2. **Day one** (`Mon 1 Jun 2026, 09:12`): brand-new household with zero
  /// goals, zero SIPs, zero entries, and zero values.
  static V3SavingsFixture dayOne({bool hasPartner = false}) {
    final accountBase = V3AccountFixtures.dayOne(hasPartner: hasPartner);
    return V3SavingsFixture(
      scenario: V3SavingsScenario.dayOne,
      accountBase: accountBase,
      kindRows: const <LocalSavingKind>[],
      goals: const <LocalSavingGoal>[],
      plans: const <LocalSavingPlan>[],
      entries: const <LocalSavingEntry>[],
      values: const <LocalSavingValue>[],
      subscriptions: accountBase.subscriptions,
      payments: accountBase.payments,
    );
  }

  /// 3. **Missed a payment / saving** (`Mon 26 Oct 2026, 09:40`, `486:25090` &
  /// `486:24632`): `sav_1` (`₹15,000` Auto) landed on `25 Oct` (`Emergency fund`
  /// at `₹1.95L`, `put in = ₹6,16,000`, `You ₹3,39,500 · 55%`,
  /// `Ancy ₹2,76,500 · 45%`), while `sav_3` (`₹4,000` By you for
  /// `Amma & Appa’s gift`) due `Sun 25 Oct` slipped unpaid.
  static V3SavingsFixture missedPayment() {
    final accountBase = V3AccountFixtures.missedPayment();
    return _buildHouseholdAtState(
      scenario: V3SavingsScenario.missedPayment,
      accountBase: accountBase,
      includeOct25AutoSip: true,
      oct25GiftState: CommitmentPaymentState.missed,
    );
  }

  /// 4. **Over budget** (`Fri 30 Oct 2026, 20:05`): October spends over budget
  /// (`₹52,340`), with both `25 Oct` SIP instalments put in.
  static V3SavingsFixture overBudget() {
    final accountBase = V3AccountFixtures.overBudget();
    return _buildHouseholdAtState(
      scenario: V3SavingsScenario.overBudget,
      accountBase: accountBase,
      includeOct25AutoSip: true,
      oct25GiftState: CommitmentPaymentState.paid,
    );
  }

  /// 5. **Month end** (`Sun 1 Nov 2026, 10:20`): start of November (`'2026-11'`),
  /// where all three SIPs (`₹15,000 + ₹10,000 + ₹4,000 = ₹29,000`) are active.
  static V3SavingsFixture monthEnd() {
    final accountBase = V3AccountFixtures.monthEnd();
    return _buildHouseholdAtState(
      scenario: V3SavingsScenario.monthEnd,
      accountBase: accountBase,
      includeOct25AutoSip: true,
      oct25GiftState: CommitmentPaymentState.paid,
    );
  }

  /// 6. **None at all** (`V3.6a` item 5): active household with spends, bills,
  /// loans, incomes, and accounts, and **zero** savings commitments, goals,
  /// entries, or values (`MoneySavingsSnapshot.noData`).
  static V3SavingsFixture none() {
    final accountBase = V3AccountFixtures.today();
    final subsWithoutSips = accountBase.subscriptions
        .where((s) => !isSavingSipSubscription(s, homeCreatorId: accountBase.base.home.createdBy))
        .toList(growable: false);
    return V3SavingsFixture(
      scenario: V3SavingsScenario.none,
      accountBase: accountBase,
      kindRows: const <LocalSavingKind>[],
      goals: const <LocalSavingGoal>[],
      plans: const <LocalSavingPlan>[],
      entries: const <LocalSavingEntry>[],
      values: const <LocalSavingValue>[],
      subscriptions: subsWithoutSips,
      payments: accountBase.payments,
    );
  }

  /// 7. **Goals only** (`V3.6a` item 5): three goals (`Emergency fund`,
  /// `Amma & Appa’s gift`, `Goa trip`), zero SIPs, zero entries, zero values.
  static V3SavingsFixture goalsOnly() {
    final full = today();
    final subsWithoutSips = full.subscriptions
        .where((s) => !isSavingSipSubscription(s, homeCreatorId: full.home.createdBy))
        .toList(growable: false);
    return V3SavingsFixture(
      scenario: V3SavingsScenario.goalsOnly,
      accountBase: full.accountBase,
      kindRows: const <LocalSavingKind>[],
      goals: full.goals,
      plans: const <LocalSavingPlan>[],
      entries: const <LocalSavingEntry>[],
      values: const <LocalSavingValue>[],
      subscriptions: subsWithoutSips,
      payments: full.accountBase.payments,
    );
  }

  /// 8. **SIPs only** (`V3.6a` item 5): three active SIPs (`sav_1`, `sav_2`,
  /// `sav_3` with `goalRef == null`), zero goals.
  static V3SavingsFixture sipsOnly() {
    final full = today();
    final ungoaledPlans = full.plans
        .map((p) => p.copyWith(goalRef: const Value<String?>(null)))
        .toList(growable: false);
    final sipOnlyEntries = full.entries
        .where((e) => e.source == SavingEntrySource.sip.wireValue)
        .map((e) => e.copyWith(goalRef: const Value<String?>(null)))
        .toList(growable: false);
    return V3SavingsFixture(
      scenario: V3SavingsScenario.sipsOnly,
      accountBase: full.accountBase,
      kindRows: full.kindRows,
      goals: const <LocalSavingGoal>[],
      plans: ungoaledPlans,
      entries: sipOnlyEntries,
      values: const <LocalSavingValue>[],
      subscriptions: full.subscriptions,
      payments: full.payments,
    );
  }

  /// 9. **Legacy unconfigured SIPs** (`V3.6a` item 1): the three existing
  /// savings commitments (`sav_1`, `sav_2`, `sav_3`) from `V3CommitmentFixtures`
  /// with **zero** `LocalSavingPlans` rows — reading as `"SIP, kind not set"`
  /// while still counting in `"Saved from pay"` (`₹29,000`) and `"Coming up"`.
  static V3SavingsFixture legacyUnconfiguredSips() {
    final accountBase = V3AccountFixtures.today();
    return V3SavingsFixture(
      scenario: V3SavingsScenario.legacyUnconfiguredSips,
      accountBase: accountBase,
      kindRows: const <LocalSavingKind>[],
      goals: const <LocalSavingGoal>[],
      plans: const <LocalSavingPlan>[],
      entries: const <LocalSavingEntry>[],
      values: const <LocalSavingValue>[],
      subscriptions: accountBase.subscriptions,
      payments: accountBase.payments,
    );
  }

  /// 10. **Brought-in only** (`V3.6a` item 5 & `486:26022`): four brought-in
  /// kinds (`Mutual funds ₹1,20,000 -> ₹1,04,000`,
  /// `Indian stocks ₹1,00,000 -> ₹92,000`, `Gold ₹56,000 -> ₹61,000`,
  /// `Crypto ₹44,000 -> ₹28,000`; `₹3,20,000` put in, `₹2,85,000` worth now),
  /// zero goals, zero SIPs.
  static V3SavingsFixture broughtInOnly() {
    final empty = none();
    final createdUtc = DateTime.utc(2026, 10, 21, 10, 0);
    const specs = <(String, String, double, double)>[
      ('mutual_funds', 'Groww', 120000, 104000),
      ('indian_stocks', 'Zerodha', 100000, 92000),
      ('gold', 'Digital gold', 56000, 61000),
      ('crypto', 'CoinDCX', 44000, 28000),
    ];
    final entries = <LocalSavingEntry>[];
    final values = <LocalSavingValue>[];
    for (var i = 0; i < specs.length; i++) {
      final (kindKey, heldWith, put, worth) = specs[i];
      entries.add(
        LocalSavingEntry(
          id: 'bi_entry_${i + 1}',
          homeId: V3SavingsFixture.homeId,
          kindKey: kindKey,
          heldWith: heldWith,
          amount: put,
          onDate: '2026-10-21',
          source: SavingEntrySource.bringIn.wireValue,
          subscriptionRef: null,
          dueOn: null,
          accountRef: null,
          goalRef: null,
          putInBy: SavingPutInBy.both.wireValue,
          maturesOn: null,
          note: null,
          createdAt: createdUtc,
          createdBy: V3SavingsFixture.viewerUserId,
        ),
      );
      values.add(
        LocalSavingValue(
          id: 'bi_val_${i + 1}',
          homeId: V3SavingsFixture.homeId,
          kindKey: kindKey,
          worth: worth,
          asOn: '2026-10-21',
          createdAt: createdUtc,
          createdBy: V3SavingsFixture.viewerUserId,
        ),
      );
    }

    return V3SavingsFixture(
      scenario: V3SavingsScenario.broughtInOnly,
      accountBase: empty.accountBase,
      kindRows: const <LocalSavingKind>[],
      goals: const <LocalSavingGoal>[],
      plans: const <LocalSavingPlan>[],
      entries: entries,
      values: values,
      subscriptions: empty.subscriptions,
      payments: empty.payments,
    );
  }

  /// 11. **One goal reached** (`V3.6a` item 5, `486:24808` & `486:26221`,
  /// `Mon 25 Jan 2027`): `Amma & Appa’s gift` reaches `₹40,000` (`You ₹7,500 · 19%`,
  /// `Ancy ₹32,500 · 81%`: `5 × ₹4,000` May–Sep + `3 × ₹4,000` Oct–Dec +
  /// `₹500` in Jan 2027 = `₹32,500` Ancy + `₹7,500` You = `₹40,000`,
  /// `reachedOn: '2027-01-25'`).
  static V3SavingsFixture oneGoalReached() {
    final base = today();
    final janNow = DateTime(2027, 1, 25, 10, 30);

    final extraEntries = <LocalSavingEntry>[];
    final extraPayments = <LocalCommitmentPayment>[];

    const extraGiftMonths = <(String, double)>[
      ('2026-10-25', 4000),
      ('2026-11-25', 4000),
      ('2026-12-25', 4000),
      ('2027-01-25', 500),
    ];
    for (final (dueOn, amt) in extraGiftMonths) {
      final dtUtc = DateTime.parse('${dueOn}T09:00:00Z');
      extraEntries.add(
        LocalSavingEntry(
          id: 'se_${V3SavingsFixture.giftSipId}_$dueOn',
          homeId: V3SavingsFixture.homeId,
          kindKey: 'gold',
          heldWith: '',
          amount: amt,
          onDate: dueOn,
          source: SavingEntrySource.sip.wireValue,
          subscriptionRef: V3SavingsFixture.giftSipId,
          dueOn: dueOn,
          accountRef: V3AccountFixture.bank7781Id,
          goalRef: V3SavingsFixture.giftGoalId,
          putInBy: SavingPutInBy.ancy.wireValue,
          maturesOn: null,
          note: null,
          createdAt: dtUtc,
          createdBy: V3SavingsFixture.partnerUserId,
        ),
      );
      extraPayments.add(
        LocalCommitmentPayment(
          id: 'cp_${V3SavingsFixture.giftSipId}_$dueOn',
          subscriptionId: V3SavingsFixture.giftSipId,
          dueOn: dueOn,
          state: CommitmentPaymentState.paid.wireValue,
          paidOn: dueOn,
          amount: amt,
          source: CommitmentPaymentSource.exact.wireValue,
          markedBy: V3SavingsFixture.partnerUserId,
          markedAt: dtUtc,
        ),
      );
    }

    final updatedGoals = base.goals.map((g) {
      if (g.id == V3SavingsFixture.giftGoalId) {
        return g.copyWith(
          reachedOn: const Value<String?>('2027-01-25'),
          updatedAt: DateTime.utc(2027, 1, 25, 9, 0),
        );
      }
      return g;
    }).toList(growable: false);

    final reclockedCommitmentBase = V3CommitmentFixture(
      scenario: base.accountBase.base.scenario,
      now: janNow,
      activeMonth: '2027-01',
      home: base.home,
      authUser: base.accountBase.base.authUser,
      viewerProfile: base.accountBase.base.viewerProfile,
      partnerProfile: base.accountBase.base.partnerProfile,
      hasPartner: base.accountBase.base.hasPartner,
      viewerAvatar: base.accountBase.base.viewerAvatar,
      partnerAvatar: base.accountBase.base.partnerAvatar,
      budgetRows: base.accountBase.base.budgetRows,
      expenses: base.accountBase.expenses,
      subscriptions: base.subscriptions,
      payments: <LocalCommitmentPayment>[...base.payments, ...extraPayments],
      incomes: base.accountBase.incomes,
      incomeAmounts: base.accountBase.incomeAmounts,
      incomeReceipts: base.accountBase.incomeReceipts,
    );

    final reclockedAccountBase = V3AccountFixture(
      scenario: base.accountBase.scenario,
      base: reclockedCommitmentBase,
      accounts: base.accountBase.accounts,
      statementChecks: base.accountBase.statementChecks,
      expenses: base.accountBase.expenses,
      subscriptions: base.subscriptions,
      payments: reclockedCommitmentBase.payments,
      incomes: base.accountBase.incomes,
      incomeAmounts: base.accountBase.incomeAmounts,
      incomeReceipts: base.accountBase.incomeReceipts,
    );

    return V3SavingsFixture(
      scenario: V3SavingsScenario.oneGoalReached,
      accountBase: reclockedAccountBase,
      kindRows: base.kindRows,
      goals: updatedGoals,
      plans: base.plans,
      entries: <LocalSavingEntry>[...extraEntries.reversed, ...base.entries],
      values: base.values,
      subscriptions: base.subscriptions,
      payments: reclockedCommitmentBase.payments,
    );
  }

  /// 12. **One fund full** (`V3.6a` item 5 & `486:26244`, `Tue 25 May 2027`):
  /// `Emergency fund` reaches its `₹3,00,000` target (`₹1,80,000` + `8 × ₹15,000`
  /// Oct 2026..May 2027 = `₹3,00,000`, `reachedOn: '2027-05-25'`).
  /// Performance household (`V3.6j` item 6): the [today] household with
  /// [goalCount] goals (the frame's three plus extra one-time goals) and
  /// [entryCount] entries in total. Every extra entry belongs to a goal and
  /// a kind and is spread over the 24 months up to October 2026, so History,
  /// the growth chart and every goal card carry real numbers.
  /// [mutualFundShare] of the extra entries go to `'mutual_funds'`, which gives
  /// the Mutual funds kind page its 300 entries at the defaults.
  static V3SavingsFixture heavyPerformance({
    int goalCount = 15,
    int entryCount = 400,
    double mutualFundShare = 0.8,
  }) {
    final base = today();
    const kinds = <String>[
      'mutual_funds',
      'indian_stocks',
      'international_stocks',
      'gold',
      'silver',
      'crypto',
      'fixed_deposit',
      'ppf',
      'nps',
    ];
    final template = base.goals.firstWhere(
      (g) => g.id == V3SavingsFixture.goaGoalId,
    );
    final goals = <LocalSavingGoal>[
      ...base.goals,
      for (var i = base.goals.length; i < goalCount; i++)
        template.copyWith(
          id: 'perf_goal_$i',
          name: 'Goal number $i',
          targetAmount: 50000.0 + i * 25000,
          targetMonth: Value<String?>('20${28 + i % 3}-${(i % 12 + 1).toString().padLeft(2, '0')}'),
        ),
    ];
    final extraCount = entryCount - base.entries.length;
    final mfCount = (extraCount * mutualFundShare).round();
    final entries = <LocalSavingEntry>[
      ...base.entries,
      for (var i = 0; i < extraCount; i++)
        () {
          final monthsBack = i % 24;
          final month = DateTime(2026, 10 - monthsBack);
          final day = (i % 27 + 1).toString().padLeft(2, '0');
          final onDate =
              '${month.year}-${month.month.toString().padLeft(2, '0')}-$day';
          final goal = goals[i % goals.length];
          return LocalSavingEntry(
            id: 'perf_entry_$i',
            homeId: V3SavingsFixture.homeId,
            kindKey: i < mfCount ? 'mutual_funds' : kinds[1 + i % 8],
            heldWith: i.isEven ? 'Groww' : 'Zerodha',
            amount: 1000.0 + (i % 40) * 250,
            onDate: onDate,
            source: SavingEntrySource.oneTime.wireValue,
            subscriptionRef: null,
            dueOn: null,
            accountRef: V3AccountFixture.bank7781Id,
            goalRef: goal.id,
            putInBy: (i % 3 == 0
                    ? SavingPutInBy.both
                    : i % 3 == 1
                        ? SavingPutInBy.you
                        : SavingPutInBy.ancy)
                .wireValue,
            maturesOn: null,
            note: null,
            createdAt: DateTime.parse('${onDate}T06:00:00Z'),
            createdBy: i.isEven
                ? V3SavingsFixture.viewerUserId
                : V3SavingsFixture.partnerUserId,
          );
        }(),
    ];
    return V3SavingsFixture(
      scenario: base.scenario,
      accountBase: base.accountBase,
      kindRows: base.kindRows,
      goals: goals,
      plans: base.plans,
      entries: entries,
      values: base.values,
      subscriptions: base.subscriptions,
      payments: base.payments,
    );
  }

  static V3SavingsFixture oneFundFull() {
    final base = today();
    final mayNow = DateTime(2027, 5, 25, 10, 30);

    const efMonths = <String>[
      '2026-10-25',
      '2026-11-25',
      '2026-12-25',
      '2027-01-25',
      '2027-02-25',
      '2027-03-25',
      '2027-04-25',
      '2027-05-25',
    ];
    final extraEntries = <LocalSavingEntry>[];
    final extraPayments = <LocalCommitmentPayment>[];

    for (final dueOn in efMonths) {
      final dtUtc = DateTime.parse('${dueOn}T06:00:00Z');
      extraEntries.add(
        LocalSavingEntry(
          id: 'se_${V3SavingsFixture.emergencySipId}_$dueOn',
          homeId: V3SavingsFixture.homeId,
          kindKey: 'mutual_funds',
          heldWith: 'Groww',
          amount: 15000,
          onDate: dueOn,
          source: SavingEntrySource.sip.wireValue,
          subscriptionRef: V3SavingsFixture.emergencySipId,
          dueOn: dueOn,
          accountRef: V3AccountFixture.bank7781Id,
          goalRef: V3SavingsFixture.emergencyGoalId,
          putInBy: SavingPutInBy.both.wireValue,
          maturesOn: null,
          note: null,
          createdAt: dtUtc,
          createdBy: V3SavingsFixture.viewerUserId,
        ),
      );
      extraPayments.add(
        LocalCommitmentPayment(
          id: 'cp_${V3SavingsFixture.emergencySipId}_$dueOn',
          subscriptionId: V3SavingsFixture.emergencySipId,
          dueOn: dueOn,
          state: CommitmentPaymentState.paid.wireValue,
          paidOn: dueOn,
          amount: 15000,
          source: CommitmentPaymentSource.auto.wireValue,
          markedBy: V3SavingsFixture.viewerUserId,
          markedAt: dtUtc,
        ),
      );
    }

    final updatedGoals = base.goals.map((g) {
      if (g.id == V3SavingsFixture.emergencyGoalId) {
        return g.copyWith(
          reachedOn: const Value<String?>('2027-05-25'),
          updatedAt: DateTime.utc(2027, 5, 25, 6, 0),
        );
      }
      return g;
    }).toList(growable: false);

    final reclockedCommitmentBase = V3CommitmentFixture(
      scenario: base.accountBase.base.scenario,
      now: mayNow,
      activeMonth: '2027-05',
      home: base.home,
      authUser: base.accountBase.base.authUser,
      viewerProfile: base.accountBase.base.viewerProfile,
      partnerProfile: base.accountBase.base.partnerProfile,
      hasPartner: base.accountBase.base.hasPartner,
      viewerAvatar: base.accountBase.base.viewerAvatar,
      partnerAvatar: base.accountBase.base.partnerAvatar,
      budgetRows: base.accountBase.base.budgetRows,
      expenses: base.accountBase.expenses,
      subscriptions: base.subscriptions,
      payments: <LocalCommitmentPayment>[...base.payments, ...extraPayments],
      incomes: base.accountBase.incomes,
      incomeAmounts: base.accountBase.incomeAmounts,
      incomeReceipts: base.accountBase.incomeReceipts,
    );

    final reclockedAccountBase = V3AccountFixture(
      scenario: base.accountBase.scenario,
      base: reclockedCommitmentBase,
      accounts: base.accountBase.accounts,
      statementChecks: base.accountBase.statementChecks,
      expenses: base.accountBase.expenses,
      subscriptions: base.subscriptions,
      payments: reclockedCommitmentBase.payments,
      incomes: base.accountBase.incomes,
      incomeAmounts: base.accountBase.incomeAmounts,
      incomeReceipts: base.accountBase.incomeReceipts,
    );

    return V3SavingsFixture(
      scenario: V3SavingsScenario.oneFundFull,
      accountBase: reclockedAccountBase,
      kindRows: base.kindRows,
      goals: updatedGoals,
      plans: base.plans,
      entries: <LocalSavingEntry>[...extraEntries.reversed, ...base.entries],
      values: base.values,
      subscriptions: base.subscriptions,
      payments: reclockedCommitmentBase.payments,
    );
  }

  // ---------------------------------------------------------------------------
  // INTERNAL HOUSEHOLD BUILDER (`486:24091`, `486:23678`, `486:24469`, `486:25090`)
  // ---------------------------------------------------------------------------

  static V3SavingsFixture _buildHouseholdAtState({
    required V3SavingsScenario scenario,
    required V3AccountFixture accountBase,
    required bool includeOct25AutoSip,
    required CommitmentPaymentState? oct25GiftState,
  }) {
    final createdNov25 = DateTime.utc(2025, 11, 15, 9, 0);
    final kindRows = <LocalSavingKind>[
      LocalSavingKind(
        id: builtInSavingKindRowId(V3SavingsFixture.homeId, 'ppf'),
        homeId: V3SavingsFixture.homeId,
        key: 'ppf',
        name: 'PPF',
        ratePct: 7.1,
        createdAt: createdNov25,
        createdBy: V3SavingsFixture.viewerUserId,
        archivedAt: null,
      ),
      LocalSavingKind(
        id: builtInSavingKindRowId(V3SavingsFixture.homeId, 'fixed_deposit'),
        homeId: V3SavingsFixture.homeId,
        key: 'fixed_deposit',
        name: 'Fixed deposit',
        ratePct: 7.0,
        createdAt: createdNov25,
        createdBy: V3SavingsFixture.viewerUserId,
        archivedAt: null,
      ),
    ];

    final goals = <LocalSavingGoal>[
      LocalSavingGoal(
        id: V3SavingsFixture.emergencyGoalId,
        homeId: V3SavingsFixture.homeId,
        name: 'Emergency fund',
        targetAmount: 300000,
        targetMonth: '2027-05',
        putInBy: SavingPutInBy.both.wireValue,
        isEmergencyFund: true,
        startedOn: '2025-12-01',
        note: null,
        reachedOn: null,
        usedOn: null,
        closedAt: null,
        createdAt: DateTime.utc(2025, 12, 1, 9, 0),
        createdBy: V3SavingsFixture.viewerUserId,
        updatedAt: DateTime.utc(2025, 12, 1, 9, 0),
      ),
      LocalSavingGoal(
        id: V3SavingsFixture.giftGoalId,
        homeId: V3SavingsFixture.homeId,
        name: 'Amma & Appa’s gift',
        targetAmount: 40000,
        targetMonth: '2027-01',
        putInBy: SavingPutInBy.ancy.wireValue,
        isEmergencyFund: false,
        startedOn: '2026-04-10',
        note: null,
        reachedOn: null,
        usedOn: null,
        closedAt: null,
        createdAt: DateTime.utc(2026, 4, 10, 9, 0),
        createdBy: V3SavingsFixture.partnerUserId,
        updatedAt: DateTime.utc(2026, 4, 10, 9, 0),
      ),
      LocalSavingGoal(
        id: V3SavingsFixture.goaGoalId,
        homeId: V3SavingsFixture.homeId,
        name: 'Goa trip',
        targetAmount: 50000,
        targetMonth: '2027-03',
        putInBy: SavingPutInBy.both.wireValue,
        isEmergencyFund: false,
        startedOn: '2026-10-15',
        note: null,
        reachedOn: null,
        usedOn: null,
        closedAt: null,
        createdAt: DateTime.utc(2026, 10, 15, 9, 0),
        createdBy: V3SavingsFixture.viewerUserId,
        updatedAt: DateTime.utc(2026, 10, 15, 9, 0),
      ),
    ];

    final plans = <LocalSavingPlan>[
      const LocalSavingPlan(
        subscriptionId: V3SavingsFixture.emergencySipId,
        kindKey: 'mutual_funds',
        heldWith: 'Groww',
        goalRef: V3SavingsFixture.emergencyGoalId,
        howItGoesIn: 'auto',
        startsOn: '2025-12-25',
        fundName: 'Liquid fund',
        folio: '4829',
        whoPutsIn: 'both',
      ),
      const LocalSavingPlan(
        subscriptionId: V3SavingsFixture.goaSipId,
        kindKey: 'mutual_funds',
        heldWith: 'Groww',
        goalRef: V3SavingsFixture.goaGoalId,
        howItGoesIn: 'auto',
        startsOn: '2026-11-25',
        fundName: 'Nifty 50 index fund',
        folio: '9104',
        whoPutsIn: 'both',
      ),
      const LocalSavingPlan(
        subscriptionId: V3SavingsFixture.giftSipId,
        kindKey: 'gold',
        heldWith: '',
        goalRef: V3SavingsFixture.giftGoalId,
        howItGoesIn: 'by_you',
        startsOn: '2026-05-25',
        fundName: '',
        folio: null,
        whoPutsIn: 'ancy',
      ),
    ];

    // Configure dueDay / markedHow / accountRef on the 3 SIP LocalSubscriptions
    // to match their LocalSavingPlans.
    final updatedSubs = accountBase.subscriptions.map((s) {
      if (s.id == V3SavingsFixture.emergencySipId) {
        return s.copyWith(
          dueDay: const Value<int?>(25),
          markedHow: const Value<String?>('auto'),
          whoPays: const Value<String?>('both'),
          lender: const Value<String?>('Groww'),
          accountRef: const Value<String?>(V3AccountFixture.bank7781Id),
        );
      }
      if (s.id == V3SavingsFixture.goaSipId) {
        return s.copyWith(
          nextBillingDate: DateTime(2026, 11, 25),
          dueDay: const Value<int?>(25),
          markedHow: const Value<String?>('auto'),
          whoPays: const Value<String?>('both'),
          lender: const Value<String?>('Groww'),
          accountRef: const Value<String?>(V3AccountFixture.bank7781Id),
        );
      }
      if (s.id == V3SavingsFixture.giftSipId) {
        return s.copyWith(
          dueDay: const Value<int?>(25),
          markedHow: const Value<String?>('manual'),
          whoPays: const Value<String?>('ancy'),
          remindDaysBefore: const Value<int?>(0),
          accountRef: const Value<String?>(V3AccountFixture.bank7781Id),
        );
      }
      return s;
    }).toList(growable: false);

    final entries = <LocalSavingEntry>[];
    final sipPayments = <LocalCommitmentPayment>[...accountBase.payments];

    // 1. Initial holdings (`Nov '25`, `2025-11-15`):
    const initialBroughtIn = <(String, String, String, double, SavingPutInBy, String?)>[
      ('init_mf_lc', 'mutual_funds', 'Groww', 50000, SavingPutInBy.you, 'Large cap fund'),
      ('init_ind_st', 'indian_stocks', 'Zerodha', 100000, SavingPutInBy.both, null),
      ('init_ppf', 'ppf', '', 70000, SavingPutInBy.both, null),
      ('init_fd_sbi', 'fixed_deposit', 'SBI', 27000, SavingPutInBy.you, null),
      ('init_nps', 'nps', 'Tier 1', 50000, SavingPutInBy.you, null),
      ('init_intl_st', 'international_stocks', 'INDmoney', 48000, SavingPutInBy.ancy, null),
      ('init_gold', 'gold', 'Digital gold, coins', 6500, SavingPutInBy.you, null),
      ('init_silver', 'silver', 'Coins', 10000, SavingPutInBy.both, null),
      ('init_crypto', 'crypto', 'CoinDCX', 12000, SavingPutInBy.both, null),
    ];
    for (final (id, kindKey, heldWith, amt, who, note) in initialBroughtIn) {
      entries.add(
        LocalSavingEntry(
          id: id,
          homeId: V3SavingsFixture.homeId,
          kindKey: kindKey,
          heldWith: heldWith,
          amount: amt,
          onDate: '2025-11-15',
          source: SavingEntrySource.bringIn.wireValue,
          subscriptionRef: null,
          dueOn: null,
          accountRef: null,
          goalRef: null,
          putInBy: who.wireValue,
          maturesOn: kindKey == 'fixed_deposit' ? '2027-11-15' : null,
          note: note,
          createdAt: createdNov25,
          createdBy: who == SavingPutInBy.ancy
              ? V3SavingsFixture.partnerUserId
              : V3SavingsFixture.viewerUserId,
        ),
      );
    }

    // 2. Ten monthly SIP instalments (`Dec 2025`..`Sep 2026`) for `sav_1` (`Emergency fund`):
    const tenSipMonths = <String>[
      '2025-12-25',
      '2026-01-25',
      '2026-02-25',
      '2026-03-25',
      '2026-04-25',
      '2026-05-25',
      '2026-06-25',
      '2026-07-25',
      '2026-08-25',
      '2026-09-25',
    ];
    for (final dueOn in tenSipMonths) {
      final dtUtc = DateTime.parse('${dueOn}T06:00:00Z');
      entries.add(
        LocalSavingEntry(
          id: 'se_${V3SavingsFixture.emergencySipId}_$dueOn',
          homeId: V3SavingsFixture.homeId,
          kindKey: 'mutual_funds',
          heldWith: 'Groww',
          amount: 15000,
          onDate: dueOn,
          source: SavingEntrySource.sip.wireValue,
          subscriptionRef: V3SavingsFixture.emergencySipId,
          dueOn: dueOn,
          accountRef: V3AccountFixture.bank7781Id,
          goalRef: V3SavingsFixture.emergencyGoalId,
          putInBy: SavingPutInBy.both.wireValue,
          maturesOn: null,
          note: 'Liquid fund',
          createdAt: dtUtc,
          createdBy: V3SavingsFixture.viewerUserId,
        ),
      );
      sipPayments.add(
        LocalCommitmentPayment(
          id: 'cp_${V3SavingsFixture.emergencySipId}_$dueOn',
          subscriptionId: V3SavingsFixture.emergencySipId,
          dueOn: dueOn,
          state: CommitmentPaymentState.paid.wireValue,
          paidOn: dueOn,
          amount: 15000,
          source: CommitmentPaymentSource.auto.wireValue,
          markedBy: V3SavingsFixture.viewerUserId,
          markedAt: dtUtc,
        ),
      );
    }

    // 3. `10 Apr 2026` One-time Gold for `Amma & Appa’s gift` (`486:24469`):
    entries.add(
      LocalSavingEntry(
        id: 'ot_gift_2026_04_10',
        homeId: V3SavingsFixture.homeId,
        kindKey: 'gold',
        heldWith: 'Digital gold, coins',
        amount: 7500,
        onDate: '2026-04-10',
        source: SavingEntrySource.oneTime.wireValue,
        subscriptionRef: null,
        dueOn: null,
        accountRef: V3AccountFixture.bank7781Id,
        goalRef: V3SavingsFixture.giftGoalId,
        putInBy: SavingPutInBy.you.wireValue,
        maturesOn: null,
        note: null,
        createdAt: DateTime.utc(2026, 4, 10, 11, 0),
        createdBy: V3SavingsFixture.viewerUserId,
      ),
    );

    // 4. Five monthly Gold SIP instalments (`May 2026`..`Sep 2026`) for `sav_3` (`Amma & Appa’s gift`):
    const fiveGiftMonths = <String>[
      '2026-05-25',
      '2026-06-25',
      '2026-07-25',
      '2026-08-25',
      '2026-09-25',
    ];
    for (final dueOn in fiveGiftMonths) {
      final dtUtc = DateTime.parse('${dueOn}T09:30:00Z');
      entries.add(
        LocalSavingEntry(
          id: 'se_${V3SavingsFixture.giftSipId}_$dueOn',
          homeId: V3SavingsFixture.homeId,
          kindKey: 'gold',
          heldWith: '',
          amount: 4000,
          onDate: dueOn,
          source: SavingEntrySource.sip.wireValue,
          subscriptionRef: V3SavingsFixture.giftSipId,
          dueOn: dueOn,
          accountRef: V3AccountFixture.bank7781Id,
          goalRef: V3SavingsFixture.giftGoalId,
          putInBy: SavingPutInBy.ancy.wireValue,
          maturesOn: null,
          note: null,
          createdAt: dtUtc,
          createdBy: V3SavingsFixture.partnerUserId,
        ),
      );
      sipPayments.add(
        LocalCommitmentPayment(
          id: 'cp_${V3SavingsFixture.giftSipId}_$dueOn',
          subscriptionId: V3SavingsFixture.giftSipId,
          dueOn: dueOn,
          state: CommitmentPaymentState.paid.wireValue,
          paidOn: dueOn,
          amount: 4000,
          source: CommitmentPaymentSource.exact.wireValue,
          markedBy: V3SavingsFixture.partnerUserId,
          markedAt: dtUtc,
        ),
      );
    }

    // 5. `9 Jul 2026` One-time Flexi cap fund (`Mutual funds`, `Ancy`, `₹20,000`):
    entries.add(
      LocalSavingEntry(
        id: 'ot_mf_flexi_2026_07_09',
        homeId: V3SavingsFixture.homeId,
        kindKey: 'mutual_funds',
        heldWith: 'Groww',
        amount: 20000,
        onDate: '2026-07-09',
        source: SavingEntrySource.oneTime.wireValue,
        subscriptionRef: null,
        dueOn: null,
        accountRef: V3AccountFixture.bank2290Id,
        goalRef: null,
        putInBy: SavingPutInBy.ancy.wireValue,
        maturesOn: null,
        note: 'Flexi cap fund',
        createdAt: DateTime.utc(2026, 7, 9, 14, 0),
        createdBy: V3SavingsFixture.partnerUserId,
      ),
    );

    // 6. `12 Sep 2026` One-time Fixed deposit (`You`, `Emergency fund`, `₹20,000`):
    entries.add(
      LocalSavingEntry(
        id: 'ot_fd_2026_09_12',
        homeId: V3SavingsFixture.homeId,
        kindKey: 'fixed_deposit',
        heldWith: 'SBI',
        amount: 20000,
        onDate: '2026-09-12',
        source: SavingEntrySource.oneTime.wireValue,
        subscriptionRef: null,
        dueOn: null,
        accountRef: V3AccountFixture.bank7781Id,
        goalRef: V3SavingsFixture.emergencyGoalId,
        putInBy: SavingPutInBy.you.wireValue,
        maturesOn: '2027-09-12',
        note: null,
        createdAt: DateTime.utc(2026, 9, 12, 11, 0),
        createdBy: V3SavingsFixture.viewerUserId,
      ),
    );

    // 7. `2 Oct 2026` One-time Fixed deposit (`Ancy`, `Emergency fund`, `₹10,000`):
    entries.add(
      LocalSavingEntry(
        id: 'ot_fd_2026_10_02',
        homeId: V3SavingsFixture.homeId,
        kindKey: 'fixed_deposit',
        heldWith: 'SBI',
        amount: 10000,
        onDate: '2026-10-02',
        source: SavingEntrySource.oneTime.wireValue,
        subscriptionRef: null,
        dueOn: null,
        accountRef: V3AccountFixture.bank2290Id,
        goalRef: V3SavingsFixture.emergencyGoalId,
        putInBy: SavingPutInBy.ancy.wireValue,
        maturesOn: '2027-10-02',
        note: null,
        createdAt: DateTime.utc(2026, 10, 2, 10, 0),
        createdBy: V3SavingsFixture.partnerUserId,
      ),
    );

    // 8. Optional `25 Oct 2026` SIP events (for `missedPayment` / `overBudget` / `monthEnd`):
    if (includeOct25AutoSip) {
      final dtUtc = DateTime.utc(2026, 10, 25, 6, 0);
      entries.add(
        LocalSavingEntry(
          id: 'se_${V3SavingsFixture.emergencySipId}_2026-10-25',
          homeId: V3SavingsFixture.homeId,
          kindKey: 'mutual_funds',
          heldWith: 'Groww',
          amount: 15000,
          onDate: '2026-10-25',
          source: SavingEntrySource.sip.wireValue,
          subscriptionRef: V3SavingsFixture.emergencySipId,
          dueOn: '2026-10-25',
          accountRef: V3AccountFixture.bank7781Id,
          goalRef: V3SavingsFixture.emergencyGoalId,
          putInBy: SavingPutInBy.both.wireValue,
          maturesOn: null,
          note: 'Liquid fund',
          createdAt: dtUtc,
          createdBy: V3SavingsFixture.viewerUserId,
        ),
      );
      sipPayments.add(
        LocalCommitmentPayment(
          id: 'cp_${V3SavingsFixture.emergencySipId}_2026-10-25',
          subscriptionId: V3SavingsFixture.emergencySipId,
          dueOn: '2026-10-25',
          state: CommitmentPaymentState.paid.wireValue,
          paidOn: '2026-10-25',
          amount: 15000,
          source: CommitmentPaymentSource.auto.wireValue,
          markedBy: V3SavingsFixture.viewerUserId,
          markedAt: dtUtc,
        ),
      );
    }

    if (oct25GiftState == CommitmentPaymentState.paid) {
      final dtUtc = DateTime.utc(2026, 10, 25, 9, 30);
      entries.add(
        LocalSavingEntry(
          id: 'se_${V3SavingsFixture.giftSipId}_2026-10-25',
          homeId: V3SavingsFixture.homeId,
          kindKey: 'gold',
          heldWith: '',
          amount: 4000,
          onDate: '2026-10-25',
          source: SavingEntrySource.sip.wireValue,
          subscriptionRef: V3SavingsFixture.giftSipId,
          dueOn: '2026-10-25',
          accountRef: V3AccountFixture.bank7781Id,
          goalRef: V3SavingsFixture.giftGoalId,
          putInBy: SavingPutInBy.ancy.wireValue,
          maturesOn: null,
          note: null,
          createdAt: dtUtc,
          createdBy: V3SavingsFixture.partnerUserId,
        ),
      );
      sipPayments.add(
        LocalCommitmentPayment(
          id: 'cp_${V3SavingsFixture.giftSipId}_2026-10-25',
          subscriptionId: V3SavingsFixture.giftSipId,
          dueOn: '2026-10-25',
          state: CommitmentPaymentState.paid.wireValue,
          paidOn: '2026-10-25',
          amount: 4000,
          source: CommitmentPaymentSource.exact.wireValue,
          markedBy: V3SavingsFixture.partnerUserId,
          markedAt: dtUtc,
        ),
      );
    }

    // Sort entries newest `onDate` first (matching `AppDatabase.getSavingEntries`).
    entries.sort((a, b) {
      final cmpDate = b.onDate.compareTo(a.onDate);
      if (cmpDate != 0) return cmpDate;
      final cmpCreated = b.createdAt.compareTo(a.createdAt);
      if (cmpCreated != 0) return cmpCreated;
      return a.id.compareTo(b.id);
    });

    // 7 typed worth snapshots on `1 Oct 2026` (zero snapshots on rate-based
    // `'ppf'` and `'fixed_deposit'` per `V3.6a` item 1).
    final oct1Utc = DateTime.utc(2026, 10, 1, 8, 0);
    const typedWorthSpecs = <(String, String, double)>[
      ('val_mf_oct1', 'mutual_funds', 242500),
      ('val_ind_oct1', 'indian_stocks', 110000),
      ('val_nps_oct1', 'nps', 56000),
      ('val_intl_oct1', 'international_stocks', 45000),
      ('val_gold_oct1', 'gold', 40000),
      ('val_silver_oct1', 'silver', 12000),
      ('val_crypto_oct1', 'crypto', 8000),
    ];
    final values = <LocalSavingValue>[
      for (final (id, kindKey, worth) in typedWorthSpecs)
        LocalSavingValue(
          id: id,
          homeId: V3SavingsFixture.homeId,
          kindKey: kindKey,
          worth: worth,
          asOn: '2026-10-01',
          createdAt: oct1Utc,
          createdBy: V3SavingsFixture.viewerUserId,
        ),
    ];

    return V3SavingsFixture(
      scenario: scenario,
      accountBase: accountBase,
      kindRows: kindRows,
      goals: goals,
      plans: plans,
      entries: entries,
      values: values,
      subscriptions: updatedSubs,
      payments: sipPayments,
    );
  }
}
