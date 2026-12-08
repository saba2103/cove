import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_add.dart';
import '../charts/v3_chart_motion.dart';
import '../home/home_headline.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import 'v3_budget_setup_sheet.dart';
import 'v3_category_form.dart';
import 'v3_spend_sheet.dart';

/// A spend category as a tall item sheet (V3.14c; Figma `692:16264` "Cove ·
/// Spends · Category · Eating out (over its budget) · sheet", prototype
/// `wave8.js` `IV.spCat`). Replaces the old category page
/// (`V3SpendCategoryDetailPage`); its keys keep their names and values.
///
/// - 54dp from the top, scrolling inside, over the page it opened from.
/// - Title, `<n> spends`, the `SPENT IN <MONTH>` card with its budget bar and
///   caption, the vs-last-month card, then the spends by person.
/// - A spend opens in place, with `‹ <Category>` to come back.
/// - The pencil turns it into Edit category (V3.14g, [V3CategoryForm]).
abstract final class V3SpendCategorySheet {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_spend_category_detail_page');
  static const ValueKey<String> smallBarKey =
      ValueKey<String>('v3_spend_category_detail_small_bar');
  static const ValueKey<String> budgetCaptionKey =
      ValueKey<String>('v3_spend_category_detail_budget_caption');
  static const ValueKey<String> setBudgetButtonKey =
      ValueKey<String>('v3_spend_category_detail_set_budget');
  static const ValueKey<String> vsPrevCardKey =
      ValueKey<String>('v3_spend_category_detail_vs_prev_card');
  static const ValueKey<String> editBudgetButtonKey =
      ValueKey<String>('v3_spend_category_detail_edit_budget');

  static ValueKey<String> personHeaderKey(String groupId) =>
      ValueKey<String>('v3_spend_category_group_header_$groupId');

  static ValueKey<String> spendRowKey(String expenseId) =>
      ValueKey<String>('v3_spend_category_row_$expenseId');

  static V3ItemPage page({
    required String categoryLabel,
    String? monthOverride,
    VoidCallback? onEditBudget,
  }) =>
      V3ItemPage(
        id: 'category:$categoryLabel:${monthOverride ?? ''}',
        name: categoryLabel,
        tall: true,
        editTitle: V3CategoryCopy.editTitle,
        edit: (_, form) => V3CategoryForm(
          key: ValueKey<String>('v3_category_edit_$categoryLabel'),
          label: categoryLabel,
          form: form,
        ),
        view: (_) => V3SpendCategoryView(
          categoryLabel: categoryLabel,
          monthOverride: monthOverride,
          onEditBudget: onEditBudget,
        ),
      );

  /// Opens the category over the page [context] is on.
  static Future<void> show(
    BuildContext context, {
    required String categoryLabel,
    String? monthOverride,
    VoidCallback? onEditBudget,
  }) =>
      V3ItemSheet.open(
        context,
        page(
          categoryLabel: categoryLabel,
          monthOverride: monthOverride,
          onEditBudget: onEditBudget,
        ),
      );
}

/// The category's read-only view inside its sheet.
class V3SpendCategoryView extends ConsumerStatefulWidget {
  final String categoryLabel;
  final String? monthOverride;
  final VoidCallback? onEditBudget;

  const V3SpendCategoryView({
    super.key,
    required this.categoryLabel,
    this.monthOverride,
    this.onEditBudget,
  });

  @override
  ConsumerState<V3SpendCategoryView> createState() =>
      _V3SpendCategoryViewState();
}

class _V3SpendCategoryViewState extends ConsumerState<V3SpendCategoryView> {
  final Set<String> _collapsedGroupIds = <String>{};

  void _toggleGroup(String groupId) {
    setState(() {
      if (!_collapsedGroupIds.remove(groupId)) {
        _collapsedGroupIds.add(groupId);
      }
    });
  }

