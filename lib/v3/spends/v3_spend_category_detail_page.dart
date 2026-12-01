import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/app_shell.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_add.dart';
import '../charts/v3_chart_motion.dart';
import '../home/home_headline.dart';
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import 'v3_budget_setup_sheet.dart';
import 'v3_spend_detail_page.dart';

/// Category detail page (`V3.2g` item 4; Figma `486:13978` `Spends · category
/// (Eating out)` and `03-prototype/src/spends.js` `SCREENS.spCat`):
/// - Pushed via [CupertinoPageRoute] ([V3SpendCategoryDetailPage.push]) so `<`
///   back button, Android/system Back, and horizontal edge swipe-back all work.
/// - Header: `<` back button (`48×48dp` target), `32dp` Bold category title,
///   and `"<n> spend(s)"` count.
/// - `"SPENT IN <MONTH>"` block: `1dp` ink rule, hero figure (`SpaceMonoCove`
///   `44dp` Regular with `50%` `₹` via [CoveAmount]), `"BUDGET"` / `₹4,000` on
///   the right when budgeted, small `6dp` two-segment budget bar
///   ([V3CategoryBudgetSmallBar], `spends.js:162`), and right-aligned budget
///   caption (`"₹350 over budget · 10 days to go"` in [V3Colors.burnt] or
///   `"₹3,370 left · 10 days to go"` with [V3Colors.goodTextOnBg]) — or quiet
///   `"Set a budget for <Category> →"` link when unbudgeted (`spends.js:164`).
/// - Vs-last-month card (`486:14000`) when the preceding calendar month had
///   spends in this category (`"₹1,230 more than September"`, sub-line, and
///   small `burnt` `"Edit budget"` button when budgeted).
/// - Collapsible per-person spend groups (`"You · 4"` / `"₹1,830"`,
///   `"Ancy · 5"` / `"₹2,520"`) with newest-first spend rows.
class V3SpendCategoryDetailPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_spend_category_detail_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_spend_category_detail_back');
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

  final String categoryLabel;
  final String? monthOverride;
  final bool hasBottomNav;
  final VoidCallback? onEditBudget;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3SpendCategoryDetailPage({
    super.key,
    required this.categoryLabel,
    this.monthOverride,
    this.hasBottomNav = true,
    this.onEditBudget,
    this.onSelectNavPlace,
  });

  /// Pushes [V3SpendCategoryDetailPage] with [CupertinoPageRoute] so left-edge
  /// horizontal swipe-back, system Back, and the `<` back button all work.
  static Future<void> push(
    BuildContext context, {
    required String categoryLabel,
    String? monthOverride,
    bool hasBottomNav = true,
    VoidCallback? onEditBudget,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => V3SpendCategoryDetailPage(
          categoryLabel: categoryLabel,
          monthOverride: monthOverride,
          hasBottomNav: hasBottomNav,
          onEditBudget: onEditBudget,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3SpendCategoryDetailPage> createState() =>
      _V3SpendCategoryDetailPageState();
}

class _V3SpendCategoryDetailPageState
    extends ConsumerState<V3SpendCategoryDetailPage> {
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

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
      Navigator.of(context).maybePop();
      return;
    }
    Navigator.of(context).maybePop();
    if (widget.onSelectNavPlace != null) {
      widget.onSelectNavPlace!(place);
      return;
    }
    switch (place) {
      case V3NavPlace.home:
        AppShell.maybeNavigateTo(context, 'home');
      case V3NavPlace.money:
        AppShell.maybeNavigateTo(context, 'money');
      case V3NavPlace.time:
        AppShell.maybeNavigateTo(context, 'day');
      case V3NavPlace.more:
        AppShell.maybeNavigateTo(context, 'more');
    }
  }

  Future<void> _handleNavAdd(BuildContext context) async {
    final now = ref.read(homeClockNowProvider);
    await V3AddFlow.show(
      context,
      anchor: now,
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
    final topInset = MediaQuery.paddingOf(context).top;
    final headerTopPad = math.max(
      V3Size.sheetTopClearance,
      topInset + V3Space.md,
    );

    final countLabel =
        '${detail.spendCount} ${detail.spendCount == 1 ? 'spend' : 'spends'}';

    final scaffold = V3Scaffold(
      key: V3SpendCategoryDetailPage.pageKey,
      hasBottomNav: widget.hasBottomNav,
      topPadding: headerTopPad,
      headerGap: V3Space.lg,
      bottomBar: widget.hasBottomNav
          ? Builder(
              builder: (navContext) => V3Nav(
                selected: V3NavPlace.money,
                onSelect: (place) => _handleNavSelect(navContext, place),
                onAdd: () => _handleNavAdd(navContext),
              ),
            )
          : null,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _V3CategoryBackButton(
            onTap: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(height: V3Space.gridGap),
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
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                onTapSpend: (expense) => V3SpendDetailPage.push(
                  context,
                  expenseId: expense.id,
                  fallbackExpense: expense,
                  hasBottomNav: widget.hasBottomNav,
                  onSelectNavPlace: widget.onSelectNavPlace,
                ),
              ),
        ],
      ),
    );

    if (V3ToastHost.maybeOf(context) != null) {
      return scaffold;
    }
    return V3ToastHost(
      aboveNavBar: widget.hasBottomNav,
      child: scaffold,
    );
  }
}

class _V3CategoryBackButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3CategoryBackButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: Transform.translate(
        offset: const Offset(-V3Space.sm, 0),
        child: Semantics(
          button: true,
          enabled: true,
          onTap: onTap,
          label: 'Back',
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: V3SpendCategoryDetailPage.backButtonKey,
              customBorder: shape,
              onTap: onTap,
              child: SizedBox(
                width: V3Size.minTapTarget,
                height: V3Size.minTapTarget,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: V3Space.sm),
                    child: V3Icons.of(
                      V3IconKey.chevronLeft,
                      size: V3Size.avatarTiny,
                      color: V3Colors.ink,
                      excludeFromSemantics: true,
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
                  key: V3SpendCategoryDetailPage.smallBarKey,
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
                key: V3SpendCategoryDetailPage.setBudgetButtonKey,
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
          key: V3SpendCategoryDetailPage.budgetCaptionKey,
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
        key: V3SpendCategoryDetailPage.budgetCaptionKey,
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
            key: V3SpendCategoryDetailPage.editBudgetButtonKey,
            label: 'Edit budget',
            size: V3ButtonSize.small,
            onPressed: onEditBudget,
          )
        : null;

    return V3WidgetCard(
      key: V3SpendCategoryDetailPage.vsPrevCardKey,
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
                key: V3SpendCategoryDetailPage.personHeaderKey(group.id),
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
                key: V3SpendCategoryDetailPage.spendRowKey(exp.id),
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
