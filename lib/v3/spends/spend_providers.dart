import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/expenses/expense_controller.dart';
import '../../features/expenses/monthly_budget_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_label_format.dart';
import '../accounts/account_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../privacy/share_providers.dart';
import '../view/v3_view.dart';
import '../view/v3_view_scope.dart';
import 'budget_months.dart';
import 'spend_in_view.dart';
import 'category_settings.dart';

export 'category_settings.dart';
import 'spend_maths.dart';
import '../view/partner_words.dart';

/// Holds an optional user-selected `'YYYY-MM'` month for the Spends page
/// (`null` means track the current calendar month from [homeClockNowProvider]).
class V3SelectedSpendMonthNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  /// Selects [month] (`'YYYY-MM'`), or resets to the current month when `null`.
  void selectMonth(String? month) {
    if (month != null && !isValidBudgetMonthKey(month)) {
      throw ArgumentError.value(
        month,
        'month',
        'Expected canonical YYYY-MM month key.',
      );
    }
    state = month;
  }

  /// Returns the Spends view to the active home's current calendar month
  /// (`V3.2j` item 4: tapping the Money tab returns to the current month).
  void resetToCurrentMonth() {
    state = null;
  }
}

final v3SelectedSpendMonthProvider =
    NotifierProvider<V3SelectedSpendMonthNotifier, String?>(
  V3SelectedSpendMonthNotifier.new,
);

/// Canonical `'YYYY-MM'` month currently shown on the v3 Spends page.
final v3EffectiveSpendMonthProvider = Provider<String>((ref) {
  final selected = ref.watch(v3SelectedSpendMonthProvider);
  if (selected != null && isValidBudgetMonthKey(selected)) {
    return selected;
  }
  return formatBudgetMonthKey(ref.watch(homeClockNowProvider));
});

/// In-memory optimistic edits (`V3.2i` item 4) so that saving an edit updates
/// Spend detail, the Spends page numbers, the budget card, and `"Add again"`
/// on the exact same frame (`0` flicker, `0` `AsyncLoading` flash) before
/// Drift's async SQLite stream emits the updated row.
///
/// Each entry records `(previous, updated)`. As soon as [activeHomeExpensesProvider]
/// emits a row `!= previous` (either the committed local write or a subsequent
/// remote sync), [v3AllDayToDaySpendsProvider] automatically prefers the live
/// stream row so optimistic entries can never outlive newer database state.
class V3OptimisticEditedExpensesNotifier extends Notifier<
    Map<String, ({LocalExpense previous, LocalExpense updated})>> {
  @override
  Map<String, ({LocalExpense previous, LocalExpense updated})> build() =>
      const <String, ({LocalExpense previous, LocalExpense updated})>{};

  void recordEdit({
    required LocalExpense previous,
    required LocalExpense updated,
  }) {
    final next = <String, ({LocalExpense previous, LocalExpense updated})>{
      ...state,
      updated.id: (previous: previous, updated: updated),
    };
    state = Map<String, ({LocalExpense previous, LocalExpense updated})>.unmodifiable(
      next,
    );
  }

  void remove(String expenseId) {
    if (!state.containsKey(expenseId)) return;
    final next = <String, ({LocalExpense previous, LocalExpense updated})>{
      for (final entry in state.entries)
        if (entry.key != expenseId) entry.key: entry.value,
    };
    state = Map<String, ({LocalExpense previous, LocalExpense updated})>.unmodifiable(
      next,
    );
  }
}

final v3OptimisticEditedExpensesProvider = NotifierProvider<
    V3OptimisticEditedExpensesNotifier,
    Map<String, ({LocalExpense previous, LocalExpense updated})>>(
  V3OptimisticEditedExpensesNotifier.new,
);

/// All active-home day-to-day spends across every month (transfers, bill/EMI
/// mirrors, and in-flight pending deletes excluded) as Together counts them:
/// without the spends that never left this phone (`V3.20g`), so both phones
/// agree. The owner's own view reads
/// [v3AllDayToDaySpendsWithUnsharedProvider].
final v3AllDayToDaySpendsProvider = Provider<List<LocalExpense>>((ref) {
  return withoutUnshared(
    ref.watch(v3AllDayToDaySpendsWithUnsharedProvider),
    ref.watch(v3UnsharedIdsProvider),
    (e) => e.id,
  );
});

/// Every day-to-day spend on this phone, the unshared ones too (`V3.20g`).
final v3AllDayToDaySpendsWithUnsharedProvider =
    Provider<List<LocalExpense>>((ref) {
  final rawExpenses =
      ref.watch(activeHomeExpensesProvider).value ?? const <LocalExpense>[];
  final pendingIds = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.expense),
  );
  final optimistic = ref.watch(v3OptimisticEditedExpensesProvider);

  return List<LocalExpense>.unmodifiable(<LocalExpense>[
    for (final raw in rawExpenses)
      if (!pendingIds.contains(raw.id))
        () {
          final opt = optimistic[raw.id];
          final effective =
              (opt != null && raw == opt.previous) ? opt.updated : raw;
          return effective;
        }()
    ].where(isDayToDaySpend));
});

