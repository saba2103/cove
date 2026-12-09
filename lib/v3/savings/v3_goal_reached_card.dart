import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import '../add/v3_inline_mono_text.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_view.dart';
import 'v3_saving_sheets.dart';

/// The first reached goal still open, in the view's goal order (V3.16e).
/// One card at a time; it goes once the goal is closed or raised past what
/// is in it.
final v3GoalReachedQuietProvider = Provider<V3GoalMaths?>((ref) {
  for (final goal in ref.watch(v3ViewActiveGoalsMathsProvider)) {
    if (goal.isReached && !goal.isClosed && goal.targetPaise > 0) return goal;
  }
  return null;
});

/// `GOAL REACHED · 3 MAR` (692:33167), or `GOAL REACHED` with no date.
String formatGoalReachedQuietCaps(V3GoalMaths goal) {
  final key = goal.reachedOnDateKey ?? goal.goal.reachedOn;
  if (key == null || !isValidSavingDateKey(key)) return 'GOAL REACHED';
  return 'GOAL REACHED · ${formatSavingDayShortMonth(key).toUpperCase()}';
}

/// `Goa trip · ₹50K` (692:33167; short form, rule 3).
String formatGoalReachedQuietTitle(V3GoalMaths goal) =>
    '${goal.name} · ₹${formatCoveAmount(goal.targetAmount, compact: true)}';

/// Savings › the quiet top card after a goal is reached (692:33158, change
/// 53, prototype wave9 `dv-reached`): not a party, just the fact and two
/// ways on, **Close goal** and **Raise the goal**.
class V3GoalReachedQuietCard extends ConsumerWidget {
  static const ValueKey<String> capsKey =
      ValueKey<String>('v3_goal_reached_quiet_caps');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_goal_reached_quiet_title');
  static const ValueKey<String> closeKey =
      ValueKey<String>('v3_goal_reached_quiet_close');
  static const ValueKey<String> raiseKey =
      ValueKey<String>('v3_goal_reached_quiet_raise');

  static const String line = 'Close it, or keep putting in for a bigger one.';

  final V3GoalMaths goal;
  final V3ToastHostState? Function() toastHost;

  /// Test hooks.
  final VoidCallback? onClose;
  final VoidCallback? onRaise;

  const V3GoalReachedQuietCard({
    super.key,
    required this.goal,
    required this.toastHost,
    this.onClose,
    this.onRaise,
  });

  void _close(BuildContext context, WidgetRef ref) {
    if (onClose != null) return onClose!();
    unawaited(
      confirmAndCloseGoal(
        context,
        ref,
        goalId: goal.id,
        toastHost: toastHost(),
      ),
    );
  }

  void _raise(BuildContext context) {
    if (onRaise != null) return onRaise!();
    unawaited(
      V3GoalSheet.showEdit(
        context: context,
        goal: goal.goal,
        toastHost: toastHost(),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caps = formatGoalReachedQuietCaps(goal);
    final title = formatGoalReachedQuietTitle(goal);
    final stacked = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    final close = V3Button.secondary(
      key: closeKey,
      label: 'Close goal',
      size: V3ButtonSize.small,
      fill: V3Colors.bg,
      expand: true,
      onPressed: () => _close(context, ref),
    );
    final raise = V3Button.secondary(
      key: raiseKey,
      label: 'Raise the goal',
      size: V3ButtonSize.small,
      fill: V3Colors.bg,
      expand: true,
      onPressed: () => _raise(context),
    );
    return DecoratedBox(
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.all(V3Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              label: '${caps.toLowerCase()}. $title. $line',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const V3Icon(
                        icon: V3IconKey.check,
                        size: V3Size.linkArrow,
                        color: V3Colors.goodText,
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(width: V3Space.xs),
                      Flexible(
                        child: Text(
                          caps,
                          key: capsKey,
                          style: V3Text.tinyCaps
                              .copyWith(color: V3Colors.goodText),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.navPadding),
                  V3InlineMonoText(
                    key: titleKey,
                    text: title,
                    proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                    monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
                  ),
                  const SizedBox(height: V3Space.xs),
                  Text(
                    line,
                    style: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.gridGap),
            // Side by side as drawn; stacked when the labels would wrap
            // (320 wide, or large text).
            LayoutBuilder(
              builder: (context, box) {
                final textScaler = MediaQuery.textScalerOf(context);
                final labelWidth = (TextPainter(
                  text: TextSpan(text: 'Raise the goal', style: V3Text.pill),
                  textDirection: TextDirection.ltr,
                  textScaler: textScaler,
                )..layout())
                    .width;
                final half = (box.maxWidth - V3Space.sm) / 2;
                if (stacked || labelWidth + V3Space.md * 2 > half) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [close, const SizedBox(height: V3Space.sm), raise],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: close),
                    const SizedBox(width: V3Space.sm),
                    Expanded(child: raise),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
