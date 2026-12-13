import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_inline_mono_text.dart';
import '../charts/v3_chart_motion.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import '../commitments/view_share.dart' show V3ViewShare;
import 'spend_in_view.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import 'v3_category_form.dart';
import 'v3_spends_all_tab.dart';
import '../view/partner_words.dart';

/// Body of the `Categories` sub-tab on the v3 Spends page (`V3.2g` item 1;
/// Figma `486:16228`, `486:14549`, and `03-prototype/src/spends.js` `catTab()`):
/// - Stacked colour bar across all active categories (the eight canonical v3
///   categories first, followed by any categories outside the eight).
/// - One row per category: `12×12dp` colour square, category name, right-aligned
///   full rupee figure and largest-remainder `%` share, and second line:
///   - `"<n> spend(s)"` when no budget is set for that category,
///   - `"<n> spend(s) · ₹3,370 left of ₹12,000"` when within budget, or
///   - `"<n> spend(s) · ₹350 over ₹4,000"` (`₹350 over` in [V3Colors.burnt]
///     SemiBold) when over budget.
/// - Quiet `"No spends yet this month."` line (`spends.js:83`) when a month has
///   zero spends (e.g. a budgeted month on day 1 or an empty historical month).
class V3SpendsCategoriesTab extends ConsumerWidget {
  static const ValueKey<String> stackedBarKey =
      ValueKey<String>('v3_spends_categories_stacked_bar');
  static const ValueKey<String> emptyStateKey =
      ValueKey<String>('v3_spends_categories_empty');

  static ValueKey<String> rowKey(String label) =>
      ValueKey<String>('v3_spends_category_row_$label');
  static const ValueKey<String> swipeHintKey =
      ValueKey<String>('v3_spends_categories_swipe_hint');

  final ValueChanged<CategorySpendRow>? onTapCategory;

  const V3SpendsCategoriesTab({
    super.key,
    this.onTapCategory,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(v3ActiveCategorySpendRowsProvider);
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
        child: Text(
          'No spends yet this month.',
          key: emptyStateKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      );
    }

    final canDelete = V3CategoryEdit.canDelete(ref);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3CategoryStackedBar(
          key: stackedBarKey,
          rows: rows,
        ),
        const SizedBox(height: V3Space.sm),
        // V3.14g (changes 34, 47): the same swipe as Profile › Categories.
        for (var i = 0; i < rows.length; i++)
          V3SwipeRow(
            name: rows[i].label,
            showSeparator: i < rows.length - 1,
            onEdit: () =>
                unawaited(V3CategoryEdit.openEdit(context, rows[i].label)),
            onDelete: canDelete
                ? () =>
                      unawaited(V3CategoryEdit.delete(context, rows[i].label))
                : null,
            builder: (context, actions) => V3CategorySpendRowTile(
              key: rowKey(rows[i].label),
              semanticActions: actions,
              row: rows[i],
              showSeparator: false,
              onTap: onTapCategory == null
                  ? null
                  : () => onTapCategory!(rows[i]),
            ),
          ),
        const SizedBox(height: V3Space.md),
        Text(
          V3CategoryCopy.swipeHint,
          key: swipeHintKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
  }
}

/// `10dp` horizontal stacked colour bar (`486:16266`, `486:14585`) showing
/// proportional rupee shares across every active category (the eight v3
/// categories plus any categories outside the eight), animated via [V3ChartTween].
class V3CategoryStackedBar extends StatelessWidget {
  final List<CategorySpendRow> rows;