/// The one category list for Cove v3 (`V3.9g`): the eight v3 categories in
/// the Add a spend frame's order ([V3SpendCategory.chipOrder]), then every
/// other category that exists in the data (v2 custom, Saba's custom ones,
/// any name in spends or budgets) in Saba's order, the rest by spend count. Hidden ones
/// stay in this list with `hidden: true` so totals, the stacked bar and old
/// spends still see them. Every screen reads this provider or
/// [v3PickerCategoriesProvider]; none builds its own list.
final v3CategoriesProvider = Provider<List<V3SpendCategoryOption>>((ref) {
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final settings = ref.watch(v3CategorySettingsProvider);
  final budgetLabels = <String>{
    for (final row in ref.watch(v3EffectiveBudgetMonthsProvider))
      ...decodeBudgetCategoryMap(row.categoryJson).keys,
  };
  return buildV3SpendCategoryOptions(
    expenses: allSpends,
    customCategories: <String>[
      ...ref.watch(customCategoriesProvider),
      for (final c in settings.custom) c.name,
      ...budgetLabels,
    ],
    // Only categories that exist in the data (`V3.9g`): v2 defaults with no
    // spend, budget or custom entry stay out, as on Filter spends before.
    predefinedV2Categories: const <String>[],
    hidden: settings.hidden,
    order: settings.order,
    removed: settings.removed,
  );
});

/// [v3CategoriesProvider] without hidden categories: Add chips, Filter chips.
final v3PickerCategoriesProvider = Provider<List<V3SpendCategoryOption>>(
  (ref) => visibleV3Categories(ref.watch(v3CategoriesProvider)),
);

/// The categories after the eight, from [v3CategoriesProvider] (`V3.2b`).
final v3UnmappedSpendCategoriesProvider = Provider<List<String>>((ref) {
  return List<String>.unmodifiable(<String>[
    for (final c in ref.watch(v3CategoriesProvider))
      if (!c.isCanonicalV3) c.label,
  ]);
});

/// Day-to-day spends filtered to a single `'YYYY-MM'` [month].
final v3MonthSpendsProvider =
    Provider.family<List<LocalExpense>, String>((ref, month) {
  return _monthSpends(ref, ref.watch(v3AllDayToDaySpendsProvider), month);
});

/// [v3MonthSpendsProvider] with this phone's unshared spends (`V3.20g`): the
/// owner's own view.
final v3MonthSpendsWithUnsharedProvider =
    Provider.family<List<LocalExpense>, String>((ref, month) {
  if (ref.watch(v3UnsharedIdsProvider).isEmpty) {
    return ref.watch(v3MonthSpendsProvider(month));
  }
  return _monthSpends(
    ref,
    ref.watch(v3AllDayToDaySpendsWithUnsharedProvider),
    month,
  );
});

List<LocalExpense> _monthSpends(
  Ref ref,
  List<LocalExpense> allSpends,
  String month,
) {
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  return List<LocalExpense>.unmodifiable(
    filterMonthDayToDaySpends(
      expenses: allSpends,
      month: month,
      now: now,
      timeZoneOffset: tzOffset,
    ),
  );
}

/// Computed [MonthSpendTotals] for a given `'YYYY-MM'` [month].
final v3MonthSpendTotalsProvider =
    Provider.family<MonthSpendTotals, String>((ref, month) {
  final monthSpends = ref.watch(v3MonthSpendsProvider(month));
  final monthBudget = ref.watch(v3BudgetForMonthProvider(month));
  final warnAtPercent = ref.watch(v3BudgetWarnAtPercentProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  return computeMonthSpendTotals(
    month: month,
    expenses: monthSpends,
    monthBudget: monthBudget,
    now: now,
    timeZoneOffset: tzOffset,
    warnAtShare: warnAtPercent / 100.0,
  );
});

/// Computed [MonthSpendTotals] for the currently viewed month on Spends.
final v3ActiveMonthSpendTotalsProvider = Provider<MonthSpendTotals>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  return ref.watch(v3MonthSpendTotalsProvider(month));
});

/// Computed [MonthSpendTotals] strictly for the current calendar month (never
/// affected by browsing an older month in the Month picker).
final v3CurrentMonthSpendTotalsProvider = Provider<MonthSpendTotals>((ref) {
  final currentMonth = formatBudgetMonthKey(ref.watch(homeClockNowProvider));
  return ref.watch(v3MonthSpendTotalsProvider(currentMonth));
});

/// Computed [WhoSpentSummary] (`You` + partner shares summing to `100`) for
/// a given `'YYYY-MM'` [month].
final v3WhoSpentForMonthProvider =
    Provider.family<WhoSpentSummary, String>((ref, month) {
  final monthSpends = ref.watch(v3MonthSpendsProvider(month));
  final header = ref.watch(v3HomeHeaderProvider);
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : kYourPartner;
  return computeWhoSpent(
    monthSpends: monthSpends,
    currentUserId: header.currentUserId,
    viewerLabel: 'You',
    partnerLabel: partnerLabel,
    viewerProfileName: header.viewer.name,
  );
});

/// Computed [WhoSpentSummary] for the currently viewed month on Spends.
final v3ActiveWhoSpentProvider = Provider<WhoSpentSummary>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  return ref.watch(v3WhoSpentForMonthProvider(month));
});

/// Whose spends show under the Who spent cards on Spends (`V3.15i`, change
/// 43, `692:16118`). `null` shows both.
enum V3SpendsWhoPick { viewer, partner }

