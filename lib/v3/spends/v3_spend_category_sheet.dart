import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_add.dart';
import '../commitments/view_share.dart' show V3ViewShare;
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'spend_in_view.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import 'v3_budget_setup_sheet.dart';
import 'v3_category_form.dart';
import 'v3_spend_sheet.dart';
import '../view/partner_words.dart';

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
/// - V3.21c: opened from Spends (`followsPick`) it follows the Who spent
///   pick: the picked person's spends (Both at their part) and total, with no
///   category budget, then the other person's spends disabled under "Ancy's"
///   (PROPOSED 3).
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
    bool followsPick = false,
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
          followsPick: followsPick,
        ),
      );

  /// Opens the category over the page [context] is on.
  static Future<void> show(
    BuildContext context, {
    required String categoryLabel,
    String? monthOverride,
    VoidCallback? onEditBudget,
    bool followsPick = false,
  }) =>
      V3ItemSheet.open(
        context,
        page(
          categoryLabel: categoryLabel,
          monthOverride: monthOverride,
          onEditBudget: onEditBudget,
          followsPick: followsPick,
        ),
      );
}

/// The category's read-only view inside its sheet.
class V3SpendCategoryView extends ConsumerStatefulWidget {
  final String categoryLabel;
  final String? monthOverride;
  final VoidCallback? onEditBudget;

  /// Opened from Spends: follows the Who spent pick (`V3.21c`).
  final bool followsPick;

  const V3SpendCategoryView({
    super.key,
    required this.categoryLabel,
    this.monthOverride,
    this.onEditBudget,
    this.followsPick = false,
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
    final lens = widget.followsPick && widget.monthOverride == null
        ? ref.watch(v3SpendsPickLensProvider)
        : V3SpendsPickLens.everyone;
    if (lens.isPicked) return _buildPicked(context, lens);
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

  /// The view under one person's pick (`V3.21c`).
  Widget _buildPicked(BuildContext context, V3SpendsPickLens lens) {
    final detail =
        ref.watch(v3PickedCategoryDetailProvider(widget.categoryLabel));
    final others =
        ref.watch(v3PickOthersInCategoryProvider(widget.categoryLabel));
    final header = ref.watch(v3HomeHeaderProvider);
    final partnerName = header.partner?.name.trim() ?? '';
    final partnerLabel = partnerName.isEmpty ? kYourPartner : partnerName;
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final accountsById = ref.watch(v3AccountsByIdMapProvider);
    final countLabel =
        '${detail.spendCount} ${detail.spendCount == 1 ? 'spend' : 'spends'}';
    final whose = lens.forViewer!
        ? 'your'
        : "${partnerMidSentence(partnerLabel)}'s";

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
        // Budgets are shared: one person's pick has no category budget
        // (`V3.15i`), so no "Set a budget" here.
        _V3CategoryHeroBudgetBlock(detail: detail, onSetBudget: null),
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
              accountsById: accountsById,
              lens: lens,
              whose: whose,
              onTapSpend: (expense) => V3SpendSheet.show(context, expense),
            ),
        if (others.isNotEmpty)
          V3SpendsOthersSection(
            line: spendsOthersLine(
              forViewer: lens.forViewer!,
              partnerName: partnerName,
            ),
            rows: [
              for (final exp in others)
                _V3CategorySpendItemRow(
                  key: V3SpendCategorySheet.spendRowKey(exp.id),
                  expense: exp,
                  displayDate: _zonedExpenseDate(
                    exp.expenseDate,
                    now: now,
                    timeZoneOffset: tzOffset,
                  ),
                  accountsById: accountsById,
                  disabled: true,
                ),
            ],
          ),
      ],
    );
  }
}

class _V3CategoryHeroBudgetBlock extends StatelessWidget {
  final CategoryDetailData detail;

  /// `null` hides "Set a budget" (one person's pick, `V3.21c`).
  final VoidCallback? onSetBudget;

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
    final hasBudget = detail.hasBudget;
    final showDays = hasBudget && !detail.isCompletedMonth;
    final days = detail.daysRemaining;

