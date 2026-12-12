import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../commitments/commitment_backfill.dart' show CommitmentWhoPays;
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../money/money_view_providers.dart';
import '../reports/report_data.dart' show v3ExtraAllocatedForMonthProvider;
import '../view/v3_view_scope.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';

// Savings in the tab's view (`V3.15e`, change log 16). A person's view is a
// copy of the household's rows for that person; nothing is changed in the data:
// - put-ins by who put them in (`putInBy`), a joint one counts half;
// - goals by who puts in, a joint goal counts half its target;
// - SIPs by who puts in, a joint SIP counts half its amount;
// - a holding's typed worth by that person's part of what went into it (half
//   when nothing has gone in yet). The real split of a holding (`V3.15h`)
//   arrives through the put-ins' `putInBy`.
// The home creator takes the odd paisa, so Saba's + Ancy's = Together.
// In Together every provider here returns the household one unchanged.

/// One view's copy of the Savings rows.
@immutable
class V3SavingViewRows {
  final List<LocalSavingGoal> goals;

  /// Put-ins as the view counts them (a joint one is half).
  final List<LocalSavingEntry> entries;

  /// Put-ins the view shows, at their full amount (History lists what was
  /// put in, as the prototype does).
  final List<LocalSavingEntry> shownEntries;
  final List<LocalSavingValue> values;
  final List<ResolvedSavingSip> sips;

  const V3SavingViewRows({
    required this.goals,
    required this.entries,
    required this.shownEntries,
    required this.values,
    required this.sips,
  });
}

CommitmentWhoPays _who(SavingPutInBy who) => switch (who) {
      SavingPutInBy.you => CommitmentWhoPays.you,
      SavingPutInBy.ancy => CommitmentWhoPays.ancy,
      SavingPutInBy.both => CommitmentWhoPays.both,
    };

/// The household's Savings rows as [scope] counts them.
V3SavingViewRows computeSavingViewRows({
  required V3ViewScope scope,
  required List<LocalSavingGoal> goals,
  required List<LocalSavingEntry> entries,
  required List<LocalSavingValue> values,
  required List<ResolvedSavingSip> sips,
}) {
  if (scope.isTogether) {
    return V3SavingViewRows(
      goals: goals,
      entries: entries,
      shownEntries: entries,
      values: values,
      sips: sips,
    );
  }
  final viewEntries = <LocalSavingEntry>[];
  final shown = <LocalSavingEntry>[];
  final creatorPaiseByKind = <String, int>{};
  final totalPaiseByKind = <String, int>{};
  for (final e in entries) {
    final who = _who(SavingPutInBy.fromWire(e.putInBy));
    final paise = (e.amount * 100).round();
    totalPaiseByKind[e.kindKey] = (totalPaiseByKind[e.kindKey] ?? 0) + paise;
    final creatorPart = V3ViewScope.homeCreator.saving(who, e.amount);
    if (creatorPart.shows) {
      creatorPaiseByKind[e.kindKey] = (creatorPaiseByKind[e.kindKey] ?? 0) +
          (creatorPart.amount * 100).round();
    }
    final part = scope.saving(who, e.amount);
    if (!part.shows) continue;
    shown.add(e);
    viewEntries.add(part.isPart ? e.copyWith(amount: part.amount) : e);
  }
  final viewValues = <LocalSavingValue>[
    for (final v in values)
      () {
        final total = totalPaiseByKind[v.kindKey] ?? 0;
        final fraction =
            total > 0 ? (creatorPaiseByKind[v.kindKey] ?? 0) / total : 0.5;
        return v.copyWith(
          worth: scope.partOf(v.worth, creatorFraction: fraction),
        );
      }(),
  ];

  final viewGoals = <LocalSavingGoal>[];
  for (final g in goals) {
    final part =
        scope.saving(_who(SavingPutInBy.fromWire(g.putInBy)), g.targetAmount);
    if (!part.shows) continue;
    viewGoals.add(part.isPart ? g.copyWith(targetAmount: part.amount) : g);
  }

  final viewSips = <ResolvedSavingSip>[];
  for (final s in sips) {
    final part = scope.saving(_who(s.whoPutsIn), s.amount);
    if (!part.shows) continue;
    viewSips.add(
      part.isPart
          ? ResolvedSavingSip(
              subscription: s.subscription.copyWith(amount: part.amount),
              plan: s.plan,
              kindKey: s.kindKey,
              kindDisplayLabel: s.kindDisplayLabel,
              heldWith: s.heldWith,
              goalRef: s.goalRef,
              howItGoesIn: s.howItGoesIn,
              startsOn: s.startsOn,
              fundName: s.fundName,
              folio: s.folio,
              whoPutsIn: s.whoPutsIn,
              dueDay: s.dueDay,
              accountRef: s.accountRef,
            )
          : s,
    );
  }

  return V3SavingViewRows(
    goals: List.unmodifiable(viewGoals),
    entries: List.unmodifiable(viewEntries),
    shownEntries: List.unmodifiable(shown),
    values: List.unmodifiable(viewValues),
    sips: List.unmodifiable(viewSips),
  );
}