/// The Who spent pick (`V3.15i`): a filter of the Spends page only.
///
/// It starts from the view pill (`V3.21b`, PROPOSED 4): "only mine" starts on
/// you, "only theirs" on the partner, Together (and no partner) on no pick.
/// Changing the pill, or the month, starts it again from the pill; tapping a
/// card changes it for the page only and never moves the pill. It clears when
/// you leave Spends (auto-dispose: Spends is always a pushed route).
class V3SpendsWhoPickNotifier extends Notifier<V3SpendsWhoPick?> {
  V3SpendsWhoPickNotifier({this.initial});

  /// Starting pick, for goldens and tests only (wins over the pill).
  final V3SpendsWhoPick? initial;

  @override
  V3SpendsWhoPick? build() {
    ref.watch(v3EffectiveSpendMonthProvider);
    final hasPartner = ref.watch(activeHomeHasPartnerProvider);
    final view = ref.watch(v3ViewProvider);
    if (initial != null) return initial;
    if (!hasPartner) return null;
    return switch (view) {
      V3View.together => null,
      V3View.viewer => V3SpendsWhoPick.viewer,
      V3View.partner => V3SpendsWhoPick.partner,
    };
  }

  /// Tapping the picked card again shows both.
  void toggle(V3SpendsWhoPick who) => state = state == who ? null : who;
}

final v3SpendsWhoPickProvider =
    NotifierProvider.autoDispose<V3SpendsWhoPickNotifier, V3SpendsWhoPick?>(
  V3SpendsWhoPickNotifier.new,
);

/// Keeps the spends of [pick] only, by the Who spent cards' own rule
/// ([isSpendPaidByViewer]): a spend counts as the person in `paidBy`, so a
/// spend saved as Both counts as whoever logged it.
List<LocalExpense> filterSpendsByWhoPick(
  Iterable<LocalExpense> spends, {
  required V3SpendsWhoPick? pick,
  required String? currentUserId,
  String? viewerName,
}) {
  if (pick == null) return List<LocalExpense>.unmodifiable(spends);
  return List<LocalExpense>.unmodifiable(<LocalExpense>[
    for (final e in spends)
      if (isSpendPaidByViewer(
            e,
            currentUserId: currentUserId,
            viewerName: viewerName,
          ) ==
          (pick == V3SpendsWhoPick.viewer))
        e,
  ]);
}

/// The viewed month's spends under the Who spent pick, by who paid
/// (`V3.15i`): what the Categories and Daily totals read. Rows read
/// [v3PickedMonthRowSpendsProvider] (`V3.21b`). The hero and Who spent cards
/// read [v3MonthSpendsProvider] and stay for both.
final v3ActivePickedMonthSpendsProvider = Provider<List<LocalExpense>>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  final pick = ref.watch(v3SpendsWhoPickProvider);
  // Your own pick shows your unshared spends too (`V3.20g`).
  final monthSpends = ref.watch(
    pick == V3SpendsWhoPick.viewer
        ? v3MonthSpendsWithUnsharedProvider(month)
        : v3MonthSpendsProvider(month),
  );
  if (pick == null) return monthSpends;
  final header = ref.watch(v3HomeHeaderProvider);
  return filterSpendsByWhoPick(
    monthSpends,
    pick: pick,
    currentUserId: header.currentUserId,
    viewerName: header.viewer.name,
  );
});

/// How the Who spent pick reads each spend's row (`V3.21b`): whose spends
/// show, and the picked person's half of a Both spend.
final v3SpendsPickLensProvider = Provider<V3SpendsPickLens>((ref) {
  final pick = ref.watch(v3SpendsWhoPickProvider);
  if (pick == null) return V3SpendsPickLens.everyone;
  final header = ref.watch(v3HomeHeaderProvider);
  final scopes = ref.watch(v3PersonViewScopesProvider);
  final forViewer = pick == V3SpendsWhoPick.viewer;
  return V3SpendsPickLens(
    forViewer: forViewer,
    currentUserId: header.currentUserId,
    viewerName: header.viewer.name,
    personScope: scopes == null
        ? null
        : (forViewer ? scopes.viewer : scopes.partner),
  );
});

/// The viewed month's spends the rows list under the pick (`V3.21b`): the
/// picked person's own spends and every Both spend (at their part). Without
/// a pick, the whole month. The filter sheet narrows this further
/// ([v3FilteredAllTabSpendsProvider]).
final v3PickedMonthRowSpendsProvider = Provider<List<LocalExpense>>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  final pick = ref.watch(v3SpendsWhoPickProvider);
  final monthSpends = ref.watch(
    pick == V3SpendsWhoPick.viewer
        ? v3MonthSpendsWithUnsharedProvider(month)
        : v3MonthSpendsProvider(month),
  );
  if (pick == null) return monthSpends;
  final lens = ref.watch(v3SpendsPickLensProvider);
  return List<LocalExpense>.unmodifiable(monthSpends.where(lens.shows));
});

/// Per-category rows (count, total, share %, left / over budget, sorted by
/// total descending) for a given `'YYYY-MM'` [month].
final v3CategorySpendRowsForMonthProvider =
    Provider.family<List<CategorySpendRow>, String>((ref, month) {
  final monthSpends = ref.watch(v3MonthSpendsProvider(month));
  final monthBudget = ref.watch(v3BudgetForMonthProvider(month));
  return computeCategorySpendRows(
    monthSpends: monthSpends,
    monthBudget: monthBudget,
  );
});

