import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_inline_mono_text.dart';
import '../commitments/view_share.dart' show V3ViewShare;
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'spend_in_view.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import 'v3_spends_categories_sections.dart';
import '../view/partner_words.dart';

/// Immutable flattened entry in the `All` tab's lazy [SliverList.builder] so
/// scrolling hundreds of spends performs zero per-frame list allocations.
@immutable
sealed class V3AllTabListEntry {
  const V3AllTabListEntry();
}

/// Day group header (`"21 OCT · TODAY"` + `"₹5,631"`) in the `All` tab (`486:13837`).
@immutable
class V3AllTabDayHeaderEntry extends V3AllTabListEntry {
  final DaySpendGroup group;
  final bool isFirstGroup;

  const V3AllTabDayHeaderEntry({
    required this.group,
    required this.isFirstGroup,
  });
}

/// Spend row entry inside a day group in the `All` tab (`486:13842`), with
/// display labels precomputed once per month change so scroll frames perform
/// zero string/category/currency formatting.
@immutable
class V3AllTabSpendRowEntry extends V3AllTabListEntry {
  final LocalExpense expense;
  final String whoLabel;
  final Color precomputedDotColor;
  final String precomputedMetaStr;
  final String precomputedSemanticSummary;
  final bool isLastInDay;

  /// What the Who spent pick shows of the spend (`V3.21b`); null in full.
  final V3ViewShare? share;

  const V3AllTabSpendRowEntry({
    required this.expense,
    required this.whoLabel,
    required this.precomputedDotColor,
    required this.precomputedMetaStr,
    required this.precomputedSemanticSummary,
    required this.isLastInDay,
    this.share,
  });
}

/// Memoized flattened entries for a given `'YYYY-MM'` [month] on the `All` tab.
final v3AllTabEntriesForMonthProvider =
    Provider.family<List<V3AllTabListEntry>, String>((ref, month) {
  return _allTabEntries(
    ref,
    ref.watch(v3DaySpendGroupsForMonthProvider(month)),
    V3SpendsPickLens.everyone,
  );
});

List<V3AllTabListEntry> _allTabEntries(
  Ref ref,
  List<DaySpendGroup> groups,
  V3SpendsPickLens lens,
) {
  if (groups.isEmpty) return const <V3AllTabListEntry>[];

  final header = ref.watch(v3HomeHeaderProvider);
  final accountsById = ref.watch(v3AccountsByIdMapProvider);
  final partnerLabel = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : kYourPartner;

  final entries = <V3AllTabListEntry>[];
  for (var gIdx = 0; gIdx < groups.length; gIdx++) {
    final group = groups[gIdx];
    entries.add(
      V3AllTabDayHeaderEntry(
        group: group,
        isFirstGroup: gIdx == 0,
      ),
    );
    final spends = group.spends;
    for (var sIdx = 0; sIdx < spends.length; sIdx++) {
      final exp = spends[sIdx];
      final byYou = isSpendPaidByViewer(
        exp,
        currentUserId: header.currentUserId,
        viewerName: header.viewer.name,
      );
      final whoLabel = byYou ? 'You' : partnerLabel;
      final categoryLabel = resolveSpendCategoryLabel(exp.category);
      final dotColor = resolveV3SpendCategoryMarkColor(exp.category);
      final howLabel = resolveSpendPaidWithLabel(
        exp,
        accountsById: accountsById,
      );
      final howSpeechLabel = resolveSpendPaidWithSpeechLabel(
        exp,
        accountsById: accountsById,
      );
      final metaParts = <String>[
        categoryLabel,
        whoLabel,
        ?howLabel,
      ];
      final metaStr = metaParts.join(' · ');
      final share = lens.isPicked ? lens.share(exp) : null;
      final amountStr = share == null
          ? '₹${formatCoveAmount(exp.amount)}'
          : spendAmountSpeech(
              exp,
              share,
              whose: lens.forViewer! ? 'your' : "${partnerMidSentence(partnerLabel)}'s",
            );
      final howSpeech = howSpeechLabel != null ? ', $howSpeechLabel' : '';
      final semanticSummary =
          '${exp.title}, $amountStr, $categoryLabel, paid by $whoLabel$howSpeech.';

      entries.add(
        V3AllTabSpendRowEntry(
          expense: exp,
          whoLabel: whoLabel,
          precomputedDotColor: dotColor,
          precomputedMetaStr: metaStr,
          precomputedSemanticSummary: semanticSummary,
          isLastInDay: sIdx == spends.length - 1,
          share: share,
        ),
      );
    }
  }
  return List<V3AllTabListEntry>.unmodifiable(entries);
}

