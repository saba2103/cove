import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../charts/v3_day_ring.dart';
import '../../charts/v3_week_dots.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../home_widget_registry.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';
import '../v3_home_layout_controller.dart';
import 'habit_streak_sheet.dart';

/// Half-width, two-row tall Home `Habit` widget (`486:11283`: `To do`
/// `486:11284`, `Running out` `486:11332`, `Done` `486:11381`, `340dp` tall).
///
/// - Top dropdown pill displays the chosen habit (defaulting to the first due
///   habit) and opens [V3HabitStreakSheet] (`"Show the streak for"`).
/// - [V3DayRing] displays remaining time today (`< 3h` urgent burnt arc +
///   `"or a rest day goes"`, grey [V3Colors.ghost] flame until done today, lit
///   burnt flame with soft glow once done).
/// - `"DAY n"` (`Urbanist` caps + `44dp` `SpaceMonoCove` figure) displays the
///   real streak from `HabitStreakCalculator` without altering check-in rules.
/// - [V3WeekDots] displays `M T W T F S S` states for the current ISO week.
class V3HabitWidget extends ConsumerWidget {
  static const ValueKey<String> labelKey = ValueKey<String>('v3_habit_label');
  static const ValueKey<String> cardKey = ValueKey<String>('v3_habit_widget');
  static const ValueKey<String> pickerButtonKey =
      ValueKey<String>('v3_habit_picker_button');
  static const ValueKey<String> flameButtonKey =
      ValueKey<String>('v3_habit_flame_button');

  /// Two half-card rows plus one `12dp` grid gap (`164 * 2 + 12 = 340dp`).
  static const double kTallMinHeight =
      (V3Size.spentTrackHeight + V3Size.illustrationSmall + V3Space.lg - V3Space.xxs) *
              2 +
          V3Space.gridGap;

  static const int _kUrgentThresholdMinutes = 180;
  static const int _kWakingWindowMinutes = 18 * 60;

  final V3HabitWidgetData data;
  final VoidCallback? onOpenHabits;
  final ValueChanged<String>? onSelectHabit;
  final VoidCallback? onToggleToday;

  const V3HabitWidget({
    super.key,
    required this.data,
    this.onOpenHabits,
    this.onSelectHabit,
    this.onToggleToday,
  });

  static int minutesRemainingToday(DateTime now) =>
      (1440 - (now.hour * 60 + now.minute)).clamp(0, 1440);

  static double remainingDayShare(DateTime now) =>
      (minutesRemainingToday(now) / _kWakingWindowMinutes).clamp(0.0, 1.0);

  static String formatTimeLeftPlain(int minutesLeft) {
    final hours = minutesLeft ~/ 60;
    final mins = minutesLeft % 60;
    if (hours > 0 && mins > 0) return '${hours}h ${mins}m left';
    if (hours > 0) return '${hours}h left';
    return '${mins}m left';
  }

  static List<TextSpan> _buildTimeLeftSpans(
    int minutesLeft, {
    required bool isUrgent,
    required bool boldText,
  }) {
    final color = isUrgent ? V3Colors.burnt : V3Colors.graphite;
    final wordStyle = V3Text.small
        .copyWith(
          fontWeight: isUrgent ? FontWeight.w600 : FontWeight.w500,
          color: color,
        )
        .withBoldText(boldText);
    final numStyle = V3Text.monoSmall
        .copyWith(color: color)
        .withBoldText(boldText);

    final hours = minutesLeft ~/ 60;
    final mins = minutesLeft % 60;
    final spans = <TextSpan>[];
    if (hours > 0) {
      spans.add(TextSpan(text: '$hours', style: numStyle));
      spans.add(TextSpan(text: mins > 0 ? 'h ' : 'h left', style: wordStyle));
    }
    if (mins > 0 || hours == 0) {
      spans.add(TextSpan(text: '$mins', style: numStyle));
      spans.add(TextSpan(text: 'm left', style: wordStyle));
    }
    return spans;
  }