/// Per-category rows for the currently viewed month on Spends.
///
/// With a Who spent pick (`V3.15i`) the rows are that person's and carry no
/// budget left, since budgets are shared. They count by who paid: the frame
/// of the pick (692:16118) shows Ancy's categories adding up to her Who spent
/// card, so they do not take the rows' halves (`V3.21c` keeps them; the
/// Category sheet's total may differ, see `V3_DECISIONS.md`).
final v3ActiveCategorySpendRowsProvider =
    Provider<List<CategorySpendRow>>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  if (ref.watch(v3SpendsWhoPickProvider) == null) {
    return ref.watch(v3CategorySpendRowsForMonthProvider(month));
  }
  return computeCategorySpendRows(
    monthSpends: ref.watch(v3ActivePickedMonthSpendsProvider),
    monthBudget: _sharedTotalOnly(ref.watch(v3BudgetForMonthProvider(month))),
  );
});

/// [b] without its category budgets: in one person's pick a category has no
/// budget left, since budgets are shared (`V3.15i`).
MonthBudget _sharedTotalOnly(MonthBudget b) => MonthBudget(
      month: b.month,
      source: b.source,
      sourceMonth: b.sourceMonth,
      total: b.total,
    );

/// Biggest spends (top 3 + `"43% of all spends"` share + full `allByAmount` and
/// `allByDateDesc` lists) for a given `'YYYY-MM'` [month].
final v3BiggestSpendsForMonthProvider =
    Provider.family<BiggestSpendsSummary, String>((ref, month) {
  final monthSpends = ref.watch(v3MonthSpendsProvider(month));
  return computeBiggestSpends(monthSpends: monthSpends);
});

/// Biggest spends for the currently viewed month on Spends.
final v3ActiveBiggestSpendsProvider = Provider<BiggestSpendsSummary>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  if (ref.watch(v3SpendsWhoPickProvider) == null) {
    return ref.watch(v3BiggestSpendsForMonthProvider(month));
  }
  // Rows: the picked person's spends and Both spends, by the part they show.
  final lens = ref.watch(v3SpendsPickLensProvider);
  return computeBiggestSpends(
    monthSpends: ref.watch(v3PickedMonthRowSpendsProvider),
    amountOf: lens.amountOf,
  );
});

/// Daily spend & cumulative line series for a given `'YYYY-MM'` [month].
final v3DailySpendSeriesForMonthProvider =
    Provider.family<DailySpendSeries, String>((ref, month) {
  final monthSpends = ref.watch(v3MonthSpendsProvider(month));
  final monthBudget = ref.watch(v3BudgetForMonthProvider(month));
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  return computeDailySpendSeries(
    month: month,
    expenses: monthSpends,
    monthBudget: monthBudget,
    now: now,
    timeZoneOffset: tzOffset,
  );
});

/// Daily spend & cumulative line series for the currently viewed month on Spends.
final v3ActiveDailySpendSeriesProvider = Provider<DailySpendSeries>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  if (ref.watch(v3SpendsWhoPickProvider) == null) {
    return ref.watch(v3DailySpendSeriesForMonthProvider(month));
  }
  // The rows' list (`V3.21c`): a bar equals its Day sheet's total.
  return computeDailySpendSeries(
    month: month,
    expenses: ref.watch(v3PickedMonthRowSpendsProvider),
    monthBudget: ref.watch(v3BudgetForMonthProvider(month)),
    now: ref.watch(homeClockNowProvider),
    timeZoneOffset: ref.watch(homeTimeZoneOffsetProvider),
    amountOf: ref.watch(v3SpendsPickLensProvider).amountOf,
  );
});

/// The other person's spends on [day] of the viewed month under the pick
/// (`V3.21c`): what the Day sheet lists disabled. Empty without a pick.
final v3PickOthersOnDayProvider =
    Provider.family<List<LocalExpense>, int>((ref, day) {
  final lens = ref.watch(v3SpendsPickLensProvider);
  if (!lens.isPicked) return const <LocalExpense>[];
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  final days = ref.watch(v3DailySpendSeriesForMonthProvider(month)).days;
  if (day < 1 || day > days.length) return const <LocalExpense>[];
  return List<LocalExpense>.unmodifiable(
    days[day - 1].spends.where((e) => !lens.shows(e)),
  );
});

/// Newest-first day groups for the `All` tab in a given `'YYYY-MM'` [month].
final v3DaySpendGroupsForMonthProvider =
    Provider.family<List<DaySpendGroup>, String>((ref, month) {
  final monthSpends = ref.watch(v3MonthSpendsProvider(month));
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  return groupSpendsByDayDesc(
    monthSpends: monthSpends,
    now: now,
    timeZoneOffset: tzOffset,
  );
});

/// Newest-first day groups for the currently viewed month on Spends.
final v3ActiveDaySpendGroupsProvider = Provider<List<DaySpendGroup>>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  if (ref.watch(v3SpendsWhoPickProvider) == null) {
    return ref.watch(v3DaySpendGroupsForMonthProvider(month));
  }
  return groupSpendsByDayDesc(
    monthSpends: ref.watch(v3PickedMonthRowSpendsProvider),
    now: ref.watch(homeClockNowProvider),
    timeZoneOffset: ref.watch(homeTimeZoneOffsetProvider),
    amountOf: ref.watch(v3SpendsPickLensProvider).amountOf,
  );
});

/// Deduplicated recent day-to-day spends across all months for `"Add again"`
/// (`V3.2c`) and `"Last time ₹..."` (`V3.2b` item 6c).
final v3RepeatableSpendsProvider = Provider<List<LocalExpense>>((ref) {
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  return recentRepeatableSpends(expenses: allSpends);
});