/// Put in, Worth now, Grown and the holdings as [scope] counts them. A
/// holding whose worth is worked out (PPF and deposits grow by their rate)
/// rounds each person's part on its own, so the home creator's worth is
/// worked out and the other person's is the household's less it: Saba's +
/// Ancy's = Together to the paisa.
V3PortfolioSummary computeSavingViewPortfolio({
  required V3ViewScope scope,
  required List<LocalSavingKind> kindRows,
  required List<LocalSavingGoal> goals,
  required List<LocalSavingEntry> entries,
  required List<LocalSavingValue> values,
  required List<ResolvedSavingSip> sips,
  required DateTime now,
}) {
  V3PortfolioSummary of(V3ViewScope s) {
    final rows = computeSavingViewRows(
      scope: s,
      goals: goals,
      entries: entries,
      values: values,
      sips: sips,
    );
    return computePortfolioSummary(
      kindRows: kindRows,
      entries: rows.entries,
      values: rows.values,
      sips: rows.sips,
      now: now,
    );
  }

  final mine = of(scope);
  if (scope.isTogether || scope.isHomeCreatorView) return mine;
  return complementSavingPortfolio(
    household: of(V3ViewScope.together),
    creator: of(scope.otherPerson),
    mine: mine,
  );
}

/// [mine] with each holding worth the household's less the home creator's.
V3PortfolioSummary complementSavingPortfolio({
  required V3PortfolioSummary household,
  required V3PortfolioSummary creator,
  required V3PortfolioSummary mine,
}) {
  int worthIn(V3PortfolioSummary p, String key) => p.holdings
      .where((h) => h.kindKey == key)
      .fold(0, (sum, h) => sum + h.worthNowPaise);
  final holdings = <V3HoldingByKind>[
    for (final h in mine.holdings)
      () {
        final worth = math.max(
          0,
          worthIn(household, h.kindKey) - worthIn(creator, h.kindKey),
        );
        if (worth == h.worthNowPaise) return h;
        final grown = worth - h.netPutInPaise;
        return V3HoldingByKind(
          kind: h.kind,
          grossPutInPaise: h.grossPutInPaise,
          usedPaise: h.usedPaise,
          netPutInPaise: h.netPutInPaise,
          worthNowPaise: worth,
          grownPaise: grown,
          grownPct:
              h.netPutInPaise > 0 ? grown / h.netPutInPaise * 100.0 : 0.0,
          latestTypedValue: h.latestTypedValue,
          worthFallsBackToPutIn: h.worthFallsBackToPutIn,
          heldWithSummary: h.heldWithSummary,
          entries: h.entries,
          activeSips: h.activeSips,
        );
      }(),
  ]..sort((a, b) => b.worthNowPaise.compareTo(a.worthNowPaise));
  final delta = holdings.fold<int>(0, (s, h) => s + h.worthNowPaise) -
      mine.holdings.fold<int>(0, (s, h) => s + h.worthNowPaise);
  if (delta == 0) return mine;
  final worth = math.max<int>(0, mine.worthNowPaise + delta);
  final grown = worth - mine.putInPaise;
  final pct = mine.putInPaise > 0 ? grown / mine.putInPaise * 100.0 : 0.0;
  return V3PortfolioSummary(
    holdings: holdings,
    grossPutInPaise: mine.grossPutInPaise,
    usedPaise: mine.usedPaise,
    putInPaise: mine.putInPaise,
    worthNowPaise: worth,
    grownPaise: grown,
    grownPct: pct,
    grownPctRounded: pct >= 0 ? (pct + 0.5).floor() : -((-pct) + 0.5).floor(),
    activeKindCount: mine.activeKindCount,
    latestTypedDateKey: mine.latestTypedDateKey,
    isValuesStale: mine.isValuesStale,
  );
}

/// The tab's view of the Savings rows.
final v3ViewSavingRowsProvider = Provider<V3SavingViewRows>((ref) {
  final scope = ref.watch(v3ViewScopeProvider);
  return computeSavingViewRows(
    scope: scope,
    goals: ref.watch(v3FilteredSavingGoalRowsProvider),
    entries: ref.watch(_viewEntriesProvider(scope.isViewer)),
    values: ref.watch(v3FilteredSavingValuesProvider),
    sips: ref.watch(v3SavingSipsProvider),
  );
});

/// The put-ins a view starts from: the owner's own view counts their
/// unshared ones too (`V3.20g`); Together and the partner's view do not.
final _viewEntriesProvider = Provider.family<List<LocalSavingEntry>, bool>(
  (ref, ownView) => ref.watch(
    ownView
        ? v3FilteredSavingEntriesWithUnsharedProvider
        : v3FilteredSavingEntriesProvider,
  ),
);

bool _together(Ref ref) => ref.watch(v3ViewScopeProvider).isTogether;