/// Memoized flattened entries for the currently viewed month on the `All` tab:
/// the spends in view under the Who spent pick (`V3.21b`), each day's total
/// the sum of what its rows show.
final v3ActiveAllTabEntriesProvider = Provider<List<V3AllTabListEntry>>((ref) {
  final month = ref.watch(v3EffectiveSpendMonthProvider);
  if (ref.watch(v3SpendsWhoPickProvider) == null) {
    return ref.watch(v3AllTabEntriesForMonthProvider(month));
  }
  final lens = ref.watch(v3SpendsPickLensProvider);
  return _allTabEntries(
    ref,
    groupSpendsByDayDesc(
      monthSpends: ref.watch(v3PickedMonthRowSpendsProvider),
      now: ref.watch(homeClockNowProvider),
      timeZoneOffset: ref.watch(homeTimeZoneOffsetProvider),
      amountOf: lens.amountOf,
    ),
    lens,
  );
});

/// Sliver body of the `All` sub-tab on the v3 Spends page (`V3.2h` item 2 &
/// `V3.2j` item 2; Figma `486:13798` `Spends (v2 · Spends tab)` and
/// `03-prototype/src/spends.js` `listTab()`):
/// - Default (`[V3SpendsAllSort.dateDesc]`): every spend of the month grouped by
///   calendar day newest-first (`"21 OCT · TODAY"` + `"₹5,631"`), rendered lazily
///   via [SliverList.builder] (`addAutomaticKeepAlives: false`) using [V3Row]
///   (`title`, `12×12dp` category dot, `"<Category> · <Who> · <How>"`, full rupee
///   amount) so months with hundreds of spends stay strictly under `16ms`/frame.
/// - Active filters (`[v3SpendsFilterProvider]`): displays a removable chip row
///   (`<Filter> ×` + `"Clear all"`) above the filtered rows without ever altering
///   `V3SpendsBudgetCard` (`V3.2j` item 2).
/// - Amount sort (`[V3SpendsAllSort.amountDesc]`, opened via `"See all"` on
///   `"Biggest spends"`): delegates to [V3SpendsAmountSortedList] (also a lazy
///   [SliverList.builder] backed by [V3Row]).
/// - Quiet `"No spends yet."` line (`spends.js:118`) when the viewed month has
///   zero spends, or `"0 spends · ₹0"` (`spends.js:220`) when active filters
///   narrow a populated month to zero matches.
class V3SpendsAllTab extends ConsumerWidget {
  static const ValueKey<String> emptyStateKey =
      ValueKey<String>('v3_spends_all_empty');
  static const ValueKey<String> filteredEmptyStateKey =
      ValueKey<String>('v3_spends_all_filtered_empty');
  static const ValueKey<String> activeFilterBarKey =
      ValueKey<String>('v3_spends_all_filter_bar');
  static const ValueKey<String> clearAllFiltersKey =
      ValueKey<String>('v3_spends_all_clear_filters');
  static const ValueKey<String> lazyListKey =
      ValueKey<String>('v3_spends_all_lazy_list');

  static ValueKey<String> removableChipKey(
    V3RemovableFilterChipKind kind,
    String label,
  ) =>
      ValueKey<String>('v3_spends_all_filter_chip_${kind.name}_$label');

  static ValueKey<String> dayHeaderKey(DateTime date) => ValueKey<String>(
        'v3_spends_all_day_${date.year}_${date.month}_${date.day}',
      );

  static ValueKey<String> spendRowKey(String expenseId) =>
      ValueKey<String>('v3_spends_all_row_$expenseId');

  final ValueChanged<LocalExpense>? onTapSpend;