/// Lookup map (`accountId -> LocalAccount`) across active and stopped accounts
/// in the active home (`V3.5c` items 2 & 3).
final v3AccountsByIdMapProvider = Provider<Map<String, LocalAccount>>((ref) {
  final accounts = ref.watch(v3FilteredAccountsProvider);
  if (accounts.isEmpty) return const <String, LocalAccount>{};
  return Map<String, LocalAccount>.unmodifiable(<String, LocalAccount>{
    for (final acc in accounts) acc.id: acc,
  });
});

/// Active (`closedAt == null`) tracked cards in the active home, ordered by
/// `(createdAt asc, id asc)` (`V3.5c` item 1).
final v3ActiveCardAccountsProvider = Provider<List<LocalAccount>>((ref) {
  final accounts = ref.watch(v3FilteredAccountsProvider);
  if (accounts.isEmpty) return const <LocalAccount>[];
  final cards = <LocalAccount>[
    for (final acc in accounts)
      if (acc.closedAt == null && acc.kind == AccountKind.card.wireValue) acc,
  ]..sort((a, b) {
      final cmp = a.createdAt.compareTo(b.createdAt);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
  return List<LocalAccount>.unmodifiable(cards);
});

/// Records the payment method and optional `accountRef` most recently saved by
/// the user in this session (`V3.5c` item 1) so the next `Add a spend` step 2
/// immediately reflects the last-used rule even before Drift's stream settles
/// or when the user logged a spend for their partner on this device.
class V3LastSavedSpendPaymentNotifier extends Notifier<
    ({String paymentMethod, String? accountRef, DateTime savedAt})?> {
  @override
  ({String paymentMethod, String? accountRef, DateTime savedAt})? build() {
    ref.watch(activeHomeIdProvider);
    return null;
  }

  void recordSave({
    required String paymentMethod,
    required String? accountRef,
    required DateTime savedAt,
  }) {
    final cleanRef = accountRef?.trim();
    state = (
      paymentMethod: paymentMethod.trim(),
      accountRef: (cleanRef == null || cleanRef.isEmpty) ? null : cleanRef,
      savedAt: savedAt,
    );
  }
}

final v3LastSavedSpendPaymentProvider = NotifierProvider<
    V3LastSavedSpendPaymentNotifier,
    ({String paymentMethod, String? accountRef, DateTime savedAt})?>(
  V3LastSavedSpendPaymentNotifier.new,
);

/// Resolves the active tracked card ID to preselect on `Add a spend` step 2
/// (`V3.5c` item 1): non-null **only** when the user's last spend used a card
/// that is still active; `null` otherwise (`UPI` default, nothing else guessed).
final v3PreselectedSpendCardIdProvider = Provider<String?>((ref) {
  final activeCards = ref.watch(v3ActiveCardAccountsProvider);
  if (activeCards.isEmpty) return null;

  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final lastSaved = ref.watch(v3LastSavedSpendPaymentProvider);

  if (lastSaved != null) {
    var newerStoredViewerSpendExists = false;
    for (final exp in allSpends) {
      if (!exp.createdAt.isAfter(lastSaved.savedAt)) continue;
      if (isSpendPaidByViewer(
        exp,
        currentUserId: header.currentUserId,
        viewerName: header.viewer.name,
      )) {
        newerStoredViewerSpendExists = true;
        break;
      }
    }
    if (!newerStoredViewerSpendExists) {
      if (normalizeSpendPaymentMethodKey(lastSaved.paymentMethod) != 'card') {
        return null;
      }
      final refId = lastSaved.accountRef;
      if (refId == null || refId.isEmpty) return null;
      return activeCards.any((c) => c.id == refId) ? refId : null;
    }
  }

  return resolveLastUsedCardIdForSpend(
    expenses: allSpends,
    accounts: activeCards,
    currentUserId: header.currentUserId,
    viewerProfileName: header.viewer.name,
  );
});

/// Complete immutable [V3MonthSpendSnapshot] for a given `'YYYY-MM'` [month].
final v3MonthSpendSnapshotProvider =
    Provider.family<V3MonthSpendSnapshot, String>((ref, month) {
  final monthSpends = ref.watch(v3MonthSpendsProvider(month));
  final monthBudget = ref.watch(v3BudgetForMonthProvider(month));
  final warnAtPercent = ref.watch(v3BudgetWarnAtPercentProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : kYourPartner;
  return V3MonthSpendSnapshot.compute(
    month: month,
    allExpenses: monthSpends,
    monthBudget: monthBudget,
    now: now,
    currentUserId: header.currentUserId,
    viewerLabel: 'You',
    partnerLabel: partnerLabel,
    viewerProfileName: header.viewer.name,
    timeZoneOffset: tzOffset,
    warnAtShare: warnAtPercent / 100.0,
  );
});

/// Complete immutable [V3MonthSpendSnapshot] for the currently viewed month.
final v3ActiveMonthSpendSnapshotProvider =
    Provider<V3MonthSpendSnapshot>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  return ref.watch(v3MonthSpendSnapshotProvider(month));
});

/// Sort order for the Spends `All` tab (`V3.2g` item 2 & `V3.2h` item 2):
/// - [dateDesc]: newest-first grouped by day (default when opening `All`).
/// - [amountDesc]: highest-amount-first flat list (opened by `"See all"` on
///   `"Biggest spends"`, filtered to nothing).
enum V3SpendsAllSort {
  dateDesc,
  amountDesc,
}

class V3SpendsAllSortNotifier extends Notifier<V3SpendsAllSort> {
  @override
  V3SpendsAllSort build() => V3SpendsAllSort.dateDesc;

  void setSort(V3SpendsAllSort sort) {
    state = sort;
  }

  void resetToDefault() {
    state = V3SpendsAllSort.dateDesc;
  }
}

final v3SpendsAllSortProvider =
    NotifierProvider<V3SpendsAllSortNotifier, V3SpendsAllSort>(
  V3SpendsAllSortNotifier.new,
);

/// Computed `Bills` foot section data for a given `'YYYY-MM'` [month] (`null`
/// when the home has zero active bills).
final v3SpendsBillsFootForMonthProvider =
    Provider.family<SpendsBillsFootData?, String>((ref, month) {
  final rawSubs = ref.watch(activeHomeSubscriptionsProvider).value ??
      const <LocalSubscription>[];
  final pendingIds = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.commitment),
  );
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  return computeSpendsBillsFootData(
    subscriptions: rawSubs,
    month: month,
    now: now,
    timeZoneOffset: tzOffset,
    deletedIds: pendingIds,
  );
});