/// Open goals in the view (the Goals tab).
final v3ViewActiveGoalsMathsProvider = Provider<List<V3GoalMaths>>((ref) {
  if (_together(ref)) return ref.watch(v3ActiveGoalsMathsProvider);
  final rows = ref.watch(v3ViewSavingRowsProvider);
  return computeAllGoalsMaths(
    goals: rows.goals,
    entries: rows.entries,
    sips: rows.sips,
    payments: ref.watch(v3FilteredCommitmentPaymentsProvider),
    now: ref.watch(homeClockNowProvider),
    localPhotoPathsByGoalId:
        ref.watch(v3GoalLocalPhotoPathsProvider).value ??
            const <String, String>{},
    includeClosed: false,
  );
});

/// Put in, Worth now, Grown and the holdings (the Portfolio tab) in the view.
final v3ViewPortfolioSummaryProvider = Provider<V3PortfolioSummary>((ref) {
  if (_together(ref)) return ref.watch(v3PortfolioSummaryProvider);
  return computeSavingViewPortfolio(
    scope: ref.watch(v3ViewScopeProvider),
    kindRows: ref.watch(v3FilteredSavingKindRowsProvider),
    goals: ref.watch(v3FilteredSavingGoalRowsProvider),
    entries: ref.watch(
      _viewEntriesProvider(ref.watch(v3ViewScopeProvider).isViewer),
    ),
    values: ref.watch(v3FilteredSavingValuesProvider),
    sips: ref.watch(v3SavingSipsProvider),
    now: ref.watch(homeClockNowProvider),
  );
});

/// The worth chart's projection in the view.
final v3ViewSavingsProjectionProvider = Provider<V3SavingsProjection>((ref) {
  if (_together(ref)) return ref.watch(v3SavingsProjectionProvider);
  final rows = ref.watch(v3ViewSavingRowsProvider);
  return computeSavingsProjection(
    kindRows: ref.watch(v3FilteredSavingKindRowsProvider),
    entries: rows.entries,
    values: rows.values,
    sips: rows.sips,
    now: ref.watch(homeClockNowProvider),
  );
});

/// Coming up in the view: that person's SIPs and their half of the joint ones.
final v3ViewComingUpSummaryProvider = Provider<V3ComingUpSummary>((ref) {
  if (_together(ref)) return ref.watch(v3ComingUpSummaryProvider);
  final rows = ref.watch(v3ViewSavingRowsProvider);
  return computeComingUpSummary(
    sips: rows.sips,
    payments: ref.watch(v3FilteredCommitmentPaymentsProvider),
    entries: rows.entries,
    goals: rows.goals,
    kindRows: ref.watch(v3FilteredSavingKindRowsProvider),
    now: ref.watch(homeClockNowProvider),
  );
});

/// History in the view: the put-ins that person made or shared, as put in.
final v3ViewSavingHistoryGroupsProvider =
    Provider<List<V3SavingHistoryMonthGroup>>((ref) {
  if (_together(ref)) return ref.watch(v3SavingHistoryGroupsProvider);
  final rows = ref.watch(v3ViewSavingRowsProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final partnerName = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : 'Ancy';
  return computeSavingHistoryByMonth(
    entries: rows.shownEntries,
    goals: ref.watch(v3FilteredSavingGoalRowsProvider),
    kindRows: ref.watch(v3FilteredSavingKindRowsProvider),
    sips: ref.watch(v3SavingSipsProvider),
    now: ref.watch(homeClockNowProvider),
    partnerName: partnerName,
  );
});

/// Saved from pay this month in the view: that person's SIPs against their
/// own pay.
final v3ViewCurrentMonthSavedFromPayProvider =
    Provider<V3SavedFromPaySummary>((ref) {
  if (_together(ref)) return ref.watch(v3CurrentMonthSavedFromPayProvider);
  final month = formatSavingMonthKey(ref.watch(homeClockNowProvider));
  final rows = ref.watch(v3ViewSavingRowsProvider);
  return computeSavedFromPay(
    month: month,
    regularPay:
        ref.watch(v3ViewIncomeFiguresForMonthProvider(month)).regularPay,
    sips: rows.sips,
    payments: ref.watch(v3FilteredCommitmentPaymentsProvider),
    entries: rows.entries,
    extraAllocatedPerMonth: ref.watch(v3ExtraAllocatedForMonthProvider(month)),
  );
});

/// Who put it in (`V3.15g`, change log 22): what the phone owner and the
/// partner have put in, a joint put-in half each (the real split where
/// `V3.15h` knows it), from the same view maths as Put in, so the two add up to
/// Put in on the Worth now card. Null without a partner; Savings shows it in
/// Together only.
final v3SavingWhoPutInSidesProvider =
    Provider<({double viewer, double partner})?>((ref) {
  final scopes = ref.watch(v3PersonViewScopesProvider);
  if (scopes == null) return null;
  double putIn(V3ViewScope scope) => computeSavingViewPortfolio(
        scope: scope,
        kindRows: ref.watch(v3FilteredSavingKindRowsProvider),
        goals: ref.watch(v3FilteredSavingGoalRowsProvider),
        entries: ref.watch(v3FilteredSavingEntriesProvider),
        values: ref.watch(v3FilteredSavingValuesProvider),
        sips: ref.watch(v3SavingSipsProvider),
        now: ref.watch(homeClockNowProvider),
      ).putInPaise /
      100;
  return (viewer: putIn(scopes.viewer), partner: putIn(scopes.partner));
});
