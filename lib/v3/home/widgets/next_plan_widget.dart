import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../charts/v3_time_strip.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';

/// Full-width Home `Next plan` widget (`486:11061`, `486:11480`).
///
/// - When a timed calendar event or routine is scheduled today: shows `"Next plan"`,
///   `20dp` [V3AvatarStack], relative countdown (`"in 30 min"`, `"in 2h 15m"`,
///   `"Now"`), bold `22dp` plan title, and [V3TimeStrip] pinned to the plan's
///   start time (`18:00`–`23:00` in the evening, or a `5`-hour window anchored
///   around daytime/morning plans).
/// - When an all-day event is scheduled with no timed plans remaining: shows
///   `"Next plan"`, avatars, `"Today"`, and the title without an hour pin.
/// - When no plan is scheduled today: renders a quiet one-line state
///   (`"Next plan"` · `"Nothing planned yet."`).
/// - Tapping opens the v3 Day page on today (`V3.7m`).
class V3NextPlanWidget extends StatelessWidget {
  static const ValueKey<String> cardKey =
      ValueKey<String>('v3_next_plan_widget');

  final V3NextPlanWidgetData data;
  final VoidCallback? onTap;

  const V3NextPlanWidget({
    super.key,
    required this.data,
    this.onTap,
  });

  static (int startHour, int endHour, double pinHour) resolveTimelineWindow(
    DateTime startTime,
  ) {
    final pinHour = startTime.hour + startTime.minute / 60.0;
    if (pinHour >= 18.0 && pinHour <= 23.0) {
      return (18, 23, pinHour);
    }
    final startHour = (startTime.hour - 1).clamp(0, 19);
    final endHour = startHour + 5;
    return (startHour, endHour, pinHour.clamp(startHour.toDouble(), endHour.toDouble()));
  }

  static List<TextSpan> _buildCountdownSpans(
    DateTime now,
    V3PlanItem plan, {
    required bool boldText,
  }) {
    final wordStyle = V3Text.small
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);
    final numStyle = V3Text.monoSmall
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);

    if (plan.isAllDay) {
      return <TextSpan>[TextSpan(text: 'Today', style: wordStyle)];
    }

    final diffMinutes = plan.startTime.difference(now).inMinutes;
    if (diffMinutes <= 0) {
      return <TextSpan>[TextSpan(text: 'Now', style: wordStyle)];
    }
    if (diffMinutes < 60) {
      return <TextSpan>[
        TextSpan(text: 'in ', style: wordStyle),
        TextSpan(text: '$diffMinutes', style: numStyle),
        TextSpan(text: ' min', style: wordStyle),
      ];
    }

    final hours = diffMinutes ~/ 60;
    final mins = diffMinutes % 60;
    if (mins == 0) {
      return <TextSpan>[
        TextSpan(text: 'in ', style: wordStyle),
        TextSpan(text: '$hours', style: numStyle),
        TextSpan(text: 'h', style: wordStyle),
      ];
    }
    return <TextSpan>[
      TextSpan(text: 'in ', style: wordStyle),
      TextSpan(text: '$hours', style: numStyle),
      TextSpan(text: 'h ', style: wordStyle),
      TextSpan(text: '$mins', style: numStyle),
      TextSpan(text: 'm', style: wordStyle),
    ];
  }

  static String _spokenCountdown(DateTime now, V3PlanItem plan) {
    if (plan.isAllDay) return 'all day today';
    final diffMinutes = plan.startTime.difference(now).inMinutes;
    if (diffMinutes <= 0) return 'happening now';
    if (diffMinutes < 60) return 'in $diffMinutes min';
    final hours = diffMinutes ~/ 60;
    final mins = diffMinutes % 60;
    if (mins == 0) return 'in $hours hours';
    return 'in $hours hours $mins min';
  }

  String _composeSemanticSummary() {
    final plan = data.nextPlan;
    if (plan == null) {
      return 'Next plan: Nothing planned yet.';
    }
    if (plan.isAllDay) {
      return 'Next plan: ${plan.title}, all day today.';
    }
    final clockStr = DateFormat('h:mm a').format(plan.startTime);
    final relStr = _spokenCountdown(data.now, plan);
    return 'Next plan: ${plan.title} at $clockStr, $relStr.';
  }

  @override
  Widget build(BuildContext context) {
    final plan = data.nextPlan;
    // V3.7m: a plan row opens the Day page on its day (today).
    final handleOpenCalendar =
        onTap ?? () => openV3Day(context, plan?.startTime ?? data.now);
    final boldText = MediaQuery.boldTextOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    if (plan == null) {
      return V3WidgetCard(
        key: cardKey,
        variant: V3CardVariant.paper,
        padding: const EdgeInsets.symmetric(
          horizontal: V3Space.md,
          vertical: V3Space.cardPadding,
        ),
        semanticLabel: _composeSemanticSummary(),
        onTap: handleOpenCalendar,
        child: ExcludeSemantics(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stackQuietCopy =
                  textScale >= 1.4 ||
                  (constraints.maxWidth.isFinite &&
                      constraints.maxWidth < 260.0);
              final labelRow = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3Icons.of(
                    V3IconKey.calendar,
                    size: V3Size.linkArrow,
                    color: V3Colors.graphite,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: V3Space.navPadding),
                  Flexible(
                    child: Text(
                      'Next plan',
                      style: V3Text.secondary.copyWith(color: V3Colors.ink),
                    ),
                  ),
                ],
              );

              if (stackQuietCopy) {
                return Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: V3Space.gridGap,
                  runSpacing: V3Space.xxs,
                  children: [
                    labelRow,
                    Text(
                      'Nothing planned yet.',
                      style:
                          V3Text.secondary.copyWith(color: V3Colors.graphite),
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  labelRow,
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(
                    child: Text(
                      'Nothing planned yet.',
                      textAlign: TextAlign.right,
                      style:
                          V3Text.secondary.copyWith(color: V3Colors.graphite),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    }

    final (startHour, endHour, pinHour) = resolveTimelineWindow(plan.startTime);

    return V3WidgetCard(
      key: cardKey,
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.symmetric(
        horizontal: V3Space.md,
        vertical: V3Space.cardPadding,
      ),
      semanticLabel: _composeSemanticSummary(),
      onTap: handleOpenCalendar,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: V3Space.sm,
              runSpacing: V3Space.xs,
              children: [
                Text(
                  'Next plan',
                  style: V3Text.secondary.copyWith(color: V3Colors.ink),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (plan.people.isNotEmpty) ...[
                      V3AvatarStack(
                        size: V3AvatarSize.s20,
                        ringColor: V3Colors.paper,
                        people: plan.people,
                      ),
                      const SizedBox(width: V3Space.navPadding),
                    ],
                    Text.rich(
                      TextSpan(
                        children: _buildCountdownSpans(
                          data.now,
                          plan,
                          boldText: boldText,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: V3Space.xs),
            Text(
              plan.title,
              style: V3Text.planTitle.copyWith(color: V3Colors.ink),
            ),
            if (!plan.isAllDay) ...[
              const SizedBox(height: V3Space.navPadding),
              V3TimeStrip(
                startHour: startHour,
                endHour: endHour,
                pinHour: pinHour,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