  Future<void> _openBudgetStubOrCallback(BuildContext context) async {
    if (widget.onEditBudget != null) {
      widget.onEditBudget!();
      return;
    }
    await V3BudgetSetupSheet.show(
      context: context,
      initialFocusCategoryLabel: widget.categoryLabel,
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.monthOverride != null
        ? ref.watch(
            v3CategoryDetailForMonthProvider(
              (
                month: widget.monthOverride!,
                categoryLabel: widget.categoryLabel,
              ),
            ),
          )
        : ref.watch(v3ActiveCategoryDetailProvider(widget.categoryLabel));

    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final countLabel =
        '${detail.spendCount} ${detail.spendCount == 1 ? 'spend' : 'spends'}';

    return Column(
      key: V3SpendCategorySheet.pageKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            detail.label,
            style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(height: V3Space.xs),
        V3InlineMonoText(
          text: countLabel,
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
        const SizedBox(height: V3Space.lg),
        _V3CategoryHeroBudgetBlock(
          detail: detail,
          onSetBudget: () => _openBudgetStubOrCallback(context),
        ),
        if (detail.vsPreviousHeadline != null) ...[
          const SizedBox(height: V3Space.md),
          _V3CategoryVsPreviousCard(
            detail: detail,
            onEditBudget: () => _openBudgetStubOrCallback(context),
          ),
        ],
        if (detail.personGroups.isEmpty) ...[
          const SizedBox(height: V3Space.lg),
          Text(
            'No spends yet this month.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ] else
          for (final group in detail.personGroups)
            _V3PersonCategoryGroupSection(
              group: group,
              isCollapsed: _collapsedGroupIds.contains(group.id),
              onToggle: () => _toggleGroup(group.id),
              now: now,
              timeZoneOffset: tzOffset,
              accountsById: ref.watch(v3AccountsByIdMapProvider),
              onTapSpend: (expense) => V3SpendSheet.show(context, expense),
            ),
      ],
    );
  }
}

class _V3CategoryHeroBudgetBlock extends StatelessWidget {
  final CategoryDetailData detail;
  final VoidCallback onSetBudget;

  const _V3CategoryHeroBudgetBlock({
    required this.detail,
    required this.onSetBudget,
  });

  String _composeSummary() {
    final spentStr = '₹${formatCoveAmount(detail.total)}';
    final month = detail.monthName;
    if (!detail.hasBudget) {
      return 'Spent in $month on ${detail.label}: $spentStr.';
    }
    final budgetStr = '₹${formatCoveAmount(detail.budget!)}';
    final daysSuffix = detail.isCompletedMonth
        ? ''
        : ', ${detail.daysRemaining} ${detail.daysRemaining == 1 ? 'day' : 'days'} to go';
    if (detail.isOverBudget && detail.overAmount != null) {
      final overStr = '₹${formatCoveAmount(detail.overAmount!)}';
      return 'Spent in $month on ${detail.label}: $spentStr of $budgetStr budget, $overStr over budget$daysSuffix.';
    }
    final leftStr = '₹${formatCoveAmount(math.max(0.0, detail.left ?? 0.0))}';
    return 'Spent in $month on ${detail.label}: $spentStr of $budgetStr budget, $leftStr left$daysSuffix.';
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final monthUpper = 'SPENT IN ${detail.monthName.toUpperCase()}';

    final heroAmount = V3MonoFloorBox.figureOnly(
      child: CoveAmount(
        amount: detail.total,
        compact: false,
        style: V3Text.monoBig.copyWith(fontWeight: FontWeight.w400),
        color: V3Colors.ink,
      ),
    );

    final Widget? budgetReadout = detail.hasBudget
        ? Column(
            crossAxisAlignment: textScale > 1.35
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'BUDGET',
                style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
              ),
              const SizedBox(height: V3Space.xxs),
              CoveAmount(
                amount: detail.budget!,
                compact: false,
                style: V3Text.monoAmount,
                color: V3Colors.graphite,
              ),
            ],
          )
        : null;

    final Widget numbersRow;
    if (budgetReadout == null) {
      numbersRow = heroAmount;
    } else if (textScale > 1.35) {
      numbersRow = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          heroAmount,
          const SizedBox(height: V3Space.sm),
          budgetReadout,
        ],
      );
    } else {
      numbersRow = Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: heroAmount),
          const SizedBox(width: V3Space.gridGap),
          budgetReadout,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(
          color: V3Colors.ink,
          child: SizedBox(height: V3Size.hairline, width: double.infinity),
        ),
        const SizedBox(height: V3Space.sm),
        Semantics(
          container: true,
          label: _composeSummary(),
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                monthUpper,
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
              const SizedBox(height: V3Space.sm),
              numbersRow,
              if (detail.hasBudget) ...[
                const SizedBox(height: V3Space.sm),
                V3CategoryBudgetSmallBar(
                  key: V3SpendCategorySheet.smallBarKey,
                  spent: detail.total,
                  budget: detail.budget!,
                  isOverBudget: detail.isOverBudget,
                ),
                const SizedBox(height: V3Space.sm),
                _buildBudgetCaption(context, textScale),
              ],
            ],
          ),
        ),
        if (!detail.hasBudget) ...[
          const SizedBox(height: V3Space.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: Transform.translate(
              offset: const Offset(-V3Space.sm, 0),
              child: V3Button.quiet(
                key: V3SpendCategorySheet.setBudgetButtonKey,
                label: 'Set a budget for ${detail.label}',
                foregroundColor: V3Colors.graphite,
                trailing: V3Icons.of(
                  V3IconKey.arrowRight,
                  size: V3Size.linkArrow,
                  color: V3Colors.graphite,
                  excludeFromSemantics: true,
                ),
                onPressed: onSetBudget,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBudgetCaption(BuildContext context, double textScale) {
    final daysSuffix = detail.isCompletedMonth
        ? ''
        : ' · ${detail.daysRemaining} ${detail.daysRemaining == 1 ? 'day' : 'days'} to go';
    final align =
        textScale > 1.35 ? Alignment.centerLeft : Alignment.centerRight;
    final textAlign =
        textScale > 1.35 ? TextAlign.left : TextAlign.right;

    if (detail.isOverBudget && detail.overAmount != null) {
      final overFormatted = formatCoveAmount(detail.overAmount!);
      return Align(
        alignment: align,
        child: V3InlineMonoText(
          key: V3SpendCategorySheet.budgetCaptionKey,
          text: '₹$overFormatted over budget$daysSuffix',
          textAlign: textAlign,
          proseStyle: V3Text.small.copyWith(
            fontWeight: FontWeight.w600,
            color: V3Colors.burnt,
          ),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w500,
            color: V3Colors.burnt,
          ),
        ),
      );
    }

    final leftFormatted =
        formatCoveAmount(math.max(0.0, detail.left ?? 0.0));
    final goodProse = V3Text.small
        .copyWith(
          fontWeight: FontWeight.w600,
          color: V3Colors.goodTextOnBg,
        )
        .resolveBold(context);
    final goodMono = V3Text.monoSmall
        .copyWith(
          fontWeight: FontWeight.w500,
          color: V3Colors.goodTextOnBg,
        )
        .resolveBold(context);
    final graphiteProse = V3Text.small
        .copyWith(color: V3Colors.graphite)
        .resolveBold(context);
    final graphiteMono = V3Text.monoSmall
        .copyWith(
          fontWeight: FontWeight.w400,
          color: V3Colors.graphite,
        )
        .resolveBold(context);

    return Align(
      alignment: align,
      child: Text.rich(
        key: V3SpendCategorySheet.budgetCaptionKey,
        TextSpan(
          children: [
            TextSpan(
              style: goodProse,
              children: V3InlineMonoText.buildSpans(
                input: '₹$leftFormatted left',
                prose: goodProse,
                mono: goodMono,
              ),
            ),
            if (daysSuffix.isNotEmpty)
              TextSpan(
                style: graphiteProse,
                children: V3InlineMonoText.buildSpans(
                  input: daysSuffix,
                  prose: graphiteProse,
                  mono: graphiteMono,
                ),
              ),
          ],
        ),
        textAlign: textAlign,
        style: graphiteProse,
      ),
    );
  }
}

/// Small `6dp` two-segment budget bar on Category detail (`V3.2g` item 4 &
/// `03-prototype/src/spends.js:162`):
/// - Over budget (`spent > budget`): `budget / spent` in [V3Colors.midMark]
///   (`3.06:1` on `bg`) + overage remainder in [V3Colors.burnt] (`4.60:1` on `bg`).
/// - Within budget (`spent <= budget`): `spent / budget` in [V3Colors.midMark]
///   + remaining allowance in [V3Colors.line].
class V3CategoryBudgetSmallBar extends StatelessWidget {
  final double spent;
  final double budget;
  final bool isOverBudget;

  const V3CategoryBudgetSmallBar({
    super.key,
    required this.spent,
    required this.budget,
    required this.isOverBudget,
  });

  @override
  Widget build(BuildContext context) {
    if (budget <= 0.0) return const SizedBox.shrink();

    final double targetLeadFraction;
    if (isOverBudget && spent > 0.0) {
      targetLeadFraction = (budget / spent).clamp(0.0, 1.0);
    } else {
      targetLeadFraction = (spent / budget).clamp(0.0, 1.0);
    }

    return ExcludeSemantics(
      child: SizedBox(
        height: V3Space.navPadding,
        child: V3ChartTween(
          target: targetLeadFraction,
          builder: (context, leadFraction) {
            final clampedLead = leadFraction.clamp(0.0, 1.0);
            return LayoutBuilder(
              builder: (context, constraints) {
                final maxW = constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : V3Size.contentDesignWidth;
                if (maxW <= 0.0) return const SizedBox.shrink();

                final tailColor =
                    isOverBudget ? V3Colors.burnt : V3Colors.line;

                if (clampedLead <= 0.001) {
                  return Container(
                    width: maxW,
                    height: V3Space.navPadding,
                    decoration: CoveShape.decoration(
                      V3Radius.growthBar,
                      color: tailColor,
                      smoothing: V3Radius.smoothing,
                    ),
                  );
                }
                if (clampedLead >= 0.999) {
                  return Container(
                    width: maxW,
                    height: V3Space.navPadding,
                    decoration: CoveShape.decoration(
                      V3Radius.growthBar,
                      color: V3Colors.midMark,
                      smoothing: V3Radius.smoothing,
                    ),
                  );
                }

                final fillW = math.max(0.0, maxW - V3Space.xxs);
                final leadW = math.max(V3Space.xxs, fillW * clampedLead);
                final tailW = math.max(V3Space.xxs, fillW - leadW);

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: leadW,
                      height: V3Space.navPadding,
                      decoration: CoveShape.decoration(
                        V3Radius.growthBar,
                        color: V3Colors.midMark,
                        smoothing: V3Radius.smoothing,
                      ),
                    ),
                    const SizedBox(width: V3Space.xxs),
                    Expanded(
                      child: Container(
                        width: tailW,
                        height: V3Space.navPadding,
                        decoration: CoveShape.decoration(
                          V3Radius.growthBar,
                          color: tailColor,
                          smoothing: V3Radius.smoothing,
                        ),
                      ),
                    ),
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

class _V3CategoryVsPreviousCard extends StatelessWidget {
  final CategoryDetailData detail;
  final VoidCallback onEditBudget;

  const _V3CategoryVsPreviousCard({
    required this.detail,
    required this.onEditBudget,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final copyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3InlineMonoText(
          text: detail.vsPreviousHeadline!,
          proseStyle: V3Text.cardTitle.copyWith(color: V3Colors.ink),
          monoStyle: V3Text.monoAmount.copyWith(
            fontWeight: FontWeight.w600,
            color: V3Colors.ink,
          ),
        ),
        if (detail.vsPreviousSubline != null) ...[
          const SizedBox(height: V3Space.xs),
          Text(
            detail.vsPreviousSubline!,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ],
      ],
    );

    final Widget? editButton = detail.hasBudget
        ? V3Button.primary(
            key: V3SpendCategorySheet.editBudgetButtonKey,
            label: 'Edit budget',
            size: V3ButtonSize.small,
            onPressed: onEditBudget,
          )
        : null;

    return V3WidgetCard(
      key: V3SpendCategorySheet.vsPrevCardKey,
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.md),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (editButton == null) {
            return copyColumn;
          }
          final stackVertically =
              textScale > 1.3 || constraints.maxWidth < 275.0;
          if (stackVertically) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                copyColumn,
                const SizedBox(height: V3Space.gridGap),
                editButton,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: copyColumn),
              const SizedBox(width: V3Space.gridGap),
              editButton,
            ],
          );
        },
      ),
    );
  }
}

class _V3PersonCategoryGroupSection extends StatelessWidget {
  final PersonCategorySpendGroup group;
  final bool isCollapsed;
  final VoidCallback onToggle;
  final DateTime now;
  final Duration? timeZoneOffset;
  final Map<String, LocalAccount> accountsById;
  final ValueChanged<LocalExpense>? onTapSpend;

  const _V3PersonCategoryGroupSection({
    required this.group,
    required this.isCollapsed,
    required this.onToggle,
    required this.now,
    required this.timeZoneOffset,
    required this.accountsById,
    this.onTapSpend,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final totalFormatted = '₹${formatCoveAmount(group.total)}';
    final stateVerb = isCollapsed ? 'collapsed' : 'expanded';
    final semanticLabel =
        '${group.label}, ${group.spendCount} ${group.spendCount == 1 ? 'spend' : 'spends'}, $totalFormatted, $stateVerb.';

    final leftTitle = V3InlineMonoText(
      text: '${group.label} · ${group.spendCount}',
      proseStyle: V3Text.cardTitle.copyWith(
        fontWeight: FontWeight.w700,
        color: V3Colors.ink,
      ),
      monoStyle: V3Text.monoRow.copyWith(
        fontWeight: FontWeight.w700,
        color: V3Colors.ink,
      ),
    );

    final rightSubtotal = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CoveAmount(
          amount: group.total,
          compact: false,
          style: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400),
          color: V3Colors.graphite,
        ),
        const SizedBox(width: V3Space.navPadding),
        V3Icons.of(
          isCollapsed ? V3IconKey.chevronDown : V3IconKey.chevronUp,
          size: V3Size.chevron,
          color: V3Colors.graphite,
          excludeFromSemantics: true,
        ),
      ],
    );

    final headerShape = CoveShape.border(
      V3Radius.iconPlate,
      smoothing: V3Radius.smoothing,
    );

    return Padding(
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ColoredBox(
            color: V3Colors.ink,
            child: SizedBox(height: V3Size.hairline, width: double.infinity),
          ),
          Semantics(
            button: true,
            header: true,
            enabled: true,
            onTap: onToggle,
            label: semanticLabel,
            excludeSemantics: true,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: V3SpendCategorySheet.personHeaderKey(group.id),
                customBorder: headerShape,
                onTap: onToggle,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: V3Size.minTapTarget,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: textScale > 1.5
                        ? Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: V3Space.sm,
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: V3Space.sm,
                              runSpacing: V3Space.xs,
                              children: [
                                leftTitle,
                                rightSubtotal,
                              ],
                            ),
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(child: leftTitle),
                              const SizedBox(width: V3Space.sm),
                              rightSubtotal,
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
          if (!isCollapsed)
            for (final exp in group.spends)
              _V3CategorySpendItemRow(
                key: V3SpendCategorySheet.spendRowKey(exp.id),
                expense: exp,
                displayDate: _zonedExpenseDate(
                  exp.expenseDate,
                  now: now,
                  timeZoneOffset: timeZoneOffset,
                ),
                accountsById: accountsById,
                onTap: onTapSpend == null ? null : () => onTapSpend!(exp),
              ),
        ],
      ),
    );
  }
}