  const V3CategoryStackedBar({
    super.key,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    final total = rows.fold<double>(0.0, (sum, r) => sum + r.total);
    if (rows.isEmpty || total <= 0.0) {
      return const SizedBox.shrink();
    }

    return ExcludeSemantics(
      child: SizedBox(
        height: V3Space.sheetTopPadding,
        child: V3ChartTween(
          target: 1.0,
          builder: (context, progress) {
            final clampedProgress = progress.clamp(0.0, 1.0);
            return LayoutBuilder(
              builder: (context, constraints) {
                final maxW = constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : V3Size.contentDesignWidth;
                if (maxW <= 0.0) return const SizedBox.shrink();

                final gapCount = math.max(0, rows.length - 1);
                final totalGaps = gapCount * V3Space.xxs;
                final fillSpace = math.max(0.0, maxW - totalGaps);

                final rawWidths = <double>[
                  for (final r in rows)
                    math.max(V3Space.xxs, (r.total / total) * fillSpace),
                ];
                final rawSum =
                    rawWidths.fold<double>(0.0, (sum, w) => sum + w);
                final normFactor =
                    rawSum > 0.0 ? (fillSpace / rawSum) : 0.0;

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      if (i > 0)
                        SizedBox(width: V3Space.xxs * clampedProgress),
                      Container(
                        width: rawWidths[i] * normFactor * clampedProgress,
                        height: V3Space.sheetTopPadding,
                        decoration: CoveShape.decoration(
                          V3Radius.growthBar,
                          color: rows[i].markColor,
                          smoothing: V3Radius.smoothing,
                        ),
                      ),
                    ],
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Single category row on the `Categories` sub-tab (`486:16274`, `486:14595`).
class V3CategorySpendRowTile extends StatelessWidget {
  final CategorySpendRow row;
  final bool showSeparator;
  final VoidCallback? onTap;

  /// The swipe's Edit and Delete, for a screen reader (V3.14g).
  final Map<CustomSemanticsAction, VoidCallback>? semanticActions;

  const V3CategorySpendRowTile({
    super.key,
    required this.row,
    this.semanticActions,
    this.showSeparator = true,
    this.onTap,
  });

  String _composeSemanticLabel() {
    final countStr =
        '${row.spendCount} ${row.spendCount == 1 ? 'spend' : 'spends'}';
    final totalStr = '₹${formatCoveAmount(row.total)}';
    if (!row.hasBudget) {
      return '${row.label}, $totalStr, ${row.sharePercent} percent, $countStr.';
    }
    final budgetStr = '₹${formatCoveAmount(row.budget!)}';
    if (row.isOverBudget && row.overAmount != null) {
      final overStr = '₹${formatCoveAmount(row.overAmount!)}';
      return '${row.label}, $totalStr, ${row.sharePercent} percent, $countStr, $overStr over $budgetStr budget.';
    }
    final leftStr = '₹${formatCoveAmount(math.max(0.0, row.left ?? 0.0))}';
    return '${row.label}, $totalStr, ${row.sharePercent} percent, $countStr, $leftStr left of $budgetStr budget.';
  }

  Widget _buildSecondLine(BuildContext context) {
    final countStr =
        '${row.spendCount} ${row.spendCount == 1 ? 'spend' : 'spends'}';
    final baseProse = V3Text.small.copyWith(color: V3Colors.graphite);
    final baseMono = V3Text.monoSmall.copyWith(
      fontWeight: FontWeight.w400,
      color: V3Colors.graphite,
    );

    if (!row.hasBudget) {
      return V3InlineMonoText(
        text: countStr,
        proseStyle: baseProse,
        monoStyle: baseMono,
      );
    }

    final budgetFormatted = formatCoveAmount(row.budget!);
    if (!row.isOverBudget) {
      final leftFormatted =
          formatCoveAmount(math.max(0.0, row.left ?? 0.0));
      return V3InlineMonoText(
        text: '$countStr · ₹$leftFormatted left of ₹$budgetFormatted',
        proseStyle: baseProse,
        monoStyle: baseMono,
      );
    }

    final overFormatted = formatCoveAmount(row.overAmount ?? 0.0);
    final resolvedGraphiteProse = baseProse.resolveBold(context);
    final resolvedGraphiteMono = baseMono.resolveBold(context);
    final resolvedBurntProse = V3Text.small
        .copyWith(
          fontWeight: FontWeight.w600,
          color: V3Colors.burnt,
        )
        .resolveBold(context);
    final resolvedBurntMono = V3Text.monoSmall
        .copyWith(
          fontWeight: FontWeight.w500,
          color: V3Colors.burnt,
        )
        .resolveBold(context);

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            style: resolvedGraphiteProse,
            children: V3InlineMonoText.buildSpans(
              input: '$countStr · ',
              prose: resolvedGraphiteProse,
              mono: resolvedGraphiteMono,
            ),
          ),
          TextSpan(
            style: resolvedBurntProse,
            children: V3InlineMonoText.buildSpans(
              input: '₹$overFormatted over',
              prose: resolvedBurntProse,
              mono: resolvedBurntMono,
            ),
          ),
          TextSpan(
            style: resolvedGraphiteProse,
            children: V3InlineMonoText.buildSpans(
              input: ' ₹$budgetFormatted',
              prose: resolvedGraphiteProse,
              mono: resolvedGraphiteMono,
            ),
          ),
        ],
      ),
      style: resolvedGraphiteProse,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final swatch = Container(
      width: V3Space.gridGap,
      height: V3Space.gridGap,
      decoration: CoveShape.decoration(
        V3Radius.candle,
        color: row.markColor,
        smoothing: V3Radius.smoothing,
      ),
    );

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          row.label,
          style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.xxs),
        _buildSecondLine(context),
      ],
    );

    final trailingColumn = Column(
      crossAxisAlignment:
          textScale > 1.35 ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        CoveAmount(
          amount: row.total,
          compact: false,
          style: V3Text.monoAmount,
          color: V3Colors.ink,
        ),
        const SizedBox(height: V3Space.xxs),
        Text(
          '${row.sharePercent}%',
          style: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );

    final inner = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
        child: Align(
          alignment: Alignment.centerLeft,
          child: CoveReflowRow(
            leading: swatch,
            leadingGap: V3Space.gridGap,
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            allowStack: textScale > 1.35,
            body: bodyColumn,
            trailing: trailingColumn,
          ),
        ),
      ),
    );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: inner),
        if (showSeparator)
          const ColoredBox(
            color: V3Colors.line,
            child: SizedBox(height: V3Size.hairline, width: double.infinity),
          ),
      ],
    );