    // V3.16h (entry 77, 692:16444): the one top card. SPENT IN <MONTH> with
    // "<n> days to go" on the right, the hero mono 42 with "/₹<budget>", the
    // hairline budget track and the line under it.
    final title = Text(
      'SPENT IN ${detail.monthName.toUpperCase()}',
      style: V3Text.tinyCaps.copyWith(
        fontWeight: FontWeight.w500,
        letterSpacing: 0.96,
        color: V3Colors.graphite,
      ),
    );
    final Widget? daysToGo = showDays
        ? V3InlineMonoText(
            text: '$days ${days == 1 ? 'day' : 'days'} to go',
            proseStyle: V3Text.small.copyWith(
              fontWeight: FontWeight.w500,
              color: V3Colors.graphite,
            ),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.ink,
            ),
          )
        : null;

    final hero = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3MonoFloorBox.figureOnly(
            child: CoveAmount(
              amount: detail.total,
              compact: false,
              style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
              color: V3Colors.ink,
            ),
          ),
          if (hasBudget) ...[
            const SizedBox(width: V3Space.xs),
            Text(
              '/₹${formatCoveAmount(detail.budget!)}',
              style: V3Text.monoRow.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ],
        ],
      ),
    );

    return V3WidgetCard(
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.pageMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            label: _composeSummary(),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (daysToGo == null)
                  title
                else if (textScale > 1.35)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title,
                      const SizedBox(height: V3Space.xxs),
                      daysToGo,
                    ],
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: V3Space.sm),
                      daysToGo,
                    ],
                  ),
                const SizedBox(height: V3Space.sm),
                hero,
                if (hasBudget) ...[
                  const SizedBox(height: V3Space.cardPadding),
                  V3BudgetHairTrack(
                    key: V3SpendCategorySheet.smallBarKey,
                    spent: detail.total,
                    budget: detail.budget!,
                  ),
                  const SizedBox(height: V3Space.xs),
                  _buildBudgetCaption(context),
                ],
              ],
            ),
          ),
          if (!hasBudget && onSetBudget != null) ...[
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
      ),
    );
  }

  /// "₹350 over budget" in burnt, or "₹3,370 left · about ₹337 a day" with
  /// the left part in green (`spends.js` `tc-note`). A finished month drops
  /// the "a day" part.
  Widget _buildBudgetCaption(BuildContext context) {
    final burntProse = V3Text.small
        .copyWith(fontWeight: FontWeight.w600, color: V3Colors.burnt)
        .resolveBold(context);
    final burntMono = V3Text.monoSmall
        .copyWith(fontWeight: FontWeight.w500, color: V3Colors.burnt)
        .resolveBold(context);
    if (detail.isOverBudget && detail.overAmount != null) {
      return Text.rich(
        key: V3SpendCategorySheet.budgetCaptionKey,
        TextSpan(
          style: burntProse,
          children: V3InlineMonoText.buildSpans(
            input: '₹${formatCoveAmount(detail.overAmount!)} over budget',
            prose: burntProse,
            mono: burntMono,
          ),
        ),
      );
    }

    final left = math.max(0.0, detail.left ?? 0.0);
    final goodProse = V3Text.small
        .copyWith(fontWeight: FontWeight.w600, color: V3Colors.goodTextOnBg)
        .resolveBold(context);
    final goodMono = V3Text.monoSmall
        .copyWith(fontWeight: FontWeight.w500, color: V3Colors.goodTextOnBg)
        .resolveBold(context);
    final graphiteProse = V3Text.small
        .copyWith(fontWeight: FontWeight.w500, color: V3Colors.graphite)
        .resolveBold(context);
    final graphiteMono = V3Text.monoSmall
        .copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite)
        .resolveBold(context);
    final perDay = detail.isCompletedMonth
        ? null
        : (left / math.max(1, detail.daysRemaining)).floor();

    return Text.rich(
      key: V3SpendCategorySheet.budgetCaptionKey,
      TextSpan(
        style: graphiteProse,
        children: [
          TextSpan(
            style: goodProse,
            children: V3InlineMonoText.buildSpans(
              input: '₹${formatCoveAmount(left)} left',
              prose: goodProse,
              mono: goodMono,
            ),
          ),
          if (perDay != null)
            TextSpan(
              style: graphiteProse,
              children: V3InlineMonoText.buildSpans(
                input: ' · about ₹${formatCoveAmount(perDay.toDouble())} a day',
                prose: graphiteProse,
                mono: graphiteMono,
              ),
            ),
        ],
      ),
    );
  }
}

