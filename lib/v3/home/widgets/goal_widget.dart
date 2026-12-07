import 'package:flutter/material.dart';

import '../../../core/utils/cove_currency_formatter.dart';
import '../../charts/v3_arc_gauge.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_savings_data.dart';

/// Wide Home `Goal` widget (`486:11486`, `V3.6i` item 4): the goal name between
/// `<` and `>` (shown only with two or more goals; they page through every
/// open goal and wrap round), the green arc with the put in so far in full at
/// its crown, `"Goal ₹40,000"` and `"By when Jan 2027"` (or `"No date"`).
/// Tapping the card opens that goal's page.
class V3GoalWidget extends StatefulWidget {
  static const ValueKey<String> labelKey = ValueKey<String>('v3_goal_label');
  static const ValueKey<String> cardKey = ValueKey<String>('v3_goal_widget');
  static const ValueKey<String> previousKey = ValueKey<String>(
    'v3_goal_widget_previous',
  );
  static const ValueKey<String> nextKey = ValueKey<String>(
    'v3_goal_widget_next',
  );
  static const ValueKey<String> nameKey = ValueKey<String>(
    'v3_goal_widget_name',
  );

  final V3GoalWidgetData data;
  final ValueChanged<String>? onOpenGoal;

  const V3GoalWidget({super.key, required this.data, this.onOpenGoal});

  @override
  State<V3GoalWidget> createState() => _V3GoalWidgetState();
}

class _V3GoalWidgetState extends State<V3GoalWidget> {
  int _index = 0;

  int get _count => widget.data.goals.length;

  void _step(int delta) {
    setState(() => _index = (_index + delta) % _count);
  }

  @override
  Widget build(BuildContext context) {
    final safeIndex = _index % _count;
    final goal = widget.data.goals[safeIndex];
    final putIn = '₹${formatCoveAmount(goal.putIn)}';
    final target = '₹${formatCoveAmount(goal.target)}';
    final byWhen = goal.byWhenLabel ?? 'No date';
    final paging = _count > 1;

    return V3WidgetCard(
      key: V3GoalWidget.cardKey,
      variant: V3CardVariant.mist,
      // The `<` `>` tap targets sit in the card's corners (`486:11486`), so
      // the card pads 4 and the arc takes the usual 14 back.
      padding: const EdgeInsets.fromLTRB(
        V3Space.xs,
        V3Space.xs,
        V3Space.xs,
        V3Space.cardPadding,
      ),
      semanticLabel:
          '${goal.name}: $putIn put in of $target. '
          'By when $byWhen.'
          '${paging ? ' Goal ${safeIndex + 1} of $_count.' : ''}',
      onTap: () => widget.onOpenGoal != null
          ? widget.onOpenGoal!(goal.goalId)
          : openV3Goal(context, goal.goalId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // NO-FRAME: Goal widget label (PROPOSED 4; the prototype's `gl2`
          // label, flag 14, "Goals").
          const Padding(
            padding: EdgeInsets.fromLTRB(
              V3Space.cardPadding - V3Space.xs,
              V3Space.cardPadding - V3Space.xs,
              V3Space.cardPadding - V3Space.xs,
              V3Space.xxs,
            ),
            child: ExcludeSemantics(
              child: V3WidgetCapsLabel(
                key: V3GoalWidget.labelKey,
                title: 'Goals',
                icon: V3IconKey.flag,
              ),
            ),
          ),
          Row(
            children: [
              _Pager(
                key: V3GoalWidget.previousKey,
                visible: paging,
                icon: V3IconKey.chevronLeft,
                label: 'Previous goal',
                onTap: () => _step(-1),
              ),
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    goal.name,
                    key: V3GoalWidget.nameKey,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ),
              _Pager(
                key: V3GoalWidget.nextKey,
                visible: paging,
                icon: V3IconKey.chevronRight,
                label: 'Next goal',
                onTap: () => _step(1),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: V3Space.cardPadding - V3Space.xs,
            ),
            child: ExcludeSemantics(
              child: V3ArcGauge(
                progress: goal.progress,
                nextShare: goal.nextShare,
                centerSemanticValue: putIn,
                // One line inside the arc; shrinks at large text on 320.
                center: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: CoveAmount(
                    amount: goal.putIn,
                    style: V3Text.monoCard,
                    color: V3Colors.ink,
                    maxLines: 1,
                  ),
                ),
                leftLabel: 'Goal',
                leftValue: target,
                rightLabel: 'By when',
                rightValue: byWhen,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pager extends StatelessWidget {
  final bool visible;
  final V3IconKey icon;
  final String label;
  final VoidCallback onTap;

  const _Pager({
    super.key,
    required this.visible,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) {
      return const SizedBox(width: V3Size.minTapTarget);
    }
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: V3Size.minTapTarget / 2,
        child: SizedBox(
          width: V3Size.minTapTarget,
          height: V3Size.minTapTarget,
          child: Center(
            child: V3Icons.of(
              icon,
              size: V3Size.chevron,
              color: V3Colors.ink,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    );
  }
}