  const V3SpendsAllTab({
    super.key,
    this.onTapSpend,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sort = ref.watch(v3SpendsAllSortProvider);
    final viewedMonth = ref.watch(v3EffectiveSpendMonthProvider);
    final filter = ref.watch(v3SpendsFilterProvider);
    final hasActiveFilters =
        filter.hasActiveAllTabFilters(viewedMonth: viewedMonth);

    if (!hasActiveFilters) {
      if (sort == V3SpendsAllSort.amountDesc) {
        return V3SpendsAmountSortedList(onTapSpend: onTapSpend);
      }

      final entries = ref.watch(v3ActiveAllTabEntriesProvider);
      if (entries.isEmpty) {
        return SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
            child: Text(
              'No spends yet.',
              key: emptyStateKey,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ),
        );
      }

      return SliverList.builder(
        key: lazyListKey,
        addAutomaticKeepAlives: false,
        itemCount: entries.length,
        itemBuilder: (context, index) {
          final entry = entries[index];
          return switch (entry) {
            V3AllTabDayHeaderEntry() => _V3AllTabDayHeader(
                key: dayHeaderKey(entry.group.date),
                group: entry.group,
                isFirstGroup: entry.isFirstGroup,
              ),
            V3AllTabSpendRowEntry() => V3SpendListRow(
                key: spendRowKey(entry.expense.id),
                expense: entry.expense,
                whoLabel: entry.whoLabel,
                precomputedDotColor: entry.precomputedDotColor,
                precomputedMetaStr: entry.precomputedMetaStr,
                precomputedSemanticSummary: entry.precomputedSemanticSummary,
                share: entry.share,
                showSeparator: !entry.isLastInDay,
                onTap: onTapSpend == null
                    ? null
                    : () => onTapSpend!(entry.expense),
              ),
          };
        },
      );
    }

    final removableChips = ref.watch(v3AllTabRemovableChipsProvider);
    final filterBarSliver = SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(bottom: V3Space.sm),
        child: _V3AllTabActiveFilterBar(
          key: activeFilterBarKey,
          chips: removableChips,
          onRemoveChip: (chip) => ref
              .read(v3SpendsFilterProvider.notifier)
              .setFilter(chip.clearedFilter),
          onClearAll: () =>
              ref.read(v3SpendsFilterProvider.notifier).clearAll(),
        ),
      ),
    );

    if (sort == V3SpendsAllSort.amountDesc) {
      return SliverMainAxisGroup(
        slivers: [
          filterBarSliver,
          V3SpendsAmountSortedList(onTapSpend: onTapSpend),
        ],
      );
    }

    final filteredSpends = ref.watch(v3FilteredAllTabSpendsProvider);
    if (filteredSpends.isEmpty) {
      return SliverMainAxisGroup(
        slivers: [
          filterBarSliver,
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
              child: V3InlineMonoText(
                key: filteredEmptyStateKey,
                text: '0 spends · ₹0',
                proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.monoRow.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
            ),
          ),
        ],
      );
    }

    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final accountsById = ref.watch(v3AccountsByIdMapProvider);
    final partnerLabel = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : kYourPartner;

    final lens = ref.watch(v3SpendsPickLensProvider);
    final groups = groupFilteredSpendsByCalendarDayDesc(
      spends: filteredSpends,
      now: now,
      timeZoneOffset: tzOffset,
      amountOf: lens.amountOf,
    );

    final filteredEntries = <_V3FilteredAllTabEntry>[];
    for (var gIdx = 0; gIdx < groups.length; gIdx++) {
      final group = groups[gIdx];
      filteredEntries.add(
        _V3FilteredDayHeaderEntry(
          group: group,
          isFirstGroup: gIdx == 0,
        ),
      );
      for (var sIdx = 0; sIdx < group.spends.length; sIdx++) {
        final exp = group.spends[sIdx];
        final byYou = isSpendPaidByViewer(
          exp,
          currentUserId: header.currentUserId,
          viewerName: header.viewer.name,
        );
        filteredEntries.add(
          _V3FilteredSpendRowEntry(
            expense: exp,
            whoLabel: byYou ? 'You' : partnerLabel,
            isLastInDay: sIdx == group.spends.length - 1,
          ),
        );
      }
    }

    return SliverMainAxisGroup(
      slivers: [
        filterBarSliver,
        SliverList.builder(
          key: lazyListKey,
          addAutomaticKeepAlives: false,
          itemCount: filteredEntries.length,
          itemBuilder: (context, index) {
            final entry = filteredEntries[index];
            return switch (entry) {
              _V3FilteredDayHeaderEntry() => _V3FilteredAllTabDayHeader(
                  key: dayHeaderKey(entry.group.date),
                  group: entry.group,
                  isFirstGroup: entry.isFirstGroup,
                ),
              _V3FilteredSpendRowEntry() => V3SpendListRow(
                  key: spendRowKey(entry.expense.id),
                  expense: entry.expense,
                  whoLabel: entry.whoLabel,
                  accountsById: accountsById,
                  share: lens.isPicked ? lens.share(entry.expense) : null,
                  whose: lens.forViewer == false ? "${partnerMidSentence(partnerLabel)}'s" : 'your',
                  showSeparator: !entry.isLastInDay,
                  onTap: onTapSpend == null
                      ? null
                      : () => onTapSpend!(entry.expense),
                ),
            };
          },
        ),
      ],
    );
  }
}