/// What one hairline of [V3BudgetHairTrack] stands for.
enum V3BudgetHairPart { spent, left, over }

/// The hairline budget track (`spends.js` `hairTrack`, 692:16444): [count]
/// 1px lines across the card, `mid` for spent, `line` for what is left, burnt
/// past the budget. The scale is the larger of spent and budget.
List<V3BudgetHairPart> budgetHairParts(
  double spent,
  double budget, {
  int count = 78,
}) {
  if (budget <= 0) return const <V3BudgetHairPart>[];
  final cap = math.max(spent, budget);
  final sp = (math.min(spent, budget) / cap * count).round();
  final bo = (budget / cap * count).round();
  return [
    for (var i = 0; i < count; i++)
      i < sp
          ? V3BudgetHairPart.spent
          : i < bo
              ? V3BudgetHairPart.left
              : V3BudgetHairPart.over,
  ];
}

class V3BudgetHairTrack extends StatelessWidget {
  static const double height = 28;

  final double spent;
  final double budget;

  const V3BudgetHairTrack({
    super.key,
    required this.spent,
    required this.budget,
  });

  @override
  Widget build(BuildContext context) {
    final parts = budgetHairParts(spent, budget);
    if (parts.isEmpty) return const SizedBox.shrink();
    // The words under the track say over or left; this names it for a
    // screen reader that lands on the track itself.
    final label = spent > budget
        ? 'Over the budget'
        : '${(spent / budget * 100).round()}% of the budget';
    return Semantics(
      label: label,
      image: true,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _HairTrackPainter(parts)),
      ),
    );
  }
}

class _HairTrackPainter extends CustomPainter {
  final List<V3BudgetHairPart> parts;
  const _HairTrackPainter(this.parts);

  @override
  void paint(Canvas canvas, Size size) {
    if (parts.isEmpty || size.width <= 0) return;
    const w = V3Size.hairline;
    final pitch = parts.length > 1 ? (size.width - w) / (parts.length - 1) : 0.0;
    final paint = Paint()..strokeWidth = w;
    for (var i = 0; i < parts.length; i++) {
      paint.color = switch (parts[i]) {
        V3BudgetHairPart.spent => V3Colors.midMark,
        V3BudgetHairPart.left => V3Colors.line,
        V3BudgetHairPart.over => V3Colors.burnt,
      };
      final x = w / 2 + i * pitch;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _HairTrackPainter old) =>
      !listEquals(old.parts, parts);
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
        ? V3Button.secondary(
            key: V3SpendCategorySheet.editBudgetButtonKey,
            label: 'Edit budget',
            fill: V3Colors.mist,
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

  /// The pick, for the part of a Both spend (`V3.21c`).
  final V3SpendsPickLens lens;
  final String whose;

  const _V3PersonCategoryGroupSection({
    required this.group,
    required this.isCollapsed,
    required this.onToggle,
    required this.now,
    required this.timeZoneOffset,
    required this.accountsById,
    this.onTapSpend,
    this.lens = V3SpendsPickLens.everyone,
    this.whose = 'your',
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
                share: lens.isPicked ? lens.share(exp) : null,
                whose: whose,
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

  /// The picked person's part of a Both spend (`V3.21b`), or `null`.
  final V3ViewShare? share;
  final String whose;

  /// The other person's spend under the pick (`V3.21c`): no tap.
  final bool disabled;

  const _V3CategorySpendItemRow({
    super.key,
    required this.expense,
    required this.displayDate,
    required this.accountsById,
    this.onTap,
    this.share,
    this.whose = 'your',
    this.disabled = false,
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
    final amountStr = share == null
        ? '₹${formatCoveAmount(expense.amount)}'
        : spendAmountSpeech(expense, share!, whose: whose);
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

    final trailingAmount = V3SpendRowAmount(
      expense: expense,
      share: share,
      style: V3Text.monoAmount,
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

    if (onTap == null || disabled) {
      return Semantics(
        container: true,
        enabled: disabled ? false : null,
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