    if (onTap == null) {
      return Semantics(
        container: true,
        customSemanticsActions: semanticActions,
        label: _composeSemanticLabel(),
        child: content,
      );
    }

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      customSemanticsActions: semanticActions,
      label: _composeSemanticLabel(),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: CoveShape.border(
            V3Radius.iconPlate,
            smoothing: V3Radius.smoothing,
          ),
          onTap: onTap,
          child: content,
        ),
      ),
    );
  }
}

/// `"Biggest spends"` block (`V3.2g` item 2; Figma `486:16332` in `486:16228`,
/// `486:14667` in `486:14549`, and `spends.js:120-124`):
/// - Shown when the viewed month has at least `3` day-to-day spends.
/// - Header `"Biggest spends"` with right readout `"43% of all spends"`.
/// - Top three rows with `01`, `02`, `03` in `SpaceMonoCove`, title, `8×8dp`
///   category dot, `"<Category> · <d> <Mon> · <Who>"`, and full rupee amount.
/// - `"See all →"` link opening the `All` tab filtered to nothing, sorted by amount.
class V3BiggestSpendsSection extends ConsumerWidget {
  static const ValueKey<String> sectionKey =
      ValueKey<String>('v3_spends_biggest_section');
  static const ValueKey<String> seeAllButtonKey =
      ValueKey<String>('v3_spends_biggest_see_all');

  static ValueKey<String> itemKey(int rank) =>
      ValueKey<String>('v3_spends_biggest_item_$rank');

  final VoidCallback onSeeAll;
  final ValueChanged<LocalExpense>? onTapSpend;

