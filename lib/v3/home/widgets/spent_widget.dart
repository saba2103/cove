import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../core/utils/cove_currency_formatter.dart';
import '../../charts/v3_spent_over_track.dart';
import '../../charts/v3_tick_bar.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';

/// Half-width Home `Spent` widget (`692:12702`; component set `Widget/Spent`,
/// State=On budget and State=Over budget, change 01).
///
/// - Top `77dp` ([V3Size.spentTrackHeight]) `mist` block. On budget:
///   [V3TickBar] grey hairlines across the spent share of the budget. Over
///   budget: [V3SpentOverTrack], the block is everything spent, grey up to
///   the budget and red lines after it.
/// - Label row: `card` icon + `SPENT` in graphite and `"of ₹50K"` in graphite
///   with no chip; over budget the `warning` icon + `SPENT` and `"₹2.3K over"`
///   in [V3Colors.overText]. The budget text sits right-aligned in the box
///   left over after the label, pinned to the block's right edge.
/// - Compact [CoveAmount] figure: [V3Colors.burnt] only when ahead of pace
///   and not over budget, [V3Colors.ink] otherwise (over budget stays ink).
/// - Over budget the card gets a `1.5dp` [V3Colors.spendOver] outline drawn
///   inside, so the card does not grow.
/// - Tapping opens [ExpensesScreen].
class V3SpentWidget extends StatelessWidget {
  static const ValueKey<String> cardKey = ValueKey<String>('v3_spent_widget');
  static const ValueKey<String> budgetPillKey = ValueKey<String>(
    'v3_spent_budget_pill',
  );
  static const ValueKey<String> amountKey = ValueKey<String>('v3_spent_amount');
  static const ValueKey<String> labelKey = ValueKey<String>('v3_spent_label');
  static const ValueKey<String> overOutlineKey = ValueKey<String>(
    'v3_spent_over_outline',
  );

  /// Minimum card height from Figma (`164dp` at `1.0x`, `486:11051`).
  static const double _kMinCardHeight =
      V3Size.spentTrackHeight +
      V3Size.illustrationSmall +
      V3Space.lg -
      V3Space.xxs;

  /// Most of the label row the `SPENT` label may take before it scales down;
  /// the budget text gets the rest (`57 / 155` on the 171dp card).
  static const double _kLabelMaxShare = 0.55;

  final V3SpentWidgetData data;
  final VoidCallback? onTap;

  const V3SpentWidget({super.key, required this.data, this.onTap});

  static String _short(double v) => '₹${formatCoveAmount(v, compact: true)}';

  String _composeSemanticSummary() {
    final spentStr = _short(data.spent);
    if (!data.hasBudget) {
      return 'Spent $spentStr this month, no budget set.';
    }
    if (data.isOverBudget) {
      return 'Spent $spentStr, ${_short(data.overBy)} over the budget';
    }
    return 'Spent $spentStr of ${_short(data.budget!)} budget this month.';
  }

  @override
  Widget build(BuildContext context) {
    final isOver = data.isOverBudget;
    final figureColor = (!isOver && data.isAheadOfPace)
        ? V3Colors.burnt
        : V3Colors.ink;
    final labelColor = isOver ? V3Colors.overText : V3Colors.graphite;

    final card = V3WidgetCard(
      key: cardKey,
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.sm),
      semanticLabel: _composeSemanticSummary(),
      onTap: onTap ?? () => openV3Expenses(context),
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: _kMinCardHeight - V3Space.sm * 2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : V3Size.contentDesignWidth / 2;
                  final count = math.max(
                    12,
                    ((width + V3Space.xs) / (V3Size.hairline + V3Space.xs))
                        .floor(),
                  );
                  if (isOver) {
                    return V3SpentOverTrack(
                      spent: data.spent,
                      budget: data.budget!,
                      count: count,
                      height: V3Size.spentTrackHeight,
                      greyColor: V3Colors.midMark,
                      trackColor: V3Colors.mist,
                      trackRadius: V3Space.navPadding,
                    );
                  }
                  return V3TickBar(
                    count: count,
                    filledShare: data.filledShare,
                    color: V3Colors.midMark,
                    unfilledColor: Colors.transparent,
                    height: V3Size.spentTrackHeight,
                    gap: V3Space.xs,
                    expand: true,
                    trackColor: V3Colors.mist,
                    trackRadius: V3Space.navPadding,
                  );
                },
              ),
              const SizedBox(height: V3Space.navPadding),
              LayoutBuilder(
                builder: (context, constraints) {
                  final rowWidth = constraints.maxWidth;
                  return Row(
                    children: [
                      // The label keeps its natural width (at most 55% of the
                      // row); the budget text gets the rest, so the two
                      // never overlap at any text size.
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: data.hasBudget
                              ? rowWidth * _kLabelMaxShare
                              : rowWidth,
                        ),
                        child: FittedBox(
                          key: labelKey,
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              V3Icons.of(
                                isOver ? V3IconKey.warning : V3IconKey.card,
                                size: V3Size.linkArrow,
                                color: isOver
                                    ? V3Colors.overText
                                    : V3Colors.ink,
                                excludeFromSemantics: true,
                              ),
                              const SizedBox(width: V3Space.navPadding),
                              Text(
                                'SPENT',
                                style: V3Text.widgetCaps.copyWith(
                                  color: labelColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (data.hasBudget) ...[
                        const SizedBox(width: V3Space.xs),
                        Expanded(
                          child: FittedBox(
                            key: budgetPillKey,
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            // Same height as the old chip, so the row and the
                            // figure stay where they were.
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: V3Space.xxs,
                              ),
                              child: Text.rich(
                                isOver
                                    ? TextSpan(
                                        children: [
                                          TextSpan(
                                            text: _short(data.overBy),
                                            style: V3Text.monoSmall
                                                .copyWith(color: labelColor)
                                                .resolveBold(context),
                                          ),
                                          TextSpan(
                                            text: ' over',
                                            style: V3Text.small
                                                .copyWith(color: labelColor)
                                                .resolveBold(context),
                                          ),
                                        ],
                                      )
                                    : TextSpan(
                                        children: [
                                          TextSpan(
                                            text: 'of ',
                                            style: V3Text.small
                                                .copyWith(color: labelColor)
                                                .resolveBold(context),
                                          ),
                                          TextSpan(
                                            text: _short(data.budget!),
                                            style: V3Text.monoSmall
                                                .copyWith(color: labelColor)
                                                .resolveBold(context),
                                          ),
                                        ],
                                      ),
                                maxLines: 1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: V3Space.xxs),
              V3MonoFloorBox.figureOnly(
                child: CoveAmount(
                  key: amountKey,
                  amount: data.spent,
                  compact: true,
                  style: V3Text.monoWidget,
                  color: figureColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!isOver) return card;
    // Over budget: a 1.5dp outline drawn inside the card's edge (foreground,
    // so the card keeps its size and ripple).
    return DecoratedBox(
      key: overOutlineKey,
      position: DecorationPosition.foreground,
      decoration: CoveShape.decoration(
        V3Radius.card,
        side: const BorderSide(
          color: V3Colors.spendOver,
          width: V3Size.iconStroke,
        ),
        smoothing: V3Radius.smoothing,
      ),
      child: card,
    );
  }
}