sealed class _V3FilteredAllTabEntry {
  const _V3FilteredAllTabEntry();
}

class _V3FilteredDayHeaderEntry extends _V3FilteredAllTabEntry {
  final SearchDayGroup group;
  final bool isFirstGroup;

  const _V3FilteredDayHeaderEntry({
    required this.group,
    required this.isFirstGroup,
  });
}

class _V3FilteredSpendRowEntry extends _V3FilteredAllTabEntry {
  final LocalExpense expense;
  final String whoLabel;
  final bool isLastInDay;

  const _V3FilteredSpendRowEntry({
    required this.expense,
    required this.whoLabel,
    required this.isLastInDay,
  });
}

class _V3FilteredAllTabDayHeader extends StatelessWidget {
  final SearchDayGroup group;
  final bool isFirstGroup;

  const _V3FilteredAllTabDayHeader({
    super.key,
    required this.group,
    required this.isFirstGroup,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final totalFormatted = '₹${formatCoveAmount(group.dayTotal)}';
    final semanticLabel = group.isToday
        ? '${group.headerLabel}, Today, $totalFormatted.'
        : '${group.headerLabel}, $totalFormatted.';

    final graphiteCaps = V3Text.tinyCaps
        .copyWith(color: V3Colors.graphite)
        .resolveBold(context);
    final graphiteMonoCaps = V3Text.monoCaps
        .copyWith(
          fontWeight: FontWeight.w600,
          color: V3Colors.graphite,
        )
        .resolveBold(context);
    final burntCaps = V3Text.tinyCaps
        .copyWith(
          fontWeight: FontWeight.w700,
          color: V3Colors.burnt,
        )
        .resolveBold(context);

    final leftLabel = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            style: graphiteCaps,
            children: V3InlineMonoText.buildSpans(
              input: group.headerLabel,
              prose: graphiteCaps,
              mono: graphiteMonoCaps,
            ),
          ),
          if (group.isToday) ...[
            TextSpan(text: ' · ', style: graphiteCaps),
            TextSpan(text: 'TODAY', style: burntCaps),
          ],
        ],
      ),
      style: graphiteCaps,
    );

    final rightTotal = CoveAmount(
      amount: group.dayTotal,
      compact: false,
      style: V3Text.monoCaps.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: 0.0,
      ),
      color: V3Colors.graphite,
    );

    return Semantics(
      header: true,
      container: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(
          top: isFirstGroup ? V3Space.xs : V3Space.md,
          bottom: V3Space.xs,
        ),
        child: textScale > 1.5
            ? Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: V3Space.sm,
                runSpacing: V3Space.xxs,
                children: [leftLabel, rightTotal],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: leftLabel),
                  const SizedBox(width: V3Space.sm),
                  rightTotal,
                ],
              ),
      ),
    );
  }
}

class _V3AllTabActiveFilterBar extends StatelessWidget {
  final List<V3RemovableFilterChipSpec> chips;
  final ValueChanged<V3RemovableFilterChipSpec> onRemoveChip;
  final VoidCallback onClearAll;