  const V3BiggestSpendsSection({
    super.key,
    required this.onSeeAll,
    this.onTapSpend,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biggest = ref.watch(v3ActiveBiggestSpendsProvider);
    if (!biggest.hasMinimumForSection) {
      return const SizedBox.shrink();
    }
    final lens = ref.watch(v3SpendsPickLensProvider);

    final headerData = ref.watch(v3HomeHeaderProvider);
    final partnerLabel = headerData.partner?.name.trim().isNotEmpty == true
        ? headerData.partner!.name.trim()
        : kYourPartner;
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);

    return Padding(
      key: sectionKey,
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3Section(
            label: 'Biggest spends',
            trailing: V3InlineMonoText(
              // NO-FRAME: "N% of your spends" with your card picked.
              // V3.15i: "42% of Ancy's spends" (692:16118) with a pick;
              // "of your spends" is PROPOSED (no frame for Saba picked).
              text: switch (ref.watch(v3SpendsWhoPickProvider)) {
                null => biggest.shareLabel,
                V3SpendsWhoPick.viewer =>
                  '${biggest.topThreeSharePercent}% of your spends',
                V3SpendsWhoPick.partner =>
                  '${biggest.topThreeSharePercent}% of ${partnerMidSentence(partnerLabel)}’s spends',
              },
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ),
          for (var i = 0; i < biggest.topThree.length; i++)
            _V3BiggestSpendRow(
              key: itemKey(i + 1),
              rankLabel: (i + 1).toString().padLeft(2, '0'),
              expense: biggest.topThree[i],
              whoLabel: isSpendPaidByViewer(
                biggest.topThree[i],
                currentUserId: headerData.currentUserId,
                viewerName: headerData.viewer.name,
              )
                  ? 'You'
                  : partnerLabel,
              displayDate: _zonedExpenseDate(
                biggest.topThree[i].expenseDate,
                now: now,
                timeZoneOffset: tzOffset,
              ),
              showSeparator: i < biggest.topThree.length - 1,
              share: lens.isPicked ? lens.share(biggest.topThree[i]) : null,
              whose: lens.forViewer == false ? "$partnerLabel's" : 'your',
              onTap: onTapSpend == null
                  ? null
                  : () => onTapSpend!(biggest.topThree[i]),
            ),
          const SizedBox(height: V3Space.xs),
          Align(
            alignment: Alignment.centerRight,
            child: V3Button.quiet(
              key: seeAllButtonKey,
              label: 'See all',
              foregroundColor: V3Colors.graphite,
              trailing: V3Icons.of(
                V3IconKey.arrowRight,
                size: V3Size.linkArrow,
                color: V3Colors.graphite,
                excludeFromSemantics: true,
              ),
              onPressed: onSeeAll,
            ),
          ),
        ],
      ),
    );
  }
}

class _V3BiggestSpendRow extends StatelessWidget {
  final String rankLabel;
  final LocalExpense expense;
  final String whoLabel;
  final DateTime displayDate;
  final bool showSeparator;
  final VoidCallback? onTap;
  final V3ViewShare? share;
  final String whose;

  const _V3BiggestSpendRow({
    super.key,
    required this.rankLabel,
    required this.expense,
    required this.whoLabel,
    required this.displayDate,
    required this.showSeparator,
    this.onTap,
    this.share,
    this.whose = 'your',
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final categoryLabel = resolveSpendCategoryLabel(expense.category);
    final dotColor = resolveV3SpendCategoryMarkColor(expense.category);
    final dateLabel =
        '${displayDate.day} ${shortSpendMonthName(displayDate.month)}';
    final metaText = '$categoryLabel · $dateLabel · $whoLabel';
    final amountStr = share == null
        ? '₹${formatCoveAmount(expense.amount)}'
        : spendAmountSpeech(expense, share!, whose: whose);
    final semanticSummary =
        '$rankLabel, ${expense.title}, $amountStr, $categoryLabel, $dateLabel, paid by $whoLabel.';

    final rankWidget = Text(
      rankLabel,
      style: V3Text.monoRow.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          expense.title,
          style: V3Text.rowTitle.copyWith(
            fontWeight: FontWeight.w500,
            color: V3Colors.ink,
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: V3Space.sm,
              height: V3Space.sm,
              decoration: CoveShape.decoration(
                V3Radius.growthBar,
                color: dotColor,
                smoothing: V3Radius.smoothing,
              ),
            ),
            const SizedBox(width: V3Space.navPadding),
            Expanded(
              child: V3InlineMonoText(
                text: metaText,
                proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.monoSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
            ),
          ],
        ),
      ],
    );

    final trailingAmount = V3SpendRowAmount(
      expense: expense,
      share: share,
      style: V3Text.monoAmount,
    );

    final inner = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
        child: Align(
          alignment: Alignment.centerLeft,
          child: CoveReflowRow(
            leading: rankWidget,
            leadingGap: V3Space.gridGap,
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            allowStack: textScale > 1.35,
            body: bodyColumn,
            trailing: trailingAmount,
          ),
        ),
      ),
    );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: inner),
        if (showSeparator)
          const ColoredBox(
            color: V3Colors.line,
            child: SizedBox(height: V3Size.hairline, width: double.infinity),
          ),
      ],
    );

    if (onTap == null) {
      return Semantics(
        container: true,
        label: semanticSummary,
        child: content,
      );
    }

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      label: semanticSummary,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: CoveShape.border(
            V3Radius.iconPlate,
            smoothing: V3Radius.smoothing,
          ),
          onTap: onTap,
          child: content,
        ),
      ),
    );
  }
}