class _V3CategorySpendItemRow extends StatelessWidget {
  final LocalExpense expense;
  final DateTime displayDate;
  final Map<String, LocalAccount> accountsById;
  final VoidCallback? onTap;

  const _V3CategorySpendItemRow({
    super.key,
    required this.expense,
    required this.displayDate,
    required this.accountsById,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final dayLabel = formatSpendShortDayLabel(displayDate);
    final methodLabel = resolveSpendPaidWithLabel(
      expense,
      accountsById: accountsById,
    );
    final methodSpeechLabel = resolveSpendPaidWithSpeechLabel(
      expense,
      accountsById: accountsById,
    );
    final subLineText =
        methodLabel != null ? '$dayLabel · $methodLabel' : dayLabel;
    final amountStr = '₹${formatCoveAmount(expense.amount)}';
    final methodSpeech = methodSpeechLabel != null ? ', $methodSpeechLabel' : '';
    final semanticSummary =
        '${expense.title}, $amountStr, $dayLabel$methodSpeech.';

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          expense.title,
          style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: subLineText,
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );

    final trailingAmount = CoveAmount(
      amount: expense.amount,
      compact: false,
      style: V3Text.monoAmount,
      color: V3Colors.ink,
    );

    final rowContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(
          color: V3Colors.line,
          child: SizedBox(height: V3Size.hairline, width: double.infinity),
        ),
        ExcludeSemantics(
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
        ),
      ],
    );

    if (onTap == null) {
      return Semantics(
        container: true,
        label: semanticSummary,
        excludeSemantics: true,
        child: rowContent,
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
          child: rowContent,
        ),
      ),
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