  const _V3AllTabActiveFilterBar({
    super.key,
    required this.chips,
    required this.onRemoveChip,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: V3Space.sm,
      runSpacing: 0.0,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final chip in chips)
          _V3RemovableFilterChip(
            key: V3SpendsAllTab.removableChipKey(chip.kind, chip.label),
            label: chip.label,
            onRemove: () => onRemoveChip(chip),
          ),
        V3Button.quiet(
          key: V3SpendsAllTab.clearAllFiltersKey,
          label: 'Clear all',
          foregroundColor: V3Colors.graphite,
          onPressed: onClearAll,
        ),
      ],
    );
  }
}

class _V3RemovableFilterChip extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;

  const _V3RemovableFilterChip({
    super.key,
    required this.label,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    const borderSide =
        BorderSide(color: V3Colors.ink, width: V3Size.iconStroke);
    final shape = CoveShape.border(
      V3Radius.chip,
      side: borderSide,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      button: true,
      selected: true,
      enabled: true,
      onTap: onRemove,
      label: 'Remove filter $label',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: shape,
          onTap: onRemove,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Center(
              widthFactor: 1.0,
              heightFactor: 1.0,
              child: DecoratedBox(
                decoration: CoveShape.decoration(
                  V3Radius.chip,
                  color: V3Colors.paper,
                  side: borderSide,
                  smoothing: V3Radius.smoothing,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: V3Size.chipHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: V3Space.cardPadding,
                      right: V3Space.gridGap,
                      top: V3Space.xs,
                      bottom: V3Space.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: V3InlineMonoText(
                            text: label,
                            proseStyle:
                                V3Text.pill.copyWith(color: V3Colors.ink),
                            monoStyle: V3Text.monoRow.copyWith(
                              color: V3Colors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: V3Space.navPadding),
                        V3Icons.of(
                          V3IconKey.close,
                          size: V3Size.linkArrow,
                          color: V3Colors.graphite,
                          excludeFromSemantics: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _V3AllTabDayHeader extends StatelessWidget {
  final DaySpendGroup group;
  final bool isFirstGroup;

  const _V3AllTabDayHeader({
    super.key,
    required this.group,
    required this.isFirstGroup,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final monthShortUpper = shortSpendMonthName(group.date.month).toUpperCase();
    final dayBase = '${group.day} $monthShortUpper';
    final totalFormatted = '₹${formatCoveAmount(group.dayTotal)}';
    final semanticLabel = group.isToday
        ? '$dayBase, Today, $totalFormatted.'
        : '$dayBase, $totalFormatted.';

    final graphiteCaps = V3Text.tinyCaps
        .copyWith(color: V3Colors.graphite)
        .resolveBold(context);
    final graphiteMonoCaps = V3Text.monoCaps
        .copyWith(
          fontWeight: FontWeight.w600,
          color: V3Colors.graphite,
        )
        .resolveBold(context);
    final burntCaps = V3Text.tinyCaps
        .copyWith(
          fontWeight: FontWeight.w700,
          color: V3Colors.burnt,
        )
        .resolveBold(context);

    final leftLabel = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            style: graphiteCaps,
            children: V3InlineMonoText.buildSpans(
              input: dayBase,
              prose: graphiteCaps,
              mono: graphiteMonoCaps,
            ),
          ),
          if (group.isToday) ...[
            TextSpan(text: ' · ', style: graphiteCaps),
            TextSpan(text: 'TODAY', style: burntCaps),
          ],
        ],
      ),
      style: graphiteCaps,
    );

    final rightTotal = CoveAmount(
      amount: group.dayTotal,
      compact: false,
      style: V3Text.monoCaps.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: 0.0,
      ),
      color: V3Colors.graphite,
    );

    return Semantics(
      header: true,
      container: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(
          top: isFirstGroup ? V3Space.xs : V3Space.md,
          bottom: V3Space.xs,
        ),
        child: textScale > 1.5
            ? Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: V3Space.sm,
                runSpacing: V3Space.xxs,
                children: [
                  leftLabel,
                  rightTotal,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: leftLabel),
                  const SizedBox(width: V3Space.sm),
                  rightTotal,
                ],
              ),
      ),
    );
  }
}

/// Canonical spend row built on [V3Row] (`486:13798`, `spends.js:106`):
/// - `12×12dp` (`V3Radius.swatch` `3dp` squircle) category colour dot.
/// - Spend title (`17dp` Medium [V3Colors.ink], inline digits in `SpaceMonoCove`).
/// - Sub-line `"<Category> · <Who> · <How>"` (or `"<Category> · <d Mon> · <Who> · <How>"`
///   when [dateLabel] is supplied for flat amount-sorted lists).
/// - Trailing full Indian-grouped rupee amount (`17dp` Regular `SpaceMonoCove`).
class V3SpendListRow extends StatelessWidget {
  final LocalExpense expense;
  final String whoLabel;
  final String? dateLabel;
  final Map<String, LocalAccount>? accountsById;
  final Color? precomputedDotColor;
  final String? precomputedMetaStr;
  final String? precomputedSemanticSummary;
  final bool showSeparator;
  final VoidCallback? onTap;

  /// What the Who spent pick shows of [expense] (`V3.21b`): a part of a Both
  /// spend shows the part, with the full amount small and struck out.
  final V3ViewShare? share;

  /// Whose part [share] is, for speech: "your" or "Ancy's".
  final String whose;

  const V3SpendListRow({
    super.key,
    required this.expense,
    required this.whoLabel,
    this.dateLabel,
    this.accountsById,
    this.precomputedDotColor,
    this.precomputedMetaStr,
    this.precomputedSemanticSummary,
    this.showSeparator = true,
    this.onTap,
    this.share,
    this.whose = 'your',
  });

  @override
  Widget build(BuildContext context) {
    final Color dotColor;
    final String metaStr;
    final String semanticSummary;

    if (precomputedDotColor != null &&
        precomputedMetaStr != null &&
        precomputedSemanticSummary != null &&
        dateLabel == null) {
      dotColor = precomputedDotColor!;
      metaStr = precomputedMetaStr!;
      semanticSummary = precomputedSemanticSummary!;
    } else {
      final categoryLabel = resolveSpendCategoryLabel(expense.category);
      dotColor =
          precomputedDotColor ?? resolveV3SpendCategoryMarkColor(expense.category);
      final howLabel = resolveSpendPaidWithLabel(
        expense,
        accountsById: accountsById,
      );
      final howSpeechLabel = resolveSpendPaidWithSpeechLabel(
        expense,
        accountsById: accountsById,
      );
      final metaParts = <String>[
        categoryLabel,
        ?dateLabel,
        whoLabel,
        ?howLabel,
      ];
      metaStr = metaParts.join(' · ');
      final amountStr = share == null
          ? '₹${formatCoveAmount(expense.amount)}'
          : spendAmountSpeech(expense, share!, whose: whose);
      final dateSpeech = dateLabel != null ? ', $dateLabel' : '';
      final howSpeech = howSpeechLabel != null ? ', $howSpeechLabel' : '';
      semanticSummary =
          '${expense.title}, $amountStr, $categoryLabel$dateSpeech, paid by $whoLabel$howSpeech.';
    }

    final dotWidget = Container(
      width: V3Space.gridGap,
      height: V3Space.gridGap,
      decoration: CoveShape.decoration(
        V3Radius.swatch,
        color: dotColor,
        smoothing: V3Radius.smoothing,
      ),
    );

    final titleWidget = V3InlineMonoText(
      text: expense.title,
      proseStyle: V3Text.rowTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.ink,
      ),
      monoStyle: V3Text.monoAmount.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.ink,
      ),
    );

    final subLineWidget = V3InlineMonoText(
      text: metaStr,
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    final trailingAmount = V3SpendRowAmount(
      expense: expense,
      share: share,
      style: V3Text.monoAmount,
    );

    return V3Row(
      title: expense.title,
      titleWidget: titleWidget,
      subLineWidget: subLineWidget,
      leading: dotWidget,
      trailing: trailingAmount,
      showSeparator: showSeparator,
      onTap: onTap,
      semanticLabel: semanticSummary,
      excludeSemanticsWhenLabeled: true,
    );
  }
}