/// `"Bills"` block at the foot of the v3 Spends page (`V3.2g` item 3;
/// Figma `486:16362` in `486:16228`, `486:14698` in `486:14549`, `money.js:517-527`).
///
/// Driven strictly from existing `LocalSubscription` records:
/// - Hidden (`SizedBox.shrink`) when zero active bills exist.
/// - `"Bills"`, `"₹1,45,907 a month"`, `"21 of 22 paid"` + `"₹3,600 to go"`
///   (or `"All paid"` in [V3Colors.goodTextOnBg] when all paid), next unpaid
///   bill row (`"Car insurance"`, `"Tomorrow · Insurance"`, `"₹3,600"`), and
///   `"All bills →"` opening the v3 Bills page.
class V3SpendsBillsSection extends ConsumerWidget {
  static const ValueKey<String> sectionKey =
      ValueKey<String>('v3_spends_bills_section');
  static const ValueKey<String> nextBillRowKey =
      ValueKey<String>('v3_spends_bills_next_row');
  static const ValueKey<String> allBillsButtonKey =
      ValueKey<String>('v3_spends_all_bills_button');

  final VoidCallback onOpenAllBills;

  const V3SpendsBillsSection({
    super.key,
    required this.onOpenAllBills,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(v3ActiveSpendsBillsFootProvider);
    if (data == null) {
      return const SizedBox.shrink();
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return Padding(
      key: sectionKey,
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const V3Section(label: 'Bills'),
          const SizedBox(height: V3Space.xxs),
          V3MonoFloorBox.figureWithCaption(
            inlineGap: V3Space.navPadding,
            figure: CoveAmount(
              amount: data.monthlyTotal,
              compact: false,
              style: V3Text.monoCard,
              color: V3Colors.ink,
            ),
            caption: Text(
              'a month',
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ),
          if (data.hasMonthProgress) ...[
            const SizedBox(height: V3Space.sm),
            _buildMonthProgressRow(data, textScale),
          ],
          if (data.nextBill != null) ...[
            const SizedBox(height: V3Space.xs),
            _V3NextBillRow(
              key: nextBillRowKey,
              nextBill: data.nextBill!,
            ),
          ],
          const SizedBox(height: V3Space.xs),
          Align(
            alignment: Alignment.centerRight,
            child: V3Button.quiet(
              key: allBillsButtonKey,
              label: 'All bills',
              foregroundColor: V3Colors.graphite,
              trailing: V3Icons.of(
                V3IconKey.arrowRight,
                size: V3Size.linkArrow,
                color: V3Colors.graphite,
                excludeFromSemantics: true,
              ),
              onPressed: onOpenAllBills,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthProgressRow(SpendsBillsFootData data, double textScale) {
    final paidWidget = V3InlineMonoText(
      text: '${data.paidCount} of ${data.totalScheduledCount} paid',
      proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    final Widget rightStatus = data.isAllPaid
        ? Text(
            'All paid',
            style: V3Text.secondary.copyWith(
              fontWeight: FontWeight.w600,
              color: V3Colors.goodTextOnBg,
            ),
          )
        : V3InlineMonoText(
            text: '₹${formatCoveAmount(data.toGoAmount)} to go',
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          );

    if (textScale > 1.35) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: V3Space.sm,
        runSpacing: V3Space.xxs,
        children: [
          paidWidget,
          rightStatus,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: paidWidget),
        const SizedBox(width: V3Space.sm),
        rightStatus,
      ],
    );
  }
}

class _V3NextBillRow extends StatelessWidget {
  final SpendsNextBillDue nextBill;

  const _V3NextBillRow({
    super.key,
    required this.nextBill,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final dueColor =
        nextBill.isUrgentDue ? V3Colors.burnt : V3Colors.graphite;
    final dueProse = V3Text.secondary
        .copyWith(
          color: dueColor,
          fontWeight:
              nextBill.isUrgentDue ? FontWeight.w600 : FontWeight.w500,
        )
        .resolveBold(context);
    final dueMono = V3Text.monoSmall
        .copyWith(
          color: dueColor,
          fontWeight:
              nextBill.isUrgentDue ? FontWeight.w500 : FontWeight.w400,
        )
        .resolveBold(context);
    final kindProse = V3Text.secondary
        .copyWith(color: V3Colors.graphite)
        .resolveBold(context);

    final subline = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            style: dueProse,
            children: V3InlineMonoText.buildSpans(
              input: nextBill.dueLabel,
              prose: dueProse,
              mono: dueMono,
            ),
          ),
          if (nextBill.kindLabel != null)
            TextSpan(
              text: ' · ${nextBill.kindLabel}',
              style: kindProse,
            ),
        ],
      ),
      style: kindProse,
    );

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          nextBill.subscription.name,
          style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.xxs),
        subline,
      ],
    );

    final trailingAmount = CoveAmount(
      amount: nextBill.subscription.amount,
      compact: false,
      style: V3Text.monoAmount,
      color: V3Colors.ink,
    );

    final amountStr = '₹${formatCoveAmount(nextBill.subscription.amount)}';
    final kindPart =
        nextBill.kindLabel != null ? ', ${nextBill.kindLabel}' : '';
    final semanticSummary =
        'Next bill: ${nextBill.subscription.name}, $amountStr, ${nextBill.dueLabel}$kindPart.';

    return Semantics(
      container: true,
      label: semanticSummary,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
          child: Align(
            alignment: Alignment.centerLeft,
            child: CoveReflowRow(
              trailingGap: V3Space.gridGap,
              stackGap: V3Space.xs,
              allowStack: textScale > 1.35,
              body: bodyColumn,
              trailing: trailingAmount,
            ),
          ),
        ),
      ),
    );
  }
}