  String _composeSemanticSummary() {
    final selected = data.selectedHabit;
    if (selected == null) {
      return 'Habits: 0 day streak, start your first habit.';
    }
    final unit = selected.isWeekly ? 'week' : 'day';
    final tickedCount = data.weekStates
        .where((s) => s == V3WeekDotState.ticked)
        .length;
    if (selected.isDoneToday) {
      return 'Habit: ${selected.name}, $unit ${selected.streak} streak, done for today, $tickedCount of 7 days this week.';
    }
    final minsLeft = minutesRemainingToday(data.now);
    final leftPlain = formatTimeLeftPlain(minsLeft);
    final isUrgent = minsLeft < _kUrgentThresholdMinutes;
    final urgentClause = isUrgent ? ' or a rest day goes' : '';
    return 'Habit: ${selected.name}, $unit ${selected.streak} streak, $leftPlain today$urgentClause, $tickedCount of 7 days this week.';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = data.selectedHabit;
    final minsLeft = minutesRemainingToday(data.now);
    final isDone = selected?.isDoneToday ?? false;
    final isUrgent = selected != null && !isDone && minsLeft < _kUrgentThresholdMinutes;
    final remShare = remainingDayShare(data.now);
    final handleOpenHabits = onOpenHabits ?? () => openV3Habits(context);

    void handlePickerTap() {
      if (data.habits.isEmpty) {
        openV3AddHabit(context, anchor: data.now);
        return;
      }
      V3HabitStreakSheet.show(
        context,
        habits: data.habits,
        selectedHabitId: selected?.id,
        onSelectHabit: (habitId) {
          if (onSelectHabit != null) {
            onSelectHabit!(habitId);
            return;
          }
          ref.read(v3HomeLayoutProvider.notifier).setWidgetOption(
                HomeWidgetKind.habit,
                'habitId',
                habitId,
              );
          ref.read(selectedHomeHabitIdProvider.notifier).selectHabit(habitId);
        },
      );
    }

    VoidCallback? handleFlameTap;
    if (onToggleToday != null) {
      handleFlameTap = onToggleToday;
    } else if (selected != null && selected.canCheckIn && selected.localHabit != null) {
      handleFlameTap = () {
        toggleV3HabitTodayWithUndo(
          context,
          ref,
          habit: selected.localHabit!,
          now: data.now,
          nextChecked: !selected.isDoneToday,
        );
      };
    }

    final shape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    final innerPadding = const EdgeInsets.fromLTRB(
      V3Space.sheetTopPadding,
      V3Space.sheetTopPadding,
      V3Space.sheetTopPadding,
      V3Space.gridGap,
    );

    final boldText = MediaQuery.boldTextOf(context);
    final summary = _composeSemanticSummary();
    final customActions = <CustomSemanticsAction, VoidCallback>{
      if (handleFlameTap != null && selected != null)
        CustomSemanticsAction(
          label: isDone
              ? 'Undo ${selected.name} for today'
              : 'Mark ${selected.name} done for today',
        ): handleFlameTap,
      CustomSemanticsAction(
        label: data.habits.isNotEmpty
            ? 'Show the streak for'
            : 'Start your first habit',
      ): handlePickerTap,
    };

    return Semantics(
      key: cardKey,
      container: true,
      button: true,
      label: summary,
      customSemanticsActions: customActions,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kTallMinHeight),
        child: Material(
          color: V3Colors.paper,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: shape,
            onTap: handleOpenHabits,
            child: ExcludeSemantics(
              child: Padding(
                padding: innerPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // NO-FRAME: Habits widget label (PROPOSED 4; the
                    // prototype's `hb2` label, flame 14, "Habits").
                    const Padding(
                      padding: EdgeInsets.only(bottom: V3Space.sm),
                      child: V3WidgetCapsLabel(
                        key: V3HabitWidget.labelKey,
                        title: 'Habits',
                        icon: V3IconKey.flame,
                      ),
                    ),
                    DecoratedBox(
                      decoration: CoveShape.decoration(
                        V3Radius.todayPill,
                        color: V3Colors.mist,
                        smoothing: V3Radius.smoothing,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          V3Space.sm,
                          0,
                          V3Space.sm,
                          V3Space.gridGap,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _HabitPickerPill(
                              key: pickerButtonKey,
                              label: selected?.name ?? 'Start your first habit',
                              hasDropdown: data.habits.isNotEmpty,
                              onTap: handlePickerTap,
                            ),
                            _buildStatusLine(
                              selected: selected,
                              isDone: isDone,
                              isUrgent: isUrgent,
                              minutesLeft: minsLeft,
                              boldText: boldText,
                            ),
                            const SizedBox(height: V3Space.sheetTopPadding),
                            V3DayRing(
                              key: flameButtonKey,
                              remainingShare: remShare,
                              isDone: isDone,
                              isUrgent: isUrgent,
                              onTap: handleFlameTap,
                              timeLeftText: formatTimeLeftPlain(minsLeft),
                            ),
                            // 8 here and 4 under DAY keep the tile at 340.
                            const SizedBox(height: V3Space.sm),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  (selected?.isWeekly ?? false)
                                      ? 'WEEK'
                                      : 'DAY',
                                  style: V3Text.small.copyWith(
                                    color: V3Colors.graphite,
                                  ),
                                ),
                                // 4 between DAY and the number (change 78).
                                const SizedBox(height: V3Space.xs),
                                V3MonoFloorBox.figureOnly(
                                  alignment: Alignment.center,
                                  child: Text(
                                    '${selected?.streak ?? 0}',
                                    style: V3Text.monoBig.copyWith(
                                      color: V3Colors.ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: V3Space.gridGap),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final count = data.weekStates.length;
                        final minNeededAtDefault =
                            count * V3Size.weekDot +
                            (count - 1) * V3Space.xxs +
                            V3Space.xs * 2;
                        final hasFullRoom =
                            !constraints.maxWidth.isFinite ||
                            constraints.maxWidth >= minNeededAtDefault;
                        final sidePad = hasFullRoom ? V3Space.xs : 0.0;
                        final availForDots = constraints.maxWidth.isFinite
                            ? constraints.maxWidth -
                                  sidePad * 2 -
                                  (count - 1) * V3Space.xxs
                            : count * V3Size.weekDot;
                        final resolvedDotSize = hasFullRoom
                            ? V3Size.weekDot
                            : (availForDots / count).clamp(
                                V3Space.sm,
                                V3Size.weekDot,
                              );
                        // At 171 wide and large text the seven day letters
                        // cannot fit side by side; their scale stops where
                        // they still fit (V3.13g). The Home grid stacks the
                        // tile full width from 150%, where this never binds.
                        final letterRoom = constraints.maxWidth.isFinite
                            ? (constraints.maxWidth -
                                      (count - 1) * V3Space.xxs) /
                                  (count *
                                      (V3Text.tinyCaps.fontSize ?? 10) *
                                      1.2)
                            : double.infinity;
                        return Padding(
                          padding: EdgeInsets.symmetric(horizontal: sidePad),
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: letterRoom < 1 ? 1 : letterRoom,
                            child: V3WeekDots(
                              states: data.weekStates,
                              dotSize: resolvedDotSize,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusLine({
    required V3HabitOptionItem? selected,
    required bool isDone,
    required bool isUrgent,
    required int minutesLeft,
    required bool boldText,
  }) {
    if (selected == null) {
      return Text(
        'Every day',
        textAlign: TextAlign.center,
        style: V3Text.small.copyWith(color: V3Colors.graphite),
      );
    }
    if (isDone) {
      return Text(
        'Done\nfor today',
        textAlign: TextAlign.center,
        style: V3Text.small.copyWith(color: V3Colors.goodText),
      );
    }
    if (isUrgent) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            textAlign: TextAlign.center,
            TextSpan(
              children: _buildTimeLeftSpans(
                minutesLeft,
                isUrgent: true,
                boldText: boldText,
              ),
            ),
          ),
          Text(
            'or a rest day goes',
            textAlign: TextAlign.center,
            style: V3Text.small.copyWith(color: V3Colors.burnt),
          ),
        ],
      );
    }
    return Text.rich(
      textAlign: TextAlign.center,
      TextSpan(
        children: _buildTimeLeftSpans(
          minutesLeft,
          isUrgent: false,
          boldText: boldText,
        ),
      ),
    );
  }
}

class _HabitPickerPill extends StatelessWidget {
  final String label;
  final bool hasDropdown;
  final VoidCallback onTap;

  const _HabitPickerPill({
    super.key,
    required this.label,
    required this.hasDropdown,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pillShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: V3Size.minTapTarget,
          minHeight: V3Size.minTapTarget,
        ),
        child: Center(
          widthFactor: 1.0,
          heightFactor: 1.0,
          child: Material(
            color: V3Colors.paper,
            shape: pillShape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: pillShape,
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.only(
                  left: V3Space.sheetTopPadding,
                  right: hasDropdown ? V3Space.sm : V3Space.sheetTopPadding,
                  top: V3Space.xs,
                  bottom: V3Space.xs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: V3Text.small.copyWith(
                          fontWeight: FontWeight.w600,
                          color: V3Colors.ink,
                        ),
                      ),
                    ),
                    if (hasDropdown) ...[
                      const SizedBox(width: V3Space.xs),
                      V3Icons.of(
                        V3IconKey.chevronDown,
                        size: V3Size.linkArrow,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