/// Computed `Bills` foot section data for the currently viewed month on Spends.
final v3ActiveSpendsBillsFootProvider = Provider<SpendsBillsFootData?>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  return ref.watch(v3SpendsBillsFootForMonthProvider(month));
});

/// Computed [CategoryDetailData] for `(month, categoryLabel)` (`486:13978`).
final v3CategoryDetailForMonthProvider = Provider.family<CategoryDetailData,
    ({String month, String categoryLabel})>((ref, args) {
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final monthBudget = ref.watch(v3BudgetForMonthProvider(args.month));
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : kYourPartner;
  return computeCategoryDetailData(
    categoryLabel: args.categoryLabel,
    month: args.month,
    allExpenses: allSpends,
    monthBudget: monthBudget,
    now: now,
    currentUserId: header.currentUserId,
    viewerLabel: 'You',
    partnerLabel: partnerLabel,
    viewerProfileName: header.viewer.name,
    timeZoneOffset: tzOffset,
  );
});

/// [CategoryDetailData] for [categoryLabel] in the viewed month under the
/// pick (`V3.21c`): the picked person's spends (Both at their part) in one
/// group, with no category budget. Without a pick, as
/// [v3ActiveCategoryDetailProvider].
final v3PickedCategoryDetailProvider =
    Provider.family<CategoryDetailData, String>((ref, categoryLabel) {
  final pick = ref.watch(v3SpendsWhoPickProvider);
  if (pick == null) {
    return ref.watch(v3ActiveCategoryDetailProvider(categoryLabel));
  }
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  final lens = ref.watch(v3SpendsPickLensProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final all = ref.watch(
    pick == V3SpendsWhoPick.viewer
        ? v3AllDayToDaySpendsWithUnsharedProvider
        : v3AllDayToDaySpendsProvider,
  );
  final partnerName = header.partner?.name.trim() ?? '';
  return computeCategoryDetailData(
    categoryLabel: categoryLabel,
    month: month,
    allExpenses: all.where(lens.shows),
    monthBudget: _sharedTotalOnly(ref.watch(v3BudgetForMonthProvider(month))),
    now: ref.watch(homeClockNowProvider),
    currentUserId: header.currentUserId,
    viewerProfileName: header.viewer.name,
    timeZoneOffset: ref.watch(homeTimeZoneOffsetProvider),
    amountOf: lens.amountOf,
    oneGroup: pick == V3SpendsWhoPick.viewer
        ? (id: 'viewer', label: 'You')
        : (
            id: 'partner',
            label: partnerName.isEmpty ? kYourPartner : partnerName,
          ),
  );
});

/// The other person's spends in [categoryLabel] this month under the pick
/// (`V3.21c`): what the Category sheet lists disabled. Empty without a pick.
final v3PickOthersInCategoryProvider =
    Provider.family<List<LocalExpense>, String>((ref, categoryLabel) {
  final lens = ref.watch(v3SpendsPickLensProvider);
  if (!lens.isPicked) return const <LocalExpense>[];
  final detail = ref.watch(v3ActiveCategoryDetailProvider(categoryLabel));
  return List<LocalExpense>.unmodifiable(sortSpendsByDateDesc([
    for (final g in detail.personGroups)
      for (final e in g.spends)
        if (!lens.shows(e)) e,
  ]));
});

/// Computed [CategoryDetailData] for [categoryLabel] in the currently viewed
/// month on Spends.
final v3ActiveCategoryDetailProvider =
    Provider.family<CategoryDetailData, String>((ref, categoryLabel) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  return ref.watch(
    v3CategoryDetailForMonthProvider(
      (month: month, categoryLabel: categoryLabel),
    ),
  );
});

// ============================================================================
// V3.2j — SEARCH, FILTER & MONTH PICKER PROVIDERS
// ============================================================================

/// `PAID WITH` options for `Filter spends` (`486:14221` & `V3.5c` item 4:
/// `UPI`, `Cash`, tracked cards & accounts, `Bank transfer`, plus plain `Card`
/// when no cards exist and any custom stored methods).
final v3FilterPaymentOptionsProvider =
    Provider<List<V3SpendPaymentFilterOption>>((ref) {
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final accounts = ref.watch(v3FilteredAccountsProvider);
  final filter = ref.watch(v3SpendsFilterProvider);
  return buildV3FilterPaymentOptions(
    expenses: allSpends,
    accounts: accounts,
    selectedAccountId: filter.accountId,
    selectedPaymentMethod: filter.paymentMethod,
  );
});