/// Amount-sorted flat spend list rendered as a lazy sliver inside the `All`
/// tab when opened via `"See all"` on `"Biggest spends"` (`V3.2g` item 2:
/// *"opens the All tab filtered to nothing, sorted by amount"*).
class V3SpendsAmountSortedList extends ConsumerWidget {
  static const ValueKey<String> listKey =
      ValueKey<String>('v3_spends_all_amount_sorted_list');

  final ValueChanged<LocalExpense>? onTapSpend;

  const V3SpendsAmountSortedList({
    super.key,
    this.onTapSpend,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewedMonth = ref.watch(v3EffectiveSpendMonthProvider);
    final filter = ref.watch(v3SpendsFilterProvider);
    final hasActiveFilters =
        filter.hasActiveAllTabFilters(viewedMonth: viewedMonth);
    final spends = ref.watch(v3FilteredAllTabAmountSortedSpendsProvider);
    if (spends.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
          child: hasActiveFilters
              ? V3InlineMonoText(
                  text: '0 spends · ₹0',
                  proseStyle:
                      V3Text.secondary.copyWith(color: V3Colors.graphite),
                  monoStyle: V3Text.monoRow.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                )
              : Text(
                  'No spends yet.',
                  style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                ),
        ),
      );
    }

    final headerData = ref.watch(v3HomeHeaderProvider);
    final partnerLabel = headerData.partner?.name.trim().isNotEmpty == true
        ? headerData.partner!.name.trim()
        : kYourPartner;
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final accountsById = ref.watch(v3AccountsByIdMapProvider);
    final lens = ref.watch(v3SpendsPickLensProvider);

    return SliverList.builder(
      key: listKey,
      addAutomaticKeepAlives: false,
      itemCount: spends.length,
      itemBuilder: (context, index) {
        final expense = spends[index];
        final displayDate = _zonedExpenseDate(
          expense.expenseDate,
          now: now,
          timeZoneOffset: tzOffset,
        );
        final dateStr =
            '${displayDate.day} ${shortSpendMonthName(displayDate.month)}';
        final whoLabel = isSpendPaidByViewer(
          expense,
          currentUserId: headerData.currentUserId,
          viewerName: headerData.viewer.name,
        )
            ? 'You'
            : partnerLabel;

        return V3SpendListRow(
          key: ValueKey<String>('v3_spends_amount_row_${expense.id}'),
          expense: expense,
          whoLabel: whoLabel,
          dateLabel: dateStr,
          accountsById: accountsById,
          share: lens.isPicked ? lens.share(expense) : null,
          whose: lens.forViewer == false ? "$partnerLabel's" : 'your',
          showSeparator: index < spends.length - 1,
          onTap: onTapSpend == null ? null : () => onTapSpend!(expense),
        );
      },
    );
  }
}

DateTime _zonedExpenseDate(
  DateTime dt, {
  required DateTime now,
  required Duration? timeZoneOffset,
}) {
  if (timeZoneOffset != null) {
    return dt.toUtc().add(timeZoneOffset);
  }
  return now.isUtc ? dt.toUtc() : dt.toLocal();
}
