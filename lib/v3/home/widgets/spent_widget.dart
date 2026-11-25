import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../core/utils/cove_currency_formatter.dart';
import '../../charts/v3_tick_bar.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';

/// Half-width Home `Spent` widget (`486:11051`, `486:11478`, `486:11717`).
///
/// - Top `77dp` ([V3Size.spentTrackHeight]) `mist` block with [V3TickBar]
///   vertical hairlines across the spent share of the monthly budget.
/// - `14dp` `card` icon + `SPENT` caps label + `"of ₹50K"` `mist` pill showing
///   the real monthly budget (hidden when no budget is set).
/// - Compact [CoveAmount] figure in [V3Colors.burnt] **only when over budget**
///   (`spent > budget`) and [V3Colors.ink] otherwise.
/// - Tapping opens [ExpensesScreen].
class V3SpentWidget extends StatelessWidget {
  static const ValueKey<String> cardKey = ValueKey<String>('v3_spent_widget');
  static const ValueKey<String> budgetPillKey =
      ValueKey<String>('v3_spent_budget_pill');
  static const ValueKey<String> amountKey =
      ValueKey<String>('v3_spent_amount');

  /// Minimum card height from Figma (`164dp` at `1.0x`, `486:11051`).
  static const double _kMinCardHeight =
      V3Size.spentTrackHeight + V3Size.illustrationSmall + V3Space.lg - V3Space.xxs;

  final V3SpentWidgetData data;
  final VoidCallback? onTap;

  const V3SpentWidget({
    super.key,
    required this.data,
    this.onTap,
  });

  String _composeSemanticSummary() {
    final spentStr = '₹${formatCoveAmount(data.spent, compact: true)}';
    if (!data.hasBudget) {
      return 'Spent $spentStr this month, no budget set.';
    }
    final budgetVal = data.budget!;
    final budgetStr = '₹${formatCoveAmount(budgetVal, compact: true)}';
    if (data.isOverBudget) {
      final overStr =
          '₹${formatCoveAmount(data.spent - budgetVal, compact: true)}';
      return 'Spent $spentStr of $budgetStr budget this month, $overStr over budget.';
    }
    return 'Spent $spentStr of $budgetStr budget this month.';
  }

  @override
  Widget build(BuildContext context) {
    final isOver = data.isOverBudget;
    final figureColor = isOver ? V3Colors.burnt : V3Colors.ink;
    final tickColor = isOver ? V3Colors.burnt : V3Colors.midMark;

    return V3WidgetCard(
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
                  return V3TickBar(
                    count: count,
                    filledShare: data.filledShare,
                    color: tickColor,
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
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: V3Space.xs,
                runSpacing: V3Space.xxs,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      V3Icons.of(
                        V3IconKey.card,
                        size: V3Size.linkArrow,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(width: V3Space.navPadding),
                      Text(
                        'SPENT',
                        style: V3Text.widgetCaps.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                    ],
                  ),
                  if (data.hasBudget)
                    DecoratedBox(
                      key: budgetPillKey,
                      decoration: CoveShape.decoration(
                        V3Radius.pill,
                        color: V3Colors.mist,
                        smoothing: V3Radius.smoothing,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: V3Space.sm,
                          vertical: V3Space.xxs,
                        ),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'of ',
                                style: V3Text.small.copyWith(
                                  color: V3Colors.graphite,
                                ),
                              ),
                              TextSpan(
                                text:
                                    '₹${formatCoveAmount(data.budget!, compact: true)}',
                                style: V3Text.monoSmall.copyWith(
                                  color: V3Colors.graphite,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: V3Space.xxs),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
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
  }
}