/// Shared [V3SpendFilter] state applied to `Search` (`486:14166`) and the
/// Spends `All` tab (`V3.2j` item 2).
///
/// Never alters [v3ActiveMonthSpendTotalsProvider] (`V3SpendsBudgetCard`),
/// which always reflects the whole viewed month.
class V3SpendsFilterNotifier extends Notifier<V3SpendFilter> {
  @override
  V3SpendFilter build() => const V3SpendFilter();

  void setFilter(V3SpendFilter next) {
    state = next;
  }

  void setWho(V3SpendWhoFilter who) {
    state = state.copyWith(who: who);
  }

  void setCategory(String? category) {
    state = state.copyWith(category: category);
  }

  void setPaymentMethod(String? paymentMethod) {
    state = state.copyWith(paymentMethod: paymentMethod, accountId: null);
  }

  void setAccountId(String? accountId) {
    state = state.copyWith(accountId: accountId, paymentMethod: null);
  }

  void setMonthScope({
    required V3SpendMonthFilterMode mode,
    String? specificMonth,
  }) {
    state = state.copyWith(
      monthMode: mode,
      specificMonth:
          mode == V3SpendMonthFilterMode.specificMonth ? specificMonth : null,
    );
  }

  void setDateRange({DateTime? startDate, DateTime? endDate}) {
    state = state.copyWith(startDate: startDate, endDate: endDate);
  }

  void setAmountRange({double? minAmount, double? maxAmount}) {
    state = state.copyWith(minAmount: minAmount, maxAmount: maxAmount);
  }

  void clearAll() {
    state = const V3SpendFilter();
  }
}

final v3SpendsFilterProvider =
    NotifierProvider<V3SpendsFilterNotifier, V3SpendFilter>(
  V3SpendsFilterNotifier.new,
);

/// Removable filter chip descriptors (`<Label> ×`) for the Spends `All` tab
/// when [v3SpendsFilterProvider] has active filters.
final v3AllTabRemovableChipsProvider =
    Provider<List<V3RemovableFilterChipSpec>>((ref) {
  final filter = ref.watch(v3SpendsFilterProvider);
  final viewedMonth = ref.watch(v3EffectiveSpendMonthProvider);
  final accounts = ref.watch(v3FilteredAccountsProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final zonedNow = (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : kYourPartner;
  return filter.buildRemovableChips(
    viewedMonth: viewedMonth,
    partnerLabel: partnerLabel,
    now: zonedNow,
    accounts: accounts,
  );
});

/// Filtered newest-first spends for the Spends `All` tab (`V3.2j` item 2).
final v3FilteredAllTabSpendsProvider = Provider<List<LocalExpense>>((ref) {
  final filter = ref.watch(v3SpendsFilterProvider);
  final viewedMonth = ref.watch(v3EffectiveSpendMonthProvider);
  if (!filter.hasActiveAllTabFilters(viewedMonth: viewedMonth)) {
    return sortSpendsByDateDesc(ref.watch(v3PickedMonthRowSpendsProvider));
  }
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final accountsById = ref.watch(v3AccountsByIdMapProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final filtered = filterAndSearchSpends(
    expenses: allSpends,
    filter: filter,
    viewedMonth: viewedMonth,
    now: now,
    currentUserId: header.currentUserId,
    viewerProfileName: header.viewer.name,
    timeZoneOffset: tzOffset,
    accountsById: accountsById,
  );
  final lens = ref.watch(v3SpendsPickLensProvider);
  return List<LocalExpense>.unmodifiable(filtered.where(lens.shows));
});

/// Filtered amount-descending spends for `V3SpendsAmountSortedList` when filters
/// are active alongside `V3SpendsAllSort.amountDesc`.
final v3FilteredAllTabAmountSortedSpendsProvider =
    Provider<List<LocalExpense>>((ref) {
  final filter = ref.watch(v3SpendsFilterProvider);
  final viewedMonth = ref.watch(v3EffectiveSpendMonthProvider);
  if (!filter.hasActiveAllTabFilters(viewedMonth: viewedMonth)) {
    return ref.watch(v3ActiveBiggestSpendsProvider).allByAmount;
  }
  final filtered = ref.watch(v3FilteredAllTabSpendsProvider);
  return computeBiggestSpends(
    monthSpends: filtered,
    amountOf: ref.watch(v3SpendsPickLensProvider).amountOf,
  ).allByAmount;
});

/// Offered months (`<= currentMonth`, current month never blank, future months
/// excluded, each with its own `V3.2a` historical budget) for
/// `V3MonthMenu` (`692:18379`).
final v3MonthPickerItemsProvider = Provider<List<MonthPickerItem>>((ref) {
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
  final homeBudget = ref.watch(
    activeHomeProvider.select((h) => h.value?.monthlyBudget),
  );
  final fallbackBudget = ref.watch(monthlyBudgetProvider);
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  return computeMonthPickerItems(
    expenses: allSpends,
    budgetRows: budgetRows,
    now: now,
    legacyMonthlyBudget: homeBudget ?? fallbackBudget,
    timeZoneOffset: tzOffset,
  );
});

// ============================================================================
// V3.2k — BUDGET SETUP & BUDGET HELD CELEBRATION PROVIDERS
// ============================================================================

/// Device-local `"Warn me at"` percentage (`70`, `80`, or `90`, defaulting to
/// `80`) per active home (`486:14354`, `spends.js:420`).
class V3BudgetWarnAtPercentNotifier extends Notifier<int> {
  static const String _kPrefPrefix = 'v3_budget_warn_at_pct_';
  static final Map<String, int> _memoryCache = <String, int>{};

  static void resetTestState() {
    _memoryCache.clear();
  }

  @override
  int build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _memoryCache[homeId];
    _hydrateFromPrefs(homeId);
    return cached ?? kDefaultBudgetWarnAtPercent;
  }

  Future<void> _hydrateFromPrefs(String homeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getInt('$_kPrefPrefix$homeId');
      if (stored != null && kBudgetWarnAtPercentOptions.contains(stored)) {
        _memoryCache[homeId] = stored;
        if (ref.mounted && state != stored) {
          state = stored;
        }
      }
    } catch (_) {
      // Ignore in headless tests without SharedPreferences mock.
    }
  }

  Future<void> setPercent(int percent) async {
    if (!kBudgetWarnAtPercentOptions.contains(percent)) return;
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    _memoryCache[homeId] = percent;
    state = percent;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('$_kPrefPrefix$homeId', percent);
    } catch (_) {
      // Ignore in headless tests without SharedPreferences mock.
    }
  }
}

final v3BudgetWarnAtPercentProvider =
    NotifierProvider<V3BudgetWarnAtPercentNotifier, int>(
  V3BudgetWarnAtPercentNotifier.new,
);

/// Device-local seen-months set for the `"Budget held"` celebration (`486:15440`,
/// `V3.2k` item 4: `"Dismiss marks it seen (device-local flag, per month)"`).
///
/// Keyed per `homeId` in [SharedPreferences] (`v3_budget_held_seen_<homeId>`)
/// with a synchronous in-memory mirror so marking a month seen suppresses
/// re-presentation immediately on the same frame.
class V3BudgetHeldSeenNotifier extends Notifier<Set<String>> {
  static const String _kPrefPrefix = 'v3_budget_held_seen_';
  static final Map<String, Set<String>> _memoryCache = <String, Set<String>>{};

  /// Clears the in-memory cache between isolated unit/widget tests.
  static void resetTestState() {
    _memoryCache.clear();
  }

  @override
  Set<String> build() {
    final homeId = ref.watch(activeHomeIdProvider) ?? 'default';
    final cached = _memoryCache[homeId];
    ensureHydrated();
    return cached != null ? Set<String>.unmodifiable(cached) : const <String>{};
  }

  /// Ensures device-local seen flags for the active home have been loaded from
  /// [SharedPreferences] before evaluating cold-start celebration triggers.
  Future<Set<String>> ensureHydrated() async {
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('$_kPrefPrefix$homeId');
      final merged = <String>{
        ...?_memoryCache[homeId],
        if (list != null) ...list.where(isValidBudgetMonthKey),
      };
      _memoryCache[homeId] = merged;
      if (ref.mounted &&
          (merged.length != state.length || !state.containsAll(merged))) {
        state = Set<String>.unmodifiable(merged);
      }
      return Set<String>.unmodifiable(merged);
    } catch (_) {
      return state;
    }
  }

  /// Marks [month] (`'YYYY-MM'`) seen on this device for the active home.
  Future<void> markSeen(String month) async {
    if (!isValidBudgetMonthKey(month)) return;
    final homeId = ref.read(activeHomeIdProvider) ?? 'default';
    final next = <String>{
      ...?_memoryCache[homeId],
      ...state,
      month,
    };
    _memoryCache[homeId] = next;
    state = Set<String>.unmodifiable(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = next.toList()..sort();
      await prefs.setStringList('$_kPrefPrefix$homeId', sorted);
    } catch (_) {
      // Ignore in headless tests without SharedPreferences mock.
    }
  }
}

final v3BudgetHeldSeenMonthsProvider =
    NotifierProvider<V3BudgetHeldSeenNotifier, Set<String>>(
  V3BudgetHeldSeenNotifier.new,
);

/// Evaluates whether the `"Budget held"` celebration (`486:15440`) should
/// auto-present on open (`V3.2k` item 4). Returns `null` mid-month, when the
/// ended month went over budget or had no budget, or once dismissed/seen.
final v3PendingBudgetHeldCelebrationProvider =
    Provider<BudgetHeldCelebrationData?>((ref) {
  final now = ref.watch(homeClockNowProvider);
  final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final budgetRows = ref.watch(v3EffectiveBudgetMonthsProvider);
  final seenMonths = ref.watch(v3BudgetHeldSeenMonthsProvider);
  final home = ref.watch(activeHomeProvider).value;
  final fallbackBudget = ref.watch(monthlyBudgetProvider);
  final hasPartner = ref.watch(activeHomeHasPartnerProvider);
  final header = ref.watch(v3HomeHeaderProvider);
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : kYourPartner;

  return computePendingBudgetHeldCelebration(
    now: now,
    expenses: allSpends,
    budgetRows: budgetRows,
    seenMonths: seenMonths,
    legacyMonthlyBudget: home?.monthlyBudget ?? fallbackBudget,
    homeCreatedAt: home?.createdAt,
    hasPartner: hasPartner,
    partnerLabel: partnerLabel,
    timeZoneOffset: tzOffset,
  );
});
